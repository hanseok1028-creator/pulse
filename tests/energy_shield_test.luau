--!strict
--[[
	PULSE · 3단계 에너지·실드·충전 구역 로직 테스트 (Roblox 없이 Luau CLI로 실행)
	────────────────────────────────────────────────────────────────────────
	이 파일은 run_energy_shield_test.py가 Types · Config · Constants ·
	EnergyService · MovementService · MatchService · CombatService ·
	MapService · ShieldVisualService · ActionService 원문과 Roblox 스텁을 합쳐 실행합니다.
	직접 `luau tests/energy_shield_test.luau`로 실행하면 __M 이 없어 실패합니다.

	검사 내용 (요구사항 12항목)
	   0) 설정 검증 · 충전 구역 시각 파트 3곳 생성
	   1) 에너지 최대치 100 제한 (초과 회복 클램프 · 음수 불가)
	   2) 초당 기본 회복 10 (2.5초 지연 뒤 정확한 속도)
	   3) 대시 25 소모
	   4) 실드 40 소모 (실드 상태 · 만료 시각 · 재사용 대기 시각)
	   5) 에너지 부족 시 대시(<25)·실드(<40) 사용 불가
	   6) 실드 지속시간 만료 · 재사용 대기 중 연속 발동 차단 · 실드 중 이동/달리기/대시 가능
	   7) 실드 공격 차단 판정 (validateHit · tryBlockHit — 활성 중 피해 0/blocked, 종료 후 통과)
	   8) 충전 구역 A(+30/s)·B(+20/s)·C(+20/s)별 회복 속도 (기본 10 합산 · 최대 100 제한)
	   9) 충전 구역 진입 시 추가 회복 시작 · 이탈 시 즉시 중단 · 경계 판정
	  10) 여러 플레이어의 에너지·실드·충전 구역 동시 이용 상태 분리 · 점유 표시
	  11) 비정상 원격 요청 차단 (속도 제한 · 중복 실드 · 잘못된 액션/에너지 조작 payload)
	  12) 플레이어 퇴장 시 에너지·실드·3D 구체·점유 상태 정리 (+ ShieldVisualService 수명주기)
]]

print("PULSE 3단계 에너지·실드·충전 구역 로직 테스트 시작")

local Config = __M.Config
local Constants = __M.Constants
local EnergyService = __M.EnergyService
local MovementService = __M.MovementService
local MatchService = __M.MatchService
local ScoreService = __M.ScoreService
local CombatService = __M.CombatService
local MapService = __M.MapService
local ShieldVisualService = __M.ShieldVisualService
local ActionService = __M.ActionService

local passed = 0
local failed = 0
local failures: { string } = {}

local function check(name: string, condition: boolean, detail: any?): ()
	if condition then
		passed += 1
		print("  [PASS] " .. name)
	else
		failed += 1
		table.insert(failures, name .. (if detail ~= nil then " (" .. tostring(detail) .. ")" else ""))
		print("  [FAIL] " .. name .. (if detail ~= nil then "  → " .. tostring(detail) else ""))
	end
end

local function checkEq(name: string, actual: any, expected: any): ()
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

local function approx(a: number, b: number, eps: number?): boolean
	local tolerance = if eps ~= nil then eps else 1e-6
	return math.abs(a - b) <= tolerance
end

local function checkApprox(name: string, actual: number, expected: number, eps: number?): ()
	if approx(actual, expected, eps) then
		passed += 1
		print("  [PASS] " .. name .. " ≈ " .. tostring(expected))
	else
		failed += 1
		local message = name .. " (기대 " .. tostring(expected) .. ", 실제 " .. tostring(actual) .. ")"
		table.insert(failures, message)
		print("  [FAIL] " .. message)
	end
end

-- ────────────────────────────── 테스트 도우미 ──────────────────────────────

EnergyService.init()
MovementService.init()
MatchService.init()
ScoreService.init()
MapService.init()
ShieldVisualService.init()
ActionService.init()
EnergyService.setNotifier(nil)
MovementService.setNotifier(nil)

-- 실드 시각 효과 리스너: 호출 기록(spy) + 실제 ShieldVisualService 부착/제거 (init.server와 같은 배선)
local shieldEvents: { any } = {}

EnergyService.setShieldVisualListener(function(player: any, active: boolean)
	table.insert(shieldEvents, { userId = player.UserId, active = active })
	if active then
		ShieldVisualService.attach(player)
	else
		ShieldVisualService.detach(player)
	end
end)

local function countShieldEvents(userId: number, active: boolean): number
	local n = 0
	for _, event in shieldEvents do
		if event.userId == userId and event.active == active then
			n += 1
		end
	end
	return n
end

local function makeTestPlayer(userId: number, options: any?): any
	local opts = options or {}
	local player: any = { UserId = userId, Name = "Tester" .. tostring(userId), _attributes = {} }
	function player:GetAttribute(key: string): any
		return rawget(self, "_attributes")[key]
	end
	function player:SetAttribute(key: string, value: any): ()
		rawget(self, "_attributes")[key] = value
	end
	if opts.pulseColor ~= nil then
		player:SetAttribute(Constants.Attributes.PulseColor, opts.pulseColor)
	end

	local character = newFakeInstance("Model")
	local humanoid = newFakeInstance("Humanoid")
	humanoid.Health = 100
	humanoid.WalkSpeed = 16
	humanoid.JumpPower = 0
	humanoid.UseJumpPower = false
	humanoid.FloorMaterial = if opts.airborne then Enum.Material.Air else Enum.Material.Plastic
	humanoid.MoveDirection = Vector3.zero
	humanoid.Parent = character

	local root = newFakeInstance("Part")
	root.Name = "HumanoidRootPart"
	local position = if opts.position ~= nil then opts.position else Vector3.new(0, 3, 0)
	root.Position = position
	root.CFrame = newCFrame(position, if opts.look ~= nil then opts.look else Vector3.new(0, 0, -1))
	root.Parent = character

	player.Character = character
	return { player = player, character = character, humanoid = humanoid, root = root }
end

local function setEnergy(t: any, value: number): ()
	EnergyService.ensure(t.player)
	EnergyService.setCurrent(t.player, value)
end

local function getZoneVisuals(label: string): (any, any, any)
	local part = MapService.getEnergyZonePart(label)
	if part == nil then
		return nil, nil, nil
	end
	local glow = part:FindFirstChild("ZoneGlow")
	local billboard = part:FindFirstChild("ZoneLabel")
	local text = if billboard ~= nil then billboard:FindFirstChild("Text") else nil
	return part, glow, text
end

local function containsText(haystack: any, needle: string): boolean
	return type(haystack) == "string" and string.find(haystack, needle, 1, true) ~= nil
end

