# PULSE 아키텍처 (4단계 기준 · v0.4.0-phase4)

> 이 문서는 PULSE의 전체 구조, 서버·클라이언트 역할 분리, 서버 권위(보안) 원칙, 확장 규칙을 정리합니다.
> 4단계 코드(`CombatService` 서버 발사·충전·무기 교체·실드 연동 · `ScoreService` 처치/점수/킬 피드/경기 요약 · `ActionService` Fire/Charge/SwitchWeapon 검증 · `MovementService.setMoveSpeedMultiplier` · HUD·공격 버튼·발사 연출)와 1:1로 맞춰져 있으며, 3단계까지의 원칙 위에 만들어졌습니다. 5단계 이후 구현이 붙어도 이 원칙은 그대로 유지합니다.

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
| 매치 | `MatchService`가 상태·남은 시간 결정, Heartbeat가 `tick` | 상태 스냅샷을 받아 표시 |
| 저장 | `DataService`만 DataStore 접근 (아직 메모리 프로필) | 저장 데이터를 직접 읽거나 쓰지 않음 |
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
- [x] 피격 대상이 자기 자신이면 거부한다 — `findTarget`이 공격자 `UserId`를 제외, `validateHit`도 자기 자신 `INVALID_PAYLOAD` (✅ 4단계). 같은 팀(FriendlyFire)은 팀 배정이 생기는 5단계에서 적용
- [x] 좌표·이동 검증: 클라이언트는 대시 방향 의도만 보내고, 위치·속도·거리는 서버가 계산한다. 벽은 서버 Raycast로 검사하고 서버가 CFrame을 옮긴다 (✅ 단위 테스트, ⏳ 네트워크 소유권 실측 필요)
- [ ] RemoteFunction은 서버에서 반환값을 만들기 전에 입력과 요청자를 검증한다 — `GetPlayerState`/`GetMatchState` 구현 시
- [x] DataStore 호출은 항상 `pcall` + 재시도, 불러온 값은 `DataService.sanitize()`를 통과시킨다 — 래퍼 유지(실연동은 5단계)
- [x] 오류는 조용히 삼키지 말고 `Constants.Errors`의 코드로 일관되게 돌려준다. 서버 내부 오류 문구를 클라이언트에 노출하지 않는다 (✅)
- [x] 연출(`EffectsController`)·HUD(`HudController`)가 실패해도 게임 진행에 영향이 없어야 한다 (`pcall` + nil 확인) (✅ 코드)
- [x] 새 Remote·새 속성 키·새 태그·새 오류 코드는 문자열을 직접 쓰지 말고 `Constants`에 추가한다 (✅ 테스트)
- [x] 퇴장(`PlayerRemoving`) 시 캐릭터 이벤트 연결 Disconnect · 3D 구체 제거 · `CombatService.remove`(충전·쿨다운·토큰 정리 + 이동 배율 원복) · `MovementService.remove` · `EnergyService.remove` · `ScoreService.remove`(최종 기록 스냅샷) · `lastZoneLabel` 정리 · 점유 표시 정리 · `DataService.releaseProfile` (✅ 서비스 단위, ⏳ 배선 실측)
- [x] **벽 너머 공격 방지**: 서버 `Workspace:Raycast`(캐릭터 제외 · `RespectCanCollide=true`로 충전 구역·실드 비충돌)로 얻은 벽 거리보다 대상이 멀면 피해 0 (✅ 4단계 단위 테스트)
- [x] **처치·점수는 서버만**: `ScoreService.recordKill`은 `IsDead`로 1회만 기록하고 자해·자살에는 점수·연속 처치를 지급하지 않는다 (✅ 4단계)

추가 규칙(2단계): **물리 이동은 서버만 결정**. 클라이언트 대시 요청은 방향 의도일 뿐이며, 최종 이동은 서버 `MovementService.step`이 이미 클램프된 거리만큼만 수행합니다.
추가 규칙(3단계): **실드·에너지·충전 상태의 변경도 서버만**. 클라이언트는 `ActionRequest`로 의도만 보내고, 3D 실드 구체·충전 구역 점유 표시도 서버가 만든 파트를 복제해 봅니다.
추가 규칙(4단계): **피해·명중·충전 비율·처치·점수도 서버만**. 클라이언트는 조준 방향(`Fire { direction }`)과 무기 id(`SwitchWeapon`)·충전 의도(`ChargeStart`)만 보내며, 서버가 `ChargeStartedAt`·`CooldownSeconds`·`Range`·`Raycast`·`Config.Weapons`로 모든 결과를 다시 계산합니다.

