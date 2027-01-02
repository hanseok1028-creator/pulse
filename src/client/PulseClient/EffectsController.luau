--!strict
--[[
	PULSE · EffectsController (Client / StarterPlayerScripts.PulseClient.EffectsController)
	────────────────────────────────────────────────────────────────────────
	6단계: 펄스 색상 · 대시 · 실드 · 피격 · 무기 발사 · 충전 · 충전 구역 같은 "보이는 연출"을
	맡습니다. 외부 에셋 없이 Roblox 기본 Part/TweenService/ScreenGui만 사용합니다.

	6단계에서 새로 한 것
	  · 이펙트 파트 풀 — 빔·구(球)·링·잔상 파트를 새로 만들지 않고 재사용합니다.
	      동시 활성 상한 Config.Effects.MaxActiveParts(40) · 풀 총량 Config.Effects.PoolPartBudget(56).
	      한도를 넘으면 새 이펙트를 그리지 않고 버립니다(모바일 보호). TweenService로 투명도 정리.
	  · 먼 거리 컷오프 — 카메라에서 Config.Effects.CutoffDistance(240 studs) 넘게 먼 이펙트는 생략.
	  · BLASTER 발사 빔+총구 섬광 / RAPID 짧고 가는 연속 빔(카메라 흔들림 없음) /
	    CHARGER 강한 빔+링·큰 총구 섬광, 충전 중 발광(setChargeVisual: 단계별 크기·색·반짝임),
	    충전 취소·발사 시 자연스럽게 제거(clearChargeVisual).
	  · 대시: Trail(캐릭터당 1개 재사용) + 짧은 잔상 파트(Config.Effects.DashAfterimageCount개).
	  · 실드: 발동 확장 링 / 종료 축소·페이드 링 / 차단 파문 링.
	  · 피격: 화면 가장자리 붉은 플래시(playHitFlash) · 착지 먼지 링(playLanding) · 리스폰 링(playRespawn).
	  · 충전 구역: 내 발밑 펄스 링(setZoneCharging).
	  · 캐릭터가 바뀌면(리스폰) clearCharacterEffects로 캐릭터에 붙인 연출을 정리합니다.

	원칙
	  · 연출은 "보이는 것"만 담당합니다. 피해량·에너지·점수 같은 게임 값은 절대 바꾸지 않습니다.
	  · 모든 연출은 서버 판정(발사·명중·피격·처치 피드백)을 받은 뒤에만 그립니다.
	  · 연출이 실패해도 게임 진행에는 영향이 없어야 합니다(pcall + nil 확인).
	  · 카메라 흔들림은 넣지 않습니다(특히 RAPID 연사 중 — Config.Effects.RapidCameraShake = false).
]]--

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)

local EffectsController = {}

type PoolEntry = {
	Part: Part,
	InUse: boolean,
	Generation: number,
}

type Stats = {
	created: number,
	pooledReuses: number,
	droppedByBudget: number,
	cutoff: number,
	shots: number,
	hits: number,
	rings: number,
	failed: number,
}

local pulseColor: Color3 = Color3.fromHex(Config.Appearance.DefaultPulseColor)
local initialized = false
local activeInstances: { Instance } = {}
local pools: { [string]: { PoolEntry } } = {}
local totalCreated = 0
local activeCount = 0
local stats: Stats = {
	created = 0,
	pooledReuses = 0,
	droppedByBudget = 0,
	cutoff = 0,
	shots = 0,
	hits = 0,
	rings = 0,
	failed = 0,
}

-- 대시 Trail (캐릭터당 한 번 만들어 재사용)
local dashTrail: Trail? = nil
local dashTrailRoot: BasePart? = nil
local dashTrailTop: Attachment? = nil
local dashTrailBottom: Attachment? = nil
local dashTrailToken = 0

-- 충전 발광(전용 파트 1개 재사용)
local chargeGlowPart: Part? = nil
local chargeGlowActive = false

-- 충전 구역 펄스 링
local zonePulseActive = false
local zonePulseToken = 0

-- 피격 화면 플래시(전용 ScreenGui 1개 재사용)
local effectsGui: ScreenGui? = nil
local hitFlashFrame: Frame? = nil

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

local function getLocalRoot(): BasePart?
	local character = getLocalCharacter()
	if character == nil then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil and root:IsA("BasePart") then
		return root :: BasePart
	end
	return nil
end

