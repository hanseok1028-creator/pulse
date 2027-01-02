--!strict
--[[
	PULSE · CombatService (Server / ServerScriptService.PulseServer.CombatService)
	────────────────────────────────────────────────────────────────────────
	4단계: 무기 3종(BLASTER · RAPID · CHARGER)의 "서버 권위" 발사·명중·피해·처치 판정과
	무기 교체(SwitchWeapon) · CHARGER 서버 충전(ChargeStart/ChargeEnd)을 담당합니다.

	발사(Fire) 검증 순서 (requestFire)
	  1) 토큰 버킷 속도 제한(초당 Constants.Limits.ActionRefillPerSecond) — 연속 요청 폭주 차단
	  2) 캐릭터 · Humanoid · HumanoidRootPart 존재 여부 (NO_CHARACTER)
	  3) 생존(Humanoid.Health > 0) (DEAD)
	  4) 매치 진행 중(MatchService Phase = InProgress) (NOT_IN_MATCH)
	  5) 무기별 쿨다운(Config.Weapons[weapon].CooldownSeconds — 서버 시각) (ON_COOLDOWN)
	  6) 방향 벡터 검증: NaN/Inf/0/과대 길이 거부, 단위 벡터로 정규화 (INVALID_DIRECTION)
	  7) 에너지 검증(무기별 EnergyCost — 부족 시 NOT_ENOUGH_ENERGY, 차감 없음)
	  8) CHARGER 충전 비율: 서버가 ChargeStart 때 기록한 시각과 지금 시각의 차이로만 계산
	     → 클라이언트가 charge=1.0 같은 값을 보내도 무시(그런 payload 키는 ActionService가 먼저 거부)
	  9) 에너지 차감 + 쿨다운 시작 + 충전 상태 정리(이동 배율 원복)
	 10) 서버 결정적 확산(computeSpreadDirection — 무기 SpreadDegrees 만큼 좌우/상하 오프셋)
	 11) 벽/장애물 레이캐스트: 발사 원점 → 조준 방향으로 무기 Range만큼 Workspace:Raycast
	     (자기 캐릭터를 포함한 모든 캐릭터는 제외 · RespectCanCollide=true로 충전 구역 파트·
	      CanCollide=false 실드 구체 등은 비충돌). 벽이 플레이어보다 먼저 맞으면 피해 없음!
	 12) 대상 탐색: 조준선에서 Config.Combat.TargetHitRadius 안에 있는 다른 생존 플레이어 중
	     가장 가까운 사람 1명 (본인 UserId 제외 · 사망·캐릭터 없음 제외)
	 13) validateHit: 실드 활성 중이면 피해 0 · blocked = true · SHIELD_BLOCKED,
	     아니면 TakeDamage(damage) + ScoreService 기록(명중·피해량·처치·사망·점수·연속 처치)
	 14) CombatFeedback 전송: 공격자 히트마커/차단(role="attacker") · 피격자 피해(role="victim") ·
	     실드 방어 성공(role="defender") · 처치 방송(Eliminated)

	CHARGER 충전 (ChargeStart → Fire)
	  · requestChargeStart: 서버가 ChargeStartedAt = 지금 시각을 기록하고, 충전 중 이동 속도를
	    MovementService.setMoveSpeedMultiplier(player, ChargeMoveMultiplier)로 낮춥니다.
	  · requestFire: (지금 시각 - ChargeStartedAt) / ChargeTimeSeconds 를 0~1로 클램프해
	    MinDamage → Damage 곡선(ChargeCurveExponent)으로 실제 피해량과 충전 단계(0~3)를 계산합니다.
	  · 무기 교체(SwitchWeapon) · 사망 · 퇴장 · 대시 · 충전 취소(ChargeCancel) 시 충전 상태를 정리합니다.

	무기 교체 (SwitchWeapon)
	  · Config.WeaponOrder에 있는 "BLASTER" | "RAPID" | "CHARGER"만 허용(그 외 INVALID_WEAPON).
	  · 무기별 쿨다운을 따로 기억해 교체로 쿨다운을 우회할 수 없고, 교체 자체에도
	    Config.Combat.SwitchCooldownSeconds(0.2초) 재사용 대기를 둡니다.

	5단계 팀킬 방지
	  · 대상 탐색(findTarget)에서 같은 팀(areTeammates)은 제외합니다.
	  · 사선에 아군이 먼저 걸리면 requestFire가 FriendlyFire로 요청 자체를 거부합니다(에너지 미소모 · 피해 0).
	  · validateHit도 같은 팀이면 (false, 0, FriendlyFire, false) — 팀전에서만 적용, 개인전·연습장은 팀이 없습니다.
	  · 5단계 resetForMatch: 경기 준비 때 무기(기본 무기)·충전·쿨다운·토큰을 초기화합니다.

	보안 원칙
	  · 클라이언트는 "어느 방향으로 쏘겠다"는 의도만 보냅니다. 피해량·명중·충전 비율·에너지는
	    서버가 설정(Config)과 서버 시각으로만 계산합니다.
	  · 검증 실패는 항상 Constants.Errors 코드로 돌려줍니다.
]]--

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Types = require(ReplicatedStorage.PulseShared.Types)

local EnergyService = require(script.Parent.EnergyService)
local MatchService = require(script.Parent.MatchService)
local MovementService = require(script.Parent.MovementService)
local ScoreService = require(script.Parent.ScoreService)

local CombatService = {}

