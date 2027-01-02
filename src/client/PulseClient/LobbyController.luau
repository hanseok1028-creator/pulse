--!strict
--[[
	PULSE · LobbyController (Client / StarterPlayerScripts.PulseClient.LobbyController)
	────────────────────────────────────────────────────────────────────────
	5단계: 로비 화면(게임 모드 4종 선택 · PLAY · 연습장 입장 · 참여 취소 · 대기 인원 · 카운트다운)을
	그리는 클라이언트 컨트롤러입니다.

	· 화면의 모든 값은 서버가 보낸 매치 스냅샷(MatchStateChanged · GetMatchState)만 표시합니다.
	  클라이언트가 직접 매치 상태를 바꾸지 않고, 버튼을 누르면 LobbyRequest RemoteFunction으로
	  의도(SelectMode · Play · Leave)만 보냅니다. 서버(LobbyService → MatchService)가 검증합니다.
	· 모바일 가로 화면(800×420 논리 크기) 기준으로 패널 760×380 안에 모두 들어가게 배치하고,
	  ViewportSize가 바뀌면 UIScale(0.9~1.25)로 맞춥니다. PC도 같은 레이아웃을 씁니다.
	· 버튼 높이 56px 이상 · 모드 버튼 58px — 손가락으로 누르기 쉬운 크기입니다.
]]--

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Types = require(ReplicatedStorage.PulseShared.Types)

local LobbyController = {}

export type SendLobbyRequestFn = (action: string, payload: { [string]: any }?) -> { [string]: any }
export type InitOptions = {
	sendLobbyRequest: SendLobbyRequestFn?,
}

local sendLobbyRequest: SendLobbyRequestFn? = nil

local screenGui: ScreenGui? = nil
local uiScale: UIScale? = nil
local titleLabel: TextLabel? = nil
local subtitleLabel: TextLabel? = nil
local selectedDescLabel: TextLabel? = nil
local waitingLabel: TextLabel? = nil
local countdownLabel: TextLabel? = nil
local feedbackLabel: TextLabel? = nil
local playButton: TextButton? = nil
local cancelButton: TextButton? = nil
local hintLabel: TextLabel? = nil
local modeButtons: { [string]: TextButton } = {}
local viewportConnection: RBXScriptConnection? = nil

local selectedMode: string = Config.DefaultMode
local localParticipant = false
local visible = false

-- ────────────────────────────────────────────────────────────────
-- 내부 도우미
-- ────────────────────────────────────────────────────────────────

local function addCorner(parent: Instance, radius: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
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

local function makeLabel(
	name: string,
	parent: Instance,
	position: UDim2,
	size: UDim2,
	textSize: number,
	colorHex: string
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Position = position
	label.Size = size
	label.Font = Enum.Font.GothamBold
	label.TextSize = textSize
	label.TextScaled = true
	label.TextColor3 = Color3.fromHex(colorHex)
	label.Text = ""
	label.Parent = parent
	return label
end

local function rangeText(spec: Types.ModeSpec): string
	if spec.MinPlayers == spec.MaxPlayers then
		return tostring(spec.MinPlayers) .. "명"
	end
	return tostring(spec.MinPlayers) .. "~" .. tostring(spec.MaxPlayers) .. "명"
end

local function codeToMessage(code: string): string
	if code == Constants.Errors.MatchFull then
		return "정원이 가득 찼습니다."
	elseif code == Constants.Errors.AlreadyRunning then
		return "경기가 이미 시작되어 참가할 수 없습니다."
	elseif code == Constants.Errors.InvalidMode then
		return "선택할 수 없는 모드입니다."
	elseif code == Constants.Errors.NotInLobby then
		return "지금은 로비에서 할 수 없는 요청입니다."
	elseif code == Constants.Errors.BadPlayerCount then
		return "인원이 맞지 않습니다."
	elseif code == Constants.Errors.InvalidPayload then
		return "요청이 올바르지 않습니다."
	end
	return "요청이 거부되었습니다 (" .. code .. ")"
end

local function setFeedback(text: string): ()
	local label = feedbackLabel
	if label ~= nil then
		label.Text = text
	end
end

local function refreshModeButtons(): ()
	for modeId, button in modeButtons do
		if modeId == selectedMode then
			button.BackgroundColor3 = Color3.fromHex(Config.UI.LobbySelectedColor)
			button.TextColor3 = Color3.fromHex(Config.UI.PanelColor)
		else
			button.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyButtonSecondaryColor)
			button.TextColor3 = Color3.fromHex(Config.UI.TextColor)
		end
	end
	local spec = Config.getMode(selectedMode)
	local desc = selectedDescLabel
	if desc ~= nil then
		if spec ~= nil then
			desc.Text = "선택한 모드: " .. spec.DisplayName .. " — " .. spec.Description
		else
			desc.Text = ""
		end
	end
	if subtitleLabel ~= nil and spec ~= nil then
		if spec.IsPractice then
			subtitleLabel.Text = "연습장 — 혼자 이동·무기·에너지를 자유롭게 연습합니다 (시간·점수 제한 없음)"
		else
			subtitleLabel.Text = "로비 — 모드를 고르고 PLAY를 누르세요 (목표 15점 · 3분 · 처치 1점)"
		end
	end
end

local function refreshButtons(): ()
	local play = playButton
	local cancel = cancelButton
	if play ~= nil then
		play.Text = if localParticipant then "PLAY · 참가 중" else "PLAY"
		if localParticipant then
			play.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyButtonSecondaryColor)
			play.TextColor3 = Color3.fromHex(Config.UI.TextColor)
		else
			play.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyButtonColor)
			play.TextColor3 = Color3.fromHex(Config.UI.PanelColor)
		end
	end
	if cancel ~= nil then
		cancel.Visible = localParticipant
	end
