--[[
	PULSE · 5단계 GRID 3D 맵 · 게임 모드 · 매치 시스템 · 팀/리스폰/승패 · 로비/결과 검증 테스트
	────────────────────────────────────────────────────────────────────────
	run_match_test.py가 Types · Config · Constants · MapService · EnergyService · MovementService ·
	MatchService · ScoreService · CombatService · ActionService · LobbyService · DataService 원문과
	Roblox 스텁을 합쳐 실행합니다.

	사용자 필수 16항목 + GRID 맵 구조 + 로비 보안 검증
	  0) GRID 3D 맵 구조 (치수·스폰 8·충전 구역 3·경계·2층·램프·엄폐물·장식·바닥)
	  1) 게임 모드별 최소·최대 인원 (FFA 2~8 · DUEL 2 · 2V2(Duo) 4 · PRACTICE 1)
	  2) 인원 부족 시 경기 시작 차단
	  3) 카운트다운 (3초 · 이동 고정)
	  4) 경기 시작 준비 및 종료 · 결과 · 로비 복귀
	  5) 경기 시간 제한 (3분 180초 · 연습장 제한 없음)
	  6) 목표 점수(15점) 도달 시 즉시 종료 (개인전·팀전)
	  7) 시간 종료 시 승패 판정 (개인전·팀전)
	  8) 동점 처리 (무승부 — 개인전·0:0·팀전)
	  9) 2대2 팀 배정 (2:2 · 리스폰/재접속 후 유지)
	 10) 팀킬 방지 (같은 팀 피해 0 · 요청 차단 · 대상 탐색 제외 · 개인전 미적용)
	 11) 리스폰 시간 (3초 · 연습장 1초 · 경기 종료 후 중단)
	 12) 리스폰 위치 (적 근처 회피 · 거리 검증 · 팀전은 상대만 계산)
	 13) 경기 종료 후 공격 차단 (+ 관전자 차단 · 충전 취소 · 이동 고정)
	 14) 플레이어 퇴장 시 상태 정리 (+ 카운트다운 취소 · 중단 경기 전적 제외)
	 15) 연습장 승패 기록 제외 (전적·기록 미변경 · 시간/점수 판정 없음)
	 16) 여러 매치 상태의 독립성 (연속 매치에서 이전 점수·팀·리스폰 잔류 없음)
	 S) 로비 요청 · 서버 보안 검증 (허용 모드 · 잘못된 payload · 단계 위반)
]]

print("PULSE 5단계 GRID 3D 맵 · 매치 시스템 테스트 시작")

local Config = __M.Config
local Constants = __M.Constants
local MapService = __M.MapService
local EnergyService = __M.EnergyService
local MovementService = __M.MovementService
local MatchService = __M.MatchService
local ScoreService = __M.ScoreService
local CombatService = __M.CombatService
local ActionService = __M.ActionService
local LobbyService = __M.LobbyService
local DataService = __M.DataService

local passed = 0
local failed = 0
local failures: { string } = {}

local function check(name: string, condition: boolean, detail: any?): ()
	if condition then
		passed += 1
		print("  [PASS] " .. name)
	else
		failed += 1
		table.insert(failures, name .. (if detail ~= nil then " (" .. tostring(detail) .. ")" else ""))
		print("  [FAIL] " .. name .. (if detail ~= nil then "  → " .. tostring(detail) else ""))
	end
end

local function checkEq(name: string, actual: any, expected: any): ()
	if actual == expected then
		passed += 1
		print("  [PASS] " .. name .. " = " .. tostring(actual))
	else
		failed += 1
		table.insert(failures, name .. " (기대 " .. tostring(expected) .. ", 실제 " .. tostring(actual) .. ")")
		print("  [FAIL] " .. name .. " (기대 " .. tostring(expected) .. ", 실제 " .. tostring(actual) .. ")")
	end
end

local function checkApprox(name: string, actual: number, expected: number, eps: number?): ()
	local tolerance = if eps ~= nil then eps else 1e-6
	if math.abs(actual - expected) <= tolerance then
		passed += 1
		print("  [PASS] " .. name .. " ≈ " .. tostring(expected))
	else
		failed += 1
		local message = name .. " (기대 " .. tostring(expected) .. ", 실제 " .. tostring(actual) .. ")"
		table.insert(failures, message)
		print("  [FAIL] " .. message)
	end
end

local function approx(a: number, b: number, eps: number?): boolean
	local tolerance = if eps ~= nil then eps else 1e-6
	return math.abs(a - b) <= tolerance
end

-- ────────────────────────────── 초기화 ──────────────────────────────

MapService.init()
EnergyService.init()
MovementService.init()
MatchService.init()
ScoreService.init()
CombatService.init()
ActionService.init()
LobbyService.init()
DataService.init()
EnergyService.setNotifier(nil)
MovementService.setNotifier(nil)

local stateLog: { string } = {}
local resultEvents: { any } = {}
local prepareCalls: { any } = {}
local respawnCalls: { any } = {}
local recorded: { any } = {}
local positions: { [number]: any } = {}

local function clearLog(): ()
	stateLog = {}
	resultEvents = {}
	prepareCalls = {}
	respawnCalls = {}
	recorded = {}
end

MatchService.onChanged(function(state: any)
	table.insert(stateLog, state.Phase)
end)
MatchService.onResult(function(result: any)
	table.insert(resultEvents, result)
end)

-- 스텁 플레이어 (캐릭터 없음 — 매치 상태 로직 전용)
local nextUserId = 5000
local function allocId(): number
	nextUserId += 1
	return nextUserId
end

local trackedPlayers: { any } = {}
local trackedCombat: { any } = {}

local function makeBarePlayer(userId: number, displayName: string?): any
	local name = displayName or ("Tester" .. tostring(userId))
	local player: any = {
		UserId = userId,
		Name = name,
		DisplayName = name,
		_attributes = {},
	}
	function player:GetAttribute(key: string): any
		return rawget(self, "_attributes")[key]
	end
	function player:SetAttribute(key: string, value: any): ()
		rawget(self, "_attributes")[key] = value
	end
	return player
end

local function makeCombatPlayer(userId: number, options: any?): any
	local opts = options or {}
	local player = makeBarePlayer(userId, opts.displayName)
	local character = newFakeInstance("Model")
	local humanoid = newFakeInstance("Humanoid")
	humanoid.Health = 100
	humanoid.WalkSpeed = 16
	humanoid.JumpPower = 50
	humanoid.UseJumpPower = true
	humanoid.FloorMaterial = Enum.Material.Plastic
	humanoid.MoveDirection = Vector3.zero
	function humanoid:TakeDamage(amount: number): ()
		if type(amount) == "number" and amount > 0 and self.Health > 0 then
			self.Health = math.max(0, self.Health - amount)
		end
	end
	humanoid.Parent = character

	local root = newFakeInstance("Part")
	root.Name = "HumanoidRootPart"
	local position = if opts.position ~= nil then opts.position else Vector3.new(0, 3, 0)
	root.Position = position
	root.CFrame = newCFrame(position, if opts.look ~= nil then opts.look else Vector3.new(0, 0, -1))
	root.Parent = character
	player.Character = character
	table.insert(__players._list, player)
	return { player = player, character = character, humanoid = humanoid, root = root }
end

local function makePlayer(displayName: string?): any
	local player = makeBarePlayer(allocId(), displayName)
	table.insert(trackedPlayers, player)
	return player
end

local function makeFighter(position: any, look: any?): any
	local t = makeCombatPlayer(allocId(), { position = position, look = look })
	table.insert(trackedPlayers, t.player)
	table.insert(trackedCombat, t)
	return t
end

local function moveTo(t: any, position: any): ()
	t.root.Position = position
	t.root.CFrame = newCFrame(position, t.root.CFrame.LookVector)
end

local function retire(t: any): ()
	for i = #__players._list, 1, -1 do
		if __players._list[i] == t.player then
			table.remove(__players._list, i)
		end
	end
end

local function scoreOf(state: any, userId: number): any
	if type(state) ~= "table" or type(state.Scoreboard) ~= "table" then
		return nil
	end
	for _, entry in state.Scoreboard do
		if entry.userId == userId then
			return entry
		end
	end
	return nil
end

-- 테스트용 훅 (init.server의 배선과 같은 역할)
MatchService.setPositionProvider(function(player: any): any
	return positions[player.UserId]
end)

MatchService.setPrepareHook(function(player: any, spawn: any)
	EnergyService.resetForRespawn(player)
	CombatService.resetForMatch(player)
	ScoreService.resetForRespawn(player)
	table.insert(prepareCalls, {
		userId = player.UserId,
		spawnId = spawn.Id,
		energy = EnergyService.getCurrent(player),
		weaponId = CombatService.getWeaponId(player),
	})
end)

MatchService.setRespawnHook(function(player: any, spawn: any)
	EnergyService.resetForRespawn(player)
	CombatService.onCharacterAdded(player)
	ScoreService.resetForRespawn(player)
	table.insert(respawnCalls, { userId = player.UserId, spawnId = spawn.Id })
end)

MatchService.setMatchStartHook(function()
	MovementService.setMoveLocked(false)
end)

MatchService.setMatchEndedHook(function(_reason: string)
	MovementService.setMoveLocked(true)
	for _, player in __players:GetPlayers() do
		CombatService.cancelCharge(player)
		EnergyService.deactivateShield(player)
	end
end)

MatchService.setLobbyHook(function()
	MovementService.setMoveLocked(false)
end)

MatchService.setResultRecorder(function(player: any, result: any, entry: any, won: boolean)
	if not result.ranked then
		return
	end
	table.insert(recorded, { userId = player.UserId, won = won, entry = entry, result = result })
	DataService.recordMatchResult(player, won, entry.kills, entry.deaths)
end)

-- 현재 시나리오의 모든 참가자를 빼고 Idle로 되돌립니다.
local function resetScenario(): ()
	local guard = 0
	while MatchService.getPhase() ~= "Idle" and guard < 80 do
		guard += 1
		local phase = MatchService.getPhase()
		local ids = MatchService.getState().Participants
		if phase == "Ended" or phase == "Result" then
			for _, uid in table.clone(ids) do
				for _, tp in trackedPlayers do
					if tp.UserId == uid then
						MatchService.requestReturnToLobby(tp)
						break
					end
				end
			end
			if MatchService.getPhase() ~= "Idle" then
				MatchService.tick(0.01)
			end
		elseif phase == "InProgress" or phase == "Countdown" or phase == "Starting" then
			if phase == "InProgress" then
				MatchService.endMatch("TestCleanup")
			else
				for _, uid in table.clone(ids) do
					for _, tp in trackedPlayers do
						if tp.UserId == uid then
							MatchService.unregisterPlayer(tp)
							break
						end
					end
				end
			end
			MatchService.tick(0.01)
		else
			for _, uid in table.clone(ids) do
				for _, tp in trackedPlayers do
					if tp.UserId == uid then
						MatchService.unregisterPlayer(tp)
						break
					end
				end
			end
		end
	end
	for _, t in trackedCombat do
		retire(t)
	end
	trackedCombat = {}
	trackedPlayers = {}
	__players._list = {}
	positions = {}
	MovementService.setMoveLocked(false)
	ActionService.setParticipantChecker(nil)
	clearLog()
end

local function joinAll(players: { any }): ()
	for _, p in players do
		MatchService.joinLobby(p)
	end
end

local function tickPastCountdown(): ()
	MatchService.tick(Config.Match.CountdownSeconds + 0.01)
end

-- ════════════════════════════════════════════════════════════════
-- [0] GRID 3D 맵 구조
-- ════════════════════════════════════════════════════════════════
print("[0] GRID 3D 맵 구조 (치수·스폰 8·충전 구역 3·경계·2층·램프·엄폐물·장식)")

