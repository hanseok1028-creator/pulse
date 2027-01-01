--!strict
--[[
	PULSE · HudController (Client / StarterPlayerScripts.PulseClient.HudController)
	────────────────────────────────────────────────────────────────────────
	"단순하고 깔끔한" HUD입니다. 모바일 우선(가로 화면 · 노치 여백 · 큰 글자)으로
	펄스 에너지 바, 현재 무기, 이동 상태(걷기/달리기/대시/공중), 대시 상태,
	실드 상태(가능/활성 N.N초/쿨다운/부족), 실드 지속시간 게이지,
	충전 구역 안내("충전 중 (A +30/s)"), 매치·버전 안내 문구를 화면 위에 표시합니다.

	2단계에서 붙인 것
	  · 실시간 에너지 바 — 서버가 보낸 에너지 값(energyTarget)을 향해 표시 값을 매 프레임
	    부드럽게 보간(lerp)해서 바 폭·숫자가 천천히 따라갑니다. 0~100 숫자와 바 폭 모두 표시 전용.
	  · 대시 상태 문구 — 쿨다운 남은 초 / 에너지 부족(<25, 필요량 표시) / 가능.
	  · 현재 이동 상태 문구 — 걷기 / 달리기 / 대시 / 공중 (init.client가 서버 상태 + 로컬 Humanoid로 판정).
	  · 화면 크기(ViewportSize)가 바뀌면 UIScale을 다시 계산해 반응형으로 조정합니다.
	  · PC에서는 키 안내(WASD·Shift·Q·E·Space)를 왼쪽 아래에 표시하고, 모바일에서는 숨깁니다.

	3단계에서 붙인 것
	  · 실드 상태 문구 — "실드: 가능" / "실드: 활성 N.N초" / "실드: 쿨다운 N.N초" / "실드: 부족 (필요 40)".
	  · 실드 지속시간 게이지 — 에너지 바 바로 아래 얇은 바(Config.UI.ShieldBarHeight).
	    활성 중에만 보이고 남은 시간 / ShieldDurationSeconds 비율로 줄어듭니다.
	  · 충전 구역 표시 — 구역 안에 있을 때 "충전 중 (A +30/s)" (에너지가 가득 차면 "충전 구역 A · 에너지 가득"),
	    구역 밖에서는 숨김.
	  · 에너지 라벨의 "· 실드 ON" 표시 유지.

	아직 하지 않는 것 (4단계)
	  · 공격(발사)·무기 전환 버튼, 점수판·매치 결과 화면, 피격 표시·킬 피드

	원칙
	  · HUD는 서버가 알려준 값만 표시합니다. 여기서 에너지나 점수를 계산해 바꾸지 않습니다.
	  · 색·크기·여백 수치는 Config.UI에서 가져옵니다.
]]--

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)

local HudController = {}

local screenGui: ScreenGui? = nil
local uiScale: UIScale? = nil
local energyBarFill: Frame? = nil
local energyLabel: TextLabel? = nil
local shieldBarHolder: Frame? = nil
local shieldBarFill: Frame? = nil
local weaponLabel: TextLabel? = nil
local movementLabel: TextLabel? = nil
local dashStatusLabel: TextLabel? = nil
local shieldStatusLabel: TextLabel? = nil
local chargeLabel: TextLabel? = nil
local statusLabel: TextLabel? = nil
local frameConnection: RBXScriptConnection? = nil
local viewportConnection: RBXScriptConnection? = nil

local energyDisplayed = Config.Energy.Max
local energyTarget = Config.Energy.Max
local energyMax = Config.Energy.Max
local shieldActive = false
local weaponId: string = Config.DefaultWeapon
local movementText = "이동: 걷기"
local dashText = "대시: 가능"
local dashColorHex = Config.UI.EnergyColor
local shieldText = "실드: 가능"
local shieldColorHex = Config.UI.ShieldColor
local shieldRemainingSeconds = 0
local chargingZoneLabel: string? = nil
local chargingZoneRegen = 0
local chargingIsActive = false

-- ────────────────────────────────────────────────────────────────
-- 내부 도우미
-- ────────────────────────────────────────────────────────────────

