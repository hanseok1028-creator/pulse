# PULSE

> **3D 멀티플레이 경쟁 게임** — Roblox Studio / Luau / Rojo
> 현재 버전: **v0.2.0-phase2** · **2단계(캐릭터 이동·달리기·펄스 대시·모바일/PC 조작) 완료**

PULSE는 펄스 에너지(최대 100)로 **대시(25)** 와 **실드(40)** 를 쓰고, 성격이 다른 **무기 3종(BLASTER · RAPID · CHARGER)** 으로 싸우는 Roblox 3D 멀티플레이 경쟁 게임입니다. 모바일을 우선 설계하고 PC도 함께 지원합니다.

**2단계에서 실제로 동작하는 것**

- 캐릭터 이동 — 걷기 **16** · 달리기 **22**(PC Shift) · 점프 **50**(JumpPower) · Roblox 기본 아바타와 기본 `Animate` 스크립트 그대로 사용
- **펄스 대시** — 서버가 에너지 25 · 쿨다운 1.1초 · 중복 대시 · 생존 · 방향 검증 · 벽 레이캐스트(거리 클램프)를 모두 확인한 뒤에만 이동 적용
- **서버 권위 에너지** — Heartbeat 루프에서 대시 후 2.5초 지연 뒤 10/s 자동 충전이 실제로 돎 (클라이언트가 에너지를 직접 바꿀 수 없음)
- **모바일 조작** — 왼쪽 가상 조이스틱, 오른쪽 점프 버튼(72px) · 대시 버튼(72px, 쿨다운 숫자·에너지 부족 표시)
- **PC 조작** — WASD · Space(기본 이동/점프), Shift 달리기, Q 대시
- **HUD** — 부드럽게 움직이는 에너지 바(0~100), 이동 상태(걷기/달리기/대시/공중), 대시 상태(준비/쿨다운 초/에너지 부족), 화면 크기 반응형 UIScale
- **연출** — 대시 시 펄스 색 Highlight + Trail 잔상, 실패 시 붉은 Highlight 깜빡임 (외부 에셋 ID 없음)
- **2단계 테스트용 구역** — `Workspace.PulseTestZone` (바닥 96×96 · 벽 2 · 엄폐물 2 · 경계벽 4 · SpawnLocation 1). **GRID 전체 맵 본구현은 다음 단계**입니다.

아직 만들지 않은 것: 무기 발사·전투·실드·피해/사망/부활·매칭·GRID 전체 3D 맵·상점·DataStore 실연동. (로드맵은 [`docs/ROADMAP.md`](docs/ROADMAP.md))

---

## 1. 게임 핵심 설정

모든 수치는 [`src/shared/PulseShared/Config.luau`](src/shared/PulseShared/Config.luau) 한곳에 있습니다.

### 펄스 에너지

| 항목 | 값 |
|---|---|
| 최대 에너지 | **100** |
| 대시 1회 소모 | **25** (`Config.Energy.DashCost`, `Config.Dash`에는 중복 정의하지 않음) |
| 실드 1회 소모 | **40** (3단계 예정) |
| 실드 유지 / 재사용 대기 | 4초 / 1.5초 |
| 자동 충전 | 마지막 소모 후 **2.5초** 뒤부터 **10 / 초** |
| 충전 구역 추가 회복 | 중앙 광장 **30 / 초**, 좌·우 통로 **20 / 초** (GRID 매치 진행 중에만 적용 예정) |
| 부활 시 에너지 | 100 |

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

### 무기 3종 (공정 밸런스 · 특징 분리) — 3단계에서 구현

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
| 에너지 충전 구역 | 3곳 — 중앙 광장(반지름 14, 30/초) · 좌측 통로(반지름 8, 20/초) · 우측 통로(반지름 8, 20/초) |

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

---

## 2. 조작법 (2단계)

### PC

