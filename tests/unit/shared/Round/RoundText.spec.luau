--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local RoundText = require(ReplicatedStorage.Shared.Round.RoundText)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("RoundText", function()
	describe("label", function()
		it("shows a short, loud label for each phase", function()
			expect(RoundText.label("Lobby")).toBe("Lobby")
			expect(RoundText.label("Voting")).toBe("Vote!")
			expect(RoundText.label("Playing")).toBe("GO!")
			expect(RoundText.label("Results")).toBe("Results")
		end)

		it("falls back to the phase name for a phase it doesn't know", function()
			expect(RoundText.label("Overtime")).toBe("Overtime")
		end)
	end)

	describe("countdown", function()
		it("formats whole minutes and seconds as m:ss", function()
			expect(RoundText.countdown(75)).toBe("1:15")
			expect(RoundText.countdown(8)).toBe("0:08")
			expect(RoundText.countdown(600)).toBe("10:00")
		end)

		it("rounds partial seconds up, so it never shows 0:00 too early", function()
			expect(RoundText.countdown(9.2)).toBe("0:10")
			expect(RoundText.countdown(59.01)).toBe("1:00")
			expect(RoundText.countdown(0.1)).toBe("0:01")
		end)

		it("never goes below 0:00", function()
			expect(RoundText.countdown(0)).toBe("0:00")
			expect(RoundText.countdown(-3)).toBe("0:00")
		end)
	end)

	describe("waiting", function()
		it("tells the player the lobby is waiting for more players", function()
			expect(RoundText.waiting()).toBe("Waiting for players")
		end)
	end)

	describe("endReason", function()
		it("shows loud text for each end reason the server publishes", function()
			expect(RoundText.endReason("LastStanding")).toBe("LAST ONE STANDING!")
			expect(RoundText.endReason("TimeUp")).toBe("TIME'S UP!")
			expect(RoundText.endReason("BestOfThree")).toBe("BEST OF 3!")
		end)

		it("shows generic text for Ended, nil, a non-string or an unknown word", function()
			expect(RoundText.endReason("Ended")).toBe("ROUND OVER!")
			expect(RoundText.endReason(nil)).toBe("ROUND OVER!")
			expect(RoundText.endReason(42)).toBe("ROUND OVER!")
			expect(RoundText.endReason("Exploded")).toBe("ROUND OVER!")
		end)

		it("never shows the raw value, even one named like a table key", function()
			expect(RoundText.endReason("__index")).toBe("ROUND OVER!")
		end)
	end)

	describe("players", function()
		it("shows how many players have joined out of how many are needed", function()
			expect(RoundText.players(1, 2)).toBe("1/2")
			expect(RoundText.players(0, 2)).toBe("0/2")
			expect(RoundText.players(3, 8)).toBe("3/8")
		end)

		it("never shows a negative count", function()
			expect(RoundText.players(-1, 2)).toBe("0/2")
		end)

		it("shows whole numbers", function()
			expect(RoundText.players(1.6, 2.2)).toBe("1/2")
		end)
	end)
end)

return nil
