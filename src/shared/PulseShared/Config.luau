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

	6단계 수정(v0.6.2-phase6): 로비를 밝은 주간 3D 광장형 허브로 재설계했습니다 — Config.Lobby(광장 바닥·타일·
	계단 플랫폼·석재 게이트·PULSE 간판·포탈 4종 FFA/Duel/Duo/Practice·나무 6·크레이트 7·원경 6·현황판·
	화단 턱·투명 경계 가드 4, 총 84파트), 포탈 발판 판정(Config.findLobbyPortal)과 포탈 선택 강조,
	밝은 주간 조명/아레나 조명 전환(Config.Lighting), 슬림 로비 오버레이 배치 계산(Config.computeLobbyLayout) 추가.

	6단계 수정(v0.6.3-phase6): 로비를 PULSE만의 미래형 실내 3D 에너지 허브로 재설계했습니다 —
	Config.Lobby(다크 슬레이트 홀 104×84·외벽 4면·천장 프레임/조명 리브·중앙 에너지 코어 + PULSE 로고·
	4모드 독립 터미널(FFA·1대1·2대2·연습장 입구)·무기 3종/캐릭터 전시 구역(구매·스킨 없음)·바닥 에너지 라인·
	3D 현황판, 총 104파트), 실내 블루/시안 네온 조명 프리셋(ClockTime 0), 로비 달리기(Sprint) 허용 정책
	(PhaseUiPolicy.SprintEnabled)과 모바일 달리기 토글 버튼 배치(Config.computeSprintButtonRect) 추가.

	6단계 수정(v0.6.4-phase6): 어두운 다크 슬레이트 홀이 GRID 전투 맵과 똑같아 보인다는 지적을 받아
	로비를 GRID와 정반대 계열의 밝은 미래형 실내 아트리움 "PULSE NEXUS"로 재디자인했습니다 —
	Config.Lobby(지름 116 원형 펄 바닥·12각 화이트 외벽·유리 스카이라이트 + 화이트 리브 6·중앙 에너지 코어 + 흰 PULSE 간판·
	4모드 독립 홀로그램 키오스크·Glass 진열 케이스 무기 3종/링 조명 캐릭터 전시·동심원 인레이 3겹·방사형 발광 스트립 6·
	화살표 4, 총 114파트), 한낮의 밝은 로비 조명(Config.Lighting.Lobby: Brightness 2.8 · ClockTime 12 · 밝은 푸른 Ambient),
	간판·이름표용 밝은 테마 UI 색(LobbySignTextColor·LobbySignSubTextColor·LobbyLabelBackdropColor) 추가.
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

Config.Version = "0.6.4-phase6"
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
Config.MapMaterials = { "Concrete", "SmoothPlastic", "Plastic", "Metal", "Neon", "Glass" }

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
	Role: string, -- 6.4: "Floor"|"Wall"|"Skylight"|"Ceiling"|"Trim"|"Pillar"|"CoreBase"|"CoreGlow"|"Core"|"CoreRing"|"Sign"|"Portal"|"PortalGlow"|"PortalPad"|"PortalSign"|"Platform"|"Stage"|"StageFrame"|"Pedestal"|"PedestalGlow"|"Case"|"Weapon"|"WeaponSign"|"Board"|"Inlay"|"Decor"
	Shape: string, -- "Block" | "Cylinder"
	Size: Vec3,
	Position: Vec3,
	Color: string,
	Material: string,
	Transparency: number?,
	Rotation: Vec3?, -- 오일러 각(도) — Cylinder(코어 네온 링)도 회전 지원
	PortalMode: string?, -- PortalGlow·PortalPad·PortalSign이 가리키는 모드 id
	Surface: string?, -- "PortalSign" | "Pulse" | "Board" | "Label" → MapService가 SurfaceGui 생성
	WeaponId: string?, -- 6.3: 전시 무기 id ("BLASTER"|"RAPID"|"CHARGER")
	Label: string?, -- 6.3: Surface="Label" 이름표의 큰 글씨
	Sublabel: string?, -- 6.3: 이름표의 작은 설명
	AccentColor: string?, -- 6.3: 이름표 강조 색 "#RRGGBB"
}

type LobbyPortalSpec = {
	ModeId: string,
	Title: string, -- 화면 표시 이름 (예: "개인전")
	Code: string, -- 짧은 영문 이름 (예: "FFA")
	Tagline: string, -- 터미널 안내판의 짧은 설명
	Color: string,
	PadPosition: Vec3, -- 발판(판정) 중심 — 바닥/단상 윗면 높이
	TriggerRadius: number, -- 이 반경 안(수평)에 들어오면 그 모드만 선택
	TriggerHeight: number,
}

type LobbyWeaponDisplay = {
	WeaponId: string,
	AccentColor: string,
}

type LobbyConfig = {
	Center: Vec3, -- 아트리움 바닥 윗면 중심 (Center.Y = 바닥 높이)
	Size: Vec3, -- 아트리움 바운딩 크기 (X·Z = 지름 120 · Y = 천장 높이 30)
	AtriumRadius: number, -- 6.4: 원형 바닥 반지름(58 → 지름 116)
	AtriumSegments: number, -- 6.4: 원주 외벽 분할 수(12각형)
	AtriumWallHeight: number, -- 6.4: 원주 외벽 높이(28)
	Spots: { LobbySpot }, -- 플레이어 스폰 자리(아트리움 중심 기준 상대 X/Z, 최대 8명)
	MaxStageParts: number,
	MaxLobbyStageParts: number, -- 6.3: 실내 허브 파트 상한(모바일 예산 130)
	StageParts: { LobbyStagePart },
	Portals: { LobbyPortalSpec },
	WeaponDisplay: { LobbyWeaponDisplay }, -- 6.3: 무기 전시 3종(색 구분 · 구매/스킨/가격 없음)
	PortalTriggerInterval: number, -- 터미널 발판 거리 체크 주기(초)
	PortalSelectCooldown: number, -- 모드 선택 요청 최소 간격(초)
	PortalIdleTransparency: number, -- 선택되지 않은 터미널 발광 패널 투명도
	PortalSelectedTransparency: number,
	PadIdleTransparency: number,
	PadSelectedTransparency: number,
	CoreLightColor: string, -- 6.3: 중앙 에너지 코어 발광 색
	CoreLightRange: number,
	CoreLightBrightness: number,
	SignTextColor: string, -- 6.4: 흰 간판 위 PULSE 로고 글자 색(짙은 하늘색)
	SignStrokeColor: string, -- 6.4: PULSE 로고 외곽선·밑줄 색(하늘빛)
	BoardTopCount: number, -- 현황판에 표시할 세션 기록 상위 인원 수
	BoardTitle: string,
	BoardEmptyWaitingText: string,
	BoardEmptyRecordsText: string,
	SignTitle: string, -- 코어 위 PULSE 로고 문구
	PlayButtonText: string, -- 6.3: 우하단 PLAY 버튼 문구
	CancelButtonText: string, -- 참여 중일 때 버튼 문구
	LightColor: string,
	MaxPlayersDisplayed: number,
}

