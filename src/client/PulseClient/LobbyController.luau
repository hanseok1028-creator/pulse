--!strict
--[[
	PULSE · LobbyController (Client / StarterPlayerScripts.PulseClient.LobbyController)
	────────────────────────────────────────────────────────────────────────
	6단계 수정(v0.6.3-phase6): 로비를 "미래형 실내 3D 에너지 허브"에 맞춰 파랑/청록 네온 테두리 다크 글래스 UI로 재디자인했습니다.
	6단계 수정(v0.6.4-phase6): 3D 로비는 밝은 화이트·펄 아트리움 "PULSE NEXUS"로 바뀌었지만, 화면이 하얗게 씻기지 않도록
	이 오버레이(다크 글래스 + 파랑/청록 네온 테두리 · 기능·문구·배치 규칙)는 그대로 유지합니다.

	화면 구성 (최대한 가벼운 오버레이 — 가운데 3D 홀과 에너지 코어를 가리지 않습니다)
	  · 상단 왼쪽 PULSE 로고 배지(LogoBadge — 컴팩트 다크 글래스 + 시안 네온 테두리)
	  · 왼쪽 세로 슬림 아이콘 열(LeftRail — 다크 글래스 버튼 3개): 연습장(빠른 선택) · 전적(세션 기록 팝업) · 사운드(음소거 토글)
	  · 좌하단 상태 카드(StatusCard): 선택한 게임 모드(ModeInfo · 모드 색 강조) + 설명(ModeTagline) +
	    대기 인원(WaitingHeader = "대기 중 N / M명") + 카운트다운/대기 문구(CountdownLabel = "경기 시작까지 N초") + 피드백
	  · 우하단 PLAY 버튼(PlayButton — 시안→블루 그라데이션 · 참여 중이면 빨간 "참여 취소")
	  · 전적 팝업(RecordsPanel — 숨김 기본 · 화면 중앙 · 닫기 버튼 포함)
	  · 가짜 상점·보상·젬/재화·랭킹 없음. 모든 값은 서버 스냅샷(MatchStateChanged · GetMatchState)의 실제 데이터입니다.
	  · 조작법 설명·이동 상태 문구 없음.

	터미널 진입 동작 (init.client가 0.2초 간격으로 pollPortal 호출)
	  · 플레이어가 터미널 발판(Config.findLobbyPortal) 안에 들어오면 그 모드만 선택(SelectMode)합니다.
	    — 매치 자동 시작 없음. 실제 참가는 PLAY 버튼으로만 합니다.
	  · 선택이 바뀌면 서버(MatchService.setMode)가 모드를 바꾸고, 3D 터미널 강조(MapService.setLobbyPortalSelected)와
	    이 화면의 상태 카드·3D 현황판이 함께 갱신됩니다.

	원칙
	  · 버튼은 LobbyRequest(SelectMode · Play · Leave)로 의도만 보냅니다(서버 LobbyService가 검증).
	  · 배치는 Config.computeLobbyLayout이 계산하며(800×420 · 844×390 · 667×375 · 390×844 · 1280×720),
	    로비 터치 조이스틱·점프·달리기 토글 버튼과 겹치지 않습니다.
]]--

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Types = require(ReplicatedStorage.PulseShared.Types)
local SoundService = require(script.Parent.SoundService)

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
local logoBadge: Frame? = nil
local logoLabel: TextLabel? = nil
local leftRail: Frame? = nil
local statusCard: Frame? = nil
local recordsPanel: Frame? = nil
local modeInfoLabel: TextLabel? = nil
local modeTaglineLabel: TextLabel? = nil
local waitingHeaderLabel: TextLabel? = nil
local countdownLabel: TextLabel? = nil
local feedbackLabel: TextLabel? = nil
local recordsBodyLabel: TextLabel? = nil
local playButton: TextButton? = nil
local playGradient: UIGradient? = nil
local practiceButton: TextButton? = nil
local recordsButton: TextButton? = nil
local soundButton: TextButton? = nil
local _recordsCloseButton: TextButton? = nil
local playGlowStroke: UIStroke? = nil
local playGlowTween: Tween? = nil
local viewportConnection: RBXScriptConnection? = nil

