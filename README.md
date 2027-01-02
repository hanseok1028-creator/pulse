# PULSE

> **3D 멀티플레이 경쟁 게임** — Roblox Studio / Luau / Rojo
> 현재 버전: **v0.5.0-phase5** · **5단계(GRID 3D 맵·게임 모드 4종·매치 시스템·팀 배정/팀킬 방지·리스폰·승패 판정·로비/결과 UI) 완료**

PULSE는 펄스 에너지(최대 100)로 **대시(25)** 와 **실드(40)** 를 쓰고, 성격이 다른 **무기 3종(BLASTER · RAPID · CHARGER)** 으로 싸우는 Roblox 3D 멀티플레이 경쟁 게임입니다. 모바일을 우선 설계하고 PC도 함께 지원합니다.

**5단계에서 새로 동작하는 것**

- **GRID 3D 경기장 (`MapService.buildGridMap`, `Workspace.PulseGridMap`)** — 160×112×32 studs 소형 아레나. 바닥(160×112, 윗면 Y=0) · 외곽 경계벽 4(높이 26, 2층에서도 이탈 불가) · 남북 **2층 전망대 2**(윗면 Y=14) · **램프 4**(경사 30.26°) · 2층 난간 10 · 엄폐물(광장 커버 4 · 기둥 6 · 통로 배리어 4 · 측면 크레이트 4) · 네온 장식 스트립 4 — 구성 파트 **42개**(바닥·스폰 표시·충전 원판 포함 약 50개, 모바일 최적화). 스폰 8곳은 바닥 표시 원판(`SpawnPad_1..8`, 시각 전용)으로 분산 배치, 충전 구역 A(중앙)·B(좌)·C(우)은 GRID 안에서 기존 `EnergyService` 판정과 그대로 연결됩니다. 엄폐물·벽은 모두 Anchored · CanCollide라 기존 `RespectCanCollide` 레이캐스트가 벽 너머 공격을 막습니다.
- **게임 모드 4종 + 승리 조건 (`Config.Modes` · `Config.Match`)** — **개인전 FFA**(2~8명) · **1대1 DUEL**(정확히 2명 · TeamA/B) · **2대2 TEAM2V2(Duo)**(정확히 4명 · 2명씩 두 팀) · **연습장 PRACTICE**(1명 · 시간·점수 제한 없음 · 리스폰 1초 · 전적 미기록). 경쟁 3모드는 모두 **경기 시간 180초(3분) · 목표 점수 15점 · 처치 1점(`KillPoints = 1`) · 리스폰 3초**. 목표 점수 선도달 시 즉시 승리(`ScoreLimit`), 시간 종료 시 점수 높은 쪽 승리(`TimeUp`), 동점이면 **무승부**.
- **매치 상태 8단계 (`MatchService`)** — `Idle`(대기) → `Waiting`(로비 대기 · 인원 확인) → `Starting`(경기 준비: 팀 배정 · 스폰 지정 · 상태/무기/에너지 초기화) → `Countdown`(3초 카운트다운 · 이동 고정) → `InProgress`(경기 진행) → `Ended`(경기 종료: 최종 점수·승패 결정) → `Result`(결과 표시 · 10초 자동/버튼) → `Returning`(로비 복귀). 인원이 부족하면 자동으로 시작하지 않고 대기 유지, 인원이 충족되면 서버가 자동으로 카운트다운을 시작합니다.
- **팀 배정 · 팀킬 방지** — 2대2는 참가 순서대로 자동 2:2(TeamA/TeamB), 1대1은 A/B. 같은 팀은 `findTarget` 대상 탐색에서 제외하고, 사선에 아군이 먼저 걸리면 `requestFire`가 `FRIENDLY_FIRE`로 요청 자체를 거부(에너지 미소모 · 피해 0 · 발사 없음), `validateHit`도 같은 팀이면 `(false, 0, FRIENDLY_FIRE, false)`. 개인전·연습장은 팀이 없어 적용되지 않습니다. 리스폰해도 팀 유지, 진행 중 끊겼다 같은 UserId로 돌아오면 팀·점수·스폰 복구.
- **리스폰 시스템** — 처치되면 모드 `RespawnSeconds`(3초 · 연습장 1초) 뒤 자동 리스폰. 위치는 `chooseRespawnSpawn`이 **적(상대 팀·개인전 전원)과 가장 먼 스폰**을 선택(`Config.Match.RespawnMinEnemyDistance = 24`). 리스폰 시 에너지·실드·무기 상태 초기화(충전 취소·쿨다운 정리), 경기 종료 시 리스폰 예약 제거.
- **로비 · 경기 HUD · 결과 UI (모바일 가로·PC 공통)** — `LobbyController`: 모드 4종 선택(선택 모드 강조) · 현재 선택 모드 설명 · 대기 인원/최소·최대 · 카운트다운 · **PLAY** · **연습장 입장** · **참여 취소**. `HudController` 추가: 왼쪽 위 **매치 정보 줄**(모드 · 남은 시간 · 개인전 `점수 N / 15 · 순위` 또는 팀전 `우리 팀 N : M 상대 팀`) · 가운데 큰 **카운트다운 숫자**. `ResultController`: **승리/패배/무승부**(연습 완료·경기 중단 별도) · 최종 점수 · 플레이어별 **처치 · 사망 · 연속 처치(최고) · 점수** 표 · **로비 복귀** · **다음 경기**.
- **로비 보안 (`LobbyService` · `LobbyRequest` RemoteFunction)** — 모든 로비 요청을 서버가 검증: 허용된 모드(`Config.Modes`)만, 요청 표·payload 허용 키만(`team`·`score`·`kills`·`teamId` 등 조작 필드 즉시 `INVALID_PAYLOAD`), `clientTime` NaN/Inf 거부. 경기 진행 중에는 **참가자만** 행동 요청 허용(관전자 `NOT_IN_MATCH`), 종료 후 공격·충전 요청 차단(`NOT_IN_MATCH`), `CharacterAutoLoads = false`로 입장·부활을 서버가 직접 관리.
- **4단계 유지** — 무기 3종·서버 전투 판정·실드 연동·처치/점수·킬 피드·이동/대시/실드/에너지·충전 구역·모바일/PC 조작 모두 그대로 동작합니다.

**4단계에서 실제로 동작하는 것 (요약)**

- **무기 3종 (전원 동일 성능 · 강화 필드 없음)** — **BLASTER**(균형: 사거리 120 · 2.5/s(0.4초) · 피해 25 · 에너지 5) · **RAPID**(연사: 사거리 55 · 10/s(0.1초) · 피해 8 · 에너지 3 · 확산 3.5°) · **CHARGER**(충전: 사거리 200 · 0.8/s(1.25초) · 에너지 15 · 1.2초 충전 → 최소 20 / 풀 충전 60 · 충전 중 이동 속도 ×0.8)
- **서버 권위 발사 판정 (`CombatService.requestFire`)** — 토큰 버킷(초당 20) → 캐릭터·생존·매치 진행 → **무기별 쿨다운**(교체로 우회 불가) → 방향 검증(NaN/Inf/0/과대 길이 거부·단위 벡터 정규화) → 에너지 확인·차감 → 서버 충전 비율 → **서버 결정적 확산** → **벽/장애물 레이캐스트**(캐릭터 제외 · `RespectCanCollide`로 충전 구역·실드 비충돌 → 벽이 플레이어보다 먼저 맞으면 피해 0) → 대상 탐색(조준선 2.4 studs 안 가장 가까운 다른 생존 플레이어 · 본인 제외) → `validateHit` → `Humanoid:TakeDamage(damage)`
- **CHARGER 서버 충전** — `ChargeStart` 때 서버가 시작 시각을 기록(클라이언트 시각·`charge` 값 불신). `Fire` 때 `(지금 − 시작) / 1.2초`를 0~1로 클램프해 피해(20 → 60, 제곱 곡선: 25%→22.5 · 50%→30 · 100%→60)와 단계(0·1단계·2단계·완충)를 계산. 무기 교체·취소·대시·사망·퇴장 시 충전 취소 + 이동 속도 원복
- **실드 연동** — 실드 활성 중 대상은 피해 0 · `blocked = true` · `SHIELD_BLOCKED`. **공격자**에게 `ShieldBlocked(role="attacker", "실드에 막힘!")`, **방어자**에게 `ShieldBlocked(role="defender", "공격 방어!")` 피드백 + 방어 기록(`shieldBlocks`). 실드가 끝나면 정상 피해
- **처치·점수 (`ScoreService`, 신규 · 서버 관리)** — 플레이어별 `kills` · `deaths` · `score`(처치 100) · `streak` · `maxStreak` · `damageDealt` · `shotsFired` · `shotsHit` · `shieldBlocks`. 처치는 `IsDead`로 **1회만** 기록(중복 방지), 자해·자살은 처치/점수/연속 미지급. **킬 피드**(`KillFeed` RemoteEvent) + `Eliminated` 방송 + **경기 종료 통계**(`getSummary` · `snapshotSummary` · `MatchService.getSummary`)
- **요청 검증 (`ActionService`)** — `Fire` payload 허용 키는 **`direction` 하나**뿐. `damage` · `hitPlayer` · `charge` · `energy` 같은 조작 필드는 즉시 `INVALID_PAYLOAD`(에너지·상태 변화 없음). `SwitchWeapon`은 `weaponId`만, `ChargeStart`/`ChargeCancel`은 빈 payload. 잘못된 무기 `INVALID_WEAPON`, 토큰 버스트 `RATE_LIMITED`, 죽은 플레이어 `DEAD`, 캐릭터 없음 `NO_CHARACTER`
- **PC 조작** — WASD · Space(기본), Shift 달리기, Q 대시, E 실드, **마우스 좌클릭 공격**(BLASTER 1발 · RAPID 누르는 동안 0.1초마다 연속 · CHARGER 누르면 충전·떼면 발사), **1/2/3 무기 교체**
- **모바일 조작** — 왼쪽 조이스틱, 오른쪽 점프 · 대시 · 실드(72px) + **공격 버튼(72px, `#EF4444`, 대시 왼쪽 — 비워 두었던 자리)** + **오른쪽 위 무기 칩 3개**(BLASTER/RAPID/CHARGER, 현재 무기 강조)
- **HUD** — 현재 무기 + 공격 상태(준비/쿨다운 N.N초/충전 중 N%/에너지 부족), **CHARGER 충전 게이지**(퍼센트·단계·완충 강조), **`처치 N · 사망 N · 점수 N · 연속 N`**, **킬 피드 3줄**(자동 페이드), **알림 문구**(실드에 막힘!/공격 방어!/피격!/처치!), **히트마커**(명중/처치!). 새 라벨은 `TextScaled`로 모바일 잘림 방지
- **연출 (`EffectsController`)** — 무기별 색·굵기 **발사 빔**(`TracerColor`/`TracerWidth`/`TracerLifetime`) + 총구 섬광, **히트 스파크**, **제거 폭발**, **실드 차단 소구**(`playShieldBlocked` 실제 호출) — 모두 Roblox 기본 `Part`, 외부 에셋 ID 없음
- **3단계 유지** — 실드(40 · 3.5초 유지 + 2.5초 대기 · 3D 실드 구체), 충전 구역 A/B/C(매 프레임 판정 · A 40/s · B·C 30/s · 점유 표시), 2단계 이동·대시·테스트 구역

