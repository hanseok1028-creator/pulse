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
	      에너지 부족(<40)이면 "부족" + 비활성 색.
	  · 기본 Roblox 모바일 TouchGui(썸네일 스틱·점프 버튼)와 겹치지 않도록
	    PlayerScripts의 PlayerModule:GetControls():Disable()로 기본 모바일 컨트롤을 끕니다.
	    (카메라 터치 회전은 Roblox 기본 CameraModule이 그대로 담당합니다. 실패하면 경고만 남기고 계속 진행)
	  · PC 화면(TouchEnabled=false)에서는 조이스틱·터치 버튼을 아예 만들지 않습니다.
	  · Studio의 기기 에뮬레이터에서 TouchEnabled=true이면 모바일 UI가 보입니다.

	4단계에서 추가한 것 (공격 · 무기 교체)
	  · PC: 마우스 왼쪽 버튼(Config.Input.Desktop.Fire = { "MouseButton1" }) — 누르기=발사 시작,
	      BLASTER는 한 번 누를 때 1발 · RAPID는 누르고 있는 동안 쿨다운(0.1초)마다 연속 발사 ·
	      CHARGER는 누르면 ChargeStart, 떼면 Fire(서버가 누른 시간으로 충전을 계산).
	  · PC: 1/2/3 키(Config.Input.Desktop.SwitchWeapon) → SwitchWeapon(BLASTER/RAPID/CHARGER).
	  · 모바일: 대시 버튼 왼쪽(비워 두었던 자리)에 공격 버튼(72px, Config.UI.FireButtonColor),
	      오른쪽 위에 무기 전환 칩 3개(BLASTER/RAPID/CHARGER — 현재 무기 강조).
	  · 공격 방향은 카메라가 보는 3D 방향(단위 벡터)을 보냅니다. 판정·피해는 서버가 계산합니다.

	원칙
	  · 이 모듈은 "무엇을 누르고 있는지"만 읽어 의도(ActionRequest)를 보냅니다.
	    이동 속도·에너지·대시 가능 여부는 서버가 정하고, 클라이언트는 서버가 정한 값을 그대로 씁니다.
	6단계 수정(v0.6.3)에서 추가한 것 (로비 달리기)
	  · 로비(Idle/Waiting/Returning)에서도 달리기(Sprint)가 동작합니다. setCombatEnabled(false)는 그대로 두고(전투 입력 차단),
	    setSprintEnabled(true/false)로 달리기만 따로 켭니다 — 로비 정책에서는 켜짐, 카운트다운·결과에서는 꺼짐.
	  · PC: Shift(누르는 동안) 그대로. 모바일: 작은 달리기 토글 버튼(SprintButton · 한 번 누르면 켜짐/다시 누르면 꺼짐).
	    버튼 자리는 Config.computeSprintButtonRect가 계산합니다(로비 가로: 점프 바로 위 · 로비 세로: 왼쪽 아래 · 매치: 실드 바로 위).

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
local touchVisible = true
-- 6단계 수정(v0.6.1): 로비에서는 이동(조이스틱·점프)만 허용하고 전투 입력(대시·실드·공격·무기 교체)은 끕니다.
local combatEnabled = true
-- 6단계 수정(v0.6.3): 달리기(Sprint)는 전투 입력과 분리했습니다 — 로비 자유 이동에서도 켜집니다.
local sprintEnabled = true
-- 6단계 수정(v0.6.1): 로비에서는 조이스틱·점프를 로비 패널 사이 가운데 아래 여백에 배치합니다.
local lobbyLayout = false
local platform: Platform = "Desktop"
local moveVector: Vector3 = Vector3.zero
local aimDirection: Vector3 = Vector3.zero

local sprintHeld = false
local joystickInput: Vector2 = Vector2.zero
local activeTouch: InputObject? = nil
local wasMoving = false
local lastDashRequestAt = 0
local lastShieldRequestAt = 0
local lastSwitchRequestAt = 0
local lastFireRequestAt = 0

