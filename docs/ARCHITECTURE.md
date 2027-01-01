# PULSE 아키텍처 (2단계 기준 · v0.2.0-phase2)

> 이 문서는 PULSE의 전체 구조, 서버·클라이언트 역할 분리, 서버 권위(보안) 원칙, 확장 규칙을 정리합니다.
> 2단계 코드(`MovementService` · Heartbeat 루프 · 모바일/PC 입력 · HUD · 대시 연출 · 테스트용 구역)와 1:1로 맞춰져 있으며, 3단계 이후 구현이 붙어도 이 원칙은 그대로 유지합니다.

---

## 1. 한눈에 보기

```
   Windows 10 PC                                [서버 ServerScriptService.PulseServer]
   ┌───────────────┐   Rojo    ┌──────────────┐   init.server.luau
   │ Roblox Studio │◀─────────▶│ C:\Projects  │     ├─ 서비스: Data → Map → Energy → Movement → Match → Combat
   │  (Play 테스트) │           │   \pulse     │     ├─ Heartbeat: MovementService.step · EnergyService.update · MatchService.tick
   └───────────────┘           └──────┬───────┘     └─ ActionRequest 검증/분배 → ActionResponse · PlayerStateChanged
                                      │
   [클라이언트 StarterPlayerScripts.PulseClient]
   init.client.luau ─ InputController(PC Shift/Q·모바일 조이스틱/버튼) ─ HudController(에너지·이동·대시) ─ EffectsController(대시 연출)
```

Rojo는 `default.project.json`에 적힌 매핑대로 `src/`의 `.luau` 파일을 Roblox 인스턴스로 바꿔 줍니다.
Studio에서 Play를 누르면 서버 스크립트와 클라이언트 스크립트가 각각 실행됩니다.

---

## 2. Roblox 인스턴스 구조 (Rojo 매핑)

| Roblox 위치 | 인스턴스 종류 | 원본 경로 | 역할 |
|---|---|---|---|
| `ReplicatedStorage.PulseShared` | Folder | `src/shared/PulseShared/` | 서버·클라이언트 공용 |
| `ReplicatedStorage.PulseShared.Config` | ModuleScript | `Config.luau` | 모든 수치·설정(순수 데이터) + `validate()` |
| `ReplicatedStorage.PulseShared.Types` | ModuleScript | `Types.luau` | Luau strict 타입 정의만 |
| `ReplicatedStorage.PulseShared.Constants` | ModuleScript | `Constants.luau` | Remote 이름·상태·Action·태그·속성·오류 코드 |
| `ReplicatedStorage.PulseShared.Net` | ModuleScript | `Net.luau` | Remote 생성/조회 유틸 |
| `ServerScriptService.PulseServer` | **Script** (init.server) | `src/server/PulseServer/init.server.luau` | 서버 시작점 · Heartbeat 루프 · ActionRequest 처리 |
| └ `DataService` | ModuleScript | `DataService.luau` | 저장 데이터 뼈대 |
| └ `MapService` | ModuleScript | `MapService.luau` | GRID 메타 조회 + **2단계 테스트용 구역 생성** |
| └ `EnergyService` | ModuleScript | `EnergyService.luau` | 펄스 에너지 서버 권위 관리(소모·실드·자동 충전) |
| └ `MovementService` | ModuleScript | `MovementService.luau` | **(2단계 신규)** 이동·달리기·펄스 대시·벽 클램프·속도 제한 |
| └ `MatchService` | ModuleScript | `MatchService.luau` | 모드·매치 상태 머신 |
| └ `CombatService` | ModuleScript | `CombatService.luau` | 무기·발사/실드 검증 뼈대 (`requestDash`는 MovementService로 위임) |
| `StarterPlayer.StarterPlayerScripts.PulseClient` | **LocalScript** (init.client) | `src/client/PulseClient/init.client.luau` | 클라이언트 시작점 |
| └ `InputController` | ModuleScript | `InputController.luau` | PC 키 + 모바일 조이스틱·점프·대시 버튼 |
| └ `HudController` | ModuleScript | `HudController.luau` | HUD(에너지 바·이동/대시 상태·키 안내) |
| └ `EffectsController` | ModuleScript | `EffectsController.luau` | 펄스 색·대시 Highlight/Trail·실패 깜빡임 |
| `Workspace.PulseTestZone` | Folder (런타임 생성) | `MapService.buildTestZone()` | **2단계 테스트용 구역**(바닥·벽·엄폐물·경계벽·스폰) |
| `ReplicatedStorage.PulseRemotes` | Folder (런타임 생성) | `Net.ensureAllRemotes()` | Remote 8개 (Event 6 + Function 2, 2단계에서 추가 없음) |