---

## 6. 4단계 모듈 인터페이스 요약

### Shared

| 모듈 | 공개 API |
|---|---|
| `Config` | `Version 0.4.0-phase4` · `Phase 4` · `Energy` · `Movement` · `Dash` · `Character` · `Appearance` · **`Weapons`**(Damage·MinDamage·FireRate·**CooldownSeconds**·ProjectileSpeed·Range·EnergyCost·SpreadDegrees·ProjectileRadius·ChargeTimeSeconds·**ChargeCurveExponent**·**ChargeMoveMultiplier**·**TracerColor/Width/Lifetime**) · **`Combat`**(MaxAimMagnitude 2·TargetHitRadius 2.4·ChargeStage1Ratio 0.25·ChargeStage2Ratio 0.5·FullChargeRatio 1·SwitchCooldownSeconds 0.2·SpreadEnabled) · **`Scoring`**(KillScore 100) · `Modes` · `Maps` · `TestZone` · `UI`(+**FireButtonColor·ChargeGaugeWidth/Height·ChargeGaugeColor·ChargeFullColor·KillFeedColor·DeathFeedColor·ShieldBlockedColor·ShieldDefendColor·ScoreColor·HitMarkerColor·WeaponChipWidth/Height/ActiveColor**) · `Input`(Desktop.Fire `{"MouseButton1"}`·SwitchWeapon `{"1","2","3"}` · Mobile.FireButton/SwitchWeaponButton) · `Data` / `getWeapon` · `getMode` · `getMap` · `validate()` |
| `Types` | `WeaponSpec`(4단계 필드 확장), `ActionName`(+**ChargeStart·ChargeCancel**), `PlayerStateUpdate`(+**weaponId·charging·chargeRatio·chargeStage·attackState·attackCooldownRemaining·kills·deaths·score·streak·maxStreak**), `ActionResponse`(+**weaponId·hit·killed·targetUserId·chargeRatio·chargeStage·charging·direction·cooldownRemaining**), `CombatFeedback`(+**role·blocked·streak·killerName·victimName·message**), **`ScoreStats`**, **`KillFeedEntry`**, 3단계 타입 유지 |
| `Constants` | `Version "0.4.0-phase4"` · `Remotes`(**9개** — Events에 **KillFeed** 추가) · `MatchPhase` · `Team` · `Actions`(**8종** — **ChargeStart·ChargeCancel** 추가) · `Attributes`(+**Charging·Kills·Deaths·Score·Streak**) · `Tags` · `DataStore` · `Errors`(유지) · `Limits` |
| `Net` | (변경 없음) |

### Server

