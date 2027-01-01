--!strict
--[[
	PULSE · Constants (Shared / ReplicatedStorage.PulseShared.Constants)
	────────────────────────────────────────────────────────────────────────
	코드 곳곳에 문자열을 흩뿌리지 않도록 "이름"을 한곳에 모아 둔 모듈입니다.

	  · Remotes      : RemoteEvent / RemoteFunction 이름과 준비(Ready) 속성 키
	  · MatchPhase   : 매치 상태 머신의 상태 이름
	  · Team         : 팀 식별자
	  · Actions      : 클라이언트 → 서버 요청 종류
	  · Attributes   : 플레이어·파트에 붙이는 속성(Attribute) 키
	  · Tags         : CollectionService 태그 (충전 구역, 스폰, 엄폐물 등)
	  · DataStore    : 저장소 이름·키 접두사·버전
	  · Errors       : 응답 코드 (문자열을 직접 쓰지 말고 여기서 가져옵니다)
	  · Limits       : 스팸 방지 등 서버 상한값

	순수 데이터만 두며, 다른 모듈을 require하지 않습니다.
]]

local Constants = {}

Constants.Version = "0.4.0-phase4"

-- ────────────────────────────────────────────────────────────────
-- Remote 이름
--   · 서버(Net.ensureAllRemotes)가 ReplicatedStorage.PulseRemotes 폴더 아래에
--     이 표에 있는 모든 Remote를 "없을 때만" 만듭니다.
--   · 새 Remote를 추가할 때는 여기 이름을 추가하고, 서버 init.server.luau에서 처리하세요.
--   · 같은 이름이 Events와 Functions 양쪽에 있으면 안 됩니다.
-- ────────────────────────────────────────────────────────────────

type NameTable = { [string]: string }

local Events: NameTable = {
	-- 클라이언트 → 서버: 대시·실드·발사·무기 변경·상태 요청 등 모든 "의도" 요청
	ActionRequest = "Pulse_ActionRequest",

	-- 서버 → 클라이언트: 요청 처리 결과 (성공/거부 코드)
	ActionResponse = "Pulse_ActionResponse",

	-- 서버 → 클라이언트: 매치 상태 변경 알림 (대기/시작/진행/종료)
	MatchStateChanged = "Pulse_MatchStateChanged",

	-- 서버 → 클라이언트: 플레이어 상태 변경 알림 (에너지·실드·무기·점수)
	PlayerStateChanged = "Pulse_PlayerStateChanged",

	-- 서버 → 클라이언트: 전투 연출용 피드백 (피격, 제거, 부활, 실드 차단 등)
	CombatFeedback = "Pulse_CombatFeedback",

	-- 4단계: 서버 → 모든 클라이언트: 처치 알림(킬피드 — 킬러/피해자/무기/연속 처치)
	KillFeed = "Pulse_KillFeed",

	-- 서버 → 클라이언트: 짧은 안내 문구 (알림)
	Notification = "Pulse_Notification",
}

local Functions: NameTable = {
	-- 클라이언트 → 서버: 내 현재 상태 스냅샷 요청
	GetPlayerState = "Pulse_GetPlayerState",

	-- 클라이언트 → 서버: 현재 매치 상태 스냅샷 요청
	GetMatchState = "Pulse_GetMatchState",
}

Constants.Remotes = {
	FolderName = "PulseRemotes",
	ReadyAttribute = "PulseNetReady",
	Events = Events,
	Functions = Functions,
}

-- ────────────────────────────────────────────────────────────────
-- 상태 · 팀 · 행동 이름
-- ────────────────────────────────────────────────────────────────

Constants.MatchPhase = {
	Idle = "Idle",
	Waiting = "Waiting",
	Starting = "Starting",
	InProgress = "InProgress",
	Ended = "Ended",
}

Constants.Team = {
	Free = "Free", -- 개인전·연습장 (팀 없음)
	TeamA = "TeamA",
	TeamB = "TeamB",
}

Constants.Actions = {
	Dash = "Dash",
	Sprint = "Sprint", -- 2단계: 달리기 시작/해제 (payload.sprinting = boolean)
	Shield = "Shield",
	Fire = "Fire", -- 4단계: 발사 (payload.direction = { X, Y, Z })
	SwitchWeapon = "SwitchWeapon", -- 4단계: 무기 교체 (payload.weaponId = "BLASTER"|"RAPID"|"CHARGER")
	ChargeStart = "ChargeStart", -- 4단계: CHARGER 충전 시작 (payload 없음 · 서버가 시작 시각을 기록)
	ChargeCancel = "ChargeCancel", -- 4단계: CHARGER 충전 취소 (발사하지 않고 해제)
	RequestState = "RequestState",
}

-- ────────────────────────────────────────────────────────────────
-- 인스턴스 속성(Attribute) · CollectionService 태그 키
--   2단계에서 MapService가 GRID를 만들 때 이 키로 표시하고,
--   서버·클라이언트가 같은 키로 찾습니다.
-- ────────────────────────────────────────────────────────────────

