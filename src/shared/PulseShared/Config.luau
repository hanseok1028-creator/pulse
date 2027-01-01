--!strict
--[[
	PULSE · Config (Shared / ReplicatedStorage.PulseShared.Config)
	────────────────────────────────────────────────────────────────────────
	게임의 모든 "숫자와 설정"을 한곳에 모은 데이터 모듈입니다.

	원칙
	  · 이 파일에는 순수 데이터만 둡니다. (Roblox 인스턴스, Color3, Vector3 사용 금지)
	    → 색상은 "#RRGGBB" 문자열, 위치는 { X, Y, Z } 숫자 표로 적습니다.
	    → 덕분에 Roblox Studio 없이도 Luau CLI로 수치 정합성 테스트를 돌릴 수 있습니다.
	  · 서버·클라이언트 모두 이 파일 하나만 참조합니다. 수치를 바꿀 때는 여기만 고치세요.
	  · 타입 정의는 Types.luau, Remote 이름·속성 키 같은 식별자는 Constants.luau에 있습니다.

	1단계에서는 수치와 검증 함수(Config.validate)만 확정하고,
	실제 소모·충전·전투 계산은 2단계 이후 각 서비스가 이 값을 읽어 처리합니다.
]]

local Config = {}

-- ────────────────────────────────────────────────────────────────
-- 0. 기본 정보
-- ────────────────────────────────────────────────────────────────

type GameInfo = {
	Name: string,
	DisplayName: string,
	Description: string,
	Platforms: { string },
}

local Game: GameInfo = {
	Name = "PULSE",
	DisplayName = "PULSE",
	Description = "펄스 에너지로 대시·실드를 쓰고 세 가지 무기로 싸우는 3D 멀티플레이 경쟁 게임",
	Platforms = { "Mobile", "PC" },
}

Config.Version = "0.1.0-phase1"
Config.Phase = 1
Config.Game = Game

-- ────────────────────────────────────────────────────────────────
-- 1. 펄스 에너지
--    최대 100 / 대시 25 소모 / 실드 40 소모 / 자동 충전 / 충전 구역
-- ────────────────────────────────────────────────────────────────

type EnergyConfig = {
	Max: number,
	Min: number,
	DashCost: number,
	ShieldCost: number,
	ShieldDurationSeconds: number,
	ShieldCooldownSeconds: number,
	AutoRegenPerSecond: number,
	AutoRegenDelaySeconds: number,
	ZoneRegenPerSecond: number,
	ZoneTickSeconds: number,
	DeathResetTo: number,
}

local Energy: EnergyConfig = {
	Max = 100,
	Min = 0,

	DashCost = 25, -- 대시 1회 소모
	ShieldCost = 40, -- 실드 1회 소모

	ShieldDurationSeconds = 4, -- 실드 유지 시간
	ShieldCooldownSeconds = 1.5, -- 실드 재사용 대기

	AutoRegenPerSecond = 10, -- 마지막 사용 후 지연이 끝나면 1초에 10 회복
	AutoRegenDelaySeconds = 2.5, -- 마지막 소모 후 자동 충전 시작까지 대기

	-- 충전 구역(GRID의 EnergyZones) 안에 있을 때의 기본 추가 회복량 (구역별 RegenPerSecond가 우선)
	ZoneRegenPerSecond = 30,
	ZoneTickSeconds = 0.25, -- 충전 구역 판정 주기(서버 틱)

	DeathResetTo = 100, -- 부활 시 에너지
}

Config.Energy = Energy

-- ────────────────────────────────────────────────────────────────
-- 2. 캐릭터 · 이동 (모든 캐릭터의 기본 능력치는 동일)
-- ────────────────────────────────────────────────────────────────

type CharacterConfig = {
	BaseHealth: number,
	WalkSpeed: number,
	JumpPower: number,
	JumpHeight: number,
	DashDistanceStuds: number,
	DashDurationSeconds: number,
	DashCooldownSeconds: number,
	SpawnRespawnSeconds: number,
}

