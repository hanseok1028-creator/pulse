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

	4단계에서 붙인 것 (무기 · 공격 · 충전 · 점수 · 킬 피드 · 알림)
	  · 현재 장착 무기 + 공격 상태(대기/쿨다운 N.N초/충전 중 N%/에너지 부족) 문구.
	  · CHARGER 충전 게이지(충전 중에만 표시 · Config.UI.ChargeGaugeWidth×ChargeGaugeHeight) —
	    퍼센트·단계(1단계/2단계/완충) 표시, 완충 시 ChargeFullColor.
	  · 처치·사망·점수·연속 처치 기록(화면 왼쪽 위) — 서버가 보낸 값만 표시.
	  · 킬 피드(오른쪽 위 3줄, 자동 페이드) · 알림 문구(공격자 "실드에 막힘!" · 방어자 "공격 방어!" · 피격 등)
	  · 히트마커(화면 가운데 "명중" / "처치!" 잠깐 표시).
	  · 모바일에서 글자가 잘리지 않도록 새 라벨은 TextScaled를 사용하고, 길이 변화가 큰 라벨도 TextScaled로 맞춥니다.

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
local chargeGaugeHolder: Frame? = nil
local chargeGaugeFill: Frame? = nil
local chargeGaugeLabel: TextLabel? = nil
local statusLabel: TextLabel? = nil
local scoreLabel: TextLabel? = nil
local matchInfoLabel: TextLabel? = nil
local countdownLabel: TextLabel? = nil
local killFeedLabels: { TextLabel } = {}
local noticeLabel: TextLabel? = nil
local hitMarkerLabel: TextLabel? = nil
local frameConnection: RBXScriptConnection? = nil
local viewportConnection: RBXScriptConnection? = nil

local energyDisplayed = Config.Energy.Max
local energyTarget = Config.Energy.Max
local energyMax = Config.Energy.Max
local lastEnergyRounded = -1
local lastEnergyMaxRounded = -1
local lastEnergyColorHex = ""
local lastEnergyRatio = -1
local lastEnergyShieldSuffix = false
local energyChargingGlow = false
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

-- 4단계: 무기·공격 상태·충전 게이지·점수·킬 피드·알림·히트마커
local attackStateText = "ready"
local attackCooldownSeconds = 0
local chargeGaugeActive = false
local chargeGaugeRatio = 0
local chargeGaugeStage = 0
local scoreKills = 0
local scoreDeaths = 0
local scoreStreak = 0
local scoreMaxStreak = 0

type KillFeedLine = {
	text: string,
	colorHex: string,
	expiresAt: number,
}
local killFeedEntries: { KillFeedLine } = {}
local noticeExpiresAt = 0
local hitMarkerExpiresAt = 0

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

local function refreshEnergy(force: boolean?): ()
	local ratio = if energyMax > 0 then math.clamp(energyDisplayed / energyMax, 0, 1) else 0
	local rounded = math.floor(energyDisplayed + 0.5)
	local maxRounded = math.floor(energyMax + 0.5)
	local lowRatio = Config.UI.EnergyLowThreshold
	local colorHex = if ratio < lowRatio then Config.UI.EnergyLowColor else Config.UI.EnergyColor
	local unchanged = not force
		and rounded == lastEnergyRounded
		and maxRounded == lastEnergyMaxRounded
		and colorHex == lastEnergyColorHex
		and math.abs(ratio - lastEnergyRatio) < 0.0005
		and shieldActive == lastEnergyShieldSuffix
		and not energyChargingGlow
	if unchanged then
		return
	end
	lastEnergyRounded = rounded
	lastEnergyMaxRounded = maxRounded
	lastEnergyColorHex = colorHex
	lastEnergyRatio = ratio
	lastEnergyShieldSuffix = shieldActive

	local fill = energyBarFill
	if fill ~= nil then
		fill.Size = UDim2.fromScale(ratio, 1)
		fill.BackgroundColor3 = Color3.fromHex(colorHex)
		-- 6단계: 충전 구역에서 충전 중이면 바가 은은하게 맥동합니다.
		if energyChargingGlow then
			fill.BackgroundTransparency = 0.05 + 0.15 * (0.5 + 0.5 * math.sin(os.clock() * 6))
		else
			fill.BackgroundTransparency = 0
		end
	end

	local label = energyLabel
	if label ~= nil then
		local suffix = if shieldActive then "  ·  실드 ON" else ""
		local newText = "펄스 에너지  " .. tostring(rounded) .. " / " .. tostring(maxRounded) .. suffix
		if label.Text ~= newText then
			label.Text = newText
		end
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
	local weaponText = if spec ~= nil then (spec.DisplayName .. " (" .. spec.Role .. ")") else tostring(weaponId)
	local stateText: string
	if attackStateText == "charging" then
		stateText = "충전 중 " .. tostring(math.floor(chargeGaugeRatio * 100 + 0.5)) .. "%"
	elseif attackStateText == "cooldown" then
		stateText = "쿨다운 " .. string.format("%.1f", math.max(0, attackCooldownSeconds)) .. "초"
	elseif attackStateText == "noEnergy" then
		stateText = "에너지 부족"
	else
		stateText = "준비"
	end
	label.Text = "무기: " .. weaponText .. " · " .. stateText
