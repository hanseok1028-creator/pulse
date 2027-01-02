--!strict
--[[
	PULSE · 4단계 무기 3종 · 서버 전투 · 실드 연동 · 점수 로직 테스트 (Roblox 없이 Luau CLI로 실행)
	────────────────────────────────────────────────────────────────────────
	이 파일은 run_combat_test.py가 Types · Config · Constants ·
	EnergyService · MovementService · MatchService · ScoreService · CombatService · ActionService
	원문과 Roblox 스텁을 합쳐 실행합니다.

	검사 내용 (요구 13항목)
	   0) 설정 · 매치 진행 · 서버 확산 함수(결정적 · 범위)
	   1) 무기별 기본 공격 (BLASTER 25 / RAPID 8 / CHARGER 60 · 에너지 소모)
	   2) 무기별 공격 속도 (BLASTER 0.4s · RAPID 0.1s · CHARGER 1.25s 쿨다운)
	   3) 공격 거리 제한 (사거리 안 성공, 밖 미타격 — 120/55/200)
	   4) 공격 방향 검증 (정면 명중, 반대·측면 미타격, NaN/Inf/0/과대 거부)
	   5) 벽 너머 공격 차단 (중간 벽 히트 시 피해 0 · 벽 없으면 정상 피해)
	   6) 연속 공격 제한 (쿨다운 · 토큰 버스트 · 무기 교체로 쿨다운 우회 불가)
	   7) CHARGER 충전 단계 (서버 경과 시간 기준 최소/중간/풀 충전 피해 · 클라이언트 조작 무시 · 이동 배율)
	   8) 실드 피해 차단 (피해 0 · blocked = true · 공격자/방어자 피드백 · 방어 기록)
	   9) 실드 종료 후 정상 피해 적용
	  10) 자기 자신 공격 방지 (피해 0 · 처치/점수 미지급 · 자해 처치 기록 규칙)
	  11) 플레이어별 처치·사망·점수·연속 처치 기록 분리 + 경기 종료 통계 요약
	  12) 비정상 공격 요청 차단 (damage/charge/hitPlayer/energy 조작, 잘못된 무기, 토큰 버스트, 죽은 플레이어, 캐릭터 없음, 에너지 부족)
	  13) 플레이어 퇴장 시 충전·쿨다운·전투 상태 정리 (+ 대시·사망 시 충전 취소)
]]

print("PULSE 4단계 무기·전투·실드·점수 로직 테스트 시작")

local Config = __M.Config
local Constants = __M.Constants
local EnergyService = __M.EnergyService
local MovementService = __M.MovementService
local MatchService = __M.MatchService
local ScoreService = __M.ScoreService
local CombatService = __M.CombatService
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

-- ────────────────────────────── 초기화 ──────────────────────────────

EnergyService.init()
MovementService.init()
MatchService.init()
ScoreService.init()
CombatService.init()
ActionService.init()
EnergyService.setNotifier(nil)
MovementService.setNotifier(nil)

-- 피드백·방송·킬피드 스파이 (init.server의 RemoteEvent 배선과 같은 자리)
local feedbackEvents: { any } = {}
local broadcastEvents: { any } = {}
local killFeedEvents: { any } = {}
local notifyCount = 0

CombatService.setFeedbackListener(function(player: any, feedback: any)
	table.insert(feedbackEvents, { userId = player.UserId, feedback = feedback })
end)
CombatService.setBroadcastListener(function(feedback: any)
	table.insert(broadcastEvents, feedback)
end)
ScoreService.setKillFeedListener(function(entry: any)
	table.insert(killFeedEvents, entry)
end)
CombatService.setNotifier(function(_player: any)
	notifyCount += 1
end)

-- 테스트용 벽: wallDistance가 있으면 그 거리에서 레이캐스트가 벽을 맞은 것으로 반환합니다.
local wallDistance: number? = nil
local lastExclude: { any } = {}
CombatService.setRaycastProvider(function(_origin: any, _direction: any, _maxDistance: number, exclude: any)
	lastExclude = exclude
	if wallDistance == nil then
		return nil
	end
	return { Distance = wallDistance, Position = nil, Normal = nil }
end)

local function clearEvents(): ()
	feedbackEvents = {}
	broadcastEvents = {}
	killFeedEvents = {}
end

local function countFeedback(userId: number, kind: string, role: string?): number
	local n = 0
	for _, event in feedbackEvents do
		if event.userId == userId and event.feedback.kind == kind then
			if role == nil or event.feedback.role == role then
				n += 1
			end
		end
	end
	return n
end

local function findFeedback(userId: number, kind: string, role: string?): any
	for _, event in feedbackEvents do
		if event.userId == userId and event.feedback.kind == kind then
			if role == nil or event.feedback.role == role then
				return event.feedback
			end
		end
	end
	return nil
end

local function makeTestPlayer(userId: number, options: any?): any
	local opts = options or {}
	local player: any = {
		UserId = userId,
		Name = "Tester" .. tostring(userId),
		DisplayName = "Tester" .. tostring(userId),
		_attributes = {},
	}
	function player:GetAttribute(key: string): any
		return rawget(self, "_attributes")[key]
	end
	function player:SetAttribute(key: string, value: any): ()
		rawget(self, "_attributes")[key] = value
	end

	local character = newFakeInstance("Model")
	local humanoid = newFakeInstance("Humanoid")
	humanoid.Health = 100
	humanoid.WalkSpeed = 16
	humanoid.JumpPower = 0
	humanoid.UseJumpPower = false
	humanoid.FloorMaterial = Enum.Material.Plastic
	humanoid.MoveDirection = Vector3.zero
	function humanoid:TakeDamage(amount: number): ()
		if type(amount) == "number" and amount > 0 and self.Health > 0 then
			self.Health = math.max(0, self.Health - amount)
		end
	end
	humanoid.Parent = character

	local root = newFakeInstance("Part")
	root.Name = "HumanoidRootPart"
	local position = if opts.position ~= nil then opts.position else Vector3.new(0, 3, 0)
	root.Position = position
	root.CFrame = newCFrame(position, if opts.look ~= nil then opts.look else Vector3.new(0, 0, -1))
	root.Parent = character

	player.Character = if opts.noCharacter then nil else character
	local t = { player = player, character = character, humanoid = humanoid, root = root }
	if not opts.noCharacter then
		table.insert(__players._list, player)
	end
	return t
end

local function moveTo(t: any, position: any): ()
	t.root.Position = position
	t.root.CFrame = newCFrame(position, t.root.CFrame.LookVector)
end

-- 대상 목록에서 제거(이후 테스트의 명중 대상 탐색에 끼지 않게)
local function retire(t: any): ()
	for i = #__players._list, 1, -1 do
		if __players._list[i] == t.player then
			table.remove(__players._list, i)
		end
	end
end

local function setEnergy(t: any, value: number): ()
	EnergyService.ensure(t.player)
	EnergyService.setCurrent(t.player, value)
end

local function setHealth(t: any, value: number): ()
	t.humanoid.Health = value
end

local DIR_FORWARD = { X = 0, Y = 0, Z = -1 }

-- ────────────────────────────── 매치 준비 ──────────────────────────────

local m1 = makeTestPlayer(1001, { position = Vector3.new(0, 3, 0) })
local m2 = makeTestPlayer(1002, { position = Vector3.new(0, 3, -10) })
MatchService.setMode("FFA")
check("참가자 2명 등록", MatchService.registerPlayer(m1.player) == true and MatchService.registerPlayer(m2.player) == true)
-- 5단계: 인원이 차면 자동으로 카운트다운(Countdown)이 시작되고, tick이 지나야 InProgress가 됩니다.
check("인원 충족 → 자동 카운트다운 시작", MatchService.getPhase() == Constants.MatchPhase.Countdown, tostring(MatchService.getPhase()))
MatchService.tick(Config.Match.CountdownSeconds + 0.01)
check("카운트다운 종료 → FFA 매치 InProgress 시작", MatchService.getPhase() == Constants.MatchPhase.InProgress, tostring(MatchService.getPhase()))
-- m1/m2는 이후 테스트에서 쓰지 않으므로 목록에서만 빼 둡니다(참가자 등록은 유지).
retire(m1)
retire(m2)

-- ────────────────────────────── 0) 설정 · 확산 ──────────────────────────────

