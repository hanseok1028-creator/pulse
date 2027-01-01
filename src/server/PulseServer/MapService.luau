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

	1단계에서 하지 않는 일 (2단계)
	  · GRID 3D 파트 생성(중앙 광장 · 좌우 통로 · 2층 · 엄폐물 · 충전 구역 파트)
	  · 파트에 CollectionService 태그(Constants.Tags)와 속성(Constants.Attributes) 붙이기
	  · 실제 스폰 위치로 캐릭터 이동

	좌표 규칙: 원점 (0, 0, 0)이 경기장 바닥 중앙. X = 좌우(가로), Z = 앞뒤(세로), Y = 높이.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Types = require(ReplicatedStorage.PulseShared.Types)

local MapService = {}

local currentMapId: string = Config.DefaultMap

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
			.. "곳). 3D 파트 생성은 2단계에서 합니다."
	)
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
