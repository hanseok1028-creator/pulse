--!strict
--[[
	PULSE · InputController (Client / StarterPlayerScripts.PulseClient.InputController)
	────────────────────────────────────────────────────────────────────────
	모바일(터치·가상 조이스틱·버튼)과 PC(키보드) 입력을 하나의 인터페이스로 묶는 입력 어댑터입니다.
	모바일(가로 화면)을 우선 설계합니다.

	2단계에서 실제로 연결한 것
	  · PC
	      - WASD 이동 · Space 점프 : Roblox 기본 캐릭터 이동/점프를 그대로 사용합니다(방해하지 않음)
	      - Shift(LeftShift/RightShift) 누르는 동안 : 서버에 Sprint(true) 요청, 떼면 Sprint(false) 요청
	      - Q : 서버에 Dash 요청. 방향은 ①지금 이동 중인 방향(Humanoid.MoveDirection 수평) →
	             ②없으면 카메라가 보는 방향(수평) 순으로 정합니다.
	  · 모바일 (UserInputService.TouchEnabled → Mobile)
	      - 왼쪽 가상 조이스틱(터치 드래그 → 아날로그 이동 벡터 → 카메라 기준 상대 방향으로 Humanoid:Move)
	      - 오른쪽 점프 버튼(누르면 Humanoid.Jump = true)
	      - 오른쪽 대시 버튼(서버에 Dash 요청, 쿨다운 중 남은 초 / 에너지 부족 시 "부족" + 어두운 오버레이)

	3단계에서 추가한 것 (실드)
	  · PC: E 키 → 서버에 Shield 요청(Config.Input.Desktop.Shield = { "E" })
	  · 모바일: 점프 버튼 바로 위에 실드 버튼(72px, Config.UI.ShieldButtonColor) 추가.
	      쿨다운 중에는 남은 초 + 어두운 오버레이, 활성 중에는 강조 테두리(UIStroke) + 남은 유지 시간,
	      에너지 부족(<40)이면 "부족" + 비활성 색. 공격(발사) 버튼 자리(대시 버튼 왼쪽)는 비워 둡니다(4단계).
	  · 기본 Roblox 모바일 TouchGui(썸네일 스틱·점프 버튼)와 겹치지 않도록
	    PlayerScripts의 PlayerModule:GetControls():Disable()로 기본 모바일 컨트롤을 끕니다.
	    (카메라 터치 회전은 Roblox 기본 CameraModule이 그대로 담당합니다. 실패하면 경고만 남기고 계속 진행)
	  · PC 화면(TouchEnabled=false)에서는 조이스틱·터치 버튼을 아예 만들지 않습니다.
	  · Studio의 기기 에뮬레이터에서 TouchEnabled=true이면 모바일 UI가 보입니다.

	원칙
	  · 이 모듈은 "무엇을 누르고 있는지"만 읽어 의도(ActionRequest)를 보냅니다.
	    이동 속도·에너지·대시 가능 여부는 서버가 정하고, 클라이언트는 서버가 정한 값을 그대로 씁니다.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)

local InputController = {}

export type Platform = "Mobile" | "Desktop"
export type SendActionFn = (action: string, payload: { [string]: any }?) -> ()
export type InitOptions = {
	sendAction: SendActionFn?,
}

-- 서버에 ActionRequest를 보내는 함수(init.client가 주입)
local sendAction: SendActionFn? = nil

local enabled = false
local platform: Platform = "Desktop"
local moveVector: Vector3 = Vector3.zero
local aimDirection: Vector3 = Vector3.zero

local sprintHeld = false
local joystickInput: Vector2 = Vector2.zero
local activeTouch: InputObject? = nil
local wasMoving = false
local lastDashRequestAt = 0
local lastShieldRequestAt = 0

local dashStatusCooldown = 0

-- 터치 UI 인스턴스
local touchGui: ScreenGui? = nil
local touchScale: UIScale? = nil
local currentTouchScale = 1
local joystickBase: Frame? = nil
local joystickKnob: Frame? = nil
local jumpButton: TextButton? = nil
local dashButton: TextButton? = nil
local dashOverlay: Frame? = nil
local dashLabel: TextLabel? = nil
local shieldButton: TextButton? = nil
local shieldOverlay: Frame? = nil
local shieldLabel: TextLabel? = nil
local shieldStroke: UIStroke? = nil

local connections: { RBXScriptConnection } = {}

-- PlayerModule은 런타임에만 존재하는 Roblox 내부 모듈이라 정적 분석이 경로를 알 수 없습니다.
-- any로 받아 동적 require합니다(기본 모바일 컨트롤을 끄는 용도).
local requireAny: any = require :: any

-- 액션 이름 → PC 기본 키 목록 (Config.Input.Desktop에서 가져옴)
local desktopBindings: { [string]: { string } } = {
	Jump = Config.Input.Desktop.Jump,
	Sprint = Config.Input.Desktop.Sprint,
	Dash = Config.Input.Desktop.Dash,
	Shield = Config.Input.Desktop.Shield,
	Fire = Config.Input.Desktop.Fire,
	SwitchWeapon = Config.Input.Desktop.SwitchWeapon,
}

-- Config.Input.Desktop에 적힌 키 이름표 → Enum.KeyCode
local KEY_CODES: { [string]: Enum.KeyCode } = {
	LeftShift = Enum.KeyCode.LeftShift,
	RightShift = Enum.KeyCode.RightShift,
	Q = Enum.KeyCode.Q,
	E = Enum.KeyCode.E,
}

-- ────────────────────────────────────────────────────────────────
-- 내부 도우미
-- ────────────────────────────────────────────────────────────────

local function track(connection: RBXScriptConnection): ()
	table.insert(connections, connection)
end

local function disconnectAll(): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	connections = {}
end

local function matchesBinding(input: InputObject, keys: { string }): boolean
	for _, keyName in keys do
		local code = KEY_CODES[keyName]
		if code ~= nil and input.KeyCode == code then
			return true
		end
	end
	return false
end

local function getLocalHumanoid(): Humanoid?
	local player = Players.LocalPlayer
	if player == nil then
		return nil
	end
	local character = player.Character
	if character == nil then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

local function computeResponsiveScale(): number
	local base = if platform == "Mobile" then Config.UI.MobileScale else Config.UI.DesktopScale
	local camera = Workspace.CurrentCamera
	local viewport = if camera ~= nil then camera.ViewportSize else Vector2.new(1280, 720)
	-- 터치 버튼이 64px 아래로 작아지지 않도록 최소 배율을 0.9로 잡습니다.
	local factor = math.clamp(math.min(viewport.X / 800, viewport.Y / 420), 0.9, 1.25)
	return base * factor
end

-- 대시 방향: ①지금 이동 중이면 그 방향(수평) ②아니면 카메라가 보는 방향(수평) ③그것도 없으면 -Z
local function computeDashDirection(): Vector3
	local humanoid = getLocalHumanoid()
	if humanoid ~= nil then
		local move = humanoid.MoveDirection
		local flatMove = Vector3.new(move.X, 0, move.Z)
		if flatMove.Magnitude > 0.1 then
			return flatMove.Unit
		end
	end
	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		local look = camera.CFrame.LookVector
		local flatLook = Vector3.new(look.X, 0, look.Z)
		if flatLook.Magnitude > 0.01 then
			return flatLook.Unit
		end
	end
	return Vector3.new(0, 0, -1)
end

local function makeCorner(parent: Instance, radius: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

-- 키보드 핸들러(아래 connectPCInput)가 먼저 정의되는 동안 참조하므로 미리 선언해 둡니다.
local resetJoystick: () -> ()

local function setSprint(active: boolean): ()
	if sprintHeld == active then
		return
	end
	sprintHeld = active
	local send = sendAction
	if enabled and send ~= nil then
		send(Constants.Actions.Sprint, { sprinting = active })
	end
end

local function doJump(): ()
	if not enabled then
		return
	end
	local humanoid = getLocalHumanoid()
	if humanoid == nil or humanoid.Health <= 0 then
		return
	end
	humanoid.Jump = true
end

-- ────────────────────────────────────────────────────────────────
-- PC 입력
-- ────────────────────────────────────────────────────────────────

local function connectPCInput(): ()
	track(UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessedEvent: boolean)
		if not enabled or gameProcessedEvent then
			return
		end
		if matchesBinding(input, Config.Input.Desktop.Sprint) then
			setSprint(true)
		elseif matchesBinding(input, Config.Input.Desktop.Dash) then
			InputController.requestDash()
		elseif matchesBinding(input, Config.Input.Desktop.Shield) then
			InputController.requestShield()
		end
	end))

	track(UserInputService.InputEnded:Connect(function(input: InputObject, _gameProcessedEvent: boolean)
		if matchesBinding(input, Config.Input.Desktop.Sprint) then
			setSprint(false)
		end
	end))

	-- 창 포커스를 잃으면 Shift를 누른 채로 나간 것으로 남지 않게 풉니다.
	track(UserInputService.WindowFocusReleased:Connect(function()
		setSprint(false)
		if platform == "Mobile" then
			resetJoystick()
		end
	end))