아직 만들지 않은 것: 상점·스킨·랭크·공개 매치메이킹, DataStore 실연동(전적은 메모리 프로필만 갱신), 사운드, 카메라 흔들림. (로드맵은 [`docs/ROADMAP.md`](docs/ROADMAP.md))

---

## 1. 게임 핵심 설정

모든 수치는 [`src/shared/PulseShared/Config.luau`](src/shared/PulseShared/Config.luau) 한곳에 있습니다.

### 펄스 에너지

| 항목 | 값 |
|---|---|
| 최대 에너지 | **100** |
| 대시 1회 소모 | **25** (`Config.Energy.DashCost`, `Config.Dash`에는 중복 정의하지 않음) |
| 실드 1회 소모 | **40** (`Config.Energy.ShieldCost`) |
| 실드 유지 / 재사용 대기 | **3.5초** / **2.5초** (실드가 끝난 시점부터 대기) |
| 실드 3D 구체 | 지름 **7 studs** · 투명도 **0.55** · `ForceField` + `WeldConstraint` |
| 자동 충전 | 마지막 소모(대시·실드·발사) 후 **2.5초** 뒤부터 **10 / 초** |
| 충전 구역 추가 회복 | **A 중앙 30 / 초**, **B 좌 20 / 초**, **C 우 20 / 초** — 기본 자동 회복(10/s)에 합산 → A 40/s · B·C 30/s |
| 부활 시 에너지 | 100 |

### 무기 3종 (4단계 — 공정 밸런스 · 특징 분리)

| 무기 | 역할 | 피해(최소~최대) | 연사(발/초) | 쿨다운 | 사거리 | 에너지 | 확산 | 충전 시간 | 충전 중 이동 | 빔 색 / 굵기 | DPS(최대) |
|---|---|---|---|---|---|---|---|---|---|---|---|
| **BLASTER** 블래스터 | 균형형 | 25 | 2.5 | 0.4초 | 120 | 5 | 0.8° | — | ×1 | `#22D3EE` / 0.35 | 62.5 |
| **RAPID** 래피드 | 연속 공격형 | 8 | 10 | 0.1초 | 55 | 3 | 3.5° | — | ×1 | `#F59E0B` / 0.2 | 80 |
| **CHARGER** 차저 | 충전형 | **20 ~ 60** | 0.8 | 1.25초 | 200 | 15 | 0.2° | **1.2초** | **×0.8** | `#A78BFA` / 0.6 | 48 |

- **CHARGER 충전 피해 곡선**: `MinDamage 20 + (Damage 60 − 20) × 충전비율^2` (소수 첫째 자리 반올림) → 25% **22.5** · 50% **30** · 100% **60**. 완충 시 `ChargeFullColor`로 강조.
- **전투 공통 (`Config.Combat`)**: 조준 방향 길이 상한 2 · 명중 반경 **2.4 studs** · 충전 단계 경계 25% / 50% / 100% · 무기 교체 대기 **0.2초** · 확산 사용 `SpreadEnabled = true`.
- **점수 (`Config.Scoring`)**: 처치 1회 **100점** (자해·자살은 미지급).
- 무기별 발사 빔 색·굵기·표시 시간은 `Config.Weapons[id].TracerColor / TracerWidth / TracerLifetime`이며 `validate()`가 서로 다른 빔 색·밸런스(연사율·피해량·사거리 순서, DPS 2배 이하, CHARGER 최소 15~35·최대 ≥ 체력 50%)를 검사합니다.

### 실드 · 충전 구역 A/B/C (3단계)

| 구역 | Id | Label | 위치 (X, Z) | 반지름 / 높이 | 추가 회복 | 색 |
|---|---|---|---|---|---|---|
| **A 중앙 광장** | `CenterPlaza` | `A` | (0, 0) | 14 / 10 studs | **+30 / 초** (총 40/s) | `#22D3EE` |
| **B 좌측 통로** | `LeftLane` | `B` | (−36, 0) | 8 / 10 studs | **+20 / 초** (총 30/s) | `#A78BFA` |
| **C 우측 통로** | `RightLane` | `C` | (+36, 0) | 8 / 10 studs | **+20 / 초** (총 30/s) | `#F59E0B` |

- 3단계 테스트 구역(`Workspace.PulseTestZone`, 96×96 → X·Z −48~48) 안에서 실제로 들어가 볼 수 있도록 좌우 구역을 ±36에 두었습니다(높이 10은 구역 안에서 점프해도 판정 유지).
- 실드 균형: 100 에너지로 실드 2회(80)까지, 3회(120)는 불가. 지속 3.5초 + 대기 2.5초 = 최대 6초에 1회.

### 이동 · 펄스 대시 (2단계)

| 항목 | 설정 위치 | 값 |
|---|---|---|
| 걷기 속도 | `Config.Movement.WalkSpeed` | **16** |
| 달리기 속도 | `Config.Movement.SprintSpeed` | **22** |
| 점프 | `Config.Movement.JumpPower` / `UseJumpPower` | **50** / `true` |
| 공중 조작 참고값 | `Config.Movement.AirControl` | 1.0 (참고값, Roblox 기본 캐릭터에 대응 속성 없음) |
| 대시 속도 | `Config.Dash.Speed` | **70 studs/s** |
| 대시 지속 | `Config.Dash.Duration` | **0.2초** (→ 최대 **14 studs**) |
| 대시 쿨다운 | `Config.Dash.Cooldown` | **1.1초** (대시 시작 기준) |
| 벽 앞 안전 거리 | `Config.Dash.WallRayPadding` | **2.5 studs** |
| 공중 대시 | `Config.Dash.AllowAirDash` | `true` |
| 방향 벡터 길이 상한 | `Config.Dash.MaxDirectionMagnitude` | 2 |
| 요청 속도 상한 | `Config.Dash.RequestRateLimit` = `Config.Input.MaxActionsPerSecond` = `Constants.Limits.ActionRefillPerSecond` | **20 / 초** (버스트 20) |
| 대시 에너지 소모 | `Config.Energy.DashCost` | **25** |

`Config.Character.WalkSpeed` · `JumpPower` · `DashDistanceStuds` · `DashDurationSeconds` · `DashCooldownSeconds`는 위 `Movement` · `Dash` 값을 가리키는 **별칭**입니다. `default.project.json`의 `StarterPlayer` 값(`CharacterWalkSpeed 16` · `CharacterJumpPower 50` · `CharacterUseJumpPower true`)도 같으며 `tests/run_config_test.py`가 함께 검사합니다.

### 게임 모드 4종 (5단계 — 매치 흐름 연결)

| 모드 (Id) | 표시 이름 | 인원 | 팀 구조 | 목표 점수 | 시간 제한 | 처치 점수 | 리스폰 |
|---|---|---|---|---|---|---|---|
| **FFA** | 개인전 | 2 ~ 8명 | 팀 없음 | **15점** | **180초** | 1점 | 3초 |
| **Duel** | 1대1 | 정확히 2명 | 2팀 × 1명 (TeamA/B) | **15점** | **180초** | 1점 | 3초 |
| **Duo** (TEAM2V2) | 2대2 | 정확히 4명 | 2팀 × 2명 (자동 2:2) | **15점** | **180초** | 1점 | 3초 |
| **Practice** | 연습장 | 1명 | 팀 없음 | 없음 (0) | 없음 (0) | 0점 | **1초** |

- 승리 조건: 목표 점수(15)에 먼저 도달하면 즉시 승리(`ScoreLimit`) → 시간 종료 시 점수 높은 쪽 승리(`TimeUp`) → 동점이면 **무승부**.
- 매치 점수 = 처치 × 모드 `KillPoints`(1). 팀전은 같은 팀 점수를 합산합니다. 4단계 `ScoreService.score`(처치 100점 · 전투 기록용)는 그대로 유지하고, 매치 점수는 `MatchService`가 모드 `KillPoints` 기준으로 따로 셉니다.
- 연습장: 시간·점수 판정 없음 · 승패 없음 · 전적(DataService 메모리 프로필)에 기록하지 않음.
- 설정: `Config.Modes[id]` · 매치 규칙 `Config.Match = { CountdownSeconds = 3, ResultDisplaySeconds = 10, RespawnMinEnemyDistance = 24, SpawnMarkerSize = 4, SpawnMarkerHeight = 0.2, MaxMapParts = 160 }`.

### 첫 번째 맵 GRID (5단계 — 3D 본 구현)