print("[0] 설정 · 매치 진행 · 서버 확산 함수")
local validConfig, configIssues = Config.validate()
check("Config.validate() 통과", validConfig == true, #configIssues)
checkEq("Config.Phase", Config.Phase, 6)
checkEq("Config.Version", Config.Version, "0.6.0-phase6")
checkEq("기본 무기", Config.DefaultWeapon, "BLASTER")
check("CombatService 기본 무기 조회", CombatService.getWeaponSpec("BLASTER") ~= nil)
check("BLASTER 피해량 25", CombatService.getDamage("BLASTER") == 25)
check("CHARGER 피해량 60", CombatService.getDamage("CHARGER") == 60)
check("RAPID 피해량 8", CombatService.getDamage("RAPID") == 8)
check("없는 무기 피해량 nil", CombatService.getDamage("NO_SUCH") == nil)

-- 서버 결정적 확산: 같은 seed → 같은 방향, 각도는 SpreadDegrees 이내
local baseDir = Vector3.new(0, 0, -1)
local spreadA = CombatService.computeSpreadDirection(baseDir, 3.5, 11, 22)
local spreadB = CombatService.computeSpreadDirection(baseDir, 3.5, 11, 22)
local spreadC = CombatService.computeSpreadDirection(baseDir, 3.5, 12, 23)
check("확산 같은 seed → 같은 방향(결정적)", approx(spreadA.X, spreadB.X, 1e-9) and approx(spreadA.Y, spreadB.Y, 1e-9) and approx(spreadA.Z, spreadB.Z, 1e-9))
check("확산 다른 seed → 다른 방향", not approx(spreadA.X, spreadC.X, 1e-9) or not approx(spreadA.Y, spreadC.Y, 1e-9))
local spreadAngle = math.deg(math.acos(math.clamp(spreadA:Dot(baseDir), -1, 1)))
check("확산 각도 ≤ SpreadDegrees(3.5°)", spreadAngle <= 3.5 + 1e-3, spreadAngle)
checkApprox("확산 방향은 단위 벡터", spreadA.Magnitude, 1, 1e-6)
check("SpreadDegrees 0 → 원래 방향 그대로", CombatService.computeSpreadDirection(baseDir, 0, 1, 2) == baseDir)

-- 확산 함수 검증이 끝났으니 명중 판정 테스트는 서버 확산을 끄고 진행합니다.
CombatService.setSpreadEnabled(false)
check("테스트용 확산 끄기", CombatService.isSpreadEnabled() == false)

-- ────────────────────────────── 1) 무기별 기본 공격 ──────────────────────────────

print("[1] 무기별 기본 공격 (BLASTER · RAPID · CHARGER)")
local p1 = makeTestPlayer(1003, { position = Vector3.new(0, 3, 0) })
local t1 = makeTestPlayer(1004, { position = Vector3.new(0, 3, -10) })
setEnergy(p1, 100)
setEnergy(t1, 100)

local sw1 = CombatService.requestSwitchWeapon(p1.player, "BLASTER", 99.0)
check("SwitchWeapon(BLASTER) 승인 또는 유지", sw1 == true)
local ok1, code1, info1 = CombatService.requestFire(p1.player, DIR_FORWARD, 100.0)
check("BLASTER 발사 승인", ok1 == true and code1 == Constants.Errors.Ok, code1)
check("BLASTER 정면 명중", info1 ~= nil and info1.hit == true and info1.targetUserId == 1004, tostring(info1 and info1.damage))
checkApprox("BLASTER 피해 25 → 대상 체력 75", t1.humanoid.Health, 75, 1e-6)
checkEq("BLASTER 에너지 100 → 95", EnergyService.getCurrent(p1.player), 95)
check("BLASTER shotsFired 1 · shotsHit 1 · damageDealt 25", ScoreService.getStats(p1.player).shotsFired == 1 and ScoreService.getStats(p1.player).shotsHit == 1 and ScoreService.getStats(p1.player).damageDealt == 25)
check("공격자 Hit 피드백(role=attacker)", countFeedback(1003, "Hit", "attacker") == 1)
check("피격자 Damaged 피드백(role=victim)", countFeedback(1004, "Damaged", "victim") == 1)

local sw2 = CombatService.requestSwitchWeapon(p1.player, "RAPID", 101.0)
check("SwitchWeapon(RAPID) → ACCEPTED", sw2 == true and CombatService.getWeaponId(p1.player) == "RAPID", sw2)
local ok2, code2, info2 = CombatService.requestFire(p1.player, DIR_FORWARD, 101.0)
check("RAPID 발사 승인 · 피해 8", ok2 == true and code2 == Constants.Errors.Ok and info2 ~= nil and info2.hit == true and info2.damage == 8, code2)
checkApprox("RAPID 피해 8 → 대상 체력 67", t1.humanoid.Health, 67, 1e-6)
checkEq("RAPID 에너지 95 → 92", EnergyService.getCurrent(p1.player), 92)

local sw3 = CombatService.requestSwitchWeapon(p1.player, "CHARGER", 102.0)
check("SwitchWeapon(CHARGER) → ACCEPTED", sw3 == true and CombatService.getWeaponId(p1.player) == "CHARGER", sw3)
local cs3 = CombatService.requestChargeStart(p1.player, 102.0)
check("CHARGER ChargeStart → ACCEPTED", cs3 == true and CombatService.isCharging(p1.player) == true, cs3)
setHealth(t1, 100)
local ok3, code3, info3 = CombatService.requestFire(p1.player, DIR_FORWARD, 103.2)
check("CHARGER 풀 충전 발사 승인", ok3 == true and code3 == Constants.Errors.Ok, code3)
check("CHARGER 풀 충전 피해 60 · 완충(3단계)", info3 ~= nil and info3.hit == true and info3.damage == 60 and info3.chargeStage == 3 and approx(info3.chargeRatio, 1, 1e-6), tostring(info3 and info3.damage))
checkApprox("CHARGER 피해 60 → 대상 체력 40", t1.humanoid.Health, 40, 1e-6)
checkEq("CHARGER 에너지 92 → 77", EnergyService.getCurrent(p1.player), 77)
check("발사 후 충전 상태 해제", CombatService.isCharging(p1.player) == false)
retire(p1)
retire(t1)

-- ────────────────────────────── 2) 무기별 공격 속도 (쿨다운) ──────────────────────────────

print("[2] 무기별 공격 속도 (쿨다운 — BLASTER 0.4s · RAPID 0.1s · CHARGER 1.25s)")
local p2 = makeTestPlayer(1005, { position = Vector3.new(0, 3, 0) })
local t2 = makeTestPlayer(1006, { position = Vector3.new(0, 3, -10) })
setEnergy(p2, 100)
setEnergy(t2, 100)

local a2, c2 = CombatService.requestFire(p2.player, DIR_FORWARD, 200.0)
check("BLASTER 첫 발 승인", a2 == true and c2 == Constants.Errors.Ok, c2)
local b2, bc2 = CombatService.requestFire(p2.player, DIR_FORWARD, 200.2)
check("BLASTER 0.2초 뒤 재발사 → ON_COOLDOWN", b2 == false and bc2 == Constants.Errors.OnCooldown, bc2)
checkApprox("쿨다운 거부 시 에너지 95 유지", EnergyService.getCurrent(p2.player), 95, 1e-6)
local b2b, bc2b, info2b = CombatService.requestFire(p2.player, DIR_FORWARD, 200.4)
check("BLASTER 0.4초 뒤 재발사 승인", b2b == true and bc2b == Constants.Errors.Ok and info2b ~= nil and info2b.hit == true, bc2b)
checkApprox("BLASTER 2발 → 대상 체력 50", t2.humanoid.Health, 50, 1e-6)
checkApprox("BLASTER 에너지 100 → 90", EnergyService.getCurrent(p2.player), 90, 1e-6)

local sw2b = CombatService.requestSwitchWeapon(p2.player, "RAPID", 201.0)
check("RAPID로 교체", sw2b == true)
check("RAPID 첫 발 승인", (CombatService.requestFire(p2.player, DIR_FORWARD, 201.0)) == true)
local r2a, r2ac = CombatService.requestFire(p2.player, DIR_FORWARD, 201.05)
check("RAPID 0.05초 뒤 → ON_COOLDOWN", r2a == false and r2ac == Constants.Errors.OnCooldown, r2ac)
local r2bOk = CombatService.requestFire(p2.player, DIR_FORWARD, 201.1)
local r2cOk = CombatService.requestFire(p2.player, DIR_FORWARD, 201.2)
local r2dOk = CombatService.requestFire(p2.player, DIR_FORWARD, 201.3)
check("RAPID 0.1초 간격 연사 승인 (201.1 · 201.2 · 201.3)", r2bOk == true and r2cOk == true and r2dOk == true)
checkApprox("RAPID 4발(8×4=32) → 대상 체력 50 → 18", t2.humanoid.Health, 18, 1e-6)
checkApprox("RAPID 에너지 90 → 78 (3×4)", EnergyService.getCurrent(p2.player), 78, 1e-6)

local sw2c = CombatService.requestSwitchWeapon(p2.player, "CHARGER", 202.0)
check("CHARGER로 교체", sw2c == true)
setHealth(t2, 100)
local ch2a, ch2ac = CombatService.requestFire(p2.player, DIR_FORWARD, 202.0)
check("CHARGER 충전 없이 발사 → 최소 피해 20", ch2a == true and ch2ac == Constants.Errors.Ok, ch2ac)
local ch2b, ch2bc = CombatService.requestFire(p2.player, DIR_FORWARD, 203.0)
check("CHARGER 1.0초 뒤 → ON_COOLDOWN (1.25초)", ch2b == false and ch2bc == Constants.Errors.OnCooldown, ch2bc)
local ch2c, ch2cc, ch2cinfo = CombatService.requestFire(p2.player, DIR_FORWARD, 203.25)
check("CHARGER 1.25초 뒤 재발사 승인", ch2c == true and ch2cc == Constants.Errors.Ok and ch2cinfo ~= nil, ch2cc)
checkApprox("CHARGER 2발(20×2) → 대상 체력 100 → 60", t2.humanoid.Health, 60, 1e-6)
checkApprox("CHARGER 에너지 78 → 48", EnergyService.getCurrent(p2.player), 48, 1e-6)
retire(p2)
retire(t2)