export type RaycastHit = {
	Distance: number,
	Position: Vector3?,
	Normal: Vector3?,
	Instance: Instance?,
}

-- (origin, 단위 방향, 최대 거리, 제외할 인스턴스 목록) → 맞은 곳 또는 nil
export type RaycastProvider = (origin: Vector3, direction: Vector3, maxDistance: number, exclude: { Instance }) -> RaycastHit?

-- 서버 → 클라이언트 피드백 전달 함수(init.server가 RemoteEvent 전송을 연결)
export type FeedbackListener = (player: Player, feedback: Types.CombatFeedback) -> ()
export type BroadcastListener = (feedback: Types.CombatFeedback) -> ()
export type Notifier = (player: Player) -> ()

-- requestFire가 돌려주는 판정 결과(성공 시)
export type FireInfo = {
	weaponId: string,
	hit: boolean,
	targetUserId: number?,
	damage: number,
	blocked: boolean,
	killed: boolean,
	chargeRatio: number,
	chargeStage: number,
	direction: Vector3,
	distance: number,
}

type Entry = {
	Player: Player,
	WeaponId: string,
	NextFireAt: { [string]: number }, -- 무기별 발사 쿨다운 종료 시각(교체로 우회 불가)
	NextSwitchAt: number,
	Charging: boolean,
	ChargeStartedAt: number,
	ChargeWeaponId: string?,
	Tokens: number,
	LastRefillAt: number,
	ShotCount: number,
}

local entries: { [number]: Entry } = {}
local feedbackListener: FeedbackListener? = nil
local broadcastListener: BroadcastListener? = nil
local notifier: Notifier? = nil
local raycastProvider: RaycastProvider? = nil
local spreadEnabled: boolean = Config.Combat.SpreadEnabled

-- 이보다 짧은 방향 벡터는 "0 벡터"로 보고 거부합니다(대시와 동일한 기준).
local MIN_AIM_LENGTH = 0.05
-- 확산 오프셋을 대각(좌우+상하)으로 적용할 때 각 축의 크기를 1/√2로 줄여 전체 각을 SpreadDegrees 안에 둡니다.
local SPREAD_DIAGONAL_SCALE = 0.7071067811865476

-- ────────────────────────────────────────────────────────────────
-- 내부 도우미
-- ────────────────────────────────────────────────────────────────

local function now(): number
	return os.clock()
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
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

local function isAlive(player: Player): boolean
	local _, humanoid = getCharacterParts(player)
	return humanoid ~= nil and humanoid.Health > 0
end

local function isMatchInProgress(): boolean
	return MatchService.getPhase() == Constants.MatchPhase.InProgress
end

local function notify(player: Player): ()
	local current = notifier
	if current == nil then
		return
	end
	local ok, err = pcall(current, player)
	if not ok then
		warn("[PulseServer] CombatService 알림 오류: " .. tostring(err))
	end
end

local function sendFeedback(player: Player, feedback: Types.CombatFeedback): ()
	local listener = feedbackListener
	if listener == nil then
		return
	end
	local ok, err = pcall(listener, player, feedback)
	if not ok then
		warn("[PulseServer] CombatService 피드백 오류: " .. tostring(err))
	end
end

local function broadcastFeedback(feedback: Types.CombatFeedback): ()
	local listener = broadcastListener
	if listener == nil then
		return
	end
	local ok, err = pcall(listener, feedback)
	if not ok then
		warn("[PulseServer] CombatService 방송 피드백 오류: " .. tostring(err))
	end
end

local function ensureEntry(player: Player, time: number): Entry
	local existing: Entry? = entries[player.UserId]
	if existing ~= nil then
		existing.Player = player
		return existing
	end
	local entry: Entry = {
		Player = player,
		WeaponId = Config.DefaultWeapon,
		NextFireAt = {},
		NextSwitchAt = 0,
		Charging = false,
		ChargeStartedAt = 0,
		ChargeWeaponId = nil,
		Tokens = Constants.Limits.ActionBurstCapacity,
		LastRefillAt = time,
		ShotCount = 0,
	}
	entries[player.UserId] = entry
	return entry
end

-- 토큰 버킷: 1초에 ActionRefillPerSecond개가 차오르고 최대 ActionBurstCapacity개까지 쌓입니다.
local function consumeToken(entry: Entry, time: number): boolean
	local capacity = Constants.Limits.ActionBurstCapacity
	local refillPerSecond = Constants.Limits.ActionRefillPerSecond
	local elapsed = time - entry.LastRefillAt
	if elapsed > 0 then
		entry.Tokens = math.min(capacity, entry.Tokens + elapsed * refillPerSecond)
		entry.LastRefillAt = time
	elseif elapsed < 0 then
		entry.LastRefillAt = time
	end
	if entry.Tokens < 1 then
		return false
	end
	entry.Tokens -= 1
	return true
end

-- 충전 상태를 지우고 이동 속도 배율을 1로 되돌립니다(알림은 호출부에서).
local function clearChargeState(player: Player, entry: Entry): boolean
	if not entry.Charging then
		return false
	end
	entry.Charging = false
	entry.ChargeStartedAt = 0
	entry.ChargeWeaponId = nil
	MovementService.setMoveSpeedMultiplier(player, 1)
	return true
end

-- 결정적 확산용 -1~1 값 (같은 seed → 항상 같은 값 → 서버·테스트 검증 가능)
local function spreadUnit(seed: number): number
	local x = math.sin(seed * 12.9898 + 78.233) * 43758.5453
	local fraction = x - math.floor(x)
	return fraction * 2 - 1
