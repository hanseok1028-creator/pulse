--!strict
--[[
	PULSE · PulseServer (Script / ServerScriptService.PulseServer/init.server.luau)
	────────────────────────────────────────────────────────────────────────
	서버의 시작점입니다. Roblox가 서버에서 이 스크립트를 자동으로 실행합니다.

	부팅 순서
	  1) Config.validate() — 수치 정합성 검사 (문제가 있으면 서버 시작을 멈추고 경고)
	  2) Net.ensureAllRemotes() — ReplicatedStorage.PulseRemotes 안에 Remote 준비
	  3) 서비스 초기화: Data → Map(2단계 테스트용 구역 생성) → Energy → Movement → Match → Combat
	  4) 상태 변경 → 클라이언트 알림(RemoteEvent) 연결 + Heartbeat 주기 루프
	       · MovementService.step(dt)     — 진행 중인 대시 이동
	       · EnergyService.update(dt, …)  — 대시 후 2.5초 지연 뒤 10/s 자동 충전(충전 구역은 매치 진행 중에만 가산)
	       · MatchService.tick(dt)        — 매치 남은 시간
	  5) 플레이어 입장/퇴장·캐릭터 스폰 처리 — 첫 스폰·부활 시 이동 상태/에너지 초기화
	  6) ActionRequest 수신 → 검증 → Dash / Sprint / RequestState 처리 (Shield·Fire·SwitchWeapon은 3~4단계 예정)
	  7) Net.setServerReady(true) — 클라이언트에게 준비 완료 신호

	2단계에서 실제로 동작하는 것
	  · 달리기(Sprint): 요청 boolean을 서버가 검증해 Humanoid.WalkSpeed를 16 ↔ 22로 전환(대시 중에는 덮어쓰지 않음)
	  · 펄스 대시(Dash): MovementService가 에너지 25 · 쿨다운 1.1초 · 중복 대시 · 생존 · 방향 · 벽 레이캐스트를
	    모두 검증한 뒤에만 EnergyService로 25를 차감하고 서버에서 이동을 적용합니다.
	  · RequestState: 현재 에너지·이동 상태 스냅샷 응답(1단계 연결 확인 핸드셰이크 유지)

	자식 ModuleScript:
	    DataService · MapService · EnergyService · MovementService · MatchService · CombatService
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Net = require(ReplicatedStorage.PulseShared.Net)

local DataService = require(script:WaitForChild("DataService"))
local MapService = require(script:WaitForChild("MapService"))
local EnergyService = require(script:WaitForChild("EnergyService"))
local MovementService = require(script:WaitForChild("MovementService"))
local MatchService = require(script:WaitForChild("MatchService"))
local CombatService = require(script:WaitForChild("CombatService"))

local function log(message: string): ()
	print("[PulseServer] " .. message)
end

-- ────────────────────────────── 1) Config 검증 ──────────────────────────────

local configOk, issues = Config.validate()
if not configOk then
	for _, issue in issues do
		warn("[PulseServer] Config 오류: " .. issue)
	end
	error("[PulseServer] Config 검증 실패 — 서버를 시작할 수 없습니다. (" .. tostring(#issues) .. "건)")
end

-- ────────────────────────────── 2) Remote 준비 ──────────────────────────────

Net.ensureAllRemotes()
local actionRequest = Net.ensureRemoteEvent(Constants.Remotes.Events.ActionRequest)
local actionResponse = Net.ensureRemoteEvent(Constants.Remotes.Events.ActionResponse)
local matchStateChanged = Net.ensureRemoteEvent(Constants.Remotes.Events.MatchStateChanged)
local playerStateChanged = Net.ensureRemoteEvent(Constants.Remotes.Events.PlayerStateChanged)

-- ────────────────────────────── 3) 서비스 초기화 ──────────────────────────────
-- 순서 중요: Data(플레이어 데이터) → Map(맵 정보·테스트 구역) → Energy(에너지) → Movement(이동·대시) → Match → Combat

DataService.init()
MapService.init()
EnergyService.init()
MovementService.init()
MatchService.init()
CombatService.init()

-- ────────────────────────────── 4) 상태 변경 → 클라이언트 알림 ──────────────────────────────

