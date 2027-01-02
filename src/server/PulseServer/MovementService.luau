--!strict
--[[
	PULSE · MovementService (Server / ServerScriptService.PulseServer.MovementService)
	────────────────────────────────────────────────────────────────────────────────
	캐릭터 "이동 · 달리기(Sprint) · 펄스 대시(Dash)"의 서버 권위(server-authoritative) 처리입니다.
	2단계에서 새로 추가된 모듈이며, 클라이언트가 보낸 의도(Dash 방향 · Sprint boolean)를
	서버에서 다시 검증한 뒤에만 실제 이동과 에너지 소모를 일으킵니다.

	대시 요청 검증 순서 (requestDash)
	  1) 요청 속도 제한 — 토큰 버킷(Constants.Limits, Config.Dash.RequestRateLimit)
	  2) 캐릭터 · Humanoid · HumanoidRootPart 존재 여부
	  3) 생존 — Humanoid.Health > 0
	  4) 중복 대시 — 이미 대시 중이면 AlreadyDashing
	  5) 재사용 대기 — 대시 시작 후 Config.Dash.Cooldown(1.1초)이 지나야 다음 대시 가능
	  6) 공중 대시 허용 여부 — Config.Dash.AllowAirDash
	  7) 방향 검사 — 유한한 수(NaN/Inf 금지) · 0 벡터 금지 · 과대 길이 금지(Config.Dash.MaxDirectionMagnitude)
	                → 수평(Y=0) 단위 벡터로 정규화. 방향이 없으면 캐릭터 정면(rootPart.CFrame.LookVector) 사용
	  8) 에너지 — EnergyService.canSpend(player, Config.Energy.DashCost) (25). 아직 차감하지 않음
	  9) 벽/장애물 레이캐스트 — 대시 거리(Speed × Duration = 14 studs) + WallRayPadding(2.5)만큼
	        앞을 raycast 해서, 벽이 있으면 "벽까지 거리 - WallRayPadding"으로 대시 거리를 클램프합니다.
	        남는 거리가 없으면 DashBlocked(에너지 차감 없음).
	  10) 통과 → EnergyService.spendDash(player, now)로 에너지 25 차감(+상태 알림) 후 대시 시작.

	대시 이동 (step)
	  · 대시는 Heartbeat마다 서버가 HumanoidRootPart.CFrame을 대시 방향으로 Speed studs/s만큼
	    직접 옮기는 "운동학(kinematic) 이동"입니다. 클라이언트 위치를 믿지 않고, 이미 클램프된
	    거리만큼만 움직이므로 벽을 뚫지 않습니다.
	  · 대시 중에는 Humanoid.WalkSpeed = 0으로 기본 이동을 막습니다(입력 이동과 겹침 방지).
	  · 대시가 끝나면 WalkSpeed를 Sprint 여부에 따라 22 또는 16으로 되돌립니다.
	    대시 중에 들어온 Sprint 요청은 기록만 해 두고(덮어쓰기 방지) 대시가 끝난 뒤 반영합니다.

	에너지 소모는 항상 EnergyService를 통해서만 일어나며(Config.Energy.DashCost = 25),
	이 모듈은 에너지 값을 직접 바꾸지 않습니다.

	테스트
	  · Roblox 없이 tests/run_movement_test.py → tests/movement_dash_test.luau가
	    이 모듈 원문을 Vector3/Raycast 스텁과 함께 실행해 검증합니다.
	  · 테스트를 위해 requestDash · setSprint · checkRateLimit · getSnapshot은 선택적 atTime을,
	    벽 검사는 setRaycastProvider(가짜 Raycast)를 받을 수 있습니다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Types = require(ReplicatedStorage.PulseShared.Types)

local EnergyService = require(script.Parent.EnergyService)

local MovementService = {}

export type Notifier = (player: Player, snapshot: Types.MovementSnapshot) -> ()

export type RaycastHit = {
	Distance: number,
	Position: Vector3?,
	Normal: Vector3?,
}