local selectedMode: string = Config.DefaultMode
local localParticipant = false
local visible = false
local waitingStatusText = ""
local displayCountdownSeconds: number? = nil
local recordsOpen = false
local lastState: any = nil
local lastLocalUserId: number = 0
local lastPortalRequestAt: number = -math.huge
local lastBoardText: string = ""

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

-- 6.3 다크 글래스 표면: 어두운 남색 반투명 바탕 + 둥근 모서리 + 네온 테두리(UIStroke)
local function makeGlass(parent: Instance, name: string, bgHex: string, strokeHex: string, radius: number, strokeTransparency: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = Color3.fromHex(bgHex)
	frame.BackgroundTransparency = 0.1
	frame.BorderSizePixel = 0
	frame.Parent = parent
	addCorner(frame, radius)
	addStroke(frame, strokeHex, 1.4, strokeTransparency)
	return frame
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

local function applyRect(obj: GuiObject, r: any): ()
	obj.AnchorPoint = Vector2.new(r.AnchorX, r.AnchorY)
	obj.Position = UDim2.new(r.ScaleX, r.OffsetX, r.ScaleY, r.OffsetY)
	obj.Size = UDim2.fromOffset(r.Width, r.Height)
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

local function portalDisplayName(modeId: string): string
	local portal = Config.getLobbyPortal(modeId)
	if portal ~= nil then
		return portal.Title
	end
	local spec = Config.getMode(modeId)
	if spec ~= nil then
		return spec.DisplayName
	end
	return modeId
end

-- 선택한 게임 모드 표시: 모드 이름·코드(모드 색 강조) + 짧은 설명
local function refreshModeDisplay(): ()
	local info = modeInfoLabel
	if info == nil then
		return
	end
	local portal = Config.getLobbyPortal(selectedMode)
	local tagline = modeTaglineLabel
	if portal ~= nil then
		info.Text = portal.Title .. "  ·  " .. portal.Code
		info.TextColor3 = Color3.fromHex(portal.Color)
		if tagline ~= nil then
			tagline.Text = portal.Tagline
		end
		return
	end
	local spec = Config.getMode(selectedMode)
	if spec ~= nil then
		info.Text = spec.DisplayName .. "  ·  " .. string.upper(spec.Id)
		info.TextColor3 = Color3.fromHex(Config.UI.LobbySelectedColor)
		if tagline ~= nil then
			tagline.Text = spec.Description
		end
	else
		info.Text = ""
		if tagline ~= nil then
			tagline.Text = ""
		end
	end
end

local function refreshButtons(): ()
	local play = playButton
	if play == nil then
		return
	end
	if localParticipant then
		play.Text = Config.Lobby.CancelButtonText
		play.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyCancelColor)
		play.TextColor3 = Color3.fromHex(Config.UI.TextColor)
		if playGradient ~= nil then
			playGradient.Enabled = false
		end
		if playGlowStroke ~= nil then
			playGlowStroke.Color = Color3.fromHex(Config.UI.LobbyCancelColor)
		end
	else
		play.Text = Config.Lobby.PlayButtonText
		play.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyPlayButtonColor)
		play.TextColor3 = Color3.fromHex(Config.UI.LobbyPlayButtonTextColor)
		if playGradient ~= nil then
			playGradient.Enabled = true
		end
		if playGlowStroke ~= nil then
			playGlowStroke.Color = Color3.fromHex(Config.UI.LobbyNeonStrokeSecondaryColor)
		end
	end
end

local function refreshSoundButton(): ()
	local button = soundButton
	local muted = SoundService.isMuted()
	if button ~= nil then
		button.Text = if muted then "사운드 끔" else "사운드 켬"
	end
	if logoLabel ~= nil then
		logoLabel.Text = Config.Lobby.SignTitle
	end
end

