--!strict
--[[
	PULSE · PulseClient (LocalScript / StarterPlayerScripts.PulseClient/init.client.luau)
	────────────────────────────────────────────────────────────────────────
	클라이언트의 시작점입니다. Roblox가 각 플레이어의 클라이언트에서 자동으로 실행합니다.

	부팅 순서
	  1) Net.waitForServerReady() — 서버가 Remote를 다 만들 때까지 기다림
	  2) Remote 조회 (ActionRequest / ActionResponse / PlayerStateChanged / MatchStateChanged)
	  3) 컨트롤러 초기화: HudController → EffectsController → InputController(ActionRequest 전송 함수 주입)
	  4) 서버 → 클라이언트 상태 수신을 HUD·연출에 반영
	  5) RequestState로 서버 요청 경로(핸드셰이크) 확인 + 현재 상태 받기
	  6) 매 프레임: 이동 상태 문구(걷기/달리기/대시/공중), 대시 쿨다운, 실드 남은 시간·재사용 대기,
	     충전 구역 표시를 갱신

	3단계에서 실제로 도는 것
	  · PC: Shift → Sprint, Q → Dash, E → Shield 요청 / 모바일: 조이스틱·점프·대시·실드 버튼
	  · 서버 PlayerStateChanged(에너지·실드·실드 남은 시간·재사용 대기·충전 구역·달리기·대시·쿨다운)를 HUD에 표시
	  · 실드가 켜지는 순간 EffectsController.playShield(true), 꺼지는 순간 playShield(false),
	    실드 요청이 거부되면 playShieldDenied(code)
	  · 충전 구역 안이면 HUD에 "충전 중 (A +30/s)", 밖이면 숨김
	  · 에너지·실드·충전 가능 여부는 서버 값만 사용합니다(클라이언트가 임의로 바꾸지 않음).

	4단계에서 도는 것 (무기·전투·점수)
	  · PC 좌클릭 → Fire, 1/2/3 → SwitchWeapon / 모바일 공격 버튼·무기 칩
	  · ActionResponse Fire/SwitchWeapon → 발사 빔(EffectsController.playShot)·무기 표시 갱신
	  · CombatFeedback: Hit(히트마커+스파크) · Damaged(피격 알림) · ShieldBlocked(공격자 "실드에 막힘!",
	    방어자 "공격 방어!" + playShieldBlocked) · Eliminated(제거 폭발 + 처치 알림)
	  · KillFeed RemoteEvent → HUD 킬 피드(3줄 · 자동 페이드)
	  · PlayerStateChanged의 weaponId·charging·chargeRatio·chargeStage·attackState·kills/deaths/score/streak를
	    HUD(무기·공격 상태·충전 게이지·점수 기록)와 InputController(공격 버튼)에 반영

	자식 ModuleScript:
	    InputController · HudController · EffectsController
]]--

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Net = require(ReplicatedStorage.PulseShared.Net)

local InputController = require(script:WaitForChild("InputController"))
local HudController = require(script:WaitForChild("HudController"))
local EffectsController = require(script:WaitForChild("EffectsController"))
local LobbyController = require(script:WaitForChild("LobbyController"))
local ResultController = require(script:WaitForChild("ResultController"))
local SoundService = require(script:WaitForChild("SoundService"))
local AnimationController = require(script:WaitForChild("AnimationController"))
local CameraController = require(script:WaitForChild("CameraController"))

local function log(message: string): ()
	print("[PulseClient] " .. message)
end

-- ────────────────────────────── 1) 서버 준비 대기 ──────────────────────────────

local ready = Net.waitForServerReady(20)
if not ready then
	warn("[PulseClient] 서버 준비 신호를 받지 못했습니다. 서버 스크립트가 실행 중인지 Output 창을 확인하세요.")
end

-- ────────────────────────────── 2) Remote 조회 ──────────────────────────────

local actionRequest = Net.getRemoteEvent(Constants.Remotes.Events.ActionRequest)
local actionResponse = Net.getRemoteEvent(Constants.Remotes.Events.ActionResponse)
local playerStateChanged = Net.getRemoteEvent(Constants.Remotes.Events.PlayerStateChanged)
local matchStateChanged = Net.getRemoteEvent(Constants.Remotes.Events.MatchStateChanged)
local combatFeedback = Net.getRemoteEvent(Constants.Remotes.Events.CombatFeedback)
local killFeed = Net.getRemoteEvent(Constants.Remotes.Events.KillFeed)
-- 5단계: 경기 결과(서버 → 클라이언트) · 로비 요청(클라이언트 → 서버 RemoteFunction) · 매치 상태 조회
local matchResult = Net.getRemoteEvent(Constants.Remotes.Events.MatchResult)
local lobbyRequest = Net.getRemoteFunction(Constants.Remotes.Functions.LobbyRequest)
local getMatchState = Net.getRemoteFunction(Constants.Remotes.Functions.GetMatchState)