end

local function send(action: string, payload: { [string]: any }?): ()
	local sender = sendLobbyRequest
	if sender == nil then
		return
	end
	local ok, response = pcall(sender, action, payload)
	if not ok or type(response) ~= "table" then
		setFeedback("서버에 요청을 보내지 못했습니다.")
		return
	end
	if response.ok == true then
		setFeedback("")
	else
		setFeedback(codeToMessage(tostring(response.code)))
	end
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API
-- ────────────────────────────────────────────────────────────────

function LobbyController.init(options: InitOptions?): ()
	if viewportConnection ~= nil then
		viewportConnection:Disconnect()
		viewportConnection = nil
	end
	if screenGui ~= nil then
		screenGui:Destroy()
		screenGui = nil
	end
	sendLobbyRequest = if options ~= nil then options.sendLobbyRequest else nil
	modeButtons = {}
	selectedMode = Config.DefaultMode
	localParticipant = false
	visible = false

	local player = Players.LocalPlayer
	if player == nil then
		warn("[PulseClient] LobbyController: LocalPlayer를 찾을 수 없어 로비 UI를 만들지 않습니다.")
		return
	end
	local playerGuiInstance = player:WaitForChild("PlayerGui")
	if not playerGuiInstance:IsA("PlayerGui") then
		warn("[PulseClient] LobbyController: PlayerGui를 찾을 수 없어 로비 UI를 만들지 않습니다.")
		return
	end
	local playerGui = playerGuiInstance :: PlayerGui

	local gui = Instance.new("ScreenGui")
	gui.Name = "PulseLobby"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 30
	gui.Enabled = false
	gui.Parent = playerGui
	screenGui = gui

	local scale = Instance.new("UIScale")
	scale.Parent = gui
	uiScale = scale

	-- 패널 760×380 (모바일 가로 800×420 논리 화면에 여백 20 남기고 들어감)
	local root = Instance.new("Frame")
	root.Name = "LobbyPanel"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromOffset(760, 380)
	root.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyPanelColor)
	root.BackgroundTransparency = 0.12
	root.BorderSizePixel = 0
	root.Parent = gui
	addCorner(root, 18)

	local stroke = Instance.new("UIStroke")
	stroke.Name = "PanelStroke"
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.fromHex(Config.UI.EnergyColor)
	stroke.Thickness = 1.5
	stroke.Transparency = 0.45
	stroke.Parent = root

	titleLabel = makeLabel("TitleLabel", root, UDim2.fromOffset(14, 10), UDim2.fromOffset(220, 30), 26, Config.UI.EnergyColor)
	titleLabel.Text = "PULSE"
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left

	subtitleLabel = makeLabel("SubtitleLabel", root, UDim2.fromOffset(14, 42), UDim2.fromOffset(732, 18), 13, Config.UI.TextColor)
	subtitleLabel.TextXAlignment = Enum.TextXAlignment.Left
	subtitleLabel.Text = "로비 — 모드를 고르고 PLAY를 누르세요"

	-- 모드 4종 버튼 2×2 (각 361×58)
	local buttonWidth = 361
	local buttonHeight = 58
	local gap = 10
	for index, modeId in Config.ModeOrder do
		local spec = Config.getMode(modeId)
		if spec ~= nil then
			local column = (index - 1) % 2
			local row = math.floor((index - 1) / 2)
			local button = Instance.new("TextButton")
			button.Name = "ModeButton_" .. modeId
			button.Position = UDim2.fromOffset(14 + column * (buttonWidth + gap), 68 + row * (buttonHeight + 8))
			button.Size = UDim2.fromOffset(buttonWidth, buttonHeight)
			button.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyButtonSecondaryColor)
			button.BackgroundTransparency = 0.05
			button.BorderSizePixel = 0
			button.AutoButtonColor = true
			button.Font = Enum.Font.GothamBold
			button.TextSize = 20
			button.TextScaled = true
			button.TextColor3 = Color3.fromHex(Config.UI.TextColor)
			button.Text = spec.DisplayName .. "  ·  " .. rangeText(spec)
			button.Parent = root
			addCorner(button, 12)
			button.Activated:Connect(function()
				send(Constants.LobbyActions.SelectMode, { modeId = modeId })
			end)
			modeButtons[modeId] = button
		end
	end

	selectedDescLabel = makeLabel("SelectedDescLabel", root, UDim2.fromOffset(14, 200), UDim2.fromOffset(732, 18), 13, Config.UI.TextColor)
	selectedDescLabel.TextXAlignment = Enum.TextXAlignment.Left

	waitingLabel = makeLabel("WaitingLabel", root, UDim2.fromOffset(14, 222), UDim2.fromOffset(360, 20), 15, Config.UI.TextColor)
	waitingLabel.TextXAlignment = Enum.TextXAlignment.Left
	waitingLabel.Text = "대기 중: 0명"

	countdownLabel = makeLabel("CountdownLabel", root, UDim2.fromOffset(386, 222), UDim2.fromOffset(360, 20), 15, Config.UI.EnergyColor)
	countdownLabel.TextXAlignment = Enum.TextXAlignment.Right
	countdownLabel.Text = ""

	feedbackLabel = makeLabel("FeedbackLabel", root, UDim2.fromOffset(14, 244), UDim2.fromOffset(732, 18), 12, Config.UI.ResultDrawColor)
	feedbackLabel.TextXAlignment = Enum.TextXAlignment.Left

	-- PLAY · 연습장 입장 · 참여 취소 (높이 56 — 손가락 터치 최소 크기 이상)
	local play = Instance.new("TextButton")
	play.Name = "PlayButton"
	play.Position = UDim2.fromOffset(14, 280)
	play.Size = UDim2.fromOffset(250, 56)
	play.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyButtonColor)
	play.BackgroundTransparency = 0.05
	play.BorderSizePixel = 0
	play.AutoButtonColor = true
	play.Font = Enum.Font.GothamBold
	play.TextSize = 24
	play.TextScaled = true
	play.TextColor3 = Color3.fromHex(Config.UI.PanelColor)
	play.Text = "PLAY"
	play.Parent = root
	addCorner(play, 14)
	play.Activated:Connect(function()
		send(Constants.LobbyActions.Play, { modeId = selectedMode })
	end)
	playButton = play

	local practice = Instance.new("TextButton")
	practice.Name = "PracticeButton"
	practice.Position = UDim2.fromOffset(274, 280)
	practice.Size = UDim2.fromOffset(230, 56)
	practice.BackgroundColor3 = Color3.fromHex(Config.UI.LobbySelectedColor)
	practice.BackgroundTransparency = 0.05
	practice.BorderSizePixel = 0
	practice.AutoButtonColor = true
	practice.Font = Enum.Font.GothamBold
	practice.TextSize = 22
	practice.TextScaled = true
	practice.TextColor3 = Color3.fromHex(Config.UI.PanelColor)
	practice.Text = "연습장 입장"
	practice.Parent = root
	addCorner(practice, 14)
	practice.Activated:Connect(function()
		send(Constants.LobbyActions.Play, { modeId = "Practice" })
	end)

	local cancel = Instance.new("TextButton")
	cancel.Name = "CancelButton"
	cancel.Position = UDim2.fromOffset(514, 280)
	cancel.Size = UDim2.fromOffset(232, 56)
	cancel.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyButtonSecondaryColor)
	cancel.BackgroundTransparency = 0.05
	cancel.BorderSizePixel = 0
	cancel.AutoButtonColor = true
	cancel.Font = Enum.Font.GothamBold
	cancel.TextSize = 20
	cancel.TextScaled = true
	cancel.TextColor3 = Color3.fromHex(Config.UI.TextColor)
	cancel.Text = "참여 취소"
	cancel.Visible = false
	cancel.Parent = root
	addCorner(cancel, 14)
	cancel.Activated:Connect(function()
		send(Constants.LobbyActions.Leave, nil)
	end)
	cancelButton = cancel

	hintLabel = makeLabel("HintLabel", root, UDim2.fromOffset(14, 346), UDim2.fromOffset(732, 18), 12, Config.UI.TextColor)
	hintLabel.TextXAlignment = Enum.TextXAlignment.Left
	hintLabel.TextColor3 = Color3.fromHex(Config.UI.EnergyColor)
	hintLabel.Text = "인원이 모이면 서버가 자동으로 3초 카운트다운 후 경기를 시작합니다 · 모드를 바꾸면 참여가 초기화됩니다"

	refreshModeButtons()
	refreshButtons()
	refreshScale()
	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)
	end
	print("[PulseClient] LobbyController 초기화 — 로비 패널 760×380 (모드 4종 · PLAY · 연습장 입장 · 참여 취소)")
