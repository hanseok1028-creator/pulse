--[[
	PULSE · 6단계 수정(v0.6.1-phase6) 검증 테스트
	────────────────────────────────────────────────────────────────────────
	run_fix_verify_test.py가 공용·서버·클라이언트 모듈과 스텁을 합쳐 실행합니다.

	검증 항목
	  [0] 버전 · 단계별 화면/입력 정책 · HUD 배치 계산 · 로비 데크/가드 설정
	  [1] 카메라: 매치 시작 추적(Custom · CameraSubject=Humanoid) · 리스폰 재연결 · 로비 비고정
	  [2] 로비 자유 이동·점프 · 전투 입력 차단 · 매치 전환/복귀 시 입력 전환
	  [3] 에너지 HUD 하단 중앙 배치 · PC/모바일 여러 화면 크기에서 터치 버튼·HUD 겹침 없음
	  [4] 이동 상태 문구·조작법 안내 제거(소스 스캔 + 실제 GUI 텍스트 검사)
]]

print("PULSE 6단계 수정(v0.6.1-phase6) 검증 테스트 시작")

local Config = __M.Config
local Constants = __M.Constants
local MapService = __M.MapService
local EnergyService = __M.EnergyService
local MovementService = __M.MovementService
local MatchService = __M.MatchService
local ScoreService = __M.ScoreService
local CombatService = __M.CombatService
local ActionService = __M.ActionService
local CameraController = __M.CameraController
local InputController = __M.InputController
local HudController = __M.HudController
local LobbyController = __M.LobbyController
local ResultController = __M.ResultController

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

local function checkApprox(name: string, actual: number, expected: number, eps: number?): ()
	local tolerance = if eps ~= nil then eps else 1e-4
	if math.abs(actual - expected) <= tolerance then
		passed += 1
		print("  [PASS] " .. name .. " ≈ " .. tostring(expected))
	else
		failed += 1
		table.insert(failures, name .. " (기대 " .. tostring(expected) .. ", 실제 " .. tostring(actual) .. ")")
		print("  [FAIL] " .. name .. " (기대 " .. tostring(expected) .. ", 실제 " .. tostring(actual) .. ")")
	end
end

-- ────────────────────────────── 공통 도우미 ──────────────────────────────

local EPS = 1e-4

local function rect(left: number, top: number, w: number, h: number): any
	return { left = left, top = top, right = left + w, bottom = top + h }
end

local function overlaps(a: any, b: any): boolean
	return a.left < b.right - EPS and b.left < a.right - EPS and a.top < b.bottom - EPS and b.top < a.bottom - EPS
end

-- ScreenGui(UIScale s) 바로 아래 자식의 화면 사각형 (scale 위치 + s 배율 offset/size)
local function screenRect(obj: any, s: number, viewportW: number, viewportH: number): any
	local ap = obj.AnchorPoint or Vector2.new(0, 0)
	local pos = obj.Position
	local size = obj.Size
	local w = size.X.Offset * s
	local h = size.Y.Offset * s
	local x = pos.X.Scale * viewportW + pos.X.Offset * s
	local y = pos.Y.Scale * viewportH + pos.Y.Offset * s
	return rect(x - ap.X * w, y - ap.Y * h, w, h)
end

local function computeScale(viewportW: number, viewportH: number, touchEnabled: boolean): number
	local baseScale = if touchEnabled then Config.UI.MobileScale else Config.UI.DesktopScale
	local factor = math.clamp(math.min(viewportW / 800, viewportH / 420), 0.9, 1.25)
	return baseScale * factor
end

local function fmtRect(r: any): string
	return string.format("[%.1f,%.1f ~ %.1f,%.1f]", r.left, r.top, r.right, r.bottom)
end

local function collectGui(gui: any, names: { string }, texts: { string }): ()
	local function walk(node: any)
		for _, child in ipairs(node._children or {}) do
			if type(child.Name) == "string" then
				table.insert(names, child.Name)
			end
			if type(child.Text) == "string" and #child.Text > 0 then
				table.insert(texts, child.Text)
			end
			walk(child)
		end
	end
	walk(gui)
end

local function hasBannedRuntimeText(texts: { string }, banned: { string }): string?
	for _, text in ipairs(texts) do
		for _, token in ipairs(banned) do
			if string.find(text, token, 1, true) ~= nil then
				return token .. " in [" .. text .. "]"
			end
		end
	end
	return nil
end

local function newCharacter(): (any, any)
	local character = Instance.new("Model")
	character.Name = "LocalCharacter"
	local humanoid = Instance.new("Humanoid")
	humanoid.Parent = character
	return character, humanoid
end

local function makePlayer(userId: number, name: string, character: any): any
	local player: any = {
		UserId = userId,
		Name = name,
		DisplayName = name,
		_attributes = {},
		Character = character,
	}
	function player:GetAttribute(key: string): any
		return rawget(self, "_attributes")[key]
	end
	function player:SetAttribute(key: string, value: any): ()
		rawget(self, "_attributes")[key] = value
	end
	return player
end

-- ────────────────────────────── 서버 서비스 초기화 ──────────────────────────────

MapService.init()
EnergyService.init()
MovementService.init()
MatchService.init()
ScoreService.init()
CombatService.init()
ActionService.init()
EnergyService.setNotifier(nil)
MovementService.setNotifier(nil)

MatchService.setPositionProvider(function(_player: any): any
	return Vector3.new(0, 3, 0)
end)
MatchService.setMatchStartHook(function()
	MovementService.setMoveLocked(false)
end)
MatchService.setMatchEndedHook(function(_reason: string)
	MovementService.setMoveLocked(true)
end)
MatchService.setLobbyHook(function()
	MovementService.setMoveLocked(false)
end)