-- ────────────────────────────── 3) 컨트롤러 초기화 ──────────────────────────────

local function sendAction(action: string, payload: { [string]: any }?): ()
	actionRequest:FireServer({
		action = action,
		payload = payload,
		clientTime = os.clock(),
	})
end

local localPlayer = Players.LocalPlayer
local localUserId = if localPlayer ~= nil then localPlayer.UserId else 0

-- 5단계: 로비 요청 전송 (모드 선택 · PLAY · 참여 취소 · 로비 복귀 · 다음 경기)
local function sendLobbyRequest(action: string, payload: { [string]: any }?): { [string]: any }
	local ok, response = pcall(function()
		return lobbyRequest:InvokeServer({
			action = action,
			payload = payload,
			clientTime = os.clock(),
		})
	end)
	if not ok or type(response) ~= "table" then
		warn("[PulseClient] 로비 요청 실패 — " .. tostring(action) .. ": " .. tostring(response))
		return { ok = false, code = Constants.Errors.InvalidPayload }
	end
	return response :: { [string]: any }
end

-- 5~6단계: 현재 매치 스냅샷(콜백에서도 읽으므로 컨트롤러 초기화보다 먼저 선언합니다)
local currentMatchState: any = nil
local matchStateReceivedAt = 0

local function playButtonClick(): ()
	SoundService.play("ButtonClick")
end

HudController.init()
EffectsController.init()
SoundService.init()
AnimationController.init({
	onLanding = function(position: Vector3?)
		EffectsController.playLanding(position)
	end,
	onJump = function()
		-- 걷기·달리기·점프 기본 애니메이션은 Roblox Animate가 그대로 담당합니다(추가 연출 없음).
	end,
	onBound = function(character: Model)
		-- 캐릭터가 바뀌면(리스폰) 캐릭터에 붙은 연출을 정리하고, 경기 중이면 리스폰 이펙트를 보여줍니다.
		EffectsController.clearCharacterEffects()
		task.delay(0.25, function()
			if currentMatchState ~= nil and currentMatchState.Phase == "InProgress" then
				local rootInstance = character:FindFirstChild("HumanoidRootPart")
				if rootInstance ~= nil and rootInstance:IsA("BasePart") then
					EffectsController.playRespawn((rootInstance :: BasePart).Position)
				end
				SoundService.play("Respawn")
			end
		end)
	end,
})
InputController.init({ sendAction = sendAction })
LobbyController.init({ sendLobbyRequest = sendLobbyRequest, onButtonClick = playButtonClick })
ResultController.init({ sendLobbyRequest = sendLobbyRequest, onButtonClick = playButtonClick })

-- 6단계 수정(v0.6.1): 카메라를 항상 로컬 캐릭터 추적(Custom · CameraSubject = Humanoid)으로 연결하고,
-- CharacterAdded마다(리스폰·서버 LoadCharacter) 새 캐릭터로 다시 연결합니다. 로비 고정 카메라는 없습니다.
CameraController.bind(localPlayer)

-- 6단계: 로컬 캐릭터가 새로 생길 때마다(첫 스폰·리스폰) AnimationController를 다시 연결합니다.
if localPlayer ~= nil then
	if localPlayer.Character ~= nil then
		AnimationController.bindCharacter(localPlayer.Character)
	end
	localPlayer.CharacterAdded:Connect(function(character: Model)
		AnimationController.bindCharacter(character)
	end)
end

-- 5단계: 시작 상태 — 첫 매치 스냅샷이 오기 전까지 로비를 보여 줍니다.
-- 6단계 수정(v0.6.1): 로비에서도 이동(조이스틱·점프)은 허용하고 전투 입력·전투 HUD만 숨깁니다.
local initialPolicy = Config.getPhaseUiPolicy(Constants.MatchPhase.Idle)
HudController.setVisible(initialPolicy.HudVisible)
InputController.setVisible(initialPolicy.InputVisible)
InputController.setCombatEnabled(initialPolicy.CombatEnabled)
-- 6.3: 로비에서도 달리기(Sprint)를 허용합니다(전투 입력은 계속 차단).
InputController.setSprintEnabled(initialPolicy.SprintEnabled)
InputController.setLobbyLayout(initialPolicy.LobbyVisible)
InputController.setEnabled(initialPolicy.MovementEnabled)
LobbyController.setVisible(initialPolicy.LobbyVisible)
CameraController.ensureFollow()
-- 6.2: 로비(광장)일 때만 포탈 발판 판정을 돌립니다(0.2초 간격).
local lobbyVisibleNow = initialPolicy.LobbyVisible
local portalPollAccumulator = 0

-- ────────────────────────────── 4) 서버 → 클라이언트 반영 ──────────────────────────────

local energyCurrent = Config.Energy.Max
local wasDashing = false
local dashCooldownUntil = 0