-- ────────────────────────────── 3) 공격 거리 제한 ──────────────────────────────

print("[3] 공격 거리 제한 (BLASTER 120 · RAPID 55 · CHARGER 200)")
local p3 = makeTestPlayer(1007, { position = Vector3.new(0, 3, 0) })
local t3 = makeTestPlayer(1008, { position = Vector3.new(0, 3, -119) })
setEnergy(p3, 100)
setHealth(t3, 100)

local d1, _, d1info = CombatService.requestFire(p3.player, DIR_FORWARD, 300.0)
check("BLASTER 사거리 안(119 ≤ 120) → 명중", d1 == true and d1info ~= nil and d1info.hit == true and d1info.damage == 25, tostring(d1info and d1info.damage))
checkApprox("BLASTER 119 studs 피해 25 → 체력 75", t3.humanoid.Health, 75, 1e-6)

moveTo(t3, Vector3.new(0, 3, -121))
local d2, _, d2info = CombatService.requestFire(p3.player, DIR_FORWARD, 300.5)
check("BLASTER 사거리 밖(121 > 120) → 미타격", d2 == true and d2info ~= nil and d2info.hit == false and d2info.damage == 0, tostring(d2info and d2info.hit))
checkApprox("사거리 밖 피해 0 → 체력 75 유지", t3.humanoid.Health, 75, 1e-6)

check("RAPID 교체", CombatService.requestSwitchWeapon(p3.player, "RAPID", 301.0) == true)
moveTo(t3, Vector3.new(0, 3, -54))
local d3, _, d3info = CombatService.requestFire(p3.player, DIR_FORWARD, 301.0)
check("RAPID 사거리 안(54 ≤ 55) → 명중 8", d3 == true and d3info ~= nil and d3info.hit == true and d3info.damage == 8, tostring(d3info and d3info.damage))
moveTo(t3, Vector3.new(0, 3, -56))
local d4, _, d4info = CombatService.requestFire(p3.player, DIR_FORWARD, 301.2)
check("RAPID 사거리 밖(56 > 55) → 미타격", d4 == true and d4info ~= nil and d4info.hit == false and d4info.damage == 0)
checkApprox("RAPID 사거리 테스트 후 체력 75 - 8 = 67", t3.humanoid.Health, 67, 1e-6)

check("CHARGER 교체", CombatService.requestSwitchWeapon(p3.player, "CHARGER", 302.0) == true)
moveTo(t3, Vector3.new(0, 3, -199))
check("CHARGER 충전 시작(302)", CombatService.requestChargeStart(p3.player, 302.0) == true)
local d5, _, d5info = CombatService.requestFire(p3.player, DIR_FORWARD, 303.2)
check("CHARGER 사거리 안(199 ≤ 200) 풀 충전 명중 60", d5 == true and d5info ~= nil and d5info.hit == true and d5info.damage == 60, tostring(d5info and d5info.damage))
checkApprox("CHARGER 199 studs 피해 60 → 체력 7", t3.humanoid.Health, 7, 1e-6)
moveTo(t3, Vector3.new(0, 3, -201))
check("CHARGER 충전 시작(304.5)", CombatService.requestChargeStart(p3.player, 304.5) == true)
local d6, _, d6info = CombatService.requestFire(p3.player, DIR_FORWARD, 305.7)
check("CHARGER 사거리 밖(201 > 200) → 미타격", d6 == true and d6info ~= nil and d6info.hit == false and d6info.damage == 0)
checkApprox("사거리 밖 피해 0 → 체력 7 유지", t3.humanoid.Health, 7, 1e-6)
retire(p3)
retire(t3)

-- ────────────────────────────── 4) 공격 방향 검증 ──────────────────────────────

print("[4] 공격 방향 검증 (정면 명중 · 반대/측면 미타격 · NaN/Inf/0/과대 거부)")
local p4 = makeTestPlayer(1009, { position = Vector3.new(0, 3, 0), look = Vector3.new(0, 0, -1) })
local t4 = makeTestPlayer(1010, { position = Vector3.new(0, 3, -10) })
setEnergy(p4, 100)
setHealth(t4, 100)

local f1, _, f1info = CombatService.requestFire(p4.player, DIR_FORWARD, 400.0)
check("정면(0,0,-1) → 명중 25", f1 == true and f1info ~= nil and f1info.hit == true and f1info.damage == 25)
local f2, _, f2info = CombatService.requestFire(p4.player, { X = 0, Y = 0, Z = 1 }, 400.5)
check("반대 방향(0,0,1) → 미타격", f2 == true and f2info ~= nil and f2info.hit == false and f2info.damage == 0)
local f3, _, f3info = CombatService.requestFire(p4.player, { X = 1, Y = 0, Z = 0 }, 401.0)
check("측면 방향(1,0,0) → 미타격", f3 == true and f3info ~= nil and f3info.hit == false and f3info.damage == 0)

moveTo(t4, Vector3.new(2, 3, -10))
local f4, _, f4info = CombatService.requestFire(p4.player, DIR_FORWARD, 401.5)
check("조준선에서 2 studs 옆(≤ 2.4) → 명중", f4 == true and f4info ~= nil and f4info.hit == true)
moveTo(t4, Vector3.new(3, 3, -10))
local f5, _, f5info = CombatService.requestFire(p4.player, DIR_FORWARD, 402.0)
check("조준선에서 3 studs 옆(> 2.4) → 미타격", f5 == true and f5info ~= nil and f5info.hit == false)

-- 잘못된 방향 벡터는 거부되고 에너지도 소모되지 않습니다.
moveTo(t4, Vector3.new(0, 3, -10))
local energyBeforeInvalid = EnergyService.getCurrent(p4.player)
local inv1 = ActionService.handle(p4.player, { action = "Fire", payload = { direction = { X = 0 / 0, Y = 0, Z = -1 } } }, 402.5)
check("NaN 방향 → INVALID_DIRECTION", inv1.ok == false and inv1.code == Constants.Errors.InvalidDirection, inv1.code)
local inv2 = ActionService.handle(p4.player, { action = "Fire", payload = { direction = { X = math.huge, Y = 0, Z = -1 } } }, 402.5)
check("Inf 방향 → INVALID_DIRECTION", inv2.ok == false and inv2.code == Constants.Errors.InvalidDirection, inv2.code)
local inv3 = ActionService.handle(p4.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = 0 } } }, 402.5)
check("0 벡터 방향 → INVALID_DIRECTION", inv3.ok == false and inv3.code == Constants.Errors.InvalidDirection, inv3.code)
local inv4 = ActionService.handle(p4.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -100 } } }, 402.5)
check("과대 길이 방향(100) → INVALID_DIRECTION", inv4.ok == false and inv4.code == Constants.Errors.InvalidDirection, inv4.code)
local inv5 = ActionService.handle(p4.player, { action = "Fire", payload = { direction = "north" } }, 402.5)
check("문자열 방향 → INVALID_DIRECTION", inv5.ok == false and inv5.code == Constants.Errors.InvalidDirection, inv5.code)
checkEq("잘못된 방향 5회 후 에너지 그대로", EnergyService.getCurrent(p4.player), energyBeforeInvalid)

-- 방향을 생략하면 서버가 캐릭터 정면(rootPart.CFrame.LookVector)을 씁니다.
local f6 = ActionService.handle(p4.player, { action = "Fire" }, 402.6)
check("방향 생략 → 서버가 캐릭터 정면으로 발사·명중", f6.ok == true and f6.hit == true and f6.damage == 25, tostring(f6.code))
checkApprox("정면 명중 누적 피해 → 대상 체력 25", t4.humanoid.Health, 25, 1e-6)
retire(p4)
retire(t4)

-- ────────────────────────────── 5) 벽 너머 공격 차단 ──────────────────────────────

print("[5] 벽 너머 공격 차단 (레이캐스트 · 중간 벽이면 피해 0)")
local p5 = makeTestPlayer(1011, { position = Vector3.new(0, 3, 0) })
local t5 = makeTestPlayer(1012, { position = Vector3.new(0, 3, -10) })
setEnergy(p5, 100)
setHealth(t5, 100)
wallDistance = 5
clearEvents()
local w1, w1code, w1info = CombatService.requestFire(p5.player, DIR_FORWARD, 500.0)
check("벽(5 studs)이 플레이어(10 studs)보다 먼저 → 발사는 되지만 미타격", w1 == true and w1code == Constants.Errors.Ok and w1info ~= nil and w1info.hit == false and w1info.damage == 0, tostring(w1code))
checkApprox("벽 너머 피해 0 → 대상 체력 100 유지", t5.humanoid.Health, 100, 1e-6)
checkApprox("벽에 막힌 발사도 에너지 5 소모 (100 → 95)", EnergyService.getCurrent(p5.player), 95, 1e-6)
check("레이캐스트 제외 목록에 캐릭터 2명 포함", #lastExclude >= 2, #lastExclude)
checkEq("벽 너머 발사 shotsFired 1 · shotsHit 0", ScoreService.getStats(p5.player).shotsFired, 1)
checkEq("벽 너머 발사 damageDealt 0", ScoreService.getStats(p5.player).damageDealt, 0)

wallDistance = nil
local w2, _, w2info = CombatService.requestFire(p5.player, DIR_FORWARD, 500.5)
check("벽 없음 → 정상 명중 25", w2 == true and w2info ~= nil and w2info.hit == true and w2info.damage == 25)
checkApprox("벽 없음 피해 25 → 체력 75", t5.humanoid.Health, 75, 1e-6)

wallDistance = 15
local w3, _, w3info = CombatService.requestFire(p5.player, DIR_FORWARD, 501.0)
check("벽이 플레이어 뒤(15 > 10) → 명중 25", w3 == true and w3info ~= nil and w3info.hit == true and w3info.damage == 25)
checkApprox("피해 25 → 체력 50", t5.humanoid.Health, 50, 1e-6)

wallDistance = 9.9
local w4, _, w4info = CombatService.requestFire(p5.player, DIR_FORWARD, 501.5)
check("벽이 플레이어보다 살짝 앞(9.9 < 10) → 미타격", w4 == true and w4info ~= nil and w4info.hit == false and w4info.damage == 0)
wallDistance = 0
local w5, _, w5info = CombatService.requestFire(p5.player, DIR_FORWARD, 502.0)
check("바로 앞 벽(0 studs) → 미타격", w5 == true and w5info ~= nil and w5info.hit == false and w5info.damage == 0)
wallDistance = nil
retire(p5)
retire(t5)

-- ────────────────────────────── 6) 연속 공격 제한 ──────────────────────────────

