--!strict
--[[
	PULSE · MatchService (Server / ServerScriptService.PulseServer.MatchService)
	────────────────────────────────────────────────────────────────────────
	5단계: 게임 모드 4종(개인전 FFA · 1대1 Duel · 2대2 Duo · 연습장 Practice)과
	매치 상태 8단계를 서버에서 관리하는 모듈입니다. 클라이언트는 로비 요청(LobbyService)으로만
	참여/모드 선택을 할 수 있고, 매치 상태는 서버만 바꿉니다.

	상태 흐름 (8단계)
	    Idle ──참가──▶ Waiting ──인원 충족──▶ Starting(경기 준비: 팀 배정·스폰·초기화)
	      ▲              │                        │
	      │              │                        ▼
	      │              │                   Countdown(3초 · 이동 고정)
	      │              │                        │
	      │              │                        ▼
	      │              │                   InProgress(경기 진행 · 리스폰 · 점수)
	      │              │                        │ 시간 종료 / 목표 점수 / 인원 부족
	      │              │                        ▼
	      │              │                     Ended(경기 종료: 최종 점수·승패 결정)
	      │              │                        │ tick 1회
	      │              │                        ▼
	      │              │                     Result(결과 표시) ──자동 타이머/전원 선택──▶ Returning(로비 복귀)
	      │              └────────────────────────────────────────────────────────────┘
	      └──────────────────────── 참가자 없음 ────────────────────────────────────────┘

	승리 조건
	  · 경기 시간 3분(Config.Modes[id].TimeLimitSeconds = 180) 안에 목표 점수 15점(ScoreLimit)에
	    먼저 도달하면 즉시 승리(ScoreLimit). 시간 종료 시 점수 높은 쪽 승리(TimeUp), 동점이면 무승부.
	  · 매치 점수 = 처치 × 모드 KillPoints(1점). 팀전은 같은 팀 점수를 합산합니다.
	  · 연습장은 점수·시간 제한 없음(판정 없음 · 전적에 기록하지 않음 · 리스폰 Config 1초).

	팀 배정 · 팀킬 방지
	  · 2대2: 정확히 4명이 모이면 참가 순서대로 TeamA/TeamB 번갈아 자동 2:2 배정(1대1은 A/B).
	  · 같은 팀 여부는 areTeammates(playerA, playerB)로 판정 — CombatService가 대상 탐색 · validateHit ·
	    requestFire에서 아군 피해를 막습니다(팀전에서만 적용, 개인전·연습장은 팀 없음).
	  · 리스폰해도 팀 유지. 진행 중 끊겼다가 같은 UserId로 돌아오면 팀·점수·스폰을 복구합니다.

	리스폰
	  · 처치되면 onPlayerDied → 모드 RespawnSeconds(기본 3초 · 연습장 1초) 뒤 자동 리스폰.
	  · 리스폰 위치는 chooseRespawnSpawn — 적(상대 팀·개인전 전원)과 가장 먼 스폰 선택
	    (Config.Match.RespawnMinEnemyDistance 목표). 위치는 positionProvider 훅으로 받습니다.
	  · 경기 종료 시 respawnRemaining을 비워 리스폰을 중단합니다.

	원칙
	  · 이 모듈은 Roblox 인스턴스 이동/체력/에너지 초기화를 직접 하지 않고 훅(setPrepareHook 등)으로
	    init.server에 맡깁니다. 덕분에 Roblox 없이 단위 테스트(tests/match_grid_test.luau)가 가능합니다.
	  · 모든 함수는 플레이어(UserId)별로 상태를 분리하며, 새 경기 시작 시 이전 점수·팀·리스폰을
	    모두 비워 연속 매치가 서로 영향을 주지 않습니다.
]]--

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Types = require(ReplicatedStorage.PulseShared.Types)

local MapService = require(script.Parent.MapService)

local MatchService = {}

export type Listener = (state: Types.MatchState) -> ()
export type ResultListener = (result: Types.MatchResult) -> ()
export type PrepareHook = (player: Player, spawn: Types.SpawnPointSpec) -> ()
export type RespawnHook = (player: Player, spawn: Types.SpawnPointSpec) -> ()
export type MatchStartHook = () -> ()
export type MatchEndedHook = (reason: string) -> ()
export type LobbyHook = () -> ()
export type PositionProvider = (player: Player) -> Vector3?
export type ResultRecorder = (player: Player, result: Types.MatchResult, entry: Types.ScoreboardEntry, won: boolean) -> ()
export type SummaryProvider = () -> { [number]: any }
-- 6단계 수정(v0.6.2): 서버 세션 누적 기록(DataService 메모리 프로필) 공급자 · 없으면 빈 표
export type SessionRecordsProvider = () -> { Types.SessionRecord }

type DisconnectedInfo = {
	TeamId: Types.TeamId,
	SpawnIndex: number?,
	Score: number,
	Kills: number,
	Deaths: number,
}

-- ────────────────────────────────────────────────────────────────
-- 모듈 상태 (플레이어별로 분리)
-- ────────────────────────────────────────────────────────────────

local phase: Types.MatchPhase = "Idle"
local modeId: string = Config.DefaultMode
local mapId: string = Config.DefaultMap

local remainingSeconds: number = 0
local timeLimitSeconds: number = 0
local scoreLimit: number = 0
local countdownRemaining: number = 0
local resultRemaining: number = 0
local matchElapsed: number = 0
local startedAt: number? = nil
local lastSecondMark: number = -1

local participants: { [number]: Player } = {}
local participantOrder: { number } = {}
local teams: { [number]: Types.TeamId } = {}
local matchScore: { [number]: number } = {}
local matchKills: { [number]: number } = {}
local matchDeaths: { [number]: number } = {}
local assignedSpawns: { [number]: number } = {}
local respawnRemaining: { [number]: number } = {}
-- 6단계: 리스폰 토큰 — 예전 예약이 늦게 끝나 중복 리스폰되는 것을 막습니다(예약할 때마다 새 토큰).
local respawnTokens: { [number]: number } = {}
local nextRespawnToken: number = 0
-- 6단계: 한 경기에 결과(전적)를 정확히 한 번만 기록하기 위한 가드
local resultRecordedForMatch: boolean = false
local disconnected: { [number]: DisconnectedInfo } = {}
local decided: { [number]: boolean } = {}
local nextMatch: { [number]: boolean } = {}
local currentResult: Types.MatchResult? = nil

local listeners: { Listener } = {}
local resultListeners: { ResultListener } = {}
local summaryProvider: SummaryProvider? = nil
local sessionRecordsProvider: SessionRecordsProvider? = nil

-- init.server가 연결하는 Roblox 동작 훅 (테스트에서는 비어 있어도 동작)
local prepareHook: PrepareHook? = nil
local respawnHook: RespawnHook? = nil
local matchStartHook: MatchStartHook? = nil
local matchEndedHook: MatchEndedHook? = nil
local lobbyHook: LobbyHook? = nil
local positionProvider: PositionProvider? = nil
local resultRecorder: ResultRecorder? = nil

