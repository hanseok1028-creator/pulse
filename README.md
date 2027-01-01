# PULSE

> **3D 멀티플레이 경쟁 게임** — Roblox Studio / Luau / Rojo
> 현재 버전: **v0.3.0-phase3** · **3단계(펄스 에너지·실드·충전 구역 A/B/C·HUD·시각 효과) 완료**

PULSE는 펄스 에너지(최대 100)로 **대시(25)** 와 **실드(40)** 를 쓰고, 성격이 다른 **무기 3종(BLASTER · RAPID · CHARGER)** 으로 싸우는 Roblox 3D 멀티플레이 경쟁 게임입니다. 모바일을 우선 설계하고 PC도 함께 지원합니다.

**3단계에서 실제로 동작하는 것**

- **실드(40)** — 서버가 지속 **3.5초** + 종료 후 재사용 대기 **2.5초**를 관리. 활성 중에는 **모든 클라이언트가 보는 3D 실드 구체**(`ForceField` 반투명 구 + `WeldConstraint`, 플레이어 개인 `PulseColor`)가 캐릭터에 붙고, **공격 차단 판정**(`CombatService.validateHit` → 피해 0 · `blocked = true` · `SHIELD_BLOCKED`)이 동작합니다. 실드 중에도 이동·달리기·점프·대시는 그대로 가능
- **충전 구역 A/B/C** — `Workspace.PulseEnergyZones`에 실제 파트 3곳: **A 중앙**(반지름 14 · **+30/s**) · **B 좌**(−36 · **+20/s**) · **C 우**(+36 · **+20/s**). Heartbeat가 **매치 상태와 무관하게** 매 프레임 판정해 구역 안이면 기본 자동 회복(10/s)에 합산(A 40/s · B·C 30/s, 최대 100), **벗어나면 즉시 추가 회복 중단**
- **점유 표시** — 서버가 구역 파트의 `OccupiedCount`·`ZoneOccupied` 속성, 투명도(0.5 ↔ 0.15), 빛 밝기(0.4 ↔ 2.2), 라벨(`A · 충전 +30/s · 사용 중 N명`)을 바꿔 모든 클라이언트가 "누가 쓰고 있는지"를 봅니다
- **서버 권위 에너지** — 대시 25 · 실드 40 차감, 2.5초 지연 뒤 10/s 자동 충전, 최대 100 상한·0 하한 (클라이언트가 에너지를 직접 바꿀 수 없음)
- **PC 조작** — WASD · Space(기본 이동/점프), Shift 달리기, Q 대시, **E 실드**
- **모바일 조작** — 왼쪽 가상 조이스틱, 오른쪽 점프(72px) · 대시(72px) · **실드(72px)** 버튼. 실드 버튼은 쿨다운 숫자·어두운 오버레이, 활성 중 강조 테두리(UIStroke) + 남은 유지 시간, 에너지 <40이면 "부족". **공격 버튼 자리(대시 왼쪽)는 비워 둠**
- **HUD** — 에너지 수치(`75 / 100`)와 부드럽게 움직이는 게이지, 대시 상태(가능/쿨다운 N.N초/부족), **실드 상태(가능/활성 N.N초/쿨다운 N.N초/부족)**, **실드 지속시간 게이지(활성 중에만)**, **충전 중 (A +30/s)** 표시(구역 밖에서는 숨김), 화면 크기 반응형 UIScale
- **연출** — 대시 Highlight/Trail, 실드 켜짐/꺼짐 로컬 강조·요청 거부 깜빡임·차단 소구(`EffectsController`), 실드 3D 구체(서버 `ShieldVisualService`) — 외부 에셋 ID 없음
- **서버 검증** — `ActionService`가 ActionRequest 형식·허용 Action·payload 키(에너지 조작 시도 거부)·토큰 버킷(초당 20회)을 검사. Shield는 `ALREADY_SHIELDED`·`ON_COOLDOWN`·`NOT_ENOUGH_ENERGY`·`RATE_LIMITED`로 차단
- **기존 2단계 기능 유지** — 걷기 16 · 달리기 22 · 점프 50 · 펄스 대시(에너지 25 · 쿨다운 1.1초 · 벽 클램프 · 14 studs) · 2단계 테스트용 구역 `Workspace.PulseTestZone`

아직 만들지 않은 것: 무기 발사·전투(피해/사망/부활)·매칭·GRID 전체 3D 맵·상점·DataStore 실연동. `Fire`·`SwitchWeapon` 요청은 `NOT_IMPLEMENTED_PHASE_3`로 응답합니다. (로드맵은 [`docs/ROADMAP.md`](docs/ROADMAP.md))

---

## 1. 게임 핵심 설정

모든 수치는 [`src/shared/PulseShared/Config.luau`](src/shared/PulseShared/Config.luau) 한곳에 있습니다.

### 펄스 에너지

| 항목 | 값 |
|---|---|
| 최대 에너지 | **100** |
| 대시 1회 소모 | **25** (`Config.Energy.DashCost`, `Config.Dash`에는 중복 정의하지 않음) |
| 실드 1회 소모 | **40** (`Config.Energy.ShieldCost`) — **3단계에서 실제 동작** |
| 실드 유지 / 재사용 대기 | **3.5초** / **2.5초** (실드가 끝난 시점부터 대기 · `Config.Energy.ShieldDurationSeconds` / `ShieldCooldownSeconds`) |
| 실드 3D 구체 | 지름 **7 studs** · 투명도 **0.55** · `ForceField` + `WeldConstraint` (`Config.Energy.ShieldVisualDiameter` / `ShieldVisualTransparency`) |
| 자동 충전 | 마지막 소모(대시·실드) 후 **2.5초** 뒤부터 **10 / 초** |
| 충전 구역 추가 회복 | **A 중앙 30 / 초**, **B 좌 20 / 초**, **C 우 20 / 초** — 기본 자동 회복(10/s)에 합산 → A 40/s · B·C 30/s. **매치 상태와 무관하게** Heartbeat가 매 프레임 판정 |
| 부활 시 에너지 | 100 |

### 실드 · 충전 구역 A/B/C (3단계)

