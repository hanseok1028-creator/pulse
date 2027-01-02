--!strict
--[[
	PULSE · ResultController (Client / StarterPlayerScripts.PulseClient.ResultController)
	────────────────────────────────────────────────────────────────────────
	5단계: 경기 결과 화면을 그리는 클라이언트 컨트롤러입니다.

	· 표시 내용: 승리/패배/무승부(또는 연습 완료·경기 중단), 최종 점수(팀 점수 또는 개인 점수),
	  플레이어별 처치 수 · 사망 수 · 연속 처치(최고) · 점수, 로비 복귀 버튼, 다음 경기 버튼.
	· 결과는 서버가 보낸 MatchResult(또는 MatchState.Result)만 표시합니다. 승패 계산은 서버가 끝냈고
	  클라이언트는 자기(UserId) 기준으로 승리/패배/무승부 문구만 고릅니다.
	· 버튼은 LobbyRequest(ReturnToLobby · NextMatch)만 보냅니다. 상태 변경은 서버가 합니다.
	· 모바일 가로 화면(800×420)에서 잘리지 않게 패널 760×392 안에 배치하고 UIScale로 맞춥니다.
]]--

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Types = require(ReplicatedStorage.PulseShared.Types)

local ResultController = {}

export type SendLobbyRequestFn = (action: string, payload: { [string]: any }?) -> { [string]: any }
export type InitOptions = {
	sendLobbyRequest: SendLobbyRequestFn?,
	onButtonClick: (() -> ())?,
}

type RowWidgets = {
	Frame: Frame,
	Name: TextLabel,
	Team: TextLabel,
	Kills: TextLabel,
	Deaths: TextLabel,
	Streak: TextLabel,
	Score: TextLabel,
}

local MAX_ROWS = 8
-- 열 위치 (패널 760 안 · 합계 732)
local COL_NAME_X = 12
local COL_NAME_W = 236
local COL_TEAM_X = 254
local COL_TEAM_W = 72
local COL_KILLS_X = 332
local COL_KILLS_W = 64
local COL_DEATHS_X = 400
local COL_DEATHS_W = 64
local COL_STREAK_X = 468
local COL_STREAK_W = 136
local COL_SCORE_X = 608
local COL_SCORE_W = 130

local sendLobbyRequest: SendLobbyRequestFn? = nil
local onButtonClick: (() -> ())? = nil

local screenGui: ScreenGui? = nil
local uiScale: UIScale? = nil
local titleLabel: TextLabel? = nil
local subtitleLabel: TextLabel? = nil
local rows: { RowWidgets } = {}
local _returnButton: TextButton? = nil
local _nextButton: TextButton? = nil
local visible = false
local viewportConnection: RBXScriptConnection? = nil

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
	colorHex: string,
	align: Enum.TextXAlignment?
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
	label.TextXAlignment = if align ~= nil then align else Enum.TextXAlignment.Center
	label.Text = ""
	label.Parent = parent
	return label
end

local function formatTime(totalSeconds: number): string
	local safe = if type(totalSeconds) == "number" and totalSeconds == totalSeconds and totalSeconds > 0 then math.floor(totalSeconds + 0.5) else 0
	local minutes = math.floor(safe / 60)
	local seconds = safe % 60
	return string.format("%d:%02d", minutes, seconds)
end

local function teamText(teamId: string): string
	if teamId == "TeamA" then
		return "A팀"
	elseif teamId == "TeamB" then
		return "B팀"
	end
	return "-"
end

local function send(action: string): ()
	local clickHandler = onButtonClick
	if clickHandler ~= nil then
		pcall(clickHandler)
	end
	local sender = sendLobbyRequest
	if sender == nil then
		return
	end
	pcall(sender, action, nil)
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API
-- ────────────────────────────────────────────────────────────────

