--!strict
--[[
	PULSE · AnimationController (Client / StarterPlayerScripts.PulseClient.AnimationController)
	────────────────────────────────────────────────────────────────────────
	6단계: 캐릭터 "조작감"을 담당하는 클라이언트 컨트롤러입니다.

	원칙
	  · Roblox 기본 Animate 스크립트(걷기·달리기·점프·낙하)는 건드리지 않습니다(충돌 없음).
	    우리는 절차적 모션(대시 잔상·착지 먼지 링·점프/착지 콜백·무기/실드/피격/리스폰 연출)을
	    EffectsController로 넘기고, Humanoid 상태(StateChanged)만 읽습니다.
	  · 외부 애니메이션 에셋 ID를 지어내지 않습니다. Config.Animations의 각 항목은 기본 "" 이고,
	    값이 비어 있으면 그 애니메이션은 건너뜁니다(skippedEmpty). 권한이 확인된 ID를 직접 넣으면
	    그 순간부터 pcall로 안전하게 로드·재생합니다. 로딩 실패(권한 없음·삭제 등)해도 게임은 계속됩니다.
	  · 캐릭터가 바뀌면(리스폰) 이전 연결·트랙을 정리하고 새 캐릭터에 다시 연결합니다.

	절차적 모션 연결 (init.client가 옵션으로 주입)
	  · onLanding(position) — 착지 순간 EffectsController.playLanding
	  · onJump()            — 점프 순간(가벼운 콜백, 연출은 선택)
	  · onBound(character)  — 새 캐릭터에 연결됐을 때(리스폰 스폰 이펙트 등)

	테스트
	  · bindCharacter · play(key) · getStats()를 Roblox 없이 스텁으로 검사합니다.
]]--

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)

local AnimationController = {}

export type Options = {
	onLanding: ((position: Vector3?) -> ())?,
	onJump: (() -> ())?,
	onBound: ((character: Model) -> ())?,
}

type Stats = {
	bindings: number,
	loadsAttempted: number,
	loaded: number,
	skippedEmpty: number,
	failed: number,
	landings: number,
	jumps: number,
	noCharacter: number,
}

local initialized: boolean = false
local onLanding: ((position: Vector3?) -> ())? = nil
local onJump: (() -> ())? = nil
local onBound: ((character: Model) -> ())? = nil

local currentCharacter: Model? = nil
local currentHumanoid: Humanoid? = nil
local currentAnimator: Animator? = nil
local connections: { RBXScriptConnection } = {}
local tracks: { [string]: AnimationTrack } = {}
local stats: Stats = {
	bindings = 0,
	loadsAttempted = 0,
	loaded = 0,
	skippedEmpty = 0,
	failed = 0,
	landings = 0,
	jumps = 0,
	noCharacter = 0,
}

local function resetStatsInternal(): ()
	stats = {
		bindings = 0,
		loadsAttempted = 0,
		loaded = 0,
		skippedEmpty = 0,
		failed = 0,
		landings = 0,
		jumps = 0,
		noCharacter = 0,
	}
end

local function getRootPosition(character: Model?): Vector3?
	if character == nil then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root ~= nil and root:IsA("BasePart") then
		return (root :: BasePart).Position
	end
	return nil
end

local function isValidAnimationId(value: any): boolean
	if type(value) ~= "string" or value == "" then
		return false
	end
	return string.match(value, "^rbxassetid://%d+$") ~= nil
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 초기화 · 캐릭터 연결
-- ────────────────────────────────────────────────────────────────

