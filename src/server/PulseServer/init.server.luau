--!strict
--[[
	PULSE · PulseServer (Script / ServerScriptService.PulseServer/init.server.luau)
	────────────────────────────────────────────────────────────────────────
	서버의 시작점입니다. Roblox가 서버에서 이 스크립트를 자동으로 실행합니다.

	부팅 순서
	  1) Config.validate() — 수치 정합성 검사 (문제가 있으면 서버 시작을 멈추고 경고)
	  2) Net.ensureAllRemotes() — ReplicatedStorage.PulseRemotes 안에 Remote 준비
	  3) 서비스 초기화: Data → Map → Energy → Match → Combat
	  4) 상태 변경 → 클라이언트 알림(RemoteEvent) 연결
	  5) 플레이어 입장/퇴장 처리 (1단계: 메모리 프로필만 준비)
	  6) ActionRequest 수신 경로 연결 (1단계: 형식 검사 후 "2단계 예정" 응답)
	  7) Net.setServerReady(true) — 클라이언트에게 준비 완료 신호

	1단계에서는 게임 플레이 로직(전투·매치 진행·이동)을 실행하지 않습니다.
	자식 ModuleScript:
	    DataService · MapService · EnergyService · MatchService · CombatService
]]

local Players = game:GetService("Players")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Net = require(ReplicatedStorage.PulseShared.Net)

local DataService = require(script:WaitForChild("DataService"))
local MapService = require(script:WaitForChild("MapService"))
local EnergyService = require(script:WaitForChild("EnergyService"))
local MatchService = require(script:WaitForChild("MatchService"))
local CombatService = require(script:WaitForChild("CombatService"))

local function log(message: string): ()
	print("[PulseServer] " .. message)
end

-- ────────────────────────────── 1) Config 검증 ──────────────────────────────

local configOk, issues = Config.validate()
if not configOk then
	for _, issue in issues do
		warn("[PulseServer] Config 오류: " .. issue)
	end
	error("[PulseServer] Config 검증 실패 — 서버를 시작할 수 없습니다. (" .. tostring(#issues) .. "건)")
end

-- ────────────────────────────── 2) Remote 준비 ──────────────────────────────

Net.ensureAllRemotes()
local actionRequest = Net.ensureRemoteEvent(Constants.Remotes.Events.ActionRequest)
local actionResponse = Net.ensureRemoteEvent(Constants.Remotes.Events.ActionResponse)
local matchStateChanged = Net.ensureRemoteEvent(Constants.Remotes.Events.MatchStateChanged)
local playerStateChanged = Net.ensureRemoteEvent(Constants.Remotes.Events.PlayerStateChanged)

-- ────────────────────────────── 3) 서비스 초기화 ──────────────────────────────
-- 순서 중요: Data(플레이어 데이터) → Map(맵 정보) → Energy(에너지) → Match(매치) → Combat(전투 검증)

DataService.init()
MapService.init()
EnergyService.init()
MatchService.init()
CombatService.init()

-- ────────────────────────────── 4) 상태 변경 → 클라이언트 알림 ──────────────────────────────

EnergyService.setNotifier(function(player: Player, entry: any)
	playerStateChanged:FireClient(player, {
		userId = player.UserId,
		energy = entry.Current,
		maxEnergy = entry.Max,
		shieldActive = entry.ShieldActive,
	})
end)

MatchService.onChanged(function(matchState: any)
	matchStateChanged:FireAllClients(matchState)
end)

-- ────────────────────────────── 5) 플레이어 입장 / 퇴장 ──────────────────────────────
-- 1단계: DataStore를 부르지 않고 메모리 프로필만 준비합니다. (실제 저장·불러오기는 2단계)

local function onPlayerAdded(player: Player): ()
	if DataService.getProfile(player) ~= nil then
		return
	end
	local profile = DataService.loadProfile(player)
	EnergyService.ensure(player)
	log("플레이어 준비 완료 — " .. player.Name .. " (펄스 색상 " .. tostring(profile.PulseColor) .. ")")
end

local function onPlayerRemoving(player: Player): ()
	MatchService.unregisterPlayer(player)
	EnergyService.remove(player)
	DataService.releaseProfile(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, existingPlayer in Players:GetPlayers() do
	onPlayerAdded(existingPlayer)
end

-- ────────────────────────────── 6) 요청 수신 경로 ──────────────────────────────
-- 1단계: 클라이언트 요청이 서버까지 도착하는 경로만 연결합니다.
-- 실제 처리(대시·실드·발사·무기 변경)는 2단계에서 CombatService 등으로 분배합니다.

actionRequest.OnServerEvent:Connect(function(player: Player, request: any)
	if type(request) ~= "table" or type(request.action) ~= "string" then
		actionResponse:FireClient(player, { ok = false, code = Constants.Errors.InvalidPayload })
		return
	end
	actionResponse:FireClient(player, {
		ok = false,
		code = Constants.Errors.NotImplemented,
		action = request.action,
	})
end)

-- ────────────────────────────── 7) 안전 종료 ──────────────────────────────

game:BindToClose(function()
	log("서버 종료 — 플레이어 상태 정리")
	for _, player in Players:GetPlayers() do
		MatchService.unregisterPlayer(player)
		EnergyService.remove(player)
		DataService.releaseProfile(player)
	end
end)

-- ────────────────────────────── 8) 준비 완료 ──────────────────────────────

Net.setServerReady(true)
log(
	"1단계 구조 초기화 완료 — PULSE v"
		.. Config.Version
		.. " / 무기 "
		.. tostring(#Config.WeaponOrder)
		.. "종 / 모드 "
		.. tostring(#Config.ModeOrder)
		.. "종 / 맵 "
		.. tostring(MapService.getCurrentMapId())
)
