# PULSE 개발 로드맵

> 현재 상태: **1단계 완료 (v0.1.0-phase1 · 2027-01-01)**
> 이번 단계는 "게임 전체 만들기"가 아니라 **깔끔하고 확장 가능한 뼈대 · 설정 · 모듈 인터페이스 · 문서 · 환경 검증**까지입니다.

---

## 1단계 — 프로젝트 구조 및 개발 환경 구축 ✅ 완료

| 항목 | 결과 |
|---|---|
| GitHub에 올리기 좋은 프로젝트 구조 | `src/shared` · `src/server` · `src/client` · `docs` · `tests` 분리 |
| Rojo 프로젝트 설정 | `default.project.json` — PulseShared / PulseServer / PulseClient 매핑 + Workspace·Lighting·StarterGui·StarterPlayer 기본 속성 |
| Roblox Luau 폴더 구조 | `ReplicatedStorage.PulseShared`, `ServerScriptService.PulseServer`(Script), `StarterPlayer.StarterPlayerScripts.PulseClient`(LocalScript) |
| 서버/클라이언트 역할 분리 | 서버 서비스 5개 + 부트스트랩, 클라이언트 컨트롤러 3개 + 부트스트랩 |
| 공통 설정·모듈 구조 | `Config`(순수 데이터 + `validate()`), `Types`(strict 타입), `Constants`(Remote·상태·태그·오류 코드), `Net`(Remote 유틸) |
| README · 문서 | `README.md`, `docs/ARCHITECTURE.md`, `docs/STUDIO_SETUP.md`, `docs/ROADMAP.md` |
| 검증 | `luau-compile` 전 파일 통과, `luau-lsp analyze` 진단 0건, `rojo build` 성공, Config·Constants 정합성 테스트 293/293 통과 |
| 아직 못 한 검증 | Roblox Studio 실기기 실행·멀티플레이 실테스트 (Studio가 없는 환경에서 제작) |

### 1단계에서 일부러 하지 않은 것

- 전투 전체 로직(투사체·명중 판정·실제 피해·사망·부활)
- GRID 맵 3D 파트 생성
- 상점·매칭·대기열·팀 배정
- DataStore 실연동(접속 불러오기·저장·자동 저장)
- 실제 이동·대시·실드 동작과 모바일 터치 버튼·조이스틱 UI

---

## 2단계 — GRID 맵 + 기본 이동/대시/실드 + 모바일/PC 조작 (권장 다음 단계)

**목표:** 연습장(Practice)에서 혼자서 GRID를 걸어 다니고, 대시(에너지 25)와 실드(에너지 40)를 실제로 쓰며, 모바일과 PC 모두에서 조작할 수 있게 합니다.

### 할 일
1. **GRID 3D 맵 생성 (`MapService`)**
   - `Config.Maps.GRID`의 크기(160 × 112 × 32 studs)로 바닥·외벽 생성
   - 중앙 광장, 좌우 통로, 2층 바닥(높이 14 studs)과 계단, 엄폐물 배치
   - 스폰 지점 8곳을 `Constants.Tags.SpawnPoint` / `Constants.Attributes.SpawnIndex`로 표시
   - 충전 구역 3곳을 `Constants.Tags.EnergyZone` / `ZoneId` / `ZoneRegen`으로 표시
2. **서버 주기 루프 (`init.server.luau`)**
   - `EnergyService.update(player, dt, inZone, zoneRate)`를 주기적으로 호출
   - 플레이어 위치 → `MapService.findEnergyZone(position)`로 충전 구역 판정
   - `MatchService.tick(dt)`로 남은 시간 감소
3. **이동·대시·실드 (서버 권위)**
   - `CombatService.requestDash` → 실제 대시 이동(방향·거리 24 studs·0.18초·재사용 대기 0.9초)을 서버가 적용
   - `CombatService.requestShield` → 실드 4초 유지, 피해 감소/무효 규칙 확정
   - 클라이언트는 `ActionRequest`로 대시·실드 의도를 보내고, 서버 응답(`ActionResponse`)과 `PlayerStateChanged`로 HUD 갱신
4. **입력 (`InputController`)**
   - 모바일: 왼쪽 가상 조이스틱, 오른쪽 발사·대시·실드 버튼, 무기 전환 버튼
   - PC: WASD 이동, Shift/Q 대시, E 실드, 마우스 발사, 1·2·3 무기 전환
   - 터치 버튼 크기·간격은 `Config.UI.TouchButtonSize` / `TouchButtonGap` 사용
5. **HUD 확장 (`HudController`)**
   - 터치 버튼·조이스틱 UI, 에너지 부족 표시, 실드 활성 표시, 대시 쿨다운 표시
   - 모바일 가로 화면·노치 여백 테스트 (390×844 등)
