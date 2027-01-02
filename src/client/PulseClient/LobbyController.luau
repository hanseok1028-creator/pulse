--!strict
--[[
	PULSE · LobbyController (Client / StarterPlayerScripts.PulseClient.LobbyController)
	────────────────────────────────────────────────────────────────────────
	6단계: 로비 화면을 "미래형 에너지 아레나" 감성으로 개편했습니다.

	화면 구성 (루트 760×380 · 모바일 가로 800×420에 여백 20)
	  · 왼쪽 패널(348×380) : PULSE 로고(UIStroke + 펄스 라인 장식) · 모드 2×2 선택 · 선택 모드 설명 ·
	    피드백 · 강조된 PLAY 버튼(펄스 링 모션) · 연습장 · 참여 취소
	  · 오른쪽 열(164×380): 대기 중 인원 수·이름 목록(최대 8명) · 카운트다운 · 안내
	  · 가운데 빈 영역     : 로비 3D 전시 무대(발광 플랫폼 위 캐릭터)가 보이는 자리
	    — 로비 상태일 때만 카메라를 고정 환영 뷰(Config.Lobby.Camera*)로 바꿉니다.

	원칙
	  · 화면의 모든 값은 서버 스냅샷(MatchStateChanged · GetMatchState)만 표시합니다.
	  · 버튼은 LobbyRequest(SelectMode · Play · Leave)로 의도만 보냅니다(서버 LobbyService가 검증).
	  · 캐릭터를 로비 무대에 세우는 것도 서버(init.server.lua lobbySpawnFor → MapService.getLobbySpawnPoint)가 합니다.
	  · ViewportSize가 바뀌면 UIScale(0.9~1.25)로 맞춥니다. 버튼 높이 42~60px로 손가락으로 누르기 쉽게 유지.
]]--

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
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
	onButtonClick: (() -> ())?,
}

local sendLobbyRequest: SendLobbyRequestFn? = nil
local onButtonClick: (() -> ())? = nil

local screenGui: ScreenGui? = nil
local uiScale: UIScale? = nil
local titleLabel: TextLabel? = nil
local subtitleLabel: TextLabel? = nil
local selectedDescLabel: TextLabel? = nil
local waitingHeaderLabel: TextLabel? = nil
local waitingCountLabel: TextLabel? = nil
local namesLabel: TextLabel? = nil
local countdownLabel: TextLabel? = nil
local feedbackLabel: TextLabel? = nil
local modeInfoLabel: TextLabel? = nil
local playButton: TextButton? = nil
local _practiceButton: TextButton? = nil
local cancelButton: TextButton? = nil
local hintLabel: TextLabel? = nil
local pulseRing: Frame? = nil
local pulseStroke: UIStroke? = nil
local _pulseDot: Frame? = nil
local pulseRingTween: Tween? = nil
local pulseDotTween: Tween? = nil
local modeButtons: { [string]: TextButton } = {}
local modeStrokes: { [string]: UIStroke } = {}
local viewportConnection: RBXScriptConnection? = nil

local selectedMode: string = Config.DefaultMode
local localParticipant = false
local visible = false
local waitingStatusText = ""

-- 로비 카메라
local cameraApplied = false
local savedCameraType: Enum.CameraType? = nil

-- ────────────────────────────────────────────────────────────────
-- 내부 도우미
-- ────────────────────────────────────────────────────────────────

