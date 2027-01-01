--!strict
--[[
	PULSE · HudController (Client / StarterPlayerScripts.PulseClient.HudController)
	────────────────────────────────────────────────────────────────────────
	"단순하고 깔끔한" HUD의 뼈대입니다. 모바일 우선(가로 화면 · 노치 여백 · 큰 글자)으로
	펄스 에너지 바, 현재 무기, 매치/버전 안내 문구를 화면 위에 만듭니다.

	1단계에서 하는 일
	  · PlayerGui 안에 ScreenGui "PulseHud"를 만들고 에너지 바(채움 비율·경고색),
	    무기 이름, 상태 문구를 표시합니다.
	  · setEnergy / setShield / setWeapon / setMatchInfo / setVisible 로 갱신합니다.
	  · 서버가 보낸 에너지·실드 값(init.client.luau)을 받아 화면에 반영합니다.

	1단계에서 하지 않는 일 (2단계)
	  · 터치 버튼(발사·대시·실드·무기 전환), 가상 조이스틱, 점수판·매치 결과 화면
	  · 실제 에너지 소모에 따른 애니메이션·피격 표시·킬 피드

	원칙
	  · HUD는 서버가 알려준 값만 표시합니다. 여기서 에너지나 점수를 계산해 바꾸지 않습니다.
	  · 색·크기·여백 수치는 Config.UI에서 가져옵니다.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)

local HudController = {}

local screenGui: ScreenGui? = nil
local energyBarFill: Frame? = nil
local energyLabel: TextLabel? = nil
local weaponLabel: TextLabel? = nil
local statusLabel: TextLabel? = nil

local energyCurrent = Config.Energy.Max
local energyMax = Config.Energy.Max
local shieldActive = false
local weaponId: string = Config.DefaultWeapon

-- ────────────────────────────────────────────────────────────────
-- 내부 도우미
-- ────────────────────────────────────────────────────────────────

local function addCorner(parent: Instance, radius: number): ()
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function makeTextLabel(name: string, parent: Instance, size: UDim2, position: UDim2, anchor: Vector2, textSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Size = size
	label.Position = position
	label.AnchorPoint = anchor
	label.Font = Enum.Font.GothamBold
	label.TextSize = textSize
	label.TextColor3 = Color3.fromHex(Config.UI.TextColor)
	label.TextStrokeTransparency = 0.6
	label.Text = ""
	label.Parent = parent
	return label
end

local function refreshEnergy(): ()
	local ratio = if energyMax > 0 then math.clamp(energyCurrent / energyMax, 0, 1) else 0

	local fill = energyBarFill
	if fill ~= nil then
		fill.Size = UDim2.fromScale(ratio, 1)
		if ratio < Config.UI.EnergyLowThreshold then
			fill.BackgroundColor3 = Color3.fromHex(Config.UI.EnergyLowColor)
		else
			fill.BackgroundColor3 = Color3.fromHex(Config.UI.EnergyColor)
		end
	end

	local label = energyLabel
	if label ~= nil then
		local suffix = if shieldActive then "  ·  실드 ON" else ""
		label.Text = "펄스 에너지  " .. tostring(math.floor(energyCurrent + 0.5)) .. " / " .. tostring(math.floor(energyMax + 0.5)) .. suffix
	end
end

local function refreshWeapon(): ()
	local label = weaponLabel
	if label == nil then
		return
	end
	local spec = Config.getWeapon(weaponId)
	if spec == nil then
		label.Text = "무기: " .. tostring(weaponId)
	else
		label.Text = "무기: " .. spec.DisplayName .. " (" .. spec.Role .. ")"
	end
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API
-- ────────────────────────────────────────────────────────────────

function HudController.init(): ()
	local player = Players.LocalPlayer
	if player == nil then
		warn("[PulseClient] HudController: LocalPlayer를 찾을 수 없어 HUD를 만들지 않습니다.")
		return
	end
	local playerGuiInstance = player:WaitForChild("PlayerGui")
	if not playerGuiInstance:IsA("PlayerGui") then
		warn("[PulseClient] HudController: PlayerGui를 찾을 수 없어 HUD를 만들지 않습니다.")
		return
	end
	local playerGui = playerGuiInstance :: PlayerGui

	if screenGui ~= nil then
		screenGui:Destroy()
		screenGui = nil
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "PulseHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 10
	gui.Parent = playerGui

	-- 모바일/PC에 맞춘 배율 (UIScale)
	local scale = Instance.new("UIScale")
	local isMobile = UserInputService.TouchEnabled
	scale.Scale = if isMobile then Config.UI.MobileScale else Config.UI.DesktopScale
	scale.Parent = gui

	-- 상단 중앙: 펄스 에너지 바
	local barHolder = Instance.new("Frame")
	barHolder.Name = "EnergyBarHolder"
	barHolder.AnchorPoint = Vector2.new(0.5, 0)
	barHolder.Position = UDim2.new(0.5, 0, 0, Config.UI.SafeAreaPadding)
	barHolder.Size = UDim2.fromOffset(Config.UI.EnergyBarWidth, Config.UI.EnergyBarHeight + 6)
	barHolder.BackgroundTransparency = 1
	barHolder.Parent = gui

	local barBackground = Instance.new("Frame")
	barBackground.Name = "EnergyBarBackground"
	barBackground.Size = UDim2.fromScale(1, 1)
	barBackground.BackgroundColor3 = Color3.fromHex(Config.UI.PanelColor)
	barBackground.BackgroundTransparency = 0.25
	barBackground.BorderSizePixel = 0
	barBackground.Parent = barHolder
	addCorner(barBackground, Config.UI.EnergyBarHeight)

	local fill = Instance.new("Frame")
	fill.Name = "EnergyBarFill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromHex(Config.UI.EnergyColor)
	fill.BorderSizePixel = 0
	fill.Parent = barBackground
	addCorner(fill, Config.UI.EnergyBarHeight)

	-- 에너지 수치 라벨 (바 위에 겹쳐 표시)
	energyLabel = makeTextLabel(
		"EnergyLabel",
		barHolder,
		UDim2.fromScale(1, 1),
		UDim2.fromScale(0, 0),
		Vector2.new(0, 0),
		16
	)
	energyLabel.TextXAlignment = Enum.TextXAlignment.Center

	-- 그 아래: 무기 이름
	local weapon = makeTextLabel(
		"WeaponLabel",
		barHolder,
		UDim2.fromOffset(Config.UI.EnergyBarWidth, 22),
		UDim2.new(0.5, 0, 1, 4),
		Vector2.new(0.5, 0),
		15
	)
	weaponLabel = weapon

	-- 하단 중앙: 상태/매치 안내 문구
	local status = makeTextLabel(
		"StatusLabel",
		gui,
		UDim2.fromOffset(Config.UI.EnergyBarWidth, 22),
		UDim2.new(0.5, 0, 1, -Config.UI.SafeAreaPadding),
		Vector2.new(0.5, 1),
		14
	)
	status.TextColor3 = Color3.fromHex(Config.UI.EnergyColor)
	statusLabel = status

	screenGui = gui
	energyBarFill = fill
	energyCurrent = Config.Energy.Max
	energyMax = Config.Energy.Max
	shieldActive = false
	weaponId = Config.DefaultWeapon
	refreshEnergy()
	refreshWeapon()
	status.Text = "PULSE v" .. Config.Version

	print(
		"[PulseClient] HudController 초기화 — HUD 뼈대 생성 ("
			.. (if isMobile then "모바일" else "PC")
			.. ", 에너지 바 "
			.. tostring(Config.UI.EnergyBarWidth)
			.. "×"
			.. tostring(Config.UI.EnergyBarHeight)
			.. ")"
	)
end

-- 서버가 알려준 에너지 값으로 바를 갱신합니다(범위는 0~max로 잘라 표시).
function HudController.setEnergy(current: number, max: number): ()
	energyMax = math.max(0, max)
	energyCurrent = math.clamp(current, 0, energyMax)
	refreshEnergy()
end

function HudController.setShield(active: boolean): ()
	shieldActive = active
	refreshEnergy()
end

function HudController.setWeapon(newWeaponId: string): ()
	weaponId = newWeaponId
	refreshWeapon()
end

function HudController.setMatchInfo(text: string): ()
	local label = statusLabel
	if label ~= nil then
		label.Text = text
	end
end

function HudController.setVisible(visible: boolean): ()
	local gui = screenGui
	if gui ~= nil then
		gui.Enabled = visible
	end
end

function HudController.isReady(): boolean
	return screenGui ~= nil
end

function HudController.destroy(): ()
	local gui = screenGui
	if gui ~= nil then
		gui:Destroy()
	end
	screenGui = nil
	energyBarFill = nil
	energyLabel = nil
	weaponLabel = nil
	statusLabel = nil
end

return HudController
