# PULSE 아키텍처 (6단계 기준 · v0.6.1-phase6 — 6단계 수정 포함)

> 이 문서는 PULSE의 전체 구조, 서버·클라이언트 역할 분리, 서버 권위(보안) 원칙, 확장 규칙을 정리합니다.
> 5단계 코드(`MapService.buildGridMap` GRID 3D 맵 · `MatchService` 8단계 매치·팀·리스폰·승패 · `LobbyService` 로비 요청 검증 · `LobbyController`/`ResultController` 로비/결과 UI · HUD 매치 정보·카운트다운 · `CombatService` 팀킬 방지 · `ScoreService.resetForMatch` · `DataService.recordMatchResult` · `init.server` `CharacterAutoLoads=false` 스폰/부활 훅)와 1:1로 맞춰져 있으며, 1~4단계의 원칙 위에 만들어졌습니다. 이후 단계가 붙어도 이 원칙은 그대로 유지합니다.

---

## 1. 한눈에 보기

```
   Windows 10 PC                                [서버 ServerScriptService.PulseServer]
   ┌───────────────┐   Rojo    ┌──────────────┐   init.server.luau
   │ Roblox Studio │◀─────────▶│ C:\Projects  │     ├─ 서비스: Data → Map → Energy → Movement → Match → Score → Combat
   │  (Play 테스트) │           │   \pulse     │     │          → ShieldVisual → Action
   └───────────────┘           └──────┬───────┘     ├─ Heartbeat: MovementService.step · 충전 구역 판정(setChargingZone)
                                      │             │   · EnergyService.update · 충전 취소(대시/사망) · 점유 표시(0.25초)
   [클라이언트 StarterPlayerScripts.PulseClient]   │   · MatchService.tick
   init.client.luau ─ InputController(PC Shift/Q/E/좌클릭/1·2·3·모바일 조이스틱·점프·대시·실드·공격·무기 칩)
                    ─ HudController(에너지·대시·실드·무기/공격 상태·충전 게이지·점수·킬 피드·알림)
                    ─ EffectsController(대시·실드·발사 빔·히트 스파크·제거 폭발)
                                      │             └─ ActionRequest → ActionService.handle(검증) → ActionResponse
                                      │                + CombatFeedback(개인/방송) · KillFeed(전체) RemoteEvent

   [Workspace]  PulseTestZone (2단계 테스트 구역) · PulseEnergyZones (3단계 충전 구역 A/B/C 시각 파트)
```

Rojo는 `default.project.json`에 적힌 매핑대로 `src/`의 `.luau` 파일을 Roblox 인스턴스로 바꿔 줍니다.
Studio에서 Play를 누르면 서버 스크립트와 클라이언트 스크립트가 각각 실행됩니다.

---

## 2. Roblox 인스턴스 구조 (Rojo 매핑)

| Roblox 위치 | 인스턴스 종류 | 원본 경로 | 역할 |
|---|---|---|---|
| `ReplicatedStorage.PulseShared` | Folder | `src/shared/PulseShared/` | 서버·클라이언트 공용 |
| `ReplicatedStorage.PulseShared.Config` | ModuleScript | `Config.luau` | 모든 수치·설정(순수 데이터) + `validate()` — 4단계: 무기 3종(쿨다운·최소 피해·충전 곡선·이동 배율·발사 빔), `Combat`, `Scoring`, 공격/충전/알림 UI |
| `ReplicatedStorage.PulseShared.Types` | ModuleScript | `Types.luau` | Luau strict 타입 정의만 |
| `ReplicatedStorage.PulseShared.Constants` | ModuleScript | `Constants.luau` | Remote 이름·상태·Action·태그·속성·오류 코드 |
| `ReplicatedStorage.PulseShared.Net` | ModuleScript | `Net.luau` | Remote 생성/조회 유틸 |
| `ServerScriptService.PulseServer` | **Script** (init.server) | `src/server/PulseServer/init.server.luau` | 서버 시작점 · Heartbeat 루프 · 플레이어 정리 · ActionRequest → ActionService |
| └ `DataService` | ModuleScript | `DataService.luau` | 저장 데이터 뼈대 (프로필 `PulseColor`) |
| └ `MapService` | ModuleScript | `MapService.luau` | GRID 메타 조회 + 테스트용 구역 + **3단계 충전 구역 시각 파트·점유 표시** |
| └ `EnergyService` | ModuleScript | `EnergyService.luau` | 펄스 에너지·**실드(요청 검증·지속·재사용 대기·차단 판정·시각 리스너)·충전 구역 상태** 서버 권위 |
| └ `MovementService` | ModuleScript | `MovementService.luau` | 이동·달리기·펄스 대시·벽 클램프·속도 제한 + **4단계: `setMoveSpeedMultiplier`(CHARGER 충전 중 이동 배율·대시 종료 시 반영)** |
| └ `MatchService` | ModuleScript | `MatchService.luau` | 모드·매치 상태 머신 + **4단계: `setSummaryProvider`/`getSummary()`** |
| └ `ScoreService` | ModuleScript | `ScoreService.luau` | **(4단계 신규)** 처치·사망·점수·연속 처치·피해량·명중·실드 방어 기록 · 킬 피드 · 경기 종료 통계 스냅샷 · `MatchService` Ended 리스너 |
| └ `CombatService` | ModuleScript | `CombatService.luau` | **(4단계)** `requestFire`(토큰·무기별 쿨다운·방향·에너지·서버 충전·확산·레이캐스트·대상·`validateHit`·`TakeDamage`·피드백) · `requestChargeStart`/`Cancel`/`cancelCharge` · `requestSwitchWeapon` · `validateHit(damageOverride)` · 설정·계산 API |
| └ `ShieldVisualService` | ModuleScript | `ShieldVisualService.luau` | **(3단계 신규)** 서버가 만드는 3D 실드 구체(부착·제거·`PulseColor` 반영·WeldConstraint) |
| └ `ActionService` | ModuleScript | `ActionService.luau` | ActionRequest 형식·허용 Action(8)·payload 키(Fire direction만 등)·속도 제한 검증과 Dash/Sprint/Shield/Fire/ChargeStart/ChargeCancel/SwitchWeapon/RequestState 분배 |
| `StarterPlayer.StarterPlayerScripts.PulseClient` | **LocalScript** (init.client) | `src/client/PulseClient/init.client.luau` | 클라이언트 시작점 |
| └ `InputController` | ModuleScript | `InputController.luau` | PC 키(Shift·Q·E·좌클릭·1/2/3) + 모바일 조이스틱·점프·대시·실드·**공격 버튼**·**무기 칩 3개** |
| └ `HudController` | ModuleScript | `HudController.luau` | HUD(에너지 바·이동/대시/실드 상태·실드/충전 게이지·무기/공격 상태·점수 기록·킬 피드·알림·히트마커·키 안내) |
| └ `EffectsController` | ModuleScript | `EffectsController.luau` | 펄스 색·대시 Highlight/Trail·실드 강조/거부/차단·**4단계: 발사 빔·히트 스파크·제거 폭발** |
| `Workspace.PulseTestZone` | Folder (런타임 생성) | `MapService.buildTestZone()` | 2단계 테스트용 구역(바닥·벽·엄폐물·경계벽·스폰) |
| `Workspace.PulseEnergyZones` | Folder (런타임 생성) | **`MapService.buildEnergyZones()`** | **(3단계) 충전 구역 A/B/C 시각 파트**(네온 원판·PointLight·BillboardGui 라벨) |
| `ReplicatedStorage.PulseRemotes` | Folder (런타임 생성) | `Net.ensureAllRemotes()` | Remote 9개 (Event 7 — 4단계 `KillFeed` 추가 + Function 2) |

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
| 입력 | — | 키·터치·조이스틱을 읽어 **의도(Intent)** 만 만듦 (`Dash` 방향 표, `Sprint` boolean, `Shield` 빈 요청) |
| 이동(걷기·달리기) | `MovementService.setSprint`가 `Humanoid.WalkSpeed` 16↔22 결정 | Shift 상태를 요청으로 보냄. 속도를 직접 바꾸지 않음 |
| 대시 이동 | `MovementService.requestDash`가 10단계 검증 후 `HumanoidRootPart.CFrame`을 Heartbeat에서 직접 이동 | 대시 실패 피드백 연출만 표시 |
| 에너지 | `EnergyService`가 유일한 변경 주체. Heartbeat가 자동 충전(2.5초 지연 후 10/s) 실행 | 서버가 보낸 값으로 HUD 표시(보간)만 |
| 실드 | `EnergyService.requestShield`(토큰·생존·중복·재사용 대기·에너지 40) → 40 차감 + 3.5초 활성 + `ShieldVisualService` 3D 구체 부착. 만료·사망·부활·퇴장 시 서버가 해제 | E / 실드 버튼으로 요청만. HUD·버튼은 서버 상태 표시 + 로컬 점멸 강조 |
| 공격 차단 판정 | `CombatService.validateHit` → `EnergyService.tryBlockHit`(활성 중이면 피해 0 · `blocked = true`) + 공격자/방어자 `CombatFeedback(ShieldBlocked)` | `실드에 막힘!` / `공격 방어!` 알림·`playShieldBlocked` |
| 충전 구역 | `MapService.findEnergyZone`(매 프레임 좌표) · `EnergyService.update`가 구역 회복 합산 · `MapService.applyZoneOccupancy`가 점유 표시 | HUD `충전 중 (A +30/s)` 표시만 |
| 무기·피해 | `CombatService.requestFire`가 토큰·무기별 쿨다운·방향·에너지·서버 충전 비율·확산·레이캐스트·대상 탐색 후 `TakeDamage`, `ScoreService`가 처치·점수 기록 | 발사 방향 의도(`Fire { direction }`)·무기 교체(`SwitchWeapon`)만 요청, 연출·HUD 표시 |
| 매치 | `MatchService`가 상태 8단계·남은 시간·팀·스폰·리스폰·점수·승패 결정, Heartbeat가 `tick` | `MatchStateChanged` 스냅샷만 표시(로비/HUD/결과 화면) |
| 로비 요청 | `LobbyService.handle`이 요청 검증 → `MatchService`만 상태 변경 | `LobbyRequest` RemoteFunction으로 모드 선택·PLAY·참여 취소·로비 복귀·다음 경기 의도만 전송 |
| 팀·팀킬 | `MatchService`가 Starting에서 자동 2:2 배정, `areTeammates`·`isFriendlyFireBlocked`가 판정. `CombatService`가 대상 탐색 제외·`FRIENDLY_FIRE` 요청 거부·`validateHit` 차단 | 팀 표시·점수만 표시(팀 선택·변경 요청 경로 없음) |
| 리스폰 | `MatchService.onPlayerDied`(모드 3초/연습장 1초) → `tick` → `chooseRespawnSpawn`(적과 가장 먼 스폰) → init.server respawn 훅(`LoadCharacter` + `PivotTo` + 상태 초기화) | 부활 연출·HUD만 |
| 경기 결과·전적 | `MatchService.endMatch` → `finalizeResult`(승리/패배/무승부) → `DataService.recordMatchResult`(ranked만 · 연습장/중단 제외, 메모리 프로필) | `ResultController`가 결과 표시, 결과 버튼은 `LobbyRequest`만 |
| 저장 | `DataService`만 DataStore 접근 (5단계는 메모리 프로필 + `recordMatchResult`까지 · DataStore 실연동 없음) | 저장 데이터를 직접 읽거나 쓰지 않음 |
| 연출 | 상태 알림(`PlayerStateChanged`)·응답 코드로 알림, 3D 실드 구체 파트 생성(복제) | `EffectsController`가 대시·실드 로컬 강조 (게임 값 변경 없음) |

**핵심 문장:** 클라이언트는 "무엇을 하겠다"는 요청만 보내고, 게임 결과(에너지·이동 속도·대시/실드 가능 여부·피해·점수·승패)는 서버가 정합니다.

### 요청 → 응답 흐름 (4단계에서 동작하는 경로)

