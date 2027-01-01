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

local shieldActive = false
local wasShieldActive = false
local shieldActiveUntil = 0
local shieldCooldownUntil = 0

local chargingZoneId: string? = nil
local zoneRegenPerSecond = 0
local isCharging = false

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
		elseif not state.shieldActive and wasShieldActive then
			EffectsController.playShield(false)
		end
		wasShieldActive = state.shieldActive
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
	-- 3단계: 충전 구역 상태
	chargingZoneId = if type(state.chargingZoneId) == "string" then state.chargingZoneId else nil
	zoneRegenPerSecond = if type(state.zoneRegenPerSecond) == "number" then state.zoneRegenPerSecond else 0
	isCharging = state.isCharging == true
	HudController.setChargingZone(chargingZoneId, zoneRegenPerSecond, isCharging)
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

	if response.code == Constants.Errors.NotImplementedPhase3 then
		log("서버 요청 경로 확인 완료 — " .. tostring(action) .. " (4단계 예정)")
	elseif response.code == Constants.Errors.NotImplemented then
		log("서버 요청 경로 확인 완료 — " .. tostring(action) .. " (4단계 예정)")
	elseif response.ok ~= true then
		log("요청 거부 — " .. tostring(response.code))
	end
end)

-- ────────────────────────────── 5) 연결 확인용 상태 요청 ──────────────────────────────

sendAction(Constants.Actions.RequestState, nil)

HudController.setMatchInfo("PULSE v" .. Config.Version .. " · 3단계 에너지·실드·충전 구역")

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
end)

log(
	"3단계 초기화 완료 — "
		.. (if InputController.isMobile() then "모바일 조이스틱·점프·대시·실드 버튼" else "PC WASD·Shift 달리기·Q 대시·E 실드·Space 점프")
		.. " · 실드 "
		.. tostring(Config.Energy.ShieldCost)
		.. " ("
		.. tostring(Config.Energy.ShieldDurationSeconds)
		.. "초 유지 + "
		.. tostring(Config.Energy.ShieldCooldownSeconds)
		.. "초 대기) · 충전 구역 A 30/s · B/C 20/s"
)
