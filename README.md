# PULSE

> **3D 멀티플레이 경쟁 게임** — Roblox Studio / Luau / Rojo
> 현재 버전: **v0.1.0-phase1** · **1단계(프로젝트 구조 및 개발 환경 구축) 완료**

PULSE는 펄스 에너지(최대 100)로 **대시(25)** 와 **실드(40)** 를 쓰고, 성격이 다른 **무기 3종(BLASTER · RAPID · CHARGER)** 으로 싸우는 Roblox 3D 멀티플레이 경쟁 게임입니다. 모바일을 우선 설계하고 PC도 함께 지원합니다.

이 저장소는 **1단계 뼈대**입니다. 게임 플레이 전체(전투·맵 3D·상점·매칭·DataStore 실연동)는 아직 만들지 않았고, 다음 것들만 깔끔하게 준비해 두었습니다.

- GitHub에 올리기 좋은 프로젝트 구조
- Rojo 설정(`default.project.json`)과 Roblox Luau 폴더 구조
- 서버 스크립트 / 클라이언트 스크립트 역할 분리
- 공통 설정(`Config`) · 타입(`Types`) · 이름 상수(`Constants`) · Remote 유틸(`Net`)
- 설치·실행·연동 문서와 실제 검증(문법·타입 검사, 빌드, 수치 정합성 테스트)

---

## 1. 게임 핵심 설정 (1단계에서 확정)

모든 수치는 [`src/shared/PulseShared/Config.luau`](src/shared/PulseShared/Config.luau) 한곳에 있습니다.

### 펄스 에너지

| 항목 | 값 |
|---|---|
| 최대 에너지 | **100** |
| 대시 1회 소모 | **25** |
| 실드 1회 소모 | **40** |
| 실드 유지 / 재사용 대기 | 4초 / 1.5초 |
| 자동 충전 | 마지막 사용 후 2.5초 뒤부터 **10 / 초** |
| 충전 구역 추가 회복 | 중앙 광장 **30 / 초**, 좌·우 통로 **20 / 초** |
| 부활 시 에너지 | 100 |

### 무기 3종 (공정 밸런스 · 특징 분리)

| 무기 | 역할 | 피해량 | 연사(발/초) | 사거리(studs) | 투사체 속도 | 발사당 에너지 | 충전 시간 | 초당 최대 피해(DPS) |
|---|---|---|---|---|---|---|---|---|
| **BLASTER** 블래스터 | 균형형 | 25 | 2.5 | 120 | 120 | 5 | 0 | 62.5 |
| **RAPID** 래피드 | 근접 연사형 | 8 | 10 | 55 | 140 | 3 | 0 | 80 |
| **CHARGER** 차저 | 고위력 저격형 | 60 | 0.8 | 200 | 220 | 15 | 1.2초 | 48 |

- DPS 최대/최소 비율 1.67배(2배 이하), 차저 한 발은 기본 체력(100)의 60%.
- 에너지 100을 다 쓸 때까지 연사 가능한 시간: BLASTER 8초 · RAPID 약 3.33초 · CHARGER 약 8.33초.

### 게임 모드 4종

| 모드 | 표시 이름 | 인원 | 팀 구조 | 점수 목표 | 시간 제한 | 부활 대기 |
|---|---|---|---|---|---|---|
| **FFA** | 개인전 | 2 ~ 8명 | 팀 없음 | 20점 | 300초 | 3초 |
| **Duel** | 1대1 | 2명 | 2팀 × 1명 | 10점 | 180초 | 3초 |
| **Duo** | 2대2 | 4명 | 2팀 × 2명 | 15점 | 240초 | 4초 |
| **Practice** | 연습장 | 1명 | 팀 없음 | 없음 | 없음 | 1초 |

### 첫 번째 맵 GRID

| 항목 | 값 |
|---|---|
| 크기 | 가로(X) 160 × 높이(Y) 32 × 세로(Z) 112 studs |
| 구조 | 중앙 광장 · 좌우 통로 · 2층(바닥 높이 14 studs) · 엄폐물 · 에너지 충전 구역 |
| 스폰 지점 | 8곳 (개인전 8명 수용, 경기장 경계 안) |
| 에너지 충전 구역 | 3곳 — 중앙 광장(반지름 14, 30/초) · 좌측 통로(반지름 8, 20/초) · 우측 통로(반지름 8, 20/초) |

