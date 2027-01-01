--!strict
--[[
	PULSE · 2단계 이동·대시 로직 테스트 (Roblox 없이 Luau CLI로 실행)
	────────────────────────────────────────────────────────────────────────
	이 파일은 run_movement_test.py가 Config · Constants · EnergyService · MovementService
	원문과 Roblox 스텁을 합쳐 실행합니다. 직접 `luau tests/movement_dash_test.luau`로
	실행하면 __M 이 없어 실패합니다.

	검사 내용
	  1) 설정 수치 (걷기 16 · 달리기 22 · 점프 50 · 대시 70×0.2 · 쿨다운 1.1 · 벽 여유 2.5 · 에너지 25)
	  2) 달리기: 걷기 16 ↔ 달리기 22 전환, 잘못된 타입 거부
	  3) 지상 대시: 승인 시 에너지 25 차감 · 단위 방향 · 쿨다운 · 서버 이동(14 studs) · 대시 중 덮어쓰기 방지
	  4) 쿨다운 중 연속 대시 차단 · 에너지 부족(<25) 차단 · 정확히 25일 때 승인
	  5) 공중 대시 허용/비허용(AllowAirDash) · 지상 대시는 계속 승인
	  6) 방향 벡터 검증: NaN / ±Inf / 0 / 0에 가까움 / 과대 길이 / 상한 초과 / 수직 전용 / 문자열 / 필드 누락 / nil 대체
	  7) 벽·장애물 레이캐스트 거리 클램프(가짜 Raycast 스텁) · DashBlocked · provider 주입 · Raycast 오류 안전 처리
	  8) 요청 속도 제한(토큰 버킷 20회 버스트, 20/s 충전)
	  9) 자동 충전: 2.5초 지연 후 10/s, 충전 구역 추가 회복, 알림은 정수 바뀔 때만
	 10) 상태 스냅샷 · 플레이어 격리 · 캐릭터 없음/사망 · remove 정리 · 큰 dt 보호
]]

print("PULSE 2단계 이동·대시 로직 테스트 시작")

local Config = __M.Config
local Constants = __M.Constants
local EnergyService = __M.EnergyService
local MovementService = __M.MovementService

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
EnergyService.setNotifier(nil)
MovementService.setNotifier(nil)

local raycastHitDistance: number? = nil
local raycastCalls: { any } = {}

local function resetRaycast(): ()
	raycastHitDistance = nil
	raycastCalls = {}
	__workspace.Raycast = function(_self: any, origin: any, direction: any, params: any): any
		table.insert(raycastCalls, {
			origin = origin,
			direction = direction,
			maxDistance = direction.Magnitude,
			params = params,
		})
		if raycastHitDistance == nil then
			return nil
		end
		return {
			Distance = raycastHitDistance,
			Position = origin + direction,
			Normal = Vector3.new(0, 0, 1),
		}
	end
end
resetRaycast()

local function makeTestPlayer(userId: number, options: any?): any
	local opts = options or {}
	local player: any = { UserId = userId, Name = "Tester" .. tostring(userId) }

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
	root.CFrame = newCFrame(
		if opts.position ~= nil then opts.position else Vector3.new(0, 3, 0),
		if opts.look ~= nil then opts.look else Vector3.new(0, 0, -1)
	)
	root.Parent = character

	player.Character = character
	return { player = player, humanoid = humanoid, root = root, character = character }
end

local function stepFrames(count: number): ()
	for _ = 1, count do
		MovementService.step(0.05)
	end
end

local function setEnergy(player: any, value: number): ()
	EnergyService.ensure(player)
	EnergyService.setCurrent(player, value)
end

-- ────────────────────────────── 1) 설정 수치 ──────────────────────────────
print("[1] 설정 수치")
checkEq("Movement.WalkSpeed", Config.Movement.WalkSpeed, 16)
checkEq("Movement.SprintSpeed", Config.Movement.SprintSpeed, 22)
checkEq("Movement.JumpPower", Config.Movement.JumpPower, 50)
checkEq("Movement.UseJumpPower", Config.Movement.UseJumpPower, true)
checkEq("Dash.Speed", Config.Dash.Speed, 70)
checkEq("Dash.Duration", Config.Dash.Duration, 0.2)
checkEq("Dash.Cooldown", Config.Dash.Cooldown, 1.1)
checkEq("Dash.WallRayPadding", Config.Dash.WallRayPadding, 2.5)
checkEq("Dash.AllowAirDash", Config.Dash.AllowAirDash, true)
checkEq("Energy.DashCost", Config.Energy.DashCost, 25)
checkEq("Dash에 EnergyCost 중복 없음", Config.Dash.EnergyCost, nil)
checkApprox("Energy.AutoRegenDelaySeconds", Config.Energy.AutoRegenDelaySeconds, 2.5, 1e-9)
checkApprox("Energy.AutoRegenPerSecond", Config.Energy.AutoRegenPerSecond, 10, 1e-9)
checkApprox("대시 최대 거리 = Speed × Duration", Config.Dash.Speed * Config.Dash.Duration, 14, 1e-9)