print("[6] 연속 공격 제한 (쿨다운 · 토큰 버스트 · 무기 교체로 쿨다운 우회 불가)")
local p6 = makeTestPlayer(1013, { position = Vector3.new(0, 3, 0) })
setEnergy(p6, 100)
check("RAPID 교체(599)", CombatService.requestSwitchWeapon(p6.player, "RAPID", 599.0) == true)
local okBurst, cooldownBurst, limitedBurst = 0, 0, 0
for _ = 1, 5 do
	local res = ActionService.handle(p6.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 } } }, 600.0)
	if res.ok == true then
		okBurst += 1
	elseif res.code == Constants.Errors.OnCooldown then
		cooldownBurst += 1
	elseif res.code == Constants.Errors.RateLimited then
		limitedBurst += 1
	end
end
checkEq("같은 시각 RAPID 5회 중 승인 1회", okBurst, 1)
checkEq("나머지 4회는 ON_COOLDOWN", cooldownBurst, 4)
checkEq("5회까지는 RATE_LIMITED 없음", limitedBurst, 0)
checkEq("연속 요청에도 에너지는 1발(3)만 소모 (100 → 97)", EnergyService.getCurrent(p6.player), 97)
retire(p6)

local p6b = makeTestPlayer(1014, { position = Vector3.new(0, 3, 0) })
setEnergy(p6b, 100)
check("토큰 버스트용 RAPID 교체(600)", CombatService.requestSwitchWeapon(p6b.player, "RAPID", 600.0) == true)
local tokenOk, tokenCooldown, tokenLimited, tokenOther = 0, 0, 0, 0
for _ = 1, 25 do
	local res = ActionService.handle(p6b.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 } } }, 601.0)
	if res.ok == true then
		tokenOk += 1
	elseif res.code == Constants.Errors.OnCooldown then
		tokenCooldown += 1
	elseif res.code == Constants.Errors.RateLimited then
		tokenLimited += 1
	else
		tokenOther += 1
	end
end
checkEq("같은 시각 Fire 25회 중 승인 1회", tokenOk, 1)
checkEq("쿨다운 거부 19회 (토큰 20개 소진)", tokenCooldown, 19)
checkEq("21번째부터 RATE_LIMITED 5회", tokenLimited, 5)
checkEq("예상 밖 응답 없음", tokenOther, 0)
checkEq("버스트 후 에너지 97 유지", EnergyService.getCurrent(p6b.player), 97)
retire(p6b)

local p6c = makeTestPlayer(1015, { position = Vector3.new(0, 3, 0) })
setEnergy(p6c, 100)
local b0, _, b0info = CombatService.requestFire(p6c.player, DIR_FORWARD, 602.0)
check("BLASTER 발사(602.0) 승인", b0 == true and b0info ~= nil)
check("RAPID로 교체(602.1)", CombatService.requestSwitchWeapon(p6c.player, "RAPID", 602.1) == true)
local swFast, swFastCode = CombatService.requestSwitchWeapon(p6c.player, "BLASTER", 602.15)
check("0.05초 뒤 재교체 → ON_COOLDOWN (교체 대기 0.2초)", swFast == false and swFastCode == Constants.Errors.OnCooldown, swFastCode)
check("0.2초 뒤 BLASTER 재교체 승인(602.35)", CombatService.requestSwitchWeapon(p6c.player, "BLASTER", 602.35) == true)
local bypassOk, bypassCode = CombatService.requestFire(p6c.player, DIR_FORWARD, 602.39)
check("교체로 BLASTER 쿨다운 우회 불가 → ON_COOLDOWN", bypassOk == false and bypassCode == Constants.Errors.OnCooldown, bypassCode)
local afterCd, _, afterCdInfo = CombatService.requestFire(p6c.player, DIR_FORWARD, 602.41)
check("BLASTER 쿨다운(0.4초) 경과 후 발사 승인", afterCd == true and afterCdInfo ~= nil, tostring(afterCd))
retire(p6c)

-- ────────────────────────────── 7) CHARGER 충전 단계 ──────────────────────────────

print("[7] CHARGER 충전 단계 (서버 경과 시간 기준 최소/중간/풀 충전 피해 · 클라이언트 조작 무시)")
local p7 = makeTestPlayer(1016, { position = Vector3.new(0, 3, 0) })
local t7 = makeTestPlayer(1017, { position = Vector3.new(0, 3, -10) })
setEnergy(p7, 100)
setHealth(t7, 100)
check("CHARGER 교체(700)", CombatService.requestSwitchWeapon(p7.player, "CHARGER", 700.0) == true)

-- (a) 최소 충전(경과 0): 피해 20 · 0단계 · 이동 배율 0.8 적용 후 발사 시 원복
check("충전 시작(701.0)", CombatService.requestChargeStart(p7.player, 701.0) == true)
check("충전 중 표시", CombatService.isCharging(p7.player) == true)
checkApprox("충전 중 이동 속도 16 × 0.8 = 12.8", p7.humanoid.WalkSpeed, 12.8, 1e-9)
local c7a, c7ac, c7ainfo = CombatService.requestFire(p7.player, DIR_FORWARD, 701.0)
check("최소 충전(0%) 발사 승인", c7a == true and c7ac == Constants.Errors.Ok, c7ac)
check("최소 충전 피해 20 · 0단계 · 비율 0", c7ainfo ~= nil and c7ainfo.damage == 20 and c7ainfo.chargeStage == 0 and approx(c7ainfo.chargeRatio, 0, 1e-6), tostring(c7ainfo and c7ainfo.damage))
checkApprox("최소 충전 피해 20 → 체력 80", t7.humanoid.Health, 80, 1e-6)
checkApprox("발사 후 이동 속도 원복 16", p7.humanoid.WalkSpeed, 16, 1e-9)
checkEq("CHARGER 에너지 100 → 85", EnergyService.getCurrent(p7.player), 85)

-- (b) 1단계 충전(0.35초 / 1.2초 ≈ 29%): 피해 23.4 · 1단계
check("충전 시작(702.25)", CombatService.requestChargeStart(p7.player, 702.25) == true)
local c7b, _, c7binfo = CombatService.requestFire(p7.player, DIR_FORWARD, 702.60)
check("1단계 충전(≈29%) → 단계 1 · 피해 23.4", c7b == true and c7binfo ~= nil and c7binfo.chargeStage == 1 and approx(c7binfo.damage, 23.4, 1e-6), tostring(c7binfo and c7binfo.damage) .. "/stage " .. tostring(c7binfo and c7binfo.chargeStage))
checkApprox("1단계 충전 피해 23.4 → 체력 56.6", t7.humanoid.Health, 56.6, 1e-6)
checkEq("CHARGER 에너지 85 → 70", EnergyService.getCurrent(p7.player), 70)

-- (c) 2단계 충전(0.7초 / 1.2초 ≈ 58%): 피해 33.6 · 2단계
check("충전 시작(703.85)", CombatService.requestChargeStart(p7.player, 703.85) == true)
local c7c, _, c7cinfo = CombatService.requestFire(p7.player, DIR_FORWARD, 704.55)
check("2단계 충전(≈58%) → 단계 2 · 피해 33.6", c7c == true and c7cinfo ~= nil and c7cinfo.chargeStage == 2 and approx(c7cinfo.damage, 33.6, 1e-6), tostring(c7cinfo and c7cinfo.damage) .. "/stage " .. tostring(c7cinfo and c7cinfo.chargeStage))
checkApprox("2단계 충전 피해 33.6 → 체력 23", t7.humanoid.Health, 23, 1e-6)
checkEq("CHARGER 에너지 70 → 55", EnergyService.getCurrent(p7.player), 55)

