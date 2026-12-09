-- Adapted from third_party/rmp-kit/code/tutorial/examples/SimulatorSteps.luau (licensed, see third_party/LICENSES.md)
--!strict
-- The first-minute tutorial's steps (#163), shared by TutorialService (server) and TutorialController (client).
-- Teaching order is list order; the client shows one step at a time. Every step is completed by the server from
-- something the round already knows (no client ever says "I did it"), and none of them pays anything.
-- No words: each step is an icon on a card and, for keys, the key's name. Prompts on the shove control itself
-- (ripples, keycaps) belong to the wordless round cues (#101, PR #175); this tutorial owns progress, the card,
-- the reward beats and the finish (HANDOFF §7).
-- Step ids are saved and logged: never reuse one for a different step (map old ids with `renamed`).
-- Spec: tests/unit/shared/Tutorial/TutorialProgress.spec.luau

export type Device = "Keyboard" | "Touch" | "Gamepad"

export type Step = {
	id: string, -- at most 32 characters
	signal: string, -- the server signal that completes it (TutorialService)
	icon: string, -- the glyph on the card
	requires: { string }?, -- step ids that must be done first, listed earlier
	optional: boolean?, -- doesn't block "finished"
	quiet: boolean?, -- never takes the card: only the reward beat when it happens
	phase: string?, -- the card shows only in this RoundState.Phase (and, for Playing, only while Alive); nil: any
	target: "RoundHud"?, -- what glows while the step is on screen (never a control: #101 prompts on those)
	keys: { Keyboard: string?, Gamepad: string? }?, -- key chip on the card (keyboard and gamepad)
	hintAfter: number?, -- seconds on screen without progress before the stuck nudge (nil: never)
}

local list: { Step } = {
	-- Wait for the round: the countdown glows. Done when the player's first round starts with them in it.
	-- A late joiner sees it too, so they know a turn is coming (persona Zoey).
	{ id = "lobby", signal = "RoundStarted", icon = "⏳", target = "RoundHud" },
	-- The verb: shove someone. The card shows the hand; keyboard and gamepad also get the key on the card.
	{
		id = "shove",
		signal = "Shoved",
		icon = "✋",
		requires = { "lobby" },
		optional = true,
		phase = "Playing",
		keys = { Keyboard = "F", Gamepad = "R2" },
		hintAfter = 8,
	},
	-- Getting flopped is the fun, not a failure: no card, just the reward beat when it first happens.
	{ id = "ragdoll", signal = "Ragdolled", icon = "💥", requires = { "lobby" }, optional = true, quiet = true },
	-- The first round's end: nothing to do, so no card during the round; it gets the finish beat at Results,
	-- for everyone who started the round.
	{ id = "results", signal = "RoundEnded", icon = "🏆", requires = { "lobby" }, quiet = true },
}

-- The step with this id in `steps`, or nil. One lookup for TutorialProgress and TutorialView.
local function find(steps: { Step }, id: string): Step?
	for _, step in steps do
		if step.id == id then
			return step
		end
	end
	return nil
end

return table.freeze({
	list = list,
	find = find,
	-- Old step id -> new step id, for progress saved before a step was renamed.
	renamed = {} :: { [string]: string },
})