-- ────────────────────────────── 2) 달리기 ──────────────────────────────
print("[2] 달리기 (Sprint) — 걷기 16 ↔ 달리기 22")
local t1 = makeTestPlayer(1)
MovementService.onCharacterAdded(t1.player)
checkEq("스폰 시 WalkSpeed 16", t1.humanoid.WalkSpeed, 16)
checkEq("스폰 시 UseJumpPower true", t1.humanoid.UseJumpPower, true)
checkEq("스폰 시 JumpPower 50", t1.humanoid.JumpPower, 50)

local sOk, sCode = MovementService.setSprint(t1.player, true, 10.0)
check("Sprint(true) 승인", sOk == true and sCode == Constants.Errors.Ok, sCode)
checkEq("달리기 중 WalkSpeed 22", t1.humanoid.WalkSpeed, 22)
check("isSprinting true", MovementService.isSprinting(t1.player) == true)
checkEq("MoveMode = Sprinting", MovementService.getSnapshot(t1.player, 10.0).MoveMode, "Sprinting")

sOk, sCode = MovementService.setSprint(t1.player, true, 10.05)
check("Sprint(true) 중복 요청도 OK", sOk == true and sCode == Constants.Errors.Ok, sCode)
checkEq("중복 요청 후에도 WalkSpeed 22", t1.humanoid.WalkSpeed, 22)

sOk, sCode = MovementService.setSprint(t1.player, false, 10.1)
check("Sprint(false) 승인", sOk == true and sCode == Constants.Errors.Ok, sCode)
checkEq("달리기 해제 후 WalkSpeed 16", t1.humanoid.WalkSpeed, 16)
checkEq("MoveMode = Walking", MovementService.getSnapshot(t1.player, 10.1).MoveMode, "Walking")

local notBoolean: any = "yes"
local badOk, badCode = MovementService.setSprint(t1.player, notBoolean, 10.2)
check("Sprint에 boolean이 아니면 InvalidPayload", badOk == false and badCode == Constants.Errors.InvalidPayload, badCode)
checkEq("잘못된 Sprint 요청 후 WalkSpeed 16 유지", t1.humanoid.WalkSpeed, 16)

-- ────────────────────────────── 3) 지상 대시 ──────────────────────────────
print("[3] 지상 대시 — 에너지 25 차감 · 단위 방향 · 서버 이동")
resetRaycast()
local t2 = makeTestPlayer(2)
MovementService.onCharacterAdded(t2.player)
setEnergy(t2.player, 100)

local dOk, dCode, dInfo = MovementService.requestDash(t2.player, { X = 1, Y = 0, Z = 0 }, 100.0)
check("지상 대시 승인", dOk == true and dCode == Constants.Errors.Accepted, dCode)
check("대시 정보 반환", dInfo ~= nil)
if dInfo ~= nil then
	checkApprox("대시 거리 14 studs", dInfo.distance, 14, 1e-6)
	checkApprox("대시 방향 단위 X = 1", dInfo.direction.X, 1, 1e-6)
	checkApprox("대시 방향 Y = 0 (수평)", dInfo.direction.Y, 0, 1e-9)
	checkApprox("대시 방향 길이 1", dInfo.direction.Magnitude, 1, 1e-6)
	checkEq("벽 없음 → clamped=false", dInfo.clamped, false)
end
checkEq("대시 후 에너지 100 → 75", EnergyService.getCurrent(t2.player), 75)
check("Dashing true", MovementService.isDashing(t2.player) == true)
checkEq("대시 중 WalkSpeed 0 (입력 이동 차단)", t2.humanoid.WalkSpeed, 0)

local snap2 = MovementService.getSnapshot(t2.player, 100.0)
checkEq("대시 중 MoveMode = Dashing", snap2.MoveMode, "Dashing")
checkApprox("대시 직후 쿨다운 1.1초", snap2.DashCooldownRemaining, 1.1, 1e-6)

