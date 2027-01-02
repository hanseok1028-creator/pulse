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
	local markerDiameter = Config.Match.SpawnMarkerSize
	local markerHeight = Config.Match.SpawnMarkerHeight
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
		pad.Color = Color3.fromHex(Config.UI.EnergyColor)
		pad.Material = Enum.Material.Neon
		pad.Transparency = 0.35
		pad.TopSurface = Enum.SurfaceType.Smooth
		pad.BottomSurface = Enum.SurfaceType.Smooth
		pad.Parent = folder
		pad:SetAttribute(Constants.Attributes.SpawnIndex, spawn.Id)
		CollectionService:AddTag(pad, Constants.Tags.SpawnPoint)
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
			.. "곳 (Workspace."
			.. GRID_FOLDER_NAME
			.. ")"
	)
	return partCount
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