local shieldActive = false
local wasShieldActive = false
local shieldActiveUntil = 0
local shieldCooldownUntil = 0

-- 6단계: 사운드·연출 전환 상태
local lastSeenPhase: string? = nil
local lastCountdownNumber: number? = nil
local lastResultKey: string? = nil
local chargeFullAnnounced = false
local chargeVisualShown = false
local lastZonePulse = false

local function getZoneColorHex(label: string?): string?
	if label == nil then
		return nil
	end
	local map = Config.getMap(Config.DefaultMap)
	if map ~= nil then
		for _, zone in map.EnergyZones do
			if zone.Label == label then
				return zone.Color
			end
		end
	end
	return nil
end

local function notifyResultSound(result: any): ()
	if type(result) ~= "table" then
		return
	end
	local key = tostring(result.modeId)
		.. "|"
		.. tostring(result.reason)
		.. "|"
		.. tostring(result.winnerTeam)
		.. "|"
		.. tostring(result.draw)
		.. "|"
		.. tostring(result.topScore)
		.. "|"
		.. tostring(result.durationSeconds)
	if key == lastResultKey then
		return
	end
	lastResultKey = key
	if result.ranked == true and result.draw ~= true then
		local won = false
		if result.winnerTeam ~= nil then
			if type(result.players) == "table" then
				for _, entry in result.players do
					if type(entry) == "table" and entry.userId == localUserId then
						won = entry.teamId == result.winnerTeam
						break
					end
				end
			end
		elseif type(result.winnerUserIds) == "table" then
			for _, uid in result.winnerUserIds do
				if uid == localUserId then
					won = true
					break
				end
			end
		end
		SoundService.play(if won then "Victory" else "Defeat")
	else
		SoundService.play("MatchEnd")
	end
end

local chargingZoneId: string? = nil
local zoneRegenPerSecond = 0
local isCharging = false

-- 4단계: 무기·공격 상태·점수
local serverWeaponId: string = Config.DefaultWeapon
local serverCharging = false
local serverChargeRatio = 0
local serverChargeStage = 0
local attackCooldownUntil = 0

playerStateChanged.OnClientEvent:Connect(function(state: any)
	if type(state) ~= "table" then
		return
	end
	if type(state.energy) == "number" and type(state.maxEnergy) == "number" then
		energyCurrent = state.energy
		HudController.setEnergy(state.energy, state.maxEnergy)
	end
	if type(state.shieldActive) == "boolean" then
		local now = os.clock()
		if type(state.shieldRemaining) == "number" then
			shieldActiveUntil = now + math.max(0, state.shieldRemaining)
		end
		if type(state.shieldCooldownRemaining) == "number" then
			shieldCooldownUntil = now + math.max(0, state.shieldCooldownRemaining)
		end
		shieldActive = state.shieldActive
		HudController.setShield(state.shieldActive)
		if state.shieldActive and not wasShieldActive then
			-- 서버가 실드를 켠 순간: 로컬 강조 (3D 구체는 서버가 모든 클라이언트에 복제)
			EffectsController.playShield(true)
			SoundService.play("ShieldActivate")
		elseif not state.shieldActive and wasShieldActive then
			EffectsController.playShield(false)
		end
		wasShieldActive = state.shieldActive
	end
	if type(state.dashing) == "boolean" then
		if state.dashing and not wasDashing then
			-- 서버가 대시를 승인해 상태가 "대시 중"으로 바뀐 순간 연출 (PC·모바일 공통)
			EffectsController.playDash()
			AnimationController.play("Dash")
			SoundService.play("Dash")
		end
		wasDashing = state.dashing
	end
	if type(state.dashCooldownRemaining) == "number" then
		local targetUntil = os.clock() + math.max(0, state.dashCooldownRemaining)
		if targetUntil > dashCooldownUntil then
			dashCooldownUntil = targetUntil
		end
	end
	-- 3단계: 충전 구역 상태
	chargingZoneId = if type(state.chargingZoneId) == "string" then state.chargingZoneId else nil
	zoneRegenPerSecond = if type(state.zoneRegenPerSecond) == "number" then state.zoneRegenPerSecond else 0
	isCharging = state.isCharging == true
	HudController.setChargingZone(chargingZoneId, zoneRegenPerSecond, isCharging)

	-- 4단계: 무기·충전·점수·쿨다운
	if type(state.weaponId) == "string" then
		serverWeaponId = state.weaponId
		InputController.setWeapon(state.weaponId)
		HudController.setWeapon(state.weaponId)
	end
	if type(state.charging) == "boolean" then
		serverCharging = state.charging
		if not serverCharging then
			serverChargeRatio = 0
			serverChargeStage = 0
		end
	end
	if type(state.chargeRatio) == "number" then
		serverChargeRatio = math.clamp(state.chargeRatio, 0, 1)
	end
	if type(state.chargeStage) == "number" then
		serverChargeStage = state.chargeStage
	end
	if type(state.attackCooldownRemaining) == "number" then
		local targetCooldownUntil = os.clock() + math.max(0, state.attackCooldownRemaining)
		if targetCooldownUntil > attackCooldownUntil then
			attackCooldownUntil = targetCooldownUntil
		end
	end
	if type(state.kills) == "number" and type(state.deaths) == "number" and type(state.score) == "number" then
		HudController.setScoreStats(
			state.kills,
			state.deaths,
			state.score,
			if type(state.streak) == "number" then state.streak else 0,
			if type(state.maxStreak) == "number" then state.maxStreak else 0
		)
	end
end)