local function addCorner(parent: Instance, radius: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

local function addStroke(parent: Instance, colorHex: string, thickness: number, transparency: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.fromHex(colorHex)
	stroke.Thickness = thickness
	stroke.Transparency = transparency
	stroke.Parent = parent
	return stroke
end

local function click(): ()
	local handler = onButtonClick
	if handler ~= nil then
		pcall(handler)
	end
end

local function computeResponsiveScale(): number
	local base = if UserInputService.TouchEnabled then Config.UI.MobileScale else Config.UI.DesktopScale
	local camera = Workspace.CurrentCamera
	local viewport = if camera ~= nil then camera.ViewportSize else Vector2.new(1280, 720)
	local factor = math.clamp(math.min(viewport.X / 800, viewport.Y / 420), 0.9, 1.25)
	return base * factor
end

local function applyLobbyCamera(): ()
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local lobby = Config.Lobby
	local camPos = Vector3.new(lobby.CameraPosition.X, lobby.CameraPosition.Y, lobby.CameraPosition.Z)
	local lookAt = Vector3.new(lobby.CameraLookAt.X, lobby.CameraLookAt.Y, lobby.CameraLookAt.Z)
	pcall(function()
		if not cameraApplied then
			savedCameraType = camera.CameraType
			cameraApplied = true
		end
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(camPos, lookAt)
	end)
end

local function restoreCamera(): ()
	if not cameraApplied then
		return
	end
	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		pcall(function()
			camera.CameraType = if savedCameraType ~= nil then savedCameraType :: Enum.CameraType else Enum.CameraType.Custom
		end)
	end
	cameraApplied = false
	savedCameraType = nil
end

local function refreshScale(): ()
	local scale = uiScale
	if scale ~= nil then
		scale.Scale = computeResponsiveScale()
	end
	if visible then
		applyLobbyCamera()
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

local function escapeRichText(text: string): string
	local safe = string.gsub(text, "&", "&amp;")
	safe = string.gsub(safe, "<", "&lt;")
	safe = string.gsub(safe, ">", "&gt;")
	return safe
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
		local stroke = modeStrokes[modeId]
		if modeId == selectedMode then
			button.BackgroundColor3 = Color3.fromHex(Config.UI.LobbySelectedColor)
			button.TextColor3 = Color3.fromHex(Config.UI.PanelColor)
			if stroke ~= nil then
				stroke.Color = Color3.fromHex(Config.UI.TextColor)
				stroke.Transparency = 0.25
			end
		else
			button.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyButtonSecondaryColor)
			button.TextColor3 = Color3.fromHex(Config.UI.TextColor)
			if stroke ~= nil then
				stroke.Color = Color3.fromHex(Config.UI.EnergyColor)
				stroke.Transparency = 0.85
			end
		end
	end
	local spec = Config.getMode(selectedMode)
	local desc = selectedDescLabel
	if desc ~= nil then
		if spec ~= nil then
			desc.Text = spec.DisplayName .. " — " .. spec.Description
		else
			desc.Text = ""
		end
	end
	if subtitleLabel ~= nil and spec ~= nil then
		if spec.IsPractice then
			subtitleLabel.Text = "연습장 — 혼자 이동·무기·에너지를 자유롭게 연습"
		else
			subtitleLabel.Text = "모드를 고르고 PLAY — 목표 15점 · 3분 · 처치 1점"
		end
	end
	local info = modeInfoLabel
	if info ~= nil then
		if spec ~= nil then
			if spec.IsPractice then
				info.Text = "자유 연습 · 시간·점수 제한 없음 · 리스폰 1초"
			else
				local minutes = math.floor(spec.TimeLimitSeconds / 60 + 0.5)
				info.Text = "목표 " .. tostring(spec.ScoreLimit) .. "점 · " .. tostring(minutes) .. "분 · 처치 " .. tostring(spec.KillPoints) .. "점 · 리스폰 " .. tostring(spec.RespawnSeconds) .. "초"
			end
		else
			info.Text = ""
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

-- PLAY 버튼 펄스 링 모션 (로비가 보이고 아직 참가 전일 때만 · 가볍게)
local stopPulseRing: () -> ()

local function startPulseRing(): ()
	local ring = pulseRing
	local stroke = pulseStroke
	if ring == nil or stroke == nil then
		return
	end
	if localParticipant then
		stopPulseRing()
		return
	end
	if ring.Visible and pulseRingTween ~= nil then
		-- 이미 펄스 링이 돌고 있으면 다시 만들지 않습니다.
		return
	end
	if pulseRingTween ~= nil then
		local previousTween = pulseRingTween
		pcall(function()
			previousTween:Cancel()
		end)
		pulseRingTween = nil
	end
	ring.Visible = true
	ring.Size = UDim2.fromOffset(198, 66)
	local ok = pcall(function()
		local tween = TweenService:Create(
			ring,
			TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Size = UDim2.fromOffset(206, 70) }
		)
		tween:Play()
		pulseRingTween = tween
	end)
	if not ok then
		pulseRingTween = nil
	end
