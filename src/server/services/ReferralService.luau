--!strict
-- Friend referral badges (#87). When a player joins from a friend's invite link, they get the "Joined a friend"
-- badge, and the inviter gets "Brought a friend" if they're in this server (no cross-server messaging yet, see
-- HANDOFF Known issues). The referral comes only from the player's join data, never from a client: there is no
-- remote. Each badge is awarded at most once per player per session; an award that fails is forgotten so a later
-- referral can try again. Badge ids live in Config.Referral; with both nil the service does nothing.
-- Wired in init.server.luau (PlayerAdded, PlayerRemoving). Rules: src/shared/Referral/ReferralRules.luau.
-- Spec: tests/integration/ReferralService.spec.luau

local BadgeService = game:GetService("BadgeService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ReferralRules = require(ReplicatedStorage.Shared.Referral.ReferralRules)

local ReferralService = {}
ReferralService.__index = ReferralService

export type Deps = {
	badges: ReferralRules.Badges,
	-- Defaults: player:GetJoinData(), Players:GetPlayerByUserId(), BadgeService:AwardBadgeAsync().
	-- The award runs inside pcall, so a fake or real one may error.
	getJoinData: ((player: Player) -> unknown)?,
	getPlayerByUserId: ((userId: number) -> Player?)?,
	awardBadge: ((userId: number, badgeId: number) -> boolean)?,
}

export type ReferralService = typeof(setmetatable(
	{} :: { _deps: Deps, _awarded: { [string]: boolean }, _keysByUser: { [number]: { string } } },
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

function ReferralService.new(deps: Deps): ReferralService
	return setmetatable({ _deps = deps, _awarded = {}, _keysByUser = {} }, ReferralService)
end

local function forget(self: ReferralService, userId: number, key: string)
	self._awarded[key] = nil
	local keys = self._keysByUser[userId]
	if keys then
		local index = table.find(keys, key)
		if index then
			table.remove(keys, index)
		end
	end
end

-- Marks the award before the yielding call (so a second join can't award it twice), then awards it in its own
-- thread so one slow BadgeService call doesn't hold up the next.
local function give(self: ReferralService, award: ReferralRules.Award)
	local key = ReferralRules.key(award.userId, award.badgeId)
	self._awarded[key] = true
	local keys = self._keysByUser[award.userId]
	if not keys then
		keys = {}
		self._keysByUser[award.userId] = keys
	end
	table.insert(keys, key)

	local award_: (number, number) -> boolean = self._deps.awardBadge or awardBadge
	task.spawn(function()
		local ok, result = pcall(award_, award.userId, award.badgeId)
		if not ok or result ~= true then
			forget(self, award.userId, key)
			if not ok then
				warn(`[ReferralService] awarding badge {award.badgeId} to {award.userId} failed: {result}`)
			end
		end
	end)
end

-- Players.PlayerAdded handler.
function ReferralService.playerAdded(self: ReferralService, player: Player)
	local deps = self._deps
	if not ReferralRules.enabled(deps.badges) then
		return
	end
	local read: (Player) -> unknown = deps.getJoinData or getJoinData
	local ok, joinData = pcall(read, player)
	if not ok then
		return
	end
	local referrerId = ReferralRules.referrer(joinData, player.UserId)
	if referrerId == nil then
		return
	end
	local find: (number) -> Player? = deps.getPlayerByUserId or getPlayerByUserId
	local awards = ReferralRules.awards({
		userId = player.UserId,
		referrerId = referrerId,
		inviterPresent = find(referrerId) ~= nil,
		badges = deps.badges,
		awarded = self._awarded,
	})
	for _, award in awards do
		give(self, award)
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
end

return ReferralService
