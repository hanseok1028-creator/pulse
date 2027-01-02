--!strict
--[[
	PULSE · MapService (Server / ServerScriptService.PulseServer.MapService)
	────────────────────────────────────────────────────────────────────────
	맵(첫 번째 맵: GRID)의 메타데이터를 읽고, 스폰 지점·충전 구역·경계를
	"데이터 기준으로" 조회하는 뼈대입니다.

	1단계에서 하는 일
	  · 현재 맵(Config.DefaultMap = GRID)을 기억하고 검증 로그를 남깁니다.
	  · 스폰 지점 목록 / 충전 구역 목록 / 특정 좌표가 어느 충전 구역 안인지 /
	    경기장 경계 안인지 계산합니다. (Config.Maps.GRID의 숫자만 사용)

	2단계에서 붙인 것
	  · buildTestZone() — GRID 전체 맵 본구현 전에, 벽·장애물 충돌(대시 거리 클램프)을
	    Studio에서 바로 테스트할 수 있는 작은 "2단계 테스트용 구역"을 Workspace.PulseTestZone에 만듭니다.
	    바닥(96×96) · 벽 2 · 엄폐물 2 · 경계벽 4 + SpawnLocation 1개. 수치는 Config.TestZone.
	    파트에는 CollectionService 태그(TestZone / TestWall / Cover)와 속성(TestZonePart)을 붙입니다.

	3단계에서 붙인 것 (충전 구역 A/B/C 시각 파트 · 점유 표시)
	  · buildEnergyZones() — Workspace.PulseEnergyZones 폴더에 Config.Maps.GRID.EnergyZones 3곳을
	    실제 파트로 만듭니다: A 중앙(반지름 14 · +30/s) · B 좌(−36 · +20/s) · C 우(+36 · +20/s).
	    바닥에 깔린 네온 원판(Shape Cylinder, CanCollide=false · Anchored) + PointLight + BillboardGui 라벨.
	    지나가기만 해도 감지되도록(서버는 좌표만 계산) 아무런 물리·충돌을 막지 않습니다.
	  · 점유 표시: setZoneOccupantCount(label, count) / applyZoneOccupancy(counts)가 구역 파트의
	    OccupiedCount · ZoneOccupied 속성, 투명도(0.5 ↔ 0.15), 빛 밝기(0.4 ↔ 2.2), 라벨 문구를 바꿉니다.
	    서버가 바꾸므로 모든 클라이언트가 누가 쓰고 있는지 그대로 복제해서 봅니다.
	  · findEnergyZone(position)은 매치 상태와 무관하게 좌표만으로 판정합니다(테스트 구역에서도 동작).

	5단계에서 붙인 것 (GRID 3D 정식 맵)
	  · buildGridMap() — Workspace.PulseGridMap 폴더에 Config.Maps.GRID.Size/FloorColor/Parts 로
	    바닥(160×112) · 외곽 경계벽 4(높이 26) · 2층 전망대 2(윗면 Y=14) · 램프 4 · 난간 10 ·
	    엄폐물(광장 커버 4 · 기둥 6 · 통로 배리어 4 · 측면 크레이트 4) · 네온 스트립 4 를 만듭니다.
	    모든 파트는 Anchored, 장식(Solid=false)만 CanCollide=false · CanQuery=false.
	    파트 속성 MapPartRole · 태그(MapPart · Boundary · Cover · SecondFloor · Ramp · Railing · Pillar · Barrier).
	  · 스폰 지점 8곳은 바닥 표시 원판(SpawnPad_1..8, CanCollide=false · CanQuery=false)으로 표시합니다.
	  · buildTestZone()은 2단계 테스트용 구역 빌더로 그대로 남겨 둡니다(정식 서버 init은 GRID를 만듭니다).

	좌표 규칙: 원점 (0, 0, 0)이 경기장 바닥 중앙. X = 좌우(가로), Z = 앞뒤(세로), Y = 높이.
]]

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Types = require(ReplicatedStorage.PulseShared.Types)

local MapService = {}

local currentMapId: string = Config.DefaultMap

-- Config.TestZoneMaterials에 적힌 이름표 → Enum.Material
local MATERIALS: { [string]: Enum.Material } = {
	Concrete = Enum.Material.Concrete,
	SmoothPlastic = Enum.Material.SmoothPlastic,
	Plastic = Enum.Material.Plastic,
	Metal = Enum.Material.Metal,
	Neon = Enum.Material.Neon,
}

local TEST_ZONE_FOLDER_NAME = "PulseTestZone"
local ENERGY_ZONE_FOLDER_NAME = "PulseEnergyZones"
local GRID_FOLDER_NAME = "PulseGridMap"
local LOBBY_STAGE_FOLDER_NAME = "PulseLobbyStage"

-- 5단계: GRID 파트 역할 → CollectionService 태그
local ROLE_TAGS: { [string]: string } = {
	Boundary = Constants.Tags.Boundary,
	Cover = Constants.Tags.Cover,
	SecondFloor = Constants.Tags.SecondFloor,
	Ramp = Constants.Tags.Ramp,
	Railing = Constants.Tags.Railing,
	Pillar = Constants.Tags.Pillar,
	Barrier = Constants.Tags.Barrier,
}

-- 3단계: 충전 구역 점유 표시 수치(비어 있을 때 ↔ 사용 중일 때)
local ZONE_IDLE_TRANSPARENCY = 0.5
local ZONE_ACTIVE_TRANSPARENCY = 0.15
local ZONE_IDLE_BRIGHTNESS = 0.4
local ZONE_ACTIVE_BRIGHTNESS = 2.2

type ZoneEntry = {
	Label: string,
	ZoneId: string,
	DisplayName: string,
	RegenPerSecond: number,
	Part: BasePart,
	Glow: PointLight?,
	LabelText: TextLabel?,
	OccupiedCount: number,
}

local zoneEntries: { [string]: ZoneEntry } = {}

-- 6단계: 로비 3D 전시 무대 — 파트별 원래 투명도·조명·안내판을 기억해 두고 로비 상태에 따라서만 보이게 합니다.
type LobbyStageEntry = {
	Part: BasePart,
	BaseTransparency: number,
	Light: PointLight?,
	Surface: SurfaceGui?,
}
local lobbyStageEntries: { LobbyStageEntry } = {}
local lobbyStageFolder: Folder? = nil
local lobbyStageVisible: boolean = true

-- ────────────────────────────────────────────────────────────────
-- 공개 API
-- ────────────────────────────────────────────────────────────────

