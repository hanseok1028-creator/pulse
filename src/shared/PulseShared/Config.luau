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

	3단계(v0.3.0-phase3): 펄스 에너지·실드(지속시간/재사용 대기/3D 구체 크기)·
	충전 구역 A/B/C(라벨·위치·회전 속도·색상)와 실드 버튼/충전 표시용 UI 색·크기를 정비했습니다.

	5단계(v0.5.0-phase5): GRID 3D 경기장 구성 파트(벽·엄폐물·2층·램프·난간·장식), 스폰 8곳 재배치,
	게임 모드별 처치 점수(KillPoints)·목표 점수 15·경기 시간 3분(180초)·리스폰 시간,
	매치 카운트다운(3초)·결과 표시 시간·리스폰 최소 적 거리, 로비/결과 UI 색·크기를 추가했습니다.

	4단계(v0.4.0-phase4): 무기 3종(BLASTER · RAPID · CHARGER)의 발사 쿨다운·최소/최대 피해·
	충전(시간·곡선·이동 배율)·발사 빔 색/굵기, 전투 공통 규칙(확산·명중 반경·충전 단계),
	점수(처치 점수), 공격 버튼·충전 게이지·처치/방어 알림 색을 추가했습니다.

	6단계(v0.6.0-phase6): 사운드(Config.Sounds — 기본 빈 SoundId, 넣으면 바로 재생),
	애니메이션(Config.Animations — 기본 빈 애니메이션 ID, 절차적 모션만 동작),
	연출 설정(Config.Effects — 이펙트 풀·컷오프 거리·대시 잔상·실드 링·피격 플래시),
	로비 3D 전시 무대(Config.Lobby — 무대 파트·스폰 자리·카메라), GRID 시각 장식과
	전체 파트 예산(Match.MaxGridTotalParts = 70), 로비/결과/HUD UI 크기·색을 정비했습니다.

	6단계 수정(v0.6.1-phase6): 로비 자유 이동용 바닥(데크)·경계 가드 추가, 화면 단계별 UI/입력 정책
	(Config.getPhaseUiPolicy)과 하단 중앙 에너지 HUD 배치 계산(Config.computeEnergyHudLayout) 추가.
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

Config.Version = "0.6.1-phase6"
Config.Phase = 6
Config.Game = Game

-- 모든 "행동 요청"(대시·달리기 등)의 1인당 초당 요청 상한.
-- Config.Input.MaxActionsPerSecond · Config.Dash.RequestRateLimit · Constants.Limits.ActionRefillPerSecond가 모두 이 값을 씁니다.
local MaxActionsPerSecond = 20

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
	ShieldVisualDiameter: number,
	ShieldVisualTransparency: number,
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

	-- 3단계 실드 균형 — 지속 3.5초 + 종료 후 재사용 대기 2.5초 = 최대 6초에 1회.
	-- 무적이 길면 전투가 무의미해지고(과다 방지), 짧으면 쓸 이유가 없어 3~4초 범위로 잡습니다.
	-- 실드 1회 40 소모 → 에너지 100으로 연속 2회(80)까지, 3회째는 에너지가 모자랍니다.
	ShieldDurationSeconds = 3.5, -- 실드 유지 시간(초) — 시작 시점 기준
	ShieldCooldownSeconds = 2.5, -- 실드가 끝난 뒤 다시 쓸 수 있을 때까지의 재사용 대기(초)

	-- 3단계: 서버가 캐릭터(HumanoidRootPart)에 붙이는 반투명 실드 구체(모든 클라이언트에 복제)
	ShieldVisualDiameter = 7, -- 구체 지름(studs) — 캐릭터를 감싸는 크기
	ShieldVisualTransparency = 0.55, -- 0 = 불투명, 1 = 투명

	AutoRegenPerSecond = 10, -- 마지막 사용 후 지연이 끝나면 1초에 10 회복
	AutoRegenDelaySeconds = 2.5, -- 마지막 소모 후 자동 충전 시작까지 대기(대시·실드 소모 모두 포함)

	-- 충전 구역(GRID의 EnergyZones) 안에 있을 때의 추가 회복량 기본값 (구역별 RegenPerSecond가 우선)
	ZoneRegenPerSecond = 30,
	-- 충전 구역 점유 표시(파트 밝기·라벨) 갱신 주기(초). 회복 판정 자체는 Heartbeat 매 프레임 즉시 합니다.
	ZoneTickSeconds = 0.25,

	DeathResetTo = 100, -- 부활 시 에너지
}

Config.Energy = Energy

-- ────────────────────────────────────────────────────────────────
-- 2. 캐릭터 · 이동 (모든 캐릭터의 기본 능력치는 동일)
--    2단계: Movement(걷기·달리기·점프)와 Dash(펄스 대시)를 분리합니다.
--    · 대시 에너지 소모는 Config.Energy.DashCost(25)를 그대로 참조하며 여기에 중복 정의하지 않습니다.
--    · Config.Character의 이동·대시 수치는 아래 값들을 그대로 가리키는 별칭입니다(중복 정의 방지).
-- ────────────────────────────────────────────────────────────────

type MovementConfig = {
	WalkSpeed: number,
	SprintSpeed: number,
	JumpPower: number,
	UseJumpPower: boolean,
	AirControl: number,
}

local Movement: MovementConfig = {
	WalkSpeed = 16, -- 기본 걷기 속도
	SprintSpeed = 22, -- 달리기(PC Shift 누르는 동안)
	JumpPower = 50,
	UseJumpPower = true, -- JumpHeight 대신 JumpPower 사용 (기본 캐릭터에 적합)
	AirControl = 1.0, -- 공중 방향 전환 감각의 참고값(0~1). Roblox 기본 캐릭터에는 대응 속성이 없어 참고용으로만 둡니다.
}

Config.Movement = Movement

type DashConfig = {
	Speed: number,
	Duration: number,
	Cooldown: number,
	WallRayPadding: number,
	AllowAirDash: boolean,
	RequestRateLimit: number,
	MaxDirectionMagnitude: number,
}

local Dash: DashConfig = {
	Speed = 70, -- studs/s — 짧은 순간 빠르게 이동하는 느낌
	Duration = 0.2, -- 초 — 대시 지속 시간 (Speed × Duration = 14 studs)
	Cooldown = 1.1, -- 초 — 대시 시작 후 다음 대시까지 재사용 대기
	WallRayPadding = 2.5, -- studs — 벽/장애물 앞에 남기는 안전 거리
	AllowAirDash = true, -- 공중 대시 허용
	RequestRateLimit = MaxActionsPerSecond, -- 초당 대시 요청 상한(전체 요청 상한과 동일)
	MaxDirectionMagnitude = 2, -- 방향 벡터 길이 상한(단위 벡터 1 + 여유). 이보다 길면 잘못된 요청으로 거부
}

Config.Dash = Dash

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
	WalkSpeed = Movement.WalkSpeed,
	JumpPower = Movement.JumpPower,
	JumpHeight = 7.2,

	DashDistanceStuds = Dash.Speed * Dash.Duration, -- 대시 1회 최대 이동 거리 (14 studs, 벽 앞에서는 클램프됨)
	DashDurationSeconds = Dash.Duration,
	DashCooldownSeconds = Dash.Cooldown,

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
--    · FireRate / CooldownSeconds : 초당 발사 수 · 발사 간 최소 간격(서버가 강제)
--    · ProjectileSpeed / Range    : studs/s, studs (참고·연출·사거리)
--    · EnergyCost                 : 발사 1회 소모 에너지
--    · ChargeTimeSeconds          : 0이면 즉시 발사, > 0이면 누른 뒤 이 시간만큼 충전해야 최대 피해
--    · MinDamage → Damage         : 충전 비율(0~1)에 따라 ChargeCurveExponent 곡선으로 스케일
--    · ChargeMoveMultiplier       : 충전 중 이동 속도 배율(1 = 변화 없음)
--    · 전원 동일 성능 (현금·코인 강화 필드 없음)
-- ────────────────────────────────────────────────────────────────

type WeaponSpec = {
	Id: string,
	DisplayName: string,
	Role: string,
	Description: string,
	Damage: number,
	MinDamage: number,
	FireRate: number,
	CooldownSeconds: number,
	ProjectileSpeed: number,
	Range: number,
	EnergyCost: number,
	SpreadDegrees: number,
	ProjectileRadius: number,
	ChargeTimeSeconds: number,
	ChargeCurveExponent: number,
	ChargeMoveMultiplier: number,
	TracerColor: string,
	TracerWidth: number,
	TracerLifetime: number,
}

local Weapons: { [string]: WeaponSpec } = {
	BLASTER = {
		Id = "BLASTER",
		DisplayName = "블래스터",
		Role = "균형형",
		Description = "중거리에서 안정적으로 연사하는 기본 무기. 어떤 상황에서도 무난합니다.",
		Damage = 25,
		MinDamage = 25,
		FireRate = 2.5,
		CooldownSeconds = 0.4,
		ProjectileSpeed = 120,
		Range = 120,
		EnergyCost = 5,
		SpreadDegrees = 0.8,
		ProjectileRadius = 0.6,
		ChargeTimeSeconds = 0,
		ChargeCurveExponent = 1,
		ChargeMoveMultiplier = 1,
		TracerColor = "#22D3EE",
		TracerWidth = 0.35,
		TracerLifetime = 0.12,
	},
	RAPID = {
		Id = "RAPID",
		DisplayName = "래피드",
		Role = "근접 연사형",
		Description = "짧은 사거리에서 빠르게 쏟아붓습니다. 대신 에너지 소모가 큽니다.",
		Damage = 8,
		MinDamage = 8,
		FireRate = 10,
		CooldownSeconds = 0.1,
		ProjectileSpeed = 140,
		Range = 55,
		EnergyCost = 3,
		SpreadDegrees = 3.5,
		ProjectileRadius = 0.4,
		ChargeTimeSeconds = 0,
		ChargeCurveExponent = 1,
		ChargeMoveMultiplier = 1,
		TracerColor = "#F59E0B",
		TracerWidth = 0.2,
		TracerLifetime = 0.07,
	},
	CHARGER = {
		Id = "CHARGER",
		DisplayName = "차저",
		Role = "고위력 저격형",
		Description = "잠시 충전한 뒤 강한 한 발을 쏩니다. 맞히면 큰 피해를 줍니다.",
		Damage = 60,
		MinDamage = 20,
		FireRate = 0.8,
		CooldownSeconds = 1.25,
		ProjectileSpeed = 220,
		Range = 200,
		EnergyCost = 15,
		SpreadDegrees = 0.2,
		ProjectileRadius = 0.5,
		ChargeTimeSeconds = 1.2,
		ChargeCurveExponent = 2,
		ChargeMoveMultiplier = 0.8,
		TracerColor = "#A78BFA",
		TracerWidth = 0.6,
		TracerLifetime = 0.2,
	},
}

Config.Weapons = Weapons
Config.WeaponOrder = { "BLASTER", "RAPID", "CHARGER" }
Config.DefaultWeapon = "BLASTER"

-- ────────────────────────────────────────────────────────────────
-- 3-1. 전투 공통 규칙 · 점수 (4단계 — 서버 권위 판정)
--    · MaxAimMagnitude   : 클라이언트가 보낸 조준 방향 벡터 길이 상한(단위 벡터 1 + 여유)
--    · TargetHitRadius   : 조준선(레이)에서 캐릭터 중심까지 이 거리 안이면 명중(studs)
--    · ChargeStage1/2/FullRatio : CHARGER 충전 단계 경계(충전 비율 0~1)
--    · SwitchCooldownSeconds    : 무기 교체 후 다시 교체할 때까지의 최소 간격(초)
--    · SpreadEnabled     : 서버가 결정적 확산(SpreadDegrees)을 적용할지 여부
-- ────────────────────────────────────────────────────────────────

type CombatConfig = {
	MaxAimMagnitude: number,
	TargetHitRadius: number,
	ChargeStage1Ratio: number,
	ChargeStage2Ratio: number,
	FullChargeRatio: number,
	SwitchCooldownSeconds: number,
	SpreadEnabled: boolean,
}

local Combat: CombatConfig = {
	MaxAimMagnitude = 2,
	TargetHitRadius = 2.4,
	ChargeStage1Ratio = 0.25,
	ChargeStage2Ratio = 0.5,
	FullChargeRatio = 1.0,
	SwitchCooldownSeconds = 0.2,
	SpreadEnabled = true,
}

Config.Combat = Combat

type ScoringConfig = {
	KillScore: number,
}

local Scoring: ScoringConfig = {
	KillScore = 100, -- 처치 1회 점수 (자해·자살에는 지급하지 않음)
}

Config.Scoring = Scoring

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
	KillPoints: number, -- 5단계: 처치 1회당 매치 점수 (점수 목표 ScoreLimit까지)
}

-- 5단계: 4개 모드 공통 승리 조건 — 경기 시간 3분(180초) · 목표 점수 15점 · 처치 1회 = 1점.
--   · 목표 점수에 먼저 도달하면 즉시 승리, 시간 종료 시 점수가 높은 쪽 승리, 동점이면 무승부.
--   · 연습장은 시간·점수 제한 없음(ScoreLimit 0 · TimeLimitSeconds 0 · KillPoints 0), 리스폰 1초.
local Modes: { [string]: ModeSpec } = {
	FFA = {
		Id = "FFA",
		DisplayName = "개인전",
		Description = "모두가 적입니다. 2~8명이 점수를 겨룹니다.",
		MinPlayers = 2,
		MaxPlayers = 8,
		TeamCount = 0,
		TeamSize = 1,
		ScoreLimit = 15,
		TimeLimitSeconds = 180,
		RespawnSeconds = 3,
		FriendlyFire = false,
		IsPractice = false,
		KillPoints = 1,
	},
	Duel = {
		Id = "Duel",
		DisplayName = "1대1",
		Description = "둘만의 정면 승부. 먼저 15점을 가져가거나 시간 종료 시 앞서면 이깁니다.",
		MinPlayers = 2,
		MaxPlayers = 2,
		TeamCount = 2,
		TeamSize = 1,
		ScoreLimit = 15,
		TimeLimitSeconds = 180,
		RespawnSeconds = 3,
		FriendlyFire = false,
		IsPractice = false,
		KillPoints = 1,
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
		TimeLimitSeconds = 180,
		RespawnSeconds = 3,
		FriendlyFire = false,
		IsPractice = false,
		KillPoints = 1,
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
		KillPoints = 0,
	},
}

Config.Modes = Modes
Config.ModeOrder = { "FFA", "Duel", "Duo", "Practice" }
Config.DefaultMode = "FFA"