end

stopPulseRing = function(): ()
	if pulseRingTween ~= nil then
		local previousTween = pulseRingTween
		pcall(function()
			previousTween:Cancel()
		end)
		pulseRingTween = nil
	end
	local ring = pulseRing
	if ring ~= nil then
		ring.Visible = false
		ring.Size = UDim2.fromOffset(198, 66)
	end
end

local function send(action: string, payload: { [string]: any }?): ()
	click()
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

local function buildNamesText(state: Types.MatchState, localUserId: number): string
	local lines: { string } = {}
	if type(state.Scoreboard) == "table" then
		for _, entry in state.Scoreboard do
			if #lines >= Config.Lobby.MaxPlayersDisplayed then
				break
			end
			local name = escapeRichText(tostring(entry.displayName))
			local teamSuffix = ""
			if entry.teamId == "TeamA" then
				teamSuffix = " <font color=\"#22D3EE\">A</font>"
			elseif entry.teamId == "TeamB" then
				teamSuffix = " <font color=\"#F59E0B\">B</font>"
			end
			if entry.userId == localUserId then
				table.insert(lines, "<b><font color=\"#22D3EE\">▶ " .. name .. "</font></b>" .. teamSuffix)
			else
				table.insert(lines, name .. teamSuffix)
			end
		end
	end
	if #lines == 0 then
		return "<font color=\"#94A3B8\">아직 참가자가 없습니다</font>"
	end
	return table.concat(lines, "\n")
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API
-- ────────────────────────────────────────────────────────────────