local function refreshStatusLine(): ()
	local label = countdownLabel
	if label == nil then
		return
	end
	if displayCountdownSeconds ~= nil then
		local value = math.max(0, math.ceil(displayCountdownSeconds))
		label.Text = "경기 시작까지 " .. tostring(value) .. "초"
		return
	end
	label.Text = waitingStatusText
end

-- 세션 기록(서버 세션 누적 · 실제 메모리 프로필) → 활동이 있는 사람만 추린 뒤 처치↓ · 승↓ · userId↑ 정렬
local function collectSessionRecords(raw: any): { any }
	local list: { any } = {}
	if type(raw) ~= "table" then
		return list
	end
	for _, record in raw do
		if type(record) == "table" then
			local matches = tonumber(record.matches) or 0
			local wins = tonumber(record.wins) or 0
			local kills = tonumber(record.kills) or 0
			local deaths = tonumber(record.deaths) or 0
			local losses = tonumber(record.losses) or math.max(0, matches - wins)
			if matches > 0 or wins > 0 or kills > 0 or deaths > 0 then
				table.insert(list, {
					userId = tonumber(record.userId) or 0,
					displayName = tostring(record.displayName or "플레이어"),
					matches = matches,
					wins = wins,
					losses = losses,
					kills = kills,
					deaths = deaths,
				})
			end
		end
	end
	table.sort(list, function(a: any, b: any): boolean
		if a.kills ~= b.kills then
			return a.kills > b.kills
		end
		if a.wins ~= b.wins then
			return a.wins > b.wins
		end
		return a.userId < b.userId
	end)
	return list
end

-- 3D 현황판 본문 문구 (SurfaceGui BoardBody) — 대기 중인 인원·이름·팀 색 + 세션 기록 상위 N명
local function buildBoardBody(state: any, localUserId: number): string
	local lobby = Config.Lobby
	local headerColor = Config.UI.LobbyBoardHeaderColor
	local lines: { string } = {}
	local count = tonumber(state.PlayerCount) or 0
	local maxPlayers = tonumber(state.MaxPlayers) or 0
	table.insert(lines, '<font color="' .. headerColor .. '"><b>대기 중 ' .. tostring(count) .. ' / ' .. tostring(maxPlayers) .. '명</b></font>')

	local waitingNames: { string } = {}
	if type(state.Scoreboard) == "table" then
		for _, entry in state.Scoreboard do
			if #waitingNames >= lobby.MaxPlayersDisplayed then
				break
			end
			if type(entry) == "table" then
				local name = escapeRichText(tostring(entry.displayName))
				local teamColor = "#E2E8F0"
				if entry.teamId == "TeamA" then
					teamColor = "#22D3EE"
				elseif entry.teamId == "TeamB" then
					teamColor = "#F59E0B"
				end
				local marker = if entry.userId == localUserId then "▶" else "●"
				table.insert(waitingNames, '<font color="' .. teamColor .. '">' .. marker .. "</font> " .. name)
			end
		end
	end
	if #waitingNames == 0 then
		table.insert(lines, '<font color="#94A3B8">' .. escapeRichText(lobby.BoardEmptyWaitingText) .. "</font>")
	else
		table.insert(lines, table.concat(waitingNames, "  "))
	end

	table.insert(lines, "")
	local topRecords = collectSessionRecords(state.SessionRecords)
	table.insert(lines, '<font color="' .. headerColor .. '"><b>세션 기록 TOP ' .. tostring(lobby.BoardTopCount) .. "</b></font>")
	if #topRecords == 0 then
		table.insert(lines, '<font color="#94A3B8">' .. escapeRichText(lobby.BoardEmptyRecordsText) .. "</font>")
	else
		for index, record in topRecords do
			if index > lobby.BoardTopCount then
				break
			end
			local name = escapeRichText(tostring(record.displayName))
			local nameColor = if record.userId == localUserId then "#22D3EE" else "#F8FAFC"
			table.insert(
				lines,
				string.format(
					'%d. <font color="%s">%s</font>  처치 %d · 승 %d',
					index,
					nameColor,
					name,
					math.floor(record.kills + 0.5),
					math.floor(record.wins + 0.5)
				)
			)
		end
	end
	return table.concat(lines, "\n")
