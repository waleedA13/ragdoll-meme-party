--!strict
-- Friend referral badges (#87). When a player joins from a friend's invite link, they get the "Joined a friend"
-- badge, and the inviter gets "Brought a friend" when both are in this server at the same time, whoever loads
-- first. No cross-server messaging yet (HANDOFF Known issues). The referral comes only from the player's join data,
-- never from a client: there is no remote. Badge ids and timings live in Config.Referral; with both ids nil the
-- service does nothing.
-- Timing (HANDOFF §7): the check waits for the joiner's first character (bounded), so the badge toast lands in
-- view, then reads the join data; with no referral yet it reads once more after a short delay. Every wait stops
-- when the player leaves.
-- Awards: each badge at most once per player per server session (marks in memory, cleared on leave). The mark is
-- set before the yielding call. A call that errors is tried again after each delay in AwardRetryDelays while that
-- session lasts, then forgotten so a later referral can try again. A `false` answer is final for the session.
-- Marks are per session only. Any reward other than a badge needs a saved once-per-invitee claim in the player's
-- profile, plus a per-inviter cap and cooldown (Roblox's referral guide), before it goes here.
-- Wired in init.server.luau (PlayerAdded, PlayerRemoving). Rules: src/shared/Referral/ReferralRules.luau.
-- Spec: tests/integration/ReferralService.spec.luau

local BadgeService = game:GetService("BadgeService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ReferralRules = require(ReplicatedStorage.Shared.Referral.ReferralRules)

local ReferralService = {}
ReferralService.__index = ReferralService

export type Settings = {
	JoinedFriendBadgeId: number?,
	BroughtFriendBadgeId: number?,
	CharacterWaitSeconds: number,
	SecondReadDelaySeconds: number,
	AwardRetryDelays: { number },
}

export type Deps = {
	config: Settings,
	-- Defaults: player:GetJoinData(), Players:GetPlayerByUserId(), BadgeService:AwardBadgeAsync(), task.wait,
	-- and a bounded wait for the player's first character. The award runs inside pcall, so it may error.
	getJoinData: ((player: Player) -> unknown)?,
	getPlayerByUserId: ((userId: number) -> Player?)?,
	awardBadge: ((userId: number, badgeId: number) -> boolean)?,
	wait: ((seconds: number) -> ())?,
	waitForCharacter: ((player: Player, timeoutSeconds: number) -> ())?,
}

type Token = { any } -- a fresh table per award, so an older session's late result can't touch a newer mark

export type ReferralService = typeof(setmetatable(
	{} :: {
		_deps: Deps,
		_awarded: { [string]: Token },
		_keysByUser: { [number]: { string } },
		_referrerOf: { [number]: number }, -- referred friends in this server, to their inviter
	},
	ReferralService
))

local function getJoinData(player: Player): unknown
	return player:GetJoinData()
end

local function getPlayerByUserId(userId: number): Player?
	return Players:GetPlayerByUserId(userId)
end

local function awardBadge(userId: number, badgeId: number): boolean
	return BadgeService:AwardBadgeAsync(userId, badgeId)
end

local function waitForCharacter(player: Player, timeoutSeconds: number)
	if player.Character then
		return
	end
	local arrived = false
	local connection = player.CharacterAdded:Once(function()
		arrived = true
	end)
	local waited = 0
	while not arrived and waited < timeoutSeconds and player.Parent == Players do
		waited += task.wait(0.25)
	end
	connection:Disconnect()
end

function ReferralService.new(deps: Deps): ReferralService
	return setmetatable({ _deps = deps, _awarded = {}, _keysByUser = {}, _referrerOf = {} }, ReferralService)
end

local function find(self: ReferralService, userId: number): Player?
	local lookup: (number) -> Player? = self._deps.getPlayerByUserId or getPlayerByUserId
	return lookup(userId)
end

local function mark(self: ReferralService, userId: number, key: string): Token
	local token: Token = {}
	self._awarded[key] = token
	local keys = self._keysByUser[userId]
	if not keys then
		keys = {}
		self._keysByUser[userId] = keys
	end
	table.insert(keys, key)
	return token
end

local function forget(self: ReferralService, userId: number, key: string, token: Token)
	if self._awarded[key] ~= token then
		return -- a newer session owns this mark now
	end
	self._awarded[key] = nil
	local keys = self._keysByUser[userId]
	local index = keys and table.find(keys, key)
	if keys and index then
		table.remove(keys, index)
	end
end

-- Marks the award before the yielding call (so a second join can't award it twice), then awards it in its own
-- thread so one slow BadgeService call doesn't hold up the next.
local function give(self: ReferralService, award: ReferralRules.Award)
	local key = ReferralRules.key(award.userId, award.badgeId)
	local token = mark(self, award.userId, key)
	local deps = self._deps
	local awardFn: (number, number) -> boolean = deps.awardBadge or awardBadge
	local pause: (number) -> () = deps.wait or task.wait
	local delays = deps.config.AwardRetryDelays

	task.spawn(function()
		for attempt = 1, #delays + 1 do
			local ok, result = pcall(awardFn, award.userId, award.badgeId)
			if ok then
				return -- true: awarded; false: Roblox said no, and the mark stays for this session
			end
			local delay = delays[attempt]
			if delay == nil then
				forget(self, award.userId, key, token)
				warn(`[ReferralService] awarding badge {award.badgeId} failed: {result}`)
				return
			end
			pause(delay)
			if self._awarded[key] ~= token or find(self, award.userId) == nil then
				return -- the player left, or a newer session owns the mark
			end
		end
	end)
end

local function readReferrer(self: ReferralService, player: Player): number?
	local ok, joinData = pcall(self._deps.getJoinData or getJoinData, player)
	if not ok then
		return nil
	end
	return ReferralRules.referrer(joinData, player.UserId)
end

-- Players.PlayerAdded handler. Yields (bounded); every wait ends early if the player leaves.
function ReferralService.playerAdded(self: ReferralService, player: Player)
	local deps = self._deps
	local config = deps.config
	if not ReferralRules.enabled(config) then
		return
	end
	local function here(): boolean
		return find(self, player.UserId) == player
	end

	local waitForFirstCharacter: (Player, number) -> () = deps.waitForCharacter or waitForCharacter
	local pause: (number) -> () = deps.wait or task.wait

	waitForFirstCharacter(player, config.CharacterWaitSeconds)
	if not here() then
		return
	end
	local referrerId = readReferrer(self, player)
	if referrerId == nil then
		pause(config.SecondReadDelaySeconds)
		if not here() then
			return
		end
		referrerId = readReferrer(self, player)
	end

	if referrerId ~= nil then
		self._referrerOf[player.UserId] = referrerId
		local awards = ReferralRules.awards({
			userId = player.UserId,
			referrerId = referrerId,
			inviterPresent = find(self, referrerId) ~= nil,
			badges = config,
			awarded = self._awarded,
		})
		for _, award in awards do
			give(self, award)
		end
	end

	-- Friends this player invited who loaded first: the inviter's badge comes now.
	for friendId, inviterId in self._referrerOf do
		if inviterId ~= player.UserId then
			continue
		end
		local awards = ReferralRules.awards({
			userId = friendId,
			referrerId = player.UserId,
			inviterPresent = true,
			badges = config,
			awarded = self._awarded,
		})
		for _, award in awards do
			if award.userId == player.UserId then
				give(self, award)
			end
		end
	end
end

-- Players.PlayerRemoving handler: the next session starts fresh.
function ReferralService.playerRemoving(self: ReferralService, player: Player)
	local keys = self._keysByUser[player.UserId]
	if keys then
		for _, key in keys do
			self._awarded[key] = nil
		end
		self._keysByUser[player.UserId] = nil
	end
	self._referrerOf[player.UserId] = nil
end

return ReferralService
