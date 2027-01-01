--!strict
--[[
	PULSE · PulseServer (Script / ServerScriptService.PulseServer/init.server.luau)
	────────────────────────────────────────────────────────────────────────
	서버의 시작점입니다. Roblox가 서버에서 이 스크립트를 자동으로 실행합니다.

	부팅 순서
	  1) Config.validate() — 수치 정합성 검사 (문제가 있으면 서버 시작을 멈추고 경고)
	  2) Net.ensureAllRemotes() — ReplicatedStorage.PulseRemotes 안에 Remote 준비
	  3) 서비스 초기화: Data → Map(테스트 구역 + 충전 구역 A/B/C) → Energy → Movement → Match → Combat
	                   → ShieldVisual(3D 실드 구체) → Action(요청 검증·분배)
	  4) 상태 변경 → 클라이언트 알림(RemoteEvent) 연결 + Heartbeat 주기 루프
	       · MovementService.step(dt)        — 진행 중인 대시 이동
	       · EnergyService.setChargingZone   — 매 프레임 좌표로 충전 구역 A/B/C 판정(매치 상태 무관)
	       · EnergyService.update(dt, …)     — 실드 만료 · 대시/실드 후 2.5초 지연 뒤 10/s 자동 충전
	                                           + 충전 구역이면 구역 회복량 합산(A 30 · B/C 20 /s)
	       · MapService.applyZoneOccupancy   — 구역 점유 인원 표시(0.25초 간격)
	       · MatchService.tick(dt)           — 매치 남은 시간
	  5) 플레이어 입장/퇴장·캐릭터 스폰 처리 — 첫 스폰·부활 시 이동 상태/에너지/실드 초기화, 퇴장 시 전부 정리
	  6) ActionRequest 수신 → ActionService.handle(검증) → ActionResponse
	       (Dash · Sprint · Shield · RequestState 처리, Fire · SwitchWeapon은 4단계 예정)
	  7) Net.setServerReady(true) — 클라이언트에게 준비 완료 신호

	3단계에서 실제로 동작하는 것
	  · 실드(40): 서버가 지속 3.5초 + 종료 후 재사용 대기 2.5초를 관리하고, 활성 중에는
	    캐릭터에 3D 실드 구체(ShieldVisualService)를 붙이며 공격 차단 판정(CombatService.validateHit)이 피해 0 · blocked.
	  · 충전 구역 A/B/C: Workspace.PulseEnergyZones 파트 3곳 + 매 프레임 좌표 판정 + 구역 안이면 추가 회복,
	    구역 밖이면 즉시 중단. 점유 인원(OccupiedCount)에 따라 파트 밝기·투명도·라벨이 바뀜니다.
	  · 이동·달리기·점프·대시는 실드 중에도 그대로 동작합니다(이동 속도를 바꾸지 않음).

	4단계에서 붙은 것 (무기 3종 · 서버 전투 · 실드 연동 · 점수)
	  · CombatService: Fire(토큰 버킷 · 무기별 쿨다운 · 방향 검증 · 벽 레이캐스트 · 대상 판정 · TakeDamage),
	    CHARGER 서버 충전(ChargeStart → Fire), SwitchWeapon, 실드 차단 시 공격자·방어자 양쪽 피드백.
	  · ScoreService: 플레이어별 처치·사망·점수·연속 처치·피해량·명중·실드 방어 기록,
	    킬 피드(KillFeed RemoteEvent FireAllClients), 경기 종료 통계 요약(getSummary · MatchService 연동).
	  · Heartbeat: 대시·사망 시 진행 중인 CHARGER 충전 자동 취소, 상태 변경 시 PlayerStateChanged에
	    무기·공격 상태·충전 비율·점수 포함.

	자식 ModuleScript:
	    DataService · MapService · EnergyService · MovementService · MatchService · ScoreService ·
	    CombatService · ShieldVisualService · ActionService
]]--

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Types = require(ReplicatedStorage.PulseShared.Types)
local Net = require(ReplicatedStorage.PulseShared.Net)