local Character: CharacterConfig = {
	BaseHealth = 100,
	WalkSpeed = 16,
	JumpPower = 50,
	JumpHeight = 7.2,

	DashDistanceStuds = 24, -- 대시 1회 이동 거리
	DashDurationSeconds = 0.18, -- 대시 이동에 걸리는 시간
	DashCooldownSeconds = 0.9, -- 대시 재사용 대기

	SpawnRespawnSeconds = 3, -- 기본 부활 대기(모드별 RespawnSeconds가 우선)
}

Config.Character = Character

-- 외형은 자유롭게 바꿀 수 있고 능력치에는 영향을 주지 않습니다.
type AppearanceConfig = {
	Customizable: boolean,
	AffectsStats: boolean,
	Categories: { string },
	DefaultPulseColor: string,
}

local Appearance: AppearanceConfig = {
	Customizable = true,
	AffectsStats = false,
	Categories = { "Body", "Clothing", "Accessory", "PulseColor" },
	DefaultPulseColor = "#22D3EE",
}

Config.Appearance = Appearance

-- ────────────────────────────────────────────────────────────────
-- 3. 무기 3종 (BLASTER / RAPID / CHARGER) — 공정 밸런스, 특징 분리
--    · FireRate      : 초당 발사 수 (shots/sec)
--    · ProjectileSpeed / Range : studs, studs/sec
--    · EnergyCost    : 발사 1회 소모 에너지
--    · ChargeTimeSeconds : 0이면 즉시 발사, > 0이면 누른 뒤 이 시간만큼 충전 후 발사
-- ────────────────────────────────────────────────────────────────

type WeaponSpec = {
	Id: string,
	DisplayName: string,
	Role: string,
	Description: string,
	Damage: number,
	FireRate: number,
	ProjectileSpeed: number,
	Range: number,
	EnergyCost: number,
	SpreadDegrees: number,
	ProjectileRadius: number,
	ChargeTimeSeconds: number,
}

local Weapons: { [string]: WeaponSpec } = {
	BLASTER = {
		Id = "BLASTER",
		DisplayName = "블래스터",
		Role = "균형형",
		Description = "중거리에서 안정적으로 연사하는 기본 무기. 어떤 상황에서도 무난합니다.",
		Damage = 25,
		FireRate = 2.5,
		ProjectileSpeed = 120,
		Range = 120,
		EnergyCost = 5,
		SpreadDegrees = 0.8,
		ProjectileRadius = 0.6,
		ChargeTimeSeconds = 0,
	},
	RAPID = {
		Id = "RAPID",
		DisplayName = "래피드",
		Role = "근접 연사형",
		Description = "짧은 사거리에서 빠르게 쏟아붓습니다. 대신 에너지 소모가 큽니다.",
		Damage = 8,
		FireRate = 10,
		ProjectileSpeed = 140,
		Range = 55,
		EnergyCost = 3,
		SpreadDegrees = 3.5,
		ProjectileRadius = 0.4,
		ChargeTimeSeconds = 0,
	},
	CHARGER = {
		Id = "CHARGER",
		DisplayName = "차저",
		Role = "고위력 저격형",
		Description = "잠시 충전한 뒤 강한 한 발을 쏩니다. 맞히면 큰 피해를 줍니다.",
		Damage = 60,
		FireRate = 0.8,
		ProjectileSpeed = 220,
		Range = 200,
		EnergyCost = 15,
		SpreadDegrees = 0.2,
		ProjectileRadius = 0.5,
		ChargeTimeSeconds = 1.2,
	},
}

Config.Weapons = Weapons
Config.WeaponOrder = { "BLASTER", "RAPID", "CHARGER" }
Config.DefaultWeapon = "BLASTER"

-- ────────────────────────────────────────────────────────────────
-- 4. 게임 모드 4종 (FFA / Duel / Duo / Practice)
--    · TeamCount = 0 이면 개인전(팀 없음), > 0 이면 팀전
--    · Practice는 점수·시간 제한이 없습니다 (ScoreLimit = 0, TimeLimitSeconds = 0).
-- ────────────────────────────────────────────────────────────────

