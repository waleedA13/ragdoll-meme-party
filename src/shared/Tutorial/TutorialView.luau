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

-- The step to show now, or nil. `phase` is RoundState.Phase, `roundStatus` the player's RoundStatus attribute.
function TutorialView.focus(state: State, steps: { Step }, phase: unknown, roundStatus: unknown): Step?
	if state.finished then
		return nil
	end
	for _, id in state.active do
		local step = TutorialSteps.find(steps, id)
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

-- The key to show on the card for this device, or nil on touch (the wordless cues, #101, prompt on the button).
function TutorialView.keyGlyph(step: Step, device: TutorialSteps.Device): string?
	local keys = step.keys
	if not keys or device == "Touch" then
		return nil
	end
	return if device == "Gamepad" then keys.Gamepad else keys.Keyboard
end

export type Beat = {
	icon: string, -- the done step's own icon, so the player sees what they did
	final: boolean, -- the tutorial just finished: the biggest beat
	holdSeconds: number,
	popScale: number, -- the icon pops from this back to 1
}

-- The reward beat for steps just done (TutorialView.newlyDone), or nil. Several at once: the last one shows.
function TutorialView.beat(fresh: { string }, state: State, steps: { Step }): Beat?
	local id = fresh[#fresh]
	local step = if id then TutorialSteps.find(steps, id) else nil
	if step == nil then
		return nil
	end
	local final = state.finished
	return {
		icon = step.icon,
		final = final,
		holdSeconds = if final then 1.6 else 0.8,
		popScale = if final then 1.5 else 1.35,
	}
end

export type Rect = { x: number, y: number, w: number, h: number }
export type Insets = { left: number, top: number, right: number, bottom: number }
export type Layout = { pill: Rect, card: Rect, skip: Rect }

-- RoundHudController's pill, mirrored here so the card can be laid out (and specced) without it.
local PILL_TOP, PILL_WIDTH, PILL_HEIGHT = 8, 0.42, 0.13
local PILL_MIN, PILL_MAX = Vector2.new(170, 64), Vector2.new(320, 110)
local CARD_SIZE = 72 -- px: one big icon
local CARD_GAP = 12 -- px between the pill and the card
local SKIP_SIZE = 44 -- px: the kit's minimum touch target
local SKIP_OVERHANG = 4 -- px: the X's centre sits this far past the card's outer bottom corner

-- Where the card and its skip X go, in the tutorial ScreenGui's space (DeviceSafeInsets, like RoundHud):
-- beside the round pill, top aligned with it, so it stays in the HUD row and never covers the middle of a
-- short landscape phone, where the character is. The X hangs off the card's outer bottom corner, away from
-- the pill's timer. `screen` is the full screen; `insets` are the device safe-area insets.
function TutorialView.cardLayout(screen: Vector2, insets: Insets): Layout
	local w = screen.X - insets.left - insets.right
	local h = screen.Y - insets.top - insets.bottom
	local pillW = math.clamp(math.floor(w * PILL_WIDTH + 0.5), PILL_MIN.X, PILL_MAX.X)
	local pillH = math.clamp(math.floor(h * PILL_HEIGHT + 0.5), PILL_MIN.Y, PILL_MAX.Y)
	local pill = { x = w / 2 - pillW / 2, y = PILL_TOP, w = pillW, h = pillH }
	local card = { x = pill.x + pill.w + CARD_GAP, y = PILL_TOP, w = CARD_SIZE, h = CARD_SIZE }
	local skip = {
		x = card.x + card.w + SKIP_OVERHANG - SKIP_SIZE / 2,
		y = card.y + card.h + SKIP_OVERHANG - SKIP_SIZE / 2,
		w = SKIP_SIZE,
		h = SKIP_SIZE,
	}
	return { pill = pill, card = card, skip = skip }
end

return TutorialView