function LobbyController.init(options: InitOptions?): ()
	if viewportConnection ~= nil then
		viewportConnection:Disconnect()
		viewportConnection = nil
	end
	stopPulseRing()
	restoreCamera()
	if screenGui ~= nil then
		screenGui:Destroy()
		screenGui = nil
	end
	sendLobbyRequest = if options ~= nil then options.sendLobbyRequest else nil
	onButtonClick = if options ~= nil then options.onButtonClick else nil
	modeButtons = {}
	modeStrokes = {}
	selectedMode = Config.DefaultMode
	localParticipant = false
	visible = false
	waitingStatusText = ""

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

	-- 루트 760×380 (투명 — 가운데는 3D 캐릭터 무대가 보입니다)
	local root = Instance.new("Frame")
	root.Name = "LobbyRoot"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromOffset(760, 380)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Parent = gui

	-- ── 왼쪽 패널 (348×380) ──
	local left = Instance.new("Frame")
	left.Name = "LobbyLeftPanel"
	left.Position = UDim2.fromOffset(0, 0)
	left.Size = UDim2.fromOffset(348, 380)
	left.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyPanelColor)
	left.BackgroundTransparency = 0.08
	left.BorderSizePixel = 0
	left.Parent = root
	addCorner(left, 18)
	addStroke(left, Config.UI.EnergyColor, 1.5, 0.45)

	titleLabel = makeLabel("TitleLabel", left, UDim2.fromOffset(18, 6), UDim2.fromOffset(220, 44), 38, Config.UI.EnergyColor)
	titleLabel.Text = "PULSE"
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	local titleStroke = Instance.new("UIStroke")
	titleStroke.Name = "TitleStroke"
	titleStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	titleStroke.Color = Color3.fromHex(Config.UI.LobbySelectedColor)
	titleStroke.Thickness = 2
	titleStroke.Transparency = 0.25
	titleStroke.Parent = titleLabel

	local tagLabel = makeLabel("TitleTag", left, UDim2.fromOffset(166, 28), UDim2.fromOffset(166, 16), 12, Config.UI.LobbySelectedColor)
	tagLabel.Text = "ENERGY ARENA"
	tagLabel.TextXAlignment = Enum.TextXAlignment.Left

	subtitleLabel = makeLabel("SubtitleLabel", left, UDim2.fromOffset(18, 50), UDim2.fromOffset(314, 15), 12, Config.UI.TextColor)
	subtitleLabel.TextXAlignment = Enum.TextXAlignment.Left
	subtitleLabel.Text = "모드를 고르고 PLAY — 목표 15점 · 3분 · 처치 1점"

	-- 펄스 라인 장식 (얇은 선 4조각 + 은은하게 깜빡이는 점 1개 — 외부 이미지 없음)
	local pulseColors = { Config.UI.EnergyColor, Config.UI.LobbySelectedColor, Config.UI.DashButtonColor, Config.UI.EnergyColor }
	local pulseWidths = { 70, 46, 28, 84 }
	local pulseX = 18
	for index = 1, 4 do
		local segment = Instance.new("Frame")
		segment.Name = "PulseLine_" .. tostring(index)
		segment.Position = UDim2.fromOffset(pulseX, 70)
		segment.Size = UDim2.fromOffset(pulseWidths[index], 3)
		segment.BackgroundColor3 = Color3.fromHex(pulseColors[index])
		segment.BackgroundTransparency = 0.25 + index * 0.1
		segment.BorderSizePixel = 0
		segment.Parent = left
		addCorner(segment, 2)
		pulseX += pulseWidths[index] + 5
	end

	local dot = Instance.new("Frame")
	dot.Name = "PulseDot"
	dot.Position = UDim2.fromOffset(18 + 4, 67)
	dot.Size = UDim2.fromOffset(9, 9)
	dot.BackgroundColor3 = Color3.fromHex(Config.UI.TextColor)
	dot.BackgroundTransparency = 0.1
	dot.BorderSizePixel = 0
	dot.Parent = left
	addCorner(dot, 5)
	_pulseDot = dot
	pcall(function()
		local dotTween = TweenService:Create(
			dot,
			TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Position = UDim2.fromOffset(18 + 296, 67), BackgroundTransparency = 0.55 }
		)
		dotTween:Play()
		pulseDotTween = dotTween
	end)

	-- 모드 4종 버튼 2×2 (각 150×50 · 간격 8)
	local buttonWidth = 150
	local buttonHeight = 50
	local gapX = 8
	for index, modeId in Config.ModeOrder do
		local spec = Config.getMode(modeId)
		if spec ~= nil then
			local column = (index - 1) % 2
			local row = math.floor((index - 1) / 2)
			local button = Instance.new("TextButton")
			button.Name = "ModeButton_" .. modeId
			button.Position = UDim2.fromOffset(18 + column * (buttonWidth + gapX), 80 + row * (buttonHeight + 8))
			button.Size = UDim2.fromOffset(buttonWidth, buttonHeight)
			button.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyButtonSecondaryColor)
			button.BackgroundTransparency = 0.05
			button.BorderSizePixel = 0
			button.AutoButtonColor = true
			button.Font = Enum.Font.GothamBold
			button.TextSize = 18
			button.TextScaled = true
			button.TextColor3 = Color3.fromHex(Config.UI.TextColor)
			button.Text = spec.DisplayName .. "  ·  " .. rangeText(spec)
			button.Parent = left
			addCorner(button, 12)
			local buttonStroke = addStroke(button, Config.UI.EnergyColor, 1.5, 0.85)
			button.Activated:Connect(function()
				send(Constants.LobbyActions.SelectMode, { modeId = modeId })
			end)
			modeButtons[modeId] = button
			modeStrokes[modeId] = buttonStroke
		end
	end

	selectedDescLabel = makeLabel("SelectedDescLabel", left, UDim2.fromOffset(18, 196), UDim2.fromOffset(314, 32), 12, Config.UI.TextColor)
	selectedDescLabel.TextXAlignment = Enum.TextXAlignment.Left
	selectedDescLabel.TextYAlignment = Enum.TextYAlignment.Top
	selectedDescLabel.TextWrapped = true

	feedbackLabel = makeLabel("FeedbackLabel", left, UDim2.fromOffset(18, 230), UDim2.fromOffset(314, 16), 12, Config.UI.ResultDrawColor)
	feedbackLabel.TextXAlignment = Enum.TextXAlignment.Left

	-- PLAY 펄스 링 (버튼 뒤에 놓고 크기·투명도가 은은하게 왕복)
	local ring = Instance.new("Frame")
	ring.Name = "PlayPulseRing"
	ring.Position = UDim2.fromOffset(14, 248)
	ring.Size = UDim2.fromOffset(198, 66)
	ring.BackgroundTransparency = 1
	ring.BorderSizePixel = 0
	ring.Visible = false
	ring.Parent = left
	addCorner(ring, 16)
	pulseRing = ring
	pulseStroke = addStroke(ring, Config.UI.EnergyColor, 2, 0.15)

	local play = Instance.new("TextButton")
	play.Name = "PlayButton"
	play.Position = UDim2.fromOffset(18, 252)
	play.Size = UDim2.fromOffset(190, 58)
	play.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyButtonColor)
	play.BackgroundTransparency = 0.02
	play.BorderSizePixel = 0
	play.AutoButtonColor = true
	play.Font = Enum.Font.GothamBold
	play.TextSize = 26
	play.TextScaled = true
	play.TextColor3 = Color3.fromHex(Config.UI.PanelColor)
	play.Text = "PLAY"
	play.Parent = left
	addCorner(play, 14)
	addStroke(play, Config.UI.TextColor, 1.5, 0.55)
	play.Activated:Connect(function()
		send(Constants.LobbyActions.Play, { modeId = selectedMode })
	end)
	playButton = play

	local practice = Instance.new("TextButton")
	practice.Name = "PracticeButton"
	practice.Position = UDim2.fromOffset(216, 252)
	practice.Size = UDim2.fromOffset(114, 58)
	practice.BackgroundColor3 = Color3.fromHex(Config.UI.LobbySelectedColor)
	practice.BackgroundTransparency = 0.05
	practice.BorderSizePixel = 0
	practice.AutoButtonColor = true
	practice.Font = Enum.Font.GothamBold
	practice.TextSize = 18
	practice.TextScaled = true
	practice.TextColor3 = Color3.fromHex(Config.UI.PanelColor)
	practice.Text = "연습장"
	practice.Parent = left
	addCorner(practice, 14)
	practice.Activated:Connect(function()
		send(Constants.LobbyActions.Play, { modeId = "Practice" })
	end)
	_practiceButton = practice

	local cancel = Instance.new("TextButton")
	cancel.Name = "CancelButton"
	cancel.Position = UDim2.fromOffset(18, 316)
	cancel.Size = UDim2.fromOffset(312, 42)
	cancel.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyButtonSecondaryColor)
	cancel.BackgroundTransparency = 0.05
	cancel.BorderSizePixel = 0
	cancel.AutoButtonColor = true
	cancel.Font = Enum.Font.GothamBold
	cancel.TextSize = 18
	cancel.TextScaled = true
	cancel.TextColor3 = Color3.fromHex(Config.UI.TextColor)
	cancel.Text = "참여 취소"
	cancel.Visible = false
	cancel.Parent = left
	addCorner(cancel, 12)
	cancel.Activated:Connect(function()
		send(Constants.LobbyActions.Leave, nil)
	end)
	cancelButton = cancel

	hintLabel = makeLabel("HintLabel", left, UDim2.fromOffset(18, 361), UDim2.fromOffset(314, 14), 11, Config.UI.EnergyColor)
	hintLabel.TextXAlignment = Enum.TextXAlignment.Left
	hintLabel.Text = "인원이 모이면 자동으로 3초 카운트다운 후 경기가 시작됩니다"

	-- ── 오른쪽 열 (164×380) : 대기 인원·이름·카운트다운·안내 ──
	local right = Instance.new("Frame")
	right.Name = "LobbyRightColumn"
	right.Position = UDim2.fromOffset(596, 0)
	right.Size = UDim2.fromOffset(164, 214)
	right.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyPanelColor)
	right.BackgroundTransparency = 0.14
	right.BorderSizePixel = 0
	right.Parent = root
	addCorner(right, 16)
	addStroke(right, Config.UI.EnergyColor, 1.2, 0.65)

	waitingHeaderLabel = makeLabel("WaitingHeader", right, UDim2.fromOffset(12, 8), UDim2.fromOffset(140, 20), 15, Config.UI.EnergyColor)
	waitingHeaderLabel.TextXAlignment = Enum.TextXAlignment.Left
	waitingHeaderLabel.Text = "대기 중 0명"

	waitingCountLabel = makeLabel("WaitingCount", right, UDim2.fromOffset(12, 28), UDim2.fromOffset(140, 16), 11, Config.UI.TextColor)
	waitingCountLabel.TextXAlignment = Enum.TextXAlignment.Left
	waitingCountLabel.Text = "최소 2명 · 최대 8명"

	namesLabel = makeLabel("WaitingNames", right, UDim2.fromOffset(12, 48), UDim2.fromOffset(140, 122), 12, Config.UI.TextColor)
	namesLabel.TextScaled = false
	namesLabel.TextWrapped = true
	namesLabel.RichText = true
	namesLabel.TextXAlignment = Enum.TextXAlignment.Left
	namesLabel.TextYAlignment = Enum.TextYAlignment.Top
	namesLabel.Text = ""

	countdownLabel = makeLabel("CountdownLabel", right, UDim2.fromOffset(12, 176), UDim2.fromOffset(140, 26), 15, Config.UI.EnergyColor)
	countdownLabel.Text = ""

	local infoCard = Instance.new("Frame")
	infoCard.Name = "LobbyInfoCard"
	infoCard.Position = UDim2.fromOffset(596, 222)
	infoCard.Size = UDim2.fromOffset(164, 158)
	infoCard.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyPanelColor)
	infoCard.BackgroundTransparency = 0.18
	infoCard.BorderSizePixel = 0
	infoCard.Parent = root
	addCorner(infoCard, 16)
	addStroke(infoCard, Config.UI.LobbySelectedColor, 1.2, 0.7)

	local infoHint = makeLabel("LobbyHint", infoCard, UDim2.fromOffset(12, 10), UDim2.fromOffset(140, 92), 12, Config.UI.TextColor)
	infoHint.TextScaled = false
	infoHint.TextWrapped = true
	infoHint.TextXAlignment = Enum.TextXAlignment.Left
	infoHint.TextYAlignment = Enum.TextYAlignment.Top
	infoHint.Text = "가운데 무대에서 캐릭터가 기다립니다.\n모드를 바꾸면 참여가 초기화됩니다.\nPLAY로 참가하면 인원이 찰 때 자동 시작합니다."

	modeInfoLabel = makeLabel("ModeInfo", infoCard, UDim2.fromOffset(12, 112), UDim2.fromOffset(140, 36), 11, Config.UI.LobbySelectedColor)
	modeInfoLabel.TextScaled = false
	modeInfoLabel.TextWrapped = true
	modeInfoLabel.TextXAlignment = Enum.TextXAlignment.Left
	modeInfoLabel.TextYAlignment = Enum.TextYAlignment.Top
	modeInfoLabel.Text = ""

	refreshModeButtons()
	refreshButtons()
	refreshScale()
	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)
	end
	print("[PulseClient] LobbyController 초기화 — 로비 v6: 왼쪽 패널(348) + 가운데 3D 무대 + 오른쪽 인원/이름 목록(164)·PLAY 펄스 링")
