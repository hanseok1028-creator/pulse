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

1. `PULSE-phase1.zip` 압축을 풀어 `C:\Projects\pulse` 폴더에 둡니다.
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
   - `ServerScriptService` → `PulseServer` (Script + DataService · MapService · EnergyService · MatchService · CombatService)
   - `StarterPlayer` → `StarterPlayerScripts` → `PulseClient` (LocalScript + InputController · HudController · EffectsController)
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

## 5. 1단계 동작 확인하기 (Output 창)

1. Studio 상단 **View** 탭 → **Output**을 눌러 Output 창을 띄웁니다.
2. 상단의 **Play** 버튼(▶)을 누릅니다. (서버 + 클라이언트가 함께 실행됩니다)
3. Output 창에 아래 로그가 보이면 1단계 구조가 정상입니다.

**서버 로그 (`[PulseServer]`)**

```
[PulseServer] DataService 초기화 — 저장 스키마 v1, 1단계에서는 메모리 프로필만 사용합니다(DataStore 실연동은 2단계).
[PulseServer] MapService 초기화 — 맵 GRID (160×112 studs, 스폰 8곳, 충전 구역 3곳). 3D 파트 생성은 2단계에서 합니다.
[PulseServer] EnergyService 초기화 — 최대 100, 대시 25, 실드 40, 자동 충전 10/s
[PulseServer] MatchService 초기화 — 기본 모드 개인전, 기본 맵 GRID, 모드 4종
[PulseServer] CombatService 초기화 — 무기 3종(BLASTER, RAPID, CHARGER), 1단계에서는 요청 검증과 에너지 소모까지만 수행합니다.
[PulseServer] 1단계 구조 초기화 완료 — PULSE v0.1.0-phase1 / 무기 3종 / 모드 4종 / 맵 GRID
[PulseServer] 플레이어 준비 완료 — (내 캐릭터 이름) (펄스 색상 #22D3EE)
```

**클라이언트 로그 (`[PulseClient]`)**

```
[PulseClient] HudController 초기화 — HUD 뼈대 생성 (PC, 에너지 바 300×20)
[PulseClient] InputController 초기화 — 플랫폼 Desktop (실제 키·터치 바인딩은 2단계에서 연결, 1인당 초당 요청 상한 20회)
[PulseClient] EffectsController 초기화 — 펄스 색상 #22D3EE (실제 연출 재생은 2~3단계에서 연결)
[PulseClient] 서버 요청 경로 확인 완료 — RequestState (실제 처리는 2단계 예정)
[PulseClient] 1단계 구조 초기화 완료 — HUD 뼈대 · 입력 대기 · 연출 대기
```

4. 화면 위쪽 가운데에 **펄스 에너지 바(100 / 100)**, 그 아래 **무기: 블래스터 (균형형)**, 화면 아래쪽에 **PULSE v0.1.0-phase1 · 1단계 HUD 뼈대** 문구가 보이면 HUD 뼈대도 정상입니다.
   - 1단계에는 이동·대시·실드·발사가 실제로 동작하지 않습니다. (입력 바인딩과 게임 로직은 2단계)
5. **모바일 화면 확인 (선택)**: Studio 상단 **Test** 탭 → **Device**에서 휴대폰을 고르고 ▶ Play. 세로로 보이면 기기를 가로로 돌려 보세요. (StarterGui가 가로 방향으로 설정돼 있습니다)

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
> `Pulse.rbxlx`와 문서는 함께 올라가고, `PULSE-phase1.zip`과 `sourcemap.json`은 `.gitignore`로 제외됩니다.

### 다른 PC에서 이어서 할 때

```powershell
cd C:\Projects
git clone https://github.com/<아이디>/pulse.git
cd pulse
rojo serve
```

---

## 8. Studio에서 프로젝트가 준비됐는지 최종 확인 목록

- [ ] Explorer에 `ReplicatedStorage.PulseShared`의 모듈 4개(Config, Types, Constants, Net)가 있다
- [ ] `ServerScriptService.PulseServer`가 Script이고 자식 모듈 5개가 있다
- [ ] `StarterPlayer.StarterPlayerScripts.PulseClient`가 LocalScript이고 자식 모듈 3개가 있다
- [ ] ▶ Play 시 `[PulseServer] 1단계 구조 초기화 완료 ...` 로그가 나온다
- [ ] ▶ Play 시 `[PulseClient] 1단계 구조 초기화 완료 ...` 로그가 나온다
- [ ] `[PulseClient] 서버 요청 경로 확인 완료 — RequestState ...` 로그가 나온다
- [ ] 화면 위쪽에 펄스 에너지 바(100 / 100)와 무기 이름이 보인다
- [ ] Output 창에 빨간 오류가 없다
