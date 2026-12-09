--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ReferralRules = require(ReplicatedStorage.Shared.Referral.ReferralRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local BADGES = { JoinedFriendBadgeId = 111, BroughtFriendBadgeId = 222 }

describe("ReferralRules.referrer", function()
	it("returns the inviter's user id from join data", function()
		expect(ReferralRules.referrer({ ReferredByPlayerId = 42 }, 7)).toBe(42)
	end)

	it("ignores join data without a referral (missing or 0)", function()
		expect(ReferralRules.referrer({}, 7)).toBe(nil)
		expect(ReferralRules.referrer({ ReferredByPlayerId = 0 }, 7)).toBe(nil)
		expect(ReferralRules.referrer(nil, 7)).toBe(nil)
	end)

	it("ignores a self referral", function()
		expect(ReferralRules.referrer({ ReferredByPlayerId = 7 }, 7)).toBe(nil)
	end)

	it("ignores junk: non-numbers, NaN, infinity, negatives and fractions", function()
		local junk: { any } = { "42", true, { 42 }, 0 / 0, math.huge, -math.huge, -5, 4.5 }
		for _, value in junk do
			expect(ReferralRules.referrer({ ReferredByPlayerId = value }, 7)).toBe(nil)
		end
		expect(ReferralRules.referrer("not a table" :: any, 7)).toBe(nil)
	end)

	it("ignores whole numbers too big to be a user id (past 2^53)", function()
		expect(ReferralRules.referrer({ ReferredByPlayerId = 2 ^ 53 }, 7)).toBe(2 ^ 53)
		expect(ReferralRules.referrer({ ReferredByPlayerId = 2 ^ 53 + 2 }, 7)).toBe(nil)
		expect(ReferralRules.referrer({ ReferredByPlayerId = 2 ^ 60 }, 7)).toBe(nil)
		expect(ReferralRules.referrer({ ReferredByPlayerId = 1e308 }, 7)).toBe(nil)
	end)
end)

describe("ReferralRules.awards", function()
	it("awards Joined to the friend and Brought to an inviter in the server", function()
		local awards = ReferralRules.awards({
			userId = 7,
			referrerId = 42,
			inviterPresent = true,
			badges = BADGES,
			awarded = {},
		})

		expect(awards).toEqual({
			{ userId = 7, badgeId = 111 },
			{ userId = 42, badgeId = 222 },
		})
	end)

	it("awards only Joined when the inviter is in another server", function()
		local awards = ReferralRules.awards({
			userId = 7,
			referrerId = 42,
			inviterPresent = false,
			badges = BADGES,
			awarded = {},
		})

		expect(awards).toEqual({ { userId = 7, badgeId = 111 } })
	end)

	it("awards nothing without a referrer", function()
		local awards = ReferralRules.awards({
			userId = 7,
			referrerId = nil,
			inviterPresent = false,
			badges = BADGES,
			awarded = {},
		})

		expect(awards).toEqual({})
	end)

	it("awards nothing while the badge ids are nil", function()
		local awards = ReferralRules.awards({
			userId = 7,
			referrerId = 42,
			inviterPresent = true,
			badges = {},
			awarded = {},
		})

		expect(awards).toEqual({})
	end)

	it("skips a badge whose id is not a positive whole number", function()
		local awards = ReferralRules.awards({
			userId = 7,
			referrerId = 42,
			inviterPresent = true,
			badges = { JoinedFriendBadgeId = -1, BroughtFriendBadgeId = 0 / 0 },
			awarded = {},
		})

		expect(awards).toEqual({})
	end)

	it("skips a badge already awarded to that player this session", function()
		local awarded = {}
		awarded[ReferralRules.key(42, 222)] = true

		local awards = ReferralRules.awards({
			userId = 7,
			referrerId = 42,
			inviterPresent = true,
			badges = BADGES,
			awarded = awarded,
		})

		expect(awards).toEqual({ { userId = 7, badgeId = 111 } })
	end)
end)
