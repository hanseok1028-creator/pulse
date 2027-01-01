--!strict
--[[
	PULSE · EffectsController (Client / StarterPlayerScripts.PulseClient.EffectsController)
	────────────────────────────────────────────────────────────────────────
	펄스 색상 · 대시 · 실드 · 피격 · 무기 발사 같은 "보이는 연출"을 맡습니다.

	2단계에서 붙인 것 (외부 에셋 ID 없이 Roblox 기본 인스턴스만 사용)
	  · playDash(character?) — 대시 발동: 캐릭터에 펄스 색 Highlight(서서히 사라짐) +
	    HumanoidRootPart에 Trail(펄스 색, 0.25초 잔상)을 잠깐 붙였다가 정리합니다.
	  · playDashFailed(reason?) — 대시 실패(에너지 부족 · 쿨다운 · 벽 막힘 등):
	    캐릭터에 붉은 색 Highlight를 아주 짧게(0.18초) 번쩍여 가벼운 피드백을 줍니다.
	  · clear() — 위 연출로 만든 인스턴스를 모두 정리합니다.

	아직 하지 않는 것 (3~4단계)
	  · 실드 켜짐/꺼짐, 무기 발사 총구 섬광, 피격·제거 연출, 카메라 흔들림, 사운드

	원칙
	  · 연출은 "보이는 것"만 담당합니다. 피해량·에너지·점수 같은 게임 값은 절대 바꾸지 않습니다.
	  · 연출이 실패해도 게임 진행에는 영향이 없어야 합니다(pcall + nil 확인).
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)

local EffectsController = {}

local pulseColor: Color3 = Color3.fromHex(Config.Appearance.DefaultPulseColor)
local initialized = false
local activeInstances: { Instance } = {}

-- ────────────────────────────────────────────────────────────────
-- 내부 도우미
-- ────────────────────────────────────────────────────────────────

local function getLocalCharacter(): Model?
	local player = Players.LocalPlayer
	if player == nil then
		return nil
	end
	return player.Character
end

local function track(instance: Instance): Instance
	table.insert(activeInstances, instance)
	return instance
end

local function destroyLater(instance: Instance, delaySeconds: number): ()
	task.delay(delaySeconds, function()
		if instance.Parent ~= nil then
			instance:Destroy()
		end
		local index = table.find(activeInstances, instance)
		if index ~= nil then
			table.remove(activeInstances, index)
		end
	end)
end

local function fadeOutAndDestroy(instance: Instance, duration: number, goals: { [string]: any }): ()
	local tween = TweenService:Create(instance, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goals)
	tween:Play()
	destroyLater(instance, duration + 0.05)
end

local function makeHighlight(character: Model, name: string, color: Color3, fillTransparency: number): Highlight?
	local ok, result = pcall(function()
		local highlight = Instance.new("Highlight")
		highlight.Name = name
		highlight.Adornee = character
		highlight.FillColor = color
		highlight.OutlineColor = color
		highlight.FillTransparency = fillTransparency
		highlight.OutlineTransparency = 0.1
		highlight.Parent = character
		return highlight
	end)
	if not ok then
		warn("[PulseClient] EffectsController: Highlight 생성 실패 — " .. tostring(result))
		return nil
	end
	return track(result :: Highlight) :: Highlight
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 초기화 · 펄스 색상
-- ────────────────────────────────────────────────────────────────

function EffectsController.init(): ()
	pulseColor = Color3.fromHex(Config.Appearance.DefaultPulseColor)
	activeInstances = {}
	initialized = true
	print(
		"[PulseClient] EffectsController 초기화 — 펄스 색상 "
			.. EffectsController.getPulseColorHex()
			.. " (대시 Highlight·Trail 연출 준비 완료)"
	)
end

function EffectsController.isInitialized(): boolean
	return initialized
end

-- "#RRGGBB" 형식만 허용합니다. 잘못된 값이면 false를 돌려주고 기존 색을 유지합니다.
function EffectsController.setPulseColor(hex: string): boolean
	if string.match(hex, "^#%x%x%x%x%x%x$") == nil then
		return false
	end
	pulseColor = Color3.fromHex(hex)
	return true
end

function EffectsController.getPulseColor(): Color3
	return pulseColor
end

function EffectsController.getPulseColorHex(): string
	return string.format(
		"#%02X%02X%02X",
		math.floor(pulseColor.R * 255 + 0.5),
		math.floor(pulseColor.G * 255 + 0.5),
		math.floor(pulseColor.B * 255 + 0.5)
	)
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 2단계 대시 연출
-- ────────────────────────────────────────────────────────────────

-- 대시 발동 연출: 펄스 색 Highlight 페이드 + HumanoidRootPart에 Trail 잔상.
function EffectsController.playDash(character: Model?): ()
	if not initialized then
		return
	end
	local target = if character ~= nil then character else getLocalCharacter()
	if target == nil then
		return
	end

	local dashDuration = Config.Dash.Duration

	-- 1) 펄스 색 Highlight (대시 시간 + 살짝 여운)
	local highlight = makeHighlight(target, "PulseDashHighlight", pulseColor, 0.35)
	if highlight ~= nil then
		fadeOutAndDestroy(highlight, dashDuration + 0.12, { FillTransparency = 1, OutlineTransparency = 1 })
	end

	-- 2) Trail 잔상 (Attachment 2개 + Trail, 대시 시간 + 0.35초 뒤 정리)
	local ok, err = pcall(function()
		local root = target:FindFirstChild("HumanoidRootPart")
		if root == nil or not root:IsA("BasePart") then
			return
		end
		if root:FindFirstChild("PulseDashTrail") ~= nil then
			return
		end

		local top = Instance.new("Attachment")
		top.Name = "PulseDashAttachTop"
		top.Position = Vector3.new(0, 1.5, 0)
		top.Parent = root

		local bottom = Instance.new("Attachment")
		bottom.Name = "PulseDashAttachBottom"
		bottom.Position = Vector3.new(0, -1.5, 0)
		bottom.Parent = root

		local trail = Instance.new("Trail")
		trail.Name = "PulseDashTrail"
		trail.Attachment0 = top
		trail.Attachment1 = bottom
		trail.Color = ColorSequence.new(pulseColor)
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(0.6, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.Lifetime = 0.25
		trail.LightEmission = 0.8
		trail.Parent = root

		track(top)
		track(bottom)
		track(trail)

		local cleanupDelay = dashDuration + 0.4
		task.delay(cleanupDelay, function()
			for _, instance in { trail, top, bottom } do
				if instance.Parent ~= nil then
					instance:Destroy()
				end
				local index = table.find(activeInstances, instance)
				if index ~= nil then
					table.remove(activeInstances, index)
				end
			end
		end)
	end)
	if not ok then
		warn("[PulseClient] EffectsController: 대시 Trail 생성 실패 — " .. tostring(err))
	end
end

-- 대시 실패(에너지 부족 · 쿨다운 · 벽 막힘 · 방향 오류 등) 가벼운 피드백: 붉은 Highlight 짧게.
function EffectsController.playDashFailed(_reason: string?): ()
	if not initialized then
		return
	end
	local target = getLocalCharacter()
	if target == nil then
		return
	end
	local denyColor = Color3.fromHex(Config.UI.EnergyLowColor)
	local highlight = makeHighlight(target, "PulseDashDenied", denyColor, 0.45)
	if highlight ~= nil then
		highlight.OutlineTransparency = 0.1
		fadeOutAndDestroy(highlight, 0.18, { FillTransparency = 1, OutlineTransparency = 1 })
	end
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 3~4단계에서 구현할 연출 (시그니처만 유지)
-- ────────────────────────────────────────────────────────────────

-- 실드 켜짐/꺼짐 연출
function EffectsController.playShield(_active: boolean, _position: Vector3?): ()
	-- 3단계: 구형 Highlight/Beam과 펄스 색광을 켜고 끕니다.
end

-- 무기 발사 연출
function EffectsController.playShot(_weaponId: string, _origin: Vector3?, _direction: Vector3?): ()
	-- 3단계: 무기별 총구 섬광·빔(블래스터/래피드/차저 느낌 구분)을 그립니다.
end

-- 피격 연출
function EffectsController.playHit(_position: Vector3?, _damage: number?): ()
	-- 3단계: 피격 지점 파문·화면 가장자리 표시를 보여 줍니다.
end

-- 제거(킬) 연출
function EffectsController.playElimination(_position: Vector3?): ()
	-- 3단계: 펄스 색상 폭발 파티클을 재생합니다.
end

-- 카메라 흔들림 (피격·대시·제거 시)
function EffectsController.shakeCamera(_intensity: number, _duration: number): ()
	-- 3단계: 카메라 오프셋을 짧게 흔듭니다.
end

-- 진행 중인 연출을 모두 정리합니다.
function EffectsController.clear(): ()
	for _, instance in activeInstances do
		if instance.Parent ~= nil then
			instance:Destroy()
		end
	end
	activeInstances = {}
end

return EffectsController