-- ────────────────────────────── 4-1) 5단계: 매치 상태 → 로비/HUD/결과 화면 ──────────────────────────────

local function formatClock(totalSeconds: number): string
	local safe = if type(totalSeconds) == "number" and totalSeconds == totalSeconds and totalSeconds > 0 then math.floor(totalSeconds) else 0
	return string.format("%02d:%02d", math.floor(safe / 60), safe % 60)
end

local function buildMatchInfoText(state: any, countdown: number?, remainingOverride: number?): string
	local modeSpec = Config.getMode(state.ModeId)
	local modeName = if modeSpec ~= nil then modeSpec.DisplayName else tostring(state.ModeId)
	if state.Phase == "Starting" then
		return modeName .. " · 경기 준비"
	end
	if state.Phase == "Countdown" then
		local value = if countdown ~= nil then countdown else (tonumber(state.CountdownRemaining) or 0)
		return modeName .. " · " .. tostring(math.max(1, math.ceil(value))) .. "초 후 시작"
	end

	local scoreboard: any = state.Scoreboard
	local me: any = nil
	if type(scoreboard) == "table" then
		for _, entry in scoreboard do
			if type(entry) == "table" and entry.userId == localUserId then
				me = entry
				break
			end
		end
	end

	local scoreText: string
	if state.IsPractice == true then
		scoreText = "자유 연습"
	elseif modeSpec ~= nil and modeSpec.TeamCount > 0 then
		local myTeam = if me ~= nil and type(me.teamId) == "string" then me.teamId else "TeamA"
		local enemyTeam = if myTeam == "TeamA" then "TeamB" else "TeamA"
		local teamScores: any = state.TeamScores
		local allyScore = if type(teamScores) == "table" and type(teamScores[myTeam]) == "number" then teamScores[myTeam] else 0
		local enemyScore = if type(teamScores) == "table" and type(teamScores[enemyTeam]) == "number" then teamScores[enemyTeam] else 0
		scoreText = "우리 팀 " .. tostring(allyScore) .. " : " .. tostring(enemyScore) .. " 상대 팀"
	else
		local myScore = if me ~= nil and type(me.score) == "number" then me.score else 0
		local rank = 1
		if type(scoreboard) == "table" then
			for index, entry in scoreboard do
				if type(entry) == "table" and entry.userId == localUserId then
					rank = index
					break
				end
			end
		end
		scoreText = "점수 " .. tostring(myScore) .. " / " .. tostring(state.ScoreLimit) .. " · " .. tostring(rank) .. "위"
	end

	local timerText: string
	if state.IsPractice == true then
		timerText = "시간 제한 없음"
	else
		local remaining = if remainingOverride ~= nil then remainingOverride else (tonumber(state.RemainingSeconds) or 0)
		timerText = formatClock(remaining)
	end
	return modeName .. " · " .. timerText .. " · " .. scoreText
end

local lastHudMatchText = ""
local lastHudMatchShown = false
local lastHudCountdownText: string? = nil
local lastLobbyCountdownShown: number? = nil

local function setHudMatchStatus(visibleNow: boolean, text: string): ()
	if visibleNow ~= lastHudMatchShown or text ~= lastHudMatchText then
		lastHudMatchShown = visibleNow
		lastHudMatchText = text
		HudController.setMatchStatus(visibleNow, text)
	end
end

local function setHudCountdownText(text: string?): ()
	if text ~= lastHudCountdownText then
		lastHudCountdownText = text
		HudController.setCountdown(text)
	end
end

local function setLobbyCountdown(seconds: number?): ()
	local bucket: number? = nil
	if seconds ~= nil then
		bucket = math.max(0, math.ceil(seconds))
	end
	if bucket ~= lastLobbyCountdownShown then
		lastLobbyCountdownShown = bucket
		LobbyController.setCountdown(seconds)
	end
end