-- ────────────────────────────── 0) 설정 · 충전 구역 시각 파트 ──────────────────────────────
print("[0] 설정 검증 · 충전 구역 시각 파트 3곳 생성")
local valid, issues = Config.validate()
check("Config.validate() 통과", valid == true, #issues)
checkEq("Config.Phase", Config.Phase, 5)
checkEq("Config.Version", Config.Version, "0.5.0-phase5")
checkEq("최대 에너지", Config.Energy.Max, 100)
checkEq("기본 자동 회복", Config.Energy.AutoRegenPerSecond, 10)
checkEq("자동 회복 지연", Config.Energy.AutoRegenDelaySeconds, 2.5)
checkEq("대시 소모", Config.Energy.DashCost, 25)
checkEq("실드 소모", Config.Energy.ShieldCost, 40)
checkEq("실드 지속시간", Config.Energy.ShieldDurationSeconds, 3.5)
checkEq("실드 재사용 대기", Config.Energy.ShieldCooldownSeconds, 2.5)

local energyFolder = __workspace:FindFirstChild("PulseEnergyZones")
check("Workspace.PulseEnergyZones 폴더 생성", energyFolder ~= nil and energyFolder.ClassName == "Folder")
check("5단계: GRID 정식 맵 폴더 생성 (PulseGridMap)", __workspace:FindFirstChild("PulseGridMap") ~= nil)
if energyFolder ~= nil then
	checkEq("충전 구역 파트 3개 (A·B·C)", #energyFolder:GetChildren(), 3)
end
local partA0 = MapService.getEnergyZonePart("A")
local partB0 = MapService.getEnergyZonePart("B")
local partC0 = MapService.getEnergyZonePart("C")
check("구역 A/B/C 파트 모두 존재", partA0 ~= nil and partB0 ~= nil and partC0 ~= nil)
if partA0 ~= nil then
	checkEq("구역 A 파트 이름", partA0.Name, "EnergyZone_A")
	checkEq("구역 A 파트 CanCollide false (지나가기만 해도 감지)", partA0.CanCollide, false)
	checkEq("구역 A 파트 Anchored true", partA0.Anchored, true)
	checkEq("구역 A 파트 Material Neon", partA0.Material, Enum.Material.Neon)
	checkEq("구역 A 파트 Shape Cylinder", partA0.Shape, Enum.PartType.Cylinder)
	checkEq("구역 A 파트 ZoneLabel 속성", partA0:GetAttribute(Constants.Attributes.ZoneLabel), "A")
	checkEq("구역 A 파트 ZoneId 속성", partA0:GetAttribute(Constants.Attributes.ZoneId), "CenterPlaza")
	checkEq("구역 A 파트 ZoneRegen 속성", partA0:GetAttribute(Constants.Attributes.ZoneRegen), 30)
	checkEq("구역 A 파트 OccupiedCount 초기 0", partA0:GetAttribute(Constants.Attributes.OccupiedCount), 0)
	check("구역 A 파트 EnergyZone 태그", __collectionService:HasTag(partA0, Constants.Tags.EnergyZone) == true)
	checkApprox("구역 A 파트 X 위치 0", partA0.CFrame.Position.X, 0, 1e-9)
	checkApprox("구역 A 파트 바닥 높이 0.12", partA0.CFrame.Position.Y, 0.12, 1e-9)
	checkApprox("구역 A 파트 지름 28 (반지름 14 × 2)", partA0.Size.Y, 28, 1e-9)
end
checkEq("buildEnergyZones 재실행 → 3곳", MapService.buildEnergyZones(), 3)
checkEq("재실행 후에도 구역 A 점유 0", MapService.getZoneOccupantCount("A"), 0)

-- ────────────────────────────── 1) 에너지 최대치 100 제한 ──────────────────────────────
print("[1] 에너지 최대치 100 제한 (초과 회복 클램프 · 음수 불가)")
local p1 = makeTestPlayer(201)
checkEq("setCurrent(150) → 100 상한", EnergyService.setCurrent(p1.player, 150), 100)
checkEq("setCurrent(-20) → 0 하한", EnergyService.setCurrent(p1.player, -20), 0)
checkEq("setCurrent(NaN) → 0", EnergyService.setCurrent(p1.player, 0 / 0), 0)
EnergyService.setCurrent(p1.player, 98)
EnergyService.update(p1.player, 1.0, true, 30, 50.0)
checkEq("98에서 구역 A(40/s) 1초 회복 → 138이 아니라 100 상한", EnergyService.getCurrent(p1.player), 100)
for i = 1, 100 do
	EnergyService.update(p1.player, 0.1, true, 30, 50.0 + i * 0.1)
end
checkEq("최대치에서 10초 더 있어도 100 유지", EnergyService.getCurrent(p1.player), 100)

-- ────────────────────────────── 2) 초당 기본 회복 10 ──────────────────────────────
print("[2] 초당 기본 회복 10/s (마지막 소모 2.5초 지연 뒤 정확한 속도)")
local p2 = makeTestPlayer(202)
setEnergy(p2, 100)
local ok2 = EnergyService.spendDash(p2.player, 100.0)
check("대시 소모(25) 성공", ok2 == true)
checkEq("100 → 75", EnergyService.getCurrent(p2.player), 75)
local dt2 = 0.05
local samples: { [number]: number } = {}
for i = 1, 120 do
	local t = 100.0 + i * dt2
	EnergyService.update(p2.player, dt2, false, nil, t)
	if i == 48 or i == 50 or i == 51 or i == 70 or i == 100 or i == 120 then
		samples[i] = EnergyService.getCurrent(p2.player)
	end
end
checkApprox("지연 중(2.4초): 75 유지", samples[48] or -1, 75, 1e-6)
checkApprox("지연 경계(2.5초): 아직 75", samples[50] or -1, 75, 1e-6)
checkApprox("지연 직후 0.05초: 75.5 (+0.5)", samples[51] or -1, 75.5, 1e-6)
checkApprox("지연 후 1초(103.5): 85 (+10)", samples[70] or -1, 85, 1e-4)
checkApprox("지연 후 2.5초(105.0): 100", samples[100] or -1, 100, 1e-4)
checkApprox("최대 100에서 멈춤", samples[120] or -1, 100, 1e-6)

local p2b = makeTestPlayer(203)
setEnergy(p2b, 100)
EnergyService.spend(p2b.player, 50, 200.0)
EnergyService.update(p2b.player, 0.05, false, nil, 202.5)
checkApprox("지연 경계 200+2.5초: 50 유지", EnergyService.getCurrent(p2b.player), 50, 1e-6)
for i = 1, 10 do
	EnergyService.update(p2b.player, 0.1, false, nil, 202.5 + i * 0.1)
end
checkApprox("기본 회복 1초에 정확히 +10 (50→60)", EnergyService.getCurrent(p2b.player), 60, 1e-4)
local e2b = EnergyService.get(p2b.player)
check("LastRegenRate = 10", e2b ~= nil and e2b.LastRegenRate == 10)

-- ────────────────────────────── 3) 대시 25 소모 ──────────────────────────────
print("[3] 대시 25 소모")
local p3 = makeTestPlayer(204)
setEnergy(p3, 100)
local dOk, dCode = MovementService.requestDash(p3.player, { X = 1, Y = 0, Z = 0 }, 300.0)
check("대시 승인", dOk == true and dCode == Constants.Errors.Accepted, dCode)
checkEq("대시 후 에너지 100 → 75", EnergyService.getCurrent(p3.player), 75)
check("spendDash(true) 25 추가 차감", EnergyService.spendDash(p3.player, 300.5) == true)
checkEq("에너지 75 → 50", EnergyService.getCurrent(p3.player), 50)
for _ = 1, 4 do
	MovementService.step(0.05)
end

-- ────────────────────────────── 4) 실드 40 소모 ──────────────────────────────
print("[4] 실드 40 소모")
local p4 = makeTestPlayer(205)
setEnergy(p4, 100)
local s4Ok, s4Code = EnergyService.requestShield(p4.player, 400.0)
check("실드 승인", s4Ok == true and s4Code == Constants.Errors.Accepted, s4Code)
checkEq("실드 후 에너지 100 → 60", EnergyService.getCurrent(p4.player), 60)
check("실드 활성", EnergyService.isShieldActive(p4.player, 400.0) == true)
checkApprox("실드 남은 시간 3.5초", EnergyService.getShieldRemaining(p4.player, 400.0), 3.5, 1e-9)
checkApprox("활성 중 재사용 대기 표시는 0", EnergyService.getShieldCooldownRemaining(p4.player, 400.0), 0, 1e-9)
local entry4 = EnergyService.get(p4.player)
check("ShieldExpiresAt = 403.5", entry4 ~= nil and entry4.ShieldActive == true and approx(entry4.ShieldExpiresAt, 403.5, 1e-9))
check("ShieldCooldownUntil = 406.0 (만료 403.5 + 대기 2.5)", entry4 ~= nil and approx(entry4.ShieldCooldownUntil, 406.0, 1e-9))
checkEq("실드 활성 시각 리스너(true) 호출", countShieldEvents(205, true), 1)

