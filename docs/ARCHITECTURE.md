# PULSE 아키텍처 (1단계 기준)

> 이 문서는 PULSE의 전체 구조, 서버·클라이언트 역할 분리, 서버 권위(보안) 원칙, 확장 규칙을 정리합니다.
> 1단계 뼈대의 실제 코드와 1:1로 맞춰져 있으며, 2단계 이후 구현이 붙어도 이 원칙은 그대로 유지합니다.

---

## 1. 한눈에 보기

```
                        ┌─────────────────────────────┐
   Windows 10 PC        │  VS Code (Luau LSP, Rojo)   │
   ┌──────────────┐     │  C:\Projects\pulse          │
   │ Roblox Studio│◀───▶│  src/**/*.luau              │
   │ (Play 테스트)│ Rojo │  default.project.json      │
   └──────────────┘     └──────────────┬──────────────┘
            ▲                          │ git push
            │ Pulse.rbxlx (빌드본)      ▼
            └──────────────   ┌──────────────────┐
                              │ GitHub 저장소    │
                              └──────────────────┘
```

Rojo는 `default.project.json`에 적힌 매핑대로 `src/`의 `.luau` 파일을 Roblox 인스턴스로 바꿔 줍니다.
Studio에서 Play를 누르면 서버 스크립트와 클라이언트 스크립트가 각각 실행됩니다.

---

## 2. Roblox 인스턴스 구조 (Rojo 매핑)

| Roblox 위치 | 인스턴스 종류 | 원본 경로 | 역할 |
|---|---|---|---|
| `ReplicatedStorage.PulseShared` | Folder | `src/shared/PulseShared/` | 서버·클라이언트 공용 |
| `ReplicatedStorage.PulseShared.Config` | ModuleScript | `Config.luau` | 모든 수치·설정(순수 데이터) |
| `ReplicatedStorage.PulseShared.Types` | ModuleScript | `Types.luau` | Luau strict 타입 정의만 |
| `ReplicatedStorage.PulseShared.Constants` | ModuleScript | `Constants.luau` | Remote 이름·상태·태그·오류 코드 |
| `ReplicatedStorage.PulseShared.Net` | ModuleScript | `Net.luau` | Remote 생성/조회 유틸 |
| `ServerScriptService.PulseServer` | **Script** (init.server) | `src/server/PulseServer/init.server.luau` | 서버 시작점 |
| └ `DataService` | ModuleScript | `DataService.luau` | 저장 데이터 뼈대 |
| └ `MapService` | ModuleScript | `MapService.luau` | 맵 메타·스폰·충전 구역 조회 |
| └ `EnergyService` | ModuleScript | `EnergyService.luau` | 펄스 에너지 서버 권위 관리 |
| └ `MatchService` | ModuleScript | `MatchService.luau` | 모드·매치 상태 머신 |
| └ `CombatService` | ModuleScript | `CombatService.luau` | 무기·요청 검증 뼈대 |
| `StarterPlayer.StarterPlayerScripts.PulseClient` | **LocalScript** (init.client) | `src/client/PulseClient/init.client.luau` | 클라이언트 시작점 |
| └ `InputController` | ModuleScript | `InputController.luau` | 모바일·PC 입력 어댑터 뼈대 |
| └ `HudController` | ModuleScript | `HudController.luau` | HUD(에너지 바) 뼈대 |
| └ `EffectsController` | ModuleScript | `EffectsController.luau` | 펄스 색상·연출 뼈대 |
| `ReplicatedStorage.PulseRemotes` | Folder (런타임 생성) | — | 서버 `Net.ensureAllRemotes()`가 만듦 |
| `Workspace` / `Lighting` / `StarterGui` / `StarterPlayer` | 서비스 | `default.project.json` `$properties` | 기본 환경 설정 |