-- 서버가 가진 에너지·이동 상태를 한 번에 묶어 PlayerStateChanged로 보냅니다.
-- (클라이언트는 이 값으로 HUD 에너지 바·대시 쿨다운·이동 상태를 표시만 합니다.)
local function sendPlayerState(player: Player): ()
	local entry = EnergyService.get(player)
	if entry == nil then
		return
	end
	local snapshot = MovementService.getSnapshot(player, os.clock())

	-- 서버 값 확인용 속성 (Studio Explorer에서도 보임)
	player:SetAttribute(Constants.Attributes.Energy, entry.Current)
	player:SetAttribute(Constants.Attributes.MaxEnergy, entry.Max)
	player:SetAttribute(Constants.Attributes.ShieldActive, entry.ShieldActive)
	player:SetAttribute(Constants.Attributes.Sprinting, snapshot.Sprinting)
	player:SetAttribute(Constants.Attributes.Dashing, snapshot.Dashing)

	playerStateChanged:FireClient(player, {
		userId = player.UserId,
		energy = entry.Current,
		maxEnergy = entry.Max,
		shieldActive = entry.ShieldActive,
		sprinting = snapshot.Sprinting,
		dashing = snapshot.Dashing,
		moveMode = snapshot.MoveMode,
		airborne = snapshot.Airborne,
		dashCooldownRemaining = snapshot.DashCooldownRemaining,
	})
end

EnergyService.setNotifier(function(player: Player, _entry: any)
	sendPlayerState(player)
end)

MovementService.setNotifier(function(player: Player, _snapshot: any)
	sendPlayerState(player)
end)

MatchService.onChanged(function(matchState: any)
	matchStateChanged:FireAllClients(matchState)
end)

-- ────────────────────────────── 4-1) Heartbeat 주기 루프 ──────────────────────────────

RunService.Heartbeat:Connect(function(deltaSeconds: number)
	if deltaSeconds <= 0 then
		return
	end

	-- 진행 중인 대시 이동 (서버가 CFrame을 직접 옮김)
	MovementService.step(deltaSeconds)

	for _, player in Players:GetPlayers() do
		local entry = EnergyService.get(player)
		if entry == nil then
			continue
		end

		-- 충전 구역 추가 회복은 GRID 맵·매치가 실제로 도는 동안에만 적용합니다.
		-- (2단계 테스트용 구역은 GRID 충전 구역 좌표와 무관하게 자동 충전 10/s만 적용)
		local inZone = false
		local zoneRegenPerSecond: number? = nil
		if MatchService.getPhase() == Constants.MatchPhase.InProgress then
			local character = player.Character
			local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
			if root ~= nil and root:IsA("BasePart") then
				local zone = MapService.findEnergyZone((root :: BasePart).Position)
				if zone ~= nil then
					inZone = true
					zoneRegenPerSecond = zone.RegenPerSecond
				end
			end
		end

		EnergyService.update(player, deltaSeconds, inZone, zoneRegenPerSecond)
	end

	MatchService.tick(deltaSeconds)
end)

-- ────────────────────────────── 5) 플레이어 입장 / 퇴장 ──────────────────────────────
-- 데이터는 1단계처럼 메모리 프로필만 준비합니다(DataStore 실연동은 5단계 예정).

local function onCharacterSpawned(player: Player): ()
	MovementService.onCharacterAdded(player)
	EnergyService.resetForRespawn(player)
	log("캐릭터 스폰 준비 — " .. player.Name .. " (걷기 " .. tostring(Config.Movement.WalkSpeed) .. ", 점프 " .. tostring(Config.Movement.JumpPower) .. ")")
end

local function onPlayerAdded(player: Player): ()
	if DataService.getProfile(player) ~= nil then
		return
	end
	local profile = DataService.loadProfile(player)
	EnergyService.ensure(player)
	MovementService.ensure(player)

	if player.Character ~= nil then
		onCharacterSpawned(player)
	end
	player.CharacterAdded:Connect(function(_character: Model)
		onCharacterSpawned(player)
	end)

	log("플레이어 준비 완료 — " .. player.Name .. " (펄스 색상 " .. tostring(profile.PulseColor) .. ")")
end

local function onPlayerRemoving(player: Player): ()
	MatchService.unregisterPlayer(player)
	MovementService.remove(player)
	EnergyService.remove(player)
	DataService.releaseProfile(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, existingPlayer in Players:GetPlayers() do
	onPlayerAdded(existingPlayer)
end

-- ────────────────────────────── 6) 요청 수신 · 검증 · 분배 ──────────────────────────────

local function respond(player: Player, response: { [string]: any }): ()
	actionResponse:FireClient(player, response)
end

-- payload.direction({X,Y,Z})을 숫자 표로 꺼냅니다. 없으면 (nil, true) → 서버가 캐릭터 정면으로 대체.
-- 반환: (방향 표 또는 nil, 형식이 올바른지)
local function readDirection(payload: any): (any?, boolean)
	if type(payload) ~= "table" then
		return nil, false
	end
	local raw = payload.direction
	if raw == nil then
		return nil, true
	end
	if type(raw) ~= "table" then
		return nil, false
	end
	local x, y, z = raw.X, raw.Y, raw.Z
	if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then
		return nil, false
	end
	return { X = x, Y = y, Z = z }, true