-- ────────────────────────────── 5) 에너지 부족 차단 ──────────────────────────────
print("[5] 에너지 부족 시 대시(<25)·실드(<40) 사용 불가")
local p5 = makeTestPlayer(206)
setEnergy(p5, 24)
local d5Ok, d5Code = MovementService.requestDash(p5.player, { X = 1, Y = 0, Z = 0 }, 500.0)
check("에너지 24 < 25 → 대시 NOT_ENOUGH_ENERGY", d5Ok == false and d5Code == Constants.Errors.NotEnoughEnergy, d5Code)
checkEq("거부 시 에너지 24 유지", EnergyService.getCurrent(p5.player), 24)
setEnergy(p5, 25)
local d5bOk, d5bCode = MovementService.requestDash(p5.player, { X = 1, Y = 0, Z = 0 }, 500.1)
check("정확히 25 → 대시 승인", d5bOk == true and d5bCode == Constants.Errors.Accepted, d5bCode)
checkEq("에너지 25 → 0", EnergyService.getCurrent(p5.player), 0)
for _ = 1, 4 do
	MovementService.step(0.05)
end

local p6 = makeTestPlayer(207)
setEnergy(p6, 39)
local s6Ok, s6Code = EnergyService.requestShield(p6.player, 510.0)
check("에너지 39 < 40 → 실드 NOT_ENOUGH_ENERGY", s6Ok == false and s6Code == Constants.Errors.NotEnoughEnergy, s6Code)
checkEq("거부 시 에너지 39 유지", EnergyService.getCurrent(p6.player), 39)
check("거부 시 실드 비활성", EnergyService.isShieldActive(p6.player, 510.0) == false)
checkEq("거부 시 시각 리스너(true) 없음", countShieldEvents(207, true), 0)
setEnergy(p6, 40)
local s6bOk, s6bCode = EnergyService.requestShield(p6.player, 510.5)
check("정확히 40 → 실드 승인", s6bOk == true and s6bCode == Constants.Errors.Accepted, s6bCode)
checkEq("에너지 40 → 0", EnergyService.getCurrent(p6.player), 0)
check("실드 활성", EnergyService.isShieldActive(p6.player, 510.5) == true)

-- ────────────────────────────── 6) 실드 지속시간 · 재사용 대기 ──────────────────────────────
print("[6] 실드 지속시간 만료 · 재사용 대기 중 연속 발동 차단")
local p7 = makeTestPlayer(208)
setEnergy(p7, 100)
local a1, c1 = EnergyService.requestShield(p7.player, 1000.0)
check("첫 실드 승인", a1 == true and c1 == Constants.Errors.Accepted, c1)
checkEq("에너지 100 → 60", EnergyService.getCurrent(p7.player), 60)
local dupOk, dupCode = EnergyService.requestShield(p7.player, 1001.0)
check("활성 중 중복 실드 → ALREADY_SHIELDED", dupOk == false and dupCode == Constants.Errors.AlreadyShielded, dupCode)
checkEq("중복 시도 후 에너지 60 유지", EnergyService.getCurrent(p7.player), 60)
check("지속시간 직전(1003.49) 활성", EnergyService.isShieldActive(p7.player, 1003.49) == true)
checkApprox("1003.49에 남은 시간 0.01", EnergyService.getShieldRemaining(p7.player, 1003.49), 0.01, 1e-9)
EnergyService.update(p7.player, 0.05, false, nil, 1003.5)
check("1003.5 만료 → 활성 해제", EnergyService.isShieldActive(p7.player, 1003.5) == false)
local entry7 = EnergyService.get(p7.player)
check("entry.ShieldActive = false (만료 처리)", entry7 ~= nil and entry7.ShieldActive == false)
check("만료 시 시각 리스너(false) 호출", countShieldEvents(208, false) >= 1)
checkApprox("만료 직후 재사용 대기 2.5초", EnergyService.getShieldCooldownRemaining(p7.player, 1003.5), 2.5, 1e-6)
local cd1Ok, cd1Code = EnergyService.requestShield(p7.player, 1004.0)
check("재사용 대기 중(1004.0) → ON_COOLDOWN", cd1Ok == false and cd1Code == Constants.Errors.OnCooldown, cd1Code)
local cd2Ok, cd2Code = EnergyService.requestShield(p7.player, 1005.99)
check("대기 직전(1005.99) → ON_COOLDOWN", cd2Ok == false and cd2Code == Constants.Errors.OnCooldown, cd2Code)
checkApprox("만료 update의 자동 회복(+0.5)으로 에너지 60.5", EnergyService.getCurrent(p7.player), 60.5, 1e-4)
checkApprox("대기 중 거부 시 에너지 60.5 유지", EnergyService.getCurrent(p7.player), 60.5, 1e-4)
local a2, c2 = EnergyService.requestShield(p7.player, 1006.0)
check("대기 경과(1006.0) 후 재발동 승인", a2 == true and c2 == Constants.Errors.Accepted, c2)
checkApprox("두 번째 실드 후 에너지 60.5 → 20.5", EnergyService.getCurrent(p7.player), 20.5, 1e-4)
local a3, c3 = EnergyService.requestShield(p7.player, 1006.5)
check("두 번째 실드 활성 중 중복 → ALREADY_SHIELDED", a3 == false and c3 == Constants.Errors.AlreadyShielded, c3)
checkApprox("에너지 20.5 유지 (에너지 부족으로 세 번째 불가)", EnergyService.getCurrent(p7.player), 20.5, 1e-4)

-- 실드 활성 중에도 이동·달리기·대시는 그대로 가능 (이동 속도 0 처리 금지)
local p7b = makeTestPlayer(209)
setEnergy(p7b, 100)
local b1, bc1 = EnergyService.requestShield(p7b.player, 2000.0)
check("실드 활성(2000) 승인", b1 == true and bc1 == Constants.Errors.Accepted, bc1)
checkEq("실드 후 에너지 60", EnergyService.getCurrent(p7b.player), 60)
local spOk, spCode = MovementService.setSprint(p7b.player, true, 2001.0)
check("실드 중 달리기 승인", spOk == true and spCode == Constants.Errors.Ok, spCode)
checkEq("실드 중 달리기 WalkSpeed 22", p7b.humanoid.WalkSpeed, 22)
local sdOk, sdCode = MovementService.requestDash(p7b.player, { X = 1, Y = 0, Z = 0 }, 2001.5)
check("실드 중 대시 승인", sdOk == true and sdCode == Constants.Errors.Accepted, sdCode)
checkEq("실드 중 대시 에너지 60 → 35", EnergyService.getCurrent(p7b.player), 35)
for _ = 1, 4 do
	MovementService.step(0.05)
end
checkEq("대시 종료 후 기록해 둔 달리기 속도 22 복원", p7b.humanoid.WalkSpeed, 22)
check("대시·달리기 후에도 실드는 그대로 활성", EnergyService.isShieldActive(p7b.player, 2002.0) == true)