> `init.server.luau` / `init.client.luau`는 Rojo 규칙상 각각 **폴더 이름을 가진 Script / LocalScript**가 됩니다.

### 기본 환경 설정 (`default.project.json`)

| 위치 | 설정 | 값 | 이유 |
|---|---|---|---|
| `Workspace` | `Gravity` | 196.2 | Roblox 표준 중력 |
| `Lighting` | `Brightness` / `ClockTime` / `Technology` / `Ambient` / `OutdoorAmbient` | 2 / 14 / ShadowMap / 푸른 회색 톤 | 단순하고 깔끔한 낮 조명 |
| `StarterGui` | `ScreenOrientation` | `LandscapeSensor` | 모바일 가로 화면 우선 |
| `StarterPlayer` | `CharacterWalkSpeed` / `CharacterJumpPower` / `CharacterUseJumpPower` | **16 / 50 / true** | `Config.Movement`과 같은 값 (테스트가 일치 검사) |
| `StarterPlayer` | `EnableMouseLockOption` | true | PC에서 마우스 고정(조준) 허용 |

---

## 3. 서버 / 클라이언트 역할 분리

| 영역 | 서버 (권위) | 클라이언트 (표현) |
|---|---|---|
| 입력 | — | 키·터치·조이스틱을 읽어 **의도(Intent)** 만 만듦 (`Dash` 방향 표, `Sprint` boolean) |
| 이동(걷기·달리기) | `MovementService.setSprint`가 `Humanoid.WalkSpeed` 16↔22 결정 | Shift 상태를 요청으로 보냄. 속도를 직접 바꾸지 않음 |
| 대시 이동 | `MovementService.requestDash`가 10단계 검증 후 `HumanoidRootPart.CFrame`을 Heartbeat에서 직접 이동 | 대시 실패 피드백 연출만 표시 |
| 에너지 | `EnergyService`가 유일한 변경 주체. Heartbeat가 자동 충전(2.5초 지연 후 10/s) 실행 | 서버가 보낸 값으로 HUD 표시(보간)만 |
| 실드 | 3단계 예정 (`EnergyService.activateShield` 뼈대 유지) | — |
| 무기·피해 | `CombatService` 검증 뼈대만 (3단계) | — |
| 매치 | `MatchService`가 상태·남은 시간 결정, Heartbeat가 `tick` | 상태 스냅샷을 받아 표시 |
| 저장 | `DataService`만 DataStore 접근 (아직 메모리 프로필) | 저장 데이터를 직접 읽거나 쓰지 않음 |
| 연출 | 상태 알림(`PlayerStateChanged`)·응답 코드로 알림 | `EffectsController`가 재생 (게임 값 변경 없음) |

**핵심 문장:** 클라이언트는 "무엇을 하겠다"는 요청만 보내고, 게임 결과(에너지·이동 속도·대시 가능 여부·피해·점수·승패)는 서버가 정합니다.

### 요청 → 응답 흐름 (2단계에서 동작하는 경로)

