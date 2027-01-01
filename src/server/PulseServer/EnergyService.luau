--!strict
--[[
	PULSE · EnergyService (Server / ServerScriptService.PulseServer.EnergyService)
	────────────────────────────────────────────────────────────────────────
	펄스 에너지(최대 100 · 대시 25 · 실드 40 · 자동 충전 · 충전 구역)와
	실드 상태(지속 시간 · 재사용 대기 · 요청 속도 제한 · 공격 차단 판정)의
	"서버 권위" 관리 모듈입니다. 클라이언트는 에너지·실드를 직접 바꿀 수 없습니다.

	1~2단계에서 하던 일
	  · 플레이어별 에너지/실드 상태 표를 서버 메모리에 두고 소모·자동 충전을 계산합니다.
	  · MovementService가 대시 시 spendDash로 25를 차감하고, Heartbeat가 update()를 불러
	    마지막 소모 후 2.5초 지연 뒤 10/s 자동 충전을 돌립니다.

	3단계에서 새로 붙인 것
	  · 실드 요청 검증(requestShield): 토큰 버킷 속도 제한 → 캐릭터·생존 → 중복 실드
	    (ALREADY_SHIELDED) → 재사용 대기(ON_COOLDOWN) → 에너지 40(NOT_ENOUGH_ENERGY)
	    → 에너지 40 차감 + 실드 활성(ShieldDurationSeconds 3.5초) + 상태 알림.
	  · 실드 재사용 대기: 실드가 "끝난 시각 + ShieldCooldownSeconds(2.5초)"까지 다시 켤 수 없습니다
	    (ShieldCooldownUntil = ShieldExpiresAt + 2.5). 지속 시간 중에는 ALREADY_SHIELDED.
	  · 실드 만료: Heartbeat가 부르는 update()가 ShieldExpiresAt을 지나면 자동 종료하고
	    알림 + 실드 시각 효과 해제 리스너(false)를 부릅니다.
	  · 공격 차단 판정: tryBlockHit(player) / isShieldActive(player) — CombatService.validateHit이
	    서버에서 이 값을 확인해 활성 중이면 피해 0 · blocked = true로 판정합니다.
	  · 실드 시각 효과 훅: setShieldVisualListener(fn) — init.server가 ShieldVisualService의
	    부착/제거 함수를 연결합니다(활성화·만료·중간 해제·부활·퇴장 시 항상 호출).
	  · 충전 구역 상태: setChargingZone(player, zone?)이 플레이어가 들어 있는 구역(A/B/C)을
	    기록하면 update()가 inZone·구역 회복량을 합산(기본 10/s + A 30/s = 40/s, B·C 30/s)하고
	    최대 100에서 자릅니다. 상태 알림(PlayerStateChanged)에 chargingZoneId·chargingRate·
	    isCharging 등이 실리도록 entry에 보관합니다.
	  · 실드·대시와 달리 이동/달리기/점프에는 관여하지 않습니다(실드 중에도 이동 속도를 바꾸지 않음).

	원칙
	  · 모든 변경은 서버의 이 모듈을 통해서만 일어나며 에너지는 항상 Config.Energy.Min~Max로 자릅니다.
	  · 시간은 os.clock() 기준(초)이며, 테스트·재현을 위해 atTime 인자를 받습니다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Types = require(ReplicatedStorage.PulseShared.Types)

local EnergyService = {}

-- 서버 부트스트랩이 RemoteEvent로 상태를 보내도록 연결하는 알림 함수
export type Notifier = (player: Player, entry: Types.EnergyEntry) -> ()
-- 3단계: 실드 3D 시각 효과 부착(true)/제거(false) 리스너 (init.server가 ShieldVisualService를 연결)
export type ShieldVisualListener = (player: Player, active: boolean) -> ()

local entries: { [number]: Types.EnergyEntry } = {}
local notifier: Notifier? = nil
local shieldVisualListener: ShieldVisualListener? = nil

-- ────────────────────────────────────────────────────────────────
-- 내부 도우미
-- ────────────────────────────────────────────────────────────────

local function now(): number
	return os.clock()
end

local function clampEnergy(value: number): number
	local energy = Config.Energy
	if value ~= value then -- NaN
		return energy.Min
	end
	if value < energy.Min then
		return energy.Min
	elseif value > energy.Max then
		return energy.Max
	end
	return value
end

local function getCharacterParts(player: Player): (Model?, Humanoid?, BasePart?)
	local character: Model? = player.Character
	if character == nil then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	local rootPart: BasePart? = nil
	if root ~= nil and root:IsA("BasePart") then
		rootPart = root :: BasePart
	end
	return character, humanoid, rootPart
end

local function notify(player: Player, entry: Types.EnergyEntry): ()
	local currentNotifier = notifier
	if currentNotifier ~= nil then
		local ok, err = pcall(currentNotifier, player, entry)
		if not ok then
			warn("[PulseServer] EnergyService 알림 오류: " .. tostring(err))
		end
	end
end

-- 실드 시각 효과 리스너(ShieldVisualService)를 안전하게 부릅니다. 실패해도 게임 값은 그대로입니다.
local function notifyShieldVisual(player: Player, active: boolean): ()
	local listener = shieldVisualListener
	if listener == nil then
		return
	end
	local ok, err = pcall(listener, player, active)
	if not ok then
		warn("[PulseServer] EnergyService 실드 시각 효과 오류: " .. tostring(err))
	end
end

-- ShieldActive 표시만 지웁니다(만료 시각이 이미 지난 잔여 상태 정리용 · 재사용 대기 시각은 유지).
local function clearExpiredShieldFlag(player: Player, entry: Types.EnergyEntry): ()
	if not entry.ShieldActive then
		return
	end
	entry.ShieldActive = false
	entry.ShieldExpiresAt = 0
	notifyShieldVisual(player, false)
end

-- 실드 시작: 필드를 먼저 적어 두고 spend(40) → 알림에 shieldActive = true가 함께 실립니다.
-- 차감이 실패하면(경합) 필드를 되돌리고 false. 성공 시 시각 효과 리스너(true)를 부릅니다.
local function beginShield(player: Player, entry: Types.EnergyEntry, time: number): boolean
	local energy = Config.Energy
	local previousActive = entry.ShieldActive
	local previousExpires = entry.ShieldExpiresAt
	local previousCooldown = entry.ShieldCooldownUntil

	entry.ShieldActive = true
	entry.ShieldExpiresAt = time + energy.ShieldDurationSeconds
	entry.ShieldCooldownUntil = entry.ShieldExpiresAt + energy.ShieldCooldownSeconds

	if not EnergyService.spend(player, energy.ShieldCost, time) then
		entry.ShieldActive = previousActive
		entry.ShieldExpiresAt = previousExpires
		entry.ShieldCooldownUntil = previousCooldown
		return false
	end

	-- spend가 이미 상태를 알렸으므로 여기서는 시각 효과만 부착합니다.
	notifyShieldVisual(player, true)
	return true
end

-- 토큰 버킷: 1초에 ActionRefillPerSecond개가 차오르고 최대 ActionBurstCapacity개까지 쌓입니다.
-- (MovementService의 대시 버킷과 같은 Constants.Limits 값을 쓰되, 실드 요청은 이 모듈의 버킷으로 셉니다)
local function consumeToken(entry: Types.EnergyEntry, time: number): boolean
	local capacity = Constants.Limits.ActionBurstCapacity
	local refillPerSecond = Constants.Limits.ActionRefillPerSecond
	local elapsed = time - entry.LastRefillAt
	if elapsed > 0 then
		entry.Tokens = math.min(capacity, entry.Tokens + elapsed * refillPerSecond)
		entry.LastRefillAt = time
	elseif elapsed < 0 then
		-- 시계가 거꾸로 가는 비정상 입력은 무시하고 기준 시각만 맞춥니다.
		entry.LastRefillAt = time
	end
	if entry.Tokens < 1 then
		return false
	end
	entry.Tokens -= 1
	return true
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 초기화 · 알림
-- ────────────────────────────────────────────────────────────────

function EnergyService.init(): ()
	entries = {}
	notifier = nil
	shieldVisualListener = nil
	local energy = Config.Energy
	print(
		"[PulseServer] EnergyService 초기화 — 최대 "
			.. tostring(energy.Max)
			.. ", 대시 "
			.. tostring(energy.DashCost)
			.. ", 실드 "
			.. tostring(energy.ShieldCost)
			.. " ("
			.. tostring(energy.ShieldDurationSeconds)
			.. "초 유지 + "
			.. tostring(energy.ShieldCooldownSeconds)
			.. "초 대기), 자동 충전 "
			.. tostring(energy.AutoRegenPerSecond)
			.. "/s, 충전 구역 A "
			.. tostring(energy.ZoneRegenPerSecond)
			.. "/s 가산"
	)
end

-- 알림 함수를 등록합니다. nil을 넘기면 해제합니다.
function EnergyService.setNotifier(newNotifier: Notifier?): ()
	notifier = newNotifier
end

-- 3단계: 실드 3D 시각 효과 리스너(부착/제거)를 등록합니다. nil이면 해제합니다.
function EnergyService.setShieldVisualListener(listener: ShieldVisualListener?): ()
	shieldVisualListener = listener
end

-- 플레이어의 에너지 표를 가져오고, 없으면 최대치로 새로 만듭니다.
function EnergyService.ensure(player: Player): Types.EnergyEntry
	local existing: Types.EnergyEntry? = entries[player.UserId]
	if existing ~= nil then
		return existing
	end
	local energy = Config.Energy
	local entry: Types.EnergyEntry = {
		Current = energy.Max,
		Max = energy.Max,
		LastSpentAt = 0,
		ShieldActive = false,
		ShieldExpiresAt = 0,
		ShieldCooldownUntil = 0,
		Tokens = Constants.Limits.ActionBurstCapacity,
		LastRefillAt = now(),
		ChargingZoneLabel = nil,
		ChargingZoneName = nil,
		ZoneRegenPerSecond = 0,
		LastRegenRate = 0,
	}
	entries[player.UserId] = entry
	return entry
end

function EnergyService.get(player: Player): Types.EnergyEntry?
	local entry: Types.EnergyEntry? = entries[player.UserId]
	return entry
end

function EnergyService.getCurrent(player: Player): number
	local entry = EnergyService.ensure(player)
	return entry.Current
end

-- 값을 직접 지정합니다(부활·관리자 보정 등 · 서버 내부 전용). 범위를 벗어나면 잘라서 저장합니다.
function EnergyService.setCurrent(player: Player, value: number): number
	local entry = EnergyService.ensure(player)
	entry.Current = clampEnergy(value)
	notify(player, entry)
	return entry.Current
end

-- cost만큼 낼 수 있는지 (변경은 하지 않음)
function EnergyService.canSpend(player: Player, cost: number): boolean
	if cost < 0 or cost ~= cost then
		return false
	end
	local entry = EnergyService.ensure(player)
	return entry.Current >= cost
end

-- cost만큼 소모합니다. 부족하면 false를 돌려주고 아무것도 바꾸지 않습니다.
-- atTime을 주면 그 시각을 "마지막 소모 시각"으로 기록합니다(테스트·재현용, 없으면 os.clock()).
function EnergyService.spend(player: Player, cost: number, atTime: number?): boolean
	if cost <= 0 or cost ~= cost then
		return false
	end
	local entry = EnergyService.ensure(player)
	if entry.Current < cost then
		return false
	end
	entry.Current = clampEnergy(entry.Current - cost)
	entry.LastSpentAt = if atTime ~= nil then atTime else now()
	notify(player, entry)
	return true
end

-- 대시 1회: 에너지 25를 소모합니다. (실제 이동은 MovementService가 처리)
function EnergyService.canDash(player: Player): boolean
	return EnergyService.canSpend(player, Config.Energy.DashCost)
end

function EnergyService.spendDash(player: Player, atTime: number?): boolean
	return EnergyService.spend(player, Config.Energy.DashCost, atTime)
end

-- ────────────────────────────────────────────────────────────────
-- 실드 (3단계)
-- ────────────────────────────────────────────────────────────────

-- 실드 남은 유지 시간(초). 비활성이면 0.
function EnergyService.getShieldRemaining(player: Player, atTime: number?): number
	local entry: Types.EnergyEntry? = entries[player.UserId]
	if entry == nil or not entry.ShieldActive then
		return 0
	end
	local time = if atTime ~= nil then atTime else now()
	return math.max(0, entry.ShieldExpiresAt - time)
end

-- 실드 재사용 대기 남은 시간(초). 실드가 켜져 있는 동안에는 0(대신 활성 시간을 표시).
function EnergyService.getShieldCooldownRemaining(player: Player, atTime: number?): number
	local entry: Types.EnergyEntry? = entries[player.UserId]
	if entry == nil then
		return 0
	end
	local time = if atTime ~= nil then atTime else now()
	if entry.ShieldActive and time < entry.ShieldExpiresAt then
		return 0
	end
	return math.max(0, entry.ShieldCooldownUntil - time)
end

function EnergyService.isShieldActive(player: Player, atTime: number?): boolean
	local entry: Types.EnergyEntry? = entries[player.UserId]
	if entry == nil or not entry.ShieldActive then
		return false
	end
	local time = if atTime ~= nil then atTime else now()
	return time < entry.ShieldExpiresAt
end

-- 3단계: 공격 차단 판정. 실드가 활성 중이면 true(= 이 공격은 막힘, 피해 0).
function EnergyService.tryBlockHit(player: Player, atTime: number?): boolean
	return EnergyService.isShieldActive(player, atTime)
end

-- 실드를 지금 켤 수 있는지(변경 없음): 활성 아님 + 재사용 대기 아님 + 에너지 ≥ 40.
function EnergyService.canActivateShield(player: Player, atTime: number?): boolean
	local time = if atTime ~= nil then atTime else now()
	if EnergyService.isShieldActive(player, time) then
		return false
	end
	local entry = EnergyService.ensure(player)
	if time < entry.ShieldCooldownUntil then
		return false
	end
	return EnergyService.canSpend(player, Config.Energy.ShieldCost)
end

-- 실드 요청(서버 검증 전체). 반환: (성공 여부, 응답 코드)
--   1) 토큰 버킷(초당 20회)   2) 캐릭터·생존   3) 중복 실드(ALREADY_SHIELDED)
--   4) 재사용 대기(ON_COOLDOWN)   5) 에너지 ≥ 40(NOT_ENOUGH_ENERGY)   6) 40 차감 + 활성
function EnergyService.requestShield(player: Player, atTime: number?): (boolean, string)
	local time = if atTime ~= nil then atTime else now()
	local entry = EnergyService.ensure(player)

	-- 1) 요청 속도 제한
	if not consumeToken(entry, time) then
		return false, Constants.Errors.RateLimited
	end

	-- 2) 캐릭터 · 생존
	local character, humanoid, _ = getCharacterParts(player)
	if character == nil or humanoid == nil then
		return false, Constants.Errors.NoCharacter
	end
	if humanoid.Health <= 0 then
		return false, Constants.Errors.Dead
	end

	-- 3) 중복 실드 (만료 시각이 지난 잔여 표시는 먼저 정리)
	if EnergyService.isShieldActive(player, time) then
		return false, Constants.Errors.AlreadyShielded
	end
	clearExpiredShieldFlag(player, entry)

	-- 4) 재사용 대기 (실드 종료 + ShieldCooldownSeconds)
	if time < entry.ShieldCooldownUntil then
		return false, Constants.Errors.OnCooldown
	end

	-- 5) 에너지 40 확인 + 차감 + 활성
	if not EnergyService.canSpend(player, Config.Energy.ShieldCost) then
		return false, Constants.Errors.NotEnoughEnergy
	end
	if not beginShield(player, entry, time) then
		return false, Constants.Errors.NotEnoughEnergy
	end
	return true, Constants.Errors.Accepted