-- 4단계: 공격 · 무기 상태
local currentWeaponId: string = Config.DefaultWeapon
local fireHeld = false
local localCharging = false
local localChargeStartedAt = 0

local dashStatusCooldown = 0

-- 터치 UI 인스턴스
local touchGui: ScreenGui? = nil
local touchScale: UIScale? = nil
local currentTouchScale = 1
local joystickBase: Frame? = nil
local joystickKnob: Frame? = nil
local jumpButton: TextButton? = nil
local sprintButton: TextButton? = nil
local sprintLabel: TextLabel? = nil
local sprintStroke: UIStroke? = nil
local dashButton: TextButton? = nil
local dashOverlay: Frame? = nil
local dashLabel: TextLabel? = nil
local shieldButton: TextButton? = nil
local shieldOverlay: Frame? = nil
local shieldLabel: TextLabel? = nil
local shieldStroke: UIStroke? = nil
-- 4단계: 공격 버튼 · 무기 칩
local fireButton: TextButton? = nil
local fireOverlay: Frame? = nil
local fireLabel: TextLabel? = nil
local weaponChips: { [string]: TextButton } = {}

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
	["1"] = Enum.KeyCode.One,
	["2"] = Enum.KeyCode.Two,
	["3"] = Enum.KeyCode.Three,
}

-- Config.Input.Desktop.SwitchWeapon의 키 이름("1"·"2"·"3") → 같은 순서의 무기(Config.WeaponOrder)
local KEY_TO_WEAPON: { [string]: string } = {}
for index, keyName in Config.Input.Desktop.SwitchWeapon do
	local weaponId = Config.WeaponOrder[index]
	if weaponId ~= nil then
		KEY_TO_WEAPON[keyName] = weaponId
	end
end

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

-- 공격 바인딩(마우스 좌클릭 — UserInputType.MouseButton1)을 검사합니다.
local function matchesFireBinding(input: InputObject): boolean
	for _, keyName in Config.Input.Desktop.Fire do
		if keyName == "MouseButton1" then
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				return true
			end
		else
			local code = KEY_CODES[keyName]
			if code ~= nil and input.KeyCode == code then
				return true
			end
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

-- 4단계: 공격 방향 — 카메라가 보는 3D 방향(단위 벡터). 없으면 캐릭터 정면 → -Z.
local function computeAimDirection(): Vector3
	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		local look = camera.CFrame.LookVector
		if look.Magnitude > 0.01 then
			return look.Unit
		end
	end
	local humanoid = getLocalHumanoid()
	if humanoid ~= nil then
		local character = humanoid.Parent
		if character ~= nil then
			local root = character:FindFirstChild("HumanoidRootPart")
			if root ~= nil and root:IsA("BasePart") then
				local look = (root :: BasePart).CFrame.LookVector
				if look.Magnitude > 0.01 then
					return look.Unit
				end
			end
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

-- 6.3: 모바일 달리기 토글 버튼 표시 갱신 (켜짐 = 시안 강조, 꺼짐 = 다크 글래스)
local function refreshSprintButton(): ()
	local button = sprintButton
	if button == nil then
		return
	end
	local ui = Config.UI
	if sprintHeld then
		button.BackgroundColor3 = Color3.fromHex(ui.LobbySprintActiveColor)
		if sprintLabel ~= nil then
			sprintLabel.TextColor3 = Color3.fromHex(ui.PanelColor)
		end
		if sprintStroke ~= nil then
			sprintStroke.Color = Color3.fromHex(ui.LobbyNeonStrokeSecondaryColor)
			sprintStroke.Transparency = 0.05
		end
	else
		button.BackgroundColor3 = Color3.fromHex(ui.LobbySprintButtonColor)
		if sprintLabel ~= nil then
			sprintLabel.TextColor3 = Color3.fromHex(ui.LobbyRailTextColor)
		end
		if sprintStroke ~= nil then
			sprintStroke.Color = Color3.fromHex(ui.LobbyNeonStrokeColor)
			sprintStroke.Transparency = 0.45
		end
	end
end