end

-- 3D 현황판(Workspace.PulseLobbyStage.LobbyBoard_Screen.BoardSurface.BoardBody)에 실제 데이터를 씁니다.
local function updateBoardText(text: string): ()
	if text == lastBoardText then
		return
	end
	local lobbyFolder = Workspace:FindFirstChild("PulseLobbyStage")
	if lobbyFolder == nil then
		return
	end
	local screenPart = lobbyFolder:FindFirstChild("LobbyBoard_Screen")
	if screenPart == nil then
		return
	end
	local surface = screenPart:FindFirstChild("BoardSurface")
	if surface == nil then
		return
	end
	local body = surface:FindFirstChild("BoardBody")
	if body ~= nil and body:IsA("TextLabel") then
		(body :: TextLabel).Text = text
		lastBoardText = text
	end
end

-- 전적 팝업 본문 — 이 서버 세션의 플레이어별 승·패·처치·사망 (가짜 데이터 없음)
local function buildRecordsBody(state: any, localUserId: number): string
	local records = collectSessionRecords(state.SessionRecords)
	if #records == 0 then
		return '<font color="#94A3B8">' .. escapeRichText(Config.Lobby.BoardEmptyRecordsText) .. "</font>\n아직 끝난 경기가 없습니다. 경기가 끝나면 승·패·처치·사망이 여기에 표시됩니다."
	end
	local lines: { string } = {}
	for _, record in records do
		local name = escapeRichText(tostring(record.displayName))
		local isLocal = record.userId == localUserId
		local color = if isLocal then "#22D3EE" else "#E2E8F0"
		local prefix = if isLocal then "▶ " else "● "
		table.insert(
			lines,
			string.format(
				'<font color="%s">%s%s</font>   승 %d · 패 %d · 처치 %d · 사망 %d',
				color,
				prefix,
				name,
				math.floor(record.wins + 0.5),
				math.floor(record.losses + 0.5),
				math.floor(record.kills + 0.5),
				math.floor(record.deaths + 0.5)
			)
		)
	end
	return table.concat(lines, "\n")
end

local function refreshRecordsPanel(): ()
	local panel = recordsPanel
	if panel == nil then
		return
	end
	panel.Visible = recordsOpen
	local body = recordsBodyLabel
	if body ~= nil and lastState ~= nil then
		body.Text = buildRecordsBody(lastState, lastLocalUserId)
	end
end

local function setRecordsOpen(open: boolean): ()
	recordsOpen = open
	refreshRecordsPanel()
end

local function refreshScale(): ()
	local camera = Workspace.CurrentCamera
	local viewport = if camera ~= nil then camera.ViewportSize else Vector2.new(1280, 720)
	local touchEnabled = UserInputService.TouchEnabled == true
	local s = computeResponsiveScale()
	local scale = uiScale
	if scale ~= nil then
		scale.Scale = s
	end
	local layout = Config.computeLobbyLayout(viewport.X, viewport.Y, touchEnabled, s)
	local badge = logoBadge
	if badge ~= nil then
		applyRect(badge, layout.LogoBadge)
	end
	local rail = leftRail
	if rail ~= nil then
		applyRect(rail, layout.LeftRail)
	end
	local card = statusCard
	if card ~= nil then
		applyRect(card, layout.StatusCard)
	end
	local play = playButton
	if play ~= nil then
		applyRect(play, layout.PlayButton)
	end
	local panel = recordsPanel
	if panel ~= nil then
		applyRect(panel, layout.Records)
	end
	local practice = practiceButton
	if practice ~= nil then
		local step = layout.ButtonHeight + layout.ButtonGap
		practice.Position = UDim2.fromOffset(0, 0)
		practice.Size = UDim2.fromOffset(layout.ButtonWidth, layout.ButtonHeight)
		local rec = recordsButton
		if rec ~= nil then
			rec.Position = UDim2.fromOffset(0, step)
			rec.Size = UDim2.fromOffset(layout.ButtonWidth, layout.ButtonHeight)
		end
		local snd = soundButton
		if snd ~= nil then
			snd.Position = UDim2.fromOffset(0, step * 2)
			snd.Size = UDim2.fromOffset(layout.ButtonWidth, layout.ButtonHeight)
		end
	end
