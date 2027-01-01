# PULSE

> **3D 멀티플레이 경쟁 게임** — Roblox Studio / Luau / Rojo
> 현재 버전: **v0.4.0-phase4** · **4단계(무기 3종·서버 전투 판정·실드 연동·처치/점수·킬 피드·공격 버튼/HUD) 완료**

PULSE는 펄스 에너지(최대 100)로 **대시(25)** 와 **실드(40)** 를 쓰고, 성격이 다른 **무기 3종(BLASTER · RAPID · CHARGER)** 으로 싸우는 Roblox 3D 멀티플레이 경쟁 게임입니다. 모바일을 우선 설계하고 PC도 함께 지원합니다.

**4단계에서 실제로 동작하는 것**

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

아직 만들지 않은 것: GRID 전체 3D 맵·매치 시작 UI/대기열·팀 배정(5단계), 상점·스킨·랭크·매칭, DataStore 실연동, 사운드, 카메라 흔들림. (로드맵은 [`docs/ROADMAP.md`](docs/ROADMAP.md))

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

### 게임 모드 4종 (설정만 확정 — 매치 흐름은 5단계)

| 모드 | 표시 이름 | 인원 | 팀 구조 | 점수 목표 | 시간 제한 | 부활 대기 |
|---|---|---|---|---|---|---|
| **FFA** | 개인전 | 2 ~ 8명 | 팀 없음 | 20점 | 300초 | 3초 |
| **Duel** | 1대1 | 2명 | 2팀 × 1명 | 10점 | 180초 | 3초 |
| **Duo** | 2대2 | 4명 | 2팀 × 2명 | 15점 | 240초 | 4초 |
| **Practice** | 연습장 | 1명 | 팀 없음 | 없음 | 없음 | 1초 |

### 첫 번째 맵 GRID (메타데이터만 확정)

| 항목 | 값 |
|---|---|
| 크기 | 가로(X) 160 × 높이(Y) 32 × 세로(Z) 112 studs |
| 구조 | 중앙 광장 · 좌우 통로 · 2층(바닥 높이 14 studs) · 엄폐물 · 에너지 충전 구역 |
| 스폰 지점 | 8곳 |
| 에너지 충전 구역 | 3곳 — **A** 중앙 광장(0,0 · 반지름 14 · 30/초) · **B** 좌측 통로(−36,0 · 반지름 8 · 20/초) · **C** 우측 통로(+36,0 · 반지름 8 · 20/초) · 높이 10 |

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

- 버튼·조이스틱 크기는 `Config.UI.TouchButtonSize = 72`(≥64px 요구 충족 · 공격 버튼 포함) · `JoystickRadius = 56` · `JoystickKnobSize = 48` · 무기 칩 `78 × 30`.
- 화면 크기가 바뀌면 `UIScale`을 다시 계산합니다(기준 0.9~1.25배). Studio 에뮬레이터에서 `TouchEnabled = true`이면 모바일 UI가 보입니다.
- **기본 Roblox 모바일 컨트롤 처리**: 우리 조이스틱·버튼이 기본 TouchGui와 겹치지 않도록 `PlayerModule:GetControls():Disable()`로 기본 컨트롤을 끕니다. 카메라 터치 회전은 Roblox 기본 CameraModule이 담당합니다.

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
│   └── ROADMAP.md                  # 1~4단계 완료 내역과 5단계 이후 계획
├── src/
│   ├── shared/PulseShared/         # → ReplicatedStorage.PulseShared
│   │   ├── Config.luau             # 에너지·실드·충전 구역·이동·대시·무기 3종·전투·점수·모드·맵·UI·입력·저장 + validate()
│   │   ├── Types.luau              # Luau strict 타입 정의 (WeaponSpec, PlayerStateUpdate, CombatFeedback, ScoreStats, KillFeedEntry 등)
│   │   ├── Constants.luau          # Remote·상태·Action(8종)·속성/태그·오류 코드·저장 설정
│   │   └── Net.luau                # RemoteEvent/Function 생성·조회·준비 신호 유틸
│   ├── server/PulseServer/         # → ServerScriptService.PulseServer (Script + 자식 ModuleScript 9)
│   │   ├── init.server.luau        # 부팅 · 서비스 초기화 · Heartbeat(대시·충전 구역·충전 취소·점유·에너지·매치) · 피드백/킬피드 배선 · 플레이어 정리
│   │   ├── DataService.luau        # 저장 데이터 뼈대 (기본 프로필·sanitize·DataStore 래퍼)
│   │   ├── MapService.luau         # GRID 메타 조회 + buildTestZone + buildEnergyZones·점유 표시
│   │   ├── EnergyService.luau      # 펄스 에너지·실드 서버 권위 (실드 검증/만료/쿨다운·차단 판정·충전 구역 상태)
│   │   ├── MovementService.luau    # 서버 권위 이동·달리기·대시·벽 클램프·속도 제한 + (4단계) 이동 속도 배율
│   │   ├── MatchService.luau       # 모드·매치 상태 머신 + (4단계) getSummary 요약 제공자
│   │   ├── ScoreService.luau       # (4단계 신규) 처치·사망·점수·연속 처치·피해량·명중·실드 방어 기록 · 킬 피드 · 경기 종료 통계
│   │   ├── CombatService.luau      # (4단계) 서버 발사 판정 · CHARGER 충전 · 무기 교체 · 실드 연동 · 피드백
│   │   ├── ShieldVisualService.luau # 서버가 만드는 3D 실드 구체(부착·제거·PulseColor 반영)
│   │   └── ActionService.luau      # ActionRequest 형식·허용 Action·payload 키·속도 제한·분배 (Fire·SwitchWeapon·ChargeStart·ChargeCancel 포함)
│   └── client/PulseClient/         # → StarterPlayer.StarterPlayerScripts.PulseClient
│       ├── init.client.luau        # 부팅 · 상태/피드백 수신 → HUD/연출 · 매 프레임 공격 상태·충전 게이지 갱신
│       ├── InputController.luau    # PC(Shift·Q·E·좌클릭·1/2/3) + 모바일 조이스틱·점프·대시·실드·공격 버튼·무기 칩
│       ├── HudController.luau      # 에너지 바 · 대시/실드 상태 · 실드 게이지 · 무기/공격 상태 · 충전 게이지 · 점수 · 킬 피드 · 알림 · 히트마커
│       └── EffectsController.luau  # 대시 Highlight/Trail · 실드 훅 · 발사 빔 · 히트 스파크 · 제거 폭발
└── tests/
    ├── config_consistency_test.luau # Config·Constants 정합성 (Luau CLI · 4단계 항목 포함)
    ├── run_config_test.py           # + default.project.json StarterPlayer 검사
    ├── movement_dash_test.luau      # 2단계 이동·대시·충전·속도 제한 로직 테스트
    ├── run_movement_test.py         # Roblox 스텁과 함께 EnergyService·MovementService 원문을 합쳐 실행
    ├── energy_shield_test.luau      # 3단계 에너지·실드·충전 구역·차단 판정·요청 차단·퇴장 정리 12항목
    ├── run_energy_shield_test.py    # 서버 모듈 원문 + Roblox 스텁을 합쳐 실행
    ├── combat_weapons_test.luau     # (4단계 신규) 무기 3종·서버 전투·실드 연동·처치/점수·이상 요청 차단·퇴장 정리 13항목
    └── run_combat_test.py           # (4단계 신규) Types·Config·Constants·EnergyService·MovementService·MatchService·ScoreService·CombatService·ActionService 원문 + Roblox 스텁