local DataService = require(script:WaitForChild("DataService"))
local MapService = require(script:WaitForChild("MapService"))
local EnergyService = require(script:WaitForChild("EnergyService"))
local MovementService = require(script:WaitForChild("MovementService"))
local MatchService = require(script:WaitForChild("MatchService"))
local ScoreService = require(script:WaitForChild("ScoreService"))
local CombatService = require(script:WaitForChild("CombatService"))
local ShieldVisualService = require(script:WaitForChild("ShieldVisualService"))
local ActionService = require(script:WaitForChild("ActionService"))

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
local combatFeedback = Net.ensureRemoteEvent(Constants.Remotes.Events.CombatFeedback)
local killFeed = Net.ensureRemoteEvent(Constants.Remotes.Events.KillFeed)

-- ────────────────────────────── 3) 서비스 초기화 ──────────────────────────────
-- 순서 중요: Data → Map → Energy → Movement → Match → Score → Combat → ShieldVisual → Action

DataService.init()
MapService.init()
EnergyService.init()
MovementService.init()
MatchService.init()
ScoreService.init()
CombatService.init()
ShieldVisualService.init()
ActionService.init()

-- ────────────────────────────── 4) 상태 변경 → 클라이언트 알림 ──────────────────────────────

-- 서버가 가진 에너지·실드·충전 구역·이동 상태를 한 번에 묶어 PlayerStateChanged로 보냅니다.
-- (클라이언트는 이 값으로 HUD 에너지 바·대시/실드 상태·충전 표시를 표시만 합니다.)
local function sendPlayerState(player: Player): ()
	local entry = EnergyService.get(player)
	if entry == nil then
		return
	end
	local time = os.clock()
	local snapshot = MovementService.getSnapshot(player, time)

	local shieldActiveNow = EnergyService.isShieldActive(player, time)
	local shieldRemaining = EnergyService.getShieldRemaining(player, time)
	local shieldCooldownRemaining = EnergyService.getShieldCooldownRemaining(player, time)
	local dashAvailable = snapshot.DashCooldownRemaining <= 0 and entry.Current >= Config.Energy.DashCost
	local shieldAvailable = EnergyService.canActivateShield(player, time)

	-- 충전 구역 표시 값: 구역 안이면 기본 10/s + 구역 회복량이 적용됩니다.
	local zoneLabel = entry.ChargingZoneLabel
	local zoneRegen = entry.ZoneRegenPerSecond
	local chargingRate = if zoneLabel ~= nil then Config.Energy.AutoRegenPerSecond + zoneRegen else 0
	local isCharging = zoneLabel ~= nil and entry.Current < entry.Max

	-- 4단계: 무기·공격 상태·충전·점수
	local weaponId = CombatService.getWeaponId(player)
	local charging = CombatService.isCharging(player)
	local chargeRatio = if charging then CombatService.getChargeRatio(player, time) else 0
	local chargeStage = if charging then CombatService.getChargeStage(chargeRatio) else 0
	local attackState = CombatService.getAttackState(player, time)
	local attackCooldownRemaining = CombatService.getCooldownRemaining(player, time)
	local stats = ScoreService.getStats(player)

	-- 서버 값 확인용 속성 (Studio Explorer에서도 보임)
	player:SetAttribute(Constants.Attributes.Energy, entry.Current)
	player:SetAttribute(Constants.Attributes.MaxEnergy, entry.Max)
	player:SetAttribute(Constants.Attributes.ShieldActive, shieldActiveNow)
	player:SetAttribute(Constants.Attributes.ShieldRemaining, shieldRemaining)
	player:SetAttribute(Constants.Attributes.ShieldCooldown, shieldCooldownRemaining)
	player:SetAttribute(Constants.Attributes.ChargingZone, if zoneLabel ~= nil then zoneLabel else "")
	player:SetAttribute(Constants.Attributes.ChargingRate, zoneRegen)
	player:SetAttribute(Constants.Attributes.Sprinting, snapshot.Sprinting)
	player:SetAttribute(Constants.Attributes.Dashing, snapshot.Dashing)
	player:SetAttribute(Constants.Attributes.WeaponId, weaponId)
	player:SetAttribute(Constants.Attributes.Charging, charging)
	player:SetAttribute(Constants.Attributes.Kills, stats.kills)
	player:SetAttribute(Constants.Attributes.Deaths, stats.deaths)
	player:SetAttribute(Constants.Attributes.Score, stats.score)
	player:SetAttribute(Constants.Attributes.Streak, stats.streak)

	playerStateChanged:FireClient(player, {
		userId = player.UserId,
		energy = entry.Current,
		maxEnergy = entry.Max,
		shieldActive = shieldActiveNow,
		shieldRemaining = shieldRemaining,
		shieldCooldownRemaining = shieldCooldownRemaining,
		dashAvailable = dashAvailable,
		shieldAvailable = shieldAvailable,
		sprinting = snapshot.Sprinting,
		dashing = snapshot.Dashing,
		moveMode = snapshot.MoveMode,
		airborne = snapshot.Airborne,
		dashCooldownRemaining = snapshot.DashCooldownRemaining,
		chargingZoneId = zoneLabel,
		chargingZoneName = entry.ChargingZoneName,
		chargingRate = chargingRate,
		zoneRegenPerSecond = zoneRegen,
		isCharging = isCharging,
		weaponId = weaponId,
		charging = charging,
		chargeRatio = chargeRatio,
		chargeStage = chargeStage,
		attackState = attackState,
		attackCooldownRemaining = attackCooldownRemaining,
		kills = stats.kills,
		deaths = stats.deaths,
		score = stats.score,
		streak = stats.streak,
		maxStreak = stats.maxStreak,
	})
