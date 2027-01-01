--!strict
--[[
	PULSE · Config 정합성 테스트 (Roblox 없이 Luau CLI로 실행)
	────────────────────────────────────────────────────────────────────────
	이 파일은 run_config_test.py가 Config.luau 원문과 합쳐서 실행합니다.
	직접 `luau tests/config_consistency_test.luau` 로 실행하면 Config가 없어 실패합니다.

	검사 내용
	  1) Config.validate()가 문제 0건으로 통과하는가
	  2) 기획서 핵심 수치: 최대 에너지 100 / 대시 25 / 실드 40
	  3) 무기 3종(BLASTER · RAPID · CHARGER)의 존재·특징 분리·공정 밸런스
	  4) 모드 4종(FFA · Duel · Duo · Practice)의 인원·점수·시간 설정
	  5) 맵 GRID 메타(크기·스폰 8곳·충전 구역 3곳·경계)
	  6) UI·입력 기본값(색상 형식·터치 버튼 크기·PC 키 설정)
	  7) 저장 데이터 기본값(SchemaVersion 1)
	  8) Constants(Remote · Action · 오류 코드 · 속성/태그 키)
	  9) 2단계 이동(Movement)·펄스 대시(Dash) 수치와 Character 별칭 일치
	 10) 2단계 테스트용 구역(TestZone) 데이터
]]

local passed = 0
local failed = 0
local failures: { string } = {}

local function check(condition: boolean, name: string): ()
	if condition then
		passed += 1
		print("  [PASS] " .. name)
	else
		failed += 1
		table.insert(failures, name)
		print("  [FAIL] " .. name)
	end
end

local function checkEqual(actual: any, expected: any, name: string): ()
	if actual == expected then
		passed += 1
		print("  [PASS] " .. name .. " = " .. tostring(actual))
	else
		failed += 1
		local message = name .. " (기대 " .. tostring(expected) .. ", 실제 " .. tostring(actual) .. ")"
		table.insert(failures, message)
		print("  [FAIL] " .. message)
	end
end

local function isHex(value: string): boolean
	return string.match(value, "^#%x%x%x%x%x%x$") ~= nil
end

-- ────────────────────────────── 1) validate ──────────────────────────────
print("[1] Config.validate()")
local valid, issues = Config.validate()
check(valid, "Config.validate() 통과")
checkEqual(#issues, 0, "검증 문제 수")
for _, issue in issues do
	print("    · 문제: " .. issue)
end

-- ────────────────────────────── 2) 에너지 ──────────────────────────────
print("[2] 펄스 에너지 핵심 수치")
checkEqual(Config.Energy.Max, 100, "최대 에너지")
checkEqual(Config.Energy.DashCost, 25, "대시 소모")
checkEqual(Config.Energy.ShieldCost, 40, "실드 소모")
check(Config.Energy.DashCost > 0, "대시 소모는 양수")
check(Config.Energy.ShieldCost > 0, "실드 소모는 양수")
check(Config.Energy.DashCost <= Config.Energy.Max, "대시 소모 <= 최대 에너지")
check(Config.Energy.ShieldCost <= Config.Energy.Max, "실드 소모 <= 최대 에너지")
check(Config.Energy.DashCost + Config.Energy.ShieldCost <= Config.Energy.Max, "대시 1회 + 실드 1회 소모 <= 최대 에너지")
check(Config.Energy.AutoRegenPerSecond > 0, "자동 충전량은 양수")
check(Config.Energy.ZoneRegenPerSecond > 0, "충전 구역 회복량은 양수")
check(Config.Energy.ZoneRegenPerSecond >= Config.Energy.AutoRegenPerSecond, "충전 구역이 자동 충전보다 빠름")
check(Config.Energy.DeathResetTo == Config.Energy.Max, "부활 시 에너지 최대치 회복")
-- 최대 에너지로 대시·실드를 최소 한 번씩은 쓸 수 있어야 합니다.
check(math.floor(Config.Energy.Max / Config.Energy.DashCost) >= 1, "최대 에너지로 대시 가능")
check(math.floor(Config.Energy.Max / Config.Energy.ShieldCost) >= 2, "최대 에너지로 실드 2회 가능")
-- 자동 충전으로 대시 1회(25)를 다시 채우는 데 걸리는 시간 (지연 + 회복)
local dashRefillSeconds = Config.Energy.AutoRegenDelaySeconds + Config.Energy.DashCost / Config.Energy.AutoRegenPerSecond
check(dashRefillSeconds > 0 and dashRefillSeconds <= 10, "대시 1회 재충전 시간이 10초 이하 (" .. tostring(dashRefillSeconds) .. "초)")

