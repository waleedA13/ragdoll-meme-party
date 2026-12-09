--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local OnboardingSteps = require(ReplicatedStorage.Shared.Onboarding.OnboardingSteps)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- The step numbers in a list of steps to log.
local function numbers(entries: { OnboardingSteps.Entry }): { number }
	local out = {}
	for _, entry in entries do
		table.insert(out, entry.step)
	end
	return out
end

describe("OnboardingSteps", function()
	it("lists the six funnel steps in order, numbered from 1, with their dashboard names", function()
		expect(#OnboardingSteps.Steps).toBe(6)
		local expected = {
			{ id = "Joined", name = "Joined" },
			{ id = "FirstRoundStarted", name = "First round started" },
			{ id = "FirstShove", name = "First shove" },
			{ id = "FirstRagdoll", name = "First ragdoll" },
			{ id = "FirstRoundFinished", name = "First round finished" },
			{ id = "SecondRoundStarted", name = "Second round started" },
		}
		for i, step in expected do
			expect(OnboardingSteps.Steps[i].id).toBe(step.id)
			expect(OnboardingSteps.Steps[i].name).toBe(step.name)
			expect(OnboardingSteps.stepOf(step.id :: OnboardingSteps.StepId)).toBe(i)
		end
	end)

	it("logs Joined as step 1 with its name", function()
		local progress = OnboardingSteps.new()
		local due = OnboardingSteps.reach(progress, "Joined")
		expect(#due).toBe(1)
		expect(due[1].step).toBe(1)
		expect(due[1].name).toBe("Joined")
	end)

	it("never logs a step twice", function()
		local progress = OnboardingSteps.new()
		OnboardingSteps.reach(progress, "Joined")
		expect(numbers(OnboardingSteps.reach(progress, "Joined"))).toEqual({})
		expect(numbers(OnboardingSteps.reach(progress, "FirstRoundStarted"))).toEqual({ 2 })
		expect(numbers(OnboardingSteps.reach(progress, "FirstRoundStarted"))).toEqual({})
	end)

	it("holds a step reached early until the steps before it are logged, then logs them in order", function()
		local progress = OnboardingSteps.new()
		OnboardingSteps.reach(progress, "Joined")
		OnboardingSteps.reach(progress, "FirstRoundStarted")
		-- Ragdolled by a fall before ever shoving: logging step 4 now would mark step 3 done on the dashboard.
		expect(numbers(OnboardingSteps.reach(progress, "FirstRagdoll"))).toEqual({})
		expect(numbers(OnboardingSteps.reach(progress, "FirstRagdoll"))).toEqual({})
		expect(numbers(OnboardingSteps.reach(progress, "FirstShove"))).toEqual({ 3, 4 })
	end)

	it("logs nothing before Joined", function()
		local progress = OnboardingSteps.new()
		expect(numbers(OnboardingSteps.reach(progress, "FirstRoundStarted"))).toEqual({})
		expect(numbers(OnboardingSteps.reach(progress, "FirstShove"))).toEqual({})
		expect(numbers(OnboardingSteps.reach(progress, "Joined"))).toEqual({ 1, 2, 3 })
	end)

	it("logs every step once, in order, however they arrive", function()
		local progress = OnboardingSteps.new()
		local logged: { number } = {}
		for _, id in { "SecondRoundStarted", "FirstRagdoll", "Joined", "FirstRoundFinished", "FirstRoundStarted" } do
			for _, n in numbers(OnboardingSteps.reach(progress, id :: OnboardingSteps.StepId)) do
				table.insert(logged, n)
			end
		end
		expect(logged).toEqual({ 1, 2 })
		for _, n in numbers(OnboardingSteps.reach(progress, "FirstShove")) do
			table.insert(logged, n)
		end
		expect(logged).toEqual({ 1, 2, 3, 4, 5, 6 })
	end)

	it("says whether a step was reached, logged yet or not", function()
		local progress = OnboardingSteps.new()
		expect(OnboardingSteps.hasReached(progress, "FirstRagdoll")).toBe(false)
		OnboardingSteps.reach(progress, "FirstRagdoll")
		expect(OnboardingSteps.hasReached(progress, "FirstRagdoll")).toBe(true)
	end)

	it("ignores an unknown step id", function()
		local progress = OnboardingSteps.new()
		expect(numbers(OnboardingSteps.reach(progress, "Bogus" :: any))).toEqual({})
		expect(numbers(OnboardingSteps.reach(progress, "Joined"))).toEqual({ 1 })
	end)
end)
