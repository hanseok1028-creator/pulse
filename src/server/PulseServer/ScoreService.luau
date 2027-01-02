--!strict
--[[
	PULSE · ScoreService (Server / ServerScriptService.PulseServer.ScoreService)
	────────────────────────────────────────────────────────────────────────
	4단계: 플레이어별 전투 기록(처치·사망·점수·연속 처치·피해량·명중·실드 방어)을
	"서버에서만" 관리하는 모듈입니다. 클라이언트가 점수·처치 수를 보낼 경로는 없습니다.

	무엇을 기록하나 (플레이어별)
	  · kills        : 처치 수
	  · deaths       : 사망 수
	  · score        : 점수 (처치 1회 = Config.Scoring.KillScore)
	  · streak       : 현재 연속 처치 수 (사망하면 0으로 초기화)
	  · maxStreak    : 최고 연속 처치 수
	  · damageDealt  : 입힌 총 피해량
	  · shotsFired   : 발사 횟수
	  · shotsHit     : 적중(실제 피해를 준) 횟수
	  · shieldBlocks : 실드로 막아낸 공격 횟수

	처치 판정 규칙 (중복 처치 방지)
	  · recordKill(killer, victim, weaponId)은 victim의 IsDead 표시를 확인해 "처음 한 번만" 기록합니다.
	  · 같은 victim을 다시 처치해도 두 번째부터는 nil을 돌려주고 아무것도 바꾸지 않습니다.
	  · 자기 자신(자해·자살) 처치에는 처치 수·점수·연속 처치를 지급하지 않습니다(사망만 기록).
	  · 부활(resetForRespawn)하면 IsDead를 풀어 다시 처치 기록을 받을 수 있게 합니다.
	  · 처치가 기록되면 킬 피드 항목(killerName·victimName·weaponId·streak·scoreAwarded)을
	    setKillFeedListener로 등록한 함수(init.server → KillFeed Remote FireAllClients)로 보냅니다.

	경기 종료 통계
	  · MatchService.onChanged 리스너로 Phase가 Ended가 되는 순간 snapshotSummary()로 스냅샷을 뜹니다.
	  · getSummary()는 현재 플레이어별 통계 표, getLastSummary()는 경기 종료 시점 스냅샷입니다.
	  · MatchService.setSummaryProvider(ScoreService.getSummary)로 MatchService.getSummary()에서도 조회됩니다.

	원칙
	  · 모든 함수는 플레이어(UserId)별로 상태를 분리해 다른 플레이어 기록에 영향을 주지 않습니다.
	  · 시간은 atTime(테스트·재현용)을 받을 수 있으며 기본은 os.clock()입니다.
]]--

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.PulseShared.Config)
local Constants = require(ReplicatedStorage.PulseShared.Constants)
local Types = require(ReplicatedStorage.PulseShared.Types)

local MatchService = require(script.Parent.MatchService)

local ScoreService = {}

export type KillFeedListener = (entry: Types.KillFeedEntry) -> ()

type Entry = {
	UserId: number,
	DisplayName: string,
	IsDead: boolean,
	kills: number,
	deaths: number,
	score: number,
	streak: number,
	maxStreak: number,
	damageDealt: number,
	shotsFired: number,
	shotsHit: number,
	shieldBlocks: number,
}

local entries: { [number]: Entry } = {}
local killFeedListener: KillFeedListener? = nil
local lastSummary: { [number]: Types.ScoreStats } = {}
local departed: { [number]: Types.ScoreStats } = {}
local unsubscribeMatch: (() -> ())? = nil

-- ────────────────────────────────────────────────────────────────
-- 내부 도우미
-- ────────────────────────────────────────────────────────────────

local function displayNameOf(player: Player): string
	local name = (player :: any).DisplayName
	if type(name) == "string" and #name > 0 then
		return name
	end
	if type(player.Name) == "string" and #player.Name > 0 then
		return player.Name
	end
	return "플레이어" .. tostring(player.UserId)
end

local function toStats(entry: Entry): Types.ScoreStats
	return {
		UserId = entry.UserId,
		DisplayName = entry.DisplayName,
		kills = entry.kills,
		deaths = entry.deaths,
		score = entry.score,
		streak = entry.streak,
		maxStreak = entry.maxStreak,
		damageDealt = entry.damageDealt,
		shotsFired = entry.shotsFired,
		shotsHit = entry.shotsHit,
		shieldBlocks = entry.shieldBlocks,
	}
end