local function track(instance: Instance): Instance
	table.insert(activeInstances, instance)
	return instance
end

local function untrack(instance: Instance): ()
	local index = table.find(activeInstances, instance)
	if index ~= nil then
		table.remove(activeInstances, index)
	end
end

local function destroyLater(instance: Instance, delaySeconds: number): ()
	task.delay(delaySeconds, function()
		if instance.Parent ~= nil then
			instance:Destroy()
		end
		untrack(instance)
	end)
end

local function fadeOutAndDestroy(instance: Instance, duration: number, goals: { [string]: any }): ()
	local ok = pcall(function()
		local tween = TweenService:Create(instance, TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goals)
		tween:Play()
	end)
	if not ok then
		stats.failed += 1
	end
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
		stats.failed += 1
		warn("[PulseClient] EffectsController: Highlight 생성 실패 — " .. tostring(result))
		return nil
	end
	return track(result :: Highlight) :: Highlight
end

local function isBeyondCutoff(position: Vector3?): boolean
	if position == nil then
		return false
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return false
	end
	local ok, cameraPosition = pcall(function()
		return camera.CFrame.Position
	end)
	if not ok or cameraPosition == nil then
		return false
	end
	if ((position :: Vector3) - (cameraPosition :: Vector3)).Magnitude > Config.Effects.CutoffDistance then
		stats.cutoff += 1
		return true
	end
	return false
end

-- ── 파트 풀 ──

local function newPoolPart(): Part
	local part = Instance.new("Part")
	part.Name = "PulseFx"
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

local function releaseLater(entry: PoolEntry, generation: number, delaySeconds: number): ()
	task.delay(delaySeconds, function()
		if entry.Generation ~= generation or not entry.InUse then
			return
		end
		entry.InUse = false
		activeCount = math.max(0, activeCount - 1)
		pcall(function()
			entry.Part.Parent = nil
		end)
	end)
end

local function acquire(kind: string): PoolEntry?
	if activeCount >= Config.Effects.MaxActiveParts then
		stats.droppedByBudget += 1
		return nil
	end
	local pool = pools[kind]
	if pool == nil then
		pool = {}
		pools[kind] = pool
	end
	local chosen: PoolEntry? = nil
	for _, existing in pool do
		if not existing.InUse then
			chosen = existing
			break
		end
	end
	if chosen == nil then
		if totalCreated >= Config.Effects.PoolPartBudget then
			stats.droppedByBudget += 1
			return nil
		end
		local ok, createdPart = pcall(newPoolPart)
		if not ok or createdPart == nil then
			stats.failed += 1
			return nil
		end
		local part = createdPart :: Part
		pcall(function()
			part.Parent = nil
		end)
		chosen = { Part = part, InUse = false, Generation = 0 }
		table.insert(pool, chosen)
		totalCreated += 1
		stats.created += 1
	else
		stats.pooledReuses += 1
	end
	local entry = chosen :: PoolEntry
	entry.InUse = true
	entry.Generation += 1
	activeCount += 1
	pcall(function()
		entry.Part.Parent = Workspace
	end)
	return entry
end

local function setupBall(entry: PoolEntry, position: Vector3, size: number, color: Color3, transparency: number): ()
	local part = entry.Part
	part.Shape = Enum.PartType.Ball
	part.Material = Enum.Material.Neon
	part.Size = Vector3.new(size, size, size)
	part.Position = position
	part.Color = color
	part.Transparency = transparency
end

local function spawnBall(name: string, position: Vector3, size: number, color: Color3, transparency: number, duration: number): ()
	if isBeyondCutoff(position) then
		return
	end
	local entry = acquire("ball")
	if entry == nil then
		return
	end
	local ok, err = pcall(function()
		entry.Part.Name = name
		setupBall(entry, position, size, color, transparency)
		local tween = TweenService:Create(
			entry.Part,
			TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Transparency = 1 }
		)
		tween:Play()
	end)
	if not ok then
		stats.failed += 1
		warn("[PulseClient] EffectsController: 구 연출 실패 — " .. tostring(err))
		if entry.InUse then
			releaseLater(entry, entry.Generation, 0.01)
		end
		return
	end
	releaseLater(entry, entry.Generation, duration + 0.03)
end

