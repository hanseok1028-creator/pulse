# PULSE 개발 로드맵

> 현재 상태: **5단계 완료 (v0.5.0-phase5 · 2027-01-02)**
> 1단계: 프로젝트 뼈대·설정·문서·환경 검증 → 2단계: 캐릭터 이동·달리기·점프·펄스 대시·모바일/PC 조작·2단계 테스트용 구역 → 3단계: 펄스 에너지·실드·충전 구역 A/B/C·HUD·시각 효과·요청 검증 → 4단계: 무기 3종(BLASTER·RAPID·CHARGER)·서버 전투 판정·실드 연동·처치/점수·킬 피드·공격 버튼/HUD → **5단계: GRID 3D 맵·게임 모드 4종·매치 시스템(8단계 상태)·팀 배정/팀킬 방지·리스폰·승패 판정·로비/결과 UI**

---

## 1단계 — 프로젝트 구조 및 개발 환경 구축 ✅ 완료 (v0.1.0-phase1)

| 항목 | 결과 |
|---|---|
| GitHub에 올리기 좋은 프로젝트 구조 | `src/shared` · `src/server` · `src/client` · `docs` · `tests` 분리 |
| Rojo 프로젝트 설정 | `default.project.json` — PulseShared / PulseServer / PulseClient 매핑 + 기본 속성 |
| 서버/클라이언트 역할 분리 | 서버 서비스 + 부트스트랩, 클라이언트 컨트롤러 + 부트스트랩 |
| 공통 설정·모듈 구조 | `Config`(순수 데이터 + `validate()`), `Types`(strict 타입), `Constants`, `Net` |
| 검증 | `luau-compile` 전 파일 통과, `luau-lsp analyze` 진단 0건, `rojo build` 성공, 설정 정합성 테스트 293/293 |

---

## 2단계 — 캐릭터 이동 · 달리기 · 펄스 대시 · 모바일/PC 조작 ✅ 완료 (v0.2.0-phase2)

**2단계 범위:** 캐릭터 이동·달리기·점프·펄스 대시·모바일/PC 조작·최소 테스트용 바닥/장애물까지.

### 한 일

| 영역 | 결과 |
|---|---|
| 이동 설정 (`Config.Movement`) | `WalkSpeed 16` · `SprintSpeed 22` · `JumpPower 50` · `UseJumpPower true` · `AirControl 1.0`(참고값). `Config.Character`는 이 값을 가리키는 별칭, `default.project.json` StarterPlayer 값도 일치(테스트로 검증) |
| 대시 설정 (`Config.Dash`) | `Speed 70` · `Duration 0.2`(→14 studs) · `Cooldown 1.1` · `WallRayPadding 2.5` · `AllowAirDash true` · `RequestRateLimit 20` · `MaxDirectionMagnitude 2`. 에너지 소모는 `Config.Energy.DashCost 25`를 그대로 참조(중복 정의 없음) |
| 서버 권위 대시 (`MovementService`) | 요청 속도 제한(토큰 버킷) → 캐릭터·생존 → 중복 대시 → 쿨다운 → 공중 대시 허용 → 방향 검증·수평 단위 벡터 정규화 → 에너지 ≥25 확인 → 벽 레이캐스트 클램프(`DashBlocked`) → `EnergyService.spendDash`로 25 차감 + 상태 알림 → Heartbeat에서 `HumanoidRootPart.CFrame`을 Speed×dt만큼 서버 이동 |
| 대시 중 보호 | 대시 중 `Humanoid.WalkSpeed = 0`(입력 이동 차단), 그동안 들어온 Sprint 요청은 기록만 하고 종료 시 22/16으로 반영 |
| 달리기 (`Sprint`) | 요청 boolean 검증 후 서버가 `Humanoid.WalkSpeed` 16↔22 전환 |
| 자동 충전 루프 | `init.server.luau` Heartbeat에서 `EnergyService.update` 호출 — 대시로 25 소모 후 2.5초 지연 → 10/s 회복(지연 경계는 부분 회복), 정수 표시가 바뀔 때만 알림 |
| RequestState 핸드셰이크 | 1단계 연결 확인 요청에 실제 에너지·이동 상태 스냅샷으로 응답 |
| PC 조작 (`InputController`) | WASD·Space는 Roblox 기본 그대로, Shift(좌/우) 달리기, Q 대시(이동 방향 → 카메라 방향), 창 포커스 잃으면 달리기 해제 |
| 모바일 조작 | 왼쪽 가상 조이스틱, 오른쪽 점프(72px)·대시(72px) 버튼. 대시 버튼은 쿨다운 남은 초/에너지 부족("부족")·어두운 오버레이. `PlayerModule:GetControls():Disable()`로 기본 모바일 컨트롤과 겹침 방지. PC 화면에서는 모바일 UI 생성 안 함 |
| HUD (`HudController`) | 에너지 바 0~100 숫자·폭 부드럽게 보간, 이동 상태, 대시 상태, 무기·버전 문구, PC 키 안내, ViewportSize 반응형 UIScale(0.9~1.25) |
| 연출 (`EffectsController`) | 대시 시 펄스 색 Highlight + RootPart Trail 잔상(기본 인스턴스만, 외부 에셋 ID 없음), 실패 시 붉은 Highlight 깜빡임 |
| 2단계 테스트용 구역 (`MapService.buildTestZone`) | `Workspace.PulseTestZone`: 바닥 96×96, 벽 2, 엄폐물 2, 경계벽 4, SpawnLocation 1. `Config.TestZone` 데이터 기반 |
| 테스트 | 설정 정합성 395항목(+ project.json 4) · 이동·대시 로직 177항목(`run_movement_test.py`) · `luau-compile` 17파일 · `luau-lsp analyze` 소스 15파일 진단 0 · `rojo build` 성공 |