| 구역 | Id | Label | 위치 (X, Z) | 반지름 / 높이 | 추가 회복 | 색 |
|---|---|---|---|---|---|---|
| **A 중앙 광장** | `CenterPlaza` | `A` | (0, 0) | 14 / 10 studs | **+30 / 초** (총 40/s) | `#22D3EE` |
| **B 좌측 통로** | `LeftLane` | `B` | (−36, 0) | 8 / 10 studs | **+20 / 초** (총 30/s) | `#A78BFA` |
| **C 우측 통로** | `RightLane` | `C` | (+36, 0) | 8 / 10 studs | **+20 / 초** (총 30/s) | `#F59E0B` |

- 3단계 테스트 구역(`Workspace.PulseTestZone`, 96×96 → X·Z −48~48) **안에서 실제로 들어가 볼 수 있도록** 좌우 구역을 ±36에 두었습니다(높이 10은 구역 안에서 점프해도 판정이 유지되도록).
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

### 무기 3종 (공정 밸런스 · 특징 분리) — 4단계에서 구현

| 무기 | 역할 | 피해량 | 연사(발/초) | 사거리(studs) | 투사체 속도 | 발사당 에너지 | 충전 시간 | 초당 최대 피해(DPS) |
|---|---|---|---|---|---|---|---|---|
| **BLASTER** 블래스터 | 균형형 | 25 | 2.5 | 120 | 120 | 5 | 0 | 62.5 |
| **RAPID** 래피드 | 근접 연사형 | 8 | 10 | 55 | 140 | 3 | 0 | 80 |
| **CHARGER** 차저 | 고위력 저격형 | 60 | 0.8 | 200 | 220 | 15 | 1.2초 | 48 |

### 게임 모드 4종 — 4단계에서 구현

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

GRID 전체 맵을 만들기 전에 **벽·장애물 충돌과 대시 거리 클램프를 Studio에서 바로 확인**하려고 만든 작은 연습 구역입니다. (GRID 본구현이 아닙니다)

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
| `EnergyZone_A` / `_B` / `_C` | `Shape = Cylinder`를 90° 돌린 바닥 네온 원판(두께 0.2 studs, 지름 = 반지름×2). `Anchored = true` · **`CanCollide = false`** · `CanTouch = false` · `CanQuery = false` · `CastShadow = false` |
| 속성 | `Pulse_ZoneId`(`CenterPlaza`…) · `Pulse_ZoneLabel`(`A`/`B`/`C`) · `Pulse_ZoneRegen`(30/20/20) · **`Pulse_OccupiedCount`**(0부터) · **`Pulse_ZoneOccupied`**(false/true) |
| 태그 | `Pulse_EnergyZone` |
| `ZoneGlow` (PointLight) | 비어 있을 때 밝기 0.4 → 사용 중이면 **2.2**, 범위 = 반지름 + 6 |
| `ZoneLabel` (BillboardGui + TextLabel) | `A · 충전 +30/s` → 사용 중이면 `A · 충전 +30/s · 사용 중 1명` |
| 원판 투명도 | 비어 있을 때 0.5 → 사용 중이면 **0.15** (서버가 바꾸므로 모든 클라이언트에 복제) |

---

## 2. 조작법 (3단계)

### PC

| 동작 | 키 | 처리 |
|---|---|---|
| 이동 | `W` `A` `S` `D` (화살표도 가능) | Roblox 기본 캐릭터 이동 그대로 |
| 점프 | `Space` | Roblox 기본 점프 그대로 (JumpPower 50) |
| 달리기 | `LeftShift` / `RightShift` 누르는 동안 | `ActionRequest` Sprint(true/false) → 서버가 `Humanoid.WalkSpeed` 22 ↔ 16 |
| 대시 | `Q` | `ActionRequest` Dash(방향) → 서버 검증 → 에너지 25 차감 후 서버가 이동 |
| **실드** | **`E`** | `ActionRequest` Shield(payload 없음) → 서버 검증(토큰·생존·중복·재사용 대기·에너지 40) → 40 차감 + 3.5초 활성 + 3D 구체 |

- 대시 방향: ①지금 이동 중이면 그 방향(수평) → ②멈춰 있으면 카메라가 보는 방향(수평) → ③둘 다 없으면 -Z.
- 창 포커스를 잃으면 Shift 달리기는 자동으로 풀립니다.
- PC에서는 모바일 버튼/조이스틱을 만들지 않고, 왼쪽 아래에 키 안내(`WASD 이동 · Shift 달리기 · Q 대시 · E 실드 · Space 점프`)를 띄웁니다.

### 모바일 (가로 화면 우선, `UserInputService.TouchEnabled`)

| 동작 | 위치 | 설명 |
|---|---|---|
| 이동 | 왼쪽 아래 **가상 조이스틱** | 터치 드래그(아날로그, 8방향 이상) → 카메라 기준 상대 방향으로 `Humanoid:Move`, 놓으면 복귀. 데드존 12% |
| 점프 | 오른쪽 아래 **점프** 버튼 (72px) | 누르면 `Humanoid.Jump = true` |
| 대시 | 점프 왼쪽 **대시** 버튼 (72px) | 누르면 Dash 요청. **쿨다운 중에는 남은 초(예: 0.8) + 어두운 오버레이**, **에너지 <25이면 "부족" + 붉은 글자** |
| **실드** | **점프 바로 위 실드 버튼** (72px · `#A78BFA`) | 누르면 Shield 요청. **활성 중에는 강조 테두리 + 남은 유지 시간(3.4…)**, **재사용 대기 중에는 남은 초 + 어두운 오버레이**, **에너지 <40이면 "부족" + 비활성 색** |
| 공격(발사) | — | **4단계에서 추가** — 대시 버튼 왼쪽(`2 × (72 + 12)px`) 자리를 비워 둠 |

- 버튼·조이스틱 크기는 `Config.UI.TouchButtonSize = 72`(≥64px 요구 충족) · `JoystickRadius = 56` · `JoystickKnobSize = 48`.
- 화면 크기가 바뀌면 `UIScale`을 다시 계산합니다(기준 0.9~1.25배, 터치 버튼이 64px 아래로 내려가지 않게 최소 0.9). Studio 에뮬레이터에서 `TouchEnabled = true`이면 모바일 UI가 보입니다.
- **기본 Roblox 모바일 컨트롤 처리**: 우리 조이스틱·점프 버튼이 기본 TouchGui 썸네일 스틱·점프 버튼과 겹치지 않도록, `PlayerScripts`의 `PlayerModule:GetControls():Disable()`로 기본 모바일 컨트롤을 끕니다. 카메라 터치 회전은 Roblox 기본 CameraModule이 그대로 맡습니다. (이 처리가 실패하면 경고만 남기고 커스텀 조작은 계속 동작합니다)