-- (d) 풀 충전(1.25초 ≥ 1.2초): 완충(3단계) · 피해 60 · 충전 중 재요청은 시작 시각을 되돌리지 않음
setHealth(t7, 100)
check("충전 시작(705.80)", CombatService.requestChargeStart(p7.player, 705.80) == true)
clearEvents()
local reOk, reCode = CombatService.requestChargeStart(p7.player, 706.0)
check("충전 중 재요청 → OK (시작 시각 유지)", reOk == true and reCode == Constants.Errors.Ok, reCode)
local c7d, _, c7dinfo = CombatService.requestFire(p7.player, DIR_FORWARD, 707.05)
check("풀 충전 → 완충(3단계) · 비율 1 · 피해 60", c7d == true and c7dinfo ~= nil and c7dinfo.chargeStage == 3 and approx(c7dinfo.chargeRatio, 1, 1e-6) and c7dinfo.damage == 60, tostring(c7dinfo and c7dinfo.damage))
checkApprox("풀 충전 피해 60 → 체력 40", t7.humanoid.Health, 40, 1e-6)
checkEq("CHARGER 에너지 55 → 40", EnergyService.getCurrent(p7.player), 40)

-- (e) 초과 충전(10초)은 1.0으로 클램프(피해 60)
local t7b = makeTestPlayer(1018, { position = Vector3.new(0, 3, -10) })
setHealth(t7b, 100)
moveTo(t7, Vector3.new(0, 3, -60))
check("초과 충전 시작(710.0)", CombatService.requestChargeStart(p7.player, 710.0) == true)
local c7e, _, c7einfo = CombatService.requestFire(p7.player, DIR_FORWARD, 720.0)
check("10초 충전 → 비율 1.0 클램프 · 피해 60", c7e == true and c7einfo ~= nil and approx(c7einfo.chargeRatio, 1, 1e-6) and c7einfo.damage == 60, tostring(c7einfo and c7einfo.chargeRatio))
check("가장 가까운 대상(t7b) 명중", c7einfo ~= nil and c7einfo.targetUserId == 1018, tostring(c7einfo and c7einfo.targetUserId))
checkApprox("초과 충전 피해 60 → t7b 체력 40", t7b.humanoid.Health, 40, 1e-6)
checkEq("CHARGER 에너지 40 → 25", EnergyService.getCurrent(p7.player), 25)

-- (f) 클라이언트 조작 무시: charge/damage 키는 INVALID_PAYLOAD, 서버는 실제 경과 시간만 사용
local cheat1 = ActionService.handle(p7.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 }, charge = 1.0 } }, 720.02)
check("Fire payload에 charge=1.0 → INVALID_PAYLOAD", cheat1.ok == false and cheat1.code == Constants.Errors.InvalidPayload, cheat1.code)
local cheat2 = ActionService.handle(p7.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 }, damage = 999 } }, 720.03)
check("Fire payload에 damage=999 → INVALID_PAYLOAD", cheat2.ok == false and cheat2.code == Constants.Errors.InvalidPayload, cheat2.code)
local cheat3 = ActionService.handle(p7.player, { action = "ChargeStart", payload = { chargeStart = 0 } }, 720.04)
check("ChargeStart payload에 chargeStart → INVALID_PAYLOAD", cheat3.ok == false and cheat3.code == Constants.Errors.InvalidPayload, cheat3.code)
checkEq("조작 요청 뒤 에너지 25 유지", EnergyService.getCurrent(p7.player), 25)
local cheat4Valid, cheat4Damage, cheat4Code = CombatService.validateHit(p7.player, t7b.player, "CHARGER", 10, 720.05, 999)
check("validateHit damageOverride 999 → 거부(INVALID_PAYLOAD)", cheat4Valid == false and cheat4Damage == 0 and cheat4Code == Constants.Errors.InvalidPayload, cheat4Code)

-- 클라이언트가 charge=1.0을 주장해도 실제 경과 0초면 최소 피해(20)만 적용
check("충전 시작(730.0)", CombatService.requestChargeStart(p7.player, 730.0) == true)
local cheat5 = ActionService.handle(p7.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 }, charge = 1.0 } }, 730.0)
check("즉시 발사 + charge 조작 → INVALID_PAYLOAD (발사 안 됨)", cheat5.ok == false and cheat5.code == Constants.Errors.InvalidPayload, cheat5.code)
check("조작 거부 후에도 충전 상태 유지", CombatService.isCharging(p7.player) == true)
local honest = ActionService.handle(p7.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 } } }, 730.0)
check("정직한 즉시 발사 → 서버 계산 최소 피해 20 (60 아님)", honest.ok == true and honest.damage == 20 and approx(honest.chargeRatio, 0, 1e-6), tostring(honest.damage))
checkApprox("최소 피해 20 → t7b 체력 40 → 20", t7b.humanoid.Health, 20, 1e-6)
checkEq("CHARGER 에너지 25 → 10", EnergyService.getCurrent(p7.player), 10)

-- (g) 무기 교체·충전 취소 시 충전 상태 정리 + 이동 속도 원복
setEnergy(p7, 100)
check("충전 시작(740.0)", CombatService.requestChargeStart(p7.player, 740.0) == true)
checkApprox("교체 전 충전 이동 속도 12.8", p7.humanoid.WalkSpeed, 12.8, 1e-9)
check("충전 중 BLASTER로 교체(740.1)", CombatService.requestSwitchWeapon(p7.player, "BLASTER", 740.1) == true)
check("무기 교체 → 충전 상태 해제", CombatService.isCharging(p7.player) == false)
checkApprox("무기 교체 → 이동 속도 원복 16", p7.humanoid.WalkSpeed, 16, 1e-9)
check("CHARGER로 다시 교체(741.0)", CombatService.requestSwitchWeapon(p7.player, "CHARGER", 741.0) == true)
check("충전 시작(741.0)", CombatService.requestChargeStart(p7.player, 741.0) == true)
local cancelResp = ActionService.handle(p7.player, { action = "ChargeCancel" }, 741.1)
check("ChargeCancel → OK · 충전 해제", cancelResp.ok == true and cancelResp.code == Constants.Errors.Ok and cancelResp.charging == false and CombatService.isCharging(p7.player) == false, cancelResp.code)
checkApprox("충전 취소 → 이동 속도 원복 16", p7.humanoid.WalkSpeed, 16, 1e-9)
retire(p7)
retire(t7)
retire(t7b)

-- ────────────────────────────── 8) 실드 피해 차단 ──────────────────────────────

print("[8] 실드 피해 차단 (피해 0 · blocked = true · 공격자/방어자 피드백 · 방어 기록)")
local p8 = makeTestPlayer(1019, { position = Vector3.new(0, 3, 0) })
local t8 = makeTestPlayer(1020, { position = Vector3.new(0, 3, -10) })
setEnergy(p8, 100)
setEnergy(t8, 100)
setHealth(t8, 100)
local shieldOk = EnergyService.requestShield(t8.player, 800.0)
check("대상 실드 활성(800.0 ~ 803.5)", shieldOk == true and EnergyService.isShieldActive(t8.player, 800.5) == true)
clearEvents()
local s1, s1code, s1info = CombatService.requestFire(p8.player, DIR_FORWARD, 800.5)
check("실드 대상 공격 → 발사 승인 · 코드 SHIELD_BLOCKED", s1 == true and s1code == Constants.Errors.ShieldBlocked, tostring(s1code))
check("blocked = true · 피해 0 · hit = false", s1info ~= nil and s1info.blocked == true and s1info.damage == 0 and s1info.hit == false, tostring(s1info and s1info.damage))
checkApprox("실드 피해 0 → 대상 체력 100 유지", t8.humanoid.Health, 100, 1e-6)
checkApprox("실드 차단 발사도 에너지 5 소모 (100 → 95)", EnergyService.getCurrent(p8.player), 95, 1e-6)
check("공격자에게 ShieldBlocked(role=attacker, blocked) 피드백", countFeedback(1019, "ShieldBlocked", "attacker") == 1)
local attackerFb = findFeedback(1019, "ShieldBlocked", "attacker")
check("공격자 피드백 blocked = true · '실드에 막힘!'", attackerFb ~= nil and attackerFb.blocked == true and attackerFb.message == "실드에 막힘!", tostring(attackerFb and attackerFb.message))
check("방어자에게 ShieldBlocked(role=defender, blocked) 피드백", countFeedback(1020, "ShieldBlocked", "defender") == 1)
local defenderFb = findFeedback(1020, "ShieldBlocked", "defender")
check("방어자 피드백 blocked = true · '공격 방어!'", defenderFb ~= nil and defenderFb.blocked == true and defenderFb.message == "공격 방어!", tostring(defenderFb and defenderFb.message))
checkEq("방어자 shieldBlocks 1", ScoreService.getStats(t8.player).shieldBlocks, 1)
check("공격자 shotsHit 0 · damageDealt 0", ScoreService.getStats(p8.player).shotsHit == 0 and ScoreService.getStats(p8.player).damageDealt == 0)
local s2, s2code = CombatService.requestFire(p8.player, DIR_FORWARD, 800.6)
check("차단 직후 재발사 → ON_COOLDOWN (쿨다운 유지)", s2 == false and s2code == Constants.Errors.OnCooldown, s2code)

-- ────────────────────────────── 9) 실드 종료 후 정상 피해 ──────────────────────────────

