--!strict
--[[
	PULSE · EnergyService (Server / ServerScriptService.PulseServer.EnergyService)
	────────────────────────────────────────────────────────────────────────
	펄스 에너지(최대 100 · 대시 25 · 실드 40 · 자동 충전 · 충전 구역)의
	"서버 권위" 관리 뼈대입니다.

	1단계에서 하는 일
	  · 플레이어별 에너지/실드 상태 표를 서버 메모리에 만들고 관리합니다.
	  · 소모(spend / spendDash / activateShield)와 자동 충전 계산(update)을
	    Config.Energy 수치 그대로 수행합니다.
	  · 값이 바뀌면 setNotifier로 등록한 함수(서버 부트스트랩이 RemoteEvent 전송을 연결)를 부릅니다.

	2단계에서 붙인 것
	  · init.server.luau의 Heartbeat 루프가 매 프레임 update()를 호출해
	    대시(25) 소모 후 2.5초 지연 뒤 10/s로 실제 자동 충전을 돌립니다.
	  · MovementService가 대시 시 spendDash로 에너지 25를 차감합니다(서버 검증 통과 후에만).
	  · 자동 충전(update)은 소수점이 바뀔 때마다 매 프레임 알림을 보내지 않고,
	    표시 반올림 값이나 실드 상태가 바뀔 때만 알림을 보냅니다(RemoteEvent 폭주 방지).
	  · 테스트/재현을 위해 소모·충전 함수가 선택적 atTime(기준 시각)을 받을 수 있습니다.

	2단계에서도 하지 않는 일 (3~4단계)
	  · 실드 데미지 규칙·충전 구역 실제 맵 파트 연동(GRID 본구현)
	  · 클라이언트 요청 검증·속도 제한 (init.server · MovementService에서 연결)

	원칙
	  · 클라이언트는 에너지를 직접 바꿀 수 없습니다. 모든 변경은 서버의 이 모듈을 통해서만 일어납니다.
	  · 에너지는 항상 Config.Energy.Min ~ Max 범위로 잘라(clamp) 저장합니다.
	  · 시간은 os.clock() 기준(초)이며, 테스트/재현을 위해 인자로 받는 곳도 있습니다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Types = require(ReplicatedStorage.PulseShared.Types)

local EnergyService = {}

-- 서버 부트스트랩이 RemoteEvent로 상태를 보내도록 연결하는 알림 함수
export type Notifier = (player: Player, entry: Types.EnergyEntry) -> ()

local entries: { [number]: Types.EnergyEntry } = {}
local notifier: Notifier? = nil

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

local function notify(player: Player, entry: Types.EnergyEntry): ()
	local currentNotifier = notifier
	if currentNotifier ~= nil then
		local ok, err = pcall(currentNotifier, player, entry)
		if not ok then
			warn("[PulseServer] EnergyService 알림 오류: " .. tostring(err))
		end
	end
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API
-- ────────────────────────────────────────────────────────────────

function EnergyService.init(): ()
	entries = {}
	notifier = nil
	local energy = Config.Energy
	print(
		"[PulseServer] EnergyService 초기화 — 최대 "
			.. tostring(energy.Max)
			.. ", 대시 "
			.. tostring(energy.DashCost)
			.. ", 실드 "
			.. tostring(energy.ShieldCost)
			.. ", 자동 충전 "
			.. tostring(energy.AutoRegenPerSecond)
			.. "/s"
	)
end

-- 알림 함수를 등록합니다. nil을 넘기면 해제합니다.
function EnergyService.setNotifier(newNotifier: Notifier?): ()
	notifier = newNotifier
end

-- 플레이어의 에너지 표를 가져오고, 없으면 최대치로 새로 만듭니다.
function EnergyService.ensure(player: Player): Types.EnergyEntry
	local existing: Types.EnergyEntry? = entries[player.UserId]
	if existing ~= nil then
		return existing
	end
	local entry: Types.EnergyEntry = {
		Current = Config.Energy.Max,
		Max = Config.Energy.Max,
		LastSpentAt = 0,
		ShieldActive = false,
		ShieldExpiresAt = 0,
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

-- 값을 직접 지정합니다(부활·관리자 보정 등). 범위를 벗어나면 잘라서 저장합니다.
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

-- 실드: 에너지 40을 소모하고 ShieldDurationSeconds 동안 유지됩니다.
function EnergyService.canActivateShield(player: Player): boolean
	if EnergyService.isShieldActive(player) then
		return false
	end
	return EnergyService.canSpend(player, Config.Energy.ShieldCost)
end

function EnergyService.activateShield(player: Player, atTime: number?): boolean
	local entry = EnergyService.ensure(player)
	if EnergyService.isShieldActive(player) then
		return false
	end
	if not EnergyService.spend(player, Config.Energy.ShieldCost, atTime) then
		return false
	end
	entry.ShieldActive = true
	entry.ShieldExpiresAt = now() + Config.Energy.ShieldDurationSeconds
	notify(player, entry)
	return true
end

function EnergyService.isShieldActive(player: Player, atTime: number?): boolean
	local entry: Types.EnergyEntry? = entries[player.UserId]
	if entry == nil or not entry.ShieldActive then
		return false
	end
	local time = if atTime ~= nil then atTime else now()
	return time < entry.ShieldExpiresAt
end

-- 실드를 강제로 끕니다(피격·사망·라운드 종료 등에서 사용 예정).
function EnergyService.deactivateShield(player: Player): ()
	local entry: Types.EnergyEntry? = entries[player.UserId]
	if entry == nil or not entry.ShieldActive then
		return
	end
	entry.ShieldActive = false
	entry.ShieldExpiresAt = 0
	notify(player, entry)
end

-- 서버 주기 루프(Heartbeat)가 부르는 자동 충전 갱신.
--   · 실드 유지 시간이 끝났으면 실드를 끕니다.
--   · 마지막 소모 후 AutoRegenDelaySeconds(2.5초)가 지났으면 AutoRegenPerSecond(10/s)만큼 회복합니다.
--     지연 경계를 넘는 프레임에서는 지연이 끝난 뒤의 시간만큼만 회복합니다(부분 회복).
--   · inZone이면 구역의 추가 회복량(zoneRegenPerSecond, 없으면 Config.Energy.ZoneRegenPerSecond)을 더합니다.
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

	if entry.ShieldActive and time >= entry.ShieldExpiresAt then
		entry.ShieldActive = false
		entry.ShieldExpiresAt = 0
		notifyNeeded = true
	end

	entry.Max = Config.Energy.Max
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
			if math.floor(entry.Current + 0.5) ~= before then
				notifyNeeded = true
			end
		end
	end

	if notifyNeeded then
		notify(player, entry)
	end
	return entry
end

-- 부활 시 에너지·실드를 초기화합니다.
function EnergyService.resetForRespawn(player: Player): ()
	local entry = EnergyService.ensure(player)
	entry.Current = clampEnergy(Config.Energy.DeathResetTo)
	entry.ShieldActive = false
	entry.ShieldExpiresAt = 0
	entry.LastSpentAt = 0
	notify(player, entry)
end

-- 퇴장 시 메모리에서 제거합니다.
function EnergyService.remove(player: Player): ()
	entries[player.UserId] = nil
end

return EnergyService
