--!strict
--[[
	PULSE · EffectsController (Client / StarterPlayerScripts.PulseClient.EffectsController)
	────────────────────────────────────────────────────────────────────────
	펄스 색상 · 대시 · 실드 · 피격 · 무기 발사 같은 "보이는 연출"을 맡는 뼈대입니다.

	1단계에서 하는 일
	  · 플레이어의 펄스 색상("#RRGGBB")을 검증해 Color3로 기억하고 돌려줍니다.
	  · 연출 재생 함수들의 공개 시그니처만 열어 둡니다(지금은 호출해도 아무 일도 하지 않음).

	1단계에서 하지 않는 일 (2~3단계)
	  · Trail · Beam · ParticleEmitter · PointLight · Highlight 생성과 재생
	  · 카메라 흔들림, 사운드 재생, 피격/제거 숫자 표시
	  · 서버 CombatFeedback(RemoteEvent) 수신 연결

	원칙
	  · 연출은 "보이는 것"만 담당합니다. 피해량·에너지·점수 같은 게임 값은 절대 바꾸지 않습니다.
	  · 연출이 실패해도 게임 진행에는 영향이 없어야 합니다.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)

local EffectsController = {}

local pulseColor: Color3 = Color3.fromHex(Config.Appearance.DefaultPulseColor)
local initialized = false

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 초기화 · 펄스 색상
-- ────────────────────────────────────────────────────────────────

function EffectsController.init(): ()
	pulseColor = Color3.fromHex(Config.Appearance.DefaultPulseColor)
	initialized = true
	print(
		"[PulseClient] EffectsController 초기화 — 펄스 색상 "
			.. EffectsController.getPulseColorHex()
			.. " (실제 연출 재생은 2~3단계에서 연결)"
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
-- 공개 API: 연출 재생 (1단계에서는 빈 함수 — 2~3단계에서 구현)
-- ────────────────────────────────────────────────────────────────

-- 대시 궤적 연출
function EffectsController.playDash(_position: Vector3?): ()
	-- 2단계: Trail/파티클을 펄스 색상으로 잠깐 보여 줍니다.
end

-- 실드 켜짐/꺼짐 연출
function EffectsController.playShield(_active: boolean, _position: Vector3?): ()
	-- 2단계: 구형 Highlight/Beam과 펄스 색광을 켜고 끕니다.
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
	-- 2~3단계: 생성한 트레일·파티클·사운드를 정리합니다.
end

return EffectsController