-- 서버 스냅샷 하나로 화면 상태(로비 · 경기 HUD · 결과)를 맞춥니다. 표시 전용 — 클라이언트가 상태를 바꾸지 않습니다.
local function applyMatchState(matchState: any): ()
	if type(matchState) ~= "table" then
		return
	end
	currentMatchState = matchState
	matchStateReceivedAt = os.clock()
	local phase = matchState.Phase

	-- 6단계 수정(v0.6.1): 단계별 화면·입력 전환은 Config.getPhaseUiPolicy 한 곳에서 정합니다.
	--   · Idle/Waiting/Returning(로비): 로비 UI + 자유 이동(전투 입력·전투 HUD 숨김)
	--   · Starting/Countdown: HUD 표시, 입력 잠금(서버 이동 고정) · InProgress: 이동·전투 입력 허용
	--   · Ended/Result: 결과 화면, 입력 차단
	local policy = Config.getPhaseUiPolicy(phase)
	lobbyVisibleNow = policy.LobbyVisible
	LobbyController.setVisible(policy.LobbyVisible)
	HudController.setVisible(policy.HudVisible)
	InputController.setVisible(policy.InputVisible)
	InputController.setCombatEnabled(policy.CombatEnabled)
	-- 6.3: 달리기 입력은 전투 입력과 분리 — 로비·경기 진행 중 켜짐, 카운트다운·결과에서는 꺼짐
	InputController.setSprintEnabled(policy.SprintEnabled)
	InputController.setLobbyLayout(policy.LobbyVisible)
	InputController.setEnabled(policy.MovementEnabled)
	if policy.CameraFollow then
		CameraController.ensureFollow()
	end

	if phase == "Starting" or phase == "Countdown" or phase == "InProgress" then
		ResultController.hide()
		if phase == "Countdown" then
			local countdown = tonumber(matchState.CountdownRemaining) or 0
			setHudCountdownText(tostring(math.max(1, math.ceil(countdown))))
		else
			setHudCountdownText(nil)
		end
		setHudMatchStatus(true, buildMatchInfoText(matchState, tonumber(matchState.CountdownRemaining), tonumber(matchState.RemainingSeconds)))
		setLobbyCountdown(nil)
	elseif phase == "Ended" or phase == "Result" then
		setHudCountdownText(nil)
		setHudMatchStatus(false, "")
		setLobbyCountdown(nil)
		if type(matchState.Result) == "table" then
			ResultController.show(matchState.Result, localUserId)
		end
	else
		-- Idle · Waiting · Returning: 로비 화면
		ResultController.hide()
		setHudCountdownText(nil)
		setHudMatchStatus(false, "")
		setLobbyCountdown(nil)
	end
	LobbyController.updateState(matchState, localUserId)

	local modeSpec = Config.getMode(matchState.ModeId)
	if modeSpec ~= nil then
		HudController.setMatchInfo("PULSE v" .. Config.Version .. " · " .. modeSpec.DisplayName .. " · " .. tostring(phase))
	end

	-- 6단계: 단계 전환에 따른 사운드(로비 BGM · 경기 시작 · 결과 승/패)와 연출 초기화
	if phase ~= lastSeenPhase then
		local lobbyPhase = phase == "Idle" or phase == "Waiting" or phase == "Returning"
		if lobbyPhase then
			SoundService.playMusic("LobbyBGM")
		else
			SoundService.stopMusic()
		end
		if phase == "InProgress" then
			SoundService.play("MatchStart")
		end
		if phase == "Starting" or phase == "Countdown" then
			lastResultKey = nil
		end
		if phase ~= "Countdown" then
			lastCountdownNumber = nil
		end
		lastSeenPhase = phase
	end
	if (phase == "Ended" or phase == "Result") and type(matchState.Result) == "table" then
		notifyResultSound(matchState.Result)
	end
end

matchStateChanged.OnClientEvent:Connect(function(matchState: any)
	applyMatchState(matchState)
end)

-- 5단계: 결과 알림(Result 진입) — 스냅샷의 Result와 같은 내용입니다(늦게 와도 결과 화면을 바로 표시).
matchResult.OnClientEvent:Connect(function(result: any)
	if type(result) == "table" then
		ResultController.show(result, localUserId)
		notifyResultSound(result)
	end
end)