function MapService.init(): ()
	currentMapId = Config.DefaultMap
	local spec = Config.getMap(currentMapId)
	if spec == nil then
		warn("[PulseServer] MapService: 기본 맵을 찾을 수 없습니다 — " .. tostring(currentMapId))
		return
	end
	print(
		"[PulseServer] MapService 초기화 — 맵 "
			.. spec.DisplayName
			.. " ("
			.. tostring(spec.Size.X)
			.. "×"
			.. tostring(spec.Size.Z)
			.. "×"
			.. tostring(spec.Size.Y)
			.. " studs, 스폰 "
			.. tostring(#spec.SpawnPoints)
			.. "곳, 충전 구역 "
			.. tostring(#spec.EnergyZones)
			.. "곳, 구성 파트 "
			.. tostring(#spec.Parts)
			.. "개). 5단계: GRID 3D 본 맵과 충전 구역 A/B/C 시각 파트를 만듭니다."
	)
	MapService.buildGridMap()
	MapService.buildEnergyZones()
	MapService.buildLobbyStage()
end

-- ────────────────────────────────────────────────────────────────
-- 5단계: GRID 3D 정식 경기장 (Workspace.PulseGridMap)
--   · Config.Maps.GRID 의 Size · FloorColor · Parts 로 바닥·경계벽·2층·램프·난간·엄폐물을 만듭니다.
--   · 모든 파트는 Anchored=true, 장식(Solid=false)만 CanCollide=false (레이캐스트 RespectCanCollide가 무시).
--   · 스폰 지점 8곳은 바닥 표시 원판(CanCollide=false · CanQuery=false · 시각 전용)으로 표시합니다.
-- 반환: 만든 구성 파트 수 (바닥 포함 · 스폰 표시 제외)
-- ────────────────────────────────────────────────────────────────

function MapService.buildGridMap(): number
	local spec = Config.getMap(currentMapId)
	if spec == nil then
		return 0
	end
	local existing = Workspace:FindFirstChild(GRID_FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = GRID_FOLDER_NAME
	folder.Parent = Workspace
	CollectionService:AddTag(folder, Constants.Tags.GridMap)

	-- 바닥: 윗면이 FloorY(=0)에 오도록 두께의 절반만큼 아래로 내립니다.
	local floor = Instance.new("Part")
	floor.Name = "GridFloor"
	floor.Anchored = true
	floor.CanCollide = true
	floor.Size = Vector3.new(spec.Size.X, spec.FloorThickness, spec.Size.Z)
	floor.Position = Vector3.new(0, spec.FloorY - spec.FloorThickness / 2, 0)
	floor.Color = Color3.fromHex(spec.FloorColor)
	floor.Material = Enum.Material.Concrete
	floor.TopSurface = Enum.SurfaceType.Smooth
	floor.BottomSurface = Enum.SurfaceType.Smooth
	floor.Parent = folder
	floor:SetAttribute(Constants.Attributes.MapPartRole, "Floor")
	CollectionService:AddTag(floor, Constants.Tags.GridMap)
	CollectionService:AddTag(floor, Constants.Tags.MapPart)

	local partCount = 1
	local roleCounts: { [string]: number } = {}
	for _, partSpec in spec.Parts do
		local part = Instance.new("Part")
		part.Name = partSpec.Name
		part.Anchored = true
		part.CanCollide = partSpec.Solid ~= false
		if partSpec.Solid == false then
			part.CanTouch = false
			part.CanQuery = false
			part.CastShadow = false
		end
		part.Size = Vector3.new(partSpec.Size.X, partSpec.Size.Y, partSpec.Size.Z)
		local position = Vector3.new(partSpec.Position.X, partSpec.Position.Y, partSpec.Position.Z)
		if partSpec.Rotation ~= nil then
			-- CFrame.Angles(회전) + Vector3(위치) — 회전한 파트를 그 위치에 놓습니다.
			part.CFrame = CFrame.Angles(
				math.rad(partSpec.Rotation.X),
				math.rad(partSpec.Rotation.Y),
				math.rad(partSpec.Rotation.Z)
			) + position
		else
			part.Position = position
		end
		part.Color = Color3.fromHex(partSpec.Color)
		part.Material = MATERIALS[partSpec.Material] or Enum.Material.SmoothPlastic
		part.Transparency = if partSpec.Transparency ~= nil then partSpec.Transparency else 0
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = folder
		part:SetAttribute(Constants.Attributes.MapPartRole, partSpec.Role)
		CollectionService:AddTag(part, Constants.Tags.MapPart)
		local roleTag = ROLE_TAGS[partSpec.Role]
		if roleTag ~= nil then
			CollectionService:AddTag(part, roleTag)
		end
		roleCounts[partSpec.Role] = (roleCounts[partSpec.Role] or 0) + 1
		partCount += 1
	end

	-- 스폰 지점 표시 원판 (시각 전용 · 충돌/레이캐스트/터치 없음)
	-- 6단계: 스폰 번호별 색 순환 + 바닥 위 작은 "S1" 라벨로 스폰 지점을 구분합니다.
	local markerDiameter = Config.Match.SpawnMarkerSize
	local markerHeight = Config.Match.SpawnMarkerHeight
	local padColors = Config.Match.SpawnPadColors
	for _, spawn in spec.SpawnPoints do
		local pad = Instance.new("Part")
		pad.Name = "SpawnPad_" .. tostring(spawn.Id)
		pad.Anchored = true
		pad.CanCollide = false
		pad.CanTouch = false
		pad.CanQuery = false
		pad.CastShadow = false
		pad.Shape = Enum.PartType.Cylinder
		pad.Size = Vector3.new(markerHeight, markerDiameter, markerDiameter)
		pad.CFrame = CFrame.Angles(0, 0, math.rad(90))
			+ Vector3.new(spawn.Position.X, spec.FloorY + markerHeight / 2 + 0.02, spawn.Position.Z)
		local padColorHex = if #padColors > 0 then padColors[((spawn.Id - 1) % #padColors) + 1] else Config.UI.EnergyColor
		pad.Color = Color3.fromHex(padColorHex)
		pad.Material = Enum.Material.Neon
		pad.Transparency = 0.35
		pad.TopSurface = Enum.SurfaceType.Smooth
		pad.BottomSurface = Enum.SurfaceType.Smooth
		pad.Parent = folder
		pad:SetAttribute(Constants.Attributes.SpawnIndex, spawn.Id)
		CollectionService:AddTag(pad, Constants.Tags.SpawnPoint)

		-- 스폰 번호 라벨 (빌보드 GUI — 파트 수를 늘리지 않는 표시)
		local spawnBillboard = Instance.new("BillboardGui")
		spawnBillboard.Name = "SpawnLabel"
		spawnBillboard.Size = UDim2.fromOffset(48, 22)
		spawnBillboard.StudsOffset = Vector3.new(0, Config.Match.SpawnPadLabelHeight, 0)
		spawnBillboard.MaxDistance = 150
		spawnBillboard.AlwaysOnTop = false
		spawnBillboard.Adornee = pad
		spawnBillboard.Parent = pad
		local spawnText = Instance.new("TextLabel")
		spawnText.Name = "Text"
		spawnText.Size = UDim2.fromScale(1, 1)
		spawnText.BackgroundTransparency = 1
		spawnText.Font = Enum.Font.GothamBold
		spawnText.TextScaled = true
		spawnText.TextColor3 = Color3.fromHex(padColorHex)
		spawnText.TextStrokeTransparency = 0.4
		spawnText.Text = "S" .. tostring(spawn.Id)
		spawnText.Parent = spawnBillboard
	end

	print(
		"[PulseServer] MapService: GRID 3D 맵 생성 — 구성 파트 "
			.. tostring(partCount)
			.. "개(경계벽 "
			.. tostring(roleCounts["Boundary"] or 0)
			.. " · 2층 "
			.. tostring(roleCounts["SecondFloor"] or 0)
			.. " · 램프 "
			.. tostring(roleCounts["Ramp"] or 0)
			.. " · 난간 "
			.. tostring(roleCounts["Railing"] or 0)
			.. " · 엄폐물 "
			.. tostring((roleCounts["Cover"] or 0) + (roleCounts["Barrier"] or 0) + (roleCounts["Pillar"] or 0))
			.. " · 장식 "
			.. tostring(roleCounts["Decor"] or 0)
			.. ") + 스폰 표시 "
			.. tostring(#spec.SpawnPoints)
			.. "곳 (전체 "
			.. tostring(partCount + #spec.SpawnPoints)
			.. "파트 · Workspace."
			.. GRID_FOLDER_NAME
			.. ")"
	)
	return partCount
end

-- ────────────────────────────────────────────────────────────────
-- 6단계 수정(v0.6.3): 실내 3D 에너지 허브 로비 (Workspace.PulseLobbyStage)
--   · Config.Lobby.StageParts로 미래형 실내 허브(다크 슬레이트 홀 104×84·외벽 4면·천장 프레임/조명 리브·기둥·
--     중앙 에너지 코어 + PULSE 로고·4모드 독립 터미널(FFA/Duel/Duo/Practice 연습장 입구)·무기 3종/캐릭터 전시 구역·
--     3D 현황판·바닥 에너지 라인, 104파트)을 만듭니다(GRID 경기장 밖 북쪽).
--   · 단단한 파트(CanCollide=true)는 Config.LobbySolidRoles(Floor · Wall · CoreBase · Platform · Stage · Pedestal)뿐이고,
--     나머지 장식/네온/전시 조형물은 CanCollide=false · CanQuery=false · CanTouch=false · CastShadow=false 입니다.
--   · 로비 상태(Idle/Waiting/Returning)일 때만 보이고, 경기 중에는 투명하게 숨깁니다(안내판 SurfaceGui도 끔).
--   · 발광 패널(PortalGlow)에는 PointLight(PortalLight · 모드 색)를, 코어 발광(CoreGlow)에는 PointLight(CoreLight · 시안)를 답니다.
--     선택된 모드의 터미널만 밝게 강조합니다(MapService.setLobbyPortalSelected).
--   · 안내판 SurfaceGui는 모두 파트의 +Z(Back) 면에 붙습니다: 터미널 안내판 4 · PULSE 로고 1 · 현황판 1 · 이름표 4
--     (캐릭터 전시 + 무기 BLASTER/RAPID/CHARGER). 서쪽 전시 구역 이름표는 Rotation Y = 90으로 홀 안쪽(동쪽)을 향합니다.
--   · Cylinder도 Rotation(오일러 각)을 지원합니다: 기본 자세(축 = Y, CFrame.Angles(0,0,90))에 회전을 곱해
--     코어 네온 링을 기울입니다.
-- ────────────────────────────────────────────────────────────────

local LOBBY_SOLID_ROLES: { [string]: boolean } = {}
for _, roleName in Config.LobbySolidRoles do
	LOBBY_SOLID_ROLES[roleName] = true
end

type PortalEntry = {
	GlowPart: BasePart?,
	PadPart: BasePart?,
	Light: PointLight?,
}

local portalEntries: { [string]: PortalEntry } = {}
local selectedPortalMode: string? = nil

-- 안내판 SurfaceGui를 만듭니다 (Face = Back → 파트의 +Z 면. 서쪽 전시 이름표는 파트가 Y 90° 회전해 동쪽을 향함).
--   · "PortalSign": 모드 이름 + 짧은 설명 (Config.Lobby.Portals)
--   · "Pulse": 코어 위 PULSE 네온/볼드 로고
--   · "Board": 3D 현황판 (헤더 ♛ 대기 현황 + 본문 — 본문은 클라이언트 LobbyController가 실제 데이터로 갱신)
--   · "Label": 6.3 이름표 (큰 글씨 Label + 작은 설명 Sublabel + 강조색 AccentColor) — 캐릭터 전시·무기 3종
local function applySurfaceGui(surfaceKind: string, part: BasePart, partSpec: any, lobby: any): SurfaceGui
	local sg = Instance.new("SurfaceGui")
	if surfaceKind == "PortalSign" then
		sg.Name = "PortalSignSurface"
	elseif surfaceKind == "Pulse" then
		sg.Name = "PulseSignSurface"
	elseif surfaceKind == "Label" then
		sg.Name = "LabelSurface"
	else
		sg.Name = "BoardSurface"
	end
	sg.Face = Enum.NormalId.Back
	sg.AlwaysOnTop = false
	sg.LightInfluence = 0.35
	sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sg.ResetOnSpawn = false
	sg.Parent = part

	if surfaceKind == "PortalSign" then
		local portal = Config.getLobbyPortal(tostring(partSpec.PortalMode))
		sg.CanvasSize = Vector2.new(600, 140)
		local title = Instance.new("TextLabel")
		title.Name = "SignTitle"
		title.BackgroundTransparency = 1
		title.Position = UDim2.fromScale(0.04, 0.06)
		title.Size = UDim2.fromScale(0.92, 0.52)
		title.Font = Enum.Font.GothamBlack
		title.TextScaled = true
		title.TextColor3 = Color3.fromHex("#F8FAFC")
		title.Text = if portal ~= nil then portal.Title .. "  ·  " .. portal.Code else tostring(partSpec.PortalMode)
		title.Parent = sg
		local titleStroke = Instance.new("UIStroke")
		titleStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		titleStroke.Color = Color3.fromHex(if portal ~= nil then portal.Color else "#22D3EE")
		titleStroke.Thickness = 3
		titleStroke.Transparency = 0.15
		titleStroke.Parent = title
		local tagline = Instance.new("TextLabel")
		tagline.Name = "SignTagline"
		tagline.BackgroundTransparency = 1
		tagline.Position = UDim2.fromScale(0.04, 0.62)
		tagline.Size = UDim2.fromScale(0.92, 0.3)
		tagline.Font = Enum.Font.GothamBold
		tagline.TextScaled = true
		tagline.TextColor3 = Color3.fromHex(if portal ~= nil then portal.Color else "#CBD5E1")
		tagline.Text = if portal ~= nil then portal.Tagline else ""
		tagline.Parent = sg
	elseif surfaceKind == "Pulse" then
		sg.CanvasSize = Vector2.new(800, 190)
		local title = Instance.new("TextLabel")
		title.Name = "PulseTitle"
		title.BackgroundTransparency = 1
		title.Position = UDim2.fromScale(0.02, 0.04)
		title.Size = UDim2.fromScale(0.96, 0.92)
		title.Font = Enum.Font.GothamBlack
		title.TextScaled = true
		title.TextColor3 = Color3.fromHex(Config.UI.LobbyLogoColor)
		title.Text = lobby.SignTitle
		title.Parent = sg
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		stroke.Color = Color3.fromHex(Config.UI.EnergyColor)
		stroke.Thickness = 5
		stroke.Transparency = 0.1
		stroke.Parent = title
		local underline = Instance.new("Frame")
		underline.Name = "PulseUnderline"
		underline.Position = UDim2.fromScale(0.2, 0.9)
		underline.Size = UDim2.fromScale(0.6, 0.05)
		underline.BackgroundColor3 = Color3.fromHex(Config.UI.EnergyColor)
		underline.BackgroundTransparency = 0.1
		underline.BorderSizePixel = 0
		underline.Parent = sg
	elseif surfaceKind == "Label" then
		-- 6.3 이름표: 큰 글씨(무기 영문 이름 / 캐릭터 전시) + 작은 설명. 다크 글래스 + 네온 강조색.
		local accentHex = if type(partSpec.AccentColor) == "string" then partSpec.AccentColor else Config.UI.EnergyColor
		sg.CanvasSize = Vector2.new(420, 140)
		local backdrop = Instance.new("Frame")
		backdrop.Name = "LabelBackdrop"
		backdrop.Position = UDim2.fromScale(0.02, 0.04)
		backdrop.Size = UDim2.fromScale(0.96, 0.92)
		backdrop.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyStatusCardColor)
		backdrop.BackgroundTransparency = 0.1
		backdrop.BorderSizePixel = 0
		backdrop.Parent = sg
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 14)
		corner.Parent = backdrop
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = Color3.fromHex(accentHex)
		stroke.Thickness = 3
		stroke.Transparency = 0.2
		stroke.Parent = backdrop
		local title = Instance.new("TextLabel")
		title.Name = "LabelTitle"
		title.BackgroundTransparency = 1
		title.Position = UDim2.fromScale(0.04, 0.08)
		title.Size = UDim2.fromScale(0.92, 0.54)
		title.Font = Enum.Font.GothamBlack
		title.TextScaled = true
		title.TextColor3 = Color3.fromHex("#F8FAFC")
		title.Text = if type(partSpec.Label) == "string" then partSpec.Label else ""
		title.Parent = backdrop
		local sub = Instance.new("TextLabel")
		sub.Name = "LabelSub"
		sub.BackgroundTransparency = 1
		sub.Position = UDim2.fromScale(0.04, 0.62)
		sub.Size = UDim2.fromScale(0.92, 0.3)
		sub.Font = Enum.Font.GothamBold
		sub.TextScaled = true
		sub.TextColor3 = Color3.fromHex(accentHex)
		sub.Text = if type(partSpec.Sublabel) == "string" then partSpec.Sublabel else ""
		sub.Parent = backdrop
	else
		sg.CanvasSize = Vector2.new(640, 470)
		local header = Instance.new("TextLabel")
		header.Name = "BoardHeader"
		header.BackgroundTransparency = 1
		header.Position = UDim2.fromScale(0.05, 0.035)
		header.Size = UDim2.fromScale(0.9, 0.14)
		header.Font = Enum.Font.GothamBlack
		header.TextScaled = true
		header.TextXAlignment = Enum.TextXAlignment.Left
		header.TextColor3 = Color3.fromHex(Config.UI.LobbyBoardHeaderColor)
		header.Text = "♛ " .. lobby.BoardTitle
		header.Parent = sg
		local divider = Instance.new("Frame")
		divider.Name = "BoardDivider"
		divider.Position = UDim2.fromScale(0.05, 0.19)
		divider.Size = UDim2.fromScale(0.9, 0.014)
		divider.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyBoardHeaderColor)
		divider.BackgroundTransparency = 0.35
		divider.BorderSizePixel = 0
		divider.Parent = sg
		local body = Instance.new("TextLabel")
		body.Name = "BoardBody"
		body.BackgroundTransparency = 1
		body.Position = UDim2.fromScale(0.06, 0.22)
		body.Size = UDim2.fromScale(0.88, 0.74)
		body.Font = Enum.Font.GothamBold
		body.TextSize = 26
		body.TextWrapped = true
		body.RichText = true
		body.TextXAlignment = Enum.TextXAlignment.Left
		body.TextYAlignment = Enum.TextYAlignment.Top
		body.TextColor3 = Color3.fromHex(Config.UI.TextColor)
		body.Text = lobby.BoardEmptyWaitingText .. "\n\n" .. lobby.BoardEmptyRecordsText
		body.Parent = sg
	end
	return sg
end

-- 6.3: 역할별로 붙이는 PointLight (터미널 발광 패널 = 모드 색 · 코어 발광 = 시안)
local function createLobbyLight(role: string, part: BasePart, partSpec: any, lobby: any): PointLight?
	if role == "PortalGlow" then
		local pointLight = Instance.new("PointLight")
		pointLight.Name = "PortalLight"
		pointLight.Color = Color3.fromHex(partSpec.Color)
		pointLight.Range = 18
		pointLight.Brightness = lobby.PortalIdleLightBrightness
		pointLight.Enabled = true
		pointLight.Parent = part
		return pointLight
	elseif role == "CoreGlow" then
		local pointLight = Instance.new("PointLight")
		pointLight.Name = "CoreLight"
		pointLight.Color = Color3.fromHex(lobby.CoreLightColor)
		pointLight.Range = lobby.CoreLightRange
		pointLight.Brightness = lobby.CoreLightBrightness
		pointLight.Enabled = true
		pointLight.Parent = part
		return pointLight
	end
	return nil
end

function MapService.buildLobbyStage(): number
	local lobby = Config.Lobby
	local existing = Workspace:FindFirstChild(LOBBY_STAGE_FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end
	lobbyStageEntries = {}
	portalEntries = {}

	local folder = Instance.new("Folder")
	folder.Name = LOBBY_STAGE_FOLDER_NAME
	folder.Parent = Workspace
	CollectionService:AddTag(folder, Constants.Tags.LobbyStage)
	lobbyStageFolder = folder

	local created = 0
	local solidCount = 0
	local roleCounts: { [string]: number } = {}
	for _, partSpec in lobby.StageParts do
		local part = Instance.new("Part")
		part.Name = partSpec.Name
		part.Anchored = true
		-- 단단한 파트(Floor·Wall·CoreBase·Platform·Stage·Pedestal)만 충돌합니다. 장식·네온·전시 조형물은 판정/그림자에 영향 없음.
		local solid = LOBBY_SOLID_ROLES[partSpec.Role] == true
		part.CanCollide = solid
		if not solid then
			part.CanTouch = false
			part.CanQuery = false
			part.CastShadow = false
		end
		part.Size = Vector3.new(partSpec.Size.X, partSpec.Size.Y, partSpec.Size.Z)
		local position = Vector3.new(partSpec.Position.X, partSpec.Position.Y, partSpec.Position.Z)
		if partSpec.Shape == "Cylinder" then
			-- Cylinder: 기본 자세는 축 = Y(Size.X = 두께/높이, Size.Y/Z = 지름) — 디스크·기둥 모두 이 자세를 씁니다.
			-- Rotation이 있으면 그 위에 오일러 회전을 곱해 기울인 코어 네온 링 등을 만듭니다.
			part.Shape = Enum.PartType.Cylinder
			local baseFrame = CFrame.Angles(0, 0, math.rad(90))
			if partSpec.Rotation ~= nil then
				baseFrame = baseFrame
					* CFrame.Angles(
						math.rad(partSpec.Rotation.X),
						math.rad(partSpec.Rotation.Y),
						math.rad(partSpec.Rotation.Z)
					)
			end
			part.CFrame = baseFrame + position
		elseif partSpec.Rotation ~= nil then
			part.CFrame = CFrame.Angles(
				math.rad(partSpec.Rotation.X),
				math.rad(partSpec.Rotation.Y),
				math.rad(partSpec.Rotation.Z)
			) + position
		else
			part.Position = position
		end
		part.Color = Color3.fromHex(partSpec.Color)
		part.Material = MATERIALS[partSpec.Material] or Enum.Material.SmoothPlastic
		part.Transparency = if partSpec.Transparency ~= nil then partSpec.Transparency else 0
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = folder
		part:SetAttribute(Constants.Attributes.LobbyStageRole, partSpec.Role)
		CollectionService:AddTag(part, Constants.Tags.LobbyStage)
		roleCounts[partSpec.Role] = (roleCounts[partSpec.Role] or 0) + 1
		if solid then
			solidCount += 1
		end
		if partSpec.WeaponId ~= nil then
			part:SetAttribute(Constants.Attributes.LobbyWeaponId, partSpec.WeaponId)
		end

		local light = createLobbyLight(partSpec.Role, part, partSpec, lobby)

		if partSpec.PortalMode ~= nil then
			part:SetAttribute(Constants.Attributes.LobbyPortalMode, partSpec.PortalMode)
			CollectionService:AddTag(part, Constants.Tags.LobbyPortal)
			local portalModeId: string = partSpec.PortalMode
			local entry: PortalEntry = portalEntries[portalModeId] or { GlowPart = nil, PadPart = nil, Light = nil }
			portalEntries[portalModeId] = entry
			if partSpec.Role == "PortalGlow" then
				entry.GlowPart = part
				entry.Light = light
			elseif partSpec.Role == "PortalPad" then
				entry.PadPart = part
			end
		end

		local surface: SurfaceGui? = nil
		if partSpec.Surface ~= nil then
			surface = applySurfaceGui(partSpec.Surface, part, partSpec, lobby)
		end

		table.insert(lobbyStageEntries, {
			Part = part,
			BaseTransparency = part.Transparency,
			Light = light,
			Surface = surface,
		})
		created += 1
	end

	selectedPortalMode = nil
	lobbyStageVisible = true
	MapService.setLobbyStageVisible(true)
	MapService.setLobbyPortalSelected(Config.DefaultMode)

	print(
		"[PulseServer] MapService: 실내 허브 로비 생성 — 파트 "
			.. tostring(created)
			.. "개(단단함 "
			.. tostring(solidCount)
			.. " · 바닥 "
			.. tostring(roleCounts["Floor"] or 0)
			.. " · 외벽 "
			.. tostring(roleCounts["Wall"] or 0)
			.. " · 타일 "
			.. tostring(roleCounts["Tile"] or 0)
			.. " · 네온 트림 "
			.. tostring(roleCounts["Trim"] or 0)
			.. " · 기둥 "
			.. tostring(roleCounts["Pillar"] or 0)
			.. " · 천장 "
			.. tostring((roleCounts["Ceiling"] or 0) + (roleCounts["LightRib"] or 0))
			.. " · 코어 "
			.. tostring((roleCounts["CoreBase"] or 0) + (roleCounts["CoreGlow"] or 0) + (roleCounts["Core"] or 0) + (roleCounts["CoreRing"] or 0))
			.. " · 터미널 구조 "
			.. tostring(roleCounts["Portal"] or 0)
			.. " · 발광 패널 "
			.. tostring(roleCounts["PortalGlow"] or 0)
			.. " · 발판 "
			.. tostring(roleCounts["PortalPad"] or 0)
			.. " · 안내판 "
			.. tostring(roleCounts["PortalSign"] or 0)
			.. " · 전시 무기 "
			.. tostring(roleCounts["Weapon"] or 0)
			.. " · 페데스탈 "
			.. tostring(roleCounts["Pedestal"] or 0)
			.. " · 캐릭터 스테이지 "
			.. tostring((roleCounts["Stage"] or 0) + (roleCounts["StageFrame"] or 0))
			.. " · 이름표 "
			.. tostring(roleCounts["WeaponSign"] or 0)
			.. " · 현황판 "
			.. tostring(roleCounts["Board"] or 0)
			.. " · 바닥 라인/장식 "
			.. tostring(roleCounts["Decor"] or 0)
			.. ") + SurfaceGui 안내판 (홀 중심 "
			.. tostring(lobby.Center.X)
			.. ", "
			.. tostring(lobby.Center.Y)
			.. ", "
			.. tostring(lobby.Center.Z)
			.. " · Workspace."
			.. LOBBY_STAGE_FOLDER_NAME
			.. ")"
	)
	return created
end

-- 로비 광장 보이기/숨기기 (로비 상태에서만 보임). 파트를 다시 만들지 않고 투명도·조명·안내판만 바꿉니다.
function MapService.setLobbyStageVisible(visible: boolean): ()
	lobbyStageVisible = visible
	for _, entry in lobbyStageEntries do
		local part = entry.Part
		part.Transparency = if visible then entry.BaseTransparency else 1
		local light = entry.Light
		if light ~= nil then
			light.Enabled = visible
		end
		local surface = entry.Surface
		if surface ~= nil then
			surface.Enabled = visible
		end
	end
	if visible and selectedPortalMode ~= nil then
		-- 숨겼다 보일 때도 선택된 포탈 강조를 다시 적용합니다.
		MapService.setLobbyPortalSelected(selectedPortalMode)
	end
end

-- 6.2: 선택된 모드의 포탈만 밝게 강조합니다(발광 패널·발판 투명도 ↓, PointLight 밝기 ↑, 속성 LobbyPortalSelected).
--   · 포탈 진입(걷기)은 이 선택 상태만 바꿉니다 — 매치 자동 시작 없음.
function MapService.setLobbyPortalSelected(modeId: string?): boolean
	local lobby = Config.Lobby
	selectedPortalMode = modeId
	for portalMode, entry in portalEntries do
		local selected = portalMode == modeId
		local glowPart = entry.GlowPart
		if glowPart ~= nil then
			glowPart.Transparency = if selected then lobby.PortalSelectedTransparency else lobby.PortalIdleTransparency
			glowPart:SetAttribute(Constants.Attributes.LobbyPortalSelected, selected)
		end
		local padPart = entry.PadPart
		if padPart ~= nil then
			padPart.Transparency = if selected then lobby.PadSelectedTransparency else lobby.PadIdleTransparency
			padPart:SetAttribute(Constants.Attributes.LobbyPortalSelected, selected)
		end
		local light = entry.Light
		if light ~= nil then
			light.Brightness = if selected then lobby.PortalSelectedLightBrightness else lobby.PortalIdleLightBrightness
		end
	end
	return modeId ~= nil
end

function MapService.getSelectedLobbyPortal(): string?
	return selectedPortalMode
end

-- 6.3: 로비(미래형 실내 블루/시안 네온 조명 + 은은한 안개) ↔ 매치(기존 GRID 아레나 조명) 전환.
--   · Lighting 서비스가 없는 환경(테스트 스텁 등)에서는 pcall로 조용히 건너뜁니다.
--   · 로비에서는 Atmosphere(PulseLobbyAtmosphere)를 만들어 켜고, 매치에서는 제거합니다.
function MapService.setLobbyLighting(lobbyVisible: boolean): boolean
	local okService, lighting = pcall(function()
		return game:GetService("Lighting")
	end)
	if not okService or lighting == nil then
		return false
	end
	local preset = if lobbyVisible then Config.Lighting.Lobby else Config.Lighting.Match
	local applied = pcall(function()
		lighting.Brightness = preset.Brightness
		lighting.ClockTime = preset.ClockTime
		lighting.Ambient = Color3.new(preset.Ambient[1], preset.Ambient[2], preset.Ambient[3])
		lighting.OutdoorAmbient = Color3.new(preset.OutdoorAmbient[1], preset.OutdoorAmbient[2], preset.OutdoorAmbient[3])
		lighting.FogColor = Color3.new(preset.FogColor[1], preset.FogColor[2], preset.FogColor[3])
		lighting.FogStart = preset.FogStart
		lighting.FogEnd = preset.FogEnd
		lighting.GlobalShadows = preset.GlobalShadows
		lighting.EnvironmentDiffuseScale = preset.EnvironmentDiffuseScale
		lighting.EnvironmentSpecularScale = preset.EnvironmentSpecularScale
	end)
	if lobbyVisible then
		local atmosphereSpec = Config.Lighting.LobbyAtmosphere
		pcall(function()
			local existingAtmosphere = lighting:FindFirstChild("PulseLobbyAtmosphere")
			local atmosphere: Atmosphere
			if existingAtmosphere ~= nil and existingAtmosphere:IsA("Atmosphere") then
				atmosphere = existingAtmosphere
			else
				if existingAtmosphere ~= nil then
					existingAtmosphere:Destroy()
				end
				local created = Instance.new("Atmosphere")
				created.Name = "PulseLobbyAtmosphere"
				created.Parent = lighting
				atmosphere = created
			end
			atmosphere.Density = atmosphereSpec.Density
			atmosphere.Offset = atmosphereSpec.Offset
			atmosphere.Color = Color3.new(atmosphereSpec.Color[1], atmosphereSpec.Color[2], atmosphereSpec.Color[3])
			atmosphere.Decay = Color3.new(atmosphereSpec.Decay[1], atmosphereSpec.Decay[2], atmosphereSpec.Decay[3])
			atmosphere.Glare = atmosphereSpec.Glare
			atmosphere.Haze = atmosphereSpec.Haze
		end)
	else
		pcall(function()
			local atmosphere = lighting:FindFirstChild("PulseLobbyAtmosphere")
			if atmosphere ~= nil then
				atmosphere:Destroy()
			end
		end)
	end
	return applied
end

function MapService.isLobbyStageVisible(): boolean
	return lobbyStageVisible
end

function MapService.getLobbyStageFolder(): Folder?
	return lobbyStageFolder
end

-- 로비에서 플레이어가 설 자리를 UserId로 배번해 돌려줍니다(6.3: 실내 허브 남쪽 스폰 자리 8곳 — 중앙 코어와 터미널을 바라보는 방향).
function MapService.getLobbySpawnPoint(player: Player): Types.SpawnPointSpec?
	local lobby = Config.Lobby
	local spots = lobby.Spots
	if #spots == 0 then
		return nil
	end
	local index = (math.abs(player.UserId) % #spots) + 1
	local spot = spots[index]
	return {
		Id = index,
		Position = {
			X = lobby.Center.X + spot.X,
			Y = lobby.Center.Y + 4,
			Z = lobby.Center.Z + spot.Z,
		},
	}
end

-- ────────────────────────────────────────────────────────────────
-- 2단계 테스트용 구역 (벽·장애물 충돌 테스트 전용 — GRID 전체 맵 본구현 아님)
-- ────────────────────────────────────────────────────────────────

local function makeTestPart(parent: Instance, name: string, size: Types.Vec3, position: Types.Vec3, colorHex: string, materialName: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = true
	part.Size = Vector3.new(size.X, size.Y, size.Z)
	part.Position = Vector3.new(position.X, position.Y, position.Z)
	part.Color = Color3.fromHex(colorHex)
	part.Material = MATERIALS[materialName] or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Workspace.PulseTestZone 폴더를 새로 만들고 Config.TestZone 파트들을 생성합니다.
-- 반환: 생성한 파트 수 (실패 시 0)
function MapService.buildTestZone(): number
	local zone = Config.TestZone
	local existing = Workspace:FindFirstChild(TEST_ZONE_FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = TEST_ZONE_FOLDER_NAME
	folder.Parent = Workspace
	CollectionService:AddTag(folder, Constants.Tags.TestZone)

	local floor = makeTestPart(
		folder,
		"TestFloor",
		zone.FloorSize,
		zone.FloorPosition,
		zone.FloorColor,
		"Concrete"
	)
	CollectionService:AddTag(floor, Constants.Tags.TestZone)
	floor:SetAttribute(Constants.Attributes.TestZonePart, "Floor")

	local partCount = 1
	for _, partSpec in zone.Parts do
		local part = makeTestPart(folder, partSpec.Name, partSpec.Size, partSpec.Position, partSpec.Color, partSpec.Material)
		CollectionService:AddTag(part, Constants.Tags.TestZone)
		part:SetAttribute(Constants.Attributes.TestZonePart, partSpec.Role)
		if partSpec.Role == "Cover" then
			CollectionService:AddTag(part, Constants.Tags.Cover)
		else
			CollectionService:AddTag(part, Constants.Tags.TestWall)
		end
		partCount += 1
	end

	-- 스폰 지점 1곳(테스트 구역 중앙 바닥 위). Neutral = 팀 없음, Duration = 0(바로 스폰)
	local floorTopY = zone.FloorPosition.Y + zone.FloorSize.Y / 2
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "TestSpawn"
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.Position = Vector3.new(zone.SpawnPosition.X, floorTopY + 0.5, zone.SpawnPosition.Z)
	spawn.Color = Color3.fromHex(Config.UI.EnergyColor)
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.BottomSurface = Enum.SurfaceType.Smooth
	spawn.Parent = folder
	CollectionService:AddTag(spawn, Constants.Tags.TestZone)

	print(
		"[PulseServer] MapService: 2단계 테스트용 구역 생성 — 파트 "
			.. tostring(partCount)
			.. "개(바닥 "
			.. tostring(zone.FloorSize.X)
			.. "×"
			.. tostring(zone.FloorSize.Z)
			.. ", 벽·엄폐물·경계벽) + 스폰 1곳 (Workspace."
			.. TEST_ZONE_FOLDER_NAME
			.. ")"
	)
	return partCount
end

-- ────────────────────────────────────────────────────────────────
-- 3단계: 충전 구역 A/B/C 시각 파트 (Workspace.PulseEnergyZones)
-- ────────────────────────────────────────────────────────────────

local function makeZoneLabelText(label: string, regen: number, occupied: number): string
	local base = label .. " · 충전 +" .. tostring(regen) .. "/s"
	if occupied > 0 then
		return base .. " · 사용 중 " .. tostring(occupied) .. "명"
	end
	return base
end

-- Workspace.PulseEnergyZones 폴더를 (있으면 지우고) 새로 만들어 구역 3곳을 배치합니다.
-- 반환: 생성한 구역 수 (실패 시 0)
function MapService.buildEnergyZones(): number
	local spec = Config.getMap(currentMapId)
	if spec == nil then
		return 0
	end
	local existing = Workspace:FindFirstChild(ENERGY_ZONE_FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end
	zoneEntries = {}

	local folder = Instance.new("Folder")
	folder.Name = ENERGY_ZONE_FOLDER_NAME
	folder.Parent = Workspace

	local created = 0
	for _, zone in spec.EnergyZones do
		local color = Color3.fromHex(zone.Color)

		-- 바닥에 깔린 네온 원판: Cylinder를 90도 돌려 두께 0.2 studs 원판으로. CanCollide=false → 지나가기만 하면 감지
		local part = Instance.new("Part")
		part.Name = "EnergyZone_" .. zone.Label
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(0.2, zone.Radius * 2, zone.Radius * 2)
		part.CFrame = CFrame.Angles(0, 0, math.rad(90)) + Vector3.new(zone.Position.X, spec.FloorY + 0.12, zone.Position.Z)
		part.Color = color
		part.Material = Enum.Material.Neon
		part.Transparency = ZONE_IDLE_TRANSPARENCY
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Parent = folder
		part:SetAttribute(Constants.Attributes.ZoneId, zone.Id)
		part:SetAttribute(Constants.Attributes.ZoneLabel, zone.Label)
		part:SetAttribute(Constants.Attributes.ZoneRegen, zone.RegenPerSecond)
		part:SetAttribute(Constants.Attributes.OccupiedCount, 0)
		part:SetAttribute(Constants.Attributes.ZoneOccupied, false)
		CollectionService:AddTag(part, Constants.Tags.EnergyZone)

		-- 빛: 아무도 없을 때는 은은하게, 사용 중이면 밝아집니다.
		local glow = Instance.new("PointLight")
		glow.Name = "ZoneGlow"
		glow.Color = color
		glow.Range = zone.Radius + 6
		glow.Brightness = ZONE_IDLE_BRIGHTNESS
		glow.Enabled = true
		glow.Parent = part

		-- 바닥 원판 위 라벨 (A · 충전 +30/s [· 사용 중 N명])
		local billboard = Instance.new("BillboardGui")
		billboard.Name = "ZoneLabel"
		billboard.Size = UDim2.fromOffset(220, 36)
		billboard.StudsOffset = Vector3.new(0, 4, 0)
		billboard.MaxDistance = 200
		billboard.Adornee = part
		billboard.Parent = part

		local labelText = Instance.new("TextLabel")
		labelText.Name = "Text"
		labelText.Size = UDim2.fromScale(1, 1)
		labelText.BackgroundTransparency = 1
		labelText.Font = Enum.Font.GothamBold
		labelText.TextSize = 18
		labelText.TextColor3 = color
		labelText.TextStrokeTransparency = 0.35
		labelText.Text = makeZoneLabelText(zone.Label, zone.RegenPerSecond, 0)
		labelText.Parent = billboard

		-- 6단계: 라벨 가독성 통일 — 크고 얇은 외곽선(UIStroke)으로 A/B/C 디자인을 맞춥니다.
		local labelStroke = Instance.new("UIStroke")
		labelStroke.Name = "LabelStroke"
		labelStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		labelStroke.Color = Color3.fromHex(Config.UI.PanelColor)
		labelStroke.Thickness = 2
		labelStroke.Transparency = 0.25
		labelStroke.Parent = labelText

		zoneEntries[zone.Label] = {
			Label = zone.Label,
			ZoneId = zone.Id,
			DisplayName = zone.DisplayName,
			RegenPerSecond = zone.RegenPerSecond,
			Part = part,
			Glow = glow,
			LabelText = labelText,
			OccupiedCount = 0,
		}
		created += 1
	end

	local zoneSummary: { string } = {}
	for _, zone in spec.EnergyZones do
		table.insert(zoneSummary, zone.Label .. " " .. zone.DisplayName .. "(" .. tostring(zone.RegenPerSecond) .. "/s)")
	end
	print(
		"[PulseServer] MapService: 충전 구역 "
			.. tostring(created)
			.. "곳 생성 — "
			.. table.concat(zoneSummary, " · ")
			.. " (Workspace."
			.. ENERGY_ZONE_FOLDER_NAME
			.. ")"
	)
	return created
end

-- 구역 라벨("A"|"B"|"C")의 점유 인원을 바꾸고 파트 속성·투명도·빛·라벨을 갱신합니다.
-- 실제로 값이 바뀌었으면 true. (서버가 바꾼 파트 속성은 모든 클라이언트에 복제됩니다)
function MapService.setZoneOccupantCount(label: string, count: number): boolean
	local entry: ZoneEntry? = zoneEntries[label]
	if entry == nil then
		return false
	end
	local safeCount = math.max(0, math.floor(count))
	if entry.OccupiedCount == safeCount then
		return false
	end
	entry.OccupiedCount = safeCount
	local occupied = safeCount > 0
	local part = entry.Part
	part:SetAttribute(Constants.Attributes.OccupiedCount, safeCount)
	part:SetAttribute(Constants.Attributes.ZoneOccupied, occupied)
	part.Transparency = if occupied then ZONE_ACTIVE_TRANSPARENCY else ZONE_IDLE_TRANSPARENCY
	local glow = entry.Glow
	if glow ~= nil then
		glow.Brightness = if occupied then ZONE_ACTIVE_BRIGHTNESS else ZONE_IDLE_BRIGHTNESS
	end
	local labelText = entry.LabelText
	if labelText ~= nil then
		labelText.Text = makeZoneLabelText(entry.Label, entry.RegenPerSecond, safeCount)
	end
	return true
end

-- { ["A"] = 1, ["B"] = 0, ["C"] = 2 } 처럼 구역 라벨별 인원을 한 번에 반영합니다.
-- 반환: 실제로 바뀐 구역 수
function MapService.applyZoneOccupancy(counts: { [string]: number }?): number
	local spec = Config.getMap(currentMapId)
	if spec == nil then
		return 0
	end
	local changed = 0
	for _, zone in spec.EnergyZones do
		local count = 0
		if counts ~= nil then
			count = counts[zone.Label] or 0
		end
		if MapService.setZoneOccupantCount(zone.Label, count) then
			changed += 1
		end
	end
	return changed
end

-- 모든 구역을 비어 있는 상태로 되돌립니다(퇴장 정리·맵 재생성 등).
function MapService.resetZoneOccupancy(): number
	return MapService.applyZoneOccupancy(nil)
end

function MapService.getZoneOccupantCount(label: string): number
	local entry: ZoneEntry? = zoneEntries[label]
	if entry == nil then
		return 0
	end
	return entry.OccupiedCount
end

function MapService.getEnergyZonePart(label: string): BasePart?
	local entry: ZoneEntry? = zoneEntries[label]
	if entry == nil then
		return nil
	end
	return entry.Part
end

-- 라벨로 충전 구역 설정표를 찾습니다(없으면 nil).
function MapService.getEnergyZoneByLabel(label: string): Types.EnergyZoneSpec?
	local spec = Config.getMap(currentMapId)
	if spec == nil then
		return nil
	end
	for _, zone in spec.EnergyZones do
		if zone.Label == label then
			return zone
		end
	end
	return nil
end

function MapService.getCurrentMapId(): string
	return currentMapId
end

-- 존재하는 맵 id일 때만 바꿉니다.
function MapService.setCurrentMap(mapId: string): boolean
	if Config.getMap(mapId) == nil then
		return false
	end
	currentMapId = mapId
	return true
end

-- mapId를 주지 않으면 현재 맵의 설정표를 돌려줍니다.
function MapService.getSpec(mapId: string?): Types.MapSpec?
	if mapId ~= nil then
		return Config.getMap(mapId)
	end
	return Config.getMap(currentMapId)
end

function MapService.getSpawnCount(): number
	local spec = Config.getMap(currentMapId)
	if spec == nil then
		return 0
	end
	return #spec.SpawnPoints
end

-- 1번부터 시작하는 스폰 지점. 범위를 벗어나면 nil.
function MapService.getSpawnPoint(index: number): Types.SpawnPointSpec?
	local spec = Config.getMap(currentMapId)
	if spec == nil then
		return nil
	end
	if index < 1 or index > #spec.SpawnPoints then
		return nil
	end
	local spawn: Types.SpawnPointSpec? = spec.SpawnPoints[index]
	return spawn
end

-- 5단계: 스폰 지점 번호(1번부터)의 3D 좌표. 없으면 nil.
function MapService.getSpawnPosition(index: number): Vector3?
	local spawn = MapService.getSpawnPoint(index)
	if spawn == nil then
		return nil
	end
	return Vector3.new(spawn.Position.X, spawn.Position.Y, spawn.Position.Z)
end

-- 스폰 지점 목록(읽기 전용으로 취급하세요 — 복사본이 아니라 Config 표를 그대로 돌려줍니다).
function MapService.getSpawnPoints(): { Types.SpawnPointSpec }
	local spec = Config.getMap(currentMapId)
	if spec == nil then
		return {}
	end
	return spec.SpawnPoints
end

-- 충전 구역 목록(읽기 전용으로 취급).
function MapService.getEnergyZones(): { Types.EnergyZoneSpec }
	local spec = Config.getMap(currentMapId)
	if spec == nil then
		return {}
	end
	return spec.EnergyZones
end

-- 특정 좌표가 충전 구역 안이면 그 구역 설정을, 아니면 nil을 돌려줍니다.
-- 판정: 수평 거리 <= Radius 이고, 높이가 구역 바닥 ~ 바닥 + Height 사이.
function MapService.findEnergyZone(position: Vector3): Types.EnergyZoneSpec?
	local spec = Config.getMap(currentMapId)
	if spec == nil then
		return nil
	end
	for _, zone in spec.EnergyZones do
		local dx = position.X - zone.Position.X
		local dz = position.Z - zone.Position.Z
		local withinRadius = (dx * dx + dz * dz) <= (zone.Radius * zone.Radius)
		local withinHeight = position.Y >= zone.Position.Y and position.Y <= zone.Position.Y + zone.Height
		if withinRadius and withinHeight then
			return zone
		end
	end
	return nil
end

-- 경기장 경계 안인지 검사합니다. (서버가 클라이언트 위치를 검증할 때 사용할 뼈대)
function MapService.isInsideBounds(position: Vector3): boolean
	local spec = Config.getMap(currentMapId)
	if spec == nil then
		return false
	end
	local halfX = spec.Size.X / 2
	local halfZ = spec.Size.Z / 2
	if math.abs(position.X) > halfX or math.abs(position.Z) > halfZ then
		return false
	end
	return position.Y >= spec.FloorY and position.Y <= spec.FloorY + spec.Size.Y
end

return MapService