local function newEntry(player: Player): Entry
	return {
		UserId = player.UserId,
		DisplayName = displayNameOf(player),
		IsDead = false,
		kills = 0,
		deaths = 0,
		score = 0,
		streak = 0,
		maxStreak = 0,
		damageDealt = 0,
		shotsFired = 0,
		shotsHit = 0,
		shieldBlocks = 0,
	}
end

local function broadcastKillFeed(entry: Types.KillFeedEntry): ()
	local listener = killFeedListener
	if listener == nil then
		return
	end
	local ok, err = pcall(listener, entry)
	if not ok then
		warn("[PulseServer] ScoreService 킬 피드 알림 오류: " .. tostring(err))
	end
end

-- 경기 준비(Starting) 때 이전 경기 기록을 비우고, 경기 종료(Ended) 때 통계를 스냅샷으로 남깁니다.
local function onMatchStateChanged(matchState: Types.MatchState): ()
	if matchState.Phase == Constants.MatchPhase.Starting then
		ScoreService.resetForMatch()
		return
	end
	if matchState.Phase ~= Constants.MatchPhase.Ended then
		return
	end
	ScoreService.snapshotSummary()
end

-- ────────────────────────────────────────────────────────────────
-- 공개 API: 초기화 · 알림 · 정리
-- ────────────────────────────────────────────────────────────────

function ScoreService.init(): ()
	entries = {}
	killFeedListener = nil
	lastSummary = {}
	departed = {}
	if unsubscribeMatch ~= nil then
		local unsubscribe = unsubscribeMatch
		unsubscribeMatch = nil
		unsubscribe()
	end
	unsubscribeMatch = MatchService.onChanged(onMatchStateChanged)
	MatchService.setSummaryProvider(ScoreService.getSummary)
	print(
		"[PulseServer] ScoreService 초기화 — 처치 점수 "
			.. tostring(Config.Scoring.KillScore)
			.. " · 처치/사망/점수/연속 처치/피해량/명중/실드 방어 기록 준비"
	)
end

-- 킬 피드 전송 함수(init.server가 KillFeed RemoteEvent FireAllClients를 연결)
function ScoreService.setKillFeedListener(listener: KillFeedListener?): ()
	killFeedListener = listener
end

-- 플레이어 기록 표를 가져오고, 없으면 0으로 새로 만듭니다.
function ScoreService.ensure(player: Player): Entry
	local existing: Entry? = entries[player.UserId]
	if existing ~= nil then
		existing.DisplayName = displayNameOf(player)
		return existing
	end
	local entry = newEntry(player)
	entries[player.UserId] = entry
	return entry
end

function ScoreService.get(player: Player): Entry?
	local entry: Entry? = entries[player.UserId]
	return entry
end

-- 플레이어 1명의 통계 복사본(읽기 전용 용도).
function ScoreService.getStats(player: Player): Types.ScoreStats
	local entry = ScoreService.ensure(player)
	return toStats(entry)
end

-- ────────────────────────────────────────────────────────────────
-- 전투 기록
-- ────────────────────────────────────────────────────────────────

function ScoreService.recordShotFired(player: Player): number
	local entry = ScoreService.ensure(player)
	entry.shotsFired += 1
	return entry.shotsFired
end

-- 적중(실제로 피해를 준 경우) 1회: 명중 수 +1, 입힌 피해 누적.
function ScoreService.recordHit(player: Player, damage: number): number
	local entry = ScoreService.ensure(player)
	if type(damage) == "number" and damage == damage and damage > 0 then
		entry.shotsHit += 1
		entry.damageDealt += damage
	end
	return entry.damageDealt
end

-- 실드로 공격을 막아낸 방어자 기록.
function ScoreService.recordShieldBlock(defender: Player): number
	local entry = ScoreService.ensure(defender)
	entry.shieldBlocks += 1
	return entry.shieldBlocks
end

-- 사망 1회 기록(처음 한 번만). 이미 죽음으로 기록된 플레이어면 false.
function ScoreService.recordDeath(victim: Player): boolean
	local entry = ScoreService.ensure(victim)
	if entry.IsDead then
		return false
	end
	entry.IsDead = true
	entry.deaths += 1
	entry.streak = 0
	return true
end

