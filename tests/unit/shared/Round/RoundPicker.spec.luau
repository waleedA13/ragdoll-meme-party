--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local RoundPicker = require(ReplicatedStorage.Shared.Round.RoundPicker)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local NEEDS = { solo = 1, pair = 2, trio = 3, crowd = 8 }

local function needs(id: string): number
	return NEEDS[id]
end

describe("RoundPicker.eligible", function()
	it("keeps the rounds whose minPlayers fits the player count, in order", function()
		expect(RoundPicker.eligible({ "trio", "solo", "pair", "crowd" }, needs, 2)).toEqual({ "solo", "pair" })
	end)

	it("counts a round needing exactly the player count as fitting", function()
		expect(RoundPicker.eligible({ "trio", "crowd" }, needs, 3)).toEqual({ "trio" })
	end)

	it("falls back to the round with the lowest minPlayers when none fits", function()
		expect(RoundPicker.eligible({ "crowd", "trio", "pair" }, needs, 1)).toEqual({ "pair" })
	end)

	it("takes the first of the lowest when several share it", function()
		local same = function(_: string): number
			return 4
		end
		expect(RoundPicker.eligible({ "b", "a" }, same, 1)).toEqual({ "b" })
	end)

	it("returns an empty list for no rounds", function()
		expect(RoundPicker.eligible({}, needs, 4)).toEqual({})
	end)
end)

describe("RoundPicker.pickRandom", function()
	local list = { "a", "b", "c" }

	it("maps the random number evenly over the list", function()
		local function fixed(value: number): () -> number
			return function()
				return value
			end
		end
		expect(RoundPicker.pickRandom(list, fixed(0))).toBe("a")
		expect(RoundPicker.pickRandom(list, fixed(0.34))).toBe("b")
		expect(RoundPicker.pickRandom(list, fixed(0.99))).toBe("c")
	end)

	it("stays inside the list for random numbers at or past the edges", function()
		expect(RoundPicker.pickRandom(list, function()
			return 1
		end)).toBe("c")
		expect(RoundPicker.pickRandom(list, function()
			return -0.5
		end)).toBe("a")
	end)

	it("returns nil for an empty list", function()
		expect(RoundPicker.pickRandom({}, function()
			return 0.5
		end)).toBeNil()
	end)
end)

return nil