print("[9] 실드 종료 후 정상 피해 적용")
EnergyService.update(t8.player, 0.05, false, nil, 803.5)
check("803.5 실드 만료", EnergyService.isShieldActive(t8.player, 803.5) == false)
clearEvents()
local n1, n1code, n1info = CombatService.requestFire(p8.player, DIR_FORWARD, 803.7)
check("실드 종료 후 공격 → OK · hit · 피해 25", n1 == true and n1code == Constants.Errors.Ok and n1info ~= nil and n1info.hit == true and n1info.blocked == false and n1info.damage == 25, tostring(n1code))
checkApprox("실드 종료 후 피해 25 → 체력 75", t8.humanoid.Health, 75, 1e-6)
check("공격자 Hit 피드백 · 피격자 Damaged 피드백", countFeedback(1019, "Hit", "attacker") == 1 and countFeedback(1020, "Damaged", "victim") == 1)
checkEq("방어자 shieldBlocks는 1 그대로 (막은 공격만 집계)", ScoreService.getStats(t8.player).shieldBlocks, 1)
checkEq("공격자 shotsHit 1 · damageDealt 25", ScoreService.getStats(p8.player).shotsHit, 1)
checkApprox("차단(0) + 정상(25) 피해 누적 25", ScoreService.getStats(p8.player).damageDealt, 25, 1e-6)

-- ActionService 응답에도 판정 결과가 실립니다.
local resp = ActionService.handle(p8.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 } } }, 804.5)
check("ActionResponse Fire: ok · hit · damage 25 · blocked false", resp.ok == true and resp.action == "Fire" and resp.hit == true and resp.damage == 25 and resp.blocked == false and resp.killed == false, tostring(resp.damage))
check("ActionResponse Fire: weaponId BLASTER · 방향 Vector3 · 거리 ≈ 10", resp.weaponId == "BLASTER" and resp.direction ~= nil and approx(resp.distance or -1, 10, 1e-3), tostring(resp.distance))
checkApprox("ActionResponse 발사 후 대상 체력 75 → 50", t8.humanoid.Health, 50, 1e-6)
checkApprox("ActionResponse 발사 후 에너지 85", EnergyService.getCurrent(p8.player), 85, 1e-6)
retire(p8)
retire(t8)

-- ────────────────────────────── 10) 자기 자신 공격 방지 ──────────────────────────────

print("[10] 자기 자신 공격 방지 (피해 0 · 처치/점수 미지급)")
local p10 = makeTestPlayer(1021, { position = Vector3.new(0, 3, 0), look = Vector3.new(0, 0, 1) })
setEnergy(p10, 100)
local selfOk, selfCode, selfInfo = CombatService.requestFire(p10.player, { X = 0, Y = 0, Z = 1 }, 900.0)
check("본인 방향으로 발사 → 발사는 되지만 본인은 맞지 않음", selfOk == true and selfCode == Constants.Errors.Ok and selfInfo ~= nil and selfInfo.hit == false and selfInfo.targetUserId == nil, tostring(selfInfo and selfInfo.targetUserId))
checkApprox("본인 체력 100 유지", p10.humanoid.Health, 100, 1e-6)
check("본인 처치·점수 0", ScoreService.getStats(p10.player).kills == 0 and ScoreService.getStats(p10.player).score == 0)
local selfValidate, selfDamage, selfValidateCode, selfBlocked = CombatService.validateHit(p10.player, p10.player, "BLASTER", 1, 900.5)
check("validateHit(본인 → 본인) → 거부(INVALID_PAYLOAD · 피해 0)", selfValidate == false and selfDamage == 0 and selfValidateCode == Constants.Errors.InvalidPayload and selfBlocked == false, selfValidateCode)
local selfKill = ScoreService.recordKill(p10.player, p10.player, "BLASTER", 901.0)
check("자해 처치 기록: 킬러 없음 · 점수 0 · 연속 0", selfKill ~= nil and selfKill.killerUserId == nil and selfKill.scoreAwarded == 0 and selfKill.streak == 0)
local selfStats = ScoreService.getStats(p10.player)
check("자해 후: kills 0 · score 0 · streak 0 · deaths 1", selfStats.kills == 0 and selfStats.score == 0 and selfStats.streak == 0 and selfStats.deaths == 1, tostring(selfStats.deaths))
local dupSelf = ScoreService.recordKill(p10.player, p10.player, "BLASTER", 901.1)
check("자해 중복 처치 → nil (사망 1회만 기록)", dupSelf == nil and ScoreService.getStats(p10.player).deaths == 1)
ScoreService.resetForRespawn(p10.player)
check("부활 후 사망 표시 해제 · 누적 deaths 1 유지", ScoreService.get(p10.player) ~= nil and ScoreService.get(p10.player).IsDead == false and ScoreService.getStats(p10.player).deaths == 1)
retire(p10)

-- ────────────────────────────── 11) 처치·사망·점수·연속 처치 + 경기 종료 통계 ──────────────────────────────

print("[11] 플레이어별 처치·사망·점수·연속 처치 기록 분리 + 경기 종료 통계 요약")
local a11 = makeTestPlayer(1101, { position = Vector3.new(0, 3, 0), look = Vector3.new(0, 0, -1) })
local b11 = makeTestPlayer(1102, { position = Vector3.new(0, 3, -10) })
local c11 = makeTestPlayer(1103, { position = Vector3.new(0, 3, 10), look = Vector3.new(0, 0, -1) })
setEnergy(a11, 100)
setEnergy(c11, 100)
setHealth(b11, 100)
setHealth(a11, 100)
clearEvents()

-- A가 B를 4발(25×4=100)로 처치
local killShot
for i = 1, 4 do
	local okK, _, infoK = CombatService.requestFire(a11.player, DIR_FORWARD, 1000.0 + (i - 1) * 0.5)
	if i == 4 then
		killShot = infoK
	end
	check("A → B " .. tostring(i) .. "번째 발사 명중", okK == true and infoK ~= nil and infoK.hit == true and infoK.damage == 25)