```

### 파일별 역할 한 줄 요약 (4단계 기준)

| 파일 | 역할 | 4단계에서 실제로 하는 일 |
|---|---|---|
| `Config.luau` | 모든 수치·설정 | `Version 0.4.0-phase4` · `Phase 4`. 무기 3종에 `MinDamage`·`CooldownSeconds`·`ChargeCurveExponent`·`ChargeMoveMultiplier`·`TracerColor/Width/Lifetime`, `Combat`(MaxAimMagnitude 2 · TargetHitRadius 2.4 · 충전 경계 0.25/0.5/1 · SwitchCooldownSeconds 0.2), `Scoring.KillScore 100`, `UI`(FireButtonColor·ChargeGauge 240×8·KillFeed/DeathFeed/ShieldBlocked/ShieldDefend/Score/HitMarker 색·WeaponChip 78×30), `validate()` 확장 |
| `Types.luau` | 공용 타입 | `WeaponSpec` 확장, `ActionName`(+ChargeStart·ChargeCancel), `PlayerStateUpdate`(+weaponId·charging·chargeRatio·chargeStage·attackState·attackCooldownRemaining·kills·deaths·score·streak·maxStreak), `CombatFeedback`(+role·blocked·streak·killerName·victimName·message), `ScoreStats`, `KillFeedEntry`, `ActionResponse`(+weaponId·hit·killed·targetUserId·chargeRatio·chargeStage·charging·direction·cooldownRemaining) |
| `Constants.luau` | 이름 모음 | `Version` 동기화, `Remotes.Events.KillFeed`(+1 → Event 7 + Function 2 = 9), `Actions`(+ChargeStart·ChargeCancel → 8종), `Attributes`(+Charging·Kills·Deaths·Score·Streak) |
| `init.server.luau` | 서버 시작점 | 서비스 9개 초기화(Match → Score → Combat), `CombatFeedback`/`KillFeed` RemoteEvent, CombatService 피드백·방송·알림 배선, ScoreService 킬 피드 배선, `sendPlayerState`에 무기·공격 상태·충전·점수 추가 + 속성, Heartbeat 대시·사망 시 충전 취소, 캐릭터 스폰 시 `CombatService.onCharacterAdded`·`ScoreService.resetForRespawn`, 퇴장 시 Combat→Movement→Energy→Score 정리 |
| `EnergyService.luau` | 에너지·실드 | 3단계 그대로 (`requestShield` · `tryBlockHit` · 충전 구역 상태 · `spend`가 발사 에너지 차감에도 사용됨) |
| `MovementService.luau` | 이동·대시 | 2단계 그대로 + **`setMoveSpeedMultiplier(player, mult)`** / `getMoveSpeedMultiplier` — CHARGER 충전 중 이동 배율(0.8)을 달리기·대시 종료 시에도 유지·원복 |
| `MatchService.luau` | 매치 | 1단계 상태 머신 + **`setSummaryProvider`** / **`getSummary()`** (ScoreService 요약 연결) |
| `ScoreService.luau` | **전투 기록(신규)** | `ensure` · `getStats` · `recordShotFired` · `recordHit` · `recordShieldBlock` · `recordDeath` · `recordKill`(중복 방지 · 자해 미지급 · 킬 피드 방송) · `resetForRespawn` · `getSummary` · `snapshotSummary` · `getLastSummary` · `remove`(최종 기록 스냅샷) · `setKillFeedListener`. `MatchService.onChanged`에서 Phase Ended 시 스냅샷 |
| `CombatService.luau` | **전투 판정(4단계)** | `requestFire`(토큰→캐릭터→생존→매치→쿨다운→방향→에너지→충전 비율→확산→레이캐스트→대상→`validateHit`→`TakeDamage`→기록→피드백), `requestChargeStart` · `requestChargeCancel` · `cancelCharge` · `requestSwitchWeapon`, `validateHit(..., damageOverride)`, `computeChargeDamage` · `getChargeStage` · `sanitizeDirection` · `computeSpreadDirection`, `getWeaponId` · `isCharging` · `getChargeRatio` · `getCooldownRemaining` · `getAttackState`, `setFeedbackListener` · `setBroadcastListener` · `setNotifier` · `setRaycastProvider` · `setSpreadEnabled` |
| `ShieldVisualService.luau` | 3D 실드 | 3단계 그대로 (`attach` · `detach` · `isAttached`) |
| `ActionService.luau` | 요청 검증 | 형식 → RequestState → 허용 Action(8) → payload 허용 키(`Fire` direction만 · `SwitchWeapon` weaponId만 · `ChargeStart/Cancel` 빈 표) → 속도 제한(Sprint만 공용 버킷, 나머지 서비스 내부 버킷) → Dash/Sprint/Shield/Fire/ChargeStart/ChargeCancel/SwitchWeapon 분배, 응답에 판정 결과 포함 |
| `MapService.luau` | 맵·구역 | 3단계 그대로 |
| `InputController.luau` | 입력 | PC 좌클릭 공격(`onFirePressed`/`onFireReleased`, RAPID 연속 발사 루프, CHARGER 충전·발사)·`1/2/3` 무기 교체, 모바일 공격 버튼(72px)·무기 칩 3개, `setWeapon` · `setAttackStatus` · `getLocalChargeRatio` · `requestSwitchWeapon` · `cancelLocalCharge` |
| `HudController.luau` | HUD | `setAttackStatus`(무기+상태 문구) · `setChargeGauge`(충전 게이지·단계·완충) · `setScoreStats` · `addKillFeed`(3줄·페이드) · `showNotice`(실드 차단/방어/피격/처치) · `showHitMarker`. `TextScaled`로 모바일 잘림 방지 |
| `EffectsController.luau` | 연출 | `playShot`(빔·총구 섬광) · `playHit`(스파크) · `playElimination`(폭발) · `playShieldBlocked`(실제 호출) · `playShield*`/`playDash*` 유지. `shakeCamera`는 보류 |
| `init.client.luau` | 클라 시작점 | `CombatFeedback`/`KillFeed` 수신 → 히트마커·스파크·알림·킬 피드·실드 차단 연출, Fire 응답 → 빔 연출, PlayerStateChanged의 무기·충전·점수 반영, 매 프레임 공격 상태·충전 게이지(서버 charging과 로컬 충전 중 큰 값) |
| `tests/*` | 검증 | 설정 정합성 **556항목** + project.json 4 / 이동·대시 **177항목** / 에너지·실드·충전 구역 **277항목** / 4단계 무기·전투·점수 **279항목** — 합계 **1,289항목** |

---

## 4. 설치·실행 (Windows 10)

> 준비물: Roblox Studio · Git for Windows(선택) · Rojo 7.8.1 · Luau CLI(테스트용, 선택) · VS Code + Luau Language Server(권장).
> 자세한 단계별 설명은 [`docs/STUDIO_SETUP.md`](docs/STUDIO_SETUP.md)에 있습니다.

1. `PULSE-phase4.zip`을 풀어 `C:\Projects\pulse`에 둡니다. (또는 GitHub에서 `git clone`)
2. **방법 A — Rojo 라이브 동기화**: `cd C:\Projects\pulse` → `rojo serve` → Studio에서 새 Baseplate를 열고 **Plugins → Rojo → Connect** (`localhost:34872`).
3. **방법 B — 빌드된 파일 열기(가장 빠름)**: `Pulse.rbxlx`를 Studio에서 엽니다. 다시 빌드하려면 `rojo build default.project.json -o Pulse.rbxlx`.

### ▶ Play 후 확인할 것 (4단계)

1. **Output 창 로그** (문구는 코드 기준 — Studio 실실행은 아직 사람이 확인하지 않았습니다. 6장 참고)
   - `[PulseServer] ScoreService 초기화 — 처치 점수 100 · 처치/사망/점수/연속 처치/피해량/명중/실드 방어 기록 준비`
   - `[PulseServer] CombatService 초기화 — 무기 3종(BLASTER, RAPID, CHARGER), 서버 발사 판정(토큰 버킷 · 무기별 쿨다운 · 방향 검증 · 벡터 레이캐스트 · 실드 연동 · CHARGER 서버 충전 · 처치/점수 연동) 준비 완료`
   - `[PulseServer] ActionService 초기화 — ActionRequest 검증·분배 준비(Dash · Sprint · Shield · Fire · SwitchWeapon · ChargeStart · ChargeCancel · RequestState)`
   - `[PulseServer] 4단계 초기화 완료 — PULSE v0.4.0-phase4 / ... / 무기 3종(BLASTER 25 · RAPID 8 · CHARGER 20~60) · 처치 점수 100 / 맵 GRID`
   - `[PulseClient] InputController 초기화 — 플랫폼 Desktop (WASD·Space 기본, Shift 달리기, Q 대시, E 실드, 좌클릭 공격, 1/2/3 무기), 1인당 초당 요청 상한 20회`
   - `[PulseClient] 4단계 초기화 완료 — PC WASD·Shift 달리기·Q 대시·E 실드·좌클릭 공격·1/2/3 무기·Space 점프 · ... · 무기 3종(BLASTER 25 · RAPID 8 · CHARGER 20~60)`
2. **HUD**: 위쪽 가운데 에너지 바(`펄스 에너지  100 / 100`) → 실드 게이지 → (충전 중일 때) 충전 게이지 → `무기: 블래스터 (균형형) · 준비` → `이동: 걷기` → `대시: 가능` → `실드: 가능` → 충전 구역 표시. 왼쪽 위 `처치 0 · 사망 0 · 점수 0 · 연속 0`, 오른쪽 위 무기 칩(모바일), 그 아래 킬 피드 자리. PC 왼쪽 아래 키 안내. 아래쪽 `PULSE v0.4.0-phase4 · 4단계 무기·전투·점수`.
3. **발사(좌클릭)**: 카메라 정면으로 빔이 나가고 `무기: 블래스터 · 쿨다운 0.4초` → `준비`. 에너지 `100 → 95`. 빈 곳을 쏘면 `[PulseClient] 발사 — 빗나감 (BLASTER)`. **주의: 매치가 InProgress일 때만 발사가 승인됩니다** — 현재 매치 시작 UI가 없어(5단계) 서버 `MatchService`가 Idle/Waiting이면 `NOT_IN_MATCH`로 거부됩니다. Studio 테스트 시 서버 Command Bar에서 `MatchService.registerPlayer`/`startMatch`를 호출하거나 5단계 매치 흐름이 붙어야 실제 발사가 됩니다(6장 한계).
4. **무기 교체(1/2/3)**: `무기: 래피드 (근접 연사형) · 준비` / `무기: 차저 (고위력 저격형) · 준비`. 교체 후 0.2초 안에 다시 바꾸면 `ON_COOLDOWN`.
5. **RAPID**: 좌클릭을 누르고 있으면 0.1초마다 빔(주황 · 얇게)이 연속으로 나가고 에너지가 3씩 줄어듭니다. 사거리 55 studs 밖의 대상은 피해를 받지 않습니다(서버 대상 탐색 거리 55).
6. **CHARGER**: 좌클릭을 누르고 있으면 버튼·HUD에 충전 퍼센트가 오르고(`충전 62% · 2단계`), 걷기 속도가 16→12.8로 느려집니다. 떼면 발사 — 1.2초 이상 눌렀으면 완충(60), 짧게 떼면 최소 20에 가까운 피해. `무기: 차저 · 충전 중 N%` → 발사 후 `쿨다운 1.2초`.
7. **실드 연동(2명 동시 접속)**: 한 명이 E로 실드를 켠 상태에서 다른 사람이 쏘면 총알은 발사되지만 피해 0 — 공격자 화면에 `실드에 막힘!` + 보라 소구, 방어자 화면에 `공격 방어!`, 방어자 `shieldBlocks` 증가. 3.5초 뒤 실드가 꺼진 뒤 쏘면 정상 피해(예: BLASTER 25 → 체력 75).
8. **처치·점수**: 상대 체력을 0으로 만들면 상대 화면에 `탈락 — 곧 부활합니다`, 공격자 화면에 `처치! Tester…` + 히트마커 `처치!`, 모두의 킬 피드에 `공격자 → 대상 · 블래스터 (· 연속 2!)`, 왼쪽 위 기록 `처치 1 · 점수 100 · 연속 1`.
9. **모바일(선택)**: Studio **Test → Device**에서 휴대폰 선택 후 ▶ Play. 왼쪽 조이스틱, 오른쪽 아래 점프·대시·**공격(빨간 버튼, 대시 왼쪽)**, 점프 위 실드, 오른쪽 위 **무기 칩 3개**. 공격 버튼을 누르면 무기별로 1발/연속/충전%, 무기 칩을 누르면 무기가 바뀝니다. `TextScaled` 덕분에 긴 문구도 잘리지 않아야 합니다.
10. **기존 3단계 회귀 확인**: 실드 3D 구체 · 충전 구역 A/B/C 회복(40/30/30/s) · 점유 표시 · 대시 25 · 달리기 22 모두 이전과 같이 동작.

### 오류가 날 때

| 증상 | 해결 |
|---|---|
| `rojo`를 찾을 수 없음 | 새 PowerShell 창에서 다시 실행. Path에 `C:\Tools\rojo` 추가 확인 |
| Studio Plugins 탭에 Rojo가 없음 | 플러그인 설치 후 Studio 완전히 재시작 |
| `[PulseClient] 서버 준비 신호를 받지 못했습니다` | Output에서 `[PulseServer]` 빨간 오류 먼저 확인 |
| `Config 검증 실패` 오류 | 바로 위 `Config 오류: ...` 줄의 값을 `Config.luau`에서 고치고 저장 |
| `Pulse.rbxlx`가 안 열림 | `rojo build default.project.json -o Pulse.rbxlx`로 다시 생성 |
| 발사가 `발사 거부 — NOT_IN_MATCH` | 매치가 InProgress가 아님 — 5단계 매치 흐름 전까지는 서버에서 `MatchService.startMatch`가 필요 |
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
python tests\run_combat_test.py             # 4단계 무기·전투·실드 연동·점수 로직 (Roblox 스텁 · 신규)
```

- `run_config_test.py` → Luau 검사 **556 통과 / 0 실패** + `default.project.json` 검사 4 통과 (`ALL PASS`)
  - 1~11장: 기존 Config·Constants 검사 유지(Remote 9개 · Action 8종 · Attributes 확장 반영)
  - **12장 (4단계 신규, 75항목)**: BLASTER/RAPID/CHARGER 수치(Range·FireRate·CooldownSeconds·Damage·MinDamage·EnergyCost·ChargeTimeSeconds·ChargeCurveExponent·ChargeMoveMultiplier·TracerColor/Width/Lifetime) · CHARGER 곡선 미리보기(25% 22.5 · 50% 30 · 100% 60) · `Config.Combat`(MaxAimMagnitude·TargetHitRadius·충전 단계·SwitchCooldownSeconds·SpreadEnabled) · `Config.Scoring.KillScore 100` · UI(공격 버튼·충전 게이지·처치/방어/점수/히트마커 색·무기 칩·공격 버튼 색이 다른 버튼과 구분) · PC 입력(MouseButton1 공격 · 1·2·3 무기 · 키 충돌 없음) · 모바일 공격/무기 전환 버튼 · 4단계 속성·오류 코드
- `run_movement_test.py` → **177 통과 / 0 실패** (`ALL PASS`) — 2단계와 같은 177항목이 4단계 코드에서도 그대로 통과
- `run_energy_shield_test.py` → **277 통과 / 0 실패** (`ALL PASS`) — 3단계 275항목 + 4단계 변경 반영(Config Phase 4 · Fire → `NOT_IN_MATCH` · SwitchWeapon 승인/`INVALID_WEAPON`/조작 payload `INVALID_PAYLOAD`)
- `run_combat_test.py` → **279 통과 / 0 실패** (`ALL PASS`) — Types·Config·Constants·EnergyService·MovementService·MatchService·ScoreService·CombatService·ActionService 원문 + Roblox 스텁(`Players`·`Humanoid:TakeDamage` 포함)
  - **[0]** 설정 검증 · Phase 4 · 무기별 피해량 조회 · 서버 확산(결정적 · 각도 ≤ SpreadDegrees · 단위 벡터 · 0°면 원래 방향)
  - **[1]** 무기별 기본 공격: BLASTER 25(→체력 75 · 에너지 95) · RAPID 8(→67 · 92) · CHARGER 풀 충전 60(→40 · 77, 완충 3단계) + Hit/Damaged 피드백
  - **[2]** 무기별 쿨다운: BLASTER 0.2초 거부/0.4초 승인 · RAPID 0.05초 거부/0.1초 간격 4연사 · CHARGER 1.0초 거부/1.25초 승인
  - **[3]** 사거리: BLASTER 119 명중/121 미타격 · RAPID 54/56 · CHARGER 199/201
  - **[4]** 방향: 정면 명중 · 반대/측면 미타격 · 조준선 2 studs 명중/3 studs 미타격 · NaN/Inf/0/100/문자열 → `INVALID_DIRECTION`(에너지 불변) · 방향 생략 시 캐릭터 정면
  - **[5]** 벽: 벽 5 < 대상 10 → 미타격·피해 0·에너지 소모·shotsHit 0 · 레이캐스트 제외 목록에 캐릭터 포함 · 벽 없음 명중 · 벽 15(대상 뒤) 명중 · 벽 9.9 미타격 · 벽 0 미타격
  - **[6]** 연속 제한: 같은 시각 RAPID 5회(승인 1·ON_COOLDOWN 4) · 토큰 버스트 25회(승인 1·쿨다운 19·RATE_LIMITED 5) · 교체 0.15초 거부/0.2초 승인 · 교체로 BLASTER 쿨다운 우회 불가
  - **[7]** CHARGER: 최소 20·0단계·이동 12.8→16 원복 · 1단계(≈29%) 23.4 · 2단계(≈58%) 33.6 · 완충 60(재요청 시작 시각 유지) · 초과 충전 10초 → 비율 1 클램프 · `charge=1.0`/`damage=999`/`chargeStart` payload → `INVALID_PAYLOAD` · `validateHit` override 999 거부 · 즉시 발사 20(클라이언트 주장 무시) · 교체·취소 시 충전 해제 + 속도 원복
  - **[8]** 실드 차단: 코드 `SHIELD_BLOCKED` · blocked true · 피해 0 · hit false · 에너지 소모 · 공격자 `ShieldBlocked(role=attacker,"실드에 막힘!")` · 방어자 `ShieldBlocked(role=defender,"공격 방어!")` · 방어자 shieldBlocks 1 · 공격자 shotsHit 0 · 재발사 ON_COOLDOWN
  - **[9]** 실드 종료 후: 803.5 만료 → 803.7 발사 명중 25 · blocked false · Hit/Damaged 피드백 · shieldBlocks 1 유지 · shotsHit 1 · ActionResponse 필드(hit·damage·blocked·killed·weaponId·direction·distance)
  - **[10]** 자기 자신: 본인 방향 발사 미타격 · 체력 100 유지 · 처치/점수 0 · `validateHit(본인→본인)` `INVALID_PAYLOAD` · 자해 `recordKill` 킬러 없음·점수 0·연속 0·사망 1회만 · 부활 후 사망 표시 해제
  - **[11]** 처치·점수 분리: A→B 4발 처치(kills 1 · score 100 · streak 1 · maxStreak 1 · damageDealt 100 · shotsFired 4 · shotsHit 4), B deaths 1 · Eliminated 방송 · 킬 피드 · 중복 `recordKill` nil · 사망자 대상 제외 · B 부활 후 재처치(streak 2 · score 200) · C→A 처치(A deaths 1 · streak 0 · kills 2 · maxStreak 2 · score 200 유지, C kills 1 · score 100 · streak 1) · `getSummary` · `MatchService.getSummary` · `endMatch` → `getLastSummary` 스냅샷 고정
  - **[12]** 비정상 요청: Fire `damage`/`charge`/`hitPlayer`/`energy` → `INVALID_PAYLOAD`(에너지 100 · shotsFired 0) · 정상 Fire 승인(거리 120) · SwitchWeapon `SUPER`/`123` → `INVALID_WEAPON` · 조작 payload → `INVALID_PAYLOAD` · RAPID로 ChargeStart → `INVALID_WEAPON` · ChargeStart payload 조작 → `INVALID_PAYLOAD` · 정상 ChargeStart · 토큰 버스트(1/19/5) · 죽은 플레이어 Fire/ChargeStart/SwitchWeapon → `DEAD` · 캐릭터 없음 → `NO_CHARACTER` · 에너지 4 Fire → `NOT_ENOUGH_ENERGY`(4 유지) · 에너지 14 ChargeStart → `NOT_ENOUGH_ENERGY` · validateHit override 상한 초과 → `INVALID_PAYLOAD`
  - **[13]** 퇴장 정리: 충전 중 `CombatService.remove` → 충전 해제 · 기본 무기 · 쿨다운 0 · 이동 배율 1 · WalkSpeed 16 · 내부 표 제거 · `ensure` 재입장 초기 상태 · 대시 시 `cancelCharge` + 대시 종료 후 WalkSpeed 16 · 사망 시 `cancelCharge` + 배율 1 · `ScoreService.remove` 최종 기록 반환·요약 유지

### 정적 검사 · 빌드 명령 (개발 환경에서 실행한 것)

```bash
# 문법·컴파일 (전체 .luau — 소스 18 + 테스트 4)
luau-compile --null <파일...>
# 타입·API 정적 검사 (Rojo sourcemap + Roblox 공식 타입 정의 필요)
rojo sourcemap default.project.json -o sourcemap.json
luau-lsp analyze --definitions=globalTypes.d.luau --sourcemap=sourcemap.json --platform=roblox src
# Place 파일 빌드
rojo build default.project.json -o Pulse.rbxlx
```

---

## 6. 4단계 검증 결과 (실제 실행한 것 / 못 한 것)

이 프로젝트는 **Roblox Studio가 없는 Linux 개발 환경**에서 만들어졌습니다. 그래서 "도구로 확인한 것"과 "Studio에서만 확인할 수 있는 것"을 나눕니다.

### 도구로 실제 확인한 것

| 검증 | 도구 / 방법 | 결과 |
|---|---|---|
| Luau 문법·컴파일 | `luau-compile --null` (Luau CLI) — 소스 18개 + 테스트 4개 | **전부 성공 · 오류 0** |
| 타입·API 정적 검사 | `luau-lsp analyze` + `globalTypes.d.luau` + Rojo sourcemap — `src/` 전체(strict) | **진단 0건** (오류 0 · 경고 0) |
| Place 파일 빌드 | `rojo build default.project.json -o Pulse.rbxlx` (Rojo 7.8.1) | **성공** — rbxlx **26 인스턴스** · **383,616 bytes** (약 375 KB) |
| 설정 정합성 테스트 | `python3 tests/run_config_test.py` | **556 통과 / 0 실패** + project.json 4 통과 |
| 이동·대시 로직 테스트 | `python3 tests/run_movement_test.py` | **177 통과 / 0 실패** |
| 3단계 에너지·실드·충전 구역 테스트 | `python3 tests/run_energy_shield_test.py` | **277 통과 / 0 실패** |
| 4단계 무기·전투·점수 테스트 | `python3 tests/run_combat_test.py` | **279 통과 / 0 실패** |
| **테스트 합계** | 4개 실행기 | **1,289 통과 / 0 실패** |
| 배포용 압축 파일 | `PULSE-phase4.zip` (python zipfile, `.git`·`sourcemap.json`·zip·`__pycache__`·임시파일 제외) | **생성 완료** — **34개 파일** · 약 300 KB (`pulse/` 아래 경로) |
| git 저장소 | 로컬 커밋만 (`git push`는 메인 검증 후) | `feat: phase 4 weapons, server combat, shield integration, and scoring` |

### Studio가 없어서 못 한 것 (직접 플레이로 확인 필요)

- **Roblox Studio ▶ Play 실제 실행**과 4단계 로그·HUD 문구가 위와 같이 나오는지
- **매치 InProgress에서의 실제 전투**: 매치 시작 UI/대기열이 5단계라서, Play 직후에는 `MatchService`가 Idle/Waiting 상태여서 `Fire`·`ChargeStart`가 `NOT_IN_MATCH`로 거부됩니다. Studio Command Bar에서 참가자 등록(`MatchService.registerPlayer`)과 `MatchService.startMatch()`를 호출해야 실제 발사·처치·점수 흐름을 볼 수 있습니다(단위 테스트는 `startMatch`를 호출해 검증)
- **다중 클라이언트 실전투**: 서버 레이캐스트·대상 탐색(2.4 studs)·실제 캐릭터 히트박스와의 일치, 치명타 없음, 랙 환경의 쿨다운·토큰 체감
- **CHARGER 충전 체감**: 1.2초 충전 중 이동 속도 12.8(걷기)/17.6(달리기)가 체감상 불편하지 않은지, 떼는 순간 발사가 자연스러운지(모바일 터치 릴리스 포함)
- **발사 빔·히트 스파크·제거 폭발**: `Part` 크기·굵기·페이드(`TweenService`)가 실제로 자연스러운지, 1인칭/3인칭 카메라에서 빔이 잘 보이는지, 총구 위치가 캐릭터 중심(HumanoidRootPart) 기준이라 어색하지 않은지
- **HUD 새 배치**: 위쪽 가운데 줄이 늘어난 상태(실드 게이지·충전 게이지·무기/이동/대시/실드/충전 5줄) + 왼쪽 위 점수 + 오른쪽 위 킬 피드·무기 칩이 모바일 가로 화면에서 겹치거나 잘리지 않는지(`TextScaled` 동작 포함)
- **모바일 공격 버튼·무기 칩**: 대시 왼쪽 72px 공격 버튼과 무기 칩 3개가 조이스틱·카메라 터치 회전과 동시에 눌리는지(멀티터치), `InputEnded`로 CHARGER 발사가 확실히 동작하는지
- **킬 피드·알림·히트마커**: 자동 페이드 시간(4초·1.4~2초·0.18/0.45초)과 겹침 여부
- **3단계 회귀**: 실드 3D 구체·충전 구역 A/B/C·점유 표시·대시 이동(2단계에서부터의 Studio 미검증 항목 포함)

### 알려진 한계 · 다음 단계로 넘긴 것

- **매치 시작 흐름 없음(5단계)**: 매치 시작 UI·대기열·팀 배정이 없어 실플레이에서 바로 전투를 시작할 수 없습니다.
- **부활 처리**: Roblox 기본 `CharacterAutoLoads`(5초)에 맡기고, `CharacterAdded`에서 `CombatService.onCharacterAdded`·`ScoreService.resetForRespawn`로 초기화합니다. 모드별 `RespawnSeconds`(3/4/1초) 적용은 5단계.
- **팀 구분(FriendlyFire)·승패 판정**: `Modes.FriendlyFire`·`ScoreLimit` 승리 조건은 아직 전투·매치에 연결하지 않았습니다.
- **투사체 비행 연출·카메라 흔들림·사운드**: 현재는 히트스캔 + 서버 레이캐스트 + 즉시 빔/스파크 연출입니다. `shakeCamera`는 보류.
- **GRID 전체 3D 맵 미구현**, **DataStore 실연동 없음**, **상점·스킨·랭크·매치메이킹 없음**(브리프대로 이번 단계 제외)

---

## 7. GitHub에 올리기

로컬 git 저장소에 1~4단계 커밋이 있습니다. 원격 저장소는 직접 만든 뒤 연결·push 하세요.

```powershell
cd C:\Projects\pulse
git remote add origin https://github.com/<본인아이디>/pulse.git
git branch -M main
git push -u origin main
```

- 올라가는 것: `src/`, `docs/`, `tests/`, `README.md`, `default.project.json`, `Pulse.rbxlx`, `.gitignore`, `.luaurc`
- 제외(`.gitignore`): `PULSE-phase1.zip` ~ `PULSE-phase4.zip`, `sourcemap.json`, `tests/_combined_*.luau`, Studio 잠금 파일

---

## 8. 문서 · 다음 단계

- [`docs/STUDIO_SETUP.md`](docs/STUDIO_SETUP.md) — Windows 10 설치부터 Studio Connect·4단계 동작 확인·오류 해결
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — 인스턴스 구조, 서버/클라이언트 역할, 서버 권위 체크리스트, 4단계 모듈 인터페이스, 확장 규칙
- [`docs/ROADMAP.md`](docs/ROADMAP.md) — 1~4단계 완료 내역과 5단계 이후 계획

**다음 단계(5단계) 미리보기:** GRID 3D 맵 본구현(중앙 광장·좌우 통로·2층·계단·엄폐물) · 게임 모드 4종의 대기 → 시작 → 진행 → 종료 흐름과 팀 배정·스폰 · 점수판/결과 화면 · 팀 구분(FriendlyFire) · 승패 판정.

---

## 9. 변경 이력

| 날짜 | 버전 | 내용 |
|---|---|---|
| 2027-01-01 | v0.1.0-phase1 | **1단계 완료** — 프로젝트 구조, Rojo 설정, 공용 모듈 4개, 서버 서비스 5개 + 부트스트랩, 클라이언트 컨트롤러 3개 + 부트스트랩, HUD 뼈대, 문서 4종, 정합성 테스트 293항목, `Pulse.rbxlx` 빌드 |
| 2027-01-02 | v0.2.0-phase2 | **2단계 완료** — `Config.Movement`·`Config.Dash`·`Config.TestZone`, 서버 권위 `MovementService`(대시 검증·벽 레이캐스트 클램프·CFrame 서버 이동·토큰 버킷·Sprint), Heartbeat 루프, `MapService.buildTestZone`, PC Shift/Q + 모바일 조이스틱·점프·대시 버튼, HUD, 대시 Highlight/Trail, `tests/movement_dash_test.luau`(177항목), 설정 테스트 395항목 |
| 2027-01-02 | v0.3.0-phase3 | **3단계 완료** — 실드(40 · 3.5초 유지 + 2.5초 재사용 대기 · 공격 차단 판정 `SHIELD_BLOCKED`), 서버 3D 실드 구체(`ShieldVisualService`), 충전 구역 A/B/C 파트·매 프레임 판정·점유 표시, PC E 실드 + 모바일 실드 버튼, HUD 실드 상태·게이지·충전 표시, `ActionService` 요청 검증, `tests/energy_shield_test.luau` 275항목 + 설정 테스트 481항목, `PULSE-phase3.zip`, 문서 4종 갱신 |
| 2027-01-02 | **v0.4.0-phase4** | **4단계 완료** — 무기 3종(BLASTER 25 · RAPID 8/10·s · CHARGER 20~60/1.2초, 쿨다운·확산·충전 곡선·이동 배율·발사 빔), 서버 권위 `CombatService.requestFire`(토큰·무기별 쿨다운·방향 검증·벡터 레이캐스트 벽 차단·대상 탐색 2.4 studs·`TakeDamage`), CHARGER 서버 충전(`ChargeStart`/`ChargeCancel`), 실드 연동(공격자 `실드에 막힘!` · 방어자 `공격 방어!` 피드백), `ScoreService`(처치·사망·점수 100·연속/최고 연속·피해량·명중·실드 방어·킬 피드·경기 종료 통계 스냅샷), `ActionService` Fire/SwitchWeapon/ChargeStart/ChargeCancel + 조작 payload 즉시 거부, PC 좌클릭·1/2/3 + 모바일 공격 버튼·무기 칩, HUD 무기/공격 상태·충전 게이지·점수 기록·킬 피드·알림·히트마커, `EffectsController` 발사 빔·히트 스파크·제거 폭발·실드 차단 호출, `tests/combat_weapons_test.luau` 279항목 + 설정 테스트 556항목 + 에너지·실드 277항목, `Pulse.rbxlx`·`PULSE-phase4.zip`, 문서 4종 갱신 |