end

-- 서버 스냅샷을 화면에 반영합니다 (표시 전용 — 상태를 바꾸지 않음).
function LobbyController.updateState(state: Types.MatchState, localUserId: number): ()
	local modeId = state.ModeId
	if type(modeId) == "string" and Config.getMode(modeId) ~= nil then
		selectedMode = modeId
	end
	localParticipant = table.find(state.Participants, localUserId) ~= nil

	local waiting = waitingLabel
	if waiting ~= nil then
		waiting.Text = "대기 중: "
			.. tostring(state.PlayerCount)
			.. "명 / 최소 "
			.. tostring(state.MinPlayers)
			.. "명 (최대 "
			.. tostring(state.MaxPlayers)
			.. "명)"
	end
	refreshModeButtons()
	refreshButtons()
end

-- 카운트다운 문구 (seconds=nil이면 숨김). init.client가 매 프레임 남은 시간을 계산해 넘깁니다.
function LobbyController.setCountdown(seconds: number?): ()
	local label = countdownLabel
	if label == nil then
		return
	end
	if seconds == nil then
		label.Text = ""
		return
	end
	local value = math.max(0, math.ceil(seconds))
	label.Text = "경기 시작까지 " .. tostring(value) .. "초"
end

function LobbyController.setVisible(value: boolean): ()
	visible = value
	local gui = screenGui
	if gui ~= nil then
		gui.Enabled = value
	end
end

function LobbyController.isVisible(): boolean
	return visible
end

function LobbyController.getSelectedMode(): string
	return selectedMode
end

function LobbyController.destroy(): ()
	if viewportConnection ~= nil then
		viewportConnection:Disconnect()
		viewportConnection = nil
	end
	if screenGui ~= nil then
		screenGui:Destroy()
	end
	screenGui = nil
	uiScale = nil
	titleLabel = nil
	subtitleLabel = nil
	selectedDescLabel = nil
	waitingLabel = nil
	countdownLabel = nil
	feedbackLabel = nil
	playButton = nil
	cancelButton = nil
	hintLabel = nil
	modeButtons = {}
	visible = false
end

return LobbyController
