--!strict
--[[
	PULSE · ActionService (Server / ServerScriptService.PulseServer.ActionService)
	────────────────────────────────────────────────────────────────────────
	클라이언트의 ActionRequest(RemoteEvent) 한 건을 "형식 검사 → 허용 Action 확인 →
	payload 키 검사 → 속도 제한 → 서비스 호출" 순서로 검증하고 응답 표(ActionResponse)를
	돌려주는 3단계 서버 요청 분배기입니다. init.server는 받은 결과를 그대로 FireClient 합니다.

	3단계에서 바뀐 점
	  · 2단계까지 init.server 안에 있던 요청 검증·분배 코드를 이 모듈로 옮겨 Roblox 없이
	    단위 테스트(tests/energy_shield_test.luau)로 "비정상 원격 요청 차단"을 검증할 수 있게 했습니다.
	  · Shield 요청 처리: CombatService.requestShield → EnergyService.requestShield
	    (토큰 버킷 20/s · 생존 · 중복 실드 ALREADY_SHIELDED · 재사용 대기 ON_COOLDOWN ·
	     에너지 40 NOT_ENOUGH_ENERGY → 40 차감 + 실드 활성).
	  · 요청마다 허용된 payload 키만 받습니다. 예를 들어 Shield에 { energy = 999 } 같은
	    값을 끼워 넣으면 INVALID_PAYLOAD로 즉시 거부하고 에너지는 그대로 둡니다.

	4단계에서 바뀐 점 (무기 · 전투 · 점수)
	  · Fire: payload 허용 키는 direction 하나뿐입니다. damage · hitPlayer · charge · energy 같은
	    조작 필드가 하나라도 있으면 INVALID_PAYLOAD로 즉시 거부합니다(파싱조차 하지 않음).
	    실제 판정은 CombatService.requestFire가 서버 시각·서버 충전 기록·레이캐스트로 다시 계산합니다.
	  · ChargeStart / ChargeCancel: payload 없음. CHARGER 충전 시작·취소(서버가 시작 시각 기록).
	  · SwitchWeapon: payload 허용 키는 weaponId 하나. "BLASTER" | "RAPID" | "CHARGER"만 통과.
	  · 토큰 버킷은 Dash(무빙) · Shield(에너지) · Fire/ChargeStart/ChargeCancel/SwitchWeapon(전투)이
	    각자의 버킷으로 검사하고, Sprint는 MovementService.checkRateLimit을 씁니다.

	6단계 수정(v0.6.3)에서 바뀐 점 (로비 달리기 허용)
	  · 로비 자유 이동 단계(Idle/Waiting/Returning)에서도 달리기(Sprint)만 허용합니다.
	    init.server가 LobbySprintChecker를 연결하면, 참가자 검사에서 거부된 요청 중 Sprint는 로비 단계일 때만 통과합니다.
	    전투 액션(대시·실드·발사·무기 교체·충전)은 로비에서 계속 NOT_IN_MATCH로 차단합니다.
	    카운트다운·종료·결과 화면에서는 MovementService 이동 고정이 Sprint까지 막습니다(MOVE_LOCKED).

	원칙
	  · 클라이언트가 보낸 에너지·피해량·명중 여부를 믿지 않습니다. 여기서는 "의도"만 받고
	    모든 결과는 EnergyService · MovementService · CombatService가 서버에서 정합니다.
	  · 실패는 조용히 삼키지 않고 항상 Constants.Errors 코드로 돌려줍니다.
]]--

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.PulseShared.Constants)

local EnergyService = require(script.Parent.EnergyService)
local MovementService = require(script.Parent.MovementService)
local CombatService = require(script.Parent.CombatService)

local ActionService = {}

-- RequestState를 받았을 때 클라이언트로 현재 상태 스냅샷을 보내는 함수(init.server가 연결)
export type StateNotifier = (player: Player) -> ()

-- 5단계: 경기 진행 중 참가자만 행동 요청을 허용할지 검사하는 함수(init.server가 MatchService와 연결)
export type ParticipantChecker = (player: Player) -> boolean

-- 6.3: 로비 자유 이동 단계(Idle/Waiting/Returning)에서 달리기(Sprint)만 허용할지 검사하는 함수(init.server가 연결)
export type LobbySprintChecker = (player: Player) -> boolean

local stateNotifier: StateNotifier? = nil
local participantChecker: ParticipantChecker? = nil
local lobbySprintChecker: LobbySprintChecker? = nil

local KNOWN_ACTIONS: { [string]: boolean } = {
	[Constants.Actions.Dash] = true,
	[Constants.Actions.Sprint] = true,
	[Constants.Actions.Shield] = true,
	[Constants.Actions.Fire] = true,
	[Constants.Actions.SwitchWeapon] = true,
	[Constants.Actions.ChargeStart] = true,
	[Constants.Actions.ChargeCancel] = true,
}

