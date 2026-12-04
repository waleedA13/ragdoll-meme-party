--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local HotPotatoRules = require(ReplicatedStorage.Shared.Rounds.HotPotato.HotPotatoRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- The rules are pure, so plain strings stand in for players. A fixed config keeps the specs independent of tuning.
local CONFIG: HotPotatoRules.Config = {
	PassRange = 6,
	PassCooldownSeconds = 0.5,
	NoPassBackSeconds = 2,
	FirstDealSeconds = 3,
	CycleGapSeconds = 1.5,
	BestOf3GapSeconds = 3,
	StartFuseSeconds = 25,
	MinFuseSeconds = 10,
	FuseShrinkPerCycle = 3,
	FuseJitterSeconds = 2,
	CapSeconds = 120,
	SecondPotatoAtPlayers = 9,
	WinPoints = 2,
	OutOfBoundsRadius = 250,
	OutOfBoundsHeight = 80,
	OutOfBoundsSeconds = 3,
}

-- Rolls the given numbers in order, then 0.5 forever. A roll of 0 picks the first candidate.
local function rolls(...: number): () -> number
	local list = { ... }
	local i = 0
	return function()
		i += 1
		return list[i] or 0.5
	end
end

local FIRST = function()
	return 0
end

-- Everyone far apart (no passes), unless a position is given.
local function spread(players: { string }, overrides: { [string]: Vector3 }?): { [string]: Vector3 }
	local positions = {}
	for i, player in players do
		positions[player] = Vector3.new(i * 100, 0, 0)
	end
	if overrides then
		for player, position in overrides do
			positions[player] = position
		end
	end
	return positions
end

local function kinds(events: { HotPotatoRules.Event<string> }): { string }
	local out = {}
	for _, event in events do
		table.insert(out, event.kind)
	end
	return out
end

-- A round with the first potato dealt to the first player at t = FirstDealSeconds, with a 25 s fuse.
local function dealt(players: { string })
	local state = HotPotatoRules.new(players, 0, CONFIG)
	HotPotatoRules.step(state, CONFIG.FirstDealSeconds, spread(players), rolls(0, 0.5))
	return state
end

describe("HotPotatoRules.fuseFor", function()
	it("shrinks by FuseShrinkPerCycle each cycle, from StartFuseSeconds down to MinFuseSeconds", function()
		expect(HotPotatoRules.fuseFor(CONFIG, 1, false, 0.5)).toBe(25)
		expect(HotPotatoRules.fuseFor(CONFIG, 2, false, 0.5)).toBe(22)
		expect(HotPotatoRules.fuseFor(CONFIG, 6, false, 0.5)).toBe(10)
		expect(HotPotatoRules.fuseFor(CONFIG, 9, false, 0.5)).toBe(10)
	end)

	it("is random within FuseJitterSeconds either side", function()
		expect(HotPotatoRules.fuseFor(CONFIG, 1, false, 0)).toBe(23)
		expect(HotPotatoRules.fuseFor(CONFIG, 1, false, 1)).toBe(27)
	end)

	it("uses MinFuseSeconds in sudden death, whatever the cycle", function()
		expect(HotPotatoRules.fuseFor(CONFIG, 1, true, 0.5)).toBe(10)
	end)
end)

describe("HotPotatoRules.potatoCount", function()
	it("adds a second potato from SecondPotatoAtPlayers alive players", function()
		expect(HotPotatoRules.potatoCount(CONFIG, "Elimination", 8, false)).toBe(1)
		expect(HotPotatoRules.potatoCount(CONFIG, "Elimination", 9, false)).toBe(2)
	end)

	it("keeps one potato in best of 3 and in sudden death", function()
		expect(HotPotatoRules.potatoCount(CONFIG, "BestOf3", 9, false)).toBe(1)
		expect(HotPotatoRules.potatoCount(CONFIG, "Elimination", 12, true)).toBe(1)
	end)
end)

describe("HotPotatoRules mode", function()
	it("plays best of 3 only when the round starts with exactly 2 players", function()
		expect(HotPotatoRules.new({ "a", "b" }, 0, CONFIG).mode).toBe("BestOf3")
		expect(HotPotatoRules.new({ "a", "b", "c" }, 0, CONFIG).mode).toBe("Elimination")
		expect(HotPotatoRules.new({ "a" }, 0, CONFIG).mode).toBe("Elimination")
	end)
end)

describe("HotPotatoRules dealing", function()
	it("deals nothing before FirstDealSeconds", function()
		local state = HotPotatoRules.new({ "a", "b", "c" }, 0, CONFIG)

		local events = HotPotatoRules.step(state, 2.9, spread({ "a", "b", "c" }), FIRST)

		expect(events).toEqual({})
		expect(HotPotatoRules.holder(state, 1)).toBeNil()
		expect(state.cycle).toBe(0)
	end)

	it("gives the potato to a random alive player at the start of the first cycle", function()
		local state = HotPotatoRules.new({ "a", "b", "c" }, 0, CONFIG)

		local events = HotPotatoRules.step(state, 3, spread({ "a", "b", "c" }), rolls(0.5))

		expect(events).toEqual({ { kind = "Dealt", slot = 1, holder = "b" } })
		expect(HotPotatoRules.holder(state, 1)).toBe("b")
		expect(state.cycle).toBe(1)
	end)

	it("deals two different holders when SecondPotatoAtPlayers are alive", function()
		local players = { "p1", "p2", "p3", "p4", "p5", "p6", "p7", "p8", "p9" }
		local state = HotPotatoRules.new(players, 0, CONFIG)

		HotPotatoRules.step(state, 3, spread(players), FIRST)

		expect(HotPotatoRules.holder(state, 1)).toBe("p1")
		expect(HotPotatoRules.holder(state, 2)).toBe("p2")
	end)

	it("deals one potato to 8 players", function()
		local players = { "p1", "p2", "p3", "p4", "p5", "p6", "p7", "p8" }
		local state = HotPotatoRules.new(players, 0, CONFIG)

		HotPotatoRules.step(state, 3, spread(players), FIRST)

		expect(HotPotatoRules.holder(state, 1)).toBe("p1")
		expect(HotPotatoRules.holder(state, 2)).toBeNil()
	end)
end)

describe("HotPotatoRules passing", function()
	it("passes to an alive player within PassRange", function()
		local state = dealt({ "a", "b", "c" })

		local events = HotPotatoRules.step(state, 4, spread({ "a", "b", "c" }, { b = Vector3.new(105, 0, 0) }), FIRST)

		expect(events).toEqual({ { kind = "Passed", slot = 1, from = "a", to = "b" } })
		expect(HotPotatoRules.holder(state, 1)).toBe("b")
	end)

	it("does not pass to a player just outside PassRange", function()
		local state = dealt({ "a", "b", "c" })

		local events = HotPotatoRules.step(state, 4, spread({ "a", "b", "c" }, { b = Vector3.new(106.1, 0, 0) }), FIRST)

		expect(events).toEqual({})
		expect(HotPotatoRules.holder(state, 1)).toBe("a")
	end)

	it("passes to the nearest when two players are in range", function()
		local state = dealt({ "a", "b", "c" })
		local positions = spread({ "a", "b", "c" }, { b = Vector3.new(105, 0, 0), c = Vector3.new(97, 0, 0) })

		HotPotatoRules.step(state, 4, positions, FIRST)

		expect(HotPotatoRules.holder(state, 1)).toBe("c")
	end)

	it("does not pass when either character has no position", function()
		local state = dealt({ "a", "b", "c" })
		local positions = spread({ "a", "b", "c" }, { b = Vector3.new(105, 0, 0) })
		local editable: any = positions
		editable.a = nil

		expect(HotPotatoRules.step(state, 4, positions, FIRST)).toEqual({})
	end)

	it("makes the receiver hold it for PassCooldownSeconds before passing on", function()
		local state = dealt({ "a", "b", "c" })
		local together = spread({ "a", "b", "c" }, { b = Vector3.new(105, 0, 0), c = Vector3.new(108, 0, 0) })
		HotPotatoRules.step(state, 4, together, FIRST) -- a -> b

		expect(HotPotatoRules.step(state, 4.4, together, FIRST)).toEqual({})
		expect(HotPotatoRules.step(state, 4.5, together, FIRST)).toEqual({
			{ kind = "Passed", slot = 1, from = "b", to = "c" },
		})
	end)

	it("makes a freshly dealt holder hold it for PassCooldownSeconds too", function()
		-- Found in the 3-player Studio check: everyone stood on the spawn, so the dealt potato moved on one
		-- frame later and the random pick didn't count.
		local state = HotPotatoRules.new({ "a", "b", "c" }, 0, CONFIG)
		local together = spread({ "a", "b", "c" }, { b = Vector3.new(102, 0, 0) })
		HotPotatoRules.step(state, 3, together, rolls(0, 0.5)) -- a gets it

		expect(HotPotatoRules.step(state, 3.4, together, FIRST)).toEqual({})
		expect(HotPotatoRules.step(state, 3.5, together, FIRST)).toEqual({
			{ kind = "Passed", slot = 1, from = "a", to = "b" },
		})
	end)

	it("does not pass straight back to the giver for NoPassBackSeconds", function()
		local state = dealt({ "a", "b", "c" })
		local together = spread({ "a", "b", "c" }, { b = Vector3.new(105, 0, 0) })
		HotPotatoRules.step(state, 4, together, FIRST) -- a -> b

		expect(HotPotatoRules.step(state, 5.9, together, FIRST)).toEqual({})
		expect(HotPotatoRules.step(state, 6, together, FIRST)).toEqual({
			{ kind = "Passed", slot = 1, from = "b", to = "a" },
		})
	end)

	it("never passes to someone already holding the other potato", function()
		local players = { "p1", "p2", "p3", "p4", "p5", "p6", "p7", "p8", "p9" }
		local state = HotPotatoRules.new(players, 0, CONFIG)
		HotPotatoRules.step(state, 3, spread(players), FIRST) -- p1 and p2 hold

		local events = HotPotatoRules.step(state, 4, spread(players, { p2 = Vector3.new(101, 0, 0) }), FIRST)

		expect(events).toEqual({})
	end)

	it("never passes to an eliminated player", function()
		local state = dealt({ "a", "b", "c" })
		HotPotatoRules.removePlayer(state, "b", "Fell", 3.5, FIRST)

		local events = HotPotatoRules.step(state, 4, spread({ "a", "b", "c" }, { b = Vector3.new(101, 0, 0) }), FIRST)

		expect(events).toEqual({})
	end)
end)

describe("HotPotatoRules explosions (elimination)", function()
	it("explodes the holder when the fuse runs out, not before", function()
		local state = dealt({ "a", "b", "c" }) -- dealt at 3 with a 25 s fuse

		expect(HotPotatoRules.step(state, 27.9, spread({ "a", "b", "c" }), FIRST)).toEqual({})
		expect(HotPotatoRules.step(state, 28, spread({ "a", "b", "c" }), FIRST)).toEqual({
			{ kind = "Exploded", slot = 1, holder = "a", eliminated = true },
		})
		expect(HotPotatoRules.isAlive(state, "a")).toBe(false)
		expect(HotPotatoRules.holder(state, 1)).toBeNil()
	end)

	it("deals the next cycle after CycleGapSeconds with a shorter fuse", function()
		local state = dealt({ "a", "b", "c" })
		HotPotatoRules.step(state, 28, spread({ "a", "b", "c" }), FIRST)

		expect(HotPotatoRules.step(state, 29.4, spread({ "a", "b", "c" }), FIRST)).toEqual({})
		local events = HotPotatoRules.step(state, 29.5, spread({ "a", "b", "c" }), rolls(0, 0.5))

		expect(events).toEqual({ { kind = "Dealt", slot = 1, holder = "b" } })
		expect(state.cycle).toBe(2)
		-- Cycle 2's fuse is 22 s.
		expect(HotPotatoRules.step(state, 51.4, spread({ "a", "b", "c" }), FIRST)).toEqual({})
		expect(kinds(HotPotatoRules.step(state, 51.5, spread({ "a", "b", "c" }), FIRST))).toEqual({
			"Exploded",
			"Decided",
		})
	end)

	it("is decided when one player is left, and deals nothing more", function()
		local state = dealt({ "a", "b", "c" })
		HotPotatoRules.removePlayer(state, "c", "Fell", 10, FIRST)

		local events = HotPotatoRules.step(state, 28, spread({ "a", "b", "c" }), FIRST)

		expect(kinds(events)).toEqual({ "Exploded", "Decided" })
		expect(HotPotatoRules.isDecided(state)).toBe(true)
		expect(HotPotatoRules.step(state, 40, spread({ "a", "b", "c" }), FIRST)).toEqual({})
	end)

	it("keeps eliminating in a big round that is down to 2 players", function()
		local players = { "p1", "p2", "p3", "p4", "p5", "p6", "p7", "p8" }
		local state = dealt(players)
		for i = 3, 8 do
			HotPotatoRules.removePlayer(state, `p{i}`, "Fell", 5, FIRST)
		end

		local events = HotPotatoRules.step(state, 28, spread(players), FIRST)

		expect(events[1]).toEqual({ kind = "Exploded", slot = 1, holder = "p1", eliminated = true })
		expect(HotPotatoRules.placements(state)).toEqual({
			p2 = 1,
			p1 = 2,
			p8 = 3,
			p7 = 3,
			p6 = 3,
			p5 = 3,
			p4 = 3,
			p3 = 3,
		})
	end)
end)

describe("HotPotatoRules best of 3", function()
	it("scores a point for the other player instead of eliminating", function()
		local state = dealt({ "a", "b" })

		local events = HotPotatoRules.step(state, 28, spread({ "a", "b" }), FIRST)

		expect(events).toEqual({ { kind = "Exploded", slot = 1, holder = "a", eliminated = false, scoredBy = "b" } })
		expect(HotPotatoRules.isAlive(state, "a")).toBe(true)
		expect(state.scores).toEqual({ a = 0, b = 1 })
	end)

	it("waits BestOf3GapSeconds after a bang before dealing again, so the exploded player can land", function()
		local state = dealt({ "a", "b" })
		HotPotatoRules.step(state, 28, spread({ "a", "b" }), FIRST) -- b 1-0

		expect(HotPotatoRules.step(state, 30.9, spread({ "a", "b" }), FIRST)).toEqual({})
		expect(kinds(HotPotatoRules.step(state, 31, spread({ "a", "b" }), FIRST))).toEqual({ "Dealt" })
	end)

	it("is decided when a player reaches WinPoints", function()
		local state = dealt({ "a", "b" })
		HotPotatoRules.step(state, 28, spread({ "a", "b" }), FIRST) -- b 1-0
		HotPotatoRules.step(state, 31, spread({ "a", "b" }), rolls(0, 0.5)) -- a holds, 22 s

		local events = HotPotatoRules.step(state, 53, spread({ "a", "b" }), FIRST)

		expect(kinds(events)).toEqual({ "Exploded", "Decided" })
		expect(HotPotatoRules.placements(state)).toEqual({ b = 1, a = 2 })
	end)
end)

describe("HotPotatoRules cap", function()
	it("explodes the holder at CapSeconds and survivors share 1st", function()
		local state = dealt({ "a", "b", "c" })
		local events = HotPotatoRules.step(state, 120, spread({ "a", "b", "c" }), FIRST)

		expect(events).toEqual({
			{ kind = "Exploded", slot = 1, holder = "a", eliminated = true },
			{ kind = "Decided" } :: any,
		})
		expect(HotPotatoRules.placements(state)).toEqual({ b = 1, c = 1, a = 3 })
	end)

	it("decides a 2-player round at 0-0 with the cap explosion", function()
		local state = dealt({ "a", "b" })

		local events = HotPotatoRules.step(state, 120, spread({ "a", "b" }), FIRST)

		expect(kinds(events)).toEqual({ "Exploded", "Decided" })
		expect(state.scores).toEqual({ a = 0, b = 1 })
		expect(HotPotatoRules.placements(state)).toEqual({ b = 1, a = 2 })
	end)

	it("decides a 2-player round at 1-1 with the cap explosion", function()
		local state = dealt({ "a", "b" })
		state.scores = { a = 1, b = 1 }

		HotPotatoRules.step(state, 120, spread({ "a", "b" }), FIRST)

		expect(HotPotatoRules.isDecided(state)).toBe(true)
		expect(HotPotatoRules.placements(state)).toEqual({ b = 1, a = 2 })
	end)

	it("goes to sudden death when the leader holds at 1-0 and the cap makes it 1-1", function()
		local state = dealt({ "a", "b" })
		state.scores = { a = 1, b = 0 }

		local events = HotPotatoRules.step(state, 120, spread({ "a", "b" }), FIRST)

		expect(kinds(events)).toEqual({ "Exploded" })
		expect(state.scores).toEqual({ a = 1, b = 1 })
		expect(state.suddenDeath).toBe(true)
		expect(HotPotatoRules.isDecided(state)).toBe(false)

		-- One more cycle after the best-of-3 gap, with the shortest fuse (10 s), to a random player.
		expect(HotPotatoRules.step(state, 122.9, spread({ "a", "b" }), FIRST)).toEqual({})
		expect(HotPotatoRules.step(state, 123, spread({ "a", "b" }), rolls(0.5, 0.5))).toEqual({
			{ kind = "Dealt", slot = 1, holder = "b" },
		})
		expect(HotPotatoRules.step(state, 132.9, spread({ "a", "b" }), FIRST)).toEqual({})
		expect(kinds(HotPotatoRules.step(state, 133, spread({ "a", "b" }), FIRST))).toEqual({
			"Exploded",
			"Decided",
		})
		expect(HotPotatoRules.placements(state)).toEqual({ a = 1, b = 2 })
	end)

	it("goes to sudden death when the cap hits between cycles with the score tied", function()
		local state = dealt({ "a", "b" })
		HotPotatoRules.step(state, 28, spread({ "a", "b" }), FIRST) -- b 1-0, gap until 31
		state.scores = { a = 1, b = 1 }
		state.startedAt = 28.5 - CONFIG.CapSeconds -- the cap lands in the gap

		local events = HotPotatoRules.step(state, 28.5, spread({ "a", "b" }), FIRST)

		expect(events).toEqual({})
		expect(state.suddenDeath).toBe(true)
	end)

	it("gives the win to the other player when one leaves during sudden death", function()
		local state = dealt({ "a", "b" })
		state.scores = { a = 1, b = 0 }
		HotPotatoRules.step(state, 120, spread({ "a", "b" }), FIRST)
		HotPotatoRules.step(state, 123, spread({ "a", "b" }), FIRST)

		local events = HotPotatoRules.removePlayer(state, "a", "Left", 125, FIRST)

		expect(kinds(events)).toEqual({ "Decided" })
		expect(HotPotatoRules.placements(state)).toEqual({ b = 1 })
	end)
end)

describe("HotPotatoRules a player leaving or knocked out another way", function()
	it("re-deals the holder's potato with a fresh fuse in the same cycle", function()
		local state = dealt({ "a", "b", "c" }) -- a holds from 3, fuse 25 s

		local events = HotPotatoRules.removePlayer(state, "a", "Left", 20, rolls(0, 0.5))

		expect(events).toEqual({ { kind = "Dealt", slot = 1, holder = "b" } })
		expect(state.cycle).toBe(1)
		expect(HotPotatoRules.step(state, 44.9, spread({ "a", "b", "c" }), FIRST)).toEqual({})
		expect(kinds(HotPotatoRules.step(state, 45, spread({ "a", "b", "c" }), FIRST))).toEqual({
			"Exploded",
			"Decided",
		})
	end)

	it("is decided when leaving leaves one player", function()
		local state = dealt({ "a", "b", "c" })
		HotPotatoRules.removePlayer(state, "c", "Left", 5, FIRST)

		local events = HotPotatoRules.removePlayer(state, "a", "Left", 6, FIRST)

		expect(kinds(events)).toEqual({ "Decided" })
		expect(HotPotatoRules.holder(state, 1)).toBeNil()
	end)

	it("drops players who left from the placements", function()
		local state = dealt({ "a", "b", "c" })
		HotPotatoRules.removePlayer(state, "c", "Left", 5, FIRST)

		expect(HotPotatoRules.placements(state)).toEqual({ a = 1, b = 1 })
	end)

	it("ignores a player who is already out or was never in the round", function()
		local state = dealt({ "a", "b", "c" })

		expect(HotPotatoRules.removePlayer(state, "late", "Left", 5, FIRST)).toEqual({})
		HotPotatoRules.removePlayer(state, "c", "Fell", 5, FIRST)
		expect(HotPotatoRules.removePlayer(state, "c", "Left", 6, FIRST)).toEqual({})
		expect(HotPotatoRules.placements(state).c).toBe(3)
	end)
end)

describe("HotPotatoRules out of bounds", function()
	-- Close together, so the center of the start is b. Nobody is in pass range of a.
	local function near(overrides: { [string]: Vector3 }?): { [string]: Vector3 }
		local positions = { a = Vector3.new(0, 0, 0), b = Vector3.new(20, 0, 0), c = Vector3.new(40, 0, 0) }
		if overrides then
			for player, position in overrides do
				positions[player] = position
			end
		end
		return positions
	end

	local function dealtNear()
		local state = HotPotatoRules.new({ "a", "b", "c" }, 0, CONFIG)
		HotPotatoRules.step(state, 3, near(), rolls(0, 0.5)) -- a holds, 25 s
		return state
	end

	it("passes to a player who has stayed far from the start for OutOfBoundsSeconds, wherever they are", function()
		local state = dealtNear()
		local away = near({ c = Vector3.new(20 + 251, 0, 0) })
		HotPotatoRules.step(state, 4, away, FIRST)

		expect(HotPotatoRules.step(state, 6.9, away, FIRST)).toEqual({})
		expect(HotPotatoRules.step(state, 7, away, FIRST)).toEqual({
			{ kind = "Passed", slot = 1, from = "a", to = "c" },
		})
	end)

	it("counts a player high above the start as out of bounds", function()
		local state = dealtNear()
		local up = near({ c = Vector3.new(40, 81, 0) })
		HotPotatoRules.step(state, 4, up, FIRST)

		expect(kinds(HotPotatoRules.step(state, 7, up, FIRST))).toEqual({ "Passed" })
	end)

	it("counts a player far below the start as out of bounds", function()
		local state = dealtNear()
		local down = near({ c = Vector3.new(40, -81, 0) })
		HotPotatoRules.step(state, 4, down, FIRST)

		expect(kinds(HotPotatoRules.step(state, 7, down, FIRST))).toEqual({ "Passed" })
	end)

	it("passes to a hidden player (a living character with no root) after OutOfBoundsSeconds", function()
		local state = dealtNear()
		local positions = near()
		local editable: any = positions
		editable.c = nil
		local hidden = { c = true }
		HotPotatoRules.step(state, 4, positions, FIRST, hidden)

		expect(HotPotatoRules.step(state, 6.9, positions, FIRST, hidden)).toEqual({})
		expect(HotPotatoRules.step(state, 7, positions, FIRST, hidden)).toEqual({
			{ kind = "Passed", slot = 1, from = "a", to = "c" },
		})
	end)

	it("leaves alone a player with no position who isn't hidden (dead or respawning)", function()
		local state = dealtNear()
		local positions = near()
		local editable: any = positions
		editable.c = nil
		HotPotatoRules.step(state, 4, positions, FIRST)

		expect(HotPotatoRules.step(state, 20, positions, FIRST)).toEqual({})
	end)

	it("leaves alone a player just inside the bounds", function()
		local state = dealtNear()
		local edge = near({ c = Vector3.new(20 + 249, 79, 0), b = Vector3.new(20, -79, 0) })
		HotPotatoRules.step(state, 4, edge, FIRST)

		expect(HotPotatoRules.step(state, 20, edge, FIRST)).toEqual({})
	end)

	it("starts the count again when the player comes back in", function()
		local state = dealtNear()
		local away = near({ c = Vector3.new(1000, 0, 0) })
		HotPotatoRules.step(state, 4, away, FIRST)
		HotPotatoRules.step(state, 5, near(), FIRST)
		HotPotatoRules.step(state, 6, away, FIRST)

		expect(HotPotatoRules.step(state, 8.9, away, FIRST)).toEqual({})
		expect(kinds(HotPotatoRules.step(state, 9, away, FIRST))).toEqual({ "Passed" })
	end)

	it("prefers a player really in range over one out of bounds", function()
		local state = dealtNear()
		local away = near({ c = Vector3.new(1000, 0, 0) })
		HotPotatoRules.step(state, 4, away, FIRST)

		local events = HotPotatoRules.step(state, 7, near({ b = Vector3.new(5, 0, 0), c = away.c }), FIRST)

		expect(events).toEqual({ { kind = "Passed", slot = 1, from = "a", to = "b" } })
	end)
end)

describe("HotPotatoRules.placements", function()
	it("ranks in reverse elimination order, sharing the best place open for one server step", function()
		local state = dealt({ "a", "b", "c", "d" })
		HotPotatoRules.removePlayer(state, "d", "Fell", 5, FIRST)
		HotPotatoRules.step(state, 6, spread({ "a", "b", "c", "d" }), FIRST)
		HotPotatoRules.removePlayer(state, "b", "Fell", 7, FIRST)
		HotPotatoRules.removePlayer(state, "c", "Fell", 7, FIRST)

		expect(HotPotatoRules.placements(state)).toEqual({ a = 1, b = 2, c = 2, d = 4 })
	end)

	it("shares a place between a player knocked out another way and a holder who explodes at the same time", function()
		local state = dealt({ "a", "b", "c", "d" }) -- a's fuse runs out at 28
		HotPotatoRules.step(state, 27, spread({ "a", "b", "c", "d" }), FIRST)

		-- The server removes players before it steps the rules, with the same time.
		HotPotatoRules.removePlayer(state, "d", "Fell", 28, FIRST)
		HotPotatoRules.step(state, 28, spread({ "a", "b", "c", "d" }), FIRST)

		expect(HotPotatoRules.placements(state)).toEqual({ b = 1, c = 1, a = 3, d = 3 })
	end)

	it("does not share a place with a holder who exploded on the step before", function()
		local state = dealt({ "a", "b", "c", "d" })
		HotPotatoRules.step(state, 28, spread({ "a", "b", "c", "d" }), FIRST) -- a out

		HotPotatoRules.removePlayer(state, "d", "Fell", 28.02, FIRST)

		expect(HotPotatoRules.placements(state)).toEqual({ b = 1, c = 1, d = 3, a = 4 })
	end)

	it("shares 1st between players who explode together when nobody is left", function()
		local players = { "p1", "p2", "p3", "p4", "p5", "p6", "p7", "p8", "p9" }
		local state = HotPotatoRules.new(players, 0, CONFIG)
		HotPotatoRules.step(state, 3, spread(players), FIRST) -- p1 and p2 hold
		for i = 3, 9 do
			HotPotatoRules.removePlayer(state, `p{i}`, "Left", 5, FIRST)
		end

		HotPotatoRules.step(state, 120, spread(players), FIRST)

		expect(HotPotatoRules.placements(state)).toEqual({ p1 = 1, p2 = 1 })
	end)
end)