local function addCorner(parent: Instance, radius: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

local function makeTextLabel(
	name: string,
	parent: Instance,
	size: UDim2,
	position: UDim2,
	anchor: Vector2,
	textSize: number
): TextLabel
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

local function computeResponsiveScale(): number
	local base = if UserInputService.TouchEnabled then Config.UI.MobileScale else Config.UI.DesktopScale
	local camera = Workspace.CurrentCamera
	local viewport = if camera ~= nil then camera.ViewportSize else Vector2.new(1280, 720)
	local factor = math.clamp(math.min(viewport.X / 800, viewport.Y / 420), 0.9, 1.25)
	return base * factor
end

local function refreshScale(): ()
	local scale = uiScale
	if scale ~= nil then
		scale.Scale = computeResponsiveScale()
	end
end

local function refreshEnergy(): ()
	local ratio = if energyMax > 0 then math.clamp(energyDisplayed / energyMax, 0, 1) else 0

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
		label.Text = "펄스 에너지  "
			.. tostring(math.floor(energyDisplayed + 0.5))
			.. " / "
			.. tostring(math.floor(energyMax + 0.5))
			.. suffix
	end
end

-- 실드 지속시간 게이지: 활성 중에만 보이고 남은 시간 비율로 줄어듭니다.
local function refreshShieldBar(): ()
	local holder = shieldBarHolder
	local fill = shieldBarFill
	if holder == nil or fill == nil then
		return
	end
	if shieldActive then
		holder.Visible = true
		local duration = Config.Energy.ShieldDurationSeconds
		local ratio = if duration > 0 then math.clamp(shieldRemainingSeconds / duration, 0, 1) else 0
		fill.Size = UDim2.fromScale(ratio, 1)
	else
		holder.Visible = false
		fill.Size = UDim2.fromScale(0, 1)
	end
end

local function refreshShieldStatus(): ()
	local label = shieldStatusLabel
	if label ~= nil then
		label.Text = shieldText
		label.TextColor3 = Color3.fromHex(shieldColorHex)
	end
	refreshShieldBar()
end

local function refreshCharge(): ()
	local label = chargeLabel
	if label == nil then
		return
	end
	local zoneLabel = chargingZoneLabel
	if zoneLabel == nil then
		label.Visible = false
		label.Text = ""
		return
	end
	label.Visible = true
	if chargingIsActive then
		label.Text = "충전 중 (" .. zoneLabel .. " +" .. tostring(chargingZoneRegen) .. "/s)"
		label.TextColor3 = Color3.fromHex(Config.UI.ChargingColor)
	else
		label.Text = "충전 구역 " .. zoneLabel .. " · 에너지 가득"
		label.TextColor3 = Color3.fromHex(Config.UI.TextColor)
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

local function refreshMovement(): ()
	local movement = movementLabel
	if movement ~= nil then
		movement.Text = movementText
	end
	local dash = dashStatusLabel
	if dash ~= nil then
		dash.Text = dashText
		dash.TextColor3 = Color3.fromHex(dashColorHex)
	end
end

local function onFrame(deltaSeconds: number): ()
	if deltaSeconds <= 0 then
		return
	end
	-- 표시 에너지를 목표 값으로 부드럽게 보간 (프레임률과 무관한 지수 감쇠)
	local difference = energyTarget - energyDisplayed
	if math.abs(difference) > 0.03 then
		local alpha = 1 - math.exp(-14 * deltaSeconds)
		energyDisplayed += difference * alpha
	elseif difference ~= 0 then
		energyDisplayed = energyTarget
	end
	refreshEnergy()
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

	if frameConnection ~= nil then
		frameConnection:Disconnect()
		frameConnection = nil
	end
	if viewportConnection ~= nil then
		viewportConnection:Disconnect()
		viewportConnection = nil
	end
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

	-- 모바일/PC + 화면 크기에 맞춘 배율 (UIScale)
	local scale = Instance.new("UIScale")
	scale.Parent = gui
	uiScale = scale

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
	local energyText = makeTextLabel(
		"EnergyLabel",
		barHolder,
		UDim2.fromScale(1, 1),
		UDim2.fromScale(0, 0),
		Vector2.new(0, 0),
		16
	)
	energyText.TextXAlignment = Enum.TextXAlignment.Center
	energyLabel = energyText

	-- 에너지 바 바로 아래: 실드 지속시간 게이지 (활성 중에만 보임)
	local shieldBar = Instance.new("Frame")
	shieldBar.Name = "ShieldTimerBackground"
	shieldBar.AnchorPoint = Vector2.new(0.5, 0)
	shieldBar.Position = UDim2.new(0.5, 0, 1, 2)
	shieldBar.Size = UDim2.fromOffset(Config.UI.EnergyBarWidth, Config.UI.ShieldBarHeight)
	shieldBar.BackgroundColor3 = Color3.fromHex(Config.UI.PanelColor)
	shieldBar.BackgroundTransparency = 0.3
	shieldBar.BorderSizePixel = 0
	shieldBar.Visible = false
	shieldBar.Parent = barHolder
	addCorner(shieldBar, Config.UI.ShieldBarHeight)
	shieldBarHolder = shieldBar

	local shieldFill = Instance.new("Frame")
	shieldFill.Name = "ShieldTimerFill"
	shieldFill.Size = UDim2.fromScale(0, 1)
	shieldFill.BackgroundColor3 = Color3.fromHex(Config.UI.ShieldColor)
	shieldFill.BorderSizePixel = 0
	shieldFill.Parent = shieldBar
	addCorner(shieldFill, Config.UI.ShieldBarHeight)
	shieldBarFill = shieldFill

	-- 그 아래: 무기 이름 → 이동 상태 → 대시 상태 → 실드 상태 → 충전 구역 표시
	local weapon = makeTextLabel(
		"WeaponLabel",
		barHolder,
		UDim2.fromOffset(Config.UI.EnergyBarWidth, 22),
		UDim2.new(0.5, 0, 1, 10),
		Vector2.new(0.5, 0),
		15
	)
	weaponLabel = weapon

	local movement = makeTextLabel(
		"MovementLabel",
		barHolder,
		UDim2.fromOffset(Config.UI.EnergyBarWidth, 20),
		UDim2.new(0.5, 0, 1, 32),
		Vector2.new(0.5, 0),
		14
	)
	movement.TextColor3 = Color3.fromHex(Config.UI.EnergyColor)
	movementLabel = movement

	local dashStatus = makeTextLabel(
		"DashStatusLabel",
		barHolder,
		UDim2.fromOffset(Config.UI.EnergyBarWidth, 20),
		UDim2.new(0.5, 0, 1, 52),
		Vector2.new(0.5, 0),
		14
	)
	dashStatusLabel = dashStatus

	local shieldStatus = makeTextLabel(
		"ShieldStatusLabel",
		barHolder,
		UDim2.fromOffset(Config.UI.EnergyBarWidth, 20),
		UDim2.new(0.5, 0, 1, 72),
		Vector2.new(0.5, 0),
		14
	)
	shieldStatusLabel = shieldStatus

	local charge = makeTextLabel(
		"ChargeLabel",
		barHolder,
		UDim2.fromOffset(Config.UI.EnergyBarWidth, 22),
		UDim2.new(0.5, 0, 1, 94),
		Vector2.new(0.5, 0),
		15
	)
	charge.TextColor3 = Color3.fromHex(Config.UI.ChargingColor)
	charge.Visible = false
	chargeLabel = charge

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

	-- PC 키 안내 (모바일에서는 숨김)
	local keyHint = makeTextLabel(
		"KeyHintLabel",
		gui,
		UDim2.fromOffset(420, 20),
		UDim2.new(0, Config.UI.SafeAreaPadding, 1, -Config.UI.SafeAreaPadding),
		Vector2.new(0, 1),
		13
	)
	keyHint.Text = "WASD 이동 · Shift 달리기 · Q 대시 · E 실드 · Space 점프"
	keyHint.TextXAlignment = Enum.TextXAlignment.Left
	keyHint.Visible = not UserInputService.TouchEnabled

	screenGui = gui
	energyBarFill = fill
	energyDisplayed = Config.Energy.Max
	energyTarget = Config.Energy.Max
	energyMax = Config.Energy.Max
	shieldActive = false
	weaponId = Config.DefaultWeapon
	movementText = "이동: 걷기"
	dashText = "대시: 가능 (Q / 대시 버튼)"
	dashColorHex = Config.UI.EnergyColor
	shieldText = "실드: 가능 (E / 실드 버튼)"
	shieldColorHex = Config.UI.ShieldColor
	shieldRemainingSeconds = 0
	chargingZoneLabel = nil
	chargingZoneRegen = 0
	chargingIsActive = false

	refreshScale()
	refreshEnergy()
	refreshWeapon()
	refreshMovement()
	refreshShieldStatus()
	refreshCharge()
	status.Text = "PULSE v" .. Config.Version .. " · 3단계 에너지·실드·충전 구역"

	-- 화면 크기 변화 시 배율 재계산
	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)
	end
	frameConnection = RunService.RenderStepped:Connect(onFrame)

	print(
		"[PulseClient] HudController 초기화 — HUD 생성 ("
			.. (if UserInputService.TouchEnabled then "모바일" else "PC")
			.. ", 에너지 바 "
			.. tostring(Config.UI.EnergyBarWidth)
			.. "×"
			.. tostring(Config.UI.EnergyBarHeight)
			.. ", 실드 게이지 "
			.. tostring(Config.UI.ShieldBarHeight)
			.. "px, 배율 "
			.. tostring(math.floor(computeResponsiveScale() * 1000) / 1000)
			.. ")"
	)