local observedPhases: { string } = {}
MatchService.onChanged(function(state: any)
	table.insert(observedPhases, state.Phase)
end)

-- ════════════════════════════════════════════════════════════════
-- [0] 버전 · 단계별 정책 · HUD 배치 계산 · 로비 데크/가드
-- ════════════════════════════════════════════════════════════════
print("[0] 버전 · 단계별 화면/입력 정책 · HUD 배치 계산 · 로비 데크/가드")

check("Config.Version = 0.6.1-phase6", Config.Version == "0.6.1-phase6", Config.Version)
check("Constants.Version = Config.Version (0.6.1-phase6)", Constants.Version == Config.Version and Constants.Version == "0.6.1-phase6", Constants.Version)
check("Phase는 6 유지", Config.Phase == 6, Config.Phase)
local configOk, configIssues = Config.validate()
check("Config.validate() 통과 (문제 0)", configOk == true and #configIssues == 0, #configIssues)

for _, phase in { "Idle", "Waiting", "Returning" } do
	local policy = Config.getPhaseUiPolicy(phase)
	check(
		"정책 " .. phase .. ": 로비 표시 · HUD 숨김 · 이동만 허용(전투 차단)",
		policy.LobbyVisible == true
			and policy.HudVisible == false
			and policy.InputVisible == true
			and policy.MovementEnabled == true
			and policy.CombatEnabled == false
			and policy.CameraFollow == true
	)
end
for _, phase in { "Starting", "Countdown" } do
	local policy = Config.getPhaseUiPolicy(phase)
	check(
		"정책 " .. phase .. ": HUD 표시 · 입력 잠금(전투 버튼은 표시 유지)",
		policy.LobbyVisible == false
			and policy.HudVisible == true
			and policy.InputVisible == true
			and policy.MovementEnabled == false
			and policy.CombatEnabled == true
			and policy.CameraFollow == true
	)
end
do
	local policy = Config.getPhaseUiPolicy("InProgress")
	check(
		"정책 InProgress: HUD · 이동·전투 입력 모두 허용",
		policy.LobbyVisible == false
			and policy.HudVisible == true
			and policy.InputVisible == true
			and policy.MovementEnabled == true
			and policy.CombatEnabled == true
			and policy.CameraFollow == true
	)
	for _, phase in { "Ended", "Result" } do
		local endPolicy = Config.getPhaseUiPolicy(phase)
		check(
			"정책 " .. phase .. ": 결과 화면 · 입력 차단",
			endPolicy.LobbyVisible == false
				and endPolicy.HudVisible == false
				and endPolicy.InputVisible == false
				and endPolicy.MovementEnabled == false
				and endPolicy.CombatEnabled == false
				and endPolicy.CameraFollow == true
		)
	end
end

do
	local mobile800 = Config.computeEnergyHudLayout(800, 420, true, 1.0)
	check(
		"HUD 배치 800×420 모바일: 하단 중앙 · 폭 272 · 아래 여백 16",
		mobile800.Placement == "BottomCenter" and math.abs(mobile800.Width - 272) < 1e-4 and mobile800.BottomOffset == 16,
		tostring(mobile800.Width) .. "/" .. tostring(mobile800.Placement)
	)
	local desktop = Config.computeEnergyHudLayout(1280, 720, false, 1.125)
	check(
		"HUD 배치 1280×720 PC: 하단 중앙 · 기본 폭 300 · 아래 여백 16",
		desktop.Placement == "BottomCenter" and desktop.Width == 300 and desktop.BottomOffset == 16,
		tostring(desktop.Width)
	)
	local portrait = Config.computeEnergyHudLayout(390, 844, true, 0.9)
	check(
		"HUD 배치 390×844 세로: 터치 버튼 줄 위로 올림 · 폭 300 · 아래 여백 184",
		portrait.Placement == "BottomCenterAboveControls" and portrait.Width == 300 and portrait.BottomOffset == 184,
		tostring(portrait.Width) .. "/" .. tostring(portrait.BottomOffset)
	)
	local landscape844 = Config.computeEnergyHudLayout(844, 390, true, computeScale(844, 390, true))
	check("HUD 배치 844×390 모바일: 하단 중앙 · 겹침 없는 폭", landscape844.Placement == "BottomCenter" and landscape844.Width <= 300 and landscape844.Width > 0)
end

do
	local lobby = Config.Lobby
	local guardCount = 0
	local deckFound = false
	local maxGuardTop = -math.huge
	local minZ = math.huge
	local maxZ = -math.huge
	for _, part in lobby.StageParts do
		if part.Role == "Guard" then
			guardCount += 1
			maxGuardTop = math.max(maxGuardTop, part.Position.Y + part.Size.Y / 2)
		end
		if part.Name == "LobbyStage_Deck" then
			deckFound = part.Role == "Platform" and part.Shape == "Block"
			check("로비 데크가 무대 원판(지름 24)보다 넓음 (40×36)", part.Size.X >= 24 and part.Size.Z >= 24 and part.Size.X > 24 and part.Size.Z > 24)
			check("로비 데크 윗면이 무대 윗면(Y=5)과 같음", math.abs((part.Position.Y + part.Size.Y / 2) - lobby.Center.Y) < 1e-4)
		end
		minZ = math.min(minZ, part.Position.Z)
		maxZ = math.max(maxZ, part.Position.Z)
	end
	check("로비 경계 가드 4면(Guard) · Config.LobbyStageRoles에 Guard 포함", guardCount == 4 and table.find(Config.LobbyStageRoles, "Guard") ~= nil, guardCount)
	check("로비 데크(Platform · Block) 존재", deckFound == true)
	local jumpApex = lobby.Center.Y + (Config.Movement.JumpPower * Config.Movement.JumpPower) / (2 * 196.2)
	check(
		"경계 가드 꼭대기가 최대 점프 높이보다 높음(넘어갈 수 없음)",
		maxGuardTop > jumpApex,
		string.format("guardTop %.2f vs apex %.2f", maxGuardTop, jumpApex)
	)
	check("로비 무대·데크·가드가 모두 GRID 경기장 밖(북쪽)", maxZ < -Config.Maps.GRID.Size.Z / 2 and minZ < maxZ, string.format("z %.1f..%.1f", minZ, maxZ))
	-- 데크·가드 배치 범위: 원판 주변과 겹치지 않고 데크 남쪽 끝을 앞 가드가 막음
	local frontGuard = nil
	for _, part in lobby.StageParts do
		if part.Name == "LobbyStage_GuardFront" then
			frontGuard = part
		end
	end
	check("앞쪽 가드가 데크 남쪽 가장자리(GRID 방향)를 막음", frontGuard ~= nil and math.abs((frontGuard.Position.Z + frontGuard.Size.Z / 2) - (-111.5)) < 1e-3, frontGuard ~= nil and tostring(frontGuard.Position.Z) or "nil")
end

-- ════════════════════════════════════════════════════════════════
-- [1] 카메라 — 매치 시작 추적 · 리스폰 재연결 · 로비 전환
-- ════════════════════════════════════════════════════════════════
print("[1] 카메라 — 매치 시작 추적 · 리스폰 재연결 · 로비 비고정")

local camera = __workspace.CurrentCamera
local charA, humA = newCharacter()
__localPlayer.Character = charA

-- 이전에 Scriptable 카메라가 남아 있던 상황을 가정
camera.CameraType = Enum.CameraType.Scriptable
camera.CameraSubject = nil
CameraController.destroy()
CameraController.bind(__localPlayer)
check("bind 직후: CameraType Custom · CameraSubject = 현재 캐릭터 Humanoid", camera.CameraType == Enum.CameraType.Custom and camera.CameraSubject == humA and CameraController.getSubject() == humA and CameraController.getCharacter() == charA)
check("bind가 CharacterAdded에 연결됨", CameraController.isBound() == true)

LobbyController.init({
	sendLobbyRequest = function()
		return { ok = true, code = "OK" }
	end,
	onButtonClick = function() end,
})
LobbyController.setVisible(true)
check("로비 표시 중에도 카메라는 플레이어 추적 유지(고정 스크립트 카메라 없음)", camera.CameraType == Enum.CameraType.Custom and camera.CameraSubject == humA)
LobbyController.updateState({
	Phase = "Waiting",
	ModeId = "Duel",
	PlayerCount = 1,
	MinPlayers = 2,
	MaxPlayers = 2,
	Participants = { __localPlayer.UserId },
	Scoreboard = {},
}, __localPlayer.UserId)
check("로비 상태 갱신 뒤에도 카메라 유지", camera.CameraType == Enum.CameraType.Custom and camera.CameraSubject == humA)
LobbyController.setVisible(false)
check("로비 숨김 뒤에도 카메라 유지(Custom)", camera.CameraType == Enum.CameraType.Custom and camera.CameraSubject == humA)

-- 매치 시작 전환: 단계 정책 + ensureFollow
camera.CameraType = Enum.CameraType.Scriptable
CameraController.ensureFollow()
check("매치 시작 시 ensureFollow → Custom · 플레이어 Humanoid 추적", camera.CameraType == Enum.CameraType.Custom and camera.CameraSubject == humA)

-- 리스폰(서버 LoadCharacter): 새 캐릭터·새 Humanoid로 재연결
local charB, humB = newCharacter()
__localPlayer.Character = charB
__fireSignal(__localPlayer, "CharacterAdded", charB)
check("리스폰(CharacterAdded) 후 새 Humanoid로 CameraSubject 재연결", camera.CameraSubject == humB and CameraController.getSubject() == humB and CameraController.getCharacter() == charB)
check("리스폰 후 CameraType Custom 유지 · 이전 Humanoid 참조 정리", camera.CameraType == Enum.CameraType.Custom and CameraController.getSubject() ~= humA)

camera.CameraType = Enum.CameraType.Scriptable
camera.CameraSubject = humA
CameraController.ensureFollow()
check("뒤늦게 Scriptable로 덮여도 다음 전환에서 Custom·현재 Humanoid로 복구", camera.CameraType == Enum.CameraType.Custom and camera.CameraSubject == humB)

-- ════════════════════════════════════════════════════════════════
-- [2] 로비 자유 이동 · 점프 · 전투 차단 · 매치 전환/복귀
-- ════════════════════════════════════════════════════════════════
print("[2] 로비 자유 이동 · 점프 · 매치 전환/복귀 입력 전환")

__workspace.CurrentCamera.ViewportSize = Vector2.new(800, 420)
__userInputService.TouchEnabled = true
camera.CameraType = "Custom"
camera.CameraSubject = humB
camera.CFrame = CFrame.new(0, 0, 0)

local sendLog: { any } = {}
local function sendAction(action: string, payload: any): ()
	table.insert(sendLog, { action = action, payload = payload })
end

local function applyClientPolicy(phase: string): any
	local policy = Config.getPhaseUiPolicy(phase)
	HudController.setVisible(policy.HudVisible)
	InputController.setVisible(policy.InputVisible)
	InputController.setCombatEnabled(policy.CombatEnabled)
	InputController.setLobbyLayout(policy.LobbyVisible)
	InputController.setEnabled(policy.MovementEnabled)
	if policy.CameraFollow then
		CameraController.ensureFollow()
	end
	return policy
end

HudController.destroy()
HudController.init()
InputController.destroy()
InputController.init({ sendAction = sendAction })
local touchGui = __playerGui:FindFirstChild("PulseTouchControls")
check("모바일 터치 GUI 생성", touchGui ~= nil)
local joystickBase = touchGui:FindFirstChild("JoystickBase")
local jumpButton = touchGui:FindFirstChild("JumpButton")
local dashButton = touchGui:FindFirstChild("DashButton")
local shieldButton = touchGui:FindFirstChild("ShieldButton")
local fireButton = touchGui:FindFirstChild("FireButton")
check("조이스틱·점프·대시·실드·공격 버튼 존재", joystickBase ~= nil and jumpButton ~= nil and dashButton ~= nil and shieldButton ~= nil and fireButton ~= nil)

applyClientPolicy("Idle")
check("로비(Idle): 터치 GUI 표시 · 이동 입력 켜짐 · 전투 입력 꺼짐", InputController.isEnabled() == true and InputController.isCombatEnabled() == false and touchGui.Enabled == true and InputController.isVisible() == true)
check("로비: 조이스틱·점프 버튼 보임", joystickBase.Visible == true and jumpButton.Visible == true)
local chipsHidden = true
for _, weaponId in Config.WeaponOrder do
	local chip = touchGui:FindFirstChild("WeaponChip_" .. weaponId)
	if chip ~= nil and chip.Visible ~= false then
		chipsHidden = false
	end
end
check("로비: 대시·실드·공격 버튼과 무기 칩 숨김", dashButton.Visible == false and shieldButton.Visible == false and fireButton.Visible == false and chipsHidden == true)

joystickBase.AbsolutePosition = Vector2.new(50, 300)
joystickBase.AbsoluteSize = Vector2.new(112, 112)
local function joystickPress(dy: number): any
	local input = { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(106, 356 + dy, 0) }
	__fireSignal(joystickBase, "InputBegan", input)
	__runRender(0.016)
	return input
end
local function joystickRelease(input: any): ()
	__fireSignal(__userInputService, "TouchEnded", input)
	__runRender(0.016)
end

humB.lastMove = nil
local press1 = joystickPress(-60)
check("로비에서 조이스틱 → Humanoid:Move 호출(앞쪽 -Z)", humB.lastMove ~= nil and humB.lastMove.Magnitude > 0.5 and humB.lastMove.Z < -0.5, humB.lastMove)
joystickRelease(press1)

humB.Jump = false
__fireSignal(jumpButton, "InputBegan", { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(0, 0, 0) })
check("로비에서 점프 버튼 → Humanoid.Jump = true", humB.Jump == true)

sendLog = {}
InputController.onFirePressed()
local dashReq = InputController.requestDash()
local shieldReq = InputController.requestShield()
local switchReq = InputController.requestSwitchWeapon("RAPID")
check("로비: 공격·대시·실드·무기 교체 요청이 전송되지 않음(전투 입력 차단)", #sendLog == 0 and dashReq == false and shieldReq == false and switchReq == false, #sendLog)

ActionService.init()
ActionService.setParticipantChecker(function(player: any): boolean
	return MatchService.getPhase() == Constants.MatchPhase.InProgress and MatchService.isParticipant(player)
end)
check("서버: 로비에서 매치 상태는 Idle · 이동 잠금 없음", MatchService.getPhase() == Constants.MatchPhase.Idle and MatchService.isMovementLocked() == false and MovementService.isMoveLocked() == false)
local fireResp = ActionService.handle(__localPlayer, { action = Constants.Actions.Fire, payload = { direction = { X = 0, Y = 0, Z = -1 } } })
local dashResp = ActionService.handle(__localPlayer, { action = Constants.Actions.Dash, payload = { direction = { X = 0, Y = 0, Z = -1 } } })
local shieldResp = ActionService.handle(__localPlayer, { action = Constants.Actions.Shield })
check(
	"서버: 로비 공격·대시·실드 요청은 NOT_IN_MATCH로 차단",
	fireResp.ok == false and fireResp.code == Constants.Errors.NotInMatch and dashResp.ok == false and dashResp.code == Constants.Errors.NotInMatch and shieldResp.ok == false and shieldResp.code == Constants.Errors.NotInMatch,
	tostring(fireResp.code) .. "/" .. tostring(dashResp.code) .. "/" .. tostring(shieldResp.code)
)

-- 1) 로비(Waiting)에서 이동해도 매치가 시작되지 않음
MatchService.setMode("Duel")
observedPhases = {}
local joined, joinedCode = MatchService.joinLobby(__localPlayer)
check("Duel 1명 참가 → Waiting (인원 부족)", joined == true and MatchService.getPhase() == Constants.MatchPhase.Waiting and joinedCode == Constants.Errors.Ok, tostring(MatchService.getPhase()))
check("Waiting: 서버 이동 잠금 없음 · 정책은 로비 자유 이동", MatchService.isMovementLocked() == false and MovementService.isMoveLocked() == false and Config.getPhaseUiPolicy("Waiting").MovementEnabled == true)
applyClientPolicy("Waiting")
humB.lastMove = nil
local press2 = joystickPress(-60)
check("Waiting 로비에서도 조이스틱 이동 유지", humB.lastMove ~= nil and humB.lastMove.Magnitude > 0.5)
joystickRelease(press2)
humB.Jump = false
__fireSignal(jumpButton, "InputBegan", { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(0, 0, 0) })
check("Waiting 로비에서도 점프 유지", humB.Jump == true)
MatchService.tick(0.05)
MatchService.tick(0.05)
check("로비에서 이동·점프해도 매치가 자동 시작되지 않음(계속 Waiting)", MatchService.getPhase() == Constants.MatchPhase.Waiting)

-- 2) 매치 시작(Countdown) → InProgress
local oppChar, oppHum = newCharacter()
local opponent = makePlayer(9001, "Opponent", oppChar)
local joined2 = MatchService.joinLobby(opponent)
check("2명 충족 → Countdown 시작", joined2 == true and MatchService.getPhase() == Constants.MatchPhase.Countdown, tostring(MatchService.getPhase()))
check("Countdown: 서버 이동 고정 · 정책은 입력 잠금", MatchService.isMovementLocked() == true and Config.getPhaseUiPolicy("Countdown").MovementEnabled == false)
applyClientPolicy("Countdown")
check("Countdown 클라이언트: 입력 잠금(조이스틱 비활성) · HUD 표시 · 전투 버튼은 보임", InputController.isEnabled() == false and HudController.getGui() ~= nil and HudController.getGui().Enabled == true and dashButton.Visible == true and fireButton.Visible == true)
humB.Jump = false
humB.lastMove = nil
__fireSignal(jumpButton, "InputBegan", { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(0, 0, 0) })
__runRender(0.016)
check("Countdown: 점프·이동 입력 잠김", humB.Jump == false and humB.lastMove == nil)