type ModeSpec = {
	Id: string,
	DisplayName: string,
	Description: string,
	MinPlayers: number,
	MaxPlayers: number,
	TeamCount: number,
	TeamSize: number,
	ScoreLimit: number,
	TimeLimitSeconds: number,
	RespawnSeconds: number,
	FriendlyFire: boolean,
	IsPractice: boolean,
}

local Modes: { [string]: ModeSpec } = {
	FFA = {
		Id = "FFA",
		DisplayName = "개인전",
		Description = "모두가 적입니다. 2~8명이 점수를 겨룹니다.",
		MinPlayers = 2,
		MaxPlayers = 8,
		TeamCount = 0,
		TeamSize = 1,
		ScoreLimit = 20,
		TimeLimitSeconds = 300,
		RespawnSeconds = 3,
		FriendlyFire = false,
		IsPractice = false,
	},
	Duel = {
		Id = "Duel",
		DisplayName = "1대1",
		Description = "둘만의 정면 승부. 먼저 10점을 가져가면 이깁니다.",
		MinPlayers = 2,
		MaxPlayers = 2,
		TeamCount = 2,
		TeamSize = 1,
		ScoreLimit = 10,
		TimeLimitSeconds = 180,
		RespawnSeconds = 3,
		FriendlyFire = false,
		IsPractice = false,
	},
	Duo = {
		Id = "Duo",
		DisplayName = "2대2",
		Description = "둘씩 팀을 이뤄 싸웁니다. 팀 점수 15점을 먼저 달성하면 승리합니다.",
		MinPlayers = 4,
		MaxPlayers = 4,
		TeamCount = 2,
		TeamSize = 2,
		ScoreLimit = 15,
		TimeLimitSeconds = 240,
		RespawnSeconds = 4,
		FriendlyFire = false,
		IsPractice = false,
	},
	Practice = {
		Id = "Practice",
		DisplayName = "연습장",
		Description = "혼자서 이동·대시·실드·무기를 자유롭게 연습합니다. 점수와 시간 제한이 없습니다.",
		MinPlayers = 1,
		MaxPlayers = 1,
		TeamCount = 0,
		TeamSize = 1,
		ScoreLimit = 0,
		TimeLimitSeconds = 0,
		RespawnSeconds = 1,
		FriendlyFire = false,
		IsPractice = true,
	},
}

Config.Modes = Modes
Config.ModeOrder = { "FFA", "Duel", "Duo", "Practice" }
Config.DefaultMode = "FFA"

-- ────────────────────────────────────────────────────────────────
-- 5. 맵 GRID (첫 번째 맵 메타데이터)
--    · 원점 (0, 0, 0)이 경기장 바닥 중앙이라고 가정합니다.
--    · 실제 3D 파트 생성은 2단계(MapService.buildGridMap)에서 이 값을 읽어 만듭니다.
--    · 1단계에서는 크기·스폰 수·충전 구역·경계 계산에만 씁니다.
-- ────────────────────────────────────────────────────────────────

type Vec3 = { X: number, Y: number, Z: number }

type EnergyZoneSpec = {
	Id: string,
	DisplayName: string,
	Position: Vec3,
	Radius: number,
	Height: number,
	RegenPerSecond: number,
}

type SpawnPointSpec = {
	Id: number,
	Position: Vec3,
}

type MapSpec = {
	Id: string,
	DisplayName: string,
	Description: string,
	RecommendedPlayers: { number },
	Size: Vec3,
	FloorY: number,
	SecondFloorHeight: number,
	Features: { string },
	EnergyZones: { EnergyZoneSpec },
	SpawnPoints: { SpawnPointSpec },
}

