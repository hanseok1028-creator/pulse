--!strict
--[[
	PULSE · CombatService (Server / ServerScriptService.PulseServer.CombatService)
	────────────────────────────────────────────────────────────────────────
	무기 3종(BLASTER · RAPID · CHARGER)과 대시·실드 요청을 "서버에서 검증"하는 뼈대입니다.

	1단계에서 하는 일
	  · 무기 설정(Config.Weapons) 조회, 피해량 조회.
	  · 요청 자격 검사: 매치 진행 중인가 · 살아 있는가 · 에너지가 충분한가.
	  · 통과한 요청은 에너지를 소모하고 "접수(ACCEPTED)" 응답을 돌려줍니다.
	  · 피격 검증 함수(validateHit)의 최소 규칙: 무기 존재 · 서로 다른 사람 · 생존 · 사거리 이내.

	1단계에서 하지 않는 일 (2~3단계)
	  · 투사체 생성·이동, 레이저/히트스캔 판정, 장애물(엄폐물) 가림 검사
	  · 실제 대미지 적용(Humanoid.Health 감소), 사망·부활·점수 처리
	  · 연사 간격(쿨다운)·요청 속도 제한·클라이언트 위치 신뢰 검증

	보안 원칙 (서버 권위)
	  · 클라이언트는 "무엇을 하겠다"는 의도만 보냅니다. 여기서 모든 조건을 다시 계산합니다.
	  · 클라이언트가 보낸 피해량·에너지·명중 여부는 절대 그대로 믿지 않습니다.
	  · 검증 실패는 조용히 거부하지 말고, 항상 정해진 응답 코드(Constants.Errors)로 돌려줍니다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Types = require(ReplicatedStorage.PulseShared.Types)

local EnergyService = require(script.Parent.EnergyService)
local MatchService = require(script.Parent.MatchService)
local MovementService = require(script.Parent.MovementService)

local CombatService = {}

-- ────────────────────────────────────────────────────────────────
-- 내부 도우미
-- ────────────────────────────────────────────────────────────────

local function isAlive(player: Player): boolean
	local character = player.Character
	if character == nil then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or not humanoid:IsA("Humanoid") then
		return false
	end
	return humanoid.Health > 0
end

local function isMatchInProgress(): boolean
	return MatchService.getPhase() == Constants.MatchPhase.InProgress
end

local function rejectIfCannotAct(player: Player): (boolean, string)
	if not isMatchInProgress() then
		return false, Constants.Errors.NotInMatch
	end
	if not isAlive(player) then
		return false, Constants.Errors.Dead
	end
	return true, Constants.Errors.Ok
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API
-- ────────────────────────────────────────────────────────────────

function CombatService.init(): ()
	print(
		"[PulseServer] CombatService 초기화 — 무기 "
			.. tostring(#Config.WeaponOrder)
			.. "종("
			.. table.concat(Config.WeaponOrder, ", ")
			.. "), 발사·명중·피해는 3단계에서 구현합니다(대시는 MovementService가 담당)."
	)
end

-- 무기 설정표를 돌려줍니다(없는 id면 nil).
function CombatService.getWeaponSpec(weaponId: string): Types.WeaponSpec?
	return Config.getWeapon(weaponId)
end

-- 무기 1발의 기본 피해량(없는 id면 nil).
function CombatService.getDamage(weaponId: string): number?
	local spec = Config.getWeapon(weaponId)
	if spec == nil then
		return nil
	end
	return spec.Damage
end

function CombatService.isPlayerAlive(player: Player): boolean
	return isAlive(player)
end

-- 발사 가능 여부만 검사합니다(에너지 소모 없음).
-- 반환: (가능 여부, 응답 코드)
function CombatService.canFire(player: Player, weaponId: string): (boolean, string)
	local spec = Config.getWeapon(weaponId)
	if spec == nil then
		return false, Constants.Errors.InvalidWeapon
	end
	local canAct, actCode = rejectIfCannotAct(player)
	if not canAct then
		return false, actCode
	end
	if not EnergyService.canSpend(player, spec.EnergyCost) then
		return false, Constants.Errors.NotEnoughEnergy
	end
	return true, Constants.Errors.Ok
end

-- 발사 요청 처리 뼈대.
-- 1단계: 자격 검사 → 에너지 소모 → ACCEPTED.
-- 2단계: 여기서 연사 간격 확인 후 ProjectileService에 투사체 생성을 요청합니다.
function CombatService.requestShot(player: Player, weaponId: string): (boolean, string)
	local canFireResult, code = CombatService.canFire(player, weaponId)
	if not canFireResult then
		return false, code
	end
	local spec = Config.getWeapon(weaponId)
	if spec == nil then
		return false, Constants.Errors.InvalidWeapon
	end
	if not EnergyService.spend(player, spec.EnergyCost) then
		return false, Constants.Errors.NotEnoughEnergy
	end
	return true, Constants.Errors.Accepted
end

-- 대시 요청: 2단계부터 실제 구현은 MovementService.requestDash가 담당합니다.
-- (기존 호출부 호환을 위해 이 함수는 MovementService에 그대로 넘깁니다.
--  direction을 주지 않으면 서버가 캐릭터 정면 방향으로 대시합니다.)
-- 반환: (성공 여부, 응답 코드)
function CombatService.requestDash(player: Player, direction: any): (boolean, string)
	local ok, code = MovementService.requestDash(player, direction)
	return ok, code
end

-- 실드 요청 처리 뼈대: 매치 진행 중 + 생존 + 에너지 40 확인 후 활성화.
function CombatService.requestShield(player: Player): (boolean, string)
	local canAct, actCode = rejectIfCannotAct(player)
	if not canAct then
		return false, actCode
	end
	if not EnergyService.canSpend(player, Config.Energy.ShieldCost) then
		return false, Constants.Errors.NotEnoughEnergy
	end
	if EnergyService.isShieldActive(player) then
		return false, Constants.Errors.OnCooldown
	end
	if not EnergyService.activateShield(player) then
		return false, Constants.Errors.OnCooldown
	end
	return true, Constants.Errors.Accepted
end

-- 피격 1건을 서버에서 검증하는 뼈대. 실제 Health 감소는 적용하지 않습니다.
-- 반환: (타당 여부, 적용할 피해량, 응답 코드)
function CombatService.validateHit(attacker: Player, target: Player, weaponId: string, distanceStuds: number): (boolean, number, string)
	local spec = Config.getWeapon(weaponId)
	if spec == nil then
		return false, 0, Constants.Errors.InvalidWeapon
	end
	if attacker.UserId == target.UserId then
		return false, 0, Constants.Errors.InvalidPayload
	end
	if not isAlive(attacker) or not isAlive(target) then
		return false, 0, Constants.Errors.Dead
	end
	if distanceStuds < 0 or distanceStuds ~= distanceStuds or distanceStuds > spec.Range then
		return false, 0, Constants.Errors.InvalidPayload
	end
	-- 2단계 이후: 점수·팀 구분(FriendlyFire)·장애물 가림·실드 여부를 여기서 함께 검사합니다.
	return true, spec.Damage, Constants.Errors.Ok
end

return CombatService