end

-- 낮은 수준의 실드 활성화(중복·에너지만 확인 · 재사용 대기·속도 제한 없음).
-- 클라이언트 요청은 반드시 requestShield를 쓰세요. (기존 1단계 API 호환 유지)
function EnergyService.activateShield(player: Player, atTime: number?): boolean
	local time = if atTime ~= nil then atTime else now()
	local entry = EnergyService.ensure(player)
	if EnergyService.isShieldActive(player, time) then
		return false
	end
	clearExpiredShieldFlag(player, entry)
	if not EnergyService.canSpend(player, Config.Energy.ShieldCost) then
		return false
	end
	return beginShield(player, entry, time)
end

-- 실드를 강제로 끕니다(사망·캐릭터 제거·라운드 종료 등).
-- 중간에 꺼진 경우 재사용 대기는 그 시점부터 다시 ShieldCooldownSeconds만큼 시작됩니다.
function EnergyService.deactivateShield(player: Player, atTime: number?): ()
	local entry: Types.EnergyEntry? = entries[player.UserId]
	if entry == nil or not entry.ShieldActive then
		return
	end
	local time = if atTime ~= nil then atTime else now()
	if time < entry.ShieldExpiresAt then
		entry.ShieldCooldownUntil = time + Config.Energy.ShieldCooldownSeconds
	end
	entry.ShieldActive = false
	entry.ShieldExpiresAt = 0
	notifyShieldVisual(player, false)
	notify(player, entry)