local GRID: MapSpec = {
	Id = "GRID",
	DisplayName = "GRID",
	Description = "중앙 광장과 좌우 통로, 2층 구조와 엄폐물, 펄스 에너지 충전 구역이 있는 소형 경기장",
	RecommendedPlayers = { 2, 8 },

	-- 경기장 범위: 가로(X) 160 × 높이(Y) 32 × 세로(Z) 112 studs
	Size = { X = 160, Y = 32, Z = 112 },
	FloorY = 0,
	SecondFloorHeight = 14, -- 2층 바닥 높이

	Features = { "CenterPlaza", "LeftLane", "RightLane", "SecondFloor", "Cover", "EnergyZones" },

	EnergyZones = {
		{
			Id = "CenterPlaza",
			DisplayName = "중앙 광장",
			Position = { X = 0, Y = 0, Z = 0 },
			Radius = 14,
			Height = 6,
			RegenPerSecond = 30,
		},
		{
			Id = "LeftLane",
			DisplayName = "좌측 통로",
			Position = { X = -56, Y = 0, Z = 0 },
			Radius = 8,
			Height = 6,
			RegenPerSecond = 20,
		},
		{
			Id = "RightLane",
			DisplayName = "우측 통로",
			Position = { X = 56, Y = 0, Z = 0 },
			Radius = 8,
			Height = 6,
			RegenPerSecond = 20,
		},
	},

	-- 스폰 지점 8곳: 최대 인원(개인전 8명)을 수용합니다.
	SpawnPoints = {
		{ Id = 1, Position = { X = -64, Y = 4, Z = -40 } },
		{ Id = 2, Position = { X = 64, Y = 4, Z = -40 } },
		{ Id = 3, Position = { X = -64, Y = 4, Z = 40 } },
		{ Id = 4, Position = { X = 64, Y = 4, Z = 40 } },
		{ Id = 5, Position = { X = -64, Y = 4, Z = 0 } },
		{ Id = 6, Position = { X = 64, Y = 4, Z = 0 } },
		{ Id = 7, Position = { X = 0, Y = 4, Z = -46 } },
		{ Id = 8, Position = { X = 0, Y = 4, Z = 46 } },
	},
}

local Maps: { [string]: MapSpec } = {
	GRID = GRID,
}

Config.Maps = Maps
Config.MapOrder = { "GRID" }
Config.DefaultMap = "GRID"

-- ────────────────────────────────────────────────────────────────
-- 6. UI · 입력 기본 설정 (모바일 우선)
--    · 색상은 "#RRGGBB" 문자열, 실제 Color3 변환은 클라이언트에서 합니다.
-- ────────────────────────────────────────────────────────────────

type UIConfig = {
	MobileScale: number,
	DesktopScale: number,
	EnergyBarWidth: number,
	EnergyBarHeight: number,
	EnergyColor: string,
	EnergyLowColor: string,
	EnergyLowThreshold: number,
	ShieldColor: string,
	PanelColor: string,
	TextColor: string,
	Font: string,
	SafeAreaPadding: number,
	TouchButtonSize: number,
	TouchButtonGap: number,
	JoystickRadius: number,
}

local UI: UIConfig = {
	MobileScale = 1.0,
	DesktopScale = 0.9,

	EnergyBarWidth = 300,
	EnergyBarHeight = 20,
	EnergyColor = "#22D3EE",
	EnergyLowColor = "#F43F5E",
	EnergyLowThreshold = 0.25, -- 남은 에너지가 최대치의 25% 아래면 경고색
	ShieldColor = "#A78BFA",
	PanelColor = "#0F172A",
	TextColor = "#F8FAFC",
	Font = "GothamBold",

	SafeAreaPadding = 16, -- 노치·화면 가장자리 여백
	TouchButtonSize = 72, -- 모바일 터치 버튼 한 변(px)
	TouchButtonGap = 12,
	JoystickRadius = 56,
}

Config.UI = UI

type DesktopInput = {
	MoveForward: { string },
	MoveBackward: { string },
	MoveLeft: { string },
	MoveRight: { string },
	Jump: { string },
	Dash: { string },
	Shield: { string },
	Fire: { string },
	SwitchWeapon: { string },
}

type MobileInput = {
	UseVirtualJoystick: boolean,
	UseTouchButtons: boolean,
	FireButton: boolean,
	DashButton: boolean,
	ShieldButton: boolean,
	SwitchWeaponButton: boolean,
	TouchButtonSize: number,
	JoystickRadius: number,
}