function ResultController.init(options: InitOptions?): ()
	if viewportConnection ~= nil then
		viewportConnection:Disconnect()
		viewportConnection = nil
	end
	if screenGui ~= nil then
		screenGui:Destroy()
		screenGui = nil
	end
	sendLobbyRequest = if options ~= nil then options.sendLobbyRequest else nil
	onButtonClick = if options ~= nil then options.onButtonClick else nil
	rows = {}
	visible = false

	local player = Players.LocalPlayer
	if player == nil then
		warn("[PulseClient] ResultController: LocalPlayer를 찾을 수 없어 결과 UI를 만들지 않습니다.")
		return
	end
	local playerGuiInstance = player:WaitForChild("PlayerGui")
	if not playerGuiInstance:IsA("PlayerGui") then
		warn("[PulseClient] ResultController: PlayerGui를 찾을 수 없어 결과 UI를 만들지 않습니다.")
		return
	end
	local playerGui = playerGuiInstance :: PlayerGui

	local gui = Instance.new("ScreenGui")
	gui.Name = "PulseResult"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 35
	gui.Enabled = false
	gui.Parent = playerGui
	screenGui = gui

	local scale = Instance.new("UIScale")
	scale.Parent = gui
	uiScale = scale

	local root = Instance.new("Frame")
	root.Name = "ResultPanel"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromOffset(760, 392)
	root.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyPanelColor)
	root.BackgroundTransparency = 0.1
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

	local titleWidget = makeLabel("ResultTitle", root, UDim2.fromOffset(14, 10), UDim2.fromOffset(732, 44), 40, Config.UI.TextColor)
	titleLabel = titleWidget
	local resultTitleStroke = Instance.new("UIStroke")
	resultTitleStroke.Name = "ResultTitleStroke"
	resultTitleStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	resultTitleStroke.Color = Color3.fromHex(Config.UI.EnergyColor)
	resultTitleStroke.Thickness = 2
	resultTitleStroke.Transparency = 0.35
	resultTitleStroke.Parent = titleWidget
	subtitleLabel = makeLabel("ResultSubtitle", root, UDim2.fromOffset(14, 56), UDim2.fromOffset(732, 22), 16, Config.UI.TextColor)

	-- 점수표 머리글
	local headerY = 86
	local headerColor = Config.UI.EnergyColor
	makeLabel("HeaderName", root, UDim2.fromOffset(COL_NAME_X, headerY), UDim2.fromOffset(COL_NAME_W, 18), 13, headerColor, Enum.TextXAlignment.Left).Text = "플레이어"
	makeLabel("HeaderTeam", root, UDim2.fromOffset(COL_TEAM_X, headerY), UDim2.fromOffset(COL_TEAM_W, 18), 13, headerColor).Text = "팀"
	makeLabel("HeaderKills", root, UDim2.fromOffset(COL_KILLS_X, headerY), UDim2.fromOffset(COL_KILLS_W, 18), 13, headerColor).Text = "처치"
	makeLabel("HeaderDeaths", root, UDim2.fromOffset(COL_DEATHS_X, headerY), UDim2.fromOffset(COL_DEATHS_W, 18), 13, headerColor).Text = "사망"
	makeLabel("HeaderStreak", root, UDim2.fromOffset(COL_STREAK_X, headerY), UDim2.fromOffset(COL_STREAK_W, 18), 13, headerColor).Text = "연속 처치(최고)"
	makeLabel("HeaderScore", root, UDim2.fromOffset(COL_SCORE_X, headerY), UDim2.fromOffset(COL_SCORE_W, 18), 13, headerColor).Text = "점수"

	-- 최대 8명 행
	local rowHeight = Config.UI.ResultRowHeight + 2
	for index = 1, MAX_ROWS do
		local frame = Instance.new("Frame")
		frame.Name = "ResultRow" .. tostring(index)
		frame.Position = UDim2.fromOffset(14, 110 + (index - 1) * (rowHeight + 2))
		frame.Size = UDim2.fromOffset(732, rowHeight)
		frame.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyButtonSecondaryColor)
		frame.BackgroundTransparency = 0.55
		frame.BorderSizePixel = 0
		frame.Visible = false
		frame.Parent = root
		addCorner(frame, 6)

		local nameLabel = makeLabel("Name", frame, UDim2.fromOffset(COL_NAME_X - 14, 0), UDim2.fromOffset(COL_NAME_W, rowHeight), 15, Config.UI.TextColor, Enum.TextXAlignment.Left)
		local teamLabel = makeLabel("Team", frame, UDim2.fromOffset(COL_TEAM_X - 14, 0), UDim2.fromOffset(COL_TEAM_W, rowHeight), 14, Config.UI.TextColor)
		local killsLabel = makeLabel("Kills", frame, UDim2.fromOffset(COL_KILLS_X - 14, 0), UDim2.fromOffset(COL_KILLS_W, rowHeight), 15, Config.UI.TextColor)
		local deathsLabel = makeLabel("Deaths", frame, UDim2.fromOffset(COL_DEATHS_X - 14, 0), UDim2.fromOffset(COL_DEATHS_W, rowHeight), 15, Config.UI.TextColor)
		local streakLabel = makeLabel("Streak", frame, UDim2.fromOffset(COL_STREAK_X - 14, 0), UDim2.fromOffset(COL_STREAK_W, rowHeight), 14, Config.UI.TextColor)
		local scoreLabel = makeLabel("Score", frame, UDim2.fromOffset(COL_SCORE_X - 14, 0), UDim2.fromOffset(COL_SCORE_W, rowHeight), 16, Config.UI.KillFeedColor)
		table.insert(rows, {
			Frame = frame,
			Name = nameLabel,
			Team = teamLabel,
			Kills = killsLabel,
			Deaths = deathsLabel,
			Streak = streakLabel,
			Score = scoreLabel,
		})
	end

	-- 버튼 (높이 54 — 터치하기 쉬운 크기)
	local back = Instance.new("TextButton")
	back.Name = "ReturnToLobbyButton"
	back.Position = UDim2.fromOffset(160, 326)
	back.Size = UDim2.fromOffset(210, 54)
	back.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyButtonSecondaryColor)
	back.BackgroundTransparency = 0.05
	back.BorderSizePixel = 0
	back.AutoButtonColor = true
	back.Font = Enum.Font.GothamBold
	back.TextSize = 20
	back.TextScaled = true
	back.TextColor3 = Color3.fromHex(Config.UI.TextColor)
	back.Text = "로비 복귀"
	back.Parent = root
	addCorner(back, 14)
	back.Activated:Connect(function()
		send(Constants.LobbyActions.ReturnToLobby)
	end)
	_returnButton = back

	local nextMatch = Instance.new("TextButton")
	nextMatch.Name = "NextMatchButton"
	nextMatch.Position = UDim2.fromOffset(390, 326)
	nextMatch.Size = UDim2.fromOffset(210, 54)
	nextMatch.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyButtonColor)
	nextMatch.BackgroundTransparency = 0.05
	nextMatch.BorderSizePixel = 0
	nextMatch.AutoButtonColor = true
	nextMatch.Font = Enum.Font.GothamBold
	nextMatch.TextSize = 20
	nextMatch.TextScaled = true
	nextMatch.TextColor3 = Color3.fromHex(Config.UI.PanelColor)
	nextMatch.Text = "다음 경기"
	nextMatch.Parent = root
	addCorner(nextMatch, 14)
	nextMatch.Activated:Connect(function()
		send(Constants.LobbyActions.NextMatch)
	end)
	_nextButton = nextMatch

	refreshScale()
	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)
	end
	print("[PulseClient] ResultController 초기화 — 결과 패널 760×392 (승패·점수표 8행·로비 복귀·다음 경기)")