```
[클라이언트]                                    [서버 init.server.luau] → ActionService.handle(player, request)
 InputController
   ├─ Shift 누름/뗌 → sendAction("Sprint", { sprinting = true/false })
   ├─ Q / 대시 버튼 → sendAction("Dash", { direction = { X, Y, Z } })   ← 이동 방향 또는 카메라 수평 방향
   ├─ E / 실드 버튼 → sendAction("Shield", nil)                          ← payload 없음
   ├─ 좌클릭 / 공격 버튼 → sendAction("Fire", { direction = { X, Y, Z } }) ← 카메라 3D 단위 벡터
   │     · CHARGER: 누름 → sendAction("ChargeStart", nil) / 뗌 → sendAction("Fire", …)
   │     · RAPID: 누르고 있는 동안 쿨다운(0.1초)마다 Fire
   ├─ 1/2/3 / 무기 칩 → sendAction("SwitchWeapon", { weaponId = "BLASTER"|"RAPID"|"CHARGER" })
   ├─ 시작 시 → sendAction("RequestState")
   │
   ▼
 ActionRequest:FireServer({ action, payload, clientTime })
   │
   ├──────────────────────────────────────────────▶ 1) 형식 검사 (request table · action string · payload table/nil)
   │                                                2) RequestState → 상태 스냅샷(notifier) + energy·maxEnergy·weaponId (속도 제한 예외)
   │                                                3) 허용된 Action? (Dash·Sprint·Shield·Fire·SwitchWeapon·ChargeStart·ChargeCancel)
   │                                                   → 아니면 UNKNOWN_ACTION
   │                                                4) payload 허용 키 검사 — 목록 밖 키가 있으면 즉시 INVALID_PAYLOAD
   │                                                   · Dash: { direction } / Sprint: { sprinting } / Shield: {}
   │                                                   · Fire: { direction } 만  → damage·charge·hitPlayer·energy 등 조작 필드 거부
   │                                                   · SwitchWeapon: { weaponId } / ChargeStart·ChargeCancel: {} (빈 표)
   │                                                5) 속도 제한 — Sprint는 MovementService 버킷,
   │                                                   Dash(Movement)·Shield(Energy)·Fire/Charge/Switch(Combat)는 각 서비스 내부 버킷
   │                                                6) 분배:
   │                                                   · Dash → MovementService.requestDash
   │                                                   · Sprint → MovementService.setSprint
   │                                                   · Shield → CombatService.requestShield → EnergyService.requestShield
   │                                                   · Fire → CombatService.requestFire(direction, atTime)
   │                                                       (토큰 → 캐릭터·생존·매치 → 무기별 쿨다운 → 방향 검증 → 에너지 차감
   │                                                        → 서버 충전 비율 → 확산 → 레이캐스트 → 대상 → validateHit → TakeDamage → ScoreService)
   │                                                   · ChargeStart → CombatService.requestChargeStart (서버가 시작 시각 기록 + 이동 배율 0.8)
   │                                                   · ChargeCancel → CombatService.requestChargeCancel
   │                                                   · SwitchWeapon → CombatService.requestSwitchWeapon (충전 정리·교체 대기 0.2초)
   │                                                7) 결과 코드·판정 결과(hit·damage·blocked·killed·chargeRatio·distance·direction)는 ActionResponse:FireClient
   │                                                8) 상태가 바뀌면 PlayerStateChanged:FireClient (에너지·실드·충전 구역·이동 +
   │                                                   무기·공격 상태·충전 비율/단계·처치/사망/점수/연속)
   │                                                9) CombatFeedback:FireClient/AllClients (Hit·Damaged·ShieldBlocked·Eliminated·ShotFired)
   │                                                   + KillFeed:FireAllClients (처치 알림) + CombatService.setNotifier → PlayerStateChanged
   ▼
 HudController / EffectsController / InputController 상태·연출 갱신
```

### 로비 → 매치 → 결과 흐름 (5단계에서 동작하는 경로)

```
[클라이언트 LobbyController]                     [서버 LobbyService.handle] → MatchService
  모드 버튼 → LobbyRequest:InvokeServer({ action="SelectMode", payload={ modeId }, clientTime })
    → 검증: 요청 표 키(action·payload·clientTime) · 허용 action · payload 키(modeId만) · 모드 문자열·Config.Modes 화이트리스트
    → MatchService.setMode(modeId)  (Starting/Countdown/InProgress면 ALREADY_RUNNING · 다른 모드로 바꾸면 대기열 초기화)
  PLAY → { action="Play", payload={ modeId } }  (연습장 입장 = modeId "Practice")
    → 모드 선택(필요 시) + MatchService.joinLobby(player)
    → 인원 ≥ MinPlayers(FFA 2 · Duel 2 · Duo 4 · Practice 1) && canStart(인원, 팀전 정확 인원) → 자동 beginPreparing()
  참여 취소 → { action="Leave" } → MatchService.leaveLobby → unregisterPlayer
  결과 화면 → { action="ReturnToLobby" | "NextMatch" } → MatchService.requestReturnToLobby / requestNextMatch

[MatchService 상태 흐름]
  Idle/Waiting ─▶ Starting : 팀 배정(2:2 / A·B) · 스폰 배정(1..8 먼 순서) · 점수/리스폰/결과 초기화
                              · notify(Starting → ScoreService.resetForMatch)
                              · prepareHook(참가자별: 실드 제거·에너지/무기/이동 초기화·체력·스폰 이동·이동 고정)
             ─▶ Countdown : 3초 · 이동 고정(MovementService.setMoveLocked(true) + Humanoid 0) · 1초마다 알림
             ─▶ InProgress: matchStartHook(이동 고정 해제) · 경기 시간 180초 감소 · 리스폰 타이머
                              · ScoreService.recordKill → onKillRecorded(점수 +KillPoints → ScoreLimit 즉시 endMatch)
                                                        + onPlayerDied(RespawnSeconds)
             ─▶ Ended     : 최종 점수·승패·무승부 계산 · respawnRemaining 비움 · matchEndedHook(충전 취소·실드 해제·고정)
                              · 결과 기록 훅(ranked만 → DataService.recordMatchResult)
             ─▶ Result    : tick 1회 뒤 · notify + onResult(MatchResult FireAllClients) · 10초 타이머
             ─▶ Returning : 다음 경기 참가자만 유지 · 이전 점수/팀/스폰/리스폰/결과 초기화 · lobbyHook(부활·로비 스폰·고정 해제)
             ─▶ Waiting/Idle (다음 경기 인원이 차 있으면 곧바로 다시 Starting/Countdown)

[클라이언트 init.client] MatchStateChanged 스냅샷 하나로 화면 전환:
  Idle/Waiting/Returning → 로비 표시 · HUD/입력/터치 숨김
  Starting/Countdown    → HUD + 카운트다운 큰 숫자 · 입력 비활성(이동 고정)
  InProgress            → HUD + 입력/터치 활성 · 매 프레임 남은 시간·점수 문구 갱신(서버 스냅샷 + 경과 시간)
  Ended/Result          → ResultController.show(snapshot.Result) · HUD/입력/터치 숨김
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
| 9 | 벽 레이캐스트: origin `rootPart.CFrame.Position`에서 단위 방향으로 `Speed × Duration + WallRayPadding = 16.5`만큼 `Workspace:Raycast` (자기 캐릭터 제외, `RespectCanCollide = true`). 맞으면 `min(14, hitDistance - 2.5)`로 클램프, 남는 거리 ≤ 0.01이면 거부. Raycast 오류 → 안전하게 거부(에너지 미차감) | `DASH_BLOCKED` |
| 10 | 통과: 대시 상태 기록 → `EnergyService.spendDash(player, time)`로 25 차감(+에너지 알림) → `Humanoid.WalkSpeed = 0` → 대시 알림 | `ACCEPTED` |

- 대시는 **실드 활성 여부와 무관**하게 동작합니다(실드 중에도 대시·달리기·점프 그대로).
- **대시 이동(`MovementService.step`, Heartbeat)**: `step = min(Speed × dt, 남은 거리)`(dt는 최대 0.25초로 제한)만큼 `rootPart.CFrame = rootPart.CFrame + 단위방향 × step`. 남은 거리가 0이 되면 종료하고 `WalkSpeed`를 Sprint 여부에 따라 22/16으로 복원합니다.

### 실드 요청 처리 순서 (`EnergyService.requestShield`)

| 순서 | 검사 | 실패 코드 |
|---|---|---|
| 1 | 토큰 버킷(EnergyService 자체 버킷 · `Constants.Limits` 20 버스트 / 20 per s) | `RATE_LIMITED` |
| 2 | 캐릭터 · Humanoid 존재 | `NO_CHARACTER` |
| 3 | 생존: `Humanoid.Health > 0` | `DEAD` |
| 4 | 중복 실드: `isShieldActive(player, time)` (만료 시각이 지난 잔여 표시는 여기서 정리) | `ALREADY_SHIELDED` |
| 5 | 재사용 대기: `time < ShieldCooldownUntil` (= 만료 시각 + 2.5초) | `ON_COOLDOWN` |
| 6 | 에너지 ≥ 40 (`Config.Energy.ShieldCost`) | `NOT_ENOUGH_ENERGY` |
| 7 | 통과: 필드 먼저 기록(ShieldActive·`ShieldExpiresAt = time + 3.5`·`ShieldCooldownUntil = ShieldExpiresAt + 2.5`) → `spend(40)`(실패 시 되돌림) → 시각 리스너(true) → 3D 구체 부착 | `ACCEPTED` |

- `update(player, dt, …)`(Heartbeat)가 `time >= ShieldExpiresAt`을 지나면 **자동으로 실드 종료**: `ShieldActive=false`, 시각 리스너(false) → 3D 구체 `Destroy()`, 상태 알림(정수 에너지 변화가 없어도 실드 상태 변경으로 알림).
- `deactivateShield(player, atTime?)` — 사망·캐릭터 제거 등 중간 해제: 시각 리스너(false)·알림, 중간에 꺼졌으면 그 시점부터 재사용 대기 2.5초.
- `resetForRespawn` — 에너지 100 · 실드/재사용 대기/토큰/충전 구역 상태 초기화 · 구체 제거.
- `remove` — 표 삭제 전에 실드가 켜져 있으면 시각 리스너(false).
- **공격 차단**: `CombatService.validateHit(attacker, target, weaponId, distance, atTime?)` → `(valid, damage, code, blocked)`. 대상의 `EnergyService.tryBlockHit(target, time)`가 true면 `(true, 0, SHIELD_BLOCKED, true)`, 아니면 `(true, spec.Damage, OK, false)`. 생존·자기 자신·사거리·무기 존재 검사는 그대로 먼저 수행합니다.

### 충전 구역 처리 (`MapService.buildEnergyZones` · `init.server` Heartbeat)

| 구역 | Id | Label | 위치 (X, Z) | 반지름 / 높이 | 추가 회복 (cfg) | 기본 10/s 합산 | 색 |
|---|---|---|---|---|---|---|---|
| A 중앙 광장 | `CenterPlaza` | `A` | (0, 0) | 14 / 10 | **30/s** | 40/s | `#22D3EE` |
| B 좌측 통로 | `LeftLane` | `B` | (−36, 0) | 8 / 10 | **20/s** | 30/s | `#A78BFA` |
| C 우측 통로 | `RightLane` | `C` | (+36, 0) | 8 / 10 | **20/s** | 30/s | `#F59E0B` |

- `MapService.findEnergyZone(position)`: 수평 거리 ≤ Radius, 높이 `Position.Y ≤ y ≤ Position.Y + Height`. 좌표는 ±36(테스트 구역 96×96 바닥 안), Height 10(구역 안 점프 최대 약 6.4 studs 유지).
- Heartbeat(매 프레임): 생존한 플레이어의 `HumanoidRootPart.Position` → `findEnergyZone` → `EnergyService.setChargingZone(player, zone?)` → `EnergyService.update(player, dt, zone ~= nil, zone.RegenPerSecond)`.
  - 구역 **안에 있을 때만** 추가 회복 합산, **밖이면 즉시** 기본 10/s만. 최대 100 상한. 마지막 소모(대시·실드) 후 2.5초 지연은 구역 회복에도 동일하게 적용.
  - 구역 진입/이탈 순간에는 에너지 변화가 없어도 `sendPlayerState(player)`를 한 번 보내 HUD 표시를 바로 갱신.
  - 플레이어별로 독립 계산(같은 구역에 여러 명이 있어도 각자 자기 에너지·실드 상태).
- **점유 표시(서버 → 모든 클라이언트 복제)**: 0.25초(`Config.Energy.ZoneTickSeconds`) 간격으로 라벨별 인원을 다시 세어 `MapService.applyZoneOccupancy(counts)`. 바뀐 구역만 `OccupiedCount`·`ZoneOccupied` 속성, 원판 투명도(0.5 ↔ 0.15), `ZoneGlow.Brightness`(0.4 ↔ 2.2), 라벨 문구(`A · 충전 +30/s [· 사용 중 N명]`) 갱신. 퇴장 시 `onPlayerRemoving`이 즉시 재계산.

### 서버 Heartbeat 루프 (`init.server.luau`)

매 프레임 `deltaSeconds`(>0)마다 순서대로:

1. `MovementService.step(dt)` — 진행 중인 대시 이동·종료
2. 플레이어마다:
   - 사망·캐릭터 없음인데 실드가 켜져 있으면 `EnergyService.deactivateShield(player)` (구체 제거·상태 알림)
   - `MapService.findEnergyZone(rootPart.Position)` → `EnergyService.setChargingZone(player, zone)` (**매치 상태와 무관**)
   - 구역 라벨 변경 감지 → 바뀌면 `sendPlayerState(player)`
   - `EnergyService.update(player, dt, zone ~= nil, zoneRegen)` — 실드 만료, 2.5초 지연 뒤 10/s 자동 충전(+구역 회복), 최대 100 상한
3. `occupancyAccumulator`가 0.25초를 넘으면 `recomputeZoneOccupancy()` → `MapService.applyZoneOccupancy(counts)`
4. `MatchService.tick(dt)` — 매치 남은 시간

에너지 알림은 표시 반올림 정수나 실드 상태가 바뀔 때만 보냅니다(매 프레임 RemoteEvent 방지).

### `PlayerStateChanged` 페이로드 (서버 → 클라이언트)