type InputConfig = {
	Desktop: DesktopInput,
	Mobile: MobileInput,
	-- 서버가 받아들이는 1인당 초당 요청 상한(스팸·악용 방지, 2단계에서 적용)
	MaxActionsPerSecond: number,
}

local Input: InputConfig = {
	Desktop = {
		MoveForward = { "W", "Up" },
		MoveBackward = { "S", "Down" },
		MoveLeft = { "A", "Left" },
		MoveRight = { "D", "Right" },
		Jump = { "Space" },
		Dash = { "LeftShift", "Q" },
		Shield = { "E" },
		Fire = { "MouseButton1" },
		SwitchWeapon = { "1", "2", "3" },
	},
	Mobile = {
		UseVirtualJoystick = true,
		UseTouchButtons = true,
		FireButton = true,
		DashButton = true,
		ShieldButton = true,
		SwitchWeaponButton = true,
		TouchButtonSize = UI.TouchButtonSize,
		JoystickRadius = UI.JoystickRadius,
	},
	MaxActionsPerSecond = 20,
}

Config.Input = Input

-- ────────────────────────────────────────────────────────────────
-- 7. 저장 데이터 기본값 (DataStore · SchemaVersion 1)
--    · DataStore 실제 연결은 2단계 이후이며, 이 기본형은 1단계부터 고정합니다.
--    · 새 필드를 추가할 때는 DefaultProfile · DataService.sanitize · SchemaVersion을 함께 고칩니다.
-- ────────────────────────────────────────────────────────────────

type ProfileStats = {
	MatchesPlayed: number,
	Wins: number,
	Kills: number,
	Deaths: number,
}

type ProfileSettings = {
	SfxEnabled: boolean,
	MusicEnabled: boolean,
}

type ProfileData = {
	SchemaVersion: number,
	PulseColor: string,
	Stats: ProfileStats,
	Settings: ProfileSettings,
}

type DataConfig = {
	SchemaVersion: number,
	DefaultProfile: ProfileData,
}

local Data: DataConfig = {
	SchemaVersion = 1,
	DefaultProfile = {
		SchemaVersion = 1,
		PulseColor = "#22D3EE",
		Stats = {
			MatchesPlayed = 0,
			Wins = 0,
			Kills = 0,
			Deaths = 0,
		},
		Settings = {
			SfxEnabled = true,
			MusicEnabled = true,
		},
	},
}

Config.Data = Data

-- ────────────────────────────────────────────────────────────────
-- 8. 조회 도우미 (id → 설정표)
-- ────────────────────────────────────────────────────────────────

function Config.getWeapon(weaponId: string): WeaponSpec?
	return Config.Weapons[weaponId]
end

function Config.getMode(modeId: string): ModeSpec?
	return Config.Modes[modeId]
end

function Config.getMap(mapId: string): MapSpec?
	return Config.Maps[mapId]
end

-- ────────────────────────────────────────────────────────────────
-- 9. 수치 정합성 검증
--    반환: (정상 여부, 문제 목록). 서버 부팅 시 1회, 테스트에서도 같은 함수를 씁니다.
-- ────────────────────────────────────────────────────────────────

local function isPositive(value: number): boolean
	return value > 0 and value == value and value ~= math.huge
end

local function checkHexColor(issues: { string }, label: string, value: string): ()
	if string.match(value, "^#%x%x%x%x%x%x$") == nil then
		table.insert(issues, label .. " 색상이 #RRGGBB 형식이 아닙니다: " .. tostring(value))
	end
end