end

local function send(action: string, payload: { [string]: any }?, optimisticText: string?): boolean
	click()
	local sender = sendLobbyRequest
	if sender == nil then
		return false
	end
	local ok, response = pcall(sender, action, payload)
	if not ok or type(response) ~= "table" then
		setFeedback("서버에 요청을 보내지 못했습니다.")
		return false
	end
	if response.ok == true then
		setFeedback(if optimisticText ~= nil then optimisticText else "")
		return true
	end
	setFeedback(codeToMessage(tostring(response.code)))
	return false
end

local function startPlayGlow(): ()
	local stroke = playGlowStroke
	if stroke == nil then
		return
	end
	if playGlowTween ~= nil then
		return
	end
	local ok = pcall(function()
		local tween = TweenService:Create(
			stroke,
			TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Transparency = 0.1 }
		)
		tween:Play()
		playGlowTween = tween
	end)
	if not ok then
		playGlowTween = nil
	end
end

local function stopPlayGlow(): ()
	if playGlowTween ~= nil then
		local tween = playGlowTween
		playGlowTween = nil
		pcall(function()
			tween:Cancel()
		end)
	end
	local stroke = playGlowStroke
	if stroke ~= nil then
		stroke.Transparency = 0.35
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
	stopPlayGlow()
	if screenGui ~= nil then
		screenGui:Destroy()
		screenGui = nil
	end
	sendLobbyRequest = if options ~= nil then options.sendLobbyRequest else nil
	onButtonClick = if options ~= nil then options.onButtonClick else nil
	selectedMode = Config.DefaultMode
	localParticipant = false
	visible = false
	waitingStatusText = ""
	displayCountdownSeconds = nil
	recordsOpen = false
	lastState = nil
	lastLocalUserId = 0
	lastPortalRequestAt = -math.huge
	lastBoardText = ""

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
	local ui = Config.UI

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

	-- ── 6.3: 상단 왼쪽 PULSE 로고 배지 (다크 글래스 + 시안 네온 테두리) ──
	local badge = makeGlass(gui, "LogoBadge", ui.LobbyStatusCardColor, ui.LobbyNeonStrokeColor, 12, 0.35)
	logoBadge = badge
	local badgeGlow = Instance.new("Frame")
	badgeGlow.Name = "LogoAccent"
	badgeGlow.AnchorPoint = Vector2.new(0, 0.5)
	badgeGlow.Position = UDim2.new(0, 8, 0.5, 0)
	badgeGlow.Size = UDim2.fromOffset(4, 22)
	badgeGlow.BackgroundColor3 = Color3.fromHex(ui.LobbyLogoColor)
	badgeGlow.BorderSizePixel = 0
	badgeGlow.Parent = badge
	addCorner(badgeGlow, 2)
	local logo = makeLabel("LogoLabel", badge, UDim2.fromOffset(18, 4), UDim2.fromOffset(90, 28), 20, ui.LobbyLogoColor)
	logo.Font = Enum.Font.GothamBlack
	logo.TextXAlignment = Enum.TextXAlignment.Left
	logo.Text = Config.Lobby.SignTitle
	logoLabel = logo

	-- ── 왼쪽 세로 슬림 아이콘 열: 연습장 · 전적 · 사운드 ──
	local rail = Instance.new("Frame")
	rail.Name = "LeftRail"
	rail.BackgroundTransparency = 1
	rail.BorderSizePixel = 0
	rail.Parent = gui
	leftRail = rail

	local function makeRailButton(name: string, text: string): TextButton
		local button = Instance.new("TextButton")
		button.Name = name
		button.BackgroundColor3 = Color3.fromHex(ui.LobbyRailColor)
		button.BackgroundTransparency = 0.1
		button.BorderSizePixel = 0
		button.AutoButtonColor = true
		button.Font = Enum.Font.GothamBold
		button.TextSize = 14
		button.TextScaled = true
		button.TextColor3 = Color3.fromHex(ui.LobbyRailTextColor)
		button.Text = text
		button.Parent = rail
		addCorner(button, 10)
		addStroke(button, ui.LobbyNeonStrokeColor, 1.2, 0.6)
		return button
	end

	local practice = makeRailButton("PracticeButton", "연습장")
	practice.Activated:Connect(function()
		local ok = send(Constants.LobbyActions.SelectMode, { modeId = "Practice" }, "연습장 선택됨 — PLAY로 입장")
		if ok then
			selectedMode = "Practice"
			refreshModeDisplay()
		end
	end)
	practiceButton = practice

	local records = makeRailButton("RecordsButton", "전적")
	records.Activated:Connect(function()
		click()
		setRecordsOpen(not recordsOpen)
	end)
	recordsButton = records

	local sound = makeRailButton("SoundButton", "사운드 켬")
	sound.Activated:Connect(function()
		click()
		SoundService.toggleMuted()
		refreshSoundButton()
		setFeedback(if SoundService.isMuted() then "사운드 끔" else "사운드 켬")
	end)
	soundButton = sound

	-- ── 좌하단 상태 카드: 선택한 게임 모드 · 대기 인원 · 카운트다운/대기 문구 · 피드백 ──
	local card = makeGlass(gui, "StatusCard", ui.LobbyStatusCardColor, ui.LobbyNeonStrokeColor, 14, 0.4)
	statusCard = card

	modeInfoLabel = makeLabel("ModeInfo", card, UDim2.fromOffset(12, 5), UDim2.fromOffset(212, 17), 14, ui.LobbySelectedColor)
	modeInfoLabel.Font = Enum.Font.GothamBlack
	modeInfoLabel.TextXAlignment = Enum.TextXAlignment.Left

	modeTaglineLabel = makeLabel("ModeTagline", card, UDim2.fromOffset(12, 22), UDim2.fromOffset(212, 12), 9, "#CBD5E1")
	modeTaglineLabel.TextXAlignment = Enum.TextXAlignment.Left

	waitingHeaderLabel = makeLabel("WaitingHeader", card, UDim2.fromOffset(12, 36), UDim2.fromOffset(212, 12), 11, ui.TextColor)
	waitingHeaderLabel.TextXAlignment = Enum.TextXAlignment.Left
	waitingHeaderLabel.Text = "대기 중 0 / 0명"

	countdownLabel = makeLabel("CountdownLabel", card, UDim2.fromOffset(12, 49), UDim2.fromOffset(212, 11), 10, ui.LobbyBoardHeaderColor)
	countdownLabel.TextXAlignment = Enum.TextXAlignment.Left
	countdownLabel.Text = ""

	feedbackLabel = makeLabel("FeedbackLabel", card, UDim2.fromOffset(12, 60), UDim2.fromOffset(212, 9), 9, ui.LobbyNeonStrokeColor)
	feedbackLabel.TextXAlignment = Enum.TextXAlignment.Left
	feedbackLabel.Text = ""

	-- ── 우하단 PLAY 버튼 (시안→블루 그라데이션 · 참여 중이면 빨간 "참여 취소") ──
	local play = Instance.new("TextButton")
	play.Name = "PlayButton"
	play.BackgroundColor3 = Color3.fromHex(ui.LobbyPlayButtonColor)
	play.BackgroundTransparency = 0
	play.BorderSizePixel = 0
	play.AutoButtonColor = true
	play.Font = Enum.Font.GothamBlack
	play.TextSize = 24
	play.TextScaled = true
	play.TextColor3 = Color3.fromHex(ui.LobbyPlayButtonTextColor)
	play.Text = Config.Lobby.PlayButtonText
	play.Parent = gui
	addCorner(play, 16)
	local gradient = Instance.new("UIGradient")
	gradient.Name = "PlayGradient"
	gradient.Rotation = 0
	pcall(function()
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHex(ui.LobbyPlayButtonColor)),
			ColorSequenceKeypoint.new(1, Color3.fromHex(ui.LobbyPlayButtonColor2)),
		})
	end)
	gradient.Parent = play
	playGradient = gradient
	playGlowStroke = addStroke(play, ui.LobbyNeonStrokeSecondaryColor, 2.2, 0.35)
	play.Activated:Connect(function()
		if localParticipant then
			send(Constants.LobbyActions.Leave, nil, "참여를 취소했습니다.")
		else
			send(Constants.LobbyActions.Play, { modeId = selectedMode }, "")
		end
	end)
	playButton = play

	-- ── 전적 팝업 (기본 숨김 · 화면 중앙 · 닫기 버튼 포함) ──
	local panel = makeGlass(gui, "RecordsPanel", ui.LobbyPanelColor, ui.LobbyNeonStrokeSecondaryColor, 16, 0.3)
	panel.BackgroundTransparency = 0.04
	panel.Visible = false
	recordsPanel = panel

	local recordsTitle = makeLabel(
		"RecordsTitle",
		panel,
		UDim2.fromOffset(16, 10),
		UDim2.fromOffset(250, 22),
		15,
		ui.LobbyNeonStrokeSecondaryColor
	)
	recordsTitle.TextXAlignment = Enum.TextXAlignment.Left
	recordsTitle.TextScaled = false
	recordsTitle.TextSize = 15
	recordsTitle.Text = "전적 — 이 서버 세션"

	local close = Instance.new("TextButton")
	close.Name = "RecordsClose"
	close.Position = UDim2.fromOffset(300, 10)
	close.Size = UDim2.fromOffset(64, 26)
	close.BackgroundColor3 = Color3.fromHex(ui.LobbySprintButtonColor)
	close.BorderSizePixel = 0
	close.AutoButtonColor = true
	close.Font = Enum.Font.GothamBold
	close.TextSize = 12
	close.TextColor3 = Color3.fromHex(ui.TextColor)
	close.Text = "닫기"
	close.Parent = panel
	addCorner(close, 8)
	addStroke(close, ui.LobbyNeonStrokeColor, 1, 0.6)
	close.Activated:Connect(function()
		click()
		setRecordsOpen(false)
	end)
	_recordsCloseButton = close

	local body = makeLabel("RecordsBody", panel, UDim2.fromOffset(16, 42), UDim2.fromOffset(348, 196), 12, ui.TextColor)
	body.TextScaled = false
	body.TextSize = 12
	body.TextWrapped = true
	body.RichText = true
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.Text = ""
	recordsBodyLabel = body

	refreshModeDisplay()
	refreshButtons()
	refreshSoundButton()
	refreshStatusLine()
	refreshScale()
	startPlayGlow()
	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)
	end
	print("[PulseClient] LobbyController 초기화 — 실내 네온 허브 로비 v6.3: PULSE 로고 배지 + 왼쪽 슬림 레일(연습장·전적·사운드) + 상태 카드(모드·대기 인원·카운트다운) + PLAY 그라데이션 버튼 + 전적 팝업 + 3D 현황판 갱신")
