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
	  6) 매 프레임: 이동 상태 문구(걷기/달리기/대시/공중)와 대시 쿨다운 표시를 갱신

	2단계에서 실제로 도는 것
	  · Shift → Sprint 요청, Q/대시 버튼 → Dash 요청 (InputController → sendAction)
	  · 서버 PlayerStateChanged(에너지·실드·달리기·대시·쿨다운)를 HUD에 표시
	  · 대시가 시작되면 EffectsController.playDash, 실패 응답이 오면 playDashFailed
	  · 에너지·대시 가능 여부는 서버 값만 사용합니다(클라이언트가 임의로 바꾸지 않음).

	자식 ModuleScript:
	    InputController · HudController · EffectsController
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Net = require(ReplicatedStorage.PulseShared.Net)

local InputController = require(script:WaitForChild("InputController"))
local HudController = require(script:WaitForChild("HudController"))
local EffectsController = require(script:WaitForChild("EffectsController"))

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

-- ────────────────────────────── 3) 컨트롤러 초기화 ──────────────────────────────

local function sendAction(action: string, payload: { [string]: any }?): ()
	actionRequest:FireServer({
		action = action,
		payload = payload,
		clientTime = os.clock(),
	})
end

local localPlayer = Players.LocalPlayer

local function getLocalHumanoid(): Humanoid?
	if localPlayer == nil then
		return nil
	end
	local character = localPlayer.Character
	if character == nil then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

HudController.init()
EffectsController.init()
InputController.init({ sendAction = sendAction })

-- ────────────────────────────── 4) 서버 → 클라이언트 반영 ──────────────────────────────

local energyCurrent = Config.Energy.Max
local serverSprinting = false
local serverDashing = false
local wasDashing = false
local dashCooldownUntil = 0

playerStateChanged.OnClientEvent:Connect(function(state: any)
	if type(state) ~= "table" then
		return
	end
	if type(state.energy) == "number" and type(state.maxEnergy) == "number" then
		energyCurrent = state.energy
		HudController.setEnergy(state.energy, state.maxEnergy)
	end
	if type(state.shieldActive) == "boolean" then
		HudController.setShield(state.shieldActive)
	end
	if type(state.sprinting) == "boolean" then
		serverSprinting = state.sprinting
	end
	if type(state.dashing) == "boolean" then
		serverDashing = state.dashing
		if state.dashing and not wasDashing then
			-- 서버가 대시를 승인해 상태가 "대시 중"으로 바뀐 순간 연출 (PC·모바일 공통)
			EffectsController.playDash()
		end
		wasDashing = state.dashing
	end
	if type(state.dashCooldownRemaining) == "number" then
		local targetUntil = os.clock() + math.max(0, state.dashCooldownRemaining)
		if targetUntil > dashCooldownUntil then
			dashCooldownUntil = targetUntil
		end
	end
end)

matchStateChanged.OnClientEvent:Connect(function(matchState: any)
	if type(matchState) ~= "table" then
		return
	end
	local modeId = matchState.ModeId
	if type(modeId) == "string" then
		local modeSpec = Config.getMode(modeId)
		if modeSpec ~= nil then
			HudController.setMatchInfo(modeSpec.DisplayName .. " · " .. tostring(matchState.Phase))
		end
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

	if response.code == Constants.Errors.NotImplemented then
		log("서버 요청 경로 확인 완료 — " .. tostring(action) .. " (3~4단계 예정)")
	elseif response.ok ~= true then
		log("요청 거부 — " .. tostring(response.code))
	end
end)

-- ────────────────────────────── 5) 연결 확인용 상태 요청 ──────────────────────────────

sendAction(Constants.Actions.RequestState, nil)

HudController.setMatchInfo("PULSE v" .. Config.Version .. " · 2단계 이동·대시")

-- ────────────────────────────── 6) 매 프레임 HUD 상태 갱신 ──────────────────────────────

RunService.RenderStepped:Connect(function()
	-- 이동 상태: 서버가 알려준 대시·달리기 여부 + 로컬 Humanoid의 공중 여부
	local humanoid = getLocalHumanoid()
	local airborne = humanoid ~= nil and humanoid.Health > 0 and humanoid.FloorMaterial == Enum.Material.Air

	local modeText: string
	if serverDashing then
		modeText = "이동: 대시"
	elseif airborne then
		modeText = "이동: 공중"
	elseif serverSprinting then
		modeText = "이동: 달리기"
	else
		modeText = "이동: 걷기"
	end
	HudController.setMovementState(modeText)

	local cooldownRemaining = math.max(0, dashCooldownUntil - os.clock())
	local hasEnoughEnergy = energyCurrent >= Config.Energy.DashCost
	HudController.setDashStatus(cooldownRemaining, hasEnoughEnergy)
	InputController.setDashStatus(cooldownRemaining, hasEnoughEnergy)
end)

log(
	"2단계 초기화 완료 — "
		.. (if InputController.isMobile() then "모바일 조이스틱·점프·대시 버튼" else "PC WASD·Shift 달리기·Q 대시·Space 점프")
		.. " · 대시 "
		.. tostring(Config.Dash.Speed)
		.. " studs/s × "
		.. tostring(Config.Dash.Duration)
		.. "초 (에너지 "
		.. tostring(Config.Energy.DashCost)
		.. ")"
)