> 위 수치는 1단계에서는 **설정 데이터**로만 존재합니다. 실제 3D 파트 생성은 2단계(`docs/ROADMAP.md`)에서 이 값을 읽어 만듭니다.

### 핵심 규칙

- **서버 권위**: 클라이언트는 입력·화면·연출만 담당하고, 에너지·피해량·점수·매치 결과는 서버가 검증·확정합니다. 자세한 원칙은 [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) 5장 체크리스트.
- **중복 코드 최소화**: 수치는 `Config`, 이름은 `Constants`, 타입은 `Types`, Remote 생성/조회는 `Net` 한곳.
- **안전한 저장 설계**: `Constants.DataStore.SchemaVersion = 1`, `Config.Data.DefaultProfile`, `DataService.sanitize()`로 손상된 저장본도 기본값으로 복구. (DataStore 실연동은 2단계)
- **모듈 간 결합 최소화**: 공용 모듈은 서버/클라이언트를 모르고, 서버와 클라이언트는 서로를 require하지 않습니다.

---

## 2. 폴더 구조

```
pulse/
├── default.project.json            # Rojo 프로젝트 설정 (DataModel 매핑 + 기본 환경 속성)
├── Pulse.rbxlx                     # rojo build 결과물 (Studio에서 바로 열기용)
├── README.md                       # 이 문서
├── .gitignore                      # Studio 잠금 파일·sourcemap·배포 zip 제외
├── .luaurc                         # Luau strict 모드 설정 (VS Code Luau LSP용)
├── docs/
│   ├── ARCHITECTURE.md             # 전체 구조 · 서버/클라이언트 역할 · 보안 원칙 · 확장 규칙
│   ├── STUDIO_SETUP.md             # Windows 10 + Roblox Studio + Rojo 연동 가이드 (초보자용)
│   └── ROADMAP.md                  # 1단계 완료 내역과 2단계 이후 계획
├── src/
│   ├── shared/
│   │   └── PulseShared/            # → ReplicatedStorage.PulseShared (Folder)
│   │       ├── Config.luau         # 에너지·무기·모드·맵·UI·입력·저장 기본값 + validate()
│   │       ├── Types.luau          # Luau strict 타입 정의 (타입 전용)
│   │       ├── Constants.luau      # Remote 이름·상태·Action·속성/태그 키·오류 코드·저장 설정
│   │       └── Net.luau            # RemoteEvent/Function 생성·조회·준비 신호 유틸
│   ├── server/
│   │   └── PulseServer/            # → ServerScriptService.PulseServer (Script + 자식 ModuleScript)
│   │       ├── init.server.luau    # 서버 부트스트랩 (검증 → Remote → 서비스 초기화 → 플레이어 처리 → 안전 종료)
│   │       ├── DataService.luau    # 저장 데이터 뼈대 (기본 프로필·sanitize·DataStore 래퍼)
│   │       ├── MapService.luau     # GRID 메타 조회 · 스폰 · 충전 구역 · 경계 계산
│   │       ├── EnergyService.luau  # 펄스 에너지 서버 권위 관리 (소모·실드·자동 충전)
│   │       ├── MatchService.luau   # 모드·매치 상태 머신 (Idle→Waiting→Starting→InProgress→Ended)
│   │       └── CombatService.luau  # 무기 조회 · 발사/대시/실드 요청 검증 · 피격 검증 뼈대
│   └── client/
│       └── PulseClient/            # → StarterPlayer.StarterPlayerScripts.PulseClient (LocalScript + 자식 ModuleScript)
│           ├── init.client.luau    # 클라이언트 부트스트랩 (서버 준비 대기 → Remote → 컨트롤러 → 상태 반영)
│           ├── InputController.luau   # 모바일(터치/버튼) + PC(키보드/마우스) 입력 어댑터 뼈대
│           ├── HudController.luau     # 모바일 우선 HUD 뼈대 (펄스 에너지 바 · 무기 · 상태 문구)
│           └── EffectsController.luau # 펄스 색상 · 대시/실드/무기/피격 연출 뼈대
└── tests/
    ├── config_consistency_test.luau   # Config·Constants 정합성 테스트 (Luau CLI)
    └── run_config_test.py             # 테스트 실행기 (Config·Constants 원문을 합쳐 실행)
```

