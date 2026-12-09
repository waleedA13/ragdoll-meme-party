--!strict
-- The tutorial's step graph and saved progress (#163, from the rmp-kit tutorial).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local TutorialProgress = require(ReplicatedStorage.Shared.Tutorial.TutorialProgress)
local TutorialSteps = require(ReplicatedStorage.Shared.Tutorial.TutorialSteps)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

type Step = TutorialSteps.Step

-- The same shape as the game's first minute, kept here so the specs don't move when the real list is tuned.
local STEPS: { Step } = {
	{ id = "lobby", signal = "RoundStarted", icon = "L" },
	{ id = "shove", signal = "Shoved", icon = "S", requires = { "lobby" }, optional = true },
	{ id = "ragdoll", signal = "Ragdolled", icon = "R", requires = { "lobby" }, optional = true, quiet = true },
	{ id = "results", signal = "RoundEnded", icon = "W", requires = { "lobby" } },
}

describe("TutorialProgress.validate", function()
	it("accepts the game's own step list", function()
		expect(function()
			TutorialProgress.validate(TutorialSteps.list)
		end).never.toThrow()
	end)

	it("rejects a duplicate id", function()
		expect(function()
			TutorialProgress.validate({
				{ id = "a", signal = "A", icon = "a" },
				{ id = "a", signal = "B", icon = "b" },
			})
		end).toThrow("duplicate")
	end)

	it("rejects a step that requires a later or unknown step", function()
		expect(function()
			TutorialProgress.validate({
				{ id = "a", signal = "A", icon = "a", requires = { "b" } },
				{ id = "b", signal = "B", icon = "b" },
			})
		end).toThrow("earlier")
		expect(function()
			TutorialProgress.validate({ { id = "a", signal = "A", icon = "a", requires = { "nope" } } })
		end).toThrow("unknown")
	end)

	it("rejects an empty or too long id", function()
		expect(function()
			TutorialProgress.validate({ { id = "", signal = "A", icon = "a" } })
		end).toThrow()
		expect(function()
			TutorialProgress.validate({ { id = string.rep("x", 33), signal = "A", icon = "a" } })
		end).toThrow()
	end)
end)

describe("TutorialProgress.active", function()
	it("starts with only the steps that need nothing", function()
		expect(TutorialProgress.active(TutorialProgress.new(), STEPS)).toEqual({ "lobby" })
	end)

	it("opens every step whose requirements are done, in list order", function()
		local saved = TutorialProgress.new()
		saved.done.lobby = true
		expect(TutorialProgress.active(saved, STEPS)).toEqual({ "shove", "ragdoll", "results" })
	end)
end)

describe("TutorialProgress.signal", function()
	it("completes the active step that listens for it", function()
		local saved = TutorialProgress.new()
		expect(TutorialProgress.signal(saved, STEPS, "RoundStarted")).toEqual({ "lobby" })
		expect(saved.done.lobby).toBe(true)
	end)

	it("ignores a signal for a step that isn't open yet", function()
		local saved = TutorialProgress.new()
		expect(TutorialProgress.signal(saved, STEPS, "Ragdolled")).toEqual({})
		expect(saved.done.ragdoll).toBeNil()
	end)

	it("ignores a signal no step listens for, and a step that's already done", function()
		local saved = TutorialProgress.new()
		expect(TutorialProgress.signal(saved, STEPS, "Nonsense")).toEqual({})
		TutorialProgress.signal(saved, STEPS, "RoundStarted")
		expect(TutorialProgress.signal(saved, STEPS, "RoundStarted")).toEqual({})
	end)

	it("finishes once every step that isn't optional is done, even with optional steps left", function()
		local saved = TutorialProgress.new()
		TutorialProgress.signal(saved, STEPS, "RoundStarted")
		expect(saved.finished).toBe(false)
		TutorialProgress.signal(saved, STEPS, "RoundEnded")
		expect(saved.finished).toBe(true)
		expect(saved.done.shove).toBeNil()
	end)

	it("does nothing after the tutorial is finished", function()
		local saved = TutorialProgress.new()
		TutorialProgress.signal(saved, STEPS, "RoundStarted")
		TutorialProgress.signal(saved, STEPS, "RoundEnded")
		expect(TutorialProgress.signal(saved, STEPS, "Shoved")).toEqual({})
	end)
end)

describe("TutorialProgress.skip", function()
	it("marks the tutorial finished and skipped, and grants nothing", function()
		local saved = TutorialProgress.new()
		expect(TutorialProgress.skip(saved)).toBe(true)
		expect(saved.finished).toBe(true)
		expect(saved.skipped).toBe(true)
		expect(TutorialProgress.active(saved, STEPS)).toEqual({})
	end)

	it("can't skip a finished tutorial again", function()
		local saved = TutorialProgress.new()
		TutorialProgress.skip(saved)
		expect(TutorialProgress.skip(saved)).toBe(false)
	end)
end)

describe("TutorialProgress.sanitize", function()
	it("keeps only known step ids marked true", function()
		local saved = TutorialProgress.sanitize({
			done = { lobby = true, shove = "yes", gone = true, [5] = true },
			finished = false,
		}, STEPS)
		expect(saved.done).toEqual({ lobby = true })
	end)

	it("maps a renamed step id to its new one", function()
		local saved = TutorialProgress.sanitize({ done = { waiting = true } }, STEPS, { waiting = "lobby" })
		expect(saved.done).toEqual({ lobby = true })
	end)

	it("treats anything that isn't a table as a new player", function()
		expect(TutorialProgress.sanitize("junk", STEPS)).toEqual(TutorialProgress.new())
		expect(TutorialProgress.sanitize(nil, STEPS)).toEqual(TutorialProgress.new())
	end)

	it("keeps finished and skipped only when they are true", function()
		local saved = TutorialProgress.sanitize({ finished = true, skipped = 1 }, STEPS)
		expect(saved.finished).toBe(true)
		expect(saved.skipped).toBe(false)
	end)
end)

describe("TutorialProgress.view", function()
	it("lists the active and done steps and whether it's finished", function()
		local saved = TutorialProgress.new()
		TutorialProgress.signal(saved, STEPS, "RoundStarted")
		TutorialProgress.signal(saved, STEPS, "Ragdolled")
		local view = TutorialProgress.view(saved, STEPS)
		expect(view.active).toEqual({ "shove", "results" })
		expect(view.done).toEqual({ "lobby", "ragdoll" })
		expect(view.finished).toBe(false)
	end)
end)

describe("TutorialProgress.funnelStep", function()
	it("puts Joined first, each step after it in list order, and Finished last", function()
		expect(TutorialProgress.funnelStep(STEPS, "Joined")).toBe(1)
		expect(TutorialProgress.funnelStep(STEPS, "lobby")).toBe(2)
		expect(TutorialProgress.funnelStep(STEPS, "results")).toBe(5)
		expect(TutorialProgress.funnelStep(STEPS, "Finished")).toBe(6)
		expect(TutorialProgress.funnelStep(STEPS, "nope")).toBeNil()
	end)
end)