end

local KNOWN_ACTIONS: { [string]: boolean } = {
	[Constants.Actions.Dash] = true,
	[Constants.Actions.Sprint] = true,
	[Constants.Actions.Shield] = true,
	[Constants.Actions.Fire] = true,
	[Constants.Actions.SwitchWeapon] = true,
}

actionRequest.OnServerEvent:Connect(function(player: Player, request: any)
	-- 1) 형식 검사
	if type(request) ~= "table" or type(request.action) ~= "string" then
		respond(player, { ok = false, code = Constants.Errors.InvalidPayload })
		return
	end
	local action = request.action
	local payload = request.payload
	if payload ~= nil and type(payload) ~= "table" then
		respond(player, { ok = false, code = Constants.Errors.InvalidPayload, action = action })
		return
	end

	-- 2) RequestState: 1단계부터 이어진 연결 확인 핸드셰이크(속도 제한 예외). 현재 상태 스냅샷을 돌려줍니다.
	if action == Constants.Actions.RequestState then
		local entry = EnergyService.ensure(player)
		sendPlayerState(player)
		respond(player, {
			ok = true,
			code = Constants.Errors.Ok,
			action = action,
			energy = entry.Current,
			maxEnergy = entry.Max,
		})
		return
	end

	-- 3) 허용된 Action인지
	if not KNOWN_ACTIONS[action] then
		respond(player, { ok = false, code = Constants.Errors.UnknownAction, action = action })
		return
	end

	-- 4) 요청 속도 제한 — 대시는 MovementService.requestDash 내부의 대시 전용 버킷으로 제한합니다.
	if action ~= Constants.Actions.Dash then
		if not MovementService.checkRateLimit(player) then
			respond(player, { ok = false, code = Constants.Errors.RateLimited, action = action })
			return
		end
	end

	-- 5) 대시
	if action == Constants.Actions.Dash then
		local direction, directionOk = readDirection(payload)
		if not directionOk then
			respond(player, { ok = false, code = Constants.Errors.InvalidDirection, action = action })
			return
		end
		local ok, code, info = MovementService.requestDash(player, direction)
		respond(player, {
			ok = ok,
			code = code,
			action = action,
			distance = if info ~= nil then info.distance else nil,
			dashCooldownRemaining = MovementService.getDashCooldownRemaining(player),
		})
		return
	end

	-- 6) 달리기 (Shift 누름/뗌)
	if action == Constants.Actions.Sprint then
		local sprinting = if payload ~= nil then payload.sprinting else nil
		if type(sprinting) ~= "boolean" then
			respond(player, { ok = false, code = Constants.Errors.InvalidPayload, action = action })
			return
		end
		local ok, code = MovementService.setSprint(player, sprinting)
		respond(player, { ok = ok, code = code, action = action })
		return
	end

	-- 7) Shield · Fire · SwitchWeapon: 3~4단계에서 구현 예정
	respond(player, { ok = false, code = Constants.Errors.NotImplemented, action = action })
end)

-- ────────────────────────────── 7) 안전 종료 ──────────────────────────────

game:BindToClose(function()
	log("서버 종료 — 플레이어 상태 정리")
	for _, player in Players:GetPlayers() do
		MatchService.unregisterPlayer(player)
		MovementService.remove(player)
		EnergyService.remove(player)
		DataService.releaseProfile(player)
	end
end)

-- ────────────────────────────── 8) 준비 완료 ──────────────────────────────

Net.setServerReady(true)
log(
	"2단계 초기화 완료 — PULSE v"
		.. Config.Version
		.. " / 걷기 "
		.. tostring(Config.Movement.WalkSpeed)
		.. " · 달리기 "
		.. tostring(Config.Movement.SprintSpeed)
		.. " · 점프 "
		.. tostring(Config.Movement.JumpPower)
		.. " / 대시 "
		.. tostring(Config.Dash.Speed)
		.. " studs/s × "
		.. tostring(Config.Dash.Duration)
		.. "초 (에너지 "
		.. tostring(Config.Energy.DashCost)
		.. ", 쿨다운 "
		.. tostring(Config.Dash.Cooldown)
		.. "초) / 무기 "
		.. tostring(#Config.WeaponOrder)
		.. "종 / 모드 "
		.. tostring(#Config.ModeOrder)
		.. "종 / 맵 "
		.. tostring(MapService.getCurrentMapId())
)