-- (origin, 단위 방향, 최대 거리, 제외할 캐릭터) → 맞은 곳 또는 nil
export type RaycastProvider = (origin: Vector3, direction: Vector3, maxDistance: number, exclude: Instance?) -> RaycastHit?

export type DashInfo = {
	distance: number,
	direction: Vector3,
	clamped: boolean,
}

type Entry = {
	Player: Player,
	Sprinting: boolean,
	Dashing: boolean,
	DashDirection: Vector3,
	DashRemaining: number,
	DashTotal: number,
	NextDashAt: number,
	Tokens: number,
	LastRefillAt: number,
	-- 4단계: CHARGER 충전 중 이동 속도 배율(기본 1 = 변화 없음)
	MoveSpeedMultiplier: number,
}

local entries: { [number]: Entry } = {}
local notifier: Notifier? = nil
local raycastProvider: RaycastProvider? = nil
-- 5단계: 카운트다운·경기 종료·결과 화면 동안 이동 고정 (init.server가 MatchService 상태에 따라 설정)
local moveLocked: boolean = false

-- 이보다 짧은 방향 벡터는 "0 벡터"로 보고 거부합니다.
local MIN_DIRECTION_LENGTH = 0.05
-- 이보다 짧게 남는 대시 거리는 벽에 막힌 것으로 보고 거부합니다(에너지 미차감).
local MIN_DASH_DISTANCE = 0.01
-- 프레임이 크게 튈 때 한 번에 이동하는 시간 상한(초).
local MAX_STEP_SECONDS = 0.25
local DASH_EPSILON = 1e-4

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

local function isAirborne(humanoid: Humanoid?): boolean
	if humanoid == nil then
		return false
	end
	return humanoid.FloorMaterial == Enum.Material.Air
end

local function defaultRaycast(origin: Vector3, direction: Vector3, maxDistance: number, exclude: Instance?): RaycastHit?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if exclude ~= nil then { exclude } else {}
	params.RespectCanCollide = true
	local result = Workspace:Raycast(origin, direction * maxDistance, params)
	if result == nil then
		return nil
	end
	return {
		Distance = result.Distance,
		Position = result.Position,
		Normal = result.Normal,
	}
end

local function cast(origin: Vector3, direction: Vector3, maxDistance: number, exclude: Instance?): RaycastHit?
	local provider = raycastProvider
	local ok, result = pcall(function()
		if provider ~= nil then
			return provider(origin, direction, maxDistance, exclude)
		end
		return defaultRaycast(origin, direction, maxDistance, exclude)
	end)
	if not ok then
		-- 레이캐스트 자체가 실패하면 벽 검사를 못 한 것이므로 대시를 허용하지 않습니다(안전 우선).
		warn("[PulseServer] MovementService 레이캐스트 실패 — 대시를 막습니다: " .. tostring(result))
		return { Distance = 0 }
	end
	return result :: RaycastHit?
end

local function notify(player: Player): ()
	local currentNotifier = notifier
	if currentNotifier == nil then
		return
	end
	local ok, err = pcall(currentNotifier, player, MovementService.getSnapshot(player))
	if not ok then
		warn("[PulseServer] MovementService 알림 오류: " .. tostring(err))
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
		Sprinting = false,
		Dashing = false,
		DashDirection = Vector3.zero,
		DashRemaining = 0,
		DashTotal = 0,
		NextDashAt = 0,
		Tokens = Constants.Limits.ActionBurstCapacity,
		LastRefillAt = time,
		MoveSpeedMultiplier = 1,
	}
	entries[player.UserId] = entry
	return entry
end

-- 현재 달리기 여부와 충전 이동 배율을 반영한 목표 걸음 속도(4단계)
local function computeTargetWalkSpeed(entry: Entry): number
	local base = if entry.Sprinting then Config.Movement.SprintSpeed else Config.Movement.WalkSpeed
	return base * entry.MoveSpeedMultiplier
end

-- 토큰 버킷: 1초에 ActionRefillPerSecond개가 차오르고, 최대 ActionBurstCapacity개까지 쌓입니다.
local function consumeToken(entry: Entry, time: number): boolean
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