-- 액션별로 허용하는 payload 키. 이 목록에 없는 키가 하나라도 있으면 INVALID_PAYLOAD로 거부합니다.
local ALLOWED_PAYLOAD_KEYS: { [string]: { [string]: boolean } } = {
	[Constants.Actions.Dash] = { direction = true },
	[Constants.Actions.Sprint] = { sprinting = true },
	[Constants.Actions.Shield] = {},
	-- 4단계: 클라이언트는 방향·무기 id만 보낼 수 있습니다(damage·charge·hitPlayer·energy 등은 거부)
	[Constants.Actions.Fire] = { direction = true },
	[Constants.Actions.SwitchWeapon] = { weaponId = true },
	[Constants.Actions.ChargeStart] = {},
	[Constants.Actions.ChargeCancel] = {},
}

-- ────────────────────────────────────────────────────────────────
-- 내부 도우미
-- ────────────────────────────────────────────────────────────────

-- payload 표에 허용되지 않은 키(에너지 조작 시도 등)가 있는지 검사합니다.
local function hasOnlyAllowedKeys(payload: { [any]: any }, allowed: { [string]: boolean }): boolean
	for key in pairs(payload) do
		if type(key) ~= "string" or allowed[key] ~= true then
			return false
		end
	end
	return true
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

-- ────────────────────────────────────────────────────────────────
-- 공개 API
-- ────────────────────────────────────────────────────────────────

function ActionService.init(): ()
	stateNotifier = nil
	participantChecker = nil
	lobbySprintChecker = nil
	print(
		"[PulseServer] ActionService 초기화 — ActionRequest 검증·분배 준비(Dash · Sprint · Shield · Fire · SwitchWeapon · ChargeStart · ChargeCancel · RequestState)"
	)
end

function ActionService.setStateNotifier(notifier: StateNotifier?): ()
	stateNotifier = notifier
end

-- 5단계: 경기 진행 중이면 참가자만 행동할 수 있게 검사하는 함수를 연결합니다(nil이면 검사 안 함).
function ActionService.setParticipantChecker(checker: ParticipantChecker?): ()
	participantChecker = checker
end

-- 6.3: 로비(Idle/Waiting/Returning)에서 달리기(Sprint) 허용 여부를 검사하는 함수를 연결합니다(nil이면 로비 Sprint도 차단).
function ActionService.setLobbySprintChecker(checker: LobbySprintChecker?): ()
	lobbySprintChecker = checker
end

