--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local EliminationRules = require(ReplicatedStorage.Shared.Elimination.EliminationRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- The rules are pure, so plain strings stand in for players.
describe("EliminationRules", function()
	it("starts with every round player alive", function()
		local state = EliminationRules.new({ "a", "b", "c" })

		expect(EliminationRules.isAlive(state, "a")).toBe(true)
		expect(EliminationRules.alive(state)).toEqual({ "a", "b", "c" })
		expect(EliminationRules.order(state)).toEqual({})
	end)

	it("does not count players who were not in the round as alive", function()
		local state = EliminationRules.new({ "a", "b" })

		expect(EliminationRules.isAlive(state, "late")).toBe(false)
		expect(EliminationRules.eliminate(state, "late", "Fell")).toBe(false)
		expect(EliminationRules.order(state)).toEqual({})
	end)

	it("keeps its own copy of the player list", function()
		local players = { "a", "b" }
		local state = EliminationRules.new(players)

		table.insert(players, "c")

		expect(EliminationRules.alive(state)).toEqual({ "a", "b" })
	end)

	it("eliminates a player and records the order with the reason", function()
		local state = EliminationRules.new({ "a", "b", "c" })

		expect(EliminationRules.eliminate(state, "b", "Fell")).toBe(true)
		expect(EliminationRules.eliminate(state, "a", "Left")).toBe(true)

		expect(EliminationRules.isAlive(state, "b")).toBe(false)
		expect(EliminationRules.alive(state)).toEqual({ "c" })
		expect(EliminationRules.order(state)).toEqual({
			{ player = "b", reason = "Fell" },
			{ player = "a", reason = "Left" },
		})
	end)

	it("ignores a second elimination of the same player", function()
		local state = EliminationRules.new({ "a", "b" })
		EliminationRules.eliminate(state, "a", "Fell")

		expect(EliminationRules.eliminate(state, "a", "Squashed")).toBe(false)
		expect(EliminationRules.order(state)).toEqual({ { player = "a", reason = "Fell" } })
	end)

	it("is last standing once one or no players are alive", function()
		local state = EliminationRules.new({ "a", "b", "c" })
		expect(EliminationRules.isLastStanding(state)).toBe(false)

		EliminationRules.eliminate(state, "a", "Fell")
		expect(EliminationRules.isLastStanding(state)).toBe(false)

		EliminationRules.eliminate(state, "b", "Fell")
		expect(EliminationRules.isLastStanding(state)).toBe(true)

		EliminationRules.eliminate(state, "c", "Fell")
		expect(EliminationRules.isLastStanding(state)).toBe(true)
		expect(EliminationRules.alive(state)).toEqual({})
		expect(#EliminationRules.order(state)).toBe(3)
	end)

	it("returns copies, so callers can't change the state", function()
		local state = EliminationRules.new({ "a", "b" })
		EliminationRules.eliminate(state, "a", "Fell")

		table.clear(EliminationRules.alive(state))
		table.clear(EliminationRules.order(state))

		expect(EliminationRules.alive(state)).toEqual({ "b" })
		expect(#EliminationRules.order(state)).toBe(1)
	end)
end)

describe("EliminationRules.sanitizeReason", function()
	it("keeps a short word of letters", function()
		expect(EliminationRules.sanitizeReason("Fell")).toBe("Fell")
		expect(EliminationRules.sanitizeReason("Souped")).toBe("Souped")
		expect(EliminationRules.sanitizeReason(string.rep("a", 20))).toBe(string.rep("a", 20))
	end)

	it("turns anything else into the generic word", function()
		expect(EliminationRules.sanitizeReason("")).toBe("Out")
		expect(EliminationRules.sanitizeReason(string.rep("a", 21))).toBe("Out")
		expect(EliminationRules.sanitizeReason("Fell!")).toBe("Out")
		expect(EliminationRules.sanitizeReason("two words")).toBe("Out")
		expect(EliminationRules.sanitizeReason("Fell\n")).toBe("Out")
		expect(EliminationRules.sanitizeReason("Fell2")).toBe("Out")
		expect(EliminationRules.sanitizeReason("h\u{e9}llo")).toBe("Out")
		expect(EliminationRules.sanitizeReason(nil :: any)).toBe("Out")
		expect(EliminationRules.sanitizeReason(5 :: any)).toBe("Out")
		expect(EliminationRules.sanitizeReason({} :: any)).toBe("Out")
	end)
end)

return nil