end

-- 서버가 알려준 에너지 값(목표)으로 바를 갱신합니다(범위는 0~max로 잘라 표시).
-- 실제 표시는 RenderStepped에서 부드럽게 따라갑니다.
function HudController.setEnergy(current: number, max: number): ()
	energyMax = math.max(0, max)
	energyTarget = math.clamp(current, 0, energyMax)
end

-- 실드 활성 여부만 반영합니다(에너지 라벨의 "· 실드 ON" 표시용 · 상세 상태는 setShieldStatus).
function HudController.setShield(active: boolean): ()
	if shieldActive == active then
		return
	end
	shieldActive = active
	refreshEnergy()
	refreshShieldBar()
end

-- 3단계: 실드 상태 문구 + 지속시간 게이지.
--   활성 중 → "실드: 활성 N.N초" + 게이지 / 쿨다운 → "실드: 쿨다운 N.N초" /
--   에너지 부족(<40) → "실드: 부족 (필요 40)" / 그 외 → "실드: 가능 (E / 실드 버튼)"
function HudController.setShieldStatus(active: boolean, remaining: number, cooldownRemaining: number, energyEnough: boolean): ()
	local previousActive = shieldActive
	shieldActive = active
	shieldRemainingSeconds = math.max(0, remaining)

	local text: string
	local colorHex: string
	if active then
		text = "실드: 활성 " .. string.format("%.1f", shieldRemainingSeconds) .. "초"
		colorHex = Config.UI.ShieldColor
	elseif cooldownRemaining > 0.05 then
		text = "실드: 쿨다운 " .. string.format("%.1f", cooldownRemaining) .. "초"
		colorHex = Config.UI.TextColor
	elseif not energyEnough then
		text = "실드: 부족 (필요 " .. tostring(Config.Energy.ShieldCost) .. ")"
		colorHex = Config.UI.EnergyLowColor
	else
		text = "실드: 가능 (E / 실드 버튼)"
		colorHex = Config.UI.ShieldColor
	end
	if shieldText ~= text or shieldColorHex ~= colorHex then
		shieldText = text
		shieldColorHex = colorHex
		local label = shieldStatusLabel
		if label ~= nil then
			label.Text = shieldText
			label.TextColor3 = Color3.fromHex(shieldColorHex)
		end
	end
	if previousActive ~= active then
		refreshEnergy()
	end
	refreshShieldBar()