end

-- ────────────────────────────────────────────────────────────────
-- 모바일 터치 UI
-- ────────────────────────────────────────────────────────────────

local function buildTouchControls(): ()
	local player = Players.LocalPlayer
	if player == nil then
		return
	end
	local playerGuiInstance = player:WaitForChild("PlayerGui")
	if not playerGuiInstance:IsA("PlayerGui") then
		return
	end
	local playerGui = playerGuiInstance :: PlayerGui

	local gui = Instance.new("ScreenGui")
	gui.Name = "PulseTouchControls"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 20
	gui.Parent = playerGui

	local uiScale = Instance.new("UIScale")
	uiScale.Parent = gui
	touchGui = gui
	touchScale = uiScale

	local ui = Config.UI
	local safe = ui.SafeAreaPadding
	local buttonSize = ui.TouchButtonSize
	local gap = ui.TouchButtonGap

	-- ── 왼쪽: 가상 조이스틱 ──
	local baseDiameter = ui.JoystickRadius * 2
	local base = Instance.new("Frame")
	base.Name = "JoystickBase"
	base.AnchorPoint = Vector2.new(0, 1)
	base.Position = UDim2.new(0, safe + 16, 1, -(safe + 16))
	base.Size = UDim2.fromOffset(baseDiameter, baseDiameter)
	base.BackgroundColor3 = Color3.fromHex(ui.PanelColor)
	base.BackgroundTransparency = 0.5
	base.BorderSizePixel = 0
	base.Active = true
	base.Parent = gui
	makeCorner(base, baseDiameter)

	local knobSize = ui.JoystickKnobSize
	local knob = Instance.new("Frame")
	knob.Name = "JoystickKnob"
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.fromScale(0.5, 0.5)
	knob.Size = UDim2.fromOffset(knobSize, knobSize)
	knob.BackgroundColor3 = Color3.fromHex(ui.EnergyColor)
	knob.BackgroundTransparency = 0.15
	knob.BorderSizePixel = 0
	knob.Parent = base
	makeCorner(knob, knobSize / 2)

	joystickBase = base
	joystickKnob = knob

	-- ── 오른쪽 아래: 점프 버튼 ──
	local jump = Instance.new("TextButton")
	jump.Name = "JumpButton"
	jump.AnchorPoint = Vector2.new(1, 1)
	jump.Position = UDim2.new(1, -safe, 1, -safe)
	jump.Size = UDim2.fromOffset(buttonSize, buttonSize)
	jump.BackgroundColor3 = Color3.fromHex(ui.JumpButtonColor)
	jump.BackgroundTransparency = 0.1
	jump.BorderSizePixel = 0
	jump.AutoButtonColor = true
	jump.Font = Enum.Font.GothamBold
	jump.TextSize = 18
	jump.TextColor3 = Color3.fromHex(ui.PanelColor)
	jump.Text = "점프"
	jump.Parent = gui
	makeCorner(jump, buttonSize / 2)
	jumpButton = jump

	-- ── 오른쪽 아래(점프 왼쪽): 대시 버튼 (+ 어두운 오버레이, 쿨다운/부족 숫자) ──
	local dash = Instance.new("TextButton")
	dash.Name = "DashButton"
	dash.AnchorPoint = Vector2.new(1, 1)
	dash.Position = UDim2.new(1, -(safe + buttonSize + gap), 1, -safe)
	dash.Size = UDim2.fromOffset(buttonSize, buttonSize)
	dash.BackgroundColor3 = Color3.fromHex(ui.DashButtonColor)
	dash.BackgroundTransparency = 0.05
	dash.BorderSizePixel = 0
	dash.AutoButtonColor = true
	dash.Text = ""
	dash.Parent = gui
	makeCorner(dash, buttonSize / 2)
	dashButton = dash

	local overlay = Instance.new("Frame")
	overlay.Name = "DashCooldownOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.fromHex(ui.CooldownOverlayColor)
	overlay.BackgroundTransparency = 1
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 1
	overlay.Parent = dash
	makeCorner(overlay, buttonSize / 2)
	dashOverlay = overlay

	local label = Instance.new("TextLabel")
	label.Name = "DashLabel"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 18
	label.TextColor3 = Color3.fromHex(ui.TextColor)
	label.TextScaled = false
	label.Text = "대시"
	label.ZIndex = 2
	label.Parent = dash
	dashLabel = label

	-- ── 점프 바로 위: 실드 버튼 (+ 어두운 오버레이, 쿨다운/부족 숫자, 활성 중 강조 테두리) ──
	-- 공격(발사) 버튼 자리는 대시 버튼 왼쪽(x = 1, -(safe + 2 × (buttonSize + gap)))을 비워 둡니다 — 4단계에서 추가.
	local shield = Instance.new("TextButton")
	shield.Name = "ShieldButton"
	shield.AnchorPoint = Vector2.new(1, 1)
	shield.Position = UDim2.new(1, -safe, 1, -(safe + buttonSize + gap))
	shield.Size = UDim2.fromOffset(buttonSize, buttonSize)
	shield.BackgroundColor3 = Color3.fromHex(ui.ShieldButtonColor)
	shield.BackgroundTransparency = 0.05
	shield.BorderSizePixel = 0
	shield.AutoButtonColor = true
	shield.Text = ""
	shield.Parent = gui
	makeCorner(shield, buttonSize / 2)
	shieldButton = shield

	local shieldOverlayFrame = Instance.new("Frame")
	shieldOverlayFrame.Name = "ShieldCooldownOverlay"
	shieldOverlayFrame.Size = UDim2.fromScale(1, 1)
	shieldOverlayFrame.BackgroundColor3 = Color3.fromHex(ui.CooldownOverlayColor)
	shieldOverlayFrame.BackgroundTransparency = 1
	shieldOverlayFrame.BorderSizePixel = 0
	shieldOverlayFrame.ZIndex = 1
	shieldOverlayFrame.Parent = shield
	makeCorner(shieldOverlayFrame, buttonSize / 2)
	shieldOverlay = shieldOverlayFrame

	local shieldText = Instance.new("TextLabel")
	shieldText.Name = "ShieldLabel"
	shieldText.Size = UDim2.fromScale(1, 1)
	shieldText.BackgroundTransparency = 1
	shieldText.Font = Enum.Font.GothamBold
	shieldText.TextSize = 18
	shieldText.TextColor3 = Color3.fromHex(ui.TextColor)
	shieldText.Text = "실드"
	shieldText.ZIndex = 2
	shieldText.Parent = shield
	shieldLabel = shieldText

	-- 활성 중 강조 테두리(평소에는 두께 0 → 보이지 않음)
	local stroke = Instance.new("UIStroke")
	stroke.Name = "ShieldActiveStroke"
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.fromHex(ui.TextColor)
	stroke.Thickness = 0
	stroke.Transparency = 1
	stroke.Parent = shield
	shieldStroke = stroke
