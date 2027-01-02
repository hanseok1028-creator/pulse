--!strict
--[[
	PULSE · ShieldVisualService (Server / ServerScriptService.PulseServer.ShieldVisualService)
	────────────────────────────────────────────────────────────────────────
	3단계: 실드가 켜져 있는 동안 캐릭터(HumanoidRootPart)에 붙는 "3D 실드 구체"를
	서버에서 직접 만들어 모든 클라이언트에 복제되게 하는 모듈입니다.
	(클라이언트가 각자 그리면 다른 플레이어의 실드가 보이지 않으므로 서버가 소유합니다)

	무엇을 만드나
	  · 반투명 구형 파트 `PulseShieldSphere` (Shape Ball, Material ForceField, CanCollide=false,
	    CanTouch=false, CanQuery=false, Massless=true, CastShadow=false)
	  · 색상: 플레이어의 `Pulse_PulseColor` 속성("플레이어 개인의 PulseColor") —
	    없거나 형식이 틀리면 Config.Appearance.DefaultPulseColor
	  · 크기·투명도: Config.Energy.ShieldVisualDiameter(7 studs) · ShieldVisualTransparency(0.55)
	  · HumanoidRootPart에 WeldConstraint(`PulseShieldWeld`)로 고정 → 캐릭터를 따라다니고,
	    캐릭터가 움직여도 서버가 매 프레임 위치를 갱신할 필요가 없습니다.
	  · 파트 속성 `Pulse_ShieldVisual = true`, 태그 `Pulse_ShieldVisual`

	언제 부르나 (init.server가 EnergyService.setShieldVisualListener로 연결)
	  · attach(player): EnergyService가 실드를 활성화한 직후 (requestShield / activateShield)
	  · detach(player): 실드 만료 · 중간 해제(사망 등) · 부활(resetForRespawn) · 퇴장(remove) ·
	    캐릭터 제거(CharacterRemoving) — EnergyService가 active=false 리스너를 부를 때

	원칙
	  · 모든 파트 생성·제거는 pcall로 감싸 실패해도 게임 값(에너지·실드 판정)에는 영향이 없습니다.
	  · 같은 캐릭터에 구체가 이미 있으면 중복 생성하지 않습니다.
]]--

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)

local ShieldVisualService = {}

local SHIELD_PART_NAME = "PulseShieldSphere"
local SHIELD_RING_NAME = "PulseShieldRing"
local SHIELD_WELD_NAME = "PulseShieldWeld"
local SHIELD_RING_WELD_NAME = "PulseShieldRingWeld"

-- 구체 중심을 HumanoidRootPart에서 위로 살짝 올려 바닥에 덜 파묻히게 합니다(studs).
local SHIELD_VERTICAL_OFFSET = 0.75

local function isHexColor(value: any): boolean
	return type(value) == "string" and string.match(value, "^#%x%x%x%x%x%x$") ~= nil
end

local function findShieldPart(character: Model?): Instance?
	if character == nil then
		return nil
	end
	local direct = character:FindFirstChild(SHIELD_PART_NAME)
	if direct ~= nil then
		return direct
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil then
		return root:FindFirstChild(SHIELD_PART_NAME)
	end
	return nil
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API
-- ────────────────────────────────────────────────────────────────

function ShieldVisualService.init(): ()
	local energy = Config.Energy
	print(
		"[PulseServer] ShieldVisualService 초기화 — 3D 실드 구체(지름 "
			.. tostring(energy.ShieldVisualDiameter)
			.. " studs, 투명도 "
			.. tostring(energy.ShieldVisualTransparency)
			.. ", ForceField + WeldConstraint, 플레이어 PulseColor 반영)"
	)
end

-- 플레이어 개인의 PulseColor 속성(없거나 잘못된 값이면 기본 펄스 색)을 돌려줍니다.
function ShieldVisualService.getPulseColorHex(player: Player): string
	local attribute = player:GetAttribute(Constants.Attributes.PulseColor)
	if isHexColor(attribute) then
		return attribute :: string
	end
	return Config.Appearance.DefaultPulseColor
end