end

EnergyService.setNotifier(function(player: Player, _entry: any)
	sendPlayerState(player)
end)

MovementService.setNotifier(function(player: Player, _snapshot: any)
	sendPlayerState(player)
end)

-- 3단계: 실드가 켜지면 3D 실드 구체를 붙이고, 꺼지면(만료·사망·부활·퇴장) 확실히 제거합니다.
EnergyService.setShieldVisualListener(function(player: Player, active: boolean)
	if active then
		ShieldVisualService.attach(player)
	else
		ShieldVisualService.detach(player)
	end
end)

MatchService.onChanged(function(matchState: any)
	matchStateChanged:FireAllClients(matchState)
end)

-- 4단계: CombatService 피드백(공격자·방어자·피격자 개인) · 전체 방송(처치) · 상태 변경 알림
CombatService.setFeedbackListener(function(player: Player, feedback: any)
	combatFeedback:FireClient(player, feedback)
end)
CombatService.setBroadcastListener(function(feedback: any)
	combatFeedback:FireAllClients(feedback)
end)
CombatService.setNotifier(function(player: Player)
	sendPlayerState(player)
end)

-- 4단계: 처치 알림(킬 피드) — ScoreService가 처치를 기록하면 모든 클라이언트에 보냅니다.
ScoreService.setKillFeedListener(function(entry: any)
	killFeed:FireAllClients(entry)
end)

-- 3단계: RequestState 요청이 오면 ActionService가 이 함수로 현재 상태 스냅샷을 보냅니다.
ActionService.setStateNotifier(sendPlayerState)

-- ────────────────────────────── 4-1) Heartbeat 주기 루프 ──────────────────────────────

-- 구역 라벨별 점유 인원을 다시 세어 MapService에 반영합니다(바뀐 구역만 파트 속성·빛·라벨 갱신).
local function recomputeZoneOccupancy(): ()
	local counts: { [string]: number } = {}
	for _, other in Players:GetPlayers() do
		local entry = EnergyService.get(other)
		if entry ~= nil and entry.ChargingZoneLabel ~= nil then
			local label = entry.ChargingZoneLabel :: string
			counts[label] = (counts[label] or 0) + 1
		end
	end
	MapService.applyZoneOccupancy(counts)
end

-- 플레이어가 마지막으로 서 있던 충전 구역 라벨("" = 구역 밖). 구역 진입/이탈 순간을 바로 알리려고 기억합니다.
local lastZoneLabel: { [number]: string } = {}
local occupancyAccumulator = 0

