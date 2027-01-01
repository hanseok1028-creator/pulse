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

1. `PULSE-phase3.zip` 압축을 풀어 `C:\Projects\pulse` 폴더에 둡니다.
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

```powershell
cd C:\Projects\pulse
rojo build default.project.json -o Pulse.rbxlx
```

---

## 5. 3단계 동작 확인하기 (Output 창 + 조작)

1. Studio 상단 **View** 탭 → **Output**을 눌러 Output 창을 띄웁니다.
2. 상단의 **Play** 버튼(▶)을 누릅니다. (서버 + 클라이언트가 함께 실행됩니다)
3. Output 창에 아래 로그가 보이면 3단계 구조가 정상입니다.

**서버 로그 (`[PulseServer]`)**

```
[PulseServer] DataService 초기화 — 저장 스키마 v1, 아직은 메모리 프로필만 사용합니다(DataStore 실연동은 5단계 예정).
[PulseServer] MapService 초기화 — 맵 GRID (160×112 studs, 스폰 8곳, 충전 구역 3곳). GRID 3D 본구현은 다음 단계, 지금은 테스트용 구역과 충전 구역 A/B/C 시각 파트를 만듭니다.
[PulseServer] EnergyService 초기화 — 최대 100, 대시 25, 실드 40 (3.5초 유지 + 2.5초 대기), 자동 충전 10/s, 충전 구역 A 30/s 가산
[PulseServer] MovementService 초기화 — 걷기 16 / 달리기 22 / 점프 50 / 대시 70 studs/s × 0.2초 (에너지 25, 쿨다운 1.1초, 벽 여유 2.5)
[PulseServer] MatchService 초기화 — 기본 모드 개인전, 기본 맵 GRID, 모드 4종
[PulseServer] CombatService 초기화 — 무기 3종(BLASTER, RAPID, CHARGER), 실드 차단 판정 준비 완료(실드 40 · 3.5초 유지). 무기 발사·피해 본구현은 4단계입니다(대시는 MovementService, 실드는 EnergyService가 담당).
[PulseServer] ShieldVisualService 초기화 — 3D 실드 구체(지름 7 studs, 투명도 0.55, ForceField + WeldConstraint, 플레이어 PulseColor 반영)
[PulseServer] ActionService 초기화 — ActionRequest 검증·분배 준비(Dash · Sprint · Shield · RequestState)
[PulseServer] MapService: 2단계 테스트용 구역 생성 — 파트 9개(바닥 96×96, 벽·엄폐물·경계벽) + 스폰 1곳 (Workspace.PulseTestZone)
[PulseServer] MapService: 충전 구역 3곳 생성 — A 중앙 광장(30/s) · B 좌측 통로(20/s) · C 우측 통로(20/s) (Workspace.PulseEnergyZones)
[PulseServer] 3단계 초기화 완료 — PULSE v0.3.0-phase3 / 걷기 16 · 달리기 22 · 점프 50 / 대시 70 studs/s × 0.2초 (에너지 25, 쿨다운 1.1초) / 실드 40 (지속 3.5초 + 재사용 대기 2.5초) / 충전 구역 3곳(A 30/s · B/C 20/s) / 맵 GRID
[PulseServer] 플레이어 준비 완료 — (내 캐릭터 이름) (펄스 색상 #22D3EE)
[PulseServer] 캐릭터 스폰 준비 — (내 캐릭터 이름) (걷기 16, 점프 50)
```

**클라이언트 로그 (`[PulseClient]`)**

```
[PulseClient] HudController 초기화 — HUD 생성 (PC, 에너지 바 300×20, 실드 게이지 6px, 배율 ...)
[PulseClient] EffectsController 초기화 — 펄스 색상 #22D3EE (대시 Highlight·Trail, 실드 강조 훅 준비 완료)
[PulseClient] InputController 초기화 — 플랫폼 Desktop (WASD·Space 기본, Shift 달리기, Q 대시, E 실드), 1인당 초당 요청 상한 20회
[PulseClient] 서버 요청 경로 확인 완료 — RequestState (에너지 100 / 100)
[PulseClient] 3단계 초기화 완료 — PC WASD·Shift 달리기·Q 대시·E 실드·Space 점프 · 실드 40 (3.5초 유지 + 2.5초 대기) · 충전 구역 A 30/s · B/C 20/s
```

