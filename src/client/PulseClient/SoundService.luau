--!strict
--[[
	PULSE · SoundService (Client / StarterPlayerScripts.PulseClient.SoundService)
	────────────────────────────────────────────────────────────────────────
	6단계: 클라이언트 사운드 시스템(2D)입니다. Roblox의 SoundService 서비스와 이름이 같지만
	이 파일은 "모듈"이며, 안에서는 Roblox 서비스를 SoundHost라는 이름으로 받아 씁니다.

	원칙
	  · 외부 음원은 절대 지어내지 않습니다. Config.Sounds의 각 항목은 기본 SoundId = "" 이고,
	    "" 이면 Sound 인스턴스를 만들지 않고 조용히 건너뜁니다(skippedEmpty).
	  · 권한이 확인된 음원 ID(rbxassetid://숫자 또는 Roblox 기본 rbxasset://경로)를 직접 넣으면
	    그 즉시 재생됩니다. 형식이 이상한 값은 Config.validate()가 막습니다.
	  · 같은 소리가 겹치지 않게 두 겹으로 막습니다:
	      (1) 항목별 Cooldown(초) — 너무 잦은 재생은 건너뜀
	      (2) 항목별 인스턴스 풀(Config.SoundSettings.MaxInstancesPerKey) — 이미 재생 중이면 새로 만들지 않음
	  · 볼륨은 항상 0~1로 클램프합니다(SoundSettings.MasterVolume · SfxVolume · MusicVolume 반영).
	  · 모든 재생은 pcall로 감싸 소리 때문에 게임이 멈추지 않게 합니다.
	  · 2D 사운드는 SoundHost 아래 Folder에 넣어 모바일·PC 모두 위치와 무관하게 들립니다.

	테스트·재현
	  · play(key, atTime?) · playMusic(key, atTime?)은 서버 시각 대신 atTime을 받을 수 있습니다.
	  · getStats()로 요청·재생·건너뜀 횟수(빈 ID·쿨다운·비활성·풀 가득)를 확인합니다.

	사운드 에셋 넣는 법 (자세한 안내는 docs/STUDIO_SETUP.md · README.md)
	  1) Roblox Creator Dashboard → Audio(또는 Creator Store)에서 라이선스·권한이 확인된 음원을 고릅니다.
	  2) Config.luau의 Config.Sounds[키].SoundId에 "rbxassetid://<숫자>"를 넣습니다.
	  3) Volume(0~1) · Cooldown(초)을 취향과 밸런스에 맞게 조정합니다. 비워 두면 그대로 무음(안전)입니다.
]]--