-- 6.3: 달리기 요청 — 전투 입력(combatEnabled)과 무관하게 sprintEnabled(로비·매치 진행 중)일 때만 보냅니다.
local function setSprint(active: boolean): ()
	if not enabled or not sprintEnabled then
		return
	end
	if sprintHeld == active then
		return
	end
	sprintHeld = active
	local send = sendAction
	if send ~= nil then
		send(Constants.Actions.Sprint, { sprinting = active })
	end
	refreshSprintButton()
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

-- 4단계: Fire 요청 1회 전송 — 방향은 카메라가 보는 3D 단위 벡터(서버가 판정·피해를 계산)
local function sendFireRequest(): ()
	if not enabled or not combatEnabled then
		return
	end
	local send = sendAction
	if send == nil then
		return
	end
	local direction = computeAimDirection()
	lastFireRequestAt = os.clock()
	aimDirection = direction
	send(Constants.Actions.Fire, {
		direction = { X = direction.X, Y = direction.Y, Z = direction.Z },
	})
end

-- 4단계: 모바일 무기 칩 강조 (현재 장착 무기 = WeaponChipActiveColor)
local function refreshWeaponChips(): ()
	local ui = Config.UI
	for weaponId, chip in weaponChips do
		if weaponId == currentWeaponId then
			chip.BackgroundColor3 = Color3.fromHex(ui.WeaponChipActiveColor)
			chip.TextColor3 = Color3.fromHex(ui.PanelColor)
		else
			chip.BackgroundColor3 = Color3.fromHex(ui.TouchButtonColor)
			chip.TextColor3 = Color3.fromHex(ui.TextColor)
		end
	end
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
		elseif matchesFireBinding(input) then
			InputController.onFirePressed()
		elseif matchesBinding(input, Config.Input.Desktop.SwitchWeapon) then
			-- 4단계: 1/2/3 키 → 같은 순서의 무기(BLASTER/RAPID/CHARGER)로 교체
			for _, keyName in Config.Input.Desktop.SwitchWeapon do
				local code = KEY_CODES[keyName]
				if code ~= nil and input.KeyCode == code then
					local weaponId = KEY_TO_WEAPON[keyName]
					if weaponId ~= nil then
						InputController.requestSwitchWeapon(weaponId)
					end
					break
				end
			end
		end
	end))

	track(UserInputService.InputEnded:Connect(function(input: InputObject, _gameProcessedEvent: boolean)
		if matchesBinding(input, Config.Input.Desktop.Sprint) then
			setSprint(false)
		elseif matchesFireBinding(input) then
			InputController.onFireReleased()
		end
	end))

	-- 창 포커스를 잃으면 Shift·공격 버튼을 누른 채로 나간 것으로 남지 않게 풉니다.
	track(UserInputService.WindowFocusReleased:Connect(function()
		setSprint(false)
		InputController.onFireReleased()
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
	base.Visible = true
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
	knob.Visible = true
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
	jump.Visible = true
	jump.Parent = gui
	makeCorner(jump, buttonSize / 2)
	jumpButton = jump

	-- ── 6.3: 작은 달리기 토글 버튼 (처음 누르면 달리기 켜짐 · 다시 누르면 꺼짐) ──
	local sprintWidth = ui.LobbySprintButtonWidth
	local sprintHeight = ui.LobbySprintButtonHeight
	local sprint = Instance.new("TextButton")
	sprint.Name = "SprintButton"
	sprint.AnchorPoint = Vector2.new(0, 1)
	sprint.Position = UDim2.new(0.5, 118, 1, -(safe + 4 + buttonSize + 8))
	sprint.Size = UDim2.fromOffset(sprintWidth, sprintHeight)
	sprint.BackgroundColor3 = Color3.fromHex(ui.LobbySprintButtonColor)
	sprint.BackgroundTransparency = 0.08
	sprint.BorderSizePixel = 0
	sprint.AutoButtonColor = true
	sprint.Text = ""
	sprint.Visible = sprintEnabled
	sprint.Parent = gui
	makeCorner(sprint, 12)
	sprintStroke = Instance.new("UIStroke")
	sprintStroke.Name = "SprintStroke"
	sprintStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	sprintStroke.Color = Color3.fromHex(ui.LobbyNeonStrokeColor)
	sprintStroke.Thickness = 1.6
	sprintStroke.Transparency = 0.45
	sprintStroke.Parent = sprint
	local sprintText = Instance.new("TextLabel")
	sprintText.Name = "SprintLabel"
	sprintText.Size = UDim2.fromScale(1, 1)
	sprintText.BackgroundTransparency = 1
	sprintText.Font = Enum.Font.GothamBold
	sprintText.TextSize = 14
	sprintText.TextScaled = true
	sprintText.TextColor3 = Color3.fromHex(ui.LobbyRailTextColor)
	sprintText.Text = "달리기"
	sprintText.Parent = sprint
	sprintButton = sprint
	sprintLabel = sprintText
	refreshSprintButton()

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
	dash.Visible = true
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
	label.TextScaled = true
	label.TextColor3 = Color3.fromHex(ui.TextColor)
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
	shield.Visible = true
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
	shieldText.TextScaled = true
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

	-- ── 4단계: 대시 버튼 왼쪽(비워 두었던 자리): 공격 버튼 (+ 오버레이 · 라벨) ──
	local fire = Instance.new("TextButton")
	fire.Name = "FireButton"
	fire.AnchorPoint = Vector2.new(1, 1)
	fire.Position = UDim2.new(1, -(safe + 2 * (buttonSize + gap)), 1, -safe)
	fire.Size = UDim2.fromOffset(buttonSize, buttonSize)
	fire.BackgroundColor3 = Color3.fromHex(ui.FireButtonColor)
	fire.BackgroundTransparency = 0.05
	fire.BorderSizePixel = 0
	fire.AutoButtonColor = true
	fire.Text = ""
	fire.Visible = true
	fire.Parent = gui
	makeCorner(fire, buttonSize / 2)
	fireButton = fire

	local fireOverlayFrame = Instance.new("Frame")
	fireOverlayFrame.Name = "FireCooldownOverlay"
	fireOverlayFrame.Size = UDim2.fromScale(1, 1)
	fireOverlayFrame.BackgroundColor3 = Color3.fromHex(ui.CooldownOverlayColor)
	fireOverlayFrame.BackgroundTransparency = 1
	fireOverlayFrame.BorderSizePixel = 0
	fireOverlayFrame.ZIndex = 1
	fireOverlayFrame.Parent = fire
	makeCorner(fireOverlayFrame, buttonSize / 2)
	fireOverlay = fireOverlayFrame

	local fireText = Instance.new("TextLabel")
	fireText.Name = "FireLabel"
	fireText.Size = UDim2.fromScale(1, 1)
	fireText.BackgroundTransparency = 1
	fireText.Font = Enum.Font.GothamBold
	fireText.TextSize = 17
	fireText.TextScaled = true
	fireText.TextColor3 = Color3.fromHex(ui.TextColor)
	fireText.Text = "공격"
	fireText.ZIndex = 2
	fireText.Parent = fire
	fireLabel = fireText

	-- ── 4단계: 오른쪽 위: 무기 전환 칩 3개 (BLASTER / RAPID / CHARGER) ──
	local chipWidth = ui.WeaponChipWidth
	local chipHeight = ui.WeaponChipHeight
	local chipGap = 6
	local weaponCount = #Config.WeaponOrder
	for index, weaponId in Config.WeaponOrder do
		local chip = Instance.new("TextButton")
		chip.Name = "WeaponChip_" .. weaponId
		chip.AnchorPoint = Vector2.new(1, 0)
		chip.Position = UDim2.new(1, -(safe + (weaponCount - index) * (chipWidth + chipGap)), 0, safe)
		chip.Size = UDim2.fromOffset(chipWidth, chipHeight)
		chip.BackgroundColor3 = Color3.fromHex(ui.TouchButtonColor)
		chip.BackgroundTransparency = 0.1
		chip.BorderSizePixel = 0
		chip.AutoButtonColor = true
		chip.Font = Enum.Font.GothamBold
		chip.TextScaled = true
		chip.TextColor3 = Color3.fromHex(ui.TextColor)
		local spec = Config.getWeapon(weaponId)
		chip.Text = if spec ~= nil then spec.DisplayName else weaponId
		chip.Visible = true
		chip.Parent = gui
		makeCorner(chip, 8)
		weaponChips[weaponId] = chip
	end
	refreshWeaponChips()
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

	-- 6.3: 달리기 토글 — 누를 때마다 달리기 켜짐/꺼짐 (로비에서도 동작)
	local sprint = sprintButton
	if sprint ~= nil then
		track(sprint.InputBegan:Connect(function(input: InputObject)
			if not enabled or not sprintEnabled or not isPressInput(input) then
				return
			end
			setSprint(not sprintHeld)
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

	-- 4단계: 공격 버튼 — 누르면 발사 시작(또는 CHARGER 충전 시작), 떼면 CHARGER 발사
	local fire = fireButton
	if fire ~= nil then
		track(fire.InputBegan:Connect(function(input: InputObject)
			if not enabled or not isPressInput(input) then
				return
			end
			InputController.onFirePressed()
		end))
		track(fire.InputEnded:Connect(function(input: InputObject)
			if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
				return
			end
			InputController.onFireReleased()
		end))
	end

	-- 4단계: 무기 전환 칩 (BLASTER / RAPID / CHARGER)
	for weaponId, chip in weaponChips do
		track(chip.InputBegan:Connect(function(input: InputObject)
			if not enabled or not isPressInput(input) then
				return
			end
			InputController.requestSwitchWeapon(weaponId)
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
	-- 4단계: 조준 방향 갱신 + RAPID 누르고 있는 동안 연속 발사(쿨다운마다 Fire 요청)
	aimDirection = computeAimDirection()
	if combatEnabled and fireHeld and currentWeaponId == "RAPID" then
		local rapidSpec = Config.getWeapon("RAPID")
		if rapidSpec ~= nil then
			local now = os.clock()
			if now - lastFireRequestAt >= rapidSpec.CooldownSeconds * 0.95 then
				sendFireRequest()
			end
		end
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

-- 6단계 수정(v0.6.1): 터치 버튼 배치 — 일반(전투)은 원래 자리, 로비는 화면 하단 중앙.
-- 6.2(v0.6.2): 광장 로비는 전체 화면 3D이므로 로비 루트(760×380) 기준을 없애고,
--   로비에서도 항상 화면 하단 중앙(bottomInset = safe + 4)에 조이스틱·점프 버튼을 둡니다.
--   좌하단 상태 카드 · 우하단 ▶ 게임 시작 버튼 · 왼쪽 아이콘 열 사이의 빈 자리입니다.
local function applyRect(obj: GuiObject, r: any): ()
	obj.AnchorPoint = Vector2.new(r.AnchorX, r.AnchorY)
	obj.Position = UDim2.new(r.ScaleX, r.OffsetX, r.ScaleY, r.OffsetY)
	obj.Size = UDim2.fromOffset(r.Width, r.Height)
end

local function applyTouchLayout(): ()
	local ui = Config.UI
	local safe = ui.SafeAreaPadding
	local base = joystickBase
	local jump = jumpButton
	local sprint = sprintButton
	local camera = Workspace.CurrentCamera
	local viewport = if camera ~= nil then camera.ViewportSize else Vector2.new(1280, 720)
	if lobbyLayout then
		local bottomInset = safe + 4
		if base ~= nil then
			base.AnchorPoint = Vector2.new(0, 1)
			base.Position = UDim2.new(0.5, -6, 1, -bottomInset)
		end
		if jump ~= nil then
			jump.AnchorPoint = Vector2.new(0, 1)
			jump.Position = UDim2.new(0.5, 118, 1, -bottomInset)
		end
	else
		if base ~= nil then
			base.AnchorPoint = Vector2.new(0, 1)
			base.Position = UDim2.new(0, safe + 16, 1, -(safe + 16))
		end
		if jump ~= nil then
			jump.AnchorPoint = Vector2.new(1, 1)
			jump.Position = UDim2.new(1, -safe, 1, -safe)
		end
	end
	-- 6.3: 달리기 토글 버튼은 Config.computeSprintButtonRect 계산값(로비/매치 · 가로/세로)으로 배치합니다.
	if sprint ~= nil then
		local rect = Config.computeSprintButtonRect(viewport.X, viewport.Y, true, currentTouchScale, lobbyLayout)
		applyRect(sprint, rect)
	end
end

local function refreshTouchScale(): ()
	currentTouchScale = computeResponsiveScale()
	local scale = touchScale
	if scale ~= nil then
		scale.Scale = currentTouchScale
	end
	applyTouchLayout()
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
	sprintButton = nil
	sprintLabel = nil
	sprintStroke = nil
	dashButton = nil
	dashOverlay = nil
	dashLabel = nil
	shieldButton = nil
	shieldOverlay = nil
	shieldLabel = nil
	shieldStroke = nil
	fireButton = nil
	fireOverlay = nil
	fireLabel = nil
	weaponChips = {}

	platform = InputController.detectPlatform()
	enabled = true
	touchVisible = true
	combatEnabled = true
	sprintEnabled = true
	lobbyLayout = false
	moveVector = Vector3.zero
	aimDirection = Vector3.zero
	sprintHeld = false
	joystickInput = Vector2.zero
	activeTouch = nil
	wasMoving = false
	lastDashRequestAt = 0
	lastShieldRequestAt = 0
	lastSwitchRequestAt = 0
	lastFireRequestAt = 0
	currentWeaponId = Config.DefaultWeapon
	fireHeld = false
	localCharging = false
	localChargeStartedAt = 0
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
			.. (if platform == "Mobile" then " (가상 조이스틱·점프·대시·실드·공격 버튼, 무기 칩 3개)" else " (WASD·Space 기본, Shift 달리기, Q 대시, E 실드, 좌클릭 공격, 1/2/3 무기)")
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
-- 5단계: 모바일 터치 버튼(조이스틱·점프·대시·실드·공격·무기 칩) 보이기/숨기기 (로비·결과 화면에서는 숨김)
function InputController.setVisible(visible: boolean): ()
	touchVisible = visible
	local gui = touchGui
	if gui ~= nil then
		gui.Enabled = visible
	end
end

function InputController.isVisible(): boolean
	return touchVisible
end

-- 6단계 수정(v0.6.1): 전투 입력(대시·실드·공격·무기 교체·달리기)과 전투 터치 버튼을 한 번에 켜고 끕니다.
--   로비에서는 false → 조이스틱·점프만 보이고 작동합니다. 꺼질 때 진행 중인 충전·연사 상태를 정리합니다.
function InputController.setCombatEnabled(value: boolean): ()
	combatEnabled = value
	local dash = dashButton
	if dash ~= nil then
		dash.Visible = value
	end
	local shield = shieldButton
	if shield ~= nil then
		shield.Visible = value
	end
	local fire = fireButton
	if fire ~= nil then
		fire.Visible = value
	end
	for _, chip in weaponChips do
		chip.Visible = value
	end
	if not value then
		fireHeld = false
		-- 6.3: 달리기(sprintHeld)는 전투 입력과 분리해 건드리지 않습니다(로비에서도 달리기 유지).
		if localCharging then
			localCharging = false
			local send = sendAction
			if send ~= nil then
				send(Constants.Actions.ChargeCancel, nil)
			end
		end
	end
end

function InputController.isCombatEnabled(): boolean
	return combatEnabled
end

-- 6.3: 달리기 입력만 따로 켜고 끕니다(로비 자유 이동 = true · 카운트다운/결과 = false).
--   꺼질 때 달리기 중이었다면 서버에 Sprint(false)를 보내 걷기 속도로 되돌립니다.
function InputController.setSprintEnabled(value: boolean): ()
	sprintEnabled = value == true
	local button = sprintButton
	if button ~= nil then
		button.Visible = sprintEnabled
	end
	if not sprintEnabled then
		if sprintHeld then
			sprintHeld = false
			local send = sendAction
			if enabled and send ~= nil then
				send(Constants.Actions.Sprint, { sprinting = false })
			end
		end
	end
	refreshSprintButton()
end

function InputController.isSprintEnabled(): boolean
	return sprintEnabled
end

-- 6.3: 모바일 달리기 토글 버튼을 직접 누른 것과 같은 효과(테스트·외부 호출용).
function InputController.toggleSprint(): boolean
	if not enabled or not sprintEnabled then
		return false
	end
	setSprint(not sprintHeld)
	return sprintHeld
end

-- 6단계 수정(v0.6.1): 로비 레이아웃 — 조이스틱·점프 버튼을 로비 패널과 겹치지 않는 가운데 아래로 옮깁니다.
function InputController.setLobbyLayout(lobby: boolean): ()
	lobbyLayout = lobby
	applyTouchLayout()
end

function InputController.isLobbyLayout(): boolean
	return lobbyLayout
end

function InputController.setEnabled(value: boolean): ()
	enabled = value
	if not enabled then
		moveVector = Vector3.zero
		aimDirection = Vector3.zero
		resetJoystick()
		sprintHeld = false
		fireHeld = false
		if localCharging then
			localCharging = false
			local send = sendAction
			if send ~= nil then
				send(Constants.Actions.ChargeCancel, nil)
			end
		end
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

-- 2단계: 조준 방향 — 카메라가 보는 3D 방향(4단계부터 매 프레임 갱신 · 공격 방향과 동일)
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

function InputController.getSprintButton(): TextButton?
	return sprintButton
end

function InputController.getJoystickRadius(): number
	return Config.Input.Mobile.JoystickRadius
end

-- 대시 요청을 서버로 보냅니다. (PC Q / 모바일 대시 버튼 공용)
-- 반환: 실제로 요청을 보냈으면 true (짧은 연속 탭은 0.15초 디바운스로 무시)
function InputController.requestDash(): boolean
	if not enabled or not combatEnabled then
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
	if not enabled or not combatEnabled then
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

function InputController.getCurrentWeapon(): string
	return currentWeaponId
end

-- 서버가 확정한 현재 무기를 반영합니다(PlayerStateChanged · SwitchWeapon 응답에서 호출).
function InputController.setWeapon(weaponId: string): ()
	if Config.getWeapon(weaponId) == nil then
		return
	end
	if currentWeaponId ~= weaponId then
		currentWeaponId = weaponId
		if weaponId ~= "CHARGER" then
			localCharging = false
		end
	end
	refreshWeaponChips()
end

-- 4단계: 공격 버튼 누름 (PC 마우스 좌클릭 · 모바일 공격 버튼 공용)
--   BLASTER → 1발 발사 / RAPID → 누르고 있는 동안 연속 발사 시작 / CHARGER → ChargeStart
function InputController.onFirePressed(): ()
	if not enabled or not combatEnabled then
		return
	end
	local send = sendAction
	if send == nil then
		return
	end
	fireHeld = true
	local spec = Config.getWeapon(currentWeaponId)
	if spec == nil then
		return
	end
	if spec.ChargeTimeSeconds > 0 then
		localCharging = true
		localChargeStartedAt = os.clock()
		send(Constants.Actions.ChargeStart, nil)
	else
		localCharging = false
		sendFireRequest()
	end
end

-- 4단계: 공격 버튼 뗌 — CHARGER는 떼는 순간 Fire(실제 충전 비율은 서버가 ChargeStart 시각으로 계산)
function InputController.onFireReleased(): ()
	if not fireHeld and not localCharging then
		return
	end
	fireHeld = false
	if localCharging then
		localCharging = false
		local send = sendAction
		if send ~= nil then
			local spec = Config.getWeapon(currentWeaponId)
			if spec ~= nil and spec.ChargeTimeSeconds > 0 then
				sendFireRequest()
			else
				send(Constants.Actions.ChargeCancel, nil)
			end
		end
	end
end

-- 4단계: 무기 교체 요청 (PC 1/2/3 · 모바일 무기 칩 공용)
function InputController.requestSwitchWeapon(weaponId: string): boolean
	if not enabled or not combatEnabled then
		return false
	end
	local send = sendAction
	if send == nil then
		return false
	end
	if Config.getWeapon(weaponId) == nil then
		return false
	end
	if weaponId == currentWeaponId then
		return false
	end
	local now = os.clock()
	if now - lastSwitchRequestAt < 0.1 then
		return false
	end
	lastSwitchRequestAt = now
	send(Constants.Actions.SwitchWeapon, { weaponId = weaponId })
	return true
end

-- 4단계: 화면 표시용 로컬 충전 비율(0~1). 피해 계산은 서버가 합니다.
function InputController.getLocalChargeRatio(): number
	if not localCharging then
		return 0
	end
	local spec = Config.getWeapon(currentWeaponId)
	if spec == nil or spec.ChargeTimeSeconds <= 0 then
		return 0
	end
	return math.clamp((os.clock() - localChargeStartedAt) / spec.ChargeTimeSeconds, 0, 1)
end

function InputController.isLocalCharging(): boolean
	return localCharging
end

-- 서버가 ChargeStart를 거부했을 때(쿨다운·에너지 부족 등) 로컬 충전 표시를 끕니다.
function InputController.cancelLocalCharge(): ()
	localCharging = false
end

-- 4단계: 공격 버튼(모바일) 상태 표시 — 충전 중 % · 쿨다운 숫자 · 부족 · 공격
function InputController.setAttackStatus(attackState: string, cooldownRemaining: number, energyEnough: boolean, chargeRatio: number): ()
	local button = fireButton
	local overlay = fireOverlay
	local label = fireLabel
	if button == nil or overlay == nil or label == nil then
		return
	end
	local ui = Config.UI
	if attackState == "charging" then
		label.Text = string.format("%d%%", math.floor(math.clamp(chargeRatio, 0, 1) * 100 + 0.5))
		label.TextColor3 = Color3.fromHex(ui.TextColor)
		button.BackgroundColor3 = Color3.fromHex(ui.ChargeGaugeColor)
		overlay.BackgroundTransparency = 1
	elseif attackState == "cooldown" or cooldownRemaining > 0.05 then
		label.Text = string.format("%.1f", math.max(0, cooldownRemaining))
		label.TextColor3 = Color3.fromHex(ui.TextColor)
		button.BackgroundColor3 = Color3.fromHex(ui.TouchButtonDisabledColor)
		overlay.BackgroundTransparency = 0.35
	elseif not energyEnough then
		label.Text = "부족"
		label.TextColor3 = Color3.fromHex(ui.EnergyLowColor)
		button.BackgroundColor3 = Color3.fromHex(ui.TouchButtonDisabledColor)
		overlay.BackgroundTransparency = 0.45
	else
		label.Text = "공격"
		label.TextColor3 = Color3.fromHex(ui.TextColor)
		button.BackgroundColor3 = Color3.fromHex(ui.FireButtonColor)
		overlay.BackgroundTransparency = 1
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
	sprintButton = nil
	sprintLabel = nil
	sprintStroke = nil
	dashButton = nil
	dashOverlay = nil
	dashLabel = nil
	shieldButton = nil
	shieldOverlay = nil
	shieldLabel = nil
	shieldStroke = nil
	fireButton = nil
	fireOverlay = nil
	fireLabel = nil
	weaponChips = {}
	enabled = false
	combatEnabled = true
	sprintEnabled = true
	lobbyLayout = false
	moveVector = Vector3.zero
	aimDirection = Vector3.zero
	joystickInput = Vector2.zero
	activeTouch = nil
	sprintHeld = false
	fireHeld = false
	localCharging = false
end

return InputController
