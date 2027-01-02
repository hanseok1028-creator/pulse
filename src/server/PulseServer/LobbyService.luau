--!strict
--[[
	PULSE · LobbyService (Server / ServerScriptService.PulseServer.LobbyService)
	────────────────────────────────────────────────────────────────────────
	5단계: 클라이언트의 로비 요청(LobbyRequest RemoteFunction) 1건을 검증하고
	MatchService로 넘기는 서버 요청 처리기입니다.

	요청 형식 (모두 서버가 검증 — 클라이언트는 매치 상태를 직접 바꿀 수 없습니다)
	    { action = "SelectMode", payload = { modeId = "FFA"|"Duel"|"Duo"|"Practice" } }
	    { action = "Play",       payload = { modeId = 모드 id (선택) } }   -- 참가/준비. 인원 충족 시 서버가 자동 카운트다운
	    { action = "Leave",      payload = 없음 }                           -- 참가 취소
	    { action = "ReturnToLobby", payload = 없음 }                        -- 결과 화면 → 로비 복귀
	    { action = "NextMatch",  payload = 없음 }                           -- 결과 화면 → 다음 경기 참가
	응답: { ok: boolean, code: string, action: string, modeId: string? }

	보안 검증
	  · 요청 표에 action·payload·clientTime 외의 키(team·score 등)가 있으면 INVALID_PAYLOAD로 거부합니다.
	  · action별 payload 허용 키만 받습니다. team·score·points·kills 같은 필드는 즉시 거부합니다.
	  · 모드 id는 문자열이어야 하고 Config.Modes에 있는 허용된 모드만 통과합니다(없으면 INVALID_MODE).
	  · clientTime은 유한한 수(숫자·NaN/Inf 아님)만 허용합니다.
	  · 상태 전이(대기/카운트다운/진행/결과)에 맞지 않는 요청은 MatchService가 거부 코드로 돌려줍니다.
]]--

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)

local MatchService = require(script.Parent.MatchService)

local LobbyService = {}

local ALLOWED_REQUEST_KEYS: { [string]: boolean } = {
	action = true,
	payload = true,
	clientTime = true,
}

-- action별로 허용하는 payload 키 (이 목록에 없는 키가 하나라도 있으면 INVALID_PAYLOAD)
local ALLOWED_PAYLOAD_KEYS: { [string]: { [string]: boolean } } = {
	[Constants.LobbyActions.SelectMode] = { modeId = true },
	[Constants.LobbyActions.Play] = { modeId = true },
	[Constants.LobbyActions.Leave] = {},
	[Constants.LobbyActions.ReturnToLobby] = {},
	[Constants.LobbyActions.NextMatch] = {},
}

local KNOWN_ACTIONS: { [string]: boolean } = {
	[Constants.LobbyActions.SelectMode] = true,
	[Constants.LobbyActions.Play] = true,
	[Constants.LobbyActions.Leave] = true,
	[Constants.LobbyActions.ReturnToLobby] = true,
	[Constants.LobbyActions.NextMatch] = true,
}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function hasOnlyAllowedKeys(tbl: { [any]: any }, allowed: { [string]: boolean }): boolean
	for key in pairs(tbl) do
		if type(key) ~= "string" or allowed[key] ~= true then
			return false
		end
	end
	return true
end

local function respond(action: string, ok: boolean, code: string): { [string]: any }
	return {
		ok = ok,
		code = code,
		action = action,
		modeId = MatchService.getModeId(),
	}
end

function LobbyService.init(): ()
	print(
		"[PulseServer] LobbyService 초기화 — 로비 요청 검증 준비(SelectMode · Play · Leave · ReturnToLobby · NextMatch · 허용 모드 "
			.. tostring(#Config.ModeOrder)
			.. "종)"
	)
end

-- 요청 1건을 검증해 처리하고 응답 표를 돌려줍니다.
function LobbyService.handle(player: Player, request: any): { [string]: any }
	-- 1) 형식 검사
	if type(request) ~= "table" or type(request.action) ~= "string" or #request.action == 0 then
		return { ok = false, code = Constants.Errors.InvalidPayload }
	end
	local action = request.action :: string

	-- 2) 요청 표에 허용되지 않은 키(team·score 등)가 있으면 거부
	if not hasOnlyAllowedKeys(request :: { [any]: any }, ALLOWED_REQUEST_KEYS) then
		return { ok = false, code = Constants.Errors.InvalidPayload, action = action }
	end
	if request.clientTime ~= nil and not isFiniteNumber(request.clientTime) then
		return { ok = false, code = Constants.Errors.InvalidPayload, action = action }
	end

	-- 3) 허용된 로비 요청인지
	if not KNOWN_ACTIONS[action] then
		return { ok = false, code = Constants.Errors.UnknownAction, action = action }
	end

	-- 4) payload 형식 · 허용 키 검사 (team·score 같은 조작 필드 거부)
	local payload = request.payload
	if payload ~= nil and type(payload) ~= "table" then
		return { ok = false, code = Constants.Errors.InvalidPayload, action = action }
	end
	local allowedKeys = ALLOWED_PAYLOAD_KEYS[action]
	if payload ~= nil and allowedKeys ~= nil and not hasOnlyAllowedKeys(payload :: { [any]: any }, allowedKeys) then
		return { ok = false, code = Constants.Errors.InvalidPayload, action = action }
	end

	-- 5) SelectMode — 허용된 모드만 선택
	if action == Constants.LobbyActions.SelectMode then
		local modeId: any = if payload ~= nil then payload.modeId else nil
		if type(modeId) ~= "string" or #modeId == 0 then
			return { ok = false, code = Constants.Errors.InvalidPayload, action = action }
		end
		if Config.getMode(modeId) == nil then
			return { ok = false, code = Constants.Errors.InvalidMode, action = action }
		end
		local ok, code = MatchService.setMode(modeId)
		return respond(action, ok, code)
	end

	-- 6) Play — (선택) 모드 선택 + 참가/준비. 인원이 차면 서버가 자동으로 카운트다운을 시작합니다.
	if action == Constants.LobbyActions.Play then
		local modeId: any = if payload ~= nil then payload.modeId else nil
		if modeId ~= nil then
			if type(modeId) ~= "string" or #modeId == 0 then
				return { ok = false, code = Constants.Errors.InvalidPayload, action = action }
			end
			if Config.getMode(modeId) == nil then
				return { ok = false, code = Constants.Errors.InvalidMode, action = action }
			end
			if modeId ~= MatchService.getModeId() then
				local modeOk, modeCode = MatchService.setMode(modeId)
				if not modeOk then
					return respond(action, false, modeCode)
				end
			end
		end
		local ok, code = MatchService.joinLobby(player)
		return respond(action, ok, code)
	end

	-- 7) Leave — 대기열에서 나가기
	if action == Constants.LobbyActions.Leave then
		local ok, code = MatchService.leaveLobby(player)
		return respond(action, ok, code)
	end

	-- 8) ReturnToLobby / NextMatch — 결과 화면에서만
	if action == Constants.LobbyActions.ReturnToLobby then
		local ok, code = MatchService.requestReturnToLobby(player)
		return respond(action, ok, code)
	end
	if action == Constants.LobbyActions.NextMatch then
		local ok, code = MatchService.requestNextMatch(player)
		return respond(action, ok, code)
	end

	return { ok = false, code = Constants.Errors.UnknownAction, action = action }
end

return LobbyService
