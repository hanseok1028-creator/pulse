--[[
	PULSE · 6단계 완성도 · 플레이 경험 · 멀티플레이 안정성 검증 테스트
	────────────────────────────────────────────────────────────────────────
	run_polish_test.py가 공용·서버 모듈 + 클라이언트(SoundService · AnimationController · HudController) 원문과
	Roblox 스텁을 합쳐 실행합니다.

	검증 항목
	  [1] 1대1 이탈 승리 (InProgress · Countdown · 남은 플레이어 1명 팀 승리)
	  [2] 2대2 이탈 승리 (InProgress · Countdown · 남은 팀 승리 · 이탈자 제외)
	  [3] 결과·전적 중복 지급 방지 (멱등 endMatch · 결과 리스너 1회 · 전적 1회)
	  [4] 리스폰 중복 방지 (중복 예약 거부 · 토큰 취소 · 종료 후 리스폰 없음)
	  [5] HUD 중복 생성 방지 (재초기화·리스폰·잔여 GUI 정리 · 에너지 보간)
	  [6] 사운드 및 효과 설정 검증 (Config.Sounds/Animations/Effects/Lobby · SoundService 동작 ·
	      AnimationController 빈 ID 건너뛰기·pcall 방어)
	  [7] 여러 플레이어 동시 전투 (8명 FFA · 불변식 · 성능 측정: 틱 처리 시간·파트 생성 0·알림 수)
	  [8] 매치 종료와 공격 요청 동시 발생 (목표 점수 종료 후 즉시 차단 · 동시 처치 원자성)
	  [9] 오류·안정성 (무기 교체 후 공격 · 실드 종료 잔류 없음 · 실드 링 · 충전 구역 이탈 ·
	      로비 복귀 후 전투 입력 차단 · 퇴장 후 상태 정리)
]]

print("PULSE 6단계 완성도 · 플레이 경험 · 안정성 테스트 시작")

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
local ShieldVisualService = __M.ShieldVisualService
local SoundService = __M.SoundService
local AnimationController = __M.AnimationController
local HudController = __M.HudController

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
ShieldVisualService.init()
EnergyService.setNotifier(nil)
MovementService.setNotifier(nil)

local visualActive: { [number]: boolean } = {}
EnergyService.setShieldVisualListener(function(player: any, active: boolean)
	visualActive[player.UserId] = active
	if active then
		ShieldVisualService.attach(player)
	else
		ShieldVisualService.detach(player)
	end
end)

local stateLog: { string } = {}
local resultEvents: { any } = {}
local respawnCalls: { any } = {}
local recorded: { any } = {}
local positions: { [number]: any } = {}

local function clearLog(): ()
	stateLog = {}
	resultEvents = {}
	respawnCalls = {}
	recorded = {}
end

MatchService.onChanged(function(state: any)
	table.insert(stateLog, state.Phase)
end)
MatchService.onResult(function(result: any)
	table.insert(resultEvents, result)
end)

local trackedPlayers: { any } = {}
local trackedFighters: { any } = {}
local nextUserId = 7000

local function allocId(): number
	nextUserId += 1
	return nextUserId
end

local function makeFighter(options: any?): any
	local opts = options or {}
	local userId = allocId()
	local name = opts.displayName or ("Polish" .. tostring(userId))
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

	local character = newFakeInstance("Model")
	local humanoid = newFakeInstance("Humanoid")
	humanoid.Health = 100
	humanoid.MaxHealth = 100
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
	local look = if opts.look ~= nil then opts.look else Vector3.new(0, 0, -1)
	root.Position = position
	root.CFrame = newCFrame(position, look)
	root.Parent = character
	player.Character = character

	table.insert(__players._list, player)
	positions[userId] = position
	local fighter = { player = player, character = character, humanoid = humanoid, root = root }
	table.insert(trackedPlayers, player)
	table.insert(trackedFighters, fighter)
	return fighter
end

local function removeFromWorld(fighter: any): ()
	for i = #__players._list, 1, -1 do
		if __players._list[i] == fighter.player then
			table.remove(__players._list, i)
		end
	end
end

local function lookAt(fighter: any, target: any): any
	local from = fighter.root.Position
	local to = target.root.Position
	local dx, dy, dz = to.X - from.X, to.Y - from.Y, to.Z - from.Z
	local magnitude = math.sqrt(dx * dx + dy * dy + dz * dz)
	if magnitude < 0.0001 then
		return { X = 0, Y = 0, Z = -1 }
	end
	return { X = dx / magnitude, Y = dy / magnitude, Z = dz / magnitude }
end

local function cleanFighterState(fighter: any): ()
	ShieldVisualService.detach(fighter.player)
	CombatService.cancelCharge(fighter.player)
end

local function resetFixture(): ()
	local guard = 0
	while MatchService.getPhase() ~= "Idle" and guard < 120 do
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
		elseif phase == "InProgress" then
			MatchService.endMatch("Manual")
			MatchService.tick(0.01)
		elseif phase == "Countdown" or phase == "Starting" then
			for _, uid in table.clone(ids) do
				for _, tp in trackedPlayers do
					if tp.UserId == uid then
						MatchService.unregisterPlayer(tp)
						break
					end
				end
			end
		else
			for _, uid in table.clone(ids) do
				for _, tp in trackedPlayers do
					if tp.UserId == uid then
						MatchService.unregisterPlayer(tp)
						break
					end
				end
			end
			if MatchService.getPhase() ~= "Idle" then
				MatchService.setMode("FFA")
			end
		end
	end
	for _, fighter in trackedFighters do
		cleanFighterState(fighter)
		removeFromWorld(fighter)
	end
	trackedFighters = {}
	trackedPlayers = {}
	__players._list = {}
	positions = {}
	visualActive = {}
	MovementService.setMoveLocked(false)
	ActionService.setParticipantChecker(nil)
	CombatService.setSpreadEnabled(Config.Combat.SpreadEnabled)
	MatchService.setMode("FFA")
	clearLog()
end

MatchService.setPositionProvider(function(player: any): any
	return positions[player.UserId]
end)

MatchService.setPrepareHook(function(player: any, _spawn: any)
	EnergyService.resetForRespawn(player)
	CombatService.resetForMatch(player)
	ScoreService.resetForRespawn(player)
end)