| 모듈 | 공개 API | 다음 단계 |
|---|---|---|
| `init.server` | Config 검증 → Remote 준비(**CombatFeedback·KillFeed**) → 서비스 초기화(Data→Map→Energy→Movement→Match→**Score**→Combat→ShieldVisual→Action) → 알림·실드 시각 리스너·**Combat 피드백/방송/알림**·**Score 킬 피드**·ActionService 상태 알림 연결 → Heartbeat(대시 이동·실드 사망 해제·**충전 취소(대시/사망)**·충전 구역 판정·에너지·점유·매치 시간) → 플레이어 입장/퇴장/스폰(**CombatService.onCharacterAdded·ScoreService.resetForRespawn**, 퇴장 시 Combat→Movement→Energy→Score 정리) → ActionRequest → `ActionService.handle` → 응답 → 안전 종료 → 준비 완료 로그 | GetPlayerState/GetMatchState |
| `DataService` | `init` · `makeDefaultProfile` · `sanitize` · `loadProfile` · `getProfile` · `setPulseColor` · `releaseProfile` · `loadFromStore` · `saveToStore` | 실연동(5단계) |
| `MapService` | `init`(buildTestZone + **buildEnergyZones**) · `getCurrentMapId` · `setCurrentMap` · `getSpec` · `getSpawnCount` · `getSpawnPoint` · `getSpawnPoints` · `getEnergyZones` · `findEnergyZone` · `isInsideBounds` · `buildTestZone(): number` · **`buildEnergyZones(): number`** · **`setZoneOccupantCount(label, count): boolean`** · **`applyZoneOccupancy(counts?): number`** · **`resetZoneOccupancy(): number`** · **`getZoneOccupantCount(label): number`** · **`getEnergyZonePart(label): BasePart?`** · **`getEnergyZoneByLabel(label): EnergyZoneSpec?`** | `buildGrid()` GRID 본구현 |
| `EnergyService` | `init` · `setNotifier` · **`setShieldVisualListener(fn?)`** · `ensure` · `get` · `getCurrent` · `setCurrent` · `canSpend` · `spend` · `canDash` · `spendDash` · **`getShieldRemaining(player, atTime?)`** · **`getShieldCooldownRemaining(player, atTime?)`** · `isShieldActive(player, atTime?)` · **`tryBlockHit(player, atTime?)`** · `canActivateShield(player, atTime?)` · **`requestShield(player, atTime?): (boolean, string)`** · `activateShield`(낮은 수준 호환) · `deactivateShield(player, atTime?)` · **`setChargingZone(player, zone?)`** · **`getChargingZoneLabel(player)`** · `update(player, dt, inZone, zoneRate?, atTime?)` · `resetForRespawn` · `remove` | — (4단계 발사 피해에서 tryBlockHit 사용) |
| `MovementService` | `init` · `setNotifier` · `setRaycastProvider` · `ensure` · `remove` · `isDashing` · `isSprinting` · `getDashCooldownRemaining` · `getSnapshot` · `checkRateLimit` · `sanitizeDirection` · `computeClampedDistance` · `setSprint` · `requestDash` · `step` · `onCharacterAdded` · **`setMoveSpeedMultiplier(player, mult): number`** · **`getMoveSpeedMultiplier(player): number`** | (완료) |
| `ScoreService` | **`init`** · **`setKillFeedListener(fn?)`** · **`ensure`** · **`get`** · **`getStats(player)`** · **`recordShotFired`** · **`recordHit`** · **`recordShieldBlock`** · **`recordDeath`** · **`recordKill(killer?, victim, weaponId?, atTime?)`** · **`resetForRespawn`** · **`getSummary()`** · **`snapshotSummary()`** · **`getLastSummary()`** · **`remove(player)`** | (4단계 완료) |
| `MatchService` | 1단계 상태 머신 + **`setSummaryProvider(fn?)`** · **`getSummary()`** | 대기열·팀 배정·승패 |
| `CombatService` | `init` · `setFeedbackListener(fn?)` · `setBroadcastListener(fn?)` · `setNotifier(fn?)` · `setRaycastProvider(fn?)` · `setSpreadEnabled(bool)` · `isSpreadEnabled()` · `clampChargeRatio` · `computeChargeDamage(spec, ratio)` · `getChargeStage(ratio)` · `sanitizeDirection(direction, fallbackLook?)` · `computeSpreadDirection(dir, deg, seedA, seedB)` · `ensure` · `get` · `onCharacterAdded` · `remove` · `getWeaponId` · `isCharging` · `getChargeRatio` · `getCooldownRemaining` · `getAttackState` · `getWeaponSpec` · `getDamage` · `isPlayerAlive` · `canFire` · `requestShot` · `requestDash` · `requestShield` · `tryBlockHit` · `validateHit(attacker, target, weaponId, distanceStuds, atTime?, damageOverride?)` · **`requestChargeStart(player, atTime?)`** · **`requestChargeCancel`** · **`cancelCharge`** · **`requestSwitchWeapon(player, weaponId, atTime?)`** · **`requestFire(player, direction, atTime?): (boolean, string, FireInfo?)`** | (4단계 완료) |
| `ShieldVisualService` | **`init`** · **`getPulseColorHex(player)`** · **`attach(player): boolean`** · **`detach(player): boolean`** · **`isAttached(player): boolean`** · `getPartName()` | (3단계 완료) |
| `ActionService` | `init` · `setStateNotifier(fn?)` · `handle(player, request, atTime?): { [string]: any }` (Dash·Sprint·Shield·**Fire·ChargeStart·ChargeCancel·SwitchWeapon**·RequestState) | (4단계 완료) |

### Client