| 동작 | 키 | 처리 |
|---|---|---|
| 이동 | `W` `A` `S` `D` (화살표도 가능) | Roblox 기본 캐릭터 이동 그대로 |
| 점프 | `Space` | Roblox 기본 점프 그대로 (JumpPower 50) |
| 달리기 | `LeftShift` / `RightShift` 누르는 동안 | `ActionRequest` Sprint(true/false) → 서버가 `Humanoid.WalkSpeed` 22 ↔ 16 |
| 대시 | `Q` | `ActionRequest` Dash(방향) → 서버 검증 → 에너지 25 차감 후 서버가 이동 |

- 대시 방향: ①지금 이동 중이면 그 방향(수평) → ②멈춰 있으면 카메라가 보는 방향(수평) → ③둘 다 없으면 -Z.
- 창 포커스를 잃으면 Shift 달리기는 자동으로 풀립니다.
- PC에서는 모바일 버튼/조이스틱을 만들지 않고, 왼쪽 아래에 키 안내 문구를 띄웁니다.

### 모바일 (가로 화면 우선, `UserInputService.TouchEnabled`)

| 동작 | 위치 | 설명 |
|---|---|---|
| 이동 | 왼쪽 아래 **가상 조이스틱** | 터치 드래그(아날로그, 8방향 이상) → 카메라 기준 상대 방향으로 `Humanoid:Move`, 놓으면 복귀. 데드존 12% |
| 점프 | 오른쪽 아래 **점프** 버튼 (72px) | 누르면 `Humanoid.Jump = true` |
| 대시 | 점프 왼쪽 **대시** 버튼 (72px) | 누르면 Dash 요청. **쿨다운 중에는 남은 초(예: 0.8) + 어두운 오버레이**, **에너지 <25이면 "부족" + 붉은 글자** |
| 공격(발사) | — | **3단계에서 추가** (이번 단계에는 만들지 않음) |

- 버튼·조이스틱 크기는 `Config.UI.TouchButtonSize = 72`(≥64px 요구 충족) · `JoystickRadius = 56` · `JoystickKnobSize = 48`.
- 화면 크기가 바뀌면 `UIScale`을 다시 계산합니다(기준 0.9~1.25배, 터치 버튼이 64px 아래로 내려가지 않게 최소 0.9). Studio 에뮬레이터에서 `TouchEnabled = true`이면 모바일 UI가 보입니다.
- **기본 Roblox 모바일 컨트롤 처리**: 우리 조이스틱·점프 버튼이 기본 TouchGui 썸네일 스틱·점프 버튼과 겹치지 않도록, `PlayerScripts`의 `PlayerModule:GetControls():Disable()`로 기본 모바일 컨트롤을 끕니다. 카메라 터치 회전은 Roblox 기본 CameraModule이 그대로 맡습니다. (이 처리가 실패하면 경고만 남기고 커스텀 조작은 계속 동작합니다)

### 대시 실패 응답 코드 (`Constants.Errors`)

