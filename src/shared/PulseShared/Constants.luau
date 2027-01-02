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

Constants.Version = "0.6.4-phase6"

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

	-- 5단계: 서버 → 모든 클라이언트: 경기 결과 (승리/패배/무승부 · 점수표 · 처치/사망/연속 처치)
	MatchResult = "Pulse_MatchResult",
}

local Functions: NameTable = {
	-- 클라이언트 → 서버: 내 현재 상태 스냅샷 요청
	GetPlayerState = "Pulse_GetPlayerState",

	-- 클라이언트 → 서버: 현재 매치 상태 스냅샷 요청
	GetMatchState = "Pulse_GetMatchState",

	-- 5단계: 클라이언트 → 서버: 로비 요청 (모드 선택 · PLAY · 참여 취소 · 로비 복귀 · 다음 경기)
	--   서버가 요청 1건을 검증해 결과 표({ ok, code, ... })를 돌려줍니다. 요청 payload에 팀·점수 필드는 거부합니다.
	LobbyRequest = "Pulse_LobbyRequest",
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

-- 5단계: 매치 상태 8단계 (대기 → 인원 확인 → 경기 준비 → 카운트다운 → 경기 진행 → 경기 종료 → 결과 표시 → 로비 복귀)
--   · Idle     : 서버 대기 (참가자 없음)
--   · Waiting  : 로비 대기 + 인원 확인 (참가자를 받는 상태)
--   · Starting : 경기 준비 (팀 배정 · 스폰 지정 · 상태 초기화)
--   · Countdown: 카운트다운 (Config.Match.CountdownSeconds, 기본 3초 · 이동 고정)
--   · InProgress: 경기 진행
--   · Ended    : 경기 종료 (최종 점수 계산 · 승패 결정)
--   · Result   : 결과 표시 (결과 화면 · 자동/버튼 로비 복귀 대기)
--   · Returning: 로비 복귀 (다음 경기 참가자만 남기고 매치 상태 초기화)
Constants.MatchPhase = {
	Idle = "Idle",
	Waiting = "Waiting",
	Starting = "Starting",
	Countdown = "Countdown",
	InProgress = "InProgress",
	Ended = "Ended",
	Result = "Result",
	Returning = "Returning",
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

-- 5단계: 로비 요청 종류 (LobbyRequest RemoteFunction · payload는 아래 허용 키만)
Constants.LobbyActions = {
	SelectMode = "SelectMode", -- payload { modeId } — 허용된 모드만
	Play = "Play", -- payload { modeId? } — 모드 선택(선택) + 참가/준비
	Leave = "Leave", -- payload 없음 — 참가 취소 (대기열에서 나감)
	ReturnToLobby = "ReturnToLobby", -- payload 없음 — 결과 화면에서 로비로 복귀
	NextMatch = "NextMatch", -- payload 없음 — 결과 화면에서 다음 경기 참가 유지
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
	-- 5단계: 매치 · 맵
	MatchScore = "Pulse_MatchScore", -- 매치 점수 (처치 × 모드 KillPoints · 목표 15점)
	RespawnRemaining = "Pulse_RespawnRemaining", -- 리스폰까지 남은 시간(초), 살아 있으면 0
	MapPartRole = "Pulse_MapPartRole", -- GRID 맵 파트 역할 ("Boundary"|"Cover"|"SecondFloor"|"Ramp"|"Railing"|"Pillar"|"Barrier"|"Decor"|"Floor")
	-- 6단계: 로비 3D 전시 무대
	LobbyStageRole = "Pulse_LobbyStageRole", -- 로비 무대 파트 역할 (6.4: "Floor"|"Wall"|"Skylight"|"Ceiling"|"Trim"|"Pillar"|"CoreBase"|"CoreGlow"|"Core"|"CoreRing"|"Sign"|"Portal"|"PortalGlow"|"PortalPad"|"PortalSign"|"Platform"|"Stage"|"StageFrame"|"Pedestal"|"PedestalGlow"|"Case"|"Weapon"|"WeaponSign"|"Board"|"Inlay"|"Decor")
	-- 6단계 수정(v0.6.2): 로비 광장 포탈(선택 강조)
	LobbyPortalMode = "Pulse_LobbyPortalMode", -- 포탈 파트가 가리키는 모드 id ("FFA"|"Duel"|"Duo"|"Practice")
	LobbyPortalSelected = "Pulse_LobbyPortalSelected", -- 지금 선택된 터미널인가(boolean · 발광 패널·발판에 붙음)
	LobbyWeaponId = "Pulse_LobbyWeaponId", -- 6.3: 전시 구역 무기 파트가 가리키는 무기 id ("BLASTER"|"RAPID"|"CHARGER")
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
	-- 5단계: GRID 정식 맵
	GridMap = "Pulse_GridMap", -- Workspace.PulseGridMap 폴더 · GRID 바닥
	MapPart = "Pulse_MapPart", -- GRID 구성 파트 (벽·엄폐물·2층·램프·난간)
	Boundary = "Pulse_Boundary", -- 경기장 외곽 경계벽
	Ramp = "Pulse_Ramp", -- 2층 오르내리는 램프
	Railing = "Pulse_Railing", -- 2층 난간 (추락 방지)
	Pillar = "Pulse_Pillar", -- 기둥 엄폐물
	Barrier = "Pulse_Barrier", -- 통로 배리어 엄폐물
	-- 6단계: 로비 3D 전시 무대
	LobbyStage = "Pulse_LobbyStage", -- Workspace.PulseLobbyStage 폴더·파트
	-- 6단계 수정(v0.6.2): 로비 광장 포탈 파트
	LobbyPortal = "Pulse_LobbyPortal", -- 포탈 발광 패널·발판·안내판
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
	-- 5단계: 로비 · 팀 · 리스폰 · 이동 고정
	InvalidMode = "INVALID_MODE", -- 허용된 게임 모드가 아님
	MatchFull = "MATCH_FULL", -- 현재 모드 정원이 가득 참
	NotInLobby = "NOT_IN_LOBBY", -- 로비/결과 화면에서만 할 수 있는 요청 (지금 단계에서는 불가)
	FriendlyFire = "FRIENDLY_FIRE", -- 같은 팀(아군) 공격 차단 (피해 0 · 요청 거부)
	MoveLocked = "MOVE_LOCKED", -- 카운트다운/결과 화면 등 이동 고정 중
	-- 6단계: 플레이어 이탈로 경기 종료(남은 팀 승리) 시 결과 사유
	OpponentLeft = "OPPONENT_LEFT", -- 상대/팀원 이탈로 남은 플레이어(팀) 승리
}

Constants.Limits = {
	-- 1인당 초당 요청 상한 (서버가 토큰 버킷으로 검사). Config.Input.MaxActionsPerSecond · Config.Dash.RequestRateLimit와 같은 값을 씁니다.
	ActionBurstCapacity = 20,
	ActionRefillPerSecond = 20,
}

-- 6단계: 경기 종료 사유 (MatchResult.reason)
Constants.MatchEndReasons = {
	TimeUp = "TimeUp", -- 경기 시간 종료
	ScoreLimit = "ScoreLimit", -- 목표 점수 선도달
	NotEnoughPlayers = "NotEnoughPlayers", -- 인원 미달로 중단(개인전·연습장)
	OpponentLeft = "OpponentLeft", -- 1대1·2대2에서 이탈 → 남은 플레이어/팀 승리
	Practice = "Practice", -- 연습장 종료
	Manual = "Manual", -- 수동 종료
}

return Constants