checkEq("레이캐스트 1회 호출", #raycastCalls, 1)
if #raycastCalls >= 1 then
	local call = raycastCalls[1]
	checkApprox("레이캐스트 길이 = 14 + 2.5 = 16.5", call.maxDistance, 16.5, 1e-6)
	checkApprox("레이캐스트 origin Y = 3", call.origin.Y, 3, 1e-9)
	checkApprox("레이캐스트 방향은 단위 X = 1", call.direction.Unit.X, 1, 1e-6)
	checkApprox("레이캐스트 방향 길이 16.5", call.direction.Magnitude, 16.5, 1e-6)
	local filter = call.params.FilterDescendantsInstances
	check("레이캐스트가 자기 캐릭터를 제외", type(filter) == "table" and filter[1] == t2.character)
end

local dupOk, dupCode = MovementService.requestDash(t2.player, { X = 1, Y = 0, Z = 0 }, 100.05)
check("대시 중 중복 대시 거부 (AlreadyDashing)", dupOk == false and dupCode == Constants.Errors.AlreadyDashing, dupCode)
checkEq("중복 대시 시도 후 에너지 유지 75", EnergyService.getCurrent(t2.player), 75)

local dsOk, dsCode = MovementService.setSprint(t2.player, true, 100.05)
check("대시 중 Sprint 요청 접수", dsOk == true and dsCode == Constants.Errors.Ok, dsCode)
checkEq("대시 중 Sprint가 WalkSpeed 덮어쓰지 않음 (0 유지)", t2.humanoid.WalkSpeed, 0)
check("대시 중 Sprint 상태는 기록됨", MovementService.isSprinting(t2.player) == true)
checkEq("대시 중 MoveMode는 여전히 Dashing", MovementService.getSnapshot(t2.player, 100.05).MoveMode, "Dashing")

MovementService.step(0.05)
checkApprox("0.05초 뒤 3.5 studs 이동", t2.root.CFrame.Position.X, 3.5, 1e-4)
MovementService.step(0.05)
checkApprox("0.10초 뒤 7 studs 이동", t2.root.CFrame.Position.X, 7, 1e-4)
MovementService.step(0.05)
checkApprox("0.15초 뒤 10.5 studs 이동", t2.root.CFrame.Position.X, 10.5, 1e-4)
MovementService.step(0.05)
checkApprox("0.20초 뒤 총 14 studs 이동", t2.root.CFrame.Position.X, 14, 1e-4)
checkApprox("대시 중 높이(Y) 유지", t2.root.CFrame.Position.Y, 3, 1e-9)
check("대시 완료 후 Dashing false", MovementService.isDashing(t2.player) == false)
checkEq("대시 완료 후 기록해 둔 Sprint(22) 적용", t2.humanoid.WalkSpeed, 22)
local movedAfter = MovementService.step(0.1)
checkEq("대시 완료 후 추가 이동 없음", movedAfter, 0)
checkApprox("대시 완료 후 위치 유지", t2.root.CFrame.Position.X, 14, 1e-4)
MovementService.setSprint(t2.player, false, 100.3)
checkEq("Sprint 해제 후 WalkSpeed 16", t2.humanoid.WalkSpeed, 16)

-- ────────────────────────────── 4) 쿨다운 · 에너지 부족 ──────────────────────────────
print("[4] 재사용 대기(쿨다운) · 에너지 부족")
resetRaycast()
local t3 = makeTestPlayer(3)
MovementService.onCharacterAdded(t3.player)
setEnergy(t3.player, 100)

local cOk, cCode = MovementService.requestDash(t3.player, { X = 0, Y = 0, Z = -1 }, 200.0)
check("첫 대시 승인", cOk == true and cCode == Constants.Errors.Accepted, cCode)
stepFrames(4)
checkEq("첫 대시 후 에너지 75", EnergyService.getCurrent(t3.player), 75)

local r1Ok, r1Code = MovementService.requestDash(t3.player, { X = 0, Y = 0, Z = -1 }, 200.5)
check("쿨다운 중(0.5초) 연속 대시 차단", r1Ok == false and r1Code == Constants.Errors.OnCooldown, r1Code)
checkEq("쿨다운 거부 시 에너지 유지 75", EnergyService.getCurrent(t3.player), 75)
checkApprox("0.5초 시점 쿨다운 남은 시간 0.6", MovementService.getDashCooldownRemaining(t3.player, 200.5), 0.6, 1e-6)

local r2Ok, r2Code = MovementService.requestDash(t3.player, { X = 0, Y = 0, Z = -1 }, 201.09)
check("쿨다운 직전(1.09초) 차단", r2Ok == false and r2Code == Constants.Errors.OnCooldown, r2Code)

local r3Ok, r3Code = MovementService.requestDash(t3.player, { X = 0, Y = 0, Z = -1 }, 201.1)
check("쿨다운 경과(1.1초) 후 대시 승인", r3Ok == true and r3Code == Constants.Errors.Accepted, r3Code)
checkEq("두 번째 대시 후 에너지 50", EnergyService.getCurrent(t3.player), 50)
stepFrames(4)

setEnergy(t3.player, 24)
local nOk, nCode = MovementService.requestDash(t3.player, { X = 0, Y = 0, Z = -1 }, 300.0)
check("에너지 부족(24 < 25) 대시 차단", nOk == false and nCode == Constants.Errors.NotEnoughEnergy, nCode)
checkEq("에너지 부족 시 에너지 유지 24", EnergyService.getCurrent(t3.player), 24)
check("에너지 부족 시 Dashing false", MovementService.isDashing(t3.player) == false)
checkApprox("에너지 부족 시 쿨다운 미적용", MovementService.getDashCooldownRemaining(t3.player, 300.0), 0, 1e-9)