| 코드 | 의미 |
|---|---|
| `NOT_ENOUGH_ENERGY` | 에너지가 25 미만 |
| `ON_COOLDOWN` | 쿨다운(1.1초) 중 |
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
│   └── ROADMAP.md                  # 1~2단계 완료 내역과 3단계 이후 계획
├── src/
│   ├── shared/PulseShared/         # → ReplicatedStorage.PulseShared
│   │   ├── Config.luau             # 에너지·이동·대시·무기·모드·맵·테스트 구역·UI·입력·저장 + validate()
│   │   ├── Types.luau              # Luau strict 타입 정의 (MovementSnapshot, SprintIntent 등)
│   │   ├── Constants.luau          # Remote·상태·Action(Sprint 포함)·속성/태그·오류 코드·저장 설정
│   │   └── Net.luau                # RemoteEvent/Function 생성·조회·준비 신호 유틸
│   ├── server/PulseServer/         # → ServerScriptService.PulseServer (Script + 자식 ModuleScript)
│   │   ├── init.server.luau        # 부팅 · 서비스 초기화 · Heartbeat 루프 · ActionRequest 검증/분배
│   │   ├── DataService.luau        # 저장 데이터 뼈대 (기본 프로필·sanitize·DataStore 래퍼)
│   │   ├── MapService.luau         # GRID 메타 조회 + 2단계 테스트용 구역 생성(buildTestZone)
│   │   ├── EnergyService.luau      # 펄스 에너지 서버 권위 관리 (소모·실드·자동 충전 update)
│   │   ├── MovementService.luau    # (2단계 신규) 서버 권위 이동·달리기·대시·벽 클램프·속도 제한
│   │   ├── MatchService.luau       # 모드·매치 상태 머신
│   │   └── CombatService.luau      # 무기 조회·발사/실드 검증 뼈대 (requestDash는 MovementService로 위임)
│   └── client/PulseClient/         # → StarterPlayer.StarterPlayerScripts.PulseClient
│       ├── init.client.luau        # 부팅 · 상태 수신 → HUD/연출 · 매 프레임 이동/대시 표시 갱신
│       ├── InputController.luau    # PC 키(Shift·Q) + 모바일 조이스틱·점프·대시 버튼 + 대시 상태 표시
│       ├── HudController.luau      # 에너지 바(보간) · 무기 · 이동 상태 · 대시 상태 · 키 안내 · 반응형 UIScale
│       └── EffectsController.luau  # 펄스 색 · 대시 Highlight/Trail · 실패 깜빡임
└── tests/
    ├── config_consistency_test.luau # Config·Constants 정합성 (Luau CLI)
    ├── run_config_test.py           # + default.project.json StarterPlayer 검사
    ├── movement_dash_test.luau      # (2단계 신규) 이동·대시·충전·속도 제한 로직 테스트
    └── run_movement_test.py         # (2단계 신규) Roblox 스텁과 함께 두 서버 모듈 원문을 합쳐 실행