end

local function updateJoystick(touchPosition: Vector3): ()
	local base = joystickBase
	local knob = joystickKnob
	if base == nil or knob == nil then
		return
	end
	local center = base.AbsolutePosition + base.AbsoluteSize / 2
	local radius = math.max(1, base.AbsoluteSize.X / 2)
	local offset = Vector2.new(touchPosition.X - center.X, touchPosition.Y - center.Y)
	local magnitude = offset.Magnitude
	if magnitude > radius then
		offset = offset / magnitude * radius
	end
	local scale = math.max(0.1, currentTouchScale)
	knob.Position = UDim2.new(0.5, offset.X / scale, 0.5, offset.Y / scale)

	local input = Vector2.new(offset.X / radius, -offset.Y / radius)
	if input.Magnitude < 0.12 then
		input = Vector2.zero -- 손떨림 방지(데드존)
	end
	joystickInput = input
end

function resetJoystick(): ()
	activeTouch = nil
	joystickInput = Vector2.zero
	local knob = joystickKnob
	if knob ~= nil then
		knob.Position = UDim2.fromScale(0.5, 0.5)
	end
end

local function isPressInput(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
end

local function connectMobileInput(): ()
	local base = joystickBase
	if base ~= nil then
		track(base.InputBegan:Connect(function(input: InputObject)
			if not enabled or not isPressInput(input) then
				return
			end
			activeTouch = input
			updateJoystick(input.Position)
		end))
	end

	track(UserInputService.TouchMoved:Connect(function(input: InputObject)
		if not enabled or activeTouch == nil or input ~= activeTouch then
			return
		end
		updateJoystick(input.Position)
	end))

	track(UserInputService.TouchEnded:Connect(function(input: InputObject)
		if activeTouch == nil or input ~= activeTouch then
			return
		end
		resetJoystick()
	end))

	-- 앱 포커스를 잃을 때 조이스틱이 붙잡힌 채 남지 않게 위 WindowFocusReleased 핸들러가 resetJoystick을 부릅니다.
	local jump = jumpButton
	if jump ~= nil then
		track(jump.InputBegan:Connect(function(input: InputObject)
			if not enabled or not isPressInput(input) then
				return
			end
			doJump()
		end))
	end

	local dash = dashButton
	if dash ~= nil then
		track(dash.InputBegan:Connect(function(input: InputObject)
			if not enabled or not isPressInput(input) then
				return
			end
			InputController.requestDash()
		end))
	end

	local shield = shieldButton
	if shield ~= nil then
		track(shield.InputBegan:Connect(function(input: InputObject)
			if not enabled or not isPressInput(input) then
				return
			end
			InputController.requestShield()
		end))
	end
end

-- Roblox 기본 모바일 컨트롤(썸네일 스틱·점프 버튼)을 끕니다.
-- 이유: 우리가 만든 조이스틱·점프 버튼과 화면에서 겹치고, 두 입력이 동시에 캐릭터를 움직이면
--       이동이 튀기 때문입니다. 카메라 터치 회전은 기본 CameraModule이 그대로 담당합니다.
local function disableDefaultTouchControls(): ()
	local ok, err = pcall(function()
		local player = Players.LocalPlayer
		if player == nil then
			return
		end
		local playerScripts = player:WaitForChild("PlayerScripts", 5)
		if playerScripts == nil then
			return
		end
		local moduleInstance = playerScripts:WaitForChild("PlayerModule", 5)
		if moduleInstance == nil then
			return
		end
		local playerModule: any = requireAny(moduleInstance)
		local controls: any = playerModule:GetControls()
		controls:Disable()
	end)
	if not ok then
		warn("[PulseClient] 기본 모바일 컨트롤을 끄지 못했습니다 — 커스텀 조이스틱과 겹칠 수 있습니다: " .. tostring(err))
	end
end

-- ────────────────────────────────────────────────────────────────
-- 프레임마다: 모바일은 조이스틱 → Humanoid:Move, PC는 이동 벡터 갱신
-- ────────────────────────────────────────────────────────────────

local function onFrame(_deltaSeconds: number): ()
	if not enabled then
		return
	end
	local humanoid = getLocalHumanoid()
	if platform == "Mobile" then
		if humanoid == nil then
			return
		end
		if joystickInput.Magnitude <= 0 then
			if wasMoving then
				humanoid:Move(Vector3.zero, false)
				wasMoving = false
			end
			moveVector = Vector3.zero
			return
		end

		-- 카메라 기준 상대 방향: 카메라가 보는 수평 방향 = 앞, 그 오른쪽 = 오른쪽
		local flatLook = Vector3.new(0, 0, -1)
		local camera = Workspace.CurrentCamera
		if camera ~= nil then
			local look = camera.CFrame.LookVector
			local horizontal = Vector3.new(look.X, 0, look.Z)
			if horizontal.Magnitude > 0.01 then
				flatLook = horizontal.Unit
			end
		end
		local flatRight = Vector3.new(-flatLook.Z, 0, flatLook.X)
		local worldMove = flatLook * joystickInput.Y + flatRight * joystickInput.X
		if worldMove.Magnitude > 1 then
			worldMove = worldMove.Unit
		end
		humanoid:Move(worldMove, false)
		wasMoving = true
		moveVector = worldMove
	else
		if humanoid ~= nil then
			local md = humanoid.MoveDirection
			moveVector = Vector3.new(md.X, 0, md.Z)
		end
	end
end

local function refreshTouchScale(): ()
	currentTouchScale = computeResponsiveScale()
	local scale = touchScale
	if scale ~= nil then
		scale.Scale = currentTouchScale
	end
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API
-- ────────────────────────────────────────────────────────────────

function InputController.detectPlatform(): Platform
	if UserInputService.TouchEnabled then
		-- 터치가 되는 기기(폰·태블릿, 키보드가 붙은 태블릿 포함)는 모바일 조작을 우선 제공합니다.
		return "Mobile"
	end
	return "Desktop"
end

function InputController.init(options: InitOptions?): ()
	disconnectAll()
	if touchGui ~= nil then
		touchGui:Destroy()
	end
	touchGui = nil
	touchScale = nil
	joystickBase = nil
	joystickKnob = nil
	jumpButton = nil
	dashButton = nil
	dashOverlay = nil
	dashLabel = nil
	shieldButton = nil
	shieldOverlay = nil
	shieldLabel = nil
	shieldStroke = nil

	platform = InputController.detectPlatform()
	enabled = true
	moveVector = Vector3.zero
	aimDirection = Vector3.zero
	sprintHeld = false
	joystickInput = Vector2.zero
	activeTouch = nil
	wasMoving = false
	lastDashRequestAt = 0
	lastShieldRequestAt = 0
	dashStatusCooldown = 0
	sendAction = if options ~= nil then options.sendAction else nil

	if platform == "Mobile" then
		buildTouchControls()
		connectMobileInput()
		disableDefaultTouchControls()
	end
	connectPCInput()
	refreshTouchScale()
	track(RunService.RenderStepped:Connect(onFrame))

	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		track(camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshTouchScale))
	end

	print(
		"[PulseClient] InputController 초기화 — 플랫폼 "
			.. platform
			.. (if platform == "Mobile" then " (가상 조이스틱·점프·대시·실드 버튼 생성)" else " (WASD·Space 기본, Shift 달리기, Q 대시, E 실드)")
			.. ", 1인당 초당 요청 상한 "
			.. tostring(Config.Input.MaxActionsPerSecond)
			.. "회"
	)
