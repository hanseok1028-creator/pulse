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

	2단계에서도 하지 않는 일 (다음 단계)
	  · GRID 3D 맵 본구현(중앙 광장 · 좌우 통로 · 2층 · 계단 · 실제 충전 구역 파트)
	  · 실제 스폰 지점 8곳 배정·이동 (MatchService·스폰 시스템)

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
}

local TEST_ZONE_FOLDER_NAME = "PulseTestZone"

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
			.. " studs, 스폰 "
			.. tostring(#spec.SpawnPoints)
			.. "곳, 충전 구역 "
			.. tostring(#spec.EnergyZones)
			.. "곳). GRID 3D 본구현은 다음 단계, 지금은 2단계 테스트용 구역만 만듭니다."
	)
	MapService.buildTestZone()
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
