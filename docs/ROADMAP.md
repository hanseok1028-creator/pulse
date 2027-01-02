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
- DataStore 실연동(전적은 메모리 프로필만) · 외형 꾸미기 — 뒷단계
- 사운드·카메라 연출·투사체 비행 연출·최적화 — 6~7단계에서 정리

---

## 6단계 — 게임 완성도 · 플레이 경험 개선 ✅ 완료 (v0.6.0-phase6)

**6단계 범위:** 로비 디자인 개선(3D 전시 무대·펄스 링 PLAY), GRID 시각 개선(파트 예산 70개 유지), 캐릭터 절차적 모션·선택 애니메이션, 무기 3종 연출·충전 발광, 에너지·실드 연출, 사운드 시스템(Config.Sounds · 기본 빈 SoundId), HUD/로비/결과 UI 완성도, 멀티플레이 안정성(1대1·2대2 이탈 승리 · 멱등 종료 · 리스폰 토큰 · 동시 처치), 모바일 최적화·성능 측정, 6단계 자동 테스트 126항목.
(상점·스킨·랭크·DataStore 실연동·유료 상품·매치메이킹은 추가하지 않음)

### 한 일

| 영역 | 결과 |
|---|---|
| 버전·설정 | `Config.Version 0.6.0-phase6` · `Phase 6` · `Constants.Version` 동기화. `Config.Sounds` 17키(기본 전부 `SoundId = ""`), `Config.SoundSettings`, `Config.Animations` 11키(기본 빈 문자열 · `UseDefaultAnimate = true`), `Config.Effects`(파트 상한 40 · 풀 56 · 컷오프 240 · 대시 잔상 3 · `RapidCameraShake = false`), `Config.Lobby`(무대 중심 (0,5,-130) · 반지름 12 · 8자리 · 카메라 (-4,9.6,-116.5) → (-4,8.2,-130) · StageParts 13개), `Config.Match.MaxGridTotalParts = 70 · SpawnPadColors`, UI 폭 조정(KillFeedWidth 220 · StatusWidth 260 · MatchInfoWidth 228). `validate()`에 사운드·애니메이션·연출·로비·파트 예산·장식 Solid 검사 추가 |
| 로비 디자인 (`LobbyController` + `MapService.buildLobbyStage`) | GRID 밖 북쪽에 **3D 전시 무대**(발광 원판 24 · 네온 링 · 내부 원판 · 배경 패널 + 펄스 라인 3 · 조명 기둥 4 + 중심 조명 = 파트 13 + 앵커 1). 로비 상태(Idle/Waiting/Returning)일 때만 보이게 투명도·조명 토글, 캐릭터는 `MapService.getLobbySpawnPoint`(8자리)로 서버가 고정. 클라이언트는 로비일 때만 카메라를 Scriptable 환영 뷰로 전환. UI: 왼쪽 패널(348) — PULSE 로고(UIStroke) + 펄스 라인 장식(점 애니메이션) + 모드 2×2(150×50) + 설명 + **PLAY(190×58) 펄스 링 모션** + 연습장(114×58) + 참여 취소(312×42) / 오른쪽 열(164) — 대기 인원·**이름 목록(최대 8명 · 내 이름 강조 · 팀 표시)** · 카운트다운 · 모드 요약. 가운데는 3D 캐릭터가 보이는 투명 영역 |
| GRID 시각 개선 (`Config.Maps.GRID.Parts` · `MapService.buildGridMap`) | 구조·치수·콜리전·스폰·충전 구역·레이캐스트 판정 **변경 없음**. 구성 파트 42 → **58개**(구조 38 + 장식 20), 전체 파트 **70개**(+바닥 1 + 스폰 원판 8 + 충전 원판 3 = 예산 70 이내). 추가 장식은 전부 `Solid=false`(CanCollide·CanQuery·CastShadow 없음): 경계 에너지 배리어 패널 4(남·북 시안 · 서 보라 · 동 주황) · 중앙 광장 테두리 네온 4 + 중앙 엠블럼 2 · 2층 앞 가장자리 스트립 2 · 램프 입구 가이드 4(좌 보라·우 주황). 2층 바닥 색 구분(#1D4E73), 램프 Metal, 기둥 Metal #64748B, 크레이트 #155E75, 좌우 네온 스트립 좌 보라·우 주황. 스폰 원판은 `SpawnPadColors` 순환 + 빌보드 “S1…S8”. 충전 구역 라벨 UIStroke 통일(밝기·투명도 수치 유지) |
| 캐릭터 애니메이션 (`AnimationController` 신규) | 기본 Roblox `Animate` 유지(충돌 없음). `Humanoid.StateChanged`로 착지·점프·낙하를 감지해 절차적 연출(착지 먼지 링 · 점프/착지 콜백)로 연결. `Config.Animations`의 ID가 비어 있으면 건너뛰고(skippedEmpty), 값이 있으면 `Animator:LoadAnimation`을 pcall로 시도(실패해도 게임 계속). 캐릭터가 바뀌면(리스폰) 이전 연결·트랙 정리 후 재연결 |
| 무기·충전 연출 (`EffectsController`) | **파트 풀**(빔·구·링·잔상 재사용 · 활성 40 · 총량 56 · 한도 초과 시 생략) · **먼 거리 컷오프 240 studs**. BLASTER 빔·총구 섬광, RAPID 짧고 가는 연속 빔(카메라 흔들림 없음), CHARGER 강한 빔 + 총구 링·코어 + **`setChargeVisual`(비율 0~1 크기 0.35→1.4 · 색 게이지→완충 색 · 완충 반짝임)**, 취소·발사 시 즉시 제거. 히트 스파크(피해 40 이상은 링 추가)·제거 폭발+링. 모두 서버 판정 피드백 이후에만 표시 |
| 에너지·실드 연출 | 에너지 게이지 lerp + 구역 충전 중 맥동(값 변경 시에만 UI 갱신). 대시 Highlight + Trail(캐릭터당 1개 재사용) + 잔상 파트 3. 실드 서버 구체(ForceField) + **테두리 링 파트 추가**(`PulseShieldRing` · WeldConstraint), 발동 확장 링 · 종료 축소/페이드 링 · 차단 파문(구 + 링). 피격 화면 플래시(전용 ScreenGui 1개 재사용) · 착지 먼지 링 · 리스폰 링 · 충전 구역 발밑 펄스 링 |
| 사운드 (`SoundService` 신규 · `Config.Sounds`) | 2D 사운드 · SoundGroup(효과음/음악) · 항목별 **Cooldown + 인스턴스 풀(최대 2)**로 겹침 방지 · 볼륨 0~1 클램프(Master/Sfx/Music) · 빈 SoundId는 인스턴스도 만들지 않고 건너뜀. 이벤트 연결: 로비 BGM · 버튼 클릭 · 카운트다운(숫자마다) · 경기 시작 · 무기별 발사음(`Fire_<무기>` · 승인된 발사에만) · 명중 · 대시 · 실드 발동 · 실드 차단 · 처치 · 완충 · 리스폰 · 결과(승리/패배/무승부·연습: MatchEnd) |
| HUD·UI 완성도 | **HUD 중복 생성 방지**(기존 HUD 재사용 가드 + 잔여 `PulseHud` 정리 · ResetOnSpawn=false). 모바일 겹침 방지 폭 조정(킬 피드 220 · 상태 260 · 매치 정보 228 · 알림 420). 모바일 대시/실드 라벨 TextScaled. 결과 화면 제목 UIStroke · 상대 이탈 문구 · 버튼 클릭음 · 로비 개편(위 항목). `InputController` 터치 버튼 유지 |
| 멀티플레이 안정성 (`MatchService`·`CombatService`·`ScoreService`·`init.server`·`ActionService`) | **1대1·2대2 이탈 규칙(6단계 신규)**: Starting/Countdown/InProgress 중 이탈 → 이탈자 제거 · 1대1은 남은 플레이어(팀) 승리 · 2대2는 남은 팀 승리(남은 사람이 1명이어도) · `reason = "OpponentLeft"` · ranked · 남은 참가자 전적 1회 · 이탈자 전적 없음. 개인전·연습장 인원 미달 중단(NotEnoughPlayers)과 Waiting 대기 규칙 유지. **멱등 endMatch**(재호출 NotRunning · 결과 알림 1회 · 전적 1회 가드). **리스폰 토큰**(중복 예약 거부 · 종료/퇴장 시 취소 · 오래된 예약 무시). 동시 처치 순차 원자 처리(사망자 요청 DEAD). 로비·카운트다운·결과에서 참가자 외 전투 입력 차단(`ActionService.setParticipantChecker` InProgress 전용). `init.server`: 매치 스냅샷 변경분만 전송 · 플레이어 상태 변경분만 전송 · 퇴장 시 연결·기록 정리 |
| 모바일 최적화 · 성능 측정 | 이펙트 풀·활성 상한·컷오프·파티클 0 · HUD 값 변경 시에만 갱신 · 매치/상태 알림 변경분만 전송 · 서버 전투 틱 인스턴스 생성 0개. `run_polish_test.py` 실측: 8명 1판 503틱 6.4 ms(틱당 12.7 µs) · 벤치 11판 3,464틱 47.6 ms(틱당 13.7 µs) · 서버 파트 생성 0개 · 상태 알림 1,929회 |
| 테스트 | 설정 정합성 **1,065항목**(6단계 99항목 추가) · 이동·대시 177 · 에너지·실드 277 · 4단계 전투 281 · 5단계 매치 319(6단계 이탈 규칙 반영 갱신) · **신규 `polish_stability_test.luau` 126항목** — 합계 **2,245 통과 / 0 실패** · `luau-compile` 소스 24 + 테스트 6 통과 · `luau-lsp analyze` strict 진단 0건 · `rojo build` 재생성 · `PULSE-phase6.zip` |
| 아직 못 한 검증 | Roblox Studio 실실행(로비 3D 무대·카메라·사운드 실제 재생·애니메이션 ID 연결·이펙트 풀 체감·모바일 실기기) — README 6장 |

### 6단계에서 일부러 하지 않은 것

- 상점·스킨·랭크·DataStore 실연동·유료 상품·공개 매치메이킹 — 범위 밖(추가 금지)
- 외부 음원·애니메이션 에셋 ID 지어내기 — 전부 기본 빈 값(권한 확인된 ID를 Config에 넣으면 즉시 동작)
- 카메라 흔들림 — RAPID 연사 포함 넣지 않음(`Config.Effects.RapidCameraShake = false`)

---

## 7단계 — 저장 데이터와 꾸미기 (계획)

**목표:** DataStore로 외형·펄스 색상·통계가 안전하게 저장되고, 캐릭터를 자유롭게 꾸밀 수 있습니다. (3단계에서 `Pulse_PulseColor` 속성으로 실드 구체 색에 반영한 구조를 그대로 확장)

### 할 일
1. `DataService.loadProfile`을 `loadFromStore` + `sanitize`에 연결, `releaseProfile`을 `saveToStore`에 연결
2. 자동 저장 루프(`Constants.DataStore.AutosaveIntervalSeconds`), `game:BindToClose`에서 일괄 저장
3. 세션 락/저장 실패 재시도/버전 마이그레이션(`SchemaVersion`)
4. 외형 꾸미기 UI: 의상·액세서리·펄스 색상 선택 (`Config.Appearance.Categories`, 능력치 영향 없음)
5. 통계 저장: `MatchesPlayed` · `Wins` · `Kills` · `Deaths`(5단계에서 메모리 프로필까지 반영 · 6단계에서 사운드 설정 키 유지)
6. (선택) 순위표(리더보드)

---

## 6단계 수정 — 플레이 피드백 5가지 (v0.6.1-phase6) ✅ 완료

한석님이 Roblox Studio에서 6단계를 직접 플레이해 보고 짚은 문제만 고친 패치입니다. 7단계 기능은 건드리지 않았습니다.

| 항목 | 원인 → 수정 |
|---|---|
| 1. 로비 자유 이동 | 클라이언트가 로비에서 `InputController.setEnabled(false)`·터치 숨김으로 모바일 이동을 막고, `LobbyController`의 `Scriptable` 고정 카메라 때문에 PC도 이동이 보이지 않았습니다 → `Config.getPhaseUiPolicy`로 로비에서 이동만 허용(`setEnabled(true)`·`setCombatEnabled(false)`·`setLobbyLayout(true)`), 로비 무대에 데크(40×36, 윗면 Y=5)와 경계 가드 4면(높이 10) 추가, 서버 Heartbeat 낙하 복구, 모바일 조이스틱·점프를 로비 패널 사이 가운데 아래로 배치. 로비 이동은 매치를 시작하지 않고 전투 요청은 서버가 계속 `NOT_IN_MATCH`로 차단 |
| 2. 매치 시작 카메라 | 로비 `Scriptable` 고정 CFrame + 로비 이탈 시 `CameraType`만 복원하고 `CameraSubject`/캐릭터 재연결이 없었고 `CharacterAutoLoads=false` 환경의 `LoadCharacter` 때 재연결 코드가 없었습니다 → `CameraController`(신규)가 항상 `Custom`·`CameraSubject = Humanoid`, `CharacterAdded`마다 재연결, 단계 전환마다 `ensureFollow()`. 로비 고정 카메라 제거 |
| 3. PULSE 에너지 HUD 위치 | 상단 중앙 고정(`AnchorPoint (0.5,0)`) → `AnchorPoint (0.5,1)` 하단 중앙, `Config.computeEnergyHudLayout`이 화면·배율·터치 버튼 사이 안전 폭 계산(800×420 폭 272, 390×844 세로는 버튼 줄 위로), `StatusLabel`은 위쪽 중앙으로 이동 |
| 4. 이동 상태 문구 | `MovementLabel`·`setMovementState`·`이동: 걷기/달리기/대시/공중` 삭제(기능·속도는 유지) |
| 5. 조작법 안내 | `KeyHintLabel`(PC 키 안내)·`대시: 가능 (Q / 대시 버튼)`·`실드: 가능 (E / 실드 버튼)`의 키 안내 괄호·로비 `HintLabel`/`LobbyHint` 삭제. 상태 표시·모드 설명·버튼 라벨은 유지 |

- 테스트: `tests/fix_verify_test.luau` + `run_fix_verify_test.py` **102항목** 신규, 기존 6개 실행기 2,245항목 유지(버전 기대값만 0.6.1-phase6으로 조정) = **2,347항목 통과**.
- 검증: `luau-compile` 오류 0 · `luau-lsp analyze` strict 진단 0 · `rojo build` → `Pulse.rbxlx` 643,754 bytes · `PULSE-phase6.zip` 재생성(같은 이름) · 로컬 커밋 `fix: phase 6 lobby movement, camera and HUD fixes`.
- Studio 미검증: 실제 `CameraType`/`CameraSubject` 동작·로비에서 WASD/조이스틱 감각·가드 충돌·HUD 실제 렌더링 크기(가상 좌표 검증만 수행).

---

## 6단계 수정 2차 — 로비 광장형 허브 리디자인 (v0.6.2-phase6) ✅ 완료

한석님이 참고 사진("로비를 이런 느낌으로 만들어줘" — 밝은 주간 광장형 허브)을 주고, 그 분위기를 **PULSE 오리지널 디자인**으로 재해석해 로비를 전면 재설계했습니다.

| 항목 | 내용 |
|---|---|
| 3D 광장 (`Config.Lobby` · `MapService.buildLobbyStage`) | GRID 북쪽 밖 96×70 광장(윗면 Y=0) — 바닥·타일 4·계단 플랫폼 3·석재 게이트 4+PULSE 간판·포탈 4종(아치 12·발광 4·발판 4·안내판 4)·나무 6(18)·크레이트 7·원경 6·현황판 2·화단 턱 4·투명 가드 4·장식 5 = **84파트**(80~110 예산). 단단한 파트 12개(Floor·Step·Guard·Curb)만 CanCollide, 나머지 72개는 CanCollide/CanQuery/CanTouch=false · CastShadow=false |
| 포탈 4종 | 왼쪽 파랑 FFA(#38BDF8) · 가운데 계단 위 보라 Duel(#A78BFA) · 오른쪽 초록 Duo(#34D399) · 오른쪽 앞 주황 Practice(#F59E0B) — SurfaceGui 안내판(모드명 + 짧은 설명) |
| 포탈 진입 = 모드 선택만 | `Config.findLobbyPortal` + `LobbyController.pollPortal` 0.2초 간격 · SelectMode 1건 · 1초 쿨다운 · **매치 자동 시작 금지** — 참가는 `▶ 게임 시작` 버튼만 · 선택 강조 `MapService.setLobbyPortalSelected` |
| 3D 현황판 | 다크 슬레이트 프레임 + 노란 헤더 `♛ 대기 현황` — 대기 인원·이름·팀 색 + 세션 기록 상위 최대 5명(없으면 `경기 기록 없음`). `DataService.buildSessionRecords` → `MatchState.SessionRecords` (실제 메모리 프로필만) |
| UI 오버레이 | 왼쪽 슬림 아이콘 열(연습장·전적·사운드) · 좌하단 상태 카드 · 우하단 `▶ 게임 시작`/`참여 취소` · 전적 팝업(승·패·처치·사망 · 닫기) · 상단 가운데 큰 패널 없음 · 가짜 상점/보상/젬/랭킹 없음 · `Config.computeLobbyLayout`로 800×420·844×390·667×375·390×844·1280×720 겹침 0 · `SoundService.setMuted/toggleMuted` |
| 조명 전환 | `Config.Lighting` + `MapService.setLobbyLighting` — 로비 밝은 주간(Brightness 3·ClockTime 14·밝은 Ambient·Atmosphere) ↔ 매치 기존 아레나 조명(Brightness 2·0.35/0.39/0.47·Atmosphere 제거), 리스폰·복귀 포함 pcall 안전 |
| 유지 | v0.6.1 수정 100%(로비 WASD·조이스틱·점프 자유 이동, CameraController Custom·Humanoid 추적, 하단 중앙 에너지 HUD, 이동 상태·조작법 안내 없음) |

- 테스트: `tests/fix_verify_test.luau` **191항목**(+89: 광장 84파트·단단함 규칙·포탈 4종·포탈 선택 자동 시작 금지·가짜 상점/젬/랭킹 없음·세션 기록 현황판·음소거 토글·5종 화면 겹침 0·조명 전환·SurfaceGui 안내판) + 설정 정합성 **1,074항목**(+9) + 나머지 5개 실행기 유지 = **2,445 통과 / 0 실패**.
- 검증: `luau-compile` 31파일 오류 0 · `luau-lsp analyze` strict 진단 0 · `rojo build` → `Pulse.rbxlx` **705,313 bytes** · `PULSE-phase6.zip` 재생성(46파일 · **약 556 KB**) · 로컬 커밋 `feat: phase 6.2 bright plaza hub lobby redesign`.
- Studio 미검증: 광장 실제 배치·조명 분위기, SurfaceGui가 향하는 면(+Z)과 글자 크기, 계단 오르기 감각, 실기기에서 포탈 진입·오버레이 터치 크기(가상 좌표로만 검증).

---

## 6단계 수정 3차 — 미래형 실내 3D 에너지 허브 로비 (v0.6.3-phase6) ✅ 완료

한석님이 밝은 야외 광장(v0.6.2) 대신 **RIVALS 방식의 자유 이동형 3D 멀티플레이 허브 로비**를 **PULSE만의 미래형 에너지 디자인**으로 원해(맵·UI 복제 금지) 로비를 실내 허브로 전면 재설계했습니다.

| 항목 | 내용 |
|---|---|
| 실내 허브 (`Config.Lobby` · `MapService.buildLobbyStage`) | GRID 북쪽 밖 104×84 다크 슬레이트 홀(천장 프레임 Y 28~30) — Floor 1 · Wall 4 · Tile 6 · Trim 8 · Pillar 4 · Ceiling 8 · LightRib 4 · CoreBase/CoreGlow/Core 2/CoreRing 2/Sign 2 · Portal 12·Glow 4·Pad 4·Sign 4 · Platform 1 · Stage 1·StageFrame 5 · Pedestal 3·PedestalGlow 3·Weapon 11·WeaponSign 3 · Board 3 · Decor 7 = **104파트**(95~120 · 상한 130). 단단한 파트 11개(Floor·Wall·CoreBase·Platform·Stage·Pedestal)만 CanCollide, 93개는 CanCollide/CanQuery/CanTouch=false · CastShadow=false |
| 중앙 에너지 코어 + PULSE 로고 | 원형 베이스·2중 발광 기둥·기울어진 네온 링 2(Cylinder Rotation 지원)·`CoreLight` PointLight · 코어 위 떠 있는 `PULSE` 로고 SurfaceGui |
| 4모드 독립 터미널 + 연습장 입구 | FFA #38BDF8 북서(−26,−200) · Duel #A78BFA 북쪽 중앙 단상(0,0.6,−204) · Duo #34D399 북동(26,−200) · Practice #F59E0B 동쪽 벽(42,−170) 아치 · 각 6파트(기둥2+상단보+발광 패널+발판+안내판) · 진입=SelectMode만(자동 시작 금지) · `setLobbyPortalSelected` 강조 |
| 전시 구역 (구매·스킨 없음) | 무기 3종 페데스탈(BLASTER 시안 3파트 · RAPID 블루-화이트 4 · CHARGER 보라-시안 4)+이름표 SurfaceGui · 캐릭터 전시 스포트라이트 스테이지(올라가 설 수 있는 원형 단+프레임+이름표) · 순수 시각 전시 |
| 바닥 에너지 라인 | 코어 → FFA·Duel·Duo·연습장·전시·스폰 6줄(Neon · 비충돌) + 스폰 링 |
| 로비 달리기 | `PhaseUiPolicy.SprintEnabled`(로비·InProgress true · 카운트다운/결과 false) · `ActionService.setLobbySprintChecker` — 로비에서 Sprint만 허용(16↔22), 대시·실드·발사·무기·충전은 `NOT_IN_MATCH` · PC Shift 유지 + 모바일 달리기 토글 버튼(`computeSprintButtonRect`) |
| 로비 UI | 파랑/청록 네온 테두리 다크 글래스 · 상단 왼쪽 PULSE 로고 배지 · 상태 카드(모드 색 `개인전 · FFA`+설명 · `대기 중 N / M명` · `경기 시작까지 N초`) · 우하단 `PLAY` 시안→블루 그라데이션(참여 중 `참여 취소`) · 연습장·전적·사운드 아이콘 · 3D 현황판 유지 · 조작법/이동 상태 문구 0 · 가짜 상점/랭킹 0 |
| 실내 조명 | Brightness 2.2 · ClockTime 0 · Ambient {0.28,0.38,0.54} · OutdoorAmbient {0.22,0.32,0.48} · FogColor {0.05,0.12,0.22} · `PulseLobbyAtmosphere`(0.18) ↔ 매치 조명은 기존 유지 |
| 유지 | 카메라 Custom·Humanoid 추적(고정 카메라 없음)·리스폰 재연결 · 하단 중앙 에너지 HUD · 로비 자유 이동(조이스틱·점프·WASD) |

- 테스트: **2,534 통과 / 0 실패** — 설정 정합성 1,090(+project.json 4) · 이동·대시 177 · 에너지·실드 277 · 전투 281 · 매치 319 · 완성도 129(+3: 로비 Sprint 허용) · 수정 검증 261(+70: 실내 허브 104파트·코어/링/로고·터미널 4종·연습장 입구·무기 3종/캐릭터 전시·구매 문구 0·로비 달리기 클라/서버·5해상도+매치 달리기 버튼 겹침 0 · 버전 기대값 0.6.3-phase6 갱신).
- 검증: `luau-compile` 31파일 오류 0 · `luau-lsp analyze` strict 진단 0 · `rojo build` → `Pulse.rbxlx` **739,584 bytes** · `PULSE-phase6.zip` 재생성(46파일) · 로컬 커밋 `feat: phase 6.3 futuristic indoor 3D hub lobby`.
- Studio 미검증: 실내 조명·네온 밸런스, 코어 링 기울기·SurfaceGui가 향하는 면과 글자 크기, 단상(0.6)·페데스탈 충돌 감각, 실기기에서 달리기 토글·터치 크기(가상 좌표로만 검증).

---

## 6단계 수정 4차 — PULSE NEXUS 밝은 미래형 실내 아트리움 로비 (v0.6.4-phase6) ✅ 완료

한석님이 v0.6.3의 어두운 다크 슬레이트 실내 홀을 보고 **"아니 실제 맵이랑 다르게 만들어달라고 로비를"**이라고 짚었습니다. 원인은 명확했습니다 — 로비 팔레트(바닥 #1E293B · 벽 #0F172A · 파랑/청록 네온)와 직사각형 박스 실루엣이 GRID 전투 맵(바닥 #1E293B · 경계벽 #0F172A · 2층 #1D4E73 · 직사각형 160×112)과 사실상 같은 계열이었습니다. 그래서 v0.6.4에서 로비를 **GRID와 정반대 계열의 밝은 화이트·펄 원형 아트리움 "PULSE NEXUS"**로 재디자인했습니다(원래 요구 9개는 전부 유지).

| 항목 | 내용 |
|---|---|
| 형태(원형 아트리움) | 지름 116 원형 펄 바닥(`Hub_Floor` Cylinder · #E2E8F0 · `AtriumRadius 58`) + 12각 화이트 원주 외벽(`Hub_Wall_01..12` · 반지름 57.2 · 30° 간격 · 높이 28 · #F8FAFC) + 화이트 기둥 4(`Nexus_Pillar_*` · 반지름 42) — GRID 같은 4면 사각 박스가 아님 |
| 천장 | 하늘빛 유리 스카이라이트(`Nexus_Skylight` Cylinder Glass #BAE6FD Transparency 0.45 · 지름 112 · Y 29.4) + 화이트 구조 리브 6(`Nexus_Rib_*` 3×3 격자 · Y 28.6) + 벽면 네온 트림 4(`Nexus_Trim_*` #38BDF8/#22D3EE) |
| 팔레트(GRID 반대) | 건축물 화이트/펄(#F8FAFC · #E2E8F0 · Glass #BAE6FD) · 포인트 네온 #38BDF8/#22D3EE · 바닥 #E2E8F0. GRID 다크 네이비(#0F172A/#1E293B/#1D4E73)는 구조 파트에 미사용(`validate()` 검사) |
| 조명 | `Config.Lighting.Lobby`: Brightness **2.8** · ClockTime **12**(≠ 0) · Ambient **{0.62,0.70,0.80}** · OutdoorAmbient **{0.70,0.78,0.88}** · FogColor {0.72,0.86,0.96} · FogEnd 100000 · `PulseLobbyAtmosphere` Density **0.05**(맑고 옅게). 매치(GRID) 프리셋은 무변경 |
| 중앙 에너지 코어 + PULSE 로고 | 흰 원형 베이스(반지름 8 · 단단함) + `Core_GlowBase`(CoreLight PointLight **1개뿐** — Range 44 · Brightness 2.4) + 2중 발광 기둥 + 기울어진 홀로그램 링 2 + 흰 간판 `Sign_Pulse`(Surface="Pulse" · 글자 #0369A1 · 외곽선 #38BDF8) |
| 4모드 독립 홀로그램 키오스크 | 발판 반지름 38 · 키오스크 반지름 44(중심을 향함) — FFA #38BDF8(−38° · −23.395,−199.944 · 반경 4.0) · Duel #A78BFA(0° · 단상 윗면 0.5 위 (0,−208) · 반경 3.4) · Duo #34D399(+38° · 23.395,−199.944 · 반경 4.0) · Practice #F59E0B(90° 동쪽 (38,−170) · 반경 3.8 · 흰 기둥 2 + 상단보 + 발광 아치 게이트). 일반 터미널 = 흰 받침 + 네온 홀로그램 패널 + 흰 캡 + 흰 안내판. 진입=SelectMode만(자동 시작 금지) · 선택 강조는 네온 패널·발판 투명도(선택 0.12/0.08 ↔ 기본 0.52/0.34) |
| 전시 구역(구매·스킨 없음) | 무기 3종 = 흰 페데스탈(높이 1.2 · X=−44) + **투명 유리 진열 케이스**(`Case_*_Back`/`Case_*_Top` Glass #BAE6FD · 앞은 열림) + 조형물 11파트 + 흰 이름표(`WeaponSign_*` Rotation Y 90). 캐릭터 전시 = 흰 원형 스테이지(반지름 4) + 하늘빛 링 조명(`Stage_Halo`/`Stage_HaloCore`/`Stage_GlowRim`) + 흰 이름표 `Stage_Sign`("캐릭터 전시") |
| 바닥 인레이 · 안내 | 동심원 인레이 3겹(#7DD3FC · #38BDF8 · #22D3EE · 링 모양) + 코어 → 6방향 방사형 발광 스트립 6(`Decor_Spoke_*`) + 터미널 앞 V자 화살표 8막대(`Decor_Arrow_*`) + 남쪽 스폰 원판/림(중심 Z −144 · 반지름 8.6) |
| 3D 현황판 | 흰 프레임·받침(34.24, 6.4, −138.88 · Rotation Y −108 → 스폰을 바름) + 짙은 남색 화면 `LobbyBoard_Screen`(#0B1626 · Surface="Board") — 실제 세션 데이터 유지 |
| 3D 간판·이름표 색(`Config.UI`) | `LobbySignTextColor #0B1220` · `LobbySignSubTextColor #334155` · `LobbyLabelBackdropColor #F8FAFC` + 강조색 테두리 — 흰 바탕 위 짙은 글씨. 화면 UI 오버레이(다크 글래스 + 네온 테두리)는 유지 |
| 파트 예산 | 정확히 **114파트**(105~130 · `MaxLobbyStageParts 130`). 단단함 **23**(Floor 1 · Wall 12 · Pillar 4 · CoreBase · Platform · Stage · Pedestal 3) / 장식 **91**(CanCollide·CanQuery·CanTouch=false · CastShadow=false). PointLight 총 **1개** |
| 유지 | 로비 자유 이동(걷기 16↔22 · PC Shift · 모바일 달리기 토글) · 점프 · 조이스틱 · 전투 차단(`NOT_IN_MATCH`) · `CameraController` 추적·리스폰 재연결 · `LobbyController` 오버레이(로고·상태 카드·PLAY·전적·사운드) · 매치 HUD · 서버 권한 구조 · GRID 맵·GRID 조명 무변경 · `Workspace.PulseLobbyStage`/`Workspace.PulseGridMap` 별도 |

- 테스트: **2,573 통과 / 0 실패** — 설정 정합성 **1,104**(+project.json 4) · 이동·대시 177 · 에너지·실드 277 · 전투 281 · 매치 319 · 완성도 129 · 수정 검증 **282**(+21: PULSE NEXUS 114파트 · 원형/12각/스카이라이트 · GRID 네이비 미사용 · 밝은 낮 조명 · PointLight 1개 · Glass 케이스 · 흰 간판/이름표 색 · 스폰 원판 8자리).
- 검증: `luau-compile` 31파일 오류 0(26 KLOC → 826 KB 바이트코드) · `luau-lsp analyze` strict 진단 0 · `rojo build` → `Pulse.rbxlx` **751,759 bytes** · `PULSE-phase6.zip` 재생성(46파일 · 약 621,300 bytes · 약 607 KB) · 로컬 커밋 `feat: phase 6.4 bright PULSE NEXUS atrium lobby distinct from GRID`(원격 push는 메인 확인 후).
- Studio 미검증: 실제 아트리움 조명·유리 스카이라이트 투명도·밝은 바닥 반사 밸런스, 회전 파트(원주 외벽 12·키오스크·화살표·Stage_Halo 수직 원판)의 실제 방향과 겹침, Glass 진열 케이스 안 무기 가시성, SurfaceGui가 향하는 면(+Z)과 흰 바탕 글자 가독성, 실기기 터치·프레임.

---

## 8단계 — 배포 · 밸런스 · 실기기 검증 (계획)

- Roblox Studio · 모바일 실기기에서 6단계 연출·사운드·로비 무대 검증 후 수치 조정
- 밸런스 점검: 6개 테스트 실행기 수치를 실제 플레이 데이터로 조정
- 보안 점검: 아키텍처 문서 체크리스트 전체 재확인, 요청 속도 제한 실측
- Roblox 공개(비공개 → 공개) 전 심사용 설명·아이콘·썸네일 준비

---

## 단계별 공통 규칙 (매 단계 지킬 것)

1. **서버 권위**: 클라이언트는 의도만, 결과는 서버가 결정.
2. **수치는 `Config` 한곳에서**: 새 수치는 Config에 넣고 `Config.validate()`와 테스트에 반영.
3. **이름은 `Constants`에**: 새 Remote·태그·속성·오류 코드는 문자열을 직접 쓰지 않음.
4. **타입은 `Types`에**: 새 상태 구조는 `--!strict` 타입으로 정의.
5. **문서 갱신**: 구조가 바뀌면 `ARCHITECTURE.md`, 진행은 이 `ROADMAP.md`, 사용법은 `README.md` 갱신.
6. **검증 기록**: `luau-compile` · `luau-lsp analyze` · `rojo build` · 테스트 다섯 종을 실제로 돌리고 결과를 정직하게 기록.