end
check("4번째 발사 → 처치(killed = true)", killShot ~= nil and killShot.killed == true, tostring(killShot and killShot.killed))
checkApprox("B 체력 0", b11.humanoid.Health, 0, 1e-6)
local statsA = ScoreService.getStats(a11.player)
local statsB = ScoreService.getStats(b11.player)
check("A: kills 1 · score 100 · streak 1 · maxStreak 1", statsA.kills == 1 and statsA.score == 100 and statsA.streak == 1 and statsA.maxStreak == 1)
check("A: shotsFired 4 · shotsHit 4 · damageDealt 100", statsA.shotsFired == 4 and statsA.shotsHit == 4 and approx(statsA.damageDealt, 100, 1e-6))
check("B: deaths 1 · streak 0 · kills 0 · score 0", statsB.deaths == 1 and statsB.streak == 0 and statsB.kills == 0 and statsB.score == 0)
check("처치 방송 Eliminated (killer/victim/무기/연속 1)", #broadcastEvents == 1 and broadcastEvents[1].kind == "Eliminated" and broadcastEvents[1].attackerUserId == 1101 and broadcastEvents[1].targetUserId == 1102 and broadcastEvents[1].weaponId == "BLASTER" and broadcastEvents[1].streak == 1, #broadcastEvents)
check("킬 피드 1건: A → B · BLASTER · 연속 1 · 점수 100", #killFeedEvents == 1 and killFeedEvents[1].killerName == "Tester1101" and killFeedEvents[1].victimName == "Tester1102" and killFeedEvents[1].weaponId == "BLASTER" and killFeedEvents[1].streak == 1 and killFeedEvents[1].scoreAwarded == 100)

-- 중복 처치 방지
local dupKill = ScoreService.recordKill(a11.player, b11.player, "BLASTER", 1001.6)
check("이미 사망한 B 재처치 → nil (중복 기록 없음)", dupKill == nil)
check("중복 뒤에도 A kills 1 · score 100 · B deaths 1", ScoreService.getStats(a11.player).kills == 1 and ScoreService.getStats(a11.player).score == 100 and ScoreService.getStats(b11.player).deaths == 1)
local deadShotOk, _, deadShotInfo = CombatService.requestFire(a11.player, DIR_FORWARD, 1002.0)
check("사망한 B는 명중 대상에서 제외 → 미타격", deadShotOk == true and deadShotInfo ~= nil and deadShotInfo.hit == false and deadShotInfo.damage == 0)
checkApprox("사망자 타격 불가로 damageDealt 100 유지", ScoreService.getStats(a11.player).damageDealt, 100, 1e-6)

-- B 부활 후 A가 다시 처치 → 연속 2 · 점수 200
ScoreService.resetForRespawn(b11.player)
setHealth(b11, 100)
for i = 1, 4 do
	CombatService.requestFire(a11.player, DIR_FORWARD, 1003.0 + (i - 1) * 0.5)
end
statsA = ScoreService.getStats(a11.player)
check("A 두 번째 처치: kills 2 · streak 2 · maxStreak 2 · score 200", statsA.kills == 2 and statsA.streak == 2 and statsA.maxStreak == 2 and statsA.score == 200, tostring(statsA.score))
check("B: deaths 2 · streak 0", ScoreService.getStats(b11.player).deaths == 2 and ScoreService.getStats(b11.player).streak == 0)
check("킬 피드 2건째: 연속 2", #killFeedEvents == 2 and killFeedEvents[2].streak == 2)

-- C가 A를 처치 → A 연속 처치 초기화(0) · C 연속 1 · A kills/maxStreak 유지
for i = 1, 4 do
	local okC, _, infoC = CombatService.requestFire(c11.player, DIR_FORWARD, 1010.0 + (i - 1) * 0.5)
	check("C → A " .. tostring(i) .. "번째 발사 명중", okC == true and infoC ~= nil and infoC.hit == true)
end
local statsC = ScoreService.getStats(c11.player)
statsA = ScoreService.getStats(a11.player)
check("A 사망: deaths 1 · streak 0 · kills 2 · maxStreak 2 · score 200 유지", statsA.deaths == 1 and statsA.streak == 0 and statsA.kills == 2 and statsA.maxStreak == 2 and statsA.score == 200)
check("C: kills 1 · score 100 · streak 1 · maxStreak 1 · deaths 0", statsC.kills == 1 and statsC.score == 100 and statsC.streak == 1 and statsC.maxStreak == 1 and statsC.deaths == 0)
check("플레이어별 기록 분리: B kills 0 · C deaths 0", ScoreService.getStats(b11.player).kills == 0 and ScoreService.getStats(c11.player).deaths == 0)
check("킬 피드 3건째: C → A · 연속 1", #killFeedEvents == 3 and killFeedEvents[3].killerUserId == 1103 and killFeedEvents[3].victimUserId == 1101 and killFeedEvents[3].streak == 1)

-- 경기 종료 통계 요약
local summary = ScoreService.getSummary()
check("getSummary(): 플레이어별 통계 표", summary[1101] ~= nil and summary[1102] ~= nil and summary[1103] ~= nil)
check("summary[1101] kills 2 · deaths 1 · score 200 · streak 0 · damageDealt 200", summary[1101].kills == 2 and summary[1101].deaths == 1 and summary[1101].score == 200 and summary[1101].streak == 0 and approx(summary[1101].damageDealt, 200, 1e-6), tostring(summary[1101].score))
local matchSummary = MatchService.getSummary()
check("MatchService.getSummary() → ScoreService 요약 연결", matchSummary ~= nil and matchSummary[1101] ~= nil and matchSummary[1101].score == 200)
local endOk = MatchService.endMatch("TestEnd")
check("매치 종료(Ended)", endOk == true and MatchService.getPhase() == Constants.MatchPhase.Ended)
local lastSummary = ScoreService.getLastSummary()
check("경기 종료 스냅샷: A kills 2 · deaths 1 · score 200 · streak 0", lastSummary[1101] ~= nil and lastSummary[1101].kills == 2 and lastSummary[1101].deaths == 1 and lastSummary[1101].score == 200 and lastSummary[1101].streak == 0)
check("경기 종료 스냅샷: B deaths 2 · C kills 1 · score 100", lastSummary[1102] ~= nil and lastSummary[1102].deaths == 2 and lastSummary[1103] ~= nil and lastSummary[1103].kills == 1 and lastSummary[1103].score == 100)
local shotsAtEnd = lastSummary[1101].shotsFired
ScoreService.recordShotFired(a11.player)
check("경기 종료 스냅샷은 이후 기록과 무관하게 고정", ScoreService.getLastSummary()[1101].shotsFired == shotsAtEnd and ScoreService.getStats(a11.player).shotsFired == shotsAtEnd + 1)

-- 다음 테스트를 위해 매치를 다시 진행 상태로
MatchService.resetToWaiting()
local restartOk = MatchService.startMatch(2000.0)
check("매치 재시작(Countdown 시작)", restartOk == true and MatchService.getPhase() == Constants.MatchPhase.Countdown)
MatchService.tick(Config.Match.CountdownSeconds + 0.01)
check("매치 재시작 후 InProgress", MatchService.getPhase() == Constants.MatchPhase.InProgress)
retire(a11)
retire(b11)
retire(c11)

-- ────────────────────────────── 12) 비정상 공격 요청 차단 ──────────────────────────────

print("[12] 비정상 공격 요청 차단 (조작 payload · 잘못된 무기 · 토큰 버스트 · 죽은 플레이어 · 캐릭터 없음 · 에너지 부족)")
local p12 = makeTestPlayer(1104, { position = Vector3.new(0, 3, 0), look = Vector3.new(0, 0, -1) })
setEnergy(p12, 100)

local cheatDamage = ActionService.handle(p12.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 }, damage = 999 } }, 4000.0)
check("Fire damage=999 → INVALID_PAYLOAD", cheatDamage.ok == false and cheatDamage.code == Constants.Errors.InvalidPayload, cheatDamage.code)
local cheatCharge = ActionService.handle(p12.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 }, charge = 1.0 } }, 4000.0)
check("Fire charge=1 → INVALID_PAYLOAD", cheatCharge.ok == false and cheatCharge.code == Constants.Errors.InvalidPayload, cheatCharge.code)
local cheatHit = ActionService.handle(p12.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 }, hitPlayer = 1101 } }, 4000.0)
check("Fire hitPlayer → INVALID_PAYLOAD", cheatHit.ok == false and cheatHit.code == Constants.Errors.InvalidPayload, cheatHit.code)
local cheatEnergy = ActionService.handle(p12.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 }, energy = 100 } }, 4000.0)
check("Fire energy=100 → INVALID_PAYLOAD", cheatEnergy.ok == false and cheatEnergy.code == Constants.Errors.InvalidPayload, cheatEnergy.code)
checkEq("조작 4회 뒤 에너지 100 유지", EnergyService.getCurrent(p12.player), 100)
check("조작 4회 뒤 shotsFired 0", ScoreService.getStats(p12.player).shotsFired == 0)

local validShot = ActionService.handle(p12.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 } } }, 4000.1)
check("정상 Fire payload → 승인 · 미타격(대상 없음)", validShot.ok == true and validShot.code == Constants.Errors.Ok and validShot.hit == false and validShot.damage == 0, tostring(validShot.code))
checkEq("정상 발사 후 에너지 95", EnergyService.getCurrent(p12.player), 95)
checkApprox("정상 발사 거리 = 사거리 120 (벽 없음)", validShot.distance or -1, 120, 1e-6)

local badWeapon1 = ActionService.handle(p12.player, { action = "SwitchWeapon", payload = { weaponId = "SUPER" } }, 4000.2)
check("없는 무기 SUPER → INVALID_WEAPON", badWeapon1.ok == false and badWeapon1.code == Constants.Errors.InvalidWeapon, badWeapon1.code)
local badWeapon2 = ActionService.handle(p12.player, { action = "SwitchWeapon", payload = { weaponId = 123 } }, 4000.2)
check("무기 id가 숫자 → INVALID_WEAPON", badWeapon2.ok == false and badWeapon2.code == Constants.Errors.InvalidWeapon, badWeapon2.code)
local badWeapon3 = ActionService.handle(p12.player, { action = "SwitchWeapon", payload = { weaponId = "RAPID", damage = 999 } }, 4000.2)
check("SwitchWeapon 조작 payload → INVALID_PAYLOAD", badWeapon3.ok == false and badWeapon3.code == Constants.Errors.InvalidPayload, badWeapon3.code)
local swRapid = ActionService.handle(p12.player, { action = "SwitchWeapon", payload = { weaponId = "RAPID" } }, 4000.3)
check("RAPID 교체 승인", swRapid.ok == true and swRapid.code == Constants.Errors.Accepted and swRapid.weaponId == "RAPID", swRapid.code)
local chargeRapid = ActionService.handle(p12.player, { action = "ChargeStart" }, 4000.35)
check("비충전 무기(RAPID)로 ChargeStart → INVALID_WEAPON", chargeRapid.ok == false and chargeRapid.code == Constants.Errors.InvalidWeapon, chargeRapid.code)
local swCharger = ActionService.handle(p12.player, { action = "SwitchWeapon", payload = { weaponId = "CHARGER" } }, 4000.5)
check("CHARGER 교체 승인", swCharger.ok == true and swCharger.weaponId == "CHARGER", swCharger.code)
local chargeCheat = ActionService.handle(p12.player, { action = "ChargeStart", payload = { chargeStart = 0 } }, 4000.55)
check("ChargeStart payload 조작 → INVALID_PAYLOAD", chargeCheat.ok == false and chargeCheat.code == Constants.Errors.InvalidPayload, chargeCheat.code)
local chargeOk = ActionService.handle(p12.player, { action = "ChargeStart" }, 4000.6)
check("정상 ChargeStart → ACCEPTED · charging true", chargeOk.ok == true and chargeOk.code == Constants.Errors.Accepted and chargeOk.charging == true, chargeOk.code)

-- 토큰 버스트: 새 플레이어가 RAPID로 같은 시각 25회 요청 → 20개 처리(1 승인 + 19 쿨다운), 5개 RATE_LIMITED
local p12b = makeTestPlayer(1105, { position = Vector3.new(0, 3, 0) })
setEnergy(p12b, 100)
check("토큰 버스트용 RAPID 교체(4001)", CombatService.requestSwitchWeapon(p12b.player, "RAPID", 4001.0) == true)
local tOk, tCd, tLimit, tOther = 0, 0, 0, 0
for _ = 1, 25 do
	local res = ActionService.handle(p12b.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 } } }, 4002.0)
	if res.ok == true then
		tOk += 1
	elseif res.code == Constants.Errors.OnCooldown then
		tCd += 1
	elseif res.code == Constants.Errors.RateLimited then
		tLimit += 1
	else
		tOther += 1
	end
