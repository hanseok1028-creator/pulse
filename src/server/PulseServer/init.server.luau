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

	5단계에서 붙은 것 (GRID 3D 맵 · 매치 8단계 · 로비/결과 UI · 팀/리스폰/승패)
	  · MatchService 훅 배선: 준비(팀·스폰·상태/무기/에너지 초기화·이동 고정) · 리스폰(재생성·상태 초기화·선택 스폰)
	    · 시작(이동 고정 해제) · 종료(충전 취소·실드 해제·고정) · 로비(부활·로비 스폰·고정 해제) · 위치 공급 · 전적 기록 · 결과 방송.
	  · LobbyRequest RemoteFunction → LobbyService.handle(검증) → MatchService. GetMatchState/GetPlayerState 핸들러.
	  · Players.CharacterAutoLoads = false — 입장·부활 때 서버가 LoadCharacter + PivotTo로 배정 스폰에 배치.
	  · ActionService.setParticipantChecker — 경기 진행 중에는 참가자만 행동 요청 허용(관전자 차단).
	  · Heartbeat에서 카운트다운/종료/결과 동안 참가자 이동 고정 유지 + MatchService.tick(카운트다운·경기 시간·리스폰·결과).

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

-- 5단계: 부활(리스폰) 시점과 위치를 서버 MatchService가 정하도록 자동 캐릭터 재생성을 끕니다.
--   (입장·부활 때 init.server가 직접 player:LoadCharacter()를 부르고 배정된 스폰으로 옮깁니다)
Players.CharacterAutoLoads = false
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
local LobbyService = require(script:WaitForChild("LobbyService"))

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
-- 5단계: 경기 결과(서버 → 전체) · 로비 요청(클라이언트 → 서버 RemoteFunction)
local matchResult = Net.ensureRemoteEvent(Constants.Remotes.Events.MatchResult)
local lobbyRequest = Net.ensureRemoteFunction(Constants.Remotes.Functions.LobbyRequest)
local getMatchStateRemote = Net.ensureRemoteFunction(Constants.Remotes.Functions.GetMatchState)
local getPlayerStateRemote = Net.ensureRemoteFunction(Constants.Remotes.Functions.GetPlayerState)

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
LobbyService.init()

-- ────────────────────────────── 4) 상태 변경 → 클라이언트 알림 ──────────────────────────────

-- 서버가 가진 에너지·실드·충전 구역·이동 상태를 한 번에 묶어 PlayerStateChanged로 보냅니다.
-- (클라이언트는 이 값으로 HUD 에너지 바·대시/실드 상태·충전 표시를 표시만 합니다.)
-- 6단계: 직전 전송과 같은 값이면 RemoteEvent를 다시 쓰지 않습니다(변경분만 전송 — 대역폭 절감).
local lastStateSignature: { [number]: string } = {}

local function roundTo(value: number, digits: number): number
	local mult = 10 ^ digits
	return math.floor(value * mult + 0.5) / mult
end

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

	-- 6단계: 변경분만 전송하기 위한 경량 서명
	local signature = table.concat({
		tostring(roundTo(entry.Current, 1)),
		tostring(shieldActiveNow),
		tostring(roundTo(shieldRemaining, 2)),
		tostring(roundTo(shieldCooldownRemaining, 2)),
		tostring(dashAvailable),
		tostring(shieldAvailable),
		tostring(snapshot.Sprinting),
		tostring(snapshot.Dashing),
		tostring(snapshot.MoveMode),
		tostring(roundTo(snapshot.DashCooldownRemaining, 2)),
		tostring(zoneLabel),
		tostring(chargingRate),
		tostring(zoneRegen),
		tostring(isCharging),
		tostring(weaponId),
		tostring(charging),
		tostring(roundTo(chargeRatio, 2)),
		tostring(chargeStage),
		tostring(attackState),
		tostring(roundTo(attackCooldownRemaining, 2)),
		tostring(stats.kills),
		tostring(stats.deaths),
		tostring(stats.score),
		tostring(stats.streak),
		tostring(stats.maxStreak),
	}, "|")
	if lastStateSignature[player.UserId] == signature then
		return
	end
	lastStateSignature[player.UserId] = signature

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