-- 요청 1건을 처리하고 ActionResponse로 보낼 표를 돌려줍니다.
-- 반환 예: { ok = true, code = "ACCEPTED", action = "Shield", shieldRemaining = 3.5, ... }
function ActionService.handle(player: Player, request: any, atTime: number?): { [string]: any }
	-- 1) 형식 검사
	if type(request) ~= "table" or type(request.action) ~= "string" then
		return { ok = false, code = Constants.Errors.InvalidPayload }
	end
	local action = request.action :: string
	local payload = request.payload
	if payload ~= nil and type(payload) ~= "table" then
		return { ok = false, code = Constants.Errors.InvalidPayload, action = action }
	end

	-- 2) RequestState: 1단계부터 이어진 연결 확인 핸드셰이크(속도 제한 예외). 현재 상태 스냅샷을 돌려줍니다.
	if action == Constants.Actions.RequestState then
		local entry = EnergyService.ensure(player)
		local notifier = stateNotifier
		if notifier ~= nil then
			local ok, err = pcall(notifier, player)
			if not ok then
				warn("[PulseServer] ActionService 상태 알림 오류: " .. tostring(err))
			end
		end
		return {
			ok = true,
			code = Constants.Errors.Ok,
			action = action,
			energy = entry.Current,
			maxEnergy = entry.Max,
			weaponId = CombatService.getWeaponId(player),
		}
	end

	-- 3) 허용된 Action인지
	if not KNOWN_ACTIONS[action] then
		return { ok = false, code = Constants.Errors.UnknownAction, action = action }
	end

	-- 4) payload 키 검사 — 허용 목록에 없는 키(energy·damage·amount 등)가 있으면 거부
	local allowedKeys = ALLOWED_PAYLOAD_KEYS[action]
	if payload ~= nil and allowedKeys ~= nil then
		if not hasOnlyAllowedKeys(payload :: { [any]: any }, allowedKeys) then
			return { ok = false, code = Constants.Errors.InvalidPayload, action = action }
		end
	end

	-- 4-1) 5단계: 경기 진행 중에는 참가자만 행동 요청을 보낼 수 있습니다(관전자 차단).
	--      6.3: 로비 자유 이동 단계에서는 달리기(Sprint)만 따로 허용하고, 전투 액션은 계속 NOT_IN_MATCH로 차단합니다.
	local checker = participantChecker
	if checker ~= nil then
		local allowed = checker(player)
		if not allowed then
			local lobbySprintAllowed = false
			if action == Constants.Actions.Sprint and lobbySprintChecker ~= nil then
				lobbySprintAllowed = lobbySprintChecker(player) == true
			end
			if not lobbySprintAllowed then
				return { ok = false, code = Constants.Errors.NotInMatch, action = action }
			end
		end
	end

	-- 5) 요청 속도 제한 — Dash·Shield·전투(Fire 등)는 각 서비스 내부 버킷에서 셉니다.
	--    여기서는 Sprint만 MovementService 토큰 버킷으로 검사합니다.
	if action == Constants.Actions.Sprint then
		if not MovementService.checkRateLimit(player, atTime) then
			return { ok = false, code = Constants.Errors.RateLimited, action = action }
		end
	end

	-- 6) 대시
	if action == Constants.Actions.Dash then
		local direction, directionOk = readDirection(payload)
		if not directionOk then
			return { ok = false, code = Constants.Errors.InvalidDirection, action = action }
		end
		local ok, code, info = MovementService.requestDash(player, direction, atTime)
		return {
			ok = ok,
			code = code,
			action = action,
			distance = if info ~= nil then info.distance else nil,
			dashCooldownRemaining = MovementService.getDashCooldownRemaining(player, atTime),
		}
	end

	-- 7) 달리기 (Shift 누름/뗌)
	if action == Constants.Actions.Sprint then
		local sprinting = if payload ~= nil then payload.sprinting else nil
		if type(sprinting) ~= "boolean" then
			return { ok = false, code = Constants.Errors.InvalidPayload, action = action }
		end
		local ok, code = MovementService.setSprint(player, sprinting, atTime)
		return { ok = ok, code = code, action = action }
	end

	-- 8) 실드 (3단계) — payload는 비어 있어야 합니다(비어 있지 않으면 위 4)에서 이미 거부).
	if action == Constants.Actions.Shield then
		local ok, code = CombatService.requestShield(player, atTime)
		return {
			ok = ok,
			code = code,
			action = action,
			shieldActive = EnergyService.isShieldActive(player, atTime),
			shieldRemaining = EnergyService.getShieldRemaining(player, atTime),
			shieldCooldownRemaining = EnergyService.getShieldCooldownRemaining(player, atTime),
		}
	end

	-- 9) Fire (4단계) — 클라이언트는 direction만 보낼 수 있습니다(그 외 키는 4)에서 이미 거부).
	if action == Constants.Actions.Fire then
		local direction: any = nil
		if payload ~= nil then
			local directionTable, directionOk = readDirection(payload)
			if not directionOk then
				return { ok = false, code = Constants.Errors.InvalidDirection, action = action }
			end
			direction = directionTable
		end
		local ok, code, info = CombatService.requestFire(player, direction, atTime)
		local response: { [string]: any } = {
			ok = ok,
			code = code,
			action = action,
			weaponId = CombatService.getWeaponId(player),
			energy = EnergyService.getCurrent(player),
			cooldownRemaining = CombatService.getCooldownRemaining(player, atTime),
		}
		if info ~= nil then
			response.hit = info.hit
			response.blocked = info.blocked
			response.killed = info.killed
			response.damage = info.damage
			response.targetUserId = info.targetUserId
			response.chargeRatio = info.chargeRatio
			response.chargeStage = info.chargeStage
			response.distance = info.distance
			response.direction = info.direction
		end
		return response
	end

	-- 10) ChargeStart / ChargeCancel (4단계 — CHARGER 충전 · payload 없음)
	if action == Constants.Actions.ChargeStart then
		local ok, code = CombatService.requestChargeStart(player, atTime)
		return {
			ok = ok,
			code = code,
			action = action,
			weaponId = CombatService.getWeaponId(player),
			charging = CombatService.isCharging(player),
			chargeRatio = CombatService.getChargeRatio(player, atTime),
		}
	end
	if action == Constants.Actions.ChargeCancel then
		local ok, code = CombatService.requestChargeCancel(player, atTime)
		return {
			ok = ok,
			code = code,
			action = action,
			charging = CombatService.isCharging(player),
		}
	end

	-- 11) SwitchWeapon (4단계 — payload.weaponId만 허용)
	if action == Constants.Actions.SwitchWeapon then
		local weaponId: any = nil
		if payload ~= nil then
			weaponId = payload.weaponId
		end
		local ok, code = CombatService.requestSwitchWeapon(player, weaponId, atTime)
		return {
			ok = ok,
			code = code,
			action = action,
			weaponId = CombatService.getWeaponId(player),
			charging = CombatService.isCharging(player),
		}
	end

	return { ok = false, code = Constants.Errors.UnknownAction, action = action }
end

return ActionService