end

-- 서버 스냅샷을 화면에 반영합니다 (표시 전용 — 상태를 바꾸지 않음).
function LobbyController.updateState(state: Types.MatchState, localUserId: number): ()
	local modeId = state.ModeId
	if type(modeId) == "string" and Config.getMode(modeId) ~= nil then
		selectedMode = modeId
	end
	localParticipant = table.find(state.Participants, localUserId) ~= nil

	local header = waitingHeaderLabel
	if header ~= nil then
		header.Text = "대기 중 " .. tostring(state.PlayerCount) .. "명"
	end
	local count = waitingCountLabel
	if count ~= nil then
		count.Text = "최소 " .. tostring(state.MinPlayers) .. "명 · 최대 " .. tostring(state.MaxPlayers) .. "명"
	end
	local names = namesLabel
	if names ~= nil then
		local newText = buildNamesText(state, localUserId)
		if names.Text ~= newText then
			names.Text = newText
		end
	end

	if state.Phase == "Waiting" then
		if state.PlayerCount < state.MinPlayers then
			waitingStatusText = "참가자 모집 중"
		else
			waitingStatusText = "곧 시작합니다"
		end
	elseif state.Phase == "Returning" then
		waitingStatusText = "로비로 돌아가는 중"
	else
		waitingStatusText = ""
	end
	local cd = countdownLabel
	if cd ~= nil and cd.Text == "" then
		cd.Text = waitingStatusText
	end

	refreshModeButtons()
	refreshButtons()
	if visible and not localParticipant then
		startPulseRing()
	else
		stopPulseRing()
	end