end

local function defaultRaycast(origin: Vector3, direction: Vector3, maxDistance: number, exclude: { Instance }): RaycastHit?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	params.RespectCanCollide = true
	local result = Workspace:Raycast(origin, direction * maxDistance, params)
	if result == nil then
		return nil
	end
	return {
		Distance = result.Distance,
		Position = result.Position,
		Normal = result.Normal,
		Instance = result.Instance,
	}
end

-- 벽/장애물 레이캐스트. 실패(오류)하면 벽에 막힌 것으로 보고 피해를 막습니다(안전 우선).
local function castObstacle(origin: Vector3, direction: Vector3, maxDistance: number, exclude: { Instance }): RaycastHit?
	local provider = raycastProvider
	local ok, result = pcall(function()
		if provider ~= nil then
			return provider(origin, direction, maxDistance, exclude)
		end
		return defaultRaycast(origin, direction, maxDistance, exclude)
	end)
	if not ok then
		warn("[PulseServer] CombatService 레이캐스트 실패 — 피해를 막습니다: " .. tostring(result))
		return { Distance = 0 }
	end
	return result :: RaycastHit?
end

-- 레이캐스트에서 제외할 캐릭터들(공격자 포함 — 플레이어 판정은 findTarget이 기하학적으로 따로 합니다)
local function collectCharacterExclude(): { Instance }
	local list: { Instance } = {}
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if character ~= nil then
			table.insert(list, character)
		end
	end
	return list
end

-- 조준선에서 가장 가까운 "다른 생존 플레이어(적)" 1명 찾기.
-- 5단계: 같은 팀(아군)은 대상 탐색에서 제외하고, 사선에 걸린 가장 가까운 아군 거리(teammateAlong)를 따로 돌려줍니다.
-- 반환: (적 대상, 조준선 위 거리, 대상 루트 위치, 사선에 걸린 가장 가까운 아군 거리 또는 nil)
local function findTarget(
	origin: Vector3,
	direction: Vector3,
	maxDistance: number,
	attacker: Player
): (Player?, number?, Vector3?, number?)
	local bestPlayer: Player? = nil
	local bestAlong = math.huge
	local bestPosition: Vector3? = nil
	local teammateAlong: number? = nil
	local hitRadius = Config.Combat.TargetHitRadius
	local attackerUserId = attacker.UserId

	for _, other in Players:GetPlayers() do
		if other.UserId ~= attackerUserId then
			local character = other.Character
			if character ~= nil then
				local otherHumanoid = character:FindFirstChildOfClass("Humanoid")
				local otherRoot = character:FindFirstChild("HumanoidRootPart")
				if
					otherHumanoid ~= nil
					and otherHumanoid.Health > 0
					and otherRoot ~= nil
					and otherRoot:IsA("BasePart")
				then
					local rootPosition = (otherRoot :: BasePart).Position
					local toTarget = rootPosition - origin
					local along = toTarget:Dot(direction)
					if along >= 0 and along <= maxDistance then
						local perpendicular = (toTarget - direction * along).Magnitude
						if perpendicular <= hitRadius then
							if MatchService.isFriendlyFireBlocked(attacker, other) then
								if teammateAlong == nil or along < teammateAlong then
									teammateAlong = along
								end
							elseif along < bestAlong then
								bestPlayer = other
								bestAlong = along
								bestPosition = rootPosition
							end
						end
					end
				end
			end
		end
	end

	if bestPlayer == nil then
		return nil, nil, nil, teammateAlong
	end
	return bestPlayer, bestAlong, bestPosition, teammateAlong
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 초기화 · 리스너 · 테스트용 주입
-- ────────────────────────────────────────────────────────────────