actionResponse.OnClientEvent:Connect(function(response: any)
	if type(response) ~= "table" then
		return
	end
	local action = response.action

	if action == Constants.Actions.Dash then
		if response.ok == true then
			if type(response.dashCooldownRemaining) == "number" then
				dashCooldownUntil = math.max(dashCooldownUntil, os.clock() + response.dashCooldownRemaining)
			end
			log("대시 승인 — 거리 " .. tostring(response.distance) .. " studs")
		else
			EffectsController.playDashFailed(tostring(response.code))
			log("대시 거부 — " .. tostring(response.code))
		end
		return
	end

	if action == Constants.Actions.Sprint then
		if response.ok ~= true then
			log("달리기 요청 거부 — " .. tostring(response.code))
		end
		return
	end

	-- 3단계: 실드 요청 결과
	if action == Constants.Actions.Shield then
		if response.ok == true then
			if type(response.shieldRemaining) == "number" then
				shieldActiveUntil = os.clock() + math.max(0, response.shieldRemaining)
			end
			log("실드 승인 — 유지 " .. string.format("%.1f", tonumber(response.shieldRemaining) or 0) .. "초")
		else
			EffectsController.playShieldDenied(tostring(response.code))
			log("실드 거부 — " .. tostring(response.code))
		end
		return
	end

	if action == Constants.Actions.RequestState then
		if response.ok == true then
			log(
				"서버 요청 경로 확인 완료 — RequestState (에너지 "
					.. tostring(response.energy)
					.. " / "
					.. tostring(response.maxEnergy)
					.. ")"
			)
		end
		return
	end

	-- 4단계: 발사 결과 → 발사 빔 연출·기록
	if action == Constants.Actions.Fire then
		if response.ok == true then
			local firedWeapon = if type(response.weaponId) == "string" then response.weaponId else serverWeaponId
			if type(response.weaponId) == "string" then
				serverWeaponId = response.weaponId
				InputController.setWeapon(response.weaponId)
				HudController.setWeapon(response.weaponId)
			end
			if type(response.cooldownRemaining) == "number" then
				attackCooldownUntil = math.max(attackCooldownUntil, os.clock() + math.max(0, response.cooldownRemaining))
			end
			local origin: Vector3? = nil
			if localPlayer ~= nil and localPlayer.Character ~= nil then
				local root = localPlayer.Character:FindFirstChild("HumanoidRootPart")
				if root ~= nil and root:IsA("BasePart") then
					origin = (root :: BasePart).Position
				end
			end
			local direction: Vector3? = nil
			if typeof(response.direction) == "Vector3" then
				direction = response.direction :: Vector3
			end
			EffectsController.playShot(
				firedWeapon,
				origin,
				direction,
				if type(response.distance) == "number" then response.distance else nil
			)
			local fireKey = SoundService.getFireKey(firedWeapon)
			if fireKey ~= nil then
				SoundService.play(fireKey)
			end
			if response.blocked == true then
				log("발사 — 실드에 막힘 (" .. tostring(firedWeapon) .. ")")
			elseif response.hit == true then
				log("발사 명중 — 피해 " .. tostring(response.damage) .. (if response.killed == true then " · 처치!" else ""))
			else
				log("발사 — 빗나감 (" .. tostring(firedWeapon) .. ")")
			end
		elseif response.code ~= Constants.Errors.RateLimited then
			log("발사 거부 — " .. tostring(response.code))
		end
		return
	end

	if action == Constants.Actions.ChargeStart then
		if response.ok ~= true then
			InputController.cancelLocalCharge()
			log("충전 시작 거부 — " .. tostring(response.code))
		end
		return
	end

	if action == Constants.Actions.ChargeCancel then
		return
	end

	if action == Constants.Actions.SwitchWeapon then
		if response.ok == true then
			if type(response.weaponId) == "string" then
				serverWeaponId = response.weaponId
				InputController.setWeapon(response.weaponId)
				HudController.setWeapon(response.weaponId)
			end
			log("무기 교체 — " .. tostring(response.weaponId))
		else
			log("무기 교체 거부 — " .. tostring(response.code))
		end
		return
	end

	if response.code == Constants.Errors.NotImplementedPhase3 then
		log("서버 요청 경로 확인 완료 — " .. tostring(action) .. " (4단계 예정)")
	elseif response.code == Constants.Errors.NotImplemented then
		log("서버 요청 경로 확인 완료 — " .. tostring(action) .. " (4단계 예정)")
	elseif response.ok ~= true then
		log("요청 거부 — " .. tostring(response.code))
	end
end)

-- 4단계: 전투 피드백 (히트·피격·실드 차단/방어·처치 방송)
combatFeedback.OnClientEvent:Connect(function(feedback: any)
	if type(feedback) ~= "table" then
		return
	end
	local kind = feedback.kind
	local role = feedback.role
	local position: Vector3? = nil
	if typeof(feedback.position) == "Vector3" then
		position = feedback.position :: Vector3
	end

	if kind == "Hit" then
		if feedback.attackerUserId == localUserId then
			HudController.showHitMarker(false)
			EffectsController.playHit(position, if type(feedback.damage) == "number" then feedback.damage else 0)
			SoundService.play("Hit")
			AnimationController.play("Hit")
		end
	elseif kind == "Damaged" then
		if feedback.targetUserId == localUserId then
			local damageTaken = if type(feedback.damage) == "number" then feedback.damage else 0
			HudController.showNotice("피격! -" .. tostring(math.floor(damageTaken + 0.5)), Config.UI.DeathFeedColor, 1.2)
			EffectsController.playHitFlash()
			AnimationController.play("Hit")
		end
	elseif kind == "ShieldBlocked" then
		if role == "attacker" then
			HudController.showNotice("실드에 막힘!", Config.UI.ShieldBlockedColor, 1.4)
			EffectsController.playShieldBlocked(position)
			SoundService.play("ShieldBlocked")
		elseif role == "defender" then
			HudController.showNotice("공격 방어!", Config.UI.ShieldDefendColor, 1.4)
			EffectsController.playShieldBlocked(position)
			SoundService.play("ShieldBlocked")
		end
	elseif kind == "Eliminated" then
		EffectsController.playElimination(position)
		if feedback.attackerUserId == localUserId then
			HudController.showHitMarker(true)
			SoundService.play("Kill")
			local streak = if type(feedback.streak) == "number" then feedback.streak else 0
			local victimName = if type(feedback.victimName) == "string" then feedback.victimName else "상대"
			local text = "처치! " .. victimName
			if streak >= 2 then
				text ..= " · 연속 " .. tostring(streak) .. "!"
			end
			HudController.showNotice(text, Config.UI.KillFeedColor, 2.0)
		elseif feedback.targetUserId == localUserId then
			HudController.showNotice("탈락 — 곧 부활합니다", Config.UI.DeathFeedColor, 2.0)
		end
	end
end)

