# PULSE 개발 로드맵

> 현재 상태: **2단계 완료 (v0.2.0-phase2 · 2027-01-02)**
> 1단계: 프로젝트 뼈대·설정·문서·환경 검증 → 2단계: **캐릭터 이동·달리기·점프·펄스 대시·모바일/PC 조작·2단계 테스트용 구역**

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

**이번 2단계 범위:** 캐릭터 이동·달리기·점프·펄스 대시·모바일/PC 조작·최소 테스트용 바닥/장애물까지.
(무기·전투·실드·매칭·GRID 전체 맵 본구현은 다음 단계로 미룸)

### 한 일

| 영역 | 결과 |
|---|---|
| 이동 설정 (`Config.Movement`) | `WalkSpeed 16` · `SprintSpeed 22` · `JumpPower 50` · `UseJumpPower true` · `AirControl 1.0`(참고값). `Config.Character`는 이 값을 가리키는 별칭, `default.project.json` StarterPlayer 값도 일치(테스트로 검증) |
| 대시 설정 (`Config.Dash`) | `Speed 70` · `Duration 0.2`(→14 studs) · `Cooldown 1.1` · `WallRayPadding 2.5` · `AllowAirDash true` · `RequestRateLimit 20`(전체 요청 상한과 동일) · `MaxDirectionMagnitude 2`. 에너지 소모는 `Config.Energy.DashCost 25`를 그대로 참조(중복 정의 없음) |
| 서버 권위 대시 (`MovementService`) | 요청 속도 제한(토큰 버킷) → 캐릭터·생존 → 중복 대시 → 쿨다운 → 공중 대시 허용 → 방향 검증·수평 단위 벡터 정규화 → 에너지 ≥25 확인 → 벽 레이캐스트 클램프(`DashBlocked`) → `EnergyService.spendDash`로 25 차감 + 상태 알림 → Heartbeat에서 `HumanoidRootPart.CFrame`을 Speed×dt만큼 서버 이동 |
| 대시 중 보호 | 대시 중 `Humanoid.WalkSpeed = 0`(입력 이동 차단), 그동안 들어온 Sprint 요청은 기록만 하고 종료 시 22/16으로 반영 |
| 달리기 (`Sprint`) | 요청 boolean 검증 후 서버가 `Humanoid.WalkSpeed` 16↔22 전환 |
| 자동 충전 루프 | `init.server.luau` Heartbeat에서 `EnergyService.update` 호출 — 대시로 25 소모 후 2.5초 지연 → 10/s 회복(지연 경계는 부분 회복), 정수 표시가 바뀔 때만 알림. 충전 구역 가산은 매치 진행 중에만 |
| RequestState 핸드셰이크 | 1단계 연결 확인 요청에 실제 에너지·이동 상태 스냅샷으로 응답 |
| PC 조작 (`InputController`) | WASD·Space는 Roblox 기본 그대로, Shift(좌/우) 달리기, Q 대시(이동 방향 → 카메라 방향), 창 포커스 잃으면 달리기 해제 |
| 모바일 조작 | 왼쪽 가상 조이스틱(드래그·아날로그·데드존·복귀), 오른쪽 점프(72px)·대시(72px) 버튼. 대시 버튼은 쿨다운 남은 초/에너지 부족("부족")·어두운 오버레이. `PlayerModule:GetControls():Disable()`로 기본 모바일 컨트롤과 겹침 방지. PC 화면에서는 모바일 UI 생성 안 함 |
| HUD (`HudController`) | 에너지 바 0~100 숫자·폭 부드럽게 보간, 이동 상태(걷기/달리기/대시/공중), 대시 상태(준비/쿨다운/에너지 부족), 무기·버전 문구, PC 키 안내, ViewportSize 반응형 UIScale(0.9~1.25) |
| 연출 (`EffectsController`) | 대시 시 펄스 색 Highlight + RootPart Trail 잔상(기본 인스턴스만, 외부 에셋 ID 없음), 실패 시 붉은 Highlight 깜빡임 |
| 2단계 테스트용 구역 (`MapService.buildTestZone`) | `Workspace.PulseTestZone`: 바닥 96×96, 벽 2, 엄폐물 2, 경계벽 4, SpawnLocation 1. `Config.TestZone` 데이터 기반 |
| 테스트 | 설정 정합성 395항목(+ project.json 4) · 이동·대시 로직 177항목(`run_movement_test.py`) · `luau-compile` 17파일 · `luau-lsp analyze` 소스 15파일 진단 0 · `rojo build` 성공 |
| 아직 못 한 검증 | Roblox Studio 실실행, 실기기 터치, 대시 CFrame 이동 물리 체감, 기본 Animate 달리기 애니메이션, 멀티플레이 동시 접속 (README 6장) |