```
[클라이언트]                                    [서버 init.server.luau]
 InputController
   ├─ Shift 누름/뗌 → sendAction("Sprint", { sprinting = true/false })
   ├─ Q / 대시 버튼 → sendAction("Dash", { direction = { X, Y, Z } })   ← 이동 방향 또는 카메라 수평 방향
   ├─ 시작 시 → sendAction("RequestState")
   │
   ▼
 ActionRequest:FireServer({ action, payload, clientTime })
   │
   ├──────────────────────────────────────────────▶ 1) 형식 검사 (table · action string · payload table)
   │                                                2) RequestState → 현재 상태 스냅샷 응답(속도 제한 예외)
   │                                                3) 허용된 Action? (KNOWN_ACTIONS) → 아니면 UNKNOWN_ACTION
   │                                                4) 속도 제한 — Dash는 MovementService 내부 버킷, 그 외는 checkRateLimit
   │                                                5) 분배:
   │                                                   · Dash   → 방향 형식 검사 → MovementService.requestDash
   │                                                   · Sprint → MovementService.setSprint
   │                                                   · Shield/Fire/SwitchWeapon → NOT_IMPLEMENTED_PHASE_2 (3~4단계)
   │                                                6) 결과 코드는 ActionResponse:FireClient
   │                                                7) 상태가 바뀌면 PlayerStateChanged:FireClient (에너지·실드·달리기·대시·쿨다운·이동 상태)
   ▼
 HudController / EffectsController / InputController 대시 버튼 표시 갱신
```

### 대시 요청 처리 순서 (`MovementService.requestDash`)

| 순서 | 검사 | 실패 코드 |
|---|---|---|
| 1 | 토큰 버킷: `Constants.Limits.ActionBurstCapacity 20` · `ActionRefillPerSecond 20/s` (= `Config.Dash.RequestRateLimit`) | `RATE_LIMITED` |
| 2 | 캐릭터 · Humanoid · HumanoidRootPart 존재 | `NO_CHARACTER` |
| 3 | 생존: `Humanoid.Health > 0` | `DEAD` |
| 4 | 중복 대시: 이미 대시 중 | `ALREADY_DASHING` |
| 5 | 쿨다운: `time < NextDashAt` (대시 시작 + 1.1초) | `ON_COOLDOWN` |
| 6 | 공중 대시: `FloorMaterial == Air`이고 `Config.Dash.AllowAirDash == false` | `AIR_DASH_DISABLED` |
| 7 | 방향 검증: 표 `{X,Y,Z}`의 세 값이 모두 유한한 수, 길이 0.05 이상·`MaxDirectionMagnitude(2)` 이하, Y를 버린 수평 성분도 0.05 이상 → 수평 단위 벡터로 정규화. `nil`이면 `rootPart.CFrame.LookVector` 수평 | `INVALID_DIRECTION` |
| 8 | 에너지: `EnergyService.canSpend(player, Config.Energy.DashCost)` (25) | `NOT_ENOUGH_ENERGY` |
| 9 | 벽 레이캐스트: origin `rootPart.CFrame.Position`에서 단위 방향으로 `Speed × Duration + WallRayPadding = 16.5`만큼 `Workspace:Raycast` (자기 캐릭터 제외, `RespectCanCollide = true`). 맞으면 `min(14, hitDistance - 2.5)`로 클램프, 남는 거리 ≤ 0.01이면 거부. Raycast 호출이 오류를 내면 안전하게 거부(에너지 미차감) | `DASH_BLOCKED` |
| 10 | 통과: 대시 상태 기록 → `EnergyService.spendDash(player, time)`로 25 차감(+에너지 알림) → `Humanoid.WalkSpeed = 0` → 대시 알림 | `ACCEPTED` |

- 대시 상태를 먼저 적고 `spendDash`를 부르므로, 에너지 알림(`PlayerStateChanged`)에 `dashing = true`가 함께 실립니다. 차감이 실패하면(경합) 대시 상태를 되돌립니다.
- **대시 이동(`MovementService.step`, Heartbeat)**: `step = min(Speed × dt, 남은 거리)`(dt는 최대 0.25초로 제한)만큼 `rootPart.CFrame = rootPart.CFrame + 단위방향 × step`. 남은 거리가 0이 되면 종료하고 `WalkSpeed`를 Sprint 여부에 따라 22/16으로 복원합니다. 이미 클램프된 거리만큼만 움직이므로 벽을 뚫지 않습니다.
- **달리기(`setSprint`)**: `boolean`이 아니면 `INVALID_PAYLOAD`, 캐릭터 없음 `NO_CHARACTER`, 사망 `DEAD`. 대시 중에는 `WalkSpeed`를 건드리지 않고 `Sprinting` 값만 기록하며, 대시 종료 시 반영합니다.