end

-- 서버가 보낸 경기 결과를 화면에 표시합니다.
function ResultController.show(result: Types.MatchResult, localUserId: number): ()
	if type(result) ~= "table" or type(result.players) ~= "table" then
		return
	end
	local players = result.players :: { Types.ScoreboardEntry }

	local me: Types.ScoreboardEntry? = nil
	for _, entry in players do
		if entry.userId == localUserId then
			me = entry
			break
		end
	end

	-- 제목 · 색 (승리/패배/무승부/연습 완료/경기 중단)
	local titleText = ""
	local titleColorHex = Config.UI.TextColor
	if not result.ranked then
		if result.cancelled then
			titleText = "경기 중단"
			titleColorHex = Config.UI.ResultDrawColor
		else
			titleText = "연습 완료"
			titleColorHex = Config.UI.EnergyColor
		end
	elseif result.draw then
		titleText = "무승부"
		titleColorHex = Config.UI.ResultDrawColor
	else
		local won = false
		if result.winnerTeam ~= nil then
			won = me ~= nil and me.teamId == result.winnerTeam
		else
			won = table.find(result.winnerUserIds, localUserId) ~= nil
		end
		if won then
			titleText = "승리!"
			titleColorHex = Config.UI.ResultWinColor
		else
			titleText = "패배"
			titleColorHex = Config.UI.ResultLoseColor
		end
	end
	local title = titleLabel
	if title ~= nil then
		title.Text = titleText
		title.TextColor3 = Color3.fromHex(titleColorHex)
	end

	-- 부제: 모드 · 점수 · 경기 시간
	local subtitleText: string
	if not result.ranked then
		if result.cancelled then
			subtitleText = result.modeName .. " · 인원이 부족해 경기가 중단되었습니다"
		else
			subtitleText = result.modeName .. " · 자유 연습 (점수·시간 제한 없음) · 연습 시간 " .. formatTime(result.durationSeconds)
		end
	else
		local scoreText: string
		if result.winnerTeam ~= nil or next(result.teamScores) ~= nil then
			local myTeam = if me ~= nil then me.teamId else "TeamA"
			local enemyTeam = if myTeam == "TeamA" then "TeamB" else "TeamA"
			local teamScores = result.teamScores
			local allyScore = teamScores[myTeam] or 0
			local enemyScore = teamScores[enemyTeam] or 0
			scoreText = "우리 팀 " .. tostring(allyScore) .. " : " .. tostring(enemyScore) .. " 상대 팀"
		else
			local myScore = if me ~= nil then me.score else 0
			scoreText = "내 점수 " .. tostring(myScore) .. "점 · 최고 " .. tostring(result.topScore) .. "점"
		end
		subtitleText = result.modeName .. " · " .. scoreText .. " · 경기 시간 " .. formatTime(result.durationSeconds)
		if result.reason == "OpponentLeft" then
			subtitleText ..= " · 상대 이탈로 종료"
		end
	end
	local subtitle = subtitleLabel
	if subtitle ~= nil then
		subtitle.Text = subtitleText
	end

	-- 플레이어별 행 (서버가 정렬해 준 순서 그대로)
	for index = 1, MAX_ROWS do
		local widget = rows[index]
		if widget ~= nil then
			local entry = players[index]
			if entry ~= nil then
				widget.Frame.Visible = true
				widget.Name.Text = entry.displayName
				widget.Team.Text = teamText(entry.teamId)
				widget.Kills.Text = tostring(entry.kills)
				widget.Deaths.Text = tostring(entry.deaths)
				widget.Streak.Text = tostring(entry.maxStreak)
				widget.Score.Text = tostring(entry.score)
				if entry.userId == localUserId then
					widget.Frame.BackgroundColor3 = Color3.fromHex(Config.UI.EnergyColor)
					widget.Frame.BackgroundTransparency = 0.7
					widget.Name.TextColor3 = Color3.fromHex(Config.UI.EnergyColor)
				else
					widget.Frame.BackgroundColor3 = Color3.fromHex(Config.UI.LobbyButtonSecondaryColor)
					widget.Frame.BackgroundTransparency = 0.55
					widget.Name.TextColor3 = Color3.fromHex(Config.UI.TextColor)
				end
			else
				widget.Frame.Visible = false
			end
		end
	end

	ResultController.setVisible(true)
end

function ResultController.setVisible(value: boolean): ()
	visible = value
	local gui = screenGui
	if gui ~= nil then
		gui.Enabled = value
	end
end

function ResultController.hide(): ()
	ResultController.setVisible(false)
end

function ResultController.isVisible(): boolean
	return visible
end

function ResultController.destroy(): ()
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
	rows = {}
	_returnButton = nil
	_nextButton = nil
	visible = false
end

return ResultController