---

## 3단계 — 펄스 에너지 · 실드 · 충전 구역 A/B/C ✅ 완료 (v0.3.0-phase3)

**3단계 범위:** 에너지·실드 시스템(서버 권위) · 충전 구역 A/B/C 실제 파트와 판정 · 점유 표시 · HUD · 실드 3D 시각 효과 · 요청 검증·정리.
(무기 발사·전투, 상점/꾸미기, 매치메이킹, DataStore 실연동은 이번 단계에 포함하지 않음)

### 한 일

| 영역 | 결과 |
|---|---|
| 에너지·실드 설정 (`Config.Energy`) | 최대 **100** · 자동 회복 **10/s** (지연 **2.5초** 유지) · 대시 **25** · 실드 **40** · 실드 지속 **3.5초** · 재사용 대기 **2.5초**(실드 종료 시점부터) · 3D 구체 지름 **7 studs** · 투명도 **0.55**. 균형: 100으로 실드 2회(80)까지, 3회(120) 불가 |
| 충전 구역 3곳 (`Config.Maps.GRID.EnergyZones`) | **A 중앙 광장** `CenterPlaza` (0,0) 반지름 14 · 높이 10 · **+30/s** `#22D3EE` / **B 좌측 통로** `LeftLane` (−36,0) 반지름 8 · 높이 10 · **+20/s** `#A78BFA` / **C 우측 통로** `RightLane` (+36,0) 반지름 8 · 높이 10 · **+20/s** `#F59E0B`. 각 구역에 `Label`("A"/"B"/"C")·`Color` 추가, `validate()`가 매핑·좌표·회복량 검사 |
| 실드 서버 로직 (`EnergyService`) | `requestShield`: 토큰 버킷(20/s) → 캐릭터·생존 → 중복 `ALREADY_SHIELDED` → 재사용 대기 `ON_COOLDOWN` → 에너지 40 `NOT_ENOUGH_ENERGY` → 40 차감 + 활성(`ShieldExpiresAt = t+3.5`, `ShieldCooldownUntil = 만료+2.5`) + 알림. Heartbeat `update`가 만료 시 자동 종료 + 알림 + 시각 리스너(false) |
| 공격 차단 판정 (`CombatService.validateHit`) | `EnergyService.tryBlockHit(target)`가 활성 중이면 `(true, 0, SHIELD_BLOCKED, true)` — 피해 0 · `blocked = true`, 만료 후엔 원래 피해량(BLASTER 25 · CHARGER 60). `isShieldActive`·`getShieldRemaining`·`getShieldCooldownRemaining`·`canActivateShield`·`deactivateShield` 추가 |
| 실드 중 이동 | 이동·달리기·점프·대시 코드는 변경 없음(실드가 이동 속도를 0으로 만들지 않음). 단위 테스트로 실드 중 달리기 22 · 대시 승인(60→35) 확인 |
| 3D 실드 구체 (`ShieldVisualService`, 신규) | 서버가 실드 발동 시 `HumanoidRootPart`에 반투명 구형 파트 `PulseShieldSphere`(Ball · **ForceField** · 투명 0.55 · 지름 7 · `CanCollide=false` · `Massless=true` · `CastShadow=false`) + `WeldConstraint PulseShieldWeld`(Part0=Root, Part1=구체). 색상은 플레이어 `Pulse_PulseColor` 속성(기본 `#22D3EE`). 만료·사망·캐릭터 제거·부활·퇴장 시 `Destroy()` |
| 충전 구역 파트 (`MapService.buildEnergyZones`) | `Workspace.PulseEnergyZones` 폴더에 `EnergyZone_A/B/C` — 바닥 네온 원판(Cylinder 90° · 두께 0.2 · 지름 반지름×2 · `Anchored` · `CanCollide=false` · `CanTouch=false` · `CanQuery=false`) + `PointLight ZoneGlow` + `BillboardGui ZoneLabel`("A · 충전 +30/s"). 속성 `ZoneId`·`ZoneLabel`·`ZoneRegen`·`OccupiedCount`·`ZoneOccupied`, 태그 `Pulse_EnergyZone` |
| 충전 구역 판정·회복 | Heartbeat가 **매치 상태와 무관하게** 매 프레임 `HumanoidRootPart.Position` → `MapService.findEnergyZone` → `EnergyService.setChargingZone` → `update(inZone, zone.RegenPerSecond)`. 구역 안이면 기본 10/s + 구역 회복(A 40/s · B·C 30/s), 최대 100 상한, **벗어나면 즉시 추가 회복 중단**. 플레이어별 독립 계산 |
| 점유 표시 | 0.25초 간격(퇴장 시 즉시) `recomputeZoneOccupancy` → `MapService.applyZoneOccupancy`: 바뀐 구역만 `OccupiedCount`·`ZoneOccupied`, 투명도 0.5↔0.15, 빛 밝기 0.4↔2.2, 라벨 `… · 사용 중 N명` — 서버가 바꿔 모든 클라이언트에 복제 |
| 요청 검증 (`ActionService`, 신규) | ActionRequest 형식 검사 → RequestState(속도 제한 예외) → 허용 Action → payload 허용 키 검사(에너지 조작 시도 거부) → 속도 제한 → Dash·Sprint·Shield 분배. Fire·SwitchWeapon → `NOT_IMPLEMENTED_PHASE_3`. Shield 응답에 shieldActive·shieldRemaining·shieldCooldownRemaining 포함 |
| 상태 동기화 (`PlayerStateChanged`) | `shieldRemaining` · `shieldCooldownRemaining` · `dashAvailable` · `shieldAvailable` · `chargingZoneId` · `chargingZoneName` · `chargingRate` · `zoneRegenPerSecond` · `isCharging` 추가 + 플레이어 `Pulse_*` 속성 |
| 퇴장 정리 | `onPlayerRemoving`: 캐릭터 이벤트 연결 Disconnect → 3D 구체 제거 → Movement/Energy remove(실드 리스너 false 포함) → `lastZoneLabel` 제거 → 즉시 점유 재계산 → 프로필 해제. `BindToClose`도 동일 + `resetZoneOccupancy` |
| PC·모바일 조작 (`InputController`) | PC **E 실드**. 모바일 점프 바로 위 **실드 버튼(72px)** + 어두운 오버레이·쿨다운 숫자·활성 강조 테두리(UIStroke)·에너지 <40 "부족". 공격 버튼 자리(대시 왼쪽)는 비워 둠. `requestShield()` · `setShieldStatus()` |
| HUD (`HudController`) | 에너지 수치·게이지(보간 유지), `대시: 가능/쿨다운 N.N초/부족`, **`실드: 가능/활성 N.N초/쿨다운 N.N초/부족`**, **실드 지속시간 게이지**(활성 중만), **`충전 중 (A +30/s)`**(구역 밖 숨김, 가득 차면 `충전 구역 A · 에너지 가득`), 키 안내에 E 추가 |
| 연출 (`EffectsController`) | `playShield(true/false)` 로컬 강조, `playShieldDenied(reason)` 붉은 깜빡임, `playShieldBlocked(position?)` 실드 색 소구 |
| 테스트 | 설정 정합성 **481항목**(+ project.json 4) · 이동·대시 **177항목** 그대로 통과 · **신규 `energy_shield_test.luau` 275항목**(12개 요구사항) · `luau-compile` 20파일(소스 17 + 테스트 3) · `luau-lsp analyze` 소스 17파일 진단 0 · `rojo build` 성공(25 인스턴스) · `PULSE-phase3.zip` |
| 아직 못 한 검증 | Roblox Studio 실실행, 3D 실드 구체의 실제 모습·WeldConstraint 추적·복제, 모바일 실드 버튼/HUD 배치 실기기, 충전 구역 원판·라벨·빛의 시각 확인, Heartbeat 배선 실측 (README 6장) |