-- ────────────────────────────── 7) 실드 공격 차단 판정 ──────────────────────────────
print("[7] 실드 공격 차단 판정 (validateHit · tryBlockHit)")
local attacker = makeTestPlayer(210, { position = Vector3.new(0, 3, 0) })
local target = makeTestPlayer(211, { position = Vector3.new(0, 3, 10) })
setEnergy(target, 100)
local sh7Ok = EnergyService.requestShield(target.player, 3000.0)
check("대상 실드 활성(3000)", sh7Ok == true)
check("tryBlockHit(target, 3001) = true", EnergyService.tryBlockHit(target.player, 3001.0) == true)
check("CombatService.tryBlockHit 래퍼도 true", CombatService.tryBlockHit(target.player, 3001.0) == true)
local h1Valid, h1Damage, h1Code, h1Blocked = CombatService.validateHit(attacker.player, target.player, "BLASTER", 10, 3001.0)
check("실드 활성 중 validateHit: 타당 true", h1Valid == true)
checkEq("실드 차단 시 피해 0", h1Damage, 0)
check("실드 차단 응답 코드 SHIELD_BLOCKED", h1Code == Constants.Errors.ShieldBlocked, h1Code)
check("blocked = true", h1Blocked == true)
local h2Valid, h2Damage, h2Code, h2Blocked = CombatService.validateHit(attacker.player, target.player, "CHARGER", 50, 3001.0)
check("차저(60)도 실드로 차단(피해 0 · blocked)", h2Valid == true and h2Damage == 0 and h2Code == Constants.Errors.ShieldBlocked and h2Blocked == true, h2Code)
EnergyService.update(target.player, 0.05, false, nil, 3003.5)
check("3003.5 실드 만료 → tryBlockHit false", EnergyService.tryBlockHit(target.player, 3003.5) == false)
local h3Valid, h3Damage, h3Code, h3Blocked = CombatService.validateHit(attacker.player, target.player, "BLASTER", 10, 3003.5)
check("실드 종료 후 validateHit: 피해 25 · blocked false", h3Valid == true and h3Damage == 25 and h3Code == Constants.Errors.Ok and h3Blocked == false, tostring(h3Code) .. "/" .. tostring(h3Damage))
local h4Valid, h4Damage, h4Code, h4Blocked = CombatService.validateHit(attacker.player, target.player, "CHARGER", 100, 3003.5)
check("실드 종료 후 차저 피해 60", h4Valid == true and h4Damage == 60 and h4Code == Constants.Errors.Ok and h4Blocked == false)
local sValid, sDamage, sCode, sBlocked = CombatService.validateHit(attacker.player, attacker.player, "BLASTER", 5, 3003.5)
check("자기 자신 공격 → InvalidPayload", sValid == false and sDamage == 0 and sCode == Constants.Errors.InvalidPayload and sBlocked == false)
local wValid, wDamage, wCode = CombatService.validateHit(attacker.player, target.player, "NO_SUCH_WEAPON", 5, 3003.5)
check("없는 무기 → InvalidWeapon", wValid == false and wDamage == 0 and wCode == Constants.Errors.InvalidWeapon)
local rValid, rDamage, rCode = CombatService.validateHit(attacker.player, target.player, "BLASTER", 999, 3003.5)
check("사거리 밖 → InvalidPayload", rValid == false and rDamage == 0 and rCode == Constants.Errors.InvalidPayload)
local deadTarget = makeTestPlayer(212)
setEnergy(deadTarget, 100)
EnergyService.requestShield(deadTarget.player, 3010.0)
deadTarget.humanoid.Health = 0
local ddValid, ddDamage, ddCode = CombatService.validateHit(attacker.player, deadTarget.player, "BLASTER", 5, 3011.0)
check("사망한 대상 → Dead (실드보다 생존 검사 먼저)", ddValid == false and ddDamage == 0 and ddCode == Constants.Errors.Dead, ddCode)

-- ────────────────────────────── 8) 충전 구역 A/B/C 회복 속도 ──────────────────────────────
print("[8] 충전 구역 A(+30/s)·B(+20/s)·C(+20/s)별 회복 속도 (기본 10 합산 · 최대 100 제한)")
local zoneA = MapService.findEnergyZone(Vector3.new(0, 3, 0))
local zoneB = MapService.findEnergyZone(Vector3.new(-36, 3, 0))
local zoneC = MapService.findEnergyZone(Vector3.new(36, 3, 0))
check("(0,3,0) → 구역 A", zoneA ~= nil and zoneA.Label == "A", if zoneA ~= nil then zoneA.Label else "nil")
check("(-36,3,0) → 구역 B", zoneB ~= nil and zoneB.Label == "B", if zoneB ~= nil then zoneB.Label else "nil")
check("(36,3,0) → 구역 C", zoneC ~= nil and zoneC.Label == "C", if zoneC ~= nil then zoneC.Label else "nil")
if zoneA ~= nil and zoneB ~= nil and zoneC ~= nil then
	checkEq("구역 A Id", zoneA.Id, "CenterPlaza")
	checkEq("구역 B Id", zoneB.Id, "LeftLane")
	checkEq("구역 C Id", zoneC.Id, "RightLane")
	checkEq("구역 A 회복량", zoneA.RegenPerSecond, 30)
	checkEq("구역 B 회복량", zoneB.RegenPerSecond, 20)
	checkEq("구역 C 회복량", zoneC.RegenPerSecond, 20)
	check("getEnergyZoneByLabel('A') = CenterPlaza", MapService.getEnergyZoneByLabel("A") ~= nil and MapService.getEnergyZoneByLabel("A").Id == "CenterPlaza")
	check("getEnergyZoneByLabel('없음') = nil", MapService.getEnergyZoneByLabel("Z") == nil)
end

local function chargeInZone(userId: number, zone: any, startEnergy: number): number
	local tp = makeTestPlayer(userId, { position = Vector3.new(zone.Position.X, 3, zone.Position.Z) })
	setEnergy(tp, 100)
	EnergyService.spend(tp.player, 100 - startEnergy, 600.0)
	EnergyService.setChargingZone(tp.player, zone)
	for i = 1, 70 do
		local t = 600.0 + i * 0.05
		EnergyService.update(tp.player, 0.05, true, zone.RegenPerSecond, t)
	end
	return EnergyService.getCurrent(tp.player)
end
if zoneA ~= nil and zoneB ~= nil and zoneC ~= nil then
	checkApprox("구역 A: 50 → 90 (기본 10 + 30 = 40/s × 1초)", chargeInZone(220, zoneA, 50), 90, 1e-4)
	checkApprox("구역 B: 50 → 80 (기본 10 + 20 = 30/s × 1초)", chargeInZone(221, zoneB, 50), 80, 1e-4)
	checkApprox("구역 C: 50 → 80 (기본 10 + 20 = 30/s × 1초)", chargeInZone(222, zoneC, 50), 80, 1e-4)
end

local pz = makeTestPlayer(223, { position = Vector3.new(0, 3, 0) })
local foundZone = MapService.findEnergyZone(pz.root.Position)
setEnergy(pz, 50)
EnergyService.setChargingZone(pz.player, foundZone)
EnergyService.update(pz.player, 0.5, foundZone ~= nil, if foundZone ~= nil then foundZone.RegenPerSecond else nil, 700.0)
local ez = EnergyService.get(pz.player)
checkEq("구역 A 안 0.5초 → 50 + 20 = 70", EnergyService.getCurrent(pz.player), 70)
check("entry.ChargingZoneLabel = A", ez ~= nil and ez.ChargingZoneLabel == "A")
check("entry.ChargingZoneName = 중앙 광장", ez ~= nil and ez.ChargingZoneName == "중앙 광장")
check("entry.ZoneRegenPerSecond = 30", ez ~= nil and ez.ZoneRegenPerSecond == 30)
check("entry.LastRegenRate = 40 (기본 10 + 구역 30)", ez ~= nil and ez.LastRegenRate == 40)