-- 링(가로로 놓인 얇은 원판) — startDiameter에서 endDiameter로 퍼지거나 줄어들며 사라집니다.
local function spawnRing(
	name: string,
	position: Vector3,
	startDiameter: number,
	endDiameter: number,
	thickness: number,
	color: Color3,
	startTransparency: number,
	duration: number
): ()
	if isBeyondCutoff(position) then
		return
	end
	local entry = acquire("ring")
	if entry == nil then
		return
	end
	local ok, err = pcall(function()
		local part = entry.Part
		part.Name = name
		part.Shape = Enum.PartType.Cylinder
		part.Material = Enum.Material.Neon
		part.Size = Vector3.new(thickness, startDiameter, startDiameter)
		part.CFrame = CFrame.Angles(0, 0, math.rad(90)) + position
		part.Color = color
		part.Transparency = startTransparency
		local tween = TweenService:Create(
			part,
			TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(thickness, endDiameter, endDiameter), Transparency = 1 }
		)
		tween:Play()
	end)
	if not ok then
		stats.failed += 1
		warn("[PulseClient] EffectsController: 링 연출 실패 — " .. tostring(err))
		if entry.InUse then
			releaseLater(entry, entry.Generation, 0.01)
		end
		return
	end
	stats.rings += 1
	releaseLater(entry, entry.Generation, duration + 0.03)
end

local function spawnBeam(name: string, startPos: Vector3, endPos: Vector3, width: number, color: Color3, transparency: number, duration: number): ()
	if isBeyondCutoff((startPos + endPos) / 2) then
		return
	end
	local entry = acquire("beam")
	if entry == nil then
		return
	end
	local ok, err = pcall(function()
		local part = entry.Part
		part.Name = name
		part.Shape = Enum.PartType.Block
		part.Material = Enum.Material.Neon
		part.Color = color
		part.Transparency = transparency
		part.Size = Vector3.new(width, width, (endPos - startPos).Magnitude)
		part.CFrame = CFrame.new((startPos + endPos) / 2, endPos)
		local tween = TweenService:Create(
			part,
			TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Transparency = 1 }
		)
		tween:Play()
	end)
	if not ok then
		stats.failed += 1
		warn("[PulseClient] EffectsController: 빔 연출 실패 — " .. tostring(err))
		if entry.InUse then
			releaseLater(entry, entry.Generation, 0.01)
		end
		return
	end
	releaseLater(entry, entry.Generation, duration + 0.03)
end

-- ── 대시 Trail ──

local function cleanupDashTrail(): ()
	local trail = dashTrail
	local top = dashTrailTop
	local bottom = dashTrailBottom
	dashTrail = nil
	dashTrailRoot = nil
	dashTrailTop = nil
	dashTrailBottom = nil
	pcall(function()
		if trail ~= nil and trail.Parent ~= nil then
			trail:Destroy()
		end
		if top ~= nil and top.Parent ~= nil then
			top:Destroy()
		end
		if bottom ~= nil and bottom.Parent ~= nil then
			bottom:Destroy()
		end
	end)
end

local function ensureDashTrail(root: BasePart): Trail?
	if dashTrail ~= nil and dashTrailRoot == root and dashTrail.Parent == root then
		return dashTrail
	end
	cleanupDashTrail()
	local ok, result = pcall(function()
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
		trail.Enabled = false
		trail.Parent = root
		return trail
	end)
	if not ok then
		stats.failed += 1
		warn("[PulseClient] EffectsController: 대시 Trail 생성 실패 — " .. tostring(result))
		return nil
	end
	local trail = result :: Trail
	dashTrail = trail
	dashTrailRoot = root
	dashTrailTop = root:FindFirstChild("PulseDashAttachTop") :: Attachment?
	dashTrailBottom = root:FindFirstChild("PulseDashAttachBottom") :: Attachment?
	return trail
end

-- ── 피격 화면 플래시 ──

local function ensureEffectsGui(): Frame?
	local existing = effectsGui
	if existing ~= nil and existing.Parent ~= nil then
		return hitFlashFrame
	end
	local player = Players.LocalPlayer
	if player == nil then
		return nil
	end
	local ok, err = pcall(function()
		local playerGui = player:FindFirstChild("PlayerGui")
		if playerGui == nil then
			return
		end
		local gui = Instance.new("ScreenGui")
		gui.Name = "PulseEffectsGui"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 40
		gui.Enabled = true
		gui.Parent = playerGui

		local flash = Instance.new("Frame")
		flash.Name = "HitFlash"
		flash.Size = UDim2.fromScale(1, 1)
		flash.Position = UDim2.fromScale(0, 0)
		flash.BackgroundColor3 = Color3.fromHex(Config.Effects.HitFlashColor)
		flash.BackgroundTransparency = 1
		flash.BorderSizePixel = 0
		flash.Active = false
		flash.Parent = gui
		effectsGui = gui
		hitFlashFrame = flash
	end)
	if not ok then
		stats.failed += 1
		warn("[PulseClient] EffectsController: 화면 플래시 생성 실패 — " .. tostring(err))
		return nil
	end
	return hitFlashFrame
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 초기화 · 펄스 색상
-- ────────────────────────────────────────────────────────────────