### 서버 Heartbeat 루프 (`init.server.luau`)

매 프레임 `deltaSeconds`(>0)마다 순서대로:

1. `MovementService.step(dt)` — 진행 중인 대시 이동·종료
2. 플레이어마다 `EnergyService.update(player, dt, inZone, zoneRegen)` — 실드 만료, 2.5초 지연 뒤 10/s 자동 충전(지연 경계는 부분 회복). `inZone`/`zoneRegen`은 `MatchService.getPhase() == InProgress`일 때만 `MapService.findEnergyZone(rootPart.Position)`로 계산(2단계 테스트 구역은 자동 충전만)
3. `MatchService.tick(dt)` — 매치 남은 시간

에너지 알림은 표시 반올림 정수나 실드 상태가 바뀔 때만 보냅니다(매 프레임 RemoteEvent 방지).

---

## 4. 모듈 의존 규칙

```
PulseShared (Config, Types, Constants, Net)   ← 아무도 서버/클라이언트를 require하지 않음
      ▲                    ▲
      │                    │
PulseServer 모듈      PulseClient 모듈        ← 서로를 require하지 않음
```

| 규칙 | 이유 |
|---|---|
| `Config`·`Types`·`Constants`는 Roblox 인스턴스·서비스에 의존하지 않음 (Config는 순수 데이터) | Luau CLI로 수치·로직 테스트 가능, 양쪽에서 안전하게 공유 |
| `Net`만 `ReplicatedStorage`/`RunService`를 사용 | Remote 생성·조회를 한곳에서 통제 |
| 서버 모듈 require 관계: `MovementService → EnergyService`, `CombatService → EnergyService · MatchService · MovementService` | 필요한 것만 require, 순환 없음 |
| 클라이언트 모듈은 서버 모듈을 절대 require하지 않음 | 서버 전용 코드가 클라이언트로 새지 않게 함 |
| 서버 초기화 순서 고정: `Data → Map → Energy → Movement → Match → Combat` | 뒤 모듈이 앞 모듈을 사용할 수 있게 함 |
| 순환 require 금지 | Luau에서 순환 의존은 로딩 시 nil 참조를 만듦 |
| Remote 이름은 반드시 `Constants.Remotes`에 먼저 추가 | `Net.ensureRemoteEvent`가 허용 목록에 없는 이름을 거부 |

---

## 5. 서버 권위(보안) 체크리스트

2단계에서 실제로 붙인 기능에 대한 확인 결과(✅ = 코드·단위 테스트로 확인, ⏳ = Studio 실측 필요).