local pcap = makeTestPlayer(224)
setEnergy(pcap, 100)
EnergyService.spend(pcap.player, 10, 800.0)
EnergyService.setChargingZone(pcap.player, zoneA)
for i = 1, 70 do
	EnergyService.update(pcap.player, 0.05, true, 30, 800.0 + i * 0.05)
end
checkApprox("구역 A: 90에서 1.5초 지연 후 1초(40) 회복 → 100 상한", EnergyService.getCurrent(pcap.player), 100, 1e-6)

local pout = makeTestPlayer(225)
setEnergy(pout, 100)
EnergyService.spend(pout.player, 50, 600.0)
EnergyService.setChargingZone(pout.player, nil)
for i = 1, 70 do
	EnergyService.update(pout.player, 0.05, false, nil, 600.0 + i * 0.05)
end
checkApprox("구역 밖 기본 회복 10/s: 1초에 50 → 60", EnergyService.getCurrent(pout.player), 60, 1e-4)

-- ────────────────────────────── 9) 진입 시 추가 회복 · 이탈 시 즉시 중단 ──────────────────────────────
print("[9] 충전 구역 진입 시 추가 회복 시작 · 이탈 시 즉시 중단 · 경계 판정")
local p9 = makeTestPlayer(226)
setEnergy(p9, 50)
EnergyService.setChargingZone(p9.player, nil)
EnergyService.update(p9.player, 0.5, false, nil, 504.0)
checkApprox("구역 밖 0.5초: 50 → 55 (+5 · 10/s)", EnergyService.getCurrent(p9.player), 55, 1e-4)
EnergyService.setChargingZone(p9.player, zoneA)
EnergyService.update(p9.player, 0.5, true, zoneA.RegenPerSecond, 504.5)
checkApprox("구역 A 진입 후 0.5초: 55 → 75 (+20 · 40/s)", EnergyService.getCurrent(p9.player), 75, 1e-4)
local e9 = EnergyService.get(p9.player)
check("진입 중 회복 속도 40/s", e9 ~= nil and e9.LastRegenRate == 40)
EnergyService.setChargingZone(p9.player, nil)
EnergyService.update(p9.player, 0.5, false, nil, 505.0)
checkApprox("구역 이탈 후 같은 0.5초: 75 → 80 (+5만 · 추가 회복 즉시 중단)", EnergyService.getCurrent(p9.player), 80, 1e-4)
check("이탈 시 구역 상태 nil·0", e9 ~= nil and e9.ChargingZoneLabel == nil and e9.ZoneRegenPerSecond == 0)
check("이탈 후 회복 속도 10/s", e9 ~= nil and e9.LastRegenRate == 10)

local insideA = MapService.findEnergyZone(Vector3.new(13.9, 3, 0))
local outsideA = MapService.findEnergyZone(Vector3.new(14.1, 3, 0))
check("구역 A 안쪽 경계 (13.9,3,0) → A", insideA ~= nil and insideA.Label == "A")
check("구역 A 바깥 (14.1,3,0) → nil", outsideA == nil)
local jumpInA = MapService.findEnergyZone(Vector3.new(0, 9.5, 0))
check("구역 A 안에서 점프(0,9.5,0) → 여전히 A (Height 10)", jumpInA ~= nil and jumpInA.Label == "A")
check("구역 A 위로 벗어남 (0,10.1,0) → nil", MapService.findEnergyZone(Vector3.new(0, 10.1, 0)) == nil)
local insideB = MapService.findEnergyZone(Vector3.new(-43.9, 3, 0))
local outsideB = MapService.findEnergyZone(Vector3.new(-44.1, 3, 0))
check("구역 B 안쪽 경계 (-43.9,3,0) → B", insideB ~= nil and insideB.Label == "B")
check("구역 B 바깥 (-44.1,3,0) → nil", outsideB == nil)

-- ────────────────────────────── 10) 여러 플레이어 동시 이용 분리 · 점유 표시 ──────────────────────────────
print("[10] 여러 플레이어의 에너지·실드·충전 구역 동시 이용 상태 분리 · 점유 표시")
local m1 = makeTestPlayer(230, { position = Vector3.new(0, 3, 0) })
local m2 = makeTestPlayer(231, { position = Vector3.new(-36, 3, 0) })
local m3 = makeTestPlayer(232, { position = Vector3.new(20, 3, 30) })
for _, m in { m1, m2, m3 } do
	setEnergy(m, 100)
	EnergyService.spend(m.player, 50, 700.0)
	EnergyService.setChargingZone(m.player, MapService.findEnergyZone(m.root.Position))
end
for i = 1, 70 do
	local t = 700.0 + i * 0.05
	for _, m in { m1, m2, m3 } do
		local entry = EnergyService.get(m.player)
		local label = if entry ~= nil then entry.ChargingZoneLabel else nil
		local zone = if label ~= nil then MapService.getEnergyZoneByLabel(label) else nil
		EnergyService.update(m.player, 0.05, zone ~= nil, if zone ~= nil then zone.RegenPerSecond else nil, t)
	end
end
checkApprox("플레이어1(구역 A): 50 → 90 (+40/s)", EnergyService.getCurrent(m1.player), 90, 1e-4)
checkApprox("플레이어2(구역 B): 50 → 80 (+30/s)", EnergyService.getCurrent(m2.player), 80, 1e-4)
checkApprox("플레이어3(구역 밖): 50 → 60 (+10/s)", EnergyService.getCurrent(m3.player), 60, 1e-4)
checkEq("플레이어1 충전 구역 라벨 A", EnergyService.getChargingZoneLabel(m1.player), "A")
checkEq("플레이어2 충전 구역 라벨 B", EnergyService.getChargingZoneLabel(m2.player), "B")
checkEq("플레이어3 충전 구역 라벨 nil", EnergyService.getChargingZoneLabel(m3.player), nil)

local m1ShieldOk = EnergyService.requestShield(m1.player, 800.0)
check("플레이어1만 실드 활성", m1ShieldOk == true and EnergyService.isShieldActive(m1.player, 801.0) == true)
check("플레이어2 실드 비활성", EnergyService.isShieldActive(m2.player, 801.0) == false)
check("플레이어3 실드 비활성", EnergyService.isShieldActive(m3.player, 801.0) == false)
checkApprox("플레이어1 실드 후 에너지 90 → 50", EnergyService.getCurrent(m1.player), 50, 1e-4)
checkApprox("플레이어2 에너지 80 유지 (영향 없음)", EnergyService.getCurrent(m2.player), 80, 1e-6)
checkApprox("플레이어3 에너지 60 유지 (영향 없음)", EnergyService.getCurrent(m3.player), 60, 1e-6)
local _, _, _, block1 = CombatService.validateHit(m2.player, m1.player, "BLASTER", 10, 801.0)
check("플레이어1은 실드로 공격 차단(blocked)", block1 == true)
local _, dmg2, code2, block2 = CombatService.validateHit(m1.player, m2.player, "BLASTER", 10, 801.0)
check("플레이어2는 실드 없음 → 피해 25", dmg2 == 25 and code2 == Constants.Errors.Ok and block2 == false)