function CombatService.init(): ()
	entries = {}
	feedbackListener = nil
	broadcastListener = nil
	notifier = nil
	raycastProvider = nil
	spreadEnabled = Config.Combat.SpreadEnabled
	print(
		"[PulseServer] CombatService 초기화 — 무기 "
			.. tostring(#Config.WeaponOrder)
			.. "종("
			.. table.concat(Config.WeaponOrder, ", ")
			.. "), 서버 발사 판정(토큰 버킷 · 무기별 쿨다운 · 방향 검증 · 벡터 레이캐스트 · 실드 연동 · "
			.. "CHARGER 서버 충전 · 처치/점수 연동) 준비 완료"
	)
end

-- 피드백(공격자·방어자·피격자 개인 알림) 전달 함수 등록
function CombatService.setFeedbackListener(listener: FeedbackListener?): ()
	feedbackListener = listener
end

-- 전체 방송(처치 알림 등) 전달 함수 등록
function CombatService.setBroadcastListener(listener: BroadcastListener?): ()
	broadcastListener = listener
end

-- 무기 교체·충전 상태가 바뀔 때 클라이언트 상태 갱신을 부르는 알림 함수 등록
function CombatService.setNotifier(newNotifier: Notifier?): ()
	notifier = newNotifier
end

-- 테스트용: 벽 검사에 쓸 Raycast 함수 주입. nil이면 기본 Workspace:Raycast.
function CombatService.setRaycastProvider(provider: RaycastProvider?): ()
	raycastProvider = provider
end

-- 테스트용: 확산 적용 여부. 실제 게임에서는 Config.Combat.SpreadEnabled(true).
function CombatService.setSpreadEnabled(enabled: boolean): ()
	spreadEnabled = enabled
end

function CombatService.isSpreadEnabled(): boolean
	return spreadEnabled
end

-- ────────────────────────────────────────────────────────────────
-- 순수 계산 함수 (테스트·검증용)
-- ────────────────────────────────────────────────────────────────

function CombatService.clampChargeRatio(ratio: number): number
	if type(ratio) ~= "number" or ratio ~= ratio then
		return 0
	end
	return math.clamp(ratio, 0, 1)
end

-- CHARGER 충전 피해량: MinDamage + (Damage - MinDamage) × ratio^ChargeCurveExponent (소수 첫째 자리)
function CombatService.computeChargeDamage(spec: Types.WeaponSpec, ratio: number): number
	if spec.ChargeTimeSeconds <= 0 then
		return spec.Damage
	end
	local clamped = CombatService.clampChargeRatio(ratio)
	local scaled = spec.MinDamage + (spec.Damage - spec.MinDamage) * (clamped ^ spec.ChargeCurveExponent)
	return math.floor(scaled * 10 + 0.5) / 10
end

-- 충전 단계: 0(미충전) · 1(1단계) · 2(2단계) · 3(완충)
function CombatService.getChargeStage(ratio: number): number
	local clamped = CombatService.clampChargeRatio(ratio)
	if clamped >= Config.Combat.FullChargeRatio then
		return 3
	end
	if clamped >= Config.Combat.ChargeStage2Ratio then
		return 2
	end
	if clamped >= Config.Combat.ChargeStage1Ratio then
		return 1
	end
	return 0
end

-- 방향 표({X,Y,Z} 또는 nil)를 검증해 단위 벡터로 정규화합니다.
-- nil이면 fallbackLook(캐릭터 정면)을 사용합니다.
-- 반환: (단위 방향 또는 nil, 응답 코드)
function CombatService.sanitizeDirection(direction: any, fallbackLook: Vector3?): (Vector3?, string)
	local x: any, y: any, z: any
	if direction == nil then
		if fallbackLook == nil then
			return nil, Constants.Errors.InvalidDirection
		end
		x, y, z = fallbackLook.X, fallbackLook.Y, fallbackLook.Z
	elseif type(direction) == "table" then
		x, y, z = direction.X, direction.Y, direction.Z
	else
		return nil, Constants.Errors.InvalidDirection
	end

	if not (isFiniteNumber(x) and isFiniteNumber(y) and isFiniteNumber(z)) then
		return nil, Constants.Errors.InvalidDirection
	end

	local maxLength = Config.Combat.MaxAimMagnitude
	local magnitudeSq = x * x + y * y + z * z
	if magnitudeSq < MIN_AIM_LENGTH * MIN_AIM_LENGTH then
		return nil, Constants.Errors.InvalidDirection -- 0에 가까운 벡터
	end
	if magnitudeSq > maxLength * maxLength then
		return nil, Constants.Errors.InvalidDirection -- 과대 길이
	end
	local magnitude = math.sqrt(magnitudeSq)
	return Vector3.new(x / magnitude, y / magnitude, z / magnitude), Constants.Errors.Ok
end

-- 서버 결정적 확산: 단위 방향을 SpreadDegrees 안에서 좌우(seedA)·상하(seedB)로 살짝 기울입니다.
function CombatService.computeSpreadDirection(direction: Vector3, spreadDegrees: number, seedA: number, seedB: number): Vector3
	if type(spreadDegrees) ~= "number" or spreadDegrees <= 0 then
		return direction
	end
	local maxRadians = math.rad(spreadDegrees)
	local yaw = maxRadians * SPREAD_DIAGONAL_SCALE * spreadUnit(seedA)
	local pitch = maxRadians * SPREAD_DIAGONAL_SCALE * spreadUnit(seedB)
	local upRef = if math.abs(direction.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	local right = direction:Cross(upRef).Unit
	local up = right:Cross(direction).Unit
	local tilted = direction + right * math.tan(yaw) + up * math.tan(pitch)
	return tilted.Unit
end

-- ────────────────────────────────────────────────────────────────
-- 상태 조회
-- ────────────────────────────────────────────────────────────────

function CombatService.ensure(player: Player): ()
	ensureEntry(player, now())
end

-- (조회·검증용) 플레이어의 전투 상태 표. 없으면 nil.
function CombatService.get(player: Player): Entry?
	local entry: Entry? = entries[player.UserId]
	return entry
end

function CombatService.onCharacterAdded(player: Player): ()
	local entry = ensureEntry(player, now())
	entry.Charging = false
	entry.ChargeStartedAt = 0
	entry.ChargeWeaponId = nil
	entry.NextFireAt = {}
	entry.NextSwitchAt = 0
	MovementService.setMoveSpeedMultiplier(player, 1)
	notify(player)
end

-- 5단계: 경기 준비(Starting) 때 무기·충전·쿨다운·토큰을 초기 상태로 되돌립니다(무기 초기화 = 기본 무기).
function CombatService.resetForMatch(player: Player): ()
	local entry = ensureEntry(player, now())
	if entry.Charging then
		clearChargeState(player, entry)
	end
	entry.WeaponId = Config.DefaultWeapon
	entry.NextFireAt = {}
	entry.NextSwitchAt = 0
	entry.Charging = false
	entry.ChargeStartedAt = 0
	entry.ChargeWeaponId = nil
	entry.Tokens = Constants.Limits.ActionBurstCapacity
	entry.LastRefillAt = now()
	entry.ShotCount = 0
	MovementService.setMoveSpeedMultiplier(player, 1)
	notify(player)
end

-- 퇴장 정리: 충전·쿨다운·토큰 상태를 모두 버리고 이동 배율을 되돌립니다.
function CombatService.remove(player: Player): ()
	local entry: Entry? = entries[player.UserId]
	if entry == nil then
		return
	end
	if entry.Charging then
		entry.Charging = false
		entry.ChargeStartedAt = 0
		entry.ChargeWeaponId = nil
		MovementService.setMoveSpeedMultiplier(player, 1)
	end
	entries[player.UserId] = nil
end

function CombatService.getWeaponId(player: Player): string
	local entry: Entry? = entries[player.UserId]
	if entry == nil then
		return Config.DefaultWeapon
	end
	return entry.WeaponId
end

function CombatService.isCharging(player: Player): boolean
	local entry: Entry? = entries[player.UserId]
	return entry ~= nil and entry.Charging
end

-- 서버가 기록한 충전 시작 시각 기준 충전 비율(0~1). 충전 중이 아니면 0.
function CombatService.getChargeRatio(player: Player, atTime: number?): number
	local entry: Entry? = entries[player.UserId]
	if entry == nil or not entry.Charging then
		return 0
	end
	local weaponId = entry.ChargeWeaponId or entry.WeaponId
	local spec = Config.getWeapon(weaponId)
	if spec == nil or spec.ChargeTimeSeconds <= 0 then
		return 0
	end
	local time = if atTime ~= nil then atTime else now()
	return CombatService.clampChargeRatio((time - entry.ChargeStartedAt) / spec.ChargeTimeSeconds)
end

-- 현재 장착 무기의 남은 쿨다운(초). weaponId를 주면 그 무기의 남은 쿨다운.
function CombatService.getCooldownRemaining(player: Player, atTime: number?, weaponId: string?): number
	local entry: Entry? = entries[player.UserId]
	if entry == nil then
		return 0
	end
	local time = if atTime ~= nil then atTime else now()
	local id = if weaponId ~= nil then weaponId else entry.WeaponId
	local nextFire = entry.NextFireAt[id] or 0
	return math.max(0, nextFire - time)
end

-- 공격 상태 문자열: "charging" | "cooldown" | "noEnergy" | "ready" (HUD 표시용)
function CombatService.getAttackState(player: Player, atTime: number?): string
	local entry: Entry? = entries[player.UserId]
	if entry == nil then
		return "ready"
	end
	local time = if atTime ~= nil then atTime else now()
	if entry.Charging then
		return "charging"
	end
	local nextFire = entry.NextFireAt[entry.WeaponId] or 0
	if time < nextFire then
		return "cooldown"
	end
	local spec = Config.getWeapon(entry.WeaponId)
	if spec ~= nil and not EnergyService.canSpend(player, spec.EnergyCost) then
		return "noEnergy"
	end
	return "ready"
end

-- ────────────────────────────────────────────────────────────────
-- 기존 공개 API (1~3단계 호환 유지)
-- ────────────────────────────────────────────────────────────────

-- 무기 설정표를 돌려줍니다(없는 id면 nil).
function CombatService.getWeaponSpec(weaponId: string): Types.WeaponSpec?
	return Config.getWeapon(weaponId)
end

-- 무기 1발의 기본(최대) 피해량(없는 id면 nil).
function CombatService.getDamage(weaponId: string): number?
	local spec = Config.getWeapon(weaponId)
	if spec == nil then
		return nil
	end
	return spec.Damage
end

function CombatService.isPlayerAlive(player: Player): boolean
	return isAlive(player)
end

-- 발사 가능 여부만 검사합니다(에너지 소모 없음 · 기존 1~3단계 호환).
function CombatService.canFire(player: Player, weaponId: string): (boolean, string)
	local spec = Config.getWeapon(weaponId)
	if spec == nil then
		return false, Constants.Errors.InvalidWeapon
	end
	if not isMatchInProgress() then
		return false, Constants.Errors.NotInMatch
	end
	if not isAlive(player) then
		return false, Constants.Errors.Dead
	end
	if not EnergyService.canSpend(player, spec.EnergyCost) then
		return false, Constants.Errors.NotEnoughEnergy
	end
	return true, Constants.Errors.Ok
end

-- 1단계 호환용 간단 발사(방향·명중 판정 없음). 실제 게임 발사는 requestFire를 씁니다.
function CombatService.requestShot(player: Player, weaponId: string): (boolean, string)
	local canFireResult, code = CombatService.canFire(player, weaponId)
	if not canFireResult then
		return false, code
	end
	local spec = Config.getWeapon(weaponId)
	if spec == nil then
		return false, Constants.Errors.InvalidWeapon
	end
	if not EnergyService.spend(player, spec.EnergyCost) then
		return false, Constants.Errors.NotEnoughEnergy
	end
	return true, Constants.Errors.Accepted
end

-- 대시 요청: 실제 구현은 MovementService.requestDash (2단계 호환 래퍼).
function CombatService.requestDash(player: Player, direction: any): (boolean, string)
	local ok, code = MovementService.requestDash(player, direction)
	return ok, code
end

-- 실드 요청: EnergyService.requestShield (3단계 호환 래퍼).
function CombatService.requestShield(player: Player, atTime: number?): (boolean, string)
	return EnergyService.requestShield(player, atTime)
end

-- 이 공격이 대상의 실드에 막히는가? (실드 활성 중이면 true · 피해 0)
function CombatService.tryBlockHit(target: Player, atTime: number?): boolean
	return EnergyService.tryBlockHit(target, atTime)
end

-- 피격 1건을 서버에서 검증합니다(3단계 호환 + 4단계 충전 피해 override).
-- damageOverride를 주면 그 피해량을 씁니다(0 ≤ damageOverride ≤ spec.Damage · CHARGER 충전 피해).
-- 반환: (타당 여부, 적용할 피해량, 응답 코드, blocked — 실드로 막혔는지)
function CombatService.validateHit(
	attacker: Player,
	target: Player,
	weaponId: string,
	distanceStuds: number,
	atTime: number?,
	damageOverride: number?
): (boolean, number, string, boolean)
	local spec = Config.getWeapon(weaponId)
	if spec == nil then
		return false, 0, Constants.Errors.InvalidWeapon, false
	end
	if attacker.UserId == target.UserId then
		return false, 0, Constants.Errors.InvalidPayload, false
	end
	-- 5단계: 팀전에서 같은 팀(아군) 공격은 차단 — 피해 0 · 요청 거부(개인전·연습장은 팀이 없어 적용되지 않음)
	if MatchService.isFriendlyFireBlocked(attacker, target) then
		return false, 0, Constants.Errors.FriendlyFire, false
	end
	if not isAlive(attacker) or not isAlive(target) then
		return false, 0, Constants.Errors.Dead, false
	end
	if distanceStuds < 0 or distanceStuds ~= distanceStuds or distanceStuds > spec.Range then
		return false, 0, Constants.Errors.InvalidPayload, false
	end

	local damage = spec.Damage
	if damageOverride ~= nil then
		if type(damageOverride) ~= "number" or damageOverride ~= damageOverride then
			return false, 0, Constants.Errors.InvalidPayload, false
		end
		if damageOverride < 0 or damageOverride > spec.Damage then
			return false, 0, Constants.Errors.InvalidPayload, false
		end
		damage = damageOverride
	end

	-- 3단계: 실드 활성 중이면 공격 차단(피해 0 · blocked = true). 대상의 실드는 서버(EnergyService)만 압니다.
	if EnergyService.tryBlockHit(target, atTime) then
		return true, 0, Constants.Errors.ShieldBlocked, true
	end
	return true, damage, Constants.Errors.Ok, false
end

-- ────────────────────────────────────────────────────────────────
-- CHARGER 충전 (ChargeStart · ChargeCancel)
-- ────────────────────────────────────────────────────────────────

-- CHARGER 충전 시작: 서버가 시작 시각을 기록합니다(클라이언트가 보낸 시각은 쓰지 않음).
-- 반환: (성공 여부, 응답 코드)
function CombatService.requestChargeStart(player: Player, atTime: number?): (boolean, string)
	local time = if atTime ~= nil then atTime else now()
	local entry = ensureEntry(player, time)

	if not consumeToken(entry, time) then
		return false, Constants.Errors.RateLimited
	end

	local character, humanoid, rootPart = getCharacterParts(player)
	if character == nil or humanoid == nil or rootPart == nil then
		return false, Constants.Errors.NoCharacter
	end
	if humanoid.Health <= 0 then
		return false, Constants.Errors.Dead
	end
	if not isMatchInProgress() then
		return false, Constants.Errors.NotInMatch
	end

	local weaponId = entry.WeaponId
	local spec = Config.getWeapon(weaponId)
	if spec == nil then
		return false, Constants.Errors.InvalidWeapon
	end
	if spec.ChargeTimeSeconds <= 0 then
		return false, Constants.Errors.InvalidWeapon -- 충전 무기(CHARGER)가 아님
	end

	local nextFire = entry.NextFireAt[weaponId] or 0
	if time < nextFire then
		return false, Constants.Errors.OnCooldown
	end
	if not EnergyService.canSpend(player, spec.EnergyCost) then
		return false, Constants.Errors.NotEnoughEnergy
	end

	-- 이미 같은 무기로 충전 중이면 시작 시각을 되돌리지 않고 그대로 둡니다(재요청으로 충전을 늘릴 수 없음).
	if entry.Charging and entry.ChargeWeaponId == weaponId then
		return true, Constants.Errors.Ok
	end
	if entry.Charging then
		clearChargeState(player, entry)
	end

	entry.Charging = true
	entry.ChargeStartedAt = time
	entry.ChargeWeaponId = weaponId
	MovementService.setMoveSpeedMultiplier(player, spec.ChargeMoveMultiplier)
	notify(player)
	return true, Constants.Errors.Accepted
end

-- 클라이언트가 발사하지 않고 충전을 풀 때(버튼 취소 등). 속도 제한만 검사하고 상태를 정리합니다.
function CombatService.requestChargeCancel(player: Player, atTime: number?): (boolean, string)
	local time = if atTime ~= nil then atTime else now()
	local entry = ensureEntry(player, time)
	if not consumeToken(entry, time) then
		return false, Constants.Errors.RateLimited
	end
	if clearChargeState(player, entry) then
		notify(player)
	end
	return true, Constants.Errors.Ok
end

-- 서버 내부용 충전 취소(사망 · 대시 · 캐릭터 제거 등): 토큰을 쓰지 않고 정리합니다.
function CombatService.cancelCharge(player: Player, _atTime: number?): boolean
	local entry: Entry? = entries[player.UserId]
	if entry == nil or not entry.Charging then
		return false
	end
	clearChargeState(player, entry)
	notify(player)
	return true
end

-- ────────────────────────────────────────────────────────────────
-- 무기 교체 (SwitchWeapon)
-- ────────────────────────────────────────────────────────────────

-- 반환: (성공 여부, 응답 코드)
function CombatService.requestSwitchWeapon(player: Player, weaponId: any, atTime: number?): (boolean, string)
	local time = if atTime ~= nil then atTime else now()
	local entry = ensureEntry(player, time)

	if not consumeToken(entry, time) then
		return false, Constants.Errors.RateLimited
	end
	if type(weaponId) ~= "string" then
		return false, Constants.Errors.InvalidWeapon
	end
	local spec = Config.getWeapon(weaponId)
	if spec == nil then
		return false, Constants.Errors.InvalidWeapon
	end

	local character, humanoid, _ = getCharacterParts(player)
	if character == nil or humanoid == nil then
		return false, Constants.Errors.NoCharacter
	end
	if humanoid.Health <= 0 then
		return false, Constants.Errors.Dead
	end
	if time < entry.NextSwitchAt then
		return false, Constants.Errors.OnCooldown
	end

	-- 어느 경우든 진행 중인 충전은 정리합니다(무기 교체 시 충전 취소).
	clearChargeState(player, entry)

	if entry.WeaponId == weaponId then
		notify(player)
		return true, Constants.Errors.Ok
	end

	entry.WeaponId = weaponId
	entry.NextSwitchAt = time + Config.Combat.SwitchCooldownSeconds
	notify(player)
	return true, Constants.Errors.Accepted
end

-- ────────────────────────────────────────────────────────────────
-- 발사 (Fire) — 서버 권위 판정
-- ────────────────────────────────────────────────────────────────

-- 반환: (성공 여부, 응답 코드, 성공 시 FireInfo)
function CombatService.requestFire(player: Player, direction: any, atTime: number?): (boolean, string, FireInfo?)
	local time = if atTime ~= nil then atTime else now()
	local entry = ensureEntry(player, time)

	-- 1) 토큰 버킷 속도 제한
	if not consumeToken(entry, time) then
		return false, Constants.Errors.RateLimited, nil
	end

	-- 2) 캐릭터 존재
	local character, humanoid, rootPart = getCharacterParts(player)
	if character == nil or humanoid == nil or rootPart == nil then
		return false, Constants.Errors.NoCharacter, nil
	end

	-- 3) 생존
	if humanoid.Health <= 0 then
		return false, Constants.Errors.Dead, nil
	end

	-- 4) 매치 진행 중
	if not isMatchInProgress() then
		return false, Constants.Errors.NotInMatch, nil
	end

	-- 5) 무기 · 무기별 쿨다운(서버 시각)
	local weaponId = entry.WeaponId
	local spec = Config.getWeapon(weaponId)
	if spec == nil then
		return false, Constants.Errors.InvalidWeapon, nil
	end
	local nextFire = entry.NextFireAt[weaponId] or 0
	if time < nextFire then
		return false, Constants.Errors.OnCooldown, nil
	end

	-- 6) 방향 검증(정규화)
	local unitDirection, directionCode = CombatService.sanitizeDirection(direction, rootPart.CFrame.LookVector)
	if unitDirection == nil then
		return false, directionCode, nil
	end

	-- 7) 에너지 확인(아직 차감하지 않음)
	if not EnergyService.canSpend(player, spec.EnergyCost) then
		return false, Constants.Errors.NotEnoughEnergy, nil
	end

	-- 8) 충전 비율은 서버가 기록한 ChargeStartedAt과 지금 시각의 차이로만 계산합니다.
	local chargeRatio = 1
	if spec.ChargeTimeSeconds > 0 then
		if entry.Charging and entry.ChargeWeaponId == weaponId then
			chargeRatio = CombatService.clampChargeRatio((time - entry.ChargeStartedAt) / spec.ChargeTimeSeconds)
		else
			chargeRatio = 0
		end
	end
	local chargeStage = if spec.ChargeTimeSeconds > 0 then CombatService.getChargeStage(chargeRatio) else 0
	local shotDamage = CombatService.computeChargeDamage(spec, chargeRatio)

	-- 9) 서버 결정적 확산 (사선을 먼저 계산 — 아군 차단 시 요청을 통째로 거부하기 위함)
	--    ShotCount는 발사가 확정될 때만 +1 하므로 여기서는 다음 값(+1)으로 seed를 만듭니다.
	local nextShotCount = entry.ShotCount + 1
	local aimDirection = unitDirection
	if spreadEnabled and spec.SpreadDegrees > 0 then
		local seedA = nextShotCount * 131 + player.UserId * 17
		local seedB = nextShotCount * 271 + player.UserId * 29
		aimDirection = CombatService.computeSpreadDirection(unitDirection, spec.SpreadDegrees, seedA, seedB)
	end

	-- 10) 벽/장애물 레이캐스트 (캐릭터 제외 · CanCollide=false 파트 비충돌)
	local origin = rootPart.CFrame.Position
	local excludeList = collectCharacterExclude()
	local wallHit = castObstacle(origin, aimDirection, spec.Range, excludeList)
	local wallDistance = math.huge
	if wallHit ~= nil then
		if isFiniteNumber(wallHit.Distance) then
			wallDistance = math.max(0, wallHit.Distance)
		else
			wallDistance = 0
		end
	end

	-- 11) 대상 탐색 (다른 생존 플레이어 · 본인 제외 · 같은 팀은 대상에서 제외)
	local foundTarget, along, targetPosition, teammateAlong = findTarget(origin, aimDirection, spec.Range, player)

	-- 11-1) 같은 팀(아군)이 사선에 먼저 걸리면 요청 자체를 차단합니다.
	--       (피해 0 · 에너지 미소모 · 발사/쿨다운 없음 · 쿨다운 없음 → 서버 판정)
	if
		teammateAlong ~= nil
		and teammateAlong <= wallDistance + 1e-4
		and (along == nil or teammateAlong < (along :: number))
	then
		return false, Constants.Errors.FriendlyFire, nil
	end

	-- 12) 에너지 차감 (여기서부터는 발사 확정)
	if not EnergyService.spend(player, spec.EnergyCost, time) then
		return false, Constants.Errors.NotEnoughEnergy, nil
	end
	clearChargeState(player, entry)
	entry.NextFireAt[weaponId] = time + spec.CooldownSeconds
	entry.ShotCount = nextShotCount
	ScoreService.recordShotFired(player)

	-- 13) 판정
	local hit = false
	local blocked = false
	local damage = 0
	local killed = false
	local targetUserId: number? = nil
	local resultCode = Constants.Errors.Ok
	local distance = math.min(spec.Range, wallDistance)

	if foundTarget ~= nil and along ~= nil then
		local target = foundTarget :: Player
		local alongDistance = along :: number
		-- 벽이 플레이어보다 먼저 맞으면 피해 없음(벽 너머 공격 방지)
		if alongDistance <= spec.Range and alongDistance <= wallDistance + 1e-4 then
			local hitPosition = if targetPosition ~= nil then (targetPosition :: Vector3) else origin + aimDirection * alongDistance
			local valid, appliedDamage, _hitCode, isBlocked =
				CombatService.validateHit(player, target, weaponId, alongDistance, time, shotDamage)
			distance = alongDistance
			if valid then
				targetUserId = target.UserId
				if isBlocked then
					-- 실드에 막힘: 피해 0 · blocked = true · 양쪽에 피드백
					blocked = true
					damage = 0
					resultCode = Constants.Errors.ShieldBlocked
					ScoreService.recordShieldBlock(target)
					sendFeedback(player, {
						kind = "ShieldBlocked",
						role = "attacker",
						attackerUserId = player.UserId,
						targetUserId = target.UserId,
						weaponId = weaponId :: Types.WeaponId,
						damage = 0,
						blocked = true,
						position = hitPosition,
						message = "실드에 막힘!",
					})
					sendFeedback(target, {
						kind = "ShieldBlocked",
						role = "defender",
						attackerUserId = player.UserId,
						targetUserId = target.UserId,
						weaponId = weaponId :: Types.WeaponId,
						damage = 0,
						blocked = true,
						position = hitPosition,
						message = "공격 방어!",
					})
				else
					hit = true
					damage = appliedDamage
					ScoreService.recordHit(player, damage)

					local _, targetHumanoid = getCharacterParts(target)
					if targetHumanoid ~= nil and targetHumanoid.Health > 0 then
						targetHumanoid:TakeDamage(damage)
					end
					local healthAfter = if targetHumanoid ~= nil then targetHumanoid.Health else 0

					sendFeedback(player, {
						kind = "Hit",
						role = "attacker",
						attackerUserId = player.UserId,
						targetUserId = target.UserId,
						weaponId = weaponId :: Types.WeaponId,
						damage = damage,
						blocked = false,
						position = hitPosition,
					})
					sendFeedback(target, {
						kind = "Damaged",
						role = "victim",
						attackerUserId = player.UserId,
						targetUserId = target.UserId,
						weaponId = weaponId :: Types.WeaponId,
						damage = damage,
						blocked = false,
						position = hitPosition,
					})

					if targetHumanoid ~= nil and healthAfter <= 0 then
						local killInfo = ScoreService.recordKill(player, target, weaponId, time)
						if killInfo ~= nil then
							killed = true
							broadcastFeedback({
								kind = "Eliminated",
								role = "all",
								attackerUserId = player.UserId,
								targetUserId = target.UserId,
								weaponId = weaponId :: Types.WeaponId,
								damage = damage,
								blocked = false,
								streak = killInfo.streak,
								killerName = killInfo.killerName,
								victimName = killInfo.victimName,
								position = hitPosition,
							})
						end
					end
				end
			end
		end
	end

	-- 14) 공격자 발사 피드백(연출용 · 피해 0이어도 발사 사실은 전달)
	sendFeedback(player, {
		kind = "ShotFired",
		role = "attacker",
		attackerUserId = player.UserId,
		targetUserId = targetUserId,
		weaponId = weaponId :: Types.WeaponId,
		damage = damage,
		blocked = blocked,
		position = origin,
	})

	local info: FireInfo = {
		weaponId = weaponId,
		hit = hit,
		targetUserId = targetUserId,
		damage = damage,
		blocked = blocked,
		killed = killed,
		chargeRatio = chargeRatio,
		chargeStage = chargeStage,
		direction = aimDirection,
		distance = distance,
	}
	return true, resultCode, info
end

return CombatService