-- ────────────────────────────── 3) 무기 ──────────────────────────────
print("[3] 무기 3종")
checkEqual(#Config.WeaponOrder, 3, "무기 종류 수")
checkEqual(Config.WeaponOrder[1], "BLASTER", "첫 번째 무기")
checkEqual(Config.WeaponOrder[2], "RAPID", "두 번째 무기")
checkEqual(Config.WeaponOrder[3], "CHARGER", "세 번째 무기")
checkEqual(Config.DefaultWeapon, "BLASTER", "기본 무기")
check(Config.getWeapon("존재하지않는무기") == nil, "없는 무기는 nil")
check(Config.getWeapon(Config.DefaultWeapon) ~= nil, "기본 무기 설정 존재")

local seenWeapons: { [string]: boolean } = {}
for _, weaponId in Config.WeaponOrder do
	local spec = Config.getWeapon(weaponId)
	check(spec ~= nil, "무기 설정 존재: " .. weaponId)
	if spec ~= nil then
		checkEqual(spec.Id, weaponId, "무기 Id 일치: " .. weaponId)
		check(not seenWeapons[weaponId], "무기 중복 없음: " .. weaponId)
		seenWeapons[weaponId] = true
		check(spec.Damage > 0, "피해량 양수: " .. weaponId)
		check(spec.FireRate > 0, "연사율 양수: " .. weaponId)
		check(spec.Range > 0, "사거리 양수: " .. weaponId)
		check(spec.ProjectileSpeed > 0, "투사체 속도 양수: " .. weaponId)
		check(spec.EnergyCost > 0 and spec.EnergyCost <= Config.Energy.Max, "발사 에너지 소모 범위 정상: " .. weaponId)
		check(spec.ChargeTimeSeconds >= 0, "충전 시간 0 이상: " .. weaponId)
		check(#spec.DisplayName > 0 and #spec.Role > 0, "표시 이름·역할 있음: " .. weaponId)

		-- 최대 에너지로 연속 발사할 수 있는 시간(초). 너무 짧으면(1초 미만) 쓸 수 없는 무기.
		local energyPerSecond = spec.EnergyCost * spec.FireRate
		local burstSeconds = Config.Energy.Max / energyPerSecond
		check(burstSeconds >= 1, "에너지 100으로 " .. weaponId .. " 연사 가능 시간 1초 이상 (" .. tostring(math.floor(burstSeconds * 100) / 100) .. "초)")
	end
end

local blaster = Config.getWeapon("BLASTER")
local rapid = Config.getWeapon("RAPID")
local charger = Config.getWeapon("CHARGER")
if blaster ~= nil and rapid ~= nil and charger ~= nil then
	print("[3-1] 무기 특징 분리 (공정 밸런스)")
	check(rapid.FireRate > blaster.FireRate, "래피드 연사율 > 블래스터 연사율")
	check(blaster.FireRate > charger.FireRate, "블래스터 연사율 > 차저 연사율")
	check(charger.Damage > blaster.Damage, "차저 피해량 > 블래스터 피해량")
	check(blaster.Damage > rapid.Damage, "블래스터 피해량 > 래피드 피해량")
	check(charger.Range > blaster.Range, "차저 사거리 > 블래스터 사거리")
	check(blaster.Range > rapid.Range, "블래스터 사거리 > 래피드 사거리")
	check(charger.ChargeTimeSeconds > 0, "차저는 충전 시간이 있다")
	check(blaster.ChargeTimeSeconds == 0 and rapid.ChargeTimeSeconds == 0, "블래스터·래피드는 즉시 발사")
	check(rapid.EnergyCost * rapid.FireRate > blaster.EnergyCost * blaster.FireRate, "래피드 초당 에너지 소모 > 블래스터")

	-- 공정 밸런스: 초당 최대 피해량(DPS)이 가장 높은 무기와 가장 낮은 무기의 차이가 2배를 넘지 않는다.
	local blasterDps = blaster.Damage * blaster.FireRate
	local rapidDps = rapid.Damage * rapid.FireRate
	local chargerDps = charger.Damage * charger.FireRate
	local maxDps = math.max(blasterDps, rapidDps, chargerDps)
	local minDps = math.min(blasterDps, rapidDps, chargerDps)
	check(minDps > 0 and maxDps / minDps <= 2, "무기 DPS 최대/최소 비율 2배 이하 (" .. tostring(math.floor(maxDps / minDps * 100) / 100) .. "배)")
	-- 차저는 한 발 피해량이 기본 체력의 절반 이상이어야 '고위력'답다.
	check(charger.Damage >= Config.Character.BaseHealth * 0.5, "차저 한 발 피해량 >= 기본 체력의 50%")
end

-- ────────────────────────────── 4) 모드 ──────────────────────────────
print("[4] 게임 모드 4종")
checkEqual(#Config.ModeOrder, 4, "모드 종류 수")
checkEqual(Config.DefaultMode, "FFA", "기본 모드")
check(Config.getMode("없는모드") == nil, "없는 모드는 nil")
for _, modeId in Config.ModeOrder do
	local spec = Config.getMode(modeId)
	check(spec ~= nil, "모드 설정 존재: " .. modeId)
	if spec ~= nil then
		checkEqual(spec.Id, modeId, "모드 Id 일치: " .. modeId)
		check(spec.MinPlayers >= 1, "최소 인원 1 이상: " .. modeId)
		check(spec.MaxPlayers >= spec.MinPlayers, "최대 인원 >= 최소 인원: " .. modeId)
		check(spec.MaxPlayers <= 8, "최대 인원 8명 이하: " .. modeId)
	end
end

local ffa = Config.getMode("FFA")
local duel = Config.getMode("Duel")
local duo = Config.getMode("Duo")
local practice = Config.getMode("Practice")
if ffa ~= nil and duel ~= nil and duo ~= nil and practice ~= nil then
	check(ffa.MinPlayers == 2 and ffa.MaxPlayers == 8, "FFA 2~8명")
	checkEqual(ffa.TeamCount, 0, "FFA는 팀 없음")
	check(duel.MinPlayers == 2 and duel.MaxPlayers == 2, "Duel 2명")
	check(duel.TeamCount == 2 and duel.TeamSize == 1, "Duel 1대1 구조")
	check(duo.MinPlayers == 4 and duo.MaxPlayers == 4, "Duo 4명")
	check(duo.TeamCount == 2 and duo.TeamSize == 2, "Duo 2대2 구조")
	check(practice.MinPlayers == 1 and practice.MaxPlayers == 1, "Practice 1명")
	check(practice.IsPractice, "Practice는 연습장")
	check(practice.ScoreLimit == 0 and practice.TimeLimitSeconds == 0, "Practice는 점수·시간 제한 없음")
	check(ffa.ScoreLimit > 0 and ffa.TimeLimitSeconds > 0, "FFA 점수·시간 제한 있음")
	check(duel.ScoreLimit > 0 and duel.TimeLimitSeconds > 0, "Duel 점수·시간 제한 있음")
	check(duo.ScoreLimit > 0 and duo.TimeLimitSeconds > 0, "Duo 점수·시간 제한 있음")
	check(not ffa.IsPractice and not duel.IsPractice and not duo.IsPractice, "FFA·Duel·Duo는 연습장이 아님")
	check(duel.TimeLimitSeconds < ffa.TimeLimitSeconds, "1대1은 개인전보다 짧게 진행")
end

-- ────────────────────────────── 5) 맵 GRID ──────────────────────────────
print("[5] 맵 GRID 메타")
checkEqual(Config.DefaultMap, "GRID", "기본 맵")
check(Config.getMap("없는맵") == nil, "없는 맵은 nil")
local grid = Config.getMap("GRID")
check(grid ~= nil, "GRID 설정 존재")
if grid ~= nil then
	checkEqual(grid.Id, "GRID", "맵 Id")
	check(grid.Size.X == 160 and grid.Size.Z == 112, "경기장 크기 160 × 112 studs")
	check(grid.Size.Y == 32, "경기장 높이 32 studs")
	check(grid.SecondFloorHeight > 0 and grid.SecondFloorHeight < grid.Size.Y, "2층 높이가 경기장 높이 안에 있음")
	checkEqual(grid.FloorY, 0, "바닥 높이")
	check(#grid.Features >= 4, "맵 특징 항목 4개 이상")

	local featureSet: { [string]: boolean } = {}
	for _, feature in grid.Features do
		featureSet[feature] = true
	end
	check(featureSet["CenterPlaza"] == true, "중앙 광장 특징 있음")
	check(featureSet["LeftLane"] == true and featureSet["RightLane"] == true, "좌우 통로 특징 있음")
	check(featureSet["SecondFloor"] == true, "2층 구조 특징 있음")
	check(featureSet["Cover"] == true, "엄폐물 특징 있음")
	check(featureSet["EnergyZones"] == true, "충전 구역 특징 있음")

	checkEqual(#grid.EnergyZones, 3, "충전 구역 수")
	local zoneIds: { [string]: boolean } = {}
	local maxZoneRegen = 0
	for _, zone in grid.EnergyZones do
		check(zone.Id ~= "" and not zoneIds[zone.Id], "충전 구역 Id 고유: " .. zone.Id)
		zoneIds[zone.Id] = true
		check(zone.Radius > 0 and zone.Height > 0, "충전 구역 크기 양수: " .. zone.Id)
		check(zone.RegenPerSecond > 0, "충전 구역 회복량 양수: " .. zone.Id)
		check(math.abs(zone.Position.X) <= grid.Size.X / 2 and math.abs(zone.Position.Z) <= grid.Size.Z / 2, "충전 구역이 경기장 안: " .. zone.Id)
		if zone.RegenPerSecond > maxZoneRegen then
			maxZoneRegen = zone.RegenPerSecond
		end
	end
	check(zoneIds["CenterPlaza"] == true and zoneIds["LeftLane"] == true and zoneIds["RightLane"] == true, "중앙 광장·좌우 통로 충전 구역 존재")

	checkEqual(#grid.SpawnPoints, 8, "스폰 지점 수 (개인전 8명 수용)")
	local spawnIds: { [number]: boolean } = {}
	local spawnPositions: { [string]: boolean } = {}
	for _, spawn in grid.SpawnPoints do
		check(not spawnIds[spawn.Id], "스폰 Id 고유: " .. tostring(spawn.Id))
		spawnIds[spawn.Id] = true
		check(math.abs(spawn.Position.X) <= grid.Size.X / 2, "스폰 X 경계 안: " .. tostring(spawn.Id))
		check(math.abs(spawn.Position.Z) <= grid.Size.Z / 2, "스폰 Z 경계 안: " .. tostring(spawn.Id))
		check(spawn.Position.Y >= grid.FloorY and spawn.Position.Y <= grid.Size.Y, "스폰 Y 경계 안: " .. tostring(spawn.Id))
		check(spawn.Position.Y >= 3, "스폰이 바닥에 묻히지 않게 위에 있음: " .. tostring(spawn.Id))
		local key = tostring(spawn.Position.X) .. "," .. tostring(spawn.Position.Z)
		check(not spawnPositions[key], "스폰 위치 중복 없음: " .. tostring(spawn.Id))
		spawnPositions[key] = true
	end
end

-- ────────────────────────────── 6) UI · 입력 ──────────────────────────────
print("[6] UI · 입력 기본 설정")
check(isHex(Config.UI.EnergyColor), "에너지 색상 형식 #RRGGBB")
check(isHex(Config.UI.EnergyLowColor), "에너지 경고색 형식 #RRGGBB")
check(isHex(Config.UI.ShieldColor), "실드 색상 형식 #RRGGBB")
check(isHex(Config.UI.PanelColor), "패널 색상 형식 #RRGGBB")
check(isHex(Config.UI.TextColor), "글자 색상 형식 #RRGGBB")
check(Config.UI.EnergyColor ~= Config.UI.EnergyLowColor, "정상색과 경고색이 다름")
check(Config.UI.EnergyLowThreshold > 0 and Config.UI.EnergyLowThreshold <= 0.5, "경고 임계값이 0~50% 사이")
check(Config.UI.EnergyBarWidth >= 200 and Config.UI.EnergyBarHeight >= 12, "에너지 바 크기 적절")
check(Config.UI.TouchButtonSize >= 48, "터치 버튼 48px 이상 (모바일 최소 터치 영역)")
check(Config.UI.TouchButtonSize >= 64, "터치 버튼 64px 이상 (2단계 요구: 손가락으로 누르기 편한 크기)")
check(Config.UI.TouchButtonSize <= 120, "터치 버튼 120px 이하 (화면 가림 방지)")
check(Config.UI.JoystickRadius >= 32, "조이스틱 반지름 32px 이상")
check(Config.UI.MobileScale > 0 and Config.UI.DesktopScale > 0, "UI 배율 양수")
check(Config.UI.JoystickKnobSize > 0 and Config.UI.JoystickKnobSize < Config.UI.JoystickRadius * 2, "조이스틱 손잡이 크기가 받침 안에 들어감")
check(isHex(Config.UI.TouchButtonColor) and isHex(Config.UI.JumpButtonColor) and isHex(Config.UI.DashButtonColor), "터치 버튼 색상 형식 #RRGGBB")
check(isHex(Config.UI.TouchButtonDisabledColor) and isHex(Config.UI.CooldownOverlayColor), "대시 비활성·오버레이 색상 형식 #RRGGBB")
check(Config.Input.Mobile.UseVirtualJoystick, "모바일 가상 조이스틱 사용")
check(Config.Input.Mobile.UseTouchButtons, "모바일 터치 버튼 사용")
check(Config.Input.Mobile.DashButton, "모바일 대시 버튼 사용")
check(#Config.Input.Desktop.Fire >= 1, "PC 발사 키 설정 있음")
check(#Config.Input.Desktop.Dash >= 1, "PC 대시 키 설정 있음")
check(#Config.Input.Desktop.Sprint >= 1, "PC 달리기 키 설정 있음")
check(#Config.Input.Desktop.Shield >= 1, "PC 실드 키 설정 있음")
check(#Config.Input.Desktop.SwitchWeapon == 3, "PC 무기 전환 키 3개 (1·2·3)")
check(Config.Input.MaxActionsPerSecond > 0, "초당 요청 상한 양수")
for _, key in Config.Input.Desktop.Fire do
	check(#key > 0, "발사 키 이름 비어 있지 않음")
end

-- 2단계 PC 키: Shift = 달리기, Q = 대시, Space = 점프, WASD = 이동 (2단계 요구사항)
local function contains(list: { string }, value: string): boolean
	for _, item in list do
		if item == value then
			return true
		end
	end
	return false
end
check(contains(Config.Input.Desktop.Sprint, "LeftShift"), "PC 달리기 키에 LeftShift 포함")
check(contains(Config.Input.Desktop.Sprint, "RightShift"), "PC 달리기 키에 RightShift 포함")
check(#Config.Input.Desktop.Dash == 1 and contains(Config.Input.Desktop.Dash, "Q"), "PC 대시 키는 Q 하나 (Shift와 겹치지 않음)")
check(contains(Config.Input.Desktop.Jump, "Space"), "PC 점프 키는 Space")
check(contains(Config.Input.Desktop.MoveForward, "W") and contains(Config.Input.Desktop.MoveBackward, "S"), "PC 이동 WAS")
check(contains(Config.Input.Desktop.MoveLeft, "A") and contains(Config.Input.Desktop.MoveRight, "D"), "PC 이동 AD")

-- ────────────────────────────── 7) 저장 데이터 ──────────────────────────────
print("[7] 저장 데이터 기본값")
check(Config.Data.SchemaVersion >= 1, "SchemaVersion 1 이상")
checkEqual(Config.Data.DefaultProfile.SchemaVersion, Config.Data.SchemaVersion, "DefaultProfile.SchemaVersion 일치")
check(isHex(Config.Data.DefaultProfile.PulseColor), "기본 펄스 색상 형식 #RRGGBB")
check(Config.Data.DefaultProfile.PulseColor == Config.Appearance.DefaultPulseColor, "기본 펄스 색상이 외형 기본값과 일치")
checkEqual(Config.Data.DefaultProfile.Stats.MatchesPlayed, 0, "기본 MatchesPlayed")
checkEqual(Config.Data.DefaultProfile.Stats.Wins, 0, "기본 Wins")
checkEqual(Config.Data.DefaultProfile.Stats.Kills, 0, "기본 Kills")
checkEqual(Config.Data.DefaultProfile.Stats.Deaths, 0, "기본 Deaths")
check(Config.Data.DefaultProfile.Settings.SfxEnabled == true, "기본 효과음 켜짐")
check(Config.Data.DefaultProfile.Settings.MusicEnabled == true, "기본 음악 켜짐")

-- ────────────────────────────── 8) Constants ──────────────────────────────
print("[8] Constants (Remote 이름·코드·키)")
check(#Constants.Remotes.FolderName > 0, "Remote 폴더 이름 비어 있지 않음")
check(#Constants.Remotes.ReadyAttribute > 0, "Ready 속성 키 비어 있지 않음")

local remoteNames: { [string]: boolean } = {}
local remoteCount = 0
for _, name in Constants.Remotes.Events do
	remoteCount += 1
	check(#name > 0, "RemoteEvent 이름 비어 있지 않음")
	check(string.sub(name, 1, 6) == "Pulse_", "RemoteEvent 이름이 Pulse_ 로 시작: " .. name)
	check(remoteNames[name] ~= true, "RemoteEvent 이름 고유: " .. name)
	remoteNames[name] = true
end
for _, name in Constants.Remotes.Functions do
	remoteCount += 1
	check(#name > 0, "RemoteFunction 이름 비어 있지 않음")
	check(string.sub(name, 1, 6) == "Pulse_", "RemoteFunction 이름이 Pulse_ 로 시작: " .. name)
	check(remoteNames[name] ~= true, "Remote 이름이 Events·Functions 통틀어 고유: " .. name)
	remoteNames[name] = true
end
checkEqual(remoteCount, 8, "정의된 Remote 총 개수 (Event 6 + Function 2)")
check(remoteNames[Constants.Remotes.Events.ActionRequest] == true, "ActionRequest Remote 정의 있음")
check(remoteNames[Constants.Remotes.Events.ActionResponse] == true, "ActionResponse Remote 정의 있음")

for _, phaseName in Constants.MatchPhase do
	check(#phaseName > 0, "MatchPhase 값 비어 있지 않음: " .. phaseName)
end
check(Constants.MatchPhase.Idle == "Idle" and Constants.MatchPhase.Waiting == "Waiting", "MatchPhase Idle·Waiting 값")
check(Constants.MatchPhase.Starting == "Starting" and Constants.MatchPhase.InProgress == "InProgress" and Constants.MatchPhase.Ended == "Ended", "MatchPhase 나머지 상태 값")

local actionCount = 0
for _, actionName in Constants.Actions do
	actionCount += 1
	check(#actionName > 0, "Action 값 비어 있지 않음: " .. actionName)
end
checkEqual(actionCount, 6, "Action 종류 수")
check(Constants.Actions.Dash == "Dash" and Constants.Actions.Shield == "Shield" and Constants.Actions.Fire == "Fire", "대시·실드·발사 Action 이름")
check(Constants.Actions.SwitchWeapon == "SwitchWeapon" and Constants.Actions.RequestState == "RequestState", "무기 전환·상태 요청 Action 이름")
check(Constants.Actions.Sprint == "Sprint", "2단계 달리기 Action 이름")

local errorCount = 0
local errorCodes: { [string]: boolean } = {}
for _, code in Constants.Errors do
	errorCount += 1
	check(#code > 0 and not errorCodes[code], "응답 코드 고유·비어 있지 않음: " .. code)
	errorCodes[code] = true
end
check(errorCount >= 10, "응답 코드 10종 이상")
check(errorCodes["NOT_IMPLEMENTED_PHASE_2"] == true, "1단계 예정 응답 코드 존재")
check(errorCodes["INVALID_DIRECTION"] == true, "2단계 방향 오류 코드 존재")
check(errorCodes["ALREADY_DASHING"] == true and errorCodes["DASH_BLOCKED"] == true, "2단계 대시 거부 코드 존재")
check(errorCodes["AIR_DASH_DISABLED"] == true and errorCodes["NO_CHARACTER"] == true, "2단계 공중 대시·캐릭터 없음 코드 존재")

for _, key in Constants.Attributes do
	check(string.sub(key, 1, 6) == "Pulse_", "속성 키가 Pulse_ 로 시작: " .. key)
end
for _, tag in Constants.Tags do
	check(string.sub(tag, 1, 6) == "Pulse_", "태그가 Pulse_ 로 시작: " .. tag)
end

check(#Constants.DataStore.StoreName > 0, "저장소 이름 비어 있지 않음")
checkEqual(Constants.DataStore.SchemaVersion, Config.Data.SchemaVersion, "Constants.DataStore.SchemaVersion = Config.Data.SchemaVersion")
check(#Constants.DataStore.KeyPrefix > 0, "저장 키 접두사 비어 있지 않음")
check(Constants.DataStore.MaxRetries >= 1 and Constants.DataStore.AutosaveIntervalSeconds >= 30, "저장 재시도·자동 저장 간격 적절")
check(Constants.Limits.ActionBurstCapacity > 0 and Constants.Limits.ActionRefillPerSecond > 0, "요청 속도 제한 상한 양수")
check(Constants.Limits.ActionBurstCapacity == Config.Input.MaxActionsPerSecond, "속도 제한 상한이 Config.Input.MaxActionsPerSecond와 일치")

-- ────────────────────────────── 9) 2단계 이동 · 대시 ──────────────────────────────
print("[9] 2단계 이동(Movement) · 펄스 대시(Dash)")
checkEqual(Config.Phase, 2, "Config.Phase")
checkEqual(Config.Version, "0.2.0-phase2", "Config.Version")
checkEqual(Constants.Version, Config.Version, "Constants.Version = Config.Version")

local movement = Config.Movement
local dash = Config.Dash
check(movement ~= nil, "Config.Movement 존재")
check(dash ~= nil, "Config.Dash 존재")
if movement ~= nil and dash ~= nil then
	checkEqual(movement.WalkSpeed, 16, "Movement.WalkSpeed")
	checkEqual(movement.SprintSpeed, 22, "Movement.SprintSpeed")
	checkEqual(movement.JumpPower, 50, "Movement.JumpPower")
	checkEqual(movement.UseJumpPower, true, "Movement.UseJumpPower")
	check(type(movement.AirControl) == "number" and movement.AirControl >= 0 and movement.AirControl <= 1, "Movement.AirControl 참고값 0~1")

	check(dash.Speed >= 65 and dash.Speed <= 75, "Dash.Speed 65~75 studs/s (" .. tostring(dash.Speed) .. ")")
	check(dash.Duration >= 0.18 and dash.Duration <= 0.22, "Dash.Duration 0.18~0.22초 (" .. tostring(dash.Duration) .. ")")
	check(dash.Cooldown >= 1.0 and dash.Cooldown <= 1.2, "Dash.Cooldown 1.0~1.2초 (" .. tostring(dash.Cooldown) .. ")")
	check(dash.WallRayPadding >= 2.0 and dash.WallRayPadding <= 2.5, "Dash.WallRayPadding 2.0~2.5 studs (" .. tostring(dash.WallRayPadding) .. ")")
	checkEqual(dash.AllowAirDash, true, "Dash.AllowAirDash")
	checkEqual(dash.RequestRateLimit, Config.Input.MaxActionsPerSecond, "Dash.RequestRateLimit = Input.MaxActionsPerSecond")
	checkEqual(dash.RequestRateLimit, Constants.Limits.ActionRefillPerSecond, "Dash.RequestRateLimit = Constants.Limits.ActionRefillPerSecond")
	checkEqual(Constants.Limits.ActionBurstCapacity, Config.Input.MaxActionsPerSecond, "ActionBurstCapacity = MaxActionsPerSecond")
	check(dash.MaxDirectionMagnitude >= 1 and dash.MaxDirectionMagnitude <= 4, "Dash.MaxDirectionMagnitude 1~4")

	-- 에너지 소모는 Config.Energy.DashCost(25)을 그대로 참조하고 Dash에 중복 정의하지 않습니다.
	checkEqual(Config.Energy.DashCost, 25, "Energy.DashCost = 25")
	check(dash.EnergyCost == nil, "Dash에 EnergyCost를 중복 정의하지 않음")
	check(dash.Energy == nil, "Dash에 Energy 표를 중복 정의하지 않음")

	local maxDashDistance = dash.Speed * dash.Duration
	check(maxDashDistance >= 10 and maxDashDistance <= 20, "대시 1회 최대 거리 10~20 studs (" .. tostring(math.floor(maxDashDistance * 100) / 100) .. ")")
	check(dash.Cooldown > dash.Duration, "대시 쿨다운 > 대시 지속 시간")
	check(maxDashDistance - dash.WallRayPadding > 0, "벽 앞 여유 거리를 빼도 대시 거리가 남음")

	-- Character는 Movement·Dash를 가리키는 별칭 (중복 정의 금지)
	checkEqual(Config.Character.WalkSpeed, movement.WalkSpeed, "Character.WalkSpeed = Movement.WalkSpeed")
	checkEqual(Config.Character.JumpPower, movement.JumpPower, "Character.JumpPower = Movement.JumpPower")
	checkEqual(Config.Character.DashDurationSeconds, dash.Duration, "Character.DashDurationSeconds = Dash.Duration")
	checkEqual(Config.Character.DashCooldownSeconds, dash.Cooldown, "Character.DashCooldownSeconds = Dash.Cooldown")
	check(math.abs(Config.Character.DashDistanceStuds - maxDashDistance) < 1e-9, "Character.DashDistanceStuds = Speed × Duration")
end

-- ────────────────────────────── 10) 2단계 테스트용 구역 ──────────────────────────────
print("[10] 2단계 테스트용 구역(TestZone)")
local testZone = Config.TestZone
check(testZone ~= nil, "Config.TestZone 존재")
if testZone ~= nil then
	check(testZone.FloorSize.X > 0 and testZone.FloorSize.Z > 0 and testZone.FloorSize.Y > 0, "테스트 구역 바닥 크기 양수")
	check(isHex(testZone.FloorColor), "테스트 구역 바닥 색상 #RRGGBB")
	local floorTop = testZone.FloorPosition.Y + testZone.FloorSize.Y / 2
	checkEqual(floorTop, 0, "테스트 구역 바닥 윗면 Y (0)")
	check(math.abs(testZone.SpawnPosition.X) <= testZone.FloorSize.X / 2 and math.abs(testZone.SpawnPosition.Z) <= testZone.FloorSize.Z / 2, "테스트 구역 스폰이 바닥 안에 있음")
	check(testZone.SpawnPosition.Y > floorTop, "테스트 구역 스폰이 바닥 위에 있음")

	local wallCount = 0
	local coverCount = 0
	local boundaryCount = 0
	for _, part in testZone.Parts do
		if part.Role == "Wall" then
			wallCount += 1
		elseif part.Role == "Cover" then
			coverCount += 1
		elseif part.Role == "Boundary" then
			boundaryCount += 1
		end
		check(isHex(part.Color), "테스트 파트 색상 #RRGGBB: " .. part.Name)
		check(contains(Config.TestZoneMaterials, part.Material), "테스트 파트 Material 허용 목록: " .. part.Name)
		check(math.abs(part.Position.X) + part.Size.X / 2 <= testZone.FloorSize.X / 2 + 1e-6, "테스트 파트 X가 바닥 안: " .. part.Name)
		check(math.abs(part.Position.Z) + part.Size.Z / 2 <= testZone.FloorSize.Z / 2 + 1e-6, "테스트 파트 Z가 바닥 안: " .. part.Name)
	end
	check(wallCount >= 1, "테스트 구역 벽(Wall) 최소 1개")
	check(coverCount >= 1, "테스트 구역 엄폐물(Cover) 최소 1개")
	check(boundaryCount == 4, "테스트 구역 경계벽 4개")
	check(#testZone.Parts == 8, "테스트 구역 파트 8개 (벽 2 · 엄폐물 2 · 경계벽 4)")
end
check(Constants.Tags.TestZone == "Pulse_TestZone" and Constants.Tags.TestWall == "Pulse_TestWall", "테스트 구역 태그 키")
check(Constants.Attributes.TestZonePart == "Pulse_TestZonePart", "테스트 구역 파트 속성 키")
check(Constants.Attributes.Sprinting == "Pulse_Sprinting" and Constants.Attributes.Dashing == "Pulse_Dashing", "이동 상태 속성 키")

-- ────────────────────────────── 결과 ──────────────────────────────
print("────────────────────────────────────────")
print(string.format("결과: %d 통과 / %d 실패 (총 %d)", passed, failed, passed + failed))
if failed > 0 then
	for _, name in failures do
		print("  실패: " .. name)
	end
	error("Config 정합성 테스트 실패: " .. tostring(failed) .. "건")
end
print("ALL PASS")