setEnergy(t3.player, 25)
local eOk, eCode = MovementService.requestDash(t3.player, { X = 0, Y = 0, Z = -1 }, 300.05)
check("에너지 정확히 25일 때 대시 승인", eOk == true and eCode == Constants.Errors.Accepted, eCode)
checkEq("에너지 25 대시 후 0", EnergyService.getCurrent(t3.player), 0)
stepFrames(4)

-- ────────────────────────────── 5) 공중 대시 ──────────────────────────────
print("[5] 공중 대시 (AllowAirDash)")
resetRaycast()
local t4 = makeTestPlayer(4, { airborne = true })
MovementService.onCharacterAdded(t4.player)
setEnergy(t4.player, 100)
local airSnap = MovementService.getSnapshot(t4.player, 400.0)
check("공중 스냅샷 Airborne = true", airSnap.Airborne == true)
checkEq("공중 MoveMode = Airborne", airSnap.MoveMode, "Airborne")

local aOk, aCode = MovementService.requestDash(t4.player, { X = 1, Y = 0, Z = 0 }, 400.0)
check("공중 대시 승인 (AllowAirDash=true)", aOk == true and aCode == Constants.Errors.Accepted, aCode)
checkEq("공중 대시 후 에너지 75", EnergyService.getCurrent(t4.player), 75)
stepFrames(4)

Config.Dash.AllowAirDash = false
setEnergy(t4.player, 100)
local abOk, abCode = MovementService.requestDash(t4.player, { X = 1, Y = 0, Z = 0 }, 500.0)
check("AllowAirDash=false일 때 공중 대시 거부", abOk == false and abCode == Constants.Errors.AirDashDisabled, abCode)
checkEq("공중 대시 거부 시 에너지 유지 100", EnergyService.getCurrent(t4.player), 100)

t4.humanoid.FloorMaterial = Enum.Material.Plastic
local gOk, gCode = MovementService.requestDash(t4.player, { X = 1, Y = 0, Z = 0 }, 500.05)
check("AllowAirDash=false여도 지상 대시는 승인", gOk == true and gCode == Constants.Errors.Accepted, gCode)
stepFrames(4)
Config.Dash.AllowAirDash = true

-- ────────────────────────────── 6) 방향 벡터 검증 ──────────────────────────────
print("[6] 방향 벡터 검증 (NaN · Inf · 0 · 과대 길이 · 수직 전용 · 대체)")
resetRaycast()
local t5 = makeTestPlayer(5, { position = Vector3.new(0, 3, 0), look = Vector3.new(0, 0, -1) })
MovementService.onCharacterAdded(t5.player)
setEnergy(t5.player, 100)

local invalidDirections: { any } = {
	{ label = "NaN 성분", dir = { X = 0 / 0, Y = 0, Z = 1 } },
	{ label = "+Inf 성분", dir = { X = math.huge, Y = 0, Z = 0 } },
	{ label = "-Inf 성분", dir = { X = 0, Y = 0, Z = -math.huge } },
	{ label = "0 벡터", dir = { X = 0, Y = 0, Z = 0 } },
	{ label = "0에 가까운 벡터", dir = { X = 0.001, Y = 0, Z = 0 } },
	{ label = "과대 길이(1,000,000)", dir = { X = 1000000, Y = 0, Z = 0 } },
	{ label = "상한 초과 길이(2.5)", dir = { X = 2.5, Y = 0, Z = 0 } },
	{ label = "수직 전용(0,1,0)", dir = { X = 0, Y = 1, Z = 0 } },
	{ label = "문자열 방향", dir = "east" },
	{ label = "필드 누락", dir = { X = 1 } },
}
for _, case in invalidDirections do
	local iOk, iCode = MovementService.requestDash(t5.player, case.dir, 600.0)
	check("방향 거부: " .. case.label, iOk == false and iCode == Constants.Errors.InvalidDirection, iCode)