-- 처치 1건 기록. 반환: 킬 피드 항목(이미 기록된 사망이면 nil).
--   · 본인(자해·자살) 처치는 처치 수·점수·연속 처치를 지급하지 않습니다(사망만 기록).
--   · 정상 처치: 킬러 kills+1, streak+1, maxStreak 갱신, score += Config.Scoring.KillScore.
function ScoreService.recordKill(killer: Player?, victim: Player, weaponId: string?, _atTime: number?): Types.KillFeedEntry?
	local victimEntry = ScoreService.ensure(victim)
	if not ScoreService.recordDeath(victim) then
		return nil -- 중복 처치 방지: 이미 사망으로 기록됨
	end

	local killerEntry: Entry? = nil
	local isSelfKill = killer == nil or killer.UserId == victim.UserId
	if not isSelfKill and killer ~= nil then
		killerEntry = ScoreService.ensure(killer)
		killerEntry.kills += 1
		killerEntry.streak += 1
		if killerEntry.streak > killerEntry.maxStreak then
			killerEntry.maxStreak = killerEntry.streak
		end
		killerEntry.score += Config.Scoring.KillScore
	end

	local info: Types.KillFeedEntry = {
		killerUserId = if killerEntry ~= nil then killerEntry.UserId else nil,
		killerName = if killerEntry ~= nil then killerEntry.DisplayName else "",
		victimUserId = victimEntry.UserId,
		victimName = victimEntry.DisplayName,
		weaponId = weaponId,
		streak = if killerEntry ~= nil then killerEntry.streak else 0,
		scoreAwarded = if killerEntry ~= nil then Config.Scoring.KillScore else 0,
	}
	broadcastKillFeed(info)

	-- 5단계: 매치 점수 반영(처치 × 모드 KillPoints · 목표 점수 도달 시 즉시 종료) + 리스폰 타이머 시작.
	--   · MatchService.onKillRecorded는 참가자·진행 중일 때만 점수를 올립니다.
	--   · 목표 점수 도달로 매치가 끝났으면 onPlayerDied는 무시됩니다(경기 종료 후 리스폰 중단).
	local okKill, errKill = pcall(MatchService.onKillRecorded, killer, victim, weaponId)
	if not okKill then
		warn("[PulseServer] ScoreService 매치 점수 반영 오류: " .. tostring(errKill))
	end
	if MatchService.getPhase() == Constants.MatchPhase.InProgress then
		local okDeath, errDeath = pcall(MatchService.onPlayerDied, victim)
		if not okDeath then
			warn("[PulseServer] ScoreService 리스폰 예약 오류: " .. tostring(errDeath))
		end
	end
	return info
end

-- ────────────────────────────────────────────────────────────────
-- 부활 · 경기 종료 통계 · 퇴장 정리
-- ────────────────────────────────────────────────────────────────

-- 5단계: 새 경기 시작 시 이전 경기 기록을 비웁니다(연속 매치 독립성).
-- 이전 경기 결과 스냅샷(lastSummary)은 새 경기가 시작될 때까지 유지하고 여기서 비웁니다.
function ScoreService.resetForMatch(): ()
	entries = {}
	departed = {}
	lastSummary = {}
end

-- 부활: 사망 표시를 풀어 다시 처치 기록을 받을 수 있게 합니다(누적 통계는 유지).
function ScoreService.resetForRespawn(player: Player): ()
	local entry = ScoreService.ensure(player)
	entry.IsDead = false
end

-- 현재 플레이어별 통계 표(복사본) — 없어진 플레이어의 최종 기록도 포함합니다.
function ScoreService.getSummary(): { [number]: Types.ScoreStats }
	local summary: { [number]: Types.ScoreStats } = {}
	for userId, stats in departed do
		summary[userId] = stats
	end
	for userId, entry in entries do
		summary[userId] = toStats(entry)
	end
	return summary
end

-- 경기 종료 시점의 통계 스냅샷을 남기고 돌려줍니다.
function ScoreService.snapshotSummary(): { [number]: Types.ScoreStats }
	lastSummary = ScoreService.getSummary()
	return lastSummary
end

-- 마지막으로 남긴 경기 종료 통계 스냅샷(없으면 현재 요약).
function ScoreService.getLastSummary(): { [number]: Types.ScoreStats }
	if next(lastSummary) ~= nil then
		return lastSummary
	end
	return ScoreService.getSummary()
end

-- 퇴장: 최종 기록을 남기고 진행 중인 표를 정리합니다.
function ScoreService.remove(player: Player): Types.ScoreStats?
	local entry: Entry? = entries[player.UserId]
	if entry == nil then
		return nil
	end
	local stats = toStats(entry)
	departed[player.UserId] = stats
	entries[player.UserId] = nil
	return stats
end

return ScoreService
