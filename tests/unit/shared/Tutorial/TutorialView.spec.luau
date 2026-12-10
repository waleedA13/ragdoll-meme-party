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
	it("names the shove key on keyboard and gamepad, and nothing on touch (#175 prompts on the button)", function()
		expect(TutorialView.keyGlyph(STEPS[2], "Keyboard")).toBe("F")
		expect(TutorialView.keyGlyph(STEPS[2], "Gamepad")).toBe("R2")
		expect(TutorialView.keyGlyph(STEPS[2], "Touch")).toBeNil()
		expect(TutorialView.keyGlyph(STEPS[1], "Keyboard")).toBeNil()
	end)
end)

describe("TutorialView.beat", function()
	it("pops the icon of the step that was just done, with a short hold", function()
		local beat =
			TutorialView.beat({ "ragdoll" }, state({ "shove", "results" }, { "lobby", "ragdoll" }), STEPS) :: TutorialView.Beat
		expect(beat.icon).toBe("R")
		expect(beat.final).toBe(false)
		expect(beat.holdSeconds).toBe(0.8)
	end)

	it("makes the finish the biggest beat: the last step's icon, popping higher and held longer", function()
		local beat =
			TutorialView.beat({ "results" }, state({}, { "lobby", "results" }, true), STEPS) :: TutorialView.Beat
		expect(beat.icon).toBe("W")
		expect(beat.final).toBe(true)
		expect(beat.holdSeconds).toBe(1.6)
		expect(beat.popScale).toBe(1.5)
	end)

	it("uses the last of several steps done at once", function()
		local beat =
			TutorialView.beat({ "lobby", "ragdoll" }, state({}, { "lobby", "ragdoll" }), STEPS) :: TutorialView.Beat
		expect(beat.icon).toBe("R")
	end)
end)

-- Rects are { x, y, w, h } in the tutorial ScreenGui's own space (DeviceSafeInsets, like RoundHud).
type Rect = TutorialView.Rect

local function overlaps(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

local function inside(a: Rect, w: number, h: number): boolean
	return a.x >= 0 and a.y >= 0 and a.x + a.w <= w and a.y + a.h <= h
end

local function checkLayout(screen: Vector2, insets: TutorialView.Insets)
	local layout = TutorialView.cardLayout(screen, insets)
	local w = screen.X - insets.left - insets.right
	local h = screen.Y - insets.top - insets.bottom
	-- Beside the pill, never on it: the X and the round timer stay apart.
	expect(overlaps(layout.card, layout.pill)).toBe(false)
	expect(overlaps(layout.skip, layout.pill)).toBe(false)
	-- The X is a real touch target.
	expect(layout.skip.w >= 44 and layout.skip.h >= 44).toBe(true)
	-- On screen, and in the HUD row: well above the middle, where the character's head is.
	expect(inside(layout.card, w, h)).toBe(true)
	expect(inside(layout.skip, w, h)).toBe(true)
	expect(layout.skip.y + layout.skip.h <= h * 0.35).toBe(true)
	expect(layout.card.y).toBe(layout.pill.y)
	return layout
end

describe("TutorialView.cardLayout", function()
	it("puts the card beside the round pill on a 667 x 375 phone in landscape", function()
		local layout = checkLayout(Vector2.new(667, 375), { left = 0, top = 0, right = 0, bottom = 0 })
		expect(layout.pill).toEqual({ x = 193.5, y = 8, w = 280, h = 64 })
		expect(layout.card).toEqual({ x = 485.5, y = 8, w = 72, h = 72 })
		expect(layout.skip).toEqual({ x = 539.5, y = 62, w = 44, h = 44 })
	end)

	it("keeps it clear on a notched 844 x 390 phone, inside the safe area", function()
		local layout = checkLayout(Vector2.new(844, 390), { left = 47, top = 0, right = 47, bottom = 21 })
		expect(layout.pill).toEqual({ x = 217.5, y = 8, w = 315, h = 64 })
		expect(layout.card).toEqual({ x = 544.5, y = 8, w = 72, h = 72 })
	end)

	it("still fits on a big desktop window", function()
		checkLayout(Vector2.new(1920, 1080), { left = 0, top = 0, right = 0, bottom = 0 })
	end)
end)

describe("TutorialSteps (the shipped list)", function()
	local list = TutorialSteps.list

	local function find(id: string): Step
		for _, step in list do
			if step.id == id then
				return step
			end
		end
		error(`no step {id}`)
	end

	it("keeps the results step quiet: nothing to do, so no card and no ring during the round", function()
		expect(find("results").quiet).toBe(true)
		expect(find("results").target).toBeNil()
	end)

	it("leaves every prompt on the shove control to the wordless cues (#101): no ring on it", function()
		local shove = find("shove")
		expect(shove.target).toBeNil()
		expect(shove.keys and shove.keys.Keyboard).toBe("F") -- the key stays on the card itself
	end)
end)