| 항목 | 값 |
|---|---|
| 크기 | 가로(X) 160 × 높이(Y) 32 × 세로(Z) 112 studs · 바닥 윗면 Y=0 (두께 2) |
| 구조 | 중앙 광장(충전 A) · 좌우 통로(충전 B·C) · 남북 **2층 전망대 2**(윗면 Y=14 · 길이 88 · 폭 16) · **램프 4**(폭 8 · 경사 30.26° · X ±28) · 2층 난간 10 · 엄폐물 · 경계벽 4(높이 26) · 네온 스트립 4 |
| 엄폐물 | 광장 커버 4(5×3×5 · X·Z ±19) · 기둥 6(4×8×4 · X ±48, Z −24/0/24) · 통로 배리어 4(6×3×2 · X ±36, Z ±24 · 좌 보라/우 주황) · 측면 크레이트 4(6×3×4 · X ±64, Z ±24) |
| 스폰 지점 | 8곳 — 모서리 4(−64,−40 · 64,40 · 64,−40 · −64,40) + 남북 중앙 2(0,∓32) + 동서 중앙 2(±64,0) · 모두 지상 Y=4 · 중앙 광장 제외 |
| 에너지 충전 구역 | 3곳 — **A** 중앙 광장(0,0 · 반지름 14 · 30/초) · **B** 좌측 통로(−36,0 · 반지름 8 · 20/초) · **C** 우측 통로(+36,0 · 반지름 8 · 20/초) · 높이 10 |
| 구성 파트 수 | `Config.Maps.GRID.Parts` **42개** + 바닥 1 + 스폰 표시 원판 8 + 충전 원판 3 ≈ **54개** (Anchored · 장식 4개만 CanCollide=false · CanQuery=false) |
| 데이터·생성 | `Config.Maps.GRID` (Size · FloorColor · FloorThickness · SecondFloorHeight · EnergyZones · SpawnPoints · Parts) → `MapService.buildGridMap()`이 `Workspace.PulseGridMap` 생성. 파트 속성 `Pulse_MapPartRole`, 태그 `Pulse_MapPart` · `Pulse_Boundary/Cover/SecondFloor/Ramp/Railing/Pillar/Barrier` · `Pulse_SpawnPoint` |
| 2단계 테스트 구역 | `Config.TestZone` · `MapService.buildTestZone()`은 그대로 유지(정식 서버 init은 GRID를 만듭니다) |

### 2단계 테스트용 구역 (`Config.TestZone` → `Workspace.PulseTestZone`)

| 파트 | 역할 | 크기 | 위치 | 색/재질 |
|---|---|---|---|---|
| TestFloor | 바닥(윗면 Y=0) | 96 × 2 × 96 | (0, -1, 0) | #334155 · Concrete |
| TestWall_Front | 벽 | 24 × 10 × 2 | (0, 5, -16) | #475569 · Concrete |
| TestWall_Side | 벽 | 2 × 10 × 24 | (-24, 5, 0) | #475569 · Concrete |
| TestCover_A | 엄폐물 | 6 × 5 × 6 | (12, 2.5, 6) | #0EA5E9 · SmoothPlastic |
| TestCover_B | 엄폐물 | 8 × 3 × 4 | (-10, 1.5, 10) | #22D3EE · SmoothPlastic |
| TestBoundary_North/South | 경계벽 | 96 × 12 × 2 | (0, 6, ∓47) | #1E293B · Concrete |
| TestBoundary_West/East | 경계벽 | 2 × 12 × 96 | (∓47, 6, 0) | #1E293B · Concrete |
| TestSpawn | SpawnLocation | 12 × 1 × 12 | (0, 0.5, 20) | #22D3EE · SmoothPlastic |

파트에는 `CollectionService` 태그 `Pulse_TestZone` / `Pulse_TestWall` / `Pulse_Cover`와 속성 `Pulse_TestZonePart`(역할)가 붙습니다.

### 3단계 충전 구역 시각 파트 (`Workspace.PulseEnergyZones`)

`MapService.buildEnergyZones()`가 `Config.Maps.GRID.EnergyZones`를 읽어 Play 때마다 만듭니다.

| 파트 | 내용 |
|---|---|
| `EnergyZone_A` / `_B` / `_C` | `Shape = Cylinder`를 90° 돌린 바닥 네온 원판(두께 0.2 studs, 지름 = 반지름×2). `Anchored = true` · `CanCollide = false` · `CanTouch = false` · `CanQuery = false` · `CastShadow = false` |
| 속성 | `Pulse_ZoneId` · `Pulse_ZoneLabel`(`A`/`B`/`C`) · `Pulse_ZoneRegen`(30/20/20) · `Pulse_OccupiedCount` · `Pulse_ZoneOccupied` |
| 태그 | `Pulse_EnergyZone` |
| `ZoneGlow` (PointLight) | 비어 있을 때 0.4 → 사용 중이면 2.2, 범위 = 반지름 + 6 |
| `ZoneLabel` (BillboardGui + TextLabel) | `A · 충전 +30/s` → 사용 중이면 `A · 충전 +30/s · 사용 중 1명` |
| 원판 투명도 | 비어 있을 때 0.5 → 사용 중이면 0.15 |

---

## 2. 조작법 (4단계)

### PC

| 동작 | 키 | 처리 |
|---|---|---|
| 이동 | `W` `A` `S` `D` (화살표도 가능) | Roblox 기본 캐릭터 이동 그대로 |
| 점프 | `Space` | Roblox 기본 점프 그대로 (JumpPower 50) |
| 달리기 | `LeftShift` / `RightShift` 누르는 동안 | `ActionRequest` Sprint(true/false) → 서버가 `Humanoid.WalkSpeed` 22 ↔ 16 |
| 대시 | `Q` | `ActionRequest` Dash(방향) → 서버 검증 → 에너지 25 차감 후 서버가 이동 |
| 실드 | `E` | `ActionRequest` Shield(payload 없음) → 서버 검증(토큰·생존·중복·재사용 대기·에너지 40) → 40 차감 + 3.5초 활성 + 3D 구체 |
| **공격** | **마우스 왼쪽 버튼** (`MouseButton1`) | 누르기: BLASTER 1발 / RAPID 누르는 동안 0.1초마다 연속 / CHARGER `ChargeStart`(충전) → 떼면 `Fire`. 방향은 카메라가 보는 3D 단위 벡터 |
| **무기 교체** | **`1` `2` `3`** | `1`=BLASTER · `2`=RAPID · `3`=CHARGER (`SwitchWeapon`). 교체 대기 0.2초 |

- 대시 방향: ①지금 이동 중이면 그 방향(수평) → ②멈춰 있으면 카메라가 보는 방향(수평) → ③둘 다 없으면 -Z.
- 창 포커스를 잃으면 Shift 달리기·공격 버튼 누름 상태는 자동으로 풀립니다.
- PC 왼쪽 아래 키 안내: `WASD 이동 · Shift 달리기 · Q 대시 · E 실드 · 좌클릭 공격 · 1/2/3 무기 · Space 점프`

### 모바일 (가로 화면 우선, `UserInputService.TouchEnabled`)

| 동작 | 위치 | 설명 |
|---|---|---|
| 이동 | 왼쪽 아래 **가상 조이스틱** | 터치 드래그(아날로그) → 카메라 기준 상대 방향으로 `Humanoid:Move`, 놓으면 복귀. 데드존 12% |
| 점프 | 오른쪽 아래 **점프** 버튼 (72px) | 누르면 `Humanoid.Jump = true` |
| 대시 | 점프 왼쪽 **대시** 버튼 (72px) | 누르면 Dash 요청. 쿨다운 중 남은 초 + 어두운 오버레이, 에너지 <25이면 "부족" + 붉은 글자 |
| 실드 | **점프 바로 위** 실드 버튼 (72px · `#A78BFA`) | 활성 중 강조 테두리 + 남은 유지 시간, 재사용 대기 중 남은 초 + 오버레이, 에너지 <40이면 "부족" |
| **공격** | **대시 왼쪽** 공격 버튼 (72px · `#EF4444`) | 누르면 BLASTER 1발 / RAPID 누르는 동안 연속 / CHARGER 누르면 충전(퍼센트 표시)·떼면 발사. 충전 중에는 `#A78BFA`, 쿨다운 숫자·"부족" 표시 |
| **무기 교체** | **오른쪽 위 무기 칩 3개** (`블래스터`/`래피드`/`차저`) | 누르면 `SwitchWeapon`. 현재 장착 무기는 `WeaponChipActiveColor(#22D3EE)`로 강조 |

- 버튼·조이스틱 크기는 `Config.UI.TouchButtonSize = 72`(≥64px 요구 충족 · 공격 버튼 포함) · `JoystickRadius = 56` · `JoystickKnobSize = 48` · 무기 칩 `72 × 30`(5단계: 가운데 에너지 바와 겹치지 않게 78→72).
- 화면 크기가 바뀌면 `UIScale`을 다시 계산합니다(기준 0.9~1.25배). Studio 에뮬레이터에서 `TouchEnabled = true`이면 모바일 UI가 보입니다.
- **기본 Roblox 모바일 컨트롤 처리**: 우리 조이스틱·버튼이 기본 TouchGui와 겹치지 않도록 `PlayerModule:GetControls():Disable()`로 기본 컨트롤을 끕니다. 카메라 터치 회전은 Roblox 기본 CameraModule이 담당합니다.

### 로비 · 경기 · 결과 화면 (5단계 — 모바일 가로·PC 공통)

| 화면 | 내용 | 서버 요청 |
|---|---|---|
| **로비** (`LobbyController` · Game 시작 시 자동 표시) | 모드 버튼 4개(개인전 · 1대1 · 2대2 · 연습장 — 각 361×58px · 선택 모드 강조) · 현재 선택 모드 설명 · 대기 인원/최소·최대 · `경기 시작까지 N초` · **PLAY**(250×56px) · **연습장 입장**(230×56px) · **참여 취소**(참가 중일 때만) | `LobbyRequest` RemoteFunction: `SelectMode { modeId }` · `Play { modeId }` · `Leave` |
| **카운트다운** | 화면 가운데 큰 숫자 3 → 2 → 1 (`HudController.setCountdown`), 이동 고정(서버가 Humanoid 걸음·점프 0 + `MovementService.setMoveLocked(true)`) | — (서버 자동) |
| **경기 HUD** | 왼쪽 위 매치 정보 줄 `개인전 · 02:35 · 점수 3 / 15 · 1위` 또는 `2대2 · 02:35 · 우리 팀 7 : 5 상대 팀`, 아래 처치/사망/연속 처치 · 가운데 에너지 바·실드·무기·대시·실드·충전 상태(4단계 그대로) | — |
| **결과** (`ResultController`) | **승리! / 패배 / 무승부** (+ 연습 완료 · 경기 중단) · 최종 점수(우리 팀 : 상대 팀 또는 내 점수·최고 점수) · 경기 시간 · 8행 점수표(플레이어 · 팀 · 처치 · 사망 · 연속 처치(최고) · 점수 · 내 행 강조) · **로비 복귀**(210×54px) · **다음 경기**(210×54px) | `LobbyRequest`: `ReturnToLobby` · `NextMatch` |