-- ────────────────────────────────────────────────────────────────
-- 4-1. 매치 규칙 (5단계 — 서버 MatchService)
--    · CountdownSeconds            : 경기 준비 후 카운트다운 시간(초) — 동안 이동 고정
--    · ResultDisplaySeconds        : 결과 화면 자동 유지 시간(초) — 지나면 로비로 복귀
--    · RespawnMinEnemyDistance     : 리스폰 위치 선택 시 적과의 최소 권장 거리(studs)
--                                      (가장 먼 스폰을 고르고 이 거리 이상을 목표로 합니다)
--    · SpawnMarkerSize/Height      : GRID 스폰 지점 바닥 표시 크기(studs)
--    · MaxMapParts                 : 모바일 최적화 — GRID 맵 구성 파트 상한
-- ────────────────────────────────────────────────────────────────

type MatchConfig = {
	CountdownSeconds: number,
	ResultDisplaySeconds: number,
	RespawnMinEnemyDistance: number,
	SpawnMarkerSize: number,
	SpawnMarkerHeight: number,
	MaxMapParts: number,
	MaxGridTotalParts: number,
	SpawnPadColors: { string },
	SpawnPadLabelHeight: number,
}

local Match: MatchConfig = {
	CountdownSeconds = 3,
	ResultDisplaySeconds = 10,
	RespawnMinEnemyDistance = 24,
	SpawnMarkerSize = 4,
	SpawnMarkerHeight = 0.2,
	MaxMapParts = 160,
	-- 6단계: 모바일 최적화 — GRID에 실제로 생기는 모든 파트(구성 파트 + 바닥 1 + 스폰 표시 8 + 충전 원판 3) 상한.
	MaxGridTotalParts = 70,
	-- 스폰 지점 표시 원판 색(Id 순서대로 순환) — 스폰 지점을 색으로 구분합니다.
	SpawnPadColors = { "#22D3EE", "#A78BFA", "#F59E0B", "#34D399" },
	SpawnPadLabelHeight = 1.6,
}

Config.Match = Match

-- ────────────────────────────────────────────────────────────────
-- 5. 맵 GRID (첫 번째 맵 메타데이터)
--    · 원점 (0, 0, 0)이 경기장 바닥 중앙이라고 가정합니다.
--    · 실제 3D 파트 생성은 2단계(MapService.buildGridMap)에서 이 값을 읽어 만듭니다.
--    · 1단계에서는 크기·스폰 수·충전 구역·경계 계산에만 씁니다.
-- ────────────────────────────────────────────────────────────────

type Vec3 = { X: number, Y: number, Z: number }

type EnergyZoneSpec = {
	Id: string,
	Label: string, -- 3단계: "A" | "B" | "C" — HUD·점유 표시·서버 판정에 쓰는 짧은 이름
	DisplayName: string,
	Position: Vec3,
	Radius: number,
	Height: number,
	RegenPerSecond: number,
	Color: string, -- 3단계: 바닥 원판·라벨·빛 색상 "#RRGGBB"
}

type SpawnPointSpec = {
	Id: number,
	Position: Vec3,
}

type MapPartSpec = {
	Name: string,
	Role: string, -- "Boundary"|"Cover"|"SecondFloor"|"Ramp"|"Railing"|"Pillar"|"Barrier"|"Decor"
	Size: Vec3,
	Position: Vec3,
	Color: string,
	Material: string,
	Rotation: Vec3?, -- 오일러 각(도) — 램프 경사. 없으면 회전 없음
	Solid: boolean?, -- false면 CanCollide=false 장식(네온 스트립 등), 기본 true
	Transparency: number?,
}

type MapSpec = {
	Id: string,
	DisplayName: string,
	Description: string,
	RecommendedPlayers: { number },
	Size: Vec3,
	FloorY: number,
	SecondFloorHeight: number,
	FloorColor: string, -- 5단계: 바닥 색
	FloorThickness: number, -- 5단계: 바닥 두께(studs) — 윗면이 FloorY
	Features: { string },
	EnergyZones: { EnergyZoneSpec },
	SpawnPoints: { SpawnPointSpec },
	Parts: { MapPartSpec }, -- 5단계: GRID 3D 구성 파트 (MapService.buildGridMap이 생성)
}