Constants.Attributes = {
	-- 플레이어(Player)에 붙는 값
	Energy = "Pulse_Energy",
	MaxEnergy = "Pulse_MaxEnergy",
	ShieldActive = "Pulse_ShieldActive",
	ShieldRemaining = "Pulse_ShieldRemaining", -- 3단계: 실드 남은 유지 시간(초)
	ShieldCooldown = "Pulse_ShieldCooldown", -- 3단계: 실드 재사용 대기 남은 시간(초)
	ChargingZone = "Pulse_ChargingZone", -- 3단계: "A"|"B"|"C"|"" (구역 밖)
	ChargingRate = "Pulse_ChargingRate", -- 3단계: 구역 추가 회복량(/s), 밖이면 0
	PulseColor = "Pulse_PulseColor", -- 3단계: 플레이어 개인 펄스 색 "#RRGGBB" (실드 구체 색)
	TeamId = "Pulse_TeamId",
	WeaponId = "Pulse_WeaponId",
	IsAlive = "Pulse_IsAlive",
	Sprinting = "Pulse_Sprinting",
	Dashing = "Pulse_Dashing",
	-- 4단계: 전투·점수 상태
	Charging = "Pulse_Charging", -- CHARGER 충전 중 여부(boolean)
	Kills = "Pulse_Kills", -- 처치 수
	Deaths = "Pulse_Deaths", -- 사망 수
	Score = "Pulse_Score", -- 점수
	Streak = "Pulse_Streak", -- 현재 연속 처치 수

	-- 맵 파트에 붙는 값
	ZoneId = "Pulse_ZoneId",
	ZoneLabel = "Pulse_ZoneLabel", -- 3단계: 충전 구역 "A"|"B"|"C"
	ZoneRegen = "Pulse_ZoneRegen",
	ZoneOccupied = "Pulse_ZoneOccupied", -- 3단계: 지금 이 구역을 쓰는 플레이어가 있는가(boolean)
	OccupiedCount = "Pulse_OccupiedCount", -- 3단계: 이 구역을 쓰는 플레이어 수(number)
	SpawnIndex = "Pulse_SpawnIndex",
	TestZonePart = "Pulse_TestZonePart",
	ShieldVisual = "Pulse_ShieldVisual", -- 3단계: 서버가 만든 3D 실드 구체 파트 표시
}

Constants.Tags = {
	Player = "Pulse_Player",
	EnergyZone = "Pulse_EnergyZone",
	SpawnPoint = "Pulse_SpawnPoint",
	Cover = "Pulse_Cover",
	SecondFloor = "Pulse_SecondFloor",
	TestZone = "Pulse_TestZone",
	TestWall = "Pulse_TestWall",
	ShieldVisual = "Pulse_ShieldVisual", -- 3단계: 3D 실드 구체 파트
}

-- ────────────────────────────────────────────────────────────────
-- 저장(DataStore) 설정 — 2단계 이후 실연동
--   · StoreName은 한 번 정하면 저장 데이터가 있는 한 바꾸지 않습니다.
--   · 저장 구조가 바뀌면 SchemaVersion을 올리고 DataService.sanitize에서 변환합니다.
-- ────────────────────────────────────────────────────────────────

Constants.DataStore = {
	StoreName = "Pulse_PlayerData_v1",
	SchemaVersion = 1,
	KeyPrefix = "Player_",
	AutosaveIntervalSeconds = 120,
	MaxRetries = 3,
	RetryDelaySeconds = 1,
}

-- ────────────────────────────────────────────────────────────────
-- 응답 코드 (ActionResponse.code)
-- ────────────────────────────────────────────────────────────────

Constants.Errors = {
	Ok = "OK",
	Accepted = "ACCEPTED",
	UnknownAction = "UNKNOWN_ACTION",
	InvalidPayload = "INVALID_PAYLOAD",
	InvalidDirection = "INVALID_DIRECTION", -- 2단계: 방향 벡터가 NaN/Inf/0/과대 길이/수직 전용
	RateLimited = "RATE_LIMITED",
	NotInMatch = "NOT_IN_MATCH",
	Dead = "DEAD",
	NoCharacter = "NO_CHARACTER", -- 2단계: 캐릭터/Humanoid/HumanoidRootPart가 아직 없음
	NotEnoughEnergy = "NOT_ENOUGH_ENERGY",
	OnCooldown = "ON_COOLDOWN",
	AlreadyDashing = "ALREADY_DASHING", -- 2단계: 대시가 이미 진행 중
	DashBlocked = "DASH_BLOCKED", -- 2단계: 바로 앞에 벽이 있어 안전 거리를 확보할 수 없음
	AirDashDisabled = "AIR_DASH_DISABLED", -- 2단계: 공중 대시가 설정으로 꺼져 있음
	AlreadyShielded = "ALREADY_SHIELDED", -- 3단계: 실드가 이미 켜져 있음
	ShieldBlocked = "SHIELD_BLOCKED", -- 3단계: 실드가 공격을 막음(피해 0, blocked = true)
	InvalidWeapon = "INVALID_WEAPON",
	BadPlayerCount = "BAD_PLAYER_COUNT",
	AlreadyRunning = "ALREADY_RUNNING",
	NotRunning = "NOT_RUNNING",
	ServerOnly = "SERVER_ONLY",
	-- 1~2단계에서 구현하지 않은 Action 호환 코드(값 유지 — 기존 문서·테스트 참조)
	NotImplemented = "NOT_IMPLEMENTED_PHASE_2",
	-- 3단계에서도 구현하지 않은 Action(Fire·SwitchWeapon — 4단계 전투)에 이 코드로 응답합니다.
	NotImplementedPhase3 = "NOT_IMPLEMENTED_PHASE_3",
}

Constants.Limits = {
	-- 1인당 초당 요청 상한 (서버가 토큰 버킷으로 검사). Config.Input.MaxActionsPerSecond · Config.Dash.RequestRateLimit와 같은 값을 씁니다.
	ActionBurstCapacity = 20,
	ActionRefillPerSecond = 20,
}

return Constants