### 2단계에서 일부러 하지 않은 것 (다음 단계)

- GRID 3D 맵 본구현(중앙 광장·좌우 통로·2층·계단·실제 충전 구역 파트)과 매치 시작 UI/대기열
- 실드(40) 발동·데미지 규칙
- 무기 3종 발사·투사체·피해/사망/부활
- 모바일 달리기 버튼, 무기 전환·실드 버튼
- DataStore 실연동(접속 불러오기·저장·자동 저장)

---

## 2.5단계 (다음 권장) — GRID 맵 + 매치 진행 + 실드

**목표:** 연습장(Practice)에서 GRID를 걸어 다니며 실드(40)까지 쓰고, 매치가 대기→시작→진행→종료로 흐릅니다.

### 할 일
1. **GRID 3D 맵 생성 (`MapService.buildGrid`)**
   - `Config.Maps.GRID` 크기(160 × 112 × 32 studs)로 바닥·외벽 생성 (`buildTestZone`은 연습용으로 유지하거나 옵션화)
   - 중앙 광장, 좌우 통로, 2층 바닥(높이 14 studs)과 계단, 엄폐물 배치
   - 스폰 지점 8곳을 `Constants.Tags.SpawnPoint` / `Constants.Attributes.SpawnIndex`로 표시
   - 충전 구역 3곳을 `Constants.Tags.EnergyZone` / `ZoneId` / `ZoneRegen`으로 표시 (2단계에서 만든 Heartbeat의 `findEnergyZone` 경로가 매치 진행 중 실제로 동작)
2. **매치 시작 UI·흐름**
   - 대기열/방 선택 UI(클라이언트), `MatchService.startMatch`를 부르는 경로, 3-2-1 카운트다운(`Starting` 활용), 스폰 배정
   - `GetPlayerState` / `GetMatchState` RemoteFunction 구현(입력 검증 포함)
3. **실드 (서버 권위)**
   - `CombatService.requestShield` → `EnergyService.activateShield`(40, 4초 유지, 재사용 1.5초) 실제 동작 + 피해 감소/무효 규칙 확정
   - E 키 / 모바일 실드 버튼, HUD 실드 표시·연출(`EffectsController.playShield`)
4. **모바일 보완**
   - 달리기 버튼(또는 조이스틱 최대 기울기 달리기), 실드 버튼

### 완료 기준
- Studio ▶ Play(연습장)에서 GRID를 걸어 다니고, 대시(25)·실드(40)가 줄고, 2.5초 뒤부터 자동 충전되며, 충전 구역에서 더 빠르게 차는 것이 보인다.
- 모바일 에뮬레이션(가로)에서 조이스틱·버튼으로 같은 동작이 된다.
- 2명 로컬 멀티플레이에서 각자의 에너지·대시 쿨다운이 서로 섞이지 않는다.

---

## 3단계 — 무기 3종과 전투

**목표:** BLASTER · RAPID · CHARGER가 각자 다른 느낌으로 동작하고, 피해가 서버에서만 확정됩니다.

### 할 일
1. 무기 발사 요청: `FireIntent`(weaponId·origin·direction)를 서버가 검증(무기 존재·매치 진행·생존·에너지·연사 간격·충전 시간)
2. `EnergyService.spend(player, EnergyCost)`로 발사당 에너지 소모
3. 투사체(또는 히트스캔) 생성과 이동, `ProjectileSpeed`·`Range`·`ProjectileRadius` 적용
4. 명중 판정: `CombatService.validateHit` 확장 — 사거리·자기 자신·같은 팀·엄폐물 가림·실드 확인
5. 서버가 `Humanoid.Health` 감소 → 0이면 제거·부활 대기(`Mode.RespawnSeconds`)·`EnergyService.resetForRespawn`
6. 연출: `EffectsController.playShot` / `playHit` / `playElimination` / `shakeCamera` 연결
7. 연사 간격·충전 UI(차저 충전 바), 모바일 발사·무기 전환 버튼(`Config.Input.Mobile`의 예약 플래그 사용)