end

-- ────────────────────────────────────────────────────────────────
-- 충전 구역 상태 (3단계)
-- ────────────────────────────────────────────────────────────────

-- 플레이어가 지금 들어 있는 충전 구역을 기록합니다(nil이면 구역 밖).
-- init.server Heartbeat가 매 프레임 MapService.findEnergyZone(rootPart.Position) 결과를 넘깁니다.
function EnergyService.setChargingZone(player: Player, zone: Types.EnergyZoneSpec?): ()
	local entry = EnergyService.ensure(player)
	if zone == nil then
		entry.ChargingZoneLabel = nil
		entry.ChargingZoneName = nil
		entry.ZoneRegenPerSecond = 0
		return
	end
	entry.ChargingZoneLabel = zone.Label
	entry.ChargingZoneName = zone.DisplayName
	entry.ZoneRegenPerSecond = zone.RegenPerSecond
end

function EnergyService.getChargingZoneLabel(player: Player): string?
	local entry: Types.EnergyEntry? = entries[player.UserId]
	if entry == nil then
		return nil
	end
	return entry.ChargingZoneLabel
end

-- ────────────────────────────────────────────────────────────────
-- 서버 주기 루프(Heartbeat) 자동 충전 갱신
-- ────────────────────────────────────────────────────────────────

