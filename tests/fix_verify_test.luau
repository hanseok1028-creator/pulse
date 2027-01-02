--[[
	PULSE · 6단계 수정(v0.6.2-phase6) 검증 테스트
	────────────────────────────────────────────────────────────────────────
	run_fix_verify_test.py가 공용·서버·클라이언트 모듈과 스텁을 합쳐 실행합니다.

	검증 항목
	  [0] 버전 · 단계별 화면/입력 정책 · HUD 배치 계산 · 로비 광장(84파트·포탈 4종·안내판·조명 전환) 설정
	  [1] 카메라: 매치 시작 추적(Custom · CameraSubject=Humanoid) · 리스폰 재연결 · 로비 비고정
	  [2] 로비 자유 이동·점프 · 전투 입력 차단 · 매치 전환/복귀 시 입력 전환
	  [3] 에너지 HUD 하단 중앙 배치 · PC/모바일 여러 화면 크기에서 터치 버튼·HUD 겹침 없음
	  [4] 이동 상태 문구·조작법 안내 제거(소스 스캔 + 실제 GUI 텍스트 검사)
  [5] v0.6.2 광장형 로비 허브 — 포탈 선택(자동 시작 금지) · 현황판/전적(실데이터) · 사운드 토글
]]

print("PULSE 6단계 수정(v0.6.2-phase6) 검증 테스트 시작")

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
local SoundService = __M.SoundService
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
print("[0] 버전 · 단계별 화면/입력 정책 · HUD 배치 계산 · 로비 광장(84파트·포탈 4종·안내판·조명 전환)")

