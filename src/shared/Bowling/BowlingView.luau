--!strict
-- Ragdoll Bowling on the client (#68), the pure parts: the wave counter's countdown, how big a strike looks,
-- the strike camera (weight, progress, aim and frame), and checks on what replicated. No services, no clock:
-- the controller (BowlingController) passes the time and what replicated. Tuning: BowlingFxConfig.
-- Strike camera rules:
--   - It's an overlay on the player's own camera with a weight from 0 (their camera) to 1 (the shot), stepped
--     once a frame (`step`), so nothing in it can jump: the weight eases, the aim eases toward a new strike
--     position at AimSpeed, and the shot's progress (the dolly and the orbit) only moves forward, over a span
--     fixed at MaxSeconds + HandBackSeconds.
--   - The shot frames the strike position from the side (so the launched players cross the screen), looking a
--     little past it along the roll, and never goes past the lane's far end.
--   - A strike blends in and holds HoldSeconds; strikes close together extend the hold, never past MaxSeconds
--     from the chain's first; a strike during the hand-back blends back in from where the weight is.
--   - Limits: a strike less than MinGapSeconds after the last one handled is dropped, and after a chain that
--     reached MaxSeconds no new shot starts for CooldownSeconds (a stream of strikes can't hold the camera).
--   - release() hands back from wherever it is, never slower than already planned.
--   - A player still in danger (in the round, on their feet, balls rolling) keeps control: only a short FOV
--     kick. Reduce Motion moves nothing (the controller resets the shot at once).
-- Spec: tests/unit/shared/Bowling/BowlingView.spec.luau

local Config = require(script.Parent.Parent.Config)
local BowlingRules = require(script.Parent.Parent.Rounds.Bowling.BowlingRules)

-- The shapes of BowlingFxConfig.Shot and .Strike (strict types want every field).
export type ShotTuning = {
	BlendInSeconds: number,
	HoldSeconds: number,
	HandBackSeconds: number,
	QuickHandBackSeconds: number,
	MaxSeconds: number,
	FarStuds: number,
	NearStuds: number,
	HeightStuds: number,
	OrbitStartDegrees: number,
	OrbitEndDegrees: number,
	FovPushIn: number,
	TrackRadius: number,
	MinGapSeconds: number,
	CooldownSeconds: number,
	AimSpeed: number,
	LookAheadStuds: number,
	EndMarginStuds: number,
	KickAttackSeconds: number,
}
export type StrikeTuning = {
	MaxCount: number,
	BannerSeconds: number,
	KickSeconds: number,
	ShakeSeconds: number,
	BaseScale: number,
	ScalePerHit: number,
	BurstBase: number,
	BurstPerHit: number,
	KickFov: number,
	KickFovPerHit: number,
	ShakeBase: number,
	ShakePerHit: number,
	MegaFrom: number,
}
export type Mode = "Full" | "Punch" | "None"
export type PipState = "Done" | "Live" | "Todo"

export type Shot = {
	active: boolean,
	u: number, -- blend 0..1; the weight is its smoothstep
	releasing: boolean,
	outSeconds: number, -- how long a full hand-back takes at the current rate
	holdUntil: number, -- when the hand-back starts by itself
	chainStart: number, -- the chain's first strike, for MaxSeconds
	capped: boolean, -- the hand-back started because the chain reached MaxSeconds
	progress: number, -- 0..1 through the shot's dolly and orbit; only moves forward
	target: Vector3, -- the latest strike position
	aim: Vector3, -- where the shot looks, easing toward target
	lastStrikeAt: number, -- for MinGapSeconds
	cooldownUntil: number, -- no new chain before this
}

-- The lane, for keeping the shot inside its far end: its centre and half its length along the roll.
export type LaneBounds = { center: Vector3, halfLength: number }

export type Beat = { pop: number, color: number } -- color: 0 none, 1 yellow, 2 orange, 3 red-orange

export type Cue = {
	wave: number,
	nextWave: number?,
	nextIn: number?, -- seconds to the next wave, nil without a round start or after the last wave
	warning: boolean,
	dots: number, -- countdown dots left (whole seconds, rounded up) while warning
}

export type Tier = {
	pins: number,
	scale: number,
	burstScale: number,
	kickFov: number,
	shake: number,
	mega: boolean,
}

local BowlingView = {}

local function finite(x: any): boolean
	return typeof(x) == "number" and x == x and math.abs(x) ~= math.huge
end

local function smoothstep(u: number): number
	local c = math.clamp(u, 0, 1)
	return c * c * (3 - 2 * c)
end

-- Seconds into the round that it started: the Playing phase's end minus the round's length.
function BowlingView.roundStart(phaseEndsAt: any, durationSeconds: number): number?
	if not finite(phaseEndsAt) then
		return nil
	end
	return phaseEndsAt - durationSeconds
end

-- `nextWaveAt` is the server's RoundState.BowlingNextWaveAt; when it's a finite number it wins over the round clock.
function BowlingView.waveCue(
	config: BowlingRules.Config,
	startedAt: number?,
	now: number,
	wave: any,
	warnSeconds: number,
	nextWaveAt: any
): Cue
	local n = if finite(wave) then math.clamp(math.floor(wave), 0, config.WaveCount) else 0
	local nextWave = if n < config.WaveCount then n + 1 else nil
	if nextWave == nil or (startedAt == nil and not finite(nextWaveAt)) then
		return { wave = n, nextWave = nextWave, nextIn = nil, warning = false, dots = 0 }
	end
	local nextIn: number = if finite(nextWaveAt)
		then (nextWaveAt :: number) - now
		else (startedAt :: number) + BowlingRules.wave(config, nextWave).startsAt - now
	local warning = nextIn > 0 and nextIn <= warnSeconds
	local dots = if warning then math.clamp(math.ceil(nextIn), 1, math.ceil(warnSeconds)) else 0
	return { wave = n, nextWave = nextWave, nextIn = nextIn, warning = warning, dots = dots }
end

function BowlingView.pipStates(count: number, wave: number): { PipState }
	local states: { PipState } = {}
	for i = 1, count do
		table.insert(states, if i < wave then "Done" elseif i == wave then "Live" else "Todo")
	end
	return states
end

-- The local player's knockout cue from Player.RoundStatusReason: "LaneOut" gets the lane cue; nil, "Out", "Reset"
-- and any unknown word get the generic one (the ELIMINATED banner alone). The raw string is never shown.
export type OutCue = "LaneOut" | "Generic"
function BowlingView.outCue(reason: any): OutCue
	return if reason == "LaneOut" then "LaneOut" else "Generic"
end

-- A ball's replicated Hits attribute (players it has knocked so far) as a whole number; anything else is 0.
function BowlingView.ballHits(value: any): number
	return if finite(value) and value > 0 then math.floor(value) else 0
end

-- A new wave started while this client was watching (not on join, not wave 0, not the round stopping).
function BowlingView.wavePop(previous: number?, current: number?): boolean
	return previous ~= nil and current ~= nil and current > 0 and current > previous
end

-- Top of the wave counter in px: under RoundHudController's pill (8 px down, 13 % of the height,
-- clamped to 64..110 px), plus a gap.
function BowlingView.counterTop(screenHeight: number, gap: number): number
	return 8 + math.clamp(math.floor(screenHeight * 0.13 + 0.5), 64, 110) + gap
end

function BowlingView.strikeTier(fx: { Strike: StrikeTuning }, count: any): Tier
	local min = Config.Bowling.StrikeMinHits
	local s = fx.Strike
	local pins = if finite(count) then math.clamp(math.floor(count), min, s.MaxCount) else min
	local extra = pins - min
	return {
		pins = pins,
		scale = s.BaseScale + extra * s.ScalePerHit,
		burstScale = s.BurstBase + extra * s.BurstPerHit,
		kickFov = s.KickFov + extra * s.KickFovPerHit,
		shake = s.ShakeBase + extra * s.ShakePerHit,
		mega = pins >= s.MegaFrom,
	}
end

-- Index of the point closest to `at`, if it is within `radius`.
function BowlingView.nearest(points: { Vector3 }, at: Vector3, radius: number): number?
	local best, bestDistance = nil, radius
	for i, point in points do
		local distance = (point - at).Magnitude
		if distance <= bestDistance then
			best, bestDistance = i, distance
		end
	end
	return best
end

function BowlingView.inDanger(status: any, ragdolled: any, ballsRolling: number): boolean
	return status == "Alive" and ragdolled ~= true and ballsRolling > 0
end

function BowlingView.shotMode(reducedMotion: boolean, inDanger: boolean): Mode
	if reducedMotion then
		return "None"
	end
	return if inDanger then "Punch" else "Full"
end

function BowlingView.newShot(): Shot
	return {
		active = false,
		u = 0,
		releasing = false,
		outSeconds = 1,
		holdUntil = 0,
		chainStart = 0,
		capped = false,
		progress = 0,
		target = Vector3.zero,
		aim = Vector3.zero,
		lastStrikeAt = -math.huge,
		cooldownUntil = -math.huge,
	}
end

function BowlingView.weight(shot: Shot): number
	return if shot.active then smoothstep(shot.u) else 0
end

-- Whether to handle a strike at `now` at all: not within MinGapSeconds of the last one handled.
function BowlingView.acceptStrike(shot: Shot, tuning: ShotTuning, now: number): boolean
	if now - shot.lastStrikeAt < tuning.MinGapSeconds then
		return false
	end
	shot.lastStrikeAt = now
	return true
end

-- A strike at `now`, at `target`: starts a shot, or extends the hold (capped at MaxSeconds from the chain's
-- first strike) and moves the aim's goal. False when no shot may start (cooling down after a capped chain).
function BowlingView.trigger(shot: Shot, tuning: ShotTuning, now: number, target: Vector3): boolean
	if not shot.active then
		if now < shot.cooldownUntil then
			return false
		end
		shot.active = true
		shot.u = 0
		shot.releasing = false
		shot.capped = false
		shot.chainStart = now
		shot.progress = 0
		shot.target = target
		shot.aim = target
		shot.holdUntil = now + tuning.BlendInSeconds + tuning.HoldSeconds
		return true
	end
	shot.target = target
	local hold = math.min(now + tuning.BlendInSeconds + tuning.HoldSeconds, shot.chainStart + tuning.MaxSeconds)
	if hold > now then
		shot.holdUntil = math.max(shot.holdUntil, hold)
		shot.releasing = false
	end
	return true
end

-- Hand back from the current weight: in QuickHandBackSeconds when `quick` (danger again, round over), else
-- HandBackSeconds. Never slower than a hand-back already under way.
function BowlingView.release(shot: Shot, tuning: ShotTuning, quick: boolean)
	if not shot.active then
		return
	end
	local out = if quick then tuning.QuickHandBackSeconds else tuning.HandBackSeconds
	if shot.releasing then
		shot.outSeconds = math.min(shot.outSeconds, out)
	else
		shot.releasing = true
		shot.outSeconds = out
	end
end

-- One frame: hold or hand back, move the weight, the progress and the aim. Ends the shot at weight 0.
function BowlingView.step(shot: Shot, tuning: ShotTuning, now: number, dt: number)
	if not shot.active or not (dt > 0) then
		return
	end
	if not shot.releasing and now >= shot.holdUntil then
		shot.releasing = true
		shot.outSeconds = tuning.HandBackSeconds
		shot.capped = shot.holdUntil >= shot.chainStart + tuning.MaxSeconds - 1e-6
	end
	if shot.releasing then
		shot.u = math.max(0, shot.u - dt / shot.outSeconds)
	else
		shot.u = math.min(1, shot.u + dt / tuning.BlendInSeconds)
	end
	shot.progress = math.min(1, shot.progress + dt / (tuning.MaxSeconds + tuning.HandBackSeconds))
	local toTarget = shot.target - shot.aim
	local most = tuning.AimSpeed * dt
	shot.aim = if toTarget.Magnitude <= most then shot.target else shot.aim + toTarget.Unit * most
	if shot.releasing and shot.u <= 0 then
		shot.active = false
		if shot.capped then
			shot.cooldownUntil = now + tuning.CooldownSeconds
		end
	end
end

-- Ends the shot at once (Reduce Motion, controller stop, character removed). Limits are kept.
function BowlingView.reset(shot: Shot)
	shot.active = false
	shot.u = 0
	shot.releasing = false
end

-- The strike shot at `progress` (0..1 through it): from the side of the strike, orbiting from
-- OrbitStartDegrees to OrbitEndDegrees off the roll while pushing in, looking LookAheadStuds past `aim` along
-- the roll, and kept EndMarginStuds inside the lane's far end when `lane` is known.
function BowlingView.shotFrame(
	aim: Vector3,
	roll: Vector3,
	progress: number,
	tuning: ShotTuning,
	lane: LaneBounds?
): CFrame
	local flat = Vector3.new(roll.X, 0, roll.Z)
	local dir = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.zAxis
	local e = smoothstep(progress)
	local angle = math.rad(tuning.OrbitStartDegrees + (tuning.OrbitEndDegrees - tuning.OrbitStartDegrees) * e)
	local distance = tuning.FarStuds + (tuning.NearStuds - tuning.FarStuds) * e
	local offset = CFrame.Angles(0, angle, 0):VectorToWorldSpace(dir) * distance
	local position = aim + offset + Vector3.new(0, tuning.HeightStuds, 0)
	if lane then
		local along = (position - lane.center):Dot(dir)
		local limit = lane.halfLength - tuning.EndMarginStuds
		if along > limit then
			position -= dir * (along - limit)
		end
	end
	return CFrame.lookAt(position, aim + dir * tuning.LookAheadStuds)
end

-- Degrees to add to the player's field of view: narrower with the shot's weight (which eases in every mode)
-- and a short kick on each strike that ramps in over KickAttackSeconds and decays by KickSeconds.
function BowlingView.fovOffset(
	shot: Shot,
	tuning: ShotTuning,
	now: number,
	kickFov: number,
	kickAt: number?,
	kickSeconds: number
): number
	local kick = 0
	if kickAt and now >= kickAt and now - kickAt < kickSeconds then
		local t = now - kickAt
		local attack = math.min(tuning.KickAttackSeconds, kickSeconds)
		if t < attack then
			kick = kickFov * t / attack
		else
			local left = 1 - (t - attack) / (kickSeconds - attack)
			kick = kickFov * left * left
		end
	end
	local total = tuning.FovPushIn * BowlingView.weight(shot) + kick
	return if total == 0 then 0 else -total
end

-- RoundState.BowlingWave as a whole wave from 0 (before the first) to the wave count; anything else is nil.
function BowlingView.waveNumber(value: any): number?
	if not finite(value) or value ~= math.floor(value) or value < 0 or value > Config.Bowling.WaveCount then
		return nil
	end
	return value
end

-- Whether a strike position is on or around the lane (within `margin` studs of its box).
function BowlingView.nearLane(position: Vector3, laneCFrame: CFrame, laneSize: Vector3, margin: number): boolean
	local p = laneCFrame:PointToObjectSpace(position)
	return math.abs(p.X) <= laneSize.X / 2 + margin
		and math.abs(p.Y) <= laneSize.Y / 2 + margin
		and math.abs(p.Z) <= laneSize.Z / 2 + margin
end

-- Which way the balls roll, flat: from the ball end toward the pin end (the server's own rule), or `fallback`.
function BowlingView.laneDirection(ballEnd: Vector3?, pinEnd: Vector3?, fallback: Vector3): Vector3
	if ballEnd and pinEnd then
		local flat = Vector3.new(pinEnd.X - ballEnd.X, 0, pinEnd.Z - ballEnd.Z)
		if flat.Magnitude > 1 then
			return flat.Unit
		end
	end
	return fallback
end

-- Whether the local character's ragdoll (at `ragdollAt`) and a ball's Hits rising (at `hitAt`) are one hit.
function BowlingView.hitPair(ragdollAt: number?, hitAt: number?, window: number): boolean
	return ragdollAt ~= nil and hitAt ~= nil and math.abs(ragdollAt - hitAt) <= window
end

-- The countdown's beat for `dots` seconds left: a bigger pop and a hotter colour each second.
function BowlingView.countdownBeat(dots: number): Beat
	if dots >= 3 then
		return { pop = 1.2, color = 1 }
	elseif dots == 2 then
		return { pop = 1.35, color = 2 }
	elseif dots == 1 then
		return { pop = 1.5, color = 3 }
	end
	return { pop = 1, color = 0 }
end

-- Which way a curving ball goes on screen: 1 right, -1 left, 0 straight. `sign` is the ball's CurveSign (1
-- curves toward the lane's own RightVector), `cameraRight` the camera's RightVector.
function BowlingView.curveScreenSign(sign: any, laneRight: Vector3, cameraRight: Vector3): number
	if not finite(sign) or sign == 0 then
		return 0
	end
	local d = (laneRight * sign):Dot(Vector3.new(cameraRight.X, 0, cameraRight.Z))
	return if d > 0 then 1 elseif d < 0 then -1 else 0
end

-- A ball's second hit, when that's still short of a strike: a small "x2" moment for small rounds.
function BowlingView.doubleHit(hits: number): boolean
	return Config.Bowling.StrikeMinHits > 2 and hits == 2
end

return BowlingView