function Config.validate(): (boolean, { string })
	local issues: { string } = {}

	local function check(condition: boolean, message: string): ()
		if not condition then
			table.insert(issues, message)
		end
	end

	-- 에너지
	check(isPositive(Energy.Max), "Energy.Max는 양수여야 합니다.")
	check(Energy.Min == 0, "Energy.Min은 0이어야 합니다.")
	check(isPositive(Energy.DashCost), "Energy.DashCost는 양수여야 합니다.")
	check(isPositive(Energy.ShieldCost), "Energy.ShieldCost는 양수여야 합니다.")
	check(Energy.DashCost <= Energy.Max, "대시 소모(Energy.DashCost)가 최대 에너지보다 큽니다.")
	check(Energy.ShieldCost <= Energy.Max, "실드 소모(Energy.ShieldCost)가 최대 에너지보다 큽니다.")
	check(isPositive(Energy.AutoRegenPerSecond), "Energy.AutoRegenPerSecond는 양수여야 합니다.")
	check(Energy.AutoRegenDelaySeconds >= 0, "Energy.AutoRegenDelaySeconds는 0 이상이어야 합니다.")
	check(Energy.ZoneRegenPerSecond >= 0, "Energy.ZoneRegenPerSecond는 0 이상이어야 합니다.")
	check(isPositive(Energy.ZoneTickSeconds), "Energy.ZoneTickSeconds는 양수여야 합니다.")
	check(Energy.DeathResetTo >= Energy.Min and Energy.DeathResetTo <= Energy.Max, "Energy.DeathResetTo는 Min~Max 범위여야 합니다.")
	check(isPositive(Energy.ShieldDurationSeconds), "Energy.ShieldDurationSeconds는 양수여야 합니다.")
	check(Energy.ShieldCooldownSeconds >= 0, "Energy.ShieldCooldownSeconds는 0 이상이어야 합니다.")

	-- 캐릭터
	check(isPositive(Character.BaseHealth), "Character.BaseHealth는 양수여야 합니다.")
	check(isPositive(Character.WalkSpeed), "Character.WalkSpeed는 양수여야 합니다.")
	check(isPositive(Character.JumpPower), "Character.JumpPower는 양수여야 합니다.")
	check(isPositive(Character.DashDistanceStuds), "Character.DashDistanceStuds는 양수여야 합니다.")
	check(isPositive(Character.DashDurationSeconds), "Character.DashDurationSeconds는 양수여야 합니다.")
	check(isPositive(Character.DashCooldownSeconds), "Character.DashCooldownSeconds는 양수여야 합니다.")
	check(isPositive(Character.SpawnRespawnSeconds), "Character.SpawnRespawnSeconds는 양수여야 합니다.")

	-- 외형
	checkHexColor(issues, "Appearance.DefaultPulseColor", Appearance.DefaultPulseColor)

	-- 무기
	check(#Config.WeaponOrder == 3, "무기는 정확히 3종이어야 합니다.")
	local weaponCount = 0
	for id in Weapons do
		weaponCount += 1
		check(Weapons[id].Id == id, "Weapons[" .. id .. "].Id가 키와 다릅니다.")
	end
	check(weaponCount == #Config.WeaponOrder, "Weapons 표와 WeaponOrder 개수가 다릅니다.")
	for _, weaponId in Config.WeaponOrder do
		local spec: WeaponSpec? = Weapons[weaponId]
		if spec == nil then
			table.insert(issues, "WeaponOrder에 있지만 Weapons에 없는 무기: " .. weaponId)
			continue
		end
		check(isPositive(spec.Damage), "무기 " .. weaponId .. ": Damage는 양수여야 합니다.")
		check(isPositive(spec.FireRate), "무기 " .. weaponId .. ": FireRate는 양수여야 합니다.")
		check(isPositive(spec.ProjectileSpeed), "무기 " .. weaponId .. ": ProjectileSpeed는 양수여야 합니다.")
		check(isPositive(spec.Range), "무기 " .. weaponId .. ": Range는 양수여야 합니다.")
		check(isPositive(spec.EnergyCost), "무기 " .. weaponId .. ": EnergyCost는 양수여야 합니다.")
		check(spec.EnergyCost <= Energy.Max, "무기 " .. weaponId .. ": EnergyCost가 최대 에너지보다 큽니다.")
		check(spec.SpreadDegrees >= 0, "무기 " .. weaponId .. ": SpreadDegrees는 0 이상이어야 합니다.")
		check(isPositive(spec.ProjectileRadius), "무기 " .. weaponId .. ": ProjectileRadius는 양수여야 합니다.")
		check(spec.ChargeTimeSeconds >= 0, "무기 " .. weaponId .. ": ChargeTimeSeconds는 0 이상이어야 합니다.")
	end
	check(Weapons[Config.DefaultWeapon] ~= nil, "DefaultWeapon이 Weapons에 없습니다: " .. tostring(Config.DefaultWeapon))

	-- 모드
	check(#Config.ModeOrder == 4, "게임 모드는 정확히 4종이어야 합니다.")
	local modeCount = 0
	for id in Modes do
		modeCount += 1
		check(Modes[id].Id == id, "Modes[" .. id .. "].Id가 키와 다릅니다.")
	end
	check(modeCount == #Config.ModeOrder, "Modes 표와 ModeOrder 개수가 다릅니다.")
	for _, modeId in Config.ModeOrder do
		local spec: ModeSpec? = Modes[modeId]
		if spec == nil then
			table.insert(issues, "ModeOrder에 있지만 Modes에 없는 모드: " .. modeId)
			continue
		end
		check(spec.MinPlayers >= 1, "모드 " .. modeId .. ": MinPlayers는 1 이상이어야 합니다.")
		check(spec.MaxPlayers >= spec.MinPlayers, "모드 " .. modeId .. ": MaxPlayers가 MinPlayers보다 작습니다.")
		check(spec.TeamSize >= 1, "모드 " .. modeId .. ": TeamSize는 1 이상이어야 합니다.")
		if spec.TeamCount > 0 then
			check(spec.MaxPlayers == spec.TeamCount * spec.TeamSize, "모드 " .. modeId .. ": MaxPlayers는 TeamCount × TeamSize여야 합니다.")
		end
		check(isPositive(spec.RespawnSeconds), "모드 " .. modeId .. ": RespawnSeconds는 양수여야 합니다.")
		if spec.IsPractice then
			check(spec.ScoreLimit == 0 and spec.TimeLimitSeconds == 0, "모드 " .. modeId .. ": 연습장은 점수·시간 제한이 0이어야 합니다.")
		else
			check(isPositive(spec.ScoreLimit), "모드 " .. modeId .. ": ScoreLimit는 양수여야 합니다.")
			check(isPositive(spec.TimeLimitSeconds), "모드 " .. modeId .. ": TimeLimitSeconds는 양수여야 합니다.")
		end
	end
	check(Modes[Config.DefaultMode] ~= nil, "DefaultMode가 Modes에 없습니다: " .. tostring(Config.DefaultMode))

	-- 맵
	check(#Config.MapOrder >= 1, "맵이 최소 1개 필요합니다.")
	for mapId, spec in Maps do
		check(spec.Id == mapId, "Maps[" .. mapId .. "].Id가 키와 다릅니다.")
		check(isPositive(spec.Size.X) and isPositive(spec.Size.Y) and isPositive(spec.Size.Z), "맵 " .. mapId .. ": Size는 양수여야 합니다.")
		check(spec.SecondFloorHeight > 0 and spec.SecondFloorHeight < spec.Size.Y, "맵 " .. mapId .. ": SecondFloorHeight가 경기장 높이 안에 있어야 합니다.")
		check(#spec.EnergyZones >= 1, "맵 " .. mapId .. ": 충전 구역이 최소 1개 필요합니다.")
		local zoneIds: { [string]: boolean } = {}
		for _, zone in spec.EnergyZones do
			check(not zoneIds[zone.Id], "맵 " .. mapId .. ": 충전 구역 Id가 중복됩니다: " .. zone.Id)
			zoneIds[zone.Id] = true
			check(isPositive(zone.Radius), "맵 " .. mapId .. " 구역 " .. zone.Id .. ": Radius는 양수여야 합니다.")
			check(isPositive(zone.Height), "맵 " .. mapId .. " 구역 " .. zone.Id .. ": Height는 양수여야 합니다.")
			check(isPositive(zone.RegenPerSecond), "맵 " .. mapId .. " 구역 " .. zone.Id .. ": RegenPerSecond는 양수여야 합니다.")
			check(math.abs(zone.Position.X) <= spec.Size.X / 2 and math.abs(zone.Position.Z) <= spec.Size.Z / 2, "맵 " .. mapId .. " 구역 " .. zone.Id .. ": 충전 구역이 경기장 밖에 있습니다.")
		end
		check(#spec.SpawnPoints >= 8, "맵 " .. mapId .. ": 스폰 지점이 최소 8곳 필요합니다(개인전 8명).")
		local spawnIds: { [number]: boolean } = {}
		for _, spawn in spec.SpawnPoints do
			check(not spawnIds[spawn.Id], "맵 " .. mapId .. ": 스폰 Id가 중복됩니다: " .. tostring(spawn.Id))
			spawnIds[spawn.Id] = true
			check(math.abs(spawn.Position.X) <= spec.Size.X / 2 and math.abs(spawn.Position.Z) <= spec.Size.Z / 2, "맵 " .. mapId .. " 스폰 " .. tostring(spawn.Id) .. ": 경기장 밖에 있습니다.")
			check(spawn.Position.Y >= spec.FloorY and spawn.Position.Y <= spec.Size.Y, "맵 " .. mapId .. " 스폰 " .. tostring(spawn.Id) .. ": 높이가 경기장 범위를 벗어났습니다.")
			check(spawn.Position.Y >= 0, "맵 " .. mapId .. " 스폰 " .. tostring(spawn.Id) .. ": 바닥보다 위에 있어야 합니다.")
		end
	end
	check(Maps[Config.DefaultMap] ~= nil, "DefaultMap이 Maps에 없습니다: " .. tostring(Config.DefaultMap))

	-- UI · 입력
	check(isPositive(UI.MobileScale), "UI.MobileScale은 양수여야 합니다.")
	check(isPositive(UI.DesktopScale), "UI.DesktopScale은 양수여야 합니다.")
	check(isPositive(UI.EnergyBarWidth) and isPositive(UI.EnergyBarHeight), "UI 에너지 바 크기는 양수여야 합니다.")
	check(UI.EnergyLowThreshold >= 0 and UI.EnergyLowThreshold <= 1, "UI.EnergyLowThreshold는 0~1 사이여야 합니다.")
	checkHexColor(issues, "UI.EnergyColor", UI.EnergyColor)
	checkHexColor(issues, "UI.EnergyLowColor", UI.EnergyLowColor)
	checkHexColor(issues, "UI.ShieldColor", UI.ShieldColor)
	checkHexColor(issues, "UI.PanelColor", UI.PanelColor)
	checkHexColor(issues, "UI.TextColor", UI.TextColor)
	check(UI.TouchButtonSize >= 48, "UI.TouchButtonSize는 모바일에서 누르기 쉽게 48 이상이어야 합니다.")
	check(UI.TouchButtonGap >= 0 and UI.JoystickRadius > 0, "UI 터치 간격·조이스틱 반지름이 올바르지 않습니다.")
	check(isPositive(Config.Input.MaxActionsPerSecond), "Input.MaxActionsPerSecond는 양수여야 합니다.")
	for _, key in Config.Input.Desktop.Fire do
		check(#key > 0, "Input.Desktop.Fire에 빈 키 이름이 있습니다.")
	end

	-- 저장 데이터 기본값
	check(Data.SchemaVersion >= 1, "Data.SchemaVersion은 1 이상이어야 합니다.")
	check(Data.DefaultProfile.SchemaVersion == Data.SchemaVersion, "DefaultProfile.SchemaVersion이 Data.SchemaVersion과 다릅니다.")
	checkHexColor(issues, "Data.DefaultProfile.PulseColor", Data.DefaultProfile.PulseColor)
	check(Data.DefaultProfile.Stats.MatchesPlayed == 0 and Data.DefaultProfile.Stats.Wins == 0, "DefaultProfile.Stats 기본값은 0이어야 합니다.")

	return #issues == 0, issues
end

return Config