```

### 파일별 역할 한 줄 요약 (2단계 기준)

| 파일 | 역할 | 2단계에서 실제로 하는 일 |
|---|---|---|
| `Config.luau` | 모든 수치·설정 | `Movement` · `Dash` · `TestZone` 추가, `Input.Desktop.Sprint/Dash` 정리, `validate()` 확장 |
| `Types.luau` | 공용 타입 | `MovementMode`, `SprintIntent`, `PlayerStateUpdate`, `MovementSnapshot`, `DashIntent.direction: Vec3` |
| `Constants.luau` | 이름 모음 | `Actions.Sprint`, 대시 오류 코드 5종, `Attributes.Sprinting/Dashing/TestZonePart`, `Tags.TestZone/TestWall` |
| `init.server.luau` | 서버 시작점 | 서비스 6개 초기화, Heartbeat(대시 이동·에너지 충전·매치 시간), Dash/Sprint/RequestState 처리 |
| `EnergyService.luau` | 에너지 | `spendDash` 등 `atTime` 선택 인자, 2.5초 지연 경계 부분 회복, 정수 값 바뀔 때만 알림 |
| `MovementService.luau` | **이동·대시(신규)** | 대시 10단계 검증, 토큰 버킷, 방향 정규화, 벽 레이캐스트 클램프, CFrame 서버 이동, Sprint 속도 전환 |
| `MapService.luau` | 맵 | `buildTestZone()`으로 `Workspace.PulseTestZone` 생성 |
| `CombatService.luau` | 전투 검증 | `requestDash`를 `MovementService.requestDash`로 위임(기존 인터페이스 유지) |
| `InputController.luau` | 입력 | PC Shift/Q, 모바일 조이스틱·점프·대시 버튼 생성, `requestDash`, `setDashStatus` |
| `HudController.luau` | HUD | 에너지 보간, `setMovementState`, `setDashStatus`, 반응형 UIScale, PC 키 안내 |
| `EffectsController.luau` | 연출 | `playDash`(Highlight+Trail), `playDashFailed`(붉은 깜빡임), `clear()` |
| `init.client.luau` | 클라 시작점 | 컨트롤러 연결, 상태 수신, 대시 승인/실패 분기, 매 프레임 이동/쿨다운 표시 |
| `tests/*` | 검증 | Config·Constants 395항목 + project.json 4항목 / 이동·대시 로직 177항목 |

---

## 4. 설치·실행 (Windows 10)

> 준비물: Roblox Studio · Git for Windows(선택) · Rojo 7.8.1 · Luau CLI(테스트용, 선택) · VS Code + Luau Language Server(권장).
> 자세한 단계별 설명은 [`docs/STUDIO_SETUP.md`](docs/STUDIO_SETUP.md)에 있습니다.

1. `PULSE-phase2.zip`을 풀어 `C:\Projects\pulse`에 둡니다. (또는 GitHub에서 `git clone`)
2. **방법 A — Rojo 라이브 동기화**: `cd C:\Projects\pulse` → `rojo serve` → Studio에서 새 Baseplate를 열고 **Plugins → Rojo → Connect** (`localhost:34872`).
3. **방법 B — 빌드된 파일 열기(가장 빠름)**: `Pulse.rbxlx`를 Studio에서 엽니다. 다시 빌드하려면 `rojo build default.project.json -o Pulse.rbxlx`.

### ▶ Play 후 확인할 것 (2단계)

1. **Output 창에 아래 로그가 나오는지** (문구는 코드 기준이며 Studio 실실행은 아직 사람이 확인하지 않았습니다 — 6장 참고)
   - `[PulseServer] MapService: 2단계 테스트용 구역 생성 — 파트 9개 ...`
   - `[PulseServer] MovementService 초기화 — 걷기 16 / 달리기 22 / 점프 50 / 대시 70 studs/s × 0.2초 (에너지 25, 쿨다운 1.1초, 벽 여유 2.5)`
   - `[PulseServer] 2단계 초기화 완료 — PULSE v0.2.0-phase2 / ...`
   - `[PulseClient] InputController 초기화 — 플랫폼 Desktop (WASD·Space 기본, Shift 달리기, Q 대시) ...`
   - `[PulseClient] 서버 요청 경로 확인 완료 — RequestState (에너지 100 / 100)`
2. **화면**: 위쪽 가운데 에너지 바, 그 아래 `무기: 블래스터 (균형형)` → `이동: 걷기` → `대시: 준비됨 (Q / 대시 버튼)`. PC 왼쪽 아래 `WASD 이동 · Shift 달리기 · Q 대시 · Space 점프`.
3. **PC 조작**: 앞으로 걸으며 `Shift` → `이동: 달리기`로 바뀌고 속도가 빨라지는지. `Q` → 에너지 100→75, 바가 부드럽게 줄고, `이동: 대시` → 끝나면 원래대로, `대시: 쿨다운 1.1초`가 줄어드는지.
4. **벽 클램프**: `TestWall_Front`(-Z, z=-16) 또는 `TestWall_Side`(-X, x=-24) 앞에서 대시 → 벽을 뚫지 않고 벽 앞(약 2.5 studs 여유)에서 멈추는지. 벽에 바짝 붙어서 대시 → `[PulseClient] 대시 거부 — DASH_BLOCKED` 로그와 붉은 깜빡임, 에너지 그대로.
5. **자동 충전**: 대시 후 2.5초 동안 에너지 그대로 → 그 뒤 1초에 10씩 차오르는지.
6. **모바일(선택)**: Studio **Test → Device**에서 휴대폰 선택 후 ▶ Play. 왼쪽 조이스틱·오른쪽 점프/대시 버튼이 보이고 기본 썸네일 스틱이 없어야 함. 대시 버튼이 쿨다운 숫자 → 다시 `대시`로 돌아오는지.

### 오류가 날 때

| 증상 | 해결 |
|---|---|
| `rojo`를 찾을 수 없음 | 새 PowerShell 창에서 다시 실행. Path에 `C:\Tools\rojo` 추가 확인 |
| Studio Plugins 탭에 Rojo가 없음 | 플러그인 설치 후 Studio 완전히 재시작 |
| `[PulseClient] 서버 준비 신호를 받지 못했습니다` | Output에서 `[PulseServer]` 빨간 오류 먼저 확인 |
| `Config 검증 실패` 오류 | 바로 위 `Config 오류: ...` 줄의 값을 `Config.luau`에서 고치고 저장 |
| `Pulse.rbxlx`가 안 열림 | `rojo build default.project.json -o Pulse.rbxlx`로 다시 생성 |
| 기본 모바일 스틱과 버튼이 같이 보임 | `PlayerModule` 컨트롤 끄기가 실패한 경우 — Output의 경고 확인. 커스텀 조작은 그대로 동작 |

---

## 5. 테스트하기 (Roblox 없이)

[Luau CLI](https://github.com/luau-lang/luau/releases)의 `luau` 실행 파일과 Python 3가 필요합니다.

```powershell
cd C:\Projects\pulse
$env:LUAU = "C:\Tools\luau\luau.exe"      # PATH에 있으면 이 줄 생략
python tests\run_config_test.py            # 설정 정합성 + default.project.json
python tests\run_movement_test.py          # 2단계 이동·대시 로직 (Roblox 스텁)
```

- `run_config_test.py` → Luau 검사 **395 통과 / 0 실패** + `default.project.json` 검사 4 통과 (`ALL PASS`)
  - 1~8장: Config.validate, 에너지·무기·모드·GRID·UI/입력·저장 기본값·Constants(Remote 8개, Action 6종, 오류 코드 등)
  - 9장: `Movement`(16/22/50/UseJumpPower/AirControl) · `Dash`(65~75, 0.18~0.22, 1.0~1.2, 2.0~2.5, AllowAirDash, RequestRateLimit 일치, EnergyCost 중복 없음) · `Character` 별칭 일치
  - 10장: `TestZone` (바닥·스폰·파트 8개 역할/경계/색/재질, 태그·속성 키)
  - 11장(Python): `default.project.json` StarterPlayer(16 / 50 / true) · `ScreenOrientation LandscapeSensor`
- `run_movement_test.py` → **177 통과 / 0 실패** (`ALL PASS`)
  - 설정 수치, `onCharacterAdded` 기본값(16/50), Sprint 16↔22 및 잘못된 타입 거부
  - 지상 대시: 승인·에너지 25 차감(100→75)·단위 방향·쿨다운 1.1·레이캐스트 인자(길이 16.5, 자기 캐릭터 제외)·0.05초당 3.5 studs씩 총 14 studs 서버 이동·대시 중 WalkSpeed 0 보호·대시 중 Sprint 기록 후 종료 시 22 적용
  - 쿨다운 중 거부(0.5초·1.09초) / 1.1초 후 승인(75→50) / 에너지 24 거부 / 정확히 25 승인(→0)
  - 공중 대시 승인, `AllowAirDash=false`일 때만 공중 거부(지상은 승인)
  - 방향: NaN·±Inf·0·0.001·1,000,000·2.5·수직 전용·문자열·필드 누락 거부, `nil`이면 정면(-Z), 길이 1.5·대각선+Y → 수평 단위 벡터 정규화
  - 벽: hit 8 → 5.5 studs에서 정지, hit 2 → `DASH_BLOCKED`(에너지 미차감·쿨다운 없음), 대각선 hit 5 → 2.5 studs, hit 100 → 최대 14, 주입 provider(hit 6.5 → 4), Raycast 오류 → 안전하게 `DASH_BLOCKED`
  - 속도 제한: 같은 시각 20회 버스트 후 21번째 `RATE_LIMITED`, 0.1초 뒤 충전, `checkRateLimit` 20회 허용/21회 거부/0.5초 뒤 허용
  - 자동 충전: 2.5초까지 75 유지 → 0.05초 뒤 75.5 → 1초 뒤 85 → 2.5초 뒤 100 상한 / 충전 구역(+30/s) 0.5초에 95, 1초에 100 / 알림은 정수 바뀔 때만(250프레임에 20~30회)
  - 격리(플레이어별 에너지·쿨다운), 캐릭터 없음·사망 거부, 큰 dt 보호(0.25초 상한), 대시 중 캐릭터 제거 정리, `remove`, `sanitizeDirection` 직접 호출

### 정적 검사 · 빌드 명령 (개발 환경에서 실행한 것)

```bash
# 문법·컴파일 (17개 .luau — 소스 15 + 테스트 2)
luau-compile --binary <파일>
# 타입·API 정적 검사 (Rojo sourcemap + Roblox 공식 타입 정의 필요)
rojo sourcemap default.project.json -o sourcemap.json
luau-lsp analyze --definitions=globalTypes.d.luau --sourcemap=sourcemap.json src
# Place 파일 빌드
rojo build default.project.json -o Pulse.rbxlx
```

---

## 6. 2단계 검증 결과 (실제 실행한 것 / 못 한 것)

이 프로젝트는 **Roblox Studio가 없는 Linux 개발 환경**에서 만들어졌습니다. 그래서 "도구로 확인한 것"과 "Studio에서만 확인할 수 있는 것"을 나눕니다.

### 도구로 실제 확인한 것

| 검증 | 도구 / 방법 | 결과 |
|---|---|---|
| Luau 문법·컴파일 | `luau-compile` (Luau CLI) — `.luau` 17개(소스 15 + 테스트 2) | **전부 성공 · 오류 0** |
| 타입·API 정적 검사 | `luau-lsp analyze` 1.71.0 + `globalTypes.d.luau` + Rojo sourcemap — 소스 15개 | **진단 0건** (오류 0 · 경고 0) |
| Place 파일 빌드 | `rojo build default.project.json -o Pulse.rbxlx` (Rojo 7.8.1) | **성공** — rbxlx 파싱: `ReplicatedStorage.PulseShared`(ModuleScript 4), `ServerScriptService.PulseServer`(Script + ModuleScript 6 — MovementService 포함), `StarterPlayerScripts.PulseClient`(LocalScript + ModuleScript 3), StarterPlayer `CharacterWalkSpeed 16 · CharacterJumpPower 50 · CharacterUseJumpPower true` |
| 설정 정합성 테스트 | `python3 tests/run_config_test.py` | **395 통과 / 0 실패** + project.json 4 통과 |
| 이동·대시 로직 테스트 | `python3 tests/run_movement_test.py` (Roblox 스텁 + 원문 모듈) | **177 통과 / 0 실패** |
| 배포용 압축 파일 | `PULSE-phase2.zip` (python zipfile, `.git`·`sourcemap.json`·zip 제외) | **생성 완료** — 27개 파일 · 약 165 KB (`pulse/` 아래 경로) |
| git 저장소 | 로컬 커밋만 (`git push`는 메인 검증 후) | `feat: phase 2 character movement, pulse dash, and mobile/PC controls` |

### Studio가 없어서 못 한 것 (직접 플레이로 확인 필요)

- **Roblox Studio ▶ Play 실제 실행**과 HUD·로그가 위 문구대로 나오는지
- **대시 이동의 실제 물리 체감**: 서버 Heartbeat가 `HumanoidRootPart.CFrame`을 직접 옮기는 방식입니다. 플레이어 캐릭터는 기본적으로 클라이언트 네트워크 소유권이 있어 서버 CFrame 이동이 실기기에서 매끄럽게 보이는지, 클라이언트 물리가 이를 되돌리지 않는지, 공중 대시 중 중력·점프와 어떻게 상호작용하는지 **실측 필요**
- **기본 `Animate` 애니메이션**: 스크립트를 건드리지 않았지만, `WalkSpeed` 22로 올렸을 때 Roblox 기본 달리기 애니메이션으로 자연스럽게 바뀌는지(기본 스크립트의 속도 임계값)는 미검증
- **모바일 실기기 터치**: 조이스틱 드래그 감도·카메라 회전과의 동시 터치, `Humanoid:Move` 이동감, 버튼 크기·배치(노치·가로 화면 390×844 등), `PlayerModule:GetControls():Disable()`이 기본 스틱·점프 버튼을 실제로 없애는지, 터치 취소(제스처) 시 조이스틱 복귀
- **HUD 배치·글자 잘림**: UIScale 반응형 배율(0.9~1.25)의 실제 보기, 에너지 보간 속도 체감
- **모바일 가상 조이스틱과 PC가 동시에 가능한 기기**(키보드 붙은 태블릿): TouchEnabled=true면 모바일 UI + PC 키 핸들러 둘 다 붙는 상태(의도한 동작)
- **멀티플레이(2명 이상)**: RemoteEvent·플레이어별 에너지/대시 상태 격리는 단위 테스트로만 확인, 실제 2클라이언트 동시 접속 미검증
- **매치 진행 중 충전 구역 가산**: GRID 맵·매치 시작 UI가 아직 없어 실제 게임 흐름에서는 충전 구역 판정이 돌지 않음(단위 테스트로만 확인)

### 알려진 한계 · 다음 단계로 넘긴 것

- GRID 3D 맵 본구현, 매치 시작/대기열 UI 없음 → 2단계에서는 `MatchService`가 `InProgress`가 되는 경로가 게임 UI에 없습니다. 그래도 이동·대시는 매치 상태와 무관하게 동작하도록 해 두어 테스트 구역에서 바로 연습할 수 있습니다.
- 실드(40)·무기·전투·실제 피해/사망/부활은 3~4단계. Shield/Fire/SwitchWeapon 요청은 아직 `NOT_IMPLEMENTED_PHASE_2`로 응답합니다.
- 모바일에는 달리기 버튼이 없습니다(요구사항 범위 밖). 필요하면 다음 단계에서 조이스틱 최대 기울기 달리기 등으로 추가.

---

## 7. GitHub에 올리기

로컬 git 저장소에 1단계 커밋과 2단계 커밋이 있습니다. 원격 저장소는 직접 만든 뒤 연결·push 하세요.

```powershell
cd C:\Projects\pulse
git remote add origin https://github.com/<본인아이디>/pulse.git
git branch -M main
git push -u origin main
```

- 올라가는 것: `src/`, `docs/`, `tests/`, `README.md`, `default.project.json`, `Pulse.rbxlx`, `.gitignore`, `.luaurc`
- 제외(`.gitignore`): `PULSE-phase1.zip`, `PULSE-phase2.zip`, `sourcemap.json`, `tests/_combined_*.luau`, Studio 잠금 파일

---

## 8. 문서 · 다음 단계

- [`docs/STUDIO_SETUP.md`](docs/STUDIO_SETUP.md) — Windows 10 설치부터 Studio Connect·동작 확인·오류 해결
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — 인스턴스 구조, 서버/클라이언트 역할, 서버 권위 체크리스트, 2단계 모듈 인터페이스, 확장 규칙
- [`docs/ROADMAP.md`](docs/ROADMAP.md) — 1~2단계 완료 내역과 3단계(무기·전투) 이후 계획

**다음 단계(3단계) 미리보기:** 무기 3종 발사(투사체/히트스캔) · 연사 간격·충전 · 피해 확정·사망·부활 · 실드(40) · 발사/실드 버튼·연출. GRID 전체 맵과 매치 흐름은 그다음 단계입니다.

---

## 9. 변경 이력

| 날짜 | 버전 | 내용 |
|---|---|---|
| 2027-01-01 | v0.1.0-phase1 | **1단계 완료** — 프로젝트 구조, Rojo 설정, 공용 모듈 4개, 서버 서비스 5개 + 부트스트랩, 클라이언트 컨트롤러 3개 + 부트스트랩, HUD 뼈대, 문서 4종, 정합성 테스트 293항목, `Pulse.rbxlx` 빌드 |
| 2027-01-02 | **v0.2.0-phase2** | **2단계 완료** — `Config.Movement`·`Config.Dash`·`Config.TestZone`, 서버 권위 `MovementService`(대시 10단계 검증·벽 레이캐스트 클램프·CFrame 서버 이동·토큰 버킷·Sprint), Heartbeat 루프(대시 이동·2.5초 지연 10/s 자동 충전·매치 시간), `MapService.buildTestZone` 2단계 테스트용 구역, PC Shift/Q + 모바일 조이스틱·점프·대시 버튼, HUD 에너지 보간·이동/대시 상태·반응형 UIScale, 대시 Highlight/Trail·실패 깜빡임, `tests/movement_dash_test.luau`(177항목) + 설정 테스트 395항목, 문서 3종 갱신 |