--   · 실드 유지 시간이 끝났으면 실드를 끄고 시각 효과 해제 리스너(false) + 상태 알림.
--   · 마지막 소모(대시·실드) 후 AutoRegenDelaySeconds(2.5초)가 지났으면 AutoRegenPerSecond(10/s) 회복.
--     지연 경계를 넘는 프레임에서는 지연이 끝난 뒤의 시간만큼만 회복합니다(부분 회복).
--   · inZone이면 구역의 추가 회복량(zoneRegenPerSecond, 없으면 Config.Energy.ZoneRegenPerSecond)을 합산.
--     구역 밖으로 나가면 inZone = false로 불리는 순간부터 기본 10/s만 적용됩니다(추가 회복 즉시 중단).
--   · 최대 100에서 자릅니다(clampEnergy).
--   · 알림은 실드 상태나 표시 반올림(정수) 에너지가 바뀔 때만 보냅니다.
-- 반환: 갱신된 상태(플레이어 표가 없으면 nil).
function EnergyService.update(player: Player, deltaSeconds: number, inZone: boolean, zoneRegenPerSecond: number?, atTime: number?): Types.EnergyEntry?
	local entry: Types.EnergyEntry? = entries[player.UserId]
	if entry == nil then
		return nil
	end
	if deltaSeconds <= 0 or deltaSeconds ~= deltaSeconds then
		return entry
	end

	local time = if atTime ~= nil then atTime else now()
	local notifyNeeded = false
	local shieldEnded = false

	if entry.ShieldActive and time >= entry.ShieldExpiresAt then
		entry.ShieldActive = false
		entry.ShieldExpiresAt = 0
		-- ShieldCooldownUntil은 beginShield에서 "만료 시각 + 2.5초"로 이미 계산해 두었습니다.
		shieldEnded = true
		notifyNeeded = true
	end

	entry.Max = Config.Energy.Max
	local appliedRate = 0
	local regenStartAt = entry.LastSpentAt + Config.Energy.AutoRegenDelaySeconds
	if entry.Current < entry.Max and time > regenStartAt then
		-- 이번 프레임 중 지연이 끝난 뒤의 시간만큼만 회복합니다.
		local effectiveDelta = math.min(deltaSeconds, time - regenStartAt)
		local rate = Config.Energy.AutoRegenPerSecond
		if inZone then
			rate += if zoneRegenPerSecond ~= nil then zoneRegenPerSecond else Config.Energy.ZoneRegenPerSecond
		end
		if rate > 0 and effectiveDelta > 0 then
			local before = math.floor(entry.Current + 0.5)
			entry.Current = clampEnergy(entry.Current + rate * effectiveDelta)
			appliedRate = rate
			if math.floor(entry.Current + 0.5) ~= before then
				notifyNeeded = true
			end
		end
	end
	entry.LastRegenRate = appliedRate

	if shieldEnded then
		notifyShieldVisual(player, false)
	end
	if notifyNeeded then
		notify(player, entry)
	end
	return entry