local validCfg, cfgIssues = Config.validate()
check("Config.validate() 통과", validCfg == true, #cfgIssues)
checkEq("Config.Version", Config.Version, "0.6.1-phase6")
checkEq("Config.Phase", Config.Phase, 6)
checkEq("Constants.Version", Constants.Version, "0.6.1-phase6")
checkEq("기본 맵 Config.DefaultMap", Config.DefaultMap, "GRID")
checkEq("MapService 현재 맵", MapService.getCurrentMapId(), "GRID")
check("Config.Map = GRID 참조", Config.Map ~= nil and Config.Map.Id == "GRID")

local grid = Config.getMap("GRID")
check("GRID 설정 존재", grid ~= nil)
if grid ~= nil then
	check("GRID 크기 160 × 112 × 32 studs", grid.Size.X == 160 and grid.Size.Z == 112 and grid.Size.Y == 32)
	checkEq("2층 높이 14", grid.SecondFloorHeight, 14)
	checkEq("GRID 구성 파트 58개 (6단계 시각 장식 포함 · 모바일 최적화)", #grid.Parts, 58)
	local gridTotalParts = #grid.Parts + 1 + #grid.SpawnPoints + #grid.EnergyZones
	checkEq("GRID 전체 파트 예산 70개 이내 (" .. tostring(gridTotalParts) .. ")", gridTotalParts <= Config.Match.MaxGridTotalParts, true)
end

local gridFolder = __workspace:FindFirstChild("PulseGridMap")
check("Workspace.PulseGridMap 폴더 생성", gridFolder ~= nil and gridFolder.ClassName == "Folder")
check("PulseGridMap 폴더 태그", gridFolder ~= nil and __collectionService:HasTag(gridFolder, Constants.Tags.GridMap) == true)

local floorPart = if gridFolder ~= nil then gridFolder:FindFirstChild("GridFloor") else nil
check("GRID 바닥 파트 존재", floorPart ~= nil)
if floorPart ~= nil then
	check("GRID 바닥 160 × 2 × 112", floorPart.Size.X == 160 and floorPart.Size.Y == 2 and floorPart.Size.Z == 112)
	check("GRID 바닥 윗면 Y=0 (중심 -1)", approx(floorPart.Position.Y, -1, 1e-6))
	check("GRID 바닥 Anchored · CanCollide", floorPart.Anchored == true and floorPart.CanCollide == true)
	check("GRID 바닥 MapPartRole = Floor", floorPart:GetAttribute(Constants.Attributes.MapPartRole) == "Floor")
end

local function childrenWithRole(role: string): { any }
	local found = {}
	if gridFolder == nil then
		return found
	end
	for _, child in gridFolder:GetChildren() do
		if child:GetAttribute(Constants.Attributes.MapPartRole) == role then
			table.insert(found, child)
		end
	end
	return found
end

checkEq("경계벽 4개", #childrenWithRole("Boundary"), 4)
checkEq("2층 전망대 2개", #childrenWithRole("SecondFloor"), 2)
checkEq("2층 램프 4개", #childrenWithRole("Ramp"), 4)
checkEq("2층 난간 10개", #childrenWithRole("Railing"), 10)
checkEq("기둥 엄폐물 6개", #childrenWithRole("Pillar"), 6)
checkEq("통로 배리어 4개", #childrenWithRole("Barrier"), 4)
checkEq("엄폐물(Cover) 8개 (광장 4 + 측면 4)", #childrenWithRole("Cover"), 8)
checkEq("네온 장식 20개 (6단계 장식 포함)", #childrenWithRole("Decor"), 20)

local boundaryTall = true
for _, part in childrenWithRole("Boundary") do
	if part.Anchored ~= true or part.CanCollide ~= true or part.Size.Y ~= 26 then
		boundaryTall = false
	end
end
check("경계벽: Anchored · CanCollide · 높이 26 (2층에서도 이탈 불가)", boundaryTall)

local sfTopOk = true
for _, part in childrenWithRole("SecondFloor") do
	if math.abs((part.Position.Y + part.Size.Y / 2) - 14) > 1e-6 then
		sfTopOk = false
	end
end
check("2층 바닥 윗면 높이 Y=14", sfTopOk)

local rampOk = true
local rampCollideOk = true
for _, part in grid.Parts do
	if part.Role == "Ramp" then
		if part.Rotation == nil or math.abs(math.abs(part.Rotation.X) - 30.26) > 0.01 then
			rampOk = false
		end
	end
end
for _, part in childrenWithRole("Ramp") do
	if part.CanCollide ~= true or part.Anchored ~= true then
		rampCollideOk = false
	end
end
check("램프 4개 경사 30.26° (Rotation) — 계단 대신 저비용 램프", rampOk)
check("램프 Anchored · CanCollide (올라설 수 있음)", rampCollideOk)

local coverOk = true
for _, part in childrenWithRole("Cover") do
	if part.Anchored ~= true or part.CanCollide ~= true then
		coverOk = false
	end
end
for _, part in childrenWithRole("Pillar") do
	if part.Anchored ~= true or part.CanCollide ~= true then
		coverOk = false
	end
end
for _, part in childrenWithRole("Barrier") do
	if part.Anchored ~= true or part.CanCollide ~= true then
		coverOk = false
	end
end
check("엄폐물(커버·기둥·배리어): Anchored · CanCollide (레이캐스트가 막음)", coverOk)

local railingOk = true
for _, part in childrenWithRole("Railing") do
	if part.Anchored ~= true or part.CanCollide ~= true or part.Size.Y ~= 3 then
		railingOk = false
	end
end
check("2층 난간: 높이 3 · Anchored · CanCollide (추락 방지)", railingOk)

local decorOk = #childrenWithRole("Decor") > 0
for _, part in childrenWithRole("Decor") do
	if part.CanCollide ~= false or part.CanQuery ~= false or part.Anchored ~= true then
		decorOk = false
	end
end
check("네온 장식: CanCollide=false · CanQuery=false (이동·레이캐스트 영향 없음)", decorOk)

local spawnPads = __collectionService:GetTagged(Constants.Tags.SpawnPoint)
checkEq("스폰 표시 원판 8곳", #spawnPads, 8)
local padOk = #spawnPads == 8
for _, pad in spawnPads do
	if pad.CanCollide ~= false or pad.CanQuery ~= false or pad.Anchored ~= true then
		padOk = false
	end
	if type(pad:GetAttribute(Constants.Attributes.SpawnIndex)) ~= "number" then
		padOk = false
	end
end
check("스폰 원판: 시각 전용(CanCollide=false · CanQuery=false · Anchored) + SpawnIndex", padOk)

local spawns = MapService.getSpawnPoints()
checkEq("스폰 지점 8곳", #spawns, 8)
local spawnOk = true
local spawnKeys: { [string]: boolean } = {}
for _, spawn in spawns do
	local key = tostring(spawn.Position.X) .. "," .. tostring(spawn.Position.Z)
	if spawnKeys[key] then
		spawnOk = false
	end
	spawnKeys[key] = true
	if spawn.Position.Y < 3 then
		spawnOk = false
	end
	if not MapService.isInsideBounds(Vector3.new(spawn.Position.X, spawn.Position.Y, spawn.Position.Z)) then
		spawnOk = false
	end
	if spawn.Position.X == 0 and spawn.Position.Z == 0 then
		spawnOk = false
	end
end
check("스폰 8곳: 경기장 안 · 서로 다른 위치 · 중앙 광장 아님 · 높이 3 이상", spawnOk)
local s1 = spawns[1]
local s2 = spawns[2]
local d12 = math.sqrt((s1.Position.X - s2.Position.X) ^ 2 + (s1.Position.Z - s2.Position.Z) ^ 2)
check("스폰 1·2번은 서로 먼 두 곳 (2인 경기 분산)", d12 >= 100, d12)
check("스폰 좌표 조회 getSpawnPosition(1)", MapService.getSpawnPosition(1) ~= nil)

local zones = MapService.getEnergyZones()
checkEq("GRID 충전 구역 3곳", #zones, 3)
local zoneA = MapService.findEnergyZone(Vector3.new(0, 3, 0))
local zoneB = MapService.findEnergyZone(Vector3.new(-36, 3, 0))
local zoneC = MapService.findEnergyZone(Vector3.new(36, 3, 0))
check("충전 A 중앙 광장 판정 (0, 0)", zoneA ~= nil and zoneA.Label == "A" and zoneA.RegenPerSecond == 30)
check("충전 B 좌측 통로 판정 (−36, 0)", zoneB ~= nil and zoneB.Label == "B" and zoneB.RegenPerSecond == 20)
check("충전 C 우측 통로 판정 (36, 0)", zoneC ~= nil and zoneC.Label == "C" and zoneC.RegenPerSecond == 20)
local zonesInBounds = true
for _, zone in zones do
	if not MapService.isInsideBounds(Vector3.new(zone.Position.X, 1, zone.Position.Z)) then
		zonesInBounds = false
	end
end
check("충전 구역 A/B/C 모두 GRID 경기장 안", zonesInBounds)
local energyZoneFolder = __workspace:FindFirstChild("PulseEnergyZones")
check("충전 구역 시각 파트 3개 (PulseEnergyZones)", energyZoneFolder ~= nil and #energyZoneFolder:GetChildren() == 3)

check("경계 안 판정 (0,3,0)", MapService.isInsideBounds(Vector3.new(0, 3, 0)) == true)
check("경계 밖 판정 X (100,3,0)", MapService.isInsideBounds(Vector3.new(100, 3, 0)) == false)
check("경계 밖 판정 Z (0,3,60)", MapService.isInsideBounds(Vector3.new(0, 3, 60)) == false)

checkEq("기존 테스트 구역 빌더 유지 (buildTestZone → 9파트)", MapService.buildTestZone(), 9)
check("Workspace.PulseTestZone 생성 (테스트 전용)", __workspace:FindFirstChild("PulseTestZone") ~= nil)

checkEq("Match.CountdownSeconds", Config.Match.CountdownSeconds, 3)
check("Match.ResultDisplaySeconds > 0", Config.Match.ResultDisplaySeconds > 0)
checkEq("Match.RespawnMinEnemyDistance", Config.Match.RespawnMinEnemyDistance, 24)

-- ════════════════════════════════════════════════════════════════
-- [1] 게임 모드별 최소·최대 인원
-- ════════════════════════════════════════════════════════════════
print("[1] 게임 모드별 최소·최대 인원 (FFA 2~8 · DUEL 2 · 2V2 4 · PRACTICE 1)")

local ffaSpec = Config.getMode("FFA")
local duelSpec = Config.getMode("Duel")
local duoSpec = Config.getMode("Duo")
local practiceSpec = Config.getMode("Practice")
check("FFA 최소 2 · 최대 8", ffaSpec ~= nil and ffaSpec.MinPlayers == 2 and ffaSpec.MaxPlayers == 8)
check("DUEL(1대1) 정확히 2명", duelSpec ~= nil and duelSpec.MinPlayers == 2 and duelSpec.MaxPlayers == 2 and duelSpec.TeamCount == 2 and duelSpec.TeamSize == 1)
check("TEAM2V2(Duo) 정확히 4명 · 2팀 × 2명", duoSpec ~= nil and duoSpec.MinPlayers == 4 and duoSpec.MaxPlayers == 4 and duoSpec.TeamCount == 2 and duoSpec.TeamSize == 2)
check("PRACTICE 연습장 1명", practiceSpec ~= nil and practiceSpec.MinPlayers == 1 and practiceSpec.MaxPlayers == 1 and practiceSpec.IsPractice == true)
check("FFA·Duel·Duo 목표 점수 15점 · 경기 180초", ffaSpec.ScoreLimit == 15 and duelSpec.ScoreLimit == 15 and duoSpec.ScoreLimit == 15 and ffaSpec.TimeLimitSeconds == 180 and duelSpec.TimeLimitSeconds == 180 and duoSpec.TimeLimitSeconds == 180)
check("처치 점수 KillPoints (경쟁 1 · 연습장 0)", ffaSpec.KillPoints == 1 and duelSpec.KillPoints == 1 and duoSpec.KillPoints == 1 and practiceSpec.KillPoints == 0)
check("리스폰 시간 (경쟁 3초 · 연습장 1초)", ffaSpec.RespawnSeconds == 3 and duelSpec.RespawnSeconds == 3 and duoSpec.RespawnSeconds == 3 and practiceSpec.RespawnSeconds == 1)
check("연습장은 점수·시간 제한 없음", practiceSpec.ScoreLimit == 0 and practiceSpec.TimeLimitSeconds == 0)

MatchService.setMode("FFA")
check("FFA canStart(1) 차단", MatchService.canStart(1) == false)
check("FFA canStart(2) 허용", MatchService.canStart(2) == true)
check("FFA canStart(8) 허용", MatchService.canStart(8) == true)
check("FFA canStart(9) 차단", MatchService.canStart(9) == false)
MatchService.setMode("Duel")
check("Duel canStart(1) 차단", MatchService.canStart(1) == false)
check("Duel canStart(2) 허용", MatchService.canStart(2) == true)
check("Duel canStart(3) 차단", MatchService.canStart(3) == false)
MatchService.setMode("Duo")
check("Duo canStart(3) 차단", MatchService.canStart(3) == false)
check("Duo canStart(4) 허용", MatchService.canStart(4) == true)
check("Duo canStart(5) 차단", MatchService.canStart(5) == false)
MatchService.setMode("Practice")
check("Practice canStart(0) 차단", MatchService.canStart(0) == false)
check("Practice canStart(1) 허용", MatchService.canStart(1) == true)
check("Practice canStart(2) 차단", MatchService.canStart(2) == false)
local badModeOk, badModeCode = MatchService.setMode("NOPE")
check("허용되지 않은 모드 거부 (INVALID_MODE)", badModeOk == false and badModeCode == Constants.Errors.InvalidMode)
MatchService.setMode("FFA")

-- ════════════════════════════════════════════════════════════════
-- [2] 인원 부족 시 경기 시작 차단
-- ════════════════════════════════════════════════════════════════
print("[2] 인원 부족 시 경기 시작 차단 (자동 시작 안 함 · 대기 유지)")

MatchService.setMode("Duo")
local d1 = makePlayer("Duo1")
local d2 = makePlayer("Duo2")
local d3 = makePlayer("Duo3")
check("Duo 3명 참가 등록", MatchService.joinLobby(d1) == true and MatchService.joinLobby(d2) == true and MatchService.joinLobby(d3) == true)
check("3명이면 Countdown 없이 Waiting 유지", MatchService.getPhase() == Constants.MatchPhase.Waiting and MatchService.getPlayerCount() == 3)
local start3Ok, start3Code = MatchService.startMatch(10.0)
check("Duo 3명 startMatch 차단 (BAD_PLAYER_COUNT)", start3Ok == false and start3Code == Constants.Errors.BadPlayerCount)
MatchService.tick(1.0)
check("tick이 지나도 자동 시작하지 않음 (Waiting)", MatchService.getPhase() == Constants.MatchPhase.Waiting)
local d4 = makePlayer("Duo4")
check("4번째 참가 → 인원 충족", MatchService.joinLobby(d4) == true)
check("4명 충족 → 자동 Countdown 시작", MatchService.getPhase() == Constants.MatchPhase.Countdown)
resetScenario()

MatchService.setMode("FFA")
local f1 = makePlayer("FFA1")
check("FFA 1명 참가 → Waiting", MatchService.joinLobby(f1) == true and MatchService.getPhase() == Constants.MatchPhase.Waiting)
local fStartOk, fStartCode = MatchService.startMatch(11.0)
check("FFA 1명 startMatch 차단 (BAD_PLAYER_COUNT)", fStartOk == false and fStartCode == Constants.Errors.BadPlayerCount)
MatchService.tick(2.0)
check("FFA 1명은 계속 대기", MatchService.getPhase() == Constants.MatchPhase.Waiting and MatchService.getCountdownRemaining() == 0)
resetScenario()

-- ════════════════════════════════════════════════════════════════
-- [3] 카운트다운
-- ════════════════════════════════════════════════════════════════
print("[3] 카운트다운 (3초 · 이동 고정)")

MatchService.setMode("Duel")
local cd1 = makePlayer("Count1")
local cd2 = makePlayer("Count2")
clearLog()
local cdResp1 = LobbyService.handle(cd1, { action = "Play", payload = { modeId = "Duel" }, clientTime = 1.0 })
local cdResp2 = LobbyService.handle(cd2, { action = "Play", payload = { modeId = "Duel" }, clientTime = 1.1 })
check("Duel 2명 Play 승인", cdResp1.ok == true and cdResp2.ok == true)
check("인원 충족 → Countdown 진입", MatchService.getPhase() == Constants.MatchPhase.Countdown)
local cdSnap = MatchService.getState()
checkApprox("Countdown 남은 시간 3초", cdSnap.CountdownRemaining, Config.Match.CountdownSeconds)
check("Starting(경기 준비) → Countdown 순서로 알림", table.find(stateLog, "Starting") ~= nil and stateLog[#stateLog] == "Countdown", table.concat(stateLog, ","))
check("카운트다운 중 이동 고정", MatchService.isMovementLocked() == true)
MatchService.tick(1.0)
cdSnap = MatchService.getState()
check("1초 뒤에도 Countdown · 남은 2초", cdSnap.Phase == "Countdown" and approx(cdSnap.CountdownRemaining, 2, 1e-6))
check("1초마다 상태 알림 (클라이언트 카운트다운 동기화)", stateLog[#stateLog] == "Countdown" and #stateLog >= 3)
MatchService.tick(1.9)
check("2.9초에는 아직 Countdown", MatchService.getPhase() == Constants.MatchPhase.Countdown and MatchService.getCountdownRemaining() < 0.2)
MatchService.tick(0.2)
check("3초 경과 → InProgress", MatchService.getPhase() == Constants.MatchPhase.InProgress)
check("시작 시 이동 고정 해제", MatchService.isMovementLocked() == false and MovementService.isMoveLocked() == false)
check("StartedAt 기록", MatchService.getState().StartedAt ~= nil)
check("경기 남은 시간 180초 근처", MatchService.getState().RemainingSeconds > 179 and MatchService.getState().RemainingSeconds <= 180)

-- MovementService 이동 고정 단위 검증
local lockFighter = makeFighter(Vector3.new(0, 3, 0))
EnergyService.setCurrent(lockFighter.player, 100)
MovementService.setMoveLocked(true)
local dashLockOk, dashLockCode = MovementService.requestDash(lockFighter.player, { X = 1, Y = 0, Z = 0 }, 20.0)
check("이동 고정 중 대시 거부 (MOVE_LOCKED)", dashLockOk == false and dashLockCode == Constants.Errors.MoveLocked)
check("이동 고정 중 에너지 미소모", EnergyService.getCurrent(lockFighter.player) == 100)
local sprintLockOk, sprintLockCode = MovementService.setSprint(lockFighter.player, true, 20.0)
check("이동 고정 중 달리기 거부 (MOVE_LOCKED)", sprintLockOk == false and sprintLockCode == Constants.Errors.MoveLocked)
MovementService.setMoveLocked(false)
local dashFreeOk, dashFreeCode = MovementService.requestDash(lockFighter.player, { X = 1, Y = 0, Z = 0 }, 21.0)
check("고정 해제 후 대시 승인", dashFreeOk == true and dashFreeCode == Constants.Errors.Accepted)
resetScenario()

-- ════════════════════════════════════════════════════════════════
-- [4] 경기 시작 · 종료 · 결과 · 로비 복귀
-- ════════════════════════════════════════════════════════════════
print("[4] 경기 준비(팀·스폰·초기화) · 경기 종료 · 결과 표시 · 로비 복귀")

MatchService.setMode("FFA")
local a1 = makePlayer("Alpha")
local a2 = makePlayer("Bravo")
EnergyService.setCurrent(a1, 12)
CombatService.ensure(a1)
local a1Entry = CombatService.get(a1)
if a1Entry ~= nil then
	a1Entry.WeaponId = "RAPID"
end
clearLog()
check("Alpha Play", MatchService.joinLobby(a1) == true)
clearLog()
check("Bravo Play", MatchService.joinLobby(a2) == true)
check("자동 Countdown", MatchService.getPhase() == Constants.MatchPhase.Countdown)
check("준비 훅이 참가자 2명에게 호출", #prepareCalls == 2, #prepareCalls)
check("준비 시 서로 다른 스폰 배정", #prepareCalls == 2 and prepareCalls[1].spawnId ~= prepareCalls[2].spawnId)
check("준비 시 에너지 초기화 (12 → 100)", EnergyService.getCurrent(a1) == 100 and prepareCalls[1].energy == 100)
check("준비 시 무기 초기화 (RAPID → BLASTER)", CombatService.getWeaponId(a1) == "BLASTER" and prepareCalls[1].weaponId == "BLASTER")
local startSnap = MatchService.getState()
check("스냅샷 점수판 2명 · Min/Max 2/8", #startSnap.Scoreboard == 2 and startSnap.MinPlayers == 2 and startSnap.MaxPlayers == 8)
check("FFA 팀 없음 (전원 Free)", startSnap.Scoreboard[1].teamId == "Free" and startSnap.Scoreboard[2].teamId == "Free")
check("참가자 목록 2명", #startSnap.Participants == 2)
tickPastCountdown()
check("InProgress 진입", MatchService.getPhase() == Constants.MatchPhase.InProgress)
check("점수판 초기 점수·처치 0", #MatchService.getState().Scoreboard == 2 and scoreOf(MatchService.getState(), a1.UserId).score == 0 and scoreOf(MatchService.getState(), a1.UserId).kills == 0)

local endOk, endCode = MatchService.endMatch("TestEnd")
check("endMatch → Ended", endOk == true and endCode == Constants.Errors.Ok and MatchService.getPhase() == Constants.MatchPhase.Ended)
local endedSnap = MatchService.getState()
check("Ended 스냅샷에 Result 포함 (reason TestEnd)", endedSnap.Result ~= nil and endedSnap.Result.reason == "TestEnd")
check("Result.ranked = true (유효 경기)", endedSnap.Result ~= nil and endedSnap.Result.ranked == true and endedSnap.Result.cancelled == false)
check("endMatch 중복 호출 거부 (NOT_RUNNING)", MatchService.endMatch("Again") == false)
check("Ended에서는 결과 리스너 아직 호출 안 됨", #resultEvents == 0)
MatchService.tick(0.01)
check("tick → Result 단계", MatchService.getPhase() == Constants.MatchPhase.Result)
check("Result 진입 시 결과 리스너 1회 호출", #resultEvents == 1 and resultEvents[1].reason == "TestEnd")
local res4 = MatchService.getLastResult()
check("결과표 2명", res4 ~= nil and #res4.players == 2)
check("결과표 항목(이름·처치·사망·연속·점수)", res4 ~= nil and type(res4.players[1].displayName) == "string" and type(res4.players[1].kills) == "number" and type(res4.players[1].deaths) == "number" and type(res4.players[1].maxStreak) == "number" and type(res4.players[1].score) == "number")
check("Result 이동 고정 · 종료 훅으로 MovementService 잠금", MatchService.isMovementLocked() == true and MovementService.isMoveLocked() == true)
MatchService.tick(Config.Match.ResultDisplaySeconds + 0.1)
check("결과 표시 시간 종료 → 로비 복귀 후 Idle", MatchService.getPhase() == Constants.MatchPhase.Idle and MatchService.getPlayerCount() == 0)
check("로비 복귀(Returning) 단계를 거침", table.find(stateLog, "Returning") ~= nil)
check("로비 복귀 후 결과 초기화", MatchService.getLastResult() == nil and MatchService.getState().Result == nil)
check("로비 복귀 후 이동 고정 해제", MatchService.isMovementLocked() == false and MovementService.isMoveLocked() == false)
check("로비에서 endMatch 거부 (NOT_RUNNING)", MatchService.endMatch("X") == false)
resetScenario()

-- ════════════════════════════════════════════════════════════════
-- [5] 경기 시간 제한 3분
-- ════════════════════════════════════════════════════════════════
print("[5] 경기 시간 제한 3분(180초) · 연습장은 시간 제한 없음")

MatchService.setMode("FFA")
local tm1 = makePlayer("Time1")
local tm2 = makePlayer("Time2")
joinAll({ tm1, tm2 })
tickPastCountdown()
check("InProgress · TimeLimit 180초", MatchService.getPhase() == Constants.MatchPhase.InProgress and MatchService.getState().TimeLimitSeconds == 180)
check("시작 남은 시간 180초", MatchService.getState().RemainingSeconds > 179.9 and MatchService.getState().RemainingSeconds <= 180)
MatchService.tick(60)
check("60초 경과 → 남은 120초 · 계속 진행", approx(MatchService.getState().RemainingSeconds, 120, 0.02) and MatchService.getPhase() == Constants.MatchPhase.InProgress)
MatchService.tick(119.5)
check("179.5초 경과 → 아직 InProgress", MatchService.getPhase() == Constants.MatchPhase.InProgress and MatchService.getState().RemainingSeconds > 0)
MatchService.tick(0.6)
check("180초 경과 → 시간 종료 Ended (TimeUp)", MatchService.getPhase() == Constants.MatchPhase.Ended and MatchService.getLastResult() ~= nil and MatchService.getLastResult().reason == "TimeUp")
check("종료 후 남은 시간 0", MatchService.getState().RemainingSeconds == 0)
check("경기 시간 기록 ≈ 180초", MatchService.getLastResult().durationSeconds >= 179 and MatchService.getLastResult().durationSeconds <= 181, MatchService.getLastResult().durationSeconds)
resetScenario()

MatchService.setMode("Practice")
local prac1 = makePlayer("PracticeTime")
MatchService.joinLobby(prac1)
check("연습장 1명 → 자동 Countdown", MatchService.getPhase() == Constants.MatchPhase.Countdown)
tickPastCountdown()
check("연습장 InProgress · 시간/점수 제한 0", MatchService.getPhase() == Constants.MatchPhase.InProgress and MatchService.getState().TimeLimitSeconds == 0 and MatchService.getState().ScoreLimit == 0)
MatchService.tick(500)
check("연습장 500초 지나도 계속 진행 (시간 제한 없음)", MatchService.getPhase() == Constants.MatchPhase.InProgress)
resetScenario()

-- ════════════════════════════════════════════════════════════════
-- [6] 목표 점수 15점 도달 시 즉시 종료
-- ════════════════════════════════════════════════════════════════
print("[6] 목표 점수 15점 도달 시 즉시 종료 (개인전·팀전)")

MatchService.setMode("FFA")
local k1 = makePlayer("Killer")
local k2 = makePlayer("Victim")
joinAll({ k1, k2 })
tickPastCountdown()
check("FFA InProgress", MatchService.getPhase() == Constants.MatchPhase.InProgress)
local endedEarly = false
for i = 1, 14 do
	ScoreService.recordKill(k1, k2, "BLASTER", 3000.0 + i)
	ScoreService.resetForRespawn(k2)
	if MatchService.getPhase() ~= "InProgress" then
		endedEarly = true
	end
end
check("14점까지는 경기 계속", endedEarly == false and MatchService.getPhase() == Constants.MatchPhase.InProgress)
checkEq("14처치 → 매치 점수 14", MatchService.getMatchScore(k1), 14)
local sb14 = scoreOf(MatchService.getState(), k1.UserId)
check("점수판: 점수 14 · 처치 14 · 최대 연속 14", sb14 ~= nil and sb14.score == 14 and sb14.kills == 14 and sb14.maxStreak == 14)
ScoreService.recordKill(k1, k2, "BLASTER", 3015.0)
check("15점 도달 → 즉시 Ended (ScoreLimit)", MatchService.getPhase() == Constants.MatchPhase.Ended)
local res6 = MatchService.getLastResult()
check("결과 reason = ScoreLimit · ranked true", res6 ~= nil and res6.reason == "ScoreLimit" and res6.ranked == true)
check("승자 = Killer · topScore 15", res6 ~= nil and res6.topScore == 15 and #res6.winnerUserIds == 1 and res6.winnerUserIds[1] == k1.UserId)
local winnerEntry6 = scoreOf(MatchService.getState(), k1.UserId)
check("Killer 최종 점수 15 · 처치 15 · 사망 0", winnerEntry6 ~= nil and winnerEntry6.score == 15 and winnerEntry6.kills == 15 and winnerEntry6.deaths == 0)
local victimEntry6 = scoreOf(MatchService.getState(), k2.UserId)
check("Victim 최종 사망 15 · 점수 0", victimEntry6 ~= nil and victimEntry6.deaths == 15 and victimEntry6.score == 0)
check("경기 종료로 Victim 리스폰 예약 없음", MatchService.getRespawnRemaining(k2) == nil)
resetScenario()

MatchService.setMode("Duo")
local duoPlayers = {}
for i = 1, 4 do
	duoPlayers[i] = makePlayer("ScoreDuo" .. i)
	MatchService.joinLobby(duoPlayers[i])
end
tickPastCountdown()
local killerA = nil
local victimB = nil
for _, p in duoPlayers do
	local team = MatchService.getTeam(p)
	if team == "TeamA" and killerA == nil then
		killerA = p
	elseif team == "TeamB" and victimB == nil then
		victimB = p
	end
end
check("팀 배정 확인 (TeamA 킬러 · TeamB 피해자)", killerA ~= nil and victimB ~= nil)
for i = 1, 15 do
	ScoreService.recordKill(killerA, victimB, "BLASTER", 4000.0 + i)
	ScoreService.resetForRespawn(victimB)
end
local res6b = MatchService.getLastResult()
check("팀전: 팀 점수 15 도달 시 즉시 종료 (ScoreLimit)", MatchService.getPhase() == Constants.MatchPhase.Ended and res6b ~= nil and res6b.reason == "ScoreLimit")
check("팀전 승리 팀 = TeamA", res6b ~= nil and res6b.winnerTeam == "TeamA" and res6b.draw == false)
check("TeamA 팀 점수 15 · TeamB 0", res6b ~= nil and (res6b.teamScores["TeamA"] or 0) == 15 and (res6b.teamScores["TeamB"] or 0) == 0)
check("팀전 승자 목록 TeamA 2명", res6b ~= nil and #res6b.winnerUserIds == 2)
resetScenario()

-- ════════════════════════════════════════════════════════════════
-- [7] 시간 종료 시 승패 판정
-- ════════════════════════════════════════════════════════════════
print("[7] 시간 종료 시 승패 판정 (점수 높은 쪽 승리 — 개인전·팀전)")

MatchService.setMode("FFA")
local w1 = makePlayer("Winner")
local w2 = makePlayer("Loser")
joinAll({ w1, w2 })
tickPastCountdown()
ScoreService.recordKill(w1, w2, "BLASTER", 5000.0)
ScoreService.resetForRespawn(w2)
ScoreService.recordKill(w1, w2, "BLASTER", 5001.0)
ScoreService.resetForRespawn(w2)
ScoreService.recordKill(w2, w1, "RAPID", 5002.0)
ScoreService.resetForRespawn(w1)
check("점수 2 : 1", MatchService.getMatchScore(w1) == 2 and MatchService.getMatchScore(w2) == 1)
MatchService.tick(180.5)
local res7 = MatchService.getLastResult()
check("시간 종료 → Ended (TimeUp)", MatchService.getPhase() == Constants.MatchPhase.Ended and res7 ~= nil and res7.reason == "TimeUp")
check("점수 높은 Winner 승리", res7 ~= nil and res7.draw == false and #res7.winnerUserIds == 1 and res7.winnerUserIds[1] == w1.UserId)
check("개인전은 winnerTeam 없음", res7 ~= nil and res7.winnerTeam == nil)
check("결과표 점수 높은 순 (2점 → 1점)", res7 ~= nil and res7.players[1].userId == w1.UserId and res7.players[1].score == 2 and res7.players[2].score == 1)
check("결과표 처치·사망·최고 연속 처치 기록", res7 ~= nil and res7.players[1].kills == 2 and res7.players[1].deaths == 1 and res7.players[1].maxStreak == 2 and res7.players[2].kills == 1 and res7.players[2].deaths == 2)
resetScenario()

MatchService.setMode("Duo")
local tmDuo = {}
for i = 1, 4 do
	tmDuo[i] = makePlayer("TimeDuo" .. i)
	MatchService.joinLobby(tmDuo[i])
end
tickPastCountdown()
local teamAP = nil
local teamBP = nil
for _, p in tmDuo do
	if MatchService.getTeam(p) == "TeamA" and teamAP == nil then
		teamAP = p
	elseif MatchService.getTeam(p) == "TeamB" and teamBP == nil then
		teamBP = p
	end
end
ScoreService.recordKill(teamAP, teamBP, "BLASTER", 5200.0)
ScoreService.resetForRespawn(teamBP)
MatchService.tick(180.5)
local res7b = MatchService.getLastResult()
check("팀전 시간 종료: 점수 높은 TeamA 승리", res7b ~= nil and res7b.reason == "TimeUp" and res7b.winnerTeam == "TeamA" and res7b.draw == false)
check("팀전 승자 목록 = TeamA 2명", res7b ~= nil and #res7b.winnerUserIds == 2)
check("팀 점수 1 : 0", res7b ~= nil and (res7b.teamScores["TeamA"] or 0) == 1 and (res7b.teamScores["TeamB"] or 0) == 0)
resetScenario()

-- ════════════════════════════════════════════════════════════════
-- [8] 동점 처리 (무승부)
-- ════════════════════════════════════════════════════════════════
print("[8] 동점 처리 (무승부 — 개인전 1:1 · 0:0 · 팀전 2:2)")

MatchService.setMode("FFA")
local dr1 = makePlayer("Draw1")
local dr2 = makePlayer("Draw2")
joinAll({ dr1, dr2 })
tickPastCountdown()
ScoreService.recordKill(dr1, dr2, "BLASTER", 6000.0)
ScoreService.resetForRespawn(dr2)
ScoreService.recordKill(dr2, dr1, "BLASTER", 6001.0)
ScoreService.resetForRespawn(dr1)
check("1 : 1 동점", MatchService.getMatchScore(dr1) == 1 and MatchService.getMatchScore(dr2) == 1)
MatchService.tick(180.5)
local res8 = MatchService.getLastResult()
check("시간 종료 동점 → 무승부", res8 ~= nil and res8.reason == "TimeUp" and res8.draw == true)
check("무승부: 승자 없음 (winnerUserIds 비어 있음)", res8 ~= nil and #res8.winnerUserIds == 0 and res8.winnerTeam == nil)
check("무승부도 ranked = true (전적에 남음)", res8 ~= nil and res8.ranked == true)
resetScenario()

MatchService.setMode("FFA")
local z1 = makePlayer("Zero1")
local z2 = makePlayer("Zero2")
joinAll({ z1, z2 })
tickPastCountdown()
MatchService.tick(180.5)
local res8b = MatchService.getLastResult()
check("0 : 0 시간 종료 → 무승부", res8b ~= nil and res8b.draw == true and res8b.topScore == 0 and #res8b.winnerUserIds == 0)
resetScenario()

MatchService.setMode("Duo")
local td = {}
for i = 1, 4 do
	td[i] = makePlayer("DrawDuo" .. i)
	MatchService.joinLobby(td[i])
end
tickPastCountdown()
local ta = {}
local tb = {}
for _, p in td do
	if MatchService.getTeam(p) == "TeamA" then
		table.insert(ta, p)
	else
		table.insert(tb, p)
	end
end
ScoreService.recordKill(ta[1], tb[1], "BLASTER", 6100.0)
ScoreService.resetForRespawn(tb[1])
ScoreService.recordKill(ta[1], tb[1], "BLASTER", 6101.0)
ScoreService.resetForRespawn(tb[1])
ScoreService.recordKill(tb[1], ta[1], "BLASTER", 6102.0)
ScoreService.resetForRespawn(ta[1])
ScoreService.recordKill(tb[1], ta[1], "BLASTER", 6103.0)
ScoreService.resetForRespawn(ta[1])
MatchService.tick(180.5)
local res8c = MatchService.getLastResult()
check("팀전 2 : 2 동점 → 무승부", res8c ~= nil and res8c.draw == true and res8c.winnerTeam == nil and #res8c.winnerUserIds == 0)
check("팀 점수 2 : 2", res8c ~= nil and (res8c.teamScores["TeamA"] or 0) == 2 and (res8c.teamScores["TeamB"] or 0) == 2)
resetScenario()

-- ════════════════════════════════════════════════════════════════
-- [9] 2대2 팀 배정 (2:2 · 리스폰/재접속 후 유지)
-- ════════════════════════════════════════════════════════════════
print("[9] 2대2 팀 배정 (자동 2:2 · 리스폰/재접속 후 유지)")

MatchService.setMode("Duo")
local q = {}
for i = 1, 4 do
	q[i] = makePlayer("Team" .. i)
	MatchService.joinLobby(q[i])
end
check("Duo 4명 → Countdown", MatchService.getPhase() == Constants.MatchPhase.Countdown)
tickPastCountdown()
local teamCounts = { TeamA = 0, TeamB = 0, Free = 0 }
for _, p in q do
	local team = MatchService.getTeam(p)
	teamCounts[team] = (teamCounts[team] or 0) + 1
end
check("2대2 정확히 2:2 배정", teamCounts.TeamA == 2 and teamCounts.TeamB == 2)
check("Free(팀 없음) 없음", (teamCounts.Free or 0) == 0)
local teamA1 = nil
local teamA2 = nil
local teamB1 = nil
local teamB2 = nil
for _, p in q do
	if MatchService.getTeam(p) == "TeamA" then
		if teamA1 == nil then
			teamA1 = p
		else
			teamA2 = p
		end
	elseif MatchService.getTeam(p) == "TeamB" then
		if teamB1 == nil then
			teamB1 = p
		else
			teamB2 = p
		end
	end
end
check("같은 팀 areTeammates true", MatchService.areTeammates(teamA1, teamA2) == true and MatchService.areTeammates(teamB1, teamB2) == true)
check("다른 팀 areTeammates false", MatchService.areTeammates(teamA1, teamB1) == false and MatchService.areTeammates(teamA2, teamB2) == false)
check("본인 areTeammates false", MatchService.areTeammates(teamA1, teamA1) == false)
local spawnSet: { [number]: boolean } = {}
local distinctSpawns = 0
for _, p in q do
	local idx = MatchService.getAssignedSpawn(p)
	if idx ~= nil and not spawnSet[idx] then
		spawnSet[idx] = true
		distinctSpawns += 1
	end
end
checkEq("4명 서로 다른 스폰 배정", distinctSpawns, 4)

respawnCalls = {}
ScoreService.recordKill(teamB1, teamA1, "BLASTER", 7000.0)
check("TeamA 처치 → 리스폰 예약 3초", MatchService.getRespawnRemaining(teamA1) == 3)
check("처치자 팀 점수 TeamB 1점", MatchService.getTeamScore("TeamB") == 1)
MatchService.tick(1.5)
check("1.5초 뒤 아직 리스폰 전", #respawnCalls == 0 and (MatchService.getRespawnRemaining(teamA1) or 0) > 0)
MatchService.tick(1.6)
check("3초 뒤 리스폰 훅 호출", #respawnCalls == 1 and respawnCalls[1].userId == teamA1.UserId)
check("리스폰 후에도 팀 유지 (TeamA)", MatchService.getTeam(teamA1) == "TeamA")
check("리스폰 후 areTeammates 유지", MatchService.areTeammates(teamA1, teamA2) == true)
check("리스폰 후 팀 점수 유지 (TeamB 1)", MatchService.getTeamScore("TeamB") == 1)
check("리스폰 시 스폰 번호 재배정", MatchService.getAssignedSpawn(teamA1) ~= nil)
resetScenario()

-- 재접속: FFA(최소 2명)에서 한 명이 끊겨도 경기가 이어질 때 같은 UserId가 돌아오면 점수 복구
MatchService.setMode("FFA")
local rc1 = makePlayer("Recon1")
local rc2 = makePlayer("Recon2")
local rc3 = makePlayer("Recon3")
joinAll({ rc1, rc2, rc3 })
tickPastCountdown()
ScoreService.recordKill(rc2, rc3, "BLASTER", 7100.0)
ScoreService.resetForRespawn(rc3)
check("RC2 점수 1", MatchService.getMatchScore(rc2) == 1)
check("RC2 퇴장 처리", MatchService.unregisterPlayer(rc2) == true)
check("2명 남아 경기 계속 (FFA 최소 2)", MatchService.getPhase() == Constants.MatchPhase.InProgress and MatchService.getPlayerCount() == 2)
check("퇴장 후 스냅샷 참가자에서 제외", table.find(MatchService.getState().Participants, rc2.UserId) == nil)
local rejoinOk = MatchService.joinLobby(rc2)
check("같은 UserId 재접속 복구", rejoinOk == true and MatchService.isParticipant(rc2) == true)
check("재접속 후 점수 유지 (1점)", MatchService.getMatchScore(rc2) == 1)
check("재접속 후 PlayerCount 3", MatchService.getPlayerCount() == 3)
resetScenario()

-- ════════════════════════════════════════════════════════════════
-- [10] 팀킬 방지
-- ════════════════════════════════════════════════════════════════
print("[10] 팀킬 방지 (같은 팀 피해 0 · 요청 차단 · 대상 탐색 제외 · 개인전 미적용)")

MatchService.setMode("Duo")
local alpha1 = makeFighter(Vector3.new(0, 3, 0), Vector3.new(0, 0, -1))
local alpha2 = makeFighter(Vector3.new(0, 3, -10), Vector3.new(0, 0, -1))
local bravo1 = makeFighter(Vector3.new(30, 3, 0), Vector3.new(0, 0, -1))
local bravo2 = makeFighter(Vector3.new(40, 3, -30), Vector3.new(0, 0, -1))
EnergyService.setCurrent(alpha1.player, 100)
EnergyService.setCurrent(alpha2.player, 100)
EnergyService.setCurrent(bravo1.player, 100)
EnergyService.setCurrent(bravo2.player, 100)
-- 가입 순서(홀수=TeamA, 짝수=TeamB): alpha1·alpha2 = TeamA, bravo1·bravo2 = TeamB
MatchService.joinLobby(alpha1.player)
MatchService.joinLobby(bravo1.player)
MatchService.joinLobby(alpha2.player)
MatchService.joinLobby(bravo2.player)
tickPastCountdown()
check("팀 배정: alpha1·alpha2 TeamA / bravo1·bravo2 TeamB", MatchService.areTeammates(alpha1.player, alpha2.player) == true and MatchService.areTeammates(bravo1.player, bravo2.player) == true and MatchService.areTeammates(alpha1.player, bravo1.player) == false)

local validSame, dmgSame, codeSame, blockedSame = CombatService.validateHit(alpha1.player, alpha2.player, "BLASTER", 10, 8000.0)
check("같은 팀 validateHit 차단 (FRIENDLY_FIRE · 피해 0)", validSame == false and dmgSame == 0 and codeSame == Constants.Errors.FriendlyFire and blockedSame == false)
local validEnemy, dmgEnemy, codeEnemy = CombatService.validateHit(alpha1.player, bravo1.player, "BLASTER", 10, 8000.0)
check("상대 팀 validateHit 정상 (피해 25)", validEnemy == true and dmgEnemy == 25 and codeEnemy == Constants.Errors.Ok)

local shotOk, shotCode, shotInfo = CombatService.requestFire(alpha1.player, { X = 0, Y = 0, Z = -1 }, 8010.0)
check("사선에 아군 → requestFire 자체 차단 (FRIENDLY_FIRE)", shotOk == false and shotCode == Constants.Errors.FriendlyFire and shotInfo == nil, tostring(shotCode))
check("차단 시 에너지 미소모 (100 유지)", EnergyService.getCurrent(alpha1.player) == 100)
check("차단 시 shotsFired 0", ScoreService.getStats(alpha1.player).shotsFired == 0)
check("차단 시 아군 체력 100 그대로", alpha2.humanoid.Health == 100)

local actResp = ActionService.handle(alpha1.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 } } }, 8020.0)
check("ActionService Fire → FRIENDLY_FIRE 거부", actResp.ok == false and actResp.code == Constants.Errors.FriendlyFire, tostring(actResp.code))

-- 아군을 사선 밖으로 옮기고 적을 사선에 세우면 정상 타격
moveTo(alpha2, Vector3.new(20, 3, 0))
moveTo(bravo1, Vector3.new(0, 3, -10))
local shotOk2, shotCode2, shotInfo2 = CombatService.requestFire(alpha1.player, { X = 0, Y = 0, Z = -1 }, 8030.0)
check("아군이 사선에 없으면 적은 정상 타격 (25)", shotOk2 == true and shotInfo2 ~= nil and shotInfo2.hit == true and shotInfo2.targetUserId == bravo1.player.UserId and shotInfo2.damage == 25, tostring(shotCode2))
check("적 체력 75", bravo1.humanoid.Health == 75)
resetScenario()

-- 개인전에서는 팀킬 규칙 미적용
MatchService.setMode("FFA")
local ff1 = makeFighter(Vector3.new(0, 3, 0), Vector3.new(0, 0, -1))
local ff2 = makeFighter(Vector3.new(0, 3, -10), Vector3.new(0, 0, -1))
EnergyService.setCurrent(ff1.player, 100)
EnergyService.setCurrent(ff2.player, 100)
MatchService.joinLobby(ff1.player)
MatchService.joinLobby(ff2.player)
tickPastCountdown()
check("개인전 areTeammates false", MatchService.areTeammates(ff1.player, ff2.player) == false)
local ffaValid, ffaDmg, ffaCode = CombatService.validateHit(ff1.player, ff2.player, "BLASTER", 10, 8100.0)
check("개인전 팀킬 규칙 미적용 — validateHit 정상", ffaValid == true and ffaDmg == 25 and ffaCode == Constants.Errors.Ok)
local ffaShotOk, ffaShotCode, ffaShotInfo = CombatService.requestFire(ff1.player, { X = 0, Y = 0, Z = -1 }, 8110.0)
check("개인전 사격 정상 명중 (25)", ffaShotOk == true and ffaShotInfo ~= nil and ffaShotInfo.hit == true and ffaShotInfo.damage == 25, tostring(ffaShotCode))
resetScenario()

-- ════════════════════════════════════════════════════════════════
-- [11] 리스폰 시간
-- ════════════════════════════════════════════════════════════════
print("[11] 리스폰 시간 (기본 3초 · 연습장 1초 · 경기 종료 후 중단)")

MatchService.setMode("FFA")
local rv1 = makePlayer("Respawn1")
local rv2 = makePlayer("Respawn2")
joinAll({ rv1, rv2 })
tickPastCountdown()
respawnCalls = {}
ScoreService.recordKill(rv1, rv2, "BLASTER", 9000.0)
check("처치 → 리스폰 대기 3초", MatchService.getRespawnRemaining(rv2) == 3)
MatchService.tick(1.0)
checkApprox("1초 뒤 남은 2초", MatchService.getRespawnRemaining(rv2) or -1, 2)
MatchService.tick(1.0)
check("2초 뒤 남은 1초 · 아직 리스폰 전", approx(MatchService.getRespawnRemaining(rv2) or -1, 1, 1e-6) and #respawnCalls == 0)
MatchService.tick(1.01)
check("3초 경과 → 리스폰 훅 호출", #respawnCalls == 1 and respawnCalls[1].userId == rv2.UserId)
check("리스폰 후 타이머 제거", MatchService.getRespawnRemaining(rv2) == nil)
local rv2Entry = ScoreService.get(rv2)
check("리스폰 후 사망 표시 해제", rv2Entry ~= nil and rv2Entry.IsDead == false)
local sbRv2 = scoreOf(MatchService.getState(), rv2.UserId)
check("리스폰 후에도 사망 기록 유지 (1)", sbRv2 ~= nil and sbRv2.deaths == 1)
check("처치자 점수 유지 (1)", MatchService.getMatchScore(rv1) == 1)

ScoreService.recordKill(rv1, rv2, "BLASTER", 9005.0)
check("두 번째 처치 → 리스폰 예약", MatchService.getRespawnRemaining(rv2) == 3)
respawnCalls = {}
MatchService.endMatch("TestEnd")
check("경기 종료 시 리스폰 예약 제거", MatchService.getRespawnRemaining(rv2) == nil)
MatchService.tick(0.01)
MatchService.tick(5.0)
check("경기 종료 후에는 리스폰하지 않음", #respawnCalls == 0)
resetScenario()

MatchService.setMode("Practice")
local pr1 = makePlayer("Practice1")
MatchService.joinLobby(pr1)
tickPastCountdown()
respawnCalls = {}
ScoreService.recordKill(pr1, pr1, "BLASTER", 9100.0)
check("연습장 자해 → 사망 1 · 점수 0", ScoreService.getStats(pr1).deaths == 1 and MatchService.getMatchScore(pr1) == 0 and MatchService.getLastResult() == nil)
check("연습장 리스폰 시간 1초 (경쟁 3초와 다름)", MatchService.getRespawnRemaining(pr1) == 1)
MatchService.tick(0.9)
check("0.9초에는 아직 리스폰 전", #respawnCalls == 0)
MatchService.tick(0.2)
check("1초 경과 → 연습장 리스폰", #respawnCalls == 1 and respawnCalls[1].userId == pr1.UserId)
resetScenario()

-- ════════════════════════════════════════════════════════════════
-- [12] 리스폰 위치 (적 근처 회피)
-- ════════════════════════════════════════════════════════════════
print("[12] 리스폰 위치 (적 근처 회피 · 거리 검증 · 팀전은 상대만 계산)")

MatchService.setMode("FFA")
local spPlayers = {}
for i = 1, 4 do
	spPlayers[i] = makePlayer("SpawnChoice" .. i)
	MatchService.joinLobby(spPlayers[i])
end
tickPastCountdown()
positions = {}
positions[spPlayers[2].UserId] = Vector3.new(-64, 4, -40)
positions[spPlayers[3].UserId] = Vector3.new(-62, 4, -38)
positions[spPlayers[4].UserId] = Vector3.new(-66, 4, -42)
local spawnList = MapService.getSpawnPoints()
local chosen = MatchService.chooseRespawnSpawn(spPlayers[1])
local chosenSpec = spawnList[chosen]
check("적이 모인 스폰 1번 회피", chosen ~= 1, chosen)
local minDistChosen = math.huge
for i = 2, 4 do
	local pos = positions[spPlayers[i].UserId]
	local d = math.sqrt((pos.X - chosenSpec.Position.X) ^ 2 + (pos.Y - chosenSpec.Position.Y) ^ 2 + (pos.Z - chosenSpec.Position.Z) ^ 2)
	if d < minDistChosen then
		minDistChosen = d
	end
end
check("선택한 스폰은 모든 적과 최소 거리 이상 (>= 24 studs)", minDistChosen >= Config.Match.RespawnMinEnemyDistance, minDistChosen)

-- 최적(가장 먼) 스폰을 골랐는지 전수 비교로 확인
local bestD = -1
local bestIdx = -1
for idx, s in spawnList do
	local near = math.huge
	for i = 2, 4 do
		local pos = positions[spPlayers[i].UserId]
		local d = math.sqrt((pos.X - s.Position.X) ^ 2 + (pos.Y - s.Position.Y) ^ 2 + (pos.Z - s.Position.Z) ^ 2)
		if d < near then
			near = d
		end
	end
	if near > bestD + 1e-6 then
		bestD = near
		bestIdx = idx
	end
end
check("가장 먼 스폰 선택 (전수 비교 최적)", chosen == bestIdx, tostring(chosen) .. " vs " .. tostring(bestIdx))

respawnCalls = {}
ScoreService.recordKill(spPlayers[2], spPlayers[1], "BLASTER", 9500.0)
MatchService.tick(3.01)
check("리스폰 훅이 선택한 스폰으로 이동", #respawnCalls == 1 and respawnCalls[1].spawnId == chosenSpec.Id)
check("assignedSpawns도 선택한 스폰으로 갱신", MatchService.getAssignedSpawn(spPlayers[1]) == chosen)

positions[spPlayers[2].UserId] = Vector3.new(-64, 4, 40)
positions[spPlayers[3].UserId] = Vector3.new(-62, 4, 38)
positions[spPlayers[4].UserId] = Vector3.new(-66, 4, 42)
local chosen2 = MatchService.chooseRespawnSpawn(spPlayers[1])
check("적이 다른 곳(스폰 4)에 모이면 그곳 회피", chosen2 ~= 4, chosen2)
resetScenario()

MatchService.setMode("Duo")
local teamRespawn = {}
for i = 1, 4 do
	teamRespawn[i] = makePlayer("TeamRespawn" .. i)
	MatchService.joinLobby(teamRespawn[i])
end
tickPastCountdown()
local myTeamA = {}
local enemyB = {}
for _, p in teamRespawn do
	if MatchService.getTeam(p) == "TeamA" then
		table.insert(myTeamA, p)
	else
		table.insert(enemyB, p)
	end
end
positions = {}
positions[enemyB[1].UserId] = Vector3.new(-64, 4, -40) -- 스폰 1 근처
positions[enemyB[2].UserId] = Vector3.new(64, 4, 40) -- 스폰 2 근처
positions[myTeamA[2].UserId] = Vector3.new(64, 4, -40) -- 아군이 스폰 3 근처에 있어도 무시되어야 함
local chosenTeam = MatchService.chooseRespawnSpawn(myTeamA[1])
local chosenTeamSpec = spawnList[chosenTeam]
local minEnemyDist = math.huge
for _, e in enemyB do
	local pos = positions[e.UserId]
	local d = math.sqrt((pos.X - chosenTeamSpec.Position.X) ^ 2 + (pos.Y - chosenTeamSpec.Position.Y) ^ 2 + (pos.Z - chosenTeamSpec.Position.Z) ^ 2)
	if d < minEnemyDist then
		minEnemyDist = d
	end
end
check("팀전 리스폰: 상대 팀과 가장 먼 스폰 (스폰 3)", chosenTeam == 3, chosenTeam)
check("팀전 리스폰: 아군 위치는 적으로 계산하지 않음 (스폰 3 선택)", chosenTeam ~= 1 and chosenTeam ~= 2)
check("팀전 리스폰 거리 24 studs 이상", minEnemyDist >= Config.Match.RespawnMinEnemyDistance, minEnemyDist)
resetScenario()

-- ════════════════════════════════════════════════════════════════
-- [13] 경기 종료 후 공격 차단 (+ 관전자 · 충전 취소 · 이동 고정)
-- ════════════════════════════════════════════════════════════════
print("[13] 경기 종료 후 공격 차단 · 관전자 차단 · 충전 취소 · 이동 고정")

MatchService.setMode("FFA")
local ef1 = makeFighter(Vector3.new(0, 3, 0), Vector3.new(0, 0, -1))
local ef2 = makeFighter(Vector3.new(0, 3, -15), Vector3.new(0, 0, -1))
local spectator = makeFighter(Vector3.new(20, 3, 0), Vector3.new(0, 0, -1))
ActionService.setParticipantChecker(function(player: any): boolean
	if MatchService.getPhase() == Constants.MatchPhase.InProgress then
		return MatchService.isParticipant(player)
	end
	return true
end)
EnergyService.setCurrent(ef1.player, 100)
EnergyService.setCurrent(ef2.player, 100)
MatchService.joinLobby(ef1.player)
MatchService.joinLobby(ef2.player)
tickPastCountdown()
local inShotOk, inShotCode, inShotInfo = CombatService.requestFire(ef1.player, { X = 0, Y = 0, Z = -1 }, 10000.0)
check("경기 중 참가자 공격 승인 (명중 25)", inShotOk == true and inShotInfo ~= nil and inShotInfo.hit == true and inShotInfo.damage == 25, tostring(inShotCode))

local specFightResp = ActionService.handle(spectator.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 } } }, 10010.0)
check("경기 중 관전자(비참가자) 공격 차단 (NOT_IN_MATCH)", specFightResp.ok == false and specFightResp.code == Constants.Errors.NotInMatch, tostring(specFightResp.code))
local specDashResp = ActionService.handle(spectator.player, { action = "Dash", payload = { direction = { X = 1, Y = 0, Z = 0 } } }, 10011.0)
check("경기 중 관전자 대시도 차단 (NOT_IN_MATCH)", specDashResp.ok == false and specDashResp.code == Constants.Errors.NotInMatch)
local modeChangeInMatch, modeChangeCode = MatchService.setMode("Duel")
check("진행 중 모드 변경 거부 (ALREADY_RUNNING)", modeChangeInMatch == false and modeChangeCode == Constants.Errors.AlreadyRunning)

CombatService.ensure(ef2.player)
local ef2Entry = CombatService.get(ef2.player)
if ef2Entry ~= nil then
	ef2Entry.WeaponId = "CHARGER"
end
local chargeOk, chargeCode = CombatService.requestChargeStart(ef2.player, 10020.0)
check("경기 중 CHARGER 충전 시작", chargeOk == true and CombatService.isCharging(ef2.player) == true, tostring(chargeCode))

local endRes13 = MatchService.endMatch("TestEnd")
check("경기 종료 (Ended)", endRes13 == true and MatchService.getPhase() == Constants.MatchPhase.Ended)
check("종료 시 진행 중 충전 취소 (종료 훅)", CombatService.isCharging(ef2.player) == false)
check("종료 후 이동 고정", MatchService.isMovementLocked() == true and MovementService.isMoveLocked() == true)

local afterFireOk, afterFireCode = CombatService.requestFire(ef1.player, { X = 0, Y = 0, Z = -1 }, 10030.0)
check("종료 후 requestFire 차단 (NOT_IN_MATCH)", afterFireOk == false and afterFireCode == Constants.Errors.NotInMatch)
local afterChargeOk, afterChargeCode = CombatService.requestChargeStart(ef2.player, 10031.0)
check("종료 후 ChargeStart 차단 (NOT_IN_MATCH)", afterChargeOk == false and afterChargeCode == Constants.Errors.NotInMatch)
local afterActionResp = ActionService.handle(ef1.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 } } }, 10032.0)
check("종료 후 ActionService Fire 차단 (NOT_IN_MATCH)", afterActionResp.ok == false and afterActionResp.code == Constants.Errors.NotInMatch)
MatchService.tick(0.01)
check("결과 화면 진입 (Result)", MatchService.getPhase() == Constants.MatchPhase.Result)
local resultFireOk, resultFireCode = CombatService.requestFire(ef1.player, { X = 0, Y = 0, Z = -1 }, 10040.0)
check("결과 화면에서도 공격 차단 (NOT_IN_MATCH)", resultFireOk == false and resultFireCode == Constants.Errors.NotInMatch)
resetScenario()

-- ════════════════════════════════════════════════════════════════
-- [14] 플레이어 퇴장 시 상태 정리
-- ════════════════════════════════════════════════════════════════
print("[14] 플레이어 퇴장 시 상태 정리 (+ 카운트다운 취소 · 중단 경기 전적 제외)")

MatchService.setMode("FFA")
local lv1 = makePlayer("Leave1")
local lv2 = makePlayer("Leave2")
local lv3 = makePlayer("Leave3")
joinAll({ lv1, lv2, lv3 })
tickPastCountdown()
ScoreService.recordKill(lv1, lv2, "BLASTER", 11000.0)
ScoreService.resetForRespawn(lv2)
check("L1 점수 1 · L2 리스폰 예약 3초", MatchService.getMatchScore(lv1) == 1 and MatchService.getRespawnRemaining(lv2) == 3)
check("L2 퇴장 처리", MatchService.unregisterPlayer(lv2) == true)
check("남은 인원 2명 (FFA 최소 2) → 경기 계속", MatchService.getPhase() == Constants.MatchPhase.InProgress and MatchService.getPlayerCount() == 2)
check("퇴장자 리스폰 예약 제거", MatchService.getRespawnRemaining(lv2) == nil)
check("퇴장자 스냅샷 제외 (Participants·Scoreboard)", table.find(MatchService.getState().Participants, lv2.UserId) == nil and scoreOf(MatchService.getState(), lv2.UserId) == nil)
check("남은 참가자 상태 유지 (L1 점수 1)", MatchService.getMatchScore(lv1) == 1 and MatchService.isParticipant(lv1) == true)
check("없는 플레이어 퇴장 false", MatchService.unregisterPlayer(lv2) == false)

local beforeRec = #recorded
MatchService.unregisterPlayer(lv3)
check("최소 인원 미달 → 경기 중단 (NotEnoughPlayers)", MatchService.getPhase() == Constants.MatchPhase.Ended and MatchService.getLastResult() ~= nil and MatchService.getLastResult().reason == "NotEnoughPlayers")
local res14 = MatchService.getLastResult()
check("중단 경기: ranked=false · cancelled=true · 승자 없음", res14 ~= nil and res14.ranked == false and res14.cancelled == true and res14.winnerTeam == nil and #res14.winnerUserIds == 0)
check("중단 경기 전적 기록 없음", #recorded == beforeRec)
MatchService.tick(0.01)
check("중단 뒤 Result 단계 표시 가능", MatchService.getPhase() == Constants.MatchPhase.Result)
local retOk = MatchService.requestReturnToLobby(lv1)
check("결과 화면에서 마지막 참가자 로비 복귀 → Idle", retOk == true and MatchService.getPhase() == Constants.MatchPhase.Idle and MatchService.getPlayerCount() == 0)
resetScenario()

MatchService.setMode("Duo")
local cx = {}
for i = 1, 4 do
	cx[i] = makePlayer("Cancel" .. i)
	MatchService.joinLobby(cx[i])
end
check("Duo Countdown 시작", MatchService.getPhase() == Constants.MatchPhase.Countdown)
check("카운트다운 중 1명 퇴장", MatchService.unregisterPlayer(cx[4]) == true)
-- 6단계: 2대2 카운트다운 이탈 → 남은 팀 승리 처리 (5단계의 NotEnoughPlayers 중단을 대체)
local cancelResult = MatchService.getLastResult()
check(
	"6단계: 2대2 카운트다운 이탈 → 남은 팀 승리 (OpponentLeft · ranked)",
	MatchService.getPhase() == Constants.MatchPhase.Ended
		and cancelResult ~= nil
		and cancelResult.reason == "OpponentLeft"
		and cancelResult.ranked == true
		and cancelResult.cancelled == false
		and cancelResult.draw == false
)
check("이탈 팀의 상대 TeamA 승리 (남은 참가자 3명 · 이탈자 제외)", cancelResult ~= nil and cancelResult.winnerTeam == "TeamA" and MatchService.getPlayerCount() == 3 and table.find(MatchService.getState().Participants, cx[4].UserId) == nil and #cancelResult.players == 3)
local forfeitWinnersOk = cancelResult ~= nil and #cancelResult.winnerUserIds == 2 and table.find(cancelResult.winnerUserIds, cx[1].UserId) ~= nil and table.find(cancelResult.winnerUserIds, cx[3].UserId) ~= nil
check("승자: 남은 TeamA 두 명", forfeitWinnersOk)
local forfeitRecordedWins = 0
local forfeitRecordedLosses = 0
for _, rec in recorded do
	if rec.result.reason == "OpponentLeft" then
		if rec.won == true then
			forfeitRecordedWins += 1
		else
			forfeitRecordedLosses += 1
		end
	end
end
check("이탈자 전적 제외 · 남은 3명에게 정상 전적 1회 (승리 2 · 패배 1)", #recorded == 3 and forfeitRecordedWins == 2 and forfeitRecordedLosses == 1)
check("결과 화면에서 참가자 1명 로비 복귀 처리 (Leave)", MatchService.leaveLobby(cx[3]) == true and MatchService.isParticipant(cx[3]) == false and MatchService.getPlayerCount() == 2)
resetScenario()

-- ════════════════════════════════════════════════════════════════
-- [15] 연습장 승패 기록 제외
-- ════════════════════════════════════════════════════════════════
print("[15] 연습장 승패 기록 제외 (전적 미변경 · 시간/점수 판정 없음)")

MatchService.setMode("FFA")
local profPlayer = makePlayer("ProfilePlayer")
DataService.loadProfile(profPlayer)
local stats0 = DataService.getProfile(profPlayer).Stats
check("초기 전적 0/0/0/0", stats0.MatchesPlayed == 0 and stats0.Wins == 0 and stats0.Kills == 0 and stats0.Deaths == 0)
clearLog()
local pracPlay = LobbyService.handle(profPlayer, { action = "Play", payload = { modeId = "Practice" }, clientTime = 12000.0 })
check("연습장 Play 승인 (혼자 입장)", pracPlay.ok == true and MatchService.getModeId() == "Practice" and MatchService.getPhase() == Constants.MatchPhase.Countdown)
tickPastCountdown()
local pracSnap = MatchService.getState()
check("연습장 스냅샷: IsPractice · 점수/시간 0 · Max 1", pracSnap.IsPractice == true and pracSnap.ScoreLimit == 0 and pracSnap.TimeLimitSeconds == 0 and pracSnap.MaxPlayers == 1)
MatchService.tick(600)
check("연습장 시간 제한 없음 (600초 지나도 InProgress)", MatchService.getPhase() == Constants.MatchPhase.InProgress)
ScoreService.recordKill(profPlayer, profPlayer, "BLASTER", 12010.0)
ScoreService.resetForRespawn(profPlayer)
check("연습장 자해에도 점수 0", MatchService.getMatchScore(profPlayer) == 0)
MatchService.endMatch("Manual")
local res15 = MatchService.getLastResult()
check("연습장 결과: ranked=false · reason Practice · 승패 없음", res15 ~= nil and res15.ranked == false and res15.reason == "Practice" and res15.draw == false and res15.winnerTeam == nil and #res15.winnerUserIds == 0)
check("연습장 결과: 전적 기록 훅 호출 없음", #recorded == 0)
local statsPractice = DataService.getProfile(profPlayer).Stats
check("연습장 뒤 전적 그대로 (0/0/0/0)", statsPractice.MatchesPlayed == 0 and statsPractice.Wins == 0 and statsPractice.Kills == 0 and statsPractice.Deaths == 0)
resetScenario()

-- 대조: 일반 개인전 승리는 전적에 반영
MatchService.setMode("FFA")
local partnerPlayer = makePlayer("Partner")
DataService.loadProfile(partnerPlayer)
MatchService.joinLobby(profPlayer)
MatchService.joinLobby(partnerPlayer)
tickPastCountdown()
ScoreService.recordKill(profPlayer, partnerPlayer, "BLASTER", 12100.0)
ScoreService.resetForRespawn(partnerPlayer)
MatchService.tick(180.5)
MatchService.tick(0.01)
local statsWin = DataService.getProfile(profPlayer).Stats
check("일반 경기 승리 → 전적 반영 (MatchesPlayed 1 · Wins 1)", statsWin.MatchesPlayed == 1 and statsWin.Wins == 1, tostring(statsWin.MatchesPlayed))
check("일반 경기 처치/사망 전적 반영", statsWin.Kills == 1 and statsWin.Deaths == 0)
local statsLoser = DataService.getProfile(partnerPlayer).Stats
check("패배 플레이어: MatchesPlayed 1 · Wins 0 · Deaths 1", statsLoser.MatchesPlayed == 1 and statsLoser.Wins == 0 and statsLoser.Deaths == 1)
check("전적 기록 훅이 2명 호출됨", #recorded == 2)
resetScenario()

-- ════════════════════════════════════════════════════════════════
-- [16] 여러 매치 상태의 독립성
-- ════════════════════════════════════════════════════════════════
print("[16] 여러 매치 상태의 독립성 (연속 매치에서 이전 점수·팀·리스폰 잔류 없음)")

MatchService.setMode("Duo")
local ch = {}
for i = 1, 4 do
	ch[i] = makePlayer("Chain" .. i)
	MatchService.joinLobby(ch[i])
end
tickPastCountdown()
local chA = {}
local chB = {}
for _, p in ch do
	if MatchService.getTeam(p) == "TeamA" then
		table.insert(chA, p)
	else
		table.insert(chB, p)
	end
end
ScoreService.recordKill(chA[1], chB[1], "BLASTER", 13000.0)
ScoreService.resetForRespawn(chB[1])
ScoreService.recordKill(chA[1], chB[2], "BLASTER", 13001.0)
ScoreService.resetForRespawn(chB[2])
ScoreService.recordKill(chB[1], chA[2], "BLASTER", 13002.0)
ScoreService.resetForRespawn(chA[2])
check("1차전 팀 점수 TeamA 2 · TeamB 1", MatchService.getTeamScore("TeamA") == 2 and MatchService.getTeamScore("TeamB") == 1)
check("1차전 리스폰 예약 남아 있음", MatchService.getRespawnRemaining(chA[2]) == 3)
MatchService.endMatch("TimeUp")
MatchService.tick(0.01)
check("1차전 결과 표시 (Result)", MatchService.getPhase() == Constants.MatchPhase.Result and MatchService.getLastResult() ~= nil)
check("1차전 결과: TeamA 승리", MatchService.getLastResult().winnerTeam == "TeamA")

clearLog()
local nextOkCount = 0
for i = 1, 4 do
	local nextResp = LobbyService.handle(ch[i], { action = "NextMatch", payload = nil })
	if nextResp.ok == true then
		nextOkCount += 1
	end
end
check("4명 모두 다음 경기 요청 승인", nextOkCount == 4)
check("다음 경기 자동 시작 (Countdown)", MatchService.getPhase() == Constants.MatchPhase.Countdown, MatchService.getPhase())
check("로비 복귀(Returning) → Starting → Countdown 순서", table.find(stateLog, "Returning") ~= nil and table.find(stateLog, "Starting") ~= nil)
local freshSnap = MatchService.getState()
check("2차전: 팀 점수 초기화 (0 : 0)", (freshSnap.TeamScores["TeamA"] or 0) == 0 and (freshSnap.TeamScores["TeamB"] or 0) == 0)
local allZero = true
for _, entry in freshSnap.Scoreboard do
	if entry.score ~= 0 or entry.kills ~= 0 or entry.deaths ~= 0 or entry.maxStreak ~= 0 then
		allZero = false
	end
end
check("2차전: 점수판 처치·사망·점수 모두 0", allZero)
check("2차전: 이전 결과 잔류 없음 (Result=nil · getLastResult=nil)", freshSnap.Result == nil and MatchService.getLastResult() == nil)
local noRespawnLeft = true
for _, p in ch do
	if MatchService.getRespawnRemaining(p) ~= nil then
		noRespawnLeft = false
	end
end
check("2차전: 이전 리스폰 예약 잔류 없음", noRespawnLeft)
local freshTeamCounts = { TeamA = 0, TeamB = 0 }
for _, entry in freshSnap.Scoreboard do
	freshTeamCounts[entry.teamId] = (freshTeamCounts[entry.teamId] or 0) + 1
end
check("2차전: 팀 재배정 2:2", freshTeamCounts.TeamA == 2 and freshTeamCounts.TeamB == 2)
check("2차전: ScoreService 기록 초기화 (처치 0)", ScoreService.getStats(chA[1]).kills == 0 and ScoreService.getStats(chB[1]).kills == 0)
tickPastCountdown()
check("2차전 InProgress", MatchService.getPhase() == Constants.MatchPhase.InProgress)
check("2차전 시작 점수 0 (이전 점수 잔류 없음)", MatchService.getMatchScore(chA[1]) == 0 and MatchService.getTeamScore("TeamA") == 0 and MatchService.getTeamScore("TeamB") == 0)
ScoreService.recordKill(chA[1], chB[1], "BLASTER", 13100.0)
ScoreService.resetForRespawn(chB[1])
check("2차전 첫 처치 → 점수 1 (누적 아님)", MatchService.getMatchScore(chA[1]) == 1 and MatchService.getTeamScore("TeamA") == 1)

MatchService.endMatch("TestEnd")
MatchService.tick(0.01)
local lastCh = ch[4]
for i = 1, 3 do
	MatchService.requestNextMatch(ch[i])
end
check("3명 다음 경기 선택 후 아직 Result (1명 미선택)", MatchService.getPhase() == Constants.MatchPhase.Result)
local backResp = LobbyService.handle(lastCh, { action = "ReturnToLobby", payload = nil })
check("마지막 1명 로비 복귀 → 다음 경기 참가자만 남김", backResp.ok == true and MatchService.getPhase() == Constants.MatchPhase.Waiting and MatchService.getPlayerCount() == 3)
check("Duo는 4명 필요 → 3명이면 자동 시작 안 함", MatchService.getCountdownRemaining() == 0 and MatchService.getPhase() == Constants.MatchPhase.Waiting)
check("로비 복귀 플레이어는 참가자에서 제외", MatchService.isParticipant(lastCh) == false)
resetScenario()

-- ════════════════════════════════════════════════════════════════
-- [S] 로비 요청 · 서버 보안 검증
-- ════════════════════════════════════════════════════════════════
print("[S] 로비 요청 · 서버 보안 검증 (허용 모드 · 잘못된 payload · 단계 위반)")

MatchService.setMode("FFA")
local secPlayer = makePlayer("Sec")

check("요청이 표가 아니면 INVALID_PAYLOAD", LobbyService.handle(secPlayer, "Play").code == Constants.Errors.InvalidPayload)
check("action 없는 요청 → INVALID_PAYLOAD", LobbyService.handle(secPlayer, {}).code == Constants.Errors.InvalidPayload)
check("action이 숫자 → INVALID_PAYLOAD", LobbyService.handle(secPlayer, { action = 123 }).code == Constants.Errors.InvalidPayload)
check("알 수 없는 action → UNKNOWN_ACTION", LobbyService.handle(secPlayer, { action = "SetScore" }).code == Constants.Errors.UnknownAction)

local secTeam = LobbyService.handle(secPlayer, { action = "Play", payload = { modeId = "FFA" }, team = "TeamA" })
check("요청 표에 team 필드 → INVALID_PAYLOAD", secTeam.ok == false and secTeam.code == Constants.Errors.InvalidPayload)
local secScore = LobbyService.handle(secPlayer, { action = "Play", payload = { modeId = "FFA", score = 99 } })
check("payload에 score 필드 → INVALID_PAYLOAD", secScore.ok == false and secScore.code == Constants.Errors.InvalidPayload)
local secTeamId = LobbyService.handle(secPlayer, { action = "Play", payload = { modeId = "FFA", teamId = "TeamB" } })
check("payload에 teamId 필드 → INVALID_PAYLOAD", secTeamId.ok == false and secTeamId.code == Constants.Errors.InvalidPayload)
local secKills = LobbyService.handle(secPlayer, { action = "Play", payload = { modeId = "FFA", kills = 15 } })
check("payload에 kills 필드 → INVALID_PAYLOAD", secKills.ok == false and secKills.code == Constants.Errors.InvalidPayload)
local secExtra = LobbyService.handle(secPlayer, { action = "Play", payload = { modeId = "FFA", clientTime = 1.0 } })
check("payload에 허용 외 키 → INVALID_PAYLOAD", secExtra.ok == false and secExtra.code == Constants.Errors.InvalidPayload)
local secNan = LobbyService.handle(secPlayer, { action = "Play", payload = { modeId = "FFA" }, clientTime = 0 / 0 })
check("clientTime NaN → INVALID_PAYLOAD", secNan.ok == false and secNan.code == Constants.Errors.InvalidPayload)
local secInf = LobbyService.handle(secPlayer, { action = "Play", payload = { modeId = "FFA" }, clientTime = math.huge })
check("clientTime Inf → INVALID_PAYLOAD", secInf.ok == false and secInf.code == Constants.Errors.InvalidPayload)

local secBadMode = LobbyService.handle(secPlayer, { action = "SelectMode", payload = { modeId = "NOPE" } })
check("없는 모드 선택 → INVALID_MODE", secBadMode.ok == false and secBadMode.code == Constants.Errors.InvalidMode)
local secNumMode = LobbyService.handle(secPlayer, { action = "SelectMode", payload = { modeId = 123 } })
check("모드 id가 숫자 → INVALID_PAYLOAD", secNumMode.ok == false and secNumMode.code == Constants.Errors.InvalidPayload)
local secExtraMode = LobbyService.handle(secPlayer, { action = "SelectMode", payload = { modeId = "FFA", extra = true } })
check("모드 선택 payload 추가 키 → INVALID_PAYLOAD", secExtraMode.ok == false and secExtraMode.code == Constants.Errors.InvalidPayload)

local secSelect = LobbyService.handle(secPlayer, { action = "SelectMode", payload = { modeId = "Duel" } })
check("허용 모드 선택 승인 (Duel)", secSelect.ok == true and MatchService.getModeId() == "Duel")
check("모드 선택만으로는 참가되지 않음", MatchService.isParticipant(secPlayer) == false)
check("로비에서 ReturnToLobby → NOT_IN_LOBBY", LobbyService.handle(secPlayer, { action = "ReturnToLobby" }).code == Constants.Errors.NotInLobby)
check("로비에서 NextMatch → NOT_IN_LOBBY", LobbyService.handle(secPlayer, { action = "NextMatch" }).code == Constants.Errors.NotInLobby)
check("로비에서 Leave (미참가) → NOT_IN_LOBBY", LobbyService.handle(secPlayer, { action = "Leave" }).code == Constants.Errors.NotInLobby)

local secPlay = LobbyService.handle(secPlayer, { action = "Play", payload = { modeId = "Duel" } })
check("Duel Play 승인 (1명 대기)", secPlay.ok == true and MatchService.getPhase() == Constants.MatchPhase.Waiting)
local secChange = LobbyService.handle(secPlayer, { action = "SelectMode", payload = { modeId = "FFA" } })
check("모드 변경 시 대기열 초기화 (FFA · 참가 해제)", secChange.ok == true and MatchService.getModeId() == "FFA" and MatchService.getPlayerCount() == 0 and MatchService.isParticipant(secPlayer) == false)
resetScenario()

MatchService.setMode("Duo")
local secDuo = {}
for i = 1, 4 do
	secDuo[i] = makePlayer("SecDuo" .. i)
	LobbyService.handle(secDuo[i], { action = "Play", payload = { modeId = "Duo" } })
end
check("Duo 4명 Play → Countdown", MatchService.getPhase() == Constants.MatchPhase.Countdown)
local fifth = makePlayer("Fifth")
local fifthCountdown = LobbyService.handle(fifth, { action = "Play", payload = { modeId = "Duo" } })
check("카운트다운 중 추가 참가(팀전) → ALREADY_RUNNING", fifthCountdown.ok == false and fifthCountdown.code == Constants.Errors.AlreadyRunning)
tickPastCountdown()
local fifthInMatch = LobbyService.handle(fifth, { action = "Play", payload = { modeId = "Duo" } })
check("진행 중 신규 참가 → ALREADY_RUNNING", fifthInMatch.ok == false and fifthInMatch.code == Constants.Errors.AlreadyRunning)
local leaveResp = LobbyService.handle(secDuo[1], { action = "Leave", payload = nil })
local duoForfeit = MatchService.getLastResult()
check(
	"6단계: 진행 중 Leave → 이탈 승리 처리 (Ended · OpponentLeft)",
	leaveResp.ok == true and MatchService.getPhase() == Constants.MatchPhase.Ended and duoForfeit ~= nil and duoForfeit.reason == "OpponentLeft"
)
check(
	"2대2 진행 중 이탈: 상대 팀(TeamB) 승리 · ranked · 남은 참가자 3명 · 이탈자 제외",
	duoForfeit ~= nil
		and duoForfeit.winnerTeam == "TeamB"
		and duoForfeit.ranked == true
		and duoForfeit.cancelled == false
		and MatchService.getPlayerCount() == 3
		and table.find(MatchService.getState().Participants, secDuo[1].UserId) == nil
)
local duoWinnersOk = duoForfeit ~= nil and #duoForfeit.winnerUserIds == 2 and table.find(duoForfeit.winnerUserIds, secDuo[2].UserId) ~= nil and table.find(duoForfeit.winnerUserIds, secDuo[4].UserId) ~= nil and table.find(duoForfeit.winnerUserIds, secDuo[1].UserId) == nil
check("승자 TeamB 두 명 · 이탈자 TeamA 제외", duoWinnersOk)
resetScenario()

-- ────────────────────────────── 결과 ──────────────────────────────
print("────────────────────────────────────────")
print(string.format("결과: %d 통과 / %d 실패 (총 %d)", passed, failed, passed + failed))
if failed > 0 then
	for _, name in failures do
		print("  실패: " .. name)
	end
	error("5단계 매치·GRID 테스트 실패: " .. tostring(failed) .. "건")
end
print("ALL PASS")