end
checkEq("방향 거부 시 에너지 유지 100", EnergyService.getCurrent(t5.player), 100)
check("방향 거부 시 Dashing false", MovementService.isDashing(t5.player) == false)
checkApprox("방향 거부 시 쿨다운 없음", MovementService.getDashCooldownRemaining(t5.player, 600.0), 0, 1e-9)
checkEq("방향 거부 시 레이캐스트 호출 없음", #raycastCalls, 0)

local fOk, fCode, fInfo = MovementService.requestDash(t5.player, nil, 600.1)
check("방향 없음 → 캐릭터 정면(-Z)으로 대시 승인", fOk == true and fCode == Constants.Errors.Accepted, fCode)
if fInfo ~= nil then
	checkApprox("정면 대시 방향 Z = -1", fInfo.direction.Z, -1, 1e-6)
	checkApprox("정면 대시 방향 X = 0", fInfo.direction.X, 0, 1e-9)
	checkApprox("정면 대시 거리 14", fInfo.distance, 14, 1e-6)
end
checkEq("정면 대시 후 에너지 75", EnergyService.getCurrent(t5.player), 75)
stepFrames(4)
checkApprox("정면 대시로 Z = -14 이동", t5.root.CFrame.Position.Z, -14, 1e-4)

local t6 = makeTestPlayer(6)
MovementService.onCharacterAdded(t6.player)
setEnergy(t6.player, 100)
local n1Ok, n1Code, n1Info = MovementService.requestDash(t6.player, { X = 1.5, Y = 0, Z = 0 }, 700.0)
check("길이 1.5 방향(허용 범위) 승인", n1Ok == true and n1Code == Constants.Errors.Accepted, n1Code)
if n1Info ~= nil then
	checkApprox("길이 1.5 → 단위벡터 X = 1로 정규화", n1Info.direction.X, 1, 1e-6)
	checkApprox("정규화 후 방향 길이 1", n1Info.direction.Magnitude, 1, 1e-6)
	checkApprox("정규화 후 대시 거리 14 유지", n1Info.distance, 14, 1e-6)
end
stepFrames(4)
checkApprox("정규화 대시 이동 14 studs", t6.root.CFrame.Position.X, 14, 1e-4)

local t7 = makeTestPlayer(7)
MovementService.onCharacterAdded(t7.player)
setEnergy(t7.player, 100)
local dgOk, dgCode, dgInfo = MovementService.requestDash(t7.player, { X = 1, Y = 0.2, Z = 1 }, 750.0)
check("대각선 + 약간의 Y 성분 방향 승인", dgOk == true and dgCode == Constants.Errors.Accepted, dgCode)
if dgInfo ~= nil then
	checkApprox("대각선 정규화 X = 0.7071", dgInfo.direction.X, math.sqrt(0.5), 1e-5)
	checkApprox("대각선 정규화 Z = 0.7071", dgInfo.direction.Z, math.sqrt(0.5), 1e-5)
	checkApprox("수직 성분 제거(Y = 0)", dgInfo.direction.Y, 0, 1e-9)
end
stepFrames(4)

-- ────────────────────────────── 7) 벽 거리 클램프 ──────────────────────────────
print("[7] 벽·장애물 레이캐스트 거리 클램프")
resetRaycast()
raycastHitDistance = 8
local w1 = makeTestPlayer(8, { position = Vector3.new(0, 3, 0) })
MovementService.onCharacterAdded(w1.player)
setEnergy(w1.player, 100)

local wOk, wCode, wInfo = MovementService.requestDash(w1.player, { X = 1, Y = 0, Z = 0 }, 800.0)
check("벽 앞 대시 승인", wOk == true and wCode == Constants.Errors.Accepted, wCode)
if wInfo ~= nil then
	checkApprox("벽까지 8 - 여유 2.5 = 5.5로 클램프", wInfo.distance, 5.5, 1e-6)
	checkEq("clamped = true", wInfo.clamped, true)
end
checkEq("벽 앞 대시도 에너지 25 차감", EnergyService.getCurrent(w1.player), 75)
stepFrames(4)
checkApprox("벽 앞 5.5 studs에서 멈춤 (14 아님)", w1.root.CFrame.Position.X, 5.5, 1e-4)
check("벽 앞 대시 조기 종료", MovementService.isDashing(w1.player) == false)
checkEq("대시 종료 후 WalkSpeed 복원 16", w1.humanoid.WalkSpeed, 16)

-- 벽이 안전 거리(2.5) 안 → DashBlocked, 에너지 미차감
resetRaycast()
raycastHitDistance = 2
local w2 = makeTestPlayer(9, { position = Vector3.new(0, 3, 0) })
MovementService.onCharacterAdded(w2.player)
setEnergy(w2.player, 100)
local bOk, bCode = MovementService.requestDash(w2.player, { X = 1, Y = 0, Z = 0 }, 900.0)
check("벽이 여유 거리 안(2 < 2.5) → DashBlocked", bOk == false and bCode == Constants.Errors.DashBlocked, bCode)
checkEq("DashBlocked 시 에너지 미차감 100", EnergyService.getCurrent(w2.player), 100)
check("DashBlocked 시 Dashing false", MovementService.isDashing(w2.player) == false)
checkApprox("DashBlocked 시 쿨다운 미적용", MovementService.getDashCooldownRemaining(w2.player, 900.0), 0, 1e-9)

raycastHitDistance = nil
local b2Ok, b2Code = MovementService.requestDash(w2.player, { X = 1, Y = 0, Z = 0 }, 900.1)
check("벽이 사라지면 바로 대시 가능", b2Ok == true and b2Code == Constants.Errors.Accepted, b2Code)
stepFrames(4)