function EffectsController.init(): ()
	pulseColor = Color3.fromHex(Config.Appearance.DefaultPulseColor)
	activeInstances = {}
	pools = {}
	totalCreated = 0
	activeCount = 0
	stats = {
		created = 0,
		pooledReuses = 0,
		droppedByBudget = 0,
		cutoff = 0,
		shots = 0,
		hits = 0,
		rings = 0,
		failed = 0,
	}
	chargeGlowActive = false
	zonePulseActive = false
	initialized = true
	print(
		"[PulseClient] EffectsController 초기화 — 펄스 색상 "
			.. EffectsController.getPulseColorHex()
			.. " (파트 풀 상한 "
			.. tostring(Config.Effects.MaxActiveParts)
			.. " · 컷오프 "
			.. tostring(Config.Effects.CutoffDistance)
			.. " studs · 빔/구/링/잔상 재사용 · 충전 발광 · 피격 플래시 준비)"
	)
end

function EffectsController.isInitialized(): boolean
	return initialized
end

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

function EffectsController.getStats(): Stats
	return {
		created = stats.created,
		pooledReuses = stats.pooledReuses,
		droppedByBudget = stats.droppedByBudget,
		cutoff = stats.cutoff,
		shots = stats.shots,
		hits = stats.hits,
		rings = stats.rings,
		failed = stats.failed,
	}
end

function EffectsController.getActiveEffectCount(): number
	return activeCount
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 대시 연출
-- ────────────────────────────────────────────────────────────────

-- 대시 발동 연출: 펄스 색 Highlight + Trail(재사용) + 짧은 잔상 파트(풀).
function EffectsController.playDash(character: Model?): ()
	if not initialized then
		return
	end
	local target = if character ~= nil then character else getLocalCharacter()
	if target == nil then
		return
	end
	local dashDuration = Config.Dash.Duration

	local highlight = makeHighlight(target, "PulseDashHighlight", pulseColor, 0.35)
	if highlight ~= nil then
		fadeOutAndDestroy(highlight, dashDuration + 0.12, { FillTransparency = 1, OutlineTransparency = 1 })
	end

	local rootInstance = target:FindFirstChild("HumanoidRootPart")
	if rootInstance ~= nil and rootInstance:IsA("BasePart") then
		local root = rootInstance :: BasePart
		local trail = ensureDashTrail(root)
		if trail ~= nil then
			trail.Enabled = true
			dashTrailToken += 1
			local token = dashTrailToken
			task.delay(dashDuration + 0.35, function()
				if token == dashTrailToken and trail ~= nil and trail.Parent ~= nil then
					trail.Enabled = false
				end
			end)
		end
	end

	-- 짧은 잔상 파트: 대시 중 짧은 간격으로 현재 위치를 남깁니다(풀 재사용).
	local count = Config.Effects.DashAfterimageCount
	local interval = Config.Effects.DashAfterimageInterval
	local lifetime = Config.Effects.DashAfterimageLifetime
	for index = 1, count do
		task.delay(interval * (index - 1), function()
			local root = getLocalRoot()
			if root == nil then
				return
			end
			local position = root.Position
			if isBeyondCutoff(position) then
				return
			end
			local entry = acquire("afterimage")
			if entry == nil then
				return
			end
			local ok, err = pcall(function()
				local part = entry.Part
				part.Name = "PulseDashAfterimage"
				part.Shape = Enum.PartType.Block
				part.Material = Enum.Material.Neon
				part.Size = Vector3.new(2.2, 5.0, 2.2)
				part.CFrame = CFrame.new(position)
				part.Color = pulseColor
				part.Transparency = 0.55
				local tween = TweenService:Create(
					part,
					TweenInfo.new(lifetime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Transparency = 1 }
				)
				tween:Play()
			end)
			if not ok then
				stats.failed += 1
				warn("[PulseClient] EffectsController: 잔상 연출 실패 — " .. tostring(err))
				if entry.InUse then
					releaseLater(entry, entry.Generation, 0.01)
				end
				return
			end
			releaseLater(entry, entry.Generation, lifetime + 0.03)
		end)
	end
