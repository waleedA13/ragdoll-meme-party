--!strict
-- Ragdoll Bowling on the client (#68), the pure parts: the wave counter's countdown, how big a strike looks,
-- and the strike camera's weight over time (blend in, hold, hand back). No services, no clock: the
-- controller (BowlingController) passes the server time and what replicated. Tuning: BowlingFxConfig.
-- Strike camera rules:
--   - It's an overlay on the player's own camera with a weight from 0 (their camera) to 1 (the shot).
--   - A strike blends in, holds HoldSeconds after the last strike, and hands back over HandBackSeconds.
--   - Strikes close together extend the hold, never past MaxSeconds from the first; a strike during the
--     hand-back blends back in from where the weight is, with no jump.
--   - release() hands back within QuickHandBackSeconds from wherever it is, never slower than already planned.
--   - A player still in danger (in the round, on their feet, balls rolling) keeps control: no camera move,
--     only a short FOV kick. Reduce Motion moves nothing.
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
	firstAt: number, -- the first strike of this chain, for MaxSeconds
	t0: number, -- when the blend in started (moved back on a re-trigger so the weight carries on)
	releaseAt: number, -- when the hand-back starts
	outSeconds: number, -- how long the hand-back takes
}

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

local function easeIn(u: number): number
	local c = math.clamp(u, 0, 1)
	return 1 - (1 - c) * (1 - c)
end

-- The blend-in progress that gives weight `w` (inverse of easeIn).
local function progressFor(w: number): number
	return 1 - math.sqrt(1 - math.clamp(w, 0, 1))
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
	return { active = false, firstAt = 0, t0 = 0, releaseAt = 0, outSeconds = 0 }
end

function BowlingView.active(shot: Shot, now: number): boolean
	return shot.active and now < shot.releaseAt + shot.outSeconds
end

function BowlingView.weight(shot: Shot, tuning: ShotTuning, now: number): number
	if not BowlingView.active(shot, now) then
		return 0
	end
	if now < shot.releaseAt then
		return easeIn((now - shot.t0) / tuning.BlendInSeconds)
	end
	local atRelease = easeIn((shot.releaseAt - shot.t0) / tuning.BlendInSeconds)
	return atRelease * (1 - smoothstep((now - shot.releaseAt) / shot.outSeconds))
end

-- A strike at `now`: starts the shot, extends its hold, or blends back in from a hand-back.
function BowlingView.trigger(shot: Shot, tuning: ShotTuning, now: number)
	if not BowlingView.active(shot, now) then
		shot.active = true
		shot.firstAt = now
		shot.t0 = now
		shot.releaseAt = now + tuning.HoldSeconds
		shot.outSeconds = tuning.HandBackSeconds
	elseif now < shot.releaseAt then
		shot.releaseAt = math.min(math.max(shot.releaseAt, now + tuning.HoldSeconds), shot.firstAt + tuning.MaxSeconds)
		shot.outSeconds = tuning.HandBackSeconds
	else
		local w = BowlingView.weight(shot, tuning, now)
		shot.firstAt = now
		shot.t0 = now - progressFor(w) * tuning.BlendInSeconds
		shot.releaseAt = now + tuning.HoldSeconds
		shot.outSeconds = tuning.HandBackSeconds
	end
end

-- Hand back within QuickHandBackSeconds, from the current weight. Never slows a hand-back already closer to done.
function BowlingView.release(shot: Shot, tuning: ShotTuning, now: number)
	if not BowlingView.active(shot, now) then
		return
	end
	local quick = tuning.QuickHandBackSeconds
	if shot.releaseAt + shot.outSeconds - now <= quick then
		return
	end
	local w = BowlingView.weight(shot, tuning, now)
	shot.t0 = now - progressFor(w) * tuning.BlendInSeconds
	shot.releaseAt = now
	shot.outSeconds = quick
end

function BowlingView.reset(shot: Shot)
	shot.active = false
end

-- Round start: a camera `distance` studs behind the player (on the player end's side) and `height` up, looking up
-- the lane toward the ball end, so the first ball is in view. `roll` is the balls' direction; its height is ignored.
function BowlingView.laneFacing(root: Vector3, roll: Vector3, distance: number, height: number): CFrame
	local flat = Vector3.new(roll.X, 0, roll.Z)
	local dir = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, 1)
	local eye = root + dir * distance + Vector3.yAxis * height
	return CFrame.lookAt(eye, root - dir * distance * 3 + Vector3.yAxis * height * 0.5)
end

-- The strike shot at `progress` (0..1 through it): ahead of the ball and above it, orbiting toward straight
-- ahead while pushing in, looking at the ball.
function BowlingView.shotFrame(target: Vector3, roll: Vector3, progress: number, tuning: ShotTuning): CFrame
	local flat = Vector3.new(roll.X, 0, roll.Z)
	local dir = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.zAxis
	local e = smoothstep(progress)
	local angle = math.rad(tuning.OrbitStartDegrees + (tuning.OrbitEndDegrees - tuning.OrbitStartDegrees) * e)
	local distance = tuning.FarStuds + (tuning.NearStuds - tuning.FarStuds) * e
	local offset = CFrame.Angles(0, angle, 0):VectorToWorldSpace(dir) * distance
	return CFrame.lookAt(target + offset + Vector3.new(0, tuning.HeightStuds, 0), target)
end

-- Degrees to add to the player's field of view: narrower with the shot's weight (Full only) and a short kick
-- on each strike (Full and Punch). Nothing under Reduce Motion.
function BowlingView.fovOffset(
	shot: Shot,
	tuning: ShotTuning,
	now: number,
	mode: Mode,
	kickFov: number,
	kickAt: number?,
	kickSeconds: number
): number
	if mode == "None" then
		return 0
	end
	local kick = 0
	if kickAt and now >= kickAt and now - kickAt < kickSeconds then
		local left = 1 - (now - kickAt) / kickSeconds
		kick = kickFov * left * left
	end
	local push = if mode == "Full" then tuning.FovPushIn * BowlingView.weight(shot, tuning, now) else 0
	local total = push + kick
	return if total == 0 then 0 else -total
end

return BowlingView