-- 대각선 벽
resetRaycast()
raycastHitDistance = 5
local w3 = makeTestPlayer(10, { position = Vector3.new(0, 3, 0) })
MovementService.onCharacterAdded(w3.player)
setEnergy(w3.player, 100)
local dwOk, dwCode, dwInfo = MovementService.requestDash(w3.player, { X = 1, Y = 0, Z = 1 }, 1000.0)
check("대각선 벽 앞 대시 승인", dwOk == true and dwCode == Constants.Errors.Accepted, dwCode)
if dwInfo ~= nil then
	checkApprox("대각선 벽 클램프 5 - 2.5 = 2.5", dwInfo.distance, 2.5, 1e-6)
end
stepFrames(4)
checkApprox("대각선 이동 X = 2.5 × 0.7071", w3.root.CFrame.Position.X, 2.5 * math.sqrt(0.5), 1e-3)
checkApprox("대각선 이동 Z = 2.5 × 0.7071", w3.root.CFrame.Position.Z, 2.5 * math.sqrt(0.5), 1e-3)

-- 먼 벽(최대 거리 초과)은 최대 거리 14로 제한
resetRaycast()
raycastHitDistance = 100
local w4 = makeTestPlayer(11, { position = Vector3.new(0, 3, 0) })
MovementService.onCharacterAdded(w4.player)
setEnergy(w4.player, 100)
local fhOk, _, fhInfo = MovementService.requestDash(w4.player, { X = 1, Y = 0, Z = 0 }, 1050.0)
check("먼 벽: 대시 거리는 최대 14 유지", fhOk == true and fhInfo ~= nil and approx(fhInfo.distance, 14, 1e-6))
stepFrames(4)
checkApprox("먼 벽에서도 14 studs 이동", w4.root.CFrame.Position.X, 14, 1e-4)

-- 주입한 Raycast provider 사용
resetRaycast()
local providerCalls = 0
MovementService.setRaycastProvider(function(_origin: any, _direction: any, _maxDistance: number, _exclude: any): any
	providerCalls += 1
	return { Distance = 6.5 }
end)
local w5 = makeTestPlayer(12, { position = Vector3.new(0, 3, 0) })
MovementService.onCharacterAdded(w5.player)
setEnergy(w5.player, 100)
local pvOk, _, pvInfo = MovementService.requestDash(w5.player, { X = 1, Y = 0, Z = 0 }, 1100.0)
check("주입한 Raycast provider가 호출됨", pvOk == true and providerCalls == 1, providerCalls)
if pvInfo ~= nil then
	checkApprox("provider hit 6.5 → 클램프 4", pvInfo.distance, 4, 1e-6)
end
stepFrames(4)
checkApprox("provider 클램프대로 4 studs 이동", w5.root.CFrame.Position.X, 4, 1e-4)

-- Raycast가 오류를 내면 안전하게 대시를 막는다(에너지 미차감)
local w6 = makeTestPlayer(13, { position = Vector3.new(0, 3, 0) })
MovementService.onCharacterAdded(w6.player)
setEnergy(w6.player, 100)
MovementService.setRaycastProvider(function(_origin: any, _direction: any, _maxDistance: number, _exclude: any): any
	error("raycast 실패 시뮬레이션")
end)
local erOk, erCode = MovementService.requestDash(w6.player, { X = 1, Y = 0, Z = 0 }, 1150.0)
check("Raycast 오류 시 안전하게 DashBlocked", erOk == false and erCode == Constants.Errors.DashBlocked, erCode)
checkEq("Raycast 오류 시 에너지 유지 100", EnergyService.getCurrent(w6.player), 100)
MovementService.setRaycastProvider(nil)

-- ────────────────────────────── 8) 요청 속도 제한 ──────────────────────────────
print("[8] 요청 속도 제한 (토큰 버킷)")
resetRaycast()
local rl = makeTestPlayer(14)
MovementService.onCharacterAdded(rl.player)
setEnergy(rl.player, 100)
local acceptedCount = 0
local dashingCount = 0
local rateLimitedCount = 0
for _ = 1, 20 do
	local oOk, oCode = MovementService.requestDash(rl.player, { X = 1, Y = 0, Z = 0 }, 1200.0)
	if oOk then
		acceptedCount += 1
	elseif oCode == Constants.Errors.AlreadyDashing then
		dashingCount += 1
	elseif oCode == Constants.Errors.RateLimited then
		rateLimitedCount += 1
	end
end
checkEq("같은 시각 20회 중 대시 성공 1회", acceptedCount, 1)
checkEq("나머지 19회는 이미 대시 중으로 거부", dashingCount, 19)
checkEq("20회까지는 RateLimited 없음", rateLimitedCount, 0)
local overOk, overCode = MovementService.requestDash(rl.player, { X = 1, Y = 0, Z = 0 }, 1200.0)
check("21번째 요청은 RateLimited", overOk == false and overCode == Constants.Errors.RateLimited, overCode)
stepFrames(4)
local refillOk, refillCode = MovementService.requestDash(rl.player, { X = 1, Y = 0, Z = 0 }, 1200.1)
check("0.1초 뒤 토큰 2개 충전 → RateLimited 대신 쿨다운 거부", refillOk == false and refillCode == Constants.Errors.OnCooldown, refillCode)