> `init.server.luau` / `init.client.luau`는 Rojo 규칙상 각각 **폴더 이름을 가진 Script / LocalScript**가 됩니다.
> 그래서 `PulseServer`와 `PulseClient`가 스크립트이면서, 그 자식으로 ModuleScript들이 들어갑니다.

### 기본 환경 설정 (`default.project.json`)

| 위치 | 설정 | 값 | 이유 |
|---|---|---|---|
| `Workspace` | `Gravity` | 196.2 | Roblox 표준 중력 |
| `Lighting` | `Brightness` / `ClockTime` / `Technology` / `Ambient` / `OutdoorAmbient` | 2 / 14 / ShadowMap / 푸른 회색 톤 | 단순하고 깔끔한 낮 조명 |
| `StarterGui` | `ScreenOrientation` | `LandscapeSensor` | 모바일 가로 화면 우선 |
| `StarterPlayer` | `CharacterWalkSpeed` / `CharacterJumpPower` / `CharacterUseJumpPower` | 16 / 50 / true | 캐릭터 기본 능력치 동일 (Config.Character와 같은 값) |
| `StarterPlayer` | `EnableMouseLockOption` | true | PC에서 마우스 고정(조준) 허용 |

---

## 3. 서버 / 클라이언트 역할 분리

| 영역 | 서버 (권위) | 클라이언트 (표현) |
|---|---|---|
| 입력 | — | 키·터치·조이스틱을 읽어 **의도(Intent)**만 만듦 |
| 이동·대시 | 대시 가능 여부·에너지 소모·이동 결과를 검증/결정 | 예측 연출만 표시 (2단계) |
| 에너지 | `EnergyService`가 유일한 변경 주체 (소모·자동 충전·충전 구역) | 서버가 보낸 값으로 HUD 표시만 |
| 실드 | 활성 여부·유지 시간·에너지 소모 결정 | 켜짐/꺼짐 연출만 |
| 무기·피해 | `CombatService`가 자격·에너지·사거리 등 검증, 피해 확정 | 발사 요청, 총구/피격 연출 |
| 매치 | `MatchService`가 상태·점수·남은 시간 결정 | 상태 스냅샷을 받아 화면 표시 |
| 저장 | `DataService`만 DataStore에 접근 | 저장 데이터를 직접 읽거나 쓰지 않음 |
| 연출 | 어떤 연출을 보여 줄지 이벤트로 알림 | `EffectsController`가 재생 |

**핵심 문장:** 클라이언트는 "무엇을 하겠다"는 요청만 보내고, 게임 결과(에너지·피해·점수·승패)는 서버가 정합니다.

### 요청 → 응답 흐름 (2단계 이후 완성될 모습)

```
[클라이언트]                                [서버]
 InputController
   └─ 의도 생성 (예: Fire, weaponId=BLASTER)
        │
        ▼
   ActionRequest:FireServer({ action, payload, clientTime })
        │
        ├──────────────────────────────────────────────▶ init.server.luau
        │                                                   │ 1) 형식 검증 (테이블·문자열·허용된 Action?)
        │                                                   │ 2) 속도 제한 (Constants.Limits)
        │                                                   │ 3) MatchService.getPhase() == InProgress?
        │                                                   │ 4) CombatService.requestShot → EnergyService.spend
        │                                                   │ 5) (2단계) 투사체·명중 판정 → 피해 확정
        │                                                   ▼
        │◀────────────────────────────────────────────── ActionResponse { ok, code }
        │◀────────────────────────────────────────────── PlayerStateChanged (에너지·실드·무기·점수)
        │◀────────────────────────────────────────────── MatchStateChanged (매치 상태)
        │◀────────────────────────────────────────────── CombatFeedback (연출용)
        ▼
   HudController / EffectsController 표시
```