end

-- 서버 스냅샷을 화면에 반영합니다 (표시 전용 — 상태를 바꾸지 않음).
function LobbyController.updateState(state: Types.MatchState, localUserId: number): ()
	local modeId = state.ModeId
	if type(modeId) == "string" and Config.getMode(modeId) ~= nil then
		selectedMode = modeId
	end
	localParticipant = table.find(state.Participants, localUserId) ~= nil
	lastState = state
	lastLocalUserId = localUserId

	local header = waitingHeaderLabel
	if header ~= nil then
		header.Text = "대기 중 " .. tostring(state.PlayerCount) .. " / " .. tostring(state.MaxPlayers) .. "명"
	end

	if state.Phase == "Waiting" then
		if state.PlayerCount < state.MinPlayers then
			waitingStatusText = "참가자를 기다리는 중"
		else
			waitingStatusText = "곧 시작합니다"
		end
	elseif state.Phase == "Returning" then
		waitingStatusText = "로비로 돌아가는 중"
	else
		waitingStatusText = ""
	end

	refreshModeDisplay()
	refreshButtons()
	refreshStatusLine()
	refreshRecordsPanel()

	-- 3D 현황판(대기 현황 + 세션 기록 TOP 5) — 실제 스냅샷 데이터만 표시합니다.
	updateBoardText(buildBoardBody(state, localUserId))

	local anyState = state :: any
	if anyState.Phase == "Starting" or anyState.Phase == "Countdown" or anyState.Phase == "InProgress" then
		stopPlayGlow()
	elseif visible and not localParticipant then
		startPlayGlow()
	else
		stopPlayGlow()
	end