4. **화면 위쪽**: 가운데 에너지 바 `펄스 에너지  100 / 100`, 그 아래 `무기: 블래스터 (균형형)` → `이동: 걷기` → `대시: 가능 (Q / 대시 버튼)` → `실드: 가능 (E / 실드 버튼)`. 충전 표시 줄은 구역 밖이라 보이지 않습니다. 아래쪽 `PULSE v0.3.0-phase3 · 3단계 에너지·실드·충전 구역`, 왼쪽 아래 `WASD 이동 · Shift 달리기 · Q 대시 · E 실드 · Space 점프`.
5. **실드(E)**: `E`를 누르면 에너지 `100 → 60`, `실드: 활성 3.4초` 카운트다운과 함께 에너지 바 아래 보라색 **실드 게이지**가 줄어듭니다. 캐릭터에 반투명 구형 실드 구체가 붙고, 3.5초 뒤 구체가 사라지며 `실드: 쿨다운 2.5초` → 0이 되면 `실드: 가능`으로 돌아옵니다.
6. **실드 중 이동**: 실드가 켜진 상태에서 걷기·달리기(Shift, 22)·점프·대시(Q, 14 studs)가 그대로 됩니다(이동 속도가 0이 되지 않음).
7. **거부 피드백**: 활성 중 다시 `E` → `[PulseClient] 실드 거부 — ALREADY_SHIELDED` + 붉은 깜빡임. 쿨다운 중 → `ON_COOLDOWN`. 에너지 40 미만 → `NOT_ENOUGH_ENERGY`, HUD `실드: 부족 (필요 40)`.
8. **충전 구역 A/B/C**: 스폰(0, 3.5, 20)에서 앞으로 걸어 중앙의 청록 원판(**A**, 0,0,0)에 들어가면 HUD에 초록색 **`충전 중 (A +30/s)`**가 뜨고, 원판이 밝아지며(투명도 0.5→0.15, 빛 0.4→2.2) 라벨이 `A · 충전 +30/s · 사용 중 1명`으로 바뀝니다. 에너지를 60으로 만든 뒤 들어가면 2.5초 지연 후 **40/s**로 차오름. 원판을 벗어나면 표시가 사라지고 추가 회복이 즉시 멈춰 기본 10/s만 돕니다(대시 1회 후 확인: 75에서 출발 → 2.5초 뒤부터 구역 A에선 40/s, 밖에선 10/s).
   - **B**(−36, 0, 0 · 보라): 왼쪽 벽(`TestWall_Side`, x=−24, z=−12~12)을 돌아가 들어가면 `충전 중 (B +20/s)`.
   - **C**(+36, 0, 0 · 주황): 오른쪽으로 걸어가면 `충전 중 (C +20/s)`.
9. **점유 표시**: Studio **Test → Local Server**에서 2명으로 Play하거나 친구와 접속해 같은 구역에 서면 `OccupiedCount = 2`, 라벨 `사용 중 2명`.
10. **자동 충전(2단계 유지)**: 대시·실드 후 2.5초 동안 에너지가 그대로다가, 그 뒤 1초에 10씩 차오릅니다.
11. **모바일 화면 확인 (선택)**: Studio 상단 **Test** 탭 → **Device**에서 휴대폰을 고르고 ▶ Play. 왼쪽 아래 가상 조이스틱, 오른쪽 아래 점프·대시, **점프 바로 위 실드 버튼**이 보이고 Roblox 기본 썸네일 스틱/점프 버튼은 보이지 않아야 합니다. 실드 버튼은 쿨다운 중 숫자 + 어두운 오버레이, 활성 중 강조 테두리, 에너지 부족 시 `부족`으로 바뀝니다. 공격 버튼 자리(대시 왼쪽)는 비어 있습니다.
12. **실드 3D 구체 확인**: 실드 중 Explorer에서 캐릭터 아래 `PulseShieldSphere`(Ball · ForceField · Transparency 0.55 · CanCollide false · Massless true)와 그 아래 `PulseShieldWeld`(Part0 = HumanoidRootPart, Part1 = PulseShieldSphere)가 보이는지. 만료·사망·부활·퇴장 뒤에는 사라지는지.