end

function InputController.getPlatform(): Platform
	return platform
end

function InputController.isMobile(): boolean
	return platform == "Mobile"
end

function InputController.isEnabled(): boolean
	return enabled
end

function InputController.isSprinting(): boolean
	return sprintHeld
end

-- 입력을 끄면 이동·조준 벡터를 즉시 0으로 되돌립니다(메뉴·매치 종료 시 사용 예정).
function InputController.setEnabled(value: boolean): ()
	enabled = value
	if not enabled then
		moveVector = Vector3.zero
		aimDirection = Vector3.zero
		resetJoystick()
		sprintHeld = false
		local humanoid = getLocalHumanoid()
		if humanoid ~= nil then
			humanoid:Move(Vector3.zero, false)
		end
		wasMoving = false
	end
end

function InputController.getMoveVector(): Vector3
	if not enabled then
		return Vector3.zero
	end
	return moveVector
end

-- 2단계: 조준 방향은 아직 "카메라가 보는 방향(수평)"을 가리킵니다(무기 조준은 3단계).
function InputController.getAimDirection(): Vector3
	if not enabled then
		return Vector3.zero
	end
	return aimDirection
end

-- 액션에 연결된 PC 키 목록을 돌려줍니다(없으면 nil). HUD 키 안내 등에 사용합니다.
function InputController.getBindings(action: string): { string }?
	local keys: { string }? = desktopBindings[action]
	return keys
