--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Scoring = require(ReplicatedStorage.Shared.Round.Scoring)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("Scoring.pointsFor", function()
	it("gives 10, 7 and 5 points to the first three places", function()
		expect(Scoring.pointsFor(1)).toBe(10)
		expect(Scoring.pointsFor(2)).toBe(7)
		expect(Scoring.pointsFor(3)).toBe(5)
	end)

	it("gives 2 points to every other finisher", function()
		expect(Scoring.pointsFor(4)).toBe(2)
		expect(Scoring.pointsFor(12)).toBe(2)
	end)

	it("gives 0 points to players who did not finish", function()
		expect(Scoring.pointsFor(nil)).toBe(0)
	end)
end)

describe("Scoring.fromFinishOrder", function()
	it("scores finishers by place and everyone else 0", function()
		local points = Scoring.fromFinishOrder({ "b", "a", "d", "e" }, { "a", "b", "c", "d", "e" })

		expect(points).toEqual({ b = 10, a = 7, d = 5, e = 2, c = 0 })
	end)

	it("returns an empty table when nobody played", function()
		expect(Scoring.fromFinishOrder({}, {})).toEqual({})
	end)
end)

return nil