### 3단계에서 일부러 하지 않은 것 (다음 단계)

- 무기 3종 발사·피해/처치 (`Fire`·`SwitchWeapon`은 4단계에서 구현 완료 — 아래 4단계 참고)
- GRID 3D 맵 본구현(중앙 광장·좌우 통로·2층·계단·엄폐물)과 매치 시작 UI/대기열 — 5단계
- 데이터 저장 실연동·꾸미기·상점 — 6단계
- 매치메이킹, 사운드, 최적화 — 7단계

---

## 4단계 — 무기 3종 · 서버 전투 · 실드 연동 · 점수 ✅ 완료 (v0.4.0-phase4)

**4단계 범위:** 무기 3종(BLASTER·RAPID·CHARGER)의 서버 권위 발사 판정, CHARGER 서버 충전, 실드 연동(공격자/방어자 피드백), 처치·사망·점수·연속 처치·경기 종료 통계, 킬 피드, 공격/무기 전환 버튼·HUD·발사 연출.
(상점·스킨·랭크·매치메이킹·DataStore 실연동은 포함하지 않음)

### 한 일

| 영역 | 결과 |
|---|---|
| 버전·설정 | `Config.Version 0.4.0-phase4` · `Phase 4` · `Constants.Version` 동기화. 무기 3종에 `MinDamage`·`CooldownSeconds`·`ChargeCurveExponent`·`ChargeMoveMultiplier`·`TracerColor/Width/Lifetime` 추가(현금·코인 강화 필드 없음, 전원 동일 성능), `Config.Combat`(확산·명중 반경 2.4 studs·충전 단계 25%/50%/100%·무기 교체 대기 0.2초), `Config.Scoring.KillScore 100`, `Config.UI` 공격 버튼 색·충전 게이지(240×8)·처치/방어/점수/히트마커 색·무기 칩(78×30) 추가. `validate()`가 무기 밸런스(연사율·피해량·사거리 순서, DPS 2배 이하, CHARGER 최소/최대 피해)·전투 규칙·PC 키 충돌(마우스 좌클릭·1/2/3 포함)까지 검증 |
| BLASTER (균형형) | 사거리 **120** · 연사 **2.5/s**(쿨다운 **0.4s**) · 피해 **25** · 에너지 **5** · 확산 0.8° · 발사 빔 `#22D3EE` |
| RAPID (연속 공격형) | 사거리 **55** · 연사 **10/s**(쿨다운 **0.1s**) · 피해 **8** · 에너지 **3** · 결정적 확산 3.5° · 빔 `#F59E0B` |
| CHARGER (충전형) | 사거리 **200** · 연사 **0.8/s**(쿨다운 **1.25s**) · 에너지 **15** · 충전 **1.2s** · 최소 피해 **20** → 풀 충전 **60**(제곱 곡선: 25%→22.5 · 50%→30 · 100%→60) · 충전 중 이동 배율 **0.8** · 빔 `#A78BFA` |
| 서버 전투 판정 (`CombatService`) | `requestFire`: 토큰 버킷 → 캐릭터·생존 → 매치 진행 → 무기별 쿨다운(무기별로 기억해 교체 우회 불가) → 방향 검증(NaN/Inf/0/과대 거부·단위 벡터 정규화) → 에너지 확인·차감 → 서버 충전 비율 → 결정적 확산 → 벡터 레이캐스트(캐릭터 제외·`RespectCanCollide`) → 대상 탐색(조준선 2.4 studs 이내 가장 가까운 다른 생존 플레이어) → `validateHit` → `Humanoid:TakeDamage` → 처치·점수 기록 → `CombatFeedback` |
| CHARGER 서버 충전 | `ChargeStart`에서 서버가 `ChargeStartedAt`을 기록 + `MovementService.setMoveSpeedMultiplier(0.8)`(걷기 16→12.8, 달리기 22→17.6). `Fire` 시 `(now − ChargeStartedAt) / 1.2`를 0~1로 클램프해 피해량·단계(0~3)를 계산. 충전 중 재요청은 시작 시각 유지, 무기 교체·취소·대시·사망·퇴장 시 정리 + 속도 원복 |
| 무기 교체 (`SwitchWeapon`) | `BLASTER`/`RAPID`/`CHARGER`만 허용(그 외 `INVALID_WEAPON`), 교체 대기 0.2초, 충전 정리, 무기별 쿨다운 유지 |
| 요청 검증 (`ActionService`) | `Fire` payload 허용 키는 `direction` 하나 — `damage`·`hitPlayer`·`charge`·`energy` 등 조작 필드는 즉시 `INVALID_PAYLOAD`(에너지·상태 변화 없음). `ChargeStart`/`ChargeCancel`은 빈 payload, `SwitchWeapon`은 `weaponId`만. `ChargeStart`/`ChargeCancel` Action 추가(총 8종) |
| 실드 연동 | 대상 실드 활성 중 → 피해 0 · `blocked = true` · `SHIELD_BLOCKED`, `ScoreService.recordShieldBlock`. **공격자**에게 `ShieldBlocked(role="attacker", "실드에 막힘!")`, **방어자**에게 `ShieldBlocked(role="defender", "공격 방어!")` 피드백. 실드 종료 후에는 정상 피해(25 등) |
| 처치·점수 (`ScoreService`, 신규) | 플레이어별 `kills`·`deaths`·`score`(처치 100)·`streak`·`maxStreak`·`damageDealt`·`shotsFired`·`shotsHit`·`shieldBlocks`. `recordKill`은 `IsDead`로 **1회만** 기록(중복 처치 방지), 자해·자살은 처치/점수/연속 미지급. 킬 피드(`KillFeed` RemoteEvent FireAllClients) + `Eliminated` 방송. 경기 종료(`MatchService` Ended) 시 `snapshotSummary()` → `getLastSummary()` / `MatchService.getSummary()` |
| 상태 동기화 | `PlayerStateChanged`에 `weaponId`·`charging`·`chargeRatio`·`chargeStage`·`attackState`·`attackCooldownRemaining`·`kills`·`deaths`·`score`·`streak`·`maxStreak` 추가. 플레이어 속성 `Pulse_Charging`·`Pulse_Kills`·`Pulse_Deaths`·`Pulse_Score`·`Pulse_Streak` |
| PC·모바일 조작 (`InputController`) | PC: 마우스 좌클릭(누르기=발사 시작, BLASTER 1발·RAPID 누르는 동안 0.1초마다 연속·CHARGER 충전 후 떼면 발사), `1`/`2`/`3` 무기 교체. 모바일: 대시 왼쪽에 **공격 버튼(72px, `#EF4444`)** + 오른쪽 위 **무기 칩 3개**(현재 무기 강조). 공격 방향은 카메라 3D 방향 |
| HUD (`HudController`) | `무기: 차저 (고위력 저격형) · 충전 중 62%` 형태의 무기+공격 상태, CHARGER 충전 게이지(퍼센트·단계·완충 강조), `처치 N · 사망 N · 점수 N · 연속 N`, 킬 피드 3줄 자동 페이드, 알림 문구(실드에 막힘!/공격 방어!/피격!), 히트마커(명중/처치!). 새 라벨은 `TextScaled`로 모바일 잘림 방지 |
| 연출 (`EffectsController`) | `playShot`(무기별 색·굵기 빔 + 총구 섬광), `playHit`(피해량 비례 스파크), `playElimination`(펄스 색 폭발), `playShieldBlocked` 실제 호출. 외부 에셋 ID 없음. `shakeCamera`는 보류 |
| 퇴장 정리 | `onPlayerRemoving`: ShieldVisual detach → `CombatService.remove`(충전·쿨다운·토큰 정리 + 이동 배율 원복) → `MovementService.remove` → `EnergyService.remove` → `ScoreService.remove`(최종 기록 스냅샷 유지) |
| 테스트 | 설정 정합성 **556항목**(+ project.json 4) · 이동·대시 **177항목** · 에너지·실드 **277항목** · **신규 `combat_weapons_test.luau` 279항목**(13개 요구사항) — 합계 **1,289 통과 / 0 실패** · `luau-compile` 전체 `.luau` 통과 · `luau-lsp analyze` strict 진단 0건 · `rojo build` 성공 · `PULSE-phase4.zip` |
| 아직 못 한 검증 | Roblox Studio 실실행(4단계 로그·HUD·킬 피드·발사 연출·모바일 버튼 배치), 실제 다중 클라이언트에서의 전투 감각·밸런스 실측 (README 6장) |