-- 점유 표시: 구역 파트 속성 · 투명도 · 빛 밝기 · 라벨
local partA10, glowA10, textA10 = getZoneVisuals("A")
local partB10, glowB10, textB10 = getZoneVisuals("B")
local partC10, glowC10, textC10 = getZoneVisuals("C")
check("구역 A·B·C 파트와 빛·라벨 인스턴스 존재", partA10 ~= nil and glowA10 ~= nil and textA10 ~= nil and partC10 ~= nil and glowC10 ~= nil and textC10 ~= nil)
checkEq("점유 반영 전 구역 A 인원 0", MapService.getZoneOccupantCount("A"), 0)
checkEq("점유 반영({A=1,B=1})으로 바뀐 구역 수 2", MapService.applyZoneOccupancy({ A = 1, B = 1 }), 2)
checkEq("구역 A OccupiedCount = 1", MapService.getZoneOccupantCount("A"), 1)
checkEq("구역 B OccupiedCount = 1", MapService.getZoneOccupantCount("B"), 1)
checkEq("구역 C OccupiedCount = 0", MapService.getZoneOccupantCount("C"), 0)
checkEq("구역 A OccupiedCount 속성 1", partA10:GetAttribute(Constants.Attributes.OccupiedCount), 1)
checkEq("구역 A ZoneOccupied 속성 true", partA10:GetAttribute(Constants.Attributes.ZoneOccupied), true)
checkEq("구역 B OccupiedCount 속성 1", partB10:GetAttribute(Constants.Attributes.OccupiedCount), 1)
checkEq("구역 C OccupiedCount 속성 0", partC10:GetAttribute(Constants.Attributes.OccupiedCount), 0)
checkEq("구역 C ZoneOccupied 속성 false", partC10:GetAttribute(Constants.Attributes.ZoneOccupied), false)
checkApprox("구역 A 사용 중 투명도 0.15", partA10.Transparency, 0.15, 1e-9)
checkApprox("구역 C 비어 있을 때 투명도 0.5", partC10.Transparency, 0.5, 1e-9)
checkApprox("구역 A 사용 중 빛 밝기 2.2", glowA10.Brightness, 2.2, 1e-9)
checkApprox("구역 C 비어 있을 때 빛 밝기 0.4", glowC10.Brightness, 0.4, 1e-9)
check("구역 A 라벨에 '사용 중 1명'", containsText(textA10.Text, "사용 중 1명"), textA10.Text)
check("구역 A 라벨에 '+30/s'", containsText(textA10.Text, "+30/s"), textA10.Text)
checkEq("구역 C 라벨 원래 문구", textC10.Text, "C · 충전 +20/s")
checkEq("같은 인원 재적용 → 바뀐 구역 0", MapService.applyZoneOccupancy({ A = 1, B = 1 }), 0)
checkEq("한 명 더 들어오면({A=2,B=1}) 바뀐 구역 1", MapService.applyZoneOccupancy({ A = 2, B = 1 }), 1)
checkEq("구역 A OccupiedCount 2", partA10:GetAttribute(Constants.Attributes.OccupiedCount), 2)
check("구역 A 라벨에 '사용 중 2명'", containsText(textA10.Text, "사용 중 2명"), textA10.Text)
checkEq("모두 나가면({}) 바뀐 구역 2", MapService.applyZoneOccupancy({}), 2)
checkEq("구역 A OccupiedCount 0 복귀", partA10:GetAttribute(Constants.Attributes.OccupiedCount), 0)
checkEq("구역 A ZoneOccupied false 복귀", partA10:GetAttribute(Constants.Attributes.ZoneOccupied), false)
checkEq("구역 A 라벨 원복", textA10.Text, "A · 충전 +30/s")
checkApprox("구역 A 투명도 0.5 복귀", partA10.Transparency, 0.5, 1e-9)
checkApprox("구역 A 빛 밝기 0.4 복귀", glowA10.Brightness, 0.4, 1e-9)

-- ────────────────────────────── 11) 비정상 원격 요청 차단 ──────────────────────────────
print("[11] 비정상 원격 요청 차단 (ActionService.handle — 속도 제한 · 중복 실드 · 조작 payload)")
local p11 = makeTestPlayer(240)
setEnergy(p11, 100)
local r1 = ActionService.handle(p11.player, "not a table", 8100.0)
check("표가 아닌 요청 → INVALID_PAYLOAD", r1.ok == false and r1.code == Constants.Errors.InvalidPayload, r1.code)
local r2 = ActionService.handle(p11.player, nil, 8100.0)
check("nil 요청 → INVALID_PAYLOAD", r2.ok == false and r2.code == Constants.Errors.InvalidPayload, r2.code)
local r3 = ActionService.handle(p11.player, { action = 123 }, 8100.0)
check("action이 문자열이 아님 → INVALID_PAYLOAD", r3.ok == false and r3.code == Constants.Errors.InvalidPayload, r3.code)
local r4 = ActionService.handle(p11.player, { action = "Shield", payload = "bad" }, 8100.0)
check("payload가 표가 아님 → INVALID_PAYLOAD", r4.ok == false and r4.code == Constants.Errors.InvalidPayload, r4.code)
local r5 = ActionService.handle(p11.player, { action = "Teleport" }, 8100.0)
check("알 수 없는 액션 → UNKNOWN_ACTION", r5.ok == false and r5.code == Constants.Errors.UnknownAction, r5.code)
local r6 = ActionService.handle(p11.player, { action = "Shield", payload = { energy = 999 } }, 8100.0)
check("에너지 조작 payload(Shield) → INVALID_PAYLOAD", r6.ok == false and r6.code == Constants.Errors.InvalidPayload, r6.code)
checkEq("조작 시도 후 에너지 100 유지", EnergyService.getCurrent(p11.player), 100)
check("조작 시도 후 실드 비활성", EnergyService.isShieldActive(p11.player, 8100.0) == false)
local r7 = ActionService.handle(p11.player, { action = "Sprint", payload = { sprinting = true, energy = 999 } }, 8100.0)
check("에너지 조작 payload(Sprint) → INVALID_PAYLOAD", r7.ok == false and r7.code == Constants.Errors.InvalidPayload, r7.code)
checkEq("Sprint WalkSpeed 16 유지", p11.humanoid.WalkSpeed, 16)
local r8 = ActionService.handle(p11.player, { action = "Dash", payload = { direction = { X = "east", Y = 0, Z = 0 }, energy = 500 } }, 8100.0)
check("Dash payload에 에너지 조작 → INVALID_PAYLOAD", r8.ok == false and r8.code == Constants.Errors.InvalidPayload, r8.code)
local r9 = ActionService.handle(p11.player, { action = "Dash", payload = { direction = "east" } }, 8100.0)
check("Dash 방향 형식 오류 → INVALID_DIRECTION", r9.ok == false and r9.code == Constants.Errors.InvalidDirection, r9.code)
checkEq("잘못된 Dash 후 에너지 100 유지", EnergyService.getCurrent(p11.player), 100)
local r10 = ActionService.handle(p11.player, { action = "Fire" }, 8100.0)
check("매치 진행 전 Fire → NOT_IN_MATCH (4단계부터 Fire 처리)", r10.ok == false and r10.code == Constants.Errors.NotInMatch, r10.code)
local r11 = ActionService.handle(p11.player, { action = "SwitchWeapon", payload = { weaponId = "CHARGER" } }, 8100.0)
check("SwitchWeapon(CHARGER) → ACCEPTED (4단계)", r11.ok == true and r11.code == Constants.Errors.Accepted and r11.weaponId == "CHARGER", r11.code)
local r11b = ActionService.handle(p11.player, { action = "SwitchWeapon", payload = { weaponId = "NOPE" } }, 8100.01)
check("잘못된 무기 id → INVALID_WEAPON", r11b.ok == false and r11b.code == Constants.Errors.InvalidWeapon, r11b.code)
local r11c = ActionService.handle(p11.player, { action = "SwitchWeapon", payload = { weaponId = "BLASTER", damage = 999 } }, 8100.02)
check("SwitchWeapon 조작 payload → INVALID_PAYLOAD", r11c.ok == false and r11c.code == Constants.Errors.InvalidPayload, r11c.code)