-- 6단계 수정(v0.6.4-phase6): 로비를 "PULSE NEXUS" — GRID와 정반대인 밝은 화이트·펄 원형 아트리움으로 재디자인했습니다.
--   · GRID(어두운 네이비 콘크리트 직사각형 160×112 · 경계벽 #0F172A · 바닥 #1E293B)와 확실히 다른 장소:
--     - 형태: 지름 116 원형 펄 바닥(반지름 58) + 12각 화이트 원주 외벽(높이 28) + 화이트 기둥 4 — 사각 박스가 아닌 원형 아트리움.
--     - 팔레트: 바닥 #E2E8F0(펄 그레이) · 외벽/기둥/리브 #F8FAFC(화이트) · 유리 스카이라이트 #BAE6FD(하늘빛) · 포인트 네온 #38BDF8/#22D3EE.
--       GRID의 다크 네이비(#0F172A · #1E293B · #1D4E73)는 구조 파트에 쓰지 않습니다.
--     - 천장: 지름 112 유리 스카이라이트(Glass · #BAE6FD · Transparency 0.45) + 화이트 구조 리브 6(3×3 격자).
--     - 조명: 어두운 실내(ClockTime 0) 폐기 → 한낮의 밝고 청량한 실내(Config.Lighting.Lobby: Brightness 2.8 · ClockTime 12 · Ambient {0.62,0.70,0.80}).
--   · 중앙 에너지 코어(0, 0, -170): 흰 원형 베이스(반지름 8 · 단단함) + 발광 디스크(CoreGlow · CoreLight PointLight 1개) +
--     2중 발광 기둥 + 기울어진 홀로그램 링 2 + 떠 있는 흰 간판 PULSE 로고(Surface="Pulse").
--   · 바닥 인레이: 동심원 링 3겹(가까이 #22D3EE · 중간 #38BDF8 · 멀리 #7DD3FC) + 코어에서 6방향으로 뻗는 청록/블루 발광 스트립(Decor_Spoke_*) +
--     각 터미널 앞 화살표(V자 두 막대 Decor_Arrow_*) + 남쪽 스폰 원판/림.
--   · 4모드 독립 홀로그램 키오스크: FFA(-38° · #38BDF8) · Duel(0° · #A78BFA · 흰 단상 위) · Duo(+38° · #34D399) · Practice(90° 동쪽 · #F59E0B 발광 아치 게이트).
--     모두 중심에서 반지름 38 발판(판정) + 반지름 44 키오스크(흰 받침 + 유리 같은 네온 홀로그램 패널 + 흰 캡 + 흰 안내판) — 벽 발판이 아닌 독립 구조물.
--     PointLight는 코어(CoreLight) 1개뿐이고, 터미널 강조는 네온 패널·발판 투명도로 합니다(MapService.setLobbyPortalSelected).
--   · 전시 구역(서쪽): 무기 3종(BLASTER · RAPID · CHARGER)을 흰 페데스탈 + 투명 유리 진열 케이스(Glass 후면·상단 Case 2개씩) 안에 전시,
--     이름표는 흰 간판. 캐릭터 전시는 흰 원형 스테이지 + 하늘빛 링 조명(Stage_Halo · Stage_HaloCore). 구매·스킨·가격·장착은 없습니다.
--   · 3D 현황판: 흰 프레임·받침 + 짙은 남색 화면(#0B1626, 글자 가독성용) — 실제 세션 데이터 유지.
--   · 단단한 파트(CanCollide=true): Floor · Wall 12 · Pillar 4 · CoreBase · Platform · Stage · Pedestal 3 = 23개.
--     나머지 91개 장식(네온·유리·전시 조형물·안내판)은 CanCollide=false · CanQuery=false · CanTouch=false · CastShadow=false.
--   · 파트 예산: 정확히 114파트 (단단함 23 / 장식 91) · MaxLobbyStageParts 130 이하.
local NEXUS_CENTER_X = 0
local NEXUS_CENTER_Z = -170
local NEXUS_RADIUS = 58 -- 원형 바닥 반지름(지름 116)
local NEXUS_WALL_SEGMENTS = 12 -- 원주 외벽 분할 수(12각형)
local NEXUS_WALL_RADIUS = 57.2 -- 외벽 중심선 반지름(안쪽 면 56.2)
local NEXUS_WALL_HEIGHT = 28
local NEXUS_PILLAR_RADIUS = 42
local NEXUS_PORTAL_RADIUS = 38 -- 터미널 발판(판정) 반지름
local NEXUS_KIOSK_OFFSET = 6 -- 발판에서 바깥(벽 쪽)으로 떨어진 키오스크 거리
local NEXUS_PORTAL_IDLE_TRANSPARENCY = 0.52
local NEXUS_PORTAL_SELECTED_TRANSPARENCY = 0.12
local NEXUS_PAD_IDLE_TRANSPARENCY = 0.34
local NEXUS_PAD_SELECTED_TRANSPARENCY = 0.08

local function nexusRound(value: number): number
	return math.floor(value * 1000 + 0.5) / 1000
end

-- 중심 기준 극좌표(각도: 북쪽(-Z)에서 시계 방향 +) → 월드 좌표
local function nexusPolar(radius: number, angleDeg: number, y: number): Vec3
	local rad = math.rad(angleDeg)
	return {
		X = nexusRound(NEXUS_CENTER_X + radius * math.sin(rad)),
		Y = y,
		Z = nexusRound(NEXUS_CENTER_Z - radius * math.cos(rad)),
	}
end

-- 각도 α 위치의 접선 방향(또는 안쪽을 향하는 +Z 면)을 가리키는 회전 Y(도) — -α를 [-180, 180]으로 정규화
local function nexusOutwardRotation(angleDeg: number): number
	local rot = -angleDeg
	while rot <= -180 do
		rot += 360
	end
	while rot > 180 do
		rot -= 360
	end
	return nexusRound(rot)
end

-- 각도 α 방향의 접선(t = (cos α, sin α))을 따라 offset만큼 옮긴 월드 좌표
local function nexusShiftTangent(pos: Vec3, angleDeg: number, offset: number, y: number): Vec3
	local rad = math.rad(angleDeg)
	return {
		X = nexusRound(pos.X + math.cos(rad) * offset),
		Y = y,
		Z = nexusRound(pos.Z + math.sin(rad) * offset),
	}
end

type NexusPortalDef = {
	ModeId: string,
	Title: string,
	Code: string,
	Tagline: string,
	Color: string,
	Angle: number, -- 중심에서 본 방위(북 = 0° · 시계 방향 +)
	TriggerRadius: number,
	PadY: number,
}

local NEXUS_PORTAL_DEFS: { NexusPortalDef } = {
	{ ModeId = "FFA", Title = "개인전", Code = "FFA", Tagline = "빠르게 전투를 시작하세요!", Color = "#38BDF8", Angle = -38, TriggerRadius = 4.0, PadY = 0 },
	{ ModeId = "Duel", Title = "1대1", Code = "DUEL", Tagline = "실력으로 승부하세요!", Color = "#A78BFA", Angle = 0, TriggerRadius = 3.4, PadY = 0.5 },
	{ ModeId = "Duo", Title = "2대2", Code = "DUO", Tagline = "팀원과 함께 승리를!", Color = "#34D399", Angle = 38, TriggerRadius = 4.0, PadY = 0 },
	{ ModeId = "Practice", Title = "연습장", Code = "PRACTICE", Tagline = "무기·이동 자유 연습", Color = "#F59E0B", Angle = 90, TriggerRadius = 3.8, PadY = 0 },
}

local nexusPortals: { LobbyPortalSpec } = {}
for _, def in NEXUS_PORTAL_DEFS do
	table.insert(nexusPortals, {
		ModeId = def.ModeId,
		Title = def.Title,
		Code = def.Code,
		Tagline = def.Tagline,
		Color = def.Color,
		PadPosition = nexusPolar(NEXUS_PORTAL_RADIUS, def.Angle, def.PadY),
		TriggerRadius = def.TriggerRadius,
		TriggerHeight = 6,
	})
end

local nexusParts: { LobbyStagePart } = {}

local function addNexusPart(spec: LobbyStagePart)
	table.insert(nexusParts, spec)
end

-- ── 1) 원형 아트리움 껍데기: 펄 원형 바닥 + 12각 화이트 외벽 + 유리 스카이라이트 + 화이트 리브 6 + 네온 트림 4 + 화이트 기둥 4 ──
addNexusPart({
	Name = "Hub_Floor",
	Role = "Floor",
	Shape = "Cylinder",
	Size = { X = 2, Y = NEXUS_RADIUS * 2, Z = NEXUS_RADIUS * 2 },
	Position = { X = NEXUS_CENTER_X, Y = -1, Z = NEXUS_CENTER_Z },
	Color = "#E2E8F0",
	Material = "SmoothPlastic",
})

for index = 1, NEXUS_WALL_SEGMENTS do
	local angle = (index - 1) * (360 / NEXUS_WALL_SEGMENTS)
	addNexusPart({
		Name = string.format("Hub_Wall_%02d", index),
		Role = "Wall",
		Shape = "Block",
		Size = { X = 31.6, Y = NEXUS_WALL_HEIGHT, Z = 2 },
		Position = nexusPolar(NEXUS_WALL_RADIUS, angle, NEXUS_WALL_HEIGHT / 2),
		Color = "#F8FAFC",
		Material = "SmoothPlastic",
		Rotation = { X = 0, Y = nexusOutwardRotation(angle), Z = 0 },
	})
end

addNexusPart({
	Name = "Nexus_Skylight",
	Role = "Skylight",
	Shape = "Cylinder",
	Size = { X = 0.8, Y = 112, Z = 112 },
	Position = { X = NEXUS_CENTER_X, Y = 29.4, Z = NEXUS_CENTER_Z },
	Color = "#BAE6FD",
	Material = "Glass",
	Transparency = 0.45,
})

addNexusPart({ Name = "Nexus_Rib_X_North", Role = "Ceiling", Shape = "Block", Size = { X = 98, Y = 0.8, Z = 1.2 }, Position = { X = 0, Y = 28.6, Z = -194 }, Color = "#F8FAFC", Material = "SmoothPlastic" })
addNexusPart({ Name = "Nexus_Rib_X_Mid", Role = "Ceiling", Shape = "Block", Size = { X = 110, Y = 0.8, Z = 1.2 }, Position = { X = 0, Y = 28.6, Z = -170 }, Color = "#F8FAFC", Material = "SmoothPlastic" })
addNexusPart({ Name = "Nexus_Rib_X_South", Role = "Ceiling", Shape = "Block", Size = { X = 98, Y = 0.8, Z = 1.2 }, Position = { X = 0, Y = 28.6, Z = -146 }, Color = "#F8FAFC", Material = "SmoothPlastic" })
addNexusPart({ Name = "Nexus_Rib_Z_West", Role = "Ceiling", Shape = "Block", Size = { X = 1.2, Y = 0.8, Z = 98 }, Position = { X = -24, Y = 28.6, Z = -170 }, Color = "#F8FAFC", Material = "SmoothPlastic" })
addNexusPart({ Name = "Nexus_Rib_Z_Mid", Role = "Ceiling", Shape = "Block", Size = { X = 1.2, Y = 0.8, Z = 110 }, Position = { X = 0, Y = 28.6, Z = -170 }, Color = "#F8FAFC", Material = "SmoothPlastic" })
addNexusPart({ Name = "Nexus_Rib_Z_East", Role = "Ceiling", Shape = "Block", Size = { X = 1.2, Y = 0.8, Z = 98 }, Position = { X = 24, Y = 28.6, Z = -170 }, Color = "#F8FAFC", Material = "SmoothPlastic" })

local NEXUS_TRIM_DEFS = {
	{ Name = "Nexus_Trim_NE", Angle = 45, Color = "#38BDF8" },
	{ Name = "Nexus_Trim_SE", Angle = 135, Color = "#22D3EE" },
	{ Name = "Nexus_Trim_SW", Angle = -135, Color = "#38BDF8" },
	{ Name = "Nexus_Trim_NW", Angle = -45, Color = "#22D3EE" },
}
for _, trim in NEXUS_TRIM_DEFS do
	addNexusPart({
		Name = trim.Name,
		Role = "Trim",
		Shape = "Block",
		Size = { X = 0.7, Y = 22, Z = 0.3 },
		Position = nexusPolar(NEXUS_WALL_RADIUS - 1.15, trim.Angle, 13.0),
		Color = trim.Color,
		Material = "Neon",
		Transparency = 0.15,
		Rotation = { X = 0, Y = nexusOutwardRotation(trim.Angle), Z = 0 },
	})
end

local NEXUS_PILLAR_ANGLES = { -64, 64, -116, 116 }
for index, angle in NEXUS_PILLAR_ANGLES do
	addNexusPart({
		Name = "Nexus_Pillar_" .. tostring(index),
		Role = "Pillar",
		Shape = "Block",
		Size = { X = 1.8, Y = NEXUS_WALL_HEIGHT, Z = 1.8 },
		Position = nexusPolar(NEXUS_PILLAR_RADIUS, angle, NEXUS_WALL_HEIGHT / 2),
		Color = "#F8FAFC",
		Material = "SmoothPlastic",
		Rotation = { X = 0, Y = nexusOutwardRotation(angle), Z = 0 },
	})
end

-- ── 2) 중앙 에너지 코어 + 떠 있는 PULSE 로고 ──
addNexusPart({ Name = "Core_Base", Role = "CoreBase", Shape = "Cylinder", Size = { X = 0.8, Y = 16, Z = 16 }, Position = { X = 0, Y = 0.4, Z = -170 }, Color = "#F8FAFC", Material = "Metal" })
addNexusPart({ Name = "Core_GlowBase", Role = "CoreGlow", Shape = "Cylinder", Size = { X = 0.12, Y = 13.6, Z = 13.6 }, Position = { X = 0, Y = 0.86, Z = -170 }, Color = "#22D3EE", Material = "Neon", Transparency = 0.3 })
addNexusPart({ Name = "Core_Column", Role = "Core", Shape = "Cylinder", Size = { X = 20, Y = 4.2, Z = 4.2 }, Position = { X = 0, Y = 11, Z = -170 }, Color = "#38BDF8", Material = "Neon", Transparency = 0.45 })
addNexusPart({ Name = "Core_InnerColumn", Role = "Core", Shape = "Cylinder", Size = { X = 21.5, Y = 2.2, Z = 2.2 }, Position = { X = 0, Y = 11.35, Z = -170 }, Color = "#67E8F9", Material = "Neon", Transparency = 0.05 })
addNexusPart({ Name = "Core_Ring_A", Role = "CoreRing", Shape = "Cylinder", Size = { X = 0.3, Y = 12, Z = 12 }, Position = { X = 0, Y = 8.6, Z = -170 }, Color = "#22D3EE", Material = "Neon", Transparency = 0.55, Rotation = { X = 18, Y = 0, Z = 12 } })
addNexusPart({ Name = "Core_Ring_B", Role = "CoreRing", Shape = "Cylinder", Size = { X = 0.3, Y = 15, Z = 15 }, Position = { X = 0, Y = 14.8, Z = -170 }, Color = "#38BDF8", Material = "Neon", Transparency = 0.6, Rotation = { X = -14, Y = 20, Z = -16 } })
addNexusPart({ Name = "Sign_Pulse", Role = "Sign", Shape = "Block", Size = { X = 20, Y = 4.6, Z = 0.7 }, Position = { X = 0, Y = 24.3, Z = -170 }, Color = "#F8FAFC", Material = "SmoothPlastic", Surface = "Pulse" })
addNexusPart({ Name = "Sign_PulseGlow", Role = "Sign", Shape = "Block", Size = { X = 16, Y = 0.4, Z = 0.3 }, Position = { X = 0, Y = 21.7, Z = -169.6 }, Color = "#22D3EE", Material = "Neon", Transparency = 0.1 })

-- ── 3) 바닥 동심원 인레이 3겹 (바깥 링 → 안쪽 링 순서로 높이를 올려 링 모양을 만듦: 발광 링 + 바닥색 덮개 원판) ──
addNexusPart({ Name = "Inlay_RingFar", Role = "Inlay", Shape = "Cylinder", Size = { X = 0.03, Y = 108, Z = 108 }, Position = { X = 0, Y = 0.035, Z = -170 }, Color = "#7DD3FC", Material = "Neon", Transparency = 0.45 })
addNexusPart({ Name = "Inlay_CoverFar", Role = "Inlay", Shape = "Cylinder", Size = { X = 0.03, Y = 102.4, Z = 102.4 }, Position = { X = 0, Y = 0.065, Z = -170 }, Color = "#E2E8F0", Material = "SmoothPlastic" })
addNexusPart({ Name = "Inlay_RingMid", Role = "Inlay", Shape = "Cylinder", Size = { X = 0.03, Y = 68, Z = 68 }, Position = { X = 0, Y = 0.095, Z = -170 }, Color = "#38BDF8", Material = "Neon", Transparency = 0.4 })
addNexusPart({ Name = "Inlay_CoverMid", Role = "Inlay", Shape = "Cylinder", Size = { X = 0.03, Y = 62.4, Z = 62.4 }, Position = { X = 0, Y = 0.125, Z = -170 }, Color = "#E2E8F0", Material = "SmoothPlastic" })
addNexusPart({ Name = "Inlay_RingNear", Role = "Inlay", Shape = "Cylinder", Size = { X = 0.03, Y = 26, Z = 26 }, Position = { X = 0, Y = 0.155, Z = -170 }, Color = "#22D3EE", Material = "Neon", Transparency = 0.35 })
addNexusPart({ Name = "Inlay_CoverNear", Role = "Inlay", Shape = "Cylinder", Size = { X = 0.03, Y = 20.4, Z = 20.4 }, Position = { X = 0, Y = 0.185, Z = -170 }, Color = "#E2E8F0", Material = "SmoothPlastic" })

-- ── 4) 코어에서 6방향(FFA · 1대1 · 2대2 · 연습장 · 전시 · 스폰)으로 뻗는 청록/블루 발광 스트립 ──
--   긴 축은 Z(Size.Z = 길이), 회전 Y = 180 - α 이면 +Z 축이 바깥(터미널) 방향을 가리킵니다.
local function addNexusSpoke(name: string, angleDeg: number, innerRadius: number, outerRadius: number, color: string)
	local midRadius = (innerRadius + outerRadius) / 2
	local length = outerRadius - innerRadius
	local rot = 180 - angleDeg
	while rot <= -180 do
		rot += 360
	end
	while rot > 180 do
		rot -= 360
	end
	addNexusPart({
		Name = name,
		Role = "Decor",
		Shape = "Block",
		Size = { X = 0.5, Y = 0.08, Z = nexusRound(length) },
		Position = nexusPolar(midRadius, angleDeg, 0.24),
		Color = color,
		Material = "Neon",
		Transparency = 0.25,
		Rotation = { X = 0, Y = nexusRound(rot), Z = 0 },
	})
end

addNexusSpoke("Decor_Spoke_FFA", -38, 13, 34, "#38BDF8")
addNexusSpoke("Decor_Spoke_Duel", 0, 13, 32.5, "#22D3EE")
addNexusSpoke("Decor_Spoke_Duo", 38, 13, 34, "#38BDF8")
addNexusSpoke("Decor_Spoke_Practice", 90, 13, 34, "#22D3EE")
addNexusSpoke("Decor_Spoke_Display", -90, 13, 29.5, "#38BDF8")
addNexusSpoke("Decor_Spoke_Spawn", 180, 13, 17.2, "#22D3EE")

-- 각 터미널 앞 이동 안내 화살표(V자 두 막대) — 터미널 방향(바깥)을 가리킵니다.
local function addNexusChevron(prefix: string, angleDeg: number, tipRadius: number)
	local tipX = NEXUS_CENTER_X + math.sin(math.rad(angleDeg)) * tipRadius
	local tipZ = NEXUS_CENTER_Z - math.cos(math.rad(angleDeg)) * tipRadius
	local legLength = 3.0
	local offsets = { 40, -40 }
	for index, offset in offsets do
		local legRad = math.rad(angleDeg + 180 + offset)
		local lx = math.sin(legRad)
		local lz = -math.cos(legRad)
		local rotY = math.deg(math.atan2(-lz, lx))
		addNexusPart({
			Name = prefix .. "_" .. tostring(index),
			Role = "Decor",
			Shape = "Block",
			Size = { X = legLength, Y = 0.06, Z = 0.5 },
			Position = {
				X = nexusRound(tipX + lx * legLength * 0.5),
				Y = 0.31,
				Z = nexusRound(tipZ + lz * legLength * 0.5),
			},
			Color = "#22D3EE",
			Material = "Neon",
			Transparency = 0.2,
			Rotation = { X = 0, Y = nexusRound(rotY), Z = 0 },
		})
	end
end

addNexusChevron("Decor_Arrow_FFA", -38, 32.6)
addNexusChevron("Decor_Arrow_Duel", 0, 31.4)
addNexusChevron("Decor_Arrow_Duo", 38, 32.6)
addNexusChevron("Decor_Arrow_Practice", 90, 32.6)

-- ── 5) 남쪽 스폰 공간: 펄 원판 + 청록 림 (중심 상대 Z = 26 → 월드 Z = -144) ──
addNexusPart({ Name = "Decor_SpawnRim", Role = "Decor", Shape = "Cylinder", Size = { X = 0.06, Y = 17.2, Z = 17.2 }, Position = { X = 0, Y = 0.14, Z = -144 }, Color = "#22D3EE", Material = "Neon", Transparency = 0.3 })
addNexusPart({ Name = "Inlay_SpawnPad", Role = "Inlay", Shape = "Cylinder", Size = { X = 0.06, Y = 15.2, Z = 15.2 }, Position = { X = 0, Y = 0.18, Z = -144 }, Color = "#F8FAFC", Material = "SmoothPlastic" })

-- ── 6) 4모드 독립 홀로그램 키오스크: 발판(PortalPad) + 발광 패널(PortalGlow) + 흰 구조물(Portal) + 안내판(PortalSign) ──
for _, def in NEXUS_PORTAL_DEFS do
	local angle = def.Angle
	local rotY = nexusOutwardRotation(angle)
	local kiosk = nexusPolar(NEXUS_PORTAL_RADIUS + NEXUS_KIOSK_OFFSET, angle, 0)
	local pad = nexusPolar(NEXUS_PORTAL_RADIUS, angle, def.PadY)
	local padDiameter = nexusRound(def.TriggerRadius * 2)
	addNexusPart({
		Name = "PortalPad_" .. def.ModeId,
		Role = "PortalPad",
		Shape = "Cylinder",
		Size = { X = 0.16, Y = padDiameter, Z = padDiameter },
		Position = { X = pad.X, Y = nexusRound(def.PadY + 0.09), Z = pad.Z },
		Color = def.Color,
		Material = "Neon",
		Transparency = NEXUS_PAD_IDLE_TRANSPARENCY,
		PortalMode = def.ModeId,
	})
	if def.ModeId == "Practice" then
		-- 연습장 입구: 원형 아트리움 동쪽(90°)의 발광 아치 게이트 (흰 기둥 2 + 상단보 + 주황 발광문 + 안내판)
		addNexusPart({ Name = "Portal_Practice_PostA", Role = "Portal", Shape = "Block", Size = { X = 0.9, Y = 8.6, Z = 0.9 }, Position = nexusShiftTangent(kiosk, angle, 4.7, 4.3), Color = "#F8FAFC", Material = "SmoothPlastic", Rotation = { X = 0, Y = rotY, Z = 0 } })
		addNexusPart({ Name = "Portal_Practice_PostB", Role = "Portal", Shape = "Block", Size = { X = 0.9, Y = 8.6, Z = 0.9 }, Position = nexusShiftTangent(kiosk, angle, -4.7, 4.3), Color = "#F8FAFC", Material = "SmoothPlastic", Rotation = { X = 0, Y = rotY, Z = 0 } })
		addNexusPart({ Name = "Portal_Practice_Top", Role = "Portal", Shape = "Block", Size = { X = 10.3, Y = 0.9, Z = 1.0 }, Position = { X = kiosk.X, Y = 8.75, Z = kiosk.Z }, Color = "#E2E8F0", Material = "Metal", Rotation = { X = 0, Y = rotY, Z = 0 } })
		addNexusPart({ Name = "PortalGlow_Practice", Role = "PortalGlow", Shape = "Block", Size = { X = 8.2, Y = 6.4, Z = 0.3 }, Position = { X = kiosk.X, Y = 4.35, Z = kiosk.Z }, Color = def.Color, Material = "Neon", Transparency = NEXUS_PORTAL_IDLE_TRANSPARENCY, Rotation = { X = 0, Y = rotY, Z = 0 }, PortalMode = def.ModeId })
		addNexusPart({ Name = "PortalSign_Practice", Role = "PortalSign", Shape = "Block", Size = { X = 8.8, Y = 2.3, Z = 0.3 }, Position = { X = kiosk.X, Y = 10.8, Z = kiosk.Z }, Color = "#F8FAFC", Material = "SmoothPlastic", Rotation = { X = 0, Y = rotY, Z = 0 }, PortalMode = def.ModeId, Surface = "PortalSign" })
	else
		-- 독립 홀로그램 키오스크: 흰 받침 + 네온 홀로그램 패널 + 흰 캡 + 머리 위 흰 안내판
		addNexusPart({ Name = "Portal_" .. def.ModeId .. "_Base", Role = "Portal", Shape = "Block", Size = { X = 9.8, Y = 1.0, Z = 1.8 }, Position = { X = kiosk.X, Y = 0.5, Z = kiosk.Z }, Color = "#F8FAFC", Material = "SmoothPlastic", Rotation = { X = 0, Y = rotY, Z = 0 } })
		addNexusPart({ Name = "PortalGlow_" .. def.ModeId, Role = "PortalGlow", Shape = "Block", Size = { X = 8.4, Y = 6.0, Z = 0.3 }, Position = { X = kiosk.X, Y = 4.1, Z = kiosk.Z }, Color = def.Color, Material = "Neon", Transparency = NEXUS_PORTAL_IDLE_TRANSPARENCY, Rotation = { X = 0, Y = rotY, Z = 0 }, PortalMode = def.ModeId })
		addNexusPart({ Name = "Portal_" .. def.ModeId .. "_Cap", Role = "Portal", Shape = "Block", Size = { X = 9.8, Y = 0.7, Z = 1.4 }, Position = { X = kiosk.X, Y = 7.5, Z = kiosk.Z }, Color = "#E2E8F0", Material = "Metal", Rotation = { X = 0, Y = rotY, Z = 0 } })
		addNexusPart({ Name = "PortalSign_" .. def.ModeId, Role = "PortalSign", Shape = "Block", Size = { X = 8.8, Y = 2.3, Z = 0.3 }, Position = { X = kiosk.X, Y = 9.9, Z = kiosk.Z }, Color = "#F8FAFC", Material = "SmoothPlastic", Rotation = { X = 0, Y = rotY, Z = 0 }, PortalMode = def.ModeId, Surface = "PortalSign" })
	end