function AnimationController.init(options: Options?): ()
	if options ~= nil then
		onLanding = options.onLanding
		onJump = options.onJump
		onBound = options.onBound
	else
		onLanding = nil
		onJump = nil
		onBound = nil
	end
	AnimationController.unbindCharacter()
	resetStatsInternal()
	initialized = true
	print(
		"[PulseClient] AnimationController 초기화 — 기본 Animate 유지 · 선택 애니메이션 "
			.. tostring(#Config.AnimationKeys)
			.. "키(기본 빈 값 → 절차적 모션만 동작) · 착지/점프 상태 감지"
	)
end

function AnimationController.isInitialized(): boolean
	return initialized
end

-- 이전 캐릭터의 연결·트랙을 정리합니다(리스폰·퇴장 시 호출).
function AnimationController.unbindCharacter(): ()
	for _, connection in connections do
		pcall(function()
			connection:Disconnect()
		end)
	end
	connections = {}
	for key, track in tracks do
		pcall(function()
			track:Stop(0)
		end)
		tracks[key] = nil
	end
	currentCharacter = nil
	currentHumanoid = nil
	currentAnimator = nil
end

local function handleHumanoidState(humanoid: Humanoid, newState: Enum.HumanoidStateType): ()
	-- 기본 Animate가 이미 걷기·달리기·점프·낙하를 처리합니다. 여기서는 이벤트만 절차적 연출로 넘깁니다.
	if newState == Enum.HumanoidStateType.Landed then
		stats.landings += 1
		local character = currentCharacter
		local position = getRootPosition(character)
		local callback = onLanding
		if callback ~= nil then
			local ok, err = pcall(callback, position)
			if not ok then
				warn("[PulseClient] AnimationController 착지 콜백 오류: " .. tostring(err))
			end
		end
		AnimationController.play("Land")
	elseif newState == Enum.HumanoidStateType.Jumping then
		stats.jumps += 1
		local callback = onJump
		if callback ~= nil then
			local ok, err = pcall(callback)
			if not ok then
				warn("[PulseClient] AnimationController 점프 콜백 오류: " .. tostring(err))
			end
		end
		AnimationController.play("Jump")
	elseif newState == Enum.HumanoidStateType.Freefall then
		AnimationController.play("Fall")
	end
end

-- 새 캐릭터에 연결합니다(첫 스폰·리스폰). 이미 연결된 캐릭터면 이전 연결을 먼저 정리합니다.
function AnimationController.bindCharacter(character: Model?): boolean
	AnimationController.unbindCharacter()
	if character == nil then
		return false
	end
	local humanoidInstance = character:FindFirstChildOfClass("Humanoid")
	if humanoidInstance == nil or not humanoidInstance:IsA("Humanoid") then
		return false
	end
	local humanoid = humanoidInstance :: Humanoid

	currentCharacter = character
	currentHumanoid = humanoid
	stats.bindings += 1

	-- 선택 애니메이션 로딩용 Animator를 준비합니다(기본 Animate는 그대로 둡니다).
	local okAnimator, resultAnimator = pcall(function()
		local existing = humanoid:FindFirstChildOfClass("Animator")
		if existing ~= nil and existing:IsA("Animator") then
			return existing :: Animator
		end
		local created = Instance.new("Animator")
		created.Parent = humanoid
		return created
	end)
	if okAnimator then
		currentAnimator = resultAnimator :: Animator
	else
		currentAnimator = nil
	end

	-- Humanoid 상태 변화(점프·낙하·착지) 감지 — 절차적 모션 연결
	local okConnect, errConnect = pcall(function()
		local connection = humanoid.StateChanged:Connect(function(_oldState: Enum.HumanoidStateType, newState: Enum.HumanoidStateType)
			handleHumanoidState(humanoid, newState)
		end)
		table.insert(connections, connection)
	end)
	if not okConnect then
		warn("[PulseClient] AnimationController 상태 연결 실패: " .. tostring(errConnect))
	end

	local callback = onBound
	if callback ~= nil then
		local ok, err = pcall(callback, character)
		if not ok then
			warn("[PulseClient] AnimationController 바인딩 콜백 오류: " .. tostring(err))
		end
	end
	return true
end

function AnimationController.isBound(): boolean
	return currentCharacter ~= nil and currentHumanoid ~= nil
end

function AnimationController.getBoundCharacter(): Model?
	return currentCharacter
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 선택 애니메이션 재생(에셋 ID가 있을 때만)
-- ────────────────────────────────────────────────────────────────

-- Config.Animations[key]에 값이 있으면 로드·재생합니다. 빈 값이면 건너뛰고 false.
-- 애니메이션 실패가 게임 플레이를 막지 않도록 전부 pcall로 감쌉니다.
function AnimationController.play(key: string): boolean
	if type(key) ~= "string" or #key == 0 then
		return false
	end
	local idValue: any = (Config.Animations :: any)[key]
	if type(idValue) ~= "string" then
		return false
	end
	local id = idValue :: string
	if id == "" then
		stats.skippedEmpty += 1
		return false
	end
	if not isValidAnimationId(id) then
		stats.failed += 1
		return false
	end
	local animator = currentAnimator
	local humanoid = currentHumanoid
	if animator == nil and humanoid == nil then
		stats.noCharacter += 1
		return false
	end

	stats.loadsAttempted += 1
	local ok, result = pcall(function()
		local targetAnimator = animator
		if targetAnimator == nil then
			local human = humanoid :: Humanoid
			local existing = human:FindFirstChildOfClass("Animator")
			if existing ~= nil and existing:IsA("Animator") then
				targetAnimator = existing :: Animator
			else
				local created = Instance.new("Animator")
				created.Parent = human
				targetAnimator = created
			end
			currentAnimator = targetAnimator
		end
		local animation = Instance.new("Animation")
		animation.Name = "PulseAnim_" .. key
		animation.AnimationId = id
		local track = (targetAnimator :: Animator):LoadAnimation(animation)
		track.Priority = Enum.AnimationPriority.Action
		local old = tracks[key]
		if old ~= nil then
			pcall(function()
				old:Stop(0)
			end)
		end
		track:Play(Config.Animations.FadeTime)
		tracks[key] = track
		return track
	end)
	if not ok then
		stats.failed += 1
		warn("[PulseClient] AnimationController 애니메이션 로드 실패 — " .. key .. " (건너뜀): " .. tostring(result))
		return false
	end
	stats.loaded += 1
	return true
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 상태 조회 · 정리
-- ────────────────────────────────────────────────────────────────

function AnimationController.getStats(): Stats
	return {
		bindings = stats.bindings,
		loadsAttempted = stats.loadsAttempted,
		loaded = stats.loaded,
		skippedEmpty = stats.skippedEmpty,
		failed = stats.failed,
		landings = stats.landings,
		jumps = stats.jumps,
		noCharacter = stats.noCharacter,
	}
end

function AnimationController.resetStats(): ()
	resetStatsInternal()
end

function AnimationController.destroy(): ()
	AnimationController.unbindCharacter()
	onLanding = nil
	onJump = nil
	onBound = nil
	initialized = false
end

return AnimationController
