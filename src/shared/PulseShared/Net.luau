--!strict
--[[
	PULSE · Net (Shared / ReplicatedStorage.PulseShared.Net)
	────────────────────────────────────────────────────────────────────────
	RemoteEvent / RemoteFunction을 "한곳에서, 중복 없이" 만들고 찾는 유틸입니다.

	서버:
	    Net.ensureAllRemotes()        -- Constants.Remotes에 정의된 Remote를 전부 준비
	    Net.setServerReady(true)      -- 클라이언트에게 "서버 준비 완료" 신호
	클라이언트:
	    Net.waitForServerReady(20)    -- 서버 준비 신호를 기다림
	    local event = Net.getRemoteEvent(Constants.Remotes.Events.ActionRequest)

	규칙
	  · Remote 생성은 서버에서만 합니다. (클라이언트가 만들면 복제 충돌이 납니다)
	  · 폴더/Remote를 만들 때는 FindFirstChild → 없거나 타입이 다르면 새로 만듭니다.
	  · Remote 이름은 반드시 Constants.Remotes.Events / Functions에 있는 것만 허용합니다.
	  · 이 모듈은 서버 서비스나 클라이언트 컨트롤러를 require하지 않습니다 (공용 전용).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Constants = require(script.Parent.Constants)

local Net = {}

local FOLDER_NAME = Constants.Remotes.FolderName
local READY_ATTRIBUTE = Constants.Remotes.ReadyAttribute

-- 허용된 이름 목록 (오타로 엉뚱한 Remote가 만들어지는 것을 막습니다)
local knownEventNames: { [string]: boolean } = {}
local knownFunctionNames: { [string]: boolean } = {}

for _, eventName in Constants.Remotes.Events do
	knownEventNames[eventName] = true
end
for _, functionName in Constants.Remotes.Functions do
	knownFunctionNames[functionName] = true
end

local function assertServer(methodName: string): ()
	if not RunService:IsServer() then
		error("[PulseNet] " .. methodName .. "은(는) 서버에서만 호출할 수 있습니다.", 3)
	end
end

function Net.isServer(): boolean
	return RunService:IsServer()
end

function Net.isClient(): boolean
	return RunService:IsClient()
end

-- 서버: ReplicatedStorage.PulseRemotes 폴더를 가져오거나 만듭니다.
function Net.getOrCreateRemotesFolder(): Folder
	assertServer("Net.getOrCreateRemotesFolder")
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end
	if existing then
		existing:Destroy() -- 같은 이름의 다른 종류 인스턴스가 있으면 정리
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = ReplicatedStorage
	return folder
end

-- 서버: RemoteEvent 하나를 준비합니다. 이미 있으면 그대로 돌려줍니다.
function Net.ensureRemoteEvent(name: string): RemoteEvent
	assertServer("Net.ensureRemoteEvent")
	if not knownEventNames[name] then
		error("[PulseNet] Constants.Remotes.Events에 없는 RemoteEvent 이름입니다: " .. tostring(name), 2)
	end
	local folder = Net.getOrCreateRemotesFolder()
	local existing = folder:FindFirstChild(name)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local event = Instance.new("RemoteEvent")
	event.Name = name
	event.Parent = folder
	return event
end

-- 서버: RemoteFunction 하나를 준비합니다. 이미 있으면 그대로 돌려줍니다.
function Net.ensureRemoteFunction(name: string): RemoteFunction
	assertServer("Net.ensureRemoteFunction")
	if not knownFunctionNames[name] then
		error("[PulseNet] Constants.Remotes.Functions에 없는 RemoteFunction 이름입니다: " .. tostring(name), 2)
	end
	local folder = Net.getOrCreateRemotesFolder()
	local existing = folder:FindFirstChild(name)
	if existing and existing:IsA("RemoteFunction") then
		return existing
	end
	if existing then
		existing:Destroy()
	end
	local remoteFunction = Instance.new("RemoteFunction")
	remoteFunction.Name = name
	remoteFunction.Parent = folder
	return remoteFunction
end

-- 서버: Constants.Remotes에 정의된 모든 Remote를 한 번에 준비합니다.
function Net.ensureAllRemotes(): ()
	assertServer("Net.ensureAllRemotes")
	Net.getOrCreateRemotesFolder()
	for _, eventName in Constants.Remotes.Events do
		Net.ensureRemoteEvent(eventName)
	end
	for _, functionName in Constants.Remotes.Functions do
		Net.ensureRemoteFunction(functionName)
	end
end

-- 클라이언트(또는 서버): 이미 만들어진 RemoteEvent를 찾습니다. 서버가 만들 때까지 기다립니다.
function Net.getRemoteEvent(name: string): RemoteEvent
	if not knownEventNames[name] then
		error("[PulseNet] Constants.Remotes.Events에 없는 RemoteEvent 이름입니다: " .. tostring(name), 2)
	end
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	if not folder:IsA("Folder") then
		error("[PulseNet] " .. FOLDER_NAME .. " 폴더가 아닌 인스턴스가 있습니다.")
	end
	local remote = folder:WaitForChild(name)
	if not remote:IsA("RemoteEvent") then
		error("[PulseNet] " .. tostring(name) .. "은(는) RemoteEvent가 아닙니다.")
	end
	return remote
end

-- 클라이언트(또는 서버): 이미 만들어진 RemoteFunction을 찾습니다.
function Net.getRemoteFunction(name: string): RemoteFunction
	if not knownFunctionNames[name] then
		error("[PulseNet] Constants.Remotes.Functions에 없는 RemoteFunction 이름입니다: " .. tostring(name), 2)
	end
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	if not folder:IsA("Folder") then
		error("[PulseNet] " .. FOLDER_NAME .. " 폴더가 아닌 인스턴스가 있습니다.")
	end
	local remote = folder:WaitForChild(name)
	if not remote:IsA("RemoteFunction") then
		error("[PulseNet] " .. tostring(name) .. "은(는) RemoteFunction이 아닙니다.")
	end
	return remote
end

-- 서버: Remote 준비가 끝났다고 표시합니다. 클라이언트의 waitForServerReady가 이 값을 봅니다.
function Net.setServerReady(ready: boolean): ()
	assertServer("Net.setServerReady")
	local folder = Net.getOrCreateRemotesFolder()
	folder:SetAttribute(READY_ATTRIBUTE, ready)
end

-- 클라이언트: 서버가 Remote를 다 만들 때까지 기다립니다.
-- 반환: 시간 안에 준비되면 true, 시간 초과면 false (게임은 계속 진행 가능)
function Net.waitForServerReady(timeoutSeconds: number?): boolean
	local timeout = if timeoutSeconds ~= nil then timeoutSeconds else 15
	local deadline = os.clock() + timeout

	local folderInstance = ReplicatedStorage:WaitForChild(FOLDER_NAME, timeout)
	if folderInstance == nil or not folderInstance:IsA("Folder") then
		return false
	end
	local folder = folderInstance :: Folder

	if folder:GetAttribute(READY_ATTRIBUTE) == true then
		return true
	end

	while os.clock() < deadline do
		task.wait(0.1)
		if folder:GetAttribute(READY_ATTRIBUTE) == true then
			return true
		end
	end
	return false
end

return Net
