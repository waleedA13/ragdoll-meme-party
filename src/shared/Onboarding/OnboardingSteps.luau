--!strict
-- The onboarding funnel (#86): the steps of a player's first session, in order, and the rule for when each is
-- logged. Pure: OnboardingService (server) does the listening and the logging.
-- Each step is logged once per player per session, and only after every step before it. A step reached early
-- (ragdolled by a fall before the first shove) is held and logged right after the steps before it. Roblox marks
-- skipped steps done when a later one is logged, so logging out of order would hide the drop at the skipped step.
-- Spec: tests/unit/shared/Onboarding/OnboardingSteps.spec.luau

export type StepId =
	"Joined"
	| "FirstRoundStarted"
	| "FirstShove"
	| "FirstRagdoll"
	| "FirstRoundFinished"
	| "SecondRoundStarted"

export type Step = { id: StepId, name: string }

-- What to log: the step number (1-based) and its name on the Creator Hub funnel dashboard.
export type Entry = { step: number, name: string }

export type Progress = {
	reached: { [number]: boolean },
	logged: number, -- every step up to this one is logged
}

local OnboardingSteps = {}

local function makeStep(id: StepId, name: string): Step
	return table.freeze({ id = id, name = name })
end

-- The order is the step number. Renaming a step shows a warning on the dashboard, so keep the names stable.
local steps: { Step } = table.freeze({
	makeStep("Joined", "Joined"),
	makeStep("FirstRoundStarted", "First round started"),
	makeStep("FirstShove", "First shove"),
	makeStep("FirstRagdoll", "First ragdoll"),
	makeStep("FirstRoundFinished", "First round finished"),
	makeStep("SecondRoundStarted", "Second round started"),
})
OnboardingSteps.Steps = steps

local stepNumbers: { [string]: number } = {}
for i, step in OnboardingSteps.Steps do
	stepNumbers[step.id] = i
end

-- The step number of `id`, or nil for an unknown id.
function OnboardingSteps.stepOf(id: StepId): number?
	return stepNumbers[id]
end

function OnboardingSteps.new(): Progress
	return { reached = {}, logged = 0 }
end

-- Marks `id` as reached and returns the steps to log now, in order (often none). Never returns a step twice.
function OnboardingSteps.reach(progress: Progress, id: StepId): { Entry }
	local due: { Entry } = {}
	local n = stepNumbers[id]
	if not n or progress.reached[n] then
		return due
	end
	progress.reached[n] = true
	while progress.reached[progress.logged + 1] do
		progress.logged += 1
		table.insert(due, { step = progress.logged, name = OnboardingSteps.Steps[progress.logged].name })
	end
	return due
end

-- True once `id` was reached, whether or not it's logged yet.
function OnboardingSteps.hasReached(progress: Progress, id: StepId): boolean
	local n = stepNumbers[id]
	return n ~= nil and progress.reached[n] == true
end

return OnboardingSteps