- [x] 클라이언트가 보낸 값을 그대로 게임 결과로 쓰지 않는다 — 대시 방향은 검증·정규화 후 사용, 속도·거리·에너지 소모는 모두 `Config` 값 사용 (✅ 단위 테스트)
- [x] 모든 RemoteEvent 요청은 `type(request) == "table"`, 필수 필드 타입, 허용된 `action` 이름인지 확인한다 (✅ 코드)
- [x] 요청 속도 제한을 둔다 (`Constants.Limits.ActionBurstCapacity` / `ActionRefillPerSecond`, 대시는 `MovementService.requestDash` 내부 토큰 버킷) (✅ 단위 테스트)
- [x] 행동 자격을 서버에서 다시 검사한다: 생존(`Humanoid.Health > 0`), 에너지 충분(`EnergyService.canSpend`), 대시는 쿨다운·중복 대시까지 (✅ 단위 테스트). 매치 진행 중 검사는 발사·실드(3단계)에서 적용
- [x] 에너지 소모·회복은 `EnergyService`만 바꾼다. 클라이언트가 `Energy` 값을 직접 바꾸는 경로를 만들지 않는다 (✅)
- [ ] 무기 피해량은 `Config.Weapons[weaponId].Damage`에서만 가져온다 — 3단계
- [ ] 사거리(`Range`)·연사 간격(`FireRate`)·충전(`ChargeTimeSeconds`)·요청 속도를 서버가 확인한다 — 연사 간격은 3단계
- [ ] 피격 대상이 자기 자신이거나 같은 팀이면 거부한다 — 3~4단계
- [x] 좌표·이동 검증: 클라이언트는 대시 방향 의도만 보내고, 위치·속도·거리는 서버가 계산한다. 벽은 서버 Raycast로 검사하고 서버가 CFrame을 옮긴다 (✅ 단위 테스트, ⏳ 네트워크 소유권 실측 필요)
- [ ] RemoteFunction은 서버에서 반환값을 만들기 전에 입력과 요청자를 검증한다 — `GetPlayerState`/`GetMatchState` 구현 시(2.5단계)
- [x] DataStore 호출은 항상 `pcall` + 재시도, 불러온 값은 `DataService.sanitize()`를 통과시킨다 — 래퍼 유지(실연동은 5단계)
- [x] 오류는 조용히 삼키지 말고 `Constants.Errors`의 코드로 일관되게 돌려준다. 서버 내부 오류 문구를 클라이언트에 노출하지 않는다 (✅)
- [x] 연출(`EffectsController`)·HUD(`HudController`)가 실패해도 게임 진행에 영향이 없어야 한다 (`pcall` + nil 확인) (✅ 코드)
- [x] 새 Remote·새 속성 키·새 태그·새 오류 코드는 문자열을 직접 쓰지 말고 `Constants`에 추가한다 (✅ 테스트)

추가 규칙(2단계): **물리 이동은 서버만 결정**. 클라이언트 대시 요청은 방향 의도일 뿐이며, 최종 이동은 서버 `MovementService.step`이 이미 클램프된 거리만큼만 수행합니다.

---

## 6. 2단계 모듈 인터페이스 요약

### Shared

| 모듈 | 공개 API |
|---|---|
| `Config` | `Energy` · `Character` · **`Movement`** · **`Dash`** · `Appearance` · `Weapons` · `WeaponOrder` · `Modes` · `Maps` · **`TestZone`** · `TestZonePartRoles` · `TestZoneMaterials` · `UI` · `Input` · `Data` / `getWeapon` · `getMode` · `getMap` · `validate()` |
| `Types` | `WeaponId`, `GameModeId`, `MapId`, `TeamId`, `MatchPhase`, **`MovementMode`**, `ActionName`(“Sprint” 포함), `FeedbackKind`, `Vec3`, `WeaponSpec`, `ModeSpec`, `MapSpec`, `PlayerState`, `MatchState`, `EnergyEntry`, `ActionRequest`, `ActionResponse`(energy·distance·dashCooldownRemaining 추가), `FireIntent`, `DashIntent`(direction: Vec3), **`SprintIntent`**, **`PlayerStateUpdate`**, **`MovementSnapshot`**, `CombatFeedback`, `ProfileData` |
| `Constants` | `Remotes`(Remote 8개 그대로) · `MatchPhase` · `Team` · **`Actions`**(Dash·Sprint·Shield·Fire·SwitchWeapon·RequestState) · **`Attributes`**(Sprinting·Dashing·TestZonePart 추가) · **`Tags`**(TestZone·TestWall 추가) · `DataStore` · **`Errors`**(InvalidDirection·NoCharacter·AlreadyDashing·DashBlocked·AirDashDisabled 추가) · `Limits` |
| `Net` | `isServer` · `isClient` · `getOrCreateRemotesFolder` · `ensureRemoteEvent` · `ensureRemoteFunction` · `ensureAllRemotes` · `getRemoteEvent` · `getRemoteFunction` · `setServerReady` · `waitForServerReady` |

### Server