local function finishDash(player: Player, entry: Entry, humanoid: Humanoid?): ()
	entry.Dashing = false
	entry.DashRemaining = 0
	entry.DashDirection = Vector3.zero
	if humanoid ~= nil and humanoid.Health > 0 then
		humanoid.WalkSpeed = computeTargetWalkSpeed(entry)
	end
	notify(player)
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 초기화 · 정리 · 테스트용 주입
-- ────────────────────────────────────────────────────────────────

function MovementService.init(): ()
	entries = {}
	notifier = nil
	raycastProvider = nil
	moveLocked = false
	local movement = Config.Movement
	local dash = Config.Dash
	print(
		"[PulseServer] MovementService 초기화 — 걷기 "
			.. tostring(movement.WalkSpeed)
			.. " / 달리기 "
			.. tostring(movement.SprintSpeed)
			.. " / 점프 "
			.. tostring(movement.JumpPower)
			.. " / 대시 "
			.. tostring(dash.Speed)
			.. " studs/s × "
			.. tostring(dash.Duration)
			.. "초 (에너지 "
			.. tostring(Config.Energy.DashCost)
			.. ", 쿨다운 "
			.. tostring(dash.Cooldown)
			.. "초, 벽 여유 "
			.. tostring(dash.WallRayPadding)
			.. ")"
	)
end

function MovementService.setNotifier(newNotifier: Notifier?): ()
	notifier = newNotifier
end

-- 테스트용: 벽 검사에 쓸 Raycast 함수를 바꿉니다. nil이면 기본 Workspace:Raycast로 되돌립니다.
function MovementService.setRaycastProvider(provider: RaycastProvider?): ()
	raycastProvider = provider
end

-- 5단계: 이동 고정(카운트다운 · 경기 종료 · 결과 화면). 켜면 진행 중인 대시도 취소합니다.
function MovementService.setMoveLocked(locked: boolean): ()
	local value = locked == true
	if value and not moveLocked then
		for _, entry in entries do
			if entry.Dashing then
				entry.Dashing = false
				entry.DashRemaining = 0
				entry.DashDirection = Vector3.zero
				local _, humanoid = getCharacterParts(entry.Player)
				if humanoid ~= nil and humanoid.Health > 0 then
					humanoid.WalkSpeed = 0
				end
				notify(entry.Player)
			end
		end
	end
	moveLocked = value
end

function MovementService.isMoveLocked(): boolean
	return moveLocked
end

-- 플레이어의 이동 상태 표를 준비합니다(이미 있으면 그대로).
function MovementService.ensure(player: Player): ()
	ensureEntry(player, now())
end

function MovementService.remove(player: Player): ()
	entries[player.UserId] = nil
end

function MovementService.isDashing(player: Player): boolean
	local entry: Entry? = entries[player.UserId]
	return entry ~= nil and entry.Dashing
end

function MovementService.isSprinting(player: Player): boolean
	local entry: Entry? = entries[player.UserId]
	return entry ~= nil and entry.Sprinting
end

-- 4단계: 이동 속도 배율(예: CHARGER 충전 중 ChargeMoveMultiplier 0.8).
-- 1을 넘기면 기본 속도로 되돌립니다. 대시 중에는 대시가 속도를 소유하므로 배율만 기록합니다.
function MovementService.setMoveSpeedMultiplier(player: Player, multiplier: number): number
	local value = multiplier
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge or value <= 0 then
		value = 1
	end
	value = math.clamp(value, 0.25, 1)
	local entry = ensureEntry(player, now())
	entry.MoveSpeedMultiplier = value
	if not entry.Dashing then
		local _, humanoid = getCharacterParts(player)
		if humanoid ~= nil and humanoid.Health > 0 then
			humanoid.WalkSpeed = computeTargetWalkSpeed(entry)
		end
	end
	return value
end

function MovementService.getMoveSpeedMultiplier(player: Player): number
	local entry: Entry? = entries[player.UserId]
	if entry == nil then
		return 1
	end
	return entry.MoveSpeedMultiplier
end