end

-- 부활 시 에너지·실드·충전 구역 상태를 초기화합니다.
function EnergyService.resetForRespawn(player: Player): ()
	local entry = EnergyService.ensure(player)
	local wasShieldActive = entry.ShieldActive
	entry.Current = clampEnergy(Config.Energy.DeathResetTo)
	entry.ShieldActive = false
	entry.ShieldExpiresAt = 0
	entry.ShieldCooldownUntil = 0
	entry.LastSpentAt = 0
	entry.Tokens = Constants.Limits.ActionBurstCapacity
	entry.LastRefillAt = now()
	entry.ChargingZoneLabel = nil
	entry.ChargingZoneName = nil
	entry.ZoneRegenPerSecond = 0
	entry.LastRegenRate = 0
	if wasShieldActive then
		notifyShieldVisual(player, false)
	end
	notify(player, entry)
end

-- 퇴장 시 메모리에서 제거합니다. 실드가 켜져 있었다면 시각 효과 해제 리스너(false)를 먼저 부릅니다.
function EnergyService.remove(player: Player): ()
	local entry: Types.EnergyEntry? = entries[player.UserId]
	if entry ~= nil and entry.ShieldActive then
		entry.ShieldActive = false
		entry.ShieldExpiresAt = 0
		notifyShieldVisual(player, false)
	end
	entries[player.UserId] = nil
end

return EnergyService