| 필드 | 의미 |
|---|---|
| `userId` · `energy` · `maxEnergy` | 에너지 |
| `shieldActive` | 지금 실드가 켜져 있는가 (`isShieldActive(time)` 기준) |
| `shieldRemaining` | 실드 남은 유지 시간(초), 비활성이면 0 |
| `shieldCooldownRemaining` | 실드 재사용 대기 남은 시간(초), 활성 중이면 0 |
| `dashAvailable` / `shieldAvailable` | 지금 대시/실드를 켤 수 있는가 (쿨다운 종료 + 에너지 충분, 실드는 비활성까지) |
| `chargingZoneId` | `"A"` \| `"B"` \| `"C"` \| `nil` |
| `chargingZoneName` | 구역 표시 이름(`중앙 광장` 등) \| `nil` |
| `chargingRate` | 구역 안에서 적용되는 초당 총 회복량(기본 10 + 구역 회복량 → A 40 · B/C 30), 밖이면 0 |
| `zoneRegenPerSecond` | 구역 자체의 추가 회복량(30/20/20), 밖이면 0 (HUD `+30/s` 표시에 사용) |
| `isCharging` | 구역 안이고 에너지가 최대치 미만이라 실제로 회복 중인가 |
| `sprinting` · `dashing` · `moveMode` · `airborne` · `dashCooldownRemaining` | 2단계 이동 상태 |
| `weaponId` | 현재 장착 무기 (`BLASTER`/`RAPID`/`CHARGER`) |
| `charging` · `chargeRatio` · `chargeStage` | CHARGER 충전 중 여부 · 서버 기준 충전 비율(0~1) · 단계(0~3, 3=완충) |
| `attackState` · `attackCooldownRemaining` | `ready`/`cooldown`/`charging`/`noEnergy` · 현재 무기 쿨다운 남은 시간(초) |
| `kills` · `deaths` · `score` · `streak` · `maxStreak` | 처치·사망·점수·현재 연속 처치·최고 연속 처치 |

플레이어 인스턴스 속성(`Pulse_*`)에도 같은 값이 남습니다: `Energy` · `MaxEnergy` · `ShieldActive` · `ShieldRemaining` · `ShieldCooldown` · `ChargingZone`(`""` = 밖) · `ChargingRate` · `Sprinting` · `Dashing` · `PulseColor` · `WeaponId` · `Charging` · `Kills` · `Deaths` · `Score` · `Streak`.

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
| 서버 모듈 require 관계: `MovementService → EnergyService`, `ScoreService → MatchService`, `CombatService → EnergyService · MatchService · MovementService · ScoreService`, `ShieldVisualService → Config·Constants`, `ActionService → EnergyService · MovementService · CombatService`, `MapService → Config·Constants·Types` | 필요한 것만 require, 순환 없음 |
| 클라이언트 모듈은 서버 모듈을 절대 require하지 않음 | 서버 전용 코드가 클라이언트로 새지 않게 함 |
| 서버 초기화 순서 고정: `Data → Map → Energy → Movement → Match → Score → Combat → ShieldVisual → Action` | 뒤 모듈이 앞 모듈을 사용할 수 있게 함 (ScoreService.init이 MatchService.onChanged·summaryProvider 등록) |
| 순환 require 금지 | Luau에서 순환 의존은 로딩 시 nil 참조를 만듦 |
| Remote 이름은 반드시 `Constants.Remotes`에 먼저 추가 | `Net.ensureRemoteEvent`가 허용 목록에 없는 이름을 거부 |

---

## 5. 서버 권위(보안) 체크리스트

4단계까지 실제로 붙은 기능에 대한 확인 결과(✅ = 코드·단위 테스트로 확인, ⏳ = Studio 실측 필요).

- [x] 클라이언트가 보낸 값을 그대로 게임 결과로 쓰지 않는다 — 대시 방향은 검증·정규화 후 사용, 속도·거리·에너지 소모·실드 수치는 모두 `Config` 값 사용 (✅ 단위 테스트)
- [x] 모든 RemoteEvent 요청은 `type(request) == "table"`, `action` 문자열, `payload` 표/nil 인지 확인한다 (✅ ActionService 단위 테스트)
- [x] 허용된 Action만 처리하고 나머지는 `UNKNOWN_ACTION`으로 거부한다 (✅)
- [x] 요청마다 허용된 payload 키만 받는다 — `{ energy = 999 }` 같은 조작 필드가 있으면 `INVALID_PAYLOAD`, 에너지·속도 변화 없음 (✅ 3단계)
- [x] 요청 속도 제한을 둔다 — Dash는 `MovementService.requestDash` 내부 버킷, Shield는 `EnergyService.requestShield` 내부 버킷, Fire/ChargeStart/ChargeCancel/SwitchWeapon은 `CombatService` 내부 버킷, Sprint는 `MovementService.checkRateLimit` (각 20 버스트 / 20 per s) (✅ 단위 테스트)
- [x] 행동 자격을 서버에서 다시 검사한다: 생존(`Humanoid.Health > 0`), 에너지 충분(`canSpend`), 대시는 쿨다운·중복, 실드는 중복(`ALREADY_SHIELDED`)·재사용 대기(`ON_COOLDOWN`), **발사·충전은 매치 진행 중(`NOT_IN_MATCH`)·무기별 쿨다운·무기 교체 대기**까지 (✅ 단위 테스트)
- [x] 에너지 소모·회복은 `EnergyService`만 바꾼다. 클라이언트가 `Energy` 값을 직접 바꾸는 경로를 만들지 않는다 (✅)
- [x] 실드 판정은 서버만: `isShieldActive`·`tryBlockHit`·`validateHit`의 `blocked`는 서버 상태(entry)만 본다. 클라이언트가 "맞았다/막혔다"를 보낼 경로 없음 (✅ 3단계)
- [x] 실드 3D 구체는 서버가 만든 파트(복제)이며 클라이언트가 임의로 만들거나 유지하지 않는다 (✅ 코드·스텁 테스트, ⏳ 복제 실측)
- [x] 충전 구역 회복은 서버가 `HumanoidRootPart.Position`으로 판정한다. 클라이언트가 "구역 안"이라고 보내는 경로 없음 (✅)
- [x] 무기 피해량은 `Config.Weapons[weaponId].Damage`(CHARGER는 서버 충전 비율로 계산한 `MinDamage~Damage`)에서만 가져온다. 클라이언트가 보낸 `damage`·`charge`는 payload 단계에서 `INVALID_PAYLOAD`로 거부 (✅ 4단계)
- [x] 사거리(`Range`)·연사 간격(`CooldownSeconds = 1/FireRate`)·충전(`ChargeTimeSeconds` · 서버가 `ChargeStart` 시각을 기록)·요청 속도를 서버가 확인한다 (✅ 4단계)
- [x] 피격 대상이 자기 자신이면 거부한다 — `findTarget`이 공격자 `UserId`를 제외, `validateHit`도 자기 자신 `INVALID_PAYLOAD` (✅ 4단계). 같은 팀은 5단계에서 `FRIENDLY_FIRE`로 차단(✅ 5단계)
- [x] 좌표·이동 검증: 클라이언트는 대시 방향 의도만 보내고, 위치·속도·거리는 서버가 계산한다. 벽은 서버 Raycast로 검사하고 서버가 CFrame을 옮긴다 (✅ 단위 테스트, ⏳ 네트워크 소유권 실측 필요)
- [x] RemoteFunction은 서버에서 반환값을 만들기 전에 입력과 요청자를 검증한다 — `LobbyRequest`는 `LobbyService.handle`이 요청 표 키·action·payload 허용 키·모드 화이트리스트·`clientTime` 유한수를 검사(허용 모드만 · team/score 필드 즉시 `INVALID_PAYLOAD`), `GetMatchState`/`GetPlayerState`는 서버 상태 스냅샷만 반환 (✅ 5단계 단위 테스트)
- [x] **매치 시작·종료·팀·점수·승패는 서버만**: 클라이언트는 `LobbyRequest`로 의도만 보내고 MatchService 상태를 직접 바꾸지 않는다. 팀 선택·점수 변경 필드는 거부, 인원 부족 시 시작 차단, 중복 시작 `ALREADY_RUNNING`, 단계 위반 `NOT_IN_LOBBY`/`MATCH_FULL` (✅ 5단계)
- [x] **같은 팀 피해 차단**: 팀전에서 `findTarget`이 아군 제외 · 사선에 아군이 먼저 걸리면 `requestFire`가 `FRIENDLY_FIRE`로 요청 자체 거부(에너지 미소모) · `validateHit`도 아군 차단. 개인전·연습장은 팀이 없어 적용되지 않음 (✅ 5단계)
- [x] **경기 중 아닌 요청 차단**: `ActionService.setParticipantChecker` — 경기 진행 중에는 참가자만 행동 요청 허용(관전자 `NOT_IN_MATCH`). 종료·결과 화면에서는 `CombatService`가 `NOT_IN_MATCH`로 공격·충전 차단, 종료 훅이 진행 중 충전 취소 (✅ 단계 테스트)
- [x] **리스폰·퇴장 정리**: `onPlayerDied`는 진행 중 참가자만 예약, `unregisterPlayer`가 리스폰 예약·참가자·스냅샷을 정리(인원 미달 시 `NotEnoughPlayers`로 중단 · ranked false), 경기 종료 시 리스폰 예약 제거 (✅)
- [x] **연습장 전적 제외**: `result.ranked=false`(연습장·중단)일 때 `recordResultProfiles`가 훅을 호출하지 않고, init.server 배선도 `ranked`를 한 번 더 확인 (✅)
- [x] DataStore 호출은 항상 `pcall` + 재시도, 불러온 값은 `DataService.sanitize()`를 통과시킨다 — 래퍼 유지(실연동은 5단계)
- [x] 오류는 조용히 삼키지 말고 `Constants.Errors`의 코드로 일관되게 돌려준다. 서버 내부 오류 문구를 클라이언트에 노출하지 않는다 (✅)
- [x] 연출(`EffectsController`)·HUD(`HudController`)가 실패해도 게임 진행에 영향이 없어야 한다 (`pcall` + nil 확인) (✅ 코드)
- [x] 새 Remote·새 속성 키·새 태그·새 오류 코드는 문자열을 직접 쓰지 말고 `Constants`에 추가한다 (✅ 테스트)
- [x] 퇴장(`PlayerRemoving`) 시 캐릭터 이벤트 연결 Disconnect · 3D 구체 제거 · `CombatService.remove`(충전·쿨다운·토큰 정리 + 이동 배율 원복) · `MovementService.remove` · `EnergyService.remove` · `ScoreService.remove`(최종 기록 스냅샷) · `lastZoneLabel` 정리 · 점유 표시 정리 · `DataService.releaseProfile` (✅ 서비스 단위, ⏳ 배선 실측)
- [x] **벽 너머 공격 방지**: 서버 `Workspace:Raycast`(캐릭터 제외 · `RespectCanCollide=true`로 충전 구역·실드 비충돌)로 얻은 벽 거리보다 대상이 멀면 피해 0 (✅ 4단계 단위 테스트)
- [x] **처치·점수는 서버만**: `ScoreService.recordKill`은 `IsDead`로 1회만 기록하고 자해·자살에는 점수·연속 처치를 지급하지 않는다 (✅ 4단계)

추가 규칙(2단계): **물리 이동은 서버만 결정**. 클라이언트 대시 요청은 방향 의도일 뿐이며, 최종 이동은 서버 `MovementService.step`이 이미 클램프된 거리만큼만 수행합니다.
추가 규칙(3단계): **실드·에너지·충전 상태의 변경도 서버만**. 클라이언트는 `ActionRequest`로 의도만 보내고, 3D 실드 구체·충전 구역 점유 표시도 서버가 만든 파트를 복제해 봅니다.
추가 규칙(5단계): **매치 상태·팀·스폰·리스폰·점수·승패·전적도 서버만**. 클라이언트는 `LobbyRequest`(RemoteFunction)로 로비 의도만 보내고, 매치 스냅샷(`MatchStateChanged`)·결과(`MatchResult`)·`GetMatchState`로 받은 값만 표시합니다. 팀·점수 필드는 payload 검증에서 거부되며, 팀 배정은 서버가 Starting에서 자동으로 합니다.
추가 규칙(4단계): **피해·명중·충전 비율·처치·점수도 서버만**. 클라이언트는 조준 방향(`Fire { direction }`)과 무기 id(`SwitchWeapon`)·충전 의도(`ChargeStart`)만 보내며, 서버가 `ChargeStartedAt`·`CooldownSeconds`·`Range`·`Raycast`·`Config.Weapons`로 모든 결과를 다시 계산합니다.

---

## 6. 5단계 모듈 인터페이스 요약

### Shared

