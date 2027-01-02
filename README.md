# PULSE

> **3D 멀티플레이 경쟁 게임** — Roblox Studio / Luau / Rojo
> 현재 버전: **v0.6.4-phase6** · **6단계 완료 + 플레이 피드백 수정 + PULSE NEXUS 밝은 미래형 실내 아트리움 로비(원형 펄 바닥 · 12각 화이트 외벽 · 유리 스카이라이트 · 에너지 코어 · 4모드 홀로그램 키오스크 · Glass 무기 케이스/링 조명 전시 · 로비 달리기 — GRID와 정반대 계열)**

**6단계 수정 4차(v0.6.4-phase6) 이력 — 로비를 GRID 전투 맵과 확실히 다른 밝은 미래형 실내 아트리움 "PULSE NEXUS"로 재디자인**
- **한석님 지적**: "아니 실제 맵이랑 다르게 만들어달라고 로비를" — v0.6.3 다크 슬레이트 홀(바닥 #1E293B · 벽 #0F172A · ClockTime 0 · 직사각형 104×84)이 GRID(바닥 #1E293B · 경계벽 #0F172A · 2층 #1D4E73 · 직사각형 160×112)와 같은 계열로 보였습니다. 원래 요구 9개는 전부 유지하고 로비 전용 아이덴티티를 최우선으로 다시 디자인했습니다.
- **형태 (원형 아트리움)**: `Config.Lobby` — `AtriumRadius = 58`(지름 116) 원형 펄 바닥(`Hub_Floor` Cylinder · #E2E8F0 · 윗면 Y=0) + `AtriumSegments = 12`각 화이트 원주 외벽(`Hub_Wall_01..12` · 반지름 57.2 · 30° 간격 · 높이 28 · #F8FAFC · 원주 접선 회전) + 화이트 기둥 4(`Nexus_Pillar_*` · 반지름 42) + 벽면 네온 트림 4(`Nexus_Trim_*` #38BDF8/#22D3EE). `Size = 120×30×120`.
- **천장**: 하늘빛 유리 스카이라이트(`Nexus_Skylight` Cylinder · **Glass** · #BAE6FD · Transparency 0.45 · 지름 112 · Y 29.4) + 화이트 구조 리브 6(`Nexus_Rib_*` 3×3 격자 · Y 28.6).
- **밝은 낮 조명 (`Config.Lighting.Lobby`)**: Brightness **2.8** · ClockTime **12**(≠ 0) · Ambient **{0.62, 0.70, 0.80}** · OutdoorAmbient **{0.70, 0.78, 0.88}** · FogColor {0.72, 0.86, 0.96} · FogEnd **100000** · `PulseLobbyAtmosphere` Density **0.05**(맑고 옅게). **매치(GRID) 조명 프리셋은 그대로**(Brightness 2 · ClockTime 14 · Ambient 0.35/0.39/0.47).
- **중앙 에너지 코어 + 흰 PULSE 간판** — 흰 원형 베이스(반지름 8 · 단단함) + `Core_GlowBase`(`CoreLight` PointLight · 이 로비의 **유일한 PointLight** · Range 44 · Brightness 2.4) + 2중 발광 기둥 + 기울어진 홀로그램 링 2 + 흰 간판 `Sign_Pulse`(Surface="Pulse" · 글자 #0369A1 · 외곽선 #38BDF8).
- **4모드 독립 홀로그램 키오스크** — 발판 반지름 38 · 키오스크 반지름 44: **개인전 FFA**(#38BDF8 · −38° · 발판 (−23.395, 0, −199.944) · 반경 4.0) · **1대1 Duel**(#A78BFA · 0° · 단상 `Terminal_Duel_Platform` 윗면 0.5 위 (0, 0.5, −208) · 반경 3.4) · **2대2 Duo**(#34D399 · +38° · (23.395, 0, −199.944) · 반경 4.0) · **연습장 Practice**(#F59E0B · 90° 동쪽 (38, 0, −170) · 반경 3.8 · 흰 기둥 2 + 상단보 + 발광 아치 게이트 · 안내판 서쪽향). 일반 터미널 = 흰 받침(`Portal_<모드>_Base`) + 네온 홀로그램 패널(`PortalGlow_<모드>`) + 흰 캡(`Portal_<모드>_Cap`) + 흰 안내판(`PortalSign_<모드>`). 진입 = `SelectMode`만(자동 시작 금지) · 선택 강조는 패널·발판 투명도(선택 0.12/0.08 ↔ 기본 0.52/0.34)로 합니다.
- **전시 구역 (서쪽 · 구매·스킨·가격·장착 없음)** — 무기 3종 = 흰 페데스탈(높이 1.2 · X=−44 · Z=−194/−170/−146) + **투명 유리 진열 케이스**(`Case_*_Back`/`Case_*_Top` Glass #BAE6FD Transparency 0.6 · 앞은 열림) + 조형물 11파트 + 흰 이름표(`WeaponSign_*` · Rotation Y 90). 캐릭터 전시 = 흰 원형 스테이지(반지름 4 · 윗면 0.5) + 하늘빛 링 조명(`Stage_Halo` Neon 원판 + `Stage_HaloCore` 흰 원판 + `Stage_GlowRim`) + 흰 이름표 `Stage_Sign`("캐릭터 전시").
- **바닥 인레이 · 안내** — 동심원 인레이 3겹(#7DD3FC · #38BDF8 · #22D3EE · 링 모양) · 코어 → 6방향 방사형 발광 스트립 6(`Decor_Spoke_*` · 청록/블루 Neon) · 터미널 앞 V자 화살표 8막대(`Decor_Arrow_*`) · 남쪽 스폰 원판/림(중심 Z −144 · 반지름 8.6 · 8자리).
- **3D 현황판** — 흰 프레임·받침(34.24, 6.4, −138.88 · Rotation Y −108 → 스폰을 바름) + 짙은 남색 화면 `LobbyBoard_Screen`(#0B1626 · 가독성용 · Surface="Board") · 실제 세션 데이터 유지.
- **3D 간판·이름표 색 (`Config.UI`)** — `LobbySignTextColor #0B1220` · `LobbySignSubTextColor #334155` · `LobbyLabelBackdropColor #F8FAFC`(흰 바탕 + 짙은 글씨 + 강조색 테두리). 화면 UI 오버레이(다크 글래스 + 파랑/청록 네온 테두리)는 그대로 유지.
- **파트 예산**: 정확히 **114파트**(105~130 · `MaxLobbyStageParts = 130`). 단단한 파트 **23개**(Floor 1 · Wall 12 · Pillar 4 · CoreBase · Platform · Stage · Pedestal 3) / 장식 **91개**(CanCollide·CanQuery·CanTouch=false · CastShadow=false). `Config.MapMaterials`에 `Glass` 추가.
- **유지**: 로비 걷기/달리기(16↔22 · PC Shift · 모바일 `달리기` 토글) · 점프 · 조이스틱 · 전투 차단(`NOT_IN_MATCH`) · `CameraController` 추적·리스폰 재연결 · `LobbyController` 오버레이(상단 `PULSE` 배지 · 좌측 연습장·전적·사운드 · 좌하단 상태 카드 · 우하단 `PLAY`) · 매치 HUD · 서버 권한 구조(`MatchService`·`LobbyService`·`ActionService`·`EnergyService`·`CombatService`·`ScoreService`) · GRID 맵·GRID 조명 · `Workspace.PulseLobbyStage`/`Workspace.PulseGridMap` 별도.
- **검증**: 자동 테스트 7개 실행기 **2,573 통과 / 0 실패** — 설정 정합성 **1,104**(+project.json 4) · 이동·대시 177 · 에너지·실드 277 · 전투 281 · 매치 319 · 완성도 129 · 수정 검증 **282**(+21). `luau-compile` 31파일 오류 0(26 KLOC → 826 KB) · `luau-lsp analyze` strict 진단 0 · `rojo build` → `Pulse.rbxlx` **751,759 bytes** · `PULSE-phase6.zip` 재생성(46파일 · 약 621,300 bytes · 약 607 KB). Studio 미검증 항목은 아래 6단계 표와 같습니다(실제 아트리움 조명·회전 파트 방향·Glass 케이스 시인성·실기기 터치).

**6단계 수정 3차(v0.6.3-phase6) 이력 — 로비를 PULSE만의 "미래형 실내 3D 에너지 허브"로 전면 재설계**
- **실내 홀 (`Config.Lobby` · `MapService.buildLobbyStage`, `Workspace.PulseLobbyStage` 104파트 · `MaxLobbyStageParts = 130`)** — GRID 북쪽 밖 `Center = (0, 0, −170)` 104×84 다크 슬레이트 홀(바닥 윗면 Y=0 · 천장 프레임 Y=28~30). 바닥 패널 격자 6 · 외벽 4면(높이 28) · 벽면 네온 트림 8(파랑 #38BDF8 / 청록 #22D3EE) · 기둥 4 · 천장 들보 4 + 조명 리브 4 · **중앙 거대 에너지 코어**(원형 베이스 + 2중 발광 기둥 + 기울어진 네온 링 2 + `CoreLight`) + 코어 상단에 떠 있는 **`PULSE` 로고**(SurfaceGui) · 바닥 에너지 라인 6(코어 → FFA/1대1/2대2/연습장/전시/스폰) + 스폰 링. **단단한 파트(CanCollide=true)는 Floor · Wall · CoreBase · Platform · Stage · Pedestal 11개뿐**이고 나머지 93파트는 `CanCollide=false · CanQuery=false · CanTouch=false · CastShadow=false`입니다.
- **4모드 독립 터미널 + 연습장 입구 (모드 색 포인트)** — 각 터미널 = 기둥 2 + 상단보 + 발광 패널(PortalGlow · PointLight) + 발판(PortalPad) + 다크 안내판(SurfaceGui) 6파트. 북서 **개인전 FFA**(#38BDF8, (−26,0,−200)) · 북쪽 중앙 **1대1 Duel**(#A78BFA, 단상 위 (0,0.6,−204)) · 북동 **2대2 Duo**(#34D399, (26,0,−200)) · 동쪽 벽 **연습장 입구**(#F59E0B, (42,0,−170) · 서쪽을 향한 아치, 안내판 `연습장` / `무기·이동 자유 연습`). 발판 진입은 `SelectMode`만 보내고(1초 쿨다운 · **자동 시작 금지**), 선택된 터미널만 `MapService.setLobbyPortalSelected`로 밝게 강조합니다.
- **전시 구역 (서쪽 · 구매·스킨·가격·장착 절대 없음)** — **무기 3종 페데스탈**: `BLASTER`(시안 #22D3EE · 3파트) · `RAPID`(블루-화이트 #38BDF8/#F8FAFC · 4파트) · `CHARGER`(보라-시안 #A78BFA/#22D3EE · 4파트) 미니멀 3D 조형물 + 이름표 SurfaceGui(큰 글씨 + 한글 설명 + 강조색). **캐릭터 전시 플랫폼**: 발광 원형 단(반지름 4 · 단단함 · 올라가 설 수 있음) + 네온 림 + 스포트라이트 프레임 + `캐릭터 전시` 이름표. 순수 시각 전시만 합니다.
- **로비 달리기 (Sprint) 허용** — `Config.getPhaseUiPolicy(phase)`에 `SprintEnabled` 추가(로비·InProgress true · 카운트다운/결과 false). 서버 `ActionService.setLobbySprintChecker`(init.server 연결)가 로비(Idle/Waiting/Returning)에서 **Sprint만 허용**(걷기 16 ↔ 달리기 22)하고 **대시·실드·발사·무기 교체·충전은 계속 `NOT_IN_MATCH`**로 차단합니다. 클라이언트 `InputController.setSprintEnabled` + PC Shift 유지 + **모바일 작은 달리기 토글 버튼(`SprintButton`)** — `Config.computeSprintButtonRect`가 배치(로비 가로: 점프 바로 위 · 로비 세로: 왼쪽 아래 · 매치 가로: 실드 위 · 매치 세로: 실드 왼쪽)를 계산해 5개 해상도에서 겹침 0. 로비에서 달려도 매치는 자동 시작되지 않습니다.
- **로비 UI (`LobbyController`) — 파랑/청록 네온 테두리 다크 글래스** — 상단 왼쪽 **PULSE 로고 배지**(`LogoBadge`) · 왼쪽 슬림 아이콘 열(연습장 · 전적 · 사운드) · 좌하단 상태 카드(**선택 모드** `개인전 · FFA` 모드 색 + 설명 · **`대기 중 N / M명`** · **`경기 시작까지 N초`** · 피드백) · 우하단 **`PLAY` 버튼**(시안 #22D3EE → 블루 #3B82F6 UIGradient · 참여 중엔 빨간 `참여 취소`) · 전적 팝업. 조작법 안내·이동 상태 문구·가짜 상점/보상/젬/랭킹 없음. 3D 현황판(`♛ 대기 현황` · 세션 기록 상위 5명) 유지.
- **실내 조명 (`Config.Lighting.Lobby`)** — Brightness 2.2 · ClockTime 0 · Ambient {0.28,0.38,0.54} · OutdoorAmbient {0.22,0.32,0.48} · FogColor {0.05,0.12,0.22} · 은은한 실내 안개(`PulseLobbyAtmosphere` Density 0.18). 매치(GRID) 조명은 기존 값 그대로 전환합니다.
- **유지**: v0.6.1/v0.6.2 수정 전부 — 로비 자유 이동(조이스틱·점프·WASD), `CameraController` Custom·Humanoid 추적(고정 카메라 없음)·리스폰 재연결·로비 복귀, 하단 중앙 에너지 HUD, 3D 현황판·전적·음소거 토글, 조작법/이동 상태 문구 0.
- 검증: 자동 테스트 7개 실행기 **2,534 통과 / 0 실패** — 설정 정합성 **1,090**(+project.json 4) · 이동·대시 177 · 에너지·실드 277 · 전투 281 · 매치 319 · 완성도 **129** · 수정 검증 **261**. `luau-compile` 31파일 오류 0 · `luau-lsp analyze` strict 진단 0 · `rojo build` → `Pulse.rbxlx` **739,584 bytes** · `PULSE-phase6.zip` 재생성(46파일 · 약 585 KB). Studio 미검증 항목은 아래 6단계 표와 같습니다(실제 조명·배치 감각·실기기 터치).

**6단계 수정 2차(v0.6.2-phase6) 이력 — 로비를 "밝은 주간 3D 광장형 허브"로 리디자인 (참고 사진의 분위기를 PULSE 오리지널로 재해석)**
- **광장 (`Config.Lobby` · `MapService.buildLobbyStage`, `Workspace.PulseLobbyStage` 84파트 · 예산 80~110)** — GRID 북쪽 밖 `Center = (0, 0, −170)` 96×70 광장. 밝은 회색 콘크리트 바닥 · 안쪽 석재 타일(4) · 가운데 계단 플랫폼(0.4 간격 2단, 윗면 Y=1.2) · 큰 석재 게이트 4(타워 2·상인방·캡) · 게이트 위 떠 있는 **`PULSE` 간판**(SurfaceGui, 시안 볼드 + 보라 외곽선) · 저폴리 나무 6그루(18파트) · 나무 크레이트 7개 · 원경 건물 4 + 안테나 타워 2 · 오른쪽 3D 대형 현황판(2파트) · 낮은 석재 화단 턱 4면(Curb) + 투명 경계 가드 4면(Guard, 높이 10) · 바닥 스폰 링/포탈 안내 스트립 5. **단단한 파트(CanCollide=true)는 Floor·Step·Guard·Curb 12개뿐**이고 장식·원경 72개는 `CanCollide=false · CanQuery=false · CanTouch=false · CastShadow=false`입니다.
- **포탈 4종 (모두 실제 선택 가능 · 안내판 SurfaceGui: 모드명 + 짧은 설명)** — 왼쪽 파랑/시안 **개인전 FFA**(#38BDF8, "빠르게 전투를 시작하세요!") · 가운데 보라 **1대1 Duel**(#A78BFA, 계단 플랫폼 위 아치, "실력으로 승부하세요!") · 오른쪽 초록 **2대2 Duo**(#34D399, "팀원과 함께 승리를!") · 오른쪽 앞 주황/앰버 **연습장 Practice**(#F59E0B, 아담한 4번째 포탈, "혼자 자유롭게 연습하세요!"). 포탈마다 네온 아치 3 + 발광 패널(PortalGlow · PointLight) + 바닥 발판(PortalPad) + 다크 안내판.
- **포탈 진입 = 모드 선택만 (매치 자동 시작 금지)** — `init.client`가 0.2초 간격으로 `LobbyController.pollPortal`을 불러 `Config.findLobbyPortal`(발판 반경·높이)로 판정하고, 들어오면 `LobbyRequest` `SelectMode`만 1건 보냅니다(1초 쿨다운 · 같은 포탈 재요청 없음). 실제 참가는 우하단 **`▶ 게임 시작`** 버튼(참여 중이면 빨간 `참여 취소`)으로만 합니다. 선택이 바뀌면 서버 `MapService.setLobbyPortalSelected`가 그 포탈만 밝게 강조(발광 패널·발판 투명도↓, 조명 밝기↑, 속성 `LobbyPortalSelected`)하고 상태 카드·현황판이 갱신됩니다.
- **3D 현황판 (`대기 현황`)** — 다크 슬레이트 프레임 + 노란 헤더 `♛ 대기 현황`(SurfaceGui). `LobbyController`가 서버 스냅샷의 실제 값만 표시합니다: 대기 인원 `N / 최대`·참가자 이름·팀 색 + **현재 서버 세션 누적 처치/승 상위 최대 5명**(기록이 없으면 `경기 기록 없음`). 세션 기록은 `DataService.buildSessionRecords`(이번 서버 세션의 메모리 프로필 — DataStore 실연동 없음)가 `MatchState.SessionRecords`로 실려 옵니다.
- **가벼운 UI 오버레이 (`Config.computeLobbyLayout`)** — 왼쪽 세로 슬림 아이콘 열 3개(**연습장** = Practice 빠른 선택 · **전적** = 세션 승·패·처치·사망 팝업 토글, 닫기 버튼 포함 · **사운드** = `SoundService.setMuted/toggleMuted` 실제 음소거) · 좌하단 슬림 상태 카드(PULSE · 대기 인원 · 선택 모드 설명 · 카운트다운 · 피드백) · 우하단 노란/앰버 `▶ 게임 시작` 버튼. 상단 가운데 큰 패널 없음(이전 왼쪽/오른쪽 패널·펄스 링 제거). 로비 터치 조이스틱·점프는 하단 중앙 고정(`InputController.setLobbyLayout`)이고 800×420 · 844×390 · 667×375 · 390×844(세로) · 1280×720 모두 **겹침 0**을 자동 테스트로 확인합니다. 가짜 상점·보상·젬/재화 바·주간 랭킹은 넣지 않았습니다.
- **조명 전환 (`Config.Lighting` · `MapService.setLobbyLighting`)** — 로비면 밝은 주간 조명(Brightness 3 · ClockTime 14 · 밝은 Ambient/OutdoorAmbient · FogColor 하늘색 · `PulseLobbyAtmosphere` Atmosphere)을 적용하고, 매치(GRID)면 기존 아레나 조명(Brightness 2 · Ambient 0.35/0.39/0.47 · OutdoorAmbient 0.5/0.55/0.62 · Atmosphere 제거)으로 되돌립니다. 리스폰·로비 복귀 때도 `MatchService.onChanged`에서 함께 전환하며 모두 pcall로 스텁 안전합니다.
- **기존 v0.6.1 수정 100% 유지** — 로비 WASD·모바일 조이스틱·점프 자유 이동, `CameraController` Custom·Humanoid 추적(고정 카메라 없음), 매치 시작 시 GRID 전환·리스폰 재연결·로비 복귀, 하단 중앙 에너지 HUD, 이동 상태·조작법 안내 문구 없음.
- 검증: `tests/fix_verify_test.luau` **191항목**(+89: 광장·포탈 4종·포탈 선택 자동 시작 금지·가짜 상점/랭킹 없음·세션 기록 현황판·음소거 토글·UI 겹침 0·조명 전환) + 설정 정합성 **1,074항목**(+9) + 나머지 5개 실행기 유지 = **2,445항목 통과 / 0 실패**. `luau-compile` 오류 0 · `luau-lsp analyze` strict 진단 0 · `Pulse.rbxlx` 재빌드(705,313 bytes) · `PULSE-phase6.zip` 재생성(46파일 · 약 556 KB).

**6단계 수정(v0.6.1-phase6) 이력 — 한석님이 Studio에서 플레이해 보고 짚은 5가지**

**6단계 수정(v0.6.1-phase6) 이력 — 한석님이 Studio에서 플레이해 보고 짚은 5가지**
- **로비 자유 이동**: 로비(Idle/Waiting/Returning)에서 WASD·모바일 조이스틱·점프로 무대(반지름 12)와 넓은 데크(40×36) 위를 자유롭게 걷고 뜁니다. 데크 4면 경계 가드(높이 10, 점프로 넘어갈 수 없음)로 GRID 방향·맵 밖 이탈을 막고, 만약 떨어지면 서버 Heartbeat가 로비 스폰으로 복구합니다. 로비에서는 이동만 허용하고 대시·실드·공격·무기 교체·달리기 요청은 클라이언트에서 숨김/차단, 서버 `setParticipantChecker`도 계속 `NOT_IN_MATCH`로 거부합니다. 모바일은 로비 패널 사이 가운데 아래에 조이스틱·점프만 표시합니다. 매치 시작(Starting/Countdown) 입력 잠금·InProgress 해제·결과 화면 입력 차단·로비 복귀 후 재이동은 `Config.getPhaseUiPolicy(phase)` 한 곳에서 정합니다.
- **카메라 오류 수정**: 로비의 `Scriptable` 고정 환영 카메라를 제거하고 `CameraController`(신규)가 항상 `CameraType = Custom · CameraSubject = 현재 캐릭터 Humanoid`로 추적합니다. `CharacterAdded`마다 새 캐릭터로 재연결(리스폰·서버 `LoadCharacter` 대응), 단계 전환마다 `ensureFollow()`로 다시 연결합니다.
- **에너지 HUD 하단 중앙**: `EnergyBarHolder`를 `AnchorPoint (0.5, 1)` · `Position (0.5, 0, 1, -여백)`로 하단 중앙에 배치합니다. `Config.computeEnergyHudLayout(화면 폭·높이·터치 여부·배율)`이 조이스틱과 공격 버튼 사이 안전 폭을 계산합니다(800×420 폭 272 · 844×390 폭 300 · 667×375 폭 213 · 세로 390×844는 버튼 줄 위로 올림). 버전·상태 문구(`StatusLabel`)는 위쪽 중앙으로 옮겼습니다.
- **이동 상태 문구 삭제**: HUD의 `이동: 걷기 / 달리기 / 대시 / 공중` 라벨(`MovementLabel`)과 `HudController.setMovementState`를 제거했습니다(이동·속도·대시·달리기 기능은 그대로).
- **조작법 안내 전부 삭제**: PC 키 안내(`KeyHintLabel`), `대시: 가능 (Q / 대시 버튼)`·`실드: 가능 (E / 실드 버튼)`의 키 안내 문구, 로비 힌트 2종(`HintLabel`·`LobbyHint`)을 제거했습니다. 기능 상태 표시(`대시: 가능`·`충전 중 (A +30/s)` 등)·모드 설명·버튼 라벨·킬 피드·에너지 수치/게이지는 유지합니다.
- 검증: 새 `tests/fix_verify_test.luau` + `run_fix_verify_test.py` **102항목** 추가, 기존 6개 실행기 2,245항목 유지(버전 기대 문자열만 `0.6.1-phase6`으로 갱신) = **2,347항목 통과**. Luau 컴파일 오류 0 · `luau-lsp analyze` 진단 0 · `Pulse.rbxlx` 재빌드 · `PULSE-phase6.zip` 재생성.

PULSE는 펄스 에너지(최대 100)로 **대시(25)** 와 **실드(40)** 를 쓰고, 성격이 다른 **무기 3종(BLASTER · RAPID · CHARGER)** 으로 싸우는 Roblox 3D 멀티플레이 경쟁 게임입니다. 모바일을 우선 설계하고 PC도 함께 지원합니다.

**6단계에서 새로 동작하는 것**

- **로비 3D 전시 무대 (`Config.Lobby` · `MapService.buildLobbyStage` · `LobbyController`)** — GRID 북쪽 밖 `Workspace.PulseLobbyStage`(파트 18 + 앵커 1 · 발광 원판 24 지름 · 네온 링 · 내부 원판 · 배경 패널+펄스 라인 3 · 조명 기둥 4 + 중심 조명). 로비 상태(Idle/Waiting/Returning)일 때만 보이고, 서버가 캐릭터를 무대 8자리(`MapService.getLobbySpawnPoint`)에 세우고, 6단계 수정부터는 로비에서도 자유 이동하며 `CameraController`가 플레이어를 3인칭 추적합니다. **로비 UI v6**: 왼쪽 패널(348×380)에 PULSE 로고(UIStroke)+펄스 라인 장식(움직이는 점) · 모드 2×2(150×50) · 선택 모드 설명 · **PLAY(190×58) 펄스 링 모션** · 연습장(114×58) · 참여 취소(312×42), 오른쪽 열(164)에 대기 인원·**이름 목록(최대 8명 · 내 이름 ▶ 강조 · 팀 표시)**·카운트다운·모드 요약. 가운데는 3D 캐릭터가 보이는 투명 영역.
- **GRID 시각 개선 (`Config.Maps.GRID.Parts`, 구성 58 · 전체 70파트)** — 구조·치수·콜리전·스폰·충전 구역·레이캐스트 판정은 그대로. 추가 장식 16개(전부 `Solid=false` → CanCollide/CanQuery/CastShadow 없음): 경계 에너지 배리어 패널 4(남북 시안 · 서 보라 · 동 주황) · 중앙 광장 테두리 네온 4 + 엠블럼 2 · 2층 가장자리 스트립 2 · 램프 입구 가이드 4(좌 보라/우 주황). 2층 바닥 색 구분(#1D4E73) · 램프/기둥 Metal · 크레이트 #155E75 · 좌우 네온 좌 보라/우 주황 · 스폰 원판 색 순환 + `S1..S8` 라벨 · 충전 구역 라벨 UIStroke 통일. `Config.Match.MaxGridTotalParts = 70`으로 전체 파트 예산을 `validate()`가 검사합니다.
- **캐릭터 애니메이션 (`AnimationController` 신규)** — Roblox 기본 `Animate`는 그대로 두고, `Humanoid.StateChanged`로 착지·점프·낙하를 읽어 절차적 연출(착지 먼지 링 등)로 연결. `Config.Animations` 11키는 **기본 전부 빈 문자열**이며, 권한 확인된 `rbxassetid://숫자`를 넣으면 pcall로 로드·재생합니다(없거나 실패해도 게임 계속). 리스폰 시 이전 연결을 정리하고 재바인딩합니다.
- **무기·충전 연출 (`EffectsController` 확장·파트 풀)** — 빔·구·링·잔상 파트를 재사용하는 풀(활성 상한 40 · 총량 56 · 한도 초과 시 생략) · 카메라 기준 240 studs 넘는 이펙트 생략. BLASTER 빔+총구 섬광 · RAPID 짧고 가는 연속 빔(카메라 흔들림 없음) · CHARGER 강한 빔+총구 링/코어 · **충전 중 총구 발광**(`setChargeVisual`: 비율 0→1 크기 0.35→1.4 · 게이지 색→완충 색 · 완충 반짝임, 취소/발사 시 즉시 제거). 히트 스파크(피해 40 이상은 링) · 처치 폭발 3단 · 피격 화면 플래시 · 충전 구역 발밑 펄스 링 · 리스폰 링. 모두 서버 판정 피드백 이후에만 표시.
- **에너지·실드 연출** — 에너지 게이지 lerp + 구역 충전 중 바 맥동(값 변경 시에만 UI 갱신). 대시는 캐릭터당 1개 Trail 재사용 + 잔상 파트 3개 + Highlight. 서버 실드에 **테두리 링 파트(`PulseShieldRing`)** 를 추가하고, 발동 확장 링 · 종료 축소/페이드 링 · 차단 파문(구+링)을 클라이언트가 그립니다.
- **사운드 시스템 (`SoundService` 신규 · `Config.Sounds` 17키)** — 2D 사운드 + SoundGroup(효과음/음악). **기본 `SoundId = ""`(무음)** 이고 값이 없으면 Sound 인스턴스도 만들지 않고 건너뜁니다. 권한 확인된 ID를 넣으면 항목별 **Cooldown + 인스턴스 풀(최대 2)** 로 겹침을 막고, 볼륨은 0~1로 클램프(`MasterVolume × SfxVolume｜MusicVolume`). 로비 BGM · 버튼 클릭 · 카운트다운 · 경기 시작 · 무기별 발사음(`Fire_BLASTER/RAPID/CHARGER`) · 완충 · 명중 · 대시 · 실드 발동 · 실드 차단 · 처치 · 리스폰 · 결과(승리/패배/무승부·연습·중단) 연결. 넣는 법은 아래 **2-1 사운드·애니메이션 에셋 넣기**.
- **HUD·UI 완성도** — **HUD 중복 생성 방지**(기존 HUD 재사용 가드 + 잔여 `PulseHud` 정리 · `ResetOnSpawn=false`). 모바일 겹침 방지 폭 조정(킬 피드 220 · 하단 상태 260 · 매치 정보 228 · 알림 420) · 모바일 대시/실드 라벨 `TextScaled` · 결과 제목 UIStroke · `상대 이탈로 종료` 문구 · 버튼 클릭음.
- **멀티플레이 안정성** — **1대1·2대2 이탈 규칙(6단계 신규)**: Starting/Countdown/InProgress 중 이탈 → 이탈자 제거, 1대1은 남은 플레이어(팀) 승리, 2대2는 남은 팀 승리(남은 사람이 1명이어도), `reason = "OpponentLeft"` · ranked · 남은 참가자 전적 1회 · 이탈자 전적 없음(개인전·연습장 인원 미달 중단과 Waiting 대기 규칙 유지). **멱등 endMatch**(재호출 NotRunning · 결과/전적 1회 가드) · **리스폰 토큰**(중복 예약 거부 · 종료/퇴장 시 취소) · 동시 처치 순차 원자 처리 · 로비/카운트다운/결과에서 참가자 외 전투 입력 전부 차단(`ActionService.setParticipantChecker` InProgress 전용) · `init.server` 매치/플레이어 상태 **변경분만 전송**.
- **모바일 최적화 실측 (`run_polish_test.py`)** — 8명 FFA 1판 503틱 **6.4 ms**(틱당 12.7 µs) · 벤치 11판 3,464틱 **47.6 ms**(틱당 **13.7 µs**) · 서버 전투 틱에서 인스턴스(파트) 생성 **0개** · 상태 알림 1,929회 · 이펙트 파트 풀(상한 40/56 · 컷오프 240) · 파티클 0.
- **자동 테스트 7종 합계 2,445 통과 / 0 실패** — 기존 6종(1,074 · 177 · 277 · 281 · 319 · 126) + `fix_verify_test.luau` 191항목(v0.6.2 광장 로비 검증 포함).

**5단계에서 동작하던 것 (요약 — 그대로 유지)**

- **GRID 3D 경기장 (`MapService.buildGridMap`, `Workspace.PulseGridMap`)** — 160×112×32 studs 소형 아레나. 바닥(160×112, 윗면 Y=0) · 외곽 경계벽 4(높이 26, 2층에서도 이탈 불가) · 남북 **2층 전망대 2**(윗면 Y=14) · **램프 4**(경사 30.26°) · 2층 난간 10 · 엄폐물(광장 커버 4 · 기둥 6 · 통로 배리어 4 · 측면 크레이트 4) · 네온 장식 스트립 4 — 구성 파트 **42개**(바닥·스폰 표시·충전 원판 포함 약 50개, 모바일 최적화). 스폰 8곳은 바닥 표시 원판(`SpawnPad_1..8`, 시각 전용)으로 분산 배치, 충전 구역 A(중앙)·B(좌)·C(우)은 GRID 안에서 기존 `EnergyService` 판정과 그대로 연결됩니다. 엄폐물·벽은 모두 Anchored · CanCollide라 기존 `RespectCanCollide` 레이캐스트가 벽 너머 공격을 막습니다.
- **게임 모드 4종 + 승리 조건 (`Config.Modes` · `Config.Match`)** — **개인전 FFA**(2~8명) · **1대1 DUEL**(정확히 2명 · TeamA/B) · **2대2 TEAM2V2(Duo)**(정확히 4명 · 2명씩 두 팀) · **연습장 PRACTICE**(1명 · 시간·점수 제한 없음 · 리스폰 1초 · 전적 미기록). 경쟁 3모드는 모두 **경기 시간 180초(3분) · 목표 점수 15점 · 처치 1점(`KillPoints = 1`) · 리스폰 3초**. 목표 점수 선도달 시 즉시 승리(`ScoreLimit`), 시간 종료 시 점수 높은 쪽 승리(`TimeUp`), 동점이면 **무승부**.
- **매치 상태 8단계 (`MatchService`)** — `Idle`(대기) → `Waiting`(로비 대기 · 인원 확인) → `Starting`(경기 준비: 팀 배정 · 스폰 지정 · 상태/무기/에너지 초기화) → `Countdown`(3초 카운트다운 · 이동 고정) → `InProgress`(경기 진행) → `Ended`(경기 종료: 최종 점수·승패 결정) → `Result`(결과 표시 · 10초 자동/버튼) → `Returning`(로비 복귀). 인원이 부족하면 자동으로 시작하지 않고 대기 유지, 인원이 충족되면 서버가 자동으로 카운트다운을 시작합니다.
- **팀 배정 · 팀킬 방지** — 2대2는 참가 순서대로 자동 2:2(TeamA/TeamB), 1대1은 A/B. 같은 팀은 `findTarget` 대상 탐색에서 제외하고, 사선에 아군이 먼저 걸리면 `requestFire`가 `FRIENDLY_FIRE`로 요청 자체를 거부(에너지 미소모 · 피해 0 · 발사 없음), `validateHit`도 같은 팀이면 `(false, 0, FRIENDLY_FIRE, false)`. 개인전·연습장은 팀이 없어 적용되지 않습니다. 리스폰해도 팀 유지, 진행 중 끊겼다 같은 UserId로 돌아오면 팀·점수·스폰 복구.
- **리스폰 시스템** — 처치되면 모드 `RespawnSeconds`(3초 · 연습장 1초) 뒤 자동 리스폰. 위치는 `chooseRespawnSpawn`이 **적(상대 팀·개인전 전원)과 가장 먼 스폰**을 선택(`Config.Match.RespawnMinEnemyDistance = 24`). 리스폰 시 에너지·실드·무기 상태 초기화(충전 취소·쿨다운 정리), 경기 종료 시 리스폰 예약 제거.
- **로비 · 경기 HUD · 결과 UI (모바일 가로·PC 공통)** — `LobbyController`: 모드 4종 선택(선택 모드 강조) · 현재 선택 모드 설명 · 대기 인원/최소·최대 · 카운트다운 · **PLAY** · **연습장 입장** · **참여 취소**. `HudController` 추가: 왼쪽 위 **매치 정보 줄**(모드 · 남은 시간 · 개인전 `점수 N / 15 · 순위` 또는 팀전 `우리 팀 N : M 상대 팀`) · 가운데 큰 **카운트다운 숫자**. `ResultController`: **승리/패배/무승부**(연습 완료·경기 중단 별도) · 최종 점수 · 플레이어별 **처치 · 사망 · 연속 처치(최고) · 점수** 표 · **로비 복귀** · **다음 경기**.
- **로비 보안 (`LobbyService` · `LobbyRequest` RemoteFunction)** — 모든 로비 요청을 서버가 검증: 허용된 모드(`Config.Modes`)만, 요청 표·payload 허용 키만(`team`·`score`·`kills`·`teamId` 등 조작 필드 즉시 `INVALID_PAYLOAD`), `clientTime` NaN/Inf 거부. 경기 진행 중에는 **참가자만** 행동 요청 허용(관전자 `NOT_IN_MATCH`), 종료 후 공격·충전 요청 차단(`NOT_IN_MATCH`), `CharacterAutoLoads = false`로 입장·부활을 서버가 직접 관리.
- **4단계 유지** — 무기 3종·서버 전투 판정·실드 연동·처치/점수·킬 피드·이동/대시/실드/에너지·충전 구역·모바일/PC 조작 모두 그대로 동작합니다.

**4단계에서 실제로 동작하는 것 (요약)**

- **무기 3종 (전원 동일 성능 · 강화 필드 없음)** — **BLASTER**(균형: 사거리 120 · 2.5/s(0.4초) · 피해 25 · 에너지 5) · **RAPID**(연사: 사거리 55 · 10/s(0.1초) · 피해 8 · 에너지 3 · 확산 3.5°) · **CHARGER**(충전: 사거리 200 · 0.8/s(1.25초) · 에너지 15 · 1.2초 충전 → 최소 20 / 풀 충전 60 · 충전 중 이동 속도 ×0.8)
- **서버 권위 발사 판정 (`CombatService.requestFire`)** — 토큰 버킷(초당 20) → 캐릭터·생존·매치 진행 → **무기별 쿨다운**(교체로 우회 불가) → 방향 검증(NaN/Inf/0/과대 길이 거부·단위 벡터 정규화) → 에너지 확인·차감 → 서버 충전 비율 → **서버 결정적 확산** → **벽/장애물 레이캐스트**(캐릭터 제외 · `RespectCanCollide`로 충전 구역·실드 비충돌 → 벽이 플레이어보다 먼저 맞으면 피해 0) → 대상 탐색(조준선 2.4 studs 안 가장 가까운 다른 생존 플레이어 · 본인 제외) → `validateHit` → `Humanoid:TakeDamage(damage)`
- **CHARGER 서버 충전** — `ChargeStart` 때 서버가 시작 시각을 기록(클라이언트 시각·`charge` 값 불신). `Fire` 때 `(지금 − 시작) / 1.2초`를 0~1로 클램프해 피해(20 → 60, 제곱 곡선: 25%→22.5 · 50%→30 · 100%→60)와 단계(0·1단계·2단계·완충)를 계산. 무기 교체·취소·대시·사망·퇴장 시 충전 취소 + 이동 속도 원복
- **실드 연동** — 실드 활성 중 대상은 피해 0 · `blocked = true` · `SHIELD_BLOCKED`. **공격자**에게 `ShieldBlocked(role="attacker", "실드에 막힘!")`, **방어자**에게 `ShieldBlocked(role="defender", "공격 방어!")` 피드백 + 방어 기록(`shieldBlocks`). 실드가 끝나면 정상 피해
- **처치·점수 (`ScoreService`, 신규 · 서버 관리)** — 플레이어별 `kills` · `deaths` · `score`(처치 100) · `streak` · `maxStreak` · `damageDealt` · `shotsFired` · `shotsHit` · `shieldBlocks`. 처치는 `IsDead`로 **1회만** 기록(중복 방지), 자해·자살은 처치/점수/연속 미지급. **킬 피드**(`KillFeed` RemoteEvent) + `Eliminated` 방송 + **경기 종료 통계**(`getSummary` · `snapshotSummary` · `MatchService.getSummary`)
- **요청 검증 (`ActionService`)** — `Fire` payload 허용 키는 **`direction` 하나**뿐. `damage` · `hitPlayer` · `charge` · `energy` 같은 조작 필드는 즉시 `INVALID_PAYLOAD`(에너지·상태 변화 없음). `SwitchWeapon`은 `weaponId`만, `ChargeStart`/`ChargeCancel`은 빈 payload. 잘못된 무기 `INVALID_WEAPON`, 토큰 버스트 `RATE_LIMITED`, 죽은 플레이어 `DEAD`, 캐릭터 없음 `NO_CHARACTER`
- **PC 조작** — WASD · Space(기본), Shift 달리기, Q 대시, E 실드, **마우스 좌클릭 공격**(BLASTER 1발 · RAPID 누르는 동안 0.1초마다 연속 · CHARGER 누르면 충전·떼면 발사), **1/2/3 무기 교체**
- **모바일 조작** — 왼쪽 조이스틱, 오른쪽 점프 · 대시 · 실드(72px) + **공격 버튼(72px, `#EF4444`, 대시 왼쪽 — 비워 두었던 자리)** + **오른쪽 위 무기 칩 3개**(BLASTER/RAPID/CHARGER, 현재 무기 강조)
- **HUD** — 현재 무기 + 공격 상태(준비/쿨다운 N.N초/충전 중 N%/에너지 부족), **CHARGER 충전 게이지**(퍼센트·단계·완충 강조), **`처치 N · 사망 N · 점수 N · 연속 N`**, **킬 피드 3줄**(자동 페이드), **알림 문구**(실드에 막힘!/공격 방어!/피격!/처치!), **히트마커**(명중/처치!). 새 라벨은 `TextScaled`로 모바일 잘림 방지
- **연출 (`EffectsController`)** — 무기별 색·굵기 **발사 빔**(`TracerColor`/`TracerWidth`/`TracerLifetime`) + 총구 섬광, **히트 스파크**, **제거 폭발**, **실드 차단 소구**(`playShieldBlocked` 실제 호출) — 모두 Roblox 기본 `Part`, 외부 에셋 ID 없음
- **3단계 유지** — 실드(40 · 3.5초 유지 + 2.5초 대기 · 3D 실드 구체), 충전 구역 A/B/C(매 프레임 판정 · A 40/s · B·C 30/s · 점유 표시), 2단계 이동·대시·테스트 구역

아직 구현하지 않은 것: 상점·스킨·랭크·공개 매치메이킹, DataStore 실연동(전적은 메모리 프로필만 갱신), 외부 사운드·애니메이션 에셋(구조만 준비 — Config에 권한 확인된 ID를 넣으면 동작), 카메라 흔들림(의도적으로 미구현 — RAPID 연사 중 금지). (로드맵은 [`docs/ROADMAP.md`](docs/ROADMAP.md))

---

## 1. 게임 핵심 설정

모든 수치는 [`src/shared/PulseShared/Config.luau`](src/shared/PulseShared/Config.luau) 한곳에 있습니다.

### 펄스 에너지

| 항목 | 값 |
|---|---|
| 최대 에너지 | **100** |
| 대시 1회 소모 | **25** (`Config.Energy.DashCost`, `Config.Dash`에는 중복 정의하지 않음) |
| 실드 1회 소모 | **40** (`Config.Energy.ShieldCost`) |
| 실드 유지 / 재사용 대기 | **3.5초** / **2.5초** (실드가 끝난 시점부터 대기) |
| 실드 3D 구체 | 지름 **7 studs** · 투명도 **0.55** · `ForceField` + `WeldConstraint` |
| 자동 충전 | 마지막 소모(대시·실드·발사) 후 **2.5초** 뒤부터 **10 / 초** |
| 충전 구역 추가 회복 | **A 중앙 30 / 초**, **B 좌 20 / 초**, **C 우 20 / 초** — 기본 자동 회복(10/s)에 합산 → A 40/s · B·C 30/s |
| 부활 시 에너지 | 100 |

### 무기 3종 (4단계 — 공정 밸런스 · 특징 분리)

| 무기 | 역할 | 피해(최소~최대) | 연사(발/초) | 쿨다운 | 사거리 | 에너지 | 확산 | 충전 시간 | 충전 중 이동 | 빔 색 / 굵기 | DPS(최대) |
|---|---|---|---|---|---|---|---|---|---|---|---|
| **BLASTER** 블래스터 | 균형형 | 25 | 2.5 | 0.4초 | 120 | 5 | 0.8° | — | ×1 | `#22D3EE` / 0.35 | 62.5 |
| **RAPID** 래피드 | 연속 공격형 | 8 | 10 | 0.1초 | 55 | 3 | 3.5° | — | ×1 | `#F59E0B` / 0.2 | 80 |
| **CHARGER** 차저 | 충전형 | **20 ~ 60** | 0.8 | 1.25초 | 200 | 15 | 0.2° | **1.2초** | **×0.8** | `#A78BFA` / 0.6 | 48 |

- **CHARGER 충전 피해 곡선**: `MinDamage 20 + (Damage 60 − 20) × 충전비율^2` (소수 첫째 자리 반올림) → 25% **22.5** · 50% **30** · 100% **60**. 완충 시 `ChargeFullColor`로 강조.
- **전투 공통 (`Config.Combat`)**: 조준 방향 길이 상한 2 · 명중 반경 **2.4 studs** · 충전 단계 경계 25% / 50% / 100% · 무기 교체 대기 **0.2초** · 확산 사용 `SpreadEnabled = true`.
- **점수 (`Config.Scoring`)**: 처치 1회 **100점** (자해·자살은 미지급).
- 무기별 발사 빔 색·굵기·표시 시간은 `Config.Weapons[id].TracerColor / TracerWidth / TracerLifetime`이며 `validate()`가 서로 다른 빔 색·밸런스(연사율·피해량·사거리 순서, DPS 2배 이하, CHARGER 최소 15~35·최대 ≥ 체력 50%)를 검사합니다.

### 실드 · 충전 구역 A/B/C (3단계)

| 구역 | Id | Label | 위치 (X, Z) | 반지름 / 높이 | 추가 회복 | 색 |
|---|---|---|---|---|---|---|
| **A 중앙 광장** | `CenterPlaza` | `A` | (0, 0) | 14 / 10 studs | **+30 / 초** (총 40/s) | `#22D3EE` |
| **B 좌측 통로** | `LeftLane` | `B` | (−36, 0) | 8 / 10 studs | **+20 / 초** (총 30/s) | `#A78BFA` |
| **C 우측 통로** | `RightLane` | `C` | (+36, 0) | 8 / 10 studs | **+20 / 초** (총 30/s) | `#F59E0B` |

- 3단계 테스트 구역(`Workspace.PulseTestZone`, 96×96 → X·Z −48~48) 안에서 실제로 들어가 볼 수 있도록 좌우 구역을 ±36에 두었습니다(높이 10은 구역 안에서 점프해도 판정 유지).
- 실드 균형: 100 에너지로 실드 2회(80)까지, 3회(120)는 불가. 지속 3.5초 + 대기 2.5초 = 최대 6초에 1회.

### 이동 · 펄스 대시 (2단계)

| 항목 | 설정 위치 | 값 |
|---|---|---|
| 걷기 속도 | `Config.Movement.WalkSpeed` | **16** |
| 달리기 속도 | `Config.Movement.SprintSpeed` | **22** |
| 점프 | `Config.Movement.JumpPower` / `UseJumpPower` | **50** / `true` |
| 공중 조작 참고값 | `Config.Movement.AirControl` | 1.0 (참고값, Roblox 기본 캐릭터에 대응 속성 없음) |
| 대시 속도 | `Config.Dash.Speed` | **70 studs/s** |
| 대시 지속 | `Config.Dash.Duration` | **0.2초** (→ 최대 **14 studs**) |
| 대시 쿨다운 | `Config.Dash.Cooldown` | **1.1초** (대시 시작 기준) |
| 벽 앞 안전 거리 | `Config.Dash.WallRayPadding` | **2.5 studs** |
| 공중 대시 | `Config.Dash.AllowAirDash` | `true` |
| 방향 벡터 길이 상한 | `Config.Dash.MaxDirectionMagnitude` | 2 |
| 요청 속도 상한 | `Config.Dash.RequestRateLimit` = `Config.Input.MaxActionsPerSecond` = `Constants.Limits.ActionRefillPerSecond` | **20 / 초** (버스트 20) |
| 대시 에너지 소모 | `Config.Energy.DashCost` | **25** |

`Config.Character.WalkSpeed` · `JumpPower` · `DashDistanceStuds` · `DashDurationSeconds` · `DashCooldownSeconds`는 위 `Movement` · `Dash` 값을 가리키는 **별칭**입니다. `default.project.json`의 `StarterPlayer` 값(`CharacterWalkSpeed 16` · `CharacterJumpPower 50` · `CharacterUseJumpPower true`)도 같으며 `tests/run_config_test.py`가 함께 검사합니다.

### 게임 모드 4종 (5단계 — 매치 흐름 연결)

| 모드 (Id) | 표시 이름 | 인원 | 팀 구조 | 목표 점수 | 시간 제한 | 처치 점수 | 리스폰 |
|---|---|---|---|---|---|---|---|
| **FFA** | 개인전 | 2 ~ 8명 | 팀 없음 | **15점** | **180초** | 1점 | 3초 |
| **Duel** | 1대1 | 정확히 2명 | 2팀 × 1명 (TeamA/B) | **15점** | **180초** | 1점 | 3초 |
| **Duo** (TEAM2V2) | 2대2 | 정확히 4명 | 2팀 × 2명 (자동 2:2) | **15점** | **180초** | 1점 | 3초 |
| **Practice** | 연습장 | 1명 | 팀 없음 | 없음 (0) | 없음 (0) | 0점 | **1초** |

- 승리 조건: 목표 점수(15)에 먼저 도달하면 즉시 승리(`ScoreLimit`) → 시간 종료 시 점수 높은 쪽 승리(`TimeUp`) → 동점이면 **무승부**.
- 매치 점수 = 처치 × 모드 `KillPoints`(1). 팀전은 같은 팀 점수를 합산합니다. 4단계 `ScoreService.score`(처치 100점 · 전투 기록용)는 그대로 유지하고, 매치 점수는 `MatchService`가 모드 `KillPoints` 기준으로 따로 셉니다.
- 연습장: 시간·점수 판정 없음 · 승패 없음 · 전적(DataService 메모리 프로필)에 기록하지 않음.
- 설정: `Config.Modes[id]` · 매치 규칙 `Config.Match = { CountdownSeconds = 3, ResultDisplaySeconds = 10, RespawnMinEnemyDistance = 24, SpawnMarkerSize = 4, SpawnMarkerHeight = 0.2, MaxMapParts = 160 }`.

### 첫 번째 맵 GRID (5단계 — 3D 본 구현)

| 항목 | 값 |
|---|---|
| 크기 | 가로(X) 160 × 높이(Y) 32 × 세로(Z) 112 studs · 바닥 윗면 Y=0 (두께 2) |
| 구조 | 중앙 광장(충전 A) · 좌우 통로(충전 B·C) · 남북 **2층 전망대 2**(윗면 Y=14 · 길이 88 · 폭 16) · **램프 4**(폭 8 · 경사 30.26° · X ±28) · 2층 난간 10 · 엄폐물 · 경계벽 4(높이 26) · 네온 스트립 4 |
| 엄폐물 | 광장 커버 4(5×3×5 · X·Z ±19) · 기둥 6(4×8×4 · X ±48, Z −24/0/24) · 통로 배리어 4(6×3×2 · X ±36, Z ±24 · 좌 보라/우 주황) · 측면 크레이트 4(6×3×4 · X ±64, Z ±24) |
| 스폰 지점 | 8곳 — 모서리 4(−64,−40 · 64,40 · 64,−40 · −64,40) + 남북 중앙 2(0,∓32) + 동서 중앙 2(±64,0) · 모두 지상 Y=4 · 중앙 광장 제외 |
| 에너지 충전 구역 | 3곳 — **A** 중앙 광장(0,0 · 반지름 14 · 30/초) · **B** 좌측 통로(−36,0 · 반지름 8 · 20/초) · **C** 우측 통로(+36,0 · 반지름 8 · 20/초) · 높이 10 |
| 구성 파트 수 | `Config.Maps.GRID.Parts` **42개** + 바닥 1 + 스폰 표시 원판 8 + 충전 원판 3 ≈ **54개** (Anchored · 장식 4개만 CanCollide=false · CanQuery=false) |
| 데이터·생성 | `Config.Maps.GRID` (Size · FloorColor · FloorThickness · SecondFloorHeight · EnergyZones · SpawnPoints · Parts) → `MapService.buildGridMap()`이 `Workspace.PulseGridMap` 생성. 파트 속성 `Pulse_MapPartRole`, 태그 `Pulse_MapPart` · `Pulse_Boundary/Cover/SecondFloor/Ramp/Railing/Pillar/Barrier` · `Pulse_SpawnPoint` |
| 2단계 테스트 구역 | `Config.TestZone` · `MapService.buildTestZone()`은 그대로 유지(정식 서버 init은 GRID를 만듭니다) |

### 2단계 테스트용 구역 (`Config.TestZone` → `Workspace.PulseTestZone`)

| 파트 | 역할 | 크기 | 위치 | 색/재질 |
|---|---|---|---|---|
| TestFloor | 바닥(윗면 Y=0) | 96 × 2 × 96 | (0, -1, 0) | #334155 · Concrete |
| TestWall_Front | 벽 | 24 × 10 × 2 | (0, 5, -16) | #475569 · Concrete |
| TestWall_Side | 벽 | 2 × 10 × 24 | (-24, 5, 0) | #475569 · Concrete |
| TestCover_A | 엄폐물 | 6 × 5 × 6 | (12, 2.5, 6) | #0EA5E9 · SmoothPlastic |
| TestCover_B | 엄폐물 | 8 × 3 × 4 | (-10, 1.5, 10) | #22D3EE · SmoothPlastic |
| TestBoundary_North/South | 경계벽 | 96 × 12 × 2 | (0, 6, ∓47) | #1E293B · Concrete |
| TestBoundary_West/East | 경계벽 | 2 × 12 × 96 | (∓47, 6, 0) | #1E293B · Concrete |
| TestSpawn | SpawnLocation | 12 × 1 × 12 | (0, 0.5, 20) | #22D3EE · SmoothPlastic |

파트에는 `CollectionService` 태그 `Pulse_TestZone` / `Pulse_TestWall` / `Pulse_Cover`와 속성 `Pulse_TestZonePart`(역할)가 붙습니다.

### 3단계 충전 구역 시각 파트 (`Workspace.PulseEnergyZones`)

`MapService.buildEnergyZones()`가 `Config.Maps.GRID.EnergyZones`를 읽어 Play 때마다 만듭니다.

| 파트 | 내용 |
|---|---|
| `EnergyZone_A` / `_B` / `_C` | `Shape = Cylinder`를 90° 돌린 바닥 네온 원판(두께 0.2 studs, 지름 = 반지름×2). `Anchored = true` · `CanCollide = false` · `CanTouch = false` · `CanQuery = false` · `CastShadow = false` |
| 속성 | `Pulse_ZoneId` · `Pulse_ZoneLabel`(`A`/`B`/`C`) · `Pulse_ZoneRegen`(30/20/20) · `Pulse_OccupiedCount` · `Pulse_ZoneOccupied` |
| 태그 | `Pulse_EnergyZone` |
| `ZoneGlow` (PointLight) | 비어 있을 때 0.4 → 사용 중이면 2.2, 범위 = 반지름 + 6 |
| `ZoneLabel` (BillboardGui + TextLabel) | `A · 충전 +30/s` → 사용 중이면 `A · 충전 +30/s · 사용 중 1명` |
| 원판 투명도 | 비어 있을 때 0.5 → 사용 중이면 0.15 |

---

## 1-1. 사운드 · 애니메이션 에셋 넣기 (6단계 — 선택)

6단계 사운드/애니메이션은 **권한이 확인된 에셋을 직접 넣을 때만** 동작하고, 기본값은 모두 빈 문자열(`""`)입니다. 외부 음원·애니메이션 ID를 지어내지 않았습니다.

1. **권한 확인**: Roblox Creator Dashboard → **Audio**(또는 Creator Store)에서 내가 제작했거나 사용 권한·라이선스가 확인된 음원만 고릅니다. 라이선스 종류·출처 URL·받은 날짜를 메모해 둡니다(예: `docs/assets-licenses.md` 또는 본인 메모). 외부 사이트 URL은 쓰지 않습니다.
2. **ID 형식**: 음원 페이지의 숫자 ID를 `rbxassetid://<숫자>`로 적습니다. Roblox 기본 제공 리소스(`rbxasset://sounds/...`)는 어떤 소리인지 확인된 경우에만 씁니다.
3. **넣는 위치**: `src/shared/PulseShared/Config.luau`의 `Config.Sounds` 항목의 `SoundId`를 바꿉니다.

```lua
Fire_BLASTER = { SoundId = "rbxassetid://1234567890", Volume = 0.55, Cooldown = 0.08 },
Fire_RAPID = { SoundId = "rbxassetid://1234567891", Volume = 0.4, Cooldown = 0.06 },
Fire_CHARGER = { SoundId = "rbxassetid://1234567892", Volume = 0.7, Cooldown = 0.15 },
LobbyBGM = { SoundId = "rbxassetid://0987654321", Volume = 0.35, Cooldown = 0.5, Looped = true },
```

| 키 | 쓰임 |
|---|---|
| `LobbyBGM` | 로비 배경음 (`Looped = true`, 로비 이탈 시 정지) |
| `ButtonClick` | 로비·결과 버튼 클릭 |
| `Countdown` / `MatchStart` | 카운트다운 숫자마다 / 경기 시작 |
| `Fire_BLASTER` · `Fire_RAPID` · `Fire_CHARGER` | 서버가 승인한 발사 (`Fire_<무기 id>` 규칙) |
| `ChargeReady` | CHARGER 완충 |
| `Hit` / `Kill` | 명중 / 처치 |
| `Dash` / `ShieldActivate` / `ShieldBlocked` / `Respawn` | 대시 · 실드 발동 · 실드 차단 · 리스폰 |
| `MatchEnd` / `Victory` / `Defeat` | 결과 화면 (무승부·연습·중단 = MatchEnd, 경쟁 승 = Victory, 패 = Defeat) |

- `Volume`은 0~1(내부에서 `Config.SoundSettings.MasterVolume · SfxVolume · MusicVolume`을 곱해 다시 0~1 클램프), `Cooldown`은 같은 소리의 최소 간격(초), `MaxInstancesPerKey`(기본 2)는 동시 재생 상한입니다. 쿨다운 중이거나 풀이 차면 자동으로 건너뜁니다. `Config.validate()`가 필수 키·형식·볼륨·쿨다운과 무기별 `Fire_<무기>` 키를 검사합니다.
- **애니메이션**: `Config.Animations`의 `Idle·Walk·Run·Jump·Fall·Land·Dash·Shield·Fire·Hit·Respawn`에 `rbxassetid://<숫자>`를 넣으면 `AnimationController.play(key)`·Humanoid 상태(착지·점프·낙하)에서 pcall로 로드합니다. 비어 있거나 로드 실패하면 절차적 모션만으로 정상 진행합니다.
- **검증 도구**: `SoundService.getStats()`(요청·재생·빈 ID·쿨다운·비활성·풀 가득 횟수), `EffectsController.getStats()`(생성·재사용·예산 초과·컷오프), `AnimationController.getStats()`(바인딩·로드·건너뜀·실패)로 실제 동작을 확인할 수 있습니다.

---

## 2. 조작법 (4단계)

### PC

| 동작 | 키 | 처리 |
|---|---|---|
| 이동 | `W` `A` `S` `D` (화살표도 가능) | Roblox 기본 캐릭터 이동 그대로 |
| 점프 | `Space` | Roblox 기본 점프 그대로 (JumpPower 50) |
| 달리기 | `LeftShift` / `RightShift` 누르는 동안 | `ActionRequest` Sprint(true/false) → 서버가 `Humanoid.WalkSpeed` 22 ↔ 16 |
| 대시 | `Q` | `ActionRequest` Dash(방향) → 서버 검증 → 에너지 25 차감 후 서버가 이동 |
| 실드 | `E` | `ActionRequest` Shield(payload 없음) → 서버 검증(토큰·생존·중복·재사용 대기·에너지 40) → 40 차감 + 3.5초 활성 + 3D 구체 |
| **공격** | **마우스 왼쪽 버튼** (`MouseButton1`) | 누르기: BLASTER 1발 / RAPID 누르는 동안 0.1초마다 연속 / CHARGER `ChargeStart`(충전) → 떼면 `Fire`. 방향은 카메라가 보는 3D 단위 벡터 |
| **무기 교체** | **`1` `2` `3`** | `1`=BLASTER · `2`=RAPID · `3`=CHARGER (`SwitchWeapon`). 교체 대기 0.2초 |

- 대시 방향: ①지금 이동 중이면 그 방향(수평) → ②멈춰 있으면 카메라가 보는 방향(수평) → ③둘 다 없으면 -Z.
- 창 포커스를 잃으면 Shift 달리기·공격 버튼 누름 상태는 자동으로 풀립니다.
- PC 왼쪽 아래 키 안내: `WASD 이동 · Shift 달리기 · Q 대시 · E 실드 · 좌클릭 공격 · 1/2/3 무기 · Space 점프`

### 모바일 (가로 화면 우선, `UserInputService.TouchEnabled`)

| 동작 | 위치 | 설명 |
|---|---|---|
| 이동 | 왼쪽 아래 **가상 조이스틱** | 터치 드래그(아날로그) → 카메라 기준 상대 방향으로 `Humanoid:Move`, 놓으면 복귀. 데드존 12% |
| 점프 | 오른쪽 아래 **점프** 버튼 (72px) | 누르면 `Humanoid.Jump = true` |
| 대시 | 점프 왼쪽 **대시** 버튼 (72px) | 누르면 Dash 요청. 쿨다운 중 남은 초 + 어두운 오버레이, 에너지 <25이면 "부족" + 붉은 글자 |
| 실드 | **점프 바로 위** 실드 버튼 (72px · `#A78BFA`) | 활성 중 강조 테두리 + 남은 유지 시간, 재사용 대기 중 남은 초 + 오버레이, 에너지 <40이면 "부족" |
| **공격** | **대시 왼쪽** 공격 버튼 (72px · `#EF4444`) | 누르면 BLASTER 1발 / RAPID 누르는 동안 연속 / CHARGER 누르면 충전(퍼센트 표시)·떼면 발사. 충전 중에는 `#A78BFA`, 쿨다운 숫자·"부족" 표시 |
| **무기 교체** | **오른쪽 위 무기 칩 3개** (`블래스터`/`래피드`/`차저`) | 누르면 `SwitchWeapon`. 현재 장착 무기는 `WeaponChipActiveColor(#22D3EE)`로 강조 |

- 버튼·조이스틱 크기는 `Config.UI.TouchButtonSize = 72`(≥64px 요구 충족 · 공격 버튼 포함) · `JoystickRadius = 56` · `JoystickKnobSize = 48` · 무기 칩 `72 × 30`(5단계: 가운데 에너지 바와 겹치지 않게 78→72).
- 화면 크기가 바뀌면 `UIScale`을 다시 계산합니다(기준 0.9~1.25배). Studio 에뮬레이터에서 `TouchEnabled = true`이면 모바일 UI가 보입니다.
- **기본 Roblox 모바일 컨트롤 처리**: 우리 조이스틱·버튼이 기본 TouchGui와 겹치지 않도록 `PlayerModule:GetControls():Disable()`로 기본 컨트롤을 끕니다. 카메라 터치 회전은 Roblox 기본 CameraModule이 담당합니다.

### 로비 · 경기 · 결과 화면 (5단계 — 모바일 가로·PC 공통)

| 화면 | 내용 | 서버 요청 |
|---|---|---|
| **로비** (`LobbyController` · Game 시작 시 자동 표시) | 모드 버튼 4개(개인전 · 1대1 · 2대2 · 연습장 — 각 361×58px · 선택 모드 강조) · 현재 선택 모드 설명 · 대기 인원/최소·최대 · `경기 시작까지 N초` · **PLAY**(250×56px) · **연습장 입장**(230×56px) · **참여 취소**(참가 중일 때만) | `LobbyRequest` RemoteFunction: `SelectMode { modeId }` · `Play { modeId }` · `Leave` |
| **카운트다운** | 화면 가운데 큰 숫자 3 → 2 → 1 (`HudController.setCountdown`), 이동 고정(서버가 Humanoid 걸음·점프 0 + `MovementService.setMoveLocked(true)`) | — (서버 자동) |
| **경기 HUD** | 왼쪽 위 매치 정보 줄 `개인전 · 02:35 · 점수 3 / 15 · 1위` 또는 `2대2 · 02:35 · 우리 팀 7 : 5 상대 팀`, 아래 처치/사망/연속 처치 · 가운데 에너지 바·실드·무기·대시·실드·충전 상태(4단계 그대로) | — |
| **결과** (`ResultController`) | **승리! / 패배 / 무승부** (+ 연습 완료 · 경기 중단) · 최종 점수(우리 팀 : 상대 팀 또는 내 점수·최고 점수) · 경기 시간 · 8행 점수표(플레이어 · 팀 · 처치 · 사망 · 연속 처치(최고) · 점수 · 내 행 강조) · **로비 복귀**(210×54px) · **다음 경기**(210×54px) | `LobbyRequest`: `ReturnToLobby` · `NextMatch` |

- 로비·카운트다운·결과 화면에서는 조작(입력)·HUD·터치 버튼을 숨기고(서버도 공격을 막음), 경기 진행 중에만 HUD와 이동·공격·대시·실드 버튼이 보입니다.
- 결과 화면은 10초(`Config.Match.ResultDisplaySeconds`) 뒤 자동으로 로비로 돌아가며, 참가자가 **로비 복귀**/**다음 경기**를 모두 누르면 기다리지 않고 바로 로비로 이동합니다. **다음 경기**를 누른 인원이 모자라면 로비에서 다시 PLAY를 누르면 됩니다.
- 옛 방식(Studio Command Bar에서 `MatchService.registerPlayer`/`startMatch` 호출)은 더 이상 필요 없습니다 — **Play → 로비에서 모드 선택 → PLAY** 로 매치가 시작됩니다.

### 매치 · 로비 응답 코드 (5단계 추가 `Constants.Errors`)

| 코드 | 의미 |
|---|---|
| `INVALID_MODE` | `Config.Modes`에 없는 모드 선택 |
| `MATCH_FULL` | 현재 모드 정원이 가득 참 |
| `NOT_IN_LOBBY` | 로비/결과 화면에서만 가능한 요청을 다른 단계에서 보냄 |
| `FRIENDLY_FIRE` | 팀전에서 같은 팀(아군) 공격 차단 — 피해 0 · 요청 거부 |
| `MOVE_LOCKED` | 카운트다운·경기 종료·결과 화면 동안 이동 고정 |

### 공격 · 전투 응답 코드 (`Constants.Errors`)

| 코드 | 의미 |
|---|---|
| `INVALID_PAYLOAD` | 허용되지 않은 payload 키(예: Fire에 `damage=999` · `charge=1.0` · `hitPlayer` · `energy`), 또는 조작 값 — 에너지·상태 변화 없음 |
| `INVALID_DIRECTION` | 방향이 NaN/Inf/0/과대 길이/형식 오류 |
| `INVALID_WEAPON` | 없는 무기 id, 숫자 weaponId, 또는 충전 무기가 아닌데 `ChargeStart` |
| `NOT_ENOUGH_ENERGY` | 에너지 부족(대시 25 · 실드 40 · 무기별 EnergyCost) |
| `ON_COOLDOWN` | 무기별 쿨다운 / 실드 재사용 대기 / 무기 교체 대기 0.2초 / 대시 쿨다운 |
| `SHIELD_BLOCKED` | **실드 활성 중인 대상에게 공격이 막힘 — 피해 0 · `blocked = true`** |
| `RATE_LIMITED` | 토큰 버킷(초당 20회) 초과 |
| `DEAD` / `NO_CHARACTER` / `NOT_IN_MATCH` | 사망 / 캐릭터 없음 / 매치 진행 중 아님 |
| `ALREADY_SHIELDED` / `ALREADY_DASHING` / `DASH_BLOCKED` / `AIR_DASH_DISABLED` | 2~3단계 대시·실드 거부 코드 (유지) |

---

## 3. 폴더 구조

```
pulse/
├── default.project.json            # Rojo 프로젝트 설정 (DataModel 매핑 + 기본 환경 속성)
├── Pulse.rbxlx                     # rojo build 결과물 (Studio에서 바로 열기용)
├── README.md
├── .gitignore                      # Studio 잠금 파일·sourcemap·배포 zip 제외
├── .luaurc                         # Luau strict 모드 설정
├── docs/
│   ├── ARCHITECTURE.md             # 구조 · 서버/클라이언트 역할 · 보안 원칙 · 모듈 인터페이스 · 확장 규칙
│   ├── STUDIO_SETUP.md             # Windows 10 + Roblox Studio + Rojo 연동 가이드
│   └── ROADMAP.md                  # 1~5단계 완료 내역과 6단계 이후 계획
├── src/
│   ├── shared/PulseShared/         # → ReplicatedStorage.PulseShared
│   │   ├── Config.luau             # 에너지·실드·충전 구역·이동·대시·무기 3종·전투·점수·모드·맵·UI·입력·저장 + 6단계 Sounds·Animations·Effects·Lobby + validate()
│   │   ├── Types.luau              # Luau strict 타입 정의 (WeaponSpec, PlayerStateUpdate, CombatFeedback, ScoreStats, KillFeedEntry, SoundSpec, EffectsConfig, LobbyConfig 등)
│   │   ├── Constants.luau          # Remote·상태·Action(8종)·속성/태그·오류 코드·저장 설정·MatchEndReasons
│   │   └── Net.luau                # RemoteEvent/Function 생성·조회·준비 신호 유틸
│   ├── server/PulseServer/         # → ServerScriptService.PulseServer (Script + 자식 ModuleScript 11)
│   │   ├── init.server.luau        # 부팅 · 서비스 초기화 · Heartbeat · 매치/상태 변경분만 전송 · 로비 무대 가시성 · 플레이어 정리
│   │   ├── DataService.luau        # 저장 데이터 뼈대 (기본 프로필·sanitize·DataStore 래퍼)
│   │   ├── MapService.luau         # (5~6단계) GRID 3D 맵 buildGridMap + 로비 3D 무대 buildLobbyStage + buildEnergyZones·점유 표시 + buildTestZone
│   │   ├── EnergyService.luau      # 펄스 에너지·실드 서버 권위
│   │   ├── MovementService.luau    # 서버 권위 이동·달리기·대시·벽 클램프
│   │   ├── MatchService.luau       # (6단계 확장) 매치 8단계·팀·리스폰 토큰·이탈 승리(OpponentLeft)·멱등 종료
│   │   ├── LobbyService.luau       # LobbyRequest 검증·분배
│   │   ├── ScoreService.luau       # 처치·사망·점수·연속 처치·킬 피드·경기 종료 통계
│   │   ├── CombatService.luau      # 서버 발사 판정·CHARGER 충전·무기 교체·실드 연동·팀킬 방지
│   │   ├── ShieldVisualService.luau # 서버 3D 실드 구체 + 6단계 테두리 링(PulseShieldRing)
│   │   └── ActionService.luau      # ActionRequest 검증·분배 + 경기 중 참가자 검사
│   └── client/PulseClient/         # → StarterPlayer.StarterPlayerScripts.PulseClient
│       ├── init.client.luau        # 부팅 · 상태/피드백 수신 → HUD/연출/사운드 · 캐릭터 연결 · 충전 발광
│       ├── InputController.luau    # PC·모바일 입력 (터치 버튼 라벨 TextScaled)
│       ├── HudController.luau      # HUD (중복 생성 가드 · 폭 조정 · 구역 충전 맥동 · 값 변경 시만 갱신)
│       ├── LobbyController.luau    # (6단계 개편) 로비 v6 UI · 펄스 링 · 대기 이름 목록 (로비 자유 이동 · 고정 카메라 없음)
│       ├── CameraController.luau   # (6단계 수정 신규) 항상 플레이어 Humanoid 추적 · 리스폰(CharacterAdded) 재연결
│       ├── ResultController.luau   # 결과 화면 (제목 UIStroke · 상대 이탈 문구 · 클릭음)
│       ├── EffectsController.luau  # (6단계 확장) 파트 풀·컷오프·빔/링/잔상·충전 발광·실드/착지/리스폰/피격 플래시
│       ├── SoundService.luau       # (6단계 신규) 2D 사운드 매니저 (쿨다운·풀·볼륨 클램프·빈 ID 건너뜀)
│       └── AnimationController.luau # (6단계 신규) Humanoid 상태 콜백 · 선택 애니메이션 pcall 로드 · 리스폰 재바인딩
└── tests/
    ├── config_consistency_test.luau # Config·Constants 정합성 (6단계 항목 포함 1,065)
    ├── run_config_test.py
    ├── movement_dash_test.luau      # 2단계 이동·대시 (177)
    ├── run_movement_test.py
    ├── energy_shield_test.luau      # 3단계 에너지·실드·충전 구역 (277)
    ├── run_energy_shield_test.py
    ├── combat_weapons_test.luau     # 4단계 무기·전투·점수 (281)
    ├── run_combat_test.py
    ├── match_grid_test.luau         # 5단계 GRID·매치·로비 (319 — 6단계 이탈 승리 규칙 반영)
    ├── run_match_test.py
    ├── polish_stability_test.luau   # (6단계 신규) 이탈 승리·중복 방지·HUD·사운드·8명 동시 전투·성능 (126)
    ├── run_polish_test.py
    ├── fix_verify_test.luau         # (6단계 수정 신규) 로비 이동·카메라·하단 HUD·겹침·문구 제거 (102)
    └── run_fix_verify_test.py
```

### 파일별 역할 한 줄 요약 (5단계 기준 — 4단계 항목은 그대로 유지)

| 파일 | 역할 | 4단계에서 실제로 하는 일 |
|---|---|---|
| `Config.luau` | 모든 수치·설정 | (6단계) `Version 0.6.1-phase6` · `Phase 6` · `Config.Sounds` 17키(기본 `SoundId=""`) · `SoundSettings` · `Animations` 11키(기본 빈 문자열 · `UseDefaultAnimate`) · `Effects`(파트 상한 40 · 풀 56 · 컷오프 240 · 대시 잔상 3 · `RapidCameraShake=false` · `HitFlash*` · `ChargeGlow*` · `ShieldRingDiameter` 등) · `Lobby`(무대 중심 (0,5,-130) · 반지름 12 · 8자리 · StageParts 18 = 기존 13 + 데크 1 + 가드 4면 · MaxStageParts 24 · `getPhaseUiPolicy`/`computeEnergyHudLayout` 추가) · GRID `Parts` 58개(장식 20) · `Match.MaxGridTotalParts 70` · `SpawnPadColors` · UI 폭 조정(KillFeedWidth 220 · StatusWidth 260 · MatchInfoWidth 228 · NoticeWidth 420) · `validate()` 확장. (5단계 유지) 모드 4종(목표 15 · 180초 · 리스폰 3/1초) · 로비/결과 UI 색. (4단계 유지) 무기 3종 수치·`Combat`·`Scoring` |
| `Types.luau` | 공용 타입 | `WeaponSpec` 확장, `ActionName`(+ChargeStart·ChargeCancel), `PlayerStateUpdate`(+weaponId·charging·chargeRatio·chargeStage·attackState·attackCooldownRemaining·kills·deaths·score·streak·maxStreak), `CombatFeedback`(+role·blocked·streak·killerName·victimName·message), `ScoreStats`, `KillFeedEntry`, `ActionResponse`(+weaponId·hit·killed·targetUserId·chargeRatio·chargeStage·charging·direction·cooldownRemaining) |
| `Constants.luau` | 이름 모음 | `Version` 동기화, `Remotes.Events.KillFeed`(+1 → Event 7 + Function 2 = 9), `Actions`(+ChargeStart·ChargeCancel → 8종), `Attributes`(+Charging·Kills·Deaths·Score·Streak) |
| `init.server.luau` | 서버 시작점 | 서비스 9개 초기화(Match → Score → Combat), `CombatFeedback`/`KillFeed` RemoteEvent, CombatService 피드백·방송·알림 배선, ScoreService 킬 피드 배선, `sendPlayerState`에 무기·공격 상태·충전·점수 추가 + 속성, Heartbeat 대시·사망 시 충전 취소, 캐릭터 스폰 시 `CombatService.onCharacterAdded`·`ScoreService.resetForRespawn`, 퇴장 시 Combat→Movement→Energy→Score 정리 |
| `EnergyService.luau` | 에너지·실드 | 3단계 그대로 (`requestShield` · `tryBlockHit` · 충전 구역 상태 · `spend`가 발사 에너지 차감에도 사용됨) |
| `MovementService.luau` | 이동·대시 | 2단계 그대로 + **`setMoveSpeedMultiplier(player, mult)`** / `getMoveSpeedMultiplier` — CHARGER 충전 중 이동 배율(0.8)을 달리기·대시 종료 시에도 유지·원복 |
| `MatchService.luau` | **매치(5단계 확장)** | 상태 8단계(`Idle·Waiting·Starting·Countdown·InProgress·Ended·Result·Returning`) · `joinLobby`/`leaveLobby`/`setMode`/`canStart`/`startMatch`/`endMatch`/`resetToWaiting` · `tick`(카운트다운·경기 시간·리스폰·결과 타이머) · `onKillRecorded`(처치 점수·목표 점수 즉시 종료) · `onPlayerDied` · `chooseRespawnSpawn`(적과 먼 스폰) · 팀 배정/`areTeammates`/`isFriendlyFireBlocked` · `requestReturnToLobby`/`requestNextMatch` · 스냅샷(`Scoreboard`·`TeamScores`·`Participants`·`Result`) · 훅(`setPrepareHook`·`setRespawnHook`·`setMatchStartHook`·`setMatchEndedHook`·`setLobbyHook`·`setPositionProvider`·`setResultRecorder`·`onResult`) · `getSummary` 유지 |
| `ScoreService.luau` | 전투 기록(4단계) + 5단계 | **5단계: `resetForMatch()`**(Starting 때 이전 경기 기록 초기화) · `recordKill`이 `MatchService.onKillRecorded`·`onPlayerDied` 호출(매치 점수·리스폰 예약) — 그 외 4단계 그대로: `ensure` · `getStats` · `recordShotFired` · `recordHit` · `recordShieldBlock` · `recordDeath` · `recordKill`(중복 방지 · 자해 미지급 · 킬 피드 방송) · `resetForRespawn` · `getSummary` · `snapshotSummary` · `getLastSummary` · `remove`(최종 기록 스냅샷) · `setKillFeedListener`. `MatchService.onChanged`에서 Phase Ended 시 스냅샷 |
| `CombatService.luau` | 전투 판정(4단계 + 5단계 팀킬 방지) | **5단계: `findTarget` 아군 제외 · 사선 아군 시 `FRIENDLY_FIRE` 거부 · `validateHit` 아군 차단 · `resetForMatch`(무기 초기화)** — 그 외: `requestFire`(토큰→캐릭터→생존→매치→쿨다운→방향→에너지→충전 비율→확산→레이캐스트→대상→`validateHit`→`TakeDamage`→기록→피드백), `requestChargeStart` · `requestChargeCancel` · `cancelCharge` · `requestSwitchWeapon`, `validateHit(..., damageOverride)`, `computeChargeDamage` · `getChargeStage` · `sanitizeDirection` · `computeSpreadDirection`, `getWeaponId` · `isCharging` · `getChargeRatio` · `getCooldownRemaining` · `getAttackState`, `setFeedbackListener` · `setBroadcastListener` · `setNotifier` · `setRaycastProvider` · `setSpreadEnabled` |
| `ShieldVisualService.luau` | 3D 실드 | 3단계 그대로 (`attach` · `detach` · `isAttached`) |
| `ActionService.luau` | 요청 검증 | (5단계) `setParticipantChecker` — 경기 진행 중 참가자만 허용. 형식 → RequestState → 허용 Action(8) → payload 허용 키(`Fire` direction만 · `SwitchWeapon` weaponId만 · `ChargeStart/Cancel` 빈 표) → 속도 제한(Sprint만 공용 버킷, 나머지 서비스 내부 버킷) → Dash/Sprint/Shield/Fire/ChargeStart/ChargeCancel/SwitchWeapon 분배, 응답에 판정 결과 포함 |
| `MapService.luau` | 맵·구역 | 3단계 유지 + **`buildGridMap()`**(바닥·경계벽 4·2층 2·램프 4·난간 10·엄폐물 18·장식 4 + 스폰 표시 원판 8 → `Workspace.PulseGridMap`) · `getSpawnPosition` · `buildTestZone` 유지 |
| `InputController.luau` | 입력 | PC 좌클릭 공격(`onFirePressed`/`onFireReleased`, RAPID 연속 발사 루프, CHARGER 충전·발사)·`1/2/3` 무기 교체, 모바일 공격 버튼(72px)·무기 칩 3개, `setWeapon` · `setAttackStatus` · `getLocalChargeRatio` · `requestSwitchWeapon` · `cancelLocalCharge` |
| `HudController.luau` | HUD | `setAttackStatus`(무기+상태 문구) · `setChargeGauge`(충전 게이지·단계·완충) · `setScoreStats` · `addKillFeed`(3줄·페이드) · `showNotice`(실드 차단/방어/피격/처치) · `showHitMarker`. `TextScaled`로 모바일 잘림 방지 |
| `EffectsController.luau` | 연출 | `playShot`(빔·총구 섬광) · `playHit`(스파크) · `playElimination`(폭발) · `playShieldBlocked`(실제 호출) · `playShield*`/`playDash*` 유지. `shakeCamera`는 보류 |
| `init.client.luau` | 클라 시작점 | `CombatFeedback`/`KillFeed` 수신 → 히트마커·스파크·알림·킬 피드·실드 차단 연출, Fire 응답 → 빔 연출, PlayerStateChanged의 무기·충전·점수 반영, 매 프레임 공격 상태·충전 게이지(서버 charging과 로컬 충전 중 큰 값) |
| `LobbyService.luau` | **로비 검증(5단계)** | `handle(player, request)` — 요청 표 키 검사 · action 허용 목록 · action별 payload 허용 키(`modeId`만) · 모드 화이트리스트(`Config.Modes`) · `clientTime` 유한수 검사 → `MatchService` 호출(SelectMode·Play·Leave·ReturnToLobby·NextMatch) |
| `LobbyController.luau` | **로비 UI(5단계)** | 패널 760×380 — 모드 버튼 4(361×58) · PLAY(250×56) · 연습장 입장(230×56) · 참여 취소(232×56) · 대기 인원 · 선택 모드 설명 · 카운트다운 · 피드백. `updateState` · `setCountdown` · `setVisible` |
| `ResultController.luau` | **결과 UI(5단계)** | 패널 760×392 — 승리/패배/무승부/연습 완료/경기 중단 · 최종 점수 · 점수표 8행(이름·팀·처치·사망·연속(최고)·점수 · 내 행 강조) · 로비 복귀(210×54) · 다음 경기(210×54) |
| `DataService.luau` | 저장 뼈대 + 5단계 | `recordMatchResult(player, won, kills, deaths)` — 유효 경기만 메모리 프로필 전적 갱신(연습장·중단 제외). DataStore 실연동 없음 |
| `MovementService.luau` | 이동·대시 | 2단계 + 4단계 이동 배율 + **5단계 `setMoveLocked`**(카운트다운·종료·결과 동안 대시/달리기 거부 `MOVE_LOCKED` · 진행 중 대시 취소) |
| `InputController.luau` | 입력 | 4단계 + 5단계 `setVisible` + **6단계 수정** `setCombatEnabled`(로비에서 전투 버튼 숨김·요청 차단) · `setLobbyLayout`(로비 패널 사이 가운데 아래 조이스틱·점프) |
| `tests/*` | 검증 | 설정 정합성 **1,065항목** + project.json 4 / 이동·대시 **177항목** / 에너지·실드·충전 구역 **277항목** / 4단계 무기·전투·점수 **281항목** / 5단계 GRID·매치·로비 **319항목** / 6단계 완성도·안정성 **126항목** / **6단계 수정 검증 102항목** — 합계 **2,347항목** |

---

## 4. 설치·실행 (Windows 10)

> 준비물: Roblox Studio · Git for Windows(선택) · Rojo 7.8.1 · Luau CLI(테스트용, 선택) · VS Code + Luau Language Server(권장).
> 자세한 단계별 설명은 [`docs/STUDIO_SETUP.md`](docs/STUDIO_SETUP.md)에 있습니다.

1. `PULSE-phase6.zip`을 풀어 `C:\Projects\pulse`에 둡니다. (또는 GitHub에서 `git clone`)
2. **방법 A — Rojo 라이브 동기화**: `cd C:\Projects\pulse` → `rojo serve` → Studio에서 새 Baseplate를 열고 **Plugins → Rojo → Connect** (`localhost:34872`).
3. **방법 B — 빌드된 파일 열기(가장 빠름)**: `Pulse.rbxlx`를 Studio에서 엽니다. 다시 빌드하려면 `rojo build default.project.json -o Pulse.rbxlx`.

### ▶ Play 후 확인할 것 (5단계 — 로비 → 매치 → 결과)

> Studio 실실행은 아직 사람이 확인하지 않았습니다(6장). 아래는 코드 기준 기대 흐름입니다.

1. **Output 창 로그**
   - `[PulseServer] MapService: GRID 3D 맵 생성 — 구성 파트 43개(경계벽 4 · 2층 2 · 램프 4 · 난간 10 · 엄폐물 14... ) + 스폰 표시 8곳 (Workspace.PulseGridMap)`
   - `[PulseServer] MatchService 초기화(5단계) — 기본 모드 개인전, 기본 맵 GRID, 모드 4종 · 카운트다운 3초 · 목표 점수 15점 · 경기 시간 180초 · 결과 표시 10초`
   - `[PulseServer] LobbyService 초기화 — 로비 요청 검증 준비(SelectMode · Play · Leave · ReturnToLobby · NextMatch · 허용 모드 4종)`
   - `[PulseServer] 6단계 초기화 완료 — PULSE v0.6.1-phase6 / ... / 6단계(사운드 17키 · 절차적 애니메이션 · 이펙트 풀 · 로비 3D 전시 무대)`
   - `[PulseClient] 6단계 초기화 완료 — ... · 로비 v6 · SoundService(사운드 키 17개) · AnimationController(선택 애니메이션 11키) · EffectsController(파트 풀 상한 40 · 컷오프 240 studs)`
   - `[PulseServer] 캐릭터 스폰 준비 — <이름> ...` (입장 시 서버가 `LoadCharacter` → 로비 스폰으로 이동)
   - `[PulseClient] LobbyController 초기화 — 로비 패널 760×380 ...` · `[PulseClient] ResultController 초기화 — 결과 패널 760×392 ...`
2. **로비 화면**: Play 직후 로비 패널이 뜹니다 — `PULSE` · 모드 버튼 4개(**개인전 · 개인 · 2~8명** 처럼 표시) · `대기 중: 0명 / 최소 2명 (최대 8명)` · `PLAY` · `연습장 입장` · 참여 취소(처음엔 숨김). 조작 HUD·터치 버튼은 숨겨집니다. **연습장 입장**을 누르면 혼자 바로 연습장 카운트다운이 시작됩니다.
3. **매치 시작**: 모드 선택 → **PLAY** → 상단에 `3 → 2 → 1` 카운트다운(이동 고정) → `[PulseServer] MatchService` Starting/Countdown 알림 → HUD 등장. 화면 왼쪽 위 `개인전 · 03:00 · 점수 0 / 15 · 1위`, 가운데 에너지 바·무기·실드·대시 상태(4단계와 동일). 이제 좌클릭/공격 버튼으로 발사가 승인됩니다.
4. **2명 이상 (FFA) 테스트 방법**: Studio 상단 **Test → Local Server → Players 2~4** 로 ▶ Play(또는 Test → Device 2개). 각 클라이언트가 같은 로비 화면을 보며, 모두 개인전을 선택하고 **PLAY**를 누르면 인원이 차는 순간 서버가 자동으로 3초 카운트다운 → 경기 시작.
   - **1대1**: 모드 `1대1` 선택 후 두 클라이언트 PLAY → 정확히 2명일 때만 시작(1명이면 대기). 시작 시 팀 A/B 자동 배정.
   - **2대2**: 모드 `2대2` 선택 후 4명 PLAY → 2:2 팀 자동 배정. 3명이면 시작하지 않고 대기. 같은 팀을 쏘면 `[PulseClient] 발사 거부 — FRIENDLY_FIRE`(피해 0 · 에너지 그대로 · 상대 체력 그대로).
   - **연습장**: 한 명이 `연습장 입장` → 혼자 카운트다운 3초 → 자유 연습(시간 제한 없음 · 쓰러져도 1초 뒤 리스폰).
5. **점수·승패**: 처치될 때마다 HUD 왼쪽 위 `점수 N / 15 · N위`(팀전은 `우리 팀 N : M 상대 팀`)가 갱신되고 15점에 먼저 닿으면 즉시 경기 종료. 시간이 다 되면 점수 높은 쪽 승리, 동점이면 무승부. 결과 화면에서 **승리! / 패배 / 무승부**·점수표(처치·사망·연속 처치(최고)·점수) 확인.
6. **리스폰**: 처치된 지 3초 뒤(연습장 1초) 자동으로 **적과 가장 먼 스폰**에서 부활합니다(에너지 100 · 실드 해제 · 쿨다운/충전 정리). 적 바로 옆에서 부활하지 않아야 합니다.
7. **결과 화면 → 로비**: **로비 복귀** → 로비 화면, **다음 경기** → 남은 인원이 충족되면 새 카운트다운(점수·킬·리스폰 초기화). 아무도 누르지 않으면 10초 뒤 자동으로 로비로 돌아갑니다.
8. **GRID 맵·로비 무대 확인**: `Workspace.PulseGridMap` — 바닥 160×112 · 경계벽 4(높이 26) · 남북 2층(윗면 Y=14) · 램프 4 · 난간 10 · 중앙 광장 커버 4 · 기둥 6 · 좌우 통로 배리어(좌 보라/우 주황) 4 · 측면 크레이트 4 · 네온 스트립 4 · 스폰 원판 8(색 순환 + S1..S8 라벨) · 경계 에너지 배리어 4 · 광장 테두리 네온 4 + 엠블럼 2 · 2층 가장자리 스트립 2 · 램프 입구 가이드 4(구성 58 + 바닥 1 + 스폰 원판 8 + 충전 원판 3 = 70파트). 2층에 올라가 적이 내려다보이는지, 벽·엄폐물 너머로는 공격이 닿지 않는지, 2층 난간과 경계벽으로 맵 밖으로 못 나가는지. Play 직후 `Workspace.PulseLobbyStage`(발광 무대 파트 13 + 앵커 1) 위에 내 캐릭터가 서고 로비 카메라가 고정 환영 뷰를 보여 주는지, 경기 시작 시 무대가 사라지고 카메라가 돌아오는지.
9. **모바일(선택)**: Studio Test → Device 가로 화면. 로비 v6(왼쪽 패널 모드 2×2 · PLAY 펄스 링 · 연습장 · 참여 취소 / 오른쪽 이름 목록)와 경기 중 4단계 터치 버튼(조이스틱 · 점프 · 대시 · 실드 · 공격 · 무기 칩 3개)이 겹치지 않고, 결과 화면 버튼(210×54)과 점수표 8행이 잘리지 않는지 확인. 킬 피드·매치 정보 줄·하단 상태 문구가 에너지 바·버튼과 겹치지 않는지.
10. **4단계 회귀 확인**: 무기 3종·발사·실드 차단·충전 구역 회복(A 40/s · B·C 30/s)·대시 25·달리기 22·킬 피드·힌트마커 모두 이전과 같이 동작.

### 오류가 날 때

| 증상 | 해결 |
|---|---|
| `rojo`를 찾을 수 없음 | 새 PowerShell 창에서 다시 실행. Path에 `C:\Tools\rojo` 추가 확인 |
| Studio Plugins 탭에 Rojo가 없음 | 플러그인 설치 후 Studio 완전히 재시작 |
| `[PulseClient] 서버 준비 신호를 받지 못했습니다` | Output에서 `[PulseServer]` 빨간 오류 먼저 확인 |
| `Config 검증 실패` 오류 | 바로 위 `Config 오류: ...` 줄의 값을 `Config.luau`에서 고치고 저장 |
| `Pulse.rbxlx`가 안 열림 | `rojo build default.project.json -o Pulse.rbxlx`로 다시 생성 |
| 로비에서 PLAY가 안 됨 / `INVALID_MODE`·`NOT_IN_LOBBY` | 경기 진행 중이거나 결과 화면일 수 있음 — 로비로 돌아온 뒤 다시 선택. Output의 `[PulseServer] LobbyRequest 처리 오류` 확인 |
| 발사가 `발사 거부 — NOT_IN_MATCH` | 매치가 InProgress가 아님 — 로비에서 PLAY로 카운트다운을 거쳐야 함(관전자는 경기 중에도 차단) |
| 기본 모바일 스틱과 버튼이 같이 보임 | `PlayerModule` 컨트롤 끄기 실패 — Output 경고 확인. 커스텀 조작은 그대로 동작 |

---

## 5. 테스트하기 (Roblox 없이)

[Luau CLI](https://github.com/luau-lang/luau/releases)의 `luau` 실행 파일과 Python 3가 필요합니다.

```powershell
cd C:\Projects\pulse
$env:LUAU = "C:\Tools\luau\luau.exe"       # PATH에 있으면 이 줄 생략
python tests\run_config_test.py             # 설정 정합성 + default.project.json
python tests\run_movement_test.py           # 2단계 이동·대시 로직 (Roblox 스텁)
python tests\run_energy_shield_test.py      # 3단계 에너지·실드·충전 구역 로직 (Roblox 스텁)
python tests\run_combat_test.py             # 4단계 무기·전투·실드 연동·점수 로직 (Roblox 스텁)
python tests\run_match_test.py              # 5단계 GRID 3D 맵·매치·팀·리스폰·승패·로비 검증 (Roblox 스텁)
python tests\run_polish_test.py             # 6단계 이탈 승리·중복 방지·HUD·사운드·8명 동시 전투·성능 (Roblox 스텁 · 신규)
python tests\run_fix_verify_test.py         # 6단계 수정 — 로비 이동·카메라·하단 HUD·겹침·문구 제거 (Roblox 스텁 · 신규)
```

- `run_config_test.py` → Luau 검사 **1,104 통과 / 0 실패** + `default.project.json` 검사 4 통과 (`ALL PASS`)
  - 1~14장: 5~6단계 Config·Constants 검사 유지(v0.6.4 반영: Version 0.6.4-phase6 · Phase 6 · GRID 파트 58개·장식 20개 · UI 폭 조정 · **14장 PULSE NEXUS 114파트·원형 바닥·12각 외벽·스카이라이트·Glass 케이스·밝은 낮 조명·3D 간판/이름표 색 추가**)
  - **14장 (6단계 신규, 108항목)**: Config.SoundKeys 15종 이상 · 모든 SoundId 기본 빈 문자열(지어낸 외부 음원 없음) · Volume 0~1 · Cooldown≥0 · 무기별 `Fire_<무기>` 키 · LobbyBGM Looped · `SoundSettings` · `Animations` 11키 전부 빈 문자열 + `UseDefaultAnimate` · `Effects.RapidCameraShake=false` · 활성 상한·컷오프·잔상·피격 플래시 색 · 오류 코드 `OPPONENT_LEFT` · `MatchEndReasons` · 로비 태그/속성 · HUD 폭 · **v0.6.4 PULSE NEXUS: 파트 114 · 원형 펄 바닥(#E2E8F0 ≠ GRID #1E293B) · 구조 색이 GRID 네이비 아님 · 12각 외벽·기둥 4·리브 6·스카이트 Glass #BAE6FD · 밝은 낮 조명(Brightness 2.8 · ClockTime 12 · Ambient 0.62/0.70/0.80 ≤ 매치 프리셋과 구분, 매치 프리셋 무변경)**
- `run_movement_test.py` → **177 통과 / 0 실패** (`ALL PASS`) — 2단계 177항목 그대로 통과
- `run_energy_shield_test.py` → **277 통과 / 0 실패** (`ALL PASS`) — 3단계 277항목 그대로 통과(6단계 Version 확인만 갱신 · 구체/링/충전 표시 수치 유지)
- `run_combat_test.py` → **281 통과 / 0 실패** (`ALL PASS`) — 4단계 281항목 그대로 통과(6단계 Version 확인만 갱신)
- `run_match_test.py` → **319 통과 / 0 실패** (`ALL PASS`) — Types·Config·Constants·MapService·EnergyService·MovementService·MatchService·ScoreService·CombatService·ActionService·LobbyService·DataService 원문 + Roblox 스텁
  - 6단계 갱신 부분: GRID 구성 파트 58개·전체 70개 예산 · 네온 장식 20개 · Version 0.6.1-phase6 · **[14] Duo Countdown 이탈 → 남은 팀(TeamA) 승리(OpponentLeft · ranked · 남은 3명 전적 1회) · [S] Duo 진행 중 Leave → 상대 팀(TeamB) 승리·이탈자 제외** (5단계의 NotEnoughPlayers 중단 기대값을 6단계 규칙에 맞게 바꾸고 사유 기록 · FFA 인원 미달 중단은 유지)
- `run_polish_test.py` → **129 통과 / 0 실패** (`ALL PASS`) — Types·Config·Constants·MapService·EnergyService·MovementService·MatchService·ScoreService·CombatService·ActionService·LobbyService·DataService·ShieldVisualService + 클라이언트 SoundService·AnimationController·HudController 원문 + Roblox 스텁(Sound Play/Stop · SoundService 서비스 · RunService · UserInputService · PlayerGui · 카메라 · Vector2 · task)
  - **[1]** 1대1 이탈 승리: InProgress 이탈 → Ended·OpponentLeft·ranked·남은 플레이어(1명 팀) 승리·이탈자 제외·전적 1회 · 중복 endMatch NotRunning · Result 알림 1회 · 로비 복귀 / Countdown 이탈 → 남은 플레이어 승리
  - **[2]** 2대2 이탈 승리: InProgress 이탈 → 남은 팀(TeamA 2명) 승리·점수 보존·남은 3명 정상 전적(승 2·패 1)·이탈자 0회 / Countdown 이탈 → 남은 팀 승리
  - **[3]** 결과·전적 중복 지급 방지: 15점 ScoreLimit Ended · 전적 각 1회 · endMatch 재호출 2회 NotRunning · Result 반복 tick에도 결과 알림 1회·전적 추가 0
  - **[4]** 리스폰 중복 방지: 처치 → 3초 예약 · 두 번째 onPlayerDied 거부 · 사망자 재처치 nil · 1초/2.99초/3초 경계에서 리스폰 정확히 1회 · 종료로 예약 취소 후 리스폰 없음
  - **[5]** HUD 중복 생성 방지: 최초 init 1개 · ResetOnSpawn=false·IgnoreGuiInset · 재init 같은 GUI · 캐릭터 교체에도 1개 · 잔여 PulseHud 2개 정리 · 에너지 보간(100→0, 0→100 수렴) · 갱신 API 오류 없음
  - **[6]** 사운드·효과 설정: Config.validate · 필수 사운드 15종+빈 SoundId · 무기별 발사음 매핑 · 볼륨 클램프 · SoundId 형식 검사 · Effects/Animations/Lobby 설정 · SoundService 빈 ID 전부 건너뜀(Sound 0개)·없는 키 missingKey·ID 주입 즉시 재생·볼륨 0.5·쿨다운 겹침 방지·풀 재사용/상한(2)·효과음 끔·BGM Looped/볼륨 0.28/중복 재생 없음/정지/음악 끔 · AnimationController 빈 ID 건너뜀·noCharacter·바인딩·Landed/Jumping 콜백·로드 실패 pcall 흡수·해제
  - **[7]** 8명 동시 전투 + 성능: 8명 FFA 종료(ScoreLimit/TimeUp) · 처치 합=사망 합 · 점수 합=처치 합 · topScore=최고 점수 · 우승자 검증 · 8명 전적 1회씩 · 실측 1판 503틱 6.4ms(틱당 12.7µs)·벤치 11판 3,464틱 47.6ms(틱당 13.7µs)·서버 파트/인스턴스 생성 0개·상태 알림 1,929회 · 틱당 평균 500µs 이하
  - **[8]** 종료와 공격 동시 발생: 15번째 처치 발사 승인→같은 호출 안에서 Ended·ScoreLimit · 직후 requestFire/ActionService Fire NOT_IN_MATCH · 동시 처치(같은 시각 서로 발사) → 첫 요청만 처치·사망자 요청 DEAD·처치/사망/점수/리스폰 예약 정확
  - **[9]** 안정성: CHARGER 교체→충전→발사 피해 30(비율 0.5)·충전 중 교체 시 취소 · 실드 발동 시 구체+링 부착→만료 시 제거·차단 false·재사용 대기 후 재발동 · 충전 구역 안 40/s→이탈 후 10/s · 로비 복귀 후 Fire/Dash/Shield/Sprint/SwitchWeapon NOT_IN_MATCH·RequestState 정상 · 퇴장 정리 후 에너지/전투/점수/실드/이동 정리

### 정적 검사 · 빌드 명령 (개발 환경에서 실행한 것)

```bash
# 문법·컴파일 (전체 .luau — 소스 24 + 테스트 6 = 30파일)
luau-compile --null <파일...>
# 타입·API 정적 검사 (Rojo sourcemap + Roblox 공식 타입 정의 필요)
rojo sourcemap default.project.json -o sourcemap.json
luau-lsp analyze --definitions=globalTypes.d.luau --sourcemap=sourcemap.json --platform=roblox src
# Place 파일 빌드
rojo build default.project.json -o Pulse.rbxlx
```

---

## 6. 6단계 검증 결과 (실제 실행한 것 / 못 한 것)

이 프로젝트는 **Roblox Studio가 없는 Linux 개발 환경**에서 만들어졌습니다. 그래서 "도구로 확인한 것"과 "Studio에서만 확인할 수 있는 것"을 나눕니다.

### 도구로 실제 확인한 것

| 검증 | 도구 / 방법 | 결과 |
|---|---|---|
| Luau 문법·컴파일 | `luau-compile --null` (Luau CLI) — 소스 24개 + 테스트 7개 | **전부 성공 · 오류 0** (31파일 · 26 KLOC → 826 KB 바이트코드) |
| 타입·API 정적 검사 | `luau-lsp analyze` + `globalTypes.d.luau` + Rojo sourcemap — `src/` 전체(strict) | **진단 0건** (오류 0 · 경고 0) |
| Place 파일 빌드 | `rojo build default.project.json -o Pulse.rbxlx` (Rojo 7.8.1) | **성공** — `Pulse.rbxlx` **751,759 bytes** (약 734 KB) · v0.6.4 PULSE NEXUS 밝은 아트리움 로비 포함 |
| 설정 정합성 테스트 | `python3 tests/run_config_test.py` | **1,104 통과 / 0 실패** + project.json 4 통과 |
| 이동·대시 로직 테스트 | `python3 tests/run_movement_test.py` | **177 통과 / 0 실패** |
| 3단계 에너지·실드·충전 구역 테스트 | `python3 tests/run_energy_shield_test.py` | **277 통과 / 0 실패** |
| 4단계 무기·전투·점수 테스트 | `python3 tests/run_combat_test.py` | **281 통과 / 0 실패** |
| 5단계 GRID·매치·로비 테스트 | `python3 tests/run_match_test.py` | **319 통과 / 0 실패** |
| **6단계 완성도·안정성 테스트** | `python3 tests/run_polish_test.py` | **129 통과 / 0 실패** |
| **6단계 수정 검증 테스트 (v0.6.4 PULSE NEXUS 포함)** | `python3 tests/run_fix_verify_test.py` | **282 통과 / 0 실패** |
| **테스트 합계** | 7개 실행기 | **2,573 통과 / 0 실패** |
| 8명 동시 전투 성능 (측정) | `run_polish_test.py` [7] | 1판 503틱 **6.4 ms**(틱당 12.7 µs) · 벤치 11판 3,464틱 **47.6 ms**(틱당 **13.7 µs**) · 서버 인스턴스 생성 **0개** · 상태 알림 1,929회 |
| 배포용 압축 파일 | `PULSE-phase6.zip` (python zipfile, `.git`·`sourcemap.json`·zip·`__pycache__`·`_combined_*` 제외) | **재생성 완료(같은 이름)** — **46개 파일** · **약 621,300 bytes (약 607 KB)** · `pulse/` 아래 경로 |
| git 저장소 | 로컬 커밋만 (`git push`는 메인 확인 후) | `feat: phase 6.4 bright PULSE NEXUS atrium lobby distinct from GRID` |

### Studio가 없어서 못 한 것 (직접 플레이로 확인 필요)

- **v0.6.4 PULSE NEXUS 아트리움 실제 모습(가장 중요)**: `Workspace.PulseLobbyStage` 114파트 — 지름 116 원형 펄 바닥과 12각 화이트 외벽이 틈 없이 원을 이루는지, 유리 스카이트(#BAE6FD · Glass · Transparency 0.45)와 화이트 리브 6 사이로 밝은 하늘이 보이고 실내가 GRID와 확실히 다른 밝은 장소로 보이는지(밝은 낮 조명 Brightness 2.8 · ClockTime 12 · 옅은 Atmosphere), 회전 파트(원주 외벽 12 · 키오스크 4 · 화살표 8 · `Stage_Halo` Z −90° 수직 원판)의 실제 방향과 겹침, 흰 간판 `Sign_Pulse`·안내판 4·이름표 4의 SurfaceGui가 올바른 면(+Z)을 향해 짙은 글씨로 읽히는지, Glass 진열 케이스 안 무기가 잘 보이는지, 3D 현황판(흰 프레임 + #0B1626 화면) 글자가 읽히는 크기·각도인지, 로비 숨김/복귀 때 SurfaceGui·CoreLight가 함께 꺼지고 켜지는지
- **원형 아트리움 이동 감각**: 외벽 12각 · 기둥 4 · 단상(윗면 0.5) · 페데스탈 · 스테이지 충돌이 자연스럽고 아트리움 밖으로 나가지 않는지, 4모드 키오스크 발판(반지름 38)을 밟았을 때 선택이 바뀌고 선택 터미널 네온 패널만 밝아지는지(PointLight 없음), 1대1 단상에 올라가 발판을 밟을 수 있는지, 남쪽 스폰 원판 8자리에서 캐릭터가 겹치지 않는지
- **로비 오버레이 실기기**: 800×420·844×390·667×375 가로와 390×844 세로, PC 1280×720에서 상단 `PULSE` 배지·왼쪽 아이콘 열·상태 카드·`PLAY` 버튼·조이스틱·점프·달리기 토글·전적 팝업이 겹치지 않고 터치가 잘 되는지(가상 좌표 검증만 수행), `사운드` 버튼으로 실제 소리가 음소거되는지(SoundId를 넣은 경우)
- **Roblox Studio ▶ Play 실제 실행**과 6단계 로그·로비 v6·3D 무대·결과 화면 문구가 위와 같이 나오는지
- **로비 3D 전시 무대·카메라**: `Workspace.PulseLobbyStage` 파트 배치·조명 밝기·캐릭터가 플랫폼 위에 자연스럽게 서는지(스폰 높이 Y=Center.Y+4 관례), 로비에서만 카메라가 고정되고 경기 시작 때 원래 CameraType으로 매끄럽게 돌아오는지, 8자리 무대에서 캐릭터가 겹치지 않는지
- **로비 v6 UI 실기기·가로 화면**: 왼쪽 패널(348) + 가운데 무대 + 오른쪽 열(164)이 800×420에서 겹치지 않는지, PLAY 펄스 링·펄스 라인 점 모션, 이름 목록 8명·긴 이름 줄바꿈, 모드 버튼·연습장·참여 취소 터치 크기, UIScale 0.9~1.25
- **연출·조작감**: 대시 Trail/잔상 3개가 자연스러운지, 실드 테두리 링(`PulseShieldRing`)이 구체와 함께 붙고 만료 때 사라지는지, CHARGER 충전 발광 위치(총구 앞 4 studs)와 완충 반짝임, 피격 화면 플래시 강도, 충전 구역 펄스 링, 파트 풀(활성 40)이 8명 동시 전투에서 부족하지 않은지
- **사운드 실재생**: `SoundService`는 기본 SoundId가 비어 있어 실제 소리가 나지 않습니다. 권한 확인된 ID를 넣은 뒤 로비 BGM 루프·카운트다운·발사·명중·실드·처치·승리/패배 소리의 음량·겹침 방지·모바일 2D 재생이 실제로 잘 들리는지
- **애니메이션 ID 연결**: `Config.Animations`에 넣은 `rbxassetid://숫자`가 Humanoid 상태(착지·점프·낙하)·대시·피격에서 pcall로 정상 재생되는지(기본 Animate와 겹치지 않는지)
- **2클라이언트 이탈 승리**: Local Server Players 2/4에서 1대1·2대2 도중 한 클라이언트를 나가게 했을 때 남은 쪽에 `승리!`·`상대 이탈로 종료` 결과와 전적 1회만 표시되는지
- **GRID 시각 개선 실제 모습**: 새 배리어·네온·램프 가이드·2층 스트립·스폰 라벨이 기존 구조·충돌·레이캐스트를 방해하지 않는지, 70파트 성능·시인성
- **4~5단계 회귀 + 모바일**: 실드 3D 구체·충전 구역·무기 3종·매치 HUD·킬 피드·결과 점수표가 새 폭 조정과 함께 겹치지 않는지

### 알려진 한계 · 다음 단계로 넘긴 것

- **DataStore 실연동 없음**: `DataService.recordMatchResult`는 메모리 프로필만 갱신합니다(연습장·중단 제외).
- **상점·스킨·랭크·공개 매치메이킹 없음**(추가 금지 범위).
- **사운드·애니메이션 에셋 없음(구조만)**: 기본값이 빈 문자열이라 무음입니다. `Config.Sounds`·`Config.Animations`에 권한 확인된 ID를 넣으면 그때부터 동작합니다. 외부 ID를 지어내지 않았습니다.
- **팀전 이탈은 무조건 승리 처리**: 1대1·2대2에서 Starting/Countdown/InProgress 중 이탈하면 남은 팀이 승리합니다(6단계 규칙). 그 결과 팀전 경기 중 재접속 복구는 경기가 종료된 뒤 로비에서만 가능하고, FFA에서만 진행 중 재접속 복구(팀·점수·스폰 복원)가 동작합니다.
- **카메라 흔들림 없음**: `Config.Effects.RapidCameraShake = false` · `EffectsController.shakeCamera`는 의도적 no-op.
- **모드 선택은 서버 로비 전체 공유 · 파티클 없음(파트 풀만 사용).**

---

## 7. GitHub에 올리기

로컬 git 저장소에 1~6단계 커밋이 있습니다. 원격 저장소는 직접 만든 뒤 연결·push 하세요.

```powershell
cd C:\Projects\pulse
git remote add origin https://github.com/<본인아이디>/pulse.git
git branch -M main
git push -u origin main
```

- 올라가는 것: `src/`, `docs/`, `tests/`, `README.md`, `default.project.json`, `Pulse.rbxlx`, `.gitignore`, `.luaurc`
- 제외(`.gitignore`): `PULSE-phase1.zip` ~ `PULSE-phase6.zip`, `sourcemap.json`, `tests/_combined_*.luau`, Studio 잠금 파일

---

## 8. 문서 · 다음 단계

- [`docs/STUDIO_SETUP.md`](docs/STUDIO_SETUP.md) — Windows 10 설치부터 Studio Connect·6단계 동작 확인·사운드 에셋 넣는 법·오류 해결
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — 인스턴스 구조, 서버/클라이언트 역할, 서버 권위 체크리스트, 6단계 완성도 구조(사운드·애니메이션·이펙트 풀·로비 무대·이탈 승리 규칙), 확장 규칙
- [`docs/ROADMAP.md`](docs/ROADMAP.md) — 1~6단계 완료 내역과 7단계(저장·꾸미기)·8단계(배포·밸런스) 계획

**다음 단계(7단계) 미리보기:** 저장 데이터 실연동(DataStore), 외형 꾸미기(펄스 색·스킨), 사운드·애니메이션 에셋 연결, 실기기 밸런스 조정.

---

## 9. 변경 이력

| 날짜 | 버전 | 내용 |
|---|---|---|
| 2027-01-01 | v0.1.0-phase1 | **1단계 완료** — 프로젝트 구조, Rojo 설정, 공용 모듈 4개, 서버 서비스 5개 + 부트스트랩, 클라이언트 컨트롤러 3개 + 부트스트랩, HUD 뼈대, 문서 4종, 정합성 테스트 293항목, `Pulse.rbxlx` 빌드 |
| 2027-01-02 | v0.2.0-phase2 | **2단계 완료** — `Config.Movement`·`Config.Dash`·`Config.TestZone`, 서버 권위 `MovementService`(대시 검증·벽 레이캐스트 클램프·CFrame 서버 이동·토큰 버킷·Sprint), Heartbeat 루프, `MapService.buildTestZone`, PC Shift/Q + 모바일 조이스틱·점프·대시 버튼, HUD, 대시 Highlight/Trail, `tests/movement_dash_test.luau`(177항목), 설정 테스트 395항목 |
| 2027-01-02 | v0.3.0-phase3 | **3단계 완료** — 실드(40 · 3.5초 유지 + 2.5초 재사용 대기 · 공격 차단 판정 `SHIELD_BLOCKED`), 서버 3D 실드 구체(`ShieldVisualService`), 충전 구역 A/B/C 파트·매 프레임 판정·점유 표시, PC E 실드 + 모바일 실드 버튼, HUD 실드 상태·게이지·충전 표시, `ActionService` 요청 검증, `tests/energy_shield_test.luau` 275항목 + 설정 테스트 481항목, `PULSE-phase3.zip`, 문서 4종 갱신 |
| 2027-01-02 | **v0.4.0-phase4** | **4단계 완료** — 무기 3종(BLASTER 25 · RAPID 8/10·s · CHARGER 20~60/1.2초, 쿨다운·확산·충전 곡선·이동 배율·발사 빔), 서버 권위 `CombatService.requestFire`(토큰·무기별 쿨다운·방향 검증·벡터 레이캐스트 벽 차단·대상 탐색 2.4 studs·`TakeDamage`), CHARGER 서버 충전(`ChargeStart`/`ChargeCancel`), 실드 연동(공격자 `실드에 막힘!` · 방어자 `공격 방어!` 피드백), `ScoreService`(처치·사망·점수 100·연속/최고 연속·피해량·명중·실드 방어·킬 피드·경기 종료 통계 스냅샷), `ActionService` Fire/SwitchWeapon/ChargeStart/ChargeCancel + 조작 payload 즉시 거부, PC 좌클릭·1/2/3 + 모바일 공격 버튼·무기 칩, HUD 무기/공격 상태·충전 게이지·점수 기록·킬 피드·알림·히트마커, `EffectsController` 발사 빔·히트 스파크·제거 폭발·실드 차단 호출, `tests/combat_weapons_test.luau` 279항목 + 설정 테스트 556항목 + 에너지·실드 277항목, `Pulse.rbxlx`·`PULSE-phase4.zip`, 문서 4종 갱신 |
| 2027-01-02 | **v0.5.0-phase5** | **5단계 완료** — GRID 3D 맵(`MapService.buildGridMap` · 42 구성 파트: 경계벽 4·2층 2·램프 4·난간 10·엄폐물 18·장식 4 + 스폰 원판 8 · `Config.Maps.GRID.Parts` · `Config.Map`), 게임 모드 4종(FFA 2~8 · Duel 2 · Duo 4 · Practice 1) + 목표 15점·180초·처치 1점·리스폰 3/1초, `MatchService` 8단계 상태 머신(Starting·Countdown·Ended·Result·Returning 추가 · 자동 카운트다운 3초 · 이동 고정 · 목표 점수 즉시 종료 · 시간 종료 승패 · 무승부 · 자동/버튼 로비 복귀), 자동 팀 배정 2:2와 팀킬 방지(`findTarget` 제외 · `FRIENDLY_FIRE` 차단 · `validateHit`), 리스폰 시스템(3초/1초 · 적과 먼 스폰 · 상태 초기화 · 종료 후 중단), `LobbyService`(`LobbyRequest` RemoteFunction 검증 · 모드 화이트리스트 · 조작 필드 거부) · `ActionService` 참가자 검사, `LobbyController` · `ResultController` 로비/결과 UI + HUD 매치 정보 줄·카운트다운, `CharacterAutoLoads=false` 서버 스폰/부활, `DataService.recordMatchResult`(연습장 제외), `tests/match_grid_test.luau` 315항목(16항목 + GRID + 보안) · 설정 테스트 860항목 · 4단계 테스트 281항목, `Pulse.rbxlx` · `PULSE-phase5.zip`, 문서 4종 갱신 |
| 2027-01-02 | **v0.6.1-phase6** | **6단계 완료** — 로비 v6(3D 전시 무대 `Workspace.PulseLobbyStage` 13파트+앵커·`Config.Lobby`·로비 카메라 환영 뷰·로그인·펄스 라인·모드 2×2·PLAY 펄스 링·이름 목록 8명), GRID 시각 개선(장식 16개 추가 · 구성 58·전체 70파트 · `MaxGridTotalParts 70` · 스폰 원판 색+`S1..S8`), `AnimationController`(Humanoid 상태 콜백·`Config.Animations` 11키 빈 값 건너뜀·pcall 방어·리스폰 재바인딩), `EffectsController` 확장(파트 풀 40/56·컷오프 240·무기별 빔·CHARGER 충전 발광·실드/착지/리스폰/피격 플래시·대시 잔상), `ShieldVisualService` 테두리 링(`PulseShieldRing`), `SoundService`(2D·SoundGroup·쿨다운·풀 2·볼륨 클램프·빈 ID 건너뜀·`Config.Sounds` 17키), HUD 중복 생성 방지·폭 조정·모바일 TextScaled, 멀티플레이 안정성(1대1·2대2 이탈 승리 `OpponentLeft`·멱등 종료·결과/전적 1회·리스폰 토큰·동시 처치 원자성·로비/결과 입력 차단·상태 변경분만 전송), 모바일 성능 실측(8명 틱당 13.7µs·서버 파트 생성 0), `tests/polish_stability_test.luau` 126항목 + 설정 1,065항목(6단계 99항목 추가) + 매치 319항목 갱신, `Pulse.rbxlx`·`PULSE-phase6.zip`, 문서 4종 갱신 |
| 2027-01-02 | **v0.6.1-phase6** | **6단계 수정(플레이 피드백 5가지)** — 로비 자유 이동(데크 40×36 + 경계 가드 4면 + 낙하 복구, 모바일 로비 전용 조이스틱·점프 배치), `CameraController` 신규(항상 Custom·CameraSubject=Humanoid · `CharacterAdded` 리스폰 재연결 · 로비 Scriptable 카메라 제거), `Config.getPhaseUiPolicy` 단계별 화면·입력 정책, 에너지 HUD 하단 중앙(`Config.computeEnergyHudLayout` · 800×420 폭 272 · 좁은 화면 자동 조정 · 겹침 0), 이동 상태 문구(`MovementLabel`·`setMovementState`) 삭제, 조작법 안내 전부 삭제(`KeyHintLabel`·키 안내 괄호·로비 힌트 2종), `tests/fix_verify_test.luau` 102항목 + 기존 2,245항목 유지, `Pulse.rbxlx` 643,754 bytes · `PULSE-phase6.zip` 재생성 |
| 2027-01-02 | **v0.6.2-phase6** | **로비 광장형 허브 리디자인** — `Config.Lobby` 84파트(광장 96×70·타일 4·계단 3·게이트+PULSE 간판·포탈 4종(FFA #38BDF8·Duel #A78BFA·Duo #34D399·Practice #F59E0B)·나무 6·크레이트 7·원경 6·현황판·화단 턱 4·투명 가드 4·장식 5, 단단한 파트 12개만 CanCollide) · `Config.findLobbyPortal` + `LobbyController.pollPortal` 0.2초 판정(SelectMode만 · 1초 쿨다운 · 자동 시작 금지) · `MapService.setLobbyPortalSelected`(선택 포탈 강조) · `MapService.setLobbyLighting` + `Config.Lighting`(로비 주간 ↔ 아레나 조명 · Atmosphere) · 3D 현황판 SurfaceGui(`대기 현황` + 세션 기록 상위 5명/`경기 기록 없음`) · `DataService.buildSessionRecords` · `MatchState.SessionRecords` · `SoundService.setMuted/toggleMuted` · `LobbyController` 전면 개편(슬림 아이콘 열 연습장·전적·사운드, 상태 카드, `▶ 게임 시작`/`참여 취소`, 전적 팝업) + `Config.computeLobbyLayout`(5종 화면 겹침 0) · `InputController` 로비 터치 하단 중앙 고정 · `fix_verify_test.luau` 191항목(+89) · 설정 1,074항목(+9) — 합계 **2,445 통과 / 0 실패**, `Pulse.rbxlx` 705,313 bytes · `PULSE-phase6.zip` 약 556 KB |
| 2027-01-02 | **v0.6.4-phase6** | **6단계 수정 4차(PULSE NEXUS 밝은 미래형 실내 아트리움 로비 — GRID와 정반대 계열)** — `Config.Lobby` **114파트**: 지름 116 원형 펄 바닥(#E2E8F0) · 12각 화이트 원주 외벽(#F8FAFC · 높이 28 · 원주 반지름 57.2) · 화이트 기둥 4 · 유리 스카이트(`Nexus_Skylight` Glass #BAE6FD) + 화이트 리브 6 · 네온 트림 4 · 중앙 코어(흰 베이스·CoreLight PointLight 1개·기울어진 링 2·흰 PULSE 간판 #0369A1/#38BDF8) · 4모드 독립 홀로그램 키오스크(발판 반지름 38 · 키오스크 44 · FFA −38°/Duel 0° 단상 0.5/Duo +38°/Practice 90° 아치) · Glass 진열 케이스 무기 3종(6파트) + 흰 페데스탈 + 흰 이름표 · 링 조명 캐릭터 스테이지 · 동심원 인레이 3겹 · 방사형 스트립 6 · 화살표 8 · 남쪽 스폰 원판/림 · 흰 프레임 현황판(−108°) · 단단함 23 / 장식 91 · 밝은 낮 조명(Brightness 2.8 · ClockTime 12 · Ambient 0.62/0.70/0.80 · OutdoorAmbient 0.70/0.78/0.88 · FogEnd 100000 · Atmosphere Density 0.05) — GRID 프리셋 무변경 · `Config.MapMaterials`에 Glass · `Config.UI` LobbySignTextColor/LobbySignSubTextColor/LobbyLabelBackdropColor · `Config.Lobby.SignTextColor/SignStrokeColor` · PointLight는 코어 1개만(터미널 강조는 패널·발판 투명도) · `fix_verify_test.luau` 282항목 · 설정 1,104항목 — 합계 **2,573 통과 / 0 실패**, `Pulse.rbxlx` 751,759 bytes · `PULSE-phase6.zip` 약 621,300 bytes(46파일) |
