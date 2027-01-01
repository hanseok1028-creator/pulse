--!strict
--[[
	PULSE · PulseClient (LocalScript / StarterPlayerScripts.PulseClient/init.client.luau)
	────────────────────────────────────────────────────────────────────────
	클라이언트의 시작점입니다. Roblox가 각 플레이어의 클라이언트에서 자동으로 실행합니다.

	부팅 순서
	  1) Net.waitForServerReady() — 서버가 Remote를 다 만들 때까지 기다림
	  2) Remote 조회 (ActionRequest / ActionResponse / PlayerStateChanged / MatchStateChanged)
	  3) 컨트롤러 초기화: HudController → InputController → EffectsController
	  4) 서버 → 클라이언트 상태 수신을 HUD에 반영
	  5) ActionRequest로 "상태 요청"을 보내 1단계 원격 경로가 살아 있는지 확인

	역할 경계
	  · 클라이언트는 입력·화면·연출만 담당합니다.
	  · 에너지·피해·점수·매치 결과는 서버가 정하고, 클라이언트는 받아서 보여 주기만 합니다.
	  · 1단계에서는 게임 조작(이동·대시·발사)이 실제로 동작하지 않습니다.
	자식 ModuleScript:
	    InputController · HudController · EffectsController
]]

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

HudController.init()
InputController.init()
EffectsController.init()

-- ────────────────────────────── 4) 서버 → 클라이언트 반영 ──────────────────────────────

playerStateChanged.OnClientEvent:Connect(function(state: any)
	if type(state) ~= "table" then
		return
	end
	if type(state.energy) == "number" and type(state.maxEnergy) == "number" then
		HudController.setEnergy(state.energy, state.maxEnergy)
	end
	if type(state.shieldActive) == "boolean" then
		HudController.setShield(state.shieldActive)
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
	if response.code == Constants.Errors.NotImplemented then
		log("서버 요청 경로 확인 완료 — " .. tostring(response.action) .. " (실제 처리는 2단계 예정)")
	elseif response.ok ~= true then
		log("요청 거부 — " .. tostring(response.code))
	end
end)

-- ────────────────────────────── 5) 연결 확인용 상태 요청 ──────────────────────────────

actionRequest:FireServer({
	action = Constants.Actions.RequestState,
	clientTime = os.clock(),
})

HudController.setMatchInfo("PULSE v" .. Config.Version .. " · 1단계 HUD 뼈대")
log("1단계 구조 초기화 완료 — HUD 뼈대 · 입력 대기 · 연출 대기")