6. **액션 처리 경로 (`init.server.luau`)**
   - `ActionRequest` → 허용된 Action인지 → 속도 제한(`Constants.Limits`) → 매치 상태·생존 확인 → 해당 서비스 호출 → `ActionResponse`
   - `GetPlayerState` / `GetMatchState` RemoteFunction 구현(입력 검증 포함)

### 완료 기준
- Studio ▶ Play(연습장)에서 캐릭터가 GRID를 걸어 다니고, 대시로 25·실드로 40이 줄고, 2.5초 뒤부터 자동 충전되며, 충전 구역에서 더 빠르게 차는 것이 보인다.
- 모바일 에뮬레이션(가로)에서 조이스틱·버튼으로 같은 동작이 된다.
- 에너지가 부족하면 대시·실드 요청이 `NOT_ENOUGH_ENERGY`로 거부되고 HUD에 표시된다.
- 2명 로컬 멀티플레이에서 각자의 에너지가 서로 섞이지 않는다.

---

## 3단계 — 무기 3종과 전투

**목표:** BLASTER · RAPID · CHARGER가 각자 다른 느낌으로 동작하고, 피해가 서버에서만 확정됩니다.

### 할 일
1. 무기 발사 요청: `FireIntent`(weaponId·origin·direction)를 서버가 검증(무기 존재·매치 진행·생존·에너지·연사 간격·충전 시간)
2. `EnergyService.spend(player, EnergyCost)`로 발사당 에너지 소모
3. 투사체(또는 히트스캔) 생성과 이동, `ProjectileSpeed`·`Range`·`ProjectileRadius` 적용
4. 명중 판정: `CombatService.validateHit` 확장 — 사거리·자기 자신·같은 팀·엄폐물 가림·실드 확인
5. 서버가 `Humanoid.Health` 감소 → 0이면 제거·부활 대기(`Mode.RespawnSeconds`)·`EnergyService.resetForRespawn`
6. 연출: `EffectsController.playShot` / `playHit` / `playElimination` / `shakeCamera`에 Trail·Beam·파티클·카메라 흔들림 연결
7. 연사 간격·충전 UI(차저 충전 바) HUD 추가

### 완료 기준
- 세 무기의 연사 속도·피해량·사거리·에너지 소모 차이가 체감된다.
- 클라이언트가 피해량을 조작해도 서버는 `Config.Weapons[...].Damage`만 사용한다.
- 에너지가 떨어지면 발사가 막히고 자동 충전으로 다시 싸운다.

---

## 4단계 — 게임 모드 4종과 매치 진행

**목표:** FFA(2~8명) · Duel(1대1) · Duo(2대2) · Practice가 대기 → 시작 → 진행 → 종료까지 자연스럽게 흐릅니다.

### 할 일
1. 대기열/방 선택 UI(클라이언트) — 모드별 인원 표시는 `Config.Modes` 사용
2. `MatchService`: 참가 등록·팀 배정(TeamA/TeamB)·3-2-1 카운트다운(`Starting` 활용)·스폰 지점 배정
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

### 완료 기준
- Studio API 액세스를 켠 상태에서 나갔다 들어와도 펄스 색상·통계가 유지된다.
- API 액세스를 끈 상태에서도 경고만 남기고 게임은 정상 진행된다.
- 손상된 저장본을 넣어도 기본값으로 안전하게 복구된다.

---

## 6단계 — 완성도 · 최적화 · 배포

- 사운드(발사·대시·실드·피격·UI), 배경 음악 토글(`ProfileData.Settings`)
- 모바일 성능 최적화(파티클 수·해상도·그림자), 저사양 기기 확인
- 밸런스 점검: `tests/config_consistency_test.luau` 수치를 실제 플레이 데이터로 조정
- 보안 점검: 아키텍처 문서 5장 체크리스트 전체 재확인, 요청 속도 제한 실측
- Roblox 공개(비공개 → 공개) 전 심사용 설명·아이콘·썸네일 준비
- 이후 새 맵(예: `ARENA`, `TOWER`) 추가는 `docs/ARCHITECTURE.md` 7장 "새 맵 추가" 규칙을 따릅니다.

---

## 단계별 공통 규칙 (매 단계 지킬 것)

1. **서버 권위**: 클라이언트는 의도만, 결과는 서버가 결정.
2. **수치는 `Config` 한곳에서**: 새 수치는 Config에 넣고 `Config.validate()`와 테스트에 반영.
3. **이름은 `Constants`에**: 새 Remote·태그·속성·오류 코드는 문자열을 직접 쓰지 않음.
4. **타입은 `Types`에**: 새 상태 구조는 `--!strict` 타입으로 정의.
5. **문서 갱신**: 구조가 바뀌면 `ARCHITECTURE.md`, 진행은 이 `ROADMAP.md`, 사용법은 `README.md` 갱신.
6. **검증 기록**: `luau-compile` · `luau-lsp analyze` · `rojo build` · 정합성 테스트를 실제로 돌리고 결과를 정직하게 기록.
