--!strict
--[[
	PULSE · Types (Shared / ReplicatedStorage.PulseShared.Types)
	────────────────────────────────────────────────────────────────────────
	서버·클라이언트·공용 모듈이 함께 쓰는 Luau strict 타입 정의 모음입니다.

	· 이 모듈은 "타입만" 내보냅니다. 실행 중에 읽을 값은 없습니다(빈 표를 반환).
	· 사용법:
	      local Types = require(script.Parent.Types)
	      local state: Types.MatchState = ...
	· Config.luau의 표(WeaponSpec, ModeSpec, MapSpec 등)와 필드 이름·구조가 같습니다.
	  (Config는 데이터, Types는 타입 — 한쪽 필드를 바꾸면 다른 쪽도 함께 고치세요.)
]]

local Types = {}

-- ────────────────────────────────────────────────────────────────
-- 식별자 · 열거형
-- ────────────────────────────────────────────────────────────────

export type WeaponId = "BLASTER" | "RAPID" | "CHARGER"
export type GameModeId = "FFA" | "Duel" | "Duo" | "Practice"
export type MapId = "GRID"
export type TeamId = "Free" | "TeamA" | "TeamB"

-- 5단계: 매치 상태 8단계 (대기 · 인원 확인 · 경기 준비 · 카운트다운 · 경기 진행 · 경기 종료 · 결과 표시 · 로비 복귀)
export type MatchPhase = "Idle" | "Waiting" | "Starting" | "Countdown" | "InProgress" | "Ended" | "Result" | "Returning"

export type MovementMode = "Walking" | "Sprinting" | "Dashing" | "Airborne"

-- 클라이언트 → 서버로 보낼 수 있는 요청 종류 (Constants.Actions와 이름이 같습니다)
export type ActionName =
	"Dash"
	| "Sprint"
	| "Shield"
	| "Fire"
	| "SwitchWeapon"
	| "ChargeStart"
	| "ChargeCancel"
	| "RequestState"

-- 서버 → 클라이언트 알림 종류
export type FeedbackKind =
	"ShotFired"
	| "Hit"
	| "Damaged"
	| "Eliminated"
	| "Respawned"
	| "ShieldActivated"
	| "ShieldEnded"
	| "ShieldBlocked"
	| "DashPerformed"

-- ────────────────────────────────────────────────────────────────
-- 기본 수치 구조
-- ────────────────────────────────────────────────────────────────

export type Vec3 = {
	X: number,
	Y: number,
	Z: number,
}

-- ────────────────────────────────────────────────────────────────
-- 설정표 구조 (Config.luau와 동일한 모양)
-- ────────────────────────────────────────────────────────────────