### 파일별 역할 한 줄 요약

| 파일 | 역할 | 1단계에서 실제로 하는 일 |
|---|---|---|
| `Config.luau` | 모든 수치·설정 (순수 데이터) | 기획 수치 확정, `validate()`로 정합성 검사 |
| `Types.luau` | 공용 타입 정의 | `PlayerState` · `MatchState` · `ActionRequest` · `WeaponSpec` 등 |
| `Constants.luau` | 이름 모음 | Remote 8개 이름, 상태·Action·속성·태그·오류 코드·DataStore 설정 |
| `Net.luau` | Remote 유틸 | 서버: 폴더·Remote 중복 없이 생성, Ready 속성 / 클라: 준비 대기·조회 |
| `init.server.luau` | 서버 시작점 | Config 검증 → Remote 준비 → 서비스 5개 초기화 → 플레이어 입장/퇴장 → 요청 수신 경로 → 안전 종료 로그 |
| `DataService.luau` | 저장 데이터 | 메모리 기본 프로필, `sanitize()`, pcall+재시도 DataStore 래퍼(미연결) |
| `MapService.luau` | 맵 정보 | GRID 메타·스폰 8곳·충전 구역 3곳 조회, `findEnergyZone` · `isInsideBounds` 계산 |
| `EnergyService.luau` | 에너지 | `spend`(대시 25·실드 40)·자동 충전 `update()`·실드 만료·알림 함수 |
| `MatchService.luau` | 매치 상태 | 모드 변경·인원 검사·참가 등록/해제·시작/종료·남은 시간 감소 |
| `CombatService.luau` | 전투 검증 | `canFire`·`requestShot`·`requestDash`·`requestShield`·`validateHit` (에너지 소모까지, 피해 적용은 2단계) |
| `init.client.luau` | 클라 시작점 | 서버 준비 대기 → Remote 조회 → HUD/입력/연출 초기화 → 상태 반영 → 연결 확인 요청 |
| `InputController.luau` | 입력 | 모바일/PC 판별, 활성화 상태, 이동·조준 벡터 조회(0), PC 키 목록 조회 |
| `HudController.luau` | HUD | ScreenGui "PulseHud" 생성 — 상단 에너지 바(100/100), 무기 이름, 하단 상태 문구 |
| `EffectsController.luau` | 연출 | 펄스 색상 검증·보관, 연출 함수 시그니처(호출해도 아직 아무 일 없음) |
| `tests/*` | 검증 | Config·Constants 정합성 293항목 자동 검사 |

---

## 3. 설치 (Windows 10)

### 준비물