1단계에서는 이 경로 중 **형식 검증까지만** 연결돼 있고, 정상 요청에는
`{ ok = false, code = "NOT_IMPLEMENTED_PHASE_2", action = ... }` 응답이 돌아갑니다.
(그래서 Studio Output 창에서 "서버 요청 경로 확인 완료" 로그로 연결을 확인할 수 있습니다.)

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
| `Config`·`Types`·`Constants`는 Roblox 인스턴스·서비스에 의존하지 않음 (Config는 순수 데이터) | Luau CLI로 수치 테스트 가능, 양쪽에서 안전하게 공유 |
| `Net`만 `ReplicatedStorage`/`RunService`를 사용 | Remote 생성·조회를 한곳에서 통제 |
| 서버 모듈은 `Config`·`Types`·`Constants`를 require할 수 있고, 서버 모듈끼리는 **필요한 것만** require | (`CombatService` → `EnergyService`, `MatchService`) |
| 클라이언트 모듈은 서버 모듈을 절대 require하지 않음 | 서버 전용 코드가 클라이언트로 새지 않게 함 |
| 서버 초기화 순서 고정: `Data → Map → Energy → Match → Combat` | 뒤 모듈이 앞 모듈을 사용할 수 있게 함 |
| 순환 require 금지 | Luau에서 순환 의존은 로딩 시 nil 참조를 만듦 |
| Remote 이름은 반드시 `Constants.Remotes`에 먼저 추가 | `Net.ensureRemoteEvent`가 허용 목록에 없는 이름을 거부 |

---

## 5. 서버 권위(보안) 체크리스트

2단계 이후 실제 기능을 붙일 때 **모든 항목**을 확인합니다.

- [ ] 클라이언트가 보낸 값을 그대로 게임 결과로 쓰지 않는다 (에너지·피해량·점수·속도·위치).
- [ ] 모든 RemoteEvent 요청은 `type(request) == "table"`, 필수 필드 타입, 허용된 `action` 이름인지 확인한다.
- [ ] 요청 속도 제한을 둔다 (`Constants.Limits.ActionBurstCapacity` / `ActionRefillPerSecond`).
- [ ] 행동 자격을 서버에서 다시 검사한다: 매치 진행 중(`MatchService.getPhase()`), 생존(`Humanoid.Health > 0`), 에너지 충분(`EnergyService.canSpend`).
- [ ] 에너지 소모·회복은 `EnergyService`만 바꾼다. 클라이언트가 `Energy` 값을 직접 바꾸는 경로를 만들지 않는다.
- [ ] 무기 피해량은 `Config.Weapons[weaponId].Damage`에서만 가져온다. 클라이언트가 보낸 damage를 쓰지 않는다.
- [ ] 사거리(`Range`)·연사 간격(`FireRate`)·충전(`ChargeTimeSeconds`)·요청 속도를 서버가 확인한다.
- [ ] 피격 대상이 자기 자신이거나 같은 팀(`FriendlyFire == false`)이면 거부한다.
- [ ] 좌표 검증이 필요하면 `MapService.isInsideBounds()`와 서버가 가진 캐릭터 위치를 기준으로 판단한다.
- [ ] RemoteFunction은 서버에서 반환값을 만들기 전에 입력과 요청자를 검증한다. 클라이언트가 서버 함수를 부를 수 있는 만큼 공격 표면이 늘어나는 것을 기억한다.
- [ ] DataStore 호출은 항상 `pcall` + 재시도, 불러온 값은 `DataService.sanitize()`를 통과시킨다. 저장 키는 `Constants.DataStore.KeyPrefix .. UserId`만 쓴다.
- [ ] 오류는 조용히 삼키지 말고 `Constants.Errors`의 코드로 일관되게 돌려준다. 서버 내부 오류 문구를 클라이언트에 그대로 노출하지 않는다.
- [ ] 연출(`EffectsController`)·HUD(`HudController`)가 실패해도 게임 진행에 영향이 없어야 한다 (`pcall` 또는 nil 확인).
- [ ] 새 Remote·새 속성 키·새 태그는 문자열을 직접 쓰지 말고 `Constants`에 추가한다.