### 4단계에서 일부러 하지 않은 것 (다음 단계)

- GRID 3D 맵 본구현(중앙 광장·좌우 통로·2층·계단·엄폐물)과 매치 시작 UI/대기열·팀 배정 — 5단계
- 데이터 저장 실연동·꾸미기·상점 — 6단계
- 매치메이킹, 사운드, 최적화 — 7단계
- 카메라 흔들림(`shakeCamera`), 투사체 비행 연출(현재는 히트스캔 + 서버 레이캐스트)

---

## 5단계 — GRID 3D 맵 · 게임 모드 4종 · 매치 시스템 · 로비/결과 UI ✅ 완료 (v0.5.0-phase5)

**5단계 범위:** GRID 3D 경기장, 게임 모드 4종(FFA·1대1·2대2·연습장)과 목표 점수 15·시간 3분·리스폰 3초(연습장 1초), 매치 8단계 상태 머신, 팀 배정·팀킬 방지, 리스폰 위치 선택, 승패/무승부 판정, 로비/경기 HUD/결과 UI, 로비 요청 보안 검증, 자동 테스트 16항목 + 맵 + 보안.
(상점·스킨·랭크·공개 매치메이킹·DataStore 실연동은 제외)

### 한 일

| 영역 | 결과 |
|---|---|
| 버전·설정 | `Config.Version 0.5.0-phase5` · `Phase 5` · `Constants.Version` 동기화. `Config.Modes`: FFA(2~8) · Duel(2 · 2팀×1) · Duo(4 · 2팀×2) · Practice(1), 경쟁 3모드 **ScoreLimit 15 · TimeLimitSeconds 180 · KillPoints 1 · RespawnSeconds 3**, Practice **0/0/0/1초**. `Config.Match = { CountdownSeconds 3, ResultDisplaySeconds 10, RespawnMinEnemyDistance 24, SpawnMarkerSize 4, SpawnMarkerHeight 0.2, MaxMapParts 160 }`. `Config.Map = GRID` · `MapPartRoles` · `MapMaterials`. UI: MatchInfo 240×20 · CountdownTextSize 64 · 로비/결과 색 · WeaponChipWidth 72 |
| GRID 3D 맵 (`MapService.buildGridMap`) | `Config.Maps.GRID` (Size 160×112×32 · FloorColor `#1E293B` · FloorThickness 2 · SecondFloorHeight 14 · **Parts 42개** · EnergyZones A/B/C · SpawnPoints 8) → `Workspace.PulseGridMap`. 바닥(160×2×112 · 윗면 0) · **경계벽 4**(높이 26 — 2층에서도 이탈 불가) · **2층 전망대 2**(남북 · 윗면 14 · 88×16) · **램프 4**(폭 8 · 경사 30.26° · X ±28) · **난간 10** · **엄폐물 18**(광장 커버 4 · 기둥 6 · 통로 배리어 4 · 측면 크레이트 4) · 네온 스트립 4(CanCollide/CanQuery false) + 스폰 원판 8(시각 전용). 모든 파트 Anchored · Collide(장식 제외) → 기존 `RespectCanCollide` 레이캐스트가 벽·엄폐물을 정확히 막음. 속성 `Pulse_MapPartRole` · 태그 `Pulse_MapPart`·`Pulse_Boundary/Cover/SecondFloor/Ramp/Railing/Pillar/Barrier`·`Pulse_SpawnPoint` |
| 스폰 8곳 | 반대편끼리 먼 순서로 재배치: (−64,−40) · (64,40) · (64,−40) · (−64,40) · (0,−32) · (0,32) · (−64,0) · (64,0) · 지상 Y=4 · 중앙 광장 제외. 2명이면 가장 먼 두 곳(1·2번) 배정 |
| 게임 모드·승리 조건 | 개인전(FFA) · 1대1(DUEL) · 2대2(TEAM2V2 = Duo) · 연습장(PRACTICE). 경쟁 3모드: **목표 점수 15점 선도달 즉시 승리(ScoreLimit) · 180초 시간 종료 시 점수 높은 쪽 승리(TimeUp) · 동점 무승부**. 매치 점수 = 처치 × KillPoints(1) · 팀전은 팀 합산. 연습장은 시간·점수 판정 없음·전적 미기록 |
| 매치 상태 8단계 (`MatchService`) | `Idle`(대기) → `Waiting`(로비 대기·인원 확인) → `Starting`(경기 준비: 팀 배정·스폰 지정·상태/무기/에너지 초기화·이동 고정) → `Countdown`(3초 카운트다운·이동 고정) → `InProgress` → `Ended`(최종 점수·승패 결정) → `Result`(결과 표시 10초·자동/버튼 로비 복귀) → `Returning`(로비 복귀·다음 경기 인원만 유지·이전 상태 초기화). 인원 부족 시 자동 시작 안 함(Waiting 유지), 인원 충족 시 서버가 자동으로 카운트다운 시작. `tick(dt)`가 카운트다운·경기 시간·리스폰·결과 타이머·1초 단위 알림 처리 |
| 팀 배정·팀킬 방지 | 2대2 참가 순서대로 TeamA/TeamB 번갈아 자동 **정확히 2:2**(1대1 A/B). `areTeammates`·`isFriendlyFireBlocked`(팀전·FriendlyFire=false). `CombatService.findTarget` 아군 제외 · 사선에 아군이 먼저 걸리면 `requestFire`가 `FRIENDLY_FIRE`로 **요청 자체 거부**(에너지 미소모·발사/쿨다운 없음·피해 0) · `validateHit` 아군 차단. 개인전·연습장 미적용. 리스폰 후 팀 유지, 진행 중 같은 UserId 재접속 시 팀·점수·스폰 복구 |
| 리스폰 시스템 | 처치 → 모드 `RespawnSeconds`(3초 · 연습장 1초) 후 자동 리스폰. `chooseRespawnSpawn`이 적(상대 팀·개인전 전원) 위치까지 가장 먼 스폰 선택(목표 24 studs 이상 · 동점 시 낮은 번호 · 적 정보 없으면 UserId 배분). 리스폰 시 에너지 100·실드 해제·무기 충전/쿨다운 정리·사망 표시 해제(점수·처치 기록 유지). 경기 종료 시 리스폰 예약 제거 |
| 로비·결과 UI (`LobbyController`·`ResultController`·`HudController`) | **로비** 760×380: 모드 버튼 4(361×58) · 선택 모드 설명 · 대기 인원/최소·최대 · 카운트다운 · PLAY(250×56) · 연습장 입장(230×56) · 참여 취소(232×56) · 피드백. **HUD**: 왼쪽 위 매치 정보 줄(모드 · 남은 시간 · `점수 N / 15 · N위` / `우리 팀 N : M 상대 팀`) · 카운트다운 큰 숫자(64px) — 4단계 HUD 항목 유지. **결과** 760×392: 승리!/패배/무승부(+연습 완료·경기 중단) · 최종 점수 · 경기 시간 · 점수표 8행(이름·팀·처치·사망·연속 처치(최고)·점수·내 행 강조) · 로비 복귀(210×54) · 다음 경기(210×54) |
| 로비 보안 (`LobbyService`·`ActionService`) | `LobbyRequest` RemoteFunction(요청: SelectMode/Play/Leave/ReturnToLobby/NextMatch)을 `LobbyService.handle`이 검증: 요청 표 키(action·payload·clientTime만) · action 허용 목록 · action별 payload 허용 키(modeId만) · 요청 표/payload의 team·score·kills·teamId 등 즉시 `INVALID_PAYLOAD` · `clientTime` NaN/Inf 거부 · 모드 문자열+`Config.Modes` 화이트리스트(`INVALID_MODE`) · 단계 위반(MatchFull·AlreadyRunning·NotInLobby). `ActionService.setParticipantChecker`로 경기 진행 중 참가자만 행동 허용(관전자 `NOT_IN_MATCH`). 종료 후 공격·충전 `NOT_IN_MATCH`, 종료 훅이 진행 중 충전 취소·실드 해제·이동 고정 |
| 서버 부활·스폰 (init.server) | `Players.CharacterAutoLoads = false` — 입장·준비·리스폰·로비 복귀 때 서버가 `LoadCharacter` + `PivotTo`로 배정 스폰 이동. 훅 배선: prepare(상태·무기·에너지 초기화 + 고정) · respawn(재생성·초기화·선택 스폰) · matchStart(고정 해제) · matchEnded(충전 취소·실드 해제·고정) · lobby(부활·로비 스폰·고정 해제) · positionProvider(HumanoidRootPart.Position) · resultRecorder(`DataService.recordMatchResult` — ranked만) · onResult(`MatchResult` FireAllClients). `GetMatchState`/`GetPlayerState` RemoteFunction 구현 |
| 연속 매치 독립성 | `Starting` 알림 때 `ScoreService.resetForMatch()`(이전 처치/사망/점수/요약 제거) · `MatchService`가 `matchScore/kills/deaths/teams/assignedSpawns/respawns/disconnected/Result`를 경기 시작·로비 복귀 때 초기화. **다음 경기**를 누른 인원만 대기열 유지 후 인원 충족 시 새 카운트다운 |
| 연습장 전적 제외 | 연습장은 `result.ranked = false` · `reason = "Practice"` · 승자/무승부 없음 · 전적 기록 훅을 호출하지 않음(`DataService.recordMatchResult` 미호출 · 프로필 전적 0 유지). 일반 경기 승리/패배만 `MatchesPlayed·Wins·Kills·Deaths` 메모리 프로필 반영 |
| 테스트 | 설정 정합성 **860항목**(+ project.json 4) · 이동·대시 **177항목** · 에너지·실드 **277항목** · 4단계 전투 **281항목** · **신규 `match_grid_test.luau` 315항목**(필수 16항목 + GRID 구조 + 로비 보안) — 합계 **1,910 통과 / 0 실패** · `luau-compile` 전체 `.luau`(소스 21 + 테스트 5) 통과 · `luau-lsp analyze` strict 진단 0건 · `rojo build` 성공(`Pulse.rbxlx` 520,244 bytes) · `PULSE-phase5.zip` |
| 아직 못 한 검증 | Roblox Studio 실실행(로비/결과 UI 가로 배치·2클라이언트 매치 왕복·램프 경사 실제 보행·레이캐스트 정확도·CharacterAutoLoads=false 스폰 이동·카운트다운 이동 고정) — README 6장 |