-- ────────────────────────────────────────────────────────────────
-- 내부 도우미
-- ────────────────────────────────────────────────────────────────

local function displayNameOf(player: Player): string
	local name = (player :: any).DisplayName
	if type(name) == "string" and #name > 0 then
		return name
	end
	if type(player.Name) == "string" and #player.Name > 0 then
		return player.Name
	end
	return "플레이어" .. tostring(player.UserId)
end

local function getModeSpec(): Types.ModeSpec?
	return Config.getMode(modeId)
end

local function participantCount(): number
	return #participantOrder
end

local function isParticipantId(userId: number): boolean
	return participants[userId] ~= nil
end

local function addParticipant(player: Player): ()
	local userId = player.UserId
	if participants[userId] ~= nil then
		participants[userId] = player
		return
	end
	participants[userId] = player
	table.insert(participantOrder, userId)
end

local function removeParticipant(userId: number): ()
	if participants[userId] == nil then
		return
	end
	participants[userId] = nil
	local index = table.find(participantOrder, userId)
	if index ~= nil then
		table.remove(participantOrder, index)
	end
end

local function clearPlayerMatchData(userId: number): ()
	teams[userId] = nil
	matchScore[userId] = nil
	matchKills[userId] = nil
	matchDeaths[userId] = nil
	assignedSpawns[userId] = nil
	respawnRemaining[userId] = nil
	respawnTokens[userId] = nil
	disconnected[userId] = nil
	decided[userId] = nil
	nextMatch[userId] = nil
end

local function getSummaryTable(): { [number]: any }?
	local provider = summaryProvider
	if provider == nil then
		return nil
	end
	local ok, result = pcall(provider)
	if not ok or type(result) ~= "table" then
		return nil
	end
	return result :: { [number]: any }
end

-- 참가자별 점수판 (점수 내림차순 · 처치 내림차순 · UserId 오름차순으로 결정적 정렬)
local function buildScoreboard(): { Types.ScoreboardEntry }
	local summary = getSummaryTable()
	local list: { Types.ScoreboardEntry } = {}
	for _, userId in participantOrder do
		local player = participants[userId]
		if player ~= nil then
			local stats: any = if summary ~= nil then summary[userId] else nil
			local kills = matchKills[userId] or 0
			local deaths = matchDeaths[userId] or 0
			local streak = 0
			local maxStreak = 0
			if stats ~= nil then
				if type(stats.kills) == "number" then
					kills = stats.kills
				end
				if type(stats.deaths) == "number" then
					deaths = stats.deaths
				end
				if type(stats.streak) == "number" then
					streak = stats.streak
				end
				if type(stats.maxStreak) == "number" then
					maxStreak = stats.maxStreak
				end
			end
			local teamId: Types.TeamId = teams[userId] or "Free"
			table.insert(list, {
				userId = userId,
				displayName = displayNameOf(player),
				teamId = teamId,
				kills = kills,
				deaths = deaths,
				score = matchScore[userId] or 0,
				streak = streak,
				maxStreak = maxStreak,
			})
		end
	end
	table.sort(list, function(a: Types.ScoreboardEntry, b: Types.ScoreboardEntry): boolean
		if a.score ~= b.score then
			return a.score > b.score
		end
		if a.kills ~= b.kills then
			return a.kills > b.kills
		end
		return a.userId < b.userId
	end)
	return list
end

local function computeTeamScores(): { [string]: number }
	local spec = getModeSpec()
	local result: { [string]: number } = {}
	if spec == nil or spec.TeamCount <= 0 or spec.IsPractice then
		return result
	end
	result["TeamA"] = 0
	result["TeamB"] = 0
	for _, userId in participantOrder do
		local teamId = teams[userId]
		if teamId == "TeamA" or teamId == "TeamB" then
			result[teamId] = (result[teamId] or 0) + (matchScore[userId] or 0)
		end
	end
	return result
end

local function snapshot(): Types.MatchState
	local spec = getModeSpec()
	local participantIds: { number } = {}
	for _, userId in participantOrder do
		table.insert(participantIds, userId)
	end
	local includeResult = phase == "Ended" or phase == "Result"
	-- 6단계 수정(v0.6.2): 현황판·전적 팝업용 서버 세션 기록(실제 메모리 프로필만 · 없으면 빈 표)
	local sessionRecords: { Types.SessionRecord } = {}
	local recordsProvider = sessionRecordsProvider
	if recordsProvider ~= nil then
		local ok, result = pcall(recordsProvider)
		if ok and type(result) == "table" then
			sessionRecords = result :: { Types.SessionRecord }
		end
	end
	return {
		Phase = phase,
		ModeId = modeId :: Types.GameModeId,
		MapId = mapId :: Types.MapId,
		RemainingSeconds = remainingSeconds,
		TimeLimitSeconds = timeLimitSeconds,
		ScoreLimit = scoreLimit,
		PlayerCount = participantCount(),
		StartedAt = startedAt,
		MinPlayers = if spec ~= nil then spec.MinPlayers else 0,
		MaxPlayers = if spec ~= nil then spec.MaxPlayers else 0,
		IsPractice = spec ~= nil and spec.IsPractice,
		CountdownRemaining = countdownRemaining,
		TeamScores = computeTeamScores(),
		Scoreboard = buildScoreboard(),
		Participants = participantIds,
		Result = if includeResult then currentResult else nil,
		SessionRecords = sessionRecords,
	}
end

local function notify(): ()
	local currentState = snapshot()
	for _, listener in listeners do
		local ok, err = pcall(listener, currentState)
		if not ok then
			warn("[PulseServer] MatchService 알림 오류: " .. tostring(err))
		end
	end
end

local function fireResultListeners(): ()
	local result = currentResult
	if result == nil then
		return
	end
	for _, listener in resultListeners do
		local ok, err = pcall(listener, result)
		if not ok then
			warn("[PulseServer] MatchService 결과 알림 오류: " .. tostring(err))
		end
	end
end

local function callLobbyHook(): ()
	local hook = lobbyHook
	if hook == nil then
		return
	end
	local ok, err = pcall(hook)
	if not ok then
		warn("[PulseServer] MatchService 로비 훅 오류: " .. tostring(err))
	end
end

-- 팀 자동 배정: 팀전은 참가 순서대로 TeamA/TeamB 번갈아 배정(2대2 → 정확히 2:2, 1대1 → A/B)
local function assignTeams(): ()
	teams = {}
	local spec = getModeSpec()
	if spec == nil or spec.TeamCount <= 0 or spec.IsPractice then
		for _, userId in participantOrder do
			teams[userId] = "Free"
		end
		return
	end
	local index = 0
	for _, userId in participantOrder do
		teams[userId] = if index % 2 == 0 then "TeamA" else "TeamB"
		index += 1
	end