| 모듈 | 공개 API | 다음 단계 |
|---|---|---|
| `init.server` | Config 검증 → Remote 준비 → 서비스 초기화(Data→Map→Energy→Movement→Match→Combat) → 알림 연결 → Heartbeat 루프 → 플레이어 입장/퇴장/CharacterAdded → ActionRequest 처리(Dash·Sprint·RequestState) → 안전 종료 → 준비 완료 로그 | GetPlayerState/GetMatchState, Shield/Fire 분배 |
| `DataService` | `init` · `makeDefaultProfile` · `sanitize` · `loadProfile` · `getProfile` · `setPulseColor` · `releaseProfile` · `loadFromStore` · `saveToStore` | 실연동(5단계) |
| `MapService` | `init` · `getCurrentMapId` · `setCurrentMap` · `getSpec` · `getSpawnCount` · `getSpawnPoint` · `getSpawnPoints` · `getEnergyZones` · `findEnergyZone` · `isInsideBounds` · **`buildTestZone(): number`** | `buildGrid()` GRID 본구현 |
| `EnergyService` | `init` · `setNotifier` · `ensure` · `get` · `getCurrent` · `setCurrent` · `canSpend` · `spend(player, cost, atTime?)` · `canDash` · `spendDash(player, atTime?)` · `canActivateShield` · `activateShield(player, atTime?)` · `isShieldActive` · `deactivateShield` · `update(player, dt, inZone, zoneRate?, atTime?)` · `resetForRespawn` · `remove` | 실드 규칙 |
| `MovementService` | `init` · `setNotifier(fn)` · `setRaycastProvider(fn?)`(테스트) · `ensure` · `remove` · `isDashing` · `isSprinting` · `getDashCooldownRemaining(player, atTime?)` · `getSnapshot(player, atTime?)` · `checkRateLimit(player, atTime?)` · `sanitizeDirection(direction, fallbackLook?)` · `computeClampedDistance(origin, unitDir, fullDistance, exclude?)` · `setSprint(player, sprinting, atTime?)` · `requestDash(player, direction, atTime?)` · `step(dt)` · `onCharacterAdded(player)` | (완료) |
| `MatchService` | `init` · `getState` · `getPhase` · `getPlayerCount` · `isParticipant` · `setMode` · `canStart` · `registerPlayer` · `unregisterPlayer` · `startMatch` · `endMatch` · `resetToWaiting` · `tick` · `onChanged` | 대기열·팀 배정·점수 |
| `CombatService` | `init` · `getWeaponSpec` · `getDamage` · `isPlayerAlive` · `canFire` · `requestShot` · `requestDash(player, direction?)`(→ MovementService) · `requestShield` · `validateHit` | 발사·명중·피해·실드 |

### Client

| 모듈 | 공개 API |
|---|---|
| `init.client` | 부팅(서버 준비 대기 → Remote → 컨트롤러 초기화 → 상태 수신 → RequestState) · `sendAction(action, payload)` · PlayerStateChanged → HUD/대시 연출 · ActionResponse → 대시 거부 연출 · 매 프레임 이동 상태/쿨다운 갱신 |
| `InputController` | `detectPlatform` · `init({ sendAction })` · `getPlatform` · `isMobile` · `isEnabled` · `isSprinting` · `setEnabled` · `getMoveVector` · `getAimDirection` · `getBindings` · `getTouchButtonSize` · `getJoystickRadius` · **`requestDash()`** · **`setDashStatus(cooldownRemaining, energyEnough)`** · `destroy` |
| `HudController` | `init` · `setEnergy(current, max)`(목표값, 표시는 보간) · `setShield` · `setWeapon` · `setMatchInfo` · **`setMovementState(text)`** · **`setDashStatus(cooldownRemaining, energyEnough)`** · `setVisible` · `getDisplayedEnergy` · `isReady` · `destroy` |
| `EffectsController` | `init` · `isInitialized` · `setPulseColor` · `getPulseColor` · `getPulseColorHex` · **`playDash(character?)`** · **`playDashFailed(reason?)`** · `playShield`(3단계) · `playShot`(3단계) · `playHit`(3단계) · `playElimination`(3단계) · `shakeCamera`(3단계) · `clear` |

---

## 7. 클라이언트 입력·표시 구조 (2단계)