MatchService.tick(Config.Match.CountdownSeconds + 0.01)
check("카운트다운 종료 → InProgress · 서버 이동 고정 해제", MatchService.getPhase() == Constants.MatchPhase.InProgress and MatchService.isMovementLocked() == false and MovementService.isMoveLocked() == false)
applyClientPolicy("InProgress")
check("InProgress 클라이언트: 이동·전투 입력 모두 켜짐 · 터치 배치 원래 자리", InputController.isEnabled() == true and InputController.isCombatEnabled() == true and InputController.isLobbyLayout() == false and dashButton.Visible == true and shieldButton.Visible == true and fireButton.Visible == true)
humB.lastMove = nil
local press3 = joystickPress(-60)
check("InProgress: 조이스틱 이동 정상", humB.lastMove ~= nil and humB.lastMove.Magnitude > 0.5)
joystickRelease(press3)
check("InProgress: 카메라는 플레이어 추적 유지", camera.CameraType == Enum.CameraType.Custom and camera.CameraSubject == humB)
sendLog = {}
local dashInMatch = InputController.requestDash()
check("InProgress: 대시 요청 전송 허용", dashInMatch == true and #sendLog == 1 and sendLog[1].action == Constants.Actions.Dash)

-- 3) 경기 종료 → 결과 화면 입력 차단
local endOk = MatchService.endMatch("Manual")
check("경기 종료 → Ended · 이동 고정", endOk == true and MatchService.getPhase() == Constants.MatchPhase.Ended and MatchService.isMovementLocked() == true and MovementService.isMoveLocked() == true)
applyClientPolicy("Ended")
check("Ended: 입력 꺼짐 · 터치 GUI 숨김", InputController.isEnabled() == false and InputController.isVisible() == false and touchGui.Enabled == false)
MatchService.tick(0.01)
check("Ended → Result", MatchService.getPhase() == Constants.MatchPhase.Result)
applyClientPolicy("Result")
check("Result: 입력 꺼짐 · 터치 GUI 숨김 유지", InputController.isEnabled() == false and InputController.isVisible() == false and touchGui.Enabled == false)
humB.Jump = false
humB.lastMove = nil
__fireSignal(joystickBase, "InputBegan", { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(106, 296, 0) })
__fireSignal(jumpButton, "InputBegan", { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(0, 0, 0) })
__runRender(0.016)
check("Result: 조이스틱·점프 입력이 캐릭터에 전달되지 않음", humB.Jump == false and humB.lastMove == nil)