end

local function refreshScore(): ()
	local label = scoreLabel
	if label == nil then
		return
	end
	label.Text = "처치 "
		.. tostring(scoreKills)
		.. " · 사망 "
		.. tostring(scoreDeaths)
		.. " · 연속 "
		.. tostring(scoreStreak)
		.. if scoreMaxStreak > 1 then " (최고 " .. tostring(scoreMaxStreak) .. ")" else ""
end

local function refreshChargeGauge(): ()
	local holder = chargeGaugeHolder
	local fill = chargeGaugeFill
	local text = chargeGaugeLabel
	if holder == nil or fill == nil then
		return
	end
	if not chargeGaugeActive then
		holder.Visible = false
		fill.Size = UDim2.fromScale(0, 1)
		if text ~= nil then
			text.Visible = false
		end
		return
	end
	holder.Visible = true
	if text ~= nil then
		text.Visible = true
	end
	local ratio = math.clamp(chargeGaugeRatio, 0, 1)
	fill.Size = UDim2.fromScale(ratio, 1)
	local full = chargeGaugeStage >= 3
	fill.BackgroundColor3 = Color3.fromHex(if full then Config.UI.ChargeFullColor else Config.UI.ChargeGaugeColor)
	if text ~= nil then
		local stageText: string
		if chargeGaugeStage >= 3 then
			stageText = "완충!"
		elseif chargeGaugeStage == 2 then
			stageText = "2단계"
		elseif chargeGaugeStage == 1 then
			stageText = "1단계"
		else
			stageText = "충전"
		end
		text.Text = "충전 " .. tostring(math.floor(ratio * 100 + 0.5)) .. "% · " .. stageText
		text.TextColor3 = Color3.fromHex(if full then Config.UI.ChargeFullColor else Config.UI.TextColor)
	end
end

