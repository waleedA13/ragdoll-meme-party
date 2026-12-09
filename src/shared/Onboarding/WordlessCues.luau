--!strict
-- Wordless round cues (#101), the pure part: which cues a player gets in their Nth round this session, how the
-- client counts those rounds from replicated state, and when the shove prompt shows.
-- Rounds 1 to CUE_ROUNDS get every cue; after that none, so the cues are gone before they get annoying
-- (persona TTV_ragdollgremlin) and a non-reader still gets a few rounds of help (persona Zoey).
-- A round counts once its Playing phase is on with the player's RoundStatus "Alive" (both set by the server),
-- so a round only watched as a late joiner doesn't count. A rejoin is a new session and starts over.
-- The client side is src/client/controllers/WordlessCueController.luau.

local WordlessCues = {}

export type Cues = {
	goalArrow: boolean, -- round start: arrow from the player to the goal, and the goal glows
	shovePrompt: boolean, -- first time someone is near: pulse the touch button or show the key
}

export type Counter = {
	played: number,
	inRound: boolean, -- this Playing phase has been counted already
}

WordlessCues.CUE_ROUNDS = 3

WordlessCues.Tuning = table.freeze({
	ArrowSeconds = 4, -- how long the goal arrow and glow stay
	ArrowLead = 5, -- studs ahead of the player the arrow floats, toward the goal
	ArrowHeight = 2.5, -- studs above the root part
	ArrowBounceStuds = 1.2, -- how far it bounces toward the goal
	ArrowBouncesPerSecond = 1.6,
	ArrowShaftLength = 2.6,
	ArrowShaftRadius = 0.35,
	ArrowHeadLength = 2,
	ArrowHeadRadius = 1.1,
	ArrowOutline = 0.18, -- ink outline thickness, studs
	ShoveNearStuds = 10, -- a bit beyond the shove's 7-stud range, so the prompt comes just before it can hit
	ShoveAfterSeconds = 4, -- one cue at a time: the shove prompt waits for the goal arrow to go
	NearCheckSeconds = 0.25, -- how often the client looks for a near player (the player list, not the world)
	ShovePromptSeconds = 3, -- how long the PC/gamepad key stays
	ShoveKeySize = 96, -- px
	ShoveKeyHeight = 0.7, -- the key's centre, as a share of the screen height
	ShovePulses = 3, -- rings out of the touch button
	ShovePulseSeconds = 0.6,
})

-- The CollectionService tag of the part a round's goal is on. Rounds without a place to reach (Hot Potato,
-- Rising Soup) have none and only get the shove prompt.
local GOAL_TAGS: { [string]: string } = table.freeze({
	SlipAndSlide = "SlipFinish",
})

local NONE: Cues = table.freeze({ goalArrow = false, shovePrompt = false })
local ALL: Cues = table.freeze({ goalArrow = true, shovePrompt = true })

function WordlessCues.forRound(round: unknown): Cues
	if typeof(round) ~= "number" or round ~= round or round < 1 or round > WordlessCues.CUE_ROUNDS then
		return NONE
	end
	if round ~= math.floor(round) then
		return NONE
	end
	return ALL
end

function WordlessCues.newCounter(): Counter
	return { played = 0, inRound = false }
end

-- Feed it RoundState.Phase and the player's RoundStatus whenever either changes. Returns the player's round
-- number (1, 2, ...) the moment a round they play in starts, else nil.
function WordlessCues.observe(counter: Counter, phase: unknown, status: unknown): number?
	if phase ~= "Playing" then
		if typeof(phase) == "string" then
			counter.inRound = false
		end
		return nil
	end
	if counter.inRound or status ~= "Alive" then
		return nil
	end
	counter.inRound = true
	counter.played += 1
	return counter.played
end

function WordlessCues.goalTag(roundId: unknown): string?
	if typeof(roundId) ~= "string" then
		return nil
	end
	return GOAL_TAGS[roundId]
end

-- Once per round, only in cue rounds, never after the player has shoved by themselves, and only with another
-- round player within ShoveNearStuds.
function WordlessCues.shouldPromptShove(
	cues: Cues,
	shownThisRound: boolean,
	hasShoved: boolean,
	nearestStuds: number?
): boolean
	if not cues.shovePrompt or shownThisRound or hasShoved then
		return false
	end
	return nearestStuds ~= nil and nearestStuds == nearestStuds and nearestStuds <= WordlessCues.Tuning.ShoveNearStuds
end

return WordlessCues