-- 4) 로비 복귀 → 다시 자유 이동
check("로비 복귀 1번째(대기)", MatchService.requestReturnToLobby(__localPlayer) == true)
check("로비 복귀 2번째 → 모든 참가자 복귀 완료", MatchService.requestReturnToLobby(opponent) == true and MatchService.getPhase() == Constants.MatchPhase.Idle, tostring(MatchService.getPhase()))
check("복귀 과정에 Returning 단계 포함", table.find(observedPhases, "Returning") ~= nil)
check("로비 복귀 후 서버 이동 잠금 해제", MatchService.isMovementLocked() == false and MovementService.isMoveLocked() == false)
applyClientPolicy("Idle")
check("로비 복귀 클라이언트: 이동 입력 켜짐 · 전투 입력 꺼짐 · 터치 GUI 표시", InputController.isEnabled() == true and InputController.isCombatEnabled() == false and touchGui.Enabled == true and InputController.isVisible() == true)
humB.lastMove = nil
local press4 = joystickPress(-60)
check("로비 복귀 후 조이스틱 이동 가능", humB.lastMove ~= nil and humB.lastMove.Magnitude > 0.5)
joystickRelease(press4)
humB.Jump = false
__fireSignal(jumpButton, "InputBegan", { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(0, 0, 0) })
check("로비 복귀 후 점프 가능", humB.Jump == true)