local rl2 = makeTestPlayer(15)
MovementService.onCharacterAdded(rl2.player)
local allowed = 0
for _ = 1, 20 do
	if MovementService.checkRateLimit(rl2.player, 1300.0) then
		allowed += 1
	end
end
checkEq("checkRateLimit 20회 허용", allowed, 20)
check("checkRateLimit 21회째 거부", MovementService.checkRateLimit(rl2.player, 1300.0) == false)
check("0.5초 뒤 10개 충전되어 허용", MovementService.checkRateLimit(rl2.player, 1300.5) == true)

-- ────────────────────────────── 9) 자동 충전 ──────────────────────────────
print("[9] 자동 충전 — 2.5초 지연 후 10/s")
resetRaycast()
local e = makeTestPlayer(16)
MovementService.onCharacterAdded(e.player)
setEnergy(e.player, 100)
local eOk, eCode = MovementService.requestDash(e.player, { X = 1, Y = 0, Z = 0 }, 1400.0)
check("자동 충전 시험용 대시 승인", eOk == true and eCode == Constants.Errors.Accepted, eCode)
checkEq("대시 직후 에너지 75", EnergyService.getCurrent(e.player), 75)

local startTime = 1400.0
local dt = 0.05
local samples: { [number]: number } = {}
for i = 1, 110 do
	local t = startTime + i * dt
	EnergyService.update(e.player, dt, false, nil, t)
	if i == 48 or i == 50 or i == 51 or i == 70 or i == 100 or i == 110 then
		samples[i] = EnergyService.getCurrent(e.player)
	end
end
checkApprox("지연 중(2.4초): 75 유지", samples[48] or -1, 75, 1e-6)
checkApprox("지연 경계(2.5초): 아직 75", samples[50] or -1, 75, 1e-6)
checkApprox("지연 직후 0.05초: 75.5", samples[51] or -1, 75.5, 1e-6)
checkApprox("지연 후 1초(1403.5): 85", samples[70] or -1, 85, 1e-4)
checkApprox("지연 후 2.5초(1405.0): 100", samples[100] or -1, 100, 1e-4)
checkApprox("최대 100에서 멈춤", samples[110] or -1, 100, 1e-6)
stepFrames(4)

-- 충전 구역: 자동 10/s + 구역 30/s = 40/s
local e2 = makeTestPlayer(17)
MovementService.onCharacterAdded(e2.player)
setEnergy(e2.player, 100)
MovementService.requestDash(e2.player, { X = 1, Y = 0, Z = 0 }, 1500.0)
checkEq("충전 구역 시험 대시 후 75", EnergyService.getCurrent(e2.player), 75)
local zoneAt30: number? = nil
for i = 1, 40 do
	local t = 1500.0 + i * 0.1
	EnergyService.update(e2.player, 0.1, true, 30, t)
	if i == 30 then
		zoneAt30 = EnergyService.getCurrent(e2.player)
	end
end
checkApprox("충전 구역(추가 30/s): 지연 후 0.5초에 95", zoneAt30 or -1, 95, 1e-4)
checkApprox("충전 구역: 1초 뒤 100 상한", EnergyService.getCurrent(e2.player), 100, 1e-4)
stepFrames(4)

-- 알림은 정수(표시 반올림) 값이 바뀔 때만
local notifyCount = 0
EnergyService.setNotifier(function(_player: any, _entry: any)
	notifyCount += 1
end)
local e3 = makeTestPlayer(18)
MovementService.onCharacterAdded(e3.player)
setEnergy(e3.player, 100)
notifyCount = 0
MovementService.requestDash(e3.player, { X = 1, Y = 0, Z = 0 }, 1600.0)
local dashNotify = notifyCount
for i = 1, 250 do
	local t = 1600.0 + i * 0.02
	EnergyService.update(e3.player, 0.02, false, nil, t)
end
check("대시(에너지 소모) 시 알림 1회 이상", dashNotify >= 1, dashNotify)
checkApprox("0.02초 250프레임(5초) 뒤 100 회복", EnergyService.getCurrent(e3.player), 100, 1e-4)
check("자동 충전 알림이 매 프레임(250회)보다 훨씬 적음", notifyCount <= 30, notifyCount)
check("자동 충전 알림이 0은 아님(정수 바뀔 때 알림)", notifyCount >= 20, notifyCount)
EnergyService.setNotifier(nil)
stepFrames(4)