| 모듈 | 공개 API |
|---|---|
| `Config` | (5단계) `Version 0.5.0-phase5` · `Phase 5` · **`Match`**(CountdownSeconds 3·ResultDisplaySeconds 10·RespawnMinEnemyDistance 24·SpawnMarkerSize 4·SpawnMarkerHeight 0.2·MaxMapParts 160) · **`Map`**(=GRID) · **`MapPartRoles`/`MapMaterials`** · `Modes`(+**KillPoints** · FFA 2~8/15점/180초/3초 · Duel 2/15/180/3 · Duo 4/15/180/3 · Practice 1/0/0/1) · `Maps.GRID`(+**FloorColor·FloorThickness·Parts 42개** · 스폰 8곳 재배치) · `UI`(+MatchInfoWidth/Height·CountdownTextSize·Lobby*/Result* 색·ResultRowHeight · WeaponChipWidth 72) · (4단계 유지: `Energy` · `Movement` · `Dash` · `Character` · `Appearance` · **`Weapons`**(Damage·MinDamage·FireRate·**CooldownSeconds**·ProjectileSpeed·Range·EnergyCost·SpreadDegrees·ProjectileRadius·ChargeTimeSeconds·**ChargeCurveExponent**·**ChargeMoveMultiplier**·**TracerColor/Width/Lifetime**) · **`Combat`**(MaxAimMagnitude 2·TargetHitRadius 2.4·ChargeStage1Ratio 0.25·ChargeStage2Ratio 0.5·FullChargeRatio 1·SwitchCooldownSeconds 0.2·SpreadEnabled) · **`Scoring`**(KillScore 100) · `Modes` · `Maps` · `TestZone` · `UI`(+**FireButtonColor·ChargeGaugeWidth/Height·ChargeGaugeColor·ChargeFullColor·KillFeedColor·DeathFeedColor·ShieldBlockedColor·ShieldDefendColor·ScoreColor·HitMarkerColor·WeaponChipWidth/Height/ActiveColor**) · `Input`(Desktop.Fire `{"MouseButton1"}`·SwitchWeapon `{"1","2","3"}` · Mobile.FireButton/SwitchWeaponButton) · `Data` / `getWeapon` · `getMode` · `getMap` · `validate()` |
| `Types` | **5단계: `MatchPhase` 8단계(+Countdown·Result·Returning) · `ScoreboardEntry` · `MatchResult` · `MatchState`(+MinPlayers·MaxPlayers·IsPractice·CountdownRemaining·TeamScores·Scoreboard·Participants·Result) · `MapPartSpec` · `MapSpec`(+FloorColor·FloorThickness·Parts) · `ModeSpec`(+KillPoints)** · 4단계 유지: `WeaponSpec`(4단계 필드 확장), `ActionName`(+**ChargeStart·ChargeCancel**), `PlayerStateUpdate`(+**weaponId·charging·chargeRatio·chargeStage·attackState·attackCooldownRemaining·kills·deaths·score·streak·maxStreak**), `ActionResponse`(+**weaponId·hit·killed·targetUserId·chargeRatio·chargeStage·charging·direction·cooldownRemaining**), `CombatFeedback`(+**role·blocked·streak·killerName·victimName·message**), **`ScoreStats`**, **`KillFeedEntry`**, 3단계 타입 유지 |
| `Constants` | **5단계: `Version "0.5.0-phase5"` · `Remotes` 11개(Events +`MatchResult` · Functions +`LobbyRequest`) · `MatchPhase` 8단계 · `LobbyActions` 5종 · `Attributes` +`MatchScore`·`RespawnRemaining`·`MapPartRole` · `Tags` +`GridMap`·`MapPart`·`Boundary`·`Ramp`·`Railing`·`Pillar`·`Barrier` · `Errors` +`InvalidMode`·`MatchFull`·`NotInLobby`·`FriendlyFire`·`MoveLocked`** · 4단계 유지: `Actions` 8종 · `DataStore` · `Limits` |
| `Net` | (변경 없음) |

### Server

| 모듈 | 공개 API | 다음 단계 |
|---|---|---|
| `init.server` | (5단계) `Players.CharacterAutoLoads=false` · Remote(**MatchResult** Event · **LobbyRequest** Function · GetMatchState/GetPlayerState 핸들러) · 서비스 11개(…→Action→**Lobby**) · MatchService 훅 배선(prepare/respawn/matchStart/matchEnded/lobby/positionProvider/resultRecorder/onResult + `ActionService.setParticipantChecker`) · Heartbeat 이동 고정 유지 · `lobbyRequest.OnServerInvoke = LobbyService.handle` · 입장 `LoadCharacter` · 종료 훅 충전 취소·실드 해제·고정. (4단계 유지: Config 검증 → Remote 준비 → 서비스 초기화 → 알림·피드백·킬 피드 연결 → Heartbeat → 플레이어 입장/퇴장 → ActionRequest → `ActionService.handle` → 응답 → 안전 종료) | (완료) |
| `DataService` | (5단계) **`recordMatchResult(player, won, kills, deaths)`** — 유효 경기만 메모리 프로필 `MatchesPlayed/Wins/Kills/Deaths` 갱신 · 그 외 `init` · `makeDefaultProfile` · `sanitize` · `loadProfile` · `getProfile` · `setPulseColor` · `releaseProfile` · `loadFromStore` · `saveToStore` | 실연동(6단계) |
| `MapService` | (5단계) `init`(**buildGridMap** + buildEnergyZones) · **`buildGridMap(): number`**(Workspace.PulseGridMap · 바닥·파트 42·스폰 원판 8) · **`getSpawnPosition(index): Vector3?`** · 그 외 `init`(buildTestZone 유지) · `getCurrentMapId` · `setCurrentMap` · `getSpec` · `getSpawnCount` · `getSpawnPoint` · `getSpawnPoints` · `getEnergyZones` · `findEnergyZone` · `isInsideBounds` · `buildTestZone(): number` · **`buildEnergyZones(): number`** · **`setZoneOccupantCount(label, count): boolean`** · **`applyZoneOccupancy(counts?): number`** · **`resetZoneOccupancy(): number`** · **`getZoneOccupantCount(label): number`** · **`getEnergyZonePart(label): BasePart?`** · **`getEnergyZoneByLabel(label): EnergyZoneSpec?`** | `buildGrid()` GRID 본구현 |
| `EnergyService` | `init` · `setNotifier` · **`setShieldVisualListener(fn?)`** · `ensure` · `get` · `getCurrent` · `setCurrent` · `canSpend` · `spend` · `canDash` · `spendDash` · **`getShieldRemaining(player, atTime?)`** · **`getShieldCooldownRemaining(player, atTime?)`** · `isShieldActive(player, atTime?)` · **`tryBlockHit(player, atTime?)`** · `canActivateShield(player, atTime?)` · **`requestShield(player, atTime?): (boolean, string)`** · `activateShield`(낮은 수준 호환) · `deactivateShield(player, atTime?)` · **`setChargingZone(player, zone?)`** · **`getChargingZoneLabel(player)`** · `update(player, dt, inZone, zoneRate?, atTime?)` · `resetForRespawn` · `remove` | — (4단계 발사 피해에서 tryBlockHit 사용) |
| `MovementService` | (5단계) **`setMoveLocked(locked)` · `isMoveLocked()`** — 카운트다운/종료/결과 동안 대시·달리기 `MOVE_LOCKED` 거부·진행 중 대시 취소 · 그 외 `init` · `setNotifier` · `setRaycastProvider` · `ensure` · `remove` · `isDashing` · `isSprinting` · `getDashCooldownRemaining` · `getSnapshot` · `checkRateLimit` · `sanitizeDirection` · `computeClampedDistance` · `setSprint` · `requestDash` · `step` · `onCharacterAdded` · **`setMoveSpeedMultiplier(player, mult): number`** · **`getMoveSpeedMultiplier(player): number`** | (완료) |
| `ScoreService` | (5단계) **`resetForMatch()`**(Starting 때 이전 경기 기록 초기화) · `recordKill`이 `MatchService.onKillRecorded`·`onPlayerDied` 호출 · 그 외 **`init`** · **`setKillFeedListener(fn?)`** · **`ensure`** · **`get`** · **`getStats(player)`** · **`recordShotFired`** · **`recordHit`** · **`recordShieldBlock`** · **`recordDeath`** · **`recordKill(killer?, victim, weaponId?, atTime?)`** · **`resetForRespawn`** · **`getSummary()`** · **`snapshotSummary()`** · **`getLastSummary()`** · **`remove(player)`** | (4단계 완료) |
| `MatchService` | (5단계) `init` · `getState` · `getPhase` · `getModeId` · `getPlayerCount` · `isParticipant` · `getTeam` · `areTeammates` · `isFriendlyFireBlocked` · `getMatchScore` · `getTeamScore` · `getAssignedSpawn` · `getRespawnRemaining` · `getCountdownRemaining` · `getLastResult` · `isMovementLocked` · `isInMatch` · `setMode` · `canStart` · `joinLobby` · `registerPlayer` · `leaveLobby` · `unregisterPlayer` · `startMatch` · `endMatch` · `requestReturnToLobby` · `requestNextMatch` · `resetToWaiting` · `onKillRecorded` · `onPlayerDied` · `chooseRespawnSpawn` · `tick` · `setSummaryProvider` · `getSummary` · `setPrepareHook` · `setRespawnHook` · `setMatchStartHook` · `setMatchEndedHook` · `setLobbyHook` · `setPositionProvider` · `setResultRecorder` · `onChanged` · `onResult` | (완료) |
| `CombatService` | (5단계) `resetForMatch(player)` · `findTarget` 아군 제외 · `requestFire` 사선 아군 `FRIENDLY_FIRE` · `validateHit` 아군 차단 · 그 외 `init` · `setFeedbackListener(fn?)` · `setBroadcastListener(fn?)` · `setNotifier(fn?)` · `setRaycastProvider(fn?)` · `setSpreadEnabled(bool)` · `isSpreadEnabled()` · `clampChargeRatio` · `computeChargeDamage(spec, ratio)` · `getChargeStage(ratio)` · `sanitizeDirection(direction, fallbackLook?)` · `computeSpreadDirection(dir, deg, seedA, seedB)` · `ensure` · `get` · `onCharacterAdded` · `remove` · `getWeaponId` · `isCharging` · `getChargeRatio` · `getCooldownRemaining` · `getAttackState` · `getWeaponSpec` · `getDamage` · `isPlayerAlive` · `canFire` · `requestShot` · `requestDash` · `requestShield` · `tryBlockHit` · `validateHit(attacker, target, weaponId, distanceStuds, atTime?, damageOverride?)` · **`requestChargeStart(player, atTime?)`** · **`requestChargeCancel`** · **`cancelCharge`** · **`requestSwitchWeapon(player, weaponId, atTime?)`** · **`requestFire(player, direction, atTime?): (boolean, string, FireInfo?)`** | (4단계 완료) |
| `ShieldVisualService` | **`init`** · **`getPulseColorHex(player)`** · **`attach(player): boolean`** · **`detach(player): boolean`** · **`isAttached(player): boolean`** · `getPartName()` | (3단계 완료) |
| `ActionService` | `init` · `setStateNotifier(fn?)` · **`setParticipantChecker(fn?)`**(5단계 · 경기 진행 중 참가자만 허용) · `handle(player, request, atTime?): { [string]: any }` (Dash·Sprint·Shield·Fire·ChargeStart·ChargeCancel·SwitchWeapon·RequestState) | (완료) |
| `LobbyService` | **`init`** · **`handle(player, request): { ok, code, action, modeId? }`** — SelectMode · Play · Leave · ReturnToLobby · NextMatch 검증 → MatchService | (5단계 완료) |

### Client

| 모듈 | 공개 API |
|---|---|
| `init.client` | (5단계) Remote 9개(MatchResult·LobbyRequest·GetMatchState 포함) · 컨트롤러 5개 초기화 · `sendLobbyRequest` · `applyMatchState`(스냅샷 → 로비/HUD/결과 전환 · 입력·터치 활성/숨김) · 매 프레임 매치 정보 줄·카운트다운 갱신 · GetMatchState 초기 스냅샷 요청 · (4단계 유지) 서버 준비 대기 → 컨트롤러 초기화 → 상태 수신 → RequestState · PlayerStateChanged → HUD(에너지·실드·충전·**무기·충전 비율·점수**)·대시/실드 연출 · ActionResponse → 대시·실드 거부, **Fire(빔 연출)·SwitchWeapon·ChargeStart** · **CombatFeedback**(히트마커·스파크·피격/실드 차단·방어 알림·제거 폭발) · **KillFeed** → 킬 피드 · 매 프레임 이동/대시/실드 + **공격 상태·CHARGER 충전 게이지** |
| `InputController` | `detectPlatform` · `init({ sendAction })` · `getPlatform` · `isMobile` · `isEnabled` · `isSprinting` · `setEnabled` · **`setCombatEnabled(value)`** · **`isCombatEnabled()`** · **`setSprintEnabled(value)`**(v0.6.3) · **`isSprintEnabled()`** · **`toggleSprint(): boolean`** · **`getSprintButton()`** · **`setLobbyLayout(lobby)`** · **`isLobbyLayout()`** · `getMoveVector` · `getAimDirection` · `getBindings` · `getTouchButtonSize` · `getJoystickRadius` · `requestDash()` · `setDashStatus` · `requestShield()` · `setShieldStatus` · **`getCurrentWeapon()`** · **`setWeapon(weaponId)`** · **`onFirePressed()`** · **`onFireReleased()`** · **`requestSwitchWeapon(weaponId): boolean`** · **`getLocalChargeRatio()`** · **`isLocalCharging()`** · **`cancelLocalCharge()`** · **`setAttackStatus(state, cooldownRemaining, energyEnough, chargeRatio)`** · `destroy` |
| `HudController` | (5단계) **`setMatchStatus(visible, text)`** · **`setCountdown(text?)`** · 그 외 `init` · `setEnergy(current, max)` · `setShield(active)` · `setShieldStatus` · `setChargingZone` · `setWeapon` · **`setAttackStatus(state, cooldownRemaining, energyEnough)`** · **`setChargeGauge(charging, ratio, stage)`** · **`setScoreStats(kills, deaths, score, streak, maxStreak)`** · **`addKillFeed(entry)`** · **`showNotice(text, colorHex, duration?)`** · **`showHitMarker(killed)`** · `setMatchInfo` · `setDashStatus` · `setVisible` · `getDisplayedEnergy` · `isReady` · `destroy` · (6단계 수정) 에너지 바는 하단 중앙(`Config.computeEnergyHudLayout`) · 이동 상태 문구(`setMovementState`) 삭제 · 키 안내 삭제 |
| `LobbyController` | **`init({ sendLobbyRequest })`** · **`updateState(state, localUserId)`** · **`setCountdown(seconds?)`** · **`setVisible(visible)`** · `isVisible` · `getSelectedMode` · `destroy` (6단계 수정: Scriptable 고정 카메라 제거 · 힌트 문구 2종 제거) |
| `CameraController` (신규) | **`bind(player)`** (CharacterAdded마다 재연결) · **`ensureFollow()`** · **`followCharacter(character)`** · `getSubject` · `getCharacter` · `isBound` · `destroy` — 항상 `CameraType = Custom · CameraSubject = 캐릭터 Humanoid` |
| `ResultController` | **`init({ sendLobbyRequest })`** · **`show(result, localUserId)`** · `setVisible` · `hide` · `isVisible` · `destroy` |
| `EffectsController` | `init` · `isInitialized` · `setPulseColor` · `getPulseColor` · `getPulseColorHex` · `playDash` · `playDashFailed` · `playShield` · `playShieldDenied` · `playShieldBlocked` · **`playShot(weaponId, origin?, direction?, distance?)`** · **`playHit(position?, damage?)`** · **`playElimination(position?)`** · `shakeCamera`(보류) · `clear` |

---

## 7. 클라이언트 입력·표시 구조 (5단계)

### 입력 (`InputController`)

- **플랫폼 판별**: `UserInputService.TouchEnabled` → `Mobile`, 아니면 `Desktop`.
- **PC**: `InputBegan/InputEnded`로 `Sprint`(LeftShift/RightShift) · `Dash`(Q) · `Shield`(E) · **`Fire`(MouseButton1 — 좌클릭)** · **`SwitchWeapon`(1/2/3)** 을 읽습니다. BLASTER는 누를 때 1발, RAPID는 누르고 있는 동안 `RenderStepped`에서 0.1초마다 Fire, CHARGER는 누르면 `ChargeStart`·떼면 `Fire`. WASD·Space는 Roblox 기본 캐릭터 이동/점프가 처리하며 입력을 가로채지 않습니다. `WindowFocusReleased`에서 달리기·공격 누름을 풉니다.
- **대시 방향 계산**: `Humanoid.MoveDirection` 수평 성분(>0.1) → 없으면 `Workspace.CurrentCamera.CFrame.LookVector` 수평 → 없으면 `(0,0,-1)`. `{ X, Y, Z }` 숫자 표로 보냅니다.
- **실드 요청**: `requestShield()` — 0.15초 디바운스 후 `send(Constants.Actions.Shield, nil)` (payload 없음 → 서버의 payload 키 검사를 통과).
- **공격 방향**: `computeAimDirection()` — 카메라 `CFrame.LookVector`(3D 단위 벡터) → 없으면 캐릭터 정면 → `(0,0,-1)`. `Fire` payload에는 `direction`만 담습니다.
- **무기 칩(모바일)**: 오른쪽 위 3개(`WeaponChip_BLASTER/RAPID/CHARGER`) — `setWeapon`으로 서버 확정 무기를 받아 현재 칩을 `WeaponChipActiveColor`로 강조.
- **모바일**:
  - `ScreenGui "PulseTouchControls"` (DisplayOrder 20, `IgnoreGuiInset`, `ResetOnSpawn=false`, `UIScale` 반응형).
  - 왼쪽 `JoystickBase` + `JoystickKnob` (데드존 12%, `Humanoid:Move`).
  - 오른쪽 아래 `JumpButton`(72px) → `Humanoid.Jump = true`. 왼쪽에 `DashButton`(72px) + `DashCooldownOverlay` + `DashLabel`.
  - **점프 바로 위 `ShieldButton`(72px, `Config.UI.ShieldButtonColor #A78BFA`)** + `ShieldCooldownOverlay` + `ShieldLabel` + `ShieldActiveStroke`(UIStroke, 평소 두께 0). `setShieldStatus`로 활성(테두리 + 남은 유지 시간) / 재사용 대기(숫자 + 어두운 오버레이) / 에너지 부족("부족") / 기본("실드") 표시.
  - **공격(발사) 버튼 자리**(`x = -(safe + 2 × (buttonSize + gap))`)는 비워 둡니다 — 4단계.
  - **기본 컨트롤과의 충돌 처리**: `PlayerModule:GetControls():Disable()`. (정적 분석기는 PlayerModule 경로를 모르므로 `requireAny` 동적 require, 문서화된 예외)
  - PC에서는 터치 GUI를 만들지 않습니다.
- **5~6단계 표시 전환**: `init.client`가 `MatchStateChanged` 스냅샷의 `Phase`를 `Config.getPhaseUiPolicy(phase)`에 넘겨 화면·입력을 전환합니다. **Idle/Waiting/Returning(로비)** → 로비 UI + `InputController.setVisible(true)` · `setCombatEnabled(false)` · `setLobbyLayout(true)` · `setEnabled(true)`(이동만 자유, 전투 버튼 숨김·요청 차단) · **Starting/Countdown** → HUD 표시 + 입력 잠금(`setEnabled(false)`) · **InProgress** → HUD + 이동·전투 입력 모두 허용 · **Ended/Result** → 결과 화면 + `setVisible(false)`·`setEnabled(false)` 입력 차단. 모든 전환에서 `CameraController.ensureFollow()`. HUD 왼쪽 위 `MatchInfoLabel`은 모드·남은 시간(서버 스냅샷 + 경과 시간)·점수/팀 점수를 표시하고 `CountdownLabel`은 Countdown 단계에만 3→2→1을 보여 줍니다.
- **버튼 크기**: `Config.UI.TouchButtonSize = 72`(≥64px), `JoystickRadius = 56`, `JoystickKnobSize = 48`, 반응형 배율 `clamp(min(vp.X/800, vp.Y/420), 0.9, 1.25) × MobileScale(1.0)`.

### HUD (`HudController`) · 연출 (`EffectsController`)

- `PulseHud` ScreenGui(DisplayOrder 10) + 반응형 `UIScale`.
- **하단 중앙(6단계 수정)**: 에너지 바(`EnergyBarHolder` AnchorPoint (0.5,1), `Config.computeEnergyHudLayout`으로 계산한 폭·아래 여백) — 배경 + 채움 + `펄스 에너지  75 / 100 [· 실드 ON]`, 바로 아래 **실드 지속시간 게이지**(`ShieldTimerBackground/Fill`), 그 아래 줄:
  - `무기: 블래스터 (균형형)`
  - `대시: 가능` / `대시: 쿨다운 N.N초` / `대시: 부족 (필요 25)` (키 안내 없음, 이동 상태 문구는 삭제)
  - `실드: 가능` / `실드: 활성 N.N초` / `실드: 쿨다운 N.N초` / `실드: 부족 (필요 40)`
  - `충전 중 (A +30/s)` 등 상태 표시
- 위쪽 중앙: `StatusLabel`(버전·모드 문구, 6단계 수정으로 에너지 바가 있던 자리로 이동). PC 키 안내 문단은 없습니다.
  - `실드: 가능 (E / 실드 버튼)` / `실드: 활성 N.N초` / `실드: 쿨다운 N.N초` / `실드: 부족 (필요 40)`
  - `충전 중 (A +30/s)` (초록 `ChargingColor`) — 구역 안이고 에너지<100. 가득 차면 `충전 구역 A · 에너지 가득`. 구역 밖에서는 `Visible=false`.
- 에너지 표시는 `setEnergy` 목표값을 `RenderStepped`에서 지수 감쇠(`1 - e^(-14·dt)`)로 보간.
- PC: 왼쪽 아래 `WASD 이동 · Shift 달리기 · Q 대시 · E 실드 · Space 점프`. 모바일(TouchEnabled)에서는 숨김.
- `init.client`가 매 프레임 `dashCooldownUntil`·`shieldActiveUntil`·`shieldCooldownUntil`(서버가 준 남은 시간으로 갱신)에서 남은 시간을 계산해 HUD와 터치 버튼에 함께 넘깁니다. `energyCurrent`로 대시(≥25)·실드(≥40) 가능 여부를 판단.
- 실드 연출: `PlayerStateChanged`에서 `shieldActive` false→true → `EffectsController.playShield(true)`, true→false → `playShield(false)`. `ActionResponse` Shield ok=false → `playShieldDenied(code)`. `playShieldBlocked(position?)`는 4단계 발사 피드백에서 사용 예정.
- 3D 실드 구체는 `ShieldVisualService`가 서버에서 만든 파트(캐릭터 아래 `PulseShieldSphere`, `WeldConstraint PulseShieldWeld`)로 모든 클라이언트에 자동 복제됩니다.

---

## 7-1. 6단계 완성도 · 플레이 경험 구조

### 새 클라이언트 모듈 2개

| 모듈 | 역할 |
|---|---|
| `SoundService.luau` | 2D 사운드 매니저. `init` · `play(key, atTime?)` · `playMusic(key, atTime?)` · `stopMusic` · `setSfxEnabled` · `setMusicEnabled` · `getFireKey(weaponId)` · `clampVolume` · `isValidSoundId` · `getStats` · `resetStats` · `getPoolSize` · `destroy`. Roblox SoundService 서비스는 `SoundHost`라는 이름으로 받아 모듈 이름과 충돌하지 않습니다. `Config.Sounds[key] = { SoundId, Volume, Cooldown, Looped? }` · 기본 `SoundId = ""` → Sound 인스턴스도 만들지 않고 `skippedEmpty`. 값이 있으면 항목별 Cooldown + 인스턴스 풀(`SoundSettings.MaxInstancesPerKey = 2`)로 겹침을 막고 `Volume × MasterVolume × (SfxVolume｜MusicVolume)`을 0~1로 클램프합니다. 모든 재생은 pcall |
| `AnimationController.luau` | 절차적 모션 어댑터. 기본 Roblox `Animate`는 건드리지 않습니다. `init({ onLanding, onJump, onBound })` · `bindCharacter(character)` · `unbindCharacter` · `play(key)` · `getStats` · `destroy`. `Humanoid.StateChanged`(Landed/Jumping/Freefall)를 읽어 콜백과 `Config.Animations` 선택 애니메이션 재생으로 연결합니다. `Config.Animations`의 ID는 기본 빈 문자열 → `skippedEmpty`; 값이 있으면 `Animator:LoadAnimation`을 pcall로 시도하고 실패해도 게임은 계속됩니다. 캐릭터가 바뀌면 이전 연결·트랙을 정리하고 재바인딩합니다 |

### `EffectsController` 6단계 확장 (같은 공개 이름 유지 + 추가)

- **파트 풀**: `pools[kind]`(beam · ball · ring · afterimage)에서 노는 파트를 꺼내 재사용(`Parent = nil`로 파킹). 활성 상한 `Config.Effects.MaxActiveParts(40)`, 총 생성 상한 `PoolPartBudget(56)` 넘으면 이펙트를 생략(`droppedByBudget`). TweenService로 투명도 정리 후 `task.delay`로 반납(세대 번호로 낡은 반납 무시).
- **먼 거리 컷오프**: 카메라에서 `CutoffDistance(240 studs)` 넘는 이펙트는 생략(`cutoff`).
- **추가 API**: `setChargeVisual(ratio, stage, origin?)` · `clearChargeVisual` · `setZoneCharging(active, colorHex?)` · `playLanding(position?)` · `playRespawn(position?)` · `playHitFlash` · `clearCharacterEffects` · `getStats` · `getActiveEffectCount` · `destroy`. `shakeCamera`는 의도적 no-op (`RapidCameraShake = false`).
- **발사 연출**: `playShot`은 무기별 색·굵기 빔(풀) + 총구 섬광; CHARGER는 추가 링·코어, BLASTER/RAPID는 카메라 흔들림 없음. 히트 40 이상은 링 추가, 제거는 폭발+코어+링.
- **실드 연출**: 서버 `ShieldVisualService`가 구체(`PulseShieldSphere` · ForceField) + **테두리 링**(`PulseShieldRing` · Cylinder · Neon · `PulseShieldRingWeld`)을 함께 부착/제거합니다. 클라이언트는 발동 확장 링 · 종료 축소/페이드 링 · 차단 파문(구+링)을 그립니다.
- **화면 요소**: 피격 플래시용 `PulseEffectsGui`(ResetOnSpawn=false) 1개를 재사용하며 중복 생성하지 않습니다. 대시 Trail은 캐릭터당 1개(`PulseDashTrail`)를 만들어 `Enabled`만 토글합니다.

### 로비 광장형 허브 (v0.6.2 — `Config.Lobby` · `MapService.buildLobbyStage` · `LobbyController` · `Config.computeLobbyLayout`)

> v0.6.2에서 로비를 밝은 주간 3D 광장형 허브로 전면 재설계했습니다. 아래 "로비 3D 전시 무대" 절은 v0.6.0~0.6.1 이력으로만 남기고, 현재 구현 기준은 이 절입니다.

- **광장 (`Config.Lobby`, 84파트 · `MaxStageParts = 110`)** — GRID 밖 북쪽 `Center = (0, 0, −170)` · 걷기 가능한 바닥 96×70(`Size`), 윗면 Y=0. `MapService.buildLobbyStage()`가 `Workspace.PulseLobbyStage` 폴더에 역할별로 만듭니다: Floor 1(콘크리트 96×2×70) · Tile 4(안쪽 석재 판·타일 라인 3) · Step 3(가운데 1대1 플랫폼 윗면 1.2 + 계단 2) · Guard 4(투명 경계벽 높이 10) · Curb 4(낮은 석재 화단 턱 높이 1.2) · Portal 12(4종 아치 각 3) · PortalGlow 4(발광 패널 + `PortalLight` PointLight) · PortalPad 4(눕힌 Cylinder 발판) · PortalSign 4(다크 안내판 + SurfaceGui) · Gate 4(석재 타워 2·상인방·캡) · Sign 2(`PULSE` 간판 SurfaceGui + 네온 밑줄) · Tree 18(나무 6 × 기둥+잎 2단) · Crate 7 · Skyline 6(원경 건물 4 + 안테나 타워 2) · Board 2(현황판 프레임 + 화면 SurfaceGui) · Decor 5(스폰 링 + 포탈 안내 스트립 4).
- **단단함 규칙**: `Config.LobbySolidRoles = { Floor, Step, Guard, Curb }`만 `CanCollide = true`(총 12파트). 나머지 72파트는 `CanCollide=false · CanQuery=false · CanTouch=false · CastShadow=false`. 파트 속성 `Pulse_LobbyStageRole`, 포탈 파트는 `Pulse_LobbyPortalMode` + 태그 `Pulse_LobbyPortal`, 폴더·파트 태그 `Pulse_LobbyStage`.
- **포탈 4종 (`Config.Lobby.Portals`)** — FFA(#38BDF8, "개인전 · 빠르게 전투를 시작하세요!", 발판 (−26, 0, −191) 반경 4.4) · Duel(#A78BFA, "1대1 · 실력으로 승부하세요!", 플랫폼 위 (0, 1.2, −193) 반경 3.8) · Duo(#34D399, "2대2 · 팀원과 함께 승리를!", (26, 0, −191) 반경 4.4) · Practice(#F59E0B, "연습장 · 혼자 자유롭게 연습하세요!", (33, 0, −164) 반경 3.6). `validate()`가 모드 4종과 포탈 1:1, 발판 위치·반지름 = `TriggerRadius`, 포탈 간·스폰 자리와의 거리, `PortalGlow/Pad/Sign` 연결을 검사합니다.
- **포탈 진입 = 모드 선택만**: `Config.findLobbyPortal(x, y, z)`(순수 함수 — 발판 반경 안 + 높이 범위) → `LobbyController.pollPortal(position, now)` → `LobbyRequest` `SelectMode` 1건(쿨다운 `PortalSelectCooldown = 1.0초`, 이미 선택된 모드면 요청 없음). `init.client`가 RenderStepped에서 `PortalTriggerInterval = 0.2초`마다 호출합니다. **절대 `Play`/`joinLobby`를 부르지 않으므로 포탈만 밟아서는 매치가 시작되지 않습니다.** 실제 참가는 `▶ 게임 시작` 버튼(참여 중이면 `참여 취소`)만.
- **선택 강조**: `init.server`의 `MatchService.onChanged`가 `MapService.setLobbyPortalSelected(matchState.ModeId)`를 호출 → 선택된 모드의 `PortalGlow`/`PortalPad` 투명도(`PortalSelectedTransparency` 0.32 / 0.10)와 PointLight 밝기(2.4)로 강조, 나머지는 기본값(0.62 / 0.28 · 0.9). 속성 `Pulse_LobbyPortalSelected`.
- **조명 전환 (`Config.Lighting` · `MapService.setLobbyLighting(lobbyVisible)`)** — 로비: Brightness 3 · ClockTime 14 · Ambient {0.62,0.74,0.9} · OutdoorAmbient {0.74,0.84,0.97} · FogColor {0.66,0.81,0.97} · FogStart 140 / FogEnd 900 · `PulseLobbyAtmosphere` Atmosphere(Density 0.3 · Haze 1.5). 매치(GRID): Brightness 2 · Ambient {0.35,0.39,0.47} · OutdoorAmbient {0.5,0.55,0.62} · Atmosphere 제거. 모두 pcall로 감싸 Lighting 서비스가 없는 스텁에서도 안전합니다.
- **3D 현황판**: `LobbyBoard_Screen`의 `BoardSurface`(Face = Back, +Z) — `BoardHeader` "♛ 대기 현황"(노란 `#FDE047`) + `BoardBody`(RichText). `LobbyController.updateBoardText`가 서버 스냅샷으로 **대기 인원 `N / 최대` · 참가자 이름 · 팀 색(TeamA #22D3EE · TeamB #F59E0B)** + **세션 기록 상위 최대 5명**(처치↓·승↓ 정렬, 활동 없는 사람 제외)을 쓰고, 기록이 없으면 `경기 기록 없음`을 표시합니다. 세션 기록은 `DataService.buildSessionRecords()`(이번 서버 세션의 메모리 프로필 — DataStore 실연동 없음)가 `MatchService.setSessionRecordsProvider`를 통해 `MatchState.SessionRecords`로 실려 옵니다.
- **UI 오버레이 (`LobbyController`, `Config.computeLobbyLayout`)** — `ScreenGui "PulseLobby"` + UIScale. LeftRail(78×138 · `PracticeButton` 연습장 = SelectMode(Practice) · `RecordsButton` 전적 팝업 토글 · `SoundButton` "사운드 켬/끔") · StatusCard(236×62 · `TitleLabel` "PULSE" · `WaitingHeader` "대기 중 N명 · 최대 M명" · `ModeInfo` "제목 — 설명" · `CountdownLabel` · `FeedbackLabel") · PlayButton(150×54 · 앰버 `#F59E0B` "▶ 게임 시작" ↔ 참여 중 빨강 `#DC2626` "참여 취소") · RecordsPanel(380×250 · `RecordsBody` RichText 승·패·처치·사망 · `RecordsClose` 닫기). 배치는 `computeLobbyLayout(W, H, touch, scale)`가 계산: 왼쪽 가운데 아이콘 열, 좌하단 상태 카드, 우하단 게임 시작 버튼, 화면 중앙 전적 팝업. 세로 화면(W<H)에서는 조이스틱 위로 카드·버튼을 올립니다. 로비 터치 조이스틱·점프는 `InputController.setLobbyLayout(true)`가 항상 하단 중앙(`bottomInset = safe + 4`)에 둡니다.
- **사운드 음소거 (`SoundService.setMuted/isMuted/toggleMuted`)** — `muted = true`면 `PulseSfxGroup`·`PulseMusicGroup` 볼륨 0, `play/playMusic`은 `skippedDisabled`로 건너뜀. 해제 시 볼륨 1 복원.

### 밝은 미래형 실내 아트리움 로비 "PULSE NEXUS" (v0.6.4 — `Config.Lobby` · `MapService.buildLobbyStage` · `Config.Lighting`)

> v0.6.3의 어두운 다크 슬레이트 홀(바닥 #1E293B · 벽 #0F172A · ClockTime 0)이 GRID 전투 맵과 사실상 같은 계열로 보인다는 지적을 받아, v0.6.4에서 로비를 **GRID와 정반대 계열의 밝은 화이트·펄 원형 아트리움**으로 재디자인했습니다. 아래 v0.6.3 절은 이력으로만 남깁니다.

- **GRID와의 차이(핵심)**: GRID는 어두운 네이비 콘크리트 직사각형 160×112(바닥 #1E293B · 경계벽 #0F172A · 2층 #1D4E73 · Match 조명 Brightness 2 · ClockTime 14 · Ambient 0.35/0.39/0.47). PULSE NEXUS는 **원형** 펄 바닥(지름 116 · #E2E8F0) + **12각 화이트 원주 외벽**(#F8FAFC · 높이 28) + **유리 스카이라이트**(Glass · #BAE6FD · 지름 112) + 화이트 리브 6 + **한낮의 밝은 조명**(Brightness 2.8 · ClockTime 12 · Ambient {0.62,0.70,0.80}). GRID의 다크 네이비(#0F172A/#1E293B/#1D4E73)는 로비 구조 파트에 쓰지 않습니다.
- **아트리움 (`Config.Lobby`, 정확히 114파트 · `MaxStageParts = MaxLobbyStageParts = 130`, `AtriumRadius = 58` · `AtriumSegments = 12` · `AtriumWallHeight = 28`, `Size = 120×30×120`)**: GRID 북쪽 `Center = (0, 0, −170)`.
  - 껍데기: `Hub_Floor`(Cylinder 지름 116 · 두께 2 · 윗면 Y=0 · 펄 #E2E8F0) · `Hub_Wall_01..12`(원주 반지름 57.2 · 30° 간격 · 원주 접선 회전 · 높이 28 · #F8FAFC) · `Nexus_Skylight`(Cylinder Glass #BAE6FD Transparency 0.45 · Y 29.4) · `Nexus_Rib_*` 6(3×3 격자 화이트 빔 · Y 28.6) · `Nexus_Trim_*` 4(벽면 네온 #38BDF8/#22D3EE) · `Nexus_Pillar_*` 4(화이트 기둥 · 반지름 42 · 단단함).
  - 중앙 코어: `Core_Base`(흰 원형 반지름 8 · 단단함) · `Core_GlowBase`(CoreLight PointLight **유일한 PointLight** — 시안 · Range 44 · Brightness 2.4) · `Core_Column`/`Core_InnerColumn` · `Core_Ring_A/B`(기울어진 홀로그램 링) · `Sign_Pulse`(흰 바탕 간판 · Surface=`Pulse` · 글자 #0369A1 · 외곽선 #38BDF8) · `Sign_PulseGlow`.
  - 바닥: 동심원 인레이 3겹(`Inlay_RingFar` #7DD3FC · `Inlay_RingMid` #38BDF8 · `Inlay_RingNear` #22D3EE — 발광 링 + 바닥색 덮개 원판으로 링 모양) · `Inlay_SpawnPad` · 방사형 발광 스트립 6(`Decor_Spoke_*` · 코어 → FFA/Duel/Duo/Practice/전시/스폰 · 청록/블루 Neon) · 터미널 앞 화살표 8막대(`Decor_Arrow_*` V자) · `Decor_SpawnRim`.
  - 4모드 독립 홀로그램 키오스크: 발판 반지름 38 · 키오스크 반지름 44(중심을 향함) — FFA(−38° · #38BDF8 · 발판 (−23.395, 0, −199.944) · 반경 4.0) · Duel(0° · #A78BFA · 단상 `Terminal_Duel_Platform` 윗면 0.5 위 (0, 0.5, −208) · 반경 3.4) · Duo(+38° · #34D399 · (23.395, 0, −199.944) · 반경 4.0) · Practice(90° 동쪽 · #F59E0B · (38, 0, −170) · 반경 3.8 · 흰 기둥 2 + 상단보 + 발광 아치 게이트 · 안내판 Rotation Y = −90). 일반 터미널은 흰 받침(`Portal_<모드>_Base`) + 네온 홀로그램 패널(`PortalGlow_<모드>`) + 흰 캡(`Portal_<모드>_Cap`) + 흰 안내판(`PortalSign_<모드>`).
  - 전시 구역(서쪽): 흰 페데스탈 3(`Pedestal_*` · Cylinder 높이 1.2 · X=−44 · Z=−194/−170/−146) + `PedestalGlow_*` + **Glass 진열 케이스 6**(`Case_*_Back`/`Case_*_Top` · #BAE6FD · Transparency 0.6 · 앞은 열림) + 무기 조형물 11 + 흰 이름표 3(`WeaponSign_*` · Rotation Y 90). 캐릭터 전시: 흰 원형 스테이지(`Stage_Platform` · 반지름 4 · 윗면 0.5) + 하늘빛 링 조명(`Stage_Halo` Neon 원판 + `Stage_HaloCore` 흰 원판 = 링 효과 · `Stage_GlowRim`) + 흰 이름표 `Stage_Sign`("캐릭터 전시"). 구매·스킨·가격·장착 없음.
  - 3D 현황판: 흰 프레임/받침(`LobbyBoard_Frame`/`Stand` · (34.24, 6.4, −138.88) · Rotation Y −108 → 스폰을 바름) + 화면 `LobbyBoard_Screen`(#0B1626 · 글자 가독성용 짙은 남색 · Surface=`Board`). 데이터는 기존처럼 `LobbyController.updateBoardText`가 실제 세션 값으로 갱신.
  - 스폰: 남쪽 스폰 원판(중심 Z −144 · 반지름 8.6) 안 8자리 (`Spots` 상대 X/Z = (0,26) · (−4,26) · (4,26) · (−7,23.5) · (7,23.5) · (−3,29) · (3,29) · (0,30.5)) · 월드 Y = Center.Y + 4.
- **단단함 규칙**: `Config.LobbySolidRoles = { Floor, Wall, Pillar, CoreBase, Platform, Stage, Pedestal }`만 `CanCollide = true`(**23파트**). 나머지 **91파트**는 `CanCollide=false · CanQuery=false · CanTouch=false · CastShadow=false`. PointLight는 코어 `CoreLight` 1개뿐 — 터미널 강조는 `PortalGlow`/`PortalPad` 투명도(선택 0.12/0.08 ↔ 기본 0.52/0.34)로 합니다. 속성 `Pulse_LobbyStageRole` · `Pulse_LobbyWeaponId` · `Pulse_LobbyPortalMode` · `Pulse_LobbyPortalSelected`.
- **밝은 3D 간판·이름표 색 (`Config.UI`)**: `LobbySignTextColor #0B1220`(큰 글씨) · `LobbySignSubTextColor #334155`(작은 설명) · `LobbyLabelBackdropColor #F8FAFC`(흰 바탕) + 강조색 테두리. PULSE 로고는 `Config.Lobby.SignTextColor #0369A1` · `SignStrokeColor #38BDF8`. 화면 UI 오버레이(다크 글래스 + 파랑/청록 네온 테두리)는 그대로 유지합니다.
- **조명 (`Config.Lighting.Lobby`)**: Brightness **2.8** · ClockTime **12** · Ambient **{0.62, 0.70, 0.80}** · OutdoorAmbient **{0.70, 0.78, 0.88}** · FogColor {0.72, 0.86, 0.96} · FogStart 0 / FogEnd **100000** · GlobalShadows true · EnvironmentDiffuseScale 0.5 · EnvironmentSpecularScale 0.45 · `PulseLobbyAtmosphere`(Density **0.05** · Offset 0.25 · Color {0.72, 0.86, 1.0} · Decay {0.35, 0.5, 0.68} · Glare 0 · Haze 0.4). 매치(GRID) 프리셋(Brightness 2 · ClockTime 14 · Ambient 0.35/0.39/0.47 · OutdoorAmbient 0.5/0.55/0.62 · FogColor 0.72/0.76/0.84 · FogEnd 100000)은 **한 글자도 바꾸지 않았습니다**. `MapService.setLobbyLighting`은 pcall로 감싸 Lighting 서비스가 없는 스텁에서도 안전합니다.
- **재질**: `Config.MapMaterials`에 `Glass` 추가(스카이라이트·진열 케이스) · `MapService.MATERIALS`에 `Enum.Material.Glass`. 나머지는 SmoothPlastic(화이트·펄) · Metal(코어 베이스·캡·페데스탈·프레임) · Neon(포인트 네온).
- **유지**: `Config.findLobbyPortal` · `LobbyController.pollPortal`(0.2초 주기 · `SelectMode`만 · 1초 쿨다운 · 자동 시작 금지) · 로비 달리기(`SprintEnabled` · PC Shift · 모바일 `SprintButton`) · `CameraController` 추적 · `LobbyController` 오버레이 · 매치 HUD · 서버 권한 구조 · GRID 맵과 GRID 조명 · `Workspace.PulseLobbyStage`와 `Workspace.PulseGridMap`의 완전 분리.

### 실내 3D 에너지 허브 로비 (v0.6.3 — `Config.Lobby` · `MapService.buildLobbyStage` · `LobbyController` · `InputController.setSprintEnabled`)

> v0.6.3에서 로비를 미래형 실내 에너지 허브로 재설계하고, v0.6.4에서 GRID와 정반대 계열의 밝은 아트리움 "PULSE NEXUS"로 다시 디자인했습니다. 아래 v0.6.2 광장 절과 "로비 3D 전시 무대" 절은 이력으로만 남기고, 현재 구현 기준은 아래 v0.6.4 절입니다.

- **실내 홀 (`Config.Lobby`, 104파트 · `MaxStageParts = MaxLobbyStageParts = 130`)** — GRID 밖 북쪽 `Center = (0, 0, −170)` · 바닥 104×84(윗면 Y=0 · `Size.Y = 30` = 천장 높이). 구성: Floor 1 · Wall 4(높이 28) · Tile 6(바닥 패널 격자) · Trim 8(벽면 네온 트림) · Pillar 4 · Ceiling 8(들보 4 + 가로 리브 4) · LightRib 4(천장 조명 리브) · CoreBase 1 · CoreGlow 1(`CoreLight` PointLight) · Core 2(2중 발광 기둥) · CoreRing 2(기울어진 네온 링 · Cylinder + Rotation) · Sign 2(`PULSE` 로고 SurfaceGui + 밑줄) · Portal 12(터미널 4곳 × 기둥 2 + 상단보) · PortalGlow 4 · PortalPad 4 · PortalSign 4 · Platform 1(1대1 단상) · Stage 1(캐릭터 전시 원형 단) · StageFrame 5(림·배경·스팟 암/헤드·이름표) · Pedestal 3 · PedestalGlow 3 · Weapon 11(3+4+4) · WeaponSign 3 · Board 3 · Decor 7(에너지 라인 6 + 스폰 링).
- **단단함 규칙**: `Config.LobbySolidRoles = { Floor, Wall, CoreBase, Platform, Stage, Pedestal }`만 `CanCollide = true`(11파트). 나머지 93파트는 `CanCollide=false · CanQuery=false · CanTouch=false · CastShadow=false`. 속성 `Pulse_LobbyStageRole` · `Pulse_LobbyWeaponId`(전시 무기 파트) · `Pulse_LobbyPortalMode` · `Pulse_LobbyPortalSelected`.
- **중앙 에너지 코어**: `Core_Base`(Cylinder 반지름 9 · 단단함) + `Core_GlowBase`(`CoreLight` 시안 PointLight · `CoreLightColor #22D3EE` · Range 38 · Brightness 2.2) + `Core_Column`/`Core_InnerColumn`(Neon) + `Core_Ring_A/B`(Cylinder에 `CFrame.Angles(0,0,90) * CFrame.Angles(rot)` — MapService가 Cylinder도 Rotation 지원) + `Sign_Pulse`(Surface=`Pulse` · Y 24.3). `MapService.applySurfaceGui`가 SurfaceGui를 만듭니다: `PortalSign`(터미널 안내판) · `Pulse`(`PulseTitle` = PULSE) · `Board`(현황판) · `Label`(이름표 — `LabelBackdrop`/`LabelTitle`/`LabelSub` · 무기 3종 + 캐릭터 전시).
- **터미널 4종 (`Config.Lobby.Portals`)**: FFA(#38BDF8 · (−26,0,−200) 반경 4.2) · Duel(#A78BFA · 단상 위 (0,0.6,−204) 반경 4.0 · 발판 판정 높이 = 단상 윗면 0.6) · Duo(#34D399 · (26,0,−200) 반경 4.2) · Practice(#F59E0B · (42,0,−170) 반경 4.0 · 동쪽 벽 아치 · 안내판 `연습장`/`무기·이동 자유 연습` · Rotation Y = −90으로 서쪽을 향함). 터미널 진입은 `SelectMode`만(1초 쿨다운 · 자동 시작 금지), `setLobbyPortalSelected`가 선택 터미널 `PortalGlow`/`PortalPad` 투명도(0.30/0.10)와 `PortalLight` 밝기(2.6)를 강조합니다.
- **전시 구역(서쪽)**: `Pedestal_*`+`PedestalGlow_*`+`Weapon_*`(BLASTER 시안 3파트 · RAPID 블루-화이트 4파트 · CHARGER 보라-시안 4파트)+`WeaponSign_*`(Label = BLASTER/RAPID/CHARGER · Rotation Y 90) · `Stage_Platform`(반지름 4 · 단단함)+`Stage_GlowRim`+`Stage_Backdrop`+`Stage_SpotArm/Head`+`Stage_Sign`(Label = 캐릭터 전시). `Config.Lobby.WeaponDisplay`가 3종 강조색을 정의하며 구매·스킨·가격·장착 기능은 없습니다(`Config.validate()`와 테스트가 문구 0을 검증).
- **로비 달리기 (v0.6.3)**: `Config.getPhaseUiPolicy(phase)`에 `SprintEnabled` — 로비(Idle/Waiting/Returning)=true · InProgress=true · Starting/Countdown/Ended/Result=false. 서버 `ActionService.setLobbySprintChecker`(init.server가 Idle/Waiting/Returning 검사) → 참가자 검사에서 거부된 요청 중 `Sprint`만 로비에서 통과(걷기 16 ↔ 달리기 22 · `MovementService.setSprint`), 전투 액션(Dash · Shield · Fire · SwitchWeapon · ChargeStart/Charge)은 계속 `NOT_IN_MATCH`. 클라이언트 `InputController.setSprintEnabled(value)`(기존 `setCombatEnabled(false)` 유지) · PC Shift 유지 · 모바일 `SprintButton`(달리기 토글, 72×44) — `Config.computeSprintButtonRect(W,H,touch,scale,lobbyLayout)`가 배치를 계산합니다(로비 가로: 점프 바로 위 · 로비 세로: 왼쪽 아래 · 매치 가로: 실드 위 · 매치 세로: 실드 왼쪽).
- **조명 (`Config.Lighting.Lobby`)**: Brightness 2.2 · ClockTime 0 · Ambient {0.28,0.38,0.54} · OutdoorAmbient {0.22,0.32,0.48} · FogColor {0.05,0.12,0.22} · FogStart 60/FogEnd 320 · `PulseLobbyAtmosphere`(Density 0.18 · Haze 1.2). 매치(GRID)는 기존 값(Brightness 2 · ClockTime 14 · Ambient 0.35/0.39/0.47) 유지.
- **UI (`LobbyController`, `Config.computeLobbyLayout`)**: 다크 글래스 + 파랑/청록 네온 테두리(`LobbyNeonStrokeColor #22D3EE`). `LogoBadge`(상단 왼쪽 · `LogoLabel` PULSE · `LobbyLogoColor #38BDF8`) · `LeftRail`(연습장·전적·사운드) · `StatusCard`(236×72 · `ModeInfo` "제목 · 코드" 모드 색 · `ModeTagline` · `WaitingHeader` "대기 중 N / M명" · `CountdownLabel` "경기 시작까지 N초" · `FeedbackLabel`) · `PlayButton`(150×54 · `PlayGradient` UIGradient #22D3EE→#3B82F6 · 문구 `PLAY` ↔ `참여 취소` · 참여 중엔 그라데이션 끔) · `RecordsPanel`. `computeLobbyLayout`에 `LogoBadge`·`SprintButton` 포함.

### 로비 3D 전시 무대 (`Config.Lobby` · `MapService.buildLobbyStage` · `LobbyController`)

- 위치: GRID 경기장 밖 북쪽 `Center = (0, 5, −130)`, 반지름 12. 구성 파트 18개(기존 13: Platform 원판 · GlowRing · InnerDisc · Accent 2 · Backdrop + Line 3 · Light 기둥 4 + 6단계 수정 5: Deck 1 · Guard 4면) + 조명 앵커 1(비충돌 · 투명) = 19개(상한 24). StageParts는 `Config.Lobby.StageParts` 데이터로 검증됩니다.
- 서버: `init.server`의 `lobbySpawnFor`가 `MapService.getLobbySpawnPoint(player)`로 무대 위 8자리에 UserId 배분해 캐릭터를 세웁니다. `MatchService.onChanged`에서 로비 상태(Idle/Waiting/Returning)일 때만 `MapService.setLobbyStageVisible(true)`(파트 투명도 원복 + PointLight Enabled)로 보여 줍니다.
- 클라이언트(6단계 수정): 로비 고정 카메라를 제거했습니다. `CameraController`가 로비에서도 `CameraType = Custom · CameraSubject = 로컬 캐릭터 Humanoid`로 3인칭 추적하며, `CharacterAdded`마다 재연결합니다. `LobbyController`는 카메라를 건드리지 않습니다.
- **로비 자유 이동(6단계 수정)**: 로비 단계에서도 `MovementService.isMoveLocked()`는 false이고 캐릭터는 무대 원판(반지름 12)과 `LobbyStage_Deck`(40×36, 윗면 Y=5) 위를 자유롭게 걷고 뜁니다. `LobbyStage_GuardFront/Back/Left/Right`(높이 10 → 점프 최고점 약 11.4보다 높음)가 데크 밖·GRID 방향 이탈을 막고, 만약 Y < Center.Y-20으로 떨어지면 서버 Heartbeat가 로비 스폰으로 되돌립니다. 로비에서 이동해도 매치는 시작되지 않으며(참가·인원 충족 흐름에서만), 전투 요청은 서버 `ActionService.setParticipantChecker`가 `NOT_IN_MATCH`로 거부합니다. 모바일 로비에서는 `InputController.setLobbyLayout(true)`가 조이스틱·점프 버튼을 로비 패널(760×380) 사이 가운데 아래로 옮기고 전투 버튼·무기 칩은 숨깁니다.
- UI: 왼쪽 패널(348×380) + 가운데 투명 무대 영역 + 오른쪽 열(164×380). 대기 인원·이름 목록은 `MatchState.Scoreboard`의 `displayName`·`teamId`를 그대로 표시하며(내 이름 강조 · RichText 이스케이프), PLAY 펄스 링은 `TweenService` 왕복 모션 1개만 사용합니다.

### 6단계 멀티플레이 · 안정성 규칙 (`MatchService` · `init.server`)

- **팀전 이탈 승리 (OpponentLeft)**: `Starting`/`Countdown`/`InProgress`에서 1대1·2대2 참가자가 `unregisterPlayer`되면 `finishTeamForfeit`가 이탈자를 참가자에서 제거하고, 이탈자 팀의 상대 팀을 `winnerTeam`으로 강제(`finalizeResult(reason, forcedWinnerTeam)`)해 `ranked = true` · `reason = "OpponentLeft"`로 종료합니다. 남은 팀원이 1명이어도 그 팀이 승리합니다. 남은 참가자는 결과 화면·전적 기록을 1회 받고 이탈자는 받지 않습니다. 개인전·연습장 인원 미달 중단(`NotEnoughPlayers`, cancelled)과 Waiting 단계 인원 부족 대기 규칙은 유지됩니다.
- **멱등 종료**: `endMatch`는 Ended/Result에서 `NotRunning`을 돌려주며 아무것도 바꾸지 않습니다. `resultRecordedForMatch` 가드로 한 경기의 전적 기록은 한 번만 실행하고, 결과 리스너는 Ended→Result 전환 1회에만 호출됩니다.
- **리스폰 토큰**: `onPlayerDied`가 이미 예약이 있으면 false, 예약마다 `respawnTokens[userId]`를 새로 발급합니다. tick은 예약 시점의 토큰을 기억했다가 일치할 때만 리스폰하고, 종료·취소·퇴장은 `respawnRemaining`과 토큰을 함께 비웁니다.
- **동시 처리**: Luau 단일 스레드에서 `requestFire` 한 건이 토큰→생존→쿨다운→에너지→판정→`TakeDamage`→`recordKill`까지 yield 없이 원자적으로 끝납니다. 같은 시각 서로 발사하면 먼저 처리된 요청만 처치를 기록하고 사망한 쪽 요청은 `DEAD`로 거부됩니다. 15번째 처치가 `endMatch("ScoreLimit")`를 부르면 같은 호출이 끝난 뒤의 공격 요청은 `NOT_IN_MATCH`입니다.
- **입력 차단**: `ActionService.setParticipantChecker`는 `InProgress` + 참가자만 허용합니다(로비·카운트다운·결과에서 Fire·Dash·Shield·Sprint·SwitchWeapon·Charge 모두 `NOT_IN_MATCH`, RequestState는 예외).
- **변경분만 전송**: `init.server`가 `buildMatchSignature`·플레이어 상태 서명으로 같은 스냅샷의 중복 FireAllClients/FireClient를 건너뜁니다.

---

## 8. 맵과 6단계 테스트

- **GRID 3D 맵**: `Config.Maps.GRID` → `MapService.buildGridMap()` → `Workspace.PulseGridMap`. 바닥(160×2×112 · 윗면 0) · 구성 파트 **58개**(경계벽 4 · 2층 2 · 램프 4 · 난간 10 · 기둥 6 · 배리어 4 · 커버 8 · 장식 20) + 스폰 표시 원판 8(`SpawnPad_1..8` · 색 순환 + “S1..S8” 빌보드) + 충전 원판 3 = **전체 70파트**(`Config.Match.MaxGridTotalParts = 70`). 장식 20개는 모두 `Solid=false`(CanCollide·CanTouch·CanQuery·CastShadow 없음). 파트 속성 `Pulse_MapPartRole`, 태그 `Pulse_MapPart`·`Pulse_Boundary/Cover/SecondFloor/Ramp/Railing/Pillar/Barrier`·`Pulse_SpawnPoint`.
- **로비 무대**: `Workspace.PulseLobbyStage` — `Pulse_LobbyStage` 태그 · `Pulse_LobbyStageRole` 속성 · v0.6.4 PULSE NEXUS StageParts 114(단단함 23 / 장식 91).
- **3단계 충전 구역**: `Config.Maps.GRID.EnergyZones`(A·B·C)를 그대로 사용. `MapService.buildEnergyZones()` → `Workspace.PulseEnergyZones`.
- **2단계 테스트 구역**: `MapService.buildTestZone()`은 유지(테스트 전용). 정식 `MapService.init()`은 GRID를 만들고 TestZone은 만들지 않습니다.
- **자동 테스트 7종 (Roblox 없이 Luau CLI + Roblox 스텁)**:
  - `tests/run_config_test.py` → `config_consistency_test.luau` — Config·Constants 정합성 **1,104항목**(v0.6.4 PULSE NEXUS 항목 포함) + `default.project.json` 4항목
  - `tests/run_movement_test.py` → `movement_dash_test.luau` — 2단계 이동·대시 **177항목**
  - `tests/run_energy_shield_test.py` → `energy_shield_test.luau` — 3단계 에너지·실드·충전 구역 **277항목**
  - `tests/run_combat_test.py` → `combat_weapons_test.luau` — 4단계 전투 **281항목**
  - `tests/run_match_test.py` → `match_grid_test.luau` — 5단계 GRID·매치·로비 **319항목** (6단계 이탈 승리 규칙에 맞춰 Duo Countdown/진행 중 Leave 기대값 갱신)
  - `tests/run_polish_test.py` → `polish_stability_test.luau` — **6단계 129항목**: 1대1·2대2 이탈 승리(진행 중·카운트다운) / 결과·전적 중복 지급 방지 / 리스폰 중복 방지·토큰 / HUD 중복 생성 방지·에너지 보간 / Config·SoundService·AnimationController 검증 / 8명 동시 전투·성능 측정 / 종료와 공격 동시 발생·동시 처치 / 무기 교체·실드 종료·충전 구역 이탈·로비 복귀 차단·퇴장 정리
  - `tests/run_fix_verify_test.py` → `fix_verify_test.luau` — **v0.6.4 수정 검증 282항목**: 버전·단계 정책·HUD 배치·**PULSE NEXUS 아트리움 114파트(원형 바닥·12각 외벽·스카이라이트·코어·인레이·키오스크 4종·Glass 케이스·링 조명 스테이지·흰 현황판)·PointLight 1개·밝은 낮 조명 전환**·카메라 추적·로비 달리기·터미널 선택(자동 시작 금지)·현황판/전적·사운드 토글·5해상도 겹침 0
  - 실행기는 각 모듈 `.luau` 원문을 require 치환만 해서 하나의 청크로 합치고, `Vector3`·`Vector2`·`CFrame`·`Color3`·`Enum`·`Instance.new` 가짜 인스턴스(Sound Play/Stop 포함)·`CollectionService`·`Workspace`·`Players`·`DataStoreService`·`RunService`·`UserInputService`·`SoundService` 서비스·PlayerGui·카메라·`task` 스텁을 넣습니다.
- **정적 검사·빌드**: `luau-compile` 전체 `.luau`(소스 24 + 테스트 7 = 31파일) 성공, `luau-lsp analyze` strict 진단 **0건**, `rojo build default.project.json -o Pulse.rbxlx` 성공, `PULSE-phase6.zip` 생성.

---

## 9. 확장 규칙

### 무기·전투 수치 조정
- 무기 수치(Damage·MinDamage·FireRate·CooldownSeconds·Range·EnergyCost·SpreadDegrees·ChargeTimeSeconds·ChargeCurveExponent·ChargeMoveMultiplier·Tracer*)는 `Config.Weapons[id]`만 고칩니다. `CooldownSeconds × FireRate = 1`, `MinDamage ≤ Damage`, CHARGER는 `MinDamage 15~35`·`ChargeTimeSeconds 0.5~3`·`ChargeMoveMultiplier 0.7~0.9`를 `Config.validate()`가 검사합니다.
- 전투 공통 값은 `Config.Combat`, 처치 점수는 `Config.Scoring`에 있습니다. 새 계산 규칙은 `CombatService.computeChargeDamage`·`getChargeStage` 안에서만 바꾸고 `tests/combat_weapons_test.luau`에 검사를 추가하세요.
- 클라이언트 `InputController`의 RAPID 연속 발사 간격은 `Config.Weapons.RAPID.CooldownSeconds`를 읽으므로 서버 쿨다운을 고치면 함께 따라갑니다.

### 실드·충전 수치 조정
1. `Config.Energy`(ShieldCost·ShieldDurationSeconds·ShieldCooldownSeconds·ShieldVisualDiameter·ShieldVisualTransparency·AutoRegenPerSecond·ZoneRegenPerSecond) 또는 `Config.Maps.GRID.EnergyZones`(Position·Radius·Height·RegenPerSecond·Color)만 고칩니다.
2. `Config.validate()`의 범위 검사(실드 지속 3~4초, 재사용 대기 ≥1.5초, GRID A 중앙 30/s·B 좌 20/s·C 우 20/s)와 `tests/config_consistency_test.luau` 11장, `tests/energy_shield_test.luau` 기대값을 함께 맞춥니다.
3. 구역을 추가하려면 `Label`("D" 등)·`Color`·좌표를 넣고, `Types`·HUD 표시(`chargingZoneId`)는 문자열 라벨을 그대로 쓰므로 추가 코드가 거의 없습니다(점유 표시는 `applyZoneOccupancy`가 Config 목록을 순회).

### 새 Action / Remote 추가
1. `Constants.Actions`(또는 `Constants.Remotes.Events`에 `Pulse_...`)에 이름 추가, `Types.ActionName` 확장.
2. `ActionService`의 `KNOWN_ACTIONS`·`ALLOWED_PAYLOAD_KEYS`에 허용 키와 함께 추가하고 `handle` 분기에 검증 → 서비스 호출 → 응답을 넣습니다.
3. 클라이언트 `InputController`는 `sendAction(action, payload)`로 보내고 `init.client.luau`의 응답 분기에 반응.
4. `tests/config_consistency_test.luau`의 Remote·Action 개수 기대값과 `tests/energy_shield_test.luau` 11장에 차단 테스트를 추가합니다.

### 모드·매치 수치 조정 (5단계)
- 인원·목표 점수·경기 시간·처치 점수·리스폰 시간은 `Config.Modes[id]`(`MinPlayers·MaxPlayers·ScoreLimit·TimeLimitSeconds·KillPoints·RespawnSeconds`)만 고칩니다. `validate()`가 Min/Max·연습장 0 제한·KillPoints(연습장 0)를 검사하고, `tests/config_consistency_test.luau` 4장·13장과 `tests/match_grid_test.luau` 기대값을 함께 맞춥니다.
- 카운트다운·결과 표시 시간·리스폰 최소 적 거리는 `Config.Match`, GRID 구조는 `Config.Maps.GRID.Parts`(역할·재질·색·크기·위치)만 고칩니다. 파트를 추가하면 `Config.Match.MaxMapParts` 상한과 경기장 경계·스폰 파묻힘 검사를 `validate()`가 확인합니다.
- 새 맵을 추가하려면 `Config.Maps[id]`(Size·FloorColor·Parts·EnergyZones·SpawnPoints)를 넣고 `MapService.buildGridMap`과 같은 데이터 기반 빌더를 재사용하세요(`Config.MapOrder`·`DefaultMap`).
- 팀 규칙(2:2 배정 순서·팀킬)은 `MatchService.assignTeams`·`areTeammates`·`isFriendlyFireBlocked`에 모여 있습니다. `CombatService`는 `isFriendlyFireBlocked`만 확인하므로 모드별 `FriendlyFire` 설정을 바꾸면 그대로 반영됩니다.
- 로비 요청을 추가하려면 `Constants.LobbyActions`·`Types`(필요 시)·`LobbyService`의 `KNOWN_ACTIONS`/`ALLOWED_PAYLOAD_KEYS`/분기·클라이언트 `LobbyController`/`init.client`의 `sendLobbyRequest`·`tests/match_grid_test.luau` [S] 검사를 함께 고칩니다.

### 사운드·애니메이션·연출·로비 무대 조정 (6단계)
- **사운드**: `Config.Sounds[키] = { SoundId, Volume, Cooldown, Looped? }`. 권한·라이선스가 확인된 음원은 `SoundId = "rbxassetid://숫자"`(또는 Roblox 기본 `rbxasset://...`)로 넣으면 `SoundService`가 그 즉시 재생합니다. 빈 문자열이면 조용히 건너뜁니다. `Config.SoundKeys`·`validate()`가 필수 키 17종과 무기별 `Fire_<무기>` 키, 형식·볼륨·쿨다운을 검사합니다.
- **애니메이션**: `Config.Animations`의 각 키(`Idle·Walk·Run·Jump·Fall·Land·Dash·Shield·Fire·Hit·Respawn`)는 기본 빈 문자열. 직접 만든/권한 있는 `rbxassetid://숫자`를 넣으면 `AnimationController.play(key)`·상태 콜백에서 pcall로 로드합니다.
- **연출**: `Config.Effects`(MaxActiveParts·PoolPartBudget·CutoffDistance·DashAfterimage*·RingExpansionScale·ChargeGlow*·ShieldRingDiameter·HitFlash* 등). `RapidCameraShake`는 반드시 false여야 `validate()`를 통과합니다.
- **로비 무대**: `Config.Lobby`(Center·AtriumRadius 58·AtriumSegments 12·AtriumWallHeight 28·Spots 8·StageParts 114·MaxLobbyStageParts 130·Portals·WeaponDisplay·SignTextColor/SignStrokeColor). v0.6.4 "PULSE NEXUS"는 `Config.LobbyStageRoles`(Skylight·Case·Inlay 포함)와 `Config.LobbySolidRoles`(Floor·Wall·Pillar·CoreBase·Platform·Stage·Pedestal = 23파트)로 만들고, `validate()`가 원형 바닥 지름 = 2×AtriumRadius · 원주 외벽 개수/반지름/30° 간격 · 스카이라이트 Glass #BAE6FD · Glass 케이스 2개/무기 · 구조 파트 색이 GRID 네이비(#0F172A/#1E293B/#1D4E73) 아님 · 파트 105~130개 · 밝은 조명(Brightness 2.6~3.0 · ClockTime 10~14)을 검사합니다. 파트를 바꾸면 `tests/fix_verify_test.luau`의 PULSE NEXUS 검사도 함께 갱신하세요.
- **파트 예산**: GRID 구성 파트를 추가하면 `Match.MaxGridTotalParts(70)` 검사(구성+바닥+스폰 원판+충전 원판)와 `tests/match_grid_test.luau`의 파트 수 기대값(58)을 함께 갱신하세요.

### 새 오류 코드
- 문자열을 직접 쓰지 말고 `Constants.Errors`에 추가 → 서버는 그 코드를 반환, 클라이언트는 코드로 분기, `tests/config_consistency_test.luau` 11장에 코드 존재 검사를 추가.

### 새 이동·대시 수치 조정
1. `Config.Movement` 또는 `Config.Dash`만 고치고 `Config.validate()`·`tests/config_consistency_test.luau` 9장의 범위 검사(대시 Speed 65~75 등)를 함께 맞춥니다.
2. `default.project.json`의 `CharacterWalkSpeed`·`CharacterJumpPower`·`CharacterUseJumpPower`를 `Config.Movement`과 같게 유지(테스트가 불일치를 잡습니다).
3. `tests/movement_dash_test.luau`의 기대값(거리 14 studs, 쿨다운 1.1초 등)을 새 수치로 갱신하고 세 테스트를 모두 다시 실행합니다.