-- ════════════════════════════════════════════════════════════════
-- [3] 에너지 HUD 하단 중앙 · 겹침 없음
-- ════════════════════════════════════════════════════════════════
print("[3] 에너지 HUD 하단 중앙 배치 · 터치 버튼·HUD 겹침 없음")

local function freshClientUi(viewportW: number, viewportH: number, touchEnabled: boolean): any
	__workspace.CurrentCamera.ViewportSize = Vector2.new(viewportW, viewportH)
	__userInputService.TouchEnabled = touchEnabled
	HudController.destroy()
	InputController.destroy()
	InputController.init({ sendAction = function() end })
	HudController.init()
	return __playerGui:FindFirstChild("PulseHud"), __playerGui:FindFirstChild("PulseTouchControls")
end

local function hudBlockRect(W: number, H: number, s: number): any
	local layout = Config.computeEnergyHudLayout(W, H, true, s)
	local blockHeight = (Config.UI.EnergyBarHeight + 6) + 104 + 22
	local width = layout.Width * s
	local height = blockHeight * s
	return rect(W / 2 - width / 2, H - layout.BottomOffset * s - height, width, height), layout
end

-- 3-1) 800×420 모바일 기준 상세 확인
do
	local hudGui, tGui = freshClientUi(800, 420, true)
	local s = computeScale(800, 420, true)
	check("800×420 모바일 HUD UIScale 1.0", math.abs(hudGui:FindFirstChild("UIScale").Scale - s) < 1e-6, hudGui:FindFirstChild("UIScale").Scale)
	local holder = hudGui:FindFirstChild("EnergyBarHolder")
	check("EnergyBarHolder 존재", holder ~= nil)
	check("EnergyBarHolder AnchorPoint = (0.5, 1) (하단 중앙 앵커)", holder.AnchorPoint.X == 0.5 and holder.AnchorPoint.Y == 1)
	check("EnergyBarHolder Position = (0.5, 0, 1, -16) (화면 맨 아래 중앙)", holder.Position.X.Scale == 0.5 and holder.Position.Y.Scale == 1 and holder.Position.Y.Offset == -16, tostring(holder.Position.Y.Offset))
	check("EnergyBarHolder 폭 272 (하단 터치 버튼 사이 안전 폭)", holder.Size.X.Offset == 272, holder.Size.X.Offset)
	check("EnergyLabel · EnergyBarBackground · EnergyBarFill 유지", holder:FindFirstChild("EnergyLabel", true) ~= nil and holder:FindFirstChild("EnergyBarBackground", true) ~= nil and holder:FindFirstChild("EnergyBarFill", true) ~= nil)

	HudController.setEnergy(40, 100)
	for _ = 1, 30 do
		__runRender(0.05)
	end
	local energyText = holder:FindFirstChild("EnergyLabel", true).Text
	check("에너지 수치 실시간 반영 유지 (40 / 100)", HudController.getDisplayedEnergy() > 39.5 and HudController.getDisplayedEnergy() < 40.5 and string.find(energyText, "40", 1, true) ~= nil, energyText)

	HudController.setDashStatus(0, true)
	HudController.setShieldStatus(false, 0, 0, true)
	check("대시 상태 문구 유지(기능 상태) · 키 안내 없음: '대시: 가능'", holder:FindFirstChild("DashStatusLabel").Text == "대시: 가능", holder:FindFirstChild("DashStatusLabel").Text)
	check("실드 상태 문구 유지(기능 상태) · 키 안내 없음: '실드: 가능'", holder:FindFirstChild("ShieldStatusLabel").Text == "실드: 가능", holder:FindFirstChild("ShieldStatusLabel").Text)
	check("HUD에 MovementLabel 없음", hudGui:FindFirstChild("MovementLabel", true) == nil)
	check("HUD에 KeyHintLabel 없음", hudGui:FindFirstChild("KeyHintLabel", true) == nil)

	-- 다른 HUD 요소와 겹침 없음 (800×420)
	local block = hudBlockRect(800, 420, s)
	local others = {}
	for _, name in { "StatusLabel", "MatchInfoLabel", "ScoreLabel", "KillFeedHolder", "CountdownLabel", "HitMarkerLabel", "NoticeLabel" } do
		local obj = hudGui:FindFirstChild(name, true)
		if obj ~= nil then
			local r = screenRect(obj, s, 800, 420)
			if name == "NoticeLabel" then
				-- 알림 문구는 화면 위쪽(160px 부근)이라 하단 HUD와 멀리 떨어져 있음
				table.insert(others, { name = name, rect = r })
			else
				table.insert(others, { name = name, rect = r })
			end
		end
	end
	local otherOverlap = nil
	for _, item in ipairs(others) do
		if overlaps(block, item.rect) then
			otherOverlap = item.name .. " " .. fmtRect(item.rect)
			break
		end
	end
	check("800×420: 하단 에너지 HUD가 다른 HUD 요소와 겹치지 않음", otherOverlap == nil, otherOverlap)
	local matchInfo = screenRect(hudGui:FindFirstChild("MatchInfoLabel"), s, 800, 420)
	local statusRect = screenRect(hudGui:FindFirstChild("StatusLabel"), s, 800, 420)
	check("위쪽 중앙으로 옮긴 StatusLabel이 MatchInfoLabel과 겹치지 않음", overlaps(matchInfo, statusRect) == false, fmtRect(matchInfo) .. " vs " .. fmtRect(statusRect))
	check("800×420: 에너지 HUD가 화면 안에 있음", block.left >= 0 and block.top >= 0 and block.right <= 800 and block.bottom <= 420, fmtRect(block))
	check("800×420: 에너지 HUD가 화면 아래쪽(상단 1/3 아래)에 있음", block.top > 420 * 0.5, tostring(block.top))