RunService.Heartbeat:Connect(function(deltaSeconds: number)
	if deltaSeconds <= 0 then
		return
	end

	-- 진행 중인 대시 이동 (서버가 CFrame을 직접 옮김 · 실드 중에도 그대로 동작)
	MovementService.step(deltaSeconds)

	for _, player in Players:GetPlayers() do
		local entry = EnergyService.get(player)
		if entry == nil then
			continue
		end

		local character = player.Character
		local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
		local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		local rootPart: BasePart? = if root ~= nil and root:IsA("BasePart") then root :: BasePart else nil
		local alive = humanoid ~= nil and humanoid.Health > 0

		-- 사망·캐릭터 제거: 켜져 있던 실드는 서버가 즉시 해제합니다(3D 구체 제거 + 상태 알림).
		if entry.ShieldActive and (not alive or rootPart == nil) then
			EnergyService.deactivateShield(player)
		end

		-- 4단계: 대시·사망·캐릭터 제거 시 진행 중인 CHARGER 충전을 취소합니다.
		if CombatService.isCharging(player) and (not alive or rootPart == nil or MovementService.isDashing(player)) then
			CombatService.cancelCharge(player)
		end

		-- 충전 구역 판정: 매치 상태와 무관하게 매 프레임 HumanoidRootPart 위치로 검사합니다.
		local zone: Types.EnergyZoneSpec? = nil
		if alive and rootPart ~= nil then
			zone = MapService.findEnergyZone(rootPart.Position)
		end
		EnergyService.setChargingZone(player, zone)

		local newLabel = if zone ~= nil then zone.Label else ""
		local previousLabel = lastZoneLabel[player.UserId] or ""
		local zoneChanged = newLabel ~= previousLabel
		if zoneChanged then
			lastZoneLabel[player.UserId] = newLabel
		end

		-- 구역 안이면 기본 10/s + 구역 회복량(A 30 · B/C 20), 밖이면 기본 10/s만. 최대 100 상한.
		EnergyService.update(player, deltaSeconds, zone ~= nil, if zone ~= nil then zone.RegenPerSecond else nil)

		-- 구역에 들어오거나 벗어난 순간에는 에너지 변화가 없어도 충전 표시를 바로 갱신합니다.
		if zoneChanged then
			sendPlayerState(player)
		end
	end

	-- 구역 점유 표시(파트 속성 OccupiedCount · 투명도 · 빛 밝기 · 라벨)는 ZoneTickSeconds 간격으로 갱신
	occupancyAccumulator += deltaSeconds
	if occupancyAccumulator >= Config.Energy.ZoneTickSeconds then
		occupancyAccumulator = 0
		recomputeZoneOccupancy()
	end

	MatchService.tick(deltaSeconds)
end)

-- ────────────────────────────── 5) 플레이어 입장 / 퇴장 ──────────────────────────────
-- 데이터는 1단계처럼 메모리 프로필만 준비합니다(DataStore 실연동은 5단계 예정).

-- 플레이어별 이벤트 연결(CharacterAdded · CharacterRemoving). 퇴장 시 직접 Disconnect로 정리합니다.
local playerConnections: { [number]: { RBXScriptConnection } } = {}

local function onCharacterSpawned(player: Player): ()
	-- 이전 캐릭터에 남은 실드 구체가 있으면 먼저 정리한 뒤 상태를 초기화합니다.
	ShieldVisualService.detach(player)
	MovementService.onCharacterAdded(player)
	EnergyService.resetForRespawn(player)
	-- 4단계: 무기 충전·쿨다운 정리 + 사망 표시 해제(누적 점수는 유지)
	CombatService.onCharacterAdded(player)
	ScoreService.resetForRespawn(player)
	log("캐릭터 스폰 준비 — " .. player.Name .. " (걷기 " .. tostring(Config.Movement.WalkSpeed) .. ", 점프 " .. tostring(Config.Movement.JumpPower) .. ")")
end