export type WeaponSpec = {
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

export type ModeSpec = {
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
	KillPoints: number, -- 5단계: 처치 1회당 매치 점수 (FFA·1대1·2대2 = 1, 연습장 = 0)
}

export type EnergyZoneSpec = {
	Id: string,
	Label: string, -- 3단계: "A" | "B" | "C"
	DisplayName: string,
	Position: Vec3,
	Radius: number,
	Height: number,
	RegenPerSecond: number,
	Color: string, -- 3단계: "#RRGGBB"
}

export type SpawnPointSpec = {
	Id: number,
	Position: Vec3,
}

-- 5단계: GRID 3D 맵 구성 파트 1개 (벽 · 엄폐물 · 2층 · 램프 · 난간 · 장식)
export type MapPartSpec = {
	Name: string,
	Role: string, -- "Boundary"|"Cover"|"SecondFloor"|"Ramp"|"Railing"|"Pillar"|"Barrier"|"Decor"
	Size: Vec3,
	Position: Vec3,
	Color: string, -- "#RRGGBB"
	Material: string, -- Config.MapMaterials 중 하나
	Rotation: Vec3?, -- 오일러 각(도) — 램프 경사에 사용. 없으면 회전 없음
	Solid: boolean?, -- false면 CanCollide=false 장식(네온 스트립 등). 기본 true
	Transparency: number?, -- 0~1 (기본 0)
}

export type MapSpec = {
	Id: string,
	DisplayName: string,
	Description: string,
	RecommendedPlayers: { number },
	Size: Vec3,
	FloorY: number,
	SecondFloorHeight: number,
	FloorColor: string, -- 5단계: 바닥 색 "#RRGGBB"
	FloorThickness: number, -- 5단계: 바닥 두께(studs) — 윗면은 FloorY
	Features: { string },
	EnergyZones: { EnergyZoneSpec },
	SpawnPoints: { SpawnPointSpec },
	Parts: { MapPartSpec }, -- 5단계: GRID 3D 구성 파트 (MapService.buildGridMap이 생성)
}

-- ────────────────────────────────────────────────────────────────
-- 게임 상태
-- ────────────────────────────────────────────────────────────────

-- 플레이어 1명의 전투 상태 스냅샷 (서버가 만들고, 필요할 때 클라이언트에 전달)
export type PlayerState = {
	UserId: number,
	DisplayName: string,
	TeamId: TeamId,
	IsAlive: boolean,
	Energy: number,
	MaxEnergy: number,
	ShieldActive: boolean,
	ShieldExpiresAt: number?,
	WeaponId: WeaponId,
	Kills: number,
	Deaths: number,
	Score: number,
}

-- 5단계: 점수판 1명 기록 (매치 점수 = 처치 × 모드 KillPoints)
export type ScoreboardEntry = {
	userId: number,
	displayName: string,
	teamId: TeamId,
	kills: number,
	deaths: number,
	score: number,
	streak: number,
	maxStreak: number,
}

-- 5단계: 경기 결과 (승리/패배/무승부 · 점수표 · 처치/사망/연속 처치)
export type MatchResult = {
	modeId: string,
	modeName: string,
	ranked: boolean, -- false = 연습장·중단(전적에 기록하지 않음)
	cancelled: boolean, -- 인원 부족 등으로 중단된 경기
	draw: boolean,
	winnerTeam: TeamId?,
	winnerUserIds: { number },
	topScore: number,
	teamScores: { [string]: number },
	players: { ScoreboardEntry },
	reason: string,
	durationSeconds: number,
}

-- 매치 전체 상태 스냅샷 (서버 MatchService가 소유 · 5단계 확장: 로비/점수/결과 포함)
export type MatchState = {
	Phase: MatchPhase,
	ModeId: GameModeId,
	MapId: MapId,
	RemainingSeconds: number,
	TimeLimitSeconds: number,
	ScoreLimit: number,
	PlayerCount: number,
	StartedAt: number?,
	-- 5단계: 로비·점수·결과 UI가 이 스냅샷만 보고 표시합니다.
	MinPlayers: number,
	MaxPlayers: number,
	IsPractice: boolean,
	CountdownRemaining: number, -- Countdown 단계 남은 시간(초)
	TeamScores: { [string]: number }, -- 팀전 { TeamA, TeamB } · 개인전·연습장은 빈 표
	Scoreboard: { ScoreboardEntry }, -- 참가자별 점수판 (점수 내림차순)
	Participants: { number }, -- 참가(PLAY) 중인 UserId 목록
	Result: MatchResult?, -- Ended·Result 단계에서 결과
	SessionRecords: { SessionRecord }?, -- 6.2: 서버 세션 누적 기록(연결된 플레이어 승·패·처치·사망 — 없으면 빈 표)
}

-- 에너지 서비스가 돌려주는 내부 상태 (서버 전용 · 3단계 확장)
export type EnergyEntry = {
	Current: number,
	Max: number,
	LastSpentAt: number,
	ShieldActive: boolean,
	ShieldExpiresAt: number,
	ShieldCooldownUntil: number, -- 3단계: 실드가 끝난 뒤 이 시각까지 재사용 불가
	Tokens: number, -- 3단계: 실드 요청 토큰 버킷 잔량
	LastRefillAt: number, -- 3단계: 토큰 버킷 마지막 충전 시각
	ChargingZoneLabel: string?, -- 3단계: 플레이어가 들어 있는 충전 구역 "A"|"B"|"C" (밖이면 nil)
	ChargingZoneName: string?, -- 3단계: 구역 표시 이름("중앙 광장" 등)
	ZoneRegenPerSecond: number, -- 3단계: 현재 구역의 추가 회복량(/s) · 밖이면 0
	LastRegenRate: number, -- 3단계: 마지막 update에서 실제 적용된 초당 총 회복량(0 = 회복 없음)
}

-- ────────────────────────────────────────────────────────────────
-- Remote 요청 / 응답
-- ────────────────────────────────────────────────────────────────

export type ActionRequest = {
	action: ActionName,
	payload: { [string]: any }?,
	clientTime: number,
}

export type ActionResponse = {
	ok: boolean,
	code: string,
	action: string?,
	message: string?,
	distance: number?,
	dashCooldownRemaining: number?,
	energy: number?,
	maxEnergy: number?,
	-- 3단계: 실드·차단 응답
	shieldActive: boolean?,
	shieldRemaining: number?,
	shieldCooldownRemaining: number?,
	blocked: boolean?,
	damage: number?,
	-- 4단계: 발사·무기 교체·충전 응답
	weaponId: string?,
	hit: boolean?,
	killed: boolean?,
	targetUserId: number?,
	chargeRatio: number?,
	chargeStage: number?,
	charging: boolean?,
	direction: Vector3?,
	cooldownRemaining: number?,
}

-- 클라이언트가 보내는 "의도" — 서버가 반드시 검증한 뒤에만 처리합니다.
export type FireIntent = {
	weaponId: WeaponId,
	-- 조준 방향(단위 벡터)과 시점. 서버는 이 값을 그대로 믿지 않고 사거리·각도·에너지를 검증합니다.
	origin: Vector3,
	direction: Vector3,
	clientTime: number,
}

export type DashIntent = {
	-- 방향은 클라이언트가 보낸 표({ X, Y, Z })입니다. 서버는 이 값을 그대로 믿지 않고
	-- 유한한 수인지 · 길이가 너무 크지 않은지(과대 길이) 확인한 뒤 수평 단위 벡터로 정규화합니다.
	direction: Vec3,
	clientTime: number,
}

export type SprintIntent = {
	sprinting: boolean,
	clientTime: number,
}

-- 서버 → 클라이언트 PlayerStateChanged 로 실려 가는 상태 (3단계 확장)
export type PlayerStateUpdate = {
	userId: number,
	energy: number,
	maxEnergy: number,
	shieldActive: boolean,
	shieldRemaining: number?, -- 3단계: 실드 남은 유지 시간(초), 비활성이면 0
	shieldCooldownRemaining: number?, -- 3단계: 실드 재사용 대기 남은 시간(초), 활성 중이면 0
	dashAvailable: boolean?, -- 3단계: 지금 대시를 쓸 수 있는가(쿨다운 종료 + 에너지 ≥ 25)
	shieldAvailable: boolean?, -- 3단계: 지금 실드를 켤 수 있는가(비활성 + 쿨다운 종료 + 에너지 ≥ 40)
	-- 4단계: 무기·공격 상태·점수
	weaponId: string?, -- 현재 장착 무기 id
	charging: boolean?, -- CHARGER 충전 중인가
	chargeRatio: number?, -- 서버 기준 충전 비율(0~1)
	chargeStage: number?, -- 충전 단계(0~3 · 3 = 완충)
	attackState: string?, -- "ready" | "cooldown" | "charging" | "noEnergy"
	attackCooldownRemaining: number?, -- 현재 무기 쿨다운 남은 시간(초)
	kills: number?,
	deaths: number?,
	score: number?,
	streak: number?,
	maxStreak: number?,
	chargingZoneId: string?, -- 3단계: "A"|"B"|"C"|nil
	chargingZoneName: string?, -- 3단계: 구역 표시 이름 또는 nil
	chargingRate: number?, -- 3단계: 구역 안에서 적용되는 초당 총 회복량(기본 10 + 구역 회복량), 밖이면 0
	zoneRegenPerSecond: number?, -- 3단계: 구역 자체의 추가 회복량(30/20/20), 밖이면 0
	isCharging: boolean?, -- 3단계: 구역 안이고 에너지가 최대치 미만이라 실제로 회복 중인가
	sprinting: boolean?,
	dashing: boolean?,
	moveMode: string?,
	dashCooldownRemaining: number?,
}

-- 서버 MovementService가 돌려주는 이동 상태 스냅샷 (서버 전용)
export type MovementSnapshot = {
	Sprinting: boolean,
	Dashing: boolean,
	MoveMode: string,
	DashCooldownRemaining: number,
	Airborne: boolean,
}

export type CombatFeedback = {
	kind: FeedbackKind,
	attackerUserId: number?,
	targetUserId: number?,
	weaponId: WeaponId?,
	damage: number?,
	position: Vector3?,
	-- 4단계: 누구에게 보내는 알림인지(attacker·defender·victim), 실드 차단 여부, 연속 처치·이름
	role: string?,
	blocked: boolean?,
	streak: number?,
	killerName: string?,
	victimName: string?,
	message: string?,
}

-- 4단계: 플레이어별 전투 기록 (ScoreService가 서버에서 관리)
export type ScoreStats = {
	UserId: number,
	DisplayName: string,
	kills: number,
	deaths: number,
	score: number,
	streak: number,
	maxStreak: number,
	damageDealt: number,
	shotsFired: number,
	shotsHit: number,
	shieldBlocks: number,
}

-- 4단계: 처치 알림(킬피드) 1건
export type KillFeedEntry = {
	killerUserId: number?,
	killerName: string,
	victimUserId: number?,
	victimName: string,
	weaponId: string?,
	streak: number,
	scoreAwarded: number,
}

-- ────────────────────────────────────────────────────────────────
-- 저장 데이터 (DataStore · SchemaVersion 1)
-- ────────────────────────────────────────────────────────────────

export type ProfileStats = {
	MatchesPlayed: number,
	Wins: number,
	Kills: number,
	Deaths: number,
}

export type ProfileSettings = {
	SfxEnabled: boolean,
	MusicEnabled: boolean,
}

export type ProfileData = {
	SchemaVersion: number,
	PulseColor: string,
	Stats: ProfileStats,
	Settings: ProfileSettings,
}

-- ────────────────────────────────────────────────────────────────
-- 6단계: 사운드 · 애니메이션 · 연출 · 로비 무대 설정 구조 (Config와 같은 모양)
-- ────────────────────────────────────────────────────────────────

export type SoundSpec = {
	SoundId: string, -- "" = 미연결(재생 건너뜀) · "rbxassetid://숫자" 또는 "rbxasset://경로"
	Volume: number, -- 0~1
	Cooldown: number, -- 같은 소리 최소 재생 간격(초)
	Looped: boolean?,
}

export type SoundSettings = {
	MasterVolume: number,
	SfxVolume: number,
	MusicVolume: number,
	MaxInstancesPerKey: number,
}

export type AnimationsConfig = {
	UseDefaultAnimate: boolean,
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

export type EffectsConfig = {
	MaxActiveParts: number,
	PoolPartBudget: number,
	CutoffDistance: number,
	DashAfterimageCount: number,
	DashAfterimageLifetime: number,
	DashAfterimageInterval: number,
	RingExpansionScale: number,
	RapidCameraShake: boolean,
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

export type LobbySpot = { X: number, Z: number }

export type LobbyStagePart = {
	Name: string,
	Role: string,
	Shape: string,
	Size: Vec3,
	Position: Vec3,
	Color: string,
	Material: string,
	Transparency: number?,
	Rotation: Vec3?,
	PortalMode: string?,
	Surface: string?,
	WeaponId: string?,
	Label: string?,
	Sublabel: string?,
	AccentColor: string?,
}

export type LobbyPortalSpec = {
	ModeId: string,
	Title: string,
	Code: string,
	Tagline: string,
	Color: string,
	PadPosition: Vec3,
	TriggerRadius: number,
	TriggerHeight: number,
}

export type LobbyWeaponDisplay = {
	WeaponId: string,
	AccentColor: string,
}

export type LobbyConfig = {
	Center: Vec3,
	Size: Vec3,
	AtriumRadius: number,
	AtriumSegments: number,
	AtriumWallHeight: number,
	Spots: { LobbySpot },
	MaxStageParts: number,
	MaxLobbyStageParts: number,
	StageParts: { LobbyStagePart },
	Portals: { LobbyPortalSpec },
	WeaponDisplay: { LobbyWeaponDisplay },
	PortalTriggerInterval: number,
	PortalSelectCooldown: number,
	PortalIdleTransparency: number,
	PortalSelectedTransparency: number,
	PadIdleTransparency: number,
	PadSelectedTransparency: number,
	CoreLightColor: string,
	CoreLightRange: number,
	CoreLightBrightness: number,
	SignTextColor: string,
	SignStrokeColor: string,
	BoardTopCount: number,
	BoardTitle: string,
	BoardEmptyWaitingText: string,
	BoardEmptyRecordsText: string,
	SignTitle: string,
	PlayButtonText: string,
	CancelButtonText: string,
	LightColor: string,
	MaxPlayersDisplayed: number,
}

export type LightingPreset = {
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

export type AtmosphereSpec = {
	Density: number,
	Offset: number,
	Color: { number },
	Decay: { number },
	Glare: number,
	Haze: number,
}

export type LightingConfig = {
	Lobby: LightingPreset,
	Match: LightingPreset,
	LobbyAtmosphere: AtmosphereSpec,
}

-- 6단계 수정(v0.6.2): 서버 세션 누적 기록 1명 (DataService 메모리 프로필 기준 · DataStore 실연동 없음)
export type SessionRecord = {
	userId: number,
	displayName: string,
	matches: number,
	wins: number,
	losses: number,
	kills: number,
	deaths: number,
}

return Types