end
checkEq("토큰 버스트: 승인 1회", tOk, 1)
checkEq("토큰 버스트: ON_COOLDOWN 19회", tCd, 19)
checkEq("토큰 버스트: RATE_LIMITED 5회", tLimit, 5)
checkEq("토큰 버스트: 예상 밖 응답 0회", tOther, 0)
retire(p12b)

-- 죽은 플레이어
local p12c = makeTestPlayer(1106, { position = Vector3.new(0, 3, 0) })
setEnergy(p12c, 100)
p12c.humanoid.Health = 0
local deadFire = ActionService.handle(p12c.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 } } }, 4003.0)
check("죽은 플레이어 Fire → DEAD", deadFire.ok == false and deadFire.code == Constants.Errors.Dead, deadFire.code)
local deadCharge = ActionService.handle(p12c.player, { action = "ChargeStart" }, 4003.1)
check("죽은 플레이어 ChargeStart → DEAD", deadCharge.ok == false and deadCharge.code == Constants.Errors.Dead, deadCharge.code)
local deadSwitch = ActionService.handle(p12c.player, { action = "SwitchWeapon", payload = { weaponId = "BLASTER" } }, 4003.2)
check("죽은 플레이어 SwitchWeapon → DEAD", deadSwitch.ok == false and deadSwitch.code == Constants.Errors.Dead, deadSwitch.code)
retire(p12c)

-- 캐릭터 없음
local p12d = makeTestPlayer(1107, { noCharacter = true })
local noCharFire = ActionService.handle(p12d.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 } } }, 4004.0)
check("캐릭터 없는 플레이어 Fire → NO_CHARACTER", noCharFire.ok == false and noCharFire.code == Constants.Errors.NoCharacter, noCharFire.code)
local noCharSwitch = ActionService.handle(p12d.player, { action = "SwitchWeapon", payload = { weaponId = "BLASTER" } }, 4004.1)
check("캐릭터 없는 플레이어 SwitchWeapon → NO_CHARACTER", noCharSwitch.ok == false and noCharSwitch.code == Constants.Errors.NoCharacter, noCharSwitch.code)

-- 에너지 부족
local p12e = makeTestPlayer(1108, { position = Vector3.new(0, 3, 0) })
setEnergy(p12e, 4)
local lowFire = ActionService.handle(p12e.player, { action = "Fire", payload = { direction = { X = 0, Y = 0, Z = -1 } } }, 4005.0)
check("에너지 4 < BLASTER 5 → NOT_ENOUGH_ENERGY", lowFire.ok == false and lowFire.code == Constants.Errors.NotEnoughEnergy, lowFire.code)
checkEq("에너지 부족 거부 시 에너지 4 유지", EnergyService.getCurrent(p12e.player), 4)
check("에너지 부족 거부 시 shotsFired 0", ScoreService.getStats(p12e.player).shotsFired == 0)
setEnergy(p12e, 100)
check("CHARGER 교체(4005.5)", CombatService.requestSwitchWeapon(p12e.player, "CHARGER", 4005.5) == true)
setEnergy(p12e, 14)
local lowCharge = ActionService.handle(p12e.player, { action = "ChargeStart" }, 4005.6)
check("에너지 14 < CHARGER 15 → ChargeStart NOT_ENOUGH_ENERGY", lowCharge.ok == false and lowCharge.code == Constants.Errors.NotEnoughEnergy, lowCharge.code)
check("거부 시 충전 상태 아님", CombatService.isCharging(p12e.player) == false)
local overValid, overDamage, overCode = CombatService.validateHit(p12e.player, p12.player, "BLASTER", 5, 4006.0, 999)
check("validateHit 피해 override 상한 초과 → INVALID_PAYLOAD", overValid == false and overDamage == 0 and overCode == Constants.Errors.InvalidPayload, overCode)
retire(p12)
retire(p12e)

-- ────────────────────────────── 13) 플레이어 퇴장 시 상태 정리 ──────────────────────────────

print("[13] 플레이어 퇴장 시 충전·쿨다운·전투 상태 정리 (+ 대시·사망 시 충전 취소)")
local p13 = makeTestPlayer(1109, { position = Vector3.new(0, 3, 0) })
setEnergy(p13, 100)
check("CHARGER 교체(5000)", CombatService.requestSwitchWeapon(p13.player, "CHARGER", 5000.0) == true)
local firstShot = CombatService.requestFire(p13.player, DIR_FORWARD, 5000.0)
check("CHARGER 발사(5000.0) → 쿨다운 시작", firstShot == true and CombatService.getCooldownRemaining(p13.player, 5000.5) > 0.5, CombatService.getCooldownRemaining(p13.player, 5000.5))
check("충전 시작(5001.25)", CombatService.requestChargeStart(p13.player, 5001.25) == true)
check("퇴장 전 충전 중 · 이동 배율 0.8", CombatService.isCharging(p13.player) == true and approx(p13.humanoid.WalkSpeed, 12.8, 1e-9), p13.humanoid.WalkSpeed)
CombatService.remove(p13.player)
check("remove 뒤 충전 상태 없음", CombatService.isCharging(p13.player) == false)
check("remove 뒤 기본 무기로 초기화", CombatService.getWeaponId(p13.player) == "BLASTER")
checkApprox("remove 뒤 쿨다운 0", CombatService.getCooldownRemaining(p13.player, 5001.3), 0, 1e-9)
check("remove 뒤 이동 배율 1 · WalkSpeed 16 원복", MovementService.getMoveSpeedMultiplier(p13.player) == 1 and p13.humanoid.WalkSpeed == 16, p13.humanoid.WalkSpeed)
local remain = CombatService.get(p13.player)
check("remove 뒤 내부 표 제거", remain == nil)
CombatService.ensure(p13.player)
check("재입장(ensure) → 기본 무기 BLASTER · 충전 아님 · 쿨다운 0", CombatService.getWeaponId(p13.player) == "BLASTER" and CombatService.isCharging(p13.player) == false and CombatService.getCooldownRemaining(p13.player, 5002.0) == 0)

-- 대시 중 충전 취소(init.server Heartbeat가 하는 일과 같은 경로)
check("CHARGER 교체(5010)", CombatService.requestSwitchWeapon(p13.player, "CHARGER", 5010.0) == true)
check("충전 시작(5010)", CombatService.requestChargeStart(p13.player, 5010.0) == true)
local dashOk, dashCode = MovementService.requestDash(p13.player, { X = 1, Y = 0, Z = 0 }, 5010.1)
check("대시 시작(5010.1)", dashOk == true and dashCode == Constants.Errors.Accepted, dashCode)
check("대시 중 → 서버 충전 취소", CombatService.cancelCharge(p13.player) == true and CombatService.isCharging(p13.player) == false)
for _ = 1, 4 do
	MovementService.step(0.05)
end
check("대시 종료 후 WalkSpeed 16 (충전 배율 원복)", p13.humanoid.WalkSpeed == 16, p13.humanoid.WalkSpeed)
check("대시 종료 후 이동 배율 1", MovementService.getMoveSpeedMultiplier(p13.player) == 1)
retire(p13)

-- 사망 시 충전 취소
local p13b = makeTestPlayer(1110, { position = Vector3.new(0, 3, 0) })
setEnergy(p13b, 100)
check("CHARGER 교체(5020)", CombatService.requestSwitchWeapon(p13b.player, "CHARGER", 5020.0) == true)
check("충전 시작(5020)", CombatService.requestChargeStart(p13b.player, 5020.0) == true)
p13b.humanoid.Health = 0
check("사망 → 서버 충전 취소 · 이동 배율 원복", CombatService.cancelCharge(p13b.player) == true and CombatService.isCharging(p13b.player) == false and MovementService.getMoveSpeedMultiplier(p13b.player) == 1)
retire(p13b)

-- ScoreService 퇴장 정리(최종 기록 스냅샷)
local p13c = makeTestPlayer(1111, { position = Vector3.new(0, 3, 0) })
local p13d = makeTestPlayer(1112, { position = Vector3.new(0, 3, -10) })
ScoreService.ensure(p13c.player)
ScoreService.recordShotFired(p13c.player)
ScoreService.recordShotFired(p13c.player)
ScoreService.recordHit(p13c.player, 30)
ScoreService.recordKill(p13c.player, p13d.player, "BLASTER", 5030.0)
local removedStats = ScoreService.remove(p13c.player)
check("ScoreService.remove → 최종 기록 반환(kills 1 · score 100 · shotsFired 2 · damageDealt 30)", removedStats ~= nil and removedStats.kills == 1 and removedStats.score == 100 and removedStats.shotsFired == 2 and approx(removedStats.damageDealt, 30, 1e-6))
check("remove 뒤 활성 기록 없음", ScoreService.get(p13c.player) == nil)
local departedSummary = ScoreService.getSummary()
check("퇴장 플레이어 최종 기록이 요약에 남음", departedSummary[1111] ~= nil and departedSummary[1111].score == 100 and departedSummary[1111].kills == 1)
ScoreService.remove(p13d.player)
retire(p13c)
retire(p13d)

-- ────────────────────────────── 결과 ──────────────────────────────

print("────────────────────────────────────────")
print(string.format("결과: %d 통과 / %d 실패 (총 %d)", passed, failed, passed + failed))
if failed > 0 then
	for _, name in failures do
		print("  실패: " .. name)
	end
	error("4단계 무기·전투·점수 로직 테스트 실패: " .. tostring(failed) .. "건")
end
print("ALL PASS")
