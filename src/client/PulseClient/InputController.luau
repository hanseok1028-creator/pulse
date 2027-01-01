--!strict
--[[
	PULSE · InputController (Client / StarterPlayerScripts.PulseClient.InputController)
	────────────────────────────────────────────────────────────────────────
	모바일(터치·가상 조이스틱·버튼)과 PC(키보드·마우스) 입력을 하나의 인터페이스로
	묶는 "입력 어댑터" 뼈대입니다. 모바일을 우선으로 설계합니다.

	1단계에서 하는 일
	  · 기기 종류(플랫폼)를 판별해 Mobile / Desktop 중 하나로 기억합니다.
	  · 입력 활성/비활성 상태와 이동·조준 벡터 조회 인터페이스(지금은 항상 0 벡터)를 제공합니다.
	  · Config.Input.Desktop의 키 설정을 조회하는 getBindings()를 제공합니다.

	1단계에서 하지 않는 일 (2단계)
	  · 실제 키 입력·터치·조이스틱 이벤트 바인딩 (ContextActionService / UserInputService)
	  · 대시·실드·발사 버튼 UI 생성 (HudController와 함께 2단계에서)
	  · 입력을 ActionRequest로 서버에 보내는 것

	원칙
	  · 이 모듈은 "무엇을 누르고 있는지"만 읽습니다. 이동·대시·발사 같은 게임 결과는
	    클라이언트가 직접 만들지 않고 서버 요청 → 서버 검증을 거칩니다.
]]

local UserInputService = game:GetService("UserInputService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)

local InputController = {}

export type Platform = "Mobile" | "Desktop"

local enabled = false
local platform: Platform = "Desktop"
local moveVector: Vector3 = Vector3.zero
local aimDirection: Vector3 = Vector3.zero

-- 액션 이름 → PC 기본 키 목록 (Config.Input.Desktop에서 가져옴)
local desktopBindings: { [string]: { string } } = {
	Jump = Config.Input.Desktop.Jump,
	Dash = Config.Input.Desktop.Dash,
	Shield = Config.Input.Desktop.Shield,
	Fire = Config.Input.Desktop.Fire,
	SwitchWeapon = Config.Input.Desktop.SwitchWeapon,
}

-- ────────────────────────────────────────────────────────────────
-- 공개 API
-- ────────────────────────────────────────────────────────────────

function InputController.detectPlatform(): Platform
	if UserInputService.TouchEnabled then
		-- 터치가 되는 기기(폰·태블릿, 키보드가 붙은 태블릿 포함)는 모바일 조작을 우선 제공합니다.
		return "Mobile"
	end
	return "Desktop"
end

function InputController.init(): ()
	platform = InputController.detectPlatform()
	enabled = true
	moveVector = Vector3.zero
	aimDirection = Vector3.zero
	print(
		"[PulseClient] InputController 초기화 — 플랫폼 "
			.. platform
			.. " (실제 키·터치 바인딩은 2단계에서 연결, 1인당 초당 요청 상한 "
			.. tostring(Config.Input.MaxActionsPerSecond)
			.. "회)"
	)
end

function InputController.getPlatform(): Platform
	return platform
end

function InputController.isMobile(): boolean
	return platform == "Mobile"
end

function InputController.isEnabled(): boolean
	return enabled
end

-- 입력을 끄면 이동·조준 벡터를 즉시 0으로 되돌립니다(메뉴·매치 종료 시 사용 예정).
function InputController.setEnabled(value: boolean): ()
	enabled = value
	if not enabled then
		moveVector = Vector3.zero
		aimDirection = Vector3.zero
	end
end

-- 2단계에서 실제 입력 상태가 채워집니다. 지금은 항상 0 벡터.
function InputController.getMoveVector(): Vector3
	if not enabled then
		return Vector3.zero
	end
	return moveVector
end

-- 2단계에서 실제 조준 방향이 채워집니다. 지금은 항상 0 벡터.
function InputController.getAimDirection(): Vector3
	if not enabled then
		return Vector3.zero
	end
	return aimDirection
end

-- 액션에 연결된 PC 키 목록을 돌려줍니다(없으면 nil). HUD 키 안내 등에 사용 예정.
function InputController.getBindings(action: string): { string }?
	local keys: { string }? = desktopBindings[action]
	return keys
end

-- 모바일 터치 버튼 크기 등 입력 관련 UI 설정을 돌려줍니다.
function InputController.getTouchButtonSize(): number
	return Config.Input.Mobile.TouchButtonSize
end

function InputController.getJoystickRadius(): number
	return Config.Input.Mobile.JoystickRadius
end

function InputController.destroy(): ()
	enabled = false
	moveVector = Vector3.zero
	aimDirection = Vector3.zero
end

return InputController