- 로비·카운트다운·결과 화면에서는 조작(입력)·HUD·터치 버튼을 숨기고(서버도 공격을 막음), 경기 진행 중에만 HUD와 이동·공격·대시·실드 버튼이 보입니다.
- 결과 화면은 10초(`Config.Match.ResultDisplaySeconds`) 뒤 자동으로 로비로 돌아가며, 참가자가 **로비 복귀**/**다음 경기**를 모두 누르면 기다리지 않고 바로 로비로 이동합니다. **다음 경기**를 누른 인원이 모자라면 로비에서 다시 PLAY를 누르면 됩니다.
- 옛 방식(Studio Command Bar에서 `MatchService.registerPlayer`/`startMatch` 호출)은 더 이상 필요 없습니다 — **Play → 로비에서 모드 선택 → PLAY** 로 매치가 시작됩니다.

### 매치 · 로비 응답 코드 (5단계 추가 `Constants.Errors`)

| 코드 | 의미 |
|---|---|
| `INVALID_MODE` | `Config.Modes`에 없는 모드 선택 |
| `MATCH_FULL` | 현재 모드 정원이 가득 참 |
| `NOT_IN_LOBBY` | 로비/결과 화면에서만 가능한 요청을 다른 단계에서 보냄 |
| `FRIENDLY_FIRE` | 팀전에서 같은 팀(아군) 공격 차단 — 피해 0 · 요청 거부 |
| `MOVE_LOCKED` | 카운트다운·경기 종료·결과 화면 동안 이동 고정 |

### 공격 · 전투 응답 코드 (`Constants.Errors`)

| 코드 | 의미 |
|---|---|
| `INVALID_PAYLOAD` | 허용되지 않은 payload 키(예: Fire에 `damage=999` · `charge=1.0` · `hitPlayer` · `energy`), 또는 조작 값 — 에너지·상태 변화 없음 |
| `INVALID_DIRECTION` | 방향이 NaN/Inf/0/과대 길이/형식 오류 |
| `INVALID_WEAPON` | 없는 무기 id, 숫자 weaponId, 또는 충전 무기가 아닌데 `ChargeStart` |
| `NOT_ENOUGH_ENERGY` | 에너지 부족(대시 25 · 실드 40 · 무기별 EnergyCost) |
| `ON_COOLDOWN` | 무기별 쿨다운 / 실드 재사용 대기 / 무기 교체 대기 0.2초 / 대시 쿨다운 |
| `SHIELD_BLOCKED` | **실드 활성 중인 대상에게 공격이 막힘 — 피해 0 · `blocked = true`** |
| `RATE_LIMITED` | 토큰 버킷(초당 20회) 초과 |
| `DEAD` / `NO_CHARACTER` / `NOT_IN_MATCH` | 사망 / 캐릭터 없음 / 매치 진행 중 아님 |
| `ALREADY_SHIELDED` / `ALREADY_DASHING` / `DASH_BLOCKED` / `AIR_DASH_DISABLED` | 2~3단계 대시·실드 거부 코드 (유지) |

---

## 3. 폴더 구조

```
pulse/
├── default.project.json            # Rojo 프로젝트 설정 (DataModel 매핑 + 기본 환경 속성)
├── Pulse.rbxlx                     # rojo build 결과물 (Studio에서 바로 열기용)
├── README.md
├── .gitignore                      # Studio 잠금 파일·sourcemap·배포 zip 제외
├── .luaurc                         # Luau strict 모드 설정
├── docs/
│   ├── ARCHITECTURE.md             # 구조 · 서버/클라이언트 역할 · 보안 원칙 · 모듈 인터페이스 · 확장 규칙
│   ├── STUDIO_SETUP.md             # Windows 10 + Roblox Studio + Rojo 연동 가이드
│   └── ROADMAP.md                  # 1~5단계 완료 내역과 6단계 이후 계획
├── src/
│   ├── shared/PulseShared/         # → ReplicatedStorage.PulseShared
│   │   ├── Config.luau             # 에너지·실드·충전 구역·이동·대시·무기 3종·전투·점수·모드·맵·UI·입력·저장 + validate()
│   │   ├── Types.luau              # Luau strict 타입 정의 (WeaponSpec, PlayerStateUpdate, CombatFeedback, ScoreStats, KillFeedEntry 등)
│   │   ├── Constants.luau          # Remote·상태·Action(8종)·속성/태그·오류 코드·저장 설정
│   │   └── Net.luau                # RemoteEvent/Function 생성·조회·준비 신호 유틸
│   ├── server/PulseServer/         # → ServerScriptService.PulseServer (Script + 자식 ModuleScript 11)
│   │   ├── init.server.luau        # 부팅 · 서비스 초기화 · Heartbeat(대시·충전 구역·충전 취소·점유·에너지·매치) · 피드백/킬피드 배선 · 플레이어 정리
│   │   ├── DataService.luau        # 저장 데이터 뼈대 (기본 프로필·sanitize·DataStore 래퍼)
│   │   ├── MapService.luau         # (5단계) GRID 3D 맵 buildGridMap + 메타 조회 + buildTestZone + buildEnergyZones·점유 표시
│   │   ├── EnergyService.luau      # 펄스 에너지·실드 서버 권위 (실드 검증/만료/쿨다운·차단 판정·충전 구역 상태)
│   │   ├── MovementService.luau    # 서버 권위 이동·달리기·대시·벽 클램프·속도 제한 + (4단계) 이동 속도 배율
│   │   ├── MatchService.luau       # (5단계 확장) 모드 4종·매치 8단계·팀 배정·리스폰·승패 판정·점수판·결과·다음 경기
│   │   ├── LobbyService.luau       # (5단계 신규) LobbyRequest 검증·분배 (SelectMode·Play·Leave·ReturnToLobby·NextMatch)
│   │   ├── ScoreService.luau       # (4단계 신규) 처치·사망·점수·연속 처치·피해량·명중·실드 방어 기록 · 킬 피드 · 경기 종료 통계
│   │   ├── CombatService.luau      # (4단계 + 5단계 팀킬 방지) 서버 발사 판정 · CHARGER 충전 · 무기 교체 · 실드 연동 · 피드백 · resetForMatch
│   │   ├── ShieldVisualService.luau # 서버가 만드는 3D 실드 구체(부착·제거·PulseColor 반영)
│   │   └── ActionService.luau      # ActionRequest 형식·허용 Action·payload 키·속도 제한·분배 + (5단계) 경기 중 참가자 검사
│   └── client/PulseClient/         # → StarterPlayer.StarterPlayerScripts.PulseClient
│       ├── init.client.luau        # 부팅 · 상태/피드백 수신 → HUD/연출 · 매 프레임 공격 상태·충전 게이지 갱신
│       ├── InputController.luau    # PC(Shift·Q·E·좌클릭·1/2/3) + 모바일 조이스틱·점프·대시·실드·공격 버튼·무기 칩
│       ├── HudController.luau      # 에너지 바 · 대시/실드 상태 · 실드 게이지 · 무기/공격 상태 · 충전 게이지 · 점수 · 킬 피드 · 알림 · 히트마커 + (5단계) 매치 정보 줄 · 카운트다운
│       ├── LobbyController.luau    # (5단계 신규) 로비 화면 (모드 4종 선택 · PLAY · 연습장 입장 · 참여 취소 · 대기 인원 · 카운트다운)
│       ├── ResultController.luau   # (5단계 신규) 결과 화면 (승리/패배/무승부 · 최종 점수 · 점수표 8행 · 로비 복귀 · 다음 경기)
│       └── EffectsController.luau  # 대시 Highlight/Trail · 실드 훅 · 발사 빔 · 히트 스파크 · 제거 폭발
└── tests/
    ├── config_consistency_test.luau # Config·Constants 정합성 (Luau CLI · 4단계 항목 포함)
    ├── run_config_test.py           # + default.project.json StarterPlayer 검사
    ├── movement_dash_test.luau      # 2단계 이동·대시·충전·속도 제한 로직 테스트
    ├── run_movement_test.py         # Roblox 스텁과 함께 EnergyService·MovementService 원문을 합쳐 실행
    ├── energy_shield_test.luau      # 3단계 에너지·실드·충전 구역·차단 판정·요청 차단·퇴장 정리 12항목
    ├── run_energy_shield_test.py    # 서버 모듈 원문 + Roblox 스텁을 합쳐 실행
    ├── combat_weapons_test.luau     # (4단계) 무기 3종·서버 전투·실드 연동·처치/점수·이상 요청 차단·퇴장 정리 13항목
    ├── run_combat_test.py           # (4단계) Types·Config·Constants·EnergyService·MovementService·MapService·MatchService·ScoreService·CombatService·ActionService 원문 + Roblox 스텁
    ├── match_grid_test.luau         # (5단계 신규) GRID 맵 구조 · 모드 4종 · 매치 8단계 · 팀/팀킬 · 리스폰 · 승패/무승부 · 로비/결과 · 보안 검증 (16항목 + 맵 + 보안)
    └── run_match_test.py            # (5단계 신규) 12개 모듈 원문(DataService·LobbyService 포함) + DataStoreService 스텁
```

### 파일별 역할 한 줄 요약 (5단계 기준 — 4단계 항목은 그대로 유지)

| 파일 | 역할 | 4단계에서 실제로 하는 일 |
|---|---|---|
| `Config.luau` | 모든 수치·설정 | (5단계) `Version 0.5.0-phase5` · `Phase 5` · 모드 4종(`KillPoints` · 목표 15 · 180초 · 리스폰 3/1초) · `Config.Match` · `Config.MapMaterials/MapPartRoles` · GRID `Parts` 42개·`FloorColor`·스폰 재배치 · 로비/결과 UI 색. (4단계 유지) 무기 3종에 `MinDamage`·`CooldownSeconds`·`ChargeCurveExponent`·`ChargeMoveMultiplier`·`TracerColor/Width/Lifetime`, `Combat`(MaxAimMagnitude 2 · TargetHitRadius 2.4 · 충전 경계 0.25/0.5/1 · SwitchCooldownSeconds 0.2), `Scoring.KillScore 100`, `UI`(FireButtonColor·ChargeGauge 240×8·KillFeed/DeathFeed/ShieldBlocked/ShieldDefend/Score/HitMarker 색·WeaponChip 78×30), `validate()` 확장 |
| `Types.luau` | 공용 타입 | `WeaponSpec` 확장, `ActionName`(+ChargeStart·ChargeCancel), `PlayerStateUpdate`(+weaponId·charging·chargeRatio·chargeStage·attackState·attackCooldownRemaining·kills·deaths·score·streak·maxStreak), `CombatFeedback`(+role·blocked·streak·killerName·victimName·message), `ScoreStats`, `KillFeedEntry`, `ActionResponse`(+weaponId·hit·killed·targetUserId·chargeRatio·chargeStage·charging·direction·cooldownRemaining) |
| `Constants.luau` | 이름 모음 | `Version` 동기화, `Remotes.Events.KillFeed`(+1 → Event 7 + Function 2 = 9), `Actions`(+ChargeStart·ChargeCancel → 8종), `Attributes`(+Charging·Kills·Deaths·Score·Streak) |
| `init.server.luau` | 서버 시작점 | 서비스 9개 초기화(Match → Score → Combat), `CombatFeedback`/`KillFeed` RemoteEvent, CombatService 피드백·방송·알림 배선, ScoreService 킬 피드 배선, `sendPlayerState`에 무기·공격 상태·충전·점수 추가 + 속성, Heartbeat 대시·사망 시 충전 취소, 캐릭터 스폰 시 `CombatService.onCharacterAdded`·`ScoreService.resetForRespawn`, 퇴장 시 Combat→Movement→Energy→Score 정리 |
| `EnergyService.luau` | 에너지·실드 | 3단계 그대로 (`requestShield` · `tryBlockHit` · 충전 구역 상태 · `spend`가 발사 에너지 차감에도 사용됨) |
| `MovementService.luau` | 이동·대시 | 2단계 그대로 + **`setMoveSpeedMultiplier(player, mult)`** / `getMoveSpeedMultiplier` — CHARGER 충전 중 이동 배율(0.8)을 달리기·대시 종료 시에도 유지·원복 |
| `MatchService.luau` | **매치(5단계 확장)** | 상태 8단계(`Idle·Waiting·Starting·Countdown·InProgress·Ended·Result·Returning`) · `joinLobby`/`leaveLobby`/`setMode`/`canStart`/`startMatch`/`endMatch`/`resetToWaiting` · `tick`(카운트다운·경기 시간·리스폰·결과 타이머) · `onKillRecorded`(처치 점수·목표 점수 즉시 종료) · `onPlayerDied` · `chooseRespawnSpawn`(적과 먼 스폰) · 팀 배정/`areTeammates`/`isFriendlyFireBlocked` · `requestReturnToLobby`/`requestNextMatch` · 스냅샷(`Scoreboard`·`TeamScores`·`Participants`·`Result`) · 훅(`setPrepareHook`·`setRespawnHook`·`setMatchStartHook`·`setMatchEndedHook`·`setLobbyHook`·`setPositionProvider`·`setResultRecorder`·`onResult`) · `getSummary` 유지 |
| `ScoreService.luau` | 전투 기록(4단계) + 5단계 | **5단계: `resetForMatch()`**(Starting 때 이전 경기 기록 초기화) · `recordKill`이 `MatchService.onKillRecorded`·`onPlayerDied` 호출(매치 점수·리스폰 예약) — 그 외 4단계 그대로: `ensure` · `getStats` · `recordShotFired` · `recordHit` · `recordShieldBlock` · `recordDeath` · `recordKill`(중복 방지 · 자해 미지급 · 킬 피드 방송) · `resetForRespawn` · `getSummary` · `snapshotSummary` · `getLastSummary` · `remove`(최종 기록 스냅샷) · `setKillFeedListener`. `MatchService.onChanged`에서 Phase Ended 시 스냅샷 |
| `CombatService.luau` | 전투 판정(4단계 + 5단계 팀킬 방지) | **5단계: `findTarget` 아군 제외 · 사선 아군 시 `FRIENDLY_FIRE` 거부 · `validateHit` 아군 차단 · `resetForMatch`(무기 초기화)** — 그 외: `requestFire`(토큰→캐릭터→생존→매치→쿨다운→방향→에너지→충전 비율→확산→레이캐스트→대상→`validateHit`→`TakeDamage`→기록→피드백), `requestChargeStart` · `requestChargeCancel` · `cancelCharge` · `requestSwitchWeapon`, `validateHit(..., damageOverride)`, `computeChargeDamage` · `getChargeStage` · `sanitizeDirection` · `computeSpreadDirection`, `getWeaponId` · `isCharging` · `getChargeRatio` · `getCooldownRemaining` · `getAttackState`, `setFeedbackListener` · `setBroadcastListener` · `setNotifier` · `setRaycastProvider` · `setSpreadEnabled` |
| `ShieldVisualService.luau` | 3D 실드 | 3단계 그대로 (`attach` · `detach` · `isAttached`) |
| `ActionService.luau` | 요청 검증 | (5단계) `setParticipantChecker` — 경기 진행 중 참가자만 허용. 형식 → RequestState → 허용 Action(8) → payload 허용 키(`Fire` direction만 · `SwitchWeapon` weaponId만 · `ChargeStart/Cancel` 빈 표) → 속도 제한(Sprint만 공용 버킷, 나머지 서비스 내부 버킷) → Dash/Sprint/Shield/Fire/ChargeStart/ChargeCancel/SwitchWeapon 분배, 응답에 판정 결과 포함 |
| `MapService.luau` | 맵·구역 | 3단계 유지 + **`buildGridMap()`**(바닥·경계벽 4·2층 2·램프 4·난간 10·엄폐물 18·장식 4 + 스폰 표시 원판 8 → `Workspace.PulseGridMap`) · `getSpawnPosition` · `buildTestZone` 유지 |
| `InputController.luau` | 입력 | PC 좌클릭 공격(`onFirePressed`/`onFireReleased`, RAPID 연속 발사 루프, CHARGER 충전·발사)·`1/2/3` 무기 교체, 모바일 공격 버튼(72px)·무기 칩 3개, `setWeapon` · `setAttackStatus` · `getLocalChargeRatio` · `requestSwitchWeapon` · `cancelLocalCharge` |
| `HudController.luau` | HUD | `setAttackStatus`(무기+상태 문구) · `setChargeGauge`(충전 게이지·단계·완충) · `setScoreStats` · `addKillFeed`(3줄·페이드) · `showNotice`(실드 차단/방어/피격/처치) · `showHitMarker`. `TextScaled`로 모바일 잘림 방지 |
| `EffectsController.luau` | 연출 | `playShot`(빔·총구 섬광) · `playHit`(스파크) · `playElimination`(폭발) · `playShieldBlocked`(실제 호출) · `playShield*`/`playDash*` 유지. `shakeCamera`는 보류 |
| `init.client.luau` | 클라 시작점 | `CombatFeedback`/`KillFeed` 수신 → 히트마커·스파크·알림·킬 피드·실드 차단 연출, Fire 응답 → 빔 연출, PlayerStateChanged의 무기·충전·점수 반영, 매 프레임 공격 상태·충전 게이지(서버 charging과 로컬 충전 중 큰 값) |
| `LobbyService.luau` | **로비 검증(5단계)** | `handle(player, request)` — 요청 표 키 검사 · action 허용 목록 · action별 payload 허용 키(`modeId`만) · 모드 화이트리스트(`Config.Modes`) · `clientTime` 유한수 검사 → `MatchService` 호출(SelectMode·Play·Leave·ReturnToLobby·NextMatch) |
| `LobbyController.luau` | **로비 UI(5단계)** | 패널 760×380 — 모드 버튼 4(361×58) · PLAY(250×56) · 연습장 입장(230×56) · 참여 취소(232×56) · 대기 인원 · 선택 모드 설명 · 카운트다운 · 피드백. `updateState` · `setCountdown` · `setVisible` |
| `ResultController.luau` | **결과 UI(5단계)** | 패널 760×392 — 승리/패배/무승부/연습 완료/경기 중단 · 최종 점수 · 점수표 8행(이름·팀·처치·사망·연속(최고)·점수 · 내 행 강조) · 로비 복귀(210×54) · 다음 경기(210×54) |
| `DataService.luau` | 저장 뼈대 + 5단계 | `recordMatchResult(player, won, kills, deaths)` — 유효 경기만 메모리 프로필 전적 갱신(연습장·중단 제외). DataStore 실연동 없음 |
| `MovementService.luau` | 이동·대시 | 2단계 + 4단계 이동 배율 + **5단계 `setMoveLocked`**(카운트다운·종료·결과 동안 대시/달리기 거부 `MOVE_LOCKED` · 진행 중 대시 취소) |
| `InputController.luau` | 입력 | 4단계 + **5단계 `setVisible`**(로비·결과 화면에서 터치 버튼 숨김) |
| `tests/*` | 검증 | 설정 정합성 **860항목** + project.json 4 / 이동·대시 **177항목** / 에너지·실드·충전 구역 **277항목** / 4단계 무기·전투·점수 **281항목** / **5단계 GRID·매치·로비 315항목** — 합계 **1,910항목** |

---

## 4. 설치·실행 (Windows 10)

> 준비물: Roblox Studio · Git for Windows(선택) · Rojo 7.8.1 · Luau CLI(테스트용, 선택) · VS Code + Luau Language Server(권장).
> 자세한 단계별 설명은 [`docs/STUDIO_SETUP.md`](docs/STUDIO_SETUP.md)에 있습니다.

1. `PULSE-phase5.zip`을 풀어 `C:\Projects\pulse`에 둡니다. (또는 GitHub에서 `git clone`)
2. **방법 A — Rojo 라이브 동기화**: `cd C:\Projects\pulse` → `rojo serve` → Studio에서 새 Baseplate를 열고 **Plugins → Rojo → Connect** (`localhost:34872`).
3. **방법 B — 빌드된 파일 열기(가장 빠름)**: `Pulse.rbxlx`를 Studio에서 엽니다. 다시 빌드하려면 `rojo build default.project.json -o Pulse.rbxlx`.

### ▶ Play 후 확인할 것 (5단계 — 로비 → 매치 → 결과)

> Studio 실실행은 아직 사람이 확인하지 않았습니다(6장). 아래는 코드 기준 기대 흐름입니다.

1. **Output 창 로그**
   - `[PulseServer] MapService: GRID 3D 맵 생성 — 구성 파트 43개(경계벽 4 · 2층 2 · 램프 4 · 난간 10 · 엄폐물 14... ) + 스폰 표시 8곳 (Workspace.PulseGridMap)`
   - `[PulseServer] MatchService 초기화(5단계) — 기본 모드 개인전, 기본 맵 GRID, 모드 4종 · 카운트다운 3초 · 목표 점수 15점 · 경기 시간 180초 · 결과 표시 10초`
   - `[PulseServer] LobbyService 초기화 — 로비 요청 검증 준비(SelectMode · Play · Leave · ReturnToLobby · NextMatch · 허용 모드 4종)`
   - `[PulseServer] 5단계 초기화 완료 — PULSE v0.5.0-phase5 / ... / 매치 5단계: 카운트다운 3초 · 목표 점수 15 · 경기 180초 · 로비/결과 UI · GRID 3D 맵 준비 완료`
   - `[PulseServer] 캐릭터 스폰 준비 — <이름> ...` (입장 시 서버가 `LoadCharacter` → 로비 스폰으로 이동)
   - `[PulseClient] LobbyController 초기화 — 로비 패널 760×380 ...` · `[PulseClient] ResultController 초기화 — 결과 패널 760×392 ...`
2. **로비 화면**: Play 직후 로비 패널이 뜹니다 — `PULSE` · 모드 버튼 4개(**개인전 · 개인 · 2~8명** 처럼 표시) · `대기 중: 0명 / 최소 2명 (최대 8명)` · `PLAY` · `연습장 입장` · 참여 취소(처음엔 숨김). 조작 HUD·터치 버튼은 숨겨집니다. **연습장 입장**을 누르면 혼자 바로 연습장 카운트다운이 시작됩니다.
3. **매치 시작**: 모드 선택 → **PLAY** → 상단에 `3 → 2 → 1` 카운트다운(이동 고정) → `[PulseServer] MatchService` Starting/Countdown 알림 → HUD 등장. 화면 왼쪽 위 `개인전 · 03:00 · 점수 0 / 15 · 1위`, 가운데 에너지 바·무기·실드·대시 상태(4단계와 동일). 이제 좌클릭/공격 버튼으로 발사가 승인됩니다.
4. **2명 이상 (FFA) 테스트 방법**: Studio 상단 **Test → Local Server → Players 2~4** 로 ▶ Play(또는 Test → Device 2개). 각 클라이언트가 같은 로비 화면을 보며, 모두 개인전을 선택하고 **PLAY**를 누르면 인원이 차는 순간 서버가 자동으로 3초 카운트다운 → 경기 시작.
   - **1대1**: 모드 `1대1` 선택 후 두 클라이언트 PLAY → 정확히 2명일 때만 시작(1명이면 대기). 시작 시 팀 A/B 자동 배정.
   - **2대2**: 모드 `2대2` 선택 후 4명 PLAY → 2:2 팀 자동 배정. 3명이면 시작하지 않고 대기. 같은 팀을 쏘면 `[PulseClient] 발사 거부 — FRIENDLY_FIRE`(피해 0 · 에너지 그대로 · 상대 체력 그대로).
   - **연습장**: 한 명이 `연습장 입장` → 혼자 카운트다운 3초 → 자유 연습(시간 제한 없음 · 쓰러져도 1초 뒤 리스폰).
5. **점수·승패**: 처치될 때마다 HUD 왼쪽 위 `점수 N / 15 · N위`(팀전은 `우리 팀 N : M 상대 팀`)가 갱신되고 15점에 먼저 닿으면 즉시 경기 종료. 시간이 다 되면 점수 높은 쪽 승리, 동점이면 무승부. 결과 화면에서 **승리! / 패배 / 무승부**·점수표(처치·사망·연속 처치(최고)·점수) 확인.
6. **리스폰**: 처치된 지 3초 뒤(연습장 1초) 자동으로 **적과 가장 먼 스폰**에서 부활합니다(에너지 100 · 실드 해제 · 쿨다운/충전 정리). 적 바로 옆에서 부활하지 않아야 합니다.
7. **결과 화면 → 로비**: **로비 복귀** → 로비 화면, **다음 경기** → 남은 인원이 충족되면 새 카운트다운(점수·킬·리스폰 초기화). 아무도 누르지 않으면 10초 뒤 자동으로 로비로 돌아갑니다.
8. **GRID 맵 확인**: `Workspace.PulseGridMap` — 바닥 160×112 · 경계벽 4(높이 26) · 남북 2층(윗면 Y=14) · 램프 4 · 난간 10 · 중앙 광장 커버 4 · 기둥 6 · 좌우 통로 배리어(좌 보라/우 주황) 4 · 측면 크레이트 4 · 네온 스트립 4 · 스폰 원판 8. 2층에 올라가 적이 내려다보이는지, 벽·엄폐물 너머로는 공격이 닿지 않는지, 2층 난간과 경계벽으로 맵 밖으로 못 나가는지.
9. **모바일(선택)**: Studio Test → Device 가로 화면. 로비는 버튼 크기(모드 361×58 · PLAY 250×56)로 터치하고, 경기 중에는 4단계 터치 버튼(조이스틱 · 점프 · 대시 · 실드 · 공격 · 무기 칩 3개)이 보입니다. 결과 화면 버튼(210×54)과 점수표 8행이 잘리지 않는지 확인.
10. **4단계 회귀 확인**: 무기 3종·발사·실드 차단·충전 구역 회복(A 40/s · B·C 30/s)·대시 25·달리기 22·킬 피드·힌트마커 모두 이전과 같이 동작.

### 오류가 날 때

| 증상 | 해결 |
|---|---|
| `rojo`를 찾을 수 없음 | 새 PowerShell 창에서 다시 실행. Path에 `C:\Tools\rojo` 추가 확인 |
| Studio Plugins 탭에 Rojo가 없음 | 플러그인 설치 후 Studio 완전히 재시작 |
| `[PulseClient] 서버 준비 신호를 받지 못했습니다` | Output에서 `[PulseServer]` 빨간 오류 먼저 확인 |
| `Config 검증 실패` 오류 | 바로 위 `Config 오류: ...` 줄의 값을 `Config.luau`에서 고치고 저장 |
| `Pulse.rbxlx`가 안 열림 | `rojo build default.project.json -o Pulse.rbxlx`로 다시 생성 |
| 로비에서 PLAY가 안 됨 / `INVALID_MODE`·`NOT_IN_LOBBY` | 경기 진행 중이거나 결과 화면일 수 있음 — 로비로 돌아온 뒤 다시 선택. Output의 `[PulseServer] LobbyRequest 처리 오류` 확인 |
| 발사가 `발사 거부 — NOT_IN_MATCH` | 매치가 InProgress가 아님 — 로비에서 PLAY로 카운트다운을 거쳐야 함(관전자는 경기 중에도 차단) |
| 기본 모바일 스틱과 버튼이 같이 보임 | `PlayerModule` 컨트롤 끄기 실패 — Output 경고 확인. 커스텀 조작은 그대로 동작 |

---

## 5. 테스트하기 (Roblox 없이)

[Luau CLI](https://github.com/luau-lang/luau/releases)의 `luau` 실행 파일과 Python 3가 필요합니다.

```powershell
cd C:\Projects\pulse
$env:LUAU = "C:\Tools\luau\luau.exe"       # PATH에 있으면 이 줄 생략
python tests\run_config_test.py             # 설정 정합성 + default.project.json
python tests\run_movement_test.py           # 2단계 이동·대시 로직 (Roblox 스텁)
python tests\run_energy_shield_test.py      # 3단계 에너지·실드·충전 구역 로직 (Roblox 스텁)
python tests\run_combat_test.py             # 4단계 무기·전투·실드 연동·점수 로직 (Roblox 스텁)
python tests\run_match_test.py              # 5단계 GRID 3D 맵·매치·팀·리스폰·승패·로비 검증 (Roblox 스텁 · 신규)
```

- `run_config_test.py` → Luau 검사 **860 통과 / 0 실패** + `default.project.json` 검사 4 통과 (`ALL PASS`)
  - 1~12장: 4단계까지의 Config·Constants 검사 유지(5단계 변경 반영: Version 0.5.0-phase5 · Phase 5 · Remote 11개(Event 8 + Function 3) · 모드 목표 15점·180초·KillPoints·리스폰 3/1초)
  - **13장 (5단계 신규)**: Config.Map=GRID · MatchPhase 8단계(Countdown·Result·Returning) · LobbyActions 5종 · 5단계 오류 코드(INVALID_MODE·MATCH_FULL·NOT_IN_LOBBY·FRIENDLY_FIRE·MOVE_LOCKED) · GRID FloorColor/FloorThickness/파트 42개(역할·재질·색·크기·경기장 안) · 경계벽 4·2층 2·램프 2+·난간 4+·엄폐물 8+·장식 · `Config.Match`(카운트다운 3 · 결과 시간 · 리스폰 최소 거리) · 로비/결과 UI 색 · 5단계 속성·태그
- `run_movement_test.py` → **177 통과 / 0 실패** (`ALL PASS`) — 2단계 177항목 그대로 통과
- `run_energy_shield_test.py` → **277 통과 / 0 실패** (`ALL PASS`) — 3단계 277항목 그대로 통과(5단계 Version·GRID 맵 폴더 확인만 갱신)
- `run_combat_test.py` → **281 통과 / 0 실패** (`ALL PASS`) — 4단계 279항목 + 5단계 카운트다운 자동 시작에 맞춘 재시작 확인 2항목(인원 충족 → Countdown → tick → InProgress)
- `run_match_test.py` → **315 통과 / 0 실패** (`ALL PASS`) — Types·Config·Constants·MapService·EnergyService·MovementService·MatchService·ScoreService·CombatService·ActionService·LobbyService·DataService 원문 + Roblox 스텁(`Players`·`DataStoreService` 포함)
  - **[0]** GRID 3D 맵 구조: Config.validate · 160×112×32 · 구성 파트 42개 · PulseGridMap 폴더 · 바닥 160×2×112(윗면 0) · 경계벽 4(높이 26) · 2층 2(윗면 14) · 램프 4(30.26°) · 난간 10 · 기둥 6 · 배리어 4 · 커버 8 · 장식 4(CanCollide/CanQuery false) · 스폰 원판 8(시각 전용) · 스폰 8곳(경기장 안·중복 없음·중앙 제외·1/2번 먼 거리) · 충전 A/B/C 판정·경기장 안·파트 3개 · 경계 안/밖 · 기존 TestZone 빌더 유지(9파트) · Config.Match
  - **[1]** 모드별 인원: FFA 2~8 · Duel 2/2(2팀×1) · Duo 4/4(2팀×2) · Practice 1 · 목표 15·180초·KillPoints 1/0·리스폰 3/1초 · canStart 경계값(FFA 1/2/8/9 · Duel 1/2/3 · Duo 3/4/5 · Practice 0/1/2) · 없는 모드 `INVALID_MODE`
  - **[2]** 인원 부족 차단: Duo 3명 Waiting 유지 · `startMatch` `BAD_PLAYER_COUNT` · tick에도 자동 시작 안 함 · 4번째에 자동 Countdown · FFA 1명 Waiting 유지
  - **[3]** 카운트다운: Play 승인 → Starting → Countdown 순서 · 남은 3초 · 1초마다 알림 · 2.9초까지 Countdown · 3초 경과 InProgress · 이동 고정/해제 · `MOVE_LOCKED`(대시·달리기 거부·에너지 미소모) · 해제 후 대시 승인
  - **[4]** 경기 준비·종료·결과·복귀: 준비 훅 2명 · 다른 스폰 · 에너지 12→100 · 무기 RAPID→BLASTER · 스냅샷 점수판·Min/Max·Free 팀 · endMatch → Ended · Result 포함 · 중복 종료 거부 · tick → Result · 결과 리스너 1회 · 결과표 항목 · 이동 고정 · 결과 시간 후 Returning → Idle · 결과 초기화 · 로비 endMatch 거부
  - **[5]** 경기 시간: 180초 · 60초 후 120초 · 179.5초까지 InProgress · 180초 경과 TimeUp Ended · duration ≈ 180초 · 연습장은 500초 지나도 계속
  - **[6]** 목표 점수 15: 14처치까지 계속(점수 14·처치 14·maxStreak 14) · 15처치 즉시 Ended(ScoreLimit·ranked·topScore 15·승자 1명·패자 사망 15·리스폰 없음) · 팀전도 15점에 즉시 종료(TeamA 승리·2명·팀 점수 15:0)
  - **[7]** 시간 종료 승패: 2:1 → Winner 승리(winnerTeam nil·점수 내림차순·처치/사망/maxStreak) · 팀전 1:0 → TeamA 승리(승자 2명)
  - **[8]** 동점 무승부: 1:1 무승부(승자 없음·ranked true) · 0:0 무승부 · 팀전 2:2 무승부(winnerTeam nil)
  - **[9]** 2대2 팀 배정: 자동 2:2 · Free 없음 · areTeammates(같은 팀 true·다른 팀/본인 false) · 4명 다른 스폰 · 처치 → 리스폰 예약 3초·팀 점수 · 1.5초 아직 / 3초 리스폰 훅 · 리스폰 후 팀·동료 관계·팀 점수 유지 · FFA 재접속 복구(점수 1 유지·PlayerCount 3)
  - **[10]** 팀킬 방지: 같은 팀 validateHit 차단(FRIENDLY_FIRE·피해 0) · 상대 팀 정상(25) · 사선에 아군 → requestFire 자체 차단(에너지 100 유지·shotsFired 0·아군 체력 100) · ActionService 경로도 FRIENDLY_FIRE · 아군 비키면 적 정상 명중(25→체력 75) · 개인전은 팀킬 규칙 미적용(validateHit·사격 정상)
  - **[11]** 리스폰 시간: 처치 → 3초 · 1초/2초 경과 · 3초 리스폰 훅·타이머 제거·사망 표시 해제·사망 1 유지·처치자 점수 유지 · 경기 종료 시 예약 제거·종료 후 5초에도 리스폰 없음 · 연습장 자해(사망 1·점수 0) → 1초 리스폰(0.9초 전/1초 후)
  - **[12]** 리스폰 위치: 적 3명이 스폰 1에 모이면 1번 회피·최소 24 studs 이상·전수 비교 최적 · 리스폰 훅이 선택 스폰으로 이동·assignedSpawns 갱신 · 적이 스폰 4로 이동 → 회피 · 팀전: 적 2명(스폰 1·2)만 계산해 스폰 3 선택(아군이 스폰 3 근처에 있어도 무시) · 거리 24 이상
  - **[13]** 종료 후 차단: 참가자 공격 승인(명중 25) · 관전자 Fire/Dash `NOT_IN_MATCH` · 진행 중 모드 변경 `ALREADY_RUNNING` · CHARGER 충전 중 종료 → 충전 취소(종료 훅) · 이동 고정 · 종료 후 requestFire/ChargeStart/ActionService Fire `NOT_IN_MATCH` · 결과 화면에서도 차단
  - **[14]** 퇴장 정리: FFA 3명 중 1명 퇴장 → 경기 계속·리스폰 예약 제거·스냅샷 제외·남은 참가자 점수 유지·없는 플레이어 false · 최소 인원 미달 → NotEnoughPlayers Ended(cancelled·ranked false·승자 없음·전적 기록 없음) · Result → 마지막 참가자 복귀 → Idle · Duo 카운트다운 중 퇴장 → 취소 Waiting·팀 초기화·참가 취소
  - **[15]** 연습장 전적 제외: 초기 전적 0 · 연습장 Play(혼자)·Countdown · IsPractice·점수/시간 0·Max 1 · 600초에도 InProgress · 자해 점수 0 · 결과 ranked false·reason Practice·승패 없음 · 전적 기록 훅 0회·전적 0 유지 · 대조: 일반 FFA 승리 → MatchesPlayed 1·Wins 1·Kills 1 / 패배자 MatchesPlayed 1·Wins 0·Deaths 1 · 기록 훅 2회
  - **[16]** 연속 매치 독립성: 1차전 TeamA 2:1 TeamB·리스폰 예약 3초 → Ended → Result · 4명 NextMatch → Returning → Starting → 자동 Countdown · 2차전 팀 점수 0:0·점수판 전부 0·Result/LastResult nil·리스폰 예약 없음·팀 재배정 2:2·ScoreService 처치 0 초기화 → InProgress 시작 점수 0 → 첫 처치 1(누적 아님) · 2차전 종료 후 3명 NextMatch + 1명 ReturnToLobby → 필터된 대기열 3명·Duo 자동 시작 안 함
  - **[S]** 로비 보안: 비표/action 누락/숫자 action → INVALID_PAYLOAD · 알 수 없는 action → UNKNOWN_ACTION · 요청 표 team 필드·payload score/teamId/kills/허용 외 키 → INVALID_PAYLOAD · clientTime NaN/Inf → INVALID_PAYLOAD · 없는 모드/숫자 모드/추가 키 → INVALID_MODE·INVALID_PAYLOAD · 허용 모드 선택(Duel) 승인·선택만으로 참가 안 됨 · 로비에서 ReturnToLobby/NextMatch/Leave(미참가) → NOT_IN_LOBBY · Play(Duel) 1명 Waiting · 모드 변경 시 대기열 초기화 · Duo Countdown 중 추가 참가 ALREADY_RUNNING · 진행 중 신규 참가 ALREADY_RUNNING · 진행 중 Leave → 인원 미달 중단

### 정적 검사 · 빌드 명령 (개발 환경에서 실행한 것)

```bash
# 문법·컴파일 (전체 .luau — 소스 21 + 테스트 5)
luau-compile --null <파일...>
# 타입·API 정적 검사 (Rojo sourcemap + Roblox 공식 타입 정의 필요)
rojo sourcemap default.project.json -o sourcemap.json
luau-lsp analyze --definitions=globalTypes.d.luau --sourcemap=sourcemap.json --platform=roblox src
# Place 파일 빌드
rojo build default.project.json -o Pulse.rbxlx
```

---

## 6. 5단계 검증 결과 (실제 실행한 것 / 못 한 것)

이 프로젝트는 **Roblox Studio가 없는 Linux 개발 환경**에서 만들어졌습니다. 그래서 "도구로 확인한 것"과 "Studio에서만 확인할 수 있는 것"을 나눕니다.

### 도구로 실제 확인한 것

| 검증 | 도구 / 방법 | 결과 |
|---|---|---|
| Luau 문법·컴파일 | `luau-compile --null` (Luau CLI) — 소스 21개 + 테스트 5개 | **전부 성공 · 오류 0** (26파일) |
| 타입·API 정적 검사 | `luau-lsp analyze` + `globalTypes.d.luau` + Rojo sourcemap — `src/` 전체(strict) | **진단 0건** (오류 0 · 경고 0) |
| Place 파일 빌드 | `rojo build default.project.json -o Pulse.rbxlx` (Rojo 7.8.1) | **성공** — `Pulse.rbxlx` **521,225 bytes** (약 509 KB) · LobbyService·LobbyController·ResultController 포함 |
| 설정 정합성 테스트 | `python3 tests/run_config_test.py` | **860 통과 / 0 실패** + project.json 4 통과 |
| 이동·대시 로직 테스트 | `python3 tests/run_movement_test.py` | **177 통과 / 0 실패** |
| 3단계 에너지·실드·충전 구역 테스트 | `python3 tests/run_energy_shield_test.py` | **277 통과 / 0 실패** |
| 4단계 무기·전투·점수 테스트 | `python3 tests/run_combat_test.py` | **281 통과 / 0 실패** |
| **5단계 GRID·매치·로비 테스트** | `python3 tests/run_match_test.py` | **315 통과 / 0 실패** |
| **테스트 합계** | 5개 실행기 | **1,910 통과 / 0 실패** |
| 배포용 압축 파일 | `PULSE-phase5.zip` (python zipfile, `.git`·`sourcemap.json`·zip·`__pycache__`·`_combined_*` 제외) | **생성 완료** — **39개 파일** · 약 400 KB (`pulse/` 아래 경로) |
| git 저장소 | 로컬 커밋만 (`git push`는 메인 검증 후) | `feat: phase 5 GRID arena map and match system with lobby UI` |

### Studio가 없어서 못 한 것 (직접 플레이로 확인 필요)

- **Roblox Studio ▶ Play 실제 실행**과 5단계 로그·로비/결과 화면 문구가 위와 같이 나오는지
- **로비 UI 실기기·가로 화면**: `LobbyController`(760×380) · `ResultController`(760×392) 패널이 모바일 800×420 논리 화면에서 잘리지 않는지, 모드 버튼·PLAY·연습장 입장·결과 버튼의 터치 크기와 겹침, UIScale 0.9~1.25 동작
- **2클라이언트 매치 흐름**: Studio Local Server(Players 2~4)에서 PLAY → 자동 Countdown → InProgress → 처치·점수·리스폰 → 결과 → 로비 복귀/다음 경기 전체 왕복, `CharacterAutoLoads=false` + 서버 `LoadCharacter`·`PivotTo` 스폰 이동이 실제로 자연스러운지(캐릭터가 바닥에 파묻히거나 공중에서 떨어지지 않는지)
- **GRID 3D 맵 실제 모습**: `Workspace.PulseGridMap` 파트 배치(램프 경사 30.26°를 실제로 걸어 올라갈 수 있는지 — Roblox 캐릭터의 계단 오르기 한계, 2층 난간과 경계벽 높이, 스폰 원판 위치, 네온 스트립 시인성), 2층에서 바닥/중앙 광장 시야, 엄폐물 간격이 좁거나 막히지 않는지
- **레이캐스트 정확도**: GRID 벽·엄폐물·난간·2층 바닥이 실제 `Workspace:Raycast`에서 벽 너머 공격을 정확히 막는지(단위 테스트는 주입된 레이캐스트로만 검증)
- **카운트다운 이동 고정**: 실제 캐릭터가 카운트다운 동안 걷기·점프·대시가 막히고, 시작 순간 부드럽게 풀리는지
- **팀킬 방지 체감**: 2대2에서 아군을 향해 쏠 때 발사 자체가 거부되는(에너지 미소모) 피드백이 이해되는지, 아군·적이 겹칠 때 사선 판정
- **리스폰 거리**: `chooseRespawnSpawn`이 실제 적 위치(`HumanoidRootPart.Position`)로 적과 가장 먼 스폰을 고르는지, 8명 개인전에서 겹치지 않는지
- **4단계 회귀**: 실드 3D 구체·충전 구역·무기 3종·전투·킬 피드가 새 매치 흐름에서도 그대로 동작하는지

### 알려진 한계 · 다음 단계로 넘긴 것

- **DataStore 실연동 없음**: `DataService.recordMatchResult`는 메모리 프로필의 `MatchesPlayed/Wins/Kills/Deaths`만 갱신합니다(연습장·중단 경기 제외). 저장은 이번 단계 범위 밖(브리프).
- **상점·스킨·랭크·공개 매치메이킹 없음**(브리프대로 이번 단계 제외).
- **팀전 재접속**: 1대1·2대2는 인원이 정확히 2/4명이라 한 명이 끊기면 경기가 중단(`NotEnoughPlayers`)됩니다. 진행 중 재접속 복구(같은 UserId의 팀·점수·스폰 복원)는 경기가 계속되는 FFA(최소 2~최대 8)에서 동작합니다.
- **모드 선택은 서버 로비 전체 공유**: 한 플레이어가 모드를 바꾸면 대기열이 초기화됩니다(소규모 파티 로비 모델).
- **투사체 비행 연출·카메라 흔들림·사운드**는 그대로 보류.

---

## 7. GitHub에 올리기

로컬 git 저장소에 1~5단계 커밋이 있습니다. 원격 저장소는 직접 만든 뒤 연결·push 하세요.

```powershell
cd C:\Projects\pulse
git remote add origin https://github.com/<본인아이디>/pulse.git
git branch -M main
git push -u origin main
```

- 올라가는 것: `src/`, `docs/`, `tests/`, `README.md`, `default.project.json`, `Pulse.rbxlx`, `.gitignore`, `.luaurc`
- 제외(`.gitignore`): `PULSE-phase1.zip` ~ `PULSE-phase5.zip`, `sourcemap.json`, `tests/_combined_*.luau`, Studio 잠금 파일

---

## 8. 문서 · 다음 단계

- [`docs/STUDIO_SETUP.md`](docs/STUDIO_SETUP.md) — Windows 10 설치부터 Studio Connect·5단계 로비/매치 동작 확인·2클라이언트 방법·오류 해결
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — 인스턴스 구조, 서버/클라이언트 역할, 서버 권위 체크리스트, 5단계 매치/로비 흐름, 모듈 인터페이스, 확장 규칙
- [`docs/ROADMAP.md`](docs/ROADMAP.md) — 1~5단계 완료 내역과 6단계 이후 계획

**다음 단계(6단계) 미리보기:** 저장 데이터 실연동(DataStore), 외형 꾸미기(펄스 색·스킨), 사운드·카메라 연출, 최적화.

---

## 9. 변경 이력

| 날짜 | 버전 | 내용 |
|---|---|---|
| 2027-01-01 | v0.1.0-phase1 | **1단계 완료** — 프로젝트 구조, Rojo 설정, 공용 모듈 4개, 서버 서비스 5개 + 부트스트랩, 클라이언트 컨트롤러 3개 + 부트스트랩, HUD 뼈대, 문서 4종, 정합성 테스트 293항목, `Pulse.rbxlx` 빌드 |
| 2027-01-02 | v0.2.0-phase2 | **2단계 완료** — `Config.Movement`·`Config.Dash`·`Config.TestZone`, 서버 권위 `MovementService`(대시 검증·벽 레이캐스트 클램프·CFrame 서버 이동·토큰 버킷·Sprint), Heartbeat 루프, `MapService.buildTestZone`, PC Shift/Q + 모바일 조이스틱·점프·대시 버튼, HUD, 대시 Highlight/Trail, `tests/movement_dash_test.luau`(177항목), 설정 테스트 395항목 |
| 2027-01-02 | v0.3.0-phase3 | **3단계 완료** — 실드(40 · 3.5초 유지 + 2.5초 재사용 대기 · 공격 차단 판정 `SHIELD_BLOCKED`), 서버 3D 실드 구체(`ShieldVisualService`), 충전 구역 A/B/C 파트·매 프레임 판정·점유 표시, PC E 실드 + 모바일 실드 버튼, HUD 실드 상태·게이지·충전 표시, `ActionService` 요청 검증, `tests/energy_shield_test.luau` 275항목 + 설정 테스트 481항목, `PULSE-phase3.zip`, 문서 4종 갱신 |
| 2027-01-02 | **v0.4.0-phase4** | **4단계 완료** — 무기 3종(BLASTER 25 · RAPID 8/10·s · CHARGER 20~60/1.2초, 쿨다운·확산·충전 곡선·이동 배율·발사 빔), 서버 권위 `CombatService.requestFire`(토큰·무기별 쿨다운·방향 검증·벡터 레이캐스트 벽 차단·대상 탐색 2.4 studs·`TakeDamage`), CHARGER 서버 충전(`ChargeStart`/`ChargeCancel`), 실드 연동(공격자 `실드에 막힘!` · 방어자 `공격 방어!` 피드백), `ScoreService`(처치·사망·점수 100·연속/최고 연속·피해량·명중·실드 방어·킬 피드·경기 종료 통계 스냅샷), `ActionService` Fire/SwitchWeapon/ChargeStart/ChargeCancel + 조작 payload 즉시 거부, PC 좌클릭·1/2/3 + 모바일 공격 버튼·무기 칩, HUD 무기/공격 상태·충전 게이지·점수 기록·킬 피드·알림·히트마커, `EffectsController` 발사 빔·히트 스파크·제거 폭발·실드 차단 호출, `tests/combat_weapons_test.luau` 279항목 + 설정 테스트 556항목 + 에너지·실드 277항목, `Pulse.rbxlx`·`PULSE-phase4.zip`, 문서 4종 갱신 |
| 2027-01-02 | **v0.5.0-phase5** | **5단계 완료** — GRID 3D 맵(`MapService.buildGridMap` · 42 구성 파트: 경계벽 4·2층 2·램프 4·난간 10·엄폐물 18·장식 4 + 스폰 원판 8 · `Config.Maps.GRID.Parts` · `Config.Map`), 게임 모드 4종(FFA 2~8 · Duel 2 · Duo 4 · Practice 1) + 목표 15점·180초·처치 1점·리스폰 3/1초, `MatchService` 8단계 상태 머신(Starting·Countdown·Ended·Result·Returning 추가 · 자동 카운트다운 3초 · 이동 고정 · 목표 점수 즉시 종료 · 시간 종료 승패 · 무승부 · 자동/버튼 로비 복귀), 자동 팀 배정 2:2와 팀킬 방지(`findTarget` 제외 · `FRIENDLY_FIRE` 차단 · `validateHit`), 리스폰 시스템(3초/1초 · 적과 먼 스폰 · 상태 초기화 · 종료 후 중단), `LobbyService`(`LobbyRequest` RemoteFunction 검증 · 모드 화이트리스트 · 조작 필드 거부) · `ActionService` 참가자 검사, `LobbyController` · `ResultController` 로비/결과 UI + HUD 매치 정보 줄·카운트다운, `CharacterAutoLoads=false` 서버 스폰/부활, `DataService.recordMatchResult`(연습장 제외), `tests/match_grid_test.luau` 315항목(16항목 + GRID + 보안) · 설정 테스트 860항목 · 4단계 테스트 281항목, `Pulse.rbxlx` · `PULSE-phase5.zip`, 문서 4종 갱신 |