check("Config.Version = 0.6.2-phase6", Config.Version == "0.6.2-phase6", Config.Version)
check("Constants.Version = Config.Version (0.6.2-phase6)", Constants.Version == Config.Version and Constants.Version == "0.6.2-phase6", Constants.Version)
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
	local roleCounts: { [string]: number } = {}
	local guardCount = 0
	local maxGuardTop = -math.huge
	local minZ = math.huge
	local maxZ = -math.huge
	local portalGlow: { [string]: number } = {}
	local portalPad: { [string]: number } = {}
	local portalSign: { [string]: number } = {}
	local pulseSignCount = 0
	local boardPartCount = 0
	local floorPart = nil
	for _, part in lobby.StageParts do
		roleCounts[part.Role] = (roleCounts[part.Role] or 0) + 1
		if part.Role == "Guard" then
			guardCount += 1
			maxGuardTop = math.max(maxGuardTop, part.Position.Y + part.Size.Y / 2)
		end
		if part.Role == "Floor" then
			floorPart = part
		end
		if part.PortalMode ~= nil and part.Role == "PortalGlow" then
			portalGlow[part.PortalMode] = (portalGlow[part.PortalMode] or 0) + 1
		elseif part.PortalMode ~= nil and part.Role == "PortalPad" then
			portalPad[part.PortalMode] = (portalPad[part.PortalMode] or 0) + 1
		elseif part.PortalMode ~= nil and part.Role == "PortalSign" then
			portalSign[part.PortalMode] = (portalSign[part.PortalMode] or 0) + 1
		end
		if part.Surface == "Pulse" then
			pulseSignCount += 1
		end
		if part.Role == "Board" then
			boardPartCount += 1
		end
		minZ = math.min(minZ, part.Position.Z)
		maxZ = math.max(maxZ, part.Position.Z)
	end
	check("로비 광장 파트 84개 (80~110 이내 · 상한 이하)", #lobby.StageParts == 84 and #lobby.StageParts >= 80 and #lobby.StageParts <= lobby.MaxStageParts, #lobby.StageParts)
	check(
		"로비 광장 바닥 96×70 · 윗면 Y = Center.Y(0)",
		floorPart ~= nil and floorPart.Size.X == 96 and floorPart.Size.Z == 70 and math.abs(floorPart.Position.Y + floorPart.Size.Y / 2 - lobby.Center.Y) < 1e-4
	)
	check("로비 광장 전체가 GRID 경기장 밖(북쪽 Z < -56)", maxZ < -Config.Maps.GRID.Size.Z / 2 and minZ < maxZ, string.format("z %.1f..%.1f", minZ, maxZ))
	local jumpApex = lobby.Center.Y + (Config.Movement.JumpPower * Config.Movement.JumpPower) / (2 * 196.2)
	check("투명 경계 가드 4면(높이 10) — 최대 점프 높이보다 높음(넘어갈 수 없음)", guardCount == 4 and maxGuardTop > jumpApex, string.format("guardTop %.2f vs apex %.2f", maxGuardTop, jumpApex))
	check(
		"화단 턱/난간 4면(Curb) · 나무 6그루 18파트 · 크레이트 7개 · 원경 6 · 현황판 2 · 타일 4 · 계단 3",
		(roleCounts["Curb"] or 0) == 4
			and (roleCounts["Tree"] or 0) == 18
			and (roleCounts["Crate"] or 0) == 7
			and (roleCounts["Skyline"] or 0) == 6
			and boardPartCount == 2
			and (roleCounts["Tile"] or 0) == 4
			and (roleCounts["Step"] or 0) == 3
	)
	check("가운데 석재 게이트 4파트 + PULSE 간판(Surface=Pulse) 1개", (roleCounts["Gate"] or 0) == 4 and pulseSignCount == 1)
	check(
		"포탈 4종(FFA·Duel·Duo·Practice) 모두 발광 패널·발판·안내판 보유",
		#lobby.Portals == 4
			and portalGlow["FFA"] == 1
			and portalGlow["Duel"] == 1
			and portalGlow["Duo"] == 1
			and portalGlow["Practice"] == 1
			and portalPad["FFA"] == 1
			and portalPad["Duel"] == 1
			and portalPad["Duo"] == 1
			and portalPad["Practice"] == 1
			and portalSign["FFA"] == 1
			and portalSign["Duel"] == 1
			and portalSign["Duo"] == 1
			and portalSign["Practice"] == 1
	)
	local portalFFASpec = Config.getLobbyPortal("FFA")
	local portalDuelSpec = Config.getLobbyPortal("Duel")
	local portalDuoSpec = Config.getLobbyPortal("Duo")
	local portalPracticeSpec = Config.getLobbyPortal("Practice")
	check(
		"로비 포탈 4종 색 구분 (FFA 파랑 · Duel 보라 · Duo 초록 · Practice 주황)",
		portalFFASpec ~= nil and portalFFASpec.Color == "#38BDF8" and portalDuelSpec ~= nil and portalDuelSpec.Color == "#A78BFA" and portalDuoSpec ~= nil and portalDuoSpec.Color == "#34D399" and portalPracticeSpec ~= nil and portalPracticeSpec.Color == "#F59E0B"
	)
	for _, portal in lobby.Portals do
		local inside = Config.findLobbyPortal(portal.PadPosition.X, portal.PadPosition.Y + 3, portal.PadPosition.Z) == portal.ModeId
		check("포탈 발판 판정 " .. portal.ModeId .. " (반경 " .. tostring(portal.TriggerRadius) .. ")", inside)
		check("포탈 발판 바로 밖은 판정 없음 " .. portal.ModeId, Config.findLobbyPortal(portal.PadPosition.X + portal.TriggerRadius + 0.5, portal.PadPosition.Y + 3, portal.PadPosition.Z) == nil)
	end
	check("스폰 자리(광장 남쪽)는 어느 포탈 발판도 아님", Config.findLobbyPortal(0, 4, -150) == nil)
end

do
	-- MapService가 만든 실제 로비 광장 파트(Workspace.PulseLobbyStage) 확인
	local lobby = Config.Lobby
	local folder = __workspace:FindFirstChild("PulseLobbyStage")
	check("Workspace.PulseLobbyStage 폴더 생성 · 파트 84개", folder ~= nil and #folder:GetChildren() == 84, folder ~= nil and #folder:GetChildren() or -1)
	local solidLookup = { Floor = true, Step = true, Guard = true, Curb = true }
	local solidCount, decorCount = 0, 0
	local decorFlagsOk = true
	local missingRole = 0
	for _, part in folder:GetChildren() do
		local role = part:GetAttribute(Constants.Attributes.LobbyStageRole)
		if role == nil then
			missingRole += 1
		elseif solidLookup[role] == true then
			solidCount += 1
			if part.CanCollide ~= true then
				decorFlagsOk = false
			end
		else
			decorCount += 1
			if part.CanCollide ~= false or part.CanQuery ~= false or part.CanTouch ~= false or part.CastShadow ~= false then
				decorFlagsOk = false
			end
		end
	end
	check("단단한 파트 12개(바닥 1·계단 3·가드 4·화단 턱 4)만 CanCollide=true", solidCount == 12 and decorCount == 72, tostring(solidCount) .. "/" .. tostring(decorCount))
	check("장식·원경 72파트는 CanCollide·CanQuery·CanTouch=false · CastShadow=false · 모든 파트에 역할 속성", decorFlagsOk and missingRole == 0)

	local portalGlowFFA = folder:FindFirstChild("PortalGlow_FFA")
	local portalPadFFA = folder:FindFirstChild("PortalPad_FFA")
	local portalPadDuel = folder:FindFirstChild("PortalPad_Duel")
	check(
		"포탈 파트 속성 LobbyPortalMode (FFA·Duel)",
		portalGlowFFA ~= nil
			and portalGlowFFA:GetAttribute(Constants.Attributes.LobbyPortalMode) == "FFA"
			and portalPadFFA ~= nil
			and portalPadFFA:GetAttribute(Constants.Attributes.LobbyPortalMode) == "FFA"
			and portalPadDuel ~= nil
			and portalPadDuel:GetAttribute(Constants.Attributes.LobbyPortalMode) == "Duel"
	)
	check("포탈 파트 CollectionService 태그 LobbyPortal", portalGlowFFA ~= nil and __collectionService:HasTag(portalGlowFFA, Constants.Tags.LobbyPortal) and portalPadFFA ~= nil and __collectionService:HasTag(portalPadFFA, Constants.Tags.LobbyPortal))

	-- 안내판 SurfaceGui: 포탈 4 · PULSE 1 · 현황판 1
	local signCount, surfaceTotal = 0, 0
	for _, child in folder:GetChildren() do
		local surface = child:FindFirstChildOfClass("SurfaceGui")
		if surface ~= nil then
			surfaceTotal += 1
			if surface.Name == "PortalSignSurface" then
				signCount += 1
			end
		end
	end
	check("SurfaceGui 안내판 6개 (포탈 안내판 4 + PULSE 간판 1 + 현황판 1)", surfaceTotal == 6 and signCount == 4, tostring(surfaceTotal) .. "/" .. tostring(signCount))
	local pulseSurface = folder:FindFirstChild("Sign_Pulse"):FindFirstChildOfClass("SurfaceGui")
	check("PULSE 간판 SurfaceGui Text = PULSE", pulseSurface ~= nil and pulseSurface:FindFirstChild("PulseTitle") ~= nil and pulseSurface:FindFirstChild("PulseTitle").Text == "PULSE")
	local ffaSign = folder:FindFirstChild("PortalSign_FFA"):FindFirstChildOfClass("SurfaceGui")
	check(
		"포탈 안내판 문구 — 개인전 FFA · 빠르게 전투를 시작하세요!",
		ffaSign ~= nil and string.find(ffaSign:FindFirstChild("SignTitle").Text, "개인전", 1, true) ~= nil and ffaSign:FindFirstChild("SignTagline").Text == "빠르게 전투를 시작하세요!"
	)
	local duelSign = folder:FindFirstChild("PortalSign_Duel"):FindFirstChildOfClass("SurfaceGui")
	local duoSign = folder:FindFirstChild("PortalSign_Duo"):FindFirstChildOfClass("SurfaceGui")
	local practiceSign = folder:FindFirstChild("PortalSign_Practice"):FindFirstChildOfClass("SurfaceGui")
	check(
		"포탈 안내판 4종 문구(1대1 · 2대2 · 연습장)",
		duelSign ~= nil
			and string.find(duelSign:FindFirstChild("SignTitle").Text, "1대1", 1, true) ~= nil
			and duoSign ~= nil
			and string.find(duoSign:FindFirstChild("SignTitle").Text, "2대2", 1, true) ~= nil
			and practiceSign ~= nil
			and string.find(practiceSign:FindFirstChild("SignTitle").Text, "연습장", 1, true) ~= nil
	)
	local boardSurface = folder:FindFirstChild("LobbyBoard_Screen"):FindFirstChildOfClass("SurfaceGui")
	check(
		"현황판 SurfaceGui — 헤더 '대기 현황' · 기본 본문 '경기 기록 없음'",
		boardSurface ~= nil
			and boardSurface:FindFirstChild("BoardHeader") ~= nil
			and string.find(boardSurface:FindFirstChild("BoardHeader").Text, "대기 현황", 1, true) ~= nil
			and boardSurface:FindFirstChild("BoardBody") ~= nil
			and string.find(boardSurface:FindFirstChild("BoardBody").Text, "경기 기록 없음", 1, true) ~= nil
	)

	-- 포탈 선택 강조 (MapService.setLobbyPortalSelected)
	check(
		"기본 선택 포탈 = FFA (발광 패널 Transparency = 선택 값 · Light 밝기 ↑)",
		math.abs(portalGlowFFA.Transparency - lobby.PortalSelectedTransparency) < 1e-6
			and portalGlowFFA:GetAttribute(Constants.Attributes.LobbyPortalSelected) == true
			and portalGlowFFA:FindFirstChild("PortalLight").Brightness == lobby.PortalSelectedLightBrightness
	)
	local portalGlowDuo = folder:FindFirstChild("PortalGlow_Duo")
	check(
		"선택되지 않은 포탈은 기본 투명도 · 어두운 조명",
		math.abs(portalGlowDuo.Transparency - lobby.PortalIdleTransparency) < 1e-6
			and portalGlowDuo:FindFirstChild("PortalLight").Brightness == lobby.PortalIdleLightBrightness
			and portalGlowDuo:GetAttribute(Constants.Attributes.LobbyPortalSelected) == false
	)
	MapService.setLobbyPortalSelected("Duo")
	check(
		"Duo 선택 시 Duo만 밝게 강조 · FFA는 기본으로",
		math.abs(portalGlowDuo.Transparency - lobby.PortalSelectedTransparency) < 1e-6
			and portalGlowDuo:GetAttribute(Constants.Attributes.LobbyPortalSelected) == true
			and math.abs(portalGlowFFA.Transparency - lobby.PortalIdleTransparency) < 1e-6
			and MapService.getSelectedLobbyPortal() == "Duo"
	)
	MapService.setLobbyStageVisible(false)
	check("로비 숨김: 파트 투명(1) · 조명 끔 · SurfaceGui 꺼짐", portalGlowFFA.Transparency == 1 and portalGlowFFA:FindFirstChild("PortalLight").Enabled == false and pulseSurface.Enabled == false and boardSurface.Enabled == false)
	MapService.setLobbyStageVisible(true)
	check(
		"로비 복귀: 파트·조명·안내판 복원 + 선택(Duo) 강조 유지",
		math.abs(portalGlowDuo.Transparency - lobby.PortalSelectedTransparency) < 1e-6
			and portalGlowDuo:FindFirstChild("PortalLight").Enabled == true
			and pulseSurface.Enabled == true
			and boardSurface.Enabled == true
	)

	-- 조명 전환 (로비 주간 ↔ 매치 아레나)
	local lightingStub = __lighting
	local lobbyLightingApplied = MapService.setLobbyLighting(true)
	check(
		"로비 조명 적용: Brightness 3 · ClockTime 14 · 밝은 Ambient · Atmosphere 켜짐",
		lobbyLightingApplied == true
			and lightingStub.Brightness == Config.Lighting.Lobby.Brightness
			and lightingStub.ClockTime == 14
			and math.abs(lightingStub.Ambient.R - Config.Lighting.Lobby.Ambient[1]) < 1e-6
			and lightingStub:FindFirstChild("PulseLobbyAtmosphere") ~= nil
			and math.abs(lightingStub:FindFirstChild("PulseLobbyAtmosphere").Density - Config.Lighting.LobbyAtmosphere.Density) < 1e-6
	)
	MapService.setLobbyLighting(false)
	check(
		"매치 조명 복귀: Brightness 2 · 기존 Ambient · Atmosphere 제거",
		lightingStub.Brightness == Config.Lighting.Match.Brightness
			and math.abs(lightingStub.Ambient.R - Config.Lighting.Match.Ambient[1]) < 1e-6
			and math.abs(lightingStub.OutdoorAmbient.R - Config.Lighting.Match.OutdoorAmbient[1]) < 1e-6
			and lightingStub:FindFirstChild("PulseLobbyAtmosphere") == nil
	)
	MapService.setLobbyLighting(true)
	check("로비 복귀 시 다시 주간 조명", lightingStub.Brightness == Config.Lighting.Lobby.Brightness and lightingStub:FindFirstChild("PulseLobbyAtmosphere") ~= nil)
	MapService.setLobbyPortalSelected("FFA")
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

-- 3-4) 로비 오버레이(왼쪽 아이콘 열 · 상태 카드 · ▶ 게임 시작) + 로비 터치 조이스틱·점프 : 겹침 0
do
	local sizes = {
		{ W = 800, H = 420, touch = true },
		{ W = 844, H = 390, touch = true },
		{ W = 667, H = 375, touch = true },
		{ W = 390, H = 844, touch = true },
		{ W = 1280, H = 720, touch = false },
	}
	for _, size in sizes do
		local W, H, touch = size.W, size.H, size.touch
		__workspace.CurrentCamera.ViewportSize = Vector2.new(W, H)
		__userInputService.TouchEnabled = touch
		InputController.destroy()
		InputController.init({ sendAction = function() end })
		InputController.setCombatEnabled(false)
		InputController.setLobbyLayout(true)
		InputController.setEnabled(true)
		InputController.setVisible(true)

		LobbyController.destroy()
		LobbyController.init({
			sendLobbyRequest = function()
				return { ok = true, code = "OK" }
			end,
			onButtonClick = function() end,
		})
		LobbyController.setVisible(true)
		LobbyController.updateState({
			Phase = "Idle",
			ModeId = "Duel",
			PlayerCount = 0,
			MinPlayers = 2,
			MaxPlayers = 2,
			Participants = {},
			Scoreboard = {},
		}, __localPlayer.UserId)

		local lobbyGui = __playerGui:FindFirstChild("PulseLobby")
		local tGui = __playerGui:FindFirstChild("PulseTouchControls")
		local s = computeScale(W, H, touch)
		local rail = screenRect(lobbyGui:FindFirstChild("LeftRail"), s, W, H)
		local card = screenRect(lobbyGui:FindFirstChild("StatusCard"), s, W, H)
		local play = screenRect(lobbyGui:FindFirstChild("PlayButton"), s, W, H)
		local boxes = {
			{ "왼쪽 아이콘 열", rail },
			{ "상태 카드", card },
			{ "▶ 게임 시작", play },
		}
		if touch and tGui ~= nil then
			table.insert(boxes, { "조이스틱", screenRect(tGui:FindFirstChild("JoystickBase"), s, W, H) })
			table.insert(boxes, { "점프", screenRect(tGui:FindFirstChild("JumpButton"), s, W, H) })
		end
		local clash = ""
		for i = 1, #boxes do
			for j = i + 1, #boxes do
				if overlaps(boxes[i][2], boxes[j][2]) then
					clash ..= boxes[i][1] .. "×" .. boxes[j][1] .. " "
				end
			end
		end
		local allInside = true
		for _, item in boxes do
			local r = item[2]
			if r.left < -EPS or r.top < -EPS or r.right > W + EPS or r.bottom > H + EPS then
				allInside = false
			end
		end
		check(
			string.format("%d×%d%s 로비: 아이콘 열·상태 카드·▶ 게임 시작·조이스틱·점프가 서로 겹치지 않고 화면 안에 있음", W, H, if touch then "(터치)" else "(PC)"),
			clash == "" and allInside,
			if clash ~= "" then clash else fmtRect(rail) .. " / " .. fmtRect(card) .. " / " .. fmtRect(play)
		)
		if touch and tGui ~= nil then
			check(
				string.format("%d×%d 로비: 조이스틱·점프만 보이고 전투 버튼은 숨김", W, H),
				tGui:FindFirstChild("JoystickBase").Visible == true
					and tGui:FindFirstChild("JumpButton").Visible == true
					and tGui:FindFirstChild("DashButton").Visible == false
					and tGui:FindFirstChild("FireButton").Visible == false
			)
		end

		-- 왼쪽 슬림 아이콘 열 버튼 3개(연습장·전적·사운드)가 열 안에 세로로 차례로 놓임
		local railObj = lobbyGui:FindFirstChild("LeftRail")
		local buttonNames = { "PracticeButton", "RecordsButton", "SoundButton" }
		local buttonsOk = true
		local prevBottom = -math.huge
		local lastTop = -math.huge
		for _, name in buttonNames do
			local button = railObj:FindFirstChild(name)
			if button == nil then
				buttonsOk = false
			else
				local top = rail.top + button.Position.Y.Offset * s
				local height = button.Size.Y.Offset * s
				if top < prevBottom - EPS then
					buttonsOk = false
				end
				prevBottom = top + height
				lastTop = top
			end
		end
		check(string.format("%d×%d: 왼쪽 슬림 아이콘 3개(연습장·전적·사운드)가 아이콘 열 안에 차례로 있음", W, H), buttonsOk and math.abs(prevBottom - rail.bottom) < 2 and lastTop > rail.top, fmtRect(rail))

		-- 전적 팝업: 기본 숨김 → 버튼으로 열고 닫기 버튼으로 닫힘 · 화면 안에 들어옴
		local panel = lobbyGui:FindFirstChild("RecordsPanel")
		local panelRect = screenRect(panel, s, W, H)
		local panelInside = panelRect.left >= -EPS and panelRect.top >= -EPS and panelRect.right <= W + EPS and panelRect.bottom <= H + EPS
		check(
			string.format("%d×%d: 전적 팝업은 기본 숨김이고 화면 안에 들어옴(닫기 버튼 포함)", W, H),
			panel.Visible == false and panelInside and panel:FindFirstChild("RecordsClose") ~= nil,
			fmtRect(panelRect)
		)
		__fireSignal(railObj:FindFirstChild("RecordsButton"), "Activated")
		local openedAfter = panel.Visible == true and LobbyController.isRecordsOpen() == true
		__fireSignal(panel:FindFirstChild("RecordsClose"), "Activated")
		check(string.format("%d×%d: 전적 버튼으로 열고 닫기 버튼으로 닫힘", W, H), openedAfter and panel.Visible == false and LobbyController.isRecordsOpen() == false)

		-- ▶ 게임 시작 버튼 문구·색 (노란/앰버)
		local playButton = lobbyGui:FindFirstChild("PlayButton")
		check(
			string.format("%d×%d: ▶ 게임 시작 버튼 문구·앰버 색", W, H),
			string.find(playButton.Text, "게임 시작", 1, true) ~= nil
				and playButton.TextColor3.Hex == Config.UI.LobbyPlayButtonTextColor
				and playButton.BackgroundColor3.Hex == Config.UI.LobbyPlayButtonColor,
			playButton.Text
		)
		-- 상단 가운데 큰 패널 없음
		check(
			string.format("%d×%d: 상단 가운데 큰 패널 없음(이전 왼쪽/오른쪽 패널·펄스 링 제거)", W, H),
			lobbyGui:FindFirstChild("LobbyLeftPanel", true) == nil and lobbyGui:FindFirstChild("LobbyRightColumn", true) == nil and lobbyGui:FindFirstChild("PlayPulseRing", true) == nil
		)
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
	check("로비 기능 UI 유지: ▶ 게임 시작 · 연습장 · 전적 · 사운드 버튼 · 대기 인원 · 모드 설명", lobbyGui:FindFirstChild("PlayButton", true) ~= nil and lobbyGui:FindFirstChild("PracticeButton", true) ~= nil and lobbyGui:FindFirstChild("RecordsButton", true) ~= nil and lobbyGui:FindFirstChild("SoundButton", true) ~= nil and string.find(lobbyGui:FindFirstChild("WaitingHeader", true).Text, "대기 중", 1, true) ~= nil and #lobbyGui:FindFirstChild("ModeInfo", true).Text > 0)
	check("로비 제목 유지", table.find(lobbyTexts, "PULSE") ~= nil)
	check("로비 상단 가운데 큰 패널 없음(이전 패널·펄스 링 없음)", lobbyGui:FindFirstChild("LobbyLeftPanel", true) == nil and lobbyGui:FindFirstChild("LobbyRightColumn", true) == nil and lobbyGui:FindFirstChild("PlayPulseRing", true) == nil)
	do
		local fakeShopBanned = { "상점", "보상", "젬", "다이아", "주간 랭킹", "랭킹", "캐시", "코인" }
		check("로비 GUI에 가짜 상점·보상·젬/재화·랭킹 문구 없음", hasBannedRuntimeText(lobbyTexts, fakeShopBanned) == nil, hasBannedRuntimeText(lobbyTexts, fakeShopBanned))
	end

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
-- [5] v0.6.2 광장형 로비 허브 — 포탈 선택(자동 시작 금지) · 현황판/전적(실데이터) · 사운드 토글
-- ════════════════════════════════════════════════════════════════
print("[5] v0.6.2 광장형 로비 허브 — 포탈 선택 · 현황판/전적 · 사운드 토글")

do
	__workspace.CurrentCamera.ViewportSize = Vector2.new(800, 420)
	__userInputService.TouchEnabled = true
	InputController.destroy()
	InputController.init({ sendAction = function() end })
	InputController.setCombatEnabled(false)
	InputController.setLobbyLayout(true)
	InputController.setEnabled(true)
	InputController.setVisible(true)

	-- 로비 세션 초기화 (MatchService를 Idle·FFA로)
	MatchService.setMode("FFA")
	ActionService.init()
	ActionService.setParticipantChecker(function(player: any): boolean
		return MatchService.getPhase() == Constants.MatchPhase.InProgress and MatchService.isParticipant(player)
	end)

	local lobbyRequests: { any } = {}
	local function fakeLobbyRequest(action: string, payload: any): any
		table.insert(lobbyRequests, { action = action, payload = payload })
		return LobbyService.handle(__localPlayer, { action = action, payload = payload, clientTime = 1.0 })
	end

	LobbyController.destroy()
	LobbyController.init({ sendLobbyRequest = fakeLobbyRequest, onButtonClick = function() end })
	LobbyController.setVisible(true)
	LobbyController.updateState(MatchService.getState(), __localPlayer.UserId)
	local lobbyGui = __playerGui:FindFirstChild("PulseLobby")
	local lobbyFolder = __workspace:FindFirstChild("PulseLobbyStage")
	local boardBody = lobbyFolder:FindFirstChild("LobbyBoard_Screen"):FindFirstChild("BoardSurface"):FindFirstChild("BoardBody")

	-- (1) 포탈 진입 = 모드 선택만 (매치 자동 시작 없음)
	local portalFFA = Config.getLobbyPortal("FFA")
	local portalDuel = Config.getLobbyPortal("Duel")
	local portalDuo = Config.getLobbyPortal("Duo")
	local portalPractice = Config.getLobbyPortal("Practice")
	lobbyRequests = {}
	LobbyController.pollPortal(Vector3.new(0, 4, -150), 100.0)
	check("스폰 자리(포탈 밖)에서는 선택 요청 없음", #lobbyRequests == 0)

	local selectedPractice = LobbyController.pollPortal(Vector3.new(portalPractice.PadPosition.X, portalPractice.PadPosition.Y + 3, portalPractice.PadPosition.Z), 101.0)
	check(
		"Practice 포탈 진입 → SelectMode(Practice) 1건만 전송(Play 아님)",
		#lobbyRequests == 1 and lobbyRequests[1].action == Constants.LobbyActions.SelectMode and lobbyRequests[1].payload.modeId == "Practice" and selectedPractice == "Practice",
		#lobbyRequests
	)
	check(
		"포탈 진입은 모드만 선택 — 매치 시작·참가 아님(phase Idle · 참가자 0 · 모드 Practice)",
		MatchService.getPhase() == Constants.MatchPhase.Idle and MatchService.getPlayerCount() == 0 and MatchService.getModeId() == "Practice",
		tostring(MatchService.getPhase()) .. "/" .. tostring(MatchService.getModeId())
	)
	MapService.setLobbyPortalSelected(MatchService.getModeId())
	local glowPractice = lobbyFolder:FindFirstChild("PortalGlow_Practice")
	local glowFFA = lobbyFolder:FindFirstChild("PortalGlow_FFA")
	check(
		"포탈 진입 후 3D 포탈 강조도 Practice로 이동 (FFA는 기본으로)",
		glowPractice:GetAttribute(Constants.Attributes.LobbyPortalSelected) == true and glowFFA:GetAttribute(Constants.Attributes.LobbyPortalSelected) == false
	)
	check("포탈 선택 뒤 로비 상태 카드 ModeInfo가 연습장으로 갱신됨", string.find(lobbyGui:FindFirstChild("ModeInfo", true).Text, "연습장", 1, true) ~= nil, lobbyGui:FindFirstChild("ModeInfo", true).Text)

	lobbyRequests = {}
	LobbyController.pollPortal(Vector3.new(portalPractice.PadPosition.X, portalPractice.PadPosition.Y + 3, portalPractice.PadPosition.Z), 101.2)
	check("이미 선택된 포탈 안에서는 재요청 없음", #lobbyRequests == 0)
	LobbyController.pollPortal(Vector3.new(portalDuo.PadPosition.X, portalDuo.PadPosition.Y + 3, portalDuo.PadPosition.Z), 101.3)
	check("쿨다운(1초) 안에는 다른 포탈 요청도 보내지 않음", #lobbyRequests == 0)

	local selectedDuo = LobbyController.pollPortal(Vector3.new(portalDuo.PadPosition.X, portalDuo.PadPosition.Y + 3, portalDuo.PadPosition.Z), 102.5)
	check("쿨다운 뒤 Duo 포탈 진입 → SelectMode(Duo)", #lobbyRequests == 1 and lobbyRequests[1].payload.modeId == "Duo" and selectedDuo == "Duo" and MatchService.getModeId() == "Duo")
	check("Duo 포탈 선택도 자동 시작 없음(phase Idle · 참가자 0)", MatchService.getPhase() == Constants.MatchPhase.Idle and MatchService.getPlayerCount() == 0)

	-- FFA·Duel 포탈도 실제 선택 가능 (발판 좌표 판정 → SelectMode)
	local selectedFFA = LobbyController.pollPortal(Vector3.new(portalFFA.PadPosition.X, portalFFA.PadPosition.Y + 3, portalFFA.PadPosition.Z), 104.0)
	local selectedDuel = LobbyController.pollPortal(Vector3.new(portalDuel.PadPosition.X, portalDuel.PadPosition.Y + 3, portalDuel.PadPosition.Z), 105.5)
	check("FFA · Duel 포탈도 선택 가능", selectedFFA == "FFA" and selectedDuel == "Duel" and MatchService.getModeId() == "Duel")

	-- ▶ 게임 시작 버튼을 눌러야 참가(Play) — Duel은 2명 정원이라 1명이면 Waiting
	lobbyRequests = {}
	__fireSignal(lobbyGui:FindFirstChild("PlayButton"), "Activated")
	check(
		"▶ 게임 시작 버튼 → Play(Duel) 요청 · 대기(Waiting) 참가",
		#lobbyRequests == 1 and lobbyRequests[1].action == Constants.LobbyActions.Play and lobbyRequests[1].payload.modeId == "Duel" and MatchService.getPhase() == Constants.MatchPhase.Waiting and MatchService.getPlayerCount() == 1,
		tostring(MatchService.getPhase()) .. "/" .. tostring(#lobbyRequests)
	)
	LobbyController.updateState(MatchService.getState(), __localPlayer.UserId)
	local playButtonNow = lobbyGui:FindFirstChild("PlayButton")
	check("참여 중에는 ▶ 게임 시작 버튼이 빨간 '참여 취소' 버튼으로 전환", playButtonNow.Text == "참여 취소" and playButtonNow.BackgroundColor3.Hex == Config.UI.LobbyCancelColor, playButtonNow.Text)
	check("참여 중에도 포탈 진입만으로는 모드가 바뀌지 않고 매치도 시작되지 않음(Waiting 유지)", LobbyController.pollPortal(Vector3.new(portalFFA.PadPosition.X, portalFFA.PadPosition.Y + 3, portalFFA.PadPosition.Z), 106.0) == nil and MatchService.getPhase() == Constants.MatchPhase.Waiting and MatchService.getModeId() == "Duel")
	__fireSignal(playButtonNow, "Activated")
	check("참여 취소 버튼 → Leave 요청 · 참가 취소(Idle)", MatchService.getPhase() == Constants.MatchPhase.Idle and MatchService.getPlayerCount() == 0, tostring(MatchService.getPhase()))

	-- (2) 연습장 아이콘 = Practice 빠른 선택 (1명 모드라도 자동 시작 없음)
	LobbyService.handle(__localPlayer, { action = "SelectMode", payload = { modeId = "FFA" }, clientTime = 1.0 })
	LobbyController.updateState(MatchService.getState(), __localPlayer.UserId)
	__fireSignal(lobbyGui:FindFirstChild("PracticeButton", true), "Activated")
	check(
		"연습장 아이콘 → SelectMode(Practice)만 · 1명 모드라도 자동 시작 없음(Idle · 참가자 0)",
		MatchService.getModeId() == "Practice" and MatchService.getPhase() == Constants.MatchPhase.Idle and MatchService.getPlayerCount() == 0,
		tostring(MatchService.getPhase()) .. "/" .. tostring(MatchService.getPlayerCount())
	)

	-- (3) 3D 현황판: 대기 현황 + 실제 세션 기록 상위 5명 / 기록 없으면 '경기 기록 없음'
	LobbyController.updateState({
		Phase = "Idle",
		ModeId = "FFA",
		PlayerCount = 0,
		MinPlayers = 2,
		MaxPlayers = 8,
		Participants = {},
		Scoreboard = {},
		SessionRecords = {},
	}, __localPlayer.UserId)
	check(
		"현황판(기록 없음): 대기 0 / 8명 · 빈 대기 문구 · '경기 기록 없음'",
		string.find(boardBody.Text, "대기 중 0 / 8명", 1, true) ~= nil
			and string.find(boardBody.Text, Config.Lobby.BoardEmptyWaitingText, 1, true) ~= nil
			and string.find(boardBody.Text, "경기 기록 없음", 1, true) ~= nil,
		boardBody.Text
	)
	local sessionState = {
		Phase = "Waiting",
		ModeId = "FFA",
		PlayerCount = 2,
		MinPlayers = 2,
		MaxPlayers = 8,
		Participants = { __localPlayer.UserId, 9001 },
		Scoreboard = {
			{ userId = __localPlayer.UserId, displayName = "나", teamId = "TeamA", score = 0, kills = 0, deaths = 0 },
			{ userId = 9001, displayName = "상대", teamId = "TeamB", score = 0, kills = 0, deaths = 0 },
		},
		SessionRecords = {
			{ userId = 9001, displayName = "상대", matches = 3, wins = 2, losses = 1, kills = 9, deaths = 4 },
			{ userId = __localPlayer.UserId, displayName = "나", matches = 3, wins = 2, losses = 1, kills = 5, deaths = 6 },
			{ userId = 7001, displayName = "관전자", matches = 0, wins = 0, losses = 0, kills = 0, deaths = 0 },
		},
	}
	LobbyController.updateState(sessionState, __localPlayer.UserId)
	check(
		"현황판: 대기 인원·이름·팀 색 표시",
		string.find(boardBody.Text, "대기 중 2 / 8명", 1, true) ~= nil
			and string.find(boardBody.Text, "나", 1, true) ~= nil
			and string.find(boardBody.Text, "상대", 1, true) ~= nil
			and string.find(boardBody.Text, "#22D3EE", 1, true) ~= nil
			and string.find(boardBody.Text, "#F59E0B", 1, true) ~= nil,
		boardBody.Text
	)
	check(
		"현황판: 세션 기록 — 처치 9 '상대' 1위 · 처치 5 '나' 2위 · 활동 없는 사람 제외",
		string.find(boardBody.Text, '1. <font color="#F8FAFC">상대</font>', 1, true) ~= nil
			and string.find(boardBody.Text, "처치 9 · 승 2", 1, true) ~= nil
			and string.find(boardBody.Text, '2. <font color="#22D3EE">나</font>', 1, true) ~= nil
			and string.find(boardBody.Text, "처치 5 · 승 2", 1, true) ~= nil
			and string.find(boardBody.Text, "관전자", 1, true) == nil,
		boardBody.Text
	)
	local manyRecords = {}
	for index = 1, 6 do
		table.insert(manyRecords, { userId = 8000 + index, displayName = "P" .. tostring(index), matches = 1, wins = 0, losses = 1, kills = index, deaths = 1 })
	end
	LobbyController.updateState({
		Phase = "Idle", ModeId = "FFA", PlayerCount = 0, MinPlayers = 2, MaxPlayers = 8,
		Participants = {}, Scoreboard = {}, SessionRecords = manyRecords,
	}, __localPlayer.UserId)
	check("현황판: 세션 기록 상위 최대 5명만 표시 (처치 6 P6 1위 · 6위 P1 없음)", string.find(boardBody.Text, "처치 6 · 승 0", 1, true) ~= nil and string.find(boardBody.Text, "5. ", 1, true) ~= nil and string.find(boardBody.Text, "6. ", 1, true) == nil and string.find(boardBody.Text, "P1", 1, true) == nil, boardBody.Text)

	-- (4) 전적 팝업: 실제 세션 기록(승·패·처치·사망) · 기록 없으면 '경기 기록 없음' (가짜 데이터 없음)
	LobbyController.updateState(sessionState, __localPlayer.UserId)
	LobbyController.toggleRecords()
	local recordsBody = lobbyGui:FindFirstChild("RecordsBody", true)
	check(
		"전적 팝업: 본인 줄 강조(▶) + 승·패·처치·사망 표시",
		string.find(recordsBody.Text, "▶ 나", 1, true) ~= nil
			and string.find(recordsBody.Text, "승 2 · 패 1 · 처치 5 · 사망 6", 1, true) ~= nil
			and string.find(recordsBody.Text, "상대", 1, true) ~= nil
			and string.find(recordsBody.Text, "승 2 · 패 1 · 처치 9 · 사망 4", 1, true) ~= nil,
		recordsBody.Text
	)
	LobbyController.updateState({
		Phase = "Idle", ModeId = "FFA", PlayerCount = 0, MinPlayers = 2, MaxPlayers = 8,
		Participants = {}, Scoreboard = {}, SessionRecords = {},
	}, __localPlayer.UserId)
	check("전적 팝업: 기록이 없으면 '경기 기록 없음'", string.find(recordsBody.Text, "경기 기록 없음", 1, true) ~= nil, recordsBody.Text)
	LobbyController.toggleRecords()
	check("전적 팝업 닫힘", LobbyController.isRecordsOpen() == false and lobbyGui:FindFirstChild("RecordsPanel", true).Visible == false)

	-- (5) 사운드 버튼: SoundService 음소거 토글 (실제 동작)
	SoundService.destroy()
	SoundService.init()
	local soundButton = lobbyGui:FindFirstChild("SoundButton", true)
	local sfxGroup = __soundHost:FindFirstChild("PulseSfxGroup")
	local musicGroup = __soundHost:FindFirstChild("PulseMusicGroup")
	check(
		"사운드 초기 상태: 음소거 아님 · SoundGroup 볼륨 1 · 버튼 '사운드 켬'",
		SoundService.isMuted() == false and sfxGroup ~= nil and sfxGroup.Volume == 1 and musicGroup ~= nil and musicGroup.Volume == 1 and soundButton.Text == "사운드 켬"
	)
	__fireSignal(soundButton, "Activated")
	check("사운드 버튼 1회 → 음소거 · SoundGroup 볼륨 0 · 버튼 '사운드 끔'", SoundService.isMuted() == true and sfxGroup.Volume == 0 and musicGroup.Volume == 0 and soundButton.Text == "사운드 끔")
	local originalClickId = Config.Sounds.ButtonClick.SoundId
	Config.Sounds.ButtonClick.SoundId = "rbxassetid://123456"
	SoundService.resetStats()
	check("음소거 중에는 소리 재생을 건너뜀", SoundService.play("ButtonClick", 5.0) == false and SoundService.getStats().skippedDisabled == 1)
	__fireSignal(soundButton, "Activated")
	check("사운드 버튼 2회 → 음소거 해제 · SoundGroup 볼륨 1 · 버튼 '사운드 켬'", SoundService.isMuted() == false and sfxGroup.Volume == 1 and musicGroup.Volume == 1 and soundButton.Text == "사운드 켬")
	check("음소거 해제 후에는 다시 재생됨", SoundService.play("ButtonClick", 5.1) == true)
	Config.Sounds.ButtonClick.SoundId = originalClickId
	SoundService.destroy()

	-- (6) 서버 세션 누적 기록(DataService) — 메모리 프로필 실제 값 · DataStore 실연동 없음
	DataService.init()
	local fakeChar = newCharacter()
	local fakePlayer = makePlayer(9101, "세션유저", fakeChar)
	fakePlayer.DisplayName = "세션유저"
	table.insert(__players._list, fakePlayer)
	DataService.loadProfile(fakePlayer)
	DataService.loadProfile(__localPlayer)
	DataService.recordMatchResult(fakePlayer, true, 7, 2)
	DataService.recordMatchResult(fakePlayer, false, 3, 5)
	local records = DataService.buildSessionRecords()
	local foundRecord = nil
	for _, record in records do
		if record.userId == 9101 then
			foundRecord = record
		end
	end
	check(
		"DataService.buildSessionRecords: 실제 메모리 전적(2경기 · 승 1 · 패 1 · 처치 10 · 사망 7)",
		foundRecord ~= nil and foundRecord.matches == 2 and foundRecord.wins == 1 and foundRecord.losses == 1 and foundRecord.kills == 10 and foundRecord.deaths == 7,
		foundRecord ~= nil and tostring(foundRecord.kills) or "nil"
	)
	table.remove(__players._list)
	DataService.releaseProfile(fakePlayer)

	-- (7) 로비 표시 중에도 카메라는 플레이어 추적 유지 (Custom · Humanoid)
	check("로비(광장) 표시 중 카메라 추적 유지(Custom · Humanoid)", __workspace.CurrentCamera.CameraType == Enum.CameraType.Custom and __workspace.CurrentCamera.CameraSubject ~= nil)
	LobbyController.destroy()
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