### 완료 기준
- 세 무기의 연사 속도·피해량·사거리·에너지 소모 차이가 체감된다.
- 클라이언트가 피해량을 조작해도 서버는 `Config.Weapons[...].Damage`만 사용한다.
- 에너지가 떨어지면 발사가 막히고 자동 충전으로 다시 싸운다.

---

## 4단계 — 게임 모드 4종과 매치 진행

**목표:** FFA(2~8명) · Duel(1대1) · Duo(2대2) · Practice가 대기 → 시작 → 진행 → 종료까지 자연스럽게 흐릅니다.

### 할 일
1. 대기열/방 선택 UI(클라이언트) — 모드별 인원 표시는 `Config.Modes` 사용
2. `MatchService`: 참가 등록·팀 배정(TeamA/TeamB)·카운트다운·스폰 지점 배정
3. 점수: 제거 수·팀 점수·`ScoreLimit` 도달 시 승리, `TimeLimitSeconds` 종료 시 점수 비교
4. `MatchStateChanged` 스냅샷을 클라이언트 점수판·남은 시간·결과 화면에 반영
5. Practice: 점수·시간 없이 무한 연습, 더미 타깃(선택)
6. 재접속·중도 퇴장 처리(최소 인원 미만 시 종료 — `unregisterPlayer` 뼈대 활용)

### 완료 기준
- 2명이 Duel을 시작해 먼저 10점을 가져간 사람이 이기고, 결과 화면 후 Waiting으로 돌아온다.
- 4명이 Duo에서 2대2 팀 점수가 반영되고 아군 피해가 없다.
- 8명 FFA에서 스폰 8곳이 겹치지 않고 배정된다.

---

## 5단계 — 저장 데이터와 꾸미기

**목표:** DataStore로 외형·펄스 색상·통계가 안전하게 저장되고, 캐릭터를 자유롭게 꾸밀 수 있습니다.

### 할 일
1. `DataService.loadProfile`을 `loadFromStore` + `sanitize`에 연결, `releaseProfile`을 `saveToStore`에 연결
2. 자동 저장 루프(`Constants.DataStore.AutosaveIntervalSeconds`), `game:BindToClose`에서 일괄 저장
3. 세션 락/저장 실패 재시도/버전 마이그레이션(`SchemaVersion`)
4. 외형 꾸미기 UI: 의상·액세서리·펄스 색상 선택 (`Config.Appearance.Categories`, 능력치 영향 없음)
5. 통계 반영: `MatchesPlayed` · `Wins` · `Kills` · `Deaths`
6. (선택) 순위표(리더보드)

---

## 6단계 — 완성도 · 최적화 · 배포

- 사운드(발사·대시·실드·피격·UI), 배경 음악 토글(`ProfileData.Settings`)
- 모바일 성능 최적화(파티클 수·해상도·그림자), 저사양 기기 확인
- 밸런스 점검: `tests/config_consistency_test.luau`·`tests/movement_dash_test.luau` 수치를 실제 플레이 데이터로 조정
- 보안 점검: 아키텍처 문서 5장 체크리스트 전체 재확인, 요청 속도 제한 실측
- Roblox 공개(비공개 → 공개) 전 심사용 설명·아이콘·썸네일 준비

---

## 단계별 공통 규칙 (매 단계 지킬 것)

1. **서버 권위**: 클라이언트는 의도만, 결과는 서버가 결정.
2. **수치는 `Config` 한곳에서**: 새 수치는 Config에 넣고 `Config.validate()`와 테스트에 반영.
3. **이름은 `Constants`에**: 새 Remote·태그·속성·오류 코드는 문자열을 직접 쓰지 않음.
4. **타입은 `Types`에**: 새 상태 구조는 `--!strict` 타입으로 정의.
5. **문서 갱신**: 구조가 바뀌면 `ARCHITECTURE.md`, 진행은 이 `ROADMAP.md`, 사용법은 `README.md` 갱신.
6. **검증 기록**: `luau-compile` · `luau-lsp analyze` · `rojo build` · 테스트 두 종을 실제로 돌리고 결과를 정직하게 기록.
