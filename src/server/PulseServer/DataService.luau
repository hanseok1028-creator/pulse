--!strict
--[[
	PULSE · DataService (Server / ServerScriptService.PulseServer.DataService)
	────────────────────────────────────────────────────────────────────────
	플레이어 저장 데이터(외형 · 펄스 색상 · 통계 · 설정)를 다루는 뼈대입니다.

	1단계에서 하는 일
	  · 기본 프로필(Config.Data.DefaultProfile)을 메모리에 만들고 돌려줍니다.
	  · 저장본이 손상됐거나 이전 버전이어도 안전하게 기본값으로 보정하는 sanitize()를 갖춥니다.
	  · DataStore 읽기/쓰기 래퍼(loadFromStore / saveToStore)를 pcall + 재시도로 준비만 해 둡니다.

	1단계에서 하지 않는 일 (2단계 이후)
	  · 접속 시 DataStore에서 실제로 불러오기 / 퇴장 시 저장 / 자동 저장 루프
	  · 저장 실패 시 세션 락·재시도 큐·버전 마이그레이션

	안전 원칙
	  · DataStore 호출은 반드시 pcall로 감싸고, 실패해도 게임 진행을 막지 않습니다.
	  · 불러온 값은 그대로 믿지 않고 sanitize()를 통과시킨 뒤에만 사용합니다.
	  · 저장 키는 Constants.DataStore.KeyPrefix .. UserId 로만 만듭니다.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Types = require(ReplicatedStorage.PulseShared.Types)

local DataService = {}

local profiles: { [number]: Types.ProfileData } = {}
local store: GlobalDataStore? = nil
local storeUnavailable = false

-- ────────────────────────────────────────────────────────────────
-- 내부 도우미
-- ────────────────────────────────────────────────────────────────

local function isFiniteNonNegative(value: any): boolean
	return type(value) == "number" and value == value and value >= 0 and value ~= math.huge
end

local function isHexColor(value: any): boolean
	return type(value) == "string" and string.match(value, "^#%x%x%x%x%x%x$") ~= nil
end

-- DataStore 핸들을 처음 한 번만 얻습니다. 실패(Studio API 액세스 꺼짐 등)하면 nil을 돌려주고 기억합니다.
local function getStore(): GlobalDataStore?
	if store ~= nil then
		return store
	end
	if storeUnavailable then
		return nil
	end
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Constants.DataStore.StoreName)
	end)
	if ok then
		store = result :: GlobalDataStore
		return store
	end
	storeUnavailable = true
	warn("[PulseServer] DataService: DataStore를 열 수 없어 메모리 프로필만 사용합니다 — " .. tostring(result))
	return nil
end

local function makeKey(userId: number): string
	return Constants.DataStore.KeyPrefix .. tostring(userId)
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API
-- ────────────────────────────────────────────────────────────────

-- 항상 새 기본 프로필 표를 만들어 돌려줍니다(공유 참조 없음).
function DataService.makeDefaultProfile(): Types.ProfileData
	local defaults = Config.Data.DefaultProfile
	return {
		SchemaVersion = defaults.SchemaVersion,
		PulseColor = defaults.PulseColor,
		Stats = {
			MatchesPlayed = defaults.Stats.MatchesPlayed,
			Wins = defaults.Stats.Wins,
			Kills = defaults.Stats.Kills,
			Deaths = defaults.Stats.Deaths,
		},
		Settings = {
			SfxEnabled = defaults.Settings.SfxEnabled,
			MusicEnabled = defaults.Settings.MusicEnabled,
		},
	}
end

-- 불러온 원본(any)을 안전한 프로필로 보정합니다.
-- 잘못된 타입·음수·비정상 색상은 기본값으로 되돌리고, 모르는 필드는 버립니다.
function DataService.sanitize(raw: any): Types.ProfileData
	local profile = DataService.makeDefaultProfile()
	if type(raw) ~= "table" then
		return profile
	end

	if isHexColor(raw.PulseColor) then
		profile.PulseColor = raw.PulseColor
	end

	if type(raw.Stats) == "table" then
		if isFiniteNonNegative(raw.Stats.MatchesPlayed) then
			profile.Stats.MatchesPlayed = math.floor(raw.Stats.MatchesPlayed)
		end
		if isFiniteNonNegative(raw.Stats.Wins) then
			profile.Stats.Wins = math.floor(raw.Stats.Wins)
		end
		if isFiniteNonNegative(raw.Stats.Kills) then
			profile.Stats.Kills = math.floor(raw.Stats.Kills)
		end
		if isFiniteNonNegative(raw.Stats.Deaths) then
			profile.Stats.Deaths = math.floor(raw.Stats.Deaths)
		end
	end

	if type(raw.Settings) == "table" then
		if type(raw.Settings.SfxEnabled) == "boolean" then
			profile.Settings.SfxEnabled = raw.Settings.SfxEnabled
		end
		if type(raw.Settings.MusicEnabled) == "boolean" then
			profile.Settings.MusicEnabled = raw.Settings.MusicEnabled
		end
	end

	profile.SchemaVersion = Constants.DataStore.SchemaVersion
	return profile
end

function DataService.init(): ()
	profiles = {}
	store = nil
	storeUnavailable = false
	print(
		"[PulseServer] DataService 초기화 — 저장 스키마 v"
			.. tostring(Constants.DataStore.SchemaVersion)
			.. ", 아직은 메모리 프로필만 사용합니다(DataStore 실연동은 5단계 예정)."
	)
end