end

-- 1대1 단상 (윗면 Y = 0.5 — Duel 발판이 그 위에 있음)
addNexusPart({ Name = "Terminal_Duel_Platform", Role = "Platform", Shape = "Cylinder", Size = { X = 0.5, Y = 10, Z = 10 }, Position = { X = 0, Y = 0.25, Z = -208 }, Color = "#F8FAFC", Material = "Metal" })

-- ── 7) 전시 구역(서쪽): 무기 3종 = 흰 페데스탈 + 투명 유리 진열 케이스(후면·상단 Glass) + 조형물 + 흰 이름표 (구매·스킨·가격·장착 없음) ──
addNexusPart({ Name = "Pedestal_BLASTER", Role = "Pedestal", Shape = "Cylinder", Size = { X = 1.2, Y = 3, Z = 3 }, Position = { X = -44, Y = 0.6, Z = -194 }, Color = "#F8FAFC", Material = "Metal" })
addNexusPart({ Name = "PedestalGlow_BLASTER", Role = "PedestalGlow", Shape = "Cylinder", Size = { X = 0.08, Y = 3.5, Z = 3.5 }, Position = { X = -44, Y = 1.24, Z = -194 }, Color = "#22D3EE", Material = "Neon", Transparency = 0.25, WeaponId = "BLASTER" })
addNexusPart({ Name = "Case_BLASTER_Back", Role = "Case", Shape = "Block", Size = { X = 0.15, Y = 5.2, Z = 5.0 }, Position = { X = -45.95, Y = 3.8, Z = -194 }, Color = "#BAE6FD", Material = "Glass", Transparency = 0.6, WeaponId = "BLASTER" })
addNexusPart({ Name = "Case_BLASTER_Top", Role = "Case", Shape = "Block", Size = { X = 3.95, Y = 0.15, Z = 5.0 }, Position = { X = -44, Y = 6.48, Z = -194 }, Color = "#BAE6FD", Material = "Glass", Transparency = 0.6, WeaponId = "BLASTER" })
addNexusPart({ Name = "Weapon_BLASTER_Body", Role = "Weapon", Shape = "Block", Size = { X = 0.7, Y = 0.9, Z = 2.2 }, Position = { X = -44, Y = 2.7, Z = -194 }, Color = "#22D3EE", Material = "SmoothPlastic", WeaponId = "BLASTER" })
addNexusPart({ Name = "Weapon_BLASTER_Barrel", Role = "Weapon", Shape = "Block", Size = { X = 0.35, Y = 0.35, Z = 1.4 }, Position = { X = -44, Y = 2.85, Z = -195.6 }, Color = "#38BDF8", Material = "SmoothPlastic", WeaponId = "BLASTER" })
addNexusPart({ Name = "Weapon_BLASTER_Grip", Role = "Weapon", Shape = "Block", Size = { X = 0.5, Y = 1.1, Z = 0.6 }, Position = { X = -44, Y = 1.95, Z = -193.3 }, Color = "#0EA5E9", Material = "SmoothPlastic", WeaponId = "BLASTER" })
addNexusPart({ Name = "WeaponSign_BLASTER", Role = "WeaponSign", Shape = "Block", Size = { X = 4.2, Y = 1.4, Z = 0.2 }, Position = { X = -41.9, Y = 0.9, Z = -194 }, Color = "#F8FAFC", Material = "SmoothPlastic", Rotation = { X = 0, Y = 90, Z = 0 }, Surface = "Label", WeaponId = "BLASTER", Label = "BLASTER", Sublabel = "블래스터 · 균형형", AccentColor = "#22D3EE" })

addNexusPart({ Name = "Pedestal_RAPID", Role = "Pedestal", Shape = "Cylinder", Size = { X = 1.2, Y = 3, Z = 3 }, Position = { X = -44, Y = 0.6, Z = -170 }, Color = "#F8FAFC", Material = "Metal" })
addNexusPart({ Name = "PedestalGlow_RAPID", Role = "PedestalGlow", Shape = "Cylinder", Size = { X = 0.08, Y = 3.5, Z = 3.5 }, Position = { X = -44, Y = 1.24, Z = -170 }, Color = "#38BDF8", Material = "Neon", Transparency = 0.25, WeaponId = "RAPID" })
addNexusPart({ Name = "Case_RAPID_Back", Role = "Case", Shape = "Block", Size = { X = 0.15, Y = 5.2, Z = 5.0 }, Position = { X = -45.95, Y = 3.8, Z = -170 }, Color = "#BAE6FD", Material = "Glass", Transparency = 0.6, WeaponId = "RAPID" })
addNexusPart({ Name = "Case_RAPID_Top", Role = "Case", Shape = "Block", Size = { X = 3.95, Y = 0.15, Z = 5.0 }, Position = { X = -44, Y = 6.48, Z = -170 }, Color = "#BAE6FD", Material = "Glass", Transparency = 0.6, WeaponId = "RAPID" })
addNexusPart({ Name = "Weapon_RAPID_Body", Role = "Weapon", Shape = "Block", Size = { X = 0.7, Y = 0.8, Z = 1.9 }, Position = { X = -44, Y = 2.7, Z = -170 }, Color = "#38BDF8", Material = "SmoothPlastic", WeaponId = "RAPID" })
addNexusPart({ Name = "Weapon_RAPID_BarrelTop", Role = "Weapon", Shape = "Block", Size = { X = 0.3, Y = 0.3, Z = 1.4 }, Position = { X = -44, Y = 2.95, Z = -171.4 }, Color = "#F8FAFC", Material = "SmoothPlastic", WeaponId = "RAPID" })
addNexusPart({ Name = "Weapon_RAPID_BarrelBottom", Role = "Weapon", Shape = "Block", Size = { X = 0.3, Y = 0.3, Z = 1.4 }, Position = { X = -44, Y = 2.55, Z = -171.4 }, Color = "#E2E8F0", Material = "SmoothPlastic", WeaponId = "RAPID" })
addNexusPart({ Name = "Weapon_RAPID_Grip", Role = "Weapon", Shape = "Block", Size = { X = 0.5, Y = 1.0, Z = 0.5 }, Position = { X = -44, Y = 2.0, Z = -169.4 }, Color = "#F8FAFC", Material = "SmoothPlastic", WeaponId = "RAPID" })
addNexusPart({ Name = "WeaponSign_RAPID", Role = "WeaponSign", Shape = "Block", Size = { X = 4.2, Y = 1.4, Z = 0.2 }, Position = { X = -41.9, Y = 0.9, Z = -170 }, Color = "#F8FAFC", Material = "SmoothPlastic", Rotation = { X = 0, Y = 90, Z = 0 }, Surface = "Label", WeaponId = "RAPID", Label = "RAPID", Sublabel = "래피드 · 근접 연사형", AccentColor = "#38BDF8" })