local function refreshKillFeed(): ()
	for index, label in killFeedLabels do
		local entry = killFeedEntries[index]
		if entry == nil then
			label.Text = ""
			label.Visible = false
		else
			label.Visible = true
			label.Text = entry.text
			label.TextColor3 = Color3.fromHex(entry.colorHex)
			local remaining = entry.expiresAt - os.clock()
			label.TextTransparency = if remaining >= 0.6 then 0 else math.clamp(1 - remaining / 0.6, 0, 1)
		end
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
	refreshEnergy(energyChargingGlow)

	-- 4단계: 킬 피드 자동 페이드 · 알림·히트마커 만료
	local now = os.clock()
	local killFeedChanged = false
	for index = #killFeedEntries, 1, -1 do
		if now >= killFeedEntries[index].expiresAt then
			table.remove(killFeedEntries, index)
			killFeedChanged = true
		end
	end
	if killFeedChanged or #killFeedLabels > 0 then
		refreshKillFeed()
	end
	if noticeExpiresAt > 0 and now >= noticeExpiresAt then
		noticeExpiresAt = 0
		local notice = noticeLabel
		if notice ~= nil then
			notice.Visible = false
		end
	end
	if hitMarkerExpiresAt > 0 and now >= hitMarkerExpiresAt then
		hitMarkerExpiresAt = 0
		local marker = hitMarkerLabel
		if marker ~= nil then
			marker.Visible = false
		end
	end
	if chargeGaugeActive then
		refreshChargeGauge()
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

	-- 6단계: HUD 중복 생성 방지 — 리스폰·재초기화에도 ScreenGui는 PlayerGui에 항상 1개만 둡니다.
	--   (ScreenGui.ResetOnSpawn = false · LocalScript는 한 번만 실행 · 이미 우리 것이 있으면 그대로 재사용)
	if screenGui ~= nil and screenGui.Parent == playerGui then
		refreshScale()
		return
	end
	local strayGuard = 0
	while strayGuard < 16 do
		strayGuard += 1
		local strayHud = playerGui:FindFirstChild("PulseHud")
		if strayHud == nil or strayHud == screenGui then
			break
		end
		strayHud:Destroy()
	end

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

	-- 4단계: CHARGER 충전 게이지 (충전 중에만 표시) — 실드 게이지 바로 아래
	local chargeGaugeText = makeTextLabel(
		"ChargeGaugeLabel",
		barHolder,
		UDim2.fromOffset(Config.UI.ChargeGaugeWidth, 16),
		UDim2.new(0.5, 0, 1, 12),
		Vector2.new(0.5, 0),
		13
	)
	chargeGaugeText.TextScaled = true
	chargeGaugeText.TextXAlignment = Enum.TextXAlignment.Center
	chargeGaugeText.Visible = false
	chargeGaugeLabel = chargeGaugeText

	local chargeGauge = Instance.new("Frame")
	chargeGauge.Name = "ChargeGaugeBackground"
	chargeGauge.AnchorPoint = Vector2.new(0.5, 0)
	chargeGauge.Position = UDim2.new(0.5, 0, 1, 30)
	chargeGauge.Size = UDim2.fromOffset(Config.UI.ChargeGaugeWidth, Config.UI.ChargeGaugeHeight)
	chargeGauge.BackgroundColor3 = Color3.fromHex(Config.UI.PanelColor)
	chargeGauge.BackgroundTransparency = 0.3
	chargeGauge.BorderSizePixel = 0
	chargeGauge.Visible = false
	chargeGauge.Parent = barHolder
	addCorner(chargeGauge, Config.UI.ChargeGaugeHeight)
	chargeGaugeHolder = chargeGauge

	local chargeGaugeInner = Instance.new("Frame")
	chargeGaugeInner.Name = "ChargeGaugeFill"
	chargeGaugeInner.Size = UDim2.fromScale(0, 1)
	chargeGaugeInner.BackgroundColor3 = Color3.fromHex(Config.UI.ChargeGaugeColor)
	chargeGaugeInner.BorderSizePixel = 0
	chargeGaugeInner.Parent = chargeGauge
	addCorner(chargeGaugeInner, Config.UI.ChargeGaugeHeight)
	chargeGaugeFill = chargeGaugeInner

	-- 그 아래: 무기 이름 → 이동 상태 → 대시 상태 → 실드 상태 → 충전 구역 표시
	local weapon = makeTextLabel(
		"WeaponLabel",
		barHolder,
		UDim2.fromOffset(Config.UI.EnergyBarWidth, 22),
		UDim2.new(0.5, 0, 1, 42),
		Vector2.new(0.5, 0),
		15
	)
	weapon.TextScaled = true
	weaponLabel = weapon

	local movement = makeTextLabel(
		"MovementLabel",
		barHolder,
		UDim2.fromOffset(Config.UI.EnergyBarWidth, 20),
		UDim2.new(0.5, 0, 1, 64),
		Vector2.new(0.5, 0),
		14
	)
	movement.TextColor3 = Color3.fromHex(Config.UI.EnergyColor)
	movement.TextScaled = true
	movementLabel = movement

	local dashStatus = makeTextLabel(
		"DashStatusLabel",
		barHolder,
		UDim2.fromOffset(Config.UI.EnergyBarWidth, 20),
		UDim2.new(0.5, 0, 1, 84),
		Vector2.new(0.5, 0),
		14
	)
	dashStatus.TextScaled = true
	dashStatusLabel = dashStatus

	local shieldStatus = makeTextLabel(
		"ShieldStatusLabel",
		barHolder,
		UDim2.fromOffset(Config.UI.EnergyBarWidth, 20),
		UDim2.new(0.5, 0, 1, 104),
		Vector2.new(0.5, 0),
		14
	)
	shieldStatus.TextScaled = true
	shieldStatusLabel = shieldStatus

	local charge = makeTextLabel(
		"ChargeLabel",
		barHolder,
		UDim2.fromOffset(Config.UI.EnergyBarWidth, 22),
		UDim2.new(0.5, 0, 1, 126),
		Vector2.new(0.5, 0),
		15
	)
	charge.TextColor3 = Color3.fromHex(Config.UI.ChargingColor)
	charge.TextScaled = true
	charge.Visible = false
	chargeLabel = charge

	-- 5단계: 매치 정보 줄 (화면 왼쪽 위 첫 줄 — 모드 · 남은 시간 · 점수/순위)
	local matchInfo = makeTextLabel(
		"MatchInfoLabel",
		gui,
		UDim2.fromOffset(Config.UI.MatchInfoWidth, Config.UI.MatchInfoHeight),
		UDim2.new(0, Config.UI.SafeAreaPadding, 0, Config.UI.SafeAreaPadding),
		Vector2.new(0, 0),
		15
	)
	matchInfo.TextColor3 = Color3.fromHex(Config.UI.EnergyColor)
	matchInfo.TextXAlignment = Enum.TextXAlignment.Left
	matchInfo.TextScaled = true
	matchInfo.Visible = false
	matchInfoLabel = matchInfo

	-- 4단계: 처치·사망·연속 처치 기록 (화면 왼쪽 위 둘째 줄 — 5단계: 매치 정보 줄 아래로)
	local score = makeTextLabel(
		"ScoreLabel",
		gui,
		UDim2.fromOffset(Config.UI.MatchInfoWidth, 22),
		UDim2.new(0, Config.UI.SafeAreaPadding, 0, Config.UI.SafeAreaPadding + Config.UI.MatchInfoHeight + 2),
		Vector2.new(0, 0),
		15
	)
	score.TextColor3 = Color3.fromHex(Config.UI.ScoreColor)
	score.TextXAlignment = Enum.TextXAlignment.Left
	score.TextScaled = true
	scoreLabel = score

	-- 4단계: 킬 피드 (오른쪽 위 — 무기 칩 아래 3줄) · 6단계: 폭을 좁혀 에너지 바와 겹치지 않게
	local killFeedWidth = Config.UI.KillFeedWidth
	local killFeedHolder = Instance.new("Frame")
	killFeedHolder.Name = "KillFeedHolder"
	killFeedHolder.AnchorPoint = Vector2.new(1, 0)
	killFeedHolder.Position = UDim2.new(1, -Config.UI.SafeAreaPadding, 0, Config.UI.SafeAreaPadding + Config.UI.WeaponChipHeight + 10)
	killFeedHolder.Size = UDim2.fromOffset(killFeedWidth, 78)
	killFeedHolder.BackgroundTransparency = 1
	killFeedHolder.Parent = gui
	killFeedLabels = {}
	for index = 1, 3 do
		local line = makeTextLabel(
			"KillFeedLine" .. tostring(index),
			killFeedHolder,
			UDim2.fromOffset(killFeedWidth, 24),
			UDim2.fromOffset(0, (index - 1) * 26),
			Vector2.new(0, 0),
			14
		)
		line.TextColor3 = Color3.fromHex(Config.UI.KillFeedColor)
		line.TextXAlignment = Enum.TextXAlignment.Right
		line.TextScaled = true
		line.TextStrokeTransparency = 0.45
		line.Visible = false
		table.insert(killFeedLabels, line)
	end

	-- 4단계: 알림 문구 (실드 차단·방어·피격 등 — 화면 위쪽 가운데)
	local notice = makeTextLabel(
		"NoticeLabel",
		gui,
		UDim2.fromOffset(Config.UI.NoticeWidth, 28),
		UDim2.new(0.5, 0, 0, Config.UI.SafeAreaPadding + 152),
		Vector2.new(0.5, 0),
		17
	)
	notice.TextScaled = true
	notice.TextXAlignment = Enum.TextXAlignment.Center
	notice.Visible = false
	noticeLabel = notice

	-- 4단계: 히트마커 (화면 가운데 — 잠깐 "명중" / "처치!")
	local hitMarker = makeTextLabel(
		"HitMarkerLabel",
		gui,
		UDim2.fromOffset(140, 36),
		UDim2.new(0.5, 0, 0.42, 0),
		Vector2.new(0.5, 0.5),
		18
	)
	hitMarker.TextScaled = true
	hitMarker.TextXAlignment = Enum.TextXAlignment.Center
	hitMarker.TextColor3 = Color3.fromHex(Config.UI.HitMarkerColor)
	hitMarker.TextStrokeTransparency = 0.2
	hitMarker.Visible = false
	hitMarkerLabel = hitMarker

	-- 5단계: 카운트다운 숫자 (화면 가운데 — Countdown 단계에만 표시)
	local countdown = makeTextLabel(
		"CountdownLabel",
		gui,
		UDim2.fromOffset(420, Config.UI.CountdownTextSize + 24),
		UDim2.new(0.5, 0, 0.42, 0),
		Vector2.new(0.5, 0.5),
		Config.UI.CountdownTextSize
	)
	countdown.TextScaled = true
	countdown.TextXAlignment = Enum.TextXAlignment.Center
	countdown.TextColor3 = Color3.fromHex(Config.UI.EnergyColor)
	countdown.TextStrokeTransparency = 0.15
	countdown.Visible = false
	countdownLabel = countdown

	-- 하단 중앙: 상태/매치 안내 문구 (6단계: 모바일 공격 버튼과 겹치지 않게 폭 축소)
	local status = makeTextLabel(
		"StatusLabel",
		gui,
		UDim2.fromOffset(Config.UI.StatusWidth, 22),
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
	keyHint.Text = "WASD 이동 · Shift 달리기 · Q 대시 · E 실드 · 좌클릭 공격 · 1/2/3 무기 · Space 점프"
	keyHint.TextXAlignment = Enum.TextXAlignment.Left
	keyHint.TextScaled = true
	keyHint.Visible = not UserInputService.TouchEnabled

	screenGui = gui
	energyBarFill = fill
	energyDisplayed = Config.Energy.Max
	energyTarget = Config.Energy.Max
	energyMax = Config.Energy.Max
	lastEnergyRounded = -1
	lastEnergyMaxRounded = -1
	lastEnergyColorHex = ""
	lastEnergyRatio = -1
	lastEnergyShieldSuffix = false
	energyChargingGlow = false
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
	attackStateText = "ready"
	attackCooldownSeconds = 0
	chargeGaugeActive = false
	chargeGaugeRatio = 0
	chargeGaugeStage = 0
	scoreKills = 0
	scoreDeaths = 0
	scoreStreak = 0
	scoreMaxStreak = 0
	killFeedEntries = {}
	noticeExpiresAt = 0
	hitMarkerExpiresAt = 0

	refreshScale()
	refreshEnergy(true)
	refreshWeapon()
	refreshMovement()
	refreshShieldStatus()
	refreshCharge()
	refreshScore()
	refreshChargeGauge()
	refreshKillFeed()
	status.Text = "PULSE v" .. Config.Version .. " · 6단계 GRID · 매치"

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
	local glowNow = zoneLabel ~= nil and isCharging
	if energyChargingGlow ~= glowNow then
		energyChargingGlow = glowNow
		refreshEnergy(true)
	end
	refreshCharge()
end

function HudController.setWeapon(newWeaponId: string): ()
	weaponId = newWeaponId
	refreshWeapon()
end

-- 4단계: 공격 상태 문구 ("ready" | "cooldown" | "charging" | "noEnergy")
function HudController.setAttackStatus(state: string, cooldownRemaining: number, _energyEnough: boolean): ()
	attackStateText = state
	attackCooldownSeconds = math.max(0, cooldownRemaining)
	refreshWeapon()
end

-- 4단계: CHARGER 충전 게이지 (충전 중일 때만 표시 · 비율 0~1 · 단계 0~3)
function HudController.setChargeGauge(charging: boolean, ratio: number, stage: number): ()
	chargeGaugeActive = charging
	chargeGaugeRatio = math.clamp(ratio, 0, 1)
	chargeGaugeStage = stage
	refreshChargeGauge()
	if charging then
		-- 무기 문구의 "충전 중 N%"도 같은 비율로 맞춥니다.
		refreshWeapon()
	end
end

-- 4단계: 처치·사망·점수·연속 처치 기록 (서버 값)
function HudController.setScoreStats(kills: number, deaths: number, _score: number, streak: number, maxStreak: number): ()
	scoreKills = kills
	scoreDeaths = deaths
	scoreStreak = streak
	scoreMaxStreak = maxStreak
	refreshScore()
end

-- 4단계: 킬 피드 한 줄 추가 (최신이 맨 위 · 최대 3줄 · 자동 페이드)
function HudController.addKillFeed(entry: any): ()
	if type(entry) ~= "table" then
		return
	end
	local killerName = if type(entry.killerName) == "string" and #entry.killerName > 0 then entry.killerName else "환경"
	local victimName = if type(entry.victimName) == "string" and #entry.victimName > 0 then entry.victimName else "?"
	local weaponText = ""
	if type(entry.weaponId) == "string" then
		local spec = Config.getWeapon(entry.weaponId)
		weaponText = if spec ~= nil then " · " .. spec.DisplayName else " · " .. entry.weaponId
	end
	local streak = if type(entry.streak) == "number" then entry.streak else 0
	local text = killerName .. " → " .. victimName .. weaponText
	if streak >= 2 then
		text ..= " · 연속 " .. tostring(streak) .. "!"
	end
	table.insert(killFeedEntries, 1, {
		text = text,
		colorHex = Config.UI.KillFeedColor,
		expiresAt = os.clock() + 4.0,
	})
	while #killFeedEntries > 3 do
		table.remove(killFeedEntries)
	end
	refreshKillFeed()
end

-- 4단계: 짧은 알림 문구 (공격자 "실드에 막힘!" · 방어자 "공격 방어!" · 피격 등)
function HudController.showNotice(text: string, colorHex: string, duration: number?): ()
	local label = noticeLabel
	if label == nil then
		return
	end
	label.Text = text
	label.TextColor3 = Color3.fromHex(colorHex)
	label.Visible = true
	noticeExpiresAt = os.clock() + (if duration ~= nil then duration else 1.5)
end

-- 4단계: 히트마커 (공격자 명중 확인 — 처치면 "처치!")
function HudController.showHitMarker(killed: boolean): ()
	local marker = hitMarkerLabel
	if marker == nil then
		return
	end
	marker.Text = if killed then "처치!" else "명중"
	marker.TextColor3 = Color3.fromHex(if killed then Config.UI.KillFeedColor else Config.UI.HitMarkerColor)
	marker.Visible = true
	hitMarkerExpiresAt = os.clock() + (if killed then 0.45 else 0.18)
end

-- 5단계: 매치 정보 줄 (왼쪽 위) — visible=false면 숨김. 예: "개인전 · 02:35 · 점수 3 / 15 · 1위"
function HudController.setMatchStatus(visible: boolean, text: string): ()
	local label = matchInfoLabel
	if label == nil then
		return
	end
	label.Visible = visible
	if visible then
		label.Text = text
	end
end

-- 5단계: 카운트다운 큰 숫자 (nil 또는 빈 문자열이면 숨김)
function HudController.setCountdown(text: string?): ()
	local label = countdownLabel
	if label == nil then
		return
	end
	if text == nil or #text == 0 then
		label.Visible = false
		label.Text = ""
	else
		label.Visible = true
		label.Text = text
	end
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

-- 6단계: 테스트·디버그용 — 현재 HUD ScreenGui (중복 생성 확인)
function HudController.getGui(): ScreenGui?
	return screenGui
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
	chargeGaugeHolder = nil
	chargeGaugeFill = nil
	chargeGaugeLabel = nil
	statusLabel = nil
	scoreLabel = nil
	matchInfoLabel = nil
	countdownLabel = nil
	killFeedLabels = {}
	noticeLabel = nil
	hitMarkerLabel = nil
end

return HudController