end

-- 3-2) 여러 화면 크기에서 터치 버튼과 겹침 없음
do
	local sizes = {
		{ W = 800, H = 420 },
		{ W = 844, H = 390 },
		{ W = 667, H = 375 },
		{ W = 390, H = 844 },
	}
	local controlNames = { "JoystickBase", "JumpButton", "DashButton", "ShieldButton", "FireButton", "WeaponChip_BLASTER", "WeaponChip_RAPID", "WeaponChip_CHARGER" }
	for _, size in sizes do
		local W, H = size.W, size.H
		local hudGui, tGui = freshClientUi(W, H, true)
		local s = computeScale(W, H, true)
		local block, layout = hudBlockRect(W, H, s)
		local holder = hudGui:FindFirstChild("EnergyBarHolder")
		local holderMatches = holder.AnchorPoint.X == 0.5
			and holder.AnchorPoint.Y == 1
			and holder.Position.Y.Offset == -layout.BottomOffset
			and holder.Size.X.Offset == layout.Width
		local overlapName = nil
		for _, name in controlNames do
			local obj = tGui:FindFirstChild(name)
			if obj ~= nil and obj.Visible == true then
				local r = screenRect(obj, s, W, H)
				if overlaps(block, r) then
					overlapName = name .. " " .. fmtRect(r)
					break
				end
			end
		end
		local inside = block.left >= -EPS and block.top >= -EPS and block.right <= W + EPS and block.bottom <= H + EPS
		check(
			string.format("%d×%d: 에너지 HUD(%s · 폭 %.0f)가 보이는 터치 버튼과 겹치지 않고 화면 안에 있음", W, H, layout.Placement, layout.Width),
			holderMatches and overlapName == nil and inside,
			(if overlapName ~= nil then overlapName else fmtRect(block)) .. " / holderMatches=" .. tostring(holderMatches)
		)
	end