| 모듈 | 공개 API |
|---|---|
| `init.client` | 부팅(서버 준비 대기 → Remote 6개 → 컨트롤러 초기화 → 상태 수신 → RequestState) · PlayerStateChanged → HUD(에너지·실드·충전·**무기·충전 비율·점수**)·대시/실드 연출 · ActionResponse → 대시·실드 거부, **Fire(빔 연출)·SwitchWeapon·ChargeStart** · **CombatFeedback**(히트마커·스파크·피격/실드 차단·방어 알림·제거 폭발) · **KillFeed** → 킬 피드 · 매 프레임 이동/대시/실드 + **공격 상태·CHARGER 충전 게이지** |
| `InputController` | `detectPlatform` · `init({ sendAction })` · `getPlatform` · `isMobile` · `isEnabled` · `isSprinting` · `setEnabled` · `getMoveVector` · `getAimDirection` · `getBindings` · `getTouchButtonSize` · `getJoystickRadius` · `requestDash()` · `setDashStatus` · `requestShield()` · `setShieldStatus` · **`getCurrentWeapon()`** · **`setWeapon(weaponId)`** · **`onFirePressed()`** · **`onFireReleased()`** · **`requestSwitchWeapon(weaponId): boolean`** · **`getLocalChargeRatio()`** · **`isLocalCharging()`** · **`cancelLocalCharge()`** · **`setAttackStatus(state, cooldownRemaining, energyEnough, chargeRatio)`** · `destroy` |
| `HudController` | `init` · `setEnergy(current, max)` · `setShield(active)` · `setShieldStatus` · `setChargingZone` · `setWeapon` · **`setAttackStatus(state, cooldownRemaining, energyEnough)`** · **`setChargeGauge(charging, ratio, stage)`** · **`setScoreStats(kills, deaths, score, streak, maxStreak)`** · **`addKillFeed(entry)`** · **`showNotice(text, colorHex, duration?)`** · **`showHitMarker(killed)`** · `setMatchInfo` · `setMovementState` · `setDashStatus` · `setVisible` · `getDisplayedEnergy` · `isReady` · `destroy` |
| `EffectsController` | `init` · `isInitialized` · `setPulseColor` · `getPulseColor` · `getPulseColorHex` · `playDash` · `playDashFailed` · `playShield` · `playShieldDenied` · `playShieldBlocked` · **`playShot(weaponId, origin?, direction?, distance?)`** · **`playHit(position?, damage?)`** · **`playElimination(position?)`** · `shakeCamera`(보류) · `clear` |

---

## 7. 클라이언트 입력·표시 구조 (4단계)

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
- **버튼 크기**: `Config.UI.TouchButtonSize = 72`(≥64px), `JoystickRadius = 56`, `JoystickKnobSize = 48`, 반응형 배율 `clamp(min(vp.X/800, vp.Y/420), 0.9, 1.25) × MobileScale(1.0)`.

### HUD (`HudController`) · 연출 (`EffectsController`)

- `PulseHud` ScreenGui(DisplayOrder 10) + 반응형 `UIScale`.
- 상단 중앙: 에너지 바(배경 + 채움 + `펄스 에너지  75 / 100 [· 실드 ON]`), 바로 아래 **실드 지속시간 게이지**(`ShieldTimerBackground/Fill`, 활성 중에만 보이고 남은 시간 비율로 줄어듦), 그 아래 5줄:
  - `무기: 블래스터 (균형형)`
  - `이동: 걷기 / 달리기 / 대시 / 공중`
  - `대시: 가능 (Q / 대시 버튼)` / `대시: 쿨다운 N.N초` / `대시: 부족 (필요 25)`
  - `실드: 가능 (E / 실드 버튼)` / `실드: 활성 N.N초` / `실드: 쿨다운 N.N초` / `실드: 부족 (필요 40)`
  - `충전 중 (A +30/s)` (초록 `ChargingColor`) — 구역 안이고 에너지<100. 가득 차면 `충전 구역 A · 에너지 가득`. 구역 밖에서는 `Visible=false`.
