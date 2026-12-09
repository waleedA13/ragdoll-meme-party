--!strict
-- Friend referral badges (#87), pure rules. Roblox's referral system puts the inviter's user id in the joining
-- player's join data (`Player:GetJoinData().ReferredByPlayerId`, 0 or missing when there is none). The server reads
-- it; nothing here comes from a client. Badges are cosmetic: a referral never gives power or currency.
-- Spec: tests/unit/shared/Referral/ReferralRules.spec.luau

local ReferralRules = {}

export type Badges = {
	JoinedFriendBadgeId: number?, -- to the player who joined from an invite
	BroughtFriendBadgeId: number?, -- to the inviter, only if they're in the same server
}

export type Award = { userId: number, badgeId: number }

export type AwardInput = {
	userId: number, -- the player who just joined
	referrerId: number?, -- from `ReferralRules.referrer`
	inviterPresent: boolean, -- the inviter is in this server right now
	badges: Badges,
	awarded: { [string]: any }, -- set (any value) at `ReferralRules.key(userId, badgeId)` for awards given this session
}

local MAX_ID = 2 ^ 53 -- doubles hold every whole number up to here exactly

-- A positive whole number that survives as a Roblox id (rejects NaN, infinity, fractions, 0, negatives and
-- anything past 2^53).
local function isId(value: unknown): boolean
	return typeof(value) == "number" and value == value and value > 0 and value <= MAX_ID and value % 1 == 0
end

-- The inviter's user id from join data, or nil for no referral, junk data or a self referral.
function ReferralRules.referrer(joinData: unknown, userId: number): number?
	if typeof(joinData) ~= "table" then
		return nil
	end
	local referrerId = (joinData :: { [any]: unknown }).ReferredByPlayerId
	if not isId(referrerId) or referrerId == userId then
		return nil
	end
	return referrerId :: number
end

function ReferralRules.key(userId: number, badgeId: number): string
	return `{userId}:{badgeId}`
end

-- The badges to award for one join, in order: the friend's first, then the inviter's.
function ReferralRules.awards(input: AwardInput): { Award }
	local awards: { Award } = {}
	if input.referrerId == nil then
		return awards
	end
	local function add(userId: number, badgeId: number?)
		if badgeId ~= nil and isId(badgeId) and input.awarded[ReferralRules.key(userId, badgeId)] == nil then
			table.insert(awards, { userId = userId, badgeId = badgeId })
		end
	end
	add(input.userId, input.badges.JoinedFriendBadgeId)
	if input.inviterPresent then
		add(input.referrerId, input.badges.BroughtFriendBadgeId)
	end
	return awards
end

-- True when at least one badge id is set, so the service has anything to do.
function ReferralRules.enabled(badges: Badges): boolean
	return isId(badges.JoinedFriendBadgeId) or isId(badges.BroughtFriendBadgeId)
end

return ReferralRules