end

-- 3-3) PC(터치 없음) 1280×720
do
	local hudGui = freshClientUi(1280, 720, false)
	local s = computeScale(1280, 720, false)
	local holder = hudGui:FindFirstChild("EnergyBarHolder")
	check("1280×720 PC: 하단 중앙 앵커 유지 · 기본 폭 300 · 아래 여백 16", holder.AnchorPoint.X == 0.5 and holder.AnchorPoint.Y == 1 and holder.Size.X.Offset == 300 and holder.Position.Y.Offset == -16, tostring(holder.Size.X.Offset))
	local block = rect(640 - 300 * s / 2, 720 - 16 * s - ((Config.UI.EnergyBarHeight + 6) + 104 + 22) * s, 300 * s, ((Config.UI.EnergyBarHeight + 6) + 104 + 22) * s)
	check("1280×720 PC: 에너지 HUD가 화면 아래쪽 안에 있음", block.left >= 0 and block.right <= 1280 and block.bottom <= 720 and block.top > 720 * 0.5, fmtRect(block))
end

-- 3-4) 로비: 가운데 아래로 옮긴 조이스틱·점프 버튼이 로비 패널과 겹치지 않음
do
	for _, size in { { W = 800, H = 420 }, { W = 844, H = 390 } } do
		local W, H = size.W, size.H
		__workspace.CurrentCamera.ViewportSize = Vector2.new(W, H)
		__userInputService.TouchEnabled = true
		InputController.destroy()
		InputController.init({ sendAction = function() end })
		InputController.setCombatEnabled(false)
		InputController.setLobbyLayout(true)
		InputController.setEnabled(true)
		InputController.setVisible(true)

		LobbyController.init({
			sendLobbyRequest = function()
				return { ok = true, code = "OK" }
			end,
			onButtonClick = function() end,
		})
		LobbyController.setVisible(true)
		LobbyController.updateState({
			Phase = "Waiting",
			ModeId = "Duel",
			PlayerCount = 1,
			MinPlayers = 2,
			MaxPlayers = 2,
			Participants = { __localPlayer.UserId },
			Scoreboard = {},
		}, __localPlayer.UserId)

		local lobbyGui = __playerGui:FindFirstChild("PulseLobby")
		local tGui = __playerGui:FindFirstChild("PulseTouchControls")
		local s = computeScale(W, H, true)
		local root = lobbyGui:FindFirstChild("LobbyRoot")
		local rootRect = screenRect(root, s, W, H)
		local leftPanel = rect(rootRect.left, rootRect.top, 348 * s, 380 * s)
		local rightCol = rect(rootRect.left + 596 * s, rootRect.top, 164 * s, 214 * s)
		local infoCard = rect(rootRect.left + 596 * s, rootRect.top + 222 * s, 164 * s, 158 * s)
		local playBtn = rect(rootRect.left + 18 * s, rootRect.top + 252 * s, 190 * s, 58 * s)
		local joy = screenRect(tGui:FindFirstChild("JoystickBase"), s, W, H)
		local jmp = screenRect(tGui:FindFirstChild("JumpButton"), s, W, H)
		local clash = ""
		for _, pair in { { "왼쪽 패널", leftPanel }, { "오른쪽 인원", rightCol }, { "모드 정보 카드", infoCard }, { "PLAY 버튼", playBtn } } do
			if overlaps(joy, pair[2]) then
				clash ..= "조이스틱×" .. pair[1] .. " "
			end
			if overlaps(jmp, pair[2]) then
				clash ..= "점프×" .. pair[1] .. " "
			end
		end
		if overlaps(joy, jmp) then
			clash ..= "조이스틱×점프 "
		end
		local bothInside = joy.left >= 0 and jmp.right <= W + EPS and joy.top >= 0 and jmp.bottom <= H + EPS and joy.right <= W and jmp.left >= 0
		check(
			string.format("%d×%d 로비: 조이스틱·점프 버튼이 로비 패널·버튼과 겹치지 않고 화면 안에 있음", W, H),
			clash == "" and bothInside,
			if clash ~= "" then clash else fmtRect(joy) .. " / " .. fmtRect(jmp)
		)
		check(string.format("%d×%d 로비: 조이스틱·점프만 보이고 전투 버튼은 숨김", W, H), tGui:FindFirstChild("JoystickBase").Visible == true and tGui:FindFirstChild("JumpButton").Visible == true and tGui:FindFirstChild("DashButton").Visible == false and tGui:FindFirstChild("FireButton").Visible == false)
	end
end