-- Shield 토큰 버킷: 같은 시각 20회 버스트 → 승인 1 + ALREADY_SHIELDED 19, 21번째 RATE_LIMITED
local p12 = makeTestPlayer(241)
setEnergy(p12, 100)
local accepted12, already12, limited12, other12 = 0, 0, 0, 0
for _ = 1, 20 do
	local res = ActionService.handle(p12.player, { action = "Shield" }, 8200.0)
	if res.ok == true then
		accepted12 += 1
	elseif res.code == Constants.Errors.AlreadyShielded then
		already12 += 1
	elseif res.code == Constants.Errors.RateLimited then
		limited12 += 1
	else
		other12 += 1
	end
end
checkEq("같은 시각 Shield 20회 중 승인 1회", accepted12, 1)
checkEq("나머지 19회는 ALREADY_SHIELDED", already12, 19)
checkEq("20회까지는 RATE_LIMITED 없음", limited12, 0)
checkEq("예상 밖 응답 코드 없음", other12, 0)
checkEq("실드 1회만 40 차감되어 에너지 60", EnergyService.getCurrent(p12.player), 60)
local over12 = ActionService.handle(p12.player, { action = "Shield" }, 8200.0)
check("21번째 Shield 요청 → RATE_LIMITED", over12.ok == false and over12.code == Constants.Errors.RateLimited, over12.code)
checkEq("속도 제한 거부 후 에너지 60 유지", EnergyService.getCurrent(p12.player), 60)
local later12 = ActionService.handle(p12.player, { action = "Shield" }, 8200.5)
check("0.5초 뒤 토큰 충전 → RATE_LIMITED 대신 ALREADY_SHIELDED", later12.ok == false and later12.code == Constants.Errors.AlreadyShielded, later12.code)

-- 정상 경로: 빈 payload 실드 승인 + 중복 차단
local p14 = makeTestPlayer(242)
setEnergy(p14, 100)
local ok14 = ActionService.handle(p14.player, { action = "Shield", payload = {} }, 8300.0)
check("빈 payload Shield → ACCEPTED", ok14.ok == true and ok14.code == Constants.Errors.Accepted, ok14.code)
check("응답 shieldActive = true", ok14.shieldActive == true)
checkApprox("응답 shieldRemaining 3.5", ok14.shieldRemaining or -1, 3.5, 1e-9)
local dup14 = ActionService.handle(p14.player, { action = "Shield" }, 8300.1)
check("곧바로 중복 Shield → ALREADY_SHIELDED", dup14.ok == false and dup14.code == Constants.Errors.AlreadyShielded, dup14.code)
checkEq("중복 시도 후 에너지 60 유지", EnergyService.getCurrent(p14.player), 60)

-- 일반 액션(Sprint) 토큰 버킷: 초당 20회
local p13 = makeTestPlayer(243)
local okCount13, limitedCount13 = 0, 0
for i = 1, 21 do
	local res = ActionService.handle(p13.player, { action = "Sprint", payload = { sprinting = i % 2 == 1 } }, 8400.0)
	if res.ok == true then
		okCount13 += 1
	elseif res.code == Constants.Errors.RateLimited then
		limitedCount13 += 1
	end
end
checkEq("Sprint 20회 승인", okCount13, 20)
checkEq("Sprint 21번째 RATE_LIMITED", limitedCount13, 1)

-- RequestState: 속도 제한 예외 + 상태 알림 호출
local stateNotifyCount = 0
ActionService.setStateNotifier(function(_player: any)
	stateNotifyCount += 1
end)
local okCountState = 0
for _ = 1, 25 do
	local res = ActionService.handle(p14.player, { action = "RequestState" }, 8500.0)
	if res.ok == true and res.code == Constants.Errors.Ok then
		okCountState += 1
	end
end
checkEq("RequestState 25회 연속 모두 OK (속도 제한 예외)", okCountState, 25)
checkEq("RequestState마다 상태 알림 호출", stateNotifyCount, 25)
local rsRes = ActionService.handle(p14.player, { action = "RequestState" }, 8500.1)
check("RequestState 응답에 energy(60)·maxEnergy(100) 포함", rsRes.ok == true and rsRes.energy == 60 and rsRes.maxEnergy == 100, tostring(rsRes.energy) .. "/" .. tostring(rsRes.maxEnergy))
local sprintAfterState = ActionService.handle(p14.player, { action = "Sprint", payload = { sprinting = true } }, 8500.2)
check("RequestState 뒤 Sprint 요청 승인 (토큰 미소모)", sprintAfterState.ok == true and sprintAfterState.code == Constants.Errors.Ok, sprintAfterState.code)
ActionService.setStateNotifier(nil)

-- ────────────────────────────── 12) 3D 실드 구체 · 퇴장 정리 ──────────────────────────────
print("[12] 3D 실드 구체 수명주기 · 플레이어 퇴장 시 에너지·실드·점유 상태 정리")
local v1p = makeTestPlayer(250, { pulseColor = "#FF00AA" })
local attached = ShieldVisualService.attach(v1p.player)
check("ShieldVisualService.attach 성공", attached == true)
local sphere = v1p.character:FindFirstChild("PulseShieldSphere")
check("캐릭터에 PulseShieldSphere 파트 생성", sphere ~= nil and sphere:IsA("Part") == true)
if sphere ~= nil then
	checkEq("구체 Shape Ball", sphere.Shape, Enum.PartType.Ball)
	checkEq("구체 Material ForceField", sphere.Material, Enum.Material.ForceField)
	checkApprox("구체 지름 7 (Size.X)", sphere.Size.X, 7, 1e-9)
	checkApprox("구체 Size.Y = 7", sphere.Size.Y, 7, 1e-9)
	checkApprox("구체 Size.Z = 7", sphere.Size.Z, 7, 1e-9)
	checkApprox("구체 투명도 0.55", sphere.Transparency, 0.55, 1e-9)
	checkEq("구체 CanCollide false", sphere.CanCollide, false)
	checkEq("구체 Massless true", sphere.Massless, true)
	checkEq("구체 CastShadow false", sphere.CastShadow, false)
	checkEq("구체 Anchored false (캐릭터와 함께 움직임)", sphere.Anchored, false)
	checkApprox("구체 위치 = 루트 + 0.75 (Y)", sphere.Position.Y, 3.75, 1e-9)
	check("플레이어 PulseColor #FF00AA 반영", sphere.Color ~= nil and sphere.Color.Hex == "#FF00AA", sphere.Color and sphere.Color.Hex)
	checkEq("구체 속성 ShieldVisual = true", sphere:GetAttribute(Constants.Attributes.ShieldVisual), true)
	local weld = sphere:FindFirstChild("PulseShieldWeld")
	check("WeldConstraint PulseShieldWeld 부착", weld ~= nil and weld.ClassName == "WeldConstraint")
	check("Weld Part0 = HumanoidRootPart", weld ~= nil and weld.Part0 == v1p.root)
	check("Weld Part1 = 구체", weld ~= nil and weld.Part1 == sphere)