-- 6단계: 매치 스냅샷 변경분만 전송 + 로비 3D 무대는 로비 상태에서만 보이게 합니다.
local lastMatchSignature = ""

local function buildMatchSignature(state: any): string
	local parts: { string } = {
		tostring(state.Phase),
		tostring(state.ModeId),
		tostring(state.PlayerCount),
		tostring(if state.CountdownRemaining > 0 then math.ceil(state.CountdownRemaining) else 0),
		tostring(math.ceil(tonumber(state.RemainingSeconds) or 0)),
		tostring(state.ScoreLimit),
	}
	if type(state.TeamScores) == "table" then
		table.insert(parts, tostring(state.TeamScores["TeamA"] or 0) .. ":" .. tostring(state.TeamScores["TeamB"] or 0))
	end
	if type(state.Scoreboard) == "table" then
		for _, entry in state.Scoreboard do
			table.insert(
				parts,
				tostring(entry.userId)
					.. ":"
					.. tostring(entry.score)
					.. ":"
					.. tostring(entry.kills)
					.. ":"
					.. tostring(entry.deaths)
					.. ":"
					.. tostring(entry.maxStreak)
					.. ":"
					.. tostring(entry.teamId)
			)
		end
	end
	if type(state.Participants) == "table" then
		table.insert(parts, table.concat(state.Participants, ","))
	end
	if state.Result ~= nil then
		table.insert(
			parts,
			"R:"
				.. tostring(state.Result.reason)
				.. ":"
				.. tostring(state.Result.winnerTeam)
				.. ":"
				.. tostring(state.Result.draw)
				.. ":"
				.. tostring(state.Result.cancelled)
				.. ":"
				.. tostring(state.Result.ranked)
				.. ":"
				.. table.concat(state.Result.winnerUserIds or {}, ",")
		)
	end
	-- 6.2: 세션 기록(전적)이 바뀔 때도 클라이언트 현황판·전적 팝업이 갱신되게 서명에 포함합니다.
	if type(state.SessionRecords) == "table" then
		for _, record in state.SessionRecords do
			table.insert(
				parts,
				"S:"
					.. tostring(record.userId)
					.. ":"
					.. tostring(record.wins)
					.. ":"
					.. tostring(record.matches)
					.. ":"
					.. tostring(record.kills)
					.. ":"
					.. tostring(record.deaths)
			)
		end
	end
	return table.concat(parts, "|")
end

MatchService.onChanged(function(matchState: any)
	local phase = matchState.Phase
	local lobbyVisible = phase == "Idle" or phase == "Waiting" or phase == "Returning"
	MapService.setLobbyStageVisible(lobbyVisible)
	-- 6.2: 로비면 밝은 주간 조명, 매치면 기존 GRID 아레나 조명 (리스폰·로비 복귀 포함)
	MapService.setLobbyLighting(lobbyVisible)
	-- 6.2: 현재 선택된 모드의 포탈만 밝게 강조
	MapService.setLobbyPortalSelected(matchState.ModeId)
	local signature = buildMatchSignature(matchState)
	if signature == lastMatchSignature then
		return
	end
	lastMatchSignature = signature
	matchStateChanged:FireAllClients(matchState)
end)

-- 6.2: 서버 시작 상태 — 로비 조명·기본 모드 포탈 강조를 바로 맞춥니다.
MapService.setLobbyLighting(true)
MapService.setLobbyPortalSelected(MatchService.getModeId())
-- 6.2: 현황판·전적 팝업용 서버 세션 누적 기록 공급자 (DataService 메모리 프로필 · DataStore 실연동 없음)
MatchService.setSessionRecordsProvider(DataService.buildSessionRecords)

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

-- ────────────────────────────── 4-1) 5단계 매치 훅 · 로비 · 결과 ──────────────────────────────

local BASE_HEALTH = Config.Character.BaseHealth
-- 6단계 수정: 로비 단계에서 이 높이 아래로 떨어지면 로비 스폰으로 되돌립니다(경계 가드가 막지만 만약을 위한 보완).
local LOBBY_FALL_RECOVER_Y = Config.Lobby.Center.Y - 20

local function getHumanoidOf(player: Player): Humanoid?
	local character = player.Character
	if character == nil then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

