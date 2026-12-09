-- Adapted from third_party/rmp-kit/code/tutorial/src/RmpTutorial.luau (licensed, see third_party/LICENSES.md)
--!strict
-- The tutorial's step graph and saved progress (#163), pure: no services, so TutorialService and its specs share it.
-- Ported from the kit's server half without its rewards, client signals, triggers, goal counts and HUD reveal:
-- our steps each happen once, are all completed by the server, and pay nothing, so progress can't be used to
-- grant anything. Saves hold step ids, never indices.
-- Spec: tests/unit/shared/Tutorial/TutorialProgress.spec.luau

local TutorialSteps = require(script.Parent.TutorialSteps)

type Step = TutorialSteps.Step

export type Saved = {
	v: number,
	done: { [string]: boolean },
	skipped: boolean,
	finished: boolean,
}

-- What the client reads (the `Tutorial` player attribute, as JSON).
export type View = {
	active: { string },
	done: { string },
	finished: boolean,
}

local MAX_ID_LENGTH = 32

local TutorialProgress = {}

TutorialProgress.MAX_ID_LENGTH = MAX_ID_LENGTH

-- Errors on a list that would misbehave: bad or duplicate ids, a requirement that isn't an earlier step.
function TutorialProgress.validate(steps: { Step })
	local order: { [string]: number } = {}
	for i, step in steps do
		assert(#step.id > 0 and #step.id <= MAX_ID_LENGTH, `Tutorial: bad id at step {i}`)
		assert(order[step.id] == nil, `Tutorial: duplicate step id '{step.id}'`)
		order[step.id] = i
	end
	for i, step in steps do
		local requires: { string } = step.requires or {}
		for _, req in requires do
			assert(order[req] ~= nil, `Tutorial: step '{step.id}' requires unknown '{req}'`)
			assert(order[req] < i, `Tutorial: '{step.id}' requires '{req}', which must be listed earlier`)
		end
	end
end

function TutorialProgress.new(): Saved
	return { v = 1, done = {}, skipped = false, finished = false }
end

local function known(steps: { Step }, id: string): boolean
	for _, step in steps do
		if step.id == id then
			return true
		end
	end
	return false
end

-- Turns whatever the store returned into clean progress. Anything that isn't a table is a new player.
function TutorialProgress.sanitize(raw: unknown, steps: { Step }, renamed: { [string]: string }?): Saved
	local saved = TutorialProgress.new()
	if type(raw) ~= "table" then
		return saved
	end
	local data = raw :: { [any]: any }
	if type(data.done) == "table" then
		for id, value in data.done do
			local current = if type(id) == "string" then (renamed and renamed[id]) or id else nil
			if current and value == true and known(steps, current) then
				saved.done[current] = true
			end
		end
	end
	saved.skipped = data.skipped == true
	saved.finished = data.finished == true
	return saved
end

local function requiredDone(saved: Saved, step: Step): boolean
	local requires: { string } = step.requires or {}
	for _, req in requires do
		if not saved.done[req] then
			return false
		end
	end
	return true
end

-- The open steps, in list order: not done, every requirement done. Nothing is open once finished.
function TutorialProgress.active(saved: Saved, steps: { Step }): { string }
	local open = {}
	if saved.finished then
		return open
	end
	for _, step in steps do
		if not saved.done[step.id] and requiredDone(saved, step) then
			table.insert(open, step.id)
		end
	end
	return open
end

local function allRequiredDone(saved: Saved, steps: { Step }): boolean
	for _, step in steps do
		if not step.optional and not saved.done[step.id] then
			return false
		end
	end
	return true
end

-- Completes every open step that listens for `signal`. Returns the ids it completed, in list order.
-- Off-step signals are ignored, so callers can send them freely.
function TutorialProgress.signal(saved: Saved, steps: { Step }, signal: string): { string }
	local completed = {}
	for _, id in TutorialProgress.active(saved, steps) do
		for _, step in steps do
			if step.id == id and step.signal == signal then
				saved.done[id] = true
				table.insert(completed, id)
			end
		end
	end
	if #completed > 0 and allRequiredDone(saved, steps) then
		saved.finished = true
	end
	return completed
end

-- The player asked to stop the tutorial. Nothing is paid for skipped steps (no step pays anything).
function TutorialProgress.skip(saved: Saved): boolean
	if saved.finished then
		return false
	end
	saved.finished = true
	saved.skipped = true
	return true
end

function TutorialProgress.view(saved: Saved, steps: { Step }): View
	local done = {}
	for _, step in steps do
		if saved.done[step.id] then
			table.insert(done, step.id)
		end
	end
	return { active = TutorialProgress.active(saved, steps), done = done, finished = saved.finished }
end

-- Funnel step numbers: 1 is "Joined", step i is i + 1, the last is "Finished". Stable while the list keeps its order.
function TutorialProgress.funnelStep(steps: { Step }, name: string): number?
	if name == "Joined" then
		return 1
	elseif name == "Finished" then
		return #steps + 2
	end
	for i, step in steps do
		if step.id == name then
			return i + 1
		end
	end
	return nil
end

return TutorialProgress