end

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
-- 공개 API: 실드 연출
-- ────────────────────────────────────────────────────────────────

-- 실드 켜짐(확장 링 + Highlight) / 꺼짐(축소·페이드 링 + 마무리 Highlight).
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
	if highlight ~= nil then
		if active then
			highlight.OutlineColor = pulseColor
			fadeOutAndDestroy(highlight, 0.35, { FillTransparency = 1, OutlineTransparency = 1 })
		else
			fadeOutAndDestroy(highlight, 0.2, { FillTransparency = 1, OutlineTransparency = 1 })
		end
	end

	local root = getLocalRoot()
	if root ~= nil then
		local position = root.Position + Vector3.new(0, 0.75, 0)
		if active then
			spawnRing(
				"PulseShieldActivateRing",
				position,
				Config.Effects.ShieldRingDiameter * 0.7,
				Config.Effects.ShieldRingDiameter * 1.25,
				0.18,
				pulseColor,
				0.25,
				Config.Effects.ShieldEndRingLifetime + 0.12
			)
		else
			spawnRing(
				"PulseShieldEndRing",
				position,
				Config.Effects.ShieldRingDiameter,
				Config.Effects.ShieldRingDiameter * 0.55,
				0.16,
				shieldColor,
				0.3,
				Config.Effects.ShieldEndRingLifetime
			)
		end
	end
end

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

-- 실드에 막힌 공격 피드백: 위치가 있으면 그 지점에 파문(작은 구 + 퍼지는 링), 없으면 내 캐릭터에 링.
function EffectsController.playShieldBlocked(position: Vector3?): ()
	if not initialized then
		return
	end
	local shieldColor = Color3.fromHex(Config.UI.ShieldColor)
	if position == nil then
		local root = getLocalRoot()
		if root ~= nil then
			spawnRing(
				"PulseShieldBlockedRing",
				root.Position + Vector3.new(0, 0.75, 0),
				3.2,
				5.4,
				0.16,
				shieldColor,
				0.25,
				0.25
			)
		end
		local target = getLocalCharacter()
		if target ~= nil then
			local highlight = makeHighlight(target, "PulseShieldBlocked", shieldColor, 0.5)
			if highlight ~= nil then
				fadeOutAndDestroy(highlight, 0.22, { FillTransparency = 1, OutlineTransparency = 1 })
			end
		end
		return
	end
	local hitPos = position :: Vector3
	spawnBall("PulseShieldBlockedBurst", hitPos, 2.0, shieldColor, 0.25, 0.22)
	spawnRing("PulseShieldBlockedRipple", hitPos, 1.0, 3.4, 0.12, shieldColor, 0.2, 0.28)
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 무기 · 피격 · 처치 연출
-- ────────────────────────────────────────────────────────────────

-- 무기 발사 연출 — 무기별 색·굵기의 빔(풀) + 총구 섬광. CHARGER는 큰 섬광 + 링.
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
		local root = getLocalRoot()
		if root ~= nil then
			startPos = root.Position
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
	local isCharger = weaponId == "CHARGER"
	local width = if isCharger then spec.TracerWidth * 1.15 else spec.TracerWidth

	stats.shots += 1
	spawnBeam("PulseTracer_" .. weaponId, start, endPos, width, color, 0.1, spec.TracerLifetime)

	local muzzleSize = math.max(0.5, spec.TracerWidth * 3)
	spawnBall("PulseMuzzleFlash", start, muzzleSize, color, 0.2, spec.TracerLifetime * 0.8)

	if isCharger then
		-- 충전 무기: 발사 순간 총구에 짧은 에너지 링이 퍼집니다.
		spawnRing("PulseChargerMuzzleRing", start, 1.0, 3.2, 0.14, color, 0.15, 0.26)
		spawnBall("PulseChargerMuzzleCore", start, muzzleSize * 1.6, Color3.fromHex(Config.UI.ChargeFullColor), 0.1, 0.18)
	end
end