function MovementService.getDashCooldownRemaining(player: Player, atTime: number?): number
	local entry: Entry? = entries[player.UserId]
	if entry == nil then
		return 0
	end
	local time = if atTime ~= nil then atTime else now()
	return math.max(0, entry.NextDashAt - time)
end

function MovementService.getSnapshot(player: Player, atTime: number?): Types.MovementSnapshot
	local time = if atTime ~= nil then atTime else now()
	local entry: Entry? = entries[player.UserId]
	local _, humanoid = getCharacterParts(player)
	local airborne = isAirborne(humanoid)
	local dashing = entry ~= nil and entry.Dashing
	local sprinting = entry ~= nil and entry.Sprinting

	local mode: Types.MovementMode = "Walking"
	if dashing then
		mode = "Dashing" :: Types.MovementMode
	elseif airborne then
		mode = "Airborne" :: Types.MovementMode
	elseif sprinting then
		mode = "Sprinting" :: Types.MovementMode
	end

	return {
		Sprinting = sprinting,
		Dashing = dashing,
		MoveMode = mode,
		DashCooldownRemaining = if entry ~= nil then math.max(0, entry.NextDashAt - time) else 0,
		Airborne = airborne,
	}
end

-- ────────────────────────────────────────────────────────────────
-- 요청 속도 제한
-- ────────────────────────────────────────────────────────────────

-- 대시 이외의 Action(Sprint 등)에 쓸 요청 속도 검사. 통과하면 true.
function MovementService.checkRateLimit(player: Player, atTime: number?): boolean
	local time = if atTime ~= nil then atTime else now()
	local entry = ensureEntry(player, time)
	return consumeToken(entry, time)
end

-- ────────────────────────────────────────────────────────────────
-- 방향 검증 · 벽 거리 클램프
-- ────────────────────────────────────────────────────────────────

-- 클라이언트가 보낸 방향 표({X,Y,Z} 또는 nil)를 검증해 수평 단위 Vector3로 정규화합니다.
-- 반환: (단위 방향 또는 nil, 응답 코드). nil이면 fallbackLookVector(캐릭터 정면)을 사용합니다.
function MovementService.sanitizeDirection(direction: any, fallbackLookVector: Vector3?): (Vector3?, string)
	local x: any, y: any, z: any
	if direction == nil then
		if fallbackLookVector == nil then
			return nil, Constants.Errors.InvalidDirection
		end
		x, y, z = fallbackLookVector.X, 0, fallbackLookVector.Z
	elseif type(direction) == "table" then
		x, y, z = direction.X, direction.Y, direction.Z
	else
		return nil, Constants.Errors.InvalidDirection
	end

	if not (isFiniteNumber(x) and isFiniteNumber(y) and isFiniteNumber(z)) then
		return nil, Constants.Errors.InvalidDirection
	end

	local maxLength = Config.Dash.MaxDirectionMagnitude
	local magnitudeSq = x * x + y * y + z * z
	if magnitudeSq < MIN_DIRECTION_LENGTH * MIN_DIRECTION_LENGTH then
		return nil, Constants.Errors.InvalidDirection -- 0에 가까운 벡터
	end
	if magnitudeSq > maxLength * maxLength then
		return nil, Constants.Errors.InvalidDirection -- 과대 길이(비정상적으로 큰 값)
	end

	-- 대시는 수평 이동만 합니다. 수직 성분(Y)은 버리고 수평 성분을 단위 벡터로 정규화합니다.
	local horizontalSq = x * x + z * z
	if horizontalSq < MIN_DIRECTION_LENGTH * MIN_DIRECTION_LENGTH then
		return nil, Constants.Errors.InvalidDirection -- 위/아래로만 향한 방향
	end
	local horizontal = math.sqrt(horizontalSq)
	return Vector3.new(x / horizontal, 0, z / horizontal), Constants.Errors.Ok
end

