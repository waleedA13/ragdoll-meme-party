--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Placements = require(ReplicatedStorage.Shared.Round.Placements)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local NOBODY_LEFT: { [string]: boolean } = {}

describe("Placements.fromOuts", function()
	it("ranks players in reverse order of going out", function()
		local places = Placements.fromOuts({ "a", "b", "c" }, {
			{ player = "a", at = 1 },
			{ player = "b", at = 2 },
			{ player = "c", at = 3 },
		}, NOBODY_LEFT)
		expect(places).toEqual({ c = 1, b = 2, a = 3 })
	end)

	it("gives everyone still in 1st, and ranks the outs after them", function()
		local places = Placements.fromOuts({ "a", "b", "c", "d" }, {
			{ player = "a", at = 1 },
			{ player = "b", at = 2 },
		}, NOBODY_LEFT)
		expect(places).toEqual({ c = 1, d = 1, b = 3, a = 4 })
	end)

	it("lets players out at the same time share the best place still open", function()
		local places = Placements.fromOuts({ "a", "b", "c", "d" }, {
			{ player = "a", at = 1 },
			{ player = "b", at = 2 },
			{ player = "c", at = 2 },
			{ player = "d", at = 3 },
		}, NOBODY_LEFT)
		expect(places).toEqual({ d = 1, b = 2, c = 2, a = 4 })
	end)

	it("gives the last players out together a shared 1st", function()
		local places = Placements.fromOuts({ "a", "b", "c" }, {
			{ player = "a", at = 1 },
			{ player = "b", at = 5 },
			{ player = "c", at = 5 },
		}, NOBODY_LEFT)
		expect(places).toEqual({ b = 1, c = 1, a = 3 })
	end)

	it("doesn't depend on the order the outs are listed in", function()
		local places = Placements.fromOuts({ "a", "b", "c" }, {
			{ player = "c", at = 3 },
			{ player = "a", at = 1 },
			{ player = "b", at = 2 },
		}, NOBODY_LEFT)
		expect(places).toEqual({ c = 1, b = 2, a = 3 })
	end)

	it("drops players who left and doesn't count them for places", function()
		local places = Placements.fromOuts({ "a", "b", "c", "d" }, {
			{ player = "a", at = 1 },
			{ player = "b", at = 2 },
		}, { c = true })
		expect(places).toEqual({ d = 1, b = 2, a = 3 })
	end)

	-- On purpose: leaving wins over an earlier out. Neither round produces both today (a player already out is
	-- never marked as left), so this is the shared rule for later rounds, not a bug to "fix" (review of PR #145).
	it("drops a player who left even if they were also listed as out", function()
		local places = Placements.fromOuts({ "a", "b" }, {
			{ player = "a", at = 1 },
		}, { a = true })
		expect(places).toEqual({ b = 1 })
	end)

	it("ignores outs for players not in the round", function()
		local places = Placements.fromOuts({ "a", "b" }, {
			{ player = "z", at = 1 },
			{ player = "a", at = 2 },
		}, NOBODY_LEFT)
		expect(places).toEqual({ b = 1, a = 2 })
	end)

	it("returns no places for an empty round", function()
		expect(Placements.fromOuts({}, {}, NOBODY_LEFT)).toEqual({})
	end)
end)

describe("Placements.toResults", function()
	it("orders finishers by place and scores them with the Slip-and-Slide table", function()
		local results = Placements.toResults({ "a", "b", "c", "d" }, { a = 4, b = 2, c = 1, d = 3 })
		expect(results.finishOrder).toEqual({ "c", "b", "d", "a" })
		expect(results.points).toEqual({ c = 10, b = 7, d = 5, a = 2 })
	end)

	it("keeps players who share a place in starting order", function()
		local results = Placements.toResults({ "d", "a", "c", "b" }, { a = 1, b = 3, c = 1, d = 1 })
		expect(results.finishOrder).toEqual({ "d", "a", "c", "b" })
		expect(results.points).toEqual({ a = 10, c = 10, d = 10, b = 5 })
	end)

	it("gives players with no place 0 points and leaves them out of the finish order", function()
		local results = Placements.toResults({ "a", "b", "c" }, { b = 1, c = 2 })
		expect(results.finishOrder).toEqual({ "b", "c" })
		expect(results.points).toEqual({ a = 0, b = 10, c = 7 })
	end)

	it("ignores places for players not in the round", function()
		local results = Placements.toResults({ "a" }, { a = 1, z = 1 })
		expect(results.finishOrder).toEqual({ "a" })
		expect(results.points).toEqual({ a = 10 })
	end)
end)
