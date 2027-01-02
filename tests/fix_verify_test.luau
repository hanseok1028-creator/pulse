--[[
	PULSE · 6단계 수정(v0.6.3-phase6) 검증 테스트
	────────────────────────────────────────────────────────────────────────
	run_fix_verify_test.py가 공용·서버·클라이언트 모듈과 스텁을 합쳐 실행합니다.

	검증 항목
	  [0] 버전 · 단계별 화면/입력 정책(SprintEnabled 포함) · HUD 배치 계산 · 실내 3D 허브 로비(104파트·코어·바퀴 달린 네온 링·터미널 4종·연습장 입구·무기 3종/캐릭터 전시·조명 전환) 설정과 생성 결과
	  [1] 카메라: 매치 시작 추적(Custom · CameraSubject=Humanoid) · 리스폰 재연결 · 로비 비고정
	  [2] 로비 자유 이동·점프 · 전투 입력 차단 · 매치 전환/복귀 시 입력 전환
	  [3] 에너지 HUD 하단 중앙 배치 · PC/모바일 여러 화면 크기에서 터치 버튼·HUD 겹침 없음
	  [4] 이동 상태 문구·조작법 안내 제거(소스 스캔 + 실제 GUI 텍스트 검사)
  [5] v0.6.3 실내 허브 로비 — 터미널 선택(자동 시작 금지) · 현황판/전적(실데이터) · 사운드 토글
  [6] v0.6.3 로비 달리기 허용 흐름 · PULSE 로고/모드/대기 인원/카운트다운 UI · 구매·스킨 문구 0 · 5해상도 겹침 0
]]

print("PULSE 6단계 수정(v0.6.3-phase6) 검증 테스트 시작")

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
print("[0] 버전 · 단계별 화면/입력 정책 · HUD 배치 계산 · 실내 3D 허브 로비(코어·터미널 4종·전시·조명 전환)")