-- origin에서 unitDirection 방향으로 대시할 때 벽/장애물을 피해 실제로 갈 수 있는 거리.
-- 반환: (클램프된 거리, 벽에 걸렸는지 여부)
function MovementService.computeClampedDistance(
	origin: Vector3,
	unitDirection: Vector3,
	fullDistance: number,
	exclude: Instance?
): (number, boolean)
	local padding = Config.Dash.WallRayPadding
	local rayLength = fullDistance + padding
	local hit = cast(origin, unitDirection, rayLength, exclude)
	if hit == nil then
		return fullDistance, false
	end
	local hitDistance = hit.Distance
	if not isFiniteNumber(hitDistance) then
		return 0, true
	end
	local safeDistance = hitDistance - padding
	if safeDistance < 0 then
		safeDistance = 0
	elseif safeDistance > fullDistance then
		safeDistance = fullDistance
	end
	return safeDistance, true
end

-- ────────────────────────────────────────────────────────────────
-- 달리기 (Sprint)
-- ────────────────────────────────────────────────────────────────

-- sprinting=true → SprintSpeed(22), false → WalkSpeed(16).
-- 대시 중에는 WalkSpeed를 덮어쓰지 않고(대시가 이동을 소유) 요청만 기억해 두었다가 대시 종료 시 반영합니다.
-- 반환: (성공 여부, 응답 코드)
function MovementService.setSprint(player: Player, sprinting: boolean, atTime: number?): (boolean, string)
	if type(sprinting) ~= "boolean" then
		return false, Constants.Errors.InvalidPayload
	end
	local time = if atTime ~= nil then atTime else now()
	if moveLocked and sprinting then
		return false, Constants.Errors.MoveLocked
	end
	local entry = ensureEntry(player, time)

	local character, humanoid, _ = getCharacterParts(player)
	if character == nil or humanoid == nil then
		return false, Constants.Errors.NoCharacter
	end
	if humanoid.Health <= 0 then
		return false, Constants.Errors.Dead
	end

	local changed = entry.Sprinting ~= sprinting
	entry.Sprinting = sprinting

	if not entry.Dashing then
		local targetSpeed = computeTargetWalkSpeed(entry)
		if humanoid.WalkSpeed ~= targetSpeed then
			humanoid.WalkSpeed = targetSpeed
		end
	end
	-- 대시 중이면 WalkSpeed는 건드리지 않습니다(대시 속도·연출 유지). 대시 종료 시 finishDash가 반영합니다.

	if changed then
		notify(player)
	end
	return true, Constants.Errors.Ok
end

-- ────────────────────────────────────────────────────────────────
-- 펄스 대시 (Dash)
-- ────────────────────────────────────────────────────────────────

-- 대시 요청. direction은 nil(캐릭터 정면) 또는 { X, Y, Z } 숫자 표.
-- 반환: (성공 여부, 응답 코드, 성공 시 DashInfo)
function MovementService.requestDash(player: Player, direction: any, atTime: number?): (boolean, string, DashInfo?)
	local time = if atTime ~= nil then atTime else now()
	if moveLocked then
		return false, Constants.Errors.MoveLocked, nil
	end
	local entry = ensureEntry(player, time)

	-- 1) 요청 속도 제한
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

	-- 4) 중복 대시
	if entry.Dashing then
		return false, Constants.Errors.AlreadyDashing, nil
	end

	-- 5) 재사용 대기
	if time < entry.NextDashAt then
		return false, Constants.Errors.OnCooldown, nil
	end

	-- 6) 공중 대시 허용 여부
	if isAirborne(humanoid) and not Config.Dash.AllowAirDash then
		return false, Constants.Errors.AirDashDisabled, nil
	end

	-- 7) 방향 검증 · 정규화 (nil이면 캐릭터 정면)
	local unitDirection, directionCode = MovementService.sanitizeDirection(direction, rootPart.CFrame.LookVector)
	if unitDirection == nil then
		return false, directionCode, nil
	end

	-- 8) 에너지 확인 (아직 차감하지 않음)
	local cost = Config.Energy.DashCost
	if not EnergyService.canSpend(player, cost) then
		return false, Constants.Errors.NotEnoughEnergy, nil
	end

	-- 9) 벽/장애물 레이캐스트로 대시 거리 클램프
	local fullDistance = Config.Dash.Speed * Config.Dash.Duration
	local origin = rootPart.CFrame.Position
	local safeDistance, clamped = MovementService.computeClampedDistance(origin, unitDirection, fullDistance, character)
	if safeDistance <= MIN_DASH_DISTANCE then
		return false, Constants.Errors.DashBlocked, nil
	end

	-- 10) 에너지 25 차감 + 대시 시작
	--     EnergyService.spendDash는 상태 알림을 보내는데, 그 알림에 Dashing=true가 실리도록
	--     대시 상태를 먼저 적어 둡니다. 차감이 실패하면(경합) 그대로 되돌립니다.
	local previousNextDashAt = entry.NextDashAt
	entry.Dashing = true
	entry.DashDirection = unitDirection
	entry.DashRemaining = safeDistance
	entry.DashTotal = safeDistance
	entry.NextDashAt = time + Config.Dash.Cooldown

	if not EnergyService.spendDash(player, time) then
		entry.Dashing = false
		entry.DashDirection = Vector3.zero
		entry.DashRemaining = 0
		entry.DashTotal = 0
		entry.NextDashAt = previousNextDashAt
		return false, Constants.Errors.NotEnoughEnergy, nil
	end

	-- 대시 중에는 기본 이동 속도를 0으로 막아 입력 이동과 겹치지 않게 합니다.
	humanoid.WalkSpeed = 0
	notify(player)

	return true, Constants.Errors.Accepted, {
		distance = safeDistance,
		direction = unitDirection,
		clamped = clamped,
	}
