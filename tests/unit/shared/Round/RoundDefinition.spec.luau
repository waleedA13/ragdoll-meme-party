--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local RoundDefinition = require(ReplicatedStorage.Shared.Round.RoundDefinition)
local RoundDefinitions = require(ReplicatedStorage.Shared.Round.RoundDefinitions)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- A valid definition; `overrides` replaces fields (use `false` to remove one, since nil can't be stored).
local function def(overrides: { [string]: any }?): any
	local d: { [string]: any } = {
		id = "Test",
		displayName = "Test Round",
		durationSeconds = 60,
		minPlayers = 2,
		theme = { id = "Classic", displayName = "Classic" },
	}
	for key, value in (overrides or {}) :: { [string]: any } do
		d[key] = if value == false then nil else value
	end
	return d
end

describe("RoundDefinition.validate", function()
	it("accepts a valid definition", function()
		expect(RoundDefinition.validate(def())).toBeNil()
	end)

	it("accepts a definition with no duration", function()
		expect(RoundDefinition.validate(def({ durationSeconds = false }))).toBeNil()
	end)

	it("accepts the limits 15 and 300 seconds", function()
		expect(RoundDefinition.validate(def({ durationSeconds = 15 }))).toBeNil()
		expect(RoundDefinition.validate(def({ durationSeconds = 300 }))).toBeNil()
	end)

	it("rejects durations outside 15 to 300 seconds", function()
		for _, bad in { 14.9, 301, 0, -60, 1e9, math.huge, -math.huge, 0 / 0 } do
			expect(RoundDefinition.validate(def({ durationSeconds = bad }))).toMatch("durationSeconds")
		end
	end)

	it("rejects a duration that isn't a number", function()
		expect(RoundDefinition.validate(def({ durationSeconds = "60" }))).toMatch("durationSeconds")
	end)

	it("rejects minPlayers below 1 or not a whole number", function()
		for _, bad in { 0, -1, 1.5, 0 / 0, "2" } :: { any } do
			expect(RoundDefinition.validate(def({ minPlayers = bad }))).toMatch("minPlayers")
		end
		expect(RoundDefinition.validate(def({ minPlayers = false }))).toMatch("minPlayers")
	end)

	it("rejects a missing or empty id", function()
		expect(RoundDefinition.validate(def({ id = false }))).toMatch("id")
		expect(RoundDefinition.validate(def({ id = "" }))).toMatch("id")
	end)

	it("rejects a missing theme or a theme without an id", function()
		expect(RoundDefinition.validate(def({ theme = false }))).toMatch("theme")
		expect(RoundDefinition.validate(def({ theme = { displayName = "x" } }))).toMatch("theme")
	end)

	it("rejects theme asset ids that aren't positive whole numbers", function()
		expect(RoundDefinition.validate(def({ theme = { id = "T", displayName = "T", musicId = -5 } }))).toMatch(
			"musicId"
		)
		expect(RoundDefinition.validate(def({ theme = { id = "T", displayName = "T", sfxIds = { Hit = "abc" } } }))).toMatch(
			"sfxIds"
		)
	end)

	it("rejects something that isn't a table", function()
		expect(RoundDefinition.validate("nope" :: any)).toMatch("table")
	end)
end)

describe("RoundDefinition.loadAll", function()
	it("returns every valid definition by id, with no problems", function()
		local a, b = def({ id = "A" }), def({ id = "B" })
		local byId, problems = RoundDefinition.loadAll({ a, b }, false)

		expect(byId.A).toBe(a)
		expect(byId.B).toBe(b)
		expect(#problems).toBe(0)
	end)

	it("skips a bad definition and reports it when not failing loudly (live)", function()
		local good = def({ id = "Good" })
		local byId, problems = RoundDefinition.loadAll({ good, def({ id = "Bad", durationSeconds = -1 }) }, false)

		expect(byId.Good).toBe(good)
		expect(byId.Bad).toBeNil()
		expect(#problems).toBe(1)
		expect(problems[1]).toMatch("Bad")
	end)

	it("keeps the first of two definitions with the same id and reports the second", function()
		local first, second = def({ id = "Same" }), def({ id = "Same", durationSeconds = 90 })
		local byId, problems = RoundDefinition.loadAll({ first, second }, false)

		expect(byId.Same).toBe(first)
		expect(#problems).toBe(1)
		expect(problems[1]).toMatch("duplicate")
	end)

	it("errors on any problem when failing loudly (Studio)", function()
		expect(function()
			RoundDefinition.loadAll({ def({ id = "Same" }), def({ id = "Same" }) }, true)
		end).toThrow("duplicate")
		expect(function()
			RoundDefinition.loadAll({ def({ minPlayers = 0 }) }, true)
		end).toThrow("minPlayers")
	end)
end)

describe("RoundDefinition.durationOf", function()
	it("uses the round's own duration", function()
		expect(RoundDefinition.durationOf(def({ durationSeconds = 120 }), 75)).toBe(120)
	end)

	it("falls back when the round sets no duration, or there's no definition", function()
		expect(RoundDefinition.durationOf(def({ durationSeconds = false }), 75)).toBe(75)
		expect(RoundDefinition.durationOf(nil, 75)).toBe(75)
	end)
end)

describe("RoundDefinitions (the game's list)", function()
	it("passes validation", function()
		expect(function()
			RoundDefinition.loadAll(RoundDefinitions, true)
		end).never.toThrow()
	end)

	it("is frozen all the way down, so nothing can change a round or theme at runtime", function()
		expect(table.isfrozen(RoundDefinitions)).toBe(true)
		for _, d in RoundDefinitions do
			expect(table.isfrozen(d)).toBe(true)
			expect(table.isfrozen(d.theme)).toBe(true)
			if d.theme.sfxIds then
				expect(table.isfrozen(d.theme.sfxIds)).toBe(true)
			end
		end
	end)

	it("has a definition for Slip-and-Slide", function()
		local byId = RoundDefinition.loadAll(RoundDefinitions, true)
		expect(byId.SlipAndSlide).toBeDefined()
	end)

	it("lets Slip-and-Slide run with 1 player, since the race works solo", function()
		local byId = RoundDefinition.loadAll(RoundDefinitions, true)
		expect(byId.SlipAndSlide.minPlayers).toBe(1)
	end)

	it("gives Slip-and-Slide a 45 s round, since a run takes 20 to 30 s (#16)", function()
		local byId = RoundDefinition.loadAll(RoundDefinitions, true)
		expect(byId.SlipAndSlide.durationSeconds).toBe(45)
	end)

	it("has Hot Potato: 140 s, 2 players, the Potato theme", function()
		local byId = RoundDefinition.loadAll(RoundDefinitions, true)
		expect(byId.HotPotato).toBeDefined()
		expect(byId.HotPotato.durationSeconds).toBe(140)
		expect(byId.HotPotato.minPlayers).toBe(2)
		expect(byId.HotPotato.theme.id).toBe("Potato")
	end)

	it("has Ragdoll Bowling: 56 s (the end of wave 6), 2 players, the GooglyBall theme", function()
		local byId = RoundDefinition.loadAll(RoundDefinitions, true)
		expect(byId.Bowling).toBeDefined()
		expect(byId.Bowling.durationSeconds).toBe(56)
		expect(byId.Bowling.minPlayers).toBe(2)
		expect(byId.Bowling.theme.id).toBe("GooglyBall")
	end)
end)

return nil