local function onPlayerAdded(player: Player): ()
	if DataService.getProfile(player) ~= nil then
		return
	end
	local profile = DataService.loadProfile(player)
	-- 3단계: 플레이어 개인 펄스 색(실드 구체 색)을 속성으로도 남겨 ShieldVisualService가 읽게 합니다.
	player:SetAttribute(Constants.Attributes.PulseColor, profile.PulseColor)
	EnergyService.ensure(player)
	MovementService.ensure(player)
	CombatService.ensure(player)
	ScoreService.ensure(player)
	lastZoneLabel[player.UserId] = ""

	if player.Character ~= nil then
		onCharacterSpawned(player)
	end
	local connections: { RBXScriptConnection } = {}
	table.insert(
		connections,
		player.CharacterAdded:Connect(function(_character: Model)
			onCharacterSpawned(player)
		end)
	)
	table.insert(
		connections,
		player.CharacterRemoving:Connect(function(_character: Model)
			-- 캐릭터가 사라지기 직전: 3D 실드 구체를 확실히 제거하고 실드 상태도 정리합니다.
			ShieldVisualService.detach(player)
			EnergyService.deactivateShield(player)
		end)
	)
	playerConnections[player.UserId] = connections

	log("플레이어 준비 완료 — " .. player.Name .. " (펄스 색상 " .. tostring(profile.PulseColor) .. ")")
end

local function onPlayerRemoving(player: Player): ()
	-- 연결 정리(캐릭터 이벤트)
	local connections = playerConnections[player.UserId]
	if connections ~= nil then
		for _, connection in connections do
			connection:Disconnect()
		end
		playerConnections[player.UserId] = nil
	end
	MatchService.unregisterPlayer(player)
	-- 3D 실드 구체 → 전투(충전·쿨다운, 이동 배율 원복) → 이동 → 에너지·실드 → 점수 순으로 정리합니다.
	ShieldVisualService.detach(player)
	CombatService.remove(player)
	MovementService.remove(player)
	EnergyService.remove(player)
	ScoreService.remove(player)
	lastZoneLabel[player.UserId] = nil
	DataService.releaseProfile(player)
	-- 퇴장한 플레이어가 쓰던 충전 구역 점유 표시를 즉시 정리합니다.
	recomputeZoneOccupancy()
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

-- 3~4단계: 요청 검증·분배는 ActionService가 맡습니다(형식 검사 → 허용 Action → payload 키 검사 →
-- 속도 제한 → Dash/Sprint/Shield/Fire/ChargeStart/ChargeCancel/SwitchWeapon/RequestState 처리).
actionRequest.OnServerEvent:Connect(function(player: Player, request: any)
	local ok, response = pcall(ActionService.handle, player, request)
	if not ok then
		warn("[PulseServer] ActionRequest 처리 오류: " .. tostring(response))
		respond(player, { ok = false, code = Constants.Errors.InvalidPayload })
		return
	end
	respond(player, response :: { [string]: any })
end)

-- ────────────────────────────── 7) 안전 종료 ──────────────────────────────

game:BindToClose(function()
	log("서버 종료 — 플레이어 상태 정리")
	for _, player in Players:GetPlayers() do
		local connections = playerConnections[player.UserId]
		if connections ~= nil then
			for _, connection in connections do
				connection:Disconnect()
			end
			playerConnections[player.UserId] = nil
		end
		MatchService.unregisterPlayer(player)
		ShieldVisualService.detach(player)
		CombatService.remove(player)
		MovementService.remove(player)
		EnergyService.remove(player)
		ScoreService.remove(player)
		DataService.releaseProfile(player)
	end
	MapService.resetZoneOccupancy()
end)

-- ────────────────────────────── 8) 준비 완료 ──────────────────────────────

Net.setServerReady(true)
log(
	"4단계 초기화 완료 — PULSE v"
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
		.. "초) / 실드 "
		.. tostring(Config.Energy.ShieldCost)
		.. " (지속 "
		.. tostring(Config.Energy.ShieldDurationSeconds)
		.. "초 + 재사용 대기 "
		.. tostring(Config.Energy.ShieldCooldownSeconds)
		.. "초) / 충전 구역 "
		.. tostring(#Config.Maps.GRID.EnergyZones)
		.. "곳(A 30/s · B/C 20/s) / 무기 "
		.. tostring(#Config.WeaponOrder)
		.. "종(BLASTER 25 · RAPID 8 · CHARGER 20~60) · 처치 점수 "
		.. tostring(Config.Scoring.KillScore)
		.. " / 맵 "
		.. tostring(MapService.getCurrentMapId())
)