MatchService.setRespawnHook(function(player: any, _spawn: any)
	-- 실제 init.server처럼 체력을 되살리고 상태를 초기화합니다.
	local humanoid = player.Character ~= nil and player.Character:FindFirstChildOfClass("Humanoid") or nil
	if humanoid ~= nil then
		humanoid.Health = 100
	end
	EnergyService.resetForRespawn(player)
	CombatService.onCharacterAdded(player)
	ScoreService.resetForRespawn(player)
	table.insert(respawnCalls, { userId = player.UserId })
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

local function tickPastCountdown(): ()
	MatchService.tick(Config.Match.CountdownSeconds + 0.01)
end

local function countRecordedFor(userId: number, reason: string?): number
	local count = 0
	for _, rec in recorded do
		if rec.userId == userId and (reason == nil or rec.result.reason == reason) then
			count += 1
		end
	end
	return count
end

-- ════════════════════════════════════════════════════════════════
-- [1] 1대1 이탈 승리
-- ════════════════════════════════════════════════════════════════
print("[1] 1대1 이탈 승리 (InProgress · Countdown · 남은 플레이어 팀 승리)")

MatchService.setMode("Duel")
local d1 = makeFighter({ position = Vector3.new(-10, 3, 0), look = Vector3.new(1, 0, 0) })
local d2 = makeFighter({ position = Vector3.new(10, 3, 0), look = Vector3.new(-1, 0, 0) })
MatchService.joinLobby(d1.player)
MatchService.joinLobby(d2.player)
check("Duel 2명 → Countdown", MatchService.getPhase() == Constants.MatchPhase.Countdown)
tickPastCountdown()
check("Duel InProgress · 팀 TeamA/TeamB", MatchService.getPhase() == Constants.MatchPhase.InProgress and MatchService.getTeam(d1.player) == "TeamA" and MatchService.getTeam(d2.player) == "TeamB")

check("InProgress 중 d2 퇴장 처리", MatchService.unregisterPlayer(d2.player) == true)
local duelResult = MatchService.getLastResult()
check(
	"6단계: 1대1 진행 중 이탈 → 즉시 Ended · OpponentLeft · ranked",
	MatchService.getPhase() == Constants.MatchPhase.Ended
		and duelResult ~= nil
		and duelResult.reason == "OpponentLeft"
		and duelResult.ranked == true
		and duelResult.cancelled == false
		and duelResult.draw == false
)
check("1대1 남은 플레이어(d1 · TeamA) 승리", duelResult ~= nil and duelResult.winnerTeam == "TeamA" and #duelResult.winnerUserIds == 1 and duelResult.winnerUserIds[1] == d1.player.UserId)
check("1대1 승자 팀은 남은 사람 1명이어도 그 팀 승리", duelResult ~= nil and duelResult.winnerTeam == "TeamA" and #duelResult.winnerUserIds == 1)
check("이탈자 d2 참가자·점수표에서 제외 · 남은 참가자 1명", MatchService.getPlayerCount() == 1 and table.find(MatchService.getState().Participants, d2.player.UserId) == nil and #duelResult.players == 1 and duelResult.players[1].userId == d1.player.UserId)
check("남은 플레이어 d1 전적 1회(승리) · 이탈자 전적 없음", #recorded == 1 and recorded[1].userId == d1.player.UserId and recorded[1].won == true and countRecordedFor(d2.player.UserId) == 0)

local dupEndOk, dupEndCode = MatchService.endMatch("Manual")
check("결과 중복 방지: 다시 endMatch → NotRunning · 전적 추가 없음", dupEndOk == false and dupEndCode == Constants.Errors.NotRunning and #recorded == 1)
MatchService.tick(0.01)
check("Ended → Result 진입 · 결과 알림 1회", MatchService.getPhase() == Constants.MatchPhase.Result and #resultEvents == 1)
MatchService.tick(0.02)
check("Result에서 tick 반복해도 결과 알림 중복 없음", #resultEvents == 1)
local duelReturn = MatchService.requestReturnToLobby(d1.player)
check("남은 플레이어 로비 복귀 → Idle", duelReturn == true and MatchService.getPhase() == Constants.MatchPhase.Idle and MatchService.getPlayerCount() == 0)
resetFixture()

-- 1-2: Countdown 중 이탈 (TeamA가 떠나면 TeamB 승리)
MatchService.setMode("Duel")
local c1 = makeFighter({ position = Vector3.new(-10, 3, 0) })
local c2 = makeFighter({ position = Vector3.new(10, 3, 0) })
MatchService.joinLobby(c1.player)
MatchService.joinLobby(c2.player)
check("Duel Countdown 시작", MatchService.getPhase() == Constants.MatchPhase.Countdown)
check("Countdown 중 c1 퇴장", MatchService.unregisterPlayer(c1.player) == true)
local countdownResult = MatchService.getLastResult()
check(
	"6단계: 1대1 Countdown 이탈 → 남은 플레이어(c2 · TeamB) 승리 · ranked",
	MatchService.getPhase() == Constants.MatchPhase.Ended
		and countdownResult ~= nil
		and countdownResult.reason == "OpponentLeft"
		and countdownResult.ranked == true
		and countdownResult.winnerTeam == "TeamB"
		and #countdownResult.winnerUserIds == 1
		and countdownResult.winnerUserIds[1] == c2.player.UserId
)
check("Countdown 이탈자 제외 · 남은 1명 전적 1회", MatchService.getPlayerCount() == 1 and #recorded == 1 and recorded[1].userId == c2.player.UserId and recorded[1].won == true)
MatchService.tick(0.01)
check("Countdown 이탈 종료 → Result", MatchService.getPhase() == Constants.MatchPhase.Result)
resetFixture()

-- ════════════════════════════════════════════════════════════════
-- [2] 2대2 이탈 승리
-- ════════════════════════════════════════════════════════════════
print("[2] 2대2 이탈 승리 (InProgress · Countdown · 남은 팀 승리)")

MatchService.setMode("Duo")
local q1 = makeFighter({ position = Vector3.new(-12, 3, 0), look = Vector3.new(1, 0, 0) })
local q2 = makeFighter({ position = Vector3.new(-8, 3, 4) })
local q3 = makeFighter({ position = Vector3.new(12, 3, 0), look = Vector3.new(-1, 0, 0) })
local q4 = makeFighter({ position = Vector3.new(8, 3, 4) })
for _, q in { q1, q2, q3, q4 } do
	MatchService.joinLobby(q.player)
end
check("Duo 4명 → Countdown", MatchService.getPhase() == Constants.MatchPhase.Countdown)
tickPastCountdown()
check("Duo InProgress · 2:2 팀 배정", MatchService.getPhase() == Constants.MatchPhase.InProgress and MatchService.getTeam(q1.player) == "TeamA" and MatchService.getTeam(q2.player) == "TeamB" and MatchService.getTeam(q3.player) == "TeamA" and MatchService.getTeam(q4.player) == "TeamB")

-- q1(TeamA)이 q4(TeamB)를 처치해 점수 1:0을 만든 뒤 q4가 이탈
ScoreService.recordKill(q1.player, q4.player, "BLASTER", 100.0)
check("사전 처치로 TeamA 1점", MatchService.getTeamScore("TeamA") == 1 and MatchService.getTeamScore("TeamB") == 0)
check("q4(TeamB) 이탈 처리", MatchService.unregisterPlayer(q4.player) == true)
local duoResult = MatchService.getLastResult()
check(
	"6단계: 2대2 진행 중 이탈 → 남은 팀(TeamA) 승리 · OpponentLeft · ranked",
	MatchService.getPhase() == Constants.MatchPhase.Ended
		and duoResult ~= nil
		and duoResult.reason == "OpponentLeft"
		and duoResult.ranked == true
		and duoResult.cancelled == false
		and duoResult.winnerTeam == "TeamA"
)
local duoWinnerSetOk = duoResult ~= nil and #duoResult.winnerUserIds == 2 and table.find(duoResult.winnerUserIds, q1.player.UserId) ~= nil and table.find(duoResult.winnerUserIds, q3.player.UserId) ~= nil
check("승자: 남은 TeamA 두 명 · 이탈자 제외", duoWinnerSetOk and table.find(duoResult.winnerUserIds, q4.player.UserId) == nil)
check("이탈자 제외 점수표 3명 · 점수 보존(TeamA 1)", #duoResult.players == 3 and duoResult.teamScores["TeamA"] == 1 and duoResult.teamScores["TeamB"] == 0 and MatchService.getPlayerCount() == 3)
local duoWins, duoLosses, duoLeaverRec = 0, 0, 0
for _, rec in recorded do
	if rec.userId == q4.player.UserId then
		duoLeaverRec += 1
	end
	if rec.result.reason == "OpponentLeft" then
		if rec.won == true then
			duoWins += 1
		else
			duoLosses += 1
		end
	end
end
check("남은 3명에게 정상 결과 처리 1회씩 (승리 2 · 패배 1) · 이탈자 0회", #recorded == 3 and duoWins == 2 and duoLosses == 1 and duoLeaverRec == 0)
MatchService.tick(0.01)
check("Duo 이탈 종료 → Result", MatchService.getPhase() == Constants.MatchPhase.Result and #resultEvents == 1)
resetFixture()

-- Duo Countdown 중 이탈 → 남은 팀 승리
MatchService.setMode("Duo")
local k1 = makeFighter({ position = Vector3.new(-12, 3, 0) })
local k2 = makeFighter({ position = Vector3.new(-8, 3, 4) })
local k3 = makeFighter({ position = Vector3.new(12, 3, 0) })
local k4 = makeFighter({ position = Vector3.new(8, 3, 4) })
for _, k in { k1, k2, k3, k4 } do
	MatchService.joinLobby(k.player)
end
check("Duo Countdown 시작 (2차)", MatchService.getPhase() == Constants.MatchPhase.Countdown)
MatchService.unregisterPlayer(k2.player)
local duoCountdownResult = MatchService.getLastResult()
check(
	"6단계: 2대2 Countdown 이탈(k2 · TeamB) → TeamA 승리",
	MatchService.getPhase() == Constants.MatchPhase.Ended
		and duoCountdownResult ~= nil
		and duoCountdownResult.reason == "OpponentLeft"
		and duoCountdownResult.winnerTeam == "TeamA"
		and duoCountdownResult.ranked == true
)
local kWinOk = duoCountdownResult ~= nil and #duoCountdownResult.winnerUserIds == 2 and table.find(duoCountdownResult.winnerUserIds, k1.player.UserId) ~= nil and table.find(duoCountdownResult.winnerUserIds, k3.player.UserId) ~= nil
check("2대2 Countdown 이탈: 남은 TeamA 두 명 승리 · 이탈자 제외", kWinOk and MatchService.getPlayerCount() == 3 and table.find(MatchService.getState().Participants, k2.player.UserId) == nil)
resetFixture()

-- ════════════════════════════════════════════════════════════════
-- [3] 결과·전적 중복 지급 방지
-- ════════════════════════════════════════════════════════════════
print("[3] 결과·전적 중복 지급 방지 (목표 점수 종료 · 멱등)")

MatchService.setMode("FFA")
local m1 = makeFighter({ position = Vector3.new(-8, 3, 0) })
local m2 = makeFighter({ position = Vector3.new(8, 3, 0) })
MatchService.joinLobby(m1.player)
MatchService.joinLobby(m2.player)
tickPastCountdown()
for index = 1, Config.Modes.FFA.ScoreLimit do
	ScoreService.resetForRespawn(m2.player)
	ScoreService.recordKill(m1.player, m2.player, "BLASTER", 1000.0 + index)
	if MatchService.getPhase() == Constants.MatchPhase.InProgress then
		MatchService.tick(3.1, 1000.0 + index)
	end
end
check("목표 점수 15 도달 → 즉시 Ended · ScoreLimit", MatchService.getPhase() == Constants.MatchPhase.Ended and MatchService.getLastResult() ~= nil and MatchService.getLastResult().reason == "ScoreLimit")
check("전적 기록: m1 승리 1회 · m2 패배 1회 (총 2회)", #recorded == 2 and countRecordedFor(m1.player.UserId) == 1 and countRecordedFor(m2.player.UserId) == 1 and recorded[1].won == true)
local beforeDup = #recorded
local dupA, dupACode = MatchService.endMatch("ScoreLimit")
local dupB, dupBCode = MatchService.endMatch("Manual")
check("endMatch 재호출 2회 모두 NotRunning · 전적·결과 변화 없음", dupA == false and dupACode == Constants.Errors.NotRunning and dupB == false and dupBCode == Constants.Errors.NotRunning and #recorded == beforeDup)
check("종료 후 resultListeners는 아직 0 (Ended → Result 전)", #resultEvents == 0)
MatchService.tick(0.01)
check("Result 진입 · 결과 알림 정확히 1회", MatchService.getPhase() == Constants.MatchPhase.Result and #resultEvents == 1)
MatchService.tick(0.5)
MatchService.tick(1.0)
check("Result 유지 중 결과 알림 중복 없음 · 전적 추가 없음", MatchService.getPhase() == Constants.MatchPhase.Result and #resultEvents == 1 and #recorded == beforeDup)
local scoreResult = MatchService.getLastResult()
check("결과표: 우승자 m1 1명 · 점수 15 · 처치 15", scoreResult ~= nil and #scoreResult.winnerUserIds == 1 and scoreResult.winnerUserIds[1] == m1.player.UserId and scoreResult.topScore == 15 and #scoreResult.players == 2)
resetFixture()

-- ════════════════════════════════════════════════════════════════
-- [4] 리스폰 중복 방지
-- ════════════════════════════════════════════════════════════════
print("[4] 리스폰 중복 방지 (중복 예약 · 토큰 취소 · 종료 후 리스폰 없음)")

MatchService.setMode("FFA")
local e1 = makeFighter({ position = Vector3.new(-8, 3, 0) })
local e2 = makeFighter({ position = Vector3.new(8, 3, 0) })
MatchService.joinLobby(e1.player)
MatchService.joinLobby(e2.player)
tickPastCountdown()

ScoreService.recordKill(e1.player, e2.player, "BLASTER", 2000.0)
check("처치 → e2 리스폰 예약 3초", MatchService.getRespawnRemaining(e2.player) == 3 and #respawnCalls == 0)
check("두 번째 사망 예약 거부 (중복 예약 없음 · 남은 시간 유지)", MatchService.onPlayerDied(e2.player) == false and MatchService.getRespawnRemaining(e2.player) == 3)
local secondKillInfo = ScoreService.recordKill(e1.player, e2.player, "BLASTER", 2000.1)
check("이미 사망한 대상 재처치 기록 nil (중복 처치 방지)", secondKillInfo == nil and MatchService.getMatchScore(e1.player) == 1)
check("중복 예약 뒤에도 리스폰 훅 0회", #respawnCalls == 0)

MatchService.tick(1.0, 2001.0)
check("1초 경과: 남은 2초 · 리스폰 없음", math.abs((MatchService.getRespawnRemaining(e2.player) or -1) - 2) < 1e-6 and #respawnCalls == 0)
MatchService.tick(1.99, 2003.0)
check("2.99초: 아직 리스폰 없음", #respawnCalls == 0)
MatchService.tick(0.02, 2003.02)
check("3초 경과: 리스폰 정확히 1회 · 예약 해제", #respawnCalls == 1 and respawnCalls[1].userId == e2.player.UserId and MatchService.getRespawnRemaining(e2.player) == nil)
MatchService.tick(3.0, 2006.0)
MatchService.tick(3.0, 2009.0)
check("추가 tick으로 중복 리스폰 없음 (여전히 1회)", #respawnCalls == 1)

-- 종료로 리스폰 예약 취소(토큰 무효화): 종료 후 tick에도 리스폰 없음
ScoreService.recordKill(e1.player, e2.player, "BLASTER", 3000.0)
MatchService.tick(1.0, 3001.0)
local beforeEndRespawns = #respawnCalls
MatchService.endMatch("Manual")
MatchService.tick(5.0, 3006.0)
MatchService.tick(0.01, 3006.01)
check("경기 종료로 리스폰 예약 취소 · 종료 후 리스폰 없음", #respawnCalls == beforeEndRespawns and MatchService.getPhase() == Constants.MatchPhase.Result)
resetFixture()

-- ════════════════════════════════════════════════════════════════
-- [5] HUD 중복 생성 방지
-- ════════════════════════════════════════════════════════════════
print("[5] HUD 중복 생성 방지 (재초기화 · 잔여 GUI · 리스폰 · 에너지 보간)")

local function countHuds(): number
	local count = 0
	for _, child in __playerGui:GetChildren() do
		if child.Name == "PulseHud" then
			count += 1
		end
	end
	return count
end

HudController.destroy()
HudController.init()
local firstHud = HudController.getGui()
check("HUD 최초 init → PlayerGui에 PulseHud 1개", firstHud ~= nil and countHuds() == 1 and HudController.isReady() == true)
check("HUD ResetOnSpawn=false · IgnoreGuiInset=true (리스폰에도 유지)", firstHud ~= nil and firstHud.ResetOnSpawn == false and firstHud.IgnoreGuiInset == true)
checkEq("HUD DisplayOrder 10", firstHud ~= nil and firstHud.DisplayOrder or -1, 10)

HudController.init()
check("HUD init 두 번째 호출 → 같은 GUI 재사용 · 중복 생성 없음", HudController.getGui() == firstHud and countHuds() == 1)

-- 캐릭터 리스폰 시나리오: HUD는 CharacterAdded와 무관하게 유지(재생성 없음)
local fakeCharacter = newFakeInstance("Model")
__localPlayer.Character = fakeCharacter
HudController.init()
check("리스폰(캐릭터 교체) 뒤에도 PulseHud 1개 그대로", countHuds() == 1 and HudController.getGui() == firstHud)
__localPlayer.Character = nil

-- 잔여/중복 PulseHud가 있으면 init이 정리하고 1개만 남김
HudController.destroy()
check("HUD destroy 후 PulseHud 0개", countHuds() == 0)
local stray1 = newFakeInstance("ScreenGui")
stray1.Name = "PulseHud"
stray1.Parent = __playerGui
local stray2 = newFakeInstance("ScreenGui")
stray2.Name = "PulseHud"
stray2.Parent = __playerGui
HudController.init()
check("잔여 PulseHud 2개가 있어도 init 후 정확히 1개", countHuds() == 1 and HudController.getGui() ~= stray1 and HudController.getGui() ~= stray2)

-- 에너지 게이지 보간(값 lerp) — RenderStepped 콜백 직접 호출
HudController.setEnergy(0, 100)
local renderFn = __renderCallbacks[#__renderCallbacks]
for _ = 1, 180 do
	renderFn(0.016)
end
check("에너지 게이지 보간: 100 → 0 목표로 수렴", HudController.getDisplayedEnergy() < 1.5, HudController.getDisplayedEnergy())
HudController.setEnergy(100, 100)
for _ = 1, 180 do
	renderFn(0.016)
end
check("에너지 게이지 보간: 0 → 100 목표로 수렴", HudController.getDisplayedEnergy() > 98.5, HudController.getDisplayedEnergy())
HudController.setChargingZone("A", 30, true)
HudController.setChargingZone("A", 30, false)
HudController.setChargingZone(nil, 0, false)
HudController.setShieldStatus(true, 2.5, 0, true)
HudController.setShieldStatus(false, 0, 1.2, true)
HudController.setScoreStats(3, 1, 300, 2, 2)
HudController.addKillFeed({ killerName = "A", victimName = "B", weaponId = "BLASTER", streak = 2 })
HudController.showNotice("피격!", Config.UI.DeathFeedColor, 0.5)
HudController.showHitMarker(false)
check("HUD 갱신 API 호출에 오류 없음 · GUI 1개 유지", countHuds() == 1 and HudController.isReady() == true)
HudController.destroy()

-- ════════════════════════════════════════════════════════════════
-- [6] 사운드 및 효과 설정 검증
-- ════════════════════════════════════════════════════════════════
print("[6] 사운드 및 효과 설정 검증 (Config · SoundService · AnimationController)")

local validConfig, configIssues = Config.validate()
check("Config.validate() 6단계 포함 통과", validConfig == true, #configIssues)
if not validConfig then
	for _, issue in configIssues do
		print("    Config 오류: " .. tostring(issue))
	end
end

-- 필수 사운드 키와 기본 빈 SoundId(지어낸 외부 음원 없음)
local requiredKeys = {
	"LobbyBGM",
	"ButtonClick",
	"Countdown",
	"MatchStart",
	"Fire_BLASTER",
	"Fire_RAPID",
	"Fire_CHARGER",
	"Hit",
	"Dash",
	"ShieldActivate",
	"ShieldBlocked",
	"Kill",
	"MatchEnd",
	"Victory",
	"Defeat",
}
local allRequiredOk = true
for _, key in requiredKeys do
	local spec = SoundService.getSpec(key)
	if spec == nil or type(spec.SoundId) ~= "string" or spec.SoundId ~= "" then
		allRequiredOk = false
	end
end
check("필수 사운드 15종 존재 · 기본 SoundId 모두 빈 값(외부 음원 미사용)", allRequiredOk)
check("무기별 발사음 매핑 (BLASTER/RAPID/CHARGER)", SoundService.getFireKey("BLASTER") == "Fire_BLASTER" and SoundService.getFireKey("RAPID") == "Fire_RAPID" and SoundService.getFireKey("CHARGER") == "Fire_CHARGER" and SoundService.getFireKey("NOPE") == nil)
check("볼륨 클램프 0~1 (5 → 1 · -1 → 0 · NaN → 0)", SoundService.clampVolume(5) == 1 and SoundService.clampVolume(-1) == 0 and SoundService.clampVolume(0 / 0) == 0)
check("SoundId 형식 검사 (빈 값·rbxassetid·rbxasset 허용, 임의 문자열 거부)", SoundService.isValidSoundId("") == true and SoundService.isValidSoundId("rbxassetid://12345") == true and SoundService.isValidSoundId("rbxasset://sounds/x.wav") == true and SoundService.isValidSoundId("https://example.com/a.mp3") == false)
check("Config.Effects: RAPID 화면 흔들림 금지 · 활성 상한 · 컷오프 · 대시 잔상", Config.Effects.RapidCameraShake == false and Config.Effects.MaxActiveParts > 0 and Config.Effects.CutoffDistance >= 80 and Config.Effects.DashAfterimageCount >= 1)
check("Config.Animations 기본 전부 빈 문자열 · 기본 Animate 유지", (function()
	for _, key in Config.AnimationKeys do
		if Config.Animations[key] ~= "" then
			return false
		end
	end
	return Config.Animations.UseDefaultAnimate == true
end)())

SoundService.destroy()
SoundService.init()
check("SoundService 초기화 · 호스트 폴더 생성", SoundService.isInitialized() == true and SoundService.getHostFolder() ~= nil)

-- 빈 SoundId → 재생하지 않고 안전하게 건너뜀 (Sound 인스턴스도 만들지 않음)
SoundService.resetStats()
local emptyAllSkipped = true
for _, key in Config.SoundKeys do
	local ok = SoundService.play(key, 10.0)
	if ok ~= false then
		emptyAllSkipped = false
	end
end
local emptyStats = SoundService.getStats()
check("빈 SoundId는 모두 false · skippedEmpty 증가 · Sound 인스턴스 0개", emptyAllSkipped and emptyStats.skippedEmpty == #Config.SoundKeys and emptyStats.played == 0 and SoundService.getPoolSize("Fire_BLASTER") == 0 and #__soundHost:GetChildren() > 0)
check("없는 키 → missingKey · false", SoundService.play("NOPE", 10.0) == false and SoundService.getStats().missingKey == 1)
check("잘못된 키 타입 → false", SoundService.play(123 :: any, 10.0) == false)

-- 임시로 SoundId를 넣으면 그 즉시 동작하는 구조 검증 (테스트 후 빈 값으로 복원)
local originalButtonSoundId = Config.Sounds.ButtonClick.SoundId
Config.Sounds.ButtonClick.SoundId = "rbxassetid://123456"
SoundService.resetStats()
local played1 = SoundService.play("ButtonClick", 10.0)
local firstPoolSize = SoundService.getPoolSize("ButtonClick")
check("ID를 넣으면 즉시 재생 (true · played 1 · 풀 1개)", played1 == true and SoundService.getStats().played == 1 and firstPoolSize == 1)
local poolFolder = SoundService.getHostFolder()
local buttonSound = poolFolder ~= nil and poolFolder:FindFirstChild("PulseSfx_ButtonClick") or nil
check("재생된 Sound: IsPlaying · 볼륨 0.5 · SoundId 일치", buttonSound ~= nil and buttonSound.IsPlaying == true and math.abs(buttonSound.Volume - 0.5) < 1e-6 and buttonSound.SoundId == "rbxassetid://123456")
local played2 = SoundService.play("ButtonClick", 10.01)
check("쿨다운(0.05초) 안 재요청 → 겹침 방지로 건너뜀", played2 == false and SoundService.getStats().skippedCooldown == 1 and SoundService.getStats().played == 1)
buttonSound:Stop()
local played3 = SoundService.play("ButtonClick", 10.2)
check("재생 종료 후에는 같은 인스턴스 재사용 (풀 증가 없음)", played3 == true and SoundService.getPoolSize("ButtonClick") == 1 and SoundService.getStats().played == 2)
local played4 = SoundService.play("ButtonClick", 10.3)
check("재생 중 다시 요청 → 두 번째 인스턴스까지 허용 (풀 2)", played4 == true and SoundService.getPoolSize("ButtonClick") == 2 and SoundService.getStats().played == 3)
local played5 = SoundService.play("ButtonClick", 10.4)
check("풀 가득(2개 재생 중) → 겹침 방지로 건너뜀", played5 == false and SoundService.getStats().skippedPoolFull == 1 and SoundService.getStats().played == 3)
SoundService.setSfxEnabled(false)
buttonSound:Stop()
local playedDisabled = SoundService.play("ButtonClick", 11.0)
check("효과음 끔 → 건너뜀", playedDisabled == false and SoundService.getStats().skippedDisabled == 1)
SoundService.setSfxEnabled(true)
Config.Sounds.ButtonClick.SoundId = originalButtonSoundId

-- 배경음악(Looped)
local originalBgmId = Config.Sounds.LobbyBGM.SoundId
Config.Sounds.LobbyBGM.SoundId = "rbxassetid://999"
SoundService.resetStats()
local music1 = SoundService.playMusic("LobbyBGM", 20.0)
local bgm = poolFolder ~= nil and poolFolder:FindFirstChild("PulseBGM") or nil
check("로비 BGM 재생 · Looped · 볼륨(0.35 × 0.8 = 0.28)", music1 == true and SoundService.getCurrentMusicKey() == "LobbyBGM" and SoundService.isMusicPlaying() == true and bgm ~= nil and bgm.Looped == true and math.abs(bgm.Volume - 0.28) < 1e-6)
local music2 = SoundService.playMusic("LobbyBGM", 20.1)
check("같은 BGM 재요청 → 중복 재생 없음", music2 == true and SoundService.getStats().played == 1)
SoundService.stopMusic()
check("stopMusic → 재생 종료 · 현재 곡 없음", SoundService.isMusicPlaying() == false and SoundService.getCurrentMusicKey() == nil)
SoundService.setMusicEnabled(false)
check("음악 끔 → playMusic 건너뜀", SoundService.playMusic("LobbyBGM", 30.0) == false)
SoundService.setMusicEnabled(true)
Config.Sounds.LobbyBGM.SoundId = originalBgmId
SoundService.stopMusic()

-- AnimationController — 빈 ID 건너뛰기 · pcall 방어 · 착지/점프 상태 콜백
AnimationController.destroy()
AnimationController.resetStats()
local landedCount, jumpedCount, lastLandX = 0, 0, -1
AnimationController.init({
	onLanding = function(position: Vector3?)
		landedCount += 1
		if position ~= nil then
			lastLandX = position.X
		end
	end,
	onJump = function()
		jumpedCount += 1
	end,
})
local skip0 = AnimationController.getStats().skippedEmpty
local playEmptyDash = AnimationController.play("Dash")
local playUnknown = AnimationController.play("NOPE")
local playEmptyKey = AnimationController.play("")
local animStats1 = AnimationController.getStats()
check("빈 애니메이션 ID → 재생 건너뜀(false) · 오류 없음", playEmptyDash == false and playUnknown == false and playEmptyKey == false and animStats1.skippedEmpty == skip0 + 1 and animStats1.loadsAttempted == 0)
check("캐릭터 없이 play → noCharacter · false", AnimationController.play("Land") == false)

local animChar = newFakeInstance("Model")
local animHumanoid = newFakeInstance("Humanoid")
local stateCallback: any = nil
animHumanoid.StateChanged = {
	Connect = function(_self: any, fn: any)
		stateCallback = fn
		return {
			Disconnect = function()
				return
			end,
		}
	end,
}
animHumanoid.Parent = animChar
local animRoot = newFakeInstance("Part")
animRoot.Name = "HumanoidRootPart"
animRoot.Position = Vector3.new(2, 3, 4)
animRoot.Parent = animChar

local animBound = AnimationController.bindCharacter(animChar)
local boundStats = AnimationController.getStats()
check("캐릭터 연결 성공 · StateChanged 연결 · 바인딩 1회", animBound == true and AnimationController.isBound() == true and stateCallback ~= nil and boundStats.bindings == 1)
stateCallback(Enum.HumanoidStateType.Running, Enum.HumanoidStateType.Landed)
stateCallback(Enum.HumanoidStateType.Running, Enum.HumanoidStateType.Jumping)
local afterStates = AnimationController.getStats()
check("착지 상태 → onLanding 콜백(루트 위치 전달) · landings 1", landedCount == 1 and lastLandX == 2 and afterStates.landings == 1)
check("점프 상태 → onJump 콜백 · jumps 1", jumpedCount == 1 and afterStates.jumps == 1)

-- 잘못된/권한 없는 애니메이션 ID는 pcall로 실패를 흡수하고 게임을 멈추지 않음
Config.Animations.Land = "rbxassetid://55555"
local beforeFailStats = AnimationController.getStats()
local badPlay = AnimationController.play("Land")
local afterFailStats = AnimationController.getStats()
check("애니메이션 로드 실패 → pcall로 흡수 · failed 증가 · false", badPlay == false and afterFailStats.failed >= beforeFailStats.failed + 1 and afterFailStats.loadsAttempted == beforeFailStats.loadsAttempted + 1)
Config.Animations.Land = ""
AnimationController.unbindCharacter()
check("연결 해제 → isBound false · 재바인딩 가능", AnimationController.isBound() == false and AnimationController.bindCharacter(nil) == false)
AnimationController.destroy()

-- ════════════════════════════════════════════════════════════════
-- [7] 8명 동시 전투 + 성능 측정
-- ════════════════════════════════════════════════════════════════
print("[7] 8명 동시 전투 + 성능 측정 (틱 처리 시간 · 파트 생성 · 알림)")

CombatService.setSpreadEnabled(false)

local function setupEightPlayerFfa(): { any }
	MatchService.setMode("FFA")
	local fighters: { any } = {}
	local radius = 9
	for index = 1, 8 do
		local angle = (index - 1) * math.pi / 4
		local position = Vector3.new(math.cos(angle) * radius, 3, math.sin(angle) * radius)
		local fighter = makeFighter({ position = position, look = Vector3.new(0, 0, -1) })
		fighters[index] = fighter
	end
	for _, fighter in fighters do
		MatchService.joinLobby(fighter.player)
	end
	tickPastCountdown()
	return fighters
end

local function runFfaCombatRound(fighters: { any }, maxTicks: number, startTime: number): (number, number, number)
	local ticks = 0
	local fireAccepted = 0
	local fireRequests = 0
	local atTime = startTime
	while MatchService.getPhase() == "InProgress" and ticks < maxTicks do
		ticks += 1
		atTime += 0.1
		for _, fighter in fighters do
			EnergyService.update(fighter.player, 0.1, false, nil, atTime)
		end
		for index, fighter in fighters do
			if MatchService.getPhase() ~= "InProgress" then
				break
			end
			if fighter.humanoid.Health > 0 then
				local target: any = nil
				for step = 1, 7 do
					local otherIndex = ((index - 1 + step) % 8) + 1
					local candidate = fighters[otherIndex]
					if candidate ~= nil and candidate.humanoid.Health > 0 then
						target = candidate
						break
					end
				end
				if target ~= nil then
					fireRequests += 1
					local ok = CombatService.requestFire(fighter.player, lookAt(fighter, target), atTime)
					if ok then
						fireAccepted += 1
					end
				end
			end
		end
		MatchService.tick(0.1, atTime)
	end
	return ticks, fireRequests, fireAccepted
end

local fighters8 = setupEightPlayerFfa()
check("8명 FFA Countdown → InProgress", MatchService.getPhase() == Constants.MatchPhase.InProgress and MatchService.getPlayerCount() == 8)
clearLog()
local benchStart = os.clock()
local ticks1, fireReq1, fireAcc1 = runFfaCombatRound(fighters8, 2200, 5000.0)
local elapsed1 = os.clock() - benchStart
local ffaResult = MatchService.getLastResult()
check("8명 전투 정상 종료 (ScoreLimit 또는 TimeUp)", (MatchService.getPhase() == Constants.MatchPhase.Ended or MatchService.getPhase() == Constants.MatchPhase.Result) and ffaResult ~= nil and (ffaResult.reason == "ScoreLimit" or ffaResult.reason == "TimeUp"), MatchService.getPhase() .. "/" .. tostring(ffaResult and ffaResult.reason))
check("8명 전투 결과 존재", ffaResult ~= nil)
if ffaResult == nil then
	resetFixture()
	error("8명 전투가 종료되지 않아 이후 검증을 진행할 수 없습니다")
end
local summary8 = ScoreService.getSummary()
local totalKills, totalDeaths = 0, 0
local negativeFound = false
for userId, stats in summary8 do
	totalKills += stats.kills
	totalDeaths += stats.deaths
end
for _, fighter in fighters8 do
	if fighter.humanoid.Health < 0 or fighter.humanoid.Health > 100 then
		negativeFound = true
	end
	local energy = EnergyService.get(fighter.player)
	if energy == nil or energy.Current < 0 or energy.Current > 100 then
		negativeFound = true
	end
end
check("8명 동시 전투 불변식: 처치 합 = 사망 합 · 체력·에너지 범위 정상", totalKills > 0 and totalKills == totalDeaths and negativeFound == false, tostring(totalKills) .. "/" .. tostring(totalDeaths))
local scoreSum = 0
local maxScore = 0
for _, entry in ffaResult.players do
	scoreSum += entry.score
	if entry.score > maxScore then
		maxScore = entry.score
	end
end
check("8명 점수판: 8명 모두 포함 · 점수 합 = 처치 합 · topScore = 최고 점수", #ffaResult.players == 8 and scoreSum == totalKills and ffaResult.topScore == maxScore)
if ffaResult.reason == "ScoreLimit" then
	local winnerEntry = nil
	for _, entry in ffaResult.players do
		if entry.userId == ffaResult.winnerUserIds[1] then
			winnerEntry = entry
		end
	end
	check("ScoreLimit 종료: 우승자 1명 · 우승자 점수 15", #ffaResult.winnerUserIds == 1 and ffaResult.topScore == Config.Modes.FFA.ScoreLimit and winnerEntry ~= nil and winnerEntry.score == Config.Modes.FFA.ScoreLimit)
else
	check("TimeUp 종료: 최고 점수 우승자 또는 동점 무승부", ffaResult.topScore == maxScore and (ffaResult.draw == true or #ffaResult.winnerUserIds >= 1))
end
local perUserOnce = true
for _, fighter in fighters8 do
	if countRecordedFor(fighter.player.UserId, "ScoreLimit") ~= 1 then
		perUserOnce = false
	end
end
check("8명 모두 전적 정확히 1회씩 기록 (중복 없음)", perUserOnce and #recorded == 8)
print(string.format("    성능(1판): ticks=%d · 발사 요청=%d · 승인=%d · %.2f ms (틱당 %.1f µs) · 상태 알림=%d회", ticks1, fireReq1, fireAcc1, elapsed1 * 1000, (elapsed1 * 1000000) / math.max(1, ticks1), #stateLog))

-- 성능 벤치마크: 여러 판을 반복해 총 3,000틱 이상 처리 시간·인스턴스 생성 수 측정
local benchTicks, benchRounds, benchFires = 0, 0, 0
local benchClockStart = os.clock()
local instanceBeforeBench = __instanceNewCount
local atBase = 20000.0
while benchTicks < 3000 and benchRounds < 200 do
	benchRounds += 1
	local benchFighters = setupEightPlayerFfa()
	local roundTicks, roundReq, roundAcc = runFfaCombatRound(benchFighters, 2200, atBase)
	benchTicks += roundTicks
	benchFires += roundAcc
	atBase += 10000.0
	-- 정리: 종료된 판을 결과 화면으로 넘기고 참가자 전원 로비 복귀 → Idle
	MatchService.tick(0.01, atBase)
	for _, fighter in benchFighters do
		MatchService.requestReturnToLobby(fighter.player)
	end
	MatchService.tick(0.01, atBase)
	for _, fighter in benchFighters do
		cleanFighterState(fighter)
		removeFromWorld(fighter)
	end
end
local benchElapsed = os.clock() - benchClockStart
local instancesCreatedInBench = __instanceNewCount - instanceBeforeBench
print(string.format(
	"    성능(벤치): %d판 · %d틱 · 발사 승인 %d · %.1f ms (틱당 %.1f µs) · 서버 Part/인스턴스 생성 %d개 · 상태 알림 %d회",
	benchRounds,
	benchTicks,
	benchFires,
	benchElapsed * 1000,
	(benchElapsed * 1000000) / math.max(1, benchTicks),
	instancesCreatedInBench,
	#stateLog
))
check("성능: 3,000틱 이상 처리 · 틱당 평균 500µs 이하", benchTicks >= 3000 and (benchElapsed * 1000000) / math.max(1, benchTicks) <= 500, (benchElapsed * 1000000) / math.max(1, benchTicks))
check("성능: 서버 전투 틱에서 인스턴스(파트) 생성 0개", instancesCreatedInBench == 0, instancesCreatedInBench)
resetFixture()

-- ════════════════════════════════════════════════════════════════
-- [8] 매치 종료와 공격 요청 동시 발생 · 동시 처치
-- ════════════════════════════════════════════════════════════════
print("[8] 매치 종료와 공격 요청 동시 발생 (종료 후 즉시 차단 · 동시 처치 원자성)")

MatchService.setMode("FFA")
local g1 = makeFighter({ position = Vector3.new(-8, 3, 0), look = Vector3.new(1, 0, 0) })
local g2 = makeFighter({ position = Vector3.new(8, 3, 0), look = Vector3.new(-1, 0, 0) })
MatchService.joinLobby(g1.player)
MatchService.joinLobby(g2.player)
tickPastCountdown()
ActionService.setParticipantChecker(function(player: any): boolean
	return MatchService.getPhase() == Constants.MatchPhase.InProgress and MatchService.isParticipant(player)
end)
local at = 6000.0
for index = 1, 14 do
	g2.humanoid.Health = 100
	ScoreService.resetForRespawn(g2.player)
	ScoreService.recordKill(g1.player, g2.player, "BLASTER", at)
	MatchService.tick(3.1, at)
	at += 4.0
end
check("14처치 후에도 경기 진행 (점수 14)", MatchService.getPhase() == Constants.MatchPhase.InProgress and MatchService.getMatchScore(g1.player) == 14, MatchService.getPhase() .. "/" .. tostring(MatchService.getMatchScore(g1.player)) .. "/" .. tostring(MatchService.getLastResult() and MatchService.getLastResult().reason))
g2.humanoid.Health = 20 -- 25 피해면 사망
local finalFireOk, finalFireCode, finalInfo = CombatService.requestFire(g1.player, lookAt(g1, g2), at)
check("15번째 처치 발사 승인 · killed · 명중", finalFireOk == true and finalInfo ~= nil and finalInfo.hit == true and finalInfo.killed == true, tostring(finalFireCode))
check("목표 점수 도달 → 같은 호출 안에서 즉시 Ended · ScoreLimit", MatchService.getPhase() == Constants.MatchPhase.Ended and MatchService.getLastResult() ~= nil and MatchService.getLastResult().reason == "ScoreLimit")
local afterEndFireOk, afterEndFireCode = CombatService.requestFire(g1.player, lookAt(g1, g2), at)
check("종료 직후 같은 시각 공격 요청 → NOT_IN_MATCH (상태 충돌 없음)", afterEndFireOk == false and afterEndFireCode == Constants.Errors.NotInMatch)
local afterEndAction = ActionService.handle(g1.player, { action = "Fire", payload = { direction = { X = 1, Y = 0, Z = 0 } } }, at)
check("종료 직후 ActionService 공격 요청도 NOT_IN_MATCH", afterEndAction.ok == false and afterEndAction.code == Constants.Errors.NotInMatch)
check("종료 결과: g1 우승 · 전적 2명 1회씩", MatchService.getLastResult().winnerUserIds[1] == g1.player.UserId and countRecordedFor(g1.player.UserId) == 1 and countRecordedFor(g2.player.UserId) == 1 and #recorded == 2)
resetFixture()

-- 동시 처치(같은 시각 서로 발사): 서버가 순차 원자적으로 처리 → 첫 요청만 처치 기록, 죽은 쪽 요청은 DEAD
MatchService.setMode("FFA")
local s1 = makeFighter({ position = Vector3.new(-5, 3, 0), look = Vector3.new(1, 0, 0) })
local s2 = makeFighter({ position = Vector3.new(5, 3, 0), look = Vector3.new(-1, 0, 0) })
local s3 = makeFighter({ position = Vector3.new(0, 3, 30) })
MatchService.joinLobby(s1.player)
MatchService.joinLobby(s2.player)
MatchService.joinLobby(s3.player)
tickPastCountdown()
s1.humanoid.Health = 20
s2.humanoid.Health = 20
local sameTime = 7000.0
local firstOk, firstCode, firstInfo = CombatService.requestFire(s1.player, lookAt(s1, s2), sameTime)
local secondOk, secondCode = CombatService.requestFire(s2.player, lookAt(s2, s1), sameTime)
check("동시 처치: 첫 번째 요청만 성공(처치)", firstOk == true and firstInfo ~= nil and firstInfo.killed == true, tostring(firstCode))
check("동시 처치: 이미 사망한 s2의 요청은 DEAD로 거부", secondOk == false and secondCode == Constants.Errors.Dead, tostring(secondCode))
local st1 = ScoreService.getStats(s1.player)
local st2 = ScoreService.getStats(s2.player)
check("동시 처치: s1 처치 1·사망 0 · s2 처치 0·사망 1 (중복 처치 없음)", st1.kills == 1 and st1.deaths == 0 and st2.kills == 0 and st2.deaths == 1)
check("동시 처치: s1 생존(체력 20) · s2 사망 · 매치 점수 s1 1점", s1.humanoid.Health == 20 and s2.humanoid.Health == 0 and MatchService.getMatchScore(s1.player) == 1 and MatchService.getMatchScore(s2.player) == 0)
check("동시 처치: s2 리스폰 예약 1개(3초) · s1 예약 없음", MatchService.getRespawnRemaining(s2.player) == 3 and MatchService.getRespawnRemaining(s1.player) == nil)
resetFixture()

-- ════════════════════════════════════════════════════════════════
-- [9] 오류·안정성 점검 + 퇴장 정리
-- ════════════════════════════════════════════════════════════════
print("[9] 오류·안정성 (무기 교체 · 실드 종료 · 충전 구역 이탈 · 로비 복귀 차단 · 퇴장 정리)")

MatchService.setMode("FFA")
local w1 = makeFighter({ position = Vector3.new(-6, 3, 0), look = Vector3.new(1, 0, 0) })
local w2 = makeFighter({ position = Vector3.new(6, 3, 0), look = Vector3.new(-1, 0, 0) })
MatchService.joinLobby(w1.player)
MatchService.joinLobby(w2.player)
tickPastCountdown()

-- 9-1: 무기 교체 후 충전·발사 정상 / 교체 시 충전 취소
local t = 8000.0
local sw1, sw1Code = CombatService.requestSwitchWeapon(w1.player, "CHARGER", t)
check("무기 교체 → CHARGER 승인", sw1 == true and CombatService.getWeaponId(w1.player) == "CHARGER", tostring(sw1Code))
local cs1, cs1Code = CombatService.requestChargeStart(w1.player, t + 0.3)
check("교체 후 ChargeStart 승인 · 충전 중", cs1 == true and CombatService.isCharging(w1.player) == true, tostring(cs1Code))
local midSwitchOk = CombatService.requestSwitchWeapon(w1.player, "BLASTER", t + 0.5)
check("충전 중 무기 교체 → 충전 취소 · BLASTER로 교체", midSwitchOk == true and CombatService.isCharging(w1.player) == false and CombatService.getWeaponId(w1.player) == "BLASTER")
local blasterOk, blasterCode, blasterInfo = CombatService.requestFire(w1.player, lookAt(w1, w2), t + 0.8)
check("무기 교체 후 BLASTER 발사 정상 (명중 25)", blasterOk == true and blasterInfo ~= nil and blasterInfo.hit == true and blasterInfo.damage == 25, tostring(blasterCode))
local sw2 = CombatService.requestSwitchWeapon(w1.player, "CHARGER", t + 1.3)
local cs2 = CombatService.requestChargeStart(w1.player, t + 1.6)
local fireChargerOk, fireChargerCode, chargerInfo = CombatService.requestFire(w1.player, lookAt(w1, w2), t + 2.2)
check("CHARGER로 다시 교체 → 0.6초 충전 발사 (충전 비율 약 0.5 · 피해 30)", sw2 == true and cs2 == true and fireChargerOk == true and chargerInfo ~= nil and chargerInfo.hit == true and math.abs(chargerInfo.chargeRatio - 0.5) < 0.01 and chargerInfo.damage == 30, tostring(fireChargerCode))

-- 9-2: 실드 종료 후 상태 잔류 없음 + 3D 구체·링 부착/제거
EnergyService.setCurrent(w1.player, 100)
local shOk, shCode = EnergyService.requestShield(w1.player, t + 3.0)
local w1Char = w1.character
local sphere = w1Char:FindFirstChild("PulseShieldSphere")
local ring = w1Char:FindFirstChild("PulseShieldRing")
check("실드 발동 → 3D 구체 + 테두리 링 부착", shOk == true and sphere ~= nil and ring ~= nil and ShieldVisualService.isAttached(w1.player) == true, tostring(shCode))
local shieldDuration = Config.Energy.ShieldDurationSeconds
local shieldCooldown = Config.Energy.ShieldCooldownSeconds
EnergyService.update(w1.player, 0.1, false, nil, t + 3.0 + shieldDuration + 0.05)
check("실드 만료 → 활성 해제 · 구체·링 제거 · 차단 판정 false", EnergyService.isShieldActive(w1.player, t + 3.0 + shieldDuration + 0.05) == false and ShieldVisualService.isAttached(w1.player) == false and w1Char:FindFirstChild("PulseShieldSphere") == nil and w1Char:FindFirstChild("PulseShieldRing") == nil and EnergyService.tryBlockHit(w1.player, t + 3.0 + shieldDuration + 0.05) == false)
check("실드 만료 후 남은 시간 0 · 재사용 대기 중", EnergyService.getShieldRemaining(w1.player, t + 3.0 + shieldDuration + 0.05) == 0 and EnergyService.getShieldCooldownRemaining(w1.player, t + 3.0 + shieldDuration + 0.05) > 0)
local afterCooldownTime = t + 3.0 + shieldDuration + shieldCooldown + 0.1
EnergyService.setCurrent(w1.player, 100)
check("재사용 대기 경과 후 다시 실드 가능 (상태 잔류 없음)", EnergyService.canActivateShield(w1.player, afterCooldownTime) == true and EnergyService.isShieldActive(w1.player, afterCooldownTime) == false)

-- 9-3: 충전 구역 이탈 시 추가 회복 중단
EnergyService.setCurrent(w1.player, 20)
local zoneStart = 9000.0
EnergyService.setChargingZone(w1.player, MapService.getEnergyZoneByLabel("A"))
EnergyService.update(w1.player, 0.5, true, 30, zoneStart)
checkApprox("충전 구역 A 안 0.5초: 20 → 40 (+20 · 40/s)", EnergyService.getCurrent(w1.player), 40, 1e-4)
EnergyService.setChargingZone(w1.player, nil)
EnergyService.update(w1.player, 0.5, false, nil, zoneStart + 0.5)
checkApprox("충전 구역 이탈 후 0.5초: 40 → 45 (+5만 · 10/s)", EnergyService.getCurrent(w1.player), 45, 1e-4)

-- 9-4: 로비 복귀 후 전투 입력 차단
ActionService.setParticipantChecker(function(player: any): boolean
	return MatchService.getPhase() == Constants.MatchPhase.InProgress and MatchService.isParticipant(player)
end)
-- 6.3: init.server와 같은 로비 달리기 허용 검사기 — 로비(Idle/Waiting/Returning)에서는 Sprint만 허용합니다.
ActionService.setLobbySprintChecker(function(_player: any): boolean
	local phaseNow = MatchService.getPhase()
	return phaseNow == Constants.MatchPhase.Idle or phaseNow == Constants.MatchPhase.Waiting or phaseNow == Constants.MatchPhase.Returning
end)
local inMatchFire = ActionService.handle(w1.player, { action = "SwitchWeapon", payload = { weaponId = "BLASTER" } }, t + 10.0)
check("경기 중 참가자 요청 허용 (SwitchWeapon 승인)", inMatchFire.ok == true, tostring(inMatchFire.code))
MatchService.endMatch("Manual")
MatchService.tick(0.01)
check("경기 종료 → Result", MatchService.getPhase() == Constants.MatchPhase.Result)
check("결과 화면에서 로비 복귀 (w1)", MatchService.requestReturnToLobby(w1.player) == true)
check("마지막 참가자 로비 복귀 (w2) → Idle", MatchService.requestReturnToLobby(w2.player) == true and MatchService.getPhase() == Constants.MatchPhase.Idle)
local lobbyFire = ActionService.handle(w1.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 } } }, t + 11.0)
local lobbyDash = ActionService.handle(w1.player, { action = "Dash", payload = { direction = { X = 1, Y = 0, Z = 0 } } }, t + 11.1)
local lobbyShield = ActionService.handle(w1.player, { action = "Shield", payload = nil }, t + 11.2)
local lobbySprint = ActionService.handle(w1.player, { action = "Sprint", payload = { sprinting = true } }, t + 11.3)
local lobbySwitch = ActionService.handle(w1.player, { action = "SwitchWeapon", payload = { weaponId = "RAPID" } }, t + 11.4)
check("로비 복귀 후 공격 차단 (NOT_IN_MATCH)", lobbyFire.ok == false and lobbyFire.code == Constants.Errors.NotInMatch)
check("로비 복귀 후 대시·실드·무기 교체 차단 (NOT_IN_MATCH)", lobbyDash.code == Constants.Errors.NotInMatch and lobbyShield.code == Constants.Errors.NotInMatch and lobbySwitch.code == Constants.Errors.NotInMatch)
-- 6.3: 로비 자유 이동에서는 달리기(Sprint)만 허용합니다(걷기 16 ↔ 달리기 22). 전투 액션은 계속 차단.
check("로비 복귀 후 달리기(Sprint)는 허용 — 로비 자유 이동", lobbySprint.ok == true and lobbySprint.code == Constants.Errors.Ok and MovementService.isSprinting(w1.player) == true, tostring(lobbySprint.code))
local lobbySprintOff = ActionService.handle(w1.player, { action = "Sprint", payload = { sprinting = false } }, t + 11.35)
check("로비 달리기 해제(Sprint false)도 허용 · 걷기 상태 복귀", lobbySprintOff.ok == true and MovementService.isSprinting(w1.player) == false)
local lobbyDashWhileSprint = ActionService.handle(w1.player, { action = "Dash", payload = { direction = { X = 1, Y = 0, Z = 0 } } }, t + 11.4)
check("로비에서 달리기 뒤에도 대시는 계속 차단 (NOT_IN_MATCH)", lobbyDashWhileSprint.ok == false and lobbyDashWhileSprint.code == Constants.Errors.NotInMatch)
local lobbyState = ActionService.handle(w1.player, { action = "RequestState" }, t + 11.5)
check("로비에서도 RequestState 핸드셰이크는 정상 응답", lobbyState.ok == true and lobbyState.code == Constants.Errors.Ok)

-- 9-5: 퇴장 후 상태 정리 (에너지·전투·이동·점수·매치·실드 시각)
EnergyService.ensure(w1.player)
MovementService.ensure(w1.player)
CombatService.ensure(w1.player)
ScoreService.ensure(w1.player)
EnergyService.setCurrent(w1.player, 100)
EnergyService.requestShield(w1.player, 12000.0)
local w1EnergyBefore = EnergyService.get(w1.player) ~= nil
local w1CombatBefore = CombatService.get(w1.player) ~= nil
local w1ScoreBefore = ScoreService.get(w1.player) ~= nil
check("퇴장 전 상태 존재 (에너지·전투·점수 · 실드 구체 부착)", w1EnergyBefore and w1CombatBefore and w1ScoreBefore and ShieldVisualService.isAttached(w1.player) == true)
-- init.server onPlayerRemoving과 같은 순서로 정리
local leavingScoreStats = ScoreService.remove(w1.player)
ShieldVisualService.detach(w1.player)
CombatService.remove(w1.player)
MovementService.remove(w1.player)
EnergyService.remove(w1.player)
check("퇴장 정리 후 에너지·전투·점수 항목 제거 · 최종 기록 반환", EnergyService.get(w1.player) == nil and CombatService.get(w1.player) == nil and ScoreService.get(w1.player) == nil and leavingScoreStats ~= nil and ShieldVisualService.isAttached(w1.player) == false)
check("퇴장 정리 후 이동 스냅샷 기본값 · 대시/달리기 false", MovementService.getSnapshot(w1.player).Dashing == false and MovementService.getSnapshot(w1.player).Sprinting == false and MovementService.isDashing(w1.player) == false)
local updateAfterRemove = EnergyService.update(w1.player, 0.1, false, nil, 12001.0)
check("퇴장 뒤 update 호출해도 오류 없음 (nil 반환)", updateAfterRemove == nil and CombatService.isCharging(w1.player) == false and CombatService.getWeaponId(w1.player) == Config.DefaultWeapon)
resetFixture()

-- ────────────────────────────── 결과 ──────────────────────────────
print("────────────────────────────────────────")
print(string.format("결과: %d 통과 / %d 실패 (총 %d)", passed, failed, passed + failed))
if failed > 0 then
	for _, name in failures do
		print("  실패: " .. name)
	end
	error("6단계 완성도·안정성 테스트 실패: " .. tostring(failed) .. "건")
end
print("ALL PASS")
