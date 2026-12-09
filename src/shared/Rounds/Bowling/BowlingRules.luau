--!strict
-- Ragdoll Bowling's rules. Pure: no services, no yields, no clock. The server round (BowlingRound) feeds it the
-- time, the lane's size and where balls and players are, and moves the balls to match.
--   WaveCount waves. Wave n starts FirstWaveSeconds + (n - 1) * WaveEverySeconds into the round and lasts
--   WaveSeconds; its balls are released BallGapSeconds apart from its start. Each wave has BallsPerWave more balls
--   (never more than MaxActiveBalls) and SpeedPerWave more speed than the one before. Waves from CurveFromWave on
--   curve: a ball's sideways speed grows by CurveAcceleration per second of rolling, up to MaxCurveSpeed.
--   A ball hits each player once. A strike is the hit that brings one ball to StrikeMinHits players.
--   A root is off the lane past EdgeMargin from its sides or ends, or more than FallDepth below its top.
--   Scoring: PointsPerWave for every wave a player outlasted (it ended before they went out). Players still in
--   at the end are credited with every wave that started. Places are reverse order of going out (shared
--   Round/Placements); players who left get no place and 0 points.
-- Spec: tests/unit/shared/Rounds/Bowling/BowlingRules.spec.luau

local Placements = require(script.Parent.Parent.Parent.Round.Placements)

export type Config = {
	WaveCount: number,
	FirstWaveSeconds: number,
	WaveEverySeconds: number,
	WaveSeconds: number,
	FirstWaveBalls: number,
	BallsPerWave: number,
	BallGapSeconds: number,
	FirstWaveSpeed: number,
	SpeedPerWave: number,
	CurveFromWave: number,
	CurveAcceleration: number,
	MaxCurveSpeed: number,
	MaxActiveBalls: number,
	HitMargin: number,
	StrikeMinHits: number,
	HitHorizontal: number,
	HitLift: number,
	EdgeMargin: number,
	FallDepth: number,
	PointsPerWave: number,
}

export type Wave = {
	number: number,
	startsAt: number, -- seconds into the round
	endsAt: number,
	balls: number,
	speed: number, -- studs/s down the lane
	curves: boolean,
}

-- One rolling ball's hits. `hit` holds every player it has hit, so nobody is hit twice by it.
export type Ball<P> = {
	hit: { [P]: boolean },
	hits: number,
	struck: boolean,
}

-- A player who went out at `at` seconds into the round.
export type Out<P> = Placements.Out<P>

local BowlingRules = {}

-- The latest wave started `elapsed` seconds into the round (0 before the first).
function BowlingRules.waveAt(config: Config, elapsed: number): number
	if elapsed < config.FirstWaveSeconds then
		return 0
	end
	local started = (elapsed - config.FirstWaveSeconds) // config.WaveEverySeconds + 1
	return math.min(started, config.WaveCount)
end

function BowlingRules.wave(config: Config, n: number): Wave
	local startsAt = config.FirstWaveSeconds + (n - 1) * config.WaveEverySeconds
	return {
		number = n,
		startsAt = startsAt,
		endsAt = startsAt + config.WaveSeconds,
		balls = math.min(config.FirstWaveBalls + (n - 1) * config.BallsPerWave, config.MaxActiveBalls),
		speed = config.FirstWaveSpeed + (n - 1) * config.SpeedPerWave,
		curves = n >= config.CurveFromWave,
	}
end

-- Seconds into the round that ball `i` of wave `n` is released.
function BowlingRules.releaseAt(config: Config, n: number, i: number): number
	return BowlingRules.wave(config, n).startsAt + (i - 1) * config.BallGapSeconds
end

-- Which way a curving ball turns: toward the lane's centre line from an off-centre spawn, so it stays on the lane;
-- from a spawn within `tolerance` studs of the centre, either way, by `roll` (0 to 1).
function BowlingRules.curveSignFor(offsetX: number, roll: number, tolerance: number?): number
	if math.abs(offsetX) < (tolerance or 1) then
		return if roll < 0.5 then -1 else 1
	end
	return if offsetX > 0 then -1 else 1
end

-- A ball's speed down the lane and sideways, `rolling` seconds after its release. `curveSign` is 1 or -1.
function BowlingRules.ballVelocity(config: Config, wave: Wave, rolling: number, curveSign: number): (number, number)
	local side = 0
	if wave.curves then
		side = curveSign * math.min(math.max(rolling, 0) * config.CurveAcceleration, config.MaxCurveSpeed)
	end
	return wave.speed, side
end

-- `offset` is the root's (or ball's) position in the lane's own space; `size` is the lane's size.
function BowlingRules.isOffLane(config: Config, offset: Vector3, size: Vector3): boolean
	local half = size / 2
	return math.abs(offset.X) > half.X + config.EdgeMargin
		or math.abs(offset.Z) > half.Z + config.EdgeMargin
		or offset.Y < half.Y - config.FallDepth
end

function BowlingRules.newBall<P>(): Ball<P>
	return { hit = {}, hits = 0, struck = false }
end

-- The players in `touching` this ball hasn't hit yet.
function BowlingRules.unhit<P>(ball: Ball<P>, touching: { P }): { P }
	local list = {}
	for _, player in touching do
		if not ball.hit[player] then
			table.insert(list, player)
		end
	end
	return list
end

-- Records a landed hit. True when this hit makes it a strike (once per ball).
function BowlingRules.recordHit<P>(config: Config, ball: Ball<P>, player: P): boolean
	if ball.hit[player] then
		return false
	end
	ball.hit[player] = true
	ball.hits += 1
	if not ball.struck and ball.hits >= config.StrikeMinHits then
		ball.struck = true
		return true
	end
	return false
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- The launch for a player hit: up HitLift, and HitHorizontal along the ball's roll, turned toward the side of
-- the ball the player stood on.
function BowlingRules.hitImpulse(config: Config, ballVelocity: Vector3, ballPos: Vector3, rootPos: Vector3): Vector3
	local roll = flat(ballVelocity)
	local away = flat(rootPos - ballPos)
	local dir = (if roll.Magnitude > 1e-3 then roll.Unit else Vector3.zero)
		+ (if away.Magnitude > 1e-3 then away.Unit else Vector3.zero)
	if dir.Magnitude < 1e-3 then
		dir = Vector3.zAxis
	end
	return dir.Unit * config.HitHorizontal + Vector3.new(0, config.HitLift, 0)
end

-- Waves a player outlasted: those that ended by the time they went out (`outAt`), or, for a player still in
-- (`outAt` nil), every wave started by the end (`endedAt`).
function BowlingRules.wavesSurvived(config: Config, outAt: number?, endedAt: number): number
	if outAt == nil then
		return BowlingRules.waveAt(config, endedAt)
	end
	local count = 0
	for n = 1, config.WaveCount do
		if BowlingRules.wave(config, n).endsAt <= outAt then
			count += 1
		end
	end
	return count
end

-- The round's results: finish order by place, PointsPerWave per wave survived. Players who left get 0.
function BowlingRules.results<P>(
	config: Config,
	everyone: { P },
	outs: { Out<P> },
	left: { [P]: boolean },
	endedAt: number
): Placements.Results<P>
	local places = Placements.fromOuts(everyone, outs, left)
	local results = Placements.toResults(everyone, places)
	local outAt: { [P]: number } = {}
	for _, out in outs do
		outAt[out.player] = out.at
	end
	for _, player in everyone do
		results.points[player] = if left[player]
			then 0
			else BowlingRules.wavesSurvived(config, outAt[player], endedAt) * config.PointsPerWave
	end
	return results
end

return BowlingRules