end

-- 카운트다운 문구 (seconds=nil이면 대기 상태 문구 또는 숨김). init.client가 남은 시간을 계산해 넘깁니다.
function LobbyController.setCountdown(seconds: number?): ()
	displayCountdownSeconds = seconds
	refreshStatusLine()
end

-- 터미널 발판 판정(0.2초 간격 호출) — 발판 안이면 그 모드만 선택 요청합니다(매치 자동 시작 없음).
-- 반환: 이번 호출에서 선택을 보냈거나 이미 그 모드로 선택된 상태면 모드 id, 아니면 nil.
function LobbyController.pollPortal(position: Vector3?, now: number): string?
	if not visible or position == nil then
		return nil
	end
	local modeId = Config.findLobbyPortal(position.X, position.Y, position.Z)
	if modeId == nil or modeId == selectedMode then
		-- 발판 밖이거나 이미 그 모드가 선택된 상태 — 요청을 보내지 않습니다(자동 시작 없음).
		return nil
	end
	-- 쿨다운: 터미널 사이를 지날 때 요청이 연달아 나가지 않게 합니다.
	if (now - lastPortalRequestAt) < Config.Lobby.PortalSelectCooldown then
		return nil
	end
	lastPortalRequestAt = now
	local sender = sendLobbyRequest
	if sender == nil then
		return nil
	end
	local ok, response = pcall(sender, Constants.LobbyActions.SelectMode, { modeId = modeId })
	if not ok or type(response) ~= "table" then
		return nil
	end
	if response.ok == true then
		selectedMode = modeId
		refreshModeDisplay()
		setFeedback(portalDisplayName(modeId) .. " 선택 — PLAY로 참가")
		return modeId
	end
	setFeedback(codeToMessage(tostring(response.code)))
	return nil