addNexusPart({ Name = "Pedestal_CHARGER", Role = "Pedestal", Shape = "Cylinder", Size = { X = 1.2, Y = 3, Z = 3 }, Position = { X = -44, Y = 0.6, Z = -146 }, Color = "#F8FAFC", Material = "Metal" })
addNexusPart({ Name = "PedestalGlow_CHARGER", Role = "PedestalGlow", Shape = "Cylinder", Size = { X = 0.08, Y = 3.5, Z = 3.5 }, Position = { X = -44, Y = 1.24, Z = -146 }, Color = "#A78BFA", Material = "Neon", Transparency = 0.25, WeaponId = "CHARGER" })
addNexusPart({ Name = "Case_CHARGER_Back", Role = "Case", Shape = "Block", Size = { X = 0.15, Y = 5.2, Z = 5.0 }, Position = { X = -45.95, Y = 3.8, Z = -146 }, Color = "#BAE6FD", Material = "Glass", Transparency = 0.6, WeaponId = "CHARGER" })
addNexusPart({ Name = "Case_CHARGER_Top", Role = "Case", Shape = "Block", Size = { X = 3.95, Y = 0.15, Z = 5.0 }, Position = { X = -44, Y = 6.48, Z = -146 }, Color = "#BAE6FD", Material = "Glass", Transparency = 0.6, WeaponId = "CHARGER" })
addNexusPart({ Name = "Weapon_CHARGER_Body", Role = "Weapon", Shape = "Block", Size = { X = 0.6, Y = 0.8, Z = 2.2 }, Position = { X = -44, Y = 2.7, Z = -146 }, Color = "#A78BFA", Material = "SmoothPlastic", WeaponId = "CHARGER" })
addNexusPart({ Name = "Weapon_CHARGER_Barrel", Role = "Weapon", Shape = "Block", Size = { X = 0.3, Y = 0.3, Z = 2.0 }, Position = { X = -44, Y = 2.8, Z = -147.3 }, Color = "#22D3EE", Material = "Neon", WeaponId = "CHARGER" })
addNexusPart({ Name = "Weapon_CHARGER_Scope", Role = "Weapon", Shape = "Block", Size = { X = 0.35, Y = 0.35, Z = 1.2 }, Position = { X = -44, Y = 3.4, Z = -145.8 }, Color = "#C4B5FD", Material = "SmoothPlastic", WeaponId = "CHARGER" })
addNexusPart({ Name = "Weapon_CHARGER_Grip", Role = "Weapon", Shape = "Block", Size = { X = 0.5, Y = 1.1, Z = 0.5 }, Position = { X = -44, Y = 1.95, Z = -145.3 }, Color = "#22D3EE", Material = "SmoothPlastic", WeaponId = "CHARGER" })
addNexusPart({ Name = "WeaponSign_CHARGER", Role = "WeaponSign", Shape = "Block", Size = { X = 4.2, Y = 1.4, Z = 0.2 }, Position = { X = -41.9, Y = 0.9, Z = -146 }, Color = "#F8FAFC", Material = "SmoothPlastic", Rotation = { X = 0, Y = 90, Z = 0 }, Surface = "Label", WeaponId = "CHARGER", Label = "CHARGER", Sublabel = "차저 · 고위력 저격형", AccentColor = "#A78BFA" })

-- ── 8) 캐릭터 전시: 흰 원형 스테이지 + 하늘빛 링 조명(할로) + 흰 이름표 ──
addNexusPart({ Name = "Stage_Platform", Role = "Stage", Shape = "Cylinder", Size = { X = 0.5, Y = 8, Z = 8 }, Position = { X = -34, Y = 0.25, Z = -170 }, Color = "#F8FAFC", Material = "Metal" })
addNexusPart({ Name = "Stage_GlowRim", Role = "StageFrame", Shape = "Cylinder", Size = { X = 0.08, Y = 9.4, Z = 9.4 }, Position = { X = -34, Y = 0.55, Z = -170 }, Color = "#38BDF8", Material = "Neon", Transparency = 0.3 })
addNexusPart({ Name = "Stage_Halo", Role = "StageFrame", Shape = "Cylinder", Size = { X = 0.2, Y = 11, Z = 11 }, Position = { X = -39.4, Y = 5.6, Z = -170 }, Color = "#38BDF8", Material = "Neon", Transparency = 0.4, Rotation = { X = 0, Y = 0, Z = -90 } })
addNexusPart({ Name = "Stage_HaloCore", Role = "StageFrame", Shape = "Cylinder", Size = { X = 0.15, Y = 9.4, Z = 9.4 }, Position = { X = -39.25, Y = 5.6, Z = -170 }, Color = "#F0F9FF", Material = "SmoothPlastic", Rotation = { X = 0, Y = 0, Z = -90 } })
addNexusPart({ Name = "Stage_Sign", Role = "StageFrame", Shape = "Block", Size = { X = 6.4, Y = 1.9, Z = 0.2 }, Position = { X = -38.85, Y = 10.9, Z = -170 }, Color = "#F8FAFC", Material = "SmoothPlastic", Rotation = { X = 0, Y = 90, Z = 0 }, Surface = "Label", Label = "캐릭터 전시", Sublabel = "링 조명 스테이지", AccentColor = "#38BDF8" })

-- ── 9) 3D 현황판(남동쪽 · 스폰을 바라보는 -108° 회전): 흰 프레임·받침 + 짙은 남색 화면(글자 가독성용 · 데이터는 LobbyController가 기록) ──
addNexusPart({ Name = "LobbyBoard_Stand", Role = "Board", Shape = "Block", Size = { X = 11.5, Y = 1.0, Z = 1.8 }, Position = { X = 34.24, Y = 0.5, Z = -138.88 }, Color = "#E2E8F0", Material = "Metal", Rotation = { X = 0, Y = -108, Z = 0 } })
addNexusPart({ Name = "LobbyBoard_Frame", Role = "Board", Shape = "Block", Size = { X = 14.6, Y = 10.6, Z = 0.5 }, Position = { X = 34.24, Y = 6.4, Z = -138.88 }, Color = "#F8FAFC", Material = "SmoothPlastic", Rotation = { X = 0, Y = -108, Z = 0 } })
addNexusPart({ Name = "LobbyBoard_Screen", Role = "Board", Shape = "Block", Size = { X = 13.6, Y = 9.6, Z = 0.2 }, Position = { X = 34.03, Y = 6.4, Z = -138.95 }, Color = "#0B1626", Material = "SmoothPlastic", Rotation = { X = 0, Y = -108, Z = 0 }, Surface = "Board" })

local Lobby: LobbyConfig = {
	Center = { X = NEXUS_CENTER_X, Y = 0, Z = NEXUS_CENTER_Z },
	Size = { X = 120, Y = 30, Z = 120 },
	AtriumRadius = NEXUS_RADIUS,
	AtriumSegments = NEXUS_WALL_SEGMENTS,
	AtriumWallHeight = NEXUS_WALL_HEIGHT,
	-- 스폰 자리 8곳 (아트리움 중심 기준 상대 X/Z → 월드 Z = -170 + Z · Y = Center.Y + 4) — 남쪽 스폰 원판 안
	Spots = {
		{ X = 0, Z = 26 },
		{ X = -4, Z = 26 },
		{ X = 4, Z = 26 },
		{ X = -7, Z = 23.5 },
		{ X = 7, Z = 23.5 },
		{ X = -3, Z = 29 },
		{ X = 3, Z = 29 },
		{ X = 0, Z = 30.5 },
	},
	MaxStageParts = 130,
	MaxLobbyStageParts = 130,
	LightColor = "#22D3EE",
	MaxPlayersDisplayed = 8,
	PortalTriggerInterval = 0.2,
	PortalSelectCooldown = 1.0,
	PortalIdleTransparency = NEXUS_PORTAL_IDLE_TRANSPARENCY,
	PortalSelectedTransparency = NEXUS_PORTAL_SELECTED_TRANSPARENCY,
	PadIdleTransparency = NEXUS_PAD_IDLE_TRANSPARENCY,
	PadSelectedTransparency = NEXUS_PAD_SELECTED_TRANSPARENCY,
	CoreLightColor = "#22D3EE",
	CoreLightRange = 44,
	CoreLightBrightness = 2.4,
	SignTextColor = "#0369A1",
	SignStrokeColor = "#38BDF8",
	BoardTopCount = 5,
	BoardTitle = "대기 현황",
	BoardEmptyWaitingText = "대기 중인 플레이어 없음",
	BoardEmptyRecordsText = "경기 기록 없음",
	SignTitle = "PULSE",
	PlayButtonText = "PLAY",
	CancelButtonText = "참여 취소",
	WeaponDisplay = {
		{ WeaponId = "BLASTER", AccentColor = "#22D3EE" },
		{ WeaponId = "RAPID", AccentColor = "#38BDF8" },
		{ WeaponId = "CHARGER", AccentColor = "#A78BFA" },
	},
	Portals = nexusPortals,
	StageParts = nexusParts,
}

Config.Lobby = Lobby
Config.LobbyStageRoles = {
	"Floor",
	"Wall",
	"Skylight",
	"Ceiling",
	"Trim",
	"Pillar",
	"CoreBase",
	"CoreGlow",
	"Core",
	"CoreRing",
	"Sign",
	"Portal",
	"PortalGlow",
	"PortalPad",
	"PortalSign",
	"Platform",
	"Stage",
	"StageFrame",
	"Pedestal",
	"PedestalGlow",
	"Case",
	"Weapon",
	"WeaponSign",
	"Board",
	"Inlay",
	"Decor",
}
Config.LobbySolidRoles = { "Floor", "Wall", "Pillar", "CoreBase", "Platform", "Stage", "Pedestal" }
Config.LobbyStageShapes = { "Block", "Cylinder" }

-- ────────────────────────────────────────────────────────────────
-- 5-3. 6단계 수정(v0.6.4): 로비 조명 프리셋 (PULSE NEXUS 한낮의 밝은 아트리움 ↔ 기존 GRID 아레나 조명)
--   · MapService.setLobbyLighting(lobbyVisible)가 로비 상태면 Lobby, 매치(GRID)면 Match 값을 Lighting에 적용합니다.
--   · 색은 { R, G, B } 0~1 숫자 표이며, Roblox Color3·Atmosphere 인스턴스는 MapService가 만듭니다.
--   · Match 값은 default.project.json의 기존 Lighting 값(Brightness 2 · Ambient 0.35/0.39/0.47 ·
--     OutdoorAmbient 0.5/0.55/0.62)을 그대로 옮겨 둔 것입니다.
-- ────────────────────────────────────────────────────────────────

type LightingPreset = {
	Brightness: number,
	ClockTime: number,
	Ambient: { number },
	OutdoorAmbient: { number },
	FogColor: { number },
	FogStart: number,
	FogEnd: number,
	GlobalShadows: boolean,
	EnvironmentDiffuseScale: number,
	EnvironmentSpecularScale: number,
}

type AtmosphereSpec = {
	Density: number,
	Offset: number,
	Color: { number },
	Decay: { number },
	Glare: number,
	Haze: number,
}

type LightingConfig = {
	Lobby: LightingPreset,
	Match: LightingPreset,
	LobbyAtmosphere: AtmosphereSpec,
}

local Lighting: LightingConfig = {
	-- 6.4 PULSE NEXUS 밝은 아트리움: 어두운 실내(ClockTime 0)를 버리고 한낮의 밝고 청량한 실내 조명.
	--   · GRID의 매치 프리셋(회색 낮 조명 Brightness 2 · Ambient 0.35/0.39/0.47)보다 밝고 푸른 하늘빛이며,
	--     안개는 하늘색이지만 FogEnd 100000으로 사실상 없습니다. 매치(GRID) 프리셋 값은 그대로 둡니다.
	Lobby = {
		Brightness = 2.8,
		ClockTime = 12,
		Ambient = { 0.62, 0.70, 0.80 },
		OutdoorAmbient = { 0.70, 0.78, 0.88 },
		FogColor = { 0.72, 0.86, 0.96 },
		FogStart = 0,
		FogEnd = 100000,
		GlobalShadows = true,
		EnvironmentDiffuseScale = 0.5,
		EnvironmentSpecularScale = 0.45,
	},
	-- 기존 GRID 아레나 조명 (default.project.json 값 유지)
	Match = {
		Brightness = 2,
		ClockTime = 14,
		Ambient = { 0.35, 0.39, 0.47 },
		OutdoorAmbient = { 0.5, 0.55, 0.62 },
		FogColor = { 0.72, 0.76, 0.84 },
		FogStart = 0,
		FogEnd = 100000,
		GlobalShadows = true,
		EnvironmentDiffuseScale = 0,
		EnvironmentSpecularScale = 0,
	},
	-- 로비에서만 켜는 아주 옅고 맑은 하늘빛 안개(Atmosphere) — 매치 중에는 제거합니다.
	LobbyAtmosphere = {
		Density = 0.05,
		Offset = 0.25,
		Color = { 0.72, 0.86, 1.0 },
		Decay = { 0.35, 0.5, 0.68 },
		Glare = 0.0,
		Haze = 0.4,
	},
}