function EffectsController.playHit(position: Vector3?, damage: number?): ()
	if not initialized or position == nil then
		return
	end
	local hitPosition = position :: Vector3
	local damageValue = if type(damage) == "number" then damage else 0
	local size = 1.2 + math.clamp(damageValue / 60, 0, 1) * 1.8
	stats.hits += 1
	spawnBall("PulseHitSpark", hitPosition, size, Color3.fromHex(Config.UI.HitMarkerColor), 0.15, 0.18)
	if damageValue >= 40 then
		spawnRing("PulseHitRing", hitPosition, size * 0.8, size * 2.0, 0.1, Color3.fromHex(Config.UI.HitMarkerColor), 0.2, 0.22)
	end
end

function EffectsController.playElimination(position: Vector3?): ()
	if not initialized or position == nil then
		return
	end
	local killPosition = position :: Vector3
	spawnBall("PulseEliminationBurst", killPosition, 4.2, pulseColor, 0.2, 0.4)
	spawnBall("PulseEliminationCore", killPosition, 2.0, Color3.fromHex(Config.UI.KillFeedColor), 0.05, 0.25)
	spawnRing("PulseEliminationRing", killPosition, 2.0, 7.0, 0.16, pulseColor, 0.2, 0.45)
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: CHARGER 충전 발광 · 충전 구역 · 착지 · 리스폰 · 피격 플래시
-- ────────────────────────────────────────────────────────────────

local function ensureChargeGlow(): Part?
	if chargeGlowPart ~= nil then
		return chargeGlowPart
	end
	local ok, result = pcall(function()
		local part = Instance.new("Part")
		part.Name = "PulseChargeGlow"
		part.Shape = Enum.PartType.Ball
		part.Material = Enum.Material.Neon
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Transparency = 1
		part.Parent = nil
		return part
	end)
	if not ok then
		stats.failed += 1
		return nil
	end
	chargeGlowPart = result :: Part
	return chargeGlowPart
end

-- CHARGER 충전 중 총구 발광 (매 프레임 init.client가 비율·단계를 넘깁니다 — 표시 전용).
--   비율 0~1에 따라 크기 ChargeGlowMinSize→ChargeGlowMaxSize, 색은 게이지 색→완충 색,
--   완충(stage 3)이면 반짝임. 서버 판정과는 무관합니다.
function EffectsController.setChargeVisual(ratio: number, stage: number, origin: Vector3?): ()
	if not initialized then
		return
	end
	local safeRatio = math.clamp(if type(ratio) == "number" then ratio else 0, 0, 1)
	local minSize = Config.Effects.ChargeGlowMinSize
	local maxSize = Config.Effects.ChargeGlowMaxSize
	local size = minSize + (maxSize - minSize) * safeRatio

	local muzzle = origin
	if muzzle == nil then
		local root = getLocalRoot()
		if root ~= nil then
			muzzle = root.CFrame.Position + root.CFrame.LookVector * Config.Effects.ChargeGlowDistance
		end
	end
	if muzzle == nil then
		return
	end

	local part = ensureChargeGlow()
	if part == nil then
		return
	end
	local gaugeColor = Color3.fromHex(Config.UI.ChargeGaugeColor)
	local fullColor = Color3.fromHex(Config.UI.ChargeFullColor)
	local color = if stage >= 3 then fullColor else gaugeColor:Lerp(fullColor, safeRatio * 0.8)
	local transparency = if stage >= 3 then 0.05 + 0.18 * math.abs(math.sin(os.clock() * 14)) else 0.3
	local ok = pcall(function()
		part.Size = Vector3.new(size, size, size)
		part.Position = muzzle :: Vector3
		part.Color = color
		part.Transparency = transparency
		if part.Parent == nil then
			part.Parent = Workspace
		end
	end)
	if not ok then
		stats.failed += 1
		return
	end
	chargeGlowActive = true
end

-- 충전 취소·발사·무기 교체 시 발광을 즉시 치웁니다.
function EffectsController.clearChargeVisual(): ()
	chargeGlowActive = false
	local part = chargeGlowPart
	if part ~= nil then
		pcall(function()
			part.Transparency = 1
			part.Parent = nil
		end)
	end
end

function EffectsController.isChargeVisualActive(): boolean
	return chargeGlowActive
end

