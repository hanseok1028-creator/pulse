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

	아직 하지 않는 것 (4단계)
	  · 무기 발사 총구 섬광, 피격·제거 연출, 카메라 흔들림, 사운드

	3단계에서 붙인 것 (실드 로컬 강조 훅 · 선택적)
	  · 3D 실드 구체는 서버 ShieldVisualService가 캐릭터에 부착해 모든 클라이언트에 복제됩니다.
	    여기서는 추가로 내 캐릭터에만 짧은 강조를 넣습니다.
	  · playShield(active, position?) — 켜짐(true): 실드 색 Highlight + 펄스 색 테두리 페이드 /
	    꺼짐(false): 얇은 마무리 강조
	  · playShieldDenied(reason?) — 실드 요청 거부(에너지 부족 · 쿨다운 · 이미 활성 등): 붉은 Highlight
	  · playShieldBlocked(position?) — 실드에 막힌 공격 피드백: 위치에 실드 색 소구가 잠깐 번쩍

	4단계에서 붙인 것 (무기 발사 · 피격 · 제거 — 모두 Roblox 기본 Part, 외부 에셋 ID 없음)
	  · playShot(weaponId, origin?, direction?, distance?) — 무기별 색(TracerColor)·굵기(TracerWidth)가
	    다른 빔(Part 페이드) + 총구 섬광. 유지 시간은 TracerLifetime, 거리는 서버 판정 거리(최대 Range).
	  · playHit(position?, damage?) — 타격 지점에 피해량에 비례하는 짧은 히트 스파크(Neon 구).
	  · playElimination(position?) — 제거 지점에 펄스 색 폭발(큰 Neon 구).
	  · playShieldBlocked(position?) — 실드 차단 피드백(기존 함수를 init.client가 실제로 호출).

	아직 하지 않는 것
	  · 카메라 흔들림(shakeCamera — 카메라 스크립트와 충돌을 피하려고 비워 둠), 사운드

	원칙
	  · 연출은 "보이는 것"만 담당합니다. 피해량·에너지·점수 같은 게임 값은 절대 바꾸지 않습니다.
	  · 연출이 실패해도 게임 진행에는 영향이 없어야 합니다(pcall + nil 확인).
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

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
			.. " (대시 Highlight·Trail, 실드 강조 훅, 발사 빔·히트 스파크·제거 연출 준비 완료)"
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
-- 공개 API: 4단계에서 구현할 연출 (시그니처만 유지)
-- ────────────────────────────────────────────────────────────────

-- 실드 켜짐/꺼짐 로컬 강조 (3단계). 3D 구체 자체는 서버 ShieldVisualService가 모든 클라이언트에 복제합니다.
--   active = true  → 실드 색 Highlight + 펄스 색 테두리 페이드아웃(0.35초)
--   active = false → 실드 색 Highlight 짧은 마무리(0.2초)
function EffectsController.playShield(active: boolean, _position: Vector3?): ()
	if not initialized then
		return
	end
	local target = getLocalCharacter()
	if target == nil then
		return
	end
	local shieldColor = Color3.fromHex(Config.UI.ShieldColor)
	local highlight = makeHighlight(target, "PulseShieldHighlight", shieldColor, 0.7)
	if highlight == nil then
		return
	end
	if active then
		highlight.OutlineColor = pulseColor
		fadeOutAndDestroy(highlight, 0.35, { FillTransparency = 1, OutlineTransparency = 1 })
	else
		fadeOutAndDestroy(highlight, 0.2, { FillTransparency = 1, OutlineTransparency = 1 })
	end
end

-- 실드 요청 거부(에너지 부족 · 쿨다운 · 이미 활성 등) 가벼운 피드백: 붉은 Highlight 짧게.
function EffectsController.playShieldDenied(_reason: string?): ()
	if not initialized then
		return
	end
	local target = getLocalCharacter()
	if target == nil then
		return
	end
	local denyColor = Color3.fromHex(Config.UI.EnergyLowColor)
	local highlight = makeHighlight(target, "PulseShieldDenied", denyColor, 0.45)
	if highlight ~= nil then
		highlight.OutlineTransparency = 0.1
		fadeOutAndDestroy(highlight, 0.18, { FillTransparency = 1, OutlineTransparency = 1 })
	end
end

-- 실드에 막힌 공격 피드백(3단계): 위치가 있으면 그 지점에 실드 색 소구가 잠깐 번졌다 사라집니다.
-- 위치가 없으면 내 캐릭터에 실드 색 Highlight.
function EffectsController.playShieldBlocked(position: Vector3?): ()
	if not initialized then
		return
	end
	local shieldColor = Color3.fromHex(Config.UI.ShieldColor)
	if position == nil then
		local target = getLocalCharacter()
		if target == nil then
			return
		end
		local highlight = makeHighlight(target, "PulseShieldBlocked", shieldColor, 0.5)
		if highlight ~= nil then
			fadeOutAndDestroy(highlight, 0.22, { FillTransparency = 1, OutlineTransparency = 1 })
		end
		return
	end
	local ok, err = pcall(function()
		local burst = Instance.new("Part")
		burst.Name = "PulseShieldBlockedBurst"
		burst.Shape = Enum.PartType.Ball
		burst.Size = Vector3.new(2.6, 2.6, 2.6)
		burst.Position = position
		burst.Anchored = true
		burst.CanCollide = false
		burst.CanTouch = false
		burst.CanQuery = false
		burst.CastShadow = false
		burst.Material = Enum.Material.Neon
		burst.Color = shieldColor
		burst.Transparency = 0.25
		burst.Parent = Workspace
		track(burst)
		fadeOutAndDestroy(burst, 0.25, { Transparency = 1 })
	end)
	if not ok then
		warn("[PulseClient] EffectsController: 실드 차단 연출 실패 — " .. tostring(err))
	end