local function getRootOf(player: Player): BasePart?
	local character = player.Character
	if character == nil then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil and root:IsA("BasePart") then
		return root :: BasePart
	end
	return nil
end

local function teleportToSpawn(player: Player, spawn: Types.SpawnPointSpec): ()
	local character = player.Character
	if character == nil then
		return
	end
	local target = CFrame.new(Vector3.new(spawn.Position.X, spawn.Position.Y, spawn.Position.Z))
	local ok, err = pcall(function()
		character:PivotTo(target)
	end)
	if not ok then
		warn("[PulseServer] 스폰 이동 실패 — " .. tostring(player.Name) .. ": " .. tostring(err))
	end
end

-- 캐릭터 생성(입장·부활). CharacterAutoLoads=false 환경에서 서버가 직접 부릅니다.
local function loadCharacter(player: Player): boolean
	local ok, err = pcall(function()
		(player :: any):LoadCharacter()
	end)
	if not ok then
		warn("[PulseServer] 캐릭터 생성 실패 — " .. tostring(player.Name) .. ": " .. tostring(err))
	end
	return ok
end

-- 이동 고정: 카운트다운·경기 종료·결과 화면 동안 걸음·점프를 0으로 (서버가 Humanoid 값을 직접 제어)
local function freezeCharacter(player: Player, frozen: boolean): ()
	local humanoid = getHumanoidOf(player)
	if humanoid == nil or humanoid.Health <= 0 then
		return
	end
	if frozen then
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.UseJumpPower = true
	else
		humanoid.UseJumpPower = Config.Movement.UseJumpPower
		humanoid.JumpPower = Config.Movement.JumpPower
		humanoid.WalkSpeed = Config.Movement.WalkSpeed
	end
end

-- 플레이어 1명의 경기 상태 초기화: 실드 구체 제거 · 에너지/실드 · 무기 · 이동 · 사망 표시 · 체력 · 스폰 이동
local function resetPlayerForMatch(player: Player, spawn: Types.SpawnPointSpec, fullWeaponReset: boolean): ()
	ShieldVisualService.detach(player)
	EnergyService.resetForRespawn(player)
	if fullWeaponReset then
		CombatService.resetForMatch(player)
	else
		CombatService.onCharacterAdded(player)
	end
	MovementService.onCharacterAdded(player)
	ScoreService.resetForRespawn(player)
	local humanoid = getHumanoidOf(player)
	if humanoid ~= nil then
		humanoid.Health = BASE_HEALTH
	end
	teleportToSpawn(player, spawn)
end