-- 4단계: 킬 피드 (모든 클라이언트)
killFeed.OnClientEvent:Connect(function(entry: any)
	HudController.addKillFeed(entry)
end)

-- ────────────────────────────── 5) 연결 확인용 상태 요청 ──────────────────────────────

sendAction(Constants.Actions.RequestState, nil)

-- 5단계: 현재 매치 스냅샷을 받아 로비/경기 화면을 맞춥니다.
task.spawn(function()
	local ok, state = pcall(function()
		return getMatchState:InvokeServer()
	end)
	if ok and type(state) == "table" then
		applyMatchState(state)
	end
end)

HudController.setMatchInfo("PULSE v" .. Config.Version .. " · 6단계 GRID · 매치")

-- ────────────────────────────── 6) 매 프레임 HUD 상태 갱신 ──────────────────────────────

RunService.RenderStepped:Connect(function(deltaSeconds: number)
	-- 6.3: 실내 허브 로비에서는 0.2초 간격으로 터미널 발판 안에 들어왔는지 확인해 그 모드만 선택합니다.
	--   (매치 자동 시작 없음 — 실제 참가는 PLAY 버튼만)
	portalPollAccumulator += deltaSeconds
	if portalPollAccumulator >= Config.Lobby.PortalTriggerInterval then
		portalPollAccumulator = 0
		if lobbyVisibleNow and localPlayer ~= nil and localPlayer.Character ~= nil then
			local portalRoot = localPlayer.Character:FindFirstChild("HumanoidRootPart")
			if portalRoot ~= nil and portalRoot:IsA("BasePart") then
				LobbyController.pollPortal((portalRoot :: BasePart).Position, os.clock())
			end
		end
	end

	-- 5단계: 매치 HUD(남은 시간 · 점수)와 카운트다운을 서버 스냅샷 + 경과 시간으로 갱신 (표시 전용)
	if currentMatchState ~= nil then
		local snapshotPhase = currentMatchState.Phase
		local elapsed = os.clock() - matchStateReceivedAt
		if snapshotPhase == "Countdown" then
			local countdown = math.max(0, (tonumber(currentMatchState.CountdownRemaining) or 0) - elapsed)
			local countdownNumber = math.max(1, math.ceil(countdown))
			setHudCountdownText(tostring(countdownNumber))
			setHudMatchStatus(true, buildMatchInfoText(currentMatchState, countdown, nil))
			setLobbyCountdown(countdown)
			-- 6단계: 카운트다운 숫자가 바뀔 때마다 알림음(3 → 2 → 1)
			if countdownNumber ~= lastCountdownNumber then
				lastCountdownNumber = countdownNumber
				SoundService.play("Countdown")
			end
		elseif snapshotPhase == "InProgress" then
			local remaining = math.max(0, (tonumber(currentMatchState.RemainingSeconds) or 0) - elapsed)
			setHudCountdownText(nil)
			setHudMatchStatus(true, buildMatchInfoText(currentMatchState, nil, remaining))
			setLobbyCountdown(nil)
		end
	end

	-- 6단계 수정(v0.6.1): 이동 상태 문구는 HUD에서 완전히 제거했습니다.
	local now = os.clock()

	-- 대시: 서버가 준 쿨다운 남은 시간과 현재 에너지로 가능 여부 판단
	local dashCooldownRemaining = math.max(0, dashCooldownUntil - now)
	local dashEnergyEnough = energyCurrent >= Config.Energy.DashCost
	HudController.setDashStatus(dashCooldownRemaining, dashEnergyEnough)
	InputController.setDashStatus(dashCooldownRemaining, dashEnergyEnough)

	-- 3단계 실드: 활성 중이면 남은 유지 시간, 아니면 재사용 대기 남은 시간 + 에너지(40) 충분 여부
	local shieldRemaining = if shieldActive then math.max(0, shieldActiveUntil - now) else 0
	local shieldCooldownRemaining = if shieldActive then 0 else math.max(0, shieldCooldownUntil - now)
	local shieldEnergyEnough = energyCurrent >= Config.Energy.ShieldCost
	HudController.setShieldStatus(shieldActive, shieldRemaining, shieldCooldownRemaining, shieldEnergyEnough)
	InputController.setShieldStatus(shieldActive, shieldRemaining, shieldCooldownRemaining, shieldEnergyEnough)

	-- 4단계: 무기·공격 상태·CHARGER 충전 게이지
	local weaponSpec = Config.getWeapon(serverWeaponId)
	local weaponEnergyCost = if weaponSpec ~= nil then weaponSpec.EnergyCost else 0
	local attackEnergyEnough = energyCurrent >= weaponEnergyCost
	local localChargingNow = InputController.isLocalCharging()
	local isChargingNow = serverCharging or localChargingNow
	local chargeRatio = 0
	if isChargingNow then
		chargeRatio = math.max(serverChargeRatio, InputController.getLocalChargeRatio())
		chargeRatio = math.clamp(chargeRatio, 0, 1)
	end
	local chargeStage = 0
	if isChargingNow then
		if chargeRatio >= Config.Combat.FullChargeRatio then
			chargeStage = 3
		elseif chargeRatio >= Config.Combat.ChargeStage2Ratio then
			chargeStage = 2
		elseif chargeRatio >= Config.Combat.ChargeStage1Ratio then
			chargeStage = 1
		end
		if serverCharging and serverChargeStage > chargeStage then
			chargeStage = serverChargeStage
		end
	end
	local attackCooldownRemaining = math.max(0, attackCooldownUntil - now)
	local attackStateNow: string
	if isChargingNow then
		attackStateNow = "charging"
	elseif attackCooldownRemaining > 0.05 then
		attackStateNow = "cooldown"
	elseif not attackEnergyEnough then
		attackStateNow = "noEnergy"
	else
		attackStateNow = "ready"
	end
	HudController.setAttackStatus(attackStateNow, attackCooldownRemaining, attackEnergyEnough)
	HudController.setChargeGauge(isChargingNow, chargeRatio, chargeStage)
	InputController.setAttackStatus(attackStateNow, attackCooldownRemaining, attackEnergyEnough, chargeRatio)

	-- 6단계: CHARGER 충전 발광(단계별 크기·색·완충 반짝임) · 완충 알림음 · 취소 시 즉시 제거
	if isChargingNow and serverWeaponId == "CHARGER" then
		local muzzleOrigin: Vector3? = nil
		if localPlayer ~= nil and localPlayer.Character ~= nil then
			local rootInstance = localPlayer.Character:FindFirstChild("HumanoidRootPart")
			if rootInstance ~= nil and rootInstance:IsA("BasePart") then
				local rootPart = rootInstance :: BasePart
				muzzleOrigin = rootPart.CFrame.Position + rootPart.CFrame.LookVector * Config.Effects.ChargeGlowDistance
			end
		end
		EffectsController.setChargeVisual(chargeRatio, chargeStage, muzzleOrigin)
		chargeVisualShown = true
		if chargeStage >= 3 and not chargeFullAnnounced then
			chargeFullAnnounced = true
			SoundService.play("ChargeReady")
		end
	else
		if chargeVisualShown then
			EffectsController.clearChargeVisual()
			chargeVisualShown = false
		end
		chargeFullAnnounced = false
	end

	-- 6단계: 충전 구역 안에서 충전 중일 때 내 발밑 펄스 링(지역 색)
	local zonePulseNow = isCharging and chargingZoneId ~= nil
	if zonePulseNow ~= lastZonePulse then
		lastZonePulse = zonePulseNow
		EffectsController.setZoneCharging(zonePulseNow, getZoneColorHex(chargingZoneId))
	end
end)

log(
	"6단계 초기화 완료 — "
		.. (if InputController.isMobile() then "모바일 조이스틱·점프·대시·실드·공격 버튼, 무기 칩" else "PC WASD·Shift 달리기·Q 대시·E 실드·좌클릭 공격·1/2/3 무기·Space 점프")
		.. " · 실드 "
		.. tostring(Config.Energy.ShieldCost)
		.. " ("
		.. tostring(Config.Energy.ShieldDurationSeconds)
		.. "초 유지 + "
		.. tostring(Config.Energy.ShieldCooldownSeconds)
		.. "초 대기) · 충전 구역 A 30/s · B/C 20/s · 무기 "
		.. tostring(#Config.WeaponOrder)
		.. "종(BLASTER 25 · RAPID 8 · CHARGER 20~60) · 매치 5단계(로비·모드 4종·카운트다운 "
		.. tostring(Config.Match.CountdownSeconds)
		.. "초·목표 15점·3분·결과 화면) · 6단계(사운드 "
		.. tostring(#Config.SoundKeys)
		.. "키 · 절차적 애니메이션 · 이펙트 풀 · 로비 3D 전시 무대)"
)