-- ────────────────────────────── 10) 스냅샷 · 격리 · 정리 ──────────────────────────────
print("[10] 상태 스냅샷 · 플레이어 격리 · 캐릭터 없음/사망 · 정리")
resetRaycast()
local i1 = makeTestPlayer(19)
local i2 = makeTestPlayer(20)
MovementService.onCharacterAdded(i1.player)
MovementService.onCharacterAdded(i2.player)
setEnergy(i1.player, 100)
setEnergy(i2.player, 100)

local isoOk = MovementService.requestDash(i1.player, { X = 1, Y = 0, Z = 0 }, 1700.0)
check("플레이어1 대시 승인", isoOk == true)
checkEq("플레이어1 에너지 75", EnergyService.getCurrent(i1.player), 75)
checkEq("플레이어2 에너지 100 유지", EnergyService.getCurrent(i2.player), 100)
check("플레이어2는 대시 중 아님", MovementService.isDashing(i2.player) == false)
check(
	"쿨다운은 플레이어1에만 적용",
	MovementService.getDashCooldownRemaining(i1.player, 1700.2) > 0
		and MovementService.getDashCooldownRemaining(i2.player, 1700.2) == 0
)

local noChar: any = { UserId = 21, Name = "NoChar" }
local ncOk, ncCode = MovementService.requestDash(noChar, { X = 1, Y = 0, Z = 0 }, 1800.0)
check("캐릭터 없음 → NoCharacter", ncOk == false and ncCode == Constants.Errors.NoCharacter, ncCode)
local nsOk, nsCode = MovementService.setSprint(noChar, true, 1800.0)
check("캐릭터 없음 Sprint → NoCharacter", nsOk == false and nsCode == Constants.Errors.NoCharacter, nsCode)

local dead = makeTestPlayer(22)
MovementService.onCharacterAdded(dead.player)
setEnergy(dead.player, 100)
dead.humanoid.Health = 0
local ddOk, ddCode = MovementService.requestDash(dead.player, { X = 1, Y = 0, Z = 0 }, 1850.0)
check("사망(Health 0) → Dead", ddOk == false and ddCode == Constants.Errors.Dead, ddCode)
checkEq("사망 시 에너지 유지 100", EnergyService.getCurrent(dead.player), 100)
local dsOk, dsCode = MovementService.setSprint(dead.player, true, 1850.0)
check("사망 Sprint → Dead", dsOk == false and dsCode == Constants.Errors.Dead, dsCode)

local big = makeTestPlayer(24)
MovementService.onCharacterAdded(big.player)
setEnergy(big.player, 100)
local bigOk = MovementService.requestDash(big.player, { X = 1, Y = 0, Z = 0 }, 2000.0)
check("큰 dt 시험용 대시 승인", bigOk == true)
MovementService.step(10)
checkApprox("큰 dt여도 남은 대시 거리(14)만 이동", big.root.CFrame.Position.X, 14, 1e-4)
check("큰 dt 후 대시 종료", MovementService.isDashing(big.player) == false)

local vanish = makeTestPlayer(23)
MovementService.onCharacterAdded(vanish.player)
setEnergy(vanish.player, 100)
MovementService.requestDash(vanish.player, { X = 1, Y = 0, Z = 0 }, 2100.0)
vanish.player.Character = nil
local vanishedStepCount = MovementService.step(0.05)
check(
	"대시 중 캐릭터가 사라져도 오류 없이 정리",
	vanishedStepCount == 0 and MovementService.isDashing(vanish.player) == false,
	vanishedStepCount
)

MovementService.remove(i1.player)
check("remove 후 Dashing false", MovementService.isDashing(i1.player) == false)
checkEq("remove 후 쿨다운 0", MovementService.getDashCooldownRemaining(i1.player, 1700.2), 0)
checkEq("remove 후 기본 MoveMode Walking", MovementService.getSnapshot(i1.player, 1700.2).MoveMode, "Walking")

local sd1, sdCode1 = MovementService.sanitizeDirection(nil, nil)
check("fallback도 없으면 InvalidDirection", sd1 == nil and sdCode1 == Constants.Errors.InvalidDirection, sdCode1)
local sd2, sdCode2 = MovementService.sanitizeDirection(nil, Vector3.new(0, 0, -1))
check(
	"fallback 정면 벡터 → 단위 (0, 0, -1)",
	sd2 ~= nil and approx(sd2.Z, -1, 1e-6) and sd2.Y == 0 and approx(sd2.Magnitude, 1, 1e-6) and sdCode2 == Constants.Errors.Ok,
	sdCode2
)

-- ────────────────────────────── 결과 ──────────────────────────────
print("────────────────────────────────────────")
print(string.format("결과: %d 통과 / %d 실패 (총 %d)", passed, failed, passed + failed))
if failed > 0 then
	for _, name in failures do
		print("  실패: " .. name)
	end
	error("2단계 이동·대시 로직 테스트 실패: " .. tostring(failed) .. "건")
end
print("ALL PASS")