-- ════════════════════════════════════════════════════════════════
-- [4] 이동 상태 문구 · 조작법 안내 제거
-- ════════════════════════════════════════════════════════════════
print("[4] 이동 상태 문구 · 조작법 안내 제거 (소스 스캔 + GUI 텍스트)")

check(
	"소스 스캔: UI 코드(주석·Output 로그 제외)에 조작법 안내·이동 상태 문구 없음",
	#__SOURCE_GUIDANCE_FINDINGS == 0,
	table.concat(__SOURCE_GUIDANCE_FINDINGS, ", ")
)

local runtimeBanned = {
	"WASD",
	"Shift",
	"좌클릭",
	"Space",
	"Q 대시",
	"E 실드",
	"Q /",
	"E /",
	"이동:",
	"힌트",
	"인원이 모이면 자동으로",
	"가운데 무대에서 캐릭터가",
	"버튼)",
}

do
	__workspace.CurrentCamera.ViewportSize = Vector2.new(800, 420)
	__userInputService.TouchEnabled = true
	HudController.destroy()
	InputController.destroy()
	InputController.init({ sendAction = function() end })
	HudController.init()
	HudController.setDashStatus(0, true)
	HudController.setShieldStatus(false, 0, 0, true)
	HudController.setChargingZone("A", 30, true)

	local names: { string } = {}
	local texts: { string } = {}
	local hudGui = __playerGui:FindFirstChild("PulseHud")
	local palette = __playerGui:FindFirstChild("PulseTouchControls")
	collectGui(hudGui, names, texts)
	collectGui(palette, names, texts)
	check("HUD·터치 버튼에 조작법 안내 문구 표시 없음", hasBannedRuntimeText(texts, runtimeBanned) == nil, hasBannedRuntimeText(texts, runtimeBanned))
	check("HUD에 이동 상태 라벨/함수 없음 (MovementLabel · setMovementState)", HudController.setMovementState == nil and hudGui:FindFirstChild("MovementLabel", true) == nil)
	check("HUD 상태 표시는 유지 (충전 중 (A +30/s))", table.find(texts, "충전 중 (A +30/s)") ~= nil)

	-- 로비 GUI 텍스트
	LobbyController.init({
		sendLobbyRequest = function()
			return { ok = true, code = "OK" }
		end,
		onButtonClick = function() end,
	})
	LobbyController.setVisible(true)
	LobbyController.updateState({
		Phase = "Waiting",
		ModeId = "Duel",
		PlayerCount = 1,
		MinPlayers = 2,
		MaxPlayers = 2,
		Participants = { __localPlayer.UserId },
		Scoreboard = {},
	}, __localPlayer.UserId)
	local lobbyNames: { string } = {}
	local lobbyTexts: { string } = {}
	local lobbyGui = __playerGui:FindFirstChild("PulseLobby")
	collectGui(lobbyGui, lobbyNames, lobbyTexts)
	check("로비 GUI에 조작법 안내·힌트 문구 없음", hasBannedRuntimeText(lobbyTexts, runtimeBanned) == nil, hasBannedRuntimeText(lobbyTexts, runtimeBanned))
	check("로비에 HintLabel·LobbyHint 없음", lobbyGui:FindFirstChild("HintLabel", true) == nil and lobbyGui:FindFirstChild("LobbyHint", true) == nil)
	check("로비 기능 UI 유지: PLAY·연습장 버튼 · 대기 인원 · 모드 설명", lobbyGui:FindFirstChild("PlayButton", true) ~= nil and lobbyGui:FindFirstChild("PracticeButton", true) ~= nil and string.find(lobbyGui:FindFirstChild("WaitingHeader", true).Text, "대기 중", 1, true) ~= nil and #lobbyGui:FindFirstChild("ModeInfo", true).Text > 0)
	check("로비 제목 유지", table.find(lobbyTexts, "PULSE") ~= nil)

	-- 결과 GUI 텍스트
	ResultController.init({
		sendLobbyRequest = function()
			return { ok = true, code = "OK" }
		end,
		onButtonClick = function() end,
	})
	ResultController.show({
		modeId = "Duel",
		modeName = "1대1",
		ranked = true,
		draw = false,
		cancelled = false,
		reason = "ScoreLimit",
		winnerTeam = "TeamA",
		winnerUserIds = { __localPlayer.UserId },
		teamScores = { TeamA = 3, TeamB = 1 },
		durationSeconds = 125,
		topScore = 3,
		players = {
			{ userId = __localPlayer.UserId, displayName = "나", teamId = "TeamA", kills = 3, deaths = 1, maxStreak = 2, score = 3 },
			{ userId = 9001, displayName = "상대", teamId = "TeamB", kills = 1, deaths = 3, maxStreak = 1, score = 1 },
		},
	}, __localPlayer.UserId)
	local resultNames: { string } = {}
	local resultTexts: { string } = {}
	local resultGui = __playerGui:FindFirstChild("PulseResult")
	collectGui(resultGui, resultNames, resultTexts)
	check("결과 화면에 조작법 안내 문구 없음 (승리·점수표·로비 복귀 버튼 유지)", hasBannedRuntimeText(resultTexts, runtimeBanned) == nil and table.find(resultTexts, "로비 복귀") ~= nil and table.find(resultTexts, "다음 경기") ~= nil, hasBannedRuntimeText(resultTexts, runtimeBanned))
end

-- ════════════════════════════════════════════════════════════════
-- 결과 요약
-- ════════════════════════════════════════════════════════════════
print("────────────────────────────────────────")
print("결과: " .. tostring(passed) .. " 통과 / " .. tostring(failed) .. " 실패 (총 " .. tostring(passed + failed) .. ")")
if failed > 0 then
	print("실패 목록:")
	for _, item in failures do
		print("  - " .. item)
	end
	print("FAIL")
else
	print("ALL PASS")
end