| 프로그램 | 받는 곳 | 필수 |
|---|---|---|
| Roblox Studio | [create.roblox.com](https://create.roblox.com) (또는 Microsoft Store) | 필수 |
| Git for Windows | [git-scm.com/download/win](https://git-scm.com/download/win) | GitHub 올릴 때 필수 |
| Rojo 7.8.1 | [github.com/rojo-rbx/rojo/releases](https://github.com/rojo-rbx/rojo/releases) → `rojo-7.8.1-windows-x86_64.zip` | 필수 (Studio 연동) |
| VS Code + Luau Language Server + Rojo 확장 | [code.visualstudio.com](https://code.visualstudio.com) → 확장 검색 | 권장 |
| Luau CLI | [github.com/luau-lang/luau/releases](https://github.com/luau-lang/luau/releases) | 선택 (수치 테스트용) |

### 설치 순서

1. **Git** 설치 (기본 옵션 그대로 Next).
2. **Rojo**: zip을 풀어 `rojo.exe`를 `C:\Tools\rojo\`에 두고, 시스템 환경 변수 `Path`에 `C:\Tools\rojo`를 추가합니다. 새 PowerShell에서 `rojo --version` → `Rojo 7.8.1` 확인.
3. **Roblox Studio** 설치 후 Roblox 계정으로 로그인.
4. **Rojo Studio 플러그인**: Studio → Plugins 탭 → Plugins Folder를 열고 Rojo 릴리스에 들어 있는 `Rojo.rbxm`을 복사한 뒤 Studio를 재시작합니다. (또는 Creator Store에서 Rojo 설치)
5. **프로젝트 받기**: `PULSE-phase1.zip`을 풀어 `C:\Projects\pulse`에 두거나, GitHub에 올린 뒤 `git clone`합니다.
6. **VS Code**(권장): `C:\Projects\pulse`를 열고 확장에서 **Luau Language Server**(JohnnyMorgannz)와 **Rojo - Roblox Studio**를 설치합니다.

> 그림처럼 자세한 설명은 [`docs/STUDIO_SETUP.md`](docs/STUDIO_SETUP.md)에 단계별로 적어 두었습니다.

---

## 4. 실행 방법

PowerShell에서 프로젝트 폴더로 이동합니다.

```powershell
cd C:\Projects\pulse
```

### 방법 A — Rojo 라이브 동기화 (개발할 때 추천)

```powershell
rojo serve
```

→ `Rojo server listening on localhost:34872` 확인 (창을 끄지 마세요).
→ Roblox Studio에서 새 Baseplate를 열고 **Plugins → Rojo → Connect** (`localhost:34872`).
→ Explorer에 `ReplicatedStorage.PulseShared`, `ServerScriptService.PulseServer`, `StarterPlayer.StarterPlayerScripts.PulseClient`가 생깁니다.
→ 이후 VS Code에서 `.luau`를 저장하면 Studio에 자동 반영됩니다.

### 방법 B — 빌드된 파일 열기 (가장 빠름)

`Pulse.rbxlx`를 Studio에서 엽니다 (더블클릭 또는 File → Open from File). 바로 포함된 뼈대라 Connect 없이 열립니다.

다시 빌드하려면:

```powershell
rojo build default.project.json -o Pulse.rbxlx
```

### 1단계 동작 확인

1. Studio 상단 **View → Output**으로 Output 창을 엽니다.
2. **▶ Play** (서버 + 클라이언트 실행).
3. Output 창에 아래 로그가 나오면 정상입니다.

**서버 (`[PulseServer]`)**

```
[PulseServer] DataService 초기화 — 저장 스키마 v1, 1단계에서는 메모리 프로필만 사용합니다(DataStore 실연동은 2단계).
[PulseServer] MapService 초기화 — 맵 GRID (160×112 studs, 스폰 8곳, 충전 구역 3곳). 3D 파트 생성은 2단계에서 합니다.
[PulseServer] EnergyService 초기화 — 최대 100, 대시 25, 실드 40, 자동 충전 10/s
[PulseServer] MatchService 초기화 — 기본 모드 개인전, 기본 맵 GRID, 모드 4종
[PulseServer] CombatService 초기화 — 무기 3종(BLASTER, RAPID, CHARGER), 1단계에서는 요청 검증과 에너지 소모까지만 수행합니다.
[PulseServer] 1단계 구조 초기화 완료 — PULSE v0.1.0-phase1 / 무기 3종 / 모드 4종 / 맵 GRID
[PulseServer] 플레이어 준비 완료 — <캐릭터 이름> (펄스 색상 #22D3EE)
```

**클라이언트 (`[PulseClient]`)**

```
[PulseClient] HudController 초기화 — HUD 뼈대 생성 (PC, 에너지 바 300×20)
[PulseClient] InputController 초기화 — 플랫폼 Desktop (실제 키·터치 바인딩은 2단계에서 연결, 1인당 초당 요청 상한 20회)
[PulseClient] EffectsController 초기화 — 펄스 색상 #22D3EE (실제 연출 재생은 2~3단계에서 연결)
[PulseClient] 서버 요청 경로 확인 완료 — RequestState (실제 처리는 2단계 예정)
[PulseClient] 1단계 구조 초기화 완료 — HUD 뼈대 · 입력 대기 · 연출 대기
```

4. 화면 위쪽 가운데에 **펄스 에너지 바(100 / 100)**, 그 아래 **무기: 블래스터 (균형형)**, 아래쪽에 **PULSE v0.1.0-phase1 · 1단계 HUD 뼈대** 문구가 보이면 HUD까지 정상입니다.
5. 1단계에는 이동·대시·실드·발사가 실제로 동작하지 않는 것이 정상입니다. (2단계에서 붙습니다)

> Studio 실기기 테스트는 이 프로젝트를 만든 환경에 Studio가 없어 **아직 사람이 직접 확인하지 않았습니다.** 위 로그는 코드에 적힌 문구 기준이며, 실제 화면 확인 시 문제가 있으면 Output 창의 오류 메시지를 알려 주세요.

### 오류가 날 때

| 증상 | 해결 |
|---|---|
| `rojo`를 찾을 수 없음 | 새 PowerShell 창에서 다시 실행. Path에 `C:\Tools\rojo` 추가 확인 |
| Studio Plugins 탭에 Rojo가 없음 | 플러그인 설치 후 Studio 완전히 재시작 |
| Connect 실패 | `rojo serve`가 켜져 있는지, 주소가 `localhost:34872`인지 확인 |
| Explorer에 폴더가 안 보임 | Plugins → Rojo → Connect 후 5~10초 대기 |
| `[PulseClient] 서버 준비 신호를 받지 못했습니다` | Output에서 `[PulseServer]` 빨간 오류 먼저 확인. 없으면 몇 초 뒤 다시 Play |
| `Config 검증 실패` 오류 | 바로 위 `Config 오류: ...` 줄의 값을 `Config.luau`에서 고치고 저장(또는 `rojo build` 다시) |

더 많은 해결 방법은 [`docs/STUDIO_SETUP.md`](docs/STUDIO_SETUP.md) 6장에 있습니다.

---

## 5. 테스트하기 (Roblox 없이 수치 검사)

`Config.luau`와 `Constants.luau`의 정합성을 **293개 항목**으로 검사합니다. Roblox Studio가 필요 없고 [Luau CLI](https://github.com/luau-lang/luau/releases)의 `luau` 실행 파일만 있으면 됩니다.

```powershell
cd C:\Projects\pulse
$env:LUAU = "C:\Tools\luau\luau.exe"      # luau.exe 경로 (PATH에 있으면 이 줄 생략)
python tests\run_config_test.py
```

마지막에 `결과: 293 통과 / 0 실패 (총 293)` 와 `ALL PASS`가 나오면 성공입니다. (Python 3 필요)

검사 항목 요약:
1. `Config.validate()` 통과 (문제 0건)
2. 에너지 핵심 수치 — 최대 100 / 대시 25 / 실드 40, 대시+실드 1회 ≤ 100, 충전 구역 > 자동 충전, 재충전 시간
3. 무기 3종 — 존재·Id 일치·특징 분리(연사율/피해량/사거리 순서), DPS 최대/최소 2배 이하, 차저 피해량 ≥ 체력 50%, 연사 가능 시간 1초 이상
4. 모드 4종 — 인원·팀 구조(2대2 = 2팀×2명)·점수/시간 제한, 연습장은 제한 없음
5. 맵 GRID — 크기·2층 높이·특징·충전 구역 3곳·스폰 8곳(고유·경계 안·바닥 위)
6. UI·입력 — 색상 `#RRGGBB` 형식, 터치 버튼 48~120px, 조이스틱 반지름, PC 키 설정, 속도 제한
7. 저장 데이터 기본값 — SchemaVersion 1, 기본 펄스 색상·통계 0·설정 켜짐
8. Constants — Remote 8개 이름 고유·`Pulse_` 접두사, 상태·Action·오류 코드·속성/태그 키, DataStore 설정 일치

---

## 6. 1단계 검증 결과 (실제 실행한 것 / 못 한 것)

이 프로젝트는 **Roblox Studio가 없는 Linux 개발 환경**에서 만들어졌습니다. 그래서 "도구로 확인한 것"과 "Studio에서만 확인할 수 있는 것"을 나눕니다.

### 도구로 실제 확인한 것

| 검증 | 도구 / 방법 | 결과 |
|---|---|---|
| Luau 문법·컴파일 | `luau-compile` (Luau CLI) — `.luau` 15개(소스 14 + 테스트 1) 전체 | **전부 성공 · 오류 0** |
| 타입·API 정적 검사 | `luau-lsp analyze` 1.71.0 + Roblox 공식 타입 정의(`globalTypes.d.luau`) + Rojo sourcemap — 소스 14개 | **진단 0건** (오류 0 · 경고 0) |
| Place 파일 빌드 | `rojo build default.project.json -o Pulse.rbxlx` (Rojo 7.8.1) | **성공** — 생성된 rbxlx를 파싱해 구조 확인: `ReplicatedStorage.PulseShared`(ModuleScript 4), `ServerScriptService.PulseServer`(Script + ModuleScript 5), `StarterPlayer.StarterPlayerScripts.PulseClient`(LocalScript + ModuleScript 3), `Workspace`·`Lighting`·`StarterGui`·`StarterPlayer` 속성 |
| Config·Constants 정합성 테스트 | `python3 tests/run_config_test.py` (Luau CLI) | **293 통과 / 0 실패** |
| 배포용 압축 파일 | `PULSE-phase1.zip` (python zipfile, `.git`·임시 파일 제외) | **생성 완료** — 24개 파일, 99,379 bytes |
| git 저장소 | `git init` + 첫 커밋 | 로컬 저장소 생성 완료 (원격 푸시 없음) |

### Studio가 없어서 못 한 것 (직접 플레이로 확인 필요)

- Roblox Studio에서 ▶ Play 실제 실행과 위 Output 로그가 화면에 그대로 나오는지
- HUD 배치·크기·글자 잘림 (모바일 가로 화면, PC 화면), `Enum.Font.GothamBold` 렌더링
- 모바일 기기 에뮬레이션에서의 터치·가로 방향(StarterGui `LandscapeSensor`) 동작
- 멀티플레이(2명 이상) 접속 시 Remote·플레이어 입장/퇴장 처리
- `rojo serve` + Studio 플러그인 Connect 실제 연결 (Rojo 7.8.1 빌드와 sourcemap 생성은 확인)
- 2단계 이후 기능(이동·대시·실드·발사·DataStore 저장 등) — **1단계에서는 구현하지 않았으므로 동작하지 않는 것이 정상**

---

## 7. GitHub에 올리기

이 폴더에는 이미 로컬 git 저장소와 첫 커밋(`feat: phase 1 project structure and Rojo setup`)이 있습니다. 원격 저장소는 직접 만든 뒤 연결하세요.

1. GitHub → **+ → New repository** → 이름 `pulse` → 공개 범위 선택 → **Create repository**.
2. PowerShell에서:

```powershell
cd C:\Projects\pulse
git remote add origin https://github.com/<본인아이디>/pulse.git
git branch -M main
git push -u origin main
```

3. GitHub에 올라가는 것: `src/`, `docs/`, `tests/`, `README.md`, `default.project.json`, `Pulse.rbxlx`, `.gitignore`, `.luaurc`.
4. 제외되는 것(`.gitignore`): `PULSE-phase1.zip`, `sourcemap.json`, `tests/_combined_*.luau`, Studio 잠금 파일.

> 다른 PC에서 이어서 할 때: `git clone https://github.com/<아이디>/pulse.git` → `cd pulse` → `rojo serve`.

---

## 8. 문서 · 다음 단계

- [`docs/STUDIO_SETUP.md`](docs/STUDIO_SETUP.md) — Windows 10 설치부터 Studio Connect·1단계 확인·오류 해결까지 단계별 안내
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — Roblox 인스턴스 구조, 서버/클라이언트 역할 분리, 서버 권위 체크리스트, 모듈 인터페이스, 확장 규칙(무기·모드·맵·Remote·저장 필드 추가)
- [`docs/ROADMAP.md`](docs/ROADMAP.md) — 1단계 완료 내역, 2단계(GRID 맵 + 이동/대시/실드 + 모바일/PC 조작) ~ 6단계 계획과 완료 기준

**다음 단계(2단계) 미리보기:** GRID 3D 맵 생성 → 서버 주기 루프(에너지 자동 충전·충전 구역·매치 타이머) → 대시(25)·실드(40) 실제 동작 → 모바일 가상 조이스틱·터치 버튼, PC WASD·Shift·E·마우스 → HUD 확장. 자세한 내용은 `docs/ROADMAP.md` 2단계를 보세요.

---

## 9. 변경 이력

| 날짜 | 버전 | 내용 |
|---|---|---|
| 2027-01-01 | **v0.1.0-phase1** | **1단계 완료** — 프로젝트 구조, Rojo 설정, 공용 모듈 4개(Config·Types·Constants·Net), 서버 서비스 5개 + 부트스트랩, 클라이언트 컨트롤러 3개 + 부트스트랩, HUD 뼈대, 문서 4종, 정합성 테스트 293항목, `Pulse.rbxlx` 빌드, 로컬 git 첫 커밋 |