end

-- 카운트다운 문구 (seconds=nil이면 대기 상태 문구 또는 숨김). init.client가 매 프레임 남은 시간을 계산해 넘깁니다.
function LobbyController.setCountdown(seconds: number?): ()
	local label = countdownLabel
	if label == nil then
		return
	end
	if seconds == nil then
		label.Text = waitingStatusText
		return
	end
	local value = math.max(0, math.ceil(seconds))
	label.Text = "경기 시작까지 " .. tostring(value) .. "초"
end

function LobbyController.setVisible(value: boolean): ()
	if visible == value then
		local guiExisting = screenGui
		if guiExisting ~= nil then
			guiExisting.Enabled = value
		end
		if value then
			applyLobbyCamera()
		end
		return
	end
	visible = value
	local gui = screenGui
	if gui ~= nil then
		gui.Enabled = value
	end
	if value then
		applyLobbyCamera()
		if not localParticipant then
			startPulseRing()
		end
	else
		stopPulseRing()
		restoreCamera()
	end
end

function LobbyController.isVisible(): boolean
	return visible
end

function LobbyController.getSelectedMode(): string
	return selectedMode
end

function LobbyController.isLobbyCameraActive(): boolean
	return cameraApplied
end

function LobbyController.destroy(): ()
	stopPulseRing()
	if pulseDotTween ~= nil then
		local dotTween = pulseDotTween
		pcall(function()
			dotTween:Cancel()
		end)
		pulseDotTween = nil
	end
	restoreCamera()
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
	waitingHeaderLabel = nil
	waitingCountLabel = nil
	namesLabel = nil
	countdownLabel = nil
	feedbackLabel = nil
	modeInfoLabel = nil
	playButton = nil
	_practiceButton = nil
	cancelButton = nil
	hintLabel = nil
	pulseRing = nil
	pulseStroke = nil
	_pulseDot = nil
	modeButtons = {}
	modeStrokes = {}
	visible = false
end

return LobbyController