Config.Lighting = Lighting

-- ────────────────────────────────────────────────────────────────
-- 5-4. 6단계 수정(v0.6.2): 로비 광장 조회 도우미 (순수 계산 — Roblox 인스턴스 없음)
-- ────────────────────────────────────────────────────────────────

-- 모드 id로 로비 포탈 설정을 찾습니다(없으면 nil).
function Config.getLobbyPortal(modeId: string): LobbyPortalSpec?
	for _, portal in Config.Lobby.Portals do
		if portal.ModeId == modeId then
			return portal
		end
	end
	return nil
end

-- 월드 좌표가 어느 포탈 발판(반경 안 + 높이 범위) 안이면 그 모드 id를, 아니면 nil을 돌려줍니다.
-- 포탈 진입은 "모드 선택"에만 쓰입니다(매치 자동 시작 아님).
function Config.findLobbyPortal(x: number, y: number, z: number): string?
	if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then
		return nil
	end
	if x ~= x or y ~= y or z ~= z then
		return nil
	end
	for _, portal in Config.Lobby.Portals do
		local dx = x - portal.PadPosition.X
		local dz = z - portal.PadPosition.Z
		if (dx * dx + dz * dz) <= (portal.TriggerRadius * portal.TriggerRadius) then
			local bottom = portal.PadPosition.Y - 1.5
			local top = portal.PadPosition.Y + portal.TriggerHeight
			if y >= bottom and y <= top then
				return portal.ModeId
			end
		end
	end
	return nil
end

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
	-- 6단계 수정(v0.6.2): 광장형 로비 오버레이(슬림 아이콘 열 · 상태 카드 · 게임 시작 버튼 · 전적 팝업)
	LobbyRailColor: string,
	LobbyRailTextColor: string,
	LobbyStatusCardColor: string,
	LobbyPlayButtonColor: string,
	LobbyPlayButtonTextColor: string,
	LobbyCancelColor: string,
	LobbyBoardHeaderColor: string,
	LobbyIconButtonWidth: number,
	LobbyIconButtonHeight: number,
	LobbyIconGap: number,
	LobbyStatusCardWidth: number,
	LobbyStatusCardHeight: number,
	LobbyPlayButtonWidth: number,
	LobbyPlayButtonHeight: number,
	LobbyRecordsWidth: number,
	LobbyRecordsHeight: number,
	-- 6단계 수정(v0.6.3): 실내 네온 허브 로비 — 파랑/청록 네온 테두리 다크 글래스 · PLAY 그라데이션 · 달리기 토글
	LobbyNeonStrokeColor: string,
	LobbyNeonStrokeSecondaryColor: string,
	LobbyLogoColor: string,
	LobbyPlayButtonColor2: string,
	LobbySprintButtonColor: string,
	LobbySprintActiveColor: string,
	LobbyLogoWidth: number,
	LobbyLogoHeight: number,
	LobbySprintButtonWidth: number,
	LobbySprintButtonHeight: number,
	-- 6단계 수정(v0.6.4): 밝은 아트리움의 3D 간판·이름표(흰 바탕 + 짙은 글씨)
	LobbySignTextColor: string,
	LobbySignSubTextColor: string,
	LobbyLabelBackdropColor: string,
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
	LobbySelectedColor = "#38BDF8", -- 선택된 모드 강조(네온 블루)
	LobbyPanelColor = "#0F172A", -- 로비/결과 패널 바탕
	ResultWinColor = "#34D399", -- 결과: 승리 (확인색과 같은 계열)
	ResultLoseColor = "#F43F5E", -- 결과: 패배
	ResultDrawColor = "#F59E0B", -- 결과: 무승부
	ResultRowHeight = 22, -- 결과 점수표 한 줄 높이(px)
	-- 6단계: HUD 요소 폭 조정 (에너지 바·무기 칩과 겹치지 않게)
	KillFeedWidth = 220, -- 킬 피드 한 줄 너비(px) — 무기 칩 아래·에너지 바 오른쪽과 겹치지 않음
	StatusWidth = 260, -- 하단 중앙 상태 문구 너비(px) — 모바일 공격 버튼과 겹치지 않음
	NoticeWidth = 420, -- 알림 문구 너비(px)

	-- 6단계 수정(v0.6.3): 실내 네온 허브 로비 오버레이 — 파랑/청록 네온 테두리 다크 글래스
	LobbyRailColor = "#0B1626", -- 왼쪽 아이콘 열 버튼 바탕(다크 글래스)
	LobbyRailTextColor = "#E0F2FE", -- 아이콘 열 글자
	LobbyStatusCardColor = "#0B1626", -- 좌하단 상태/알림 카드 바탕(다크 글래스)
	LobbyPlayButtonColor = "#22D3EE", -- 우하단 PLAY 버튼 그라데이션 시작(시안)
	LobbyPlayButtonColor2 = "#3B82F6", -- 우하단 PLAY 버튼 그라데이션 끝(블루)
	LobbyPlayButtonTextColor = "#0B1220", -- PLAY 글자(짙은 남색)
	LobbyCancelColor = "#DC2626", -- 참여 중일 때 참여 취소 버튼(빨강)
	LobbyBoardHeaderColor = "#FDE047", -- 3D 현황판 헤더(노란 왕관 헤더)
	LobbyNeonStrokeColor = "#22D3EE", -- 다크 글래스 네온 테두리(청록)
	LobbyNeonStrokeSecondaryColor = "#38BDF8", -- 보조 네온 테두리(파랑)
	LobbyLogoColor = "#38BDF8", -- 상단 왼쪽 PULSE 로고 배지 색
	LobbySprintButtonColor = "#1E293B", -- 모바일 달리기 토글 버튼 바탕
	LobbySprintActiveColor = "#22D3EE", -- 달리기 켜짐 강조 색
	LobbyLogoWidth = 116,
	LobbyLogoHeight = 36,
	LobbySprintButtonWidth = 72,
	LobbySprintButtonHeight = 44,
	LobbyIconButtonWidth = 78,
	LobbyIconButtonHeight = 42,
	LobbyIconGap = 6,
	LobbyStatusCardWidth = 236,
	LobbyStatusCardHeight = 72,
	LobbyPlayButtonWidth = 150, -- 667×375에서도 로비 점프 버튼과 겹치지 않는 폭
	LobbyPlayButtonHeight = 54,
	LobbyRecordsWidth = 380,
	LobbyRecordsHeight = 250,
	-- 6단계 수정(v0.6.4): 밝은 아트리움 3D 간판·이름표 — 흰 펄 바탕 + 짙은 글씨(밝은 바닥 위 가독성)
	LobbySignTextColor = "#0B1220", -- 3D 간판·이름표 큰 글씨(짙은 남색)
	LobbySignSubTextColor = "#334155", -- 3D 간판·이름표 작은 설명(짙은 슬레이트)
	LobbyLabelBackdropColor = "#F8FAFC", -- 3D 이름표 바탕(흰 펄)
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
	CombatEnabled: boolean, -- 대시·실드·공격·무기 교체 요청 허용
	SprintEnabled: boolean, -- 6.3: 달리기(걷기 16 ↔ 달리기 22) 입력 허용 — 로비 자유 이동에서도 켜짐
	CameraFollow: boolean, -- 항상 플레이어 캐릭터 추적
}