-- 실드 구체를 캐릭터에 부착합니다. 이미 있으면 중복 생성하지 않고 true.
-- 반환: 구체가 캐릭터에 붙어 있으면 true (캐릭터·HumanoidRootPart 없음, 생성 실패 시 false)
function ShieldVisualService.attach(player: Player): boolean
	local character: Model? = player.Character
	if character == nil then
		return false
	end
	local rootInstance = character:FindFirstChild("HumanoidRootPart")
	if rootInstance == nil or not rootInstance:IsA("BasePart") then
		return false
	end
	local rootPart = rootInstance :: BasePart

	if findShieldPart(character) ~= nil then
		return true
	end

	local energy = Config.Energy
	local diameter = energy.ShieldVisualDiameter
	local color = Color3.fromHex(ShieldVisualService.getPulseColorHex(player))

	local ok, err = pcall(function()
		local sphere = Instance.new("Part")
		sphere.Name = SHIELD_PART_NAME
		sphere.Shape = Enum.PartType.Ball
		sphere.Size = Vector3.new(diameter, diameter, diameter)
		sphere.Position = rootPart.Position + Vector3.new(0, SHIELD_VERTICAL_OFFSET, 0)
		sphere.Anchored = false
		sphere.CanCollide = false
		sphere.CanTouch = false
		sphere.CanQuery = false
		sphere.Massless = true
		sphere.CastShadow = false
		sphere.Material = Enum.Material.ForceField
		sphere.Color = color
		sphere.Transparency = energy.ShieldVisualTransparency
		sphere.TopSurface = Enum.SurfaceType.Smooth
		sphere.BottomSurface = Enum.SurfaceType.Smooth
		sphere:SetAttribute(Constants.Attributes.ShieldVisual, true)
		sphere.Parent = character

		-- HumanoidRootPart에 고정 → 캐릭터가 움직이면 구체도 함께 따라다닙니다.
		local weld = Instance.new("WeldConstraint")
		weld.Name = SHIELD_WELD_NAME
		weld.Part0 = rootPart
		weld.Part1 = sphere
		weld.Parent = sphere

		-- 6단계: 구체 테두리 — 허리 높이에 두른 얇은 네온 링(원판). 과하지 않게 1개만 둡니다.
		local ring = Instance.new("Part")
		ring.Name = SHIELD_RING_NAME
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.16, diameter + 0.4, diameter + 0.4)
		ring.Position = rootPart.Position + Vector3.new(0, SHIELD_VERTICAL_OFFSET, 0)
		ring.CFrame = CFrame.Angles(0, 0, math.rad(90)) + ring.Position
		ring.Anchored = false
		ring.CanCollide = false
		ring.CanTouch = false
		ring.CanQuery = false
		ring.Massless = true
		ring.CastShadow = false
		ring.Material = Enum.Material.Neon
		ring.Color = color
		ring.Transparency = 0.3
		ring.TopSurface = Enum.SurfaceType.Smooth
		ring.BottomSurface = Enum.SurfaceType.Smooth
		ring:SetAttribute(Constants.Attributes.ShieldVisual, true)
		ring.Parent = character

		local ringWeld = Instance.new("WeldConstraint")
		ringWeld.Name = SHIELD_RING_WELD_NAME
		ringWeld.Part0 = rootPart
		ringWeld.Part1 = ring
		ringWeld.Parent = ring
	end)
	if not ok then
		warn("[PulseServer] ShieldVisualService: 실드 구체 생성 실패 — " .. tostring(err))
		ShieldVisualService.detach(player)
		return false
	end
	return findShieldPart(character) ~= nil
end

-- 캐릭터에 붙은 실드 구체·링을 확실히 Destroy합니다. 제거했으면 true.
function ShieldVisualService.detach(player: Player): boolean
	local character: Model? = player.Character
	if character == nil then
		return false
	end
	local removed = false
	local function removeNamed(parent: Instance?, name: string): ()
		if parent == nil then
			return
		end
		local found = parent:FindFirstChild(name)
		if found ~= nil then
			found:Destroy()
			removed = true
		end
	end
	for _, name in { SHIELD_PART_NAME, SHIELD_RING_NAME } do
		removeNamed(character, name)
		local root = character:FindFirstChild("HumanoidRootPart")
		if root ~= nil then
			removeNamed(root, name)
		end
	end
	return removed
end

function ShieldVisualService.isAttached(player: Player): boolean
	local character: Model? = player.Character
	if character == nil then
		return false
	end
	return findShieldPart(character) ~= nil
end

-- 테스트·디버그용: 실드 구체 파트 이름 / 링 파트 이름
function ShieldVisualService.getPartName(): string
	return SHIELD_PART_NAME
end

function ShieldVisualService.getRingName(): string
	return SHIELD_RING_NAME
end

return ShieldVisualService