end

-- 4단계: 위치에 짧게 번지는 Neon 구를 만듭니다(히트 스파크·제거 연출·실드 차단 공용).
local function spawnBurst(name: string, position: Vector3, size: number, color: Color3, transparency: number, duration: number): ()
	local ok, err = pcall(function()
		local burst = Instance.new("Part")
		burst.Name = name
		burst.Shape = Enum.PartType.Ball
		burst.Size = Vector3.new(size, size, size)
		burst.Position = position
		burst.Anchored = true
		burst.CanCollide = false
		burst.CanTouch = false
		burst.CanQuery = false
		burst.CastShadow = false
		burst.Material = Enum.Material.Neon
		burst.Color = color
		burst.Transparency = transparency
		burst.Parent = Workspace
		track(burst)
		fadeOutAndDestroy(burst, duration, { Transparency = 1 })
	end)
	if not ok then
		warn("[PulseClient] EffectsController: 버스트 연출 실패 — " .. tostring(err))
	end
end

-- 4단계: 무기 발사 연출 — 무기별 색·굵기의 빔(Part) + 총구 섬광.
-- origin/direction은 서버 응답의 판정 방향, distance는 서버가 계산한 명중/벽 거리(최대 Range).
function EffectsController.playShot(weaponId: string, origin: Vector3?, direction: Vector3?, distance: number?): ()
	if not initialized then
		return
	end
	local spec = Config.getWeapon(weaponId)
	if spec == nil then
		return
	end

	local startPos = origin
	if startPos == nil then
		local character = getLocalCharacter()
		local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if root ~= nil and root:IsA("BasePart") then
			startPos = (root :: BasePart).Position
		end
	end
	if startPos == nil then
		return
	end
	local start: Vector3 = startPos :: Vector3

	local dir = direction
	if dir == nil or dir.Magnitude < 0.01 then
		local camera = Workspace.CurrentCamera
		dir = if camera ~= nil then camera.CFrame.LookVector else Vector3.new(0, 0, -1)
	end
	local unit = (dir :: Vector3).Unit
	local rawLength = if distance ~= nil then distance else spec.Range
	local length = math.clamp(rawLength, 1, spec.Range)
	local endPos = start + unit * length
	local color = Color3.fromHex(spec.TracerColor)

	local ok, err = pcall(function()
		local tracer = Instance.new("Part")
		tracer.Name = "PulseTracer_" .. weaponId
		tracer.Anchored = true
		tracer.CanCollide = false
		tracer.CanTouch = false
		tracer.CanQuery = false
		tracer.CastShadow = false
		tracer.Material = Enum.Material.Neon
		tracer.Color = color
		tracer.Transparency = 0.1
		tracer.Size = Vector3.new(spec.TracerWidth, spec.TracerWidth, length)
		tracer.CFrame = CFrame.new((start + endPos) / 2, endPos)
		tracer.Parent = Workspace
		track(tracer)
		fadeOutAndDestroy(tracer, spec.TracerLifetime, { Transparency = 1 })
	end)
	if not ok then
		warn("[PulseClient] EffectsController: 발사 빔 생성 실패 — " .. tostring(err))
	end
	spawnBurst("PulseMuzzleFlash", start, spec.TracerWidth * 3, color, 0.2, spec.TracerLifetime * 0.8)
end

-- 4단계: 피격 연출 — 타격 위치에 피해량에 비례하는 짧은 스파크.
function EffectsController.playHit(position: Vector3?, damage: number?): ()
	if not initialized or position == nil then
		return
	end
	local damageValue = if type(damage) == "number" then damage else 0
	local size = 1.2 + math.clamp(damageValue / 60, 0, 1) * 1.8
	spawnBurst("PulseHitSpark", position, size, Color3.fromHex(Config.UI.HitMarkerColor), 0.15, 0.18)
end

-- 4단계: 제거(킬) 연출 — 펄스 색 폭발.
function EffectsController.playElimination(position: Vector3?): ()
	if not initialized or position == nil then
		return
	end
	spawnBurst("PulseEliminationBurst", position, 4.2, pulseColor, 0.2, 0.4)
	spawnBurst("PulseEliminationCore", position, 2.0, Color3.fromHex(Config.UI.KillFeedColor), 0.05, 0.25)
end

-- 카메라 흔들림 (아직 구현하지 않음 — Roblox CameraModule과 충돌을 피하려고 비워 둡니다)
function EffectsController.shakeCamera(_intensity: number, _duration: number): ()
	-- 카메라 CFrame을 직접 흔드는 방식은 기본 카메라 스크립트와 충돌할 수 있어 보류합니다.
	-- 피격·처치 연출은 playHit · playElimination의 스파크/폭발로 대신합니다.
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