### 5단계에서 일부러 하지 않은 것 (다음 단계)

- 상점·스킨·랭크·공개 매치메이킹 — 범위 밖
- DataStore 실연동(전적은 메모리 프로필만) · 외형 꾸미기 — 6단계
- 사운드·카메라 연출·투사체 비행 연출·최적화 — 7단계

---

## 6단계 — 저장 데이터와 꾸미기

**목표:** DataStore로 외형·펄스 색상·통계가 안전하게 저장되고, 캐릭터를 자유롭게 꾸밀 수 있습니다. (3단계에서 `Pulse_PulseColor` 속성으로 실드 구체 색에 반영한 구조를 그대로 확장)

### 할 일
1. `DataService.loadProfile`을 `loadFromStore` + `sanitize`에 연결, `releaseProfile`을 `saveToStore`에 연결
2. 자동 저장 루프(`Constants.DataStore.AutosaveIntervalSeconds`), `game:BindToClose`에서 일괄 저장
3. 세션 락/저장 실패 재시도/버전 마이그레이션(`SchemaVersion`)
4. 외형 꾸미기 UI: 의상·액세서리·펄스 색상 선택 (`Config.Appearance.Categories`, 능력치 영향 없음)
5. 통계 반영: `MatchesPlayed` · `Wins` · `Kills` · `Deaths` — 5단계에서 `DataService.recordMatchResult`로 **메모리 프로필**까지 반영(연습장·중단 제외). 6단계는 이를 DataStore에 저장·불러오기
6. (선택) 순위표(리더보드)