### 입력 (`InputController`)

- **플랫폼 판별**: `UserInputService.TouchEnabled` → `Mobile`, 아니면 `Desktop`.
- **PC**: `UserInputService.InputBegan/InputEnded`로 `Config.Input.Desktop.Sprint`(LeftShift/RightShift)와 `Dash`(Q)를 읽습니다. WASD·Space는 Roblox 기본 캐릭터 이동/점프가 처리하며 입력을 가로채지 않습니다. `WindowFocusReleased`에서 달리기를 풉니다.
- **대시 방향 계산**: `Humanoid.MoveDirection` 수평 성분(>0.1) → 없으면 `Workspace.CurrentCamera.CFrame.LookVector` 수평 → 없으면 `(0,0,-1)`. 방향은 `{ X, Y, Z }` 숫자 표로 보냅니다(Vector3 대신 표를 쓰면 NaN/과대 길이를 서버에서 숫자로 검사하기 쉽습니다).
- **모바일**:
  - `ScreenGui "PulseTouchControls"` (DisplayOrder 20, `IgnoreGuiInset`, `ResetOnSpawn=false`, `UIScale` 반응형).
  - 왼쪽 `JoystickBase`(Frame, Active) + `JoystickKnob`: `InputBegan`으로 터치를 잡고 `TouchMoved/TouchEnded`에서 같은 InputObject인지 비교해 knob 위치·`joystickInput`(Vector2 -1..1, Y 위가 +) 갱신. 데드존 12%. 매 프레임 `RenderStepped`에서 카메라 수평 기준 앞/오른쪽 벡터로 변환해 `Humanoid:Move(worldMove, false)`.
  - 오른쪽 `JumpButton`(TextButton 72px) → `Humanoid.Jump = true`, `DashButton`(TextButton 72px) + `DashCooldownOverlay` + `DashLabel` → `requestDash()`, `setDashStatus`로 남은 초/`부족`/`대시` 표시.
  - **기본 컨트롤과의 충돌 처리**: `PlayerScripts.PlayerModule:GetControls():Disable()`로 Roblox 기본 모바일 컨트롤(썸네일 스틱·점프 버튼)을 끕니다. 카메라 터치 회전은 기본 CameraModule이 담당. 실패 시 경고만 남기고 계속. (정적 분석기는 PlayerModule 경로를 모르므로 `requireAny`로 동적 require, 문서화된 예외)
  - **PC에서는 터치 GUI를 아예 만들지 않습니다.** Studio 기기 에뮬레이터에서 TouchEnabled=true이면 보입니다.
- **버튼 크기**: `Config.UI.TouchButtonSize = 72`(≥64px), `JoystickRadius = 56`, `JoystickKnobSize = 48`. 반응형 배율은 `clamp(min(vp.X/800, vp.Y/420), 0.9, 1.25)` × `MobileScale(1.0)` — 최소 0.9배라 72px 버튼이 64.8px 아래로 내려가지 않습니다.

### HUD (`HudController`) · 연출 (`EffectsController`)

- `PulseHud` ScreenGui(DisplayOrder 10) + 반응형 `UIScale`.
- 상단 중앙: 에너지 바(배경 + 채움 + 숫자 라벨), 그 아래 무기 → `MovementLabel`(이동: 걷기/달리기/대시/공중) → `DashStatusLabel`(대시: 준비됨 / 쿨다운 N.N초 / 에너지 부족 (필요 25)).
- 에너지 표시는 `setEnergy`로 받은 목표값을 `RenderStepped`에서 지수 감쇠(`1 - e^(-14·dt)`)로 보간한 `energyDisplayed`로 그립니다. 색은 `EnergyLowThreshold` 아래면 `EnergyLowColor`.
- PC: 왼쪽 아래 키 안내 라벨. 모바일(TouchEnabled)에서는 숨김.
- `init.client`가 매 프레임 `serverDashing`(서버 상태) + 로컬 `Humanoid.FloorMaterial == Air` + `serverSprinting`으로 이동 상태 문구를 정하고, `dashCooldownUntil`(서버가 준 `dashCooldownRemaining`으로 갱신)에서 남은 쿨다운을 계산해 HUD와 터치 대시 버튼에 함께 넘깁니다.
- 대시 연출은 `PlayerStateChanged`에서 `dashing`이 false→true로 바뀌는 순간 `EffectsController.playDash()`(PC·모바일 공통), 대시 요청이 거부(`ActionResponse` ok=false)되면 `EffectsController.playDashFailed(code)`.