end

-- 스폰 배정: 참가 순서대로 Config 스폰 목록(서로 먼 순서) 1번부터 배정
local function assignSpawns(): ()
	assignedSpawns = {}
	local spawns = MapService.getSpawnPoints()
	local spawnCount = #spawns
	if spawnCount <= 0 then
		return
	end
	for index, userId in participantOrder do
		assignedSpawns[userId] = ((index - 1) % spawnCount) + 1
	end
end

local function allDecided(): boolean
	if participantCount() == 0 then
		return true
	end
	for _, userId in participantOrder do
		if decided[userId] ~= true then
			return false
		end
	end
	return true
end

-- 결과 계산 (승리/패배/무승부 · 점수표)
-- forcedWinnerTeam을 주면(6단계: 1대1·2대2 이탈 승리) 점수와 무관하게 그 팀을 승자로 둡니다.
local function finalizeResult(reason: string, forcedWinnerTeam: Types.TeamId?): Types.MatchResult
	local spec = getModeSpec()
	local result: Types.MatchResult = {
		modeId = modeId,
		modeName = if spec ~= nil then spec.DisplayName else modeId,
		ranked = false,
		cancelled = false,
		draw = false,
		winnerTeam = nil,
		winnerUserIds = {},
		topScore = 0,
		teamScores = {},
		players = {},
		reason = reason,
		durationSeconds = math.floor(matchElapsed * 10 + 0.5) / 10,
	}
	if spec == nil then
		return result
	end
	local players = buildScoreboard()
	result.players = players

	-- 연습장: 승패·점수 판정 없음 (전적 기록 대상 아님)
	if spec.IsPractice then
		result.ranked = false
		result.draw = false
		result.reason = "Practice"
		return result
	end
	-- 인원 부족 등으로 중단된 경기: 승패 없음 (전적 기록 제외)
	if reason == "NotEnoughPlayers" then
		result.ranked = false
		result.cancelled = true
		return result
	end

	result.ranked = true
	local teamScores = computeTeamScores()
	result.teamScores = teamScores
	if spec.TeamCount > 0 then
		local scoreA = teamScores["TeamA"] or 0
		local scoreB = teamScores["TeamB"] or 0
		result.topScore = math.max(scoreA, scoreB)
		if forcedWinnerTeam ~= nil and (forcedWinnerTeam == "TeamA" or forcedWinnerTeam == "TeamB") then
			-- 6단계: 이탈로 인한 승리 — 남은 팀이 1명이어도 그 팀 승리
			result.draw = false
			result.winnerTeam = forcedWinnerTeam
			local winners: { number } = {}
			for _, entry in players do
				if entry.teamId == forcedWinnerTeam then
					table.insert(winners, entry.userId)
				end
			end
			result.winnerUserIds = winners
		elseif scoreA == scoreB then
			result.draw = true
			result.winnerTeam = nil
			result.winnerUserIds = {}
		else
			local winner: Types.TeamId = if scoreA > scoreB then "TeamA" else "TeamB"
			result.winnerTeam = winner
			local winners: { number } = {}
			for _, entry in players do
				if entry.teamId == winner then
					table.insert(winners, entry.userId)
				end
			end
			result.winnerUserIds = winners
		end
	else
		-- 개인전: 최고 점수. 동점(0-0 포함)이면 무승부
		local top = 0
		for _, entry in players do
			if entry.score > top then
				top = entry.score
			end
		end
		result.topScore = top
		local topIds: { number } = {}
		for _, entry in players do
			if entry.score == top then
				table.insert(topIds, entry.userId)
			end
		end
		if #topIds == 1 then
			result.winnerUserIds = topIds
			result.draw = false
		else
			result.winnerUserIds = {}
			result.draw = true
		end
	end
	return result
end

-- 유효한 경기(연습장·중단 제외)만 전적 기록 훅을 부릅니다. 연습장은 훅 자체를 부르지 않습니다.
-- 6단계: 한 경기에 결과·전적 기록은 정확히 1회만 실행합니다(멱등 가드).
local function recordResultProfiles(result: Types.MatchResult): ()
	if resultRecordedForMatch then
		return
	end
	resultRecordedForMatch = true
	local recorder = resultRecorder
	if recorder == nil or not result.ranked then
		return
	end
	local winnerTeam = result.winnerTeam
	local winnerIds = result.winnerUserIds
	for _, entry in result.players do
		local player = participants[entry.userId]
		if player ~= nil then
			local won = false
			if winnerTeam ~= nil then
				won = entry.teamId == winnerTeam
			else
				won = table.find(winnerIds, entry.userId) ~= nil
			end
			local ok, err = pcall(recorder, player, result, entry, won)
			if not ok then
				warn("[PulseServer] MatchService 전적 기록 오류: " .. tostring(err))
			end
		end
	end
end

-- 로비 대기/유휴로 되돌리는 공통 정리 (참가자 목록은 호출부가 결정)
local function resetMatchState(): ()
	countdownRemaining = 0
	resultRemaining = 0
	respawnRemaining = {}
	respawnTokens = {}
	disconnected = {}
	decided = {}
	nextMatch = {}
	currentResult = nil
	startedAt = nil
	matchScore = {}
	matchKills = {}
	matchDeaths = {}
	assignedSpawns = {}
	teams = {}
	for _, userId in participantOrder do
		teams[userId] = "Free"
	end
	local spec = getModeSpec()
	remainingSeconds = if spec ~= nil then spec.TimeLimitSeconds else 0
	timeLimitSeconds = remainingSeconds
	scoreLimit = if spec ~= nil then spec.ScoreLimit else 0
end

-- 카운트다운 취소 (인원 미달로 시작할 수 없게 됨) → 로비 대기로 복귀
local function cancelCountdown(): ()
	phase = if participantCount() > 0 then "Waiting" else "Idle"
	countdownRemaining = 0
	respawnRemaining = {}
	respawnTokens = {}
	assignedSpawns = {}
	teams = {}
	for _, userId in participantOrder do
		teams[userId] = "Free"
	end
	notify()
	callLobbyHook()
end