end
check("이미 있으면 attach 중복 생성 안 함(true)", ShieldVisualService.attach(v1p.player) == true)
local sphereCount = 0
for _, child in ipairs(v1p.character:GetChildren()) do
	if child.Name == "PulseShieldSphere" then
		sphereCount += 1
	end
end
checkEq("구체 파트 정확히 1개", sphereCount, 1)
check("isAttached true", ShieldVisualService.isAttached(v1p.player) == true)
check("detach → true", ShieldVisualService.detach(v1p.player) == true)
check("detach 후 파트 없음", v1p.character:FindFirstChild("PulseShieldSphere") == nil)
check("detach 두 번째는 false", ShieldVisualService.detach(v1p.player) == false)

local noCharPlayer: any = { UserId = 251, Name = "NoChar", _attributes = {} }
function noCharPlayer:GetAttribute(key: string): any
	return rawget(self, "_attributes")[key]
end
check("캐릭터 없음 → attach false", ShieldVisualService.attach(noCharPlayer) == false)
check("getPulseColorHex: 속성 없으면 기본 펄스 색", ShieldVisualService.getPulseColorHex(noCharPlayer) == Config.Appearance.DefaultPulseColor)

-- 실드 활성 → 3D 구체 부착 → 만료 시 제거 (EnergyService ↔ ShieldVisualService 연동)
local v2p = makeTestPlayer(252, { pulseColor = "#00FFCC" })
setEnergy(v2p, 100)
local sh1 = EnergyService.requestShield(v2p.player, 5000.0)
check("실드 승인(5000)", sh1 == true)
check("실드 활성과 동시에 3D 구체 부착", ShieldVisualService.isAttached(v2p.player) == true)
local sphere2 = v2p.character:FindFirstChild("PulseShieldSphere")
check("기본 펄스 색 대신 플레이어 색 #00FFCC", sphere2 ~= nil and sphere2.Color.Hex == "#00FFCC")
EnergyService.update(v2p.player, 0.05, false, nil, 5003.5)
check("만료(5003.5) 후 3D 구체 제거", v2p.character:FindFirstChild("PulseShieldSphere") == nil and ShieldVisualService.isAttached(v2p.player) == false)

-- 중간 해제(deactivateShield — 사망·캐릭터 제거 처리 경로) → 제거 + 재사용 대기 시작
setEnergy(v2p, 100)
local sh2 = EnergyService.requestShield(v2p.player, 5010.0)
check("재사용 대기 경과 후 재발동(5010)", sh2 == true)
check("재발동 시 3D 구체 다시 부착", ShieldVisualService.isAttached(v2p.player) == true)
EnergyService.deactivateShield(v2p.player, 5011.0)
check("deactivateShield → 실드 비활성", EnergyService.isShieldActive(v2p.player, 5011.0) == false)
check("deactivateShield → 3D 구체 제거", v2p.character:FindFirstChild("PulseShieldSphere") == nil)
checkApprox("중간 해제 시 재사용 대기 2.5초 (5011 + 2.5 = 5013.5)", EnergyService.getShieldCooldownRemaining(v2p.player, 5011.0), 2.5, 1e-9)
local earlyOk, earlyCode = EnergyService.requestShield(v2p.player, 5012.0)
check("중간 해제 후 대기 중(5012) → ON_COOLDOWN", earlyOk == false and earlyCode == Constants.Errors.OnCooldown, earlyCode)

-- 부활(resetForRespawn) → 에너지 100·실드 해제·재사용 대기 0·충전 구역 초기화
local v3p = makeTestPlayer(253)
setEnergy(v3p, 100)
EnergyService.setChargingZone(v3p.player, MapService.getEnergyZoneByLabel("A"))
EnergyService.requestShield(v3p.player, 5200.0)
check("부활 전 실드 활성", EnergyService.isShieldActive(v3p.player, 5201.0) == true)
check("부활 전 3D 구체 부착", ShieldVisualService.isAttached(v3p.player) == true)
EnergyService.resetForRespawn(v3p.player)
local e3p = EnergyService.get(v3p.player)
check("resetForRespawn: 에너지 100", EnergyService.getCurrent(v3p.player) == 100)
check("resetForRespawn: 실드 비활성", EnergyService.isShieldActive(v3p.player, 5201.0) == false)
checkApprox("resetForRespawn: 재사용 대기 0", EnergyService.getShieldCooldownRemaining(v3p.player, 5201.0), 0, 1e-9)
check("resetForRespawn: 충전 구역 상태 지움", e3p ~= nil and e3p.ChargingZoneLabel == nil and e3p.ZoneRegenPerSecond == 0)
check("resetForRespawn: 3D 구체 제거", ShieldVisualService.isAttached(v3p.player) == false)

-- 퇴장(remove) 전: 구역 A 이용 + 실드 활성 + 점유 표시
local v4p = makeTestPlayer(254, { position = Vector3.new(0, 3, 0) })
setEnergy(v4p, 100)
EnergyService.setChargingZone(v4p.player, MapService.findEnergyZone(v4p.root.Position))
local leaveOk = EnergyService.requestShield(v4p.player, 6000.0)
check("퇴장 시험용 실드 승인", leaveOk == true)
check("퇴장 시험용 3D 구체 부착", ShieldVisualService.isAttached(v4p.player) == true)
MapService.applyZoneOccupancy({ A = 1 })
checkEq("퇴장 전 구역 A 점유 1", MapService.getZoneOccupantCount("A"), 1)
local partBefore, _, textBefore = getZoneVisuals("A")
checkEq("퇴장 전 구역 A OccupiedCount 속성 1", partBefore:GetAttribute(Constants.Attributes.OccupiedCount), 1)
check("퇴장 전 구역 A 라벨 '사용 중 1명'", containsText(textBefore.Text, "사용 중 1명"), textBefore.Text)

EnergyService.remove(v4p.player)
check("remove 후 에너지 표 제거 (get = nil)", EnergyService.get(v4p.player) == nil)
check("remove 시 실드 시각 리스너(false) 호출", countShieldEvents(254, false) >= 1)
check("remove 시 3D 구체 제거", ShieldVisualService.isAttached(v4p.player) == false)
-- init.server의 onPlayerRemoving과 같은 순서: remove → 점유 재계산 → applyZoneOccupancy({})
MapService.applyZoneOccupancy({})
checkEq("퇴장 후 구역 A 점유 0", MapService.getZoneOccupantCount("A"), 0)
local partAfter, glowAfter, textAfter = getZoneVisuals("A")
checkEq("퇴장 후 구역 A OccupiedCount 속성 0", partAfter:GetAttribute(Constants.Attributes.OccupiedCount), 0)
checkEq("퇴장 후 구역 A ZoneOccupied false", partAfter:GetAttribute(Constants.Attributes.ZoneOccupied), false)
checkApprox("퇴장 후 구역 A 투명도 0.5 복귀", partAfter.Transparency, 0.5, 1e-9)
checkEq("퇴장 후 구역 A 라벨 원복", textAfter.Text, "A · 충전 +30/s")
checkApprox("퇴장 후 구역 A 빛 밝기 0.4 복귀", glowAfter.Brightness, 0.4, 1e-9)

-- ────────────────────────────── 결과 ──────────────────────────────
print("────────────────────────────────────────")
print(string.format("결과: %d 통과 / %d 실패 (총 %d)", passed, failed, passed + failed))
if failed > 0 then
	for _, name in failures do
		print("  실패: " .. name)
	end
	error("3단계 에너지·실드·충전 구역 로직 테스트 실패: " .. tostring(failed) .. "건")
end
print("ALL PASS")
