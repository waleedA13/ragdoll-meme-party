--!strict
-- Wordless round cues (#101), the pure part: which cues a player gets in their Nth round this session, how the
-- client counts those rounds from replicated state, where the goal marker sits, and when the shove prompt shows.
-- Rounds 1 to CUE_ROUNDS get every cue; after that none, so the cues are gone before they get annoying
-- (persona TTV_ragdollgremlin) and a non-reader still gets a few rounds of help (persona Zoey).
-- A round counts once its Playing phase is on with the player's RoundStatus "Alive" (both set by the server),
-- so a round only watched as a late joiner doesn't count. A rejoin is a new session and starts over.
-- The client side is src/client/controllers/WordlessCueController.luau.

local Config = require(script.Parent.Parent.Config)

local WordlessCues = {}

export type Cues = {
	goalArrow: boolean, -- round start: a bouncing chevron over the goal, and the goal glows
	shovePrompt: boolean, -- first time someone is in reach: pulse the touch button or show the key
}

export type Counter = {
	played: number,
	inRound: boolean, -- this Playing phase has been counted already
}

export type MarkerPose = {
	scale: number, -- 0 to about 1.1 while it pops in, then 1
	offset: number, -- px, 0 at rest, negative is up the screen
	transparency: number, -- 0 to 1 over the fade
	done: boolean,
}

export type PromptKind = "Rings" | "Key" | "Gamepad"

WordlessCues.CUE_ROUNDS = 3

WordlessCues.Tuning = table.freeze({
	-- Goal marker: a screen-space chevron over the goal (a ScreenGui frame placed at the goal's screen point),
	-- readable from the course camera, which looks straight down the course at the goal, and still there when
	-- the far goal isn't drawn. Off screen it waits at the screen edge, turned toward the goal.
	MarkerSeconds = 4, -- how long the marker and the goal glow stay
	MarkerSize = 110, -- px
	MarkerLift = 4, -- studs above the goal's top
	MarkerEdgePx = 70, -- off screen, it keeps this far inside the screen edge
	MarkerBouncePx = 18,
	MarkerBouncesPerSecond = 1.6,
	MarkerPopSeconds = 0.3, -- pop in with an overshoot
	MarkerFadeSeconds = 0.4, -- fade over the last moments
	GoalRetrySeconds = 0.25, -- with streaming the far goal may arrive late; look again this often
	GlowFill = 0.35, -- goal Highlight fill transparency, pulsing to GlowFillFaint
	GlowFillFaint = 0.75,
	GlowPulseSeconds = 0.45,
	-- Shove prompt
	ShoveReachStuds = Config.Shove.Range + 1, -- just past the shove's reach, inside its cone, so a press hits
	NearCheckSeconds = 0.25, -- how often the client looks for a player in reach (the player list, not the world)
	ShovePromptSeconds = 3, -- how long the prompt lasts on every device
	ShoveKeySize = 96, -- px
	ShoveKeyHeight = 0.7, -- the key's centre, as a share of the screen height
	ShoveKeyInSeconds = 0.3, -- pops in with an overshoot
	ShoveKeyTapSeconds = 0.35, -- the key presses itself down and up this often
	ShoveKeyOutSeconds = 0.15,
	ShovePulseSeconds = 0.6, -- one ring's life
	ShovePulseEvery = 0.48, -- a new ring this often
	RingGrowth = 1.7, -- a ring grows to this times the button
	RingStillScale = 1.25, -- reduced motion: one ring that doesn't move
	RingInk = 9, -- px, ink stroke under the white
	RingWhite = 5, -- px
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

-- The tagged part that is inside the round's own arena. While the arena or the goal hasn't streamed in yet,
-- nil (the caller looks again), never a tagged part from somewhere else.
function WordlessCues.pickGoal(tagged: { Instance }, arena: Instance?): BasePart?
	if arena == nil then
		return nil
	end
	for _, item in tagged do
		if item:IsA("BasePart") and item:IsDescendantOf(arena) then
			return item
		end
	end
	return nil
end

local function easeOutBack(x: number): number
	if x <= 0 then
		return 0
	elseif x >= 1 then
		return 1
	end
	local c1 = 1.70158
	return 1 + (c1 + 1) * (x - 1) ^ 3 + c1 * (x - 1) ^ 2
end

-- The goal marker t seconds after it showed.
function WordlessCues.markerPose(t: number, reducedMotion: boolean): MarkerPose
	local T = WordlessCues.Tuning
	local fadeFrom = T.MarkerSeconds - T.MarkerFadeSeconds
	return {
		scale = if reducedMotion then 1 else easeOutBack(t / T.MarkerPopSeconds),
		offset = if reducedMotion
			then 0
			else -T.MarkerBouncePx * math.abs(math.sin(math.pi * T.MarkerBouncesPerSecond * t)),
		transparency = math.clamp((t - fadeFrom) / T.MarkerFadeSeconds, 0, 1),
		done = t >= T.MarkerSeconds,
	}
end

-- Where the marker goes for the goal's viewport point (x, y in px, z = depth; behind the camera z <= 0) on a
-- screen of `size`: on the point when it is on screen, pointing down (rotation 0); otherwise on a box
-- MarkerEdgePx inside the screen edge, in the goal's direction from the middle, turned to point that way.
-- Returns the place, the rotation in degrees and whether the goal is on screen.
function WordlessCues.markerPlace(point: Vector3, size: Vector2): (Vector2, number, boolean)
	local edge = WordlessCues.Tuning.MarkerEdgePx
	local at = Vector2.new(point.X, point.Y)
	if point.Z > 0 and at.X >= edge and at.X <= size.X - edge and at.Y >= edge and at.Y <= size.Y - edge then
		return at, 0, true
	end
	local center = size / 2
	local direction = at - center
	if point.Z <= 0 then
		direction = -direction -- a point behind the camera projects mirrored
	end
	if not (direction.Magnitude > 1e-6) then
		direction = Vector2.new(0, 1) -- straight behind (or junk): point down, "turn around"
	end
	local half = center - Vector2.new(edge, edge)
	local fitX = if direction.X ~= 0 then half.X / math.abs(direction.X) else math.huge
	local fitY = if direction.Y ~= 0 then half.Y / math.abs(direction.Y) else math.huge
	local placed = center + direction * math.min(fitX, fitY)
	return placed, math.deg(math.atan2(direction.Y, direction.X)) - 90, false
end

-- Every cue of a round ends when Playing ends or the player is no longer in the round (knocked out).
function WordlessCues.cueEnds(phase: unknown, status: unknown): boolean
	return phase ~= "Playing" or status ~= "Alive"
end

-- Someone stands where a shove right now would hit them: within ShoveReachStuds and inside the shove's cone,
-- measured on flat ground like ShoveRules.pickTarget.
function WordlessCues.inShoveReach(origin: Vector3, look: Vector3, others: { Vector3 }): boolean
	local facing = Vector3.new(look.X, 0, look.Z)
	if facing.Magnitude < 1e-6 then
		return false
	end
	facing = facing.Unit
	local minDot = math.cos(math.rad(Config.Shove.ConeHalfAngle))
	for _, position in others do
		local offset = position - origin
		local across = Vector3.new(offset.X, 0, offset.Z)
		-- NaN fails every comparison, so a junk position never counts.
		if offset.Magnitude <= WordlessCues.Tuning.ShoveReachStuds and across.Magnitude > 1e-6 then
			if across.Unit:Dot(facing) >= minDot then
				return true
			end
		end
	end
	return false
end

-- Once per round, only in cue rounds, only while the player is in the round, never after they have landed a
-- shove, and only with someone in reach.
function WordlessCues.shouldPromptShove(
	cues: Cues,
	shownThisRound: boolean,
	hasShoved: boolean,
	status: unknown,
	inReach: boolean
): boolean
	if not cues.shovePrompt or shownThisRound or hasShoved or status ~= "Alive" then
		return false
	end
	return inReach
end

-- A ShoveFx event shows the player knows the shove only if it was theirs and it hit someone. A whiff (a stray
-- left click on PC) teaches nothing, so it doesn't stop the prompt.
function WordlessCues.isCompetentShove(shoverUserId: unknown, hit: unknown, myUserId: number): boolean
	return typeof(shoverUserId) == "number" and shoverUserId == myUserId and typeof(hit) == "Instance"
end

function WordlessCues.promptKind(preferred: Enum.PreferredInput?): PromptKind
	if preferred == Enum.PreferredInput.Touch then
		return "Rings"
	elseif preferred == Enum.PreferredInput.Gamepad then
		return "Gamepad"
	end
	return "Key"
end

-- How many rings the touch prompt sends out: enough to last ShovePromptSeconds, like the PC key. With reduced
-- motion, one ring that holds still.
function WordlessCues.ringPulses(reducedMotion: boolean): number
	if reducedMotion then
		return 1
	end
	local T = WordlessCues.Tuning
	return math.ceil(T.ShovePromptSeconds / T.ShovePulseEvery)
end

-- One cue at a time: the shove prompt waits for the goal marker, but only when there is one.
function WordlessCues.shoveDelay(markerShown: boolean): number
	return if markerShown then WordlessCues.Tuning.MarkerSeconds else 0
end

return WordlessCues