-- 경기 준비(Starting) → 카운트다운(Countdown). 실패 시 (false, 코드)
local function beginPreparing(atTime: number?): (boolean, string)
	local spec = getModeSpec()
	if spec == nil then
		return false, Constants.Errors.InvalidMode
	end
	local canStart, code = MatchService.canStart(participantCount())
	if not canStart then
		return false, code
	end
	local now = if atTime ~= nil then atTime else os.clock()

	phase = "Starting"
	startedAt = now
	currentResult = nil
	decided = {}
	nextMatch = {}
	matchScore = {}
	matchKills = {}
	matchDeaths = {}
	respawnRemaining = {}
	respawnTokens = {}
	disconnected = {}
	resultRecordedForMatch = false
	remainingSeconds = spec.TimeLimitSeconds
	timeLimitSeconds = spec.TimeLimitSeconds
	scoreLimit = spec.ScoreLimit
	countdownRemaining = 0
	resultRemaining = 0
	matchElapsed = 0
	lastSecondMark = math.ceil(spec.TimeLimitSeconds)
	assignTeams()
	assignSpawns()

	-- Starting 알림: ScoreService가 이 시점에 이전 경기 기록을 비웁니다.
	notify()

	local prepare = prepareHook
	if prepare ~= nil then
		for _, userId in participantOrder do
			local player = participants[userId]
			local spawnIndex = assignedSpawns[userId]
			local spawnSpec = if spawnIndex ~= nil then MapService.getSpawnPoint(spawnIndex) else nil
			if player ~= nil and spawnSpec ~= nil then
				local ok, err = pcall(prepare, player, spawnSpec)
				if not ok then
					warn("[PulseServer] MatchService 준비 훅 오류: " .. tostring(err))
				end
			end
		end
	end

	phase = "Countdown"
	countdownRemaining = Config.Match.CountdownSeconds
	lastSecondMark = math.ceil(countdownRemaining)
	notify()
	return true, Constants.Errors.Ok
end

-- 인원이 충족되면 자동으로 경기 준비 + 카운트다운을 시작합니다. (부족하면 대기 유지)
local function maybeAutoStart(atTime: number?): boolean
	if phase ~= "Idle" and phase ~= "Waiting" then
		return false
	end
	local spec = getModeSpec()
	if spec == nil then
		return false
	end
	local count = participantCount()
	if count < spec.MinPlayers then
		return false
	end
	local canStart = MatchService.canStart(count)
	if not canStart then
		return false
	end
	local started = beginPreparing(atTime)
	return started
end

-- 경기 결과 화면(Result)에서 로비로 복귀. 다음 경기를 누른 참가자만 대기열에 남깁니다.
local function finishReturn(): ()
	phase = "Returning"
	notify()

	local keep: { [number]: boolean } = {}
	for userId, want in nextMatch do
		if want and participants[userId] ~= nil then
			keep[userId] = true
		end
	end
	local removeList: { number } = {}
	for _, userId in participantOrder do
		if not keep[userId] then
			table.insert(removeList, userId)
		end
	end
	for _, userId in removeList do
		removeParticipant(userId)
		clearPlayerMatchData(userId)
	end
	decided = {}
	nextMatch = {}
	for _, userId in participantOrder do
		nextMatch[userId] = nil
		decided[userId] = nil
	end
	resetMatchState()
	phase = if participantCount() > 0 then "Waiting" else "Idle"
	notify()
	callLobbyHook()
	maybeAutoStart()
end

-- 6단계: 1대1·2대2에서 경기(Starting/Countdown/InProgress) 중 플레이어가 이탈했을 때
-- 이탈자를 제거하고 남은 팀(남은 사람이 1명이어도)을 승자로 경기를 끝냅니다. 결과·전적은 1회만 기록합니다.
local function finishTeamForfeit(leaver: Player, spec: Types.ModeSpec): ()
	local userId = leaver.UserId
	local leaverTeam: Types.TeamId? = teams[userId]

	-- 이탈자를 먼저 참가자에서 뺍니다 → 점수표·결과에서 제외되고 전적도 기록되지 않습니다.
	removeParticipant(userId)
	respawnRemaining[userId] = nil
	respawnTokens[userId] = nil
	decided[userId] = nil
	nextMatch[userId] = nil
	disconnected[userId] = nil
	teams[userId] = nil
	matchScore[userId] = nil
	matchKills[userId] = nil
	matchDeaths[userId] = nil
	assignedSpawns[userId] = nil

	-- 이탈한 팀의 상대 팀이 승리합니다(남은 참가자가 그 팀에 1명 이상 있어야 함).
	local winnerTeam: Types.TeamId? = nil
	if leaverTeam == "TeamA" then
		winnerTeam = "TeamB"
	elseif leaverTeam == "TeamB" then
		winnerTeam = "TeamA"
	end
	if winnerTeam == nil then
		local counts: { [string]: number } = { TeamA = 0, TeamB = 0 }
		for _, remainingId in participantOrder do
			local team = teams[remainingId]
			if team == "TeamA" or team == "TeamB" then
				counts[team] = (counts[team] or 0) + 1
			end
		end
		if (counts["TeamA"] or 0) >= (counts["TeamB"] or 0) and (counts["TeamA"] or 0) > 0 then
			winnerTeam = "TeamA"
		elseif (counts["TeamB"] or 0) > 0 then
			winnerTeam = "TeamB"
		end
	end

	phase = "Ended"
	remainingSeconds = 0
	countdownRemaining = 0
	respawnRemaining = {}
	respawnTokens = {}
	local result = finalizeResult(Constants.MatchEndReasons.OpponentLeft, winnerTeam)
	-- 이탈자가 있더라도 남은 팀이 있으면 정상 경기(ranked)로 기록합니다.
	if winnerTeam ~= nil and spec.TeamCount > 0 then
		result.ranked = true
		result.cancelled = false
		result.draw = false
	else
		result.ranked = false
		result.cancelled = true
	end
	currentResult = result
	recordResultProfiles(result)
	notify()
	local hook = matchEndedHook
	if hook ~= nil then
		local ok, err = pcall(hook, Constants.MatchEndReasons.OpponentLeft)
		if not ok then
			warn("[PulseServer] MatchService 종료 훅 오류: " .. tostring(err))
		end
	end
	print("[PulseServer] MatchService: 매치 종료 (OpponentLeft — " .. leaver.Name .. " 이탈, 승자 " .. tostring(winnerTeam) .. ")")
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 초기화 · 상태 조회
-- ────────────────────────────────────────────────────────────────