-- 5단계: GRID 3D 경기장 데이터.
--   · 좌표: 원점 (0,0,0)이 바닥 윗면 중앙, X 좌우(−80~80) · Z 앞뒤(−56~56) · Y 높이(0~32).
--   · 구조: 중앙 광장(충전 A) · 좌우 통로(충전 B·C) · 남북 2층 전망대(윗면 Y=14 · 램프 4개) ·
--     엄폐물(광장 커버 4 · 기둥 6 · 통로 배리어 4 · 측면 크레이트 4) · 외곽 경계벽(높이 26) · 네온 스트립 4.
--   · 모든 파트는 Anchored · CanCollide(장식 제외) — 벽 너머 공격은 기존 RespectCanCollide 레이캐스트가 막습니다.
--   · 모바일 최적화: 구성 파트 38개 + 바닥 1 + 스폰 표시 8 + 충전 구역 원판 3 = 약 50개.
local GRID: MapSpec = {
	Id = "GRID",
	DisplayName = "GRID",
	Description = "중앙 광장과 좌우 통로, 2층 전망대와 램프, 엄폐물, 펄스 에너지 충전 구역이 있는 소형 경기장",
	RecommendedPlayers = { 2, 8 },

	-- 경기장 범위: 가로(X) 160 × 높이(Y) 32 × 세로(Z) 112 studs
	Size = { X = 160, Y = 32, Z = 112 },
	FloorY = 0,
	FloorThickness = 2,
	FloorColor = "#1E293B",
	SecondFloorHeight = 14, -- 2층 바닥 윗면 높이

	Features = { "CenterPlaza", "LeftLane", "RightLane", "SecondFloor", "Cover", "EnergyZones" },

	-- 3단계 충전 구역 3곳 — Label A(중앙) · B(좌) · C(우).
	--   · 회복량은 구역 안에 있을 때 기본 자동 회복(10/s)에 "합산"됩니다 → A 40/s, B·C 30/s.
	--   · 좌표는 3단계 테스트 구역(Workspace.PulseTestZone, 96×96 · X/Z −48~48) 안에 들어오도록
	--     좌우를 ±36으로 두었습니다.
	--   · Height 10: 캐릭터가 구역 안에서 점프해도(최대 약 6.4 studs) 판정이 끊기지 않게.
	EnergyZones = {
		{
			Id = "CenterPlaza",
			Label = "A",
			DisplayName = "중앙 광장",
			Position = { X = 0, Y = 0, Z = 0 },
			Radius = 14,
			Height = 10,
			RegenPerSecond = 30,
			Color = "#22D3EE",
		},
		{
			Id = "LeftLane",
			Label = "B",
			DisplayName = "좌측 통로",
			Position = { X = -36, Y = 0, Z = 0 },
			Radius = 8,
			Height = 10,
			RegenPerSecond = 20,
			Color = "#A78BFA",
		},
		{
			Id = "RightLane",
			Label = "C",
			DisplayName = "우측 통로",
			Position = { X = 36, Y = 0, Z = 0 },
			Radius = 8,
			Height = 10,
			RegenPerSecond = 20,
			Color = "#F59E0B",
		},
	},

	-- 스폰 지점 8곳: 최대 인원(개인전 8명)을 수용합니다.
	--   5단계: 서로 멀리 떨어진 순서로 재배치 — (1,2) 반대편 모서리 · (3,4) 반대편 모서리 ·
	--   (5,6) 남북 중앙 · (7,8) 동서 중앙. 스폰이 적 시야 바로 앞이 아니게 분산되며,
	--   매치 시작 시 참가자 순서대로 1번부터 배정합니다(2명이면 1·2번 = 가장 먼 두 곳).
	SpawnPoints = {
		{ Id = 1, Position = { X = -64, Y = 4, Z = -40 } },
		{ Id = 2, Position = { X = 64, Y = 4, Z = 40 } },
		{ Id = 3, Position = { X = 64, Y = 4, Z = -40 } },
		{ Id = 4, Position = { X = -64, Y = 4, Z = 40 } },
		{ Id = 5, Position = { X = 0, Y = 4, Z = -32 } },
		{ Id = 6, Position = { X = 0, Y = 4, Z = 32 } },
		{ Id = 7, Position = { X = -64, Y = 4, Z = 0 } },
		{ Id = 8, Position = { X = 64, Y = 4, Z = 0 } },
	},

	-- 5단계: GRID 3D 구성 파트 (PULSE 색: 시안 #22D3EE · 보라 #A78BFA · 주황 #F59E0B 계열)
	Parts = {
		-- ── 경계벽 4 (높이 26 — 2층에서도 넘어갈 수 없음 · 맵 밖 이탈 방지) ──
		{ Name = "Boundary_North", Role = "Boundary", Size = { X = 160, Y = 26, Z = 2 }, Position = { X = 0, Y = 13, Z = -55 }, Color = "#0F172A", Material = "Concrete" },
		{ Name = "Boundary_South", Role = "Boundary", Size = { X = 160, Y = 26, Z = 2 }, Position = { X = 0, Y = 13, Z = 55 }, Color = "#0F172A", Material = "Concrete" },
		{ Name = "Boundary_West", Role = "Boundary", Size = { X = 2, Y = 26, Z = 112 }, Position = { X = -79, Y = 13, Z = 0 }, Color = "#0F172A", Material = "Concrete" },
		{ Name = "Boundary_East", Role = "Boundary", Size = { X = 2, Y = 26, Z = 112 }, Position = { X = 79, Y = 13, Z = 0 }, Color = "#0F172A", Material = "Concrete" },

		-- ── 2층 전망대 2 (남북 · 윗면 Y=14 · 폭 16 · 길이 88) ──
		-- 6단계: 2층 바닥 색을 1층(#1E293B)과 뚜렷이 구분되는 청록 남색으로 올리고, 앞쪽 가장자리에 안내 스트립을 둡니다.
		{ Name = "SecondFloor_North", Role = "SecondFloor", Size = { X = 88, Y = 1, Z = 16 }, Position = { X = 0, Y = 13.5, Z = -46 }, Color = "#1D4E73", Material = "SmoothPlastic" },
		{ Name = "SecondFloor_South", Role = "SecondFloor", Size = { X = 88, Y = 1, Z = 16 }, Position = { X = 0, Y = 13.5, Z = 46 }, Color = "#1D4E73", Material = "SmoothPlastic" },

		-- ── 2층 램프 4 (폭 8 · 수평 24 studs로 14 상승 ≈ 30.26°) ──
		{ Name = "Ramp_NorthWest", Role = "Ramp", Size = { X = 8, Y = 1, Z = 27.8 }, Position = { X = -28, Y = 6.6, Z = -26 }, Rotation = { X = 30.26, Y = 0, Z = 0 }, Color = "#3B4A63", Material = "Metal" },
		{ Name = "Ramp_NorthEast", Role = "Ramp", Size = { X = 8, Y = 1, Z = 27.8 }, Position = { X = 28, Y = 6.6, Z = -26 }, Rotation = { X = 30.26, Y = 0, Z = 0 }, Color = "#3B4A63", Material = "Metal" },
		{ Name = "Ramp_SouthWest", Role = "Ramp", Size = { X = 8, Y = 1, Z = 27.8 }, Position = { X = -28, Y = 6.6, Z = 26 }, Rotation = { X = -30.26, Y = 0, Z = 0 }, Color = "#3B4A63", Material = "Metal" },
		{ Name = "Ramp_SouthEast", Role = "Ramp", Size = { X = 8, Y = 1, Z = 27.8 }, Position = { X = 28, Y = 6.6, Z = 26 }, Rotation = { X = -30.26, Y = 0, Z = 0 }, Color = "#3B4A63", Material = "Metal" },

		-- ── 2층 난간 10 (높이 3 · 램프 입구는 비워 둠 · 추락 방지) ──
		{ Name = "Railing_NorthLeft", Role = "Railing", Size = { X = 11, Y = 3, Z = 1 }, Position = { X = -38.5, Y = 15.5, Z = -37.5 }, Color = "#0E7490", Material = "SmoothPlastic" },
		{ Name = "Railing_NorthMid", Role = "Railing", Size = { X = 46, Y = 3, Z = 1 }, Position = { X = 0, Y = 15.5, Z = -37.5 }, Color = "#0E7490", Material = "SmoothPlastic" },
		{ Name = "Railing_NorthRight", Role = "Railing", Size = { X = 11, Y = 3, Z = 1 }, Position = { X = 38.5, Y = 15.5, Z = -37.5 }, Color = "#0E7490", Material = "SmoothPlastic" },
		{ Name = "Railing_NorthWest", Role = "Railing", Size = { X = 1, Y = 3, Z = 16 }, Position = { X = -44, Y = 15.5, Z = -46 }, Color = "#0E7490", Material = "SmoothPlastic" },
		{ Name = "Railing_NorthEast", Role = "Railing", Size = { X = 1, Y = 3, Z = 16 }, Position = { X = 44, Y = 15.5, Z = -46 }, Color = "#0E7490", Material = "SmoothPlastic" },
		{ Name = "Railing_SouthLeft", Role = "Railing", Size = { X = 11, Y = 3, Z = 1 }, Position = { X = -38.5, Y = 15.5, Z = 37.5 }, Color = "#0E7490", Material = "SmoothPlastic" },
		{ Name = "Railing_SouthMid", Role = "Railing", Size = { X = 46, Y = 3, Z = 1 }, Position = { X = 0, Y = 15.5, Z = 37.5 }, Color = "#0E7490", Material = "SmoothPlastic" },
		{ Name = "Railing_SouthRight", Role = "Railing", Size = { X = 11, Y = 3, Z = 1 }, Position = { X = 38.5, Y = 15.5, Z = 37.5 }, Color = "#0E7490", Material = "SmoothPlastic" },
		{ Name = "Railing_SouthWest", Role = "Railing", Size = { X = 1, Y = 3, Z = 16 }, Position = { X = -44, Y = 15.5, Z = 46 }, Color = "#0E7490", Material = "SmoothPlastic" },
		{ Name = "Railing_SouthEast", Role = "Railing", Size = { X = 1, Y = 3, Z = 16 }, Position = { X = 44, Y = 15.5, Z = 46 }, Color = "#0E7490", Material = "SmoothPlastic" },

		-- ── 중앙 광장 엄폐물 4 (낮은 커버 · 점프로 넘을 수 있음 · 충전 구역 A 바깥) ──
		{ Name = "Cover_PlazaNW", Role = "Cover", Size = { X = 5, Y = 3, Z = 5 }, Position = { X = -19, Y = 1.5, Z = -19 }, Color = "#0E7490", Material = "SmoothPlastic" },
		{ Name = "Cover_PlazaNE", Role = "Cover", Size = { X = 5, Y = 3, Z = 5 }, Position = { X = 19, Y = 1.5, Z = -19 }, Color = "#0E7490", Material = "SmoothPlastic" },
		{ Name = "Cover_PlazaSW", Role = "Cover", Size = { X = 5, Y = 3, Z = 5 }, Position = { X = -19, Y = 1.5, Z = 19 }, Color = "#0E7490", Material = "SmoothPlastic" },
		{ Name = "Cover_PlazaSE", Role = "Cover", Size = { X = 5, Y = 3, Z = 5 }, Position = { X = 19, Y = 1.5, Z = 19 }, Color = "#0E7490", Material = "SmoothPlastic" },

		-- ── 좌우 통로 배리어 4 (좌 = 보라 · 우 = 주황 · 충전 구역 B/C 바깥) ──
		{ Name = "Barrier_LeftNorth", Role = "Barrier", Size = { X = 6, Y = 3, Z = 2 }, Position = { X = -36, Y = 1.5, Z = -24 }, Color = "#A78BFA", Material = "SmoothPlastic" },
		{ Name = "Barrier_LeftSouth", Role = "Barrier", Size = { X = 6, Y = 3, Z = 2 }, Position = { X = -36, Y = 1.5, Z = 24 }, Color = "#A78BFA", Material = "SmoothPlastic" },
		{ Name = "Barrier_RightNorth", Role = "Barrier", Size = { X = 6, Y = 3, Z = 2 }, Position = { X = 36, Y = 1.5, Z = -24 }, Color = "#F59E0B", Material = "SmoothPlastic" },
		{ Name = "Barrier_RightSouth", Role = "Barrier", Size = { X = 6, Y = 3, Z = 2 }, Position = { X = 36, Y = 1.5, Z = 24 }, Color = "#F59E0B", Material = "SmoothPlastic" },

		-- ── 기둥 엄폐물 6 (높이 8 — 시야 차단 · 통로와 모서리 사이) ──
		-- 6단계: 기둥은 금속 재질·밝은 회색으로 벽(짙은 콘크리트)과 구분합니다.
		{ Name = "Pillar_WestNorth", Role = "Pillar", Size = { X = 4, Y = 8, Z = 4 }, Position = { X = -48, Y = 4, Z = -24 }, Color = "#64748B", Material = "Metal" },
		{ Name = "Pillar_WestMid", Role = "Pillar", Size = { X = 4, Y = 8, Z = 4 }, Position = { X = -48, Y = 4, Z = 0 }, Color = "#64748B", Material = "Metal" },
		{ Name = "Pillar_WestSouth", Role = "Pillar", Size = { X = 4, Y = 8, Z = 4 }, Position = { X = -48, Y = 4, Z = 24 }, Color = "#64748B", Material = "Metal" },
		{ Name = "Pillar_EastNorth", Role = "Pillar", Size = { X = 4, Y = 8, Z = 4 }, Position = { X = 48, Y = 4, Z = -24 }, Color = "#64748B", Material = "Metal" },
		{ Name = "Pillar_EastMid", Role = "Pillar", Size = { X = 4, Y = 8, Z = 4 }, Position = { X = 48, Y = 4, Z = 0 }, Color = "#64748B", Material = "Metal" },
		{ Name = "Pillar_EastSouth", Role = "Pillar", Size = { X = 4, Y = 8, Z = 4 }, Position = { X = 48, Y = 4, Z = 24 }, Color = "#64748B", Material = "Metal" },

		-- ── 측면 크레이트 4 (스폰 근처 엄폐물 · 스폰에서 16 studs 이상) ──
		{ Name = "Cover_WestNorth", Role = "Cover", Size = { X = 6, Y = 3, Z = 4 }, Position = { X = -64, Y = 1.5, Z = -24 }, Color = "#155E75", Material = "SmoothPlastic" },
		{ Name = "Cover_WestSouth", Role = "Cover", Size = { X = 6, Y = 3, Z = 4 }, Position = { X = -64, Y = 1.5, Z = 24 }, Color = "#155E75", Material = "SmoothPlastic" },
		{ Name = "Cover_EastNorth", Role = "Cover", Size = { X = 6, Y = 3, Z = 4 }, Position = { X = 64, Y = 1.5, Z = -24 }, Color = "#155E75", Material = "SmoothPlastic" },
		{ Name = "Cover_EastSouth", Role = "Cover", Size = { X = 6, Y = 3, Z = 4 }, Position = { X = 64, Y = 1.5, Z = 24 }, Color = "#155E75", Material = "SmoothPlastic" },

		-- ── 6단계 시각 장식 (전부 Decor · Solid=false → CanCollide/CanQuery/CastShadow 영향 없음) ──
		-- 경계 에너지 배리어: 외곽 벽 안쪽 면에 얇게 둔 반투명 네온 패널 (좌 보라 · 우 주황 색 코딩 유지)
		{ Name = "BarrierPanel_North", Role = "Decor", Size = { X = 158, Y = 24, Z = 0.25 }, Position = { X = 0, Y = 12.2, Z = -53.85 }, Color = "#22D3EE", Material = "Neon", Solid = false, Transparency = 0.9 },
		{ Name = "BarrierPanel_South", Role = "Decor", Size = { X = 158, Y = 24, Z = 0.25 }, Position = { X = 0, Y = 12.2, Z = 53.85 }, Color = "#22D3EE", Material = "Neon", Solid = false, Transparency = 0.9 },
		{ Name = "BarrierPanel_West", Role = "Decor", Size = { X = 0.25, Y = 24, Z = 110 }, Position = { X = -77.85, Y = 12.2, Z = 0 }, Color = "#A78BFA", Material = "Neon", Solid = false, Transparency = 0.9 },
		{ Name = "BarrierPanel_East", Role = "Decor", Size = { X = 0.25, Y = 24, Z = 110 }, Position = { X = 77.85, Y = 12.2, Z = 0 }, Color = "#F59E0B", Material = "Neon", Solid = false, Transparency = 0.9 },

		-- 중앙 전투 구역(광장) 테두리 네온 라인 4 (충전 구역 A 바깥 반지름 16.5 정사각형) + 중앙 엠블럼 2
		{ Name = "PlazaRing_North", Role = "Decor", Size = { X = 33, Y = 0.12, Z = 0.35 }, Position = { X = 0, Y = 0.12, Z = -16.5 }, Color = "#22D3EE", Material = "Neon", Solid = false, Transparency = 0.25 },
		{ Name = "PlazaRing_South", Role = "Decor", Size = { X = 33, Y = 0.12, Z = 0.35 }, Position = { X = 0, Y = 0.12, Z = 16.5 }, Color = "#22D3EE", Material = "Neon", Solid = false, Transparency = 0.25 },
		{ Name = "PlazaRing_West", Role = "Decor", Size = { X = 0.35, Y = 0.12, Z = 33 }, Position = { X = -16.5, Y = 0.12, Z = 0 }, Color = "#22D3EE", Material = "Neon", Solid = false, Transparency = 0.25 },
		{ Name = "PlazaRing_East", Role = "Decor", Size = { X = 0.35, Y = 0.12, Z = 33 }, Position = { X = 16.5, Y = 0.12, Z = 0 }, Color = "#22D3EE", Material = "Neon", Solid = false, Transparency = 0.25 },
		{ Name = "Emblem_CenterX", Role = "Decor", Size = { X = 8, Y = 0.12, Z = 0.4 }, Position = { X = 0, Y = 0.18, Z = 0 }, Color = "#A78BFA", Material = "Neon", Solid = false, Transparency = 0.3 },
		{ Name = "Emblem_CenterZ", Role = "Decor", Size = { X = 0.4, Y = 0.12, Z = 8 }, Position = { X = 0, Y = 0.18, Z = 0 }, Color = "#A78BFA", Material = "Neon", Solid = false, Transparency = 0.3 },

		-- 2층 앞 가장자리 안내 스트립 2
		{ Name = "Trim_SecondFloorNorth", Role = "Decor", Size = { X = 86, Y = 0.12, Z = 0.35 }, Position = { X = 0, Y = 14.06, Z = -38.55 }, Color = "#A78BFA", Material = "Neon", Solid = false, Transparency = 0.25 },
		{ Name = "Trim_SecondFloorSouth", Role = "Decor", Size = { X = 86, Y = 0.12, Z = 0.35 }, Position = { X = 0, Y = 14.06, Z = 38.55 }, Color = "#A78BFA", Material = "Neon", Solid = false, Transparency = 0.25 },

		-- 램프 입구 표시 4 (좌측 보라 · 우측 주황 — 좌우 통로 색 코딩과 동일)
		{ Name = "Guide_RampNorthWest", Role = "Decor", Size = { X = 8, Y = 0.3, Z = 0.6 }, Position = { X = -28, Y = 0.2, Z = -13.2 }, Color = "#A78BFA", Material = "Neon", Solid = false, Transparency = 0.2 },
		{ Name = "Guide_RampNorthEast", Role = "Decor", Size = { X = 8, Y = 0.3, Z = 0.6 }, Position = { X = 28, Y = 0.2, Z = -13.2 }, Color = "#F59E0B", Material = "Neon", Solid = false, Transparency = 0.2 },
		{ Name = "Guide_RampSouthWest", Role = "Decor", Size = { X = 8, Y = 0.3, Z = 0.6 }, Position = { X = -28, Y = 0.2, Z = 13.2 }, Color = "#A78BFA", Material = "Neon", Solid = false, Transparency = 0.2 },
		{ Name = "Guide_RampSouthEast", Role = "Decor", Size = { X = 8, Y = 0.3, Z = 0.6 }, Position = { X = 28, Y = 0.2, Z = 13.2 }, Color = "#F59E0B", Material = "Neon", Solid = false, Transparency = 0.2 },

		-- ── 네온 장식 스트립 4 (경계벽 안쪽 발치 · CanCollide=false · 레이캐스트/대시에 영향 없음) ──
		-- 6단계: 좌측 통로 = 보라 · 우측 통로 = 주황으로 좌우 색 코딩 강화
		{ Name = "Neon_North", Role = "Decor", Size = { X = 154, Y = 0.5, Z = 0.3 }, Position = { X = 0, Y = 0.4, Z = -53.8 }, Color = "#22D3EE", Material = "Neon", Solid = false, Transparency = 0.15 },
		{ Name = "Neon_South", Role = "Decor", Size = { X = 154, Y = 0.5, Z = 0.3 }, Position = { X = 0, Y = 0.4, Z = 53.8 }, Color = "#22D3EE", Material = "Neon", Solid = false, Transparency = 0.15 },
		{ Name = "Neon_West", Role = "Decor", Size = { X = 0.3, Y = 0.5, Z = 106 }, Position = { X = -77.8, Y = 0.4, Z = 0 }, Color = "#A78BFA", Material = "Neon", Solid = false, Transparency = 0.15 },
		{ Name = "Neon_East", Role = "Decor", Size = { X = 0.3, Y = 0.5, Z = 106 }, Position = { X = 77.8, Y = 0.4, Z = 0 }, Color = "#F59E0B", Material = "Neon", Solid = false, Transparency = 0.15 },
	},
}

local Maps: { [string]: MapSpec } = {
	GRID = GRID,
}

Config.Maps = Maps
Config.MapOrder = { "GRID" }
Config.DefaultMap = "GRID"

-- 5단계: Config.Map 은 기본 맵(GRID)의 치수·스폰·충전 구역·맵 이름·구성 파트를 가리킵니다.
Config.Map = Maps[Config.DefaultMap]
Config.MapPartRoles = { "Boundary", "Cover", "SecondFloor", "Ramp", "Railing", "Pillar", "Barrier", "Decor" }
Config.MapMaterials = { "Concrete", "SmoothPlastic", "Plastic", "Metal", "Neon" }

-- ────────────────────────────────────────────────────────────────
-- 5-1. 2단계 테스트용 구역 (GRID 전체 맵 본구현 전, 벽·장애물 충돌 테스트 전용)
--    · 원점 (0, 0, 0)이 바닥 윗면 중앙. GRID(160×112×32)보다 훨씬 작은 연습용 구역입니다.
--    · MapService.buildTestZone()이 이 데이터로 Workspace.PulseTestZone 폴더의 파트를 만듭니다.
--    · Color는 "#RRGGBB" 문자열, Material은 Roblox Enum.Material 이름표(허용 목록은 Config.TestZoneMaterials).
-- ────────────────────────────────────────────────────────────────

type TestZonePartSpec = {
	Name: string,
	Role: string, -- "Wall" | "Cover" | "Boundary"
	Size: Vec3,
	Position: Vec3,
	Color: string,
	Material: string,
}

type TestZoneConfig = {
	FloorSize: Vec3,
	FloorPosition: Vec3,
	FloorColor: string,
	SpawnPosition: Vec3,
	Parts: { TestZonePartSpec },
}

local TestZone: TestZoneConfig = {
	-- 바닥: 96 × 2 × 96 studs, 중심 Y = -1 → 윗면이 Y = 0 (GRID.FloorY와 같은 높이)
	FloorSize = { X = 96, Y = 2, Z = 96 },
	FloorPosition = { X = 0, Y = -1, Z = 0 },
	FloorColor = "#334155",

	SpawnPosition = { X = 0, Y = 3.5, Z = 20 }, -- 테스트 구역 스폰 위치(바닥 위)

	Parts = {
		-- 벽 2개: 대시 벽 충돌·거리 클램프 테스트
		{
			Name = "TestWall_Front",
			Role = "Wall",
			Size = { X = 24, Y = 10, Z = 2 },
			Position = { X = 0, Y = 5, Z = -16 },
			Color = "#475569",
			Material = "Concrete",
		},
		{
			Name = "TestWall_Side",
			Role = "Wall",
			Size = { X = 2, Y = 10, Z = 24 },
			Position = { X = -24, Y = 5, Z = 0 },
			Color = "#475569",
			Material = "Concrete",
		},
		-- 엄폐물 2개
		{
			Name = "TestCover_A",
			Role = "Cover",
			Size = { X = 6, Y = 5, Z = 6 },
			Position = { X = 12, Y = 2.5, Z = 6 },
			Color = "#0EA5E9",
			Material = "SmoothPlastic",
		},
		{
			Name = "TestCover_B",
			Role = "Cover",
			Size = { X = 8, Y = 3, Z = 4 },
			Position = { X = -10, Y = 1.5, Z = 10 },
			Color = "#22D3EE",
			Material = "SmoothPlastic",
		},
		-- 경계벽 4개: 바닥 가장자리(밖으로 떨어지지 않게)
		{
			Name = "TestBoundary_North",
			Role = "Boundary",
			Size = { X = 96, Y = 12, Z = 2 },
			Position = { X = 0, Y = 6, Z = -47 },
			Color = "#1E293B",
			Material = "Concrete",
		},
		{
			Name = "TestBoundary_South",
			Role = "Boundary",
			Size = { X = 96, Y = 12, Z = 2 },
			Position = { X = 0, Y = 6, Z = 47 },
			Color = "#1E293B",
			Material = "Concrete",
		},
		{
			Name = "TestBoundary_West",
			Role = "Boundary",
			Size = { X = 2, Y = 12, Z = 96 },
			Position = { X = -47, Y = 6, Z = 0 },
			Color = "#1E293B",
			Material = "Concrete",
		},
		{
			Name = "TestBoundary_East",
			Role = "Boundary",
			Size = { X = 2, Y = 12, Z = 96 },
			Position = { X = 47, Y = 6, Z = 0 },
			Color = "#1E293B",
			Material = "Concrete",
		},
	},
}

Config.TestZone = TestZone
Config.TestZonePartRoles = { "Wall", "Cover", "Boundary" }
Config.TestZoneMaterials = { "Concrete", "SmoothPlastic", "Plastic", "Metal" }

-- ────────────────────────────────────────────────────────────────
-- 5-2. 6단계: 사운드 · 애니메이션 · 연출 설정 · 로비 3D 전시 무대
--   · 외부 에셋 ID는 절대 지어내지 않습니다. 사운드/애니메이션은 기본 빈 문자열("")이고,
--     직접 권한이 확인된 에셋 ID를 넣으면 그 즉시 동작합니다(빈 값이면 안전하게 건너뜀).
--   · SoundId 형식: "" 또는 "rbxassetid://숫자" / "rbxasset://경로"(Roblox 제공 기본 리소스)
-- ────────────────────────────────────────────────────────────────

type SoundSpec = {
	SoundId: string, -- "" = 재생 안 함(에셋 미연결). 권한 확인된 ID를 넣으면 재생됩니다.
	Volume: number, -- 0~1 (클램프해서 사용)
	Cooldown: number, -- 같은 소리의 최소 재생 간격(초) — 겹침 방지
	Looped: boolean?, -- 배경음악처럼 반복 재생할지
}

local Sounds: { [string]: SoundSpec } = {
	-- 로비·UI
	LobbyBGM = { SoundId = "", Volume = 0.35, Cooldown = 0.5, Looped = true },
	ButtonClick = { SoundId = "", Volume = 0.5, Cooldown = 0.05 },
	-- 매치 진행
	Countdown = { SoundId = "", Volume = 0.6, Cooldown = 0.15 },
	MatchStart = { SoundId = "", Volume = 0.7, Cooldown = 0.5 },
	-- 무기별 발사음 (키 규칙: "Fire_" .. 무기 id)
	Fire_BLASTER = { SoundId = "", Volume = 0.55, Cooldown = 0.08 },
	Fire_RAPID = { SoundId = "", Volume = 0.4, Cooldown = 0.06 },
	Fire_CHARGER = { SoundId = "", Volume = 0.7, Cooldown = 0.15 },
	ChargeReady = { SoundId = "", Volume = 0.55, Cooldown = 0.4 },
	Hit = { SoundId = "", Volume = 0.5, Cooldown = 0.05 },
	-- 이동·실드
	Dash = { SoundId = "", Volume = 0.5, Cooldown = 0.12 },
	ShieldActivate = { SoundId = "", Volume = 0.55, Cooldown = 0.2 },
	ShieldBlocked = { SoundId = "", Volume = 0.5, Cooldown = 0.1 },
	Respawn = { SoundId = "", Volume = 0.5, Cooldown = 0.2 },
	-- 처치·경기 결과
	Kill = { SoundId = "", Volume = 0.65, Cooldown = 0.2 },
	MatchEnd = { SoundId = "", Volume = 0.6, Cooldown = 0.5 },
	Victory = { SoundId = "", Volume = 0.7, Cooldown = 0.5 },
	Defeat = { SoundId = "", Volume = 0.6, Cooldown = 0.5 },
}

Config.Sounds = Sounds
-- 필수 사운드 키 목록(validate·테스트가 이 목록을 그대로 검사합니다)
Config.SoundKeys = {
	"LobbyBGM",
	"ButtonClick",
	"Countdown",
	"MatchStart",
	"Fire_BLASTER",
	"Fire_RAPID",
	"Fire_CHARGER",
	"ChargeReady",
	"Hit",
	"Dash",
	"ShieldActivate",
	"ShieldBlocked",
	"Respawn",
	"Kill",
	"MatchEnd",
	"Victory",
	"Defeat",
}

Config.SoundSettings = {
	MasterVolume = 1,
	SfxVolume = 1,
	MusicVolume = 0.8,
	MaxInstancesPerKey = 2, -- 같은 소리 동시 재생 상한(겹침 방지)
}

type AnimationsConfig = {
	UseDefaultAnimate: boolean, -- Roblox 기본 Animate 스크립트 유지(항상 true 권장)
	FadeTime: number,
	Idle: string,
	Walk: string,
	Run: string,
	Jump: string,
	Fall: string,
	Land: string,
	Dash: string,
	Shield: string,
	Fire: string,
	Hit: string,
	Respawn: string,
}

-- 6단계: 애니메이션 에셋 ID — 기본은 전부 빈 문자열(외부 에셋 없음).
--   빈 값이면 그 애니메이션은 건너뛰고 절차적 모션(잔상·링·플래시·FOV 등)만 동작합니다.
local Animations: AnimationsConfig = {
	UseDefaultAnimate = true,
	FadeTime = 0.15,
	Idle = "",
	Walk = "",
	Run = "",
	Jump = "",
	Fall = "",
	Land = "",
	Dash = "",
	Shield = "",
	Fire = "",
	Hit = "",
	Respawn = "",
}

Config.Animations = Animations
Config.AnimationKeys = { "Idle", "Walk", "Run", "Jump", "Fall", "Land", "Dash", "Shield", "Fire", "Hit", "Respawn" }

type EffectsConfig = {
	MaxActiveParts: number, -- 동시에 살아 있는 이펙트 파트 상한(모바일 보호)
	PoolPartBudget: number, -- 풀에 만들어 둘 수 있는 파트 총량 상한
	CutoffDistance: number, -- 카메라에서 이보다 먼 이펙트는 그리지 않음(studs)
	DashAfterimageCount: number,
	DashAfterimageLifetime: number,
	DashAfterimageInterval: number,
	RingExpansionScale: number,
	RapidCameraShake: boolean, -- RAPID 연사 중 카메라 흔들림(금지: false)
	ChargeGlowMinSize: number,
	ChargeGlowMaxSize: number,
	ChargeGlowDistance: number,
	ShieldRingDiameter: number,
	ShieldEndRingLifetime: number,
	HitFlashColor: string,
	HitFlashDuration: number,
	HitFlashTransparency: number,
	LandingRingLifetime: number,
	RespawnRingLifetime: number,
	ZonePulseLifetime: number,
}

local Effects: EffectsConfig = {
	MaxActiveParts = 40,
	PoolPartBudget = 56,
	CutoffDistance = 240,
	DashAfterimageCount = 3,
	DashAfterimageLifetime = 0.22,
	DashAfterimageInterval = 0.05,
	RingExpansionScale = 2.2,
	RapidCameraShake = false,
	ChargeGlowMinSize = 0.35,
	ChargeGlowMaxSize = 1.4,
	ChargeGlowDistance = 4,
	ShieldRingDiameter = 7.4,
	ShieldEndRingLifetime = 0.22,
	HitFlashColor = "#F43F5E",
	HitFlashDuration = 0.22,
	HitFlashTransparency = 0.55,
	LandingRingLifetime = 0.25,
	RespawnRingLifetime = 0.45,
	ZonePulseLifetime = 0.6,
}

Config.Effects = Effects

type LobbySpot = { X: number, Z: number }

type LobbyStagePart = {
	Name: string,
	Role: string, -- "Platform" | "Trim" | "Pillar" | "Backdrop" | "Light"
	Shape: string, -- "Block" | "Cylinder"
	Size: Vec3,
	Position: Vec3,
	Color: string,
	Material: string,
	Transparency: number?,
	Rotation: Vec3?,
}

type LobbyConfig = {
	Center: Vec3, -- 전시 무대 기준점(바닥 윗면 높이 = Center.Y)
	PlatformRadius: number,
	CameraPosition: Vec3,
	CameraLookAt: Vec3,
	Spots: { LobbySpot }, -- 플레이어가 서는 자리(무대 기준 상대 X/Z, 최대 8명)
	MaxStageParts: number,
	StageParts: { LobbyStagePart },
	LightColor: string,
	MaxPlayersDisplayed: number,
}

-- 6단계: 로비 전시 무대 — GRID 경기장 밖 북쪽(Z=-130)에 있습니다. 로비 상태일 때만 보입니다.
--   무대 윗면이 Center.Y = 5 이고, 플레이어 루트는 그 위 4 studs(기존 스폰과 같은 방식)에 섭니다.
local Lobby: LobbyConfig = {
	Center = { X = 0, Y = 5, Z = -130 },
	PlatformRadius = 12,
	-- 카메라를 왼쪽으로 4 studs 비켜 잡아, 캐릭터가 화면 오른쪽 중앙(로비 패널 사이 무대 영역)에 보이게 합니다.
	CameraPosition = { X = -4, Y = 9.6, Z = -116.5 },
	CameraLookAt = { X = -4, Y = 8.2, Z = -130 },
	Spots = {
		{ X = -5, Z = 1 },
		{ X = 5, Z = 1 },
		{ X = -8, Z = -2 },
		{ X = 8, Z = -2 },
		{ X = 0, Z = 2.5 },
		{ X = -2.5, Z = -4 },
		{ X = 2.5, Z = -4 },
		{ X = 0, Z = -7 },
	},
	MaxStageParts = 24,
	LightColor = "#22D3EE",
	MaxPlayersDisplayed = 8,
	StageParts = {
		-- 바닥 원판(단단함 · 캐릭터가 이 위에 섬 · 윗면 Y = 5)
		{ Name = "LobbyStage_Platform", Role = "Platform", Shape = "Cylinder", Size = { X = 1.2, Y = 24, Z = 24 }, Position = { X = 0, Y = 4.4, Z = -130 }, Color = "#0F172A", Material = "SmoothPlastic" },
		-- 6단계 수정: 로비 자유 이동용 데크(윗면 Y = 5 · 원판과 같은 높이 · X -20..20, Z -147.5..-111.5)
		{ Name = "LobbyStage_Deck", Role = "Platform", Shape = "Block", Size = { X = 40, Y = 1.2, Z = 36 }, Position = { X = 0, Y = 4.4, Z = -129.5 }, Color = "#111C33", Material = "SmoothPlastic" },
		-- 6단계 수정: 데크 경계 가드 4면(단단함 · 높이 10 → 점프로 넘어갈 수 없음 · GRID 쪽 진입 차단)
		{ Name = "LobbyStage_GuardFront", Role = "Guard", Shape = "Block", Size = { X = 40, Y = 10, Z = 0.8 }, Position = { X = 0, Y = 10, Z = -111.9 }, Color = "#22D3EE", Material = "Neon", Transparency = 0.82 },
		{ Name = "LobbyStage_GuardBack", Role = "Guard", Shape = "Block", Size = { X = 40, Y = 10, Z = 0.8 }, Position = { X = 0, Y = 10, Z = -147.1 }, Color = "#22D3EE", Material = "Neon", Transparency = 0.82 },
		{ Name = "LobbyStage_GuardLeft", Role = "Guard", Shape = "Block", Size = { X = 0.8, Y = 10, Z = 36 }, Position = { X = -19.6, Y = 10, Z = -129.5 }, Color = "#22D3EE", Material = "Neon", Transparency = 0.82 },
		{ Name = "LobbyStage_GuardRight", Role = "Guard", Shape = "Block", Size = { X = 0.8, Y = 10, Z = 36 }, Position = { X = 19.6, Y = 10, Z = -129.5 }, Color = "#22D3EE", Material = "Neon", Transparency = 0.82 },
		-- 발광 테두리 링(얇은 원판) · 안쪽 원판
		{ Name = "LobbyStage_GlowRing", Role = "Trim", Shape = "Cylinder", Size = { X = 0.12, Y = 25.4, Z = 25.4 }, Position = { X = 0, Y = 5.02, Z = -130 }, Color = "#22D3EE", Material = "Neon", Transparency = 0.25 },
		{ Name = "LobbyStage_InnerDisc", Role = "Trim", Shape = "Cylinder", Size = { X = 0.1, Y = 15, Z = 15 }, Position = { X = 0, Y = 5.03, Z = -130 }, Color = "#1E3A8A", Material = "Neon", Transparency = 0.55 },
		-- 무대 앞쪽 포인트 스트립 2
		{ Name = "LobbyStage_AccentA", Role = "Trim", Shape = "Block", Size = { X = 6, Y = 0.12, Z = 0.4 }, Position = { X = -6, Y = 5.07, Z = -121.5 }, Color = "#A78BFA", Material = "Neon", Transparency = 0.2 },
		{ Name = "LobbyStage_AccentB", Role = "Trim", Shape = "Block", Size = { X = 6, Y = 0.12, Z = 0.4 }, Position = { X = 6, Y = 5.07, Z = -121.5 }, Color = "#F59E0B", Material = "Neon", Transparency = 0.2 },
		-- 뒤쪽 배경 패널 + 펄스 라인 3
		{ Name = "LobbyStage_Backdrop", Role = "Backdrop", Shape = "Block", Size = { X = 34, Y = 16, Z = 0.5 }, Position = { X = 0, Y = 12, Z = -143 }, Color = "#0B1220", Material = "SmoothPlastic" },
		{ Name = "LobbyStage_BackdropLineA", Role = "Trim", Shape = "Block", Size = { X = 26, Y = 0.35, Z = 0.25 }, Position = { X = -2, Y = 15.5, Z = -142.6 }, Color = "#22D3EE", Material = "Neon", Transparency = 0.2 },
		{ Name = "LobbyStage_BackdropLineB", Role = "Trim", Shape = "Block", Size = { X = 10, Y = 0.35, Z = 0.25 }, Position = { X = -10, Y = 13.8, Z = -142.6 }, Color = "#A78BFA", Material = "Neon", Transparency = 0.2 },
		{ Name = "LobbyStage_BackdropLineC", Role = "Trim", Shape = "Block", Size = { X = 4, Y = 0.35, Z = 0.25 }, Position = { X = 9, Y = 13.8, Z = -142.6 }, Color = "#F59E0B", Material = "Neon", Transparency = 0.2 },
		-- 조명 기둥 4 (Role = Light → PointLight 부착)
		{ Name = "LobbyStage_LightA", Role = "Light", Shape = "Block", Size = { X = 1.2, Y = 9, Z = 1.2 }, Position = { X = -13, Y = 9.5, Z = -134 }, Color = "#1E293B", Material = "Metal" },
		{ Name = "LobbyStage_LightB", Role = "Light", Shape = "Block", Size = { X = 1.2, Y = 9, Z = 1.2 }, Position = { X = 13, Y = 9.5, Z = -134 }, Color = "#1E293B", Material = "Metal" },
		{ Name = "LobbyStage_LightC", Role = "Light", Shape = "Block", Size = { X = 1.2, Y = 9, Z = 1.2 }, Position = { X = -13, Y = 9.5, Z = -126 }, Color = "#1E293B", Material = "Metal" },
		{ Name = "LobbyStage_LightD", Role = "Light", Shape = "Block", Size = { X = 1.2, Y = 9, Z = 1.2 }, Position = { X = 13, Y = 9.5, Z = -126 }, Color = "#1E293B", Material = "Metal" },
	},
}

Config.Lobby = Lobby
Config.LobbyStageRoles = { "Platform", "Guard", "Trim", "Pillar", "Backdrop", "Light" }
Config.LobbyStageShapes = { "Block", "Cylinder" }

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
	ShieldButtonColor: string,
	ShieldBarHeight: number,
	ChargingColor: string,
	PanelColor: string,
	TextColor: string,
	Font: string,
	SafeAreaPadding: number,
	TouchButtonSize: number,
	TouchButtonGap: number,
	JoystickRadius: number,
	-- 2단계: 모바일 터치 버튼·대시 상태 색상
	TouchButtonColor: string,
	JumpButtonColor: string,
	DashButtonColor: string,
	TouchButtonDisabledColor: string,
	CooldownOverlayColor: string,
	JoystickKnobSize: number,
	-- 4단계: 공격 버튼·CHARGER 충전 게이지·처치/방어 알림·무기 칩
	FireButtonColor: string,
	ChargeGaugeWidth: number,
	ChargeGaugeHeight: number,
	ChargeGaugeColor: string,
	ChargeFullColor: string,
	KillFeedColor: string,
	DeathFeedColor: string,
	ShieldBlockedColor: string,
	ShieldDefendColor: string,
	ScoreColor: string,
	HitMarkerColor: string,
	WeaponChipWidth: number,
	WeaponChipHeight: number,
	WeaponChipActiveColor: string,
	-- 5단계: 매치 HUD · 로비 · 결과 UI
	MatchInfoWidth: number,
	MatchInfoHeight: number,
	CountdownTextSize: number,
	LobbyButtonColor: string,
	LobbyButtonSecondaryColor: string,
	LobbySelectedColor: string,
	LobbyPanelColor: string,
	ResultWinColor: string,
	ResultLoseColor: string,
	ResultDrawColor: string,
	ResultRowHeight: number,
	-- 6단계: HUD/로비 겹침 방지·가독성 조정
	KillFeedWidth: number,
	StatusWidth: number,
	NoticeWidth: number,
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
	ShieldButtonColor = "#A78BFA", -- 3단계: 모바일 실드 버튼 바탕색
	ShieldBarHeight = 6, -- 3단계: 에너지 바 아래 실드 남은 시간 게이지 높이(px)
	ChargingColor = "#34D399", -- 3단계: 충전 구역 안내 문구 색
	PanelColor = "#0F172A",
	TextColor = "#F8FAFC",
	Font = "GothamBold",

	SafeAreaPadding = 16, -- 노치·화면 가장자리 여백
	TouchButtonSize = 72, -- 모바일 터치 버튼 한 변(px) — 64px 이상
	TouchButtonGap = 12,
	JoystickRadius = 56,

	TouchButtonColor = "#1E293B",
	JumpButtonColor = "#22D3EE",
	DashButtonColor = "#F59E0B",
	TouchButtonDisabledColor = "#475569",
	CooldownOverlayColor = "#020617",
	JoystickKnobSize = 48,

	-- 4단계: 공격 버튼(대시 왼쪽 72px 자리) · CHARGER 충전 게이지 · 알림 색 · 무기 칩
	FireButtonColor = "#EF4444", -- 공격 버튼 — 점프·대시·실드 버튼과 구분되는 붉은 색
	ChargeGaugeWidth = 240, -- CHARGER 충전 게이지 너비(px)
	ChargeGaugeHeight = 8, -- CHARGER 충전 게이지 높이(px)
	ChargeGaugeColor = "#A78BFA", -- 충전 중 게이지 색
	ChargeFullColor = "#FDE047", -- 완충 강조 색
	KillFeedColor = "#FDE047", -- 처치/킬피드 글자 색
	DeathFeedColor = "#F43F5E", -- 사망/피격 알림 색
	ShieldBlockedColor = "#A78BFA", -- 공격자: "실드에 막힘!" 알림 색
	ShieldDefendColor = "#34D399", -- 방어자: "공격 방어!" 알림 색
	ScoreColor = "#F8FAFC", -- 처치·사망·점수 기록 글자 색
	HitMarkerColor = "#FDE047", -- 명중(히트마커) 표시 색
	WeaponChipWidth = 72, -- 모바일 무기 칩 너비(px) — 5단계: 가운데 에너지 바와 겹치지 않게 78→72
	WeaponChipHeight = 30, -- 모바일 무기 칩 높이(px)
	WeaponChipActiveColor = "#22D3EE", -- 현재 장착 무기 칩 강조 색
	-- 5단계: 매치 HUD(왼쪽 위 모드·시간·점수 줄) · 카운트다운 · 로비/결과 버튼·패널
	MatchInfoWidth = 228, -- 매치 정보 줄 너비(px) — 6단계: 모바일에서 가운데 에너지 바(250~550)와 겹치지 않게 228
	MatchInfoHeight = 20, -- 매치 정보 줄 높이(px)
	CountdownTextSize = 64, -- 카운트다운 숫자 크기(px)
	LobbyButtonColor = "#22D3EE", -- 로비 PLAY 버튼
	LobbyButtonSecondaryColor = "#334155", -- 모드 버튼·보조 버튼
	LobbySelectedColor = "#A78BFA", -- 선택된 모드 강조
	LobbyPanelColor = "#0F172A", -- 로비/결과 패널 바탕
	ResultWinColor = "#34D399", -- 결과: 승리 (확인색과 같은 계열)
	ResultLoseColor = "#F43F5E", -- 결과: 패배
	ResultDrawColor = "#F59E0B", -- 결과: 무승부
	ResultRowHeight = 22, -- 결과 점수표 한 줄 높이(px)
	-- 6단계: HUD 요소 폭 조정 (에너지 바·무기 칩과 겹치지 않게)
	KillFeedWidth = 220, -- 킬 피드 한 줄 너비(px) — 무기 칩 아래·에너지 바 오른쪽과 겹치지 않음
	StatusWidth = 260, -- 하단 중앙 상태 문구 너비(px) — 모바일 공격 버튼과 겹치지 않음
	NoticeWidth = 420, -- 알림 문구 너비(px)
}

Config.UI = UI

-- ────────────────────────────────────────────────────────────────
-- 6-1. 6단계 수정(v0.6.1) — 화면 단계 전환 정책 · 하단 중앙 에너지 HUD 배치 (순수 계산)
-- ────────────────────────────────────────────────────────────────

type PhaseUiPolicy = {
	LobbyVisible: boolean,
	HudVisible: boolean,
	InputVisible: boolean,
	MovementEnabled: boolean, -- 조이스틱·점프 등 이동 입력 허용
	CombatEnabled: boolean, -- 대시·실드·공격·무기 교체·달리기 요청 허용
	CameraFollow: boolean, -- 항상 플레이어 캐릭터 추적
}

-- 매치 단계(Phase)별로 로비/HUD/입력을 어떻게 전환할지 정하는 순수 함수입니다.
--   · Idle·Waiting·Returning : 로비 화면 + 자유 이동(전투 입력은 숨김·차단)
--   · Starting·Countdown     : HUD·터치 컨트롤 표시, 이동·전투 입력 잠금(서버 이동 고정과 함께)
--   · InProgress              : HUD + 이동·전투 입력 모두 허용
--   · Ended·Result            : 결과 화면, 입력 차단
function Config.getPhaseUiPolicy(phase: string): PhaseUiPolicy
	if phase == "Idle" or phase == "Waiting" or phase == "Returning" then
		return {
			LobbyVisible = true,
			HudVisible = false,
			InputVisible = true,
			MovementEnabled = true,
			CombatEnabled = false,
			CameraFollow = true,
		}
	elseif phase == "Starting" or phase == "Countdown" then
		return {
			LobbyVisible = false,
			HudVisible = true,
			InputVisible = true,
			MovementEnabled = false,
			-- 전투 버튼은 보이게 두되 MovementEnabled=false(입력 잠금)로 어떤 입력도 전달되지 않습니다.
			CombatEnabled = true,
			CameraFollow = true,
		}
	elseif phase == "InProgress" then
		return {
			LobbyVisible = false,
			HudVisible = true,
			InputVisible = true,
			MovementEnabled = true,
			CombatEnabled = true,
			CameraFollow = true,
		}
	end
	-- Ended · Result (그 외 알 수 없는 단계도 안전하게 입력 차단)
	return {
		LobbyVisible = false,
		HudVisible = false,
		InputVisible = false,
		MovementEnabled = false,
		CombatEnabled = false,
		CameraFollow = true,
	}
end

type EnergyHudLayout = {
	Width: number, -- UIScale 적용 전 기준 폭(px) — barHolder가 UIScale 안에 있어 실제 표시는 Width × uiScale
	BottomOffset: number, -- UIScale 적용 전 기준 화면 아래쪽 여백(px)
	Placement: string, -- "BottomCenter" | "BottomCenterAboveControls"
}

-- 하단 중앙 에너지 HUD의 폭과 아래 여백을 화면 크기·터치 UI 배율에 맞춰 계산합니다.
--   · 터치 버튼(조이스틱 왼쪽 아래 112px · 공격 버튼 3개 오른쪽 아래)과 겹치지 않는 가운데 폭을 우선 사용합니다.
--   · 가운데 틈이 좁은 세로 화면에서는 하단 버튼 줄 위로 올려 하단 중앙을 유지합니다.
--   · 아주 좁은 가로 화면에서는 남는 틈에 맞춰 폭만 줄입니다(겹침 0).
function Config.computeEnergyHudLayout(viewportWidth: number, viewportHeight: number, touchEnabled: boolean, uiScale: number): EnergyHudLayout
	local ui = UI
	local scale = if uiScale > 0 and uiScale == uiScale then uiScale else 1
	local desired = ui.EnergyBarWidth
	local safe = ui.SafeAreaPadding
	if not touchEnabled then
		return { Width = desired, BottomOffset = safe, Placement = "BottomCenter" }
	end
	local widthBase = viewportWidth / scale
	local heightBase = viewportHeight / scale
	-- 왼쪽 조이스틱이 화면 가장자리에서 차지하는 기준 폭: SafeArea + 16 + 지름(2×JoystickRadius)
	local joystickReach = safe + 16 + ui.JoystickRadius * 2
	-- 오른쪽 공격·대시·점프 버튼 3개가 차지하는 기준 폭: SafeArea + 3×버튼 + 2×간격
	local actionReach = safe + ui.TouchButtonSize * 3 + ui.TouchButtonGap * 2
	local blockedReach = math.max(joystickReach, actionReach)
	local margin = 8
	local gapWidth = widthBase - blockedReach * 2 - margin * 2
	local minWidth = 150
	if gapWidth >= minWidth then
		return { Width = math.min(desired, gapWidth), BottomOffset = safe, Placement = "BottomCenter" }
	end
	if widthBase < heightBase then
		-- 세로 화면: 실드·점프 버튼 위까지 올려 하단 중앙에 둡니다.
		local lift = safe + ui.TouchButtonSize * 2 + ui.TouchButtonGap + 12
		local maxWidth = math.max(120, widthBase - safe * 2)
		return { Width = math.min(desired, maxWidth), BottomOffset = lift, Placement = "BottomCenterAboveControls" }
	end
	return { Width = math.max(60, gapWidth), BottomOffset = safe, Placement = "BottomCenter" }
end

type DesktopInput = {
	MoveForward: { string },
	MoveBackward: { string },
	MoveLeft: { string },
	MoveRight: { string },
	Jump: { string },
	Sprint: { string },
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
		Sprint = { "LeftShift", "RightShift" },
		Dash = { "Q" },
		Shield = { "E" },
		Fire = { "MouseButton1" },
		SwitchWeapon = { "1", "2", "3" },
	},
	Mobile = {
		UseVirtualJoystick = true,
		UseTouchButtons = true,
		-- 3단계: 조이스틱·점프·대시·실드 버튼을 만듭니다.
		-- 4단계: 비워 두었던 대시 왼쪽 자리에 공격 버튼, 오른쪽 위에 무기 전환 칩(BLASTER/RAPID/CHARGER)을 추가합니다.
		FireButton = true,
		DashButton = true,
		ShieldButton = true,
		SwitchWeaponButton = true,
		TouchButtonSize = UI.TouchButtonSize,
		JoystickRadius = UI.JoystickRadius,
	},
	MaxActionsPerSecond = MaxActionsPerSecond,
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
	check(Energy.ShieldDurationSeconds >= 3 and Energy.ShieldDurationSeconds <= 4, "Energy.ShieldDurationSeconds는 3~4초 범위여야 합니다(무적 과다 방지).")
	check(Energy.ShieldCooldownSeconds >= 1.5, "Energy.ShieldCooldownSeconds는 1.5초 이상이어야 합니다.")
	check(isPositive(Energy.ShieldVisualDiameter), "Energy.ShieldVisualDiameter는 양수여야 합니다.")
	check(Energy.ShieldVisualTransparency >= 0 and Energy.ShieldVisualTransparency <= 1, "Energy.ShieldVisualTransparency는 0~1 사이여야 합니다.")

	-- 이동 (Movement)
	check(isPositive(Movement.WalkSpeed), "Movement.WalkSpeed는 양수여야 합니다.")
	check(isPositive(Movement.SprintSpeed), "Movement.SprintSpeed는 양수여야 합니다.")
	check(Movement.SprintSpeed > Movement.WalkSpeed, "Movement.SprintSpeed는 WalkSpeed보다 커야 합니다.")
	check(isPositive(Movement.JumpPower), "Movement.JumpPower는 양수여야 합니다.")
	check(type(Movement.UseJumpPower) == "boolean", "Movement.UseJumpPower는 boolean이어야 합니다.")
	check(Movement.AirControl >= 0 and Movement.AirControl <= 1, "Movement.AirControl은 0~1 사이 참고값이어야 합니다.")

	-- 펄스 대시 (Dash) — 에너지 소모는 Energy.DashCost를 참조합니다(중복 정의 금지).
	check(isPositive(Dash.Speed), "Dash.Speed는 양수여야 합니다.")
	check(Dash.Speed > Movement.SprintSpeed, "Dash.Speed는 SprintSpeed보다 빨라야 합니다.")
	check(isPositive(Dash.Duration), "Dash.Duration은 양수여야 합니다.")
	check(isPositive(Dash.Cooldown), "Dash.Cooldown은 양수여야 합니다.")
	check(Dash.Cooldown > Dash.Duration, "Dash.Cooldown은 Dash.Duration보다 길어야 합니다(대시 중 재사용 방지).")
	check(Dash.WallRayPadding >= 0, "Dash.WallRayPadding은 0 이상이어야 합니다.")
	check(type(Dash.AllowAirDash) == "boolean", "Dash.AllowAirDash는 boolean이어야 합니다.")
	check(isPositive(Dash.RequestRateLimit), "Dash.RequestRateLimit은 양수여야 합니다.")
	check(Dash.RequestRateLimit == Input.MaxActionsPerSecond, "Dash.RequestRateLimit은 Input.MaxActionsPerSecond와 같아야 합니다.")
	check(Dash.MaxDirectionMagnitude > 1, "Dash.MaxDirectionMagnitude는 1보다 커야 합니다(단위 벡터 허용).")

	-- 캐릭터 별칭 검사 (Movement · Dash와 같은 값인지)
	check(isPositive(Character.BaseHealth), "Character.BaseHealth는 양수여야 합니다.")
	check(isPositive(Character.WalkSpeed), "Character.WalkSpeed는 양수여야 합니다.")
	check(isPositive(Character.JumpPower), "Character.JumpPower는 양수여야 합니다.")
	check(Character.WalkSpeed == Movement.WalkSpeed, "Character.WalkSpeed가 Movement.WalkSpeed와 다릅니다.")
	check(Character.JumpPower == Movement.JumpPower, "Character.JumpPower가 Movement.JumpPower와 다릅니다.")
	check(isPositive(Character.DashDistanceStuds), "Character.DashDistanceStuds는 양수여야 합니다.")
	check(isPositive(Character.DashDurationSeconds), "Character.DashDurationSeconds는 양수여야 합니다.")
	check(isPositive(Character.DashCooldownSeconds), "Character.DashCooldownSeconds는 양수여야 합니다.")
	check(Character.DashDurationSeconds == Dash.Duration, "Character.DashDurationSeconds가 Dash.Duration과 다릅니다.")
	check(Character.DashCooldownSeconds == Dash.Cooldown, "Character.DashCooldownSeconds가 Dash.Cooldown과 다릅니다.")
	check(math.abs(Character.DashDistanceStuds - Dash.Speed * Dash.Duration) < 1e-6, "Character.DashDistanceStuds가 Dash.Speed × Dash.Duration과 다릅니다.")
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
		-- 4단계: 발사 쿨다운·충전 피해 곡선·이동 배율·발사 빔
		check(isPositive(spec.MinDamage), "무기 " .. weaponId .. ": MinDamage는 양수여야 합니다.")
		check(spec.MinDamage <= spec.Damage, "무기 " .. weaponId .. ": MinDamage는 Damage 이하여야 합니다.")
		check(isPositive(spec.CooldownSeconds), "무기 " .. weaponId .. ": CooldownSeconds는 양수여야 합니다.")
		check(spec.CooldownSeconds >= 0.05, "무기 " .. weaponId .. ": CooldownSeconds가 너무 짧습니다(연사 남용 방지).")
		check(math.abs(spec.CooldownSeconds * spec.FireRate - 1) <= 1e-3, "무기 " .. weaponId .. ": CooldownSeconds × FireRate = 1이어야 합니다.")
		check(spec.ChargeCurveExponent >= 1, "무기 " .. weaponId .. ": ChargeCurveExponent는 1 이상이어야 합니다.")
		check(spec.ChargeMoveMultiplier > 0 and spec.ChargeMoveMultiplier <= 1, "무기 " .. weaponId .. ": ChargeMoveMultiplier는 (0, 1] 범위여야 합니다.")
		checkHexColor(issues, "무기 " .. weaponId .. " TracerColor", spec.TracerColor)
		check(isPositive(spec.TracerWidth), "무기 " .. weaponId .. ": TracerWidth는 양수여야 합니다.")
		check(isPositive(spec.TracerLifetime), "무기 " .. weaponId .. ": TracerLifetime은 양수여야 합니다.")
		if spec.ChargeTimeSeconds > 0 then
			check(spec.MinDamage < spec.Damage, "무기 " .. weaponId .. ": 충전 무기는 MinDamage < Damage여야 합니다.")
			check(spec.ChargeCurveExponent > 1, "무기 " .. weaponId .. ": 충전 무기는 ChargeCurveExponent가 1보다 커야 합니다.")
			check(spec.ChargeTimeSeconds >= 0.5 and spec.ChargeTimeSeconds <= 3, "무기 " .. weaponId .. ": ChargeTimeSeconds는 0.5~3초 범위여야 합니다.")
			check(spec.ChargeMoveMultiplier >= 0.7 and spec.ChargeMoveMultiplier <= 0.9, "무기 " .. weaponId .. ": 충전 중 이동 배율은 0.7~0.9 범위여야 합니다.")
		else
			check(spec.MinDamage == spec.Damage, "무기 " .. weaponId .. ": 비충전 무기는 MinDamage = Damage여야 합니다.")
			check(spec.ChargeCurveExponent == 1, "무기 " .. weaponId .. ": 비충전 무기는 ChargeCurveExponent = 1이어야 합니다.")
			check(spec.ChargeMoveMultiplier == 1, "무기 " .. weaponId .. ": 비충전 무기는 ChargeMoveMultiplier = 1이어야 합니다.")
		end
	end
	check(Weapons[Config.DefaultWeapon] ~= nil, "DefaultWeapon이 Weapons에 없습니다: " .. tostring(Config.DefaultWeapon))

	-- 4단계: 무기 3종 밸런스 (특징 분리 · 공정 밸런스)
	local blasterSpec = Weapons["BLASTER"]
	local rapidSpec = Weapons["RAPID"]
	local chargerSpec = Weapons["CHARGER"]
	if blasterSpec ~= nil and rapidSpec ~= nil and chargerSpec ~= nil then
		check(rapidSpec.FireRate > blasterSpec.FireRate and blasterSpec.FireRate > chargerSpec.FireRate, "연사율 순서는 RAPID > BLASTER > CHARGER여야 합니다.")
		check(chargerSpec.Damage > blasterSpec.Damage and blasterSpec.Damage > rapidSpec.Damage, "피해량 순서는 CHARGER > BLASTER > RAPID여야 합니다.")
		check(chargerSpec.Range > blasterSpec.Range and blasterSpec.Range > rapidSpec.Range, "사거리 순서는 CHARGER > BLASTER > RAPID여야 합니다.")
		check(chargerSpec.ChargeTimeSeconds > 0 and blasterSpec.ChargeTimeSeconds == 0 and rapidSpec.ChargeTimeSeconds == 0, "CHARGER만 충전 시간이 있어야 합니다.")
		check(chargerSpec.MinDamage >= 15 and chargerSpec.MinDamage <= 35, "CHARGER 최소 충전 피해는 15~35 사이여야 합니다.")
		check(chargerSpec.Damage >= Character.BaseHealth * 0.5, "CHARGER 풀 충전 피해는 기본 체력의 50% 이상이어야 합니다.")
		local blasterDps = blasterSpec.Damage * blasterSpec.FireRate
		local rapidDps = rapidSpec.Damage * rapidSpec.FireRate
		local chargerDps = chargerSpec.Damage * chargerSpec.FireRate
		local maxWeaponDps = math.max(blasterDps, rapidDps, chargerDps)
		local minWeaponDps = math.min(blasterDps, rapidDps, chargerDps)
		check(minWeaponDps > 0 and maxWeaponDps / minWeaponDps <= 2, "무기 DPS 최대/최소 비율은 2배 이하여야 합니다.")
		check(rapidSpec.EnergyCost * rapidSpec.FireRate > blasterSpec.EnergyCost * blasterSpec.FireRate, "RAPID 초당 에너지 소모가 BLASTER보다 커야 합니다.")
		check(blasterSpec.TracerColor ~= rapidSpec.TracerColor and blasterSpec.TracerColor ~= chargerSpec.TracerColor and rapidSpec.TracerColor ~= chargerSpec.TracerColor, "무기별 발사 빔 색이 서로 달라야 합니다.")
	end

	-- 4단계: 전투 공통 규칙 · 점수
	check(isPositive(Combat.MaxAimMagnitude) and Combat.MaxAimMagnitude > 1, "Combat.MaxAimMagnitude는 1보다 커야 합니다.")
	check(isPositive(Combat.TargetHitRadius) and Combat.TargetHitRadius <= 4, "Combat.TargetHitRadius는 0보다 크고 4 이하여야 합니다.")
	check(Combat.ChargeStage1Ratio > 0 and Combat.ChargeStage1Ratio < Combat.ChargeStage2Ratio, "Combat 충전 단계 비율 순서(1단계 < 2단계)가 맞아야 합니다.")
	check(Combat.ChargeStage2Ratio < Combat.FullChargeRatio and Combat.FullChargeRatio <= 1, "Combat.FullChargeRatio는 2단계 비율보다 크고 1 이하여야 합니다.")
	check(Combat.SwitchCooldownSeconds >= 0, "Combat.SwitchCooldownSeconds는 0 이상이어야 합니다.")
	check(type(Combat.SpreadEnabled) == "boolean", "Combat.SpreadEnabled은 boolean이어야 합니다.")
	check(isPositive(Scoring.KillScore), "Scoring.KillScore는 양수여야 합니다.")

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
		check(spec.KillPoints >= 0, "모드 " .. modeId .. ": KillPoints는 0 이상이어야 합니다.")
		check(type(spec.FriendlyFire) == "boolean", "모드 " .. modeId .. ": FriendlyFire는 boolean이어야 합니다.")
		if spec.IsPractice then
			check(spec.ScoreLimit == 0 and spec.TimeLimitSeconds == 0, "모드 " .. modeId .. ": 연습장은 점수·시간 제한이 0이어야 합니다.")
			check(spec.KillPoints == 0, "모드 " .. modeId .. ": 연습장은 점수 판정이 없으므로 KillPoints가 0이어야 합니다.")
		else
			check(isPositive(spec.ScoreLimit), "모드 " .. modeId .. ": ScoreLimit는 양수여야 합니다.")
			check(isPositive(spec.TimeLimitSeconds), "모드 " .. modeId .. ": TimeLimitSeconds는 양수여야 합니다.")
			check(isPositive(spec.KillPoints), "모드 " .. modeId .. ": KillPoints는 양수여야 합니다.")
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
		local zoneLabels: { [string]: boolean } = {}
		for _, zone in spec.EnergyZones do
			check(not zoneIds[zone.Id], "맵 " .. mapId .. ": 충전 구역 Id가 중복됩니다: " .. zone.Id)
			zoneIds[zone.Id] = true
			check(type(zone.Label) == "string" and #zone.Label > 0, "맵 " .. mapId .. " 구역 " .. zone.Id .. ": Label이 비어 있습니다.")
			check(not zoneLabels[zone.Label], "맵 " .. mapId .. ": 충전 구역 Label이 중복됩니다: " .. tostring(zone.Label))
			zoneLabels[zone.Label] = true
			checkHexColor(issues, "맵 " .. mapId .. " 구역 " .. zone.Id .. " Color", zone.Color)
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

	-- 5단계: 매치 규칙 (Config.Match)
	check(isPositive(Match.CountdownSeconds) and Match.CountdownSeconds >= 1 and Match.CountdownSeconds <= 10, "Match.CountdownSeconds는 1~10초여야 합니다.")
	check(Match.ResultDisplaySeconds >= 0, "Match.ResultDisplaySeconds는 0 이상이어야 합니다.")
	check(Match.RespawnMinEnemyDistance >= 0, "Match.RespawnMinEnemyDistance는 0 이상이어야 합니다.")
	check(isPositive(Match.SpawnMarkerSize) and isPositive(Match.SpawnMarkerHeight), "Match 스폰 표시 크기는 양수여야 합니다.")
	check(isPositive(Match.MaxMapParts) and Match.MaxMapParts >= 10, "Match.MaxMapParts는 10 이상이어야 합니다.")

	-- 5단계: GRID 3D 맵 구성 파트 (Config.Maps[id].Parts)
	local validMapRoles: { [string]: boolean } = {}
	for _, roleName in Config.MapPartRoles do
		validMapRoles[roleName] = true
	end
	local validMapMaterials: { [string]: boolean } = {}
	for _, materialName in Config.MapMaterials do
		validMapMaterials[materialName] = true
	end
	for mapId, spec in Maps do
		checkHexColor(issues, "맵 " .. mapId .. " FloorColor", spec.FloorColor)
		check(isPositive(spec.FloorThickness), "맵 " .. mapId .. ": FloorThickness는 양수여야 합니다.")
		check(#spec.Parts >= 10, "맵 " .. mapId .. ": 구성 파트가 최소 10개 필요합니다.")
		check(#spec.Parts <= Match.MaxMapParts, "맵 " .. mapId .. ": 구성 파트가 상한(" .. tostring(Match.MaxMapParts) .. ")을 넘습니다(모바일 최적화).")
		-- 6단계: 실제로 생기는 모든 파트(구성 + 바닥 1 + 스폰 표시 + 충전 원판) 예산 검사
		local totalParts = #spec.Parts + 1 + #spec.SpawnPoints + #spec.EnergyZones
		check(totalParts <= Match.MaxGridTotalParts, "맵 " .. mapId .. ": 전체 파트 수(" .. tostring(totalParts) .. ")가 예산(" .. tostring(Match.MaxGridTotalParts) .. ")을 넘습니다.")
		local partRoleCounts: { [string]: number } = {}
		local partNameSet: { [string]: boolean } = {}
		for _, part in spec.Parts do
			check(#part.Name > 0 and not partNameSet[part.Name], "맵 " .. mapId .. " 파트 이름이 비었거나 중복됩니다: " .. tostring(part.Name))
			partNameSet[part.Name] = true
			check(validMapRoles[part.Role] == true, "맵 " .. mapId .. " 파트 " .. part.Name .. ": 알 수 없는 Role " .. tostring(part.Role))
			partRoleCounts[part.Role] = (partRoleCounts[part.Role] or 0) + 1
			check(validMapMaterials[part.Material] == true, "맵 " .. mapId .. " 파트 " .. part.Name .. ": 허용되지 않은 Material " .. tostring(part.Material))
			checkHexColor(issues, "맵 " .. mapId .. " 파트 " .. part.Name .. " Color", part.Color)
			check(isPositive(part.Size.X) and isPositive(part.Size.Y) and isPositive(part.Size.Z), "맵 " .. mapId .. " 파트 " .. part.Name .. ": Size는 양수여야 합니다.")
			check(math.abs(part.Position.X) <= spec.Size.X / 2 and math.abs(part.Position.Z) <= spec.Size.Z / 2, "맵 " .. mapId .. " 파트 " .. part.Name .. ": X·Z가 경기장 밖입니다.")
			check(part.Position.Y >= spec.FloorY and part.Position.Y <= spec.FloorY + spec.Size.Y, "맵 " .. mapId .. " 파트 " .. part.Name .. ": Y가 경기장 높이 밖입니다.")
			if part.Transparency ~= nil then
				check(part.Transparency >= 0 and part.Transparency <= 1, "맵 " .. mapId .. " 파트 " .. part.Name .. ": Transparency는 0~1이어야 합니다.")
			end
			if part.Rotation ~= nil then
				check(
					part.Rotation.X == part.Rotation.X and part.Rotation.Y == part.Rotation.Y and part.Rotation.Z == part.Rotation.Z,
					"맵 " .. mapId .. " 파트 " .. part.Name .. ": Rotation에 NaN이 있습니다."
				)
			else
				-- 회전 없는 파트는 경기장 안에 완전히 들어와야 합니다.
				check(math.abs(part.Position.X) + part.Size.X / 2 <= spec.Size.X / 2 + 1e-6, "맵 " .. mapId .. " 파트 " .. part.Name .. ": X 크기가 경기장을 넘습니다.")
				check(math.abs(part.Position.Z) + part.Size.Z / 2 <= spec.Size.Z / 2 + 1e-6, "맵 " .. mapId .. " 파트 " .. part.Name .. ": Z 크기가 경기장을 넘습니다.")
				check(part.Position.Y + part.Size.Y / 2 <= spec.FloorY + spec.Size.Y + 1e-6, "맵 " .. mapId .. " 파트 " .. part.Name .. ": 높이가 경기장을 넘습니다.")
			end
			-- 엄폐물·기둥·배리어는 단단해야 합니다(CanCollide · 레이캐스트로 공격 차단).
			if part.Role == "Cover" or part.Role == "Pillar" or part.Role == "Barrier" then
				check(part.Solid ~= false, "맵 " .. mapId .. " 파트 " .. part.Name .. ": 엄폐물은 Solid여야 합니다.")
			end
			-- 6단계: 장식(Decor)은 판정·충돌에 영향이 없도록 Solid=false여야 합니다.
			if part.Role == "Decor" then
				check(part.Solid == false, "맵 " .. mapId .. " 장식 " .. part.Name .. ": Solid=false여야 합니다(판정 영향 없음).")
			end
		end
		check((partRoleCounts["Boundary"] or 0) >= 4, "맵 " .. mapId .. ": 외곽 경계벽 4개가 필요합니다.")
		check((partRoleCounts["SecondFloor"] or 0) >= 1, "맵 " .. mapId .. ": 2층 구조가 필요합니다.")
		check((partRoleCounts["Ramp"] or 0) >= 1, "맵 " .. mapId .. ": 2층 램프·계단이 필요합니다.")
		check((partRoleCounts["Cover"] or 0) >= 2, "맵 " .. mapId .. ": 엄폐물이 최소 2개 필요합니다.")
		check((partRoleCounts["Railing"] or 0) >= 1, "맵 " .. mapId .. ": 2층 난간(추락 방지)이 필요합니다.")
		-- 스폰 지점이 단단한 파트 안에 파묻히지 않았는지 검사합니다.
		for _, spawn in spec.SpawnPoints do
			for _, part in spec.Parts do
				if part.Solid ~= false and part.Role ~= "Railing" then
					local insideX = math.abs(spawn.Position.X - part.Position.X) < part.Size.X / 2 + 1
					local insideZ = math.abs(spawn.Position.Z - part.Position.Z) < part.Size.Z / 2 + 1
					local partBottom = part.Position.Y - part.Size.Y / 2
					local partTop = part.Position.Y + part.Size.Y / 2
					local insideY = spawn.Position.Y + 3 > partBottom and spawn.Position.Y - 3 < partTop
					check(not (insideX and insideZ and insideY), "맵 " .. mapId .. " 스폰 " .. tostring(spawn.Id) .. "이 파트 " .. part.Name .. " 안에 파묻혀 있습니다.")
				end
			end
		end
	end

	-- 3단계: GRID 충전 구역 3곳의 라벨(A 중앙 · B 좌 · C 우)과 회복량 매핑
	local defaultMapSpec: MapSpec? = Maps[Config.DefaultMap]
	if defaultMapSpec ~= nil then
		local byLabel: { [string]: EnergyZoneSpec } = {}
		for _, zone in defaultMapSpec.EnergyZones do
			byLabel[zone.Label] = zone
		end
		local zoneA = byLabel["A"]
		local zoneB = byLabel["B"]
		local zoneC = byLabel["C"]
		check(zoneA ~= nil and zoneB ~= nil and zoneC ~= nil, "기본 맵에는 충전 구역 A·B·C가 모두 있어야 합니다.")
		if zoneA ~= nil then
			check(zoneA.Position.X == 0 and zoneA.Position.Z == 0, "충전 구역 A는 중앙(X=0, Z=0)이어야 합니다.")
			check(zoneA.RegenPerSecond == 30, "충전 구역 A의 회복량은 30/s여야 합니다.")
		end
		if zoneB ~= nil then
			check(zoneB.Position.X < 0, "충전 구역 B는 왼쪽(X<0)에 있어야 합니다.")
			check(zoneB.RegenPerSecond == 20, "충전 구역 B의 회복량은 20/s여야 합니다.")
		end
		if zoneC ~= nil then
			check(zoneC.Position.X > 0, "충전 구역 C는 오른쪽(X>0)에 있어야 합니다.")
			check(zoneC.RegenPerSecond == 20, "충전 구역 C의 회복량은 20/s여야 합니다.")
		end
	end

	-- 2단계 테스트용 구역
	check(isPositive(TestZone.FloorSize.X) and isPositive(TestZone.FloorSize.Y) and isPositive(TestZone.FloorSize.Z), "TestZone 바닥 크기는 양수여야 합니다.")
	checkHexColor(issues, "TestZone.FloorColor", TestZone.FloorColor)
	local floorHalfX = TestZone.FloorSize.X / 2
	local floorHalfZ = TestZone.FloorSize.Z / 2
	local floorTopY = TestZone.FloorPosition.Y + TestZone.FloorSize.Y / 2
	check(math.abs(TestZone.SpawnPosition.X) <= floorHalfX and math.abs(TestZone.SpawnPosition.Z) <= floorHalfZ, "TestZone 스폰이 바닥 안에 있어야 합니다.")
	check(TestZone.SpawnPosition.Y >= floorTopY, "TestZone 스폰은 바닥 윗면보다 위에 있어야 합니다.")
	local validRoles: { [string]: boolean } = {}
	for _, role in Config.TestZonePartRoles do
		validRoles[role] = true
	end
	local validMaterials: { [string]: boolean } = {}
	for _, materialName in Config.TestZoneMaterials do
		validMaterials[materialName] = true
	end
	check(#TestZone.Parts >= 3, "TestZone에는 벽·엄폐물 등 파트가 최소 3개 필요합니다.")
	local partCounts: { [string]: number } = {}
	local partNames: { [string]: boolean } = {}
	for _, part in TestZone.Parts do
		check(#part.Name > 0 and not partNames[part.Name], "TestZone 파트 이름이 비었거나 중복됩니다: " .. tostring(part.Name))
		partNames[part.Name] = true
		check(validRoles[part.Role] == true, "TestZone 파트 " .. part.Name .. ": 알 수 없는 Role " .. tostring(part.Role))
		partCounts[part.Role] = (partCounts[part.Role] or 0) + 1
		check(isPositive(part.Size.X) and isPositive(part.Size.Y) and isPositive(part.Size.Z), "TestZone 파트 " .. part.Name .. ": Size는 양수여야 합니다.")
		check(math.abs(part.Position.X) + part.Size.X / 2 <= floorHalfX + 1e-6, "TestZone 파트 " .. part.Name .. ": X가 바닥 범위를 벗어났습니다.")
		check(math.abs(part.Position.Z) + part.Size.Z / 2 <= floorHalfZ + 1e-6, "TestZone 파트 " .. part.Name .. ": Z가 바닥 범위를 벗어났습니다.")
		check(part.Position.Y - part.Size.Y / 2 >= TestZone.FloorPosition.Y, "TestZone 파트 " .. part.Name .. ": 바닥 아래로 내려갔습니다.")
		checkHexColor(issues, "TestZone 파트 " .. part.Name .. " Color", part.Color)
		check(validMaterials[part.Material] == true, "TestZone 파트 " .. part.Name .. ": 허용되지 않은 Material " .. tostring(part.Material))
	end
	check((partCounts["Wall"] or 0) >= 1, "TestZone에는 대시 벽 테스트용 Wall 파트가 최소 1개 필요합니다.")
	check((partCounts["Cover"] or 0) >= 1, "TestZone에는 엄폐물 Cover 파트가 최소 1개 필요합니다.")

	-- UI · 입력
	check(isPositive(UI.MobileScale), "UI.MobileScale은 양수여야 합니다.")
	check(isPositive(UI.DesktopScale), "UI.DesktopScale은 양수여야 합니다.")
	check(isPositive(UI.EnergyBarWidth) and isPositive(UI.EnergyBarHeight), "UI 에너지 바 크기는 양수여야 합니다.")
	check(UI.EnergyLowThreshold >= 0 and UI.EnergyLowThreshold <= 1, "UI.EnergyLowThreshold는 0~1 사이여야 합니다.")
	checkHexColor(issues, "UI.EnergyColor", UI.EnergyColor)
	checkHexColor(issues, "UI.EnergyLowColor", UI.EnergyLowColor)
	checkHexColor(issues, "UI.ShieldColor", UI.ShieldColor)
	checkHexColor(issues, "UI.ShieldButtonColor", UI.ShieldButtonColor)
	checkHexColor(issues, "UI.ChargingColor", UI.ChargingColor)
	check(isPositive(UI.ShieldBarHeight), "UI.ShieldBarHeight는 양수여야 합니다.")
	checkHexColor(issues, "UI.PanelColor", UI.PanelColor)
	checkHexColor(issues, "UI.TextColor", UI.TextColor)
	checkHexColor(issues, "UI.TouchButtonColor", UI.TouchButtonColor)
	checkHexColor(issues, "UI.JumpButtonColor", UI.JumpButtonColor)
	checkHexColor(issues, "UI.DashButtonColor", UI.DashButtonColor)
	checkHexColor(issues, "UI.TouchButtonDisabledColor", UI.TouchButtonDisabledColor)
	checkHexColor(issues, "UI.CooldownOverlayColor", UI.CooldownOverlayColor)
	check(UI.JoystickKnobSize > 0 and UI.JoystickKnobSize <= UI.JoystickRadius * 2, "UI.JoystickKnobSize가 조이스틱 크기 안에 있어야 합니다.")
	check(UI.TouchButtonSize >= 64, "UI.TouchButtonSize는 손가락으로 누르기 쉽게 64 이상이어야 합니다.")
	check(UI.TouchButtonGap >= 0 and UI.JoystickRadius > 0, "UI 터치 간격·조이스틱 반지름이 올바르지 않습니다.")
	-- 4단계: 공격 버튼·충전 게이지·알림 색·무기 칩
	checkHexColor(issues, "UI.FireButtonColor", UI.FireButtonColor)
	checkHexColor(issues, "UI.ChargeGaugeColor", UI.ChargeGaugeColor)
	checkHexColor(issues, "UI.ChargeFullColor", UI.ChargeFullColor)
	checkHexColor(issues, "UI.KillFeedColor", UI.KillFeedColor)
	checkHexColor(issues, "UI.DeathFeedColor", UI.DeathFeedColor)
	checkHexColor(issues, "UI.ShieldBlockedColor", UI.ShieldBlockedColor)
	checkHexColor(issues, "UI.ShieldDefendColor", UI.ShieldDefendColor)
	checkHexColor(issues, "UI.ScoreColor", UI.ScoreColor)
	checkHexColor(issues, "UI.HitMarkerColor", UI.HitMarkerColor)
	checkHexColor(issues, "UI.WeaponChipActiveColor", UI.WeaponChipActiveColor)
	check(isPositive(UI.ChargeGaugeWidth) and isPositive(UI.ChargeGaugeHeight), "UI 충전 게이지 크기는 양수여야 합니다.")
	check(isPositive(UI.WeaponChipWidth) and isPositive(UI.WeaponChipHeight), "UI 무기 칩 크기는 양수여야 합니다.")
	-- 5단계: 매치 HUD · 로비 · 결과 UI
	checkHexColor(issues, "UI.LobbyButtonColor", UI.LobbyButtonColor)
	checkHexColor(issues, "UI.LobbyButtonSecondaryColor", UI.LobbyButtonSecondaryColor)
	checkHexColor(issues, "UI.LobbySelectedColor", UI.LobbySelectedColor)
	checkHexColor(issues, "UI.LobbyPanelColor", UI.LobbyPanelColor)
	checkHexColor(issues, "UI.ResultWinColor", UI.ResultWinColor)
	checkHexColor(issues, "UI.ResultLoseColor", UI.ResultLoseColor)
	checkHexColor(issues, "UI.ResultDrawColor", UI.ResultDrawColor)
	check(isPositive(UI.MatchInfoWidth) and isPositive(UI.MatchInfoHeight), "UI 매치 정보 줄 크기는 양수여야 합니다.")
	check(isPositive(UI.CountdownTextSize), "UI.CountdownTextSize는 양수여야 합니다.")
	check(isPositive(UI.ResultRowHeight), "UI.ResultRowHeight는 양수여야 합니다.")
	check(UI.ResultWinColor ~= UI.ResultLoseColor and UI.ResultWinColor ~= UI.ResultDrawColor and UI.ResultLoseColor ~= UI.ResultDrawColor, "결과 승리·패배·무승부 색이 서로 구분됩니다.")
	check(UI.FireButtonColor ~= UI.JumpButtonColor and UI.FireButtonColor ~= UI.DashButtonColor and UI.FireButtonColor ~= UI.ShieldButtonColor, "공격 버튼 색이 점프·대시·실드 버튼과 구분됩니다.")
	check(UI.ShieldBlockedColor ~= UI.ShieldDefendColor, "공격자 실드 차단 알림 색과 방어자 방어 알림 색이 구분됩니다.")
	check(UI.KillFeedColor ~= UI.DeathFeedColor, "처치 알림 색과 사망 알림 색이 구분됩니다.")
	-- 6단계: HUD 폭 조정
	check(isPositive(UI.KillFeedWidth) and UI.KillFeedWidth <= 260, "UI.KillFeedWidth는 260 이하여야 합니다(모바일 겹침 방지).")
	check(isPositive(UI.StatusWidth) and UI.StatusWidth <= 300, "UI.StatusWidth는 300 이하여야 합니다.")
	check(isPositive(UI.NoticeWidth) and UI.NoticeWidth <= 480, "UI.NoticeWidth는 480 이하여야 합니다.")

	-- 6단계: 매치 파트 예산·스폰 색
	check(isPositive(Match.MaxGridTotalParts) and Match.MaxGridTotalParts >= 50 and Match.MaxGridTotalParts <= 90, "Match.MaxGridTotalParts는 50~90 사이여야 합니다(모바일 파트 예산).")
	check(#Match.SpawnPadColors >= 2, "Match.SpawnPadColors는 2개 이상이어야 합니다.")
	for index, colorHex in Match.SpawnPadColors do
		checkHexColor(issues, "Match.SpawnPadColors[" .. tostring(index) .. "]", colorHex)
	end
	check(isPositive(Match.SpawnPadLabelHeight), "Match.SpawnPadLabelHeight는 양수여야 합니다.")

	-- 6단계: 사운드 (Config.Sounds) — 외부 에셋은 기본 빈 값, 넣을 때는 형식 검증
	local function isValidAssetId(value: string): boolean
		if value == "" then
			return true
		end
		return string.match(value, "^rbxassetid://%d+$") ~= nil or string.match(value, "^rbxasset://[%w%./_%-]+$") ~= nil
	end
	check(type(Sounds) == "table", "Config.Sounds 표가 있어야 합니다.")
	check(type(Config.SoundSettings) == "table", "Config.SoundSettings 표가 있어야 합니다.")
	check(Config.SoundSettings.MasterVolume >= 0 and Config.SoundSettings.MasterVolume <= 1, "SoundSettings.MasterVolume은 0~1이어야 합니다.")
	check(Config.SoundSettings.SfxVolume >= 0 and Config.SoundSettings.SfxVolume <= 1, "SoundSettings.SfxVolume은 0~1이어야 합니다.")
	check(Config.SoundSettings.MusicVolume >= 0 and Config.SoundSettings.MusicVolume <= 1, "SoundSettings.MusicVolume은 0~1이어야 합니다.")
	check(Config.SoundSettings.MaxInstancesPerKey >= 1 and Config.SoundSettings.MaxInstancesPerKey <= 4, "SoundSettings.MaxInstancesPerKey는 1~4여야 합니다.")
	check(#Config.SoundKeys >= 15, "Config.SoundKeys가 너무 적습니다.")
	for _, key in Config.SoundKeys do
		local spec: SoundSpec? = Sounds[key]
		if spec == nil then
			table.insert(issues, "Config.Sounds에 빠진 사운드 키: " .. tostring(key))
			continue
		end
		check(type(spec.SoundId) == "string" and isValidAssetId(spec.SoundId), "Sounds[" .. key .. "].SoundId는 빈 값 또는 rbxassetid://숫자 / rbxasset://경로여야 합니다.")
		check(type(spec.Volume) == "number" and spec.Volume >= 0 and spec.Volume <= 1, "Sounds[" .. key .. "].Volume은 0~1이어야 합니다.")
		check(type(spec.Cooldown) == "number" and spec.Cooldown >= 0 and spec.Cooldown <= 5, "Sounds[" .. key .. "].Cooldown은 0~5초여야 합니다.")
		if spec.Looped ~= nil then
			check(type(spec.Looped) == "boolean", "Sounds[" .. key .. "].Looped는 boolean이어야 합니다.")
		end
	end
	for _, key in Sounds do
		check(type(key.SoundId) == "string" and isValidAssetId(key.SoundId), "Config.Sounds의 모든 항목 SoundId 형식 검사")
		check(key.Volume >= 0 and key.Volume <= 1, "Config.Sounds의 모든 항목 Volume 범위 검사")
		check(key.Cooldown >= 0, "Config.Sounds의 모든 항목 Cooldown 검사")
	end
	for _, weaponId in Config.WeaponOrder do
		check(Sounds["Fire_" .. weaponId] ~= nil, "무기별 발사음 키가 필요합니다: Fire_" .. weaponId)
	end

	-- 6단계: 애니메이션 (Config.Animations) — 기본 빈 문자열, ID를 넣으면 형식 검사
	check(type(Animations) == "table", "Config.Animations 표가 있어야 합니다.")
	check(type(Animations.UseDefaultAnimate) == "boolean", "Animations.UseDefaultAnimate는 boolean이어야 합니다.")
	check(Animations.FadeTime >= 0 and Animations.FadeTime <= 1, "Animations.FadeTime은 0~1초여야 합니다.")
	for _, key in Config.AnimationKeys do
		local value: any = (Animations :: any)[key]
		check(type(value) == "string" and isValidAssetId(value), "Animations." .. key .. "는 빈 값 또는 rbxassetid://숫자여야 합니다(에셋 ID를 지어내지 않음).")
	end

	-- 6단계: 연출 설정 (Config.Effects)
	check(type(Effects) == "table", "Config.Effects 표가 있어야 합니다.")
	check(Effects.MaxActiveParts >= 10 and Effects.MaxActiveParts <= 80, "Effects.MaxActiveParts는 10~80이어야 합니다.")
	check(Effects.PoolPartBudget >= Effects.MaxActiveParts and Effects.PoolPartBudget <= 96, "Effects.PoolPartBudget은 MaxActiveParts 이상 96 이하여야 합니다.")
	check(Effects.CutoffDistance >= 80 and Effects.CutoffDistance <= 600, "Effects.CutoffDistance는 80~600 studs여야 합니다.")
	check(Effects.DashAfterimageCount >= 0 and Effects.DashAfterimageCount <= 6, "Effects.DashAfterimageCount는 0~6이어야 합니다.")
	check(Effects.DashAfterimageLifetime > 0 and Effects.DashAfterimageInterval > 0, "대시 잔상 시간·간격은 양수여야 합니다.")
	check(Effects.RingExpansionScale > 1 and Effects.RingExpansionScale <= 4, "Effects.RingExpansionScale은 1~4여야 합니다.")
	check(Effects.RapidCameraShake == false, "Effects.RapidCameraShake는 false여야 합니다(RAPID 연사 시 화면 흔들림 금지).")
	check(Effects.ChargeGlowMinSize > 0 and Effects.ChargeGlowMaxSize > Effects.ChargeGlowMinSize, "충전 발광 크기 범위가 올바르지 않습니다.")
	check(Effects.ChargeGlowDistance > 0 and Effects.ChargeGlowDistance <= 10, "Effects.ChargeGlowDistance는 0~10 studs여야 합니다.")
	check(Effects.ShieldRingDiameter > Energy.ShieldVisualDiameter, "실드 링 지름은 실드 구체 지름보다 커야 합니다.")
	check(Effects.ShieldEndRingLifetime > 0 and Effects.LandingRingLifetime > 0 and Effects.RespawnRingLifetime > 0 and Effects.ZonePulseLifetime > 0, "연출 지속 시간은 양수여야 합니다.")
	check(Effects.HitFlashDuration > 0 and Effects.HitFlashTransparency >= 0 and Effects.HitFlashTransparency <= 1, "피격 플래시 설정이 올바르지 않습니다.")
	checkHexColor(issues, "Effects.HitFlashColor", Effects.HitFlashColor)

	-- 6단계: 로비 3D 전시 무대 (Config.Lobby)
	check(type(Lobby) == "table", "Config.Lobby 설정이 있어야 합니다.")
	check(isPositive(Lobby.PlatformRadius) and Lobby.PlatformRadius >= 8, "Lobby.PlatformRadius는 8 이상이어야 합니다.")
	check(#Lobby.Spots >= 8 and #Lobby.Spots <= Lobby.MaxPlayersDisplayed, "Lobby.Spots는 8곳(최대 표시 인원)이어야 합니다.")
	local spotKeys: { [string]: boolean } = {}
	for index, spot in Lobby.Spots do
		local distance = math.sqrt(spot.X * spot.X + spot.Z * spot.Z)
		check(distance <= Lobby.PlatformRadius - 1.5, "Lobby.Spots[" .. tostring(index) .. "]가 무대 원판 안이어야 합니다.")
		local key = tostring(spot.X) .. "," .. tostring(spot.Z)
		check(not spotKeys[key], "Lobby.Spots 자리가 중복됩니다.")
		spotKeys[key] = true
	end
	check(Lobby.CameraPosition.Z ~= Lobby.CameraLookAt.Z and Lobby.CameraPosition.Y > Lobby.Center.Y, "로비 카메라가 무대를 바라보는 위치여야 합니다.")
	check(#Lobby.StageParts >= 5 and #Lobby.StageParts <= Lobby.MaxStageParts, "로비 무대 파트 수는 5~" .. tostring(Lobby.MaxStageParts) .. "개여야 합니다.")
	local validStageRoles: { [string]: boolean } = {}
	for _, roleName in Config.LobbyStageRoles do
		validStageRoles[roleName] = true
	end
	local validStageShapes: { [string]: boolean } = {}
	for _, shapeName in Config.LobbyStageShapes do
		validStageShapes[shapeName] = true
	end
	local stageRoleCounts: { [string]: number } = {}
	local stageNames: { [string]: boolean } = {}
	for _, part in Lobby.StageParts do
		check(#part.Name > 0 and not stageNames[part.Name], "로비 무대 파트 이름이 비었거나 중복됩니다: " .. tostring(part.Name))
		stageNames[part.Name] = true
		check(validStageRoles[part.Role] == true, "로비 무대 파트 " .. part.Name .. ": 알 수 없는 Role " .. tostring(part.Role))
		check(validStageShapes[part.Shape] == true, "로비 무대 파트 " .. part.Name .. ": 알 수 없는 Shape " .. tostring(part.Shape))
		stageRoleCounts[part.Role] = (stageRoleCounts[part.Role] or 0) + 1
		check(isPositive(part.Size.X) and isPositive(part.Size.Y) and isPositive(part.Size.Z), "로비 무대 파트 " .. part.Name .. ": Size는 양수여야 합니다.")
		checkHexColor(issues, "로비 무대 파트 " .. part.Name .. " Color", part.Color)
		local validMaterial = false
		for _, materialName in Config.MapMaterials do
			if materialName == part.Material then
				validMaterial = true
				break
			end
		end
		check(validMaterial, "로비 무대 파트 " .. part.Name .. ": 허용되지 않은 Material " .. tostring(part.Material))
		if part.Transparency ~= nil then
			check(part.Transparency >= 0 and part.Transparency <= 1, "로비 무대 파트 " .. part.Name .. ": Transparency는 0~1이어야 합니다.")
		end
		local dx = part.Position.X - Lobby.Center.X
		local dz = part.Position.Z - Lobby.Center.Z
		check(math.sqrt(dx * dx + dz * dz) <= Lobby.PlatformRadius + 20, "로비 무대 파트 " .. part.Name .. "가 무대 주변 범위를 벗어났습니다.")
		-- Cylinder는 눕혀서 놓으므로(Size.X = 두께, Size.Y/Z = 지름) 세로 길이는 Size.X입니다.
		local verticalThickness = if part.Shape == "Cylinder" then part.Size.X else part.Size.Y
		check(part.Position.Y - verticalThickness / 2 >= Lobby.Center.Y - 1.5, "로비 무대 파트 " .. part.Name .. "가 무대 바닥 아래로 내려갔습니다.")
	end
	check((stageRoleCounts["Platform"] or 0) >= 1, "로비 무대에 Platform 파트가 필요합니다.")
	check((stageRoleCounts["Trim"] or 0) >= 1, "로비 무대에 발광 장식(Trim)이 필요합니다.")
	check((stageRoleCounts["Light"] or 0) >= 1, "로비 무대에 조명(Light)이 필요합니다.")
	check((stageRoleCounts["Guard"] or 0) >= 4, "로비 무대에 경계 가드(Guard) 4면이 필요합니다.")

	check(UI.TouchButtonSize >= 72, "공격 버튼을 포함한 터치 버튼은 72px 안팎이어야 합니다.")
	check(isPositive(Config.Input.MaxActionsPerSecond), "Input.MaxActionsPerSecond는 양수여야 합니다.")
	check(#Config.Input.Desktop.Sprint >= 1, "Input.Desktop.Sprint 키가 비어 있습니다.")
	check(#Config.Input.Desktop.Dash >= 1, "Input.Desktop.Dash 키가 비어 있습니다.")
	check(#Config.Input.Desktop.Shield >= 1, "Input.Desktop.Shield 키가 비어 있습니다.")
	check(Config.Input.Mobile.ShieldButton == true, "Input.Mobile.ShieldButton은 true여야 합니다.")
	check(Config.Input.Mobile.FireButton == true, "Input.Mobile.FireButton은 true여야 합니다.")
	check(Config.Input.Mobile.SwitchWeaponButton == true, "Input.Mobile.SwitchWeaponButton은 true여야 합니다.")
	for _, shieldKey in Config.Input.Desktop.Shield do
		for _, dashKey in Config.Input.Desktop.Dash do
			check(shieldKey ~= dashKey, "Input.Desktop.Shield와 Dash에 같은 키가 있습니다: " .. shieldKey)
		end
		for _, sprintKey in Config.Input.Desktop.Sprint do
			check(shieldKey ~= sprintKey, "Input.Desktop.Shield와 Sprint에 같은 키가 있습니다: " .. shieldKey)
		end
	end
	for _, key in Config.Input.Desktop.Fire do
		check(#key > 0, "Input.Desktop.Fire에 빈 키 이름이 있습니다.")
	end
	check(#Config.Input.Desktop.SwitchWeapon == 3, "Input.Desktop.SwitchWeapon은 1·2·3 세 키여야 합니다.")
	-- 4단계: PC 키 충돌 검증 — 행동별 키 목록이 서로 겹치면 안 됩니다(마우스 좌클릭·1/2/3 포함).
	local desktopActions: { [string]: { string } } = {
		MoveForward = Config.Input.Desktop.MoveForward,
		MoveBackward = Config.Input.Desktop.MoveBackward,
		MoveLeft = Config.Input.Desktop.MoveLeft,
		MoveRight = Config.Input.Desktop.MoveRight,
		Jump = Config.Input.Desktop.Jump,
		Sprint = Config.Input.Desktop.Sprint,
		Dash = Config.Input.Desktop.Dash,
		Shield = Config.Input.Desktop.Shield,
		Fire = Config.Input.Desktop.Fire,
		SwitchWeapon = Config.Input.Desktop.SwitchWeapon,
	}
	local usedKeys: { [string]: string } = {}
	for actionName, keys in desktopActions do
		for _, key in keys do
			check(#key > 0, "Input.Desktop." .. actionName .. "에 빈 키 이름이 있습니다.")
			check(usedKeys[key] == nil, "Input.Desktop 키가 겹칩니다: " .. key .. " (" .. tostring(usedKeys[key]) .. " · " .. actionName .. ")")
			usedKeys[key] = actionName
		end
	end
	check(usedKeys["MouseButton1"] == "Fire", "PC 공격 키는 마우스 좌클릭(MouseButton1)이어야 합니다.")
	check(usedKeys["1"] == "SwitchWeapon" and usedKeys["2"] == "SwitchWeapon" and usedKeys["3"] == "SwitchWeapon", "PC 무기 교체 키는 1·2·3이어야 합니다.")
	-- Sprint와 Dash에 같은 키가 들어가면 Shift를 눌렀을 때 대시까지 나가므로 막습니다.
	for _, sprintKey in Config.Input.Desktop.Sprint do
		for _, dashKey in Config.Input.Desktop.Dash do
			check(sprintKey ~= dashKey, "Input.Desktop.Sprint와 Dash에 같은 키가 있습니다: " .. sprintKey)
		end
	end

	-- 저장 데이터 기본값
	check(Data.SchemaVersion >= 1, "Data.SchemaVersion은 1 이상이어야 합니다.")
	check(Data.DefaultProfile.SchemaVersion == Data.SchemaVersion, "DefaultProfile.SchemaVersion이 Data.SchemaVersion과 다릅니다.")
	checkHexColor(issues, "Data.DefaultProfile.PulseColor", Data.DefaultProfile.PulseColor)
	check(Data.DefaultProfile.Stats.MatchesPlayed == 0 and Data.DefaultProfile.Stats.Wins == 0, "DefaultProfile.Stats 기본값은 0이어야 합니다.")

	return #issues == 0, issues
end

return Config