end

-- 모바일 터치 버튼 크기 등 입력 관련 UI 설정을 돌려줍니다.
function InputController.getTouchButtonSize(): number
	return Config.Input.Mobile.TouchButtonSize
end

function InputController.getJoystickRadius(): number
	return Config.Input.Mobile.JoystickRadius
end

-- 대시 요청을 서버로 보냅니다. (PC Q / 모바일 대시 버튼 공용)
-- 반환: 실제로 요청을 보냈으면 true (짧은 연속 탭은 0.15초 디바운스로 무시)
function InputController.requestDash(): boolean
	if not enabled then
		return false
	end
	local send = sendAction
	if send == nil then
		return false
	end
	local now = os.clock()
	if now - lastDashRequestAt < 0.15 then
		return false
	end
	lastDashRequestAt = now

	local direction = computeDashDirection()
	aimDirection = direction
	send(Constants.Actions.Dash, {
		direction = { X = direction.X, Y = direction.Y, Z = direction.Z },
	})
	return true
end

-- 대시 버튼 표시 갱신: 쿨다운 중이면 남은 초, 에너지가 부족하면 "부족" + 어둡게.
function InputController.setDashStatus(cooldownRemaining: number, energyEnough: boolean): ()
	dashStatusCooldown = cooldownRemaining
	local button = dashButton
	local overlay = dashOverlay
	local label = dashLabel
	if button == nil or overlay == nil or label == nil then
		return
	end

	local ui = Config.UI
	if not energyEnough then
		label.Text = "부족"
		label.TextColor3 = Color3.fromHex(ui.EnergyLowColor)
		button.BackgroundColor3 = Color3.fromHex(ui.TouchButtonDisabledColor)
		overlay.BackgroundTransparency = 0.45
	elseif dashStatusCooldown > 0.05 then
		label.Text = string.format("%.1f", dashStatusCooldown)
		label.TextColor3 = Color3.fromHex(ui.TextColor)
		button.BackgroundColor3 = Color3.fromHex(ui.TouchButtonDisabledColor)
		overlay.BackgroundTransparency = 0.35
	else
		label.Text = "대시"
		label.TextColor3 = Color3.fromHex(ui.TextColor)
		button.BackgroundColor3 = Color3.fromHex(ui.DashButtonColor)
		overlay.BackgroundTransparency = 1
	end