function MatchService.init(): ()
	local defaultMode = Config.getMode(Config.DefaultMode)
	local defaultMap = Config.getMap(Config.DefaultMap)
	phase = "Idle"
	modeId = Config.DefaultMode
	mapId = Config.DefaultMap
	participants = {}
	participantOrder = {}
	teams = {}
	matchScore = {}
	matchKills = {}
	matchDeaths = {}
	assignedSpawns = {}
	respawnRemaining = {}
	respawnTokens = {}
	nextRespawnToken = 0
	resultRecordedForMatch = false
	disconnected = {}
	decided = {}
	nextMatch = {}
	currentResult = nil
	startedAt = nil
	countdownRemaining = 0
	resultRemaining = 0
	matchElapsed = 0
	lastSecondMark = -1
	remainingSeconds = 0
	timeLimitSeconds = if defaultMode ~= nil then defaultMode.TimeLimitSeconds else 0
	scoreLimit = if defaultMode ~= nil then defaultMode.ScoreLimit else 0
	listeners = {}
	resultListeners = {}
	summaryProvider = nil
	prepareHook = nil
	respawnHook = nil
	matchStartHook = nil
	matchEndedHook = nil
	lobbyHook = nil
	positionProvider = nil
	resultRecorder = nil
	print(
		"[PulseServer] MatchService 초기화(5단계) — 기본 모드 "
			.. (if defaultMode ~= nil then defaultMode.DisplayName else Config.DefaultMode)
			.. ", 기본 맵 "
			.. (if defaultMap ~= nil then defaultMap.DisplayName else Config.DefaultMap)
			.. ", 모드 "
			.. tostring(#Config.ModeOrder)
			.. "종 · 카운트다운 "
			.. tostring(Config.Match.CountdownSeconds)
			.. "초 · 목표 점수 "
			.. tostring(scoreLimit)
			.. "점 · 경기 시간 "
			.. tostring(timeLimitSeconds)
			.. "초 · 결과 표시 "
			.. tostring(Config.Match.ResultDisplaySeconds)
			.. "초"
	)
end

function MatchService.getState(): Types.MatchState
	return snapshot()
end

function MatchService.getPhase(): Types.MatchPhase
	return phase
end

function MatchService.getModeId(): string
	return modeId
end

function MatchService.getPlayerCount(): number
	return participantCount()
end

function MatchService.isParticipant(player: Player): boolean
	return isParticipantId(player.UserId)
end

function MatchService.getTeam(player: Player): Types.TeamId
	return teams[player.UserId] or "Free"
end

-- 같은 팀인가? 팀전(1대1·2대2)에서만 true. 개인전·연습장은 항상 false.
function MatchService.areTeammates(playerA: Player, playerB: Player): boolean
	if playerA.UserId == playerB.UserId then
		return false
	end
	local spec = getModeSpec()
	if spec == nil or spec.TeamCount <= 0 or spec.IsPractice then
		return false
	end
	local teamA = teams[playerA.UserId]
	local teamB = teams[playerB.UserId]
	if teamA == nil or teamB == nil then
		return false
	end
	if teamA == "Free" or teamA ~= teamB then
		return false
	end
	return true
end

-- 같은 팀이면서 모드가 아군 피해를 막는 경우(FriendlyFire=false) true. 개인전·연습장은 항상 false.
function MatchService.isFriendlyFireBlocked(playerA: Player, playerB: Player): boolean
	local spec = getModeSpec()
	if spec == nil or spec.FriendlyFire then
		return false
	end
	return MatchService.areTeammates(playerA, playerB)
end

function MatchService.getMatchScore(player: Player): number
	return matchScore[player.UserId] or 0
end

function MatchService.getTeamScore(teamId: string): number
	local total = 0
	for _, userId in participantOrder do
		if teams[userId] == teamId then
			total += matchScore[userId] or 0
		end
	end
	return total
end

function MatchService.getAssignedSpawn(player: Player): number?
	return assignedSpawns[player.UserId]
end

function MatchService.getRespawnRemaining(player: Player): number?
	return respawnRemaining[player.UserId]
end

function MatchService.getCountdownRemaining(): number
	return countdownRemaining
end

function MatchService.getLastResult(): Types.MatchResult?
	return currentResult
end

function MatchService.isMovementLocked(): boolean
	return phase == "Starting" or phase == "Countdown" or phase == "Ended" or phase == "Result"
end

function MatchService.isInMatch(): boolean
	return phase == "InProgress"
end

-- ────────────────────────────────────────────────────────────────
-- 로비: 모드 선택 · 참가(PLAY) · 참가 취소
-- ────────────────────────────────────────────────────────────────

-- 모드 변경은 Starting/Countdown/InProgress가 아닐 때만. 허용된 모드(Config.Modes)만.
-- 다른 모드로 바꾸면 대기열을 비웁니다(모드별 인원·팀 규칙이 달라지므로 다시 PLAY).
function MatchService.setMode(newModeId: string): (boolean, string)
	if phase == "Starting" or phase == "Countdown" or phase == "InProgress" then
		return false, Constants.Errors.AlreadyRunning
	end
	local spec = Config.getMode(newModeId)
	if spec == nil then
		return false, Constants.Errors.InvalidMode
	end
	if newModeId == modeId then
		return true, Constants.Errors.Ok
	end
	-- 대기열 초기화
	for _, userId in table.clone(participantOrder) do
		clearPlayerMatchData(userId)
	end
	participants = {}
	participantOrder = {}
	resetMatchState()
	modeId = newModeId
	phase = "Idle"
	notify()
	return true, Constants.Errors.Ok
end

-- 현재 모드·인원으로 경기를 시작할 수 있는지 검사합니다.
function MatchService.canStart(playerCount: number): (boolean, string)
	local spec = getModeSpec()
	if spec == nil then
		return false, Constants.Errors.InvalidMode
	end
	if type(playerCount) ~= "number" or playerCount ~= playerCount then
		return false, Constants.Errors.BadPlayerCount
	end
	if playerCount < spec.MinPlayers or playerCount > spec.MaxPlayers then
		return false, Constants.Errors.BadPlayerCount
	end
	if spec.TeamCount > 0 and playerCount ~= spec.TeamCount * spec.TeamSize then
		return false, Constants.Errors.BadPlayerCount
	end
	return true, Constants.Errors.Ok
end

-- 로비 참가(PLAY) + 준비. 인원이 충족되면 자동으로 카운트다운을 시작합니다.
-- 반환: (성공 여부, 응답 코드)
function MatchService.joinLobby(player: Player): (boolean, string)
	local userId = player.UserId
	if participants[userId] ~= nil then
		participants[userId] = player
		return true, Constants.Errors.Ok
	end
	local spec = getModeSpec()
	if spec == nil then
		return false, Constants.Errors.InvalidMode
	end

	-- 진행 중 재접속: 끊겼던 같은 UserId가 돌아오면 팀·점수·스폰을 복구합니다.
	if phase == "InProgress" then
		local saved = disconnected[userId]
		if saved ~= nil and participantCount() < spec.MaxPlayers then
			disconnected[userId] = nil
			addParticipant(player)
			teams[userId] = saved.TeamId
			matchScore[userId] = saved.Score
			matchKills[userId] = saved.Kills
			matchDeaths[userId] = saved.Deaths
			local spawnIndex = saved.SpawnIndex
			if spawnIndex == nil then
				spawnIndex = MatchService.chooseRespawnSpawn(player)
			end
			assignedSpawns[userId] = spawnIndex
			respawnRemaining[userId] = nil
			respawnTokens[userId] = nil
			local spawnSpec = if spawnIndex ~= nil then MapService.getSpawnPoint(spawnIndex) else nil
			local respawn = respawnHook
			if respawn ~= nil and spawnSpec ~= nil then
				local ok, err = pcall(respawn, player, spawnSpec)
				if not ok then
					warn("[PulseServer] MatchService 재접속 복구 훅 오류: " .. tostring(err))
				end
			end
			notify()
			return true, Constants.Errors.Ok
		end
		return false, Constants.Errors.AlreadyRunning
	end
	if phase == "Starting" then
		return false, Constants.Errors.AlreadyRunning
	end
	-- 카운트다운 중에도 자리가 있으면(개인전 2~8) 합류할 수 있습니다.
	if phase == "Countdown" then
		if participantCount() >= spec.MaxPlayers or spec.TeamCount > 0 then
			return false, Constants.Errors.AlreadyRunning
		end
		addParticipant(player)
		teams[userId] = "Free"
		local spawns = MapService.getSpawnPoints()
		local spawnIndex = if #spawns > 0 then ((participantCount() - 1) % #spawns) + 1 else nil
		if spawnIndex ~= nil then
			assignedSpawns[userId] = spawnIndex
			local spawnSpec = MapService.getSpawnPoint(spawnIndex)
			local prepare = prepareHook
			if prepare ~= nil and spawnSpec ~= nil then
				local ok, err = pcall(prepare, player, spawnSpec)
				if not ok then
					warn("[PulseServer] MatchService 준비 훅 오류: " .. tostring(err))
				end
			end
		end
		notify()
		return true, Constants.Errors.Ok
	end
	if phase == "Ended" or phase == "Result" then
		return false, Constants.Errors.NotInLobby
	end

	-- 대기 단계(Idle / Waiting)
	if participantCount() >= spec.MaxPlayers then
		return false, Constants.Errors.MatchFull
	end
	addParticipant(player)
	teams[userId] = "Free"
	if phase == "Idle" then
		phase = "Waiting"
	end
	notify()
	maybeAutoStart()
	return true, Constants.Errors.Ok
end

-- 기존 1~4단계 호환: 참가자 등록(= 로비 PLAY). 이미 있으면 true.
function MatchService.registerPlayer(player: Player): boolean
	local ok = MatchService.joinLobby(player)
	return ok
end

-- 로비에서 나가기 (참가 취소). 진행 중이면 퇴장 정리와 동일합니다.
function MatchService.leaveLobby(player: Player): (boolean, string)
	if participants[player.UserId] == nil then
		return false, Constants.Errors.NotInLobby
	end
	MatchService.unregisterPlayer(player)
	return true, Constants.Errors.Ok
end

-- 참가자 해제 · 퇴장 정리.
--   · 6단계 1대1·2대2(팀전): Starting/Countdown/InProgress 중 이탈 → 이탈자 제거 + 남은 팀 승리(OpponentLeft).
--   · 개인전·연습장 진행 중: 퇴장 정리(리스폰 제거). 인원 미달이면 경기를 중단합니다. 팀·점수는 재접속 복구용으로만 보관.
--   · 대기(Idle/Waiting) 인원 부족은 기존 대기 규칙 유지(자동 취소하지 않음).
--   · 결과 화면: 참가자에서 빼고 모두가 선택하면 로비로 복귀합니다.
function MatchService.unregisterPlayer(player: Player): boolean
	local userId = player.UserId
	if participants[userId] == nil then
		return false
	end
	local spec = getModeSpec()
	local isTeamMode = spec ~= nil and spec.TeamCount > 0 and not spec.IsPractice

	if phase == "InProgress" then
		-- 6단계: 1대1·2대2는 이탈 즉시 남은 팀 승리 처리
		if isTeamMode and spec ~= nil then
			finishTeamForfeit(player, spec)
			return true
		end
		local savedTeam: Types.TeamId = teams[userId] or "Free"
		disconnected[userId] = {
			TeamId = savedTeam,
			SpawnIndex = assignedSpawns[userId],
			Score = matchScore[userId] or 0,
			Kills = matchKills[userId] or 0,
			Deaths = matchDeaths[userId] or 0,
		}
		removeParticipant(userId)
		respawnRemaining[userId] = nil
		respawnTokens[userId] = nil
		decided[userId] = nil
		nextMatch[userId] = nil
		if spec ~= nil and participantCount() < spec.MinPlayers then
			MatchService.endMatch(Constants.MatchEndReasons.NotEnoughPlayers)
			return true
		end
		notify()
		return true
	end

	if phase == "Ended" or phase == "Result" then
		removeParticipant(userId)
		clearPlayerMatchData(userId)
		decided[userId] = true
		if allDecided() then
			finishReturn()
		else
			notify()
		end
		return true
	end

	if phase == "Starting" or phase == "Countdown" then
		-- 6단계: 1대1·2대2는 카운트다운 중 이탈도 남은 팀 승리 처리
		if isTeamMode and spec ~= nil then
			finishTeamForfeit(player, spec)
			return true
		end
		removeParticipant(userId)
		clearPlayerMatchData(userId)
		if spec ~= nil and participantCount() < spec.MinPlayers then
			cancelCountdown()
		else
			notify()
		end
		return true
	end

	-- Idle / Waiting
	removeParticipant(userId)
	clearPlayerMatchData(userId)
	if phase == "Waiting" and participantCount() == 0 then
		phase = "Idle"
	end
	notify()
	return true
end

-- ────────────────────────────────────────────────────────────────
-- 매치 시작 · 종료 · 결과 · 로비 복귀
-- ────────────────────────────────────────────────────────────────

-- 매치 시작 (Idle/Waiting → Starting → Countdown). 카운트다운 후 tick이 InProgress로 바꿉니다.
function MatchService.startMatch(atTime: number?): (boolean, string)
	if phase ~= "Idle" and phase ~= "Waiting" then
		return false, Constants.Errors.AlreadyRunning
	end
	return beginPreparing(atTime)
end

-- 매치 종료 (Starting/Countdown/InProgress → Ended). 최종 점수·승패를 계산하고 결과를 보관합니다.
-- 6단계: 멱등 — 이미 Ended/Result면 아무 것도 하지 않고 NotRunning을 돌려줍니다(결과·전적 중복 금지).
function MatchService.endMatch(reason: string?): (boolean, string)
	if phase ~= "Starting" and phase ~= "Countdown" and phase ~= "InProgress" then
		return false, Constants.Errors.NotRunning
	end
	local endReason = if reason ~= nil then reason else Constants.MatchEndReasons.Manual
	phase = "Ended"
	remainingSeconds = 0
	countdownRemaining = 0
	respawnRemaining = {}
	respawnTokens = {}
	local result = finalizeResult(endReason)
	currentResult = result
	recordResultProfiles(result)
	notify()
	local hook = matchEndedHook
	if hook ~= nil then
		local ok, err = pcall(hook, endReason)
		if not ok then
			warn("[PulseServer] MatchService 종료 훅 오류: " .. tostring(err))
		end
	end
	if reason ~= nil then
		print("[PulseServer] MatchService: 매치 종료 (" .. reason .. ")")
	end
	return true, Constants.Errors.Ok
end

-- 결과 화면에서 "로비 복귀": 이 플레이어는 대기열에서 빠지고 로비로 돌아갑니다.
function MatchService.requestReturnToLobby(player: Player): (boolean, string)
	if phase ~= "Ended" and phase ~= "Result" then
		return false, Constants.Errors.NotInLobby
	end
	local userId = player.UserId
	if participants[userId] == nil then
		return false, Constants.Errors.NotInLobby
	end
	removeParticipant(userId)
	clearPlayerMatchData(userId)
	decided[userId] = true
	if allDecided() then
		finishReturn()
	else
		notify()
	end
	return true, Constants.Errors.Ok
end

-- 결과 화면에서 "다음 경기": 같은 모드 대기열에 남아 다음 경기에 참가합니다.
function MatchService.requestNextMatch(player: Player): (boolean, string)
	if phase ~= "Ended" and phase ~= "Result" then
		return false, Constants.Errors.NotInLobby
	end
	local userId = player.UserId
	if participants[userId] == nil then
		return false, Constants.Errors.NotInLobby
	end
	nextMatch[userId] = true
	decided[userId] = true
	if allDecided() then
		finishReturn()
	else
		notify()
	end
	return true, Constants.Errors.Ok
end

-- 종료/대기 상태에서 다시 Waiting으로 되돌립니다(참가자는 유지 · 1~4단계 호환 API).
function MatchService.resetToWaiting(): ()
	if phase == "Starting" or phase == "Countdown" or phase == "InProgress" then
		return
	end
	resetMatchState()
	phase = if participantCount() > 0 then "Waiting" else "Idle"
	notify()
	callLobbyHook()
end

-- ────────────────────────────────────────────────────────────────
-- 처치 · 리스폰
-- ────────────────────────────────────────────────────────────────

-- ScoreService.recordKill이 처치를 기록한 직후 호출합니다.
-- 매치 점수(처치 × KillPoints)를 올리고 목표 점수 도달 시 즉시 경기를 끝냅니다.
function MatchService.onKillRecorded(killer: Player?, victim: Player, _weaponId: string?): boolean
	if phase ~= "InProgress" then
		return false
	end
	local spec = getModeSpec()
	if spec == nil then
		return false
	end
	local victimUserId = victim.UserId
	if participants[victimUserId] == nil then
		return false
	end
	matchDeaths[victimUserId] = (matchDeaths[victimUserId] or 0) + 1

	local killerUserId: number? = if killer ~= nil then killer.UserId else nil
	local scored = false
	if
		killer ~= nil
		and killerUserId ~= nil
		and killerUserId ~= victimUserId
		and participants[killerUserId] ~= nil
		and not MatchService.areTeammates(killer, victim)
	then
		local points = spec.KillPoints
		if points > 0 then
			matchKills[killerUserId] = (matchKills[killerUserId] or 0) + 1
			matchScore[killerUserId] = (matchScore[killerUserId] or 0) + points
			scored = true
		end
	end

	if not scored then
		return false
	end

	notify()

	if not spec.IsPractice and scoreLimit > 0 and killerUserId ~= nil then
		local reached = false
		if spec.TeamCount > 0 then
			local teamId = teams[killerUserId] or "Free"
			local total = 0
			for _, userId in participantOrder do
				if teams[userId] == teamId then
					total += matchScore[userId] or 0
				end
			end
			reached = total >= scoreLimit
		else
			reached = (matchScore[killerUserId] or 0) >= scoreLimit
		end
		if reached then
			MatchService.endMatch(Constants.MatchEndReasons.ScoreLimit)
		end
	end
	return true
end

-- 처치된 플레이어의 리스폰 타이머를 시작합니다 (모드 RespawnSeconds · 연습장은 별도 값).
-- 6단계: 이미 리스폰 예약이 있으면 중복 예약하지 않습니다(토큰으로 이전 예약도 무효화).
function MatchService.onPlayerDied(victim: Player): boolean
	if phase ~= "InProgress" then
		return false
	end
	local userId = victim.UserId
	if participants[userId] == nil then
		return false
	end
	if respawnRemaining[userId] ~= nil then
		return false
	end
	local spec = getModeSpec()
	local delay = if spec ~= nil then spec.RespawnSeconds else Config.Character.SpawnRespawnSeconds
	nextRespawnToken += 1
	respawnTokens[userId] = nextRespawnToken
	respawnRemaining[userId] = delay
	return true
end

-- 리스폰 위치 선택: 적(상대 팀·개인전 전원)과 가장 먼 스폰. 동점이면 스폰 번호가 낮은 쪽.
-- 적 위치를 알 수 없으면(positionProvider 없음) UserId 기준으로 결정적 배분합니다.
function MatchService.chooseRespawnSpawn(player: Player): number
	local spawns = MapService.getSpawnPoints()
	local spawnCount = #spawns
	if spawnCount <= 0 then
		return 1
	end
	local provider = positionProvider
	local enemyPositions: { { X: number, Y: number, Z: number } } = {}
	if provider ~= nil then
		for _, userId in participantOrder do
			if userId ~= player.UserId then
				local other = participants[userId]
				if other ~= nil and not MatchService.areTeammates(player, other) then
					local ok, position = pcall(provider, other)
					if ok and position ~= nil then
						local anyPosition: any = position
						if
							type(anyPosition.X) == "number"
							and type(anyPosition.Y) == "number"
							and type(anyPosition.Z) == "number"
						then
							table.insert(enemyPositions, {
								X = anyPosition.X,
								Y = anyPosition.Y,
								Z = anyPosition.Z,
							})
						end
					end
				end
			end
		end
	end
	if #enemyPositions == 0 then
		return (player.UserId % spawnCount) + 1
	end
	local bestIndex = 1
	local bestDistance = -1
	for index, spawn in spawns do
		local nearest = math.huge
		for _, enemyPosition in enemyPositions do
			local dx = enemyPosition.X - spawn.Position.X
			local dy = enemyPosition.Y - spawn.Position.Y
			local dz = enemyPosition.Z - spawn.Position.Z
			local distance = math.sqrt(dx * dx + dy * dy + dz * dz)
			if distance < nearest then
				nearest = distance
			end
		end
		if nearest > bestDistance + 1e-6 then
			bestDistance = nearest
			bestIndex = index
		end
	end
	return bestIndex
end

-- ────────────────────────────────────────────────────────────────
-- 주기 루프 (init.server Heartbeat가 매 프레임 호출)
-- ────────────────────────────────────────────────────────────────

function MatchService.tick(deltaSeconds: number, atTime: number?): ()
	if type(deltaSeconds) ~= "number" or deltaSeconds ~= deltaSeconds or deltaSeconds <= 0 or deltaSeconds == math.huge then
		return
	end
	local dt = deltaSeconds

	if phase == "Idle" or phase == "Waiting" then
		maybeAutoStart(atTime)
		return
	end
	if phase == "Starting" or phase == "Returning" then
		return
	end

	if phase == "Countdown" then
		countdownRemaining = math.max(0, countdownRemaining - dt)
		local canStart = MatchService.canStart(participantCount())
		if not canStart then
			cancelCountdown()
			return
		end
		if countdownRemaining > 0 then
			local mark = math.ceil(countdownRemaining)
			if mark ~= lastSecondMark then
				lastSecondMark = mark
				notify()
			end
			return
		end
		-- 카운트다운 종료 → 경기 진행
		local overflow = -countdownRemaining
		countdownRemaining = 0
		phase = "InProgress"
		startedAt = if startedAt ~= nil then startedAt else if atTime ~= nil then atTime else os.clock()
		matchElapsed = 0
		lastSecondMark = math.ceil(remainingSeconds)
		notify()
		local starter = matchStartHook
		if starter ~= nil then
			local ok, err = pcall(starter)
			if not ok then
				warn("[PulseServer] MatchService 시작 훅 오류: " .. tostring(err))
			end
		end
		dt = overflow
		if dt <= 1e-9 then
			return
		end
	end

	if phase == "InProgress" then
		local spec = getModeSpec()
		matchElapsed += dt

		-- 리스폰 타이머 (먼저 끝난 순서대로 결정적 처리)
		local due: { number } = {}
		local dueTokens: { [number]: number } = {}
		for userId, remaining in respawnRemaining do
			local left = remaining - dt
			if left <= 0 then
				table.insert(due, userId)
				dueTokens[userId] = respawnTokens[userId] or 0
				respawnRemaining[userId] = nil
			else
				respawnRemaining[userId] = left
			end
		end
		table.sort(due)
		for _, userId in due do
			if phase ~= "InProgress" then
				break
			end
			-- 6단계: 예약 이후 취소·재예약(토큰 변경)된 경우에는 리스폰하지 않습니다.
			if (respawnTokens[userId] or 0) ~= (dueTokens[userId] or 0) then
				continue
			end
			respawnTokens[userId] = nil
			local player = participants[userId]
			if player ~= nil then
				local spawnIndex = MatchService.chooseRespawnSpawn(player)
				assignedSpawns[userId] = spawnIndex
				local spawnSpec = MapService.getSpawnPoint(spawnIndex)
				local hook = respawnHook
				if hook ~= nil and spawnSpec ~= nil then
					local ok, err = pcall(hook, player, spawnSpec)
					if not ok then
						warn("[PulseServer] MatchService 리스폰 훅 오류: " .. tostring(err))
					end
				end
				notify()
			end
		end
		if phase ~= "InProgress" then
			return
		end

		-- 경기 시간 (연습장은 제한 없음)
		if spec ~= nil and not spec.IsPractice and timeLimitSeconds > 0 then
			remainingSeconds = math.max(0, remainingSeconds - dt)
			if remainingSeconds <= 0 then
				MatchService.endMatch(Constants.MatchEndReasons.TimeUp)
				return
			end
			local mark = math.ceil(remainingSeconds)
			if mark ~= lastSecondMark then
				lastSecondMark = mark
				notify()
			end
		end
		return
	end

	if phase == "Ended" then
		-- 경기 종료 → 결과 표시
		phase = "Result"
		resultRemaining = Config.Match.ResultDisplaySeconds
		lastSecondMark = math.ceil(resultRemaining)
		notify()
		fireResultListeners()
		return
	end

	if phase == "Result" then
		resultRemaining = math.max(0, resultRemaining - dt)
		if resultRemaining <= 0 then
			finishReturn()
			return
		end
		local mark = math.ceil(resultRemaining)
		if mark ~= lastSecondMark then
			lastSecondMark = mark
			notify()
		end
		return
	end
end

-- ────────────────────────────────────────────────────────────────
-- 훅 · 리스너 · 요약 연결
-- ────────────────────────────────────────────────────────────────

function MatchService.setSummaryProvider(provider: SummaryProvider?): ()
	summaryProvider = provider
end

-- 6단계 수정(v0.6.2): 서버 세션 누적 기록 공급자(init.server가 DataService.buildSessionRecords를 연결)
function MatchService.setSessionRecordsProvider(provider: SessionRecordsProvider?): ()
	sessionRecordsProvider = provider
end

function MatchService.getSummary(): { [number]: any }?
	local provider = summaryProvider
	if provider == nil then
		return nil
	end
	local ok, result = pcall(provider)
	if not ok then
		warn("[PulseServer] MatchService 통계 요약 오류: " .. tostring(result))
		return nil
	end
	return result :: { [number]: any }
end

-- 경기 준비(Starting) 때 참가자 1명마다 호출: 스폰 이동 · 상태/무기/에너지 초기화 · 이동 고정
function MatchService.setPrepareHook(hook: PrepareHook?): ()
	prepareHook = hook
end

-- 리스폰 때 호출: 캐릭터 재생성/스폰 이동 · 에너지/실드/무기 상태 초기화
function MatchService.setRespawnHook(hook: RespawnHook?): ()
	respawnHook = hook
end

-- 카운트다운 종료 → InProgress 진입 때 호출: 이동 고정 해제
function MatchService.setMatchStartHook(hook: MatchStartHook?): ()
	matchStartHook = hook
end

-- 경기 종료(Ended) 때 호출: 공격/충전 중단 · 이동 고정
function MatchService.setMatchEndedHook(hook: MatchEndedHook?): ()
	matchEndedHook = hook
end

-- 로비로 돌아갈 때(로비 복귀·카운트다운 취소) 호출: 이동 고정 해제 · 죽은 캐릭터 부활
function MatchService.setLobbyHook(hook: LobbyHook?): ()
	lobbyHook = hook
end

-- 리스폰 위치 계산에 쓸 플레이어 현재 위치 공급자 (서버: HumanoidRootPart.Position)
function MatchService.setPositionProvider(provider: PositionProvider?): ()
	positionProvider = provider
end

-- 유효 경기 결과를 플레이어 전적에 기록하는 훅 (연습장·중단 경기에는 호출되지 않음)
function MatchService.setResultRecorder(recorder: ResultRecorder?): ()
	resultRecorder = recorder
end

-- 상태 변경 구독. 반환된 함수를 부르면 구독을 해제합니다.
function MatchService.onChanged(listener: Listener): () -> ()
	table.insert(listeners, listener)
	local connected = true
	return function()
		if not connected then
			return
		end
		connected = false
		local index = table.find(listeners, listener)
		if index ~= nil then
			table.remove(listeners, index)
		end
	end
end

-- 결과 표시(Result 진입) 구독. 반환된 함수로 해제합니다.
function MatchService.onResult(listener: ResultListener): () -> ()
	table.insert(resultListeners, listener)
	local connected = true
	return function()
		if not connected then
			return
		end
		connected = false
		local index = table.find(resultListeners, listener)
		if index ~= nil then
			table.remove(resultListeners, index)
		end
	end
end

return MatchService
