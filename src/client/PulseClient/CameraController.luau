--!strict
--[[
	PULSE · CameraController (Client / StarterPlayerScripts.PulseClient.CameraController)
	────────────────────────────────────────────────────────────────────────
	6단계 수정(v0.6.1): 카메라가 항상 로컬 플레이어 캐릭터를 추적하도록 관리합니다.

	이전 문제
	  · LobbyController가 로비에서 CameraType = Scriptable + CFrame 고정으로 로비 환영 뷰를 비췄고,
	    로비를 벗어날 때 CameraType만 되돌리고 CameraSubject·캐릭터 재연결을 하지 않았습니다.
	  · CharacterAutoLoads=false 환경에서 서버가 LoadCharacter로 캐릭터를 새로 만들 때(리스폰·로비 복귀)
	    CameraSubject가 이전(또는 없는) Humanoid를 가리킨 채 남아 카메라가 엉뚱한 곳을 바라볼 수 있었습니다.

	이 모듈이 하는 일
	  · followCharacter(character): CameraType = Custom · CameraSubject = 그 캐릭터의 Humanoid
	  · bind(player): CharacterAdded마다 새 캐릭터로 CameraSubject를 다시 연결(리스폰 대응)
	  · ensureFollow(): 현재 LocalPlayer.Character 기준으로 다시 연결(단계 전환 때 호출)
	카메라 연출(흔들림·줌 등)은 하지 않습니다. 로비에서도 같은 3인칭 추적으로 플레이어를 비춥니다.
]]--

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local CameraController = {}

local followConnection: RBXScriptConnection? = nil
local currentCharacter: Model? = nil
local currentSubject: Humanoid? = nil

local function getHumanoid(character: Model?): Humanoid?
	if character == nil then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

-- 지정한 캐릭터의 Humanoid를 카메라 추적 대상으로 연결합니다. 성공 시 true.
function CameraController.followCharacter(character: Model?): boolean
	local humanoid = getHumanoid(character)
	if humanoid == nil then
		return false
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return false
	end
	currentCharacter = character
	currentSubject = humanoid
	-- Custom으로 먼저 되돌린 뒤 대상을 지정해야 Scriptable 상태가 남아 있어도 추적이 시작됩니다.
	camera.CameraType = Enum.CameraType.Custom
	camera.CameraSubject = humanoid
	return true
end

-- 현재 LocalPlayer.Character를 다시 추적합니다(단계 전환·초기화 때 호출).
function CameraController.ensureFollow(): boolean
	local player = Players.LocalPlayer
	if player == nil then
		return false
	end
	return CameraController.followCharacter(player.Character)
end

-- LocalPlayer의 CharacterAdded에 연결해 새 캐릭터(리스폰·로비 복귀)마다 카메라를 재연결합니다.
function CameraController.bind(player: Player?): ()
	if followConnection ~= nil then
		followConnection:Disconnect()
		followConnection = nil
	end
	currentCharacter = nil
	currentSubject = nil
	if player == nil then
		return
	end
	if player.Character ~= nil then
		CameraController.followCharacter(player.Character)
	end
	followConnection = player.CharacterAdded:Connect(function(character: Model)
		if not CameraController.followCharacter(character) then
			-- 아주 드물게 Humanoid가 같은 프레임에 아직 없을 때를 대비해 다음 기회에 한 번 더 시도합니다.
			task.defer(function()
				CameraController.followCharacter(character)
			end)
		end
	end)
end

function CameraController.getSubject(): Humanoid?
	return currentSubject
end

function CameraController.getCharacter(): Model?
	return currentCharacter
end

function CameraController.isBound(): boolean
	return followConnection ~= nil
end

function CameraController.destroy(): ()
	if followConnection ~= nil then
		followConnection:Disconnect()
		followConnection = nil
	end
	currentCharacter = nil
	currentSubject = nil
end

return CameraController