---

## 6. 1단계 모듈 인터페이스 요약

### Shared

| 모듈 | 공개 API (1단계) |
|---|---|
| `Config` | `Config.Energy` · `Character` · `Appearance` · `Weapons` · `WeaponOrder` · `Modes` · `Maps` · `UI` · `Input` · `Data` / `getWeapon(id)` · `getMode(id)` · `getMap(id)` · `validate()` |
| `Types` | `WeaponId`, `GameModeId`, `MapId`, `TeamId`, `MatchPhase`, `ActionName`, `WeaponSpec`, `ModeSpec`, `MapSpec`, `PlayerState`, `MatchState`, `EnergyEntry`, `ActionRequest`, `ActionResponse`, `FireIntent`, `DashIntent`, `CombatFeedback`, `ProfileData` 등 (타입 전용) |
| `Constants` | `Remotes`(FolderName·ReadyAttribute·Events·Functions) · `MatchPhase` · `Team` · `Actions` · `Attributes` · `Tags` · `DataStore` · `Errors` · `Limits` |
| `Net` | `isServer()` · `isClient()` · `getOrCreateRemotesFolder()` · `ensureRemoteEvent(name)` · `ensureRemoteFunction(name)` · `ensureAllRemotes()` · `getRemoteEvent(name)` · `getRemoteFunction(name)` · `setServerReady(ready)` · `waitForServerReady(timeout?)` |

### Server

| 모듈 | 공개 API (1단계) | 2단계 이후 |
|---|---|---|
| `init.server` | 부팅 순서, Config 검증, Remote 준비, 플레이어 입장/퇴장, 요청 수신 경로, 안전 종료 | ActionRequest를 서비스로 분배, 속도 제한 |
| `DataService` | `init` · `makeDefaultProfile` · `sanitize(raw)` · `loadProfile(player)` · `getProfile(player)` · `setPulseColor(player, hex)` · `releaseProfile(player)` · `loadFromStore(userId)` · `saveToStore(userId, profile)` | 접속 시 불러오기, 퇴장·주기 저장, 세션 락 |
| `MapService` | `init` · `getCurrentMapId` · `setCurrentMap` · `getSpec` · `getSpawnCount` · `getSpawnPoint(i)` · `getSpawnPoints` · `getEnergyZones` · `findEnergyZone(pos)` · `isInsideBounds(pos)` | GRID 3D 파트 생성, 태그·속성 부여 |
| `EnergyService` | `init` · `setNotifier(fn)` · `ensure` · `get` · `getCurrent` · `setCurrent` · `canSpend` · `spend` · `canDash` · `spendDash` · `canActivateShield` · `activateShield` · `isShieldActive` · `deactivateShield` · `update(dt, inZone, zoneRate?)` · `resetForRespawn` · `remove` | 주기 루프에서 update 호출, 충전 구역 판정 |
| `MatchService` | `init` · `getState` · `getPhase` · `getPlayerCount` · `isParticipant` · `setMode` · `canStart(count)` · `registerPlayer` · `unregisterPlayer` · `startMatch` · `endMatch` · `resetToWaiting` · `tick(dt)` · `onChanged(fn)` | 대기열·팀 배정·카운트다운·점수·승패 |
| `CombatService` | `init` · `getWeaponSpec` · `getDamage` · `isPlayerAlive` · `canFire` · `requestShot` · `requestDash` · `requestShield` · `validateHit` | 투사체·명중 판정·실제 피해·연사 쿨다운 |

### Client

