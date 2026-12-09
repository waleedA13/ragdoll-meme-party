-- Adapted from third_party/rmp-kit/code/tutorial/src/RmpTutorial.luau (licensed, see third_party/LICENSES.md)
--!strict
-- What the tutorial card shows (#163), pure: reads the server's published state and picks the one step to show.
-- From the kit's client half (focus on the first active step, one goal on screen at a time). Our rule on top:
-- a step shows only when it can be done right now (its phase, and still in the round), so the card never
-- nags a spectator, a knocked-out player or someone in the lobby about a round action.
-- Spec: tests/unit/shared/Tutorial/TutorialView.spec.luau

local HttpService = game:GetService("HttpService")

local TutorialSteps = require(script.Parent.TutorialSteps)

type Step = TutorialSteps.Step

export type State = {
	active: { string },
	done: { string },
	finished: boolean,
}

local TutorialView = {}

local function stringList(value: unknown): { string }?
	if type(value) ~= "table" then
		return nil
	end
	local list = {}
	for _, item in value :: { any } do
		if type(item) ~= "string" then
			return nil
		end
		table.insert(list, item)
	end
	return list
end

-- The `Tutorial` attribute's JSON, or nil if it isn't the expected shape.
function TutorialView.decode(raw: unknown): State?
	if type(raw) ~= "string" then
		return nil
	end
	local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
	if not ok or type(decoded) ~= "table" then
		return nil
	end
	local active, done = stringList(decoded.active), stringList(decoded.done)
	if not active or not done then
		return nil
	end
	return { active = active, done = done, finished = decoded.finished == true }
end

local function byId(steps: { Step }, id: string): Step?
	for _, step in steps do
		if step.id == id then
			return step
		end
	end
	return nil
end

-- The step to show now, or nil. `phase` is RoundState.Phase, `roundStatus` the player's RoundStatus attribute.
function TutorialView.focus(state: State, steps: { Step }, phase: unknown, roundStatus: unknown): Step?
	if state.finished then
		return nil
	end
	for _, id in state.active do
		local step = byId(steps, id)
		if step and not step.quiet then
			local now = step.phase == nil or (step.phase == phase and (phase ~= "Playing" or roundStatus == "Alive"))
			if now then
				return step
			end
		end
	end
	return nil
end

-- The ids in `state.done` not in `seen`, in order; adds them to `seen`. Each one gets the reward beat once.
function TutorialView.newlyDone(seen: { [string]: boolean }, state: State): { string }
	local fresh = {}
	for _, id in state.done do
		if not seen[id] then
			seen[id] = true
			table.insert(fresh, id)
		end
	end
	return fresh
end

-- The key to show on the card for this device, or nil (touch: the target itself glows).
function TutorialView.keyGlyph(step: Step, device: TutorialSteps.Device): string?
	local keys = step.keys
	if not keys or device == "Touch" then
		return nil
	end
	return if device == "Gamepad" then keys.Gamepad else keys.Keyboard
end

return TutorialView