### 대시 · 실드 실패 응답 코드 (`Constants.Errors`)

| 코드 | 의미 |
|---|---|
| `NOT_ENOUGH_ENERGY` | 에너지가 모자람 — 대시 25 미만 / **실드 40 미만** |
| `ON_COOLDOWN` | 대시 쿨다운(1.1초) 중 / **실드 재사용 대기(종료 후 2.5초) 중** |
| `ALREADY_SHIELDED` | **이미 실드가 켜져 있음 (3단계)** |
| `SHIELD_BLOCKED` | **실드 활성 중인 대상에게 공격이 막힘 — 피해 0 · `blocked = true` (3단계)** |
| `NOT_IMPLEMENTED_PHASE_3` | **Fire · SwitchWeapon(무기 전투는 4단계)** |
| `ALREADY_DASHING` | 이미 대시가 진행 중 |
| `DASH_BLOCKED` | 바로 앞에 벽이 있어 안전 거리를 남기고 갈 곳이 없음 (에너지 미차감) |
| `AIR_DASH_DISABLED` | 공중 대시가 설정으로 꺼져 있음 (`AllowAirDash=false`일 때) |
| `INVALID_DIRECTION` | 방향이 NaN/Inf/0/과대 길이/수직 전용 등 |
| `RATE_LIMITED` | 요청 속도 상한 초과 |
| `DEAD` / `NO_CHARACTER` | 캐릭터가 없거나 사망 |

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
│   └── ROADMAP.md                  # 1~3단계 완료 내역과 4단계 이후 계획
├── src/
│   ├── shared/PulseShared/         # → ReplicatedStorage.PulseShared
│   │   ├── Config.luau             # 에너지·실드·충전 구역 A/B/C·이동·대시·무기·모드·맵·테스트 구역·UI·입력·저장 + validate()
│   │   ├── Types.luau              # Luau strict 타입 정의 (EnergyEntry, PlayerStateUpdate, MovementSnapshot 등)
│   │   ├── Constants.luau          # Remote·상태·Action·속성/태그(실드·충전 구역 포함)·오류 코드·저장 설정
│   │   └── Net.luau                # RemoteEvent/Function 생성·조회·준비 신호 유틸
│   ├── server/PulseServer/         # → ServerScriptService.PulseServer (Script + 자식 ModuleScript 8)
│   │   ├── init.server.luau        # 부팅 · 서비스 초기화 · Heartbeat(대시 이동·충전 구역 판정·점유·에너지) · 플레이어 정리
│   │   ├── DataService.luau        # 저장 데이터 뼈대 (기본 프로필·sanitize·DataStore 래퍼)
│   │   ├── MapService.luau         # GRID 메타 조회 + buildTestZone + (3단계) buildEnergyZones·점유 표시
│   │   ├── EnergyService.luau      # 펄스 에너지·실드 서버 권위 (실드 검증/만료/쿨다운·차단 판정·충전 구역 상태)
│   │   ├── MovementService.luau    # 서버 권위 이동·달리기·대시·벽 클램프·속도 제한
│   │   ├── MatchService.luau       # 모드·매치 상태 머신
│   │   ├── CombatService.luau      # 무기 조회 + (3단계) requestShield 위임 · validateHit 실드 차단 판정
│   │   ├── ShieldVisualService.luau # (3단계 신규) 서버가 만드는 3D 실드 구체(부착·제거·PulseColor 반영)
│   │   └── ActionService.luau      # (3단계 신규) ActionRequest 형식·허용 Action·payload 키·속도 제한·분배
│   └── client/PulseClient/         # → StarterPlayer.StarterPlayerScripts.PulseClient
│       ├── init.client.luau        # 부팅 · 상태 수신 → HUD/연출 · 매 프레임 이동/대시/실드/충전 표시 갱신
│       ├── InputController.luau    # PC 키(Shift·Q·E) + 모바일 조이스틱·점프·대시·실드 버튼 + 대시/실드 상태 표시
│       ├── HudController.luau      # 에너지 바(보간) · 대시/실드 상태 · 실드 게이지 · 충전 표시 · 반응형 UIScale
│       └── EffectsController.luau  # 펄스 색 · 대시 Highlight/Trail · 실드 강조/거부/차단 훅
└── tests/
    ├── config_consistency_test.luau # Config·Constants 정합성 (Luau CLI · 3단계 항목 포함)
    ├── run_config_test.py           # + default.project.json StarterPlayer 검사
    ├── movement_dash_test.luau      # 2단계 이동·대시·충전·속도 제한 로직 테스트
    ├── run_movement_test.py         # Roblox 스텁과 함께 EnergyService·MovementService 원문을 합쳐 실행
    ├── energy_shield_test.luau      # (3단계 신규) 에너지·실드·충전 구역·차단 판정·요청 차단·퇴장 정리 12항목
    └── run_energy_shield_test.py    # (3단계 신규) 서버 모듈 8개 원문 + Roblox 스텁을 합쳐 실행
