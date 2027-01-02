# PULSE · Roblox Studio 연동 가이드 (Windows 10 초보자용)

> 이 문서만 위에서부터 순서대로 따라 하면 됩니다.
> 명령은 **PowerShell**(시작 메뉴 → "Windows PowerShell")에 붙여넣으면 됩니다.
> Studio 메뉴 이름은 업데이트에 따라 조금씩 다를 수 있습니다.

---

## 0. 준비물 체크

| 프로그램 | 어디서 | 용도 |
|---|---|---|
| Roblox Studio | [create.roblox.com](https://create.roblox.com) → Start Creating (또는 Microsoft Store에서 "Roblox Studio") | 게임 실행·테스트 |
| Git for Windows | [git-scm.com/download/win](https://git-scm.com/download/win) | GitHub 업로드·업데이트 |
| Rojo 7.8.1 | [github.com/rojo-rbx/rojo/releases](https://github.com/rojo-rbx/rojo/releases) → `rojo-7.8.1-windows-x86_64.zip` | `src/` 폴더를 Studio에 연결 |
| VS Code (권장) | [code.visualstudio.com](https://code.visualstudio.com) | 코드 편집 |
| Luau Language Server (권장) | VS Code 확장 검색: **Luau Language Server** (JohnnyMorganz) | 타입·오류 표시 |
| Rojo 확장 (권장) | VS Code 확장 검색: **Rojo - Roblox Studio** | VS Code에서 서버 시작·연결 |

> Roblox 계정으로 Studio에 로그인해 두세요.

---

## 1. Rojo 설치하기

1. 위 Rojo 릴리스 페이지에서 `rojo-7.8.1-windows-x86_64.zip`을 받아 압축을 풉니다.
2. `rojo.exe`를 `C:\Tools\rojo\` 폴더에 넣습니다. (폴더가 없으면 새로 만듭니다)
3. 시작 메뉴에서 "환경 변수"를 검색해 **시스템 환경 변수 편집** → **환경 변수…** → 아래쪽 **시스템 변수**의 `Path`를 선택 → **편집…** → **새로 만들기** → `C:\Tools\rojo` 입력 → 확인.
4. **새 PowerShell 창**을 열고 확인합니다.

```powershell
rojo --version
```

`Rojo 7.8.1`처럼 나오면 성공입니다. "인식할 수 없습니다"가 나오면 PowerShell을 껐다 다시 열고, 그래도 안 되면 3번의 Path를 다시 확인하세요.

---

## 2. Rojo Studio 플러그인 설치하기

두 방법 중 편한 하나를 고르세요.

**방법 A — 플러그인 파일 복사 (확실함)**
1. 1번에서 받은 Rojo zip 안에 `Rojo.rbxm` 파일이 있는 경우 그대로 사용합니다. (없으면 Rojo 릴리스 페이지에서 `Rojo.rbxm`을 받습니다)
2. Studio를 열고 상단 **Plugins** 탭 → **Plugins Folder** (또는 폴더 아이콘)를 눌러 플러그인 폴더를 엽니다.
3. `Rojo.rbxm`을 그 폴더에 복사합니다.
4. Studio를 완전히 껐다가 다시 엽니다. 상단 Plugins 탭에 **Rojo** 버튼이 생깁니다.

**방법 B — Creator Store에서 설치**
1. Studio 상단 **Plugins** 탭 → **Manage Plugins** (또는 Toolbox의 Plugins 검색)에서 **Rojo**를 찾아 설치합니다.
2. 설치 후 Plugins 탭에 **Rojo** 버튼이 보입니다.

---

## 3. 프로젝트 파일 준비하기

1. `PULSE-phase4.zip` 압축을 풀어 `C:\Projects\pulse` 폴더에 둡니다.
   - 폴더 안에 `default.project.json`, `src`, `docs`, `Pulse.rbxlx`, `README.md`가 바로 보여야 합니다.
   - (GitHub에 올린 뒤에는 `git clone`으로 받아도 됩니다 — 아래 8번 참고)
2. PowerShell에서 프로젝트 폴더로 이동해 파일을 확인합니다.

```powershell
cd C:\Projects\pulse
dir
```

3. (선택) VS Code로 엽니다.

```powershell
code .
```

---

## 4. Roblox Studio에서 여는 방법 — 두 가지 중 하나

### 방법 A — Rojo 라이브 동기화 (추천 · 앞으로 개발할 때 계속 사용)

1. PowerShell에서 프로젝트 폴더로 이동해 서버를 켭니다.

```powershell
cd C:\Projects\pulse
rojo serve
```

`Rojo server listening on localhost:34872` 같은 메시지가 나오면 켜진 것입니다. **이 창은 끄지 마세요.**

2. Roblox Studio를 열고 새 Baseplate를 만듭니다. (홈 → New → Baseplate)
3. 상단 **Plugins** 탭 → **Rojo** → **Connect**를 누릅니다.
4. 주소가 `localhost:34872`인지 확인하고 Connect를 누릅니다.
5. 오른쪽 Explorer 창에서 다음이 보이면 성공입니다.
   - `ReplicatedStorage` → `PulseShared` (Config · Constants · Net · Types)
   - `ServerScriptService` → `PulseServer` (Script + DataService · MapService · EnergyService · MovementService · MatchService · CombatService · **ShieldVisualService** · **ActionService**)
   - `StarterPlayer` → `StarterPlayerScripts` → `PulseClient` (LocalScript + InputController · HudController · EffectsController)

> 새 Baseplate를 쓴 경우 기본 바닥·스폰 지점이 남아 있습니다. 2단계 테스트용 구역(`Workspace.PulseTestZone`)과 3단계 충전 구역(`Workspace.PulseEnergyZones`)이 Play 때 서버가 원점 근처에 만들므로 그대로 테스트할 수 있습니다. 깔끔하게 보려면 방법 B(`Pulse.rbxlx`)를 쓰세요.
6. 이제 VS Code에서 `.luau` 파일을 저장하면 Studio에 자동으로 반영됩니다.

> 나중에 Studio를 껐다 켜면: `rojo serve` 다시 실행 → Studio에서 Plugins → Rojo → Connect.
> 파일이 Studio에 없을 때(원본 파일이 사라진 경우)는 "Overwrite files" 또는 "Apply Patch"를 묻는 창이 뜰 수 있습니다. 원본은 `src/`에 있으니 걱정하지 않아도 됩니다.

### 방법 B — 빌드된 `Pulse.rbxlx` 파일 열기 (가장 빠름 · 파일 하나만 필요)

1. `C:\Projects\pulse\Pulse.rbxlx` 파일을 더블클릭하거나, Studio에서 **File → Open from File**로 엽니다.
2. Explorer에서 위와 같은 `PulseShared` · `PulseServer` · `PulseClient`가 보이면 성공입니다.
3. 이 파일은 `rojo build`로 다시 만들 수 있습니다. (직접 수정한 내용은 `src/`에 반영되지 않으므로, 고칠 때는 방법 A를 쓰세요)

> v0.6.4부터 로비는 GRID 전투 맵과 확실히 다른 **밝은 미래형 실내 아트리움 "PULSE NEXUS"**입니다 — Play를 누르면 한낮 같은 밝은 낮 조명 아래 흰·펄 원형 아트리움(지름 116 · 12각 화이트 외벽 · 하늘빛 유리 스카이트 · 화이트 리브 6)과 중앙 에너지 코어 + 흰 `PULSE` 간판, 발판 반지름 38의 4모드 독립 홀로그램 키오스크(북서 FFA · 북쪽 중앙 1대1 단상 · 북동 2대2 · 동쪽 연습장 아치 게이트), 서쪽 Glass 진열 케이스 무기 3종/링 조명 캐릭터 전시, 동심원 인레이·방사형 발광 스트립·화살표, 남동쪽 흰 프레임 3D 현황판이 보입니다. 로비에서도 달리기(PC Shift · 모바일 달리기 토글 버튼)가 동작하고, 전투 입력은 매치에서만 켜집니다.

**v0.6.4 로비에서 Studio로 확인할 것** — Explorer → `Workspace.PulseLobbyStage` (114파트). ① 원형 펄 바닥(`Hub_Floor`)과 12각 화이트 외벽(`Hub_Wall_01..12`)이 원을 이루고 틈이 없는지 ② 유리 스카이라이트(`Nexus_Skylight` · Glass #BAE6FD)와 화이트 리브(`Nexus_Rib_*`)로 밝은 하늘이 보이고 실내가 어둡지 않은지 ③ 코어의 `PULSE` 흰 간판과 4개 키오스크 안내판 글자가 읽히는지(없으면 반대 면을 보거나 SurfaceGui Face 확인) ④ `Stage_Halo`(Z −90° 회전한 Cylinder 원판)이 수직 링으로 보이는지, 원주 외벽·키오스크·화살표가 올바른 방향인지 ⑤ Glass 진열 케이스 안 무기가 잘 보이는지 ⑥ 1대1 단상(윗면 0.5)·페데스탈·기둥·외벽이 걷기를 막고, 원형 아트리움 밖으로 나가지 않는지 ⑦ 로비 중에만 보이고 PLAY로 매치가 시작되면 모두 숨고 GRID 조명으로 돌아가는지.

```powershell
cd C:\Projects\pulse
rojo build default.project.json -o Pulse.rbxlx
```

---

## 5. 5단계 동작 확인하기 (로비 → 매치 → 결과)

1. Studio 상단 **View** 탭 → **Output**을 눌러 Output 창을 띄웁니다.
2. 상단의 **Play** 버튼(▶)을 누릅니다. (서버 + 클라이언트가 함께 실행됩니다)
3. Output 창에 아래 로그가 보이면 5단계 구조가 정상입니다.

**서버 로그 (`[PulseServer]`)** — 대표 문구 (정확한 문장은 실행 시점 기준)

```
[PulseServer] DataService 초기화 — 저장 스키마 v1, 아직은 메모리 프로필만 사용합니다...
[PulseServer] MapService 초기화 — 맵 GRID (160×112×32 studs, 스폰 8곳, 충전 구역 3곳, 구성 파트 42개). 5단계: GRID 3D 본 맵과 ...
[PulseServer] MapService: GRID 3D 맵 생성 — 구성 파트 43개(경계벽 4 · 2층 2 · 램프 4 · 난간 10 · 엄폐물 14 · 장식 4) + 스폰 표시 8곳 (Workspace.PulseGridMap)
[PulseServer] MapService: 충전 구역 3곳 생성 — A 중앙 광장(30/s) · B 좌측 통로(20/s) · C 우측 통로(20/s) (Workspace.PulseEnergyZones)
[PulseServer] EnergyService 초기화 — 최대 100, 대시 25, 실드 40 ...
[PulseServer] MovementService 초기화 — 걷기 16 / 달리기 22 / 점프 50 / 대시 70 ...
[PulseServer] MatchService 초기화(5단계) — 기본 모드 개인전, 기본 맵 GRID, 모드 4종 · 카운트다운 3초 · 목표 점수 15점 · 경기 시간 180초 · 결과 표시 10초
[PulseServer] ScoreService 초기화 — 처치 점수 100 ...
[PulseServer] CombatService 초기화 — 무기 3종(BLASTER, RAPID, CHARGER) ...
[PulseServer] ShieldVisualService 초기화 — 3D 실드 구체 ...
[PulseServer] ActionService 초기화 — ActionRequest 검증·분배 준비(...)
[PulseServer] LobbyService 초기화 — 로비 요청 검증 준비(SelectMode · Play · Leave · ReturnToLobby · NextMatch · 허용 모드 4종)
[PulseServer] 5단계 초기화 완료 — PULSE v0.5.0-phase5 / 걷기 16 ... / 매치 5단계: 카운트다운 3초 · 목표 점수 15 · 경기 180초 · 로비/결과 UI · GRID 3D 맵 준비 완료
[PulseServer] 플레이어 준비 완료 — (내 캐릭터 이름) (펄스 색상 #22D3EE)
[PulseServer] 캐릭터 스폰 준비 — (내 캐릭터 이름) (걷기 16, 점프 50)
```

**클라이언트 로그 (`[PulseClient]`)** — 대표 문구

```
[PulseClient] HudController 초기화 — HUD 생성 (PC, 에너지 바 300×20, 실드 게이지 6px, 배율 ...)
[PulseClient] EffectsController 초기화 — 펄스 색상 #22D3EE ...
[PulseClient] InputController 초기화 — 플랫폼 Desktop (WASD·Space 기본, Shift 달리기, Q 대시, E 실드, 좌클릭 공격, 1/2/3 무기), 1인당 초당 요청 상한 20회
[PulseClient] LobbyController 초기화 — 로비 패널 760×380 (모드 4종 · PLAY · 연습장 입장 · 참여 취소)
[PulseClient] ResultController 초기화 — 결과 패널 760×392 (승패·점수표 8행·로비 복귀·다음 경기)
[PulseClient] 서버 요청 경로 확인 완료 — RequestState (에너지 100 / 100)
[PulseClient] 5단계 초기화 완료 — ... · 매치 5단계(로비·모드 4종·카운트다운 3초·목표 15점·3분·결과 화면)
```

4. **로비 화면 (Play 직후)**: `PulseLobby` 패널이 뜹니다. `PULSE` 제목 · 모드 버튼 4개(**개인전 · 2~8명** / **1대1 · 2명** / **2대2 · 4명** / **연습장 · 1명**) · `선택한 모드: …` 설명 · `대기 중: 0명 / 최소 2명 (최대 8명)` · `PLAY` · `연습장 입장` · (참가 중일 때만) `참여 취소`. 이때 조작 HUD와 터치 버튼은 숨겨집니다.
5. **혼자 연습장 먼저 확인**: `연습장 입장` 클릭 → `3 → 2 → 1` 카운트다운(이동 고정) → HUD 등장 → 왼쪽 위 `연습장 · 시간 제한 없음 · 자유 연습`, 좌클릭으로 발사, `1/2/3` 무기 교체, `E` 실드, `Q` 대시, 충전 구역 A/B/C 회복, 쓰러져도 1초 뒤 리스폰(설정: 연습장 리스폰 1초). `Esc`/메뉴로 나가지 말고 결과 화면을 보려면 연습장에서도 서버 매치를 종료해야 합니다(아래 2클라이언트 테스트로 결과 화면까지 확인).
6. **2명 이상 매치 — Studio Local Server (Command Bar 불필요)**
   - Studio 상단 **Test** 탭 → **Local Server** → **Players: 2** (또는 4) → ▶ Play. 창이 2개(클라이언트) + 서버 1개가 뜹니다.
   - 두 클라이언트 모두 로비에서 **개인전**을 선택하고 **PLAY** 클릭 → 두 번째 PLAY에서 인원이 차는 순간 서버가 자동으로 3초 카운트다운 → `InProgress`.
   - **1대1**: 모드 `1대1` 선택 후 정확히 2명 PLAY. 1명만 PLAY하면 `대기 중` 유지(자동 시작 안 함).
   - **2대2**: 모드 `2대2` 선택 후 4명 PLAY (Local Server Players 4). 자동으로 TeamA/TeamB 2:2 배정. 3명이면 시작하지 않음.
   - 같은 팀을 향해 쏘면 `[PulseClient] 발사 거부 — FRIENDLY_FIRE`(에너지 그대로·상대 체력 그대로), 상대 팀은 정상 피해.
7. **경기 HUD**: 왼쪽 위 `개인전 · 02:58 · 점수 0 / 15 · 1위` (팀전은 `2대2 · 02:58 · 우리 팀 0 : 0 상대 팀`) · 아래 `처치 0 · 사망 0 · 연속 0` · 가운데 에너지 바·무기·이동/대시/실드/충전 상태(4단계 그대로) · 가운데 카운트다운 숫자는 Countdown 단계에만.
8. **점수·승패·결과**: 처치가 쌓이면 왼쪽 위 `점수 N / 15 · N위`가 갱신되고, 15점에 먼저 닿으면 즉시 종료(TimeUp 전이라도). 180초가 지나면 점수 높은 쪽 승리, 동점이면 무승부. 결과 패널에서 **승리!/패배/무승부** · `최종 점수(우리 팀 N : M 상대 팀 또는 내 점수 N점 · 최고 N점) · 경기 시간` · 8행 점수표(처치·사망·연속 처치(최고)·점수) 확인. **로비 복귀** → 로비, **다음 경기** → 인원이 충분하면 새 카운트다운(점수·처치·리스폰 초기화). 아무도 누르지 않으면 10초 뒤 자동으로 로비로 돌아갑니다.
9. **리스폰**: 처치된 플레이어가 3초 뒤 자동으로 **적과 가장 먼 스폰**에서 부활(에너지 100 · 실드 해제 · 충전/쿨다운 정리 · 점수/처치 기록 유지). 적 바로 옆에서 부활하지 않는지 확인.
10. **GRID 맵**: Explorer → `Workspace.PulseGridMap` — 바닥 160×112 · 경계벽 4(높이 26) · 남북 2층(윗면 Y=14) · 램프 4 · 난간 10 · 광장 커버 4 · 기둥 6 · 좌우 통로 배리어 4(좌 보라/우 주황) · 측면 크레이트 4 · 네온 스트립 4 · `SpawnPad_1..8`. 2층에 램프로 올라가 보고, 2층 난간과 경계벽으로 맵 밖으로 못 나가는지, 벽·엄폐물 너머 공격이 막히는지 확인.
11. **모바일 화면 확인 (선택)**: Studio 상단 **Test** 탭 → **Device**에서 휴대폰(가로)을 고르고 ▶ Play. 로비 버튼(모드 361×58 · PLAY 250×56 · 연습장 230×56)이 손가락으로 눌리는지, 경기 중에는 조이스틱·점프·대시·실드·공격 버튼·무기 칩 3개가 보이는지, 결과 버튼(210×54)과 점수표 8행이 잘리지 않는지 확인.
12. **기존 4단계 회귀**: 실드 3D 구체·충전 구역 A/B/C(40/30/30/s)·대시 25·달리기 22·무기 3종(BLASTER 25 · RAPID 8 · CHARGER 20~60)·실드 차단 알림·킬 피드·히트마커가 새 매치 흐름에서도 그대로 동작합니다.

## 5-B. 6단계 동작 확인하기 (완성도 · 사운드 · 로비 3D 무대)

5단계 로비→매치→결과 흐름은 그대로이고, 다음을 새로 확인합니다.

1. **Output 로그** — `[PulseServer] MapService: GRID 3D 맵 생성 — 구성 파트 59개(... 장식 20) + 스폰 표시 8곳 (전체 67파트 ...)` · `[PulseServer] MapService: 로비 3D 전시 무대 생성 — 파트 18개 + 조명 5개` · `[PulseServer] 6단계 초기화 완료 — PULSE v0.6.1-phase6 ...` · `[PulseClient] SoundService 초기화 — 사운드 키 17개 ...` · `[PulseClient] AnimationController 초기화 ...` · `[PulseClient] EffectsController 초기화 ... (파트 풀 상한 40 · 컷오프 240 studs ...)` · `[PulseClient] LobbyController 초기화 — 로비 v6 ...`
2. **로비 3D 전시 무대**: Play 직후 카메라가 내 캐릭터를 3인칭으로 따라가며, 발광 원판 위의 내 캐릭터가 왼쪽 패널과 오른쪽 열 사이에 보입니다. 로비에서 WASD·조이스틱·점프로 원판과 데크(40×36)를 자유롭게 다닐 수 있고 경계 가드에 막히며, PLAY로 매치가 시작되면 무대와 조명이 숨고 GRID로 이동합니다. Explorer → `Workspace.PulseLobbyStage` (Platform·GlowRing·InnerDisc·Accent 2·Backdrop+Line 3·Light 기둥 4). 경기가 시작되면 무대와 조명이 숨고 카메라가 캐릭터 시점으로 돌아옵니다.
3. **로비 UI v6**: 왼쪽 — PULSE 로고(외곽선) · 펄스 라인 장식(움직이는 점) · 모드 2×2 · 선택 모드 설명 · PLAY(펄스 링 모션) · 연습장 · 참여 취소 / 오른쪽 — `대기 중 N명 · 최소/최대` · **참가자 이름 목록(최대 8명, 내 이름 ▶ 강조, 팀 표시)** · 카운트다운 · 모드 요약. 버튼을 누르면 클릭음(사운드 ID를 넣은 경우)이 납니다.
4. **GRID 시각**: 중앙 광장 네온 테두리·엠블럼, 좌우 통로 색 코딩(좌 보라·우 주황 — 배리어·램프 가이드·경계 패널·네온 스트립), 2층 바닥 색 구분과 가장자리 스트립, 램프 입구 가이드, 경계 에너지 배리어, 스폰 원판 색상 + `S1..S8` 라벨. 구조·충돌·스폰·충전 구역·레이캐스트 판정은 5단계와 동일합니다.
5. **연출·조작감**: 대시 잔상(파트 3개 + Trail) · 착지 먼지 링 · 실드 발동/종료/차단 링(서버 구체 옆 테두리 링 `PulseShieldRing` 포함) · 피격 화면 붉은 플래시 · CHARGER 충전 중 총구 발광(단계별 크기·색·완충 반짝임) · 충전 구역 발밑 펄스 링 · 처치·리스폰 링. RAPID 연사 중 카메라는 흔들리지 않습니다.
6. **이탈 승리 규칙**: 1대1·2대2 경기(카운트다운 포함) 중 한 명이 나가면 이탈자가 점수표에서 빠지고 남은 플레이어(팀)가 `승리!`로 결과 화면을 받습니다. 결과 부제에 `상대 이탈로 종료`가 붙습니다. 개인전은 인원이 최소(2명) 미만이 되면 기존처럼 `경기 중단`입니다.
7. **HUD**: 킬 피드·매치 정보·하단 상태 문구 폭이 조정되어 모바일 가로 화면에서 에너지 바·무기 칩·공격 버튼과 겹치지 않습니다. 리스폰을 반복해도 `PulseHud`는 1개만 유지됩니다(ResetOnSpawn=false).
8. **사운드·애니메이션 에셋 연결 후 확인(선택)**: 아래 5-1을 참고해 ID를 넣으면 로비 BGM·버튼 클릭·카운트다운·발사·명중·대시·실드·처치·결과음이 바로 재생됩니다.

### 5-1. 사운드 에셋 넣는 법 (권한 확인 필수)

기본값은 모든 `SoundId = ""`(무음)입니다. 소리가 안 나도 게임은 정상이고, 넣은 항목만 들립니다.

1. **음원 고르기** — Roblox Creator Dashboard → **Audio**(또는 Creator Store 오디오)에서 **내가 만들었거나 사용 권한이 확인된** 음원만 고릅니다. 외부 사이트 음원을 URL로 붙이지 말고, 라이선스(예: 내가 제작, CC0, 구매 라이선스)와 출처·날짜를 메모해 둡니다.
2. **ID 확인** — 음원 페이지의 ID 숫자를 복사해 `rbxassetid://<숫자>` 형식으로 적습니다. Roblox 기본 제공음(`rbxasset://sounds/...`)도 쓸 수 있지만, 어떤 소리인지 확인된 경우에만 쓰세요.
3. **Config.luau에 넣기** — `src/shared/PulseShared/Config.luau`의 `Config.Sounds` 항목을 고칩니다.

```lua
Fire_BLASTER = { SoundId = "rbxassetid://1234567890", Volume = 0.55, Cooldown = 0.08 },
LobbyBGM = { SoundId = "rbxassetid://0987654321", Volume = 0.35, Cooldown = 0.5, Looped = true },
```

| 키 | 언제 | 비고 |
|---|---|---|
| `LobbyBGM` | 로비 화면 | `Looped = true`, 로비를 벗어나면 정지 |
| `ButtonClick` | 로비·결과 버튼 | 짧게 |
| `Countdown` | 카운트다운 숫자 3→2→1 | 숫자마다 1회 |
| `MatchStart` | InProgress 진입 | 경기 시작 알림 |
| `Fire_BLASTER` · `Fire_RAPID` · `Fire_CHARGER` | 발사가 서버에서 승인된 때 | 무기별 매핑 `Fire_<무기 id>` |
| `ChargeReady` | CHARGER 완충 순간 | 1회 |
| `Hit` | 내 공격이 명중 | |
| `Dash` | 내 대시 승인 | |
| `ShieldActivate` / `ShieldBlocked` | 내 실드 발동 / 차단 | |
| `Kill` | 내가 처치 | |
| `Respawn` | 경기 중 내 리스폰 | |
| `MatchEnd` / `Victory` / `Defeat` | 결과 화면 | 무승부·연습·중단=MatchEnd, 경쟁 승=Victory, 패=Defeat |

- `Volume` 0~1 (내부에서 `SoundSettings.MasterVolume`·`SfxVolume`·`MusicVolume`을 곱하고 다시 0~1로 클램프). `Cooldown`(초)은 같은 소리의 최소 간격, `SoundSettings.MaxInstancesPerKey`(기본 2)는 동시 재생 인스턴스 상한입니다. 겹치지 않게 자동으로 건너뜁니다.
- 애니메이션은 `Config.Animations`에 같은 방식으로 `rbxassetid://<숫자>`를 넣으면 `Land`·`Jump`·`Fall`·`Dash`·`Hit` 등에서 pcall로 로드합니다. 기본 빈 문자열이면 절차적 모션만 동작합니다.

### 예전 방법(Command Bar)에 대해

4단계까지는 매치 시작 UI가 없어 Studio Command Bar에서 `MatchService.registerPlayer`/`startMatch`를 직접 호출해야 했습니다. **5단계부터는 로비 UI의 PLAY로 매치가 시작되므로 Command Bar 호출이 필요 없습니다.** (테스트용으로 `MatchService.startMatch()`를 직접 부르는 것은 여전히 가능하지만, 로비 queue를 건너뛰므로 PLAY 흐름 확인에는 로비 UI를 쓰세요.)

---

## 5-D. 6단계 수정 2차(v0.6.2-phase6) — 로비 광장형 허브 확인하기

1. **Output 로그** — `[PulseServer] MapService: 로비 광장 생성 — 파트 84개(단단함 12 · 바닥 1 · 포탈 아치 12 · 포탈 발광 4 · 발판 4 · 안내판 4 · 게이트 4 · 나무 18 · 크레이트 7 · 원경 6 · 현황판 2 · 타일/장식 9) + SurfaceGui 안내판 (... Workspace.PulseLobbyStage)` · `[PulseClient] LobbyController 초기화 — 광장형 로비 v6.2: ...` · `[PulseServer] 6단계 초기화 완료 — PULSE v0.6.2-phase6 ...`
2. **밝은 주간 광장** — Play 직후 GRID 북쪽(남쪽에서 바라보는 방향) 96×70 광장이 밝은 파란 하늘·햇살 아래 보입니다. Explorer → `Workspace.PulseLobbyStage` (84파트: `Plaza_Floor`, `Duel_Platform/Step1/Step2`, `Gate_*`, `Sign_Pulse`, `Portal*`, `Tree_*`, `Crate_*`, `Sky_*`, `LobbyBoard_*`). 로비 중에만 보이고, 매치가 시작되면 파트·안내판·조명이 모두 숨고 GRID 아레나 조명으로 바뀝니다.
3. **포탈 4종** — 왼쪽 파랑 **개인전 FFA** · 가운데 계단 위 보라 **1대1** (석재 게이트 위 `PULSE` 간판) · 오른쪽 초록 **2대2** · 오른쪽 앞 주황 **연습장**. 각 포탈 위 다크 안내판의 모드명·짧은 설명(SurfaceGui)이 보입니다.
4. **포탈 진입 = 모드 선택만** — 광장을 걸어(모바일은 하단 중앙 조이스틱·점프) 포탈 발판에 들어가면 해당 포탈과 안내판이 밝아지고 좌하단 상태 카드의 선택 모드가 바뀝니다. **매치는 시작되지 않습니다.** 우하단 노란 `▶ 게임 시작` 버튼을 눌러야 참가하며, 참여 중에는 빨간 `참여 취소` 버튼으로 바뀝니다.
5. **오버레이** — 왼쪽 세로 아이콘 3개: `연습장`(Practice 빠른 선택) · `전적`(이 서버 세션 승·패·처치·사망 팝업, `닫기` 버튼) · `사운드`(음소거 토글 — SoundId를 넣어 두면 실제로 꺼짐). 좌하단 상태 카드(PULSE · 대기 인원 · 선택 모드 설명 · 카운트다운 · 피드백) · 우하단 `▶ 게임 시작`. 가운데를 가리는 큰 패널은 없습니다.
6. **3D 현황판** — 오른쪽 대형 판의 노란 헤더 `♛ 대기 현황` 아래 대기 인원·이름과 세션 기록 상위 5명(또는 `경기 기록 없음`)이 보입니다.
7. **겹침 확인** — 800×420 · 844×390 · 667×375 가로 · 390×844 세로 · 1280×720 PC에서 아이콘 열·상태 카드·게임 시작 버튼·조이스틱·점프가 서로 겹치지 않는지 눈으로 확인합니다(자동 테스트로 가상 좌표 검증은 완료).

---

## 5-C. 6단계 수정(v0.6.1-phase6) 동작 확인하기

1. **로비 자유 이동**: ▶ Play 직후(GUI 없이 또는 모바일 에뮬레이터 가로) 로비에서 WASD·Space(PC) 또는 가운데 아래로 옮겨진 조이스틱·점프(모바일)로 캐릭터가 원판·데크 위를 걷고 뜁니다. 데크 4면의 반투명 시안 가드에 막혀 GRID 방향·맵 밖으로 나가지 않습니다. 로비에서 대시·실드·공격 버튼은 보이지 않고(PC 키를 눌러도 서버 응답이 `NOT_IN_MATCH`), 이동만으로 매치가 시작되지 않습니다.
2. **카메라**: 로비에서는 캐릭터를 3인칭으로 추적하고, PLAY→카운트다운→경기 시작 때도 카메라가 GRID의 내 캐릭터를 계속 추적합니다(로비 환영 뷰 위치로 남지 않음). 상대에게 처치되어 리스폰하면 새 캐릭터를 다시 추적합니다. 결과 화면에서도 엉뚱한 곳을 보지 않으며, 로비 복귀 후에도 정상입니다. PC·모바일 에뮬레이터 모두 확인합니다.
3. **에너지 HUD**: 경기 중 펄스 에너지 수치·게이지·실드 게이지·무기·대시/실드/충전 상태가 화면 맨 아래 중앙에 있고, 조이스틱·점프·대시·실드·공격 버튼·무기 칩과 겹치지 않습니다(800×420 가로 · 더 좁은 기기 · 세로 화면은 버튼 줄 위로 올라감). 버전 문구는 위쪽 중앙에 있습니다.
4. **문구 정리**: 화면 어디에도 `WASD`·`Shift`·`Q 대시`·`E 실드`·`좌클릭`·`Space`·`(Q / 대시 버튼)` 같은 조작법 안내와 `이동: 걷기/달리기/대시/공중` 문구가 없습니다. `대시: 가능`·`실드: 가능`·`충전 중 (A +30/s)`·모드 설명·PLAY/연습장 버튼·킬 피드는 그대로 보입니다.
5. **회귀**: 로비에서 PLAY → 3초 카운트다운 동안 이동·점프 잠김 → 경기 진행 중 이동·대시·실드·공격 정상 → 결과 화면 입력 차단 → 로비 복귀 후 다시 자유 이동.


## 6. 자주 나는 오류와 해결 방법

| 증상 | 원인 | 해결 |
|---|---|---|
| `rojo: 이 용어는 ... 인식할 수 없습니다` | Rojo가 PATH에 없음 | 새 PowerShell 창에서 다시 시도. 1번 3~4단계 재확인 |
| Studio Plugins 탭에 Rojo 버튼이 없음 | 플러그인 미설치 또는 Studio 재시작 안 함 | 2번 다시 진행 후 Studio 완전히 재시작 |
| Rojo Connect가 실패 / 연결이 끊김 | `rojo serve`가 꺼짐, 포트 다름 | 프로젝트 폴더에서 `rojo serve` 다시 실행. 주소 `localhost:34872` 확인 |
| Explorer에 PulseShared/PulseServer/PulseClient가 없음 | Connect 전이거나 Connect 대상 화면이 다름 | Plugins → Rojo → Connect를 다시 누르고 5~10초 기다림 |
| `[PulseClient] 서버 준비 신호를 받지 못했습니다` 경고 | 서버 스크립트가 오류로 멈췄거나 Play가 아직 시작 중 | Output 창에서 `[PulseServer]` 빨간 오류를 먼저 확인. 오류가 없으면 몇 초 뒤 다시 Play |
| `Config 검증 실패` 오류 | `Config.luau` 수치가 규칙을 어김 | 바로 위 `Config 오류: ...` 줄이 어떤 값인지 알려 줍니다. 그 값을 고치고 저장(또는 `rojo build` 다시) |
| HUD가 안 보임 | 화면이 세로이거나 다른 GUI에 가려짐 | 기기를 가로로 회전. Output의 HudController 로그 확인 |
| `Pulse.rbxlx`가 안 열림 | 파일이 손상됐거나 Studio 연결 문제 | `rojo build default.project.json -o Pulse.rbxlx`로 다시 생성 |
| 파일을 고쳤는데 Studio에 반영이 안 됨 | 방법 B(파일 열기)로 열었거나 Serve가 꺼짐 | 방법 A(`rojo serve` + Connect)로 열고 저장했는지 확인 |
| 로비에서 PLAY해도 시작 안 됨 | 인원 미달(개인전 2 · 1대1 2 · 2대2 4) 또는 이미 진행 중 | 대기 인원 표시 확인. 다른 클라이언트도 같은 모드로 PLAY. Output의 `[PulseServer] LobbyRequest 처리 오류` 확인 |
| `INVALID_MODE` / `NOT_IN_LOBBY` | 허용되지 않은 모드 · 로비/결과 화면이 아닌 단계에서 요청 | 모드 버튼 4개 중 하나만, 로비/결과 화면에서만 버튼 사용 |
| `FRIENDLY_FIRE` | 팀전에서 같은 팀을 향해 발사 | 아군이 사선에 있으면 요청이 거부됩니다(에너지 소모 없음) — 적을 향해 쏘세요 |
| 실드 구체가 캐릭터를 따라오지 않음 | `WeldConstraint`가 붙지 않았거나 캐릭터에 스크립트가 물리를 바꾼 경우 | Explorer에서 `PulseShieldWeld`(Part0 = HumanoidRootPart, Part1 = PulseShieldSphere) 확인. Output의 `ShieldVisualService` 경고 확인 |
| 충전 표시가 안 바뀜 | 구역 판정은 `HumanoidRootPart.Position` 기준 | 원판(청록·보라·주황) 위에 실제로 서 있는지, Output에 오류가 없는지 확인 |
| Studio 테스트 중 DataStore 경고 | (2단계 이후) API 액세스 꺼짐 | Studio → Home → Game Settings → Security → Enable Studio Access to API Services 켜기. 1단계에서는 DataStore를 부르지 않으므로 나오지 않아야 정상 |
| 소리가 안 남 | `Config.Sounds[...].SoundId`가 기본 `""` | 5-1을 참고해 권한 확인된 ID를 넣습니다. 넣어도 안 들리면 `SoundSettings` 볼륨과 Output의 SoundService 경고 확인 |
| 로비에서 카메라가 이상함 | 로비를 벗어나면 원래 CameraType으로 복원 | Output의 LobbyController 경고 확인. Play를 다시 실행하면 기본 카메라로 시작합니다 |
| 1대1/2대2에서 한 명이 나가니 "승리!"가 떴다 | 6단계 이탈 승리 규칙(의도된 동작) | 남은 플레이어/팀이 승리합니다. 경기 중 인원을 유지해야 하면 Waiting에서 나가면 됩니다 |

---

## 7. 처음 GitHub에 올리기 (저장소 만들기 → push)

> 이 프로젝트는 **로컬 git 저장소와 첫 커밋까지만** 만들어져 있습니다. 원격 저장소는 직접 만든 뒤 아래처럼 연결하세요.

1. GitHub에 로그인 → 오른쪽 위 **+** → **New repository**.
2. Repository name에 `pulse` 입력, 공개/비공개 선택(처음에는 **Private** 추천), **Create repository**.
3. PowerShell에서:

```powershell
cd C:\Projects\pulse
git remote add origin https://github.com/<본인깃허브아이디>/pulse.git
git branch -M main
git push -u origin main
```

> 명령줄(git) 처음 사용이면 GitHub 로그인 창이 뜨거나 Personal Access Token을 물을 수 있습니다. GitHub Desktop 앱으로 폴더를 추가해 Push해도 됩니다.
> `Pulse.rbxlx`와 문서는 함께 올라가고, `PULSE-phase1.zip` ~ `PULSE-phase6.zip`과 `sourcemap.json`은 `.gitignore`로 제외됩니다.

### 다른 PC에서 이어서 할 때

```powershell
cd C:\Projects
git clone https://github.com/<아이디>/pulse.git
cd pulse
rojo serve
```

---

## 8. Studio에서 프로젝트가 준비됐는지 최종 확인 목록 (6단계)

- [ ] Explorer에 `ReplicatedStorage.PulseShared`의 모듈 4개(Config, Types, Constants, Net)가 있다
- [ ] `ServerScriptService.PulseServer`가 Script이고 자식 모듈 **11개**(DataService, MapService, EnergyService, MovementService, MatchService, ScoreService, CombatService, ShieldVisualService, ActionService, LobbyService)가 있다
- [ ] `StarterPlayer.StarterPlayerScripts.PulseClient`가 LocalScript이고 자식 모듈 **8개**(InputController, HudController, EffectsController, LobbyController, ResultController, SoundService, AnimationController, **CameraController**)가 있다
- [ ] ▶ Play 시 `[PulseServer] MapService: GRID 3D 맵 생성 — 구성 파트 59개 ... 장식 20 ... (전체 67파트)` · `로비 3D 전시 무대 생성 — 파트 18개 + 조명 5개` 로그와 Explorer의 `Workspace.PulseGridMap`(구성 58 + 바닥 1 + SpawnPad_1..8) · `Workspace.PulseLobbyStage`가 있다
- [ ] ▶ Play 시 `[PulseServer] 6단계 초기화 완료 — PULSE v0.6.1-phase6 ...` · `[PulseServer] MatchService 초기화(5단계) ...` · `[PulseServer] LobbyService 초기화 ...` 로그가 나온다
- [ ] ▶ Play 시 `[PulseClient] SoundService 초기화 ...` · `AnimationController 초기화 ...` · `LobbyController 초기화 — 로비 v6 ...` · `ResultController 초기화 ...` · `6단계 초기화 완료 ...` 로그가 나온다
- [ ] Play 직후 **로비 v6**: 왼쪽 패널(로고·펄스 라인·모드 2×2·PLAY 펄스 링) + 가운데 발광 무대 위 내 캐릭터 + 오른쪽 대기 인원/이름 목록. 카메라가 캐릭터를 3인칭 추적하고 로비에서 자유 이동·점프가 됩니다(5-C 확인)
- [ ] 모드 선택·PLAY → 무대·조명이 숨고 GRID로 배치 → 3초 카운트다운 → HUD 등장 · 카메라가 내 캐릭터를 추적
- [ ] 경기 중 대시 잔상·실드 링(발동/종료/차단)·CHARGER 총구 발광·피격 화면 플래시·착지 먼지 링·충전 구역 펄스 링이 보인다
- [ ] 1대1 또는 2대2에서 한 클라이언트가 나가면 남은 플레이어/팀이 `승리!` 결과를 받고 결과 부제에 `상대 이탈로 종료`가 붙는다(이탈자는 점수표에 없음)
- [ ] 결과 화면 뒤 **로비 복귀/다음 경기** 정상 · 로비 복귀 후 전투 입력(공격·대시·실드)이 서버에서 차단된다
- [ ] 리스폰을 반복해도 `PlayerGui.PulseHud`가 1개이고 HUD가 사라지지 않는다
- [ ] 모바일 에뮬레이터(가로): 킬 피드·매치 정보·하단 문구가 에너지 바·무기 칩·버튼과 겹치지 않고, 버튼 라벨이 잘리지 않는다
- [ ] (선택) `Config.Sounds`에 권한 확인된 ID를 넣으면 해당 소리가 한 번씩만(겹침 없이) 들린다
- [ ] Output 창에 빨간 오류가 없다