end

-- 3단계: 충전 구역 표시. zoneLabel이 nil이면 숨김.
--   isCharging = 구역 안이고 에너지가 최대치 미만 → "충전 중 (A +30/s)"
--   에너지가 가득 찼으면 → "충전 구역 A · 에너지 가득"
function HudController.setChargingZone(zoneLabel: string?, zoneRegenPerSecond: number, isCharging: boolean): ()
	if chargingZoneLabel == zoneLabel and chargingZoneRegen == zoneRegenPerSecond and chargingIsActive == isCharging then
		return
	end
	chargingZoneLabel = zoneLabel
	chargingZoneRegen = zoneRegenPerSecond
	chargingIsActive = isCharging
	refreshCharge()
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

-- 현재 이동 상태 문구 (예: "이동: 걷기" / "이동: 달리기" / "이동: 대시" / "이동: 공중")
function HudController.setMovementState(text: string): ()
	if movementText == text then
		return
	end
	movementText = text
	refreshMovement()
end

-- 대시 상태 문구: 쿨다운 남은 초 / 에너지 부족(<25) / 가능
function HudController.setDashStatus(cooldownRemaining: number, energyEnough: boolean): ()
	local text: string
	local colorHex: string
	if not energyEnough then
		text = "대시: 부족 (필요 " .. tostring(Config.Energy.DashCost) .. ")"
		colorHex = Config.UI.EnergyLowColor
	elseif cooldownRemaining > 0.05 then
		text = "대시: 쿨다운 " .. string.format("%.1f", cooldownRemaining) .. "초"
		colorHex = Config.UI.TextColor
	else
		text = "대시: 가능 (Q / 대시 버튼)"
		colorHex = Config.UI.EnergyColor
	end
	if dashText == text and dashColorHex == colorHex then
		return
	end
	dashText = text
	dashColorHex = colorHex
	refreshMovement()
end

function HudController.setVisible(visible: boolean): ()
	local gui = screenGui
	if gui ~= nil then
		gui.Enabled = visible
	end
end

-- 현재 화면에 그려지고 있는(보간 중인) 에너지 값. 테스트·디버그용.
function HudController.getDisplayedEnergy(): number
	return energyDisplayed
end

function HudController.isReady(): boolean
	return screenGui ~= nil
end

function HudController.destroy(): ()
	if frameConnection ~= nil then
		frameConnection:Disconnect()
		frameConnection = nil
	end
	if viewportConnection ~= nil then
		viewportConnection:Disconnect()
		viewportConnection = nil
	end
	local gui = screenGui
	if gui ~= nil then
		gui:Destroy()
	end
	screenGui = nil
	uiScale = nil
	energyBarFill = nil
	energyLabel = nil
	shieldBarHolder = nil
	shieldBarFill = nil
	weaponLabel = nil
	movementLabel = nil
	dashStatusLabel = nil
	shieldStatusLabel = nil
	chargeLabel = nil
	statusLabel = nil
end

return HudController