-- 로비/대기 중인 플레이어가 설 자리 (6단계: GRID 밖 로비 3D 전시 무대 위 8자리 · UserId로 배번)
local function lobbySpawnFor(player: Player): Types.SpawnPointSpec?
	local stageSpawn = MapService.getLobbySpawnPoint(player)
	if stageSpawn ~= nil then
		return stageSpawn
	end
	local spawns = MapService.getSpawnPoints()
	if #spawns == 0 then
		return nil
	end
	local index = (player.UserId % #spawns) + 1
	return spawns[index]
end

-- 경기 준비(Starting): 팀·스폰이 정해진 뒤 참가자마다 상태 초기화 + 배정 스폰 이동 + 카운트다운 동안 이동 고정
MatchService.setPrepareHook(function(player: Player, spawn: Types.SpawnPointSpec)
	if player.Character == nil or getHumanoidOf(player) == nil then
		loadCharacter(player)
	end
	resetPlayerForMatch(player, spawn, true)
	freezeCharacter(player, true)
end)

-- 리스폰: 캐릭터가 죽었으면 다시 불러오고, 에너지·실드·무기 상태를 초기화한 뒤 선택된 스폰으로 이동
MatchService.setRespawnHook(function(player: Player, spawn: Types.SpawnPointSpec)
	local humanoid = getHumanoidOf(player)
	if player.Character == nil or humanoid == nil or humanoid.Health <= 0 then
		loadCharacter(player)
	end
	resetPlayerForMatch(player, spawn, false)
	freezeCharacter(player, false)
end)

-- 카운트다운 종료 → 경기 진행: 이동 고정 해제 (이동 가능 · 공격 가능)
MatchService.setMatchStartHook(function()
	MovementService.setMoveLocked(false)
	for _, player in Players:GetPlayers() do
		if MatchService.isParticipant(player) then
			local humanoid = getHumanoidOf(player)
			if humanoid ~= nil and humanoid.Health > 0 then
				MovementService.onCharacterAdded(player)
				freezeCharacter(player, false)
			end
		end
	end
end)

-- 경기 종료: 진행 중인 충전 취소 · 실드 해제 · 이동 고정 (모든 공격은 CombatService가 NOT_IN_MATCH로 차단)
MatchService.setMatchEndedHook(function(_reason: string)
	MovementService.setMoveLocked(true)
	for _, player in Players:GetPlayers() do
		CombatService.cancelCharge(player)
		if MatchService.isParticipant(player) then
			EnergyService.deactivateShield(player)
			freezeCharacter(player, true)
		end
	end
end)

-- 로비 복귀(결과 화면 종료 · 카운트다운 취소): 이동 고정 해제 · 쓰러진 캐릭터 부활 · 로비 스폰으로 이동 + 자유 이동/달리기 복귀
MatchService.setLobbyHook(function()
	MovementService.setMoveLocked(false)
	for _, player in Players:GetPlayers() do
		local humanoid = getHumanoidOf(player)
		local needsReload = player.Character == nil or humanoid == nil or humanoid.Health <= 0
		if needsReload then
			if not loadCharacter(player) then
				continue
			end
		end
		local spawn = lobbySpawnFor(player)
		if spawn ~= nil and MatchService.getAssignedSpawn(player) == nil then
			teleportToSpawn(player, spawn)
		end
		ShieldVisualService.detach(player)
		EnergyService.resetForRespawn(player)
		CombatService.onCharacterAdded(player)
		MovementService.onCharacterAdded(player)
		ScoreService.resetForRespawn(player)
		freezeCharacter(player, false)
	end
end)

MatchService.setPositionProvider(function(player: Player): Vector3?
	local root = getRootOf(player)
	if root ~= nil then
		return root.Position
	end
	return nil
end)

-- 유효 경기(개인전·1대1·2대2)만 전적 반영. 연습장·중단 경기는 MatchService가 훅을 부르지 않고 여기서도 한 번 더 막습니다.
MatchService.setResultRecorder(function(player: Player, result: Types.MatchResult, entry: Types.ScoreboardEntry, won: boolean)
	if not result.ranked then
		return
	end
	DataService.recordMatchResult(player, won, entry.kills, entry.deaths)
end)

-- 결과 표시(Result 진입) → 모든 클라이언트에 결과 전송
MatchService.onResult(function(result: Types.MatchResult)
	matchResult:FireAllClients(result)
end)

-- 6단계: 경기 진행 중(InProgress) 참가자만 행동 요청을 허용합니다.
--   로비·카운트다운·결과 화면에서는 대시·실드·발사·무기 교체를 모두 차단합니다(전투 입력 차단).
ActionService.setParticipantChecker(function(player: Player): boolean
	return MatchService.getPhase() == Constants.MatchPhase.InProgress and MatchService.isParticipant(player)
end)

-- 6.3: 로비 자유 이동 단계(Idle/Waiting/Returning)에서는 달리기(Sprint)만 허용합니다(걷기 16 ↔ 달리기 22).
--   · 로비에서 움직이거나 달려도 MatchService가 매치를 자동 시작하지 않습니다.
--   · 카운트다운·종료·결과 화면은 MovementService 이동 고정이 Sprint까지 막습니다(MOVE_LOCKED).
ActionService.setLobbySprintChecker(function(_player: Player): boolean
	local phase = MatchService.getPhase()
	return phase == Constants.MatchPhase.Idle or phase == Constants.MatchPhase.Waiting or phase == Constants.MatchPhase.Returning
end)

-- 로비 요청(RemoteFunction) — 검증은 LobbyService, 실제 상태 변경은 MatchService만 합니다.
lobbyRequest.OnServerInvoke = function(player: Player, request: any): { [string]: any }
	local ok, response = pcall(LobbyService.handle, player, request)
	if not ok then
		warn("[PulseServer] LobbyRequest 처리 오류: " .. tostring(response))
		return { ok = false, code = Constants.Errors.InvalidPayload }
	end
	return response :: { [string]: any }
end

-- 5단계: 매치 상태 스냅샷 조회 (클라이언트가 처음 화면을 맞출 때 · 재확인용)
getMatchStateRemote.OnServerInvoke = function(_player: Player): any
	return MatchService.getState()
end

-- 내 상태 스냅샷 조회 (1단계부터 예약된 RemoteFunction 연결)
getPlayerStateRemote.OnServerInvoke = function(player: Player): any
	local entry = EnergyService.get(player)
	local stats = ScoreService.getStats(player)
	return {
		userId = player.UserId,
		energy = if entry ~= nil then entry.Current else Config.Energy.Max,
		maxEnergy = Config.Energy.Max,
		weaponId = CombatService.getWeaponId(player),
		kills = stats.kills,
		deaths = stats.deaths,
		score = stats.score,
		teamId = MatchService.getTeam(player),
		matchScore = MatchService.getMatchScore(player),
	}
end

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

		-- 6단계 수정: 로비(Idle/Waiting/Returning)에서 데크 밖으로 떨어지면 로비 스폰으로 복구합니다.
		if alive and rootPart ~= nil and rootPart.Position.Y < LOBBY_FALL_RECOVER_Y then
			local phaseNow = MatchService.getPhase()
			local lobbyPhase = phaseNow == Constants.MatchPhase.Idle or phaseNow == Constants.MatchPhase.Waiting or phaseNow == Constants.MatchPhase.Returning
			if lobbyPhase then
				local recoverSpawn = lobbySpawnFor(player)
				if recoverSpawn ~= nil then
					teleportToSpawn(player, recoverSpawn)
				end
			end
		end

		-- 5단계: 카운트다운·경기 종료·결과 화면 동안 참가자 이동 고정 유지 (재설정이 있어도 매 프레임 다시 0)
		if alive and humanoid ~= nil and MatchService.isMovementLocked() and MatchService.isParticipant(player) then
			if humanoid.WalkSpeed ~= 0 then
				humanoid.WalkSpeed = 0
			end
			if humanoid.JumpPower ~= 0 then
				humanoid.JumpPower = 0
				humanoid.UseJumpPower = true
			end
		end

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

	-- 5단계: 스폰 위치 — 진행 중 경기 참가자는 배정 스폰, 그 외는 로비 스폰으로 이동
	local spawn: Types.SpawnPointSpec? = nil
	local spawnPhase = MatchService.getPhase()
	if
		(spawnPhase == Constants.MatchPhase.Starting or spawnPhase == Constants.MatchPhase.Countdown or spawnPhase == Constants.MatchPhase.InProgress)
		and MatchService.isParticipant(player)
	then
		local assigned = MatchService.getAssignedSpawn(player)
		if assigned ~= nil then
			spawn = MapService.getSpawnPoint(assigned)
		end
	end
	if spawn == nil then
		spawn = lobbySpawnFor(player)
	end
	if spawn ~= nil then
		teleportToSpawn(player, spawn)
	end
	if MatchService.isMovementLocked() and MatchService.isParticipant(player) then
		freezeCharacter(player, true)
	end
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

	if player.Character ~= nil then
		onCharacterSpawned(player)
	else
		-- 5단계: Players.CharacterAutoLoads = false 이므로 입장 시 서버가 직접 캐릭터를 만듭니다.
		loadCharacter(player)
	end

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
	lastStateSignature[player.UserId] = nil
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
	"6단계 초기화 완료 — PULSE v"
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
		.. " / 매치 5단계: 카운트다운 "
		.. tostring(Config.Match.CountdownSeconds)
		.. "초 · 목표 점수 15 · 경기 180초 · 실내 3D 허브 로비(에너지 코어 · 터미널 4종 · 전시 구역) · GRID 3D 맵 준비 완료 · 6단계 완성도(사운드 "
		.. tostring(#Config.SoundKeys)
		.. "키 · 애니메이션 절차적 모션 · 이펙트 풀 · 로비 3D 전시 무대 · 이탈 승리 규칙) 준비 완료"
)