| 모듈 | 공개 API (1단계) | 2단계 이후 |
|---|---|---|
| `init.client` | 부팅 순서(서버 준비 대기 → Remote 조회 → 컨트롤러 초기화 → 상태 반영 → 연결 확인 요청) | 요청 전송, 연출 이벤트 연결 |
| `InputController` | `detectPlatform` · `init` · `getPlatform` · `isMobile` · `isEnabled` · `setEnabled` · `getMoveVector` · `getAimDirection` · `getBindings(action)` · `getTouchButtonSize` · `getJoystickRadius` · `destroy` | 키·터치·조이스틱 바인딩, 버튼 UI |
| `HudController` | `init` · `setEnergy(current, max)` · `setShield(active)` · `setWeapon(weaponId)` · `setMatchInfo(text)` · `setVisible(visible)` · `isReady` · `destroy` | 터치 버튼·조이스틱·점수판·결과 화면 |
| `EffectsController` | `init` · `isInitialized` · `setPulseColor(hex)` · `getPulseColor` · `getPulseColorHex` · `playDash` · `playShield` · `playShot` · `playHit` · `playElimination` · `shakeCamera` · `clear` | Trail·Beam·파티클·카메라 흔들림·사운드 |

---

## 7. 확장 규칙 (2단계 이후 기능을 붙일 때)

### 새 무기 추가
1. `Config.Weapons`에 새 항목을 추가하고 `Config.WeaponOrder`에도 넣습니다.
2. `Types.WeaponId` 유니온에 새 id를 추가합니다.
3. `Config.validate()`의 "무기 3종" 개수 검사(현재 `#WeaponOrder == 3`)를 새 개수에 맞게 고칩니다.
4. `tests/config_consistency_test.luau`의 무기 기대값(순서·개수)을 새 구성에 맞게 고칩니다.
5. 클라이언트 연출은 `EffectsController.playShot(weaponId, ...)`에서 무기별로 분기합니다.

### 새 게임 모드 추가
1. `Config.Modes` + `Config.ModeOrder`에 추가합니다.
2. `Types.GameModeId` 유니온과 `Config.validate()`의 "모드 4종" 검사를 고칩니다.
3. 팀전이면 `TeamCount × TeamSize == MaxPlayers` 규칙을 지킵니다.
4. `MatchService`에서 팀 배정·점수 규칙을 새 모드에 맞게 분기합니다.

### 새 맵 추가
1. `Config.Maps` + `Config.MapOrder`에 메타(크기·스폰 8곳 이상·충전 구역)를 추가합니다.
2. `Types.MapId` 유니온을 넓힙니다.
3. `MapService`에 해당 맵 생성 함수를 추가하고 `setCurrentMap()`으로 전환합니다.
4. 파트에는 `Constants.Tags`/`Constants.Attributes`의 키로 표시해 서버·클라이언트가 같은 이름으로 찾게 합니다.

### 새 Remote 추가
1. `Constants.Remotes.Events`(또는 `Functions`)에 `Pulse_...` 이름을 추가합니다.
2. 서버 `init.server.luau`에서 `Net.ensureRemoteEvent(...)` 후 처리 함수를 연결합니다.
3. 클라이언트는 `Net.getRemoteEvent(...)`로 찾습니다.
4. `tests/config_consistency_test.luau`의 Remote 개수 기대값을 갱신합니다.

### 저장 데이터에 새 필드 추가
1. `Config.Data.DefaultProfile`에 기본값을 추가합니다.
2. `Types.ProfileData`(및 하위 타입)에 필드를 추가합니다.
3. `DataService.makeDefaultProfile()`과 `DataService.sanitize()`에 복사·검증 코드를 추가합니다.
4. 저장 구조가 호환되지 않으면 `Constants.DataStore.SchemaVersion`과 `Config.Data.SchemaVersion`을 올리고 `sanitize()`에서 이전 버전 → 새 버전 변환을 넣습니다. (기존 `StoreName`은 저장 데이터가 있는 한 바꾸지 않습니다.)

### 새 오류 코드
- 문자열을 직접 쓰지 말고 `Constants.Errors`에 추가한 뒤, 서버는 그 코드를 반환하고 클라이언트는 코드로 분기합니다.