local SoundHost = game:GetService("SoundService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Types = require(ReplicatedStorage.PulseShared.Types)

local SoundService = {}

type Stats = {
	requested: number,
	played: number,
	skippedEmpty: number,
	skippedCooldown: number,
	skippedDisabled: number,
	skippedPoolFull: number,
	missingKey: number,
	failed: number,
}

local initialized: boolean = false
local sfxEnabled: boolean = true
local musicEnabled: boolean = true
-- 6.2: 로비 '사운드' 버튼이 켜고 끄는 전체 음소거 (SoundGroup 볼륨 0 → 모든 소리 침묵)
local muted: boolean = false
local hostFolder: Folder? = nil
local sfxGroup: SoundGroup? = nil
local musicGroup: SoundGroup? = nil
local pools: { [string]: { Sound } } = {}
local lastPlayedAt: { [string]: number } = {}
local bgmSound: Sound? = nil
local currentMusicKey: string? = nil
local stats: Stats = {
	requested = 0,
	played = 0,
	skippedEmpty = 0,
	skippedCooldown = 0,
	skippedDisabled = 0,
	skippedPoolFull = 0,
	missingKey = 0,
	failed = 0,
}

-- ────────────────────────────────────────────────────────────────
-- 내부 도우미
-- ────────────────────────────────────────────────────────────────

local function clampVolume(value: number): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return 0
	end
	return math.clamp(value, 0, 1)
end

local function computeVolume(spec: Types.SoundSpec, isMusic: boolean): number
	local settings = Config.SoundSettings
	local channel = if isMusic then settings.MusicVolume else settings.SfxVolume
	return clampVolume(spec.Volume * settings.MasterVolume * channel)
end

local function isValidSoundId(value: any): boolean
	if type(value) ~= "string" then
		return false
	end
	if value == "" then
		return true
	end
	return string.match(value, "^rbxassetid://%d+$") ~= nil or string.match(value, "^rbxasset://[%w%./_%-]+$") ~= nil
end

local function getParentHost(): Instance
	local folder = hostFolder
	if folder ~= nil then
		return folder
	end
	return SoundHost
end

local function ensureInitialized(): boolean
	if initialized then
		return true
	end
	return SoundService.init()
end

local function acquireSfxInstance(key: string, spec: Types.SoundSpec): Sound?
	local pool = pools[key]
	if pool == nil then
		pool = {}
		pools[key] = pool
	end
	for _, existing in pool do
		if existing.IsPlaying ~= true then
			return existing
		end
	end
	if #pool >= Config.SoundSettings.MaxInstancesPerKey then
		return nil
	end
	local ok, result = pcall(function()
		local sound = Instance.new("Sound")
		sound.Name = "PulseSfx_" .. key
		sound.SoundId = spec.SoundId
		sound.Looped = false
		local group = sfxGroup
		if group ~= nil then
			sound.SoundGroup = group
		end
		sound.Parent = getParentHost()
		return sound
	end)
	if not ok then
		stats.failed += 1
		warn("[PulseClient] SoundService: 소리 인스턴스 생성 실패 — " .. key .. ": " .. tostring(result))
		return nil
	end
	local created = result :: Sound
	table.insert(pool, created)
	return created
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 초기화 · 정리
-- ────────────────────────────────────────────────────────────────

function SoundService.init(): boolean
	if initialized then
		return true
	end
	pools = {}
	lastPlayedAt = {}
	bgmSound = nil
	currentMusicKey = nil
	sfxEnabled = true
	musicEnabled = true
	muted = false
	stats = {
		requested = 0,
		played = 0,
		skippedEmpty = 0,
		skippedCooldown = 0,
		skippedDisabled = 0,
		skippedPoolFull = 0,
		missingKey = 0,
		failed = 0,
	}

	local ok, err = pcall(function()
		local folder = Instance.new("Folder")
		folder.Name = "PulseSoundPool"
		folder.Parent = SoundHost
		hostFolder = folder

		local sfx = Instance.new("SoundGroup")
		sfx.Name = "PulseSfxGroup"
		sfx.Volume = 1
		sfx.Parent = SoundHost
		sfxGroup = sfx

		local music = Instance.new("SoundGroup")
		music.Name = "PulseMusicGroup"
		music.Volume = 1
		music.Parent = SoundHost
		musicGroup = music
	end)
	if not ok then
		stats.failed += 1
		warn("[PulseClient] SoundService 초기화 실패 — 소리 없이 계속 진행합니다: " .. tostring(err))
	end

	initialized = true
	print(
		"[PulseClient] SoundService 초기화 — 사운드 키 "
			.. tostring(#Config.SoundKeys)
			.. "개(기본 SoundId 빈 값이면 건너뜀 · 같은 소리 쿨다운/풀 "
			.. tostring(Config.SoundSettings.MaxInstancesPerKey)
			.. "개 · 볼륨 0~1 클램프)"
	)
	return true
end

function SoundService.isInitialized(): boolean
	return initialized
end

function SoundService.destroy(): ()
	for key, pool in pools do
		for _, sound in pool do
			pcall(function()
				sound:Stop()
				sound:Destroy()
			end)
		end
		pools[key] = nil
	end
	local bgm = bgmSound
	if bgm ~= nil then
		pcall(function()
			bgm:Stop()
			bgm:Destroy()
		end)
	end
	bgmSound = nil
	currentMusicKey = nil
	local folder = hostFolder
	if folder ~= nil then
		pcall(function()
			folder:Destroy()
		end)
	end
	hostFolder = nil
	sfxGroup = nil
	musicGroup = nil
	lastPlayedAt = {}
	initialized = false
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 조회 · 설정
-- ────────────────────────────────────────────────────────────────

function SoundService.getSpec(key: string): Types.SoundSpec?
	local spec: Types.SoundSpec? = Config.Sounds[key]
	return spec
end

function SoundService.clampVolume(value: number): number
	return clampVolume(value)
end

function SoundService.isValidSoundId(value: any): boolean
	return isValidSoundId(value)
end

function SoundService.getFireKey(weaponId: string): string?
	if Config.getWeapon(weaponId) == nil then
		return nil
	end
	return "Fire_" .. weaponId
end

function SoundService.setSfxEnabled(enabled: boolean): ()
	sfxEnabled = enabled == true
end

function SoundService.setMusicEnabled(enabled: boolean): ()
	musicEnabled = enabled == true
	if not musicEnabled then
		SoundService.stopMusic()
	end
end

function SoundService.isSfxEnabled(): boolean
	return sfxEnabled
end

function SoundService.isMusicEnabled(): boolean
	return musicEnabled
end

-- 6.2: 전체 음소거 토글 — SoundGroup 볼륨을 0으로 만들거나 되돌립니다.
--   · 음소거 중에는 play/playMusic이 새 소리를 만들지 않고 건너끕니다(skippedDisabled).
--   · 재생 중이던 BGM 인스턴스는 그대로 두므로 음소거를 풀면 다시 들립니다.
local function applyMuteVolume(): ()
	local sfx = sfxGroup
	if sfx ~= nil then
		sfx.Volume = if muted then 0 else 1
	end
	local music = musicGroup
	if music ~= nil then
		music.Volume = if muted then 0 else 1
	end
end

function SoundService.setMuted(value: boolean): ()
	muted = value == true
	applyMuteVolume()
end

function SoundService.isMuted(): boolean
	return muted
end

function SoundService.toggleMuted(): boolean
	SoundService.setMuted(not muted)
	return muted
end

function SoundService.getStats(): Stats
	return {
		requested = stats.requested,
		played = stats.played,
		skippedEmpty = stats.skippedEmpty,
		skippedCooldown = stats.skippedCooldown,
		skippedDisabled = stats.skippedDisabled,
		skippedPoolFull = stats.skippedPoolFull,
		missingKey = stats.missingKey,
		failed = stats.failed,
	}
end

function SoundService.resetStats(): ()
	stats = {
		requested = 0,
		played = 0,
		skippedEmpty = 0,
		skippedCooldown = 0,
		skippedDisabled = 0,
		skippedPoolFull = 0,
		missingKey = 0,
		failed = 0,
	}
end

function SoundService.getPoolSize(key: string): number
	local pool = pools[key]
	return if pool ~= nil then #pool else 0
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 재생
-- ────────────────────────────────────────────────────────────────

-- 효과음 1회 재생. 반환: 실제로 재생 요청을 보냈으면 true.
function SoundService.play(key: string, atTime: number?): boolean
	if type(key) ~= "string" or #key == 0 then
		stats.missingKey += 1
		return false
	end
	stats.requested += 1
	local spec = SoundService.getSpec(key)
	if spec == nil then
		stats.missingKey += 1
		return false
	end
	-- 반복 재생 항목(Looped)은 배경음악 경로로 보냅니다.
	if spec.Looped == true then
		return SoundService.playMusic(key, atTime)
	end
	if spec.SoundId == "" then
		stats.skippedEmpty += 1
		return false
	end
	if not isValidSoundId(spec.SoundId) then
		stats.failed += 1
		return false
	end
	if not sfxEnabled then
		stats.skippedDisabled += 1
		return false
	end
	if muted then
		stats.skippedDisabled += 1
		return false
	end

	local time = if atTime ~= nil then atTime else os.clock()
	local last = lastPlayedAt[key]
	if last ~= nil and (time - last) < spec.Cooldown then
		stats.skippedCooldown += 1
		return false
	end

	if not ensureInitialized() then
		stats.failed += 1
		return false
	end
	local sound = acquireSfxInstance(key, spec)
	if sound == nil then
		stats.skippedPoolFull += 1
		return false
	end

	local ok, err = pcall(function()
		sound.Volume = computeVolume(spec, false)
		sound.SoundId = spec.SoundId
		sound.TimePosition = 0
		sound:Play()
	end)
	if not ok then
		stats.failed += 1
		warn("[PulseClient] SoundService 재생 실패 — " .. key .. ": " .. tostring(err))
		return false
	end
	lastPlayedAt[key] = time
	stats.played += 1
	return true
end

-- 로비 배경음악(Looped) 재생. 이미 같은 곡이 재생 중이면 그대로 둡니다.
function SoundService.playMusic(key: string, atTime: number?): boolean
	if type(key) ~= "string" or #key == 0 then
		stats.missingKey += 1
		return false
	end
	stats.requested += 1
	local spec = SoundService.getSpec(key)
	if spec == nil then
		stats.missingKey += 1
		return false
	end
	if spec.SoundId == "" or not isValidSoundId(spec.SoundId) then
		stats.skippedEmpty += 1
		return false
	end
	if not musicEnabled then
		stats.skippedDisabled += 1
		return false
	end
	if muted then
		stats.skippedDisabled += 1
		return false
	end
	if currentMusicKey == key and bgmSound ~= nil and bgmSound.IsPlaying == true then
		return true
	end

	local time = if atTime ~= nil then atTime else os.clock()
	local last = lastPlayedAt[key]
	if last ~= nil and currentMusicKey ~= key and (time - last) < spec.Cooldown then
		stats.skippedCooldown += 1
		return false
	end

	if not ensureInitialized() then
		stats.failed += 1
		return false
	end

	-- 다른 곡이 재생 중이면 먼저 멈춥니다.
	SoundService.stopMusic()

	local ok, err = pcall(function()
		local sound = bgmSound
		if sound == nil then
			sound = Instance.new("Sound")
			sound.Name = "PulseBGM"
			sound.Looped = true
			local group = musicGroup
			if group ~= nil then
				sound.SoundGroup = group
			end
			sound.Parent = getParentHost()
			bgmSound = sound
		end
		local bgm = sound :: Sound
		bgm.SoundId = spec.SoundId
		bgm.Looped = true
		bgm.Volume = computeVolume(spec, true)
		bgm.TimePosition = 0
		bgm:Play()
	end)
	if not ok then
		stats.failed += 1
		warn("[PulseClient] SoundService 배경음 재생 실패 — " .. key .. ": " .. tostring(err))
		return false
	end
	lastPlayedAt[key] = time
	currentMusicKey = key
	stats.played += 1
	return true
end

function SoundService.stopMusic(): ()
	local sound = bgmSound
	if sound ~= nil then
		pcall(function()
			sound:Stop()
		end)
	end
	currentMusicKey = nil
end

function SoundService.isMusicPlaying(): boolean
	local sound = bgmSound
	return sound ~= nil and sound.IsPlaying == true
end

function SoundService.getCurrentMusicKey(): string?
	return currentMusicKey
end

-- 테스트·디버그용: 소리 인스턴스가 실제로 붙어 있는 곳
function SoundService.getHostFolder(): Folder?
	return hostFolder
end

return SoundService