---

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
| 실드 구체가 캐릭터를 따라오지 않음 | `WeldConstraint`가 붙지 않았거나 캐릭터에 스크립트가 물리를 바꾼 경우 | Explorer에서 `PulseShieldWeld`(Part0 = HumanoidRootPart, Part1 = PulseShieldSphere) 확인. Output의 `ShieldVisualService` 경고 확인 |
| 충전 표시가 안 바뀜 | 구역 판정은 `HumanoidRootPart.Position` 기준 | 원판(청록·보라·주황) 위에 실제로 서 있는지, Output에 오류가 없는지 확인 |
| Studio 테스트 중 DataStore 경고 | (2단계 이후) API 액세스 꺼짐 | Studio → Home → Game Settings → Security → Enable Studio Access to API Services 켜기. 1단계에서는 DataStore를 부르지 않으므로 나오지 않아야 정상 |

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
> `Pulse.rbxlx`와 문서는 함께 올라가고, `PULSE-phase1.zip` · `PULSE-phase2.zip` · `PULSE-phase3.zip`과 `sourcemap.json`은 `.gitignore`로 제외됩니다.

### 다른 PC에서 이어서 할 때

```powershell
cd C:\Projects
git clone https://github.com/<아이디>/pulse.git
cd pulse
rojo serve
```

---

## 8. Studio에서 프로젝트가 준비됐는지 최종 확인 목록 (3단계)

- [ ] Explorer에 `ReplicatedStorage.PulseShared`의 모듈 4개(Config, Types, Constants, Net)가 있다
- [ ] `ServerScriptService.PulseServer`가 Script이고 자식 모듈 8개(DataService, MapService, EnergyService, MovementService, MatchService, CombatService, **ShieldVisualService**, **ActionService**)가 있다
- [ ] `StarterPlayer.StarterPlayerScripts.PulseClient`가 LocalScript이고 자식 모듈 3개가 있다
- [ ] ▶ Play 시 `[PulseServer] 3단계 초기화 완료 ...` 와 `[PulseServer] MapService: 충전 구역 3곳 생성 ... (Workspace.PulseEnergyZones)` 로그가 나온다
- [ ] ▶ Play 시 `[PulseServer] ShieldVisualService 초기화 ...` · `[PulseServer] ActionService 초기화 ...` 로그가 나온다
- [ ] ▶ Play 시 `[PulseClient] 3단계 초기화 완료 ...` 로그가 나온다
- [ ] `[PulseClient] 서버 요청 경로 확인 완료 — RequestState ...` 로그가 나온다
- [ ] 화면 위쪽에 펄스 에너지 바(100 / 100) · 무기 이름 · 이동 상태 · 대시 상태 · 실드 상태가 보인다
- [ ] `E`로 실드: 에너지 100→60, `실드: 활성 3.4초` + 보라색 실드 게이지, 캐릭터에 반투명 구체, 3.5초 뒤 사라지고 `실드: 쿨다운 2.5초` → `실드: 가능`
- [ ] 실드 중에도 Shift 달리기(22)·Q 대시(14 studs)·점프가 그대로 동작한다
- [ ] 활성 중 재요청 `ALREADY_SHIELDED`, 쿨다운 중 `ON_COOLDOWN`, 에너지 <40 `NOT_ENOUGH_ENERGY` + `실드: 부족 (필요 40)`
- [ ] 중앙 A(청록) 원판 위에서 `충전 중 (A +30/s)` + 원판 밝아짐 + 라벨 `사용 중 1명`, 벗어나면 표시가 사라지고 추가 회복 중단
- [ ] B(−36, 0, 0 · 보라) · C(+36, 0, 0 · 주황) 원판에서 각각 `+20/s`로 충전된다
- [ ] Shift로 달리기(16→22), Q로 대시(에너지 −25, 14 studs, 쿨다운 1.1초), 2.5초 뒤 자동 충전이 2단계와 같이 동작한다
- [ ] 벽 앞 대시가 벽을 뚫지 않고 멈춘다 (`Workspace.PulseTestZone`)
- [ ] 모바일 에뮬레이터(가로)에서 조이스틱·점프·대시·**실드** 버튼이 보이고 기본 썸네일 스틱이 보이지 않는다
- [ ] Output 창에 빨간 오류가 없다