---

## 8. 2단계 테스트용 구역

- 데이터: `Config.TestZone` (바닥 96×2×96, 윗면 Y=0, 스폰 (0, 3.5, 20), 파트 8개 — 벽 2·엄폐물 2·경계벽 4).
- 생성: `MapService.buildTestZone()`가 `Workspace.PulseTestZone` 폴더를 (있으면 지우고) 새로 만들고 `Part`·`SpawnLocation`을 만듭니다. 태그 `Pulse_TestZone` / `Pulse_TestWall` / `Pulse_Cover`, 속성 `Pulse_TestZonePart`(역할).
- 목적: 대시 벽 충돌(클램프)·DashBlocked·자동 충전을 Studio에서 바로 확인. **GRID 전체 맵(160×112×32, 2층, 충전 구역 3곳) 본구현은 다음 단계**이며 이 구역과 별개입니다.
- 테스트 구역에서는 매치가 진행 중이 아니므로 충전 구역 추가 회복은 적용되지 않고 자동 충전(10/s)만 돕니다.

---

## 9. 확장 규칙

### 새 무기 추가
1. `Config.Weapons` + `Config.WeaponOrder`에 추가, `Types.WeaponId` 유니온 확장, `Config.validate()`의 개수 검사와 `tests/config_consistency_test.luau` 기대값 갱신.
2. `EffectsController.playShot`에서 무기별 분기.

### 새 게임 모드 추가
1. `Config.Modes` + `Config.ModeOrder`, `Types.GameModeId`, `Config.validate()`의 “모드 4종” 검사, 테스트 갱신.
2. 팀전이면 `TeamCount × TeamSize == MaxPlayers`. `MatchService`에서 팀·점수 분기.

### 새 맵 추가
1. `Config.Maps` + `Config.MapOrder` 메타, `Types.MapId`, `MapService`에 생성 함수(예: `buildGrid`), 파트에는 `Constants.Tags`/`Attributes` 키 사용.
2. 2단계 테스트용 구역은 `Config.TestZone` + `buildTestZone()`을 그대로 두거나 연습장 전용으로 유지.

### 새 Action / Remote 추가
1. `Constants.Actions`(또는 `Constants.Remotes.Events`에 `Pulse_...`)에 이름 추가, `Types.ActionName` 확장.
2. `init.server.luau`의 `KNOWN_ACTIONS`와 분배 분기에 처리 추가(검증 → 서비스 호출 → `ActionResponse`).
3. 클라이언트 `InputController`는 `sendAction(action, payload)`로 보내고 `init.client.luau`의 응답 분기에 반응.
4. `tests/config_consistency_test.luau`의 Remote·Action 개수 기대값 갱신.

### 새 이동·대시 수치 조정
1. `Config.Movement` 또는 `Config.Dash`만 고치고 `Config.validate()`·`tests/config_consistency_test.luau`의 범위 검사(대시 Speed 65~75 등)를 함께 맞춥니다.
2. `default.project.json`의 `CharacterWalkSpeed`·`CharacterJumpPower`·`CharacterUseJumpPower`를 `Config.Movement`과 같게 유지(테스트가 불일치를 잡습니다).
3. `tests/run_movement_test.luau`의 기대값(거리 14 studs, 쿨다운 1.1초 등)을 새 수치로 갱신하고 두 테스트를 다시 실행합니다.

### 새 오류 코드
- 문자열을 직접 쓰지 말고 `Constants.Errors`에 추가 → 서버는 그 코드를 반환, 클라이언트는 코드로 분기, `tests/config_consistency_test.luau`의 코드 목록 검사에 추가.
