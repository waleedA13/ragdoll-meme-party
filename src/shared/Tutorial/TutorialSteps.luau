-- Adapted from third_party/rmp-kit/code/tutorial/examples/SimulatorSteps.luau (licensed, see third_party/LICENSES.md)
--!strict
-- The first-minute tutorial's steps (#163), shared by TutorialService (server) and TutorialController (client).
-- Teaching order is list order; the client shows one step at a time. Every step is completed by the server from
-- something the round already knows (no client ever says "I did it"), and none of them pays anything.
-- No words: each step is an icon on a card, a glow on its target and, for keys, the key's name.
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
	target: ("RoundHud" | "ShoveButton")?, -- what glows while the step is on screen
	keys: { Keyboard: string?, Gamepad: string? }?, -- key chip on the card; on touch the target glows instead
	hintAfter: number?, -- seconds on screen without progress before the stuck nudge (nil: never)
}

local list: { Step } = {
	-- Wait for the round: the countdown glows. Done when the player's first round starts with them in it.
	-- A late joiner sees it too, so they know a turn is coming (persona Zoey).
	{ id = "lobby", signal = "RoundStarted", icon = "⏳", target = "RoundHud" },
	-- The verb: shove someone. The shove button glows on touch; keyboard and gamepad get the key.
	{
		id = "shove",
		signal = "Shoved",
		icon = "✋",
		requires = { "lobby" },
		optional = true,
		phase = "Playing",
		target = "ShoveButton",
		keys = { Keyboard = "F", Gamepad = "R2" },
		hintAfter = 8,
	},
	-- Getting flopped is the fun, not a failure: no card, just the reward beat when it first happens.
	{ id = "ragdoll", signal = "Ragdolled", icon = "💥", requires = { "lobby" }, optional = true, quiet = true },
	-- Stay in to the end: the countdown glows. Done at Results for everyone who started the round.
	{
		id = "results",
		signal = "RoundEnded",
		icon = "🏆",
		requires = { "lobby" },
		phase = "Playing",
		target = "RoundHud",
	},
}

return table.freeze({
	list = list,
	-- Old step id -> new step id, for progress saved before a step was renamed.
	renamed = {} :: { [string]: string },
})