- 에너지 표시는 `setEnergy` 목표값을 `RenderStepped`에서 지수 감쇠(`1 - e^(-14·dt)`)로 보간.
- PC: 왼쪽 아래 `WASD 이동 · Shift 달리기 · Q 대시 · E 실드 · Space 점프`. 모바일(TouchEnabled)에서는 숨김.
- `init.client`가 매 프레임 `dashCooldownUntil`·`shieldActiveUntil`·`shieldCooldownUntil`(서버가 준 남은 시간으로 갱신)에서 남은 시간을 계산해 HUD와 터치 버튼에 함께 넘깁니다. `energyCurrent`로 대시(≥25)·실드(≥40) 가능 여부를 판단.
- 실드 연출: `PlayerStateChanged`에서 `shieldActive` false→true → `EffectsController.playShield(true)`, true→false → `playShield(false)`. `ActionResponse` Shield ok=false → `playShieldDenied(code)`. `playShieldBlocked(position?)`는 4단계 발사 피드백에서 사용 예정.
- 3D 실드 구체는 `ShieldVisualService`가 서버에서 만든 파트(캐릭터 아래 `PulseShieldSphere`, `WeldConstraint PulseShieldWeld`)로 모든 클라이언트에 자동 복제됩니다.

---

## 8. 테스트용 구역과 4단계 테스트

- **2단계 테스트 구역**: `Config.TestZone` → `MapService.buildTestZone()` → `Workspace.PulseTestZone` (96×96 바닥, 벽 2, 엄폐물 2, 경계벽 4, 스폰 1).
- **3단계 충전 구역**: `Config.Maps.GRID.EnergyZones`(A·B·C)를 그대로 사용. `MapService.buildEnergyZones()` → `Workspace.PulseEnergyZones` 폴더에 `EnergyZone_A/B/C` 파트.
- **자동 테스트 4종 (Roblox 없이 Luau CLI + Roblox 스텁)**:
  - `tests/run_config_test.py` → `config_consistency_test.luau` — Config·Constants 정합성 **556항목** + `default.project.json` 4항목
  - `tests/run_movement_test.py` → `movement_dash_test.luau` — 2단계 이동·대시 **177항목**
  - `tests/run_energy_shield_test.py` → `energy_shield_test.luau` — 3단계 에너지·실드·충전 구역 **277항목**
  - `tests/run_combat_test.py` → `combat_weapons_test.luau` — 4단계 무기·서버 전투·실드 연동·점수 **279항목**:
    Config·확산 / 무기별 기본 공격 / 쿨다운 / 사거리 / 방향 검증 / 벽 차단 / 연속 제한·토큰 버스트 / CHARGER 충전 단계·클라이언트 조작 무시 / 실드 차단·피드백 / 실드 종료 후 피해 / 자기 자신 방어 / 처치·점수·연속·요약 / 비정상 요청 차단 / 퇴장 시 충전·쿨다운 정리
  - 서버 테스트 실행기는 각 서비스 `.luau` 원문을 require 치환만 해서 하나의 청크로 합치고, `Vector3`·`CFrame`·`Color3`·`Enum`·`Instance.new` 가짜 인스턴스·`CollectionService`·`Workspace`·`Players` 스텁을 넣습니다. 4단계 테스트는 `CombatService.setRaycastProvider`로 벽 거리를, `Humanoid:TakeDamage` 스텁으로 체력 감소를 주입합니다.
- **정적 검사·빌드**: `luau-compile` 전체 `.luau` 성공, `luau-lsp analyze` strict 진단 **0건**, `rojo build default.project.json -o Pulse.rbxlx` 성공, `PULSE-phase4.zip` 생성.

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

### 새 오류 코드
- 문자열을 직접 쓰지 말고 `Constants.Errors`에 추가 → 서버는 그 코드를 반환, 클라이언트는 코드로 분기, `tests/config_consistency_test.luau` 11장에 코드 존재 검사를 추가.

### 새 이동·대시 수치 조정
1. `Config.Movement` 또는 `Config.Dash`만 고치고 `Config.validate()`·`tests/config_consistency_test.luau` 9장의 범위 검사(대시 Speed 65~75 등)를 함께 맞춥니다.
2. `default.project.json`의 `CharacterWalkSpeed`·`CharacterJumpPower`·`CharacterUseJumpPower`를 `Config.Movement`과 같게 유지(테스트가 불일치를 잡습니다).
3. `tests/movement_dash_test.luau`의 기대값(거리 14 studs, 쿨다운 1.1초 등)을 새 수치로 갱신하고 세 테스트를 모두 다시 실행합니다.