end

function LobbyController.setVisible(value: boolean): ()
	local gui = screenGui
	if gui ~= nil then
		gui.Enabled = value
	end
	if visible == value then
		return
	end
	visible = value
	if value then
		if not localParticipant then
			startPlayGlow()
		end
	else
		stopPlayGlow()
		setRecordsOpen(false)
	end
end

function LobbyController.isVisible(): boolean
	return visible
end

function LobbyController.getSelectedMode(): string
	return selectedMode
end

function LobbyController.isRecordsOpen(): boolean
	return recordsOpen
end

function LobbyController.toggleRecords(): boolean
	setRecordsOpen(not recordsOpen)
	return recordsOpen
end

function LobbyController.destroy(): ()
	stopPlayGlow()
	if viewportConnection ~= nil then
		viewportConnection:Disconnect()
		viewportConnection = nil
	end
	if screenGui ~= nil then
		screenGui:Destroy()
	end
	screenGui = nil
	uiScale = nil
	logoBadge = nil
	logoLabel = nil
	leftRail = nil
	statusCard = nil
	recordsPanel = nil
	modeInfoLabel = nil
	modeTaglineLabel = nil
	waitingHeaderLabel = nil
	countdownLabel = nil
	feedbackLabel = nil
	recordsBodyLabel = nil
	playButton = nil
	playGradient = nil
	practiceButton = nil
	recordsButton = nil
	soundButton = nil
	_recordsCloseButton = nil
	playGlowStroke = nil
	visible = false
	recordsOpen = false
	lastState = nil
	lastBoardText = ""
end

return LobbyController