---

## 7단계 — 완성도 · 최적화 · 배포

- 사운드(발사·대시·실드·피격·UI), 배경 음악 토글(`ProfileData.Settings`)
- 실드 구체·충전 구역 원판의 페이드/펄스 연출 다듬기, 모바일 성능 최적화(파티클 수·해상도·그림자)
- 밸런스 점검: `tests/config_consistency_test.luau` · `tests/movement_dash_test.luau` · `tests/energy_shield_test.luau` · `tests/combat_weapons_test.luau` · `tests/match_grid_test.luau` 수치를 실제 플레이 데이터로 조정
- 보안 점검: 아키텍처 문서 5장 체크리스트 전체 재확인, 요청 속도 제한 실측
- Roblox 공개(비공개 → 공개) 전 심사용 설명·아이콘·썸네일 준비

---

## 단계별 공통 규칙 (매 단계 지킬 것)

1. **서버 권위**: 클라이언트는 의도만, 결과는 서버가 결정.
2. **수치는 `Config` 한곳에서**: 새 수치는 Config에 넣고 `Config.validate()`와 테스트에 반영.
3. **이름은 `Constants`에**: 새 Remote·태그·속성·오류 코드는 문자열을 직접 쓰지 않음.
4. **타입은 `Types`에**: 새 상태 구조는 `--!strict` 타입으로 정의.
5. **문서 갱신**: 구조가 바뀌면 `ARCHITECTURE.md`, 진행은 이 `ROADMAP.md`, 사용법은 `README.md` 갱신.
6. **검증 기록**: `luau-compile` · `luau-lsp analyze` · `rojo build` · 테스트 다섯 종을 실제로 돌리고 결과를 정직하게 기록.
