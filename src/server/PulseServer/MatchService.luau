--!strict
--[[
	PULSE · MatchService (Server / ServerScriptService.PulseServer.MatchService)
	────────────────────────────────────────────────────────────────────────
	게임 모드(FFA · Duel · Duo · Practice)와 매치 상태 머신의 뼈대입니다.

	상태 흐름:
	    Idle ──setMode──▶ Waiting ──startMatch──▶ Starting ──▶ InProgress ──endMatch──▶ Ended
	      ▲                                                                              │
	      └──────────────────────── resetToWaiting ◀────────────────────────────────────┘

	1단계에서 하는 일
	  · 현재 매치 상태(ModeId · MapId · Phase · 남은 시간 · 점수 목표 · 참가 인원)를 서버 메모리에 둡니다.
	  · 모드별 최소/최대 인원(Config.Modes)으로 시작 가능 여부를 검사합니다.
	  · 참가자 등록/해제, 시작/종료, 남은 시간 감소(tick)의 최소 상태 전이를 수행합니다.
	  · 상태가 바뀌면 onChanged로 등록한 함수(서버 부트스트랩이 클라이언트 알림을 연결)를 부릅니다.

	1단계에서 하지 않는 일 (2~4단계)
	  · 대기열/매칭, 팀 배정(TeamA/TeamB), 실제 스폰 이동, 3-2-1 카운트다운
	  · 점수 계산·승패 판정·보상, 연습장 더미 타깃
	  · 매치 타이머 루프 (init.server.luau 또는 2단계 루프에서 tick 호출)

	원칙
	  · 매치 상태 변경은 서버만 합니다. 클라이언트는 MatchStateChanged 알림으로 스냅샷만 받습니다.
	  · Config에서 없는 모드/맵 id는 거부합니다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Types = require(ReplicatedStorage.PulseShared.Types)

local MatchService = {}

-- 상태 변경을 받는 함수(서버 부트스트랩이 RemoteEvent 전송을 연결)
export type Listener = (state: Types.MatchState) -> ()

local state: Types.MatchState = {
	Phase = "Idle",
	ModeId = "FFA",
	MapId = "GRID",
	RemainingSeconds = 0,
	TimeLimitSeconds = 0,
	ScoreLimit = 0,
	PlayerCount = 0,
	StartedAt = nil,
}

local participants: { [number]: boolean } = {}
local listeners: { Listener } = {}

-- 4단계: 경기 종료 통계 요약을 돌려주는 함수(ScoreService.getSummary) — ScoreService.init이 등록합니다.
export type SummaryProvider = () -> { [number]: any }
local summaryProvider: SummaryProvider? = nil

-- ────────────────────────────────────────────────────────────────
-- 내부 도우미
-- ────────────────────────────────────────────────────────────────

local function snapshot(): Types.MatchState
	return {
		Phase = state.Phase,
		ModeId = state.ModeId,
		MapId = state.MapId,
		RemainingSeconds = state.RemainingSeconds,
		TimeLimitSeconds = state.TimeLimitSeconds,
		ScoreLimit = state.ScoreLimit,
		PlayerCount = state.PlayerCount,
		StartedAt = state.StartedAt,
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

local function getCurrentModeSpec(): Types.ModeSpec?
	return Config.getMode(state.ModeId)
end

local function isPractice(): boolean
	local spec = getCurrentModeSpec()
	return spec ~= nil and spec.IsPractice
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API
-- ────────────────────────────────────────────────────────────────

function MatchService.init(): ()
	local defaultMode = Config.getMode(Config.DefaultMode)
	local defaultMap = Config.getMap(Config.DefaultMap)
	state = {
		Phase = "Idle",
		ModeId = Config.DefaultMode :: Types.GameModeId,
		MapId = Config.DefaultMap :: Types.MapId,
		RemainingSeconds = 0,
		TimeLimitSeconds = if defaultMode ~= nil then defaultMode.TimeLimitSeconds else 0,
		ScoreLimit = if defaultMode ~= nil then defaultMode.ScoreLimit else 0,
		PlayerCount = 0,
		StartedAt = nil,
	}
	participants = {}
	listeners = {}
	summaryProvider = nil
	print(
		"[PulseServer] MatchService 초기화 — 기본 모드 "
			.. (if defaultMode ~= nil then defaultMode.DisplayName else Config.DefaultMode)
			.. ", 기본 맵 "
			.. (if defaultMap ~= nil then defaultMap.DisplayName else Config.DefaultMap)
			.. ", 모드 "
			.. tostring(#Config.ModeOrder)
			.. "종"
	)
end

-- 현재 상태의 복사본(스냅샷)을 돌려줍니다.
function MatchService.getState(): Types.MatchState
	return snapshot()
end

function MatchService.getPhase(): Types.MatchPhase
	return state.Phase
end

function MatchService.getPlayerCount(): number
	return state.PlayerCount
end

function MatchService.isParticipant(player: Player): boolean
	return participants[player.UserId] == true
end

-- 모드 변경은 Idle / Waiting / Ended 상태에서만 허용합니다.
-- 반환: (성공 여부, 응답 코드)
function MatchService.setMode(modeId: string): (boolean, string)
	if state.Phase == Constants.MatchPhase.Starting or state.Phase == Constants.MatchPhase.InProgress then
		return false, Constants.Errors.AlreadyRunning
	end
	local spec = Config.getMode(modeId)
	if spec == nil then
		return false, Constants.Errors.InvalidPayload
	end
	state.ModeId = modeId :: Types.GameModeId
	state.TimeLimitSeconds = spec.TimeLimitSeconds
	state.ScoreLimit = spec.ScoreLimit
	state.RemainingSeconds = spec.TimeLimitSeconds
	notify()
	return true, Constants.Errors.Ok
end

-- 현재 모드에 이 인원수로 시작할 수 있는지 검사합니다.
function MatchService.canStart(playerCount: number): (boolean, string)
	local spec = getCurrentModeSpec()
	if spec == nil then
		return false, Constants.Errors.InvalidPayload
	end
	if playerCount < spec.MinPlayers or playerCount > spec.MaxPlayers then
		return false, Constants.Errors.BadPlayerCount
	end
	return true, Constants.Errors.Ok
end

-- 참가자 등록. 이미 들어와 있으면 true. 정원 초과·진행 중이면 false.
function MatchService.registerPlayer(player: Player): boolean
	if participants[player.UserId] then
		return true
	end
	if state.Phase == Constants.MatchPhase.Starting or state.Phase == Constants.MatchPhase.InProgress then
		return false
	end
	local spec = getCurrentModeSpec()
	if spec == nil or state.PlayerCount >= spec.MaxPlayers then
		return false
	end
	participants[player.UserId] = true
	state.PlayerCount += 1
	if state.Phase == Constants.MatchPhase.Idle then
		state.Phase = "Waiting"
	end
	notify()
	return true
end

-- 참가자 해제. 진행 중에 최소 인원 미만이 되면 매치를 종료합니다.
function MatchService.unregisterPlayer(player: Player): boolean
	if not participants[player.UserId] then
		return false
	end
	participants[player.UserId] = nil
	state.PlayerCount = math.max(0, state.PlayerCount - 1)
	if state.Phase == Constants.MatchPhase.InProgress then
		local spec = getCurrentModeSpec()
		if spec ~= nil and state.PlayerCount < spec.MinPlayers then
			MatchService.endMatch("NotEnoughPlayers")
			return true
		end
	end
	if state.Phase == Constants.MatchPhase.Waiting and state.PlayerCount == 0 then
		state.Phase = "Idle"
	end
	notify()
	return true
end

-- 매치 시작: Idle/Waiting → Starting → InProgress (1단계에서는 카운트다운 없이 바로 진행)
-- 반환: (성공 여부, 응답 코드)
function MatchService.startMatch(startedAt: number?): (boolean, string)
	if state.Phase ~= Constants.MatchPhase.Idle and state.Phase ~= Constants.MatchPhase.Waiting then
		return false, Constants.Errors.AlreadyRunning
	end
	local canStart, code = MatchService.canStart(state.PlayerCount)
	if not canStart then
		return false, code
	end
	local spec = getCurrentModeSpec()
	state.Phase = "Starting"
	state.StartedAt = if startedAt ~= nil then startedAt else os.clock()
	state.RemainingSeconds = if spec ~= nil then spec.TimeLimitSeconds else 0
	state.TimeLimitSeconds = state.RemainingSeconds
	state.ScoreLimit = if spec ~= nil then spec.ScoreLimit else 0
	-- 2단계 이후: 여기서 3-2-1 카운트다운·스폰 이동 후 InProgress로 전환합니다.
	state.Phase = "InProgress"
	notify()
	return true, Constants.Errors.Ok
end

-- 매치 종료: Starting/InProgress → Ended
function MatchService.endMatch(reason: string?): (boolean, string)
	if state.Phase ~= Constants.MatchPhase.Starting and state.Phase ~= Constants.MatchPhase.InProgress then
		return false, Constants.Errors.NotRunning
	end
	state.Phase = "Ended"
	state.RemainingSeconds = 0
	notify()
	if reason ~= nil then
		print("[PulseServer] MatchService: 매치 종료 (" .. reason .. ")")
	end
	return true, Constants.Errors.Ok
end

-- 종료/대기 상태에서 다시 Waiting으로 되돌립니다(참가자는 유지).
function MatchService.resetToWaiting(): ()
	if state.Phase == Constants.MatchPhase.InProgress or state.Phase == Constants.MatchPhase.Starting then
		return
	end
	local spec = getCurrentModeSpec()
	state.Phase = if state.PlayerCount > 0 then "Waiting" else "Idle"
	state.RemainingSeconds = if spec ~= nil then spec.TimeLimitSeconds else 0
	state.StartedAt = nil
	notify()
end

-- 남은 시간을 줄입니다. 시간이 다 되면 매치를 종료합니다.
-- (연습장처럼 TimeLimitSeconds == 0인 모드는 시간 제한이 없습니다)
function MatchService.tick(deltaSeconds: number): ()
	if state.Phase ~= Constants.MatchPhase.InProgress then
		return
	end
	if isPractice() or state.TimeLimitSeconds <= 0 then
		return
	end
	if deltaSeconds <= 0 or deltaSeconds ~= deltaSeconds then
		return
	end
	state.RemainingSeconds = math.max(0, state.RemainingSeconds - deltaSeconds)
	if state.RemainingSeconds <= 0 then
		MatchService.endMatch("TimeUp")
	end
end

-- 4단계: 경기 종료 통계 요약 제공자 등록(ScoreService가 연결). nil이면 해제합니다.
function MatchService.setSummaryProvider(provider: SummaryProvider?): ()
	summaryProvider = provider
end

-- 4단계: 플레이어별 경기 통계 요약(ScoreService.getSummary 결과). 제공자가 없으면 nil.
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

return MatchService
