--!strict
-- What the tutorial card shows on the client (#163): one step at a time, only when it can be done.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local TutorialSteps = require(ReplicatedStorage.Shared.Tutorial.TutorialSteps)
local TutorialView = require(ReplicatedStorage.Shared.Tutorial.TutorialView)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

type Step = TutorialSteps.Step

local STEPS: { Step } = {
	{ id = "lobby", signal = "RoundStarted", icon = "L" },
	{
		id = "shove",
		signal = "Shoved",
		icon = "S",
		requires = { "lobby" },
		optional = true,
		phase = "Playing",
		keys = { Keyboard = "F", Gamepad = "R2" },
	},
	{ id = "ragdoll", signal = "Ragdolled", icon = "R", requires = { "lobby" }, optional = true, quiet = true },
	{ id = "results", signal = "RoundEnded", icon = "W", requires = { "lobby" }, phase = "Playing" },
}

local function state(active: { string }, done: { string }?, finished: boolean?): TutorialView.State
	return { active = active, done = done or {}, finished = finished == true }
end

describe("TutorialView.decode", function()
	it("reads the server's JSON", function()
		local raw = HttpService:JSONEncode({ active = { "shove" }, done = { "lobby" }, finished = false })
		expect(TutorialView.decode(raw)).toEqual(state({ "shove" }, { "lobby" }, false))
	end)

	it("returns nil for anything that isn't the expected shape", function()
		expect(TutorialView.decode(nil)).toBeNil()
		expect(TutorialView.decode(5)).toBeNil()
		expect(TutorialView.decode("{not json")).toBeNil()
		expect(TutorialView.decode(HttpService:JSONEncode({ active = "x" }))).toBeNil()
	end)
end)

describe("TutorialView.focus", function()
	it("shows the first active step that can be done right now", function()
		local step = TutorialView.focus(state({ "lobby" }), STEPS, "Lobby", nil)
		expect(step and step.id).toBe("lobby")
	end)

	it("shows a Playing step only during Playing, and only to a player still in the round", function()
		local active = state({ "shove", "ragdoll", "results" }, { "lobby" })
		expect(TutorialView.focus(active, STEPS, "Results", nil)).toBeNil()
		expect(TutorialView.focus(active, STEPS, "Playing", "Eliminated")).toBeNil()
		expect(TutorialView.focus(active, STEPS, "Playing", nil)).toBeNil()
		local step = TutorialView.focus(active, STEPS, "Playing", "Alive")
		expect(step and step.id).toBe("shove")
	end)

	it("never shows a quiet step", function()
		local step = TutorialView.focus(state({ "ragdoll", "results" }, { "lobby" }), STEPS, "Playing", "Alive")
		expect(step and step.id).toBe("results")
	end)

	it("shows nothing once the tutorial is finished", function()
		expect(TutorialView.focus(state({ "shove" }, { "lobby", "results" }, true), STEPS, "Playing", "Alive")).toBeNil()
	end)

	it("ignores ids it doesn't know", function()
		local step = TutorialView.focus(state({ "mystery", "lobby" }), STEPS, "Lobby", nil)
		expect(step and step.id).toBe("lobby")
	end)
end)

describe("TutorialView.newlyDone", function()
	it("lists the steps done since the last state, in order", function()
		local seen = { lobby = true }
		expect(TutorialView.newlyDone(seen, state({}, { "lobby", "ragdoll", "shove" }))).toEqual({ "ragdoll", "shove" })
		expect(seen).toEqual({ lobby = true, ragdoll = true, shove = true })
	end)
end)

describe("TutorialView.keyGlyph", function()
	it("names the shove key on keyboard and gamepad, and nothing on touch (the button itself glows)", function()
		expect(TutorialView.keyGlyph(STEPS[2], "Keyboard")).toBe("F")
		expect(TutorialView.keyGlyph(STEPS[2], "Gamepad")).toBe("R2")
		expect(TutorialView.keyGlyph(STEPS[2], "Touch")).toBeNil()
		expect(TutorialView.keyGlyph(STEPS[1], "Keyboard")).toBeNil()
	end)
end)