end

-- ────────────────────────────────────────────────────────────────
-- Heartbeat 이동 처리
-- ────────────────────────────────────────────────────────────────

-- 서버 Heartbeat 루프가 매 프레임 부릅니다. 진행 중인 대시를 Speed × dt만큼(남은 거리 한도) 옮깁니다.
-- 반환: 이번 프레임에 이동시킨 대시 수
function MovementService.step(deltaSeconds: number): number
	if moveLocked or not isFiniteNumber(deltaSeconds) or deltaSeconds <= 0 then
		return 0
	end
	local dt = math.min(deltaSeconds, MAX_STEP_SECONDS)
	local movedCount = 0

	for _, entry in entries do
		if entry.Dashing then
			local player = entry.Player
			local character, humanoid, rootPart = getCharacterParts(player)
			if character == nil or humanoid == nil or rootPart == nil or humanoid.Health <= 0 then
				-- 캐릭터가 사라졌거나 사망: 대시만 정리합니다.
				entry.Dashing = false
				entry.DashRemaining = 0
				entry.DashDirection = Vector3.zero
				notify(player)
				continue
			end

			local stepDistance = math.min(Config.Dash.Speed * dt, entry.DashRemaining)
			if stepDistance > 0 then
				rootPart.CFrame = rootPart.CFrame + entry.DashDirection * stepDistance
				entry.DashRemaining -= stepDistance
				movedCount += 1
			end

			if entry.DashRemaining <= DASH_EPSILON then
				finishDash(player, entry, humanoid)
			end
		end
	end

	return movedCount
end

-- ────────────────────────────────────────────────────────────────
-- 캐릭터 생성/부활
-- ────────────────────────────────────────────────────────────────

-- 새 캐릭터가 생기면(첫 스폰·부활) 이동 상태를 초기화하고 기본 능력치를 적용합니다.
function MovementService.onCharacterAdded(player: Player): ()
	local entry = ensureEntry(player, now())
	entry.Sprinting = false
	entry.Dashing = false
	entry.DashDirection = Vector3.zero
	entry.DashRemaining = 0
	entry.DashTotal = 0
	entry.NextDashAt = 0
	entry.MoveSpeedMultiplier = 1

	local _, humanoid, _ = getCharacterParts(player)
	if humanoid ~= nil then
		humanoid.UseJumpPower = Config.Movement.UseJumpPower
		humanoid.JumpPower = Config.Movement.JumpPower
		humanoid.WalkSpeed = Config.Movement.WalkSpeed
	end
end

return MovementService