end

-- 3단계: 실드 요청을 서버로 보냅니다. (PC E / 모바일 실드 버튼 공용 · payload 없음)
-- 반환: 실제로 요청을 보냈으면 true (짧은 연속 탭은 0.15초 디바운스로 무시)
function InputController.requestShield(): boolean
	if not enabled then
		return false
	end
	local send = sendAction
	if send == nil then
		return false
	end
	local now = os.clock()
	if now - lastShieldRequestAt < 0.15 then
		return false
	end
	lastShieldRequestAt = now
	send(Constants.Actions.Shield, nil)
	return true
end

-- 3단계: 실드 버튼 표시 갱신.
--   활성 중 → 강조 테두리 + 남은 유지 시간 / 쿨다운 → 남은 초 + 어두운 오버레이 /
--   에너지 부족(<40) → "부족" + 비활성 색 / 그 외 → "실드"
function InputController.setShieldStatus(active: boolean, remaining: number, cooldownRemaining: number, energyEnough: boolean): ()
	local button = shieldButton
	local overlay = shieldOverlay
	local label = shieldLabel
	local stroke = shieldStroke
	if button == nil or overlay == nil or label == nil then
		return
	end

	local ui = Config.UI
	if active then
		label.Text = string.format("%.1f", math.max(0, remaining))
		label.TextColor3 = Color3.fromHex(ui.TextColor)
		button.BackgroundColor3 = Color3.fromHex(ui.ShieldButtonColor)
		overlay.BackgroundTransparency = 1
		if stroke ~= nil then
			stroke.Thickness = 3
			stroke.Transparency = 0.05
		end
	elseif cooldownRemaining > 0.05 then
		label.Text = string.format("%.1f", cooldownRemaining)
		label.TextColor3 = Color3.fromHex(ui.TextColor)
		button.BackgroundColor3 = Color3.fromHex(ui.TouchButtonDisabledColor)
		overlay.BackgroundTransparency = 0.35
		if stroke ~= nil then
			stroke.Thickness = 0
			stroke.Transparency = 1
		end
	elseif not energyEnough then
		label.Text = "부족"
		label.TextColor3 = Color3.fromHex(ui.EnergyLowColor)
		button.BackgroundColor3 = Color3.fromHex(ui.TouchButtonDisabledColor)
		overlay.BackgroundTransparency = 0.45
		if stroke ~= nil then
			stroke.Thickness = 0
			stroke.Transparency = 1
		end
	else
		label.Text = "실드"
		label.TextColor3 = Color3.fromHex(ui.TextColor)
		button.BackgroundColor3 = Color3.fromHex(ui.ShieldButtonColor)
		overlay.BackgroundTransparency = 1
		if stroke ~= nil then
			stroke.Thickness = 0
			stroke.Transparency = 1
		end
	end
end

function InputController.destroy(): ()
	disconnectAll()
	local gui = touchGui
	if gui ~= nil then
		gui:Destroy()
	end
	touchGui = nil
	touchScale = nil
	joystickBase = nil
	joystickKnob = nil
	jumpButton = nil
	dashButton = nil
	dashOverlay = nil
	dashLabel = nil
	shieldButton = nil
	shieldOverlay = nil
	shieldLabel = nil
	shieldStroke = nil
	enabled = false
	moveVector = Vector3.zero
	aimDirection = Vector3.zero
	joystickInput = Vector2.zero
	activeTouch = nil
	sprintHeld = false
end

return InputController