check("Config.Version = 0.6.4-phase6", Config.Version == "0.6.4-phase6", Config.Version)
check("Constants.Version = Config.Version (0.6.4-phase6)", Constants.Version == Config.Version and Constants.Version == "0.6.4-phase6", Constants.Version)
check("Phase는 6 유지", Config.Phase == 6, Config.Phase)
local configOk, configIssues = Config.validate()
check("Config.validate() 통과 (문제 0)", configOk == true and #configIssues == 0, #configIssues)

for _, phase in { "Idle", "Waiting", "Returning" } do
	local policy = Config.getPhaseUiPolicy(phase)
	check(
		"정책 " .. phase .. ": 로비 표시 · HUD 숨김 · 이동 + 달리기 허용(전투 차단)",
		policy.LobbyVisible == true
			and policy.HudVisible == false
			and policy.InputVisible == true
			and policy.MovementEnabled == true
			and policy.CombatEnabled == false
			and policy.SprintEnabled == true
			and policy.CameraFollow == true
	)
end
for _, phase in { "Starting", "Countdown" } do
	local policy = Config.getPhaseUiPolicy(phase)
	check(
		"정책 " .. phase .. ": HUD 표시 · 입력 잠금(전투 버튼은 표시 유지 · 달리기 잠금)",
		policy.LobbyVisible == false
			and policy.HudVisible == true
			and policy.InputVisible == true
			and policy.MovementEnabled == false
			and policy.CombatEnabled == true
			and policy.SprintEnabled == false
			and policy.CameraFollow == true
	)
end
do
	local policy = Config.getPhaseUiPolicy("InProgress")
	check(
		"정책 InProgress: HUD · 이동·달리기·전투 입력 모두 허용",
		policy.LobbyVisible == false
			and policy.HudVisible == true
			and policy.InputVisible == true
			and policy.MovementEnabled == true
			and policy.CombatEnabled == true
			and policy.SprintEnabled == true
			and policy.CameraFollow == true
	)
	for _, phase in { "Ended", "Result" } do
		local endPolicy = Config.getPhaseUiPolicy(phase)
		check(
			"정책 " .. phase .. ": 결과 화면 · 입력 차단(달리기 포함)",
			endPolicy.LobbyVisible == false
				and endPolicy.HudVisible == false
				and endPolicy.InputVisible == false
				and endPolicy.MovementEnabled == false
				and endPolicy.CombatEnabled == false
				and endPolicy.SprintEnabled == false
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
	local function near(a: number, b: number, tol: number?): boolean
		return math.abs(a - b) <= (tol or 0.01)
	end
	local roleCounts: { [string]: number } = {}
	local portalGlow: { [string]: number } = {}
	local portalPad: { [string]: number } = {}
	local portalSign: { [string]: number } = {}
	local weaponCount: { [string]: number } = {}
	local weaponSignCount: { [string]: number } = {}
	local weaponColors: { [string]: { [string]: boolean } } = {}
	local caseCount: { [string]: number } = {}
	local pulseSignCount, boardScreenCount, labelSignCount = 0, 0, 0
	local floorPart, coreBase, coreColumn, stageSign, skylightPart = nil, nil, nil, nil, nil
	local minZ, maxZ = math.huge, -math.huge
	local ceilingCount, trimCount, pillarCount, decorCount, inlayCount, portalStructCount = 0, 0, 0, 0, 0, 0
	local solidLookup = { Floor = true, Wall = true, Pillar = true, CoreBase = true, Platform = true, Stage = true, Pedestal = true }
	local solidCount = 0
	local bannedShop = { "구매", "스킨", "가격", "장착", "상점", "보석", "젬", "다이아", "코인" }
	local shopFinding = ""
	local spokeCount, arrowBarCount, spawnRimCount = 0, 0, 0
	for _, part in lobby.StageParts do
		roleCounts[part.Role] = (roleCounts[part.Role] or 0) + 1
		if solidLookup[part.Role] == true then
			solidCount += 1
		end
		if part.Role == "Floor" then
			floorPart = part
		elseif part.Role == "CoreBase" then
			coreBase = part
		elseif part.Role == "Core" and (coreColumn == nil or part.Size.X > coreColumn.Size.X) then
			coreColumn = part
		elseif part.Role == "Skylight" then
			skylightPart = part
		elseif part.Role == "Ceiling" then
			ceilingCount += 1
		elseif part.Role == "Trim" then
			trimCount += 1
		elseif part.Role == "Pillar" then
			pillarCount += 1
		elseif part.Role == "Decor" then
			decorCount += 1
			if string.sub(part.Name, 1, 12) == "Decor_Spoke_" then
				spokeCount += 1
			elseif string.sub(part.Name, 1, 12) == "Decor_Arrow_" then
				arrowBarCount += 1
			elseif part.Name == "Decor_SpawnRim" then
				spawnRimCount += 1
			end
		elseif part.Role == "Inlay" then
			inlayCount += 1
		elseif part.Role == "Portal" then
			portalStructCount += 1
		elseif part.Role == "Case" and part.WeaponId ~= nil then
			caseCount[part.WeaponId] = (caseCount[part.WeaponId] or 0) + 1
		end
		if part.Role == "PortalGlow" and part.PortalMode ~= nil then
			portalGlow[part.PortalMode] = (portalGlow[part.PortalMode] or 0) + 1
		elseif part.Role == "PortalPad" and part.PortalMode ~= nil then
			portalPad[part.PortalMode] = (portalPad[part.PortalMode] or 0) + 1
		elseif part.Role == "PortalSign" and part.PortalMode ~= nil then
			portalSign[part.PortalMode] = (portalSign[part.PortalMode] or 0) + 1
		end
		if part.Role == "Weapon" and part.WeaponId ~= nil then
			weaponCount[part.WeaponId] = (weaponCount[part.WeaponId] or 0) + 1
			weaponColors[part.WeaponId] = weaponColors[part.WeaponId] or {}
			weaponColors[part.WeaponId][part.Color] = true
		end
		if part.Role == "WeaponSign" and part.WeaponId ~= nil then
			weaponSignCount[part.WeaponId] = (weaponSignCount[part.WeaponId] or 0) + 1
		end
		if part.Surface == "Pulse" then
			pulseSignCount += 1
		elseif part.Surface == "Board" then
			boardScreenCount += 1
		elseif part.Surface == "Label" then
			labelSignCount += 1
			if part.Name == "Stage_Sign" then
				stageSign = part
			end
		end
		minZ = math.min(minZ, part.Position.Z)
		maxZ = math.max(maxZ, part.Position.Z)
		for _, field in { part.Label, part.Sublabel } do
			if type(field) == "string" then
				for _, token in bannedShop do
					if string.find(field, token, 1, true) ~= nil then
						shopFinding ..= part.Name .. ":" .. token .. " "
					end
				end
			end
		end
	end
	for _, portal in lobby.Portals do
		for _, token in bannedShop do
			if string.find(portal.Title .. portal.Tagline, token, 1, true) ~= nil then
				shopFinding ..= portal.ModeId .. ":" .. token .. " "
			end
		end
	end

	-- PULSE NEXUS 파트 예산 · 원형 아트리움 구조 (GRID와 정반대 계열)
	check("PULSE NEXUS 파트 114개 (105~130 이내 · MaxLobbyStageParts 130 이하)", #lobby.StageParts == 114 and #lobby.StageParts >= 105 and #lobby.StageParts <= 130 and lobby.MaxLobbyStageParts == 130 and #lobby.StageParts <= lobby.MaxLobbyStageParts, #lobby.StageParts)
	check("단단한 파트 23개(Floor 1·Wall 12·Pillar 4·CoreBase 1·Platform 1·Stage 1·Pedestal 3)만 충돌", solidCount == 23 and (roleCounts["Floor"] or 0) == 1 and (roleCounts["Wall"] or 0) == 12 and (roleCounts["Pillar"] or 0) == 4 and (roleCounts["CoreBase"] or 0) == 1 and (roleCounts["Platform"] or 0) == 1 and (roleCounts["Stage"] or 0) == 1 and (roleCounts["Pedestal"] or 0) == 3, solidCount)
	check("원형 펄 바닥: Cylinder 지름 116 · 두께 2 · 윗면 Y = Center.Y(0) · 색 #E2E8F0 (GRID 바닥 #1E293B와 다름)", floorPart ~= nil and floorPart.Shape == "Cylinder" and floorPart.Size.X == 2 and floorPart.Size.Y == 116 and floorPart.Size.Z == 116 and near(floorPart.Position.Y + floorPart.Size.X / 2, lobby.Center.Y) and floorPart.Color == "#E2E8F0" and floorPart.Color ~= Config.Maps.GRID.FloorColor)
	check("아트리움 설정: 반지름 58 · 12각 외벽 · 외벽 높이 28 · 바운딩 120×120×30", lobby.AtriumRadius == 58 and lobby.AtriumSegments == 12 and lobby.AtriumWallHeight == 28 and lobby.Size.X == 120 and lobby.Size.Z == 120 and lobby.Size.Y == 30)
	check("로비 전체가 GRID 경기장 밖(북쪽 Z < -56)", maxZ < -Config.Maps.GRID.Size.Z / 2 and minZ < maxZ, string.format("z %.1f..%.1f", minZ, maxZ))
	local wallOk, wallRotOk = true, true
	local wallSpacingOk = true
	local wallAngles: { number } = {}
	for _, part in lobby.StageParts do
		if part.Role == "Wall" then
			local dx = part.Position.X - lobby.Center.X
			local dz = part.Position.Z - lobby.Center.Z
			local radius = math.sqrt(dx * dx + dz * dz)
			if not near(radius, 57.2) or part.Size.Y ~= 28 or part.Color ~= "#F8FAFC" or part.Material ~= "SmoothPlastic" then
				wallOk = false
			end
			if part.Rotation == nil then
				wallRotOk = false
			else
				local expected = -math.deg(math.atan2(dx, -dz))
				local diff = ((part.Rotation.Y - expected + 180) % 360) - 180
				if math.abs(diff) > 0.05 then
					wallRotOk = false
				end
			end
			table.insert(wallAngles, math.deg(math.atan2(dx, -dz)) % 360)
		end
	end
	table.sort(wallAngles)
	for index = 1, #wallAngles do
		local nextAngle = if index < #wallAngles then wallAngles[index + 1] else wallAngles[1] + 360
		if math.abs((nextAngle - wallAngles[index]) - 30) > 0.05 then
			wallSpacingOk = false
		end
	end
	check("12각 화이트 원주 외벽: 반지름 57.2 원주에 30° 간격 · 높이 28 · #F8FAFC · 원주 접선 회전", wallOk and wallRotOk and wallSpacingOk and #wallAngles == 12, tostring(#wallAngles))
	check("하늘빛 유리 스카이라이트 1개: Glass · #BAE6FD · 지름 112 · 천장 Y 29.4 · 반투명", skylightPart ~= nil and (roleCounts["Skylight"] or 0) == 1 and skylightPart.Shape == "Cylinder" and skylightPart.Material == "Glass" and skylightPart.Color == "#BAE6FD" and skylightPart.Size.Y == 112 and skylightPart.Position.Y >= 28.5 and skylightPart.Position.Y <= 30 and skylightPart.Transparency ~= nil and skylightPart.Transparency > 0.2 and skylightPart.Transparency < 0.8)
	local gridNavy = { ["#0F172A"] = true, ["#1E293B"] = true, ["#1D4E73"] = true }
	local navyClash, nonWhiteStructure = "", ""
	for _, part in lobby.StageParts do
		if part.Role == "Floor" or part.Role == "Wall" or part.Role == "Pillar" or part.Role == "Ceiling" or part.Role == "Skylight" or part.Role == "CoreBase" or part.Role == "Platform" or part.Role == "Stage" then
			if gridNavy[part.Color] == true then
				navyClash ..= part.Name .. ":" .. part.Color .. " "
			end
		end
	end
	for _, part in lobby.StageParts do
		if part.Role == "Wall" or part.Role == "Pillar" or part.Role == "Ceiling" or part.Role == "Platform" or part.Role == "Stage" or part.Role == "CoreBase" then
			if part.Color ~= "#F8FAFC" and part.Color ~= "#E2E8F0" and part.Color ~= "#E0F2FE" and part.Color ~= "#F0F9FF" then
				nonWhiteStructure ..= part.Name .. ":" .. part.Color .. " "
			end
		end
	end
	check("로비 구조(바닥·벽·기둥·천장·코어 베이스·단)가 GRID 네이비(#0F172A/#1E293B/#1D4E73)와 겹치지 않음", navyClash == "", navyClash)
	check("로비 건축물(벽·기둥·천장 리브·단·코어 베이스)은 화이트/펄 톤(#F8FAFC·#E2E8F0·#F0F9FF)", nonWhiteStructure == "", nonWhiteStructure)
	check("천장 화이트 구조 리브 6 · 벽면 네온 트림 4 · 화이트 기둥 4", ceilingCount == 6 and trimCount == 4 and pillarCount == 4, string.format("rib %d / trim %d / pillar %d", ceilingCount, trimCount, pillarCount))
	local ribYOk = true
	for _, part in lobby.StageParts do
		if part.Role == "Ceiling" then
			if part.Position.Y < 28 or part.Position.Y > 29 or part.Color ~= "#F8FAFC" then
				ribYOk = false
			end
		elseif part.Role == "Trim" then
			if part.Material ~= "Neon" or part.Color ~= "#22D3EE" and part.Color ~= "#38BDF8" then
				ribYOk = false
			end
		elseif part.Role == "Pillar" then
			if part.Size.Y < 28 then
				ribYOk = false
			end
		end
	end
	check("천장 리브는 천장 높이(Y 28~29)의 화이트 빔 · 트림은 청록/블루 Neon · 기둥 높이 28", ribYOk)

	-- 중앙 에너지 코어 + 흰 PULSE 간판
	check(
		"중앙 에너지 코어: 흰 원형 베이스(반지름 8 · 중앙 0,0,-170 · Metal) + 2중 발광 기둥 + 기울어진 링 2 + 발광 디스크",
		coreBase ~= nil and coreBase.Position.X == 0 and coreBase.Position.Z == -170 and coreBase.Shape == "Cylinder" and coreBase.Size.Y == 16 and coreBase.Color == "#F8FAFC"
			and coreColumn ~= nil and coreColumn.Position.X == 0 and coreColumn.Position.Z == -170 and coreColumn.Size.X >= 20 and coreColumn.Material == "Neon"
			and (roleCounts["Core"] or 0) == 2 and (roleCounts["CoreRing"] or 0) == 2 and (roleCounts["CoreGlow"] or 0) == 1
	)
	local ringTilted = 0
	for _, part in lobby.StageParts do
		if part.Role == "CoreRing" and part.Rotation ~= nil and (part.Rotation.X ~= 0 or part.Rotation.Z ~= 0) and part.Material == "Neon" then
			ringTilted += 1
		end
	end
	check("코어 홀로그램 링 2개가 기울어져 감쌈(Rotation X·Z ≠ 0)", ringTilted == 2, ringTilted)
	check("코어 위 흰 간판 PULSE 로고 1개(Surface=Pulse · 흰 바탕 #F8FAFC · 높이 22~27 · 중앙)", pulseSignCount == 1 and (function(): boolean
		for _, part in lobby.StageParts do
			if part.Surface == "Pulse" then
				return part.Position.X == 0 and part.Position.Z == -170 and part.Position.Y >= 22 and part.Position.Y <= 27 and part.Color == "#F8FAFC"
			end
		end
		return false
	end)())
	check("코어 조명 설정: CoreLightColor #22D3EE · 밝기/범위 양수 · 로고 글자 #0369A1 / 외곽선 #38BDF8", lobby.CoreLightColor == "#22D3EE" and lobby.CoreLightBrightness > 0 and lobby.CoreLightRange > 0 and lobby.SignTextColor == "#0369A1" and lobby.SignStrokeColor == "#38BDF8")

	-- 바닥 인레이·방사형 스트립·화살표·스폰
	check("바닥 동심원 인레이 7(Cylinder 6 + 스폰 원판 1) · 방사형 발광 스트립 6 · 화살표 막대 8 · 스폰 림 1 = Decor 15", inlayCount == 7 and decorCount == 15 and spokeCount == 6 and arrowBarCount == 8 and spawnRimCount == 1, string.format("inlay %d / decor %d / spoke %d / arrow %d", inlayCount, decorCount, spokeCount, arrowBarCount))
	local spokeOk = true
	for _, part in lobby.StageParts do
		if string.sub(part.Name, 1, 12) == "Decor_Spoke_" then
			if part.Role ~= "Decor" or part.Material ~= "Neon" or part.Color ~= "#22D3EE" and part.Color ~= "#38BDF8" or part.Rotation == nil or part.Position.Y > 0.5 then
				spokeOk = false
			end
		end
	end
	check("방사형 스트립 6개는 청록/블루 Neon · 바닥 높이(Y ≤ 0.5) · 회전(CFrame) 파트", spokeOk)

	-- 4모드 독립 홀로그램 키오스크
	check(
		"터미널 4종 모두 독립 홀로그램 키오스크: 구조물(Portal) 9 · 발광 패널 4 · 발판 4 · 안내판 4",
		#lobby.Portals == 4 and portalStructCount == 9
			and portalGlow["FFA"] == 1 and portalGlow["Duel"] == 1 and portalGlow["Duo"] == 1 and portalGlow["Practice"] == 1
			and portalPad["FFA"] == 1 and portalPad["Duel"] == 1 and portalPad["Duo"] == 1 and portalPad["Practice"] == 1
			and portalSign["FFA"] == 1 and portalSign["Duel"] == 1 and portalSign["Duo"] == 1 and portalSign["Practice"] == 1
	)
	local portalFFASpec = Config.getLobbyPortal("FFA")
	local portalDuelSpec = Config.getLobbyPortal("Duel")
	local portalDuoSpec = Config.getLobbyPortal("Duo")
	local portalPracticeSpec = Config.getLobbyPortal("Practice")
	check("터미널 4종 색 구분 (FFA 파랑 #38BDF8 · 1대1 보라 #A78BFA · 2대2 초록 #34D399 · 연습장 주황 #F59E0B)",
		portalFFASpec ~= nil and portalFFASpec.Color == "#38BDF8" and portalDuelSpec ~= nil and portalDuelSpec.Color == "#A78BFA" and portalDuoSpec ~= nil and portalDuoSpec.Color == "#34D399" and portalPracticeSpec ~= nil and portalPracticeSpec.Color == "#F59E0B")
	check(
		"원형 배치: FFA 북서(-23.395,-199.944) · 1대1 북쪽 중앙(0,-208 · 단상 윗면 0.5) · 2대2 북동(23.395,-199.944) · 연습장 동쪽(38,-170)",
		portalFFASpec ~= nil and near(portalFFASpec.PadPosition.X, -23.395) and near(portalFFASpec.PadPosition.Z, -199.944) and portalFFASpec.PadPosition.Y == 0
			and portalDuelSpec ~= nil and near(portalDuelSpec.PadPosition.X, 0) and near(portalDuelSpec.PadPosition.Z, -208) and portalDuelSpec.PadPosition.Y == 0.5
			and portalDuoSpec ~= nil and near(portalDuoSpec.PadPosition.X, 23.395) and near(portalDuoSpec.PadPosition.Z, -199.944) and portalDuoSpec.PadPosition.Y == 0
			and portalPracticeSpec ~= nil and near(portalPracticeSpec.PadPosition.X, 38) and near(portalPracticeSpec.PadPosition.Z, -170) and portalPracticeSpec.PadPosition.Y == 0
	)
	local padRadiusOk = true
	for _, portal in lobby.Portals do
		local dx = portal.PadPosition.X - lobby.Center.X
		local dz = portal.PadPosition.Z - lobby.Center.Z
		if not near(math.sqrt(dx * dx + dz * dz), 38) then
			padRadiusOk = false
		end
	end
	check("모든 터미널 발판은 아트리움 중심에서 반지름 38에 배치", padRadiusOk)
	local kioskRadiusOk, kioskFaceOk, kioskPanelColors = true, true, true
	local practiceSignRotated = false
	for _, part in lobby.StageParts do
		if part.Role == "PortalGlow" or part.Role == "PortalSign" then
			local dx = part.Position.X - lobby.Center.X
			local dz = part.Position.Z - lobby.Center.Z
			if not near(math.sqrt(dx * dx + dz * dz), 44) then
				kioskRadiusOk = false
			end
			if part.Rotation == nil then
				kioskFaceOk = false
			else
				local expected = -math.deg(math.atan2(dx, -dz))
				local diff = ((part.Rotation.Y - expected + 180) % 360) - 180
				if math.abs(diff) > 0.05 then
					kioskFaceOk = false
				end
			end
			if part.Role == "PortalSign" and part.Color ~= "#F8FAFC" then
				kioskPanelColors = false
			end
			if part.Name == "PortalSign_Practice" then
				practiceSignRotated = part.Rotation ~= nil and part.Rotation.Y == -90
			end
		end
	end
	check("키오스크 패널·안내판은 반지름 44에 서서 중심을 향함(로컬 +Z = 중심 방향 회전)", kioskRadiusOk and kioskFaceOk)
	check("안내판 4개는 흰 바탕(#F8FAFC) · 연습장 안내판은 서쪽(-X)을 향함(Rotation Y = -90)", kioskPanelColors and practiceSignRotated)
	check("연습장 입구: 제목 연습장 · 설명 무기·이동 자유 연습 · 발광 아치 게이트(기둥 2 + 상단보)", portalPracticeSpec ~= nil and portalPracticeSpec.Title == "연습장" and portalPracticeSpec.Tagline == "무기·이동 자유 연습" and (function(): boolean
		local posts, top, glow = 0, false, false
		for _, part in lobby.StageParts do
			if part.Role == "Portal" and string.sub(part.Name, 1, 15) == "Portal_Practice" then
				if string.find(part.Name, "Post", 1, true) ~= nil then
					posts += 1
				elseif string.find(part.Name, "Top", 1, true) ~= nil then
					top = true
				end
			elseif part.Role == "PortalGlow" and part.PortalMode == "Practice" then
				glow = part.Position.X > 40 and part.Size.Y >= 6
			end
		end
		return posts == 2 and top and glow
	end)())
	for _, portal in lobby.Portals do
		local inside = Config.findLobbyPortal(portal.PadPosition.X, portal.PadPosition.Y + 3, portal.PadPosition.Z) == portal.ModeId
		check("터미널 발판 판정 " .. portal.ModeId .. " (반경 " .. tostring(portal.TriggerRadius) .. ")", inside)
		check("터미널 발판 바로 밖은 판정 없음 " .. portal.ModeId, Config.findLobbyPortal(portal.PadPosition.X + portal.TriggerRadius + 0.5, portal.PadPosition.Y + 3, portal.PadPosition.Z) == nil)
	end
	check("1대1 단상(Platform) 윗면 0.5에 발판이 있어 위에 서면 판정됨", Config.findLobbyPortal(0, 0.5 + 3, -208) == "Duel" and Config.findLobbyPortal(0, 0.5 + 0.2, -208) == "Duel")
	check("스폰 자리(남쪽 원판)는 어느 터미널 발판도 아님", Config.findLobbyPortal(0, 4, -144) == nil and Config.findLobbyPortal(0, 4, -150) == nil)

	-- 무기 3종 전시 (유리 진열 케이스 · 구매·스킨·가격·장착 없음)
	check("전시 무기 3종(BLASTER·RAPID·CHARGER) 모두 조형물 3파트 이상 + 이름표(WeaponSign) + 페데스탈 + 유리 케이스 2",
		#lobby.WeaponDisplay == 3 and (roleCounts["Weapon"] or 0) == 11 and (roleCounts["WeaponSign"] or 0) == 3 and (roleCounts["Pedestal"] or 0) == 3 and (roleCounts["PedestalGlow"] or 0) == 3
			and (weaponCount["BLASTER"] or 0) == 3 and (weaponCount["RAPID"] or 0) == 4 and (weaponCount["CHARGER"] or 0) == 4
			and weaponSignCount["BLASTER"] == 1 and weaponSignCount["RAPID"] == 1 and weaponSignCount["CHARGER"] == 1
			and caseCount["BLASTER"] == 2 and caseCount["RAPID"] == 2 and caseCount["CHARGER"] == 2
			and (roleCounts["Case"] or 0) == 6)
	check("전시 무기 색 구분: BLASTER 시안(#22D3EE) · RAPID 블루-화이트(#38BDF8·#F8FAFC) · CHARGER 보라-시안(#A78BFA·#22D3EE)",
		weaponColors["BLASTER"] ~= nil and weaponColors["BLASTER"]["#22D3EE"] == true
			and weaponColors["RAPID"] ~= nil and weaponColors["RAPID"]["#38BDF8"] == true and weaponColors["RAPID"]["#F8FAFC"] == true
			and weaponColors["CHARGER"] ~= nil and weaponColors["CHARGER"]["#A78BFA"] == true and weaponColors["CHARGER"]["#22D3EE"] == true)
	local caseGlassOk = true
	for _, part in lobby.StageParts do
		if part.Role == "Case" then
			if part.Material ~= "Glass" or part.Color ~= "#BAE6FD" or part.Shape ~= "Block" then
				caseGlassOk = false
			end
		end
	end
	check("진열 케이스 6개 모두 반투명 유리(Glass · #BAE6FD) — 후면·상단만 덮고 앞(동쪽)은 열려 있음", caseGlassOk)
	check("무기 이름표 문구: BLASTER / RAPID / CHARGER (Surface=Label · 흰 바탕 · 동쪽을 향함 Rotation Y = 90)",
		(function(): boolean
			local found = { BLASTER = false, RAPID = false, CHARGER = false }
			for _, part in lobby.StageParts do
				if part.Role == "WeaponSign" and part.WeaponId ~= nil and part.Surface == "Label" and part.Label == part.WeaponId and part.Color == "#F8FAFC" and part.Rotation ~= nil and part.Rotation.Y == 90 and part.Position.X > -44 and part.Position.X < -41 then
					found[part.WeaponId] = true
				end
			end
			return found.BLASTER and found.RAPID and found.CHARGER
		end)())
	local pedestalOk = true
	for _, part in lobby.StageParts do
		if part.Role == "Pedestal" then
			if part.Shape ~= "Cylinder" or part.Color ~= "#F8FAFC" or part.Size.X ~= 1.2 or part.Position.X ~= -44 then
				pedestalOk = false
			end
		end
	end
	check("흰 페데스탈 3개(반지름 1.5 · 높이 1.2 · Metal #F8FAFC · 서쪽 X=-44 · Z=-194/-170/-146)", pedestalOk)
	check("캐릭터 전시: 흰 원형 스테이지(반지름 4 · -34,-170 · 윗면 0.5) + 하늘빛 링 조명(Stage_Halo · Stage_HaloCore · Stage_GlowRim) + 흰 이름표 '캐릭터 전시'",
		stageSign ~= nil and stageSign.Label == "캐릭터 전시" and stageSign.Color == "#F8FAFC" and (roleCounts["StageFrame"] or 0) == 4
			and (function(): boolean
				local platformFound, haloFound, haloCoreFound, rimFound = false, false, false, false
				for _, part in lobby.StageParts do
					if part.Role == "Stage" then
						platformFound = part.Shape == "Cylinder" and part.Position.X == -34 and part.Position.Z == -170 and part.Size.Y == 8 and part.Color == "#F8FAFC" and part.Position.Y + part.Size.X / 2 == 0.5
					elseif part.Name == "Stage_Halo" then
						haloFound = part.Role == "StageFrame" and part.Material == "Neon" and part.Color == "#38BDF8" and part.Rotation ~= nil and part.Rotation.Z == -90 and part.Size.Y == 11
					elseif part.Name == "Stage_HaloCore" then
						haloCoreFound = part.Material == "SmoothPlastic" and part.Color == "#F0F9FF" and part.Rotation ~= nil and part.Rotation.Z == -90 and part.Size.Y == 9.4
					elseif part.Name == "Stage_GlowRim" then
						rimFound = part.Material == "Neon" and part.Shape == "Cylinder"
					end
				end
				return platformFound and haloFound and haloCoreFound and rimFound
			end)())
	check("이름표 4개(캐릭터 전시 + 무기 3종) + 3D 현황판 화면 1 + PULSE 로고 1", labelSignCount == 4 and boardScreenCount == 1 and pulseSignCount == 1, labelSignCount)
	check("전시·안내 문구에 구매·스킨·가격·장착 같은 상점 문구 없음", shopFinding == "", shopFinding)
	check("3D 현황판(남동쪽 · 스폰을 바라보는 -108°): 흰 프레임 #F8FAFC · 짙은 남색 화면 #0B1626 · 높이 6.4", (function(): boolean
		local frame, screen = nil, nil
		for _, part in lobby.StageParts do
			if part.Name == "LobbyBoard_Frame" then
				frame = part
			elseif part.Name == "LobbyBoard_Screen" then
				screen = part
			end
		end
		return frame ~= nil and near(frame.Position.X, 34.24) and near(frame.Position.Z, -138.88) and frame.Position.Y == 6.4 and frame.Rotation ~= nil and frame.Rotation.Y == -108 and frame.Color == "#F8FAFC"
			and screen ~= nil and screen.Color == "#0B1626" and screen.Surface == "Board" and screen.Rotation ~= nil and screen.Rotation.Y == -108
	end)())
	check("로비 스폰 자리 8곳은 남쪽 스폰 원판(중심 Z -144 · 반지름 8.6) 안", (function(): boolean
		local count = 0
		for _, spot in lobby.Spots do
			local worldZ = lobby.Center.Z + spot.Z
			local dist = math.sqrt(spot.X * spot.X + (worldZ - (-144)) * (worldZ - (-144)))
			if dist <= 8.6 then
				count += 1
			end
		end
		return count == 8
	end)())
end
do
	-- MapService가 만든 실제 PULSE NEXUS 아트리움 파트(Workspace.PulseLobbyStage) 확인
	local lobby = Config.Lobby
	local folder = __workspace:FindFirstChild("PulseLobbyStage")
	check("Workspace.PulseLobbyStage 폴더 생성 · 파트 114개", folder ~= nil and #folder:GetChildren() == 114, folder ~= nil and #folder:GetChildren() or -1)
	local solidLookup = { Floor = true, Wall = true, Pillar = true, CoreBase = true, Platform = true, Stage = true, Pedestal = true }
	local solidCount, decorCount = 0, 0
	local decorFlagsOk = true
	local missingRole = 0
	local solidNames: { [string]: boolean } = {}
	local pointLightCount = 0
	local function countLights(parent: any): number
		local total = 0
		for _, child in parent:GetChildren() do
			if child.ClassName == "PointLight" then
				total += 1
			end
		end
		return total
	end
	for _, part in folder:GetChildren() do
		pointLightCount += countLights(part)
		local role = part:GetAttribute(Constants.Attributes.LobbyStageRole)
		if role == nil then
			missingRole += 1
		elseif solidLookup[role] == true then
			solidCount += 1
			solidNames[part.Name] = true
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
	check("단단한 파트 23개만 CanCollide=true (원형 바닥·원주 외벽 12·기둥 4·코어 베이스·1대1 단상·캐릭터 스테이지·페데스탈 3)", solidCount == 23 and decorCount == 91 and solidNames["Hub_Floor"] == true and solidNames["Hub_Wall_01"] == true and solidNames["Hub_Wall_12"] == true and solidNames["Nexus_Pillar_1"] == true and solidNames["Core_Base"] == true and solidNames["Terminal_Duel_Platform"] == true and solidNames["Stage_Platform"] == true and solidNames["Pedestal_BLASTER"] == true, tostring(solidCount) .. "/" .. tostring(decorCount))
	check("장식·네온·유리·전시 조형물 91파트는 CanCollide·CanQuery·CanTouch=false · CastShadow=false · 모든 파트에 역할 속성", decorFlagsOk and missingRole == 0, tostring(decorCount) .. "/" .. tostring(missingRole))
	check("PointLight 총 1개(코어 CoreLight만) — 모바일 예산 4개 이하", pointLightCount == 1, pointLightCount)

	-- 원형 펄 바닥 · 화이트 원주 외벽 · 유리 스카이트 · 화살표 파트 생성 확인
	local floorObj = folder:FindFirstChild("Hub_Floor")
	check("원형 바닥 파트: Cylinder · #E2E8F0 · SmoothPlastic · 반지름 58", floorObj ~= nil and floorObj.Shape == Enum.PartType.Cylinder and floorObj.Color.Hex == "#E2E8F0" and floorObj.Material == Enum.Material.SmoothPlastic and floorObj.Size.Y == 116 and floorObj.CFrame ~= nil and floorObj.CFrame.Position.Y == -1 and floorObj.CanCollide == true)
	local wallObj = folder:FindFirstChild("Hub_Wall_01")
	check("원주 외벽 파트: 화이트 #F8FAFC · 높이 28 · 회전 CFrame(원주 접선) · 북쪽(Z = -227.2)", wallObj ~= nil and wallObj.Color.Hex == "#F8FAFC" and wallObj.Size.Y == 28 and wallObj.CFrame ~= nil and math.abs(wallObj.CFrame.Position.X) < 0.01 and math.abs(wallObj.CFrame.Position.Z + 227.2) < 0.01)
	local skylightObj = folder:FindFirstChild("Nexus_Skylight")
	check("유리 스카이라이트 파트: Cylinder · Material Glass · 하늘빛 #BAE6FD · Transparency 0.45", skylightObj ~= nil and skylightObj.Shape == Enum.PartType.Cylinder and skylightObj.Material == Enum.Material.Glass and skylightObj.Color.Hex == "#BAE6FD" and skylightObj.Transparency == 0.45)

	local coreBasePart = folder:FindFirstChild("Core_Base")
	local coreRingA = folder:FindFirstChild("Core_Ring_A")
	local coreRingB = folder:FindFirstChild("Core_Ring_B")
	local coreGlowPart = folder:FindFirstChild("Core_GlowBase")
	check("에너지 코어 파트 생성: 베이스(Cylinder) · 기울어진 네온 링 2(Cylinder · CFrame) · 코어 기둥 2", coreBasePart ~= nil and coreBasePart.Shape == Enum.PartType.Cylinder and coreRingA ~= nil and coreRingA.Shape == Enum.PartType.Cylinder and coreRingB ~= nil and coreRingB.CFrame ~= nil and folder:FindFirstChild("Core_Column") ~= nil and folder:FindFirstChild("Core_InnerColumn") ~= nil)
	check("코어 발광(CoreGlow)에 CoreLight PointLight (시안 · CoreLightBrightness · CoreLightRange) 1개", coreGlowPart ~= nil and coreGlowPart:FindFirstChild("CoreLight") ~= nil and coreGlowPart:FindFirstChild("CoreLight").ClassName == "PointLight" and coreGlowPart:FindFirstChild("CoreLight").Color.Hex == Config.Lobby.CoreLightColor and coreGlowPart:FindFirstChild("CoreLight").Brightness == Config.Lobby.CoreLightBrightness and coreGlowPart:FindFirstChild("CoreLight").Range == Config.Lobby.CoreLightRange and #coreGlowPart:GetChildren() == 1)

	local spokeParts, arrowParts = 0, 0
	local spokeOk, arrowOk = true, true
	for _, part in folder:GetChildren() do
		if string.sub(part.Name, 1, 12) == "Decor_Spoke_" then
			spokeParts += 1
			local pos = if part.Position ~= nil then part.Position elseif part.CFrame ~= nil then part.CFrame.Position else nil
			if part.Material ~= Enum.Material.Neon or part.CanCollide ~= false or pos == nil or pos.Y > 0.5 or part.CFrame == nil then
				spokeOk = false
			end
		elseif string.sub(part.Name, 1, 12) == "Decor_Arrow_" then
			arrowParts += 1
			local pos = if part.Position ~= nil then part.Position elseif part.CFrame ~= nil then part.CFrame.Position else nil
			if part.Material ~= Enum.Material.Neon or part.CanCollide ~= false or pos == nil or pos.Y > 0.6 or part.CFrame == nil then
				arrowOk = false
			end
		end
	end
	check("바닥 방사형 발광 스트립 6개 생성(Decor_Spoke_* · Neon · 비충돌 · Y ≤ 0.5) + 스폰 림", spokeParts == 6 and spokeOk and folder:FindFirstChild("Decor_SpawnRim") ~= nil, spokeParts)
	check("터미널 앞 화살표 막대 8개 생성(Decor_Arrow_* · Neon · 비충돌 · 바닥 높이)", arrowParts == 8 and arrowOk, arrowParts)

	check("전시 무기 파트에 WeaponId 속성 (BLASTER·RAPID·CHARGER) · 유리 케이스 Glass", folder:FindFirstChild("Weapon_BLASTER_Body") ~= nil and folder:FindFirstChild("Weapon_BLASTER_Body"):GetAttribute(Constants.Attributes.LobbyWeaponId) == "BLASTER" and folder:FindFirstChild("Weapon_CHARGER_Barrel"):GetAttribute(Constants.Attributes.LobbyWeaponId) == "CHARGER" and folder:FindFirstChild("Weapon_RAPID_Body"):GetAttribute(Constants.Attributes.LobbyWeaponId) == "RAPID")
	local caseBackObj = folder:FindFirstChild("Case_BLASTER_Back")
	local caseTopObj = folder:FindFirstChild("Case_CHARGER_Top")
	check("유리 진열 케이스 파트: Glass 재질 · #BAE6FD · 투명 · WeaponId 속성", caseBackObj ~= nil and caseBackObj.Material == Enum.Material.Glass and caseBackObj.Color.Hex == "#BAE6FD" and caseBackObj.Transparency == 0.6 and caseBackObj:GetAttribute(Constants.Attributes.LobbyWeaponId) == "BLASTER" and caseTopObj ~= nil and caseTopObj.Material == Enum.Material.Glass and caseTopObj:GetAttribute(Constants.Attributes.LobbyWeaponId) == "CHARGER")

	local portalGlowFFA = folder:FindFirstChild("PortalGlow_FFA")
	local portalPadFFA = folder:FindFirstChild("PortalPad_FFA")
	local portalPadDuel = folder:FindFirstChild("PortalPad_Duel")
	local portalPadPractice = folder:FindFirstChild("PortalPad_Practice")
	check(
		"터미널 파트 속성 LobbyPortalMode (FFA·Duel·Practice)",
		portalGlowFFA ~= nil
			and portalGlowFFA:GetAttribute(Constants.Attributes.LobbyPortalMode) == "FFA"
			and portalPadFFA ~= nil
			and portalPadFFA:GetAttribute(Constants.Attributes.LobbyPortalMode) == "FFA"
			and portalPadDuel ~= nil
			and portalPadDuel:GetAttribute(Constants.Attributes.LobbyPortalMode) == "Duel"
			and portalPadPractice ~= nil
			and portalPadPractice:GetAttribute(Constants.Attributes.LobbyPortalMode) == "Practice"
	)
	check("터미널 파트 CollectionService 태그 LobbyPortal", portalGlowFFA ~= nil and __collectionService:HasTag(portalGlowFFA, Constants.Tags.LobbyPortal) and portalPadFFA ~= nil and __collectionService:HasTag(portalPadFFA, Constants.Tags.LobbyPortal))
	check("터미널 4종 발광 패널에 PortalLight PointLight 없음(코어 1개만)", portalGlowFFA ~= nil and portalGlowFFA:FindFirstChild("PortalLight") == nil and folder:FindFirstChild("PortalGlow_Duo"):FindFirstChild("PortalLight") == nil and folder:FindFirstChild("PortalGlow_Practice"):FindFirstChild("PortalLight") == nil)

	-- 안내판 SurfaceGui: 터미널 4 · PULSE 1 · 현황판 1 · 이름표 4 = 10
	local signCount, surfaceTotal, labelSurfaces, pulseSurfaces, boardSurfaces = 0, 0, 0, 0, 0
	for _, child in folder:GetChildren() do
		local surface = child:FindFirstChildOfClass("SurfaceGui")
		if surface ~= nil then
			surfaceTotal += 1
			if surface.Name == "PortalSignSurface" then
				signCount += 1
			elseif surface.Name == "LabelSurface" then
				labelSurfaces += 1
			elseif surface.Name == "PulseSignSurface" then
				pulseSurfaces += 1
			elseif surface.Name == "BoardSurface" then
				boardSurfaces += 1
			end
		end
	end
	check("SurfaceGui 10개 (터미널 안내판 4 + PULSE 로고 1 + 현황판 1 + 이름표 4)", surfaceTotal == 10 and signCount == 4 and pulseSurfaces == 1 and boardSurfaces == 1 and labelSurfaces == 4, tostring(surfaceTotal) .. "/" .. tostring(signCount) .. "/" .. tostring(labelSurfaces))
	local pulseSurface = folder:FindFirstChild("Sign_Pulse"):FindFirstChildOfClass("SurfaceGui")
	local pulseTitle = if pulseSurface ~= nil then pulseSurface:FindFirstChild("PulseTitle") else nil
	local pulseUnderline = if pulseSurface ~= nil then pulseSurface:FindFirstChild("PulseUnderline") else nil
	check("코어 위 흰 간판 PULSE 로고 SurfaceGui Text = PULSE · 글자 #0369A1(SignTextColor) · 밑줄 #38BDF8(SignStrokeColor)", pulseTitle ~= nil and pulseTitle.Text == "PULSE" and pulseTitle.TextColor3.Hex == Config.Lobby.SignTextColor and pulseUnderline ~= nil and pulseUnderline.BackgroundColor3.Hex == Config.Lobby.SignStrokeColor)
	local ffaSign = folder:FindFirstChild("PortalSign_FFA"):FindFirstChildOfClass("SurfaceGui")
	check(
		"터미널 안내판 문구 — 개인전 FFA · 빠르게 전투를 시작하세요! (흰 바탕 위 짙은 글씨)",
		ffaSign ~= nil and string.find(ffaSign:FindFirstChild("SignTitle").Text, "개인전", 1, true) ~= nil and ffaSign:FindFirstChild("SignTagline").Text == "빠르게 전투를 시작하세요!"
			and ffaSign:FindFirstChild("SignTitle").TextColor3.Hex == Config.UI.LobbySignTextColor and ffaSign:FindFirstChild("SignTagline").TextColor3.Hex == Config.UI.LobbySignSubTextColor
	)
	local duelSign = folder:FindFirstChild("PortalSign_Duel"):FindFirstChildOfClass("SurfaceGui")
	local duoSign = folder:FindFirstChild("PortalSign_Duo"):FindFirstChildOfClass("SurfaceGui")
	local practiceSign = folder:FindFirstChild("PortalSign_Practice"):FindFirstChildOfClass("SurfaceGui")
	check(
		"터미널 안내판 4종 문구(1대1 · 2대2 · 연습장 = 무기·이동 자유 연습)",
		duelSign ~= nil
			and string.find(duelSign:FindFirstChild("SignTitle").Text, "1대1", 1, true) ~= nil
			and duoSign ~= nil
			and string.find(duoSign:FindFirstChild("SignTitle").Text, "2대2", 1, true) ~= nil
			and practiceSign ~= nil
			and string.find(practiceSign:FindFirstChild("SignTitle").Text, "연습장", 1, true) ~= nil
			and string.find(practiceSign:FindFirstChild("SignTagline").Text, "무기·이동 자유 연습", 1, true) ~= nil
	)
	local function labelSurfaceOf(partName: string): any
		local part = folder:FindFirstChild(partName)
		if part == nil then
			return nil
		end
		return part:FindFirstChildOfClass("SurfaceGui")
	end
	local blasterLabel = labelSurfaceOf("WeaponSign_BLASTER")
	local rapidLabel = labelSurfaceOf("WeaponSign_RAPID")
	local chargerLabel = labelSurfaceOf("WeaponSign_CHARGER")
	local stageLabel = labelSurfaceOf("Stage_Sign")
	check(
		"무기 이름표 SurfaceGui — BLASTER · RAPID · CHARGER (흰 바탕 + 짙은 글씨 + 강조색 테두리)",
		blasterLabel ~= nil and blasterLabel:FindFirstChild("LabelTitle", true) ~= nil and blasterLabel:FindFirstChild("LabelTitle", true).Text == "BLASTER" and string.find(blasterLabel:FindFirstChild("LabelSub", true).Text, "블래스터", 1, true) ~= nil
			and blasterLabel:FindFirstChild("LabelBackdrop", true) ~= nil and blasterLabel:FindFirstChild("LabelBackdrop", true).BackgroundColor3.Hex == Config.UI.LobbyLabelBackdropColor
			and blasterLabel:FindFirstChild("LabelTitle", true).TextColor3.Hex == Config.UI.LobbySignTextColor
			and blasterLabel:FindFirstChild("LabelSub", true).TextColor3.Hex == Config.UI.LobbySignSubTextColor
			and blasterLabel:FindFirstChild("LabelBackdrop", true):FindFirstChildOfClass("UIStroke").Color.Hex == "#22D3EE"
			and rapidLabel ~= nil and rapidLabel:FindFirstChild("LabelTitle", true).Text == "RAPID"
			and chargerLabel ~= nil and chargerLabel:FindFirstChild("LabelTitle", true).Text == "CHARGER" and chargerLabel:FindFirstChild("LabelBackdrop", true):FindFirstChildOfClass("UIStroke").Color.Hex == "#A78BFA"
	)
	check("캐릭터 전시 이름표 SurfaceGui — '캐릭터 전시' (흰 바탕)", stageLabel ~= nil and stageLabel:FindFirstChild("LabelTitle", true) ~= nil and stageLabel:FindFirstChild("LabelTitle", true).Text == "캐릭터 전시" and stageLabel:FindFirstChild("LabelBackdrop", true).BackgroundColor3.Hex == Config.UI.LobbyLabelBackdropColor)
	local boardSurface = folder:FindFirstChild("LobbyBoard_Screen"):FindFirstChildOfClass("SurfaceGui")
	check(
		"현황판 SurfaceGui — 헤더 '대기 현황' · 기본 본문 '경기 기록 없음'",
		boardSurface ~= nil
			and boardSurface:FindFirstChild("BoardHeader") ~= nil
			and string.find(boardSurface:FindFirstChild("BoardHeader").Text, "대기 현황", 1, true) ~= nil
			and boardSurface:FindFirstChild("BoardBody") ~= nil
			and string.find(boardSurface:FindFirstChild("BoardBody").Text, "경기 기록 없음", 1, true) ~= nil
	)

	-- 터미널 선택 강조 (MapService.setLobbyPortalSelected — 네온 패널·발판 투명도)
	check(
		"기본 선택 터미널 = FFA (발광 패널·발판 Transparency = 선택 값 · PortalSelected 속성 true)",
		math.abs(portalGlowFFA.Transparency - lobby.PortalSelectedTransparency) < 1e-6
			and portalGlowFFA:GetAttribute(Constants.Attributes.LobbyPortalSelected) == true
			and math.abs(portalPadFFA.Transparency - lobby.PadSelectedTransparency) < 1e-6
	)
	local portalGlowDuo = folder:FindFirstChild("PortalGlow_Duo")
	check(
		"선택되지 않은 터미널은 기본 투명도 · 속성 false",
		math.abs(portalGlowDuo.Transparency - lobby.PortalIdleTransparency) < 1e-6
			and math.abs(folder:FindFirstChild("PortalPad_Duo").Transparency - lobby.PadIdleTransparency) < 1e-6
			and portalGlowDuo:GetAttribute(Constants.Attributes.LobbyPortalSelected) == false
	)
	MapService.setLobbyPortalSelected("Duo")
	check(
		"Duo 선택 시 Duo만 밝게 강조 · FFA는 기본으로",
		math.abs(portalGlowDuo.Transparency - lobby.PortalSelectedTransparency) < 1e-6
			and portalGlowDuo:GetAttribute(Constants.Attributes.LobbyPortalSelected) == true
			and math.abs(portalGlowFFA.Transparency - lobby.PortalIdleTransparency) < 1e-6
			and portalGlowFFA:GetAttribute(Constants.Attributes.LobbyPortalSelected) == false
			and MapService.getSelectedLobbyPortal() == "Duo"
	)
	MapService.setLobbyStageVisible(false)
	check("로비 숨김: 파트 투명(1) · 코어 조명 끔 · SurfaceGui 꺼짐", portalGlowFFA.Transparency == 1 and coreGlowPart:FindFirstChild("CoreLight").Enabled == false and pulseSurface.Enabled == false and boardSurface.Enabled == false and blasterLabel.Enabled == false)
	MapService.setLobbyStageVisible(true)
	check(
		"로비 복귀: 파트·조명·안내판 복원 + 선택(Duo) 강조 유지",
		math.abs(portalGlowDuo.Transparency - lobby.PortalSelectedTransparency) < 1e-6
			and portalGlowDuo:GetAttribute(Constants.Attributes.LobbyPortalSelected) == true
			and coreGlowPart:FindFirstChild("CoreLight").Enabled == true
			and pulseSurface.Enabled == true
			and boardSurface.Enabled == true
			and blasterLabel.Enabled == true
	)

	-- 로비 스폰 자리 (남쪽 스폰 원판 8곳 · Y = 4)
	local spawnSpot = MapService.getLobbySpawnPoint(__localPlayer)
	check("로비 스폰 자리: 남쪽 스폰 원판 안(Z -147~-139 · Y = 4 · |X| ≤ 8) · 터미널 판정 없음", spawnSpot ~= nil and spawnSpot.Position.Z >= -147 and spawnSpot.Position.Z <= -139 and spawnSpot.Position.Y == 4 and math.abs(spawnSpot.Position.X) <= 8 and Config.findLobbyPortal(spawnSpot.Position.X, spawnSpot.Position.Y, spawnSpot.Position.Z) == nil, spawnSpot ~= nil and string.format("%.2f, %.2f, %.2f", spawnSpot.Position.X, spawnSpot.Position.Y, spawnSpot.Position.Z) or "nil")
	local allSpawnsOk = true
	for userId = 1, 16 do
		local fakePlayer = { UserId = userId }
		local point = MapService.getLobbySpawnPoint(fakePlayer)
		if point == nil then
			allSpawnsOk = false
		else
			local dz = point.Position.Z + 144
			if math.sqrt(point.Position.X * point.Position.X + dz * dz) > 8.6 then
				allSpawnsOk = false
			end
		end
	end
	check("8개 스폰 자리 모두 남쪽 스폰 원판(반지름 8.6) 안에 들어감", allSpawnsOk)

	-- 조명 전환 (PULSE NEXUS 밝은 낮 아트리움 ↔ 매치 GRID 아레나)
	local lightingStub = __lighting
	local lobbyLightingApplied = MapService.setLobbyLighting(true)
	check(
		"로비 조명 적용: 밝은 낮 아트리움(Brightness 2.8 · ClockTime 12 ≠ 0 · 밝은 푸른 Ambient · 하늘색 FogEnd 100000 · 옅은 Atmosphere)",
		lobbyLightingApplied == true
			and lightingStub.Brightness == Config.Lighting.Lobby.Brightness
			and lightingStub.Brightness >= 2.6
			and lightingStub.ClockTime == Config.Lighting.Lobby.ClockTime
			and lightingStub.ClockTime ~= 0
			and lightingStub.ClockTime >= 10 and lightingStub.ClockTime <= 14
			and math.abs(lightingStub.Ambient.R - Config.Lighting.Lobby.Ambient[1]) < 1e-6
			and math.abs(lightingStub.Ambient.G - Config.Lighting.Lobby.Ambient[2]) < 1e-6
			and math.abs(lightingStub.Ambient.B - Config.Lighting.Lobby.Ambient[3]) < 1e-6
			and lightingStub.Ambient.R >= 0.6
			and math.abs(lightingStub.OutdoorAmbient.B - Config.Lighting.Lobby.OutdoorAmbient[3]) < 1e-6
			and lightingStub.FogEnd == Config.Lighting.Lobby.FogEnd
			and lightingStub.FogEnd >= 5000
			and lightingStub:FindFirstChild("PulseLobbyAtmosphere") ~= nil
			and math.abs(lightingStub:FindFirstChild("PulseLobbyAtmosphere").Density - Config.Lighting.LobbyAtmosphere.Density) < 1e-6
			and lightingStub:FindFirstChild("PulseLobbyAtmosphere").Density <= 0.15
	)
	check("로비 조명은 매치(GRID) 프리셋보다 밝음(Brightness 2.8 > 2 · Ambient 0.62 > 0.35)", Config.Lighting.Lobby.Brightness > Config.Lighting.Match.Brightness and Config.Lighting.Lobby.Ambient[1] > Config.Lighting.Match.Ambient[1])
	MapService.setLobbyLighting(false)
	check(
		"매치 조명 복귀: Brightness 2 · ClockTime 14 · 기존 Ambient · Atmosphere 제거",
		lightingStub.Brightness == Config.Lighting.Match.Brightness
			and lightingStub.ClockTime == 14
			and math.abs(lightingStub.Ambient.R - Config.Lighting.Match.Ambient[1]) < 1e-6
			and math.abs(lightingStub.OutdoorAmbient.R - Config.Lighting.Match.OutdoorAmbient[1]) < 1e-6
			and lightingStub:FindFirstChild("PulseLobbyAtmosphere") == nil
	)
	MapService.setLobbyLighting(true)
	check("로비 복귀 시 다시 밝은 낮 아트리움 조명", lightingStub.Brightness == Config.Lighting.Lobby.Brightness and lightingStub.ClockTime == 12 and lightingStub:FindFirstChild("PulseLobbyAtmosphere") ~= nil)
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
-- [2] 로비 자유 이동 · 점프 · 달리기 · 전투 차단 · 매치 전환/복귀
-- ════════════════════════════════════════════════════════════════
print("[2] 로비 자유 이동 · 점프 · 달리기 · 전투 차단 · 매치 전환/복귀 입력 전환")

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
	-- 6.3: 달리기 입력은 전투 입력과 분리(로비·진행 중 켜짐 · 카운트다운·결과 꺼짐)
	InputController.setSprintEnabled(policy.SprintEnabled)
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
local sprintButton = touchGui:FindFirstChild("SprintButton")
check("조이스틱·점프·달리기 토글·대시·실드·공격 버튼 존재", joystickBase ~= nil and jumpButton ~= nil and sprintButton ~= nil and dashButton ~= nil and shieldButton ~= nil and fireButton ~= nil)

applyClientPolicy("Idle")
check("로비(Idle): 터치 GUI 표시 · 이동 입력 켜짐 · 전투 입력 꺼짐", InputController.isEnabled() == true and InputController.isCombatEnabled() == false and touchGui.Enabled == true and InputController.isVisible() == true)
check("로비: 조이스틱·점프·달리기 토글 버튼 보임 (달리기 = 로비에서도 켜짐)", joystickBase.Visible == true and jumpButton.Visible == true and sprintButton.Visible == true and InputController.isSprintEnabled() == true and InputController.isCombatEnabled() == false and sprintButton:FindFirstChild("SprintLabel").Text == "달리기")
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

-- 6.3: 로비 달리기 — 모바일 작은 토글 버튼 (전투 입력은 꺼진 상태에서도 달리기만 전송)
sendLog = {}
__fireSignal(sprintButton, "InputBegan", { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(0, 0, 0) })
check("로비: 달리기 토글 1회 → Sprint(true) 요청 + 켜짐 강조", #sendLog == 1 and sendLog[1].action == Constants.Actions.Sprint and sendLog[1].payload.sprinting == true and InputController.isSprinting() == true and sprintButton.BackgroundColor3.Hex == Config.UI.LobbySprintActiveColor, #sendLog)
__fireSignal(sprintButton, "InputBegan", { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(0, 0, 0) })
check("로비: 달리기 토글 2회 → Sprint(false) 요청 + 꺼짐 상태 복귀", #sendLog == 2 and sendLog[2].payload.sprinting == false and InputController.isSprinting() == false and sprintButton.BackgroundColor3.Hex == Config.UI.LobbySprintButtonColor)
__fireSignal(sprintButton, "InputBegan", { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(0, 0, 0) })
check("로비: 달리기 토글 3회 → 다시 켜짐", #sendLog == 3 and sendLog[3].payload.sprinting == true and InputController.isSprinting() == true)
__fireSignal(sprintButton, "InputBegan", { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(0, 0, 0) })
check("로비: 달리기 꺼 둔 뒤에도 공격·대시·실드·무기 요청은 계속 차단", InputController.isSprinting() == false and InputController.isCombatEnabled() == false)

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
-- 6.3: init.server와 같은 로비 달리기 허용 검사기 — 로비(Idle/Waiting/Returning)에서 Sprint만 허용
ActionService.setLobbySprintChecker(function(_player: any): boolean
	local phaseNow = MatchService.getPhase()
	return phaseNow == Constants.MatchPhase.Idle or phaseNow == Constants.MatchPhase.Waiting or phaseNow == Constants.MatchPhase.Returning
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

-- 6.3: 서버 — 로비(Idle)에서 달리기(Sprint)만 허용 (걷기 16 ↔ 달리기 22), 전투 액션은 계속 차단
MovementService.onCharacterAdded(__localPlayer)
check("로비 캐릭터 기본 이동 속도 16 · 점프 50", humB.WalkSpeed == Config.Movement.WalkSpeed and humB.JumpPower == Config.Movement.JumpPower and MovementService.isSprinting(__localPlayer) == false)
local lobbySprintResp = ActionService.handle(__localPlayer, { action = Constants.Actions.Sprint, payload = { sprinting = true } })
check("서버: 로비(Idle) Sprint(true) 허용 → 달리기 속도 22", lobbySprintResp.ok == true and lobbySprintResp.code == Constants.Errors.Ok and MovementService.isSprinting(__localPlayer) == true and humB.WalkSpeed == Config.Movement.SprintSpeed, tostring(lobbySprintResp.code) .. "/" .. tostring(humB.WalkSpeed))
local lobbySprintOffResp = ActionService.handle(__localPlayer, { action = Constants.Actions.Sprint, payload = { sprinting = false } })
check("서버: 로비 Sprint(false) → 걷기 속도 16 복귀", lobbySprintOffResp.ok == true and lobbySprintOffResp.code == Constants.Errors.Ok and MovementService.isSprinting(__localPlayer) == false and humB.WalkSpeed == Config.Movement.WalkSpeed, tostring(humB.WalkSpeed))
local lobbySwitchResp = ActionService.handle(__localPlayer, { action = Constants.Actions.SwitchWeapon, payload = { weaponId = "RAPID" } })
local lobbyChargeResp = ActionService.handle(__localPlayer, { action = Constants.Actions.ChargeStart })
local lobbyDashRespIsolated = ActionService.handle(__localPlayer, { action = Constants.Actions.Dash, payload = { direction = { X = 1, Y = 0, Z = 0 } } })
check("서버: 로비 Sprint가 허용돼도 대시·무기 교체·충전은 NOT_IN_MATCH로 차단", lobbyDashRespIsolated.ok == false and lobbyDashRespIsolated.code == Constants.Errors.NotInMatch and lobbySwitchResp.ok == false and lobbySwitchResp.code == Constants.Errors.NotInMatch and lobbyChargeResp.ok == false and lobbyChargeResp.code == Constants.Errors.NotInMatch)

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
local waitingSprintResp = ActionService.handle(__localPlayer, { action = Constants.Actions.Sprint, payload = { sprinting = true } })
check("Waiting 로비에서도 달리기 허용 · 대시는 차단", waitingSprintResp.ok == true and MovementService.isSprinting(__localPlayer) == true and humB.WalkSpeed == Config.Movement.SprintSpeed and ActionService.handle(__localPlayer, { action = Constants.Actions.Dash, payload = { direction = { X = 0, Y = 0, Z = -1 } } }).code == Constants.Errors.NotInMatch)
ActionService.handle(__localPlayer, { action = Constants.Actions.Sprint, payload = { sprinting = false } })
check("Waiting 로비에서 달리기 해제 → 걷기 복귀", MovementService.isSprinting(__localPlayer) == false and humB.WalkSpeed == Config.Movement.WalkSpeed)
MatchService.tick(0.05)
MatchService.tick(0.05)
check("로비에서 이동·점프해도 매치가 자동 시작되지 않음(계속 Waiting)", MatchService.getPhase() == Constants.MatchPhase.Waiting)

-- 2) 매치 시작(Countdown) → InProgress
local oppChar, oppHum = newCharacter()
local opponent = makePlayer(9001, "Opponent", oppChar)
local joined2 = MatchService.joinLobby(opponent)
check("2명 충족 → Countdown 시작", joined2 == true and MatchService.getPhase() == Constants.MatchPhase.Countdown, tostring(MatchService.getPhase()))
check("Countdown: 서버 이동 고정 · 정책은 입력 잠금", MatchService.isMovementLocked() == true and Config.getPhaseUiPolicy("Countdown").MovementEnabled == false)
-- 6.3: 카운트다운 동안 서버는 달리기 요청도 거부합니다(로비 Sprint 허용은 로비 단계에서만).
local countdownSprintResp = ActionService.handle(__localPlayer, { action = Constants.Actions.Sprint, payload = { sprinting = true } })
check("Countdown(이동 고정)에서 서버 달리기 요청 차단", countdownSprintResp.ok == false and countdownSprintResp.code == Constants.Errors.NotInMatch, tostring(countdownSprintResp.code))
-- 달리기를 켠 채 카운트다운으로 넘어가는 상황: 정책이 SprintEnabled=false → 클라이언트가 Sprint(false) 전송 후 끔
__fireSignal(sprintButton, "InputBegan", { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(0, 0, 0) })
sendLog = {}
applyClientPolicy("Countdown")
check("Countdown 클라이언트: 입력 잠금(조이스틱 비활성) · HUD 표시 · 전투 버튼은 보임", InputController.isEnabled() == false and HudController.getGui() ~= nil and HudController.getGui().Enabled == true and dashButton.Visible == true and fireButton.Visible == true)
check("Countdown 클라이언트: 달리기 입력 꺼짐 · 토글 버튼 숨김 · Sprint(false) 전송", InputController.isSprintEnabled() == false and InputController.isSprinting() == false and sprintButton.Visible == false and #sendLog >= 1 and sendLog[1].action == Constants.Actions.Sprint and sendLog[1].payload.sprinting == false, #sendLog)
humB.Jump = false
humB.lastMove = nil
__fireSignal(jumpButton, "InputBegan", { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(0, 0, 0) })
__runRender(0.016)
check("Countdown: 점프·이동 입력 잠김", humB.Jump == false and humB.lastMove == nil)

MatchService.tick(Config.Match.CountdownSeconds + 0.01)
check("카운트다운 종료 → InProgress · 서버 이동 고정 해제", MatchService.getPhase() == Constants.MatchPhase.InProgress and MatchService.isMovementLocked() == false and MovementService.isMoveLocked() == false)
applyClientPolicy("InProgress")
check("InProgress 클라이언트: 이동·전투 입력 모두 켜짐 · 터치 배치 원래 자리", InputController.isEnabled() == true and InputController.isCombatEnabled() == true and InputController.isLobbyLayout() == false and dashButton.Visible == true and shieldButton.Visible == true and fireButton.Visible == true)
check("InProgress 클라이언트: 달리기 입력 켜짐 · 달리기 토글 버튼 다시 보임", InputController.isSprintEnabled() == true and sprintButton.Visible == true)
humB.lastMove = nil
local press3 = joystickPress(-60)
check("InProgress: 조이스틱 이동 정상", humB.lastMove ~= nil and humB.lastMove.Magnitude > 0.5)
joystickRelease(press3)
check("InProgress: 카메라는 플레이어 추적 유지", camera.CameraType == Enum.CameraType.Custom and camera.CameraSubject == humB)
sendLog = {}
local dashInMatch = InputController.requestDash()
check("InProgress: 대시 요청 전송 허용", dashInMatch == true and #sendLog == 1 and sendLog[1].action == Constants.Actions.Dash)

-- 3) 경기 종료 → 결과 화면 입력 차단
__fireSignal(sprintButton, "InputBegan", { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(0, 0, 0) })
check("InProgress: 달리기 토글 → Sprint(true) 전송", InputController.isSprinting() == true)
sendLog = {}
local endOk = MatchService.endMatch("Manual")
check("경기 종료 → Ended · 이동 고정", endOk == true and MatchService.getPhase() == Constants.MatchPhase.Ended and MatchService.isMovementLocked() == true and MovementService.isMoveLocked() == true)
applyClientPolicy("Ended")
check("Ended: 입력 꺼짐 · 터치 GUI 숨김", InputController.isEnabled() == false and InputController.isVisible() == false and touchGui.Enabled == false)
check("Ended: 달리기 꺼짐 · Sprint(false) 전송", InputController.isSprintEnabled() == false and InputController.isSprinting() == false and #sendLog >= 1 and sendLog[1].action == Constants.Actions.Sprint and sendLog[1].payload.sprinting == false, #sendLog)
local endedSprintResp = ActionService.handle(__localPlayer, { action = Constants.Actions.Sprint, payload = { sprinting = true } })
check("Ended: 서버도 달리기 요청 차단 (NOT_IN_MATCH)", endedSprintResp.ok == false and endedSprintResp.code == Constants.Errors.NotInMatch)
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
check("로비 복귀 클라이언트: 달리기 입력 다시 켜짐 · 토글 버튼 표시", InputController.isSprintEnabled() == true and sprintButton.Visible == true)
sendLog = {}
__fireSignal(sprintButton, "InputBegan", { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(0, 0, 0) })
check("로비 복귀 후 달리기 토글 → Sprint(true) 전송", #sendLog == 1 and sendLog[1].action == Constants.Actions.Sprint and sendLog[1].payload.sprinting == true and InputController.isSprinting() == true)
__fireSignal(sprintButton, "InputBegan", { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(0, 0, 0) })
check("로비 복귀 후 달리기 토글 해제 → Sprint(false) 전송", #sendLog == 2 and sendLog[2].payload.sprinting == false and InputController.isSprinting() == false)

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

-- 3-4) 실내 네온 허브 로비 오버레이(PULSE 로고 배지 · 왼쪽 아이콘 열 · 상태 카드 · PLAY 버튼 · 전적 팝업)
--        + 로비 터치 조이스틱·점프·달리기 토글 : 5개 해상도에서 겹침 0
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
		InputController.setSprintEnabled(true)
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
		local logo = screenRect(lobbyGui:FindFirstChild("LogoBadge"), s, W, H)
		local rail = screenRect(lobbyGui:FindFirstChild("LeftRail"), s, W, H)
		local card = screenRect(lobbyGui:FindFirstChild("StatusCard"), s, W, H)
		local play = screenRect(lobbyGui:FindFirstChild("PlayButton"), s, W, H)
		local boxes = {
			{ "PULSE 로고 배지", logo },
			{ "왼쪽 아이콘 열", rail },
			{ "상태 카드", card },
			{ "PLAY 버튼", play },
		}
		if touch and tGui ~= nil then
			table.insert(boxes, { "조이스틱", screenRect(tGui:FindFirstChild("JoystickBase"), s, W, H) })
			table.insert(boxes, { "점프", screenRect(tGui:FindFirstChild("JumpButton"), s, W, H) })
			table.insert(boxes, { "달리기 토글", screenRect(tGui:FindFirstChild("SprintButton"), s, W, H) })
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
			string.format("%d×%d%s 로비: 로고 배지·아이콘 열·상태 카드·PLAY·조이스틱·점프·달리기 토글이 서로 겹치지 않고 화면 안에 있음", W, H, if touch then "(터치)" else "(PC)"),
			clash == "" and allInside,
			if clash ~= "" then clash else fmtRect(logo) .. " / " .. fmtRect(rail) .. " / " .. fmtRect(card) .. " / " .. fmtRect(play)
		)
		if touch and tGui ~= nil then
			check(
				string.format("%d×%d 로비: 조이스틱·점프·달리기 토글만 보이고 전투 버튼은 숨김", W, H),
				tGui:FindFirstChild("JoystickBase").Visible == true
					and tGui:FindFirstChild("JumpButton").Visible == true
					and tGui:FindFirstChild("SprintButton").Visible == true
					and tGui:FindFirstChild("SprintButton").Text == ""
					and tGui:FindFirstChild("SprintButton"):FindFirstChild("SprintLabel").Text == "달리기"
					and tGui:FindFirstChild("DashButton").Visible == false
					and tGui:FindFirstChild("ShieldButton").Visible == false
					and tGui:FindFirstChild("FireButton").Visible == false
			)
			-- 달리기 토글은 로비에서 작은 버튼(72×44 기준)으로 표시됩니다.
			local sprintRect = screenRect(tGui:FindFirstChild("SprintButton"), s, W, H)
			check(
				string.format("%d×%d 로비: 달리기 토글 버튼 크기(%.0f×%.0f px)가 손가락으로 누를 수 있는 크기", W, H, sprintRect.right - sprintRect.left, sprintRect.bottom - sprintRect.top),
				(sprintRect.right - sprintRect.left) >= Config.UI.LobbySprintButtonWidth * s - 1 and (sprintRect.bottom - sprintRect.top) >= Config.UI.LobbySprintButtonHeight * s - 1
			)
		else
			check(
				string.format("%d×%d PC: 터치 버튼 없음 · 달리기 키 입력만 사용", W, H),
				tGui == nil and InputController.getSprintButton() == nil and InputController.isSprintEnabled() == true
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

		-- PULSE 로고 배지 (상단 왼쪽 · 다크 글래스 + 시안 네온 테두리)
		local logoBadge = lobbyGui:FindFirstChild("LogoBadge")
		local logoLabel = logoBadge:FindFirstChild("LogoLabel")
		local logoStroke = logoBadge:FindFirstChildOfClass("UIStroke")
		check(
			string.format("%d×%d: 상단 왼쪽 PULSE 로고 배지(다크 글래스 · 시안 네온 테두리)", W, H),
			logoLabel ~= nil and logoLabel.Text == "PULSE" and logoLabel.TextColor3.Hex == Config.UI.LobbyLogoColor
				and logoStroke ~= nil and logoStroke.Color.Hex == Config.UI.LobbyNeonStrokeColor
				and logoBadge.BackgroundColor3.Hex == Config.UI.LobbyStatusCardColor
				and logo.top <= H * 0.2 and logo.left <= W * 0.2,
			fmtRect(logo)
		)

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

		-- PLAY 버튼 (시안→블루 그라데이션 · 참여 중이면 빨간 참여 취소)
		local playButton = lobbyGui:FindFirstChild("PlayButton")
		local gradient = playButton:FindFirstChild("PlayGradient")
		local gradientOk = gradient ~= nil and gradient.Enabled == true and type(gradient.Color) == "table" and gradient.Color.Keypoints ~= nil and #gradient.Color.Keypoints == 2
		if gradientOk then
			local first = gradient.Color.Keypoints[1].Value
			local last = gradient.Color.Keypoints[2].Value
			gradientOk = first.Hex == Config.UI.LobbyPlayButtonColor and last.Hex == Config.UI.LobbyPlayButtonColor2
		end
		check(
			string.format("%d×%d: 우하단 PLAY 버튼 문구 · 시안→블루 그라데이션 · 네온 테두리", W, H),
			playButton.Text == "PLAY"
				and playButton.TextColor3.Hex == Config.UI.LobbyPlayButtonTextColor
				and playButton.BackgroundColor3.Hex == Config.UI.LobbyPlayButtonColor
				and gradientOk
				and playButton:FindFirstChildOfClass("UIStroke") ~= nil
				and playButton:FindFirstChildOfClass("UIStroke").Color.Hex == Config.UI.LobbyNeonStrokeSecondaryColor,
			playButton.Text
		)
		-- 상태 카드: 선택 모드 + 설명 + 대기 인원(N / M명)
		local modeInfo = lobbyGui:FindFirstChild("ModeInfo", true)
		local modeTagline = lobbyGui:FindFirstChild("ModeTagline", true)
		local waitingHeader = lobbyGui:FindFirstChild("WaitingHeader", true)
		check(
			string.format("%d×%d: 상태 카드에 선택 모드(1대1 · DUEL) · 설명 · '대기 중 0 / 2명' 표시", W, H),
			modeInfo.Text == "1대1  ·  DUEL" and modeInfo.TextColor3.Hex == "#A78BFA"
				and modeTagline.Text == "실력으로 승부하세요!"
				and waitingHeader.Text == "대기 중 0 / 2명",
			modeInfo.Text .. " / " .. waitingHeader.Text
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
	check("실내 허브 로비 표시 중 카메라 추적 유지(Custom · Humanoid · 고정 카메라 없음)", __workspace.CurrentCamera.CameraType == Enum.CameraType.Custom and __workspace.CurrentCamera.CameraSubject ~= nil)
	LobbyController.destroy()
end
-- ════════════════════════════════════════════════════════════════
-- [6] v0.6.3 실내 허브 — 상점 문구 0 · 상태 카드/PLAY/카운트다운 · 달리기 버튼 5해상도 겹침 0
-- ════════════════════════════════════════════════════════════════
print("[6] v0.6.3 실내 허브 — 상점 문구 0 · 상태 카드/PLAY/카운트다운 · 달리기 토글 겹침 0")

check(
	"소스 스캔: 로비 클라이언트 UI 코드(주석·로그 제외)에 구매·스킨·가격·장착·상점·랭킹 문구 없음",
	#__SOURCE_SHOP_FINDINGS == 0,
	table.concat(__SOURCE_SHOP_FINDINGS, ", ")
)

do
	-- 6-1) 로비 상태 카드 · PLAY 버튼 · 카운트다운 문구 (실제 GUI 텍스트)
	__workspace.CurrentCamera.ViewportSize = Vector2.new(800, 420)
	__userInputService.TouchEnabled = true
	InputController.destroy()
	InputController.init({ sendAction = function() end })
	InputController.setCombatEnabled(false)
	InputController.setSprintEnabled(true)
	InputController.setLobbyLayout(true)
	InputController.setEnabled(true)
	InputController.setVisible(true)
	MatchService.setMode("FFA")
	local requests: { any } = {}
	local function fakeReq(action: string, payload: any): any
		table.insert(requests, { action = action, payload = payload })
		return LobbyService.handle(__localPlayer, { action = action, payload = payload, clientTime = 1.0 })
	end
	LobbyController.destroy()
	LobbyController.init({ sendLobbyRequest = fakeReq, onButtonClick = function() end })
	LobbyController.setVisible(true)
	LobbyController.updateState({ Phase = "Idle", ModeId = "FFA", PlayerCount = 0, MinPlayers = 2, MaxPlayers = 8, Participants = {}, Scoreboard = {}, SessionRecords = {} }, __localPlayer.UserId)
	local gui = __playerGui:FindFirstChild("PulseLobby")
	local playBtn = gui:FindFirstChild("PlayButton")
	check("Idle: PLAY 버튼 문구 PLAY · 그라데이션 켜짐", playBtn.Text == "PLAY" and playBtn:FindFirstChild("PlayGradient").Enabled == true)
	check(
		"Idle: 상태 카드 FFA — '개인전  ·  FFA' (#38BDF8 · 모드 색) + 설명 + '대기 중 0 / 8명'",
		gui:FindFirstChild("ModeInfo", true).Text == "개인전  ·  FFA"
			and gui:FindFirstChild("ModeInfo", true).TextColor3.Hex == "#38BDF8"
			and gui:FindFirstChild("ModeTagline", true).Text == "빠르게 전투를 시작하세요!"
			and gui:FindFirstChild("WaitingHeader", true).Text == "대기 중 0 / 8명",
		gui:FindFirstChild("ModeInfo", true).Text .. " / " .. gui:FindFirstChild("WaitingHeader", true).Text
	)
	LobbyController.updateState({ Phase = "Waiting", ModeId = "FFA", PlayerCount = 1, MinPlayers = 2, MaxPlayers = 8, Participants = { __localPlayer.UserId }, Scoreboard = {}, SessionRecords = {} }, __localPlayer.UserId)
	check(
		"Waiting: '대기 중 1 / 8명' · 참가자 기다리는 중 · 버튼 참여 취소(빨강 · 그라데이션 끔)",
		gui:FindFirstChild("WaitingHeader", true).Text == "대기 중 1 / 8명"
			and gui:FindFirstChild("CountdownLabel", true).Text == "참가자를 기다리는 중"
			and playBtn.Text == "참여 취소"
			and playBtn:FindFirstChild("PlayGradient").Enabled == false
			and playBtn.BackgroundColor3.Hex == Config.UI.LobbyCancelColor,
		gui:FindFirstChild("WaitingHeader", true).Text .. " / " .. playBtn.Text
	)
	LobbyController.setCountdown(3)
	check("카운트다운 문구: '경기 시작까지 3초'", gui:FindFirstChild("CountdownLabel", true).Text == "경기 시작까지 3초", gui:FindFirstChild("CountdownLabel", true).Text)
	LobbyController.setCountdown(1.2)
	check("카운트다운 문구 올림: 1.2초 → '경기 시작까지 2초'", gui:FindFirstChild("CountdownLabel", true).Text == "경기 시작까지 2초", gui:FindFirstChild("CountdownLabel", true).Text)
	LobbyController.setCountdown(nil)
	check("카운트다운 해제 → 대기 상태 문구 복귀", gui:FindFirstChild("CountdownLabel", true).Text == "참가자를 기다리는 중")
	requests = {}
	__fireSignal(gui:FindFirstChild("PracticeButton", true), "Activated")
	check(
		"연습장 빠른 선택 → 상태 카드 '연습장  ·  PRACTICE' (#F59E0B) + '무기·이동 자유 연습'",
		gui:FindFirstChild("ModeInfo", true).Text == "연습장  ·  PRACTICE"
			and gui:FindFirstChild("ModeInfo", true).TextColor3.Hex == "#F59E0B"
			and gui:FindFirstChild("ModeTagline", true).Text == "무기·이동 자유 연습",
		gui:FindFirstChild("ModeInfo", true).Text
	)
	check("연습장 선택은 SelectMode 1건뿐 — 자동 시작 없음(Idle)", #requests == 1 and requests[1].action == Constants.LobbyActions.SelectMode and MatchService.getPhase() == Constants.MatchPhase.Idle)
	local cardStroke = gui:FindFirstChild("StatusCard"):FindFirstChildOfClass("UIStroke")
	local railStroke = gui:FindFirstChild("LeftRail"):FindFirstChild("PracticeButton"):FindFirstChildOfClass("UIStroke")
	local badgeStroke = gui:FindFirstChild("LogoBadge"):FindFirstChildOfClass("UIStroke")
	check(
		"다크 글래스 + 파랑/청록 네온 테두리: 상태 카드·로고 배지·아이콘 버튼 UIStroke = #22D3EE",
		cardStroke ~= nil and cardStroke.Color.Hex == Config.UI.LobbyNeonStrokeColor
			and railStroke ~= nil and railStroke.Color.Hex == Config.UI.LobbyNeonStrokeColor
			and badgeStroke ~= nil and badgeStroke.Color.Hex == Config.UI.LobbyNeonStrokeColor
	)
	LobbyController.destroy()
end

do
	-- 6-2) 매치(전투) 배치에서도 달리기 토글 버튼이 다른 터치 버튼·에너지 HUD와 겹치지 않음 (모바일 4해상도)
	local sizes = { { W = 800, H = 420 }, { W = 844, H = 390 }, { W = 667, H = 375 }, { W = 390, H = 844 } }
	for _, size in sizes do
		local W, H = size.W, size.H
		__workspace.CurrentCamera.ViewportSize = Vector2.new(W, H)
		__userInputService.TouchEnabled = true
		HudController.destroy()
		InputController.destroy()
		InputController.init({ sendAction = function() end })
		HudController.init()
		InputController.setCombatEnabled(true)
		InputController.setSprintEnabled(true)
		InputController.setLobbyLayout(false)
		InputController.setEnabled(true)
		InputController.setVisible(true)
		local tGui = __playerGui:FindFirstChild("PulseTouchControls")
		local s = computeScale(W, H, true)
		local sprintRect = screenRect(tGui:FindFirstChild("SprintButton"), s, W, H)
		local names = { "JoystickBase", "JumpButton", "DashButton", "ShieldButton", "FireButton", "WeaponChip_BLASTER", "WeaponChip_RAPID", "WeaponChip_CHARGER" }
		local clash = ""
		for _, name in names do
			local obj = tGui:FindFirstChild(name)
			if obj ~= nil and obj.Visible == true and overlaps(sprintRect, screenRect(obj, s, W, H)) then
				clash ..= name .. " "
			end
		end
		local block = hudBlockRect(W, H, s)
		if overlaps(sprintRect, block) then
			clash ..= "에너지HUD "
		end
		local inside = sprintRect.left >= -EPS and sprintRect.top >= -EPS and sprintRect.right <= W + EPS and sprintRect.bottom <= H + EPS
		check(
			string.format("%d×%d 매치: 달리기 토글 버튼이 다른 터치 버튼·에너지 HUD와 겹치지 않고 화면 안에 있음", W, H),
			clash == "" and inside and tGui:FindFirstChild("SprintButton").Visible == true,
			if clash ~= "" then clash else fmtRect(sprintRect)
		)
	end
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