-- 접속한 플레이어의 프로필을 준비해 돌려줍니다.
-- 1단계: DataStore를 부르지 않고 기본 프로필을 메모리에 둡니다.
-- 2단계: loadFromStore(player.UserId) 결과를 sanitize()에 통과시켜 넣습니다.
function DataService.loadProfile(player: Player): Types.ProfileData
	local existing: Types.ProfileData? = profiles[player.UserId]
	if existing ~= nil then
		return existing
	end
	local profile = DataService.makeDefaultProfile()
	profiles[player.UserId] = profile
	return profile
end

function DataService.getProfile(player: Player): Types.ProfileData?
	local profile: Types.ProfileData? = profiles[player.UserId]
	return profile
end

-- 펄스 색상 변경 (외형 꾸미기용). "#RRGGBB" 형식만 허용합니다.
function DataService.setPulseColor(player: Player, hex: string): boolean
	local profile: Types.ProfileData? = profiles[player.UserId]
	if profile == nil or not isHexColor(hex) then
		return false
	end
	profile.PulseColor = hex
	return true
end

-- 5단계: 유효 경기(개인전·1대1·2대2) 결과를 메모리 프로필 전적에 반영합니다.
--   · 연습장·중단 경기는 MatchService가 이 함수를 부르지 않습니다(전적 미변경).
--   · DataStore 실연동은 이번 단계 범위 밖입니다(메모리 프로필만 갱신).
function DataService.recordMatchResult(player: Player, won: boolean, kills: number, deaths: number): Types.ProfileStats?
	local profile: Types.ProfileData? = profiles[player.UserId]
	if profile == nil then
		return nil
	end
	local safeKills = if type(kills) == "number" and kills == kills and kills > 0 then math.floor(kills) else 0
	local safeDeaths = if type(deaths) == "number" and deaths == deaths and deaths > 0 then math.floor(deaths) else 0
	profile.Stats.MatchesPlayed += 1
	if won == true then
		profile.Stats.Wins += 1
	end
	profile.Stats.Kills += safeKills
	profile.Stats.Deaths += safeDeaths
	return profile.Stats
end

-- 퇴장 시 메모리에서 정리합니다. (아직 저장하지 않음 — DataStore 실연동은 이번 단계 범위 밖)
function DataService.releaseProfile(player: Player): ()
	profiles[player.UserId] = nil
end

-- 6단계 수정(v0.6.2): 서버 세션 누적 기록 — 지금 이 서버에 접속한 플레이어들의 메모리 프로필 전적입니다.
--   · DataStore 실연동 없이 이번 서버 세션에서 쌓인 값만 반환합니다(가짜 데이터 없음 — 아직 경기가 없으면 0).
--   · 로비 3D 현황판(누적 처치·승 상위 5명)과 전적 팝업(승·패·처치·사망)이 이 값을 표시합니다.
function DataService.buildSessionRecords(): { Types.SessionRecord }
	local records: { Types.SessionRecord } = {}
	for _, player in Players:GetPlayers() do
		local profile: Types.ProfileData? = profiles[player.UserId]
		local stats = if profile ~= nil then profile.Stats else nil
		local matches = if stats ~= nil then stats.MatchesPlayed else 0
		local wins = if stats ~= nil then stats.Wins else 0
		local displayName: any = (player :: any).DisplayName
		if type(displayName) ~= "string" or #displayName == 0 then
			displayName = player.Name
		end
		table.insert(records, {
			userId = player.UserId,
			displayName = displayName,
			matches = matches,
			wins = wins,
			losses = math.max(0, matches - wins),
			kills = if stats ~= nil then stats.Kills else 0,
			deaths = if stats ~= nil then stats.Deaths else 0,
		})
	end
	return records
end

-- ────────────────────────────────────────────────────────────────
-- DataStore 래퍼 (5단계에서 loadProfile / releaseProfile에 연결)
-- ────────────────────────────────────────────────────────────────

-- 반환: (성공 여부, 값 또는 오류)
function DataService.loadFromStore(userId: number): (boolean, any)
	local target = getStore()
	if target == nil then
		return false, "DataStoreUnavailable"
	end
	local key = makeKey(userId)
	local lastError: any = "UnknownError"
	for attempt = 1, Constants.DataStore.MaxRetries do
		local ok, result = pcall(function()
			return target:GetAsync(key)
		end)
		if ok then
			return true, result
		end
		lastError = result
		if attempt < Constants.DataStore.MaxRetries then
			task.wait(Constants.DataStore.RetryDelaySeconds * attempt)
		end
	end
	warn("[PulseServer] DataService.loadFromStore 실패 (" .. key .. "): " .. tostring(lastError))
	return false, lastError
end

-- UpdateAsync로 저장해 다른 서버가 동시에 저장한 최신 값을 덮어쓰지 않도록 합니다.
function DataService.saveToStore(userId: number, profile: Types.ProfileData): boolean
	local target = getStore()
	if target == nil then
		return false
	end
	local key = makeKey(userId)
	local lastError: any = "UnknownError"
	for attempt = 1, Constants.DataStore.MaxRetries do
		local ok, err = pcall(function()
			target:UpdateAsync(key, function(_current: any)
				return profile
			end)
		end)
		if ok then
			return true
		end
		lastError = err
		if attempt < Constants.DataStore.MaxRetries then
			task.wait(Constants.DataStore.RetryDelaySeconds * attempt)
		end
	end
	warn("[PulseServer] DataService.saveToStore 실패 (" .. key .. "): " .. tostring(lastError))
	return false
end

return DataService
