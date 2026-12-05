--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ShopCatalog = require(ReplicatedStorage.Shared.Shop.ShopCatalog)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("ShopCatalog", function()
	it("gives the featured crate's odds adding up to exactly 100%", function()
		local total = 0
		for _, drop in ShopCatalog.Featured.Drops do
			expect(drop.Percent > 0).toBe(true)
			total += drop.Percent
		end
		expect(math.abs(total - 100) < 1e-9).toBe(true)
	end)

	it("lists the drops from most to least likely", function()
		local drops = ShopCatalog.Featured.Drops
		for i = 2, #drops do
			expect(drops[i].Percent <= drops[i - 1].Percent).toBe(true)
		end
	end)

	it("prices every offer in whole Robux", function()
		for _, offer in ShopCatalog.Featured.Offers do
			expect(offer.Robux > 0 and offer.Robux % 1 == 0).toBe(true)
		end
		expect(ShopCatalog.RankUp.Robux > 0).toBe(true)
	end)

	it("tags the offer with the lowest price per crate as best value", function()
		local best = ShopCatalog.bestValue(ShopCatalog.Featured.Offers) :: ShopCatalog.Offer
		expect(best.Name).toBe("Ten")
		local cheap = { Name = "Cheap", Tagline = "", Robux = 50, Crates = 1 }
		local bulk = { Name = "Bulk", Tagline = "", Robux = 400, Crates = 10 }
		expect((ShopCatalog.bestValue({ cheap, bulk }) :: ShopCatalog.Offer).Name).toBe("Bulk")
		expect(ShopCatalog.bestValue({})).toBeNil()
	end)

	it("ends the event at a fixed time, not one counted from when you joined", function()
		expect(ShopCatalog.EVENT_ENDS).toBe(DateTime.fromUniversalTime(2026, 12, 20).UnixTimestamp)
	end)

	it("writes odds without trailing zeros", function()
		expect(ShopCatalog.percentText(48)).toBe("48%")
		expect(ShopCatalog.percentText(0.8)).toBe("0.8%")
		expect(ShopCatalog.percentText(0.25)).toBe("0.25%")
	end)

	it("counts down as days:hours:minutes:seconds and stops at zero", function()
		expect(ShopCatalog.countdownText(((1 * 24 + 11) * 60 + 2) * 60 + 25)).toBe("1:11:02:25")
		expect(ShopCatalog.countdownText(59)).toBe("0:00:00:59")
		expect(ShopCatalog.countdownText(-5)).toBe("0:00:00:00")
		expect(ShopCatalog.countdownText(10.9)).toBe("0:00:00:10")
	end)
end)