```

### 파일별 역할 한 줄 요약 (3단계 기준)

| 파일 | 역할 | 3단계에서 실제로 하는 일 |
|---|---|---|
| `Config.luau` | 모든 수치·설정 | `Version 0.3.0-phase3` · `Phase 3`, 실드 지속 3.5초/대기 2.5초/구체 7 studs, 충전 구역 A·B·C (`Label`·`Color`·±36·높이 10·30/20/20/s), UI 실드 버튼·충전 색·게이지, `validate()` 확장 |
| `Types.luau` | 공용 타입 | `EnergyZoneSpec.Label/Color`, `EnergyEntry`(실드 대기·토큰·충전 구역·회복 속도), `PlayerStateUpdate`(shieldRemaining·shieldCooldownRemaining·dashAvailable·shieldAvailable·chargingZoneId·chargingRate·zoneRegenPerSecond·isCharging), `ActionResponse`(shield·blocked·damage), `FeedbackKind.ShieldBlocked` |
| `Constants.luau` | 이름 모음 | `Version` 동기화, `Attributes`(ShieldRemaining·ShieldCooldown·ChargingZone·ChargingRate·PulseColor·ZoneLabel·ZoneOccupied·OccupiedCount·ShieldVisual), `Tags.ShieldVisual`, `Errors`(ALREADY_SHIELDED·SHIELD_BLOCKED·NOT_IMPLEMENTED_PHASE_3) |
| `init.server.luau` | 서버 시작점 | 서비스 8개 초기화, Heartbeat: 실드 만료·**충전 구역 매 프레임 판정(매치 무관)**·구역 회복 합산·점유 표시(0.25초)·대시 이동, 실드 시각 리스너 연결, `ActionService` 위임, 퇴장 시 연결·실드·에너지·점유 정리 |
| `EnergyService.luau` | 에너지·실드 | `requestShield`(토큰→생존→ALREADY_SHIELDED→ON_COOLDOWN→NOT_ENOUGH_ENERGY→40 차감·활성), `getShieldRemaining`·`getShieldCooldownRemaining`·`canActivateShield`·`tryBlockHit`·`deactivateShield`, `setChargingZone`, `setShieldVisualListener`, `update`(만료·회복 합산·`LastRegenRate`) |
| `MovementService.luau` | 이동·대시 | (2단계 그대로 — 실드 중에도 달리기·대시 승인, 이동 속도 0 처리 없음) |
| `MatchService.luau` | 매치 | (변경 없음) |
| `CombatService.luau` | 전투 검증 | `requestShield` → `EnergyService.requestShield` 위임, `tryBlockHit`, `validateHit`가 실드 활성 중 **피해 0 · `SHIELD_BLOCKED` · `blocked = true`** 판정 (4번째 반환값) |
| `ShieldVisualService.luau` | **3D 실드(신규)** | `attach`(Ball·ForceField·투명 0.55·WeldConstraint·`PulseColor` 반영) · `detach`(Destroy) · `isAttached` |
| `ActionService.luau` | **요청 검증(신규)** | 형식 검사 → RequestState → 허용 Action → payload 허용 키 검사(에너지 조작 거부) → 속도 제한 → Dash·Sprint·Shield 분배, Fire/SwitchWeapon → NOT_IMPLEMENTED_PHASE_3 |
| `MapService.luau` | 맵·구역 | `buildTestZone()` 유지 + `buildEnergyZones()`(Workspace.PulseEnergyZones 3곳) · `setZoneOccupantCount`·`applyZoneOccupancy`·`resetZoneOccupancy`·`getZoneOccupantCount`·`getEnergyZonePart`·`getEnergyZoneByLabel` |
| `InputController.luau` | 입력 | PC **E 실드**, 모바일 **실드 버튼**(점프 위 72px) · `requestShield()` · `setShieldStatus(active, remaining, cooldownRemaining, energyEnough)` |
| `HudController.luau` | HUD | `setShieldStatus`, `setChargingZone`, 실드 지속시간 게이지, 에너지 라벨 `· 실드 ON`, 대시/실드 문구 개선, 키 안내 E 추가 |
| `EffectsController.luau` | 연출 | `playShield`(켜짐/꺼짐 강조), `playShieldDenied`, `playShieldBlocked` 추가 (대시 연출 유지) |
| `init.client.luau` | 클라 시작점 | 실드 상태·타이머 추적, 충전 구역 표시 전달, Shield 응답 분기, 매 프레임 실드/대시 상태를 HUD·터치 버튼에 반영 |
| `tests/*` | 검증 | 설정 정합성 **481항목** + project.json 4 / 이동·대시 **177항목** / 3단계 에너지·실드·충전 구역 **275항목** |

---

## 4. 설치·실행 (Windows 10)

> 준비물: Roblox Studio · Git for Windows(선택) · Rojo 7.8.1 · Luau CLI(테스트용, 선택) · VS Code + Luau Language Server(권장).
> 자세한 단계별 설명은 [`docs/STUDIO_SETUP.md`](docs/STUDIO_SETUP.md)에 있습니다.

1. `PULSE-phase3.zip`을 풀어 `C:\Projects\pulse`에 둡니다. (또는 GitHub에서 `git clone`)
2. **방법 A — Rojo 라이브 동기화**: `cd C:\Projects\pulse` → `rojo serve` → Studio에서 새 Baseplate를 열고 **Plugins → Rojo → Connect** (`localhost:34872`).
3. **방법 B — 빌드된 파일 열기(가장 빠름)**: `Pulse.rbxlx`를 Studio에서 엽니다. 다시 빌드하려면 `rojo build default.project.json -o Pulse.rbxlx`.

### ▶ Play 후 확인할 것 (3단계)

1. **Output 창 로그** (문구는 코드 기준이며 Studio 실실행은 아직 사람이 확인하지 않았습니다 — 6장 참고)
   - `[PulseServer] MapService: 2단계 테스트용 구역 생성 — 파트 9개 ... (Workspace.PulseTestZone)`
   - `[PulseServer] MapService: 충전 구역 3곳 생성 — A 중앙 광장(30/s) · B 좌측 통로(20/s) · C 우측 통로(20/s) (Workspace.PulseEnergyZones)`
   - `[PulseServer] EnergyService 초기화 — 최대 100, 대시 25, 실드 40 (3.5초 유지 + 2.5초 대기), 자동 충전 10/s, 충전 구역 A 30/s 가산`
   - `[PulseServer] CombatService 초기화 — 무기 3종(BLASTER, RAPID, CHARGER), 실드 차단 판정 준비 완료(실드 40 · 3.5초 유지) ...`
   - `[PulseServer] ShieldVisualService 초기화 — 3D 실드 구체(지름 7 studs, 투명도 0.55, ForceField + WeldConstraint, 플레이어 PulseColor 반영)`
   - `[PulseServer] ActionService 초기화 — ActionRequest 검증·분배 준비(Dash · Sprint · Shield · RequestState)`
   - `[PulseServer] 3단계 초기화 완료 — PULSE v0.3.0-phase3 / ... / 실드 40 (지속 3.5초 + 재사용 대기 2.5초) / 충전 구역 3곳(A 30/s · B/C 20/s) / 맵 GRID`
   - `[PulseClient] HudController 초기화 — HUD 생성 (PC, 에너지 바 300×20, 실드 게이지 6px, 배율 ...)`
   - `[PulseClient] InputController 초기화 — 플랫폼 Desktop (WASD·Space 기본, Shift 달리기, Q 대시, E 실드), 1인당 초당 요청 상한 20회`
   - `[PulseClient] 서버 요청 경로 확인 완료 — RequestState (에너지 100 / 100)`
2. **HUD**: 위쪽 가운데 에너지 바(`펄스 에너지  100 / 100`), 그 아래 `무기: 블래스터 (균형형)` → `이동: 걷기` → `대시: 가능 (Q / 대시 버튼)` → `실드: 가능 (E / 실드 버튼)`. 충전 표시 줄은 구역 밖이라 숨김. PC 왼쪽 아래 `WASD 이동 · Shift 달리기 · Q 대시 · E 실드 · Space 점프`. 아래쪽 문구 `PULSE v0.3.0-phase3 · 3단계 에너지·실드·충전 구역`.
3. **실드(E)**: 누르면 에너지 `100 → 60`, `실드: 활성 3.4초` 카운트다운 + 에너지 바 아래 **보라색 실드 게이지**가 줄어듦, 캐릭터를 반투명 **구형 실드 구체**가 감쌈. 3.5초 뒤 구체가 사라지고 `실드: 쿨다운 2.5초` → 0이 되면 `실드: 가능`.
4. **실드 중 이동**: 실드가 켜진 상태에서도 걷기·달리기(Shift, 22)·대시(Q, 14 studs)가 그대로 동작하고 이동 속도가 0이 되지 않음.
5. **거부 피드백**: 활성 중 다시 E → `[PulseClient] 실드 거부 — ALREADY_SHIELDED` + 붉은 깜빡임. 쿨다운 중 → `ON_COOLDOWN`. 에너지 40 미만 → `NOT_ENOUGH_ENERGY`, HUD `실드: 부족 (필요 40)`.
6. **충전 구역 A/B/C**: 스폰(0, 3.5, 20)에서 앞으로 걸어 중앙의 청록 원판(**A**, 0,0,0)에 들어가면 HUD에 **`충전 중 (A +30/s)`**(초록)가 뜨고, 원판이 밝아지며 머리 위 라벨이 `A · 충전 +30/s · 사용 중 1명`으로 바뀝니다. 에너지를 60으로 만든 뒤 들어가면 2.5초 지연 후 **40/s**로 차오름. 원판을 벗어나면 표시가 사라지고 추가 회복이 즉시 멈춰 기본 10/s만 돕니다. 왼쪽 벽(TestWall_Side, x=−24)을 돌아가 **B**(−36,0,0, 보라), 오른쪽 **C**(+36,0,0, 주황)에서도 같은 방식(**+20/s**, 총 30/s).
7. **점유 표시**: 테스트 → 로컬 서버 2명(또는 친구 1명)으로 같은 구역에 서면 `OccupiedCount = 2`, 라벨 `사용 중 2명`.
8. **자동 충전(2단계 유지)**: 대시·실드 후 2.5초 동안 에너지가 그대로다가 그 뒤 1초에 10씩 회복.
9. **모바일(선택)**: Studio **Test → Device**에서 휴대폰 선택 후 ▶ Play. 왼쪽 조이스틱, 오른쪽 아래 점프·대시, **점프 바로 위 실드 버튼**이 보이고 기본 썸네일 스틱은 없어야 합니다. 실드 버튼은 쿨다운 숫자/부족/활성 테두리로 바뀝니다. **공격 버튼 자리(대시 왼쪽)는 비어 있습니다.**
10. **멀티플레이**: 다른 플레이어가 실드를 켜면 그 캐릭터에도 구체가 보이고(서버가 만든 파트), 플레이어 `Pulse_PulseColor` 속성(기본 `#22D3EE`) 색이 반영됩니다.

### 오류가 날 때

| 증상 | 해결 |
|---|---|
| `rojo`를 찾을 수 없음 | 새 PowerShell 창에서 다시 실행. Path에 `C:\Tools\rojo` 추가 확인 |
| Studio Plugins 탭에 Rojo가 없음 | 플러그인 설치 후 Studio 완전히 재시작 |
| `[PulseClient] 서버 준비 신호를 받지 못했습니다` | Output에서 `[PulseServer]` 빨간 오류 먼저 확인 |
| `Config 검증 실패` 오류 | 바로 위 `Config 오류: ...` 줄의 값을 `Config.luau`에서 고치고 저장 |
| `Pulse.rbxlx`가 안 열림 | `rojo build default.project.json -o Pulse.rbxlx`로 다시 생성 |
| 기본 모바일 스틱과 버튼이 같이 보임 | `PlayerModule` 컨트롤 끄기가 실패한 경우 — Output의 경고 확인. 커스텀 조작은 그대로 동작 |
| 실드 구체가 캐릭터를 따라오지 않음 | `WeldConstraint`(Part0 = HumanoidRootPart, Part1 = 구체)이 캐릭터에 붙었는지 Explorer에서 확인. 6장의 Studio 미검증 항목 |

---

## 5. 테스트하기 (Roblox 없이)

[Luau CLI](https://github.com/luau-lang/luau/releases)의 `luau` 실행 파일과 Python 3가 필요합니다.

```powershell
cd C:\Projects\pulse
$env:LUAU = "C:\Tools\luau\luau.exe"       # PATH에 있으면 이 줄 생략
python tests\run_config_test.py             # 설정 정합성 + default.project.json
python tests\run_movement_test.py           # 2단계 이동·대시 로직 (Roblox 스텁)
python tests\run_energy_shield_test.py      # 3단계 에너지·실드·충전 구역 로직 (Roblox 스텁 · 신규)
```

- `run_config_test.py` → Luau 검사 **481 통과 / 0 실패** + `default.project.json` 검사 4 통과 (`ALL PASS`)
  - 1~8장: Config.validate, 에너지·무기·모드·GRID·UI/입력·저장 기본값·Constants(Remote 8개, Action 6종, 오류 코드 등)
  - 9장: `Movement`(16/22/50/UseJumpPower/AirControl) · `Dash` · `Character` 별칭 일치 · **`Config.Phase 3` · `Config.Version 0.3.0-phase3`**
  - 10장: `TestZone` (바닥·스폰·파트 8개 역할/경계/색/재질, 태그·속성 키)
  - **11장 (3단계 신규)**: 최대 100 · 자동 회복 10/s · 지연 2.5초 · 대시 25 · 실드 40 · 실드 지속 3.5초(3~4초 범위) · 재사용 대기 2.5초(≥1.5초) · 3D 구체 지름·투명도 · 충전 구역 A(중앙 0,0 · 반지름 14 · 30/s) / B(왼쪽 −36 · 8 · 20/s) / C(오른쪽 +36 · 8 · 20/s) · Label·Color 고유 · 테스트 구역 바닥 안에 들어옴 · Height ≥ 9 · 합산 회복 40/30/30/s · UI 실드 버튼·충전 색·게이지 · PC 실드 키 E 하나(대시·달리기와 안 겹침) · 모바일 실드 버튼 · 신규 오류 코드 3종(ALREADY_SHIELDED·SHIELD_BLOCKED·NOT_IMPLEMENTED_PHASE_3) · 속성/태그 9종 · `Constants.Version = 0.3.0-phase3`
  - 12장(Python): `default.project.json` StarterPlayer(16 / 50 / true) · `ScreenOrientation LandscapeSensor`
- `run_movement_test.py` → **177 통과 / 0 실패** (`ALL PASS`) — 2단계와 같은 177항목이 3단계 코드에서도 그대로 통과
  - 설정 수치, Sprint 16↔22, 지상 대시(100→75 · 14 studs · 벽 클램프 · DashBlocked), 쿨다운 1.1초, 공중 대시, 방향 검증 10종, 벽 거리 클램프, 속도 제한 20/s, 자동 충전(2.5초 지연 10/s · 구역 +30/s), 격리·정리
- `run_energy_shield_test.py` → **275 통과 / 0 실패** (`ALL PASS`) — Types·Config·Constants·EnergyService·MovementService·MatchService·CombatService·MapService·ShieldVisualService·ActionService 원문을 Roblox 스텁과 합쳐 실행
  - **[0]** Config.validate 통과 · 충전 구역 시각 파트 3곳(`Workspace.PulseEnergyZones`) — `EnergyZone_A/B/C`, Cylinder·Neon·Anchored·`CanCollide=false`, 속성 ZoneId·ZoneLabel·ZoneRegen·OccupiedCount=0, EnergyZone 태그, 중앙(0, 0.12, 0)·지름 28, `buildEnergyZones` 재실행 3곳
  - **[1]** 최대 100 제한: setCurrent(150)→100, (−20)→0, NaN→0, 98에서 구역 A(40/s) 1초 → 138이 아닌 100, 10초 더 있어도 100
  - **[2]** 기본 회복 10/s: 소모 2.5초 지연 경계(2.4초·2.5초 75 유지 → 2.55초 75.5 → 3.5초 85 → 5.0초 100), 별도 플레이어 1.0초에 정확히 +10(50→60), `LastRegenRate = 10`
  - **[3]** 대시 25: `MovementService.requestDash` 100→75, `spendDash` 추가 75→50
  - **[4]** 실드 40: `requestShield` 100→60, 활성·남은 시간 3.5초·재사용 대기 표시 0, `ShieldExpiresAt = 403.5`, `ShieldCooldownUntil = 406.0`(만료+2.5), 시각 리스너(true) 1회
  - **[5]** 부족 차단: 에너지 24 대시 `NOT_ENOUGH_ENERGY`(24 유지) · 정확히 25 승인(→0) / 에너지 39 실드 `NOT_ENOUGH_ENERGY`(39 유지·비활성·리스너 없음) · 정확히 40 승인(→0)
  - **[6]** 실드 만료·재사용 대기: 활성 중 중복 `ALREADY_SHIELDED`(60 유지) · 1003.49 활성(남은 0.01) · 1003.5 만료(활성 해제·리스너 false·자동 회복 +0.5로 60.5) · 재사용 대기 2.5초 · 1004.0/1005.99 `ON_COOLDOWN` · 1006.0 승인(60.5→20.5) · 1006.5 중복 `ALREADY_SHIELDED` · **실드 중 달리기 22·대시 승인(60→35)·대시 후 22 복원·실드 유지**
  - **[7]** 공격 차단: `tryBlockHit` true(래퍼 포함) · BLASTER·CHARGER 모두 `validateHit` → 타당 true·피해 0·`SHIELD_BLOCKED`·blocked true · 3003.5 만료 후 BLASTER 25·CHARGER 60·blocked false · 자기 공격 InvalidPayload · 없는 무기 InvalidWeapon · 사거리 밖 InvalidPayload · 사망 대상 Dead(실드보다 생존 검사 먼저)
  - **[8]** 구역별 회복: (0,3,0)→A·(−36,3,0)→B·(36,3,0)→C, Id 매핑 · 50에서 1초에 A 90(+40/s)·B 80(+30/s)·C 80(+30/s) · 구역 A 0.5초 50→70 · entry 라벨·이름·구역 회복량 30·`LastRegenRate 40` · 90에서 1초 → 100 상한 · 구역 밖 50→60(10/s)
  - **[9]** 진입/이탈: 구역 밖 0.5초 50→55(+5) → A 진입 0.5초 55→75(+20·40/s) → 이탈 0.5초 75→80(+5만, 라벨 nil·회복 10/s) · 경계 (13.9,3,0) A / (14.1,3,0) nil / 점프 (0,9.5,0) A / (0,10.1,0) nil / B (−43.9) B / (−44.1) nil
  - **[10]** 동시 이용 분리: 플레이어1(A) 50→90 · 플레이어2(B) 50→80 · 플레이어3(밖) 50→60 · 라벨 A/B/nil · 실드 플레이어1만 활성(90→50, 다른 플레이어 영향 없음) · 차단 판정 플레이어1만 blocked · **점유 표시**: `applyZoneOccupancy({A=1,B=1})` 바뀐 구역 2 · OccupiedCount/ZoneOccupied 속성 · 투명도 0.15/0.5 · 빛 밝기 2.2/0.4 · 라벨 `사용 중 1명`·`+30/s`·`C · 충전 +20/s` · 같은 값 0건 · {A=2} 1건·`사용 중 2명` · {} 2건·원복
  - **[11]** 비정상 원격 요청: 표 아님/nil/action 숫자/payload 문자열 `INVALID_PAYLOAD` · `Teleport` `UNKNOWN_ACTION` · Shield `{energy=999}` `INVALID_PAYLOAD`(에너지 100 유지·비활성) · Sprint `{sprinting=true, energy=999}` `INVALID_PAYLOAD`(WalkSpeed 16 유지) · Dash `{direction=…, energy=500}` `INVALID_PAYLOAD` · Dash `{direction="east"}` `INVALID_DIRECTION` · Fire·SwitchWeapon `NOT_IMPLEMENTED_PHASE_3` · **Shield 20회 버스트: 승인 1 + ALREADY_SHIELDED 19, 21번째 RATE_LIMITED, 에너지 60(1회만 차감)**, 0.5초 뒤 ALREADY_SHIELDED · 빈 payload Shield 승인(shieldActive true·3.5초) → 중복 ALREADY_SHIELDED · Sprint 20회 승인/21번째 RATE_LIMITED · RequestState 25회 연속 OK + 알림 25회(속도 제한 예외, Movement 토큰 미소모)
  - **[12]** 3D 실드 구체·퇴장 정리: `ShieldVisualService.attach` — Ball·ForceField·지름 7·투명 0.55·CanCollide false·Massless true·CastShadow false·Anchored false·Y 3.75·`PulseColor #FF00AA` 반영·`Pulse_ShieldVisual=true`·WeldConstraint(Part0=Root, Part1=구체) · 중복 attach 1개 유지 · detach(true→false) · 캐릭터 없음 false · 기본 펄스 색 · 실드 활성→부착→만료(5003.5) 제거 · `deactivateShield` 제거 + 대기 2.5초 + 5012.0 ON_COOLDOWN · `resetForRespawn` 에너지 100·실드 해제·대기 0·충전 상태 지움·구체 제거 · `remove` 에너지 표 nil·리스너 false·구체 제거·점유 {A=1}→0·속성 0·투명도 0.5·라벨 원복·빛 0.4

### 정적 검사 · 빌드 명령 (개발 환경에서 실행한 것)

```bash
# 문법·컴파일 (20개 .luau — 소스 17 + 테스트 3)
luau-compile --binary <파일>
# 타입·API 정적 검사 (Rojo sourcemap + Roblox 공식 타입 정의 필요)
rojo sourcemap default.project.json -o sourcemap.json
luau-lsp analyze --definitions=globalTypes.d.luau --sourcemap=sourcemap.json src
# Place 파일 빌드
rojo build default.project.json -o Pulse.rbxlx
```

---

## 6. 3단계 검증 결과 (실제 실행한 것 / 못 한 것)

이 프로젝트는 **Roblox Studio가 없는 Linux 개발 환경**에서 만들어졌습니다. 그래서 "도구로 확인한 것"과 "Studio에서만 확인할 수 있는 것"을 나눕니다.

### 도구로 실제 확인한 것

| 검증 | 도구 / 방법 | 결과 |
|---|---|---|
| Luau 문법·컴파일 | `luau-compile` (Luau CLI) — `.luau` 20개(소스 17 + 테스트 3) | **전부 성공 · 오류 0** |
| 타입·API 정적 검사 | `luau-lsp analyze` 1.71.0 + `globalTypes.d.luau` + Rojo sourcemap — 소스 17개(`src/`) | **진단 0건** (오류 0 · 경고 0) |
| Place 파일 빌드 | `rojo build default.project.json -o Pulse.rbxlx` (Rojo 7.8.1) | **성공** — rbxlx 25 인스턴스: `ReplicatedStorage.PulseShared` ModuleScript 4, `ServerScriptService.PulseServer` Script + ModuleScript 8(ActionService·ShieldVisualService 포함), `StarterPlayerScripts.PulseClient` LocalScript + ModuleScript 3, StarterPlayer 16/50/true. **278,413 bytes** |
| 설정 정합성 테스트 | `python3 tests/run_config_test.py` | **481 통과 / 0 실패** + project.json 4 통과 |
| 이동·대시 로직 테스트 | `python3 tests/run_movement_test.py` | **177 통과 / 0 실패** |
| 3단계 에너지·실드·충전 구역 테스트 | `python3 tests/run_energy_shield_test.py` (Roblox 스텁 + 서버 모듈 8개 원문) | **275 통과 / 0 실패** |
| 배포용 압축 파일 | `PULSE-phase3.zip` (python zipfile, `.git`·`sourcemap.json`·zip·임시파일 제외) | **생성 완료** — **31개 파일** · 약 230 KB (`pulse/` 아래 경로, `.git`·`sourcemap.json`·zip 제외) |
| git 저장소 | 로컬 커밋만 (`git push`는 메인 검증 후) | `feat: phase 3 pulse energy, shield, charging zones, and HUD` |

### Studio가 없어서 못 한 것 (직접 플레이로 확인 필요)

- **Roblox Studio ▶ Play 실제 실행**과 3단계 로그·HUD 문구가 위와 같이 나오는지
- **3D 실드 구체의 실제 모습**: ForceField + Transparency 0.55 구(Ball)가 R6/R15 캐릭터를 natural하게 감싸는지(지름 7 studs, 중심 +0.75), `WeldConstraint`로 캐릭터를 따라가는지(특히 `Anchored=false` + `Massless=true` 물리), 점프·대시 중 위치, 캐릭터가 사라질 때 제거되는지
- **실드 구체의 네트워크 복제**: 서버가 만든 파트가 다른 클라이언트에 보이고, 만료·사망·퇴장 시 모두에게 사라지는지 (2클라이언트 동시 접속 미검증)
- **init.server Heartbeat 배선**: 매 프레임 `findEnergyZone` → `setChargingZone` → `update`, 구역 진입/이탈 순간 `sendPlayerState`, 0.25초 간격 점유 표시 갱신, 사망 시 `deactivateShield` — 이 배선 자체는 CLI 테스트에 포함되지 않아(서비스 단위로만 검증) Studio 실측 필요
- **HUD 새 배치**: 에너지 바 아래 5줄(무기·이동·대시·실드·충전) + 실드 게이지가 모바일 가로 화면(노치·390×844 등)에서 잘리거나 겹치지 않는지, 충전 문구가 뜰 때의 배치
- **모바일 실드 버튼**: 점프 위 72px 위치가 카메라 터치 회전·점프 버튼과 겹치지 않는지, UIStroke 강조 테두리·쿨다운 오버레이가 실제로 보이는지, 동시 터치(조이스틱 + 실드)
- **충전 구역 시각 파트**: Cylinder를 `CFrame.Angles(0,0,90°)`로 돌린 원판이 바닥에 flat하게 깔리는지, BillboardGui 라벨(`StudsOffset (0,4,0)`)이 읽히는지, Neon 원판·PointLight 밝기(0.4 ↔ 2.2)가 과하지 않은지, 대시 레이캐스트를 방해하지 않는지(`CanCollide=false`·`CanQuery=false`)
- **대시·달리기 물리**: 2단계에서 미검증인 "서버 CFrame 이동"의 실기기 체감(클라이언트 네트워크 소유권과 상호작용)
- **기본 Animate 애니메이션**: WalkSpeed 22 달리기 애니메이션 전환
- **매치 진행 중 동작**: 매치 시작 UI가 아직 없어 실제 InProgress 상태에서의 실드·구역 동작은 미검증(충전 구역은 매치 상태와 무관하게 동작하도록 바꿔 테스트 구역에서 확인 가능)

### 알려진 한계 · 다음 단계로 넘긴 것

- **무기·전투 미구현 (4단계)**: `Fire`·`SwitchWeapon` 요청은 `NOT_IMPLEMENTED_PHASE_3`로 응답. `EffectsController.playShieldBlocked` 훅과 `CombatService.validateHit`의 차단 판정은 준비됐지만, 실제 발사 파이프라인(`CombatFeedback` 전송)이 없어 게임 플레이 중 차단 연출이 자동으로 뜨지는 않습니다(단위 테스트로만 확인)
- **GRID 전체 3D 맵 미구현**: 충전 구역 3곳은 `Workspace.PulseEnergyZones`로 실제 배치되어 테스트 구역 안에서 A/B/C 모두 들어가 볼 수 있지만, GRID 경기장·2층·계단·엄폐물은 다음 단계
- **실드 구체 연출**: 투명도·크기 변화 애니메이션 없이 정적인 반투명 구체(로컬 Highlight 강조는 있음)
- **모바일 달리기 버튼 없음**(2단계 그대로), 실드 시각 효과의 사운드 없음

---

## 7. GitHub에 올리기

로컬 git 저장소에 1단계·2단계·3단계 커밋이 있습니다. 원격 저장소는 직접 만든 뒤 연결·push 하세요.

```powershell
cd C:\Projects\pulse
git remote add origin https://github.com/<본인아이디>/pulse.git
git branch -M main
git push -u origin main
```

- 올라가는 것: `src/`, `docs/`, `tests/`, `README.md`, `default.project.json`, `Pulse.rbxlx`, `.gitignore`, `.luaurc`
- 제외(`.gitignore`): `PULSE-phase1.zip`, `PULSE-phase2.zip`, `PULSE-phase3.zip`, `sourcemap.json`, `tests/_combined_*.luau`, Studio 잠금 파일

---

## 8. 문서 · 다음 단계

- [`docs/STUDIO_SETUP.md`](docs/STUDIO_SETUP.md) — Windows 10 설치부터 Studio Connect·3단계 동작 확인·오류 해결
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — 인스턴스 구조, 서버/클라이언트 역할, 서버 권위 체크리스트, 3단계 모듈 인터페이스, 확장 규칙
- [`docs/ROADMAP.md`](docs/ROADMAP.md) — 1~3단계 완료 내역과 4단계(무기·전투) 이후 계획

**다음 단계(4단계) 미리보기:** 무기 3종 발사(투사체/히트스캔) · 연사 간격·충전 · 피해 확정·사망·부활(`resetForRespawn`·`CombatService.validateHit`의 실드 차단 활용) · 발사·무기 전환 버튼·연출 · GRID 전체 맵과 매치 흐름.

---

## 9. 변경 이력

| 날짜 | 버전 | 내용 |
|---|---|---|
| 2027-01-01 | v0.1.0-phase1 | **1단계 완료** — 프로젝트 구조, Rojo 설정, 공용 모듈 4개, 서버 서비스 5개 + 부트스트랩, 클라이언트 컨트롤러 3개 + 부트스트랩, HUD 뼈대, 문서 4종, 정합성 테스트 293항목, `Pulse.rbxlx` 빌드 |
| 2027-01-02 | v0.2.0-phase2 | **2단계 완료** — `Config.Movement`·`Config.Dash`·`Config.TestZone`, 서버 권위 `MovementService`(대시 10단계 검증·벽 레이캐스트 클램프·CFrame 서버 이동·토큰 버킷·Sprint), Heartbeat 루프(대시 이동·2.5초 지연 10/s 자동 충전·매치 시간), `MapService.buildTestZone` 2단계 테스트용 구역, PC Shift/Q + 모바일 조이스틱·점프·대시 버튼, HUD 에너지 보간·이동/대시 상태·반응형 UIScale, 대시 Highlight/Trail·실패 깜빡임, `tests/movement_dash_test.luau`(177항목) + 설정 테스트 395항목, 문서 3종 갱신 |
| 2027-01-02 | **v0.3.0-phase3** | **3단계 완료** — 실드(40 · 3.5초 유지 + 2.5초 재사용 대기 · 토큰 버킷 · 공격 차단 판정 `SHIELD_BLOCKED`), 서버 3D 실드 구체(`ShieldVisualService` · ForceField + WeldConstraint · `PulseColor`), 충전 구역 A/B/C 실제 파트(`MapService.buildEnergyZones` · 매 프레임 판정 · 기본 10/s + A 30 · B/C 20 합산 · 최대 100), 점유 표시(`OccupiedCount`·투명도·빛·라벨), PC E 실드 + 모바일 실드 버튼, HUD 실드 상태·지속시간 게이지·`충전 중 (A +30/s)`, EffectsController 실드 훅, `ActionService` 요청 검증(payload 키·속도 제한), `tests/energy_shield_test.luau` 275항목 + 설정 테스트 481항목, `Pulse.rbxlx`·`PULSE-phase3.zip`, 문서 4종 갱신 |