-- 충전 구역 안에서 충전 중일 때 내 발밑에 펄스 링을 반복 재생합니다(파트 풀).
function EffectsController.setZoneCharging(active: boolean, colorHex: string?): ()
	if not initialized then
		return
	end
	if active == zonePulseActive then
		return
	end
	zonePulseActive = active
	zonePulseToken += 1
	if not active then
		return
	end
	local token = zonePulseToken
	local color = Color3.fromHex(colorHex or Config.UI.ChargingColor)
	local lifetime = Config.Effects.ZonePulseLifetime
	local ok = pcall(function()
		task.spawn(function()
			while zonePulseActive and zonePulseToken == token do
				local root = getLocalRoot()
				if root ~= nil then
					spawnRing(
						"PulseZonePulseRing",
						root.Position - Vector3.new(0, 2.6, 0),
						4.0,
						4.0 * 1.5,
						0.1,
						color,
						0.35,
						lifetime
					)
				end
				task.wait(lifetime * 0.9)
			end
		end)
	end)
	if not ok then
		zonePulseActive = false
		stats.failed += 1
	end
end

-- 착지 순간 발밑 먼지 링
function EffectsController.playLanding(position: Vector3?): ()
	if not initialized or position == nil then
		return
	end
	local feet = (position :: Vector3) - Vector3.new(0, 2.6, 0)
	spawnRing(
		"PulseLandingRing",
		feet,
		3.0,
		5.2,
		0.1,
		pulseColor,
		0.35,
		Config.Effects.LandingRingLifetime
	)
end

-- 리스폰 순간 발밑 링 + 밝은 중심 구
function EffectsController.playRespawn(position: Vector3?): ()
	if not initialized or position == nil then
		return
	end
	local feet = (position :: Vector3) - Vector3.new(0, 2.2, 0)
	spawnRing(
		"PulseRespawnRing",
		feet,
		2.2,
		7.0,
		0.14,
		pulseColor,
		0.2,
		Config.Effects.RespawnRingLifetime
	)
	spawnBall("PulseRespawnCore", (position :: Vector3), 1.6, Color3.fromHex(Config.UI.EnergyColor), 0.2, Config.Effects.RespawnRingLifetime * 0.7)
end

-- 내가 피격당했을 때 화면 전체 붉은 플래시 (ScreenGui 1개 재사용)
function EffectsController.playHitFlash(): ()
	if not initialized then
		return
	end
	local frame = ensureEffectsGui()
	if frame == nil then
		return
	end
	local ok = pcall(function()
		frame.BackgroundTransparency = Config.Effects.HitFlashTransparency
		local tween = TweenService:Create(
			frame,
			TweenInfo.new(Config.Effects.HitFlashDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1 }
		)
		tween:Play()
	end)
	if not ok then
		stats.failed += 1
	end
end

-- 캐릭터가 바뀔 때(리스폰) 캐릭터에 붙어 있던 연출을 정리합니다. 풀 파트는 그대로 두고 재사용합니다.
function EffectsController.clearCharacterEffects(): ()
	cleanupDashTrail()
	EffectsController.clearChargeVisual()
	local remaining: { Instance } = {}
	for _, instance in activeInstances do
		if instance.Parent ~= nil and instance:IsA("Highlight") then
			instance:Destroy()
		else
			table.insert(remaining, instance)
		end
	end
	activeInstances = remaining
end

-- 카메라 흔들림 (구현하지 않음 — 기본 카메라 스크립트와 충돌 방지 · RAPID 연사 중 흔들림 금지)
function EffectsController.shakeCamera(_intensity: number, _duration: number): ()
	-- 의도적으로 비워 둡니다. Config.Effects.RapidCameraShake = false.
end

-- 진행 중인 연출과 풀을 모두 정리합니다.
function EffectsController.clear(): ()
	EffectsController.clearCharacterEffects()
	zonePulseActive = false
	zonePulseToken += 1
	for _, pool in pools do
		for _, entry in pool do
			if entry.Part.Parent ~= nil then
				entry.Part:Destroy()
			end
		end
	end
	pools = {}
	totalCreated = 0
	activeCount = 0

	local glow = chargeGlowPart
	if glow ~= nil then
		pcall(function()
			glow:Destroy()
		end)
	end
	chargeGlowPart = nil

	local gui = effectsGui
	if gui ~= nil then
		pcall(function()
			gui:Destroy()
		end)
	end
	effectsGui = nil
	hitFlashFrame = nil

	for _, instance in activeInstances do
		if instance.Parent ~= nil then
			instance:Destroy()
		end
	end
	activeInstances = {}
end

function EffectsController.destroy(): ()
	EffectsController.clear()
	initialized = false
end

return EffectsController