-- 매치 단계(Phase)별로 로비/HUD/입력을 어떻게 전환할지 정하는 순수 함수입니다.
--   · Idle·Waiting·Returning : 로비 화면 + 자유 이동 + 달리기(전투 입력은 숨김·차단)
--   · Starting·Countdown     : HUD·터치 컨트롤 표시, 이동·전투·달리기 입력 잠금(서버 이동 고정과 함께)
--   · InProgress              : HUD + 이동·달리기·전투 입력 모두 허용
--   · Ended·Result            : 결과 화면, 입력 차단
function Config.getPhaseUiPolicy(phase: string): PhaseUiPolicy
	if phase == "Idle" or phase == "Waiting" or phase == "Returning" then
		return {
			LobbyVisible = true,
			HudVisible = false,
			InputVisible = true,
			MovementEnabled = true,
			CombatEnabled = false,
			SprintEnabled = true,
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
			SprintEnabled = false,
			CameraFollow = true,
		}
	elseif phase == "InProgress" then
		return {
			LobbyVisible = false,
			HudVisible = true,
			InputVisible = true,
			MovementEnabled = true,
			CombatEnabled = true,
			SprintEnabled = true,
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
		SprintEnabled = false,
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

type LobbyLayoutRect = {
	ScaleX: number, -- UDim2.Position.X.Scale
	OffsetX: number, -- UDim2.Position.X.Offset (UIScale 적용 전 기준 px)
	ScaleY: number,
	OffsetY: number,
	AnchorX: number, -- AnchorPoint.X
	AnchorY: number,
	Width: number, -- Size.X.Offset
	Height: number, -- Size.Y.Offset
}

type LobbyLayout = {
	Scale: number,
	Portrait: boolean, -- 세로 화면 여부 (W < H)
	LogoBadge: LobbyLayoutRect, -- 6.3: 상단 왼쪽 PULSE 로고 배지
	LeftRail: LobbyLayoutRect, -- 왼쪽 세로 슬림 아이콘 열 (연습장 · 전적 · 사운드)
	StatusCard: LobbyLayoutRect, -- 좌하단 상태/알림 카드 (선택 모드 · 대기 인원 · 카운트다운)
	PlayButton: LobbyLayoutRect, -- 우하단 PLAY / 참여 취소 버튼
	SprintButton: LobbyLayoutRect, -- 6.3: 모바일 달리기 토글 버튼 (조이스틱·점프·UI와 겹치지 않음)
	Records: LobbyLayoutRect, -- 전적 팝업 (화면 중앙)
	ButtonWidth: number,
	ButtonHeight: number,
	ButtonGap: number,
}

-- 6.3: 모바일 달리기 토글 버튼 배치 (공용 계산 — InputController와 테스트가 같은 값을 씁니다).
--   · 로비(touch): 세로 화면은 왼쪽 아래(조이스틱 왼쪽 빈 자리), 가로 화면은 점프 버튼 바로 위.
--   · 매치(touch): 가로 화면은 오른쪽 아래 실드 버튼 바로 위(무기 칩 아래), 세로 화면은 실드 버튼 왼쪽(하단 중앙 HUD와 겹침 0).
--   · PC(터치 없음)는 달리기 키 입력만 쓰므로 버튼을 만들지 않습니다(계산값은 매치 배치와 같음).
function Config.computeSprintButtonRect(
	viewportWidth: number,
	viewportHeight: number,
	touchEnabled: boolean,
	uiScale: number,
	lobbyLayout: boolean
): LobbyLayoutRect
	local ui = UI
	local safe = ui.SafeAreaPadding
	-- uiScale은 호출부 호환을 위해 받습니다(버튼 좌표는 UIScale 적용 전 기준 px).
	local _ = uiScale
	local portrait = viewportWidth < viewportHeight
	local bottomMargin = safe + 4
	local buttonW = ui.LobbySprintButtonWidth
	local buttonH = ui.LobbySprintButtonHeight
	if lobbyLayout and touchEnabled then
		if portrait then
			return {
				ScaleX = 0,
				OffsetX = safe,
				ScaleY = 1,
				OffsetY = -bottomMargin,
				AnchorX = 0,
				AnchorY = 1,
				Width = buttonW,
				Height = buttonH,
			}
		end
		-- 가로 화면: 로비 점프 버튼(ScaleX 0.5, OffsetX 118, 하단 bottomMargin) 바로 위
		return {
			ScaleX = 0.5,
			OffsetX = 118,
			ScaleY = 1,
			OffsetY = -(bottomMargin + ui.TouchButtonSize + 8),
			AnchorX = 0,
			AnchorY = 1,
			Width = buttonW,
			Height = buttonH,
		}
	end
	-- 매치 배치(터치): 가로 화면은 오른쪽 아래 실드 버튼 바로 위, 세로 화면은 실드 버튼 왼쪽(하단 중앙 에너지 HUD와 겹치지 않게)
	if portrait then
		local sideOffset = safe + ui.TouchButtonSize + ui.TouchButtonGap
		return {
			ScaleX = 1,
			OffsetX = -sideOffset,
			ScaleY = 1,
			OffsetY = -sideOffset,
			AnchorX = 1,
			AnchorY = 1,
			Width = buttonW,
			Height = buttonH,
		}
	end
	local shieldAbove = safe + 2 * (ui.TouchButtonSize + ui.TouchButtonGap) + 8
	return {
		ScaleX = 1,
		OffsetX = -safe,
		ScaleY = 1,
		OffsetY = -shieldAbove,
		AnchorX = 1,
		AnchorY = 1,
		Width = buttonW,
		Height = buttonH,
	}
end

-- 6단계 수정(v0.6.3): 실내 네온 허브 로비 오버레이(상단 왼쪽 PULSE 배지 · 왼쪽 아이콘 열 · 좌하단 상태 카드 ·
--   우하단 PLAY 버튼 · 모바일 달리기 토글 · 전적 팝업)의 화면 배치를 화면 크기·터치 여부·UIScale에 맞춰 계산합니다.
--   · 로비의 터치 조이스틱·점프 버튼은 화면 하단 중앙(InputController 로비 배치: 좌하단·우하단 여백 safe+4)에 있으므로
--     상태 카드(좌하단)와 PLAY 버튼(우하단)이 그 바깥쪽에 나란히 서고, 좁은 가로 화면에서도 서로 겹치지 않습니다.
--   · 세로 화면(W < H)에서는 조이스틱·점프 버튼 위로 상태 카드와 PLAY 버튼을 올려(같은 x 위치) 겹침을 없앱니다.
function Config.computeLobbyLayout(viewportWidth: number, viewportHeight: number, touchEnabled: boolean, uiScale: number): LobbyLayout
	local ui = UI
	local safe = ui.SafeAreaPadding
	local scale = if uiScale > 0 and uiScale == uiScale then uiScale else 1
	local widthBase = viewportWidth / scale
	local portrait = viewportWidth < viewportHeight
	local margin = safe
	local bottomMargin = safe + 4

	local railWidth = ui.LobbyIconButtonWidth
	local railHeight = ui.LobbyIconButtonHeight * 3 + ui.LobbyIconGap * 2

	local playOffsetY = -bottomMargin
	local statusOffsetY = -bottomMargin
	if portrait and touchEnabled then
		-- 세로 화면: 하단 중앙 터치 버튼(조이스틱 지름 112 · 점프 버튼) 위로 올립니다.
		playOffsetY = -(bottomMargin + ui.JoystickRadius * 2 + 10)
		statusOffsetY = -(bottomMargin + ui.JoystickRadius * 2 + 10)
	end

	local recordsWidth = math.min(ui.LobbyRecordsWidth, math.max(160, widthBase - margin * 2))

	return {
		Scale = scale,
		Portrait = portrait,
		LogoBadge = {
			ScaleX = 0,
			OffsetX = margin,
			ScaleY = 0,
			OffsetY = safe,
			AnchorX = 0,
			AnchorY = 0,
			Width = ui.LobbyLogoWidth,
			Height = ui.LobbyLogoHeight,
		},
		LeftRail = {
			ScaleX = 0,
			OffsetX = margin,
			ScaleY = 0.5,
			OffsetY = -safe,
			AnchorX = 0,
			AnchorY = 0.5,
			Width = railWidth,
			Height = railHeight,
		},
		StatusCard = {
			ScaleX = 0,
			OffsetX = margin,
			ScaleY = 1,
			OffsetY = statusOffsetY,
			AnchorX = 0,
			AnchorY = 1,
			Width = ui.LobbyStatusCardWidth,
			Height = ui.LobbyStatusCardHeight,
		},
		PlayButton = {
			ScaleX = 1,
			OffsetX = -margin,
			ScaleY = 1,
			OffsetY = playOffsetY,
			AnchorX = 1,
			AnchorY = 1,
			Width = ui.LobbyPlayButtonWidth,
			Height = ui.LobbyPlayButtonHeight,
		},
		SprintButton = Config.computeSprintButtonRect(viewportWidth, viewportHeight, touchEnabled, scale, true),
		Records = {
			ScaleX = 0.5,
			OffsetX = 0,
			ScaleY = 0.5,
			OffsetY = 0,
			AnchorX = 0.5,
			AnchorY = 0.5,
			Width = recordsWidth,
			Height = ui.LobbyRecordsHeight,
		},
		ButtonWidth = ui.LobbyIconButtonWidth,
		ButtonHeight = ui.LobbyIconButtonHeight,
		ButtonGap = ui.LobbyIconGap,
	}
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

	-- 6단계 수정(v0.6.2): 광장형 로비 오버레이 UI
	checkHexColor(issues, "UI.LobbyRailColor", UI.LobbyRailColor)
	checkHexColor(issues, "UI.LobbyRailTextColor", UI.LobbyRailTextColor)
	checkHexColor(issues, "UI.LobbyStatusCardColor", UI.LobbyStatusCardColor)
	checkHexColor(issues, "UI.LobbyPlayButtonColor", UI.LobbyPlayButtonColor)
	checkHexColor(issues, "UI.LobbyPlayButtonTextColor", UI.LobbyPlayButtonTextColor)
	checkHexColor(issues, "UI.LobbyCancelColor", UI.LobbyCancelColor)
	checkHexColor(issues, "UI.LobbyBoardHeaderColor", UI.LobbyBoardHeaderColor)
	check(UI.LobbyIconButtonWidth >= 64 and UI.LobbyIconButtonHeight >= 36, "로비 왼쪽 아이콘 버튼은 64×36px 이상이어야 합니다.")
	check(UI.LobbyIconGap >= 0, "UI.LobbyIconGap은 0 이상이어야 합니다.")
	check(UI.LobbyStatusCardWidth >= 180 and UI.LobbyStatusCardHeight >= 48, "로비 상태 카드 크기가 너무 작습니다.")
	check(UI.LobbyPlayButtonWidth >= 120 and UI.LobbyPlayButtonHeight >= 44, "▶ 게임 시작 버튼이 너무 작습니다(터치 최소 44px).")
	check(UI.LobbyRecordsWidth >= 240 and UI.LobbyRecordsHeight >= 160, "전적 팝업 크기가 너무 작습니다.")
	check(UI.LobbyPlayButtonColor ~= UI.LobbyCancelColor, "PLAY 버튼과 참여 취소 버튼 색이 구분됩니다.")
	-- 6.3 실내 네온 허브 UI: 파랑/청록 네온 테두리 다크 글래스 · PLAY 그라데이션 · 달리기 토글
	checkHexColor(issues, "UI.LobbyNeonStrokeColor", UI.LobbyNeonStrokeColor)
	checkHexColor(issues, "UI.LobbyNeonStrokeSecondaryColor", UI.LobbyNeonStrokeSecondaryColor)
	checkHexColor(issues, "UI.LobbyLogoColor", UI.LobbyLogoColor)
	checkHexColor(issues, "UI.LobbyPlayButtonColor2", UI.LobbyPlayButtonColor2)
	checkHexColor(issues, "UI.LobbySprintButtonColor", UI.LobbySprintButtonColor)
	checkHexColor(issues, "UI.LobbySprintActiveColor", UI.LobbySprintActiveColor)
	check(UI.LobbyPlayButtonColor ~= UI.LobbyPlayButtonColor2, "PLAY 버튼은 시안→블루 그라데이션 두 색이어야 합니다.")
	checkHexColor(issues, "UI.LobbySignTextColor", UI.LobbySignTextColor)
	checkHexColor(issues, "UI.LobbySignSubTextColor", UI.LobbySignSubTextColor)
	checkHexColor(issues, "UI.LobbyLabelBackdropColor", UI.LobbyLabelBackdropColor)
	check(UI.LobbySignTextColor ~= UI.LobbySignSubTextColor and UI.LobbyLabelBackdropColor ~= UI.LobbySignTextColor, "밝은 아트리움 3D 간판·이름표 색(흰 바탕 + 짙은 글씨)이 구분됩니다.")
	check(UI.LobbySprintButtonColor ~= UI.LobbySprintActiveColor, "달리기 토글 켜짐/꺼짐 색이 구분됩니다.")
	check(UI.LobbyLogoWidth >= 80 and UI.LobbyLogoHeight >= 28, "PULSE 로고 배지 크기가 너무 작습니다.")
	check(UI.LobbySprintButtonWidth >= 56 and UI.LobbySprintButtonWidth <= 84 and UI.LobbySprintButtonHeight >= 40 and UI.LobbySprintButtonHeight <= 56, "달리기 토글 버튼은 작고 누르기 쉬운 56~84 × 40~56px여야 합니다.")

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

	-- 6단계 수정(v0.6.4): "PULSE NEXUS" 밝은 화이트·펄 원형 아트리움 로비 (Config.Lobby) — GRID와 정반대 계열
	check(type(Lobby) == "table", "Config.Lobby 설정이 있어야 합니다.")
	check(isPositive(Lobby.Size.X) and isPositive(Lobby.Size.Z) and Lobby.Size.X >= 100 and Lobby.Size.Z >= 100, "아트리움 바운딩 크기는 100×100 studs 이상이어야 합니다.")
	check(Lobby.Size.Y >= 28, "실내 허브 천장 높이(Lobby.Size.Y)는 28 이상이어야 합니다.")
	check(Lobby.Center.Y == 0, "로비 홀 바닥 높이(Lobby.Center.Y)는 0이어야 합니다.")
	check(Lobby.AtriumRadius >= 56 and Lobby.AtriumRadius <= 60, "아트리움 원형 바닥 반지름(AtriumRadius)은 56~60이어야 합니다.")
	check(Lobby.AtriumSegments >= 8 and Lobby.AtriumSegments <= 16, "원주 외벽 분할 수(AtriumSegments)는 8~16이어야 합니다.")
	check(Lobby.AtriumWallHeight >= 26 and Lobby.AtriumWallHeight <= 30, "원주 외벽 높이(AtriumWallHeight)는 26~30이어야 합니다.")
	check(Lobby.Size.X >= Lobby.AtriumRadius * 2 and Lobby.Size.Z >= Lobby.AtriumRadius * 2, "아트리움 바운딩 크기는 원형 바닥 지름 이상이어야 합니다.")
	local lobbyDefaultMap: MapSpec? = Maps[Config.DefaultMap]
	local gridFloorColor: string = if lobbyDefaultMap ~= nil then lobbyDefaultMap.FloorColor else "#1E293B"
	if lobbyDefaultMap ~= nil then
		check((Lobby.Center.Z + Lobby.AtriumRadius) < -(lobbyDefaultMap.Size.Z / 2), "로비 아트리움은 GRID 경기장 밖(북쪽)에 있어야 합니다.")
	end
	check(#Lobby.Spots == 8 and #Lobby.Spots <= Lobby.MaxPlayersDisplayed, "Lobby.Spots는 8곳(최대 표시 인원)이어야 합니다.")
	local spotKeys: { [string]: boolean } = {}
	for index, spot in Lobby.Spots do
		local spotRadius = math.sqrt(spot.X * spot.X + spot.Z * spot.Z)
		check(spotRadius <= Lobby.AtriumRadius - 2, "Lobby.Spots[" .. tostring(index) .. "]가 원형 아트리움 안이어야 합니다.")
		local key = tostring(spot.X) .. "," .. tostring(spot.Z)
		check(not spotKeys[key], "Lobby.Spots 자리가 중복됩니다.")
		spotKeys[key] = true
	end
	check(Lobby.PortalTriggerInterval > 0 and Lobby.PortalTriggerInterval <= 0.5, "Lobby.PortalTriggerInterval은 0~0.5초여야 합니다.")
	check(Lobby.PortalSelectCooldown >= 0.2 and Lobby.PortalSelectCooldown <= 3, "Lobby.PortalSelectCooldown은 0.2~3초여야 합니다.")
	check(Lobby.PortalSelectedTransparency < Lobby.PortalIdleTransparency and Lobby.PortalSelectedTransparency >= 0, "선택된 터미널이 더 밝아야 합니다(투명도가 더 낮아야 함).")
	check(Lobby.PadSelectedTransparency < Lobby.PadIdleTransparency and Lobby.PadSelectedTransparency >= 0, "선택된 터미널 발판이 더 밝아야 합니다.")
	check(Lobby.BoardTopCount >= 1 and Lobby.BoardTopCount <= 8, "Lobby.BoardTopCount는 1~8이어야 합니다.")
	check(#Lobby.BoardTitle > 0 and #Lobby.BoardEmptyWaitingText > 0 and #Lobby.BoardEmptyRecordsText > 0 and #Lobby.SignTitle > 0, "현황판·로고 문구가 비어 있습니다.")
	check(Lobby.PlayButtonText == "PLAY" and #Lobby.CancelButtonText > 0 and Lobby.PlayButtonText ~= Lobby.CancelButtonText, "PLAY 버튼 문구는 PLAY, 참여 중에는 참여 취소로 구분됩니다.")
	checkHexColor(issues, "Lobby.LightColor", Lobby.LightColor)
	checkHexColor(issues, "Lobby.CoreLightColor", Lobby.CoreLightColor)
	check(isPositive(Lobby.CoreLightRange) and isPositive(Lobby.CoreLightBrightness), "코어 조명 범위·밝기는 양수여야 합니다.")
	checkHexColor(issues, "Lobby.SignTextColor", Lobby.SignTextColor)
	checkHexColor(issues, "Lobby.SignStrokeColor", Lobby.SignStrokeColor)

	-- 터미널 4종 (FFA · Duel · Duo · Practice — 모든 모드 선택 가능)
	check(#Lobby.Portals == 4 and #Lobby.Portals == #Config.ModeOrder, "로비 터미널은 4종(모든 게임 모드)이어야 합니다.")
	local portalByMode: { [string]: LobbyPortalSpec } = {}
	for _, portal in Lobby.Portals do
		check(Config.getMode(portal.ModeId) ~= nil, "로비 터미널 모드 id가 Config.Modes에 없습니다: " .. tostring(portal.ModeId))
		check(portalByMode[portal.ModeId] == nil, "로비 터미널 모드가 중복됩니다: " .. tostring(portal.ModeId))
		portalByMode[portal.ModeId] = portal
		check(#portal.Title > 0 and #portal.Code > 0 and #portal.Tagline > 0, "로비 터미널 " .. tostring(portal.ModeId) .. ": 이름·코드·설명이 비어 있습니다.")
		checkHexColor(issues, "로비 터미널 " .. tostring(portal.ModeId) .. " Color", portal.Color)
		check(isPositive(portal.TriggerRadius) and portal.TriggerRadius <= 6, "로비 터미널 " .. tostring(portal.ModeId) .. ": TriggerRadius는 0~6이어야 합니다.")
		check(portal.TriggerHeight >= 2 and portal.TriggerHeight <= 12, "로비 터미널 " .. tostring(portal.ModeId) .. ": TriggerHeight는 2~12여야 합니다.")
		local pdx = portal.PadPosition.X - Lobby.Center.X
		local pdz = portal.PadPosition.Z - Lobby.Center.Z
		local padRadius = math.sqrt(pdx * pdx + pdz * pdz)
		check(padRadius + portal.TriggerRadius <= Lobby.AtriumRadius - 2, "로비 터미널 " .. tostring(portal.ModeId) .. ": 발판이 원형 아트리움 안에 있어야 합니다.")
		check(portal.PadPosition.Y >= Lobby.Center.Y and portal.PadPosition.Y <= Lobby.Center.Y + 4, "로비 터미널 " .. tostring(portal.ModeId) .. ": 발판 높이가 홀 바닥 범위를 벗어났습니다.")
		-- 다른 터미널 발판과 겹치지 않고, 스폰 자리와도 떨어져 있어야 합니다.
		for _, other in Lobby.Portals do
			if other.ModeId ~= portal.ModeId then
				local ox = portal.PadPosition.X - other.PadPosition.X
				local oz = portal.PadPosition.Z - other.PadPosition.Z
				local need = portal.TriggerRadius + other.TriggerRadius + 2
				check((ox * ox + oz * oz) > need * need, "로비 터미널 " .. tostring(portal.ModeId) .. " 발판이 " .. tostring(other.ModeId) .. "와 너무 가깝습니다.")
			end
		end
		for _, spot in Lobby.Spots do
			local sx = (Lobby.Center.X + spot.X) - portal.PadPosition.X
			local sz = (Lobby.Center.Z + spot.Z) - portal.PadPosition.Z
			local need = portal.TriggerRadius + 2
			check((sx * sx + sz * sz) > need * need, "스폰 자리가 로비 터미널 " .. tostring(portal.ModeId) .. " 발판 안에 있습니다.")
		end
	end
	for _, modeId in Config.ModeOrder do
		check(portalByMode[modeId] ~= nil, "게임 모드 " .. tostring(modeId) .. "의 로비 터미널이 필요합니다.")
	end
	check(portalByMode["FFA"] ~= nil and portalByMode["FFA"].Color == "#38BDF8", "FFA 터미널 색은 파랑(#38BDF8)이어야 합니다.")
	check(portalByMode["Duel"] ~= nil and portalByMode["Duel"].Color == "#A78BFA", "1대1 터미널 색은 보라(#A78BFA)이어야 합니다.")
	check(portalByMode["Duo"] ~= nil and portalByMode["Duo"].Color == "#34D399", "2대2 터미널 색은 초록(#34D399)이어야 합니다.")
	check(portalByMode["Practice"] ~= nil and portalByMode["Practice"].Color == "#F59E0B", "연습장 입구 색은 주황(#F59E0B)이어야 합니다.")

	-- 무기 전시 3종 (구매·스킨·가격 없음 — 색 구분만)
	check(#Lobby.WeaponDisplay == 3 and #Lobby.WeaponDisplay == #Config.WeaponOrder, "Lobby.WeaponDisplay는 무기 3종이어야 합니다.")
	local displayColors: { [string]: boolean } = {}
	for _, entry in Lobby.WeaponDisplay do
		check(Config.getWeapon(entry.WeaponId) ~= nil, "WeaponDisplay 무기 id 오류: " .. tostring(entry.WeaponId))
		checkHexColor(issues, "Lobby.WeaponDisplay " .. tostring(entry.WeaponId), entry.AccentColor)
		check(not displayColors[entry.AccentColor], "전시 무기 색이 서로 구분되어야 합니다: " .. tostring(entry.AccentColor))
		displayColors[entry.AccentColor] = true
	end

	-- 아트리움 구성 파트 (105~130개 · 역할·재질·색·범위 검사)
	check(Lobby.MaxLobbyStageParts == Lobby.MaxStageParts and Lobby.MaxStageParts >= 105 and Lobby.MaxStageParts <= 140, "Lobby.MaxLobbyStageParts는 105~140이어야 합니다(모바일 파트 예산).")
	check(#Lobby.StageParts >= 105 and #Lobby.StageParts <= 130 and #Lobby.StageParts <= Lobby.MaxStageParts, "아트리움 파트 수는 105~130개(상한 이하)여야 합니다(현재 " .. tostring(#Lobby.StageParts) .. "개).")
	local validStageRoles: { [string]: boolean } = {}
	for _, roleName in Config.LobbyStageRoles do
		validStageRoles[roleName] = true
	end
	local solidRoleSet: { [string]: boolean } = {}
	for _, roleName in Config.LobbySolidRoles do
		solidRoleSet[roleName] = true
	end
	local validStageShapes: { [string]: boolean } = {}
	for _, shapeName in Config.LobbyStageShapes do
		validStageShapes[shapeName] = true
	end
	local validSurfaces: { [string]: boolean } = { PortalSign = true, Pulse = true, Board = true, Label = true }
	-- GRID의 어두운 네이비 계열(경계벽 #0F172A · 바닥 #1E293B · 2층 #1D4E73)은 로비 구조 파트에 쓰지 않습니다.
	local gridForbiddenColors: { [string]: boolean } = { ["#0F172A"] = true, ["#1E293B"] = true, ["#1D4E73"] = true }
	local structureRoleSet: { [string]: boolean } = { Floor = true, Wall = true, Pillar = true, Ceiling = true, Skylight = true, Platform = true, Stage = true, CoreBase = true }
	local stageRoleCounts: { [string]: number } = {}
	local stageNames: { [string]: boolean } = {}
	local portalGlowCounts: { [string]: number } = {}
	local portalPadCounts: { [string]: number } = {}
	local portalSignCounts: { [string]: number } = {}
	local weaponPartCounts: { [string]: number } = {}
	local weaponSignCounts: { [string]: number } = {}
	local casePartCounts: { [string]: number } = {}
	local pulseSignCount = 0
	local boardScreenCount = 0
	local labelSignCount = 0
	local floorPartSpec: LobbyStagePart? = nil
	for _, part in Lobby.StageParts do
		check(#part.Name > 0 and not stageNames[part.Name], "아트리움 파트 이름이 비었거나 중복됩니다: " .. tostring(part.Name))
		stageNames[part.Name] = true
		check(validStageRoles[part.Role] == true, "아트리움 파트 " .. part.Name .. ": 알 수 없는 Role " .. tostring(part.Role))
		check(validStageShapes[part.Shape] == true, "아트리움 파트 " .. part.Name .. ": 알 수 없는 Shape " .. tostring(part.Shape))
		stageRoleCounts[part.Role] = (stageRoleCounts[part.Role] or 0) + 1
		check(isPositive(part.Size.X) and isPositive(part.Size.Y) and isPositive(part.Size.Z), "아트리움 파트 " .. part.Name .. ": Size는 양수여야 합니다.")
		checkHexColor(issues, "아트리움 파트 " .. part.Name .. " Color", part.Color)
		local validMaterial = false
		for _, materialName in Config.MapMaterials do
			if materialName == part.Material then
				validMaterial = true
				break
			end
		end
		check(validMaterial, "아트리움 파트 " .. part.Name .. ": 허용되지 않은 Material " .. tostring(part.Material))
		if part.Transparency ~= nil then
			check(part.Transparency >= 0 and part.Transparency <= 1, "아트리움 파트 " .. part.Name .. ": Transparency는 0~1이어야 합니다.")
		end
		if part.Rotation ~= nil then
			check(part.Rotation.X == part.Rotation.X and part.Rotation.Y == part.Rotation.Y and part.Rotation.Z == part.Rotation.Z, "아트리움 파트 " .. part.Name .. ": Rotation에 NaN이 있습니다.")
		end
		local dx = part.Position.X - Lobby.Center.X
		local dz = part.Position.Z - Lobby.Center.Z
		local partRadius = math.sqrt(dx * dx + dz * dz)
		-- Cylinder는 Size.X가 두께(축 방향) — 회전하지 않은 원기둥의 연직 두께는 Size.X입니다.
		local verticalThickness = if part.Shape == "Cylinder" then part.Size.X else part.Size.Y
		check(partRadius <= Lobby.AtriumRadius + 8, "아트리움 파트 " .. part.Name .. "가 아트리움 범위(반지름 + 8)를 벗어났습니다.")
		check(part.Position.Y - verticalThickness / 2 >= Lobby.Center.Y - 2.1, "아트리움 파트 " .. part.Name .. "가 홀 바닥 아래로 내려갔습니다.")
		check(part.Position.Y + verticalThickness / 2 <= 60, "아트리움 파트 " .. part.Name .. "가 너무 높습니다.")
		if structureRoleSet[part.Role] == true then
			check(not gridForbiddenColors[part.Color], "로비 구조 파트 색이 GRID 네이비(#0F172A/#1E293B/#1D4E73)와 겹치면 안 됩니다: " .. part.Name .. " " .. tostring(part.Color))
		end
		if solidRoleSet[part.Role] == true then
			if part.Role == "Wall" then
				check(partRadius >= Lobby.AtriumRadius - 3 and partRadius <= Lobby.AtriumRadius + 0.5, "아트리움 외벽 " .. part.Name .. "은 원주(반지름 " .. tostring(Lobby.AtriumRadius) .. " 부근)에 있어야 합니다.")
				check(part.Size.Y >= Lobby.AtriumWallHeight - 1e-6, "아트리움 외벽 " .. part.Name .. " 높이는 AtriumWallHeight 이상이어야 합니다.")
			elseif part.Shape == "Cylinder" then
				check(partRadius + part.Size.Y / 2 <= Lobby.AtriumRadius + 0.01, "단단한 로비 파트 " .. part.Name .. "는 원형 바닥 안에 있어야 합니다.")
			else
				local halfDiagonal = math.sqrt((part.Size.X / 2) * (part.Size.X / 2) + (part.Size.Z / 2) * (part.Size.Z / 2))
				check(partRadius + halfDiagonal <= Lobby.AtriumRadius, "단단한 로비 파트 " .. part.Name .. "는 원형 바닥 안에 있어야 합니다.")
			end
		end
		if part.Role == "Floor" then
			check(floorPartSpec == nil, "아트리움 원형 바닥(Floor)은 1개여야 합니다.")
			floorPartSpec = part
		end
		if part.Role == "Skylight" then
			check(part.Material == "Glass", "스카이라이트 " .. part.Name .. "는 Glass 재질이어야 합니다.")
			check(part.Color == "#BAE6FD", "스카이라이트 " .. part.Name .. "는 하늘빛 #BAE6FD여야 합니다.")
			check(part.Position.Y >= 28.5 and part.Position.Y <= 30, "스카이라이트는 천장 높이(28.5~30)에 있어야 합니다.")
		end
		if part.Role == "Case" then
			check(part.Material == "Glass", "진열 케이스 " .. part.Name .. "는 Glass 재질이어야 합니다.")
		end
		if part.Surface ~= nil then
			check(validSurfaces[part.Surface] == true, "아트리움 파트 " .. part.Name .. ": 알 수 없는 Surface " .. tostring(part.Surface))
		end
		if part.Role == "PortalGlow" or part.Role == "PortalPad" or part.Role == "PortalSign" then
			local portal: LobbyPortalSpec? = if part.PortalMode ~= nil then portalByMode[part.PortalMode] else nil
			check(portal ~= nil, "로비 파트 " .. part.Name .. ": PortalMode가 올바른 터미널 모드가 아닙니다.")
			if portal ~= nil then
				if part.Role == "PortalGlow" then
					portalGlowCounts[portal.ModeId] = (portalGlowCounts[portal.ModeId] or 0) + 1
				elseif part.Role == "PortalPad" then
					portalPadCounts[portal.ModeId] = (portalPadCounts[portal.ModeId] or 0) + 1
					check(part.Shape == "Cylinder", "로비 파트 " .. part.Name .. ": 발판은 Cylinder여야 합니다.")
					check(math.abs(part.Size.Y / 2 - portal.TriggerRadius) < 1e-3, "로비 파트 " .. part.Name .. ": 발판 지름 절반이 TriggerRadius와 같아야 합니다.")
					check(math.abs(part.Position.X - portal.PadPosition.X) < 1e-3 and math.abs(part.Position.Z - portal.PadPosition.Z) < 1e-3, "로비 파트 " .. part.Name .. ": 발판 위치가 PadPosition과 달랐습니다.")
				else
					portalSignCounts[portal.ModeId] = (portalSignCounts[portal.ModeId] or 0) + 1
					check(part.Surface == "PortalSign", "로비 파트 " .. part.Name .. ": PortalSign은 Surface=\"PortalSign\"이어야 합니다.")
				end
			end
		end
		if part.Surface == "Pulse" then
			pulseSignCount += 1
		elseif part.Surface == "Board" then
			boardScreenCount += 1
		elseif part.Surface == "Label" then
			labelSignCount += 1
			check(type(part.Label) == "string" and #part.Label > 0, "로비 이름표 " .. part.Name .. ": Label이 비어 있습니다.")
			if part.AccentColor ~= nil then
				checkHexColor(issues, "로비 이름표 " .. part.Name .. " AccentColor", part.AccentColor)
			end
		end
		if part.WeaponId ~= nil then
			check(Config.getWeapon(part.WeaponId) ~= nil, "로비 파트 " .. part.Name .. ": WeaponId가 무기 3종이 아닙니다: " .. tostring(part.WeaponId))
			weaponPartCounts[part.WeaponId] = (weaponPartCounts[part.WeaponId] or 0) + 1
			if part.Role == "Case" then
				casePartCounts[part.WeaponId] = (casePartCounts[part.WeaponId] or 0) + 1
			end
			if part.Role == "WeaponSign" then
				check(part.Surface == "Label" and part.Label == part.WeaponId, "전시 무기 이름표 " .. part.Name .. ": Label이 무기 id와 같아야 합니다.")
				weaponSignCounts[part.WeaponId] = (weaponSignCounts[part.WeaponId] or 0) + 1
			end
		end
	end
	-- 원형 바닥: 지름 2×AtriumRadius Cylinder · GRID 바닥(#1E293B)과 다른 색
	check(floorPartSpec ~= nil, "아트리움 원형 바닥(Floor)이 필요합니다.")
	if floorPartSpec ~= nil then
		check(floorPartSpec.Shape == "Cylinder" and math.abs(floorPartSpec.Size.Y - Lobby.AtriumRadius * 2) < 1e-3 and math.abs(floorPartSpec.Size.Z - Lobby.AtriumRadius * 2) < 1e-3, "아트리움 바닥은 지름 " .. tostring(Lobby.AtriumRadius * 2) .. " 원형(Cylinder)이어야 합니다.")
		check(floorPartSpec.Color ~= gridFloorColor, "로비 바닥 색은 GRID 바닥색(" .. tostring(gridFloorColor) .. ")과 달라야 합니다.")
		check(not gridForbiddenColors[floorPartSpec.Color], "로비 바닥 색은 GRID 네이비(#0F172A/#1E293B/#1D4E73)가 아니어야 합니다.")
	end
	for _, portal in Lobby.Portals do
		check((portalGlowCounts[portal.ModeId] or 0) >= 1, "로비 터미널 " .. portal.ModeId .. ": 발광 패널(PortalGlow)이 필요합니다.")
		check((portalPadCounts[portal.ModeId] or 0) >= 1, "로비 터미널 " .. portal.ModeId .. ": 발판(PortalPad)이 필요합니다.")
		check((portalSignCounts[portal.ModeId] or 0) >= 1, "로비 터미널 " .. portal.ModeId .. ": 안내판(PortalSign)이 필요합니다.")
	end
	check(pulseSignCount == 1, "코어 위 PULSE 로고(Surface=\"Pulse\")는 1개여야 합니다.")
	check(boardScreenCount == 1, "3D 현황판 화면(Surface=\"Board\")은 1개여야 합니다.")
	check(labelSignCount >= 4, "이름표(Label)는 캐릭터 전시 + 무기 3종 = 4개 이상이어야 합니다.")
	for _, weaponId in Config.WeaponOrder do
		check((weaponSignCounts[weaponId] or 0) >= 1, "전시 무기 " .. weaponId .. ": 이름표(WeaponSign)가 필요합니다.")
		check((weaponPartCounts[weaponId] or 0) >= 4, "전시 무기 " .. weaponId .. ": 조형물(Weapon) 파트가 3개 이상 필요합니다.")
		check((casePartCounts[weaponId] or 0) >= 2, "전시 무기 " .. weaponId .. ": 투명 유리 진열 케이스(Case 후면·상단)가 2개 이상 필요합니다.")
	end
	check((stageRoleCounts["Floor"] or 0) == 1, "아트리움 원형 바닥(Floor)은 1개여야 합니다.")
	check((stageRoleCounts["Wall"] or 0) == Lobby.AtriumSegments, "원주 외벽(Wall)은 AtriumSegments(" .. tostring(Lobby.AtriumSegments) .. ")개여야 합니다.")
	check((stageRoleCounts["Skylight"] or 0) >= 1, "하늘빛 유리 스카이라이트(Skylight)가 필요합니다.")
	check((stageRoleCounts["Trim"] or 0) >= 4, "벽면 네온 트림(Trim)이 4개 이상 필요합니다.")
	check((stageRoleCounts["Pillar"] or 0) >= 4, "화이트 기둥(Pillar)이 4개 이상 필요합니다.")
	check((stageRoleCounts["Ceiling"] or 0) >= 4, "천장 화이트 구조 리브(Ceiling)가 4개 이상 필요합니다.")
	check((stageRoleCounts["CoreBase"] or 0) == 1 and (stageRoleCounts["Core"] or 0) >= 2 and (stageRoleCounts["CoreGlow"] or 0) == 1, "중앙 에너지 코어(CoreBase·CoreGlow·Core 2중)가 필요합니다.")
	check((stageRoleCounts["CoreRing"] or 0) >= 2, "에너지 코어를 감싸는 홀로그램 링(CoreRing) 2개가 필요합니다.")
	check((stageRoleCounts["Portal"] or 0) >= 9, "모드 터미널·연습장 입구 구조물(Portal)이 4곳 모두 필요합니다.")
	check((stageRoleCounts["Pedestal"] or 0) == 3, "무기 전시 페데스탈(Pedestal) 3개가 필요합니다.")
	check((stageRoleCounts["Weapon"] or 0) >= 9, "전시 무기 조형물(Weapon)이 3종 모두 3파트 이상 필요합니다.")
	check((stageRoleCounts["Case"] or 0) >= 6, "무기 3종 투명 유리 진열 케이스(Case 후면·상단)가 6개 이상 필요합니다.")
	check((stageRoleCounts["Stage"] or 0) == 1 and (stageRoleCounts["StageFrame"] or 0) >= 2, "캐릭터 전시 스테이지(Stage·StageFrame)가 필요합니다.")
	check((stageRoleCounts["Board"] or 0) >= 2, "3D 현황판(Board)이 필요합니다.")
	check((stageRoleCounts["Inlay"] or 0) >= 4, "바닥 동심원 인레이(Inlay)가 필요합니다.")
	check((stageRoleCounts["Decor"] or 0) >= 12, "바닥 방사형 스트립·화살표·스폰 림(Decor)이 필요합니다.")
	-- 에너지 코어는 홀 중앙에 있어야 합니다.
	local coreBasePart: LobbyStagePart? = nil
	local coreColumnPart: LobbyStagePart? = nil
	for _, part in Lobby.StageParts do
		if part.Role == "CoreBase" then
			coreBasePart = part
		elseif part.Role == "Core" and (coreColumnPart == nil or part.Size.X > coreColumnPart.Size.X) then
			coreColumnPart = part
		end
	end
	if coreBasePart ~= nil then
		check(coreBasePart.Position.X == Lobby.Center.X and coreBasePart.Position.Z == Lobby.Center.Z, "에너지 코어 베이스는 홀 중앙(Center)에 있어야 합니다.")
	end
	if coreColumnPart ~= nil then
		check(coreColumnPart.Position.X == Lobby.Center.X and coreColumnPart.Position.Z == Lobby.Center.Z, "에너지 코어 기둥은 홀 중앙(Center)에 있어야 합니다.")
	end

	-- 6단계 수정(v0.6.4): 조명 프리셋 (Config.Lighting) — 밝은 낮 아트리움 ↔ 매치 아레나(GRID 프리셋 무변경)
	check(type(Config.Lighting) == "table", "Config.Lighting 설정이 있어야 합니다.")
	local function checkLightingPreset(label: string, preset: any)
		check(type(preset) == "table", label .. " 프리셋이 있어야 합니다.")
		if type(preset) ~= "table" then
			return
		end
		check(preset.ClockTime >= 0 and preset.ClockTime <= 24, label .. ".ClockTime은 0~24여야 합니다.")
		check(preset.Brightness >= 0 and preset.Brightness <= 10, label .. ".Brightness는 0~10이어야 합니다.")
		check(preset.FogStart >= 0 and preset.FogEnd > preset.FogStart, label .. " 안개 범위(FogStart < FogEnd)가 올바르지 않습니다.")
		check(type(preset.GlobalShadows) == "boolean", label .. ".GlobalShadows는 boolean이어야 합니다.")
		check(preset.EnvironmentDiffuseScale >= 0 and preset.EnvironmentDiffuseScale <= 1, label .. ".EnvironmentDiffuseScale은 0~1이어야 합니다.")
		check(preset.EnvironmentSpecularScale >= 0 and preset.EnvironmentSpecularScale <= 1, label .. ".EnvironmentSpecularScale은 0~1이어야 합니다.")
		for _, fieldName in { "Ambient", "OutdoorAmbient", "FogColor" } do
			local colorValues: any = preset[fieldName]
			local okColor = type(colorValues) == "table" and #colorValues == 3
			if okColor then
				for _, channel in colorValues do
					if type(channel) ~= "number" or channel < 0 or channel > 1 then
						okColor = false
					end
				end
			end
			check(okColor, label .. "." .. fieldName .. "은 0~1 숫자 3개여야 합니다.")
		end
	end
	checkLightingPreset("Lighting.Lobby", Config.Lighting.Lobby)
	checkLightingPreset("Lighting.Match", Config.Lighting.Match)
	-- 6.4 밝은 아트리움 조명: 어두운 실내(ClockTime 0) 폐기 → 한낮의 밝고 청량한 하늘빛(매치 프리셋보다 밝음)
	local lobbyLighting = Config.Lighting.Lobby
	local matchLighting = Config.Lighting.Match
	check(lobbyLighting.Brightness >= 2.6 and lobbyLighting.Brightness <= 3.0, "밝은 로비 Brightness는 2.6~3.0이어야 합니다.")
	check(lobbyLighting.ClockTime >= 10 and lobbyLighting.ClockTime <= 14 and lobbyLighting.ClockTime ~= 0, "밝은 낮 로비 ClockTime은 10~14(0 아님)여야 합니다.")
	check(lobbyLighting.Brightness > matchLighting.Brightness, "로비 조명은 매치(GRID) 프리셋보다 밝아야 합니다.")
	check(lobbyLighting.Ambient[1] > matchLighting.Ambient[1], "로비 Ambient는 매치(GRID) 프리셋보다 밝아야 합니다.")
	check(matchLighting.ClockTime == 14 and math.abs(matchLighting.Brightness - 2) < 1e-6 and math.abs(matchLighting.Ambient[1] - 0.35) < 1e-6, "매치(GRID) 조명 프리셋은 기존 값(Brightness 2 · ClockTime 14 · Ambient 0.35/0.39/0.47)을 유지해야 합니다.")
	local lobbyAmbientSum = lobbyLighting.Ambient[1] + lobbyLighting.Ambient[2] + lobbyLighting.Ambient[3]
	check(lobbyLighting.Ambient[3] >= lobbyLighting.Ambient[2] and lobbyLighting.Ambient[2] >= lobbyLighting.Ambient[1] and lobbyAmbientSum >= 1.8 and lobbyAmbientSum <= 2.5, "밝은 로비 Ambient는 밝고 푸른 계열(합 1.8~2.5)이어야 합니다.")
	check(lobbyLighting.OutdoorAmbient[3] > lobbyLighting.OutdoorAmbient[1] and lobbyLighting.OutdoorAmbient[1] >= 0.6, "밝은 로비 OutdoorAmbient도 밝고 푸른 계열이어야 합니다.")
	check(lobbyLighting.FogEnd >= 5000, "로비 안개는 사실상 없어야 합니다(FogEnd 5000 이상).")
	local lobbyAtmosphere: any = Config.Lighting.LobbyAtmosphere
	check(type(lobbyAtmosphere) == "table", "Lighting.LobbyAtmosphere가 있어야 합니다.")
	if type(lobbyAtmosphere) == "table" then
		check(lobbyAtmosphere.Density >= 0 and lobbyAtmosphere.Density <= 1, "LobbyAtmosphere.Density는 0~1이어야 합니다.")
		check(lobbyAtmosphere.Density <= 0.15, "로비 Atmosphere는 맑고 옅어야 합니다(Density 0.15 이하).")
		check(lobbyAtmosphere.Offset >= 0 and lobbyAtmosphere.Offset <= 1, "LobbyAtmosphere.Offset은 0~1이어야 합니다.")
		check(lobbyAtmosphere.Glare >= 0 and lobbyAtmosphere.Glare <= 1, "LobbyAtmosphere.Glare는 0~1이어야 합니다.")
		check(lobbyAtmosphere.Haze >= 0 and lobbyAtmosphere.Haze <= 4, "LobbyAtmosphere.Haze는 0~4여야 합니다.")
		for _, fieldName in { "Color", "Decay" } do
			local colorValues: any = lobbyAtmosphere[fieldName]
			local okColor = type(colorValues) == "table" and #colorValues == 3
			if okColor then
				for _, channel in colorValues do
					if type(channel) ~= "number" or channel < 0 or channel > 1 then
						okColor = false
					end
				end
			end
			check(okColor, "LobbyAtmosphere." .. fieldName .. "은 0~1 숫자 3개여야 합니다.")
		end
	end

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
