--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BowlingRules = require(ReplicatedStorage.Shared.Rounds.Bowling.BowlingRules)
local Config = require(ReplicatedStorage.Shared.Config)
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local CONFIG: BowlingRules.Config = {
	WaveCount = 6,
	FirstWaveSeconds = 3,
	WaveEverySeconds = 9,
	WaveSeconds = 8,
	FirstWaveBalls = 1,
	BallsPerWave = 1,
	BallGapSeconds = 0.5,
	FirstWaveSpeed = 30,
	SpeedPerWave = 6,
	CurveFromWave = 5,
	CurveAcceleration = 10,
	MaxCurveSpeed = 15,
	MaxActiveBalls = 8,
	HitMargin = 1,
	StrikeMinHits = 3,
	HitHorizontal = 70,
	HitLift = 60,
	EdgeMargin = 3,
	FallDepth = 6,
	PointsPerWave = 2,
}

local LANE = Vector3.new(40, 2, 160)

describe("BowlingRules wave schedule", function()
	it("has no wave before the first one starts, then counts up to WaveCount", function()
		expect(BowlingRules.waveAt(CONFIG, 0)).toBe(0)
		expect(BowlingRules.waveAt(CONFIG, 2.9)).toBe(0)
		expect(BowlingRules.waveAt(CONFIG, 3)).toBe(1)
		expect(BowlingRules.waveAt(CONFIG, 11.9)).toBe(1)
		expect(BowlingRules.waveAt(CONFIG, 12)).toBe(2)
		expect(BowlingRules.waveAt(CONFIG, 48)).toBe(6)
		expect(BowlingRules.waveAt(CONFIG, 500)).toBe(6)
	end)

	it("makes every wave faster with more balls than the one before", function()
		for n = 2, CONFIG.WaveCount do
			local before, this = BowlingRules.wave(CONFIG, n - 1), BowlingRules.wave(CONFIG, n)
			expect(this.speed > before.speed).toBe(true)
			expect(this.balls > before.balls).toBe(true)
		end
		expect(BowlingRules.wave(CONFIG, 1).balls).toBe(1)
		expect(BowlingRules.wave(CONFIG, 1).speed).toBe(30)
		expect(BowlingRules.wave(CONFIG, 6).balls).toBe(6)
		expect(BowlingRules.wave(CONFIG, 6).speed).toBe(60)
	end)

	it("curves only the last two waves", function()
		local curves = {}
		for n = 1, CONFIG.WaveCount do
			table.insert(curves, BowlingRules.wave(CONFIG, n).curves)
		end
		expect(curves).toEqual({ false, false, false, false, true, true })
	end)

	it("never asks for more balls in a wave than MaxActiveBalls", function()
		local config = table.clone(CONFIG)
		config.MaxActiveBalls = 4
		expect(BowlingRules.wave(config, 6).balls).toBe(4)
	end)

	it("starts and ends each wave on the schedule, the last one before 60 s", function()
		local first = BowlingRules.wave(CONFIG, 1)
		expect(first.startsAt).toBe(3)
		expect(first.endsAt).toBe(11)
		local last = BowlingRules.wave(CONFIG, 6)
		expect(last.startsAt).toBe(48)
		expect(last.endsAt).toBe(56)
	end)

	it("releases a wave's balls BallGapSeconds apart from its start", function()
		expect(BowlingRules.releaseAt(CONFIG, 3, 1)).toBe(21)
		expect(BowlingRules.releaseAt(CONFIG, 3, 3)).toBe(22)
	end)
end)

describe("BowlingRules ball speed and curve", function()
	it("rolls straight at the wave's speed in a straight wave", function()
		local forward, side = BowlingRules.ballVelocity(CONFIG, BowlingRules.wave(CONFIG, 2), 1.5, 1)
		expect(forward).toBe(36)
		expect(side).toBe(0)
	end)

	it("curves sideways more the longer it rolls, up to MaxCurveSpeed, in the curve's direction", function()
		local wave5 = BowlingRules.wave(CONFIG, 5)
		local _, at0 = BowlingRules.ballVelocity(CONFIG, wave5, 0, 1)
		local _, at1 = BowlingRules.ballVelocity(CONFIG, wave5, 1, 1)
		local _, late = BowlingRules.ballVelocity(CONFIG, wave5, 10, 1)
		local _, left = BowlingRules.ballVelocity(CONFIG, wave5, 1, -1)
		expect(at0).toBe(0)
		expect(at1).toBe(10)
		expect(late).toBe(15)
		expect(left).toBe(-10)
	end)
end)

describe("BowlingRules curve direction", function()
	it("curves an off-centre ball toward the lane's centre", function()
		expect(BowlingRules.curveSignFor(14, 0.9)).toBe(-1)
		expect(BowlingRules.curveSignFor(14, 0.1)).toBe(-1)
		expect(BowlingRules.curveSignFor(-7, 0.9)).toBe(1)
	end)

	it("picks a centre ball's curve from the random roll", function()
		expect(BowlingRules.curveSignFor(0, 0.1)).toBe(-1)
		expect(BowlingRules.curveSignFor(0.5, 0.9)).toBe(1)
	end)

	it("keeps every wave 5 and 6 ball on the placeholder lane until it reaches the players (game Config)", function()
		local config: BowlingRules.Config = Config.Bowling
		local halfWidth = 20 -- the placeholder lane is 40 wide
		local distance = 127 -- its ball spawns sit 127 studs from the player spawns
		local dt = 0.01
		for _, n in { 5, 6 } do
			local wave = BowlingRules.wave(config, n)
			for _, startX in { -14, -7, 0, 7, 14 } do
				for _, roll in { 0.1, 0.9 } do
					local sign = BowlingRules.curveSignFor(startX, roll)
					local x, z, t = startX, 0, 0
					while z < distance do
						local forward, side = BowlingRules.ballVelocity(config, wave, t, sign)
						z += forward * dt
						x += side * dt
						t += dt
					end
					expect(math.abs(x) <= halfWidth).toBe(true)
				end
			end
		end
	end)
end)

describe("BowlingRules lane-out", function()
	it("keeps a root standing on the lane in", function()
		expect(BowlingRules.isOffLane(CONFIG, Vector3.new(0, 4, 0), LANE)).toBe(false)
		expect(BowlingRules.isOffLane(CONFIG, Vector3.new(19, 4, 79), LANE)).toBe(false)
	end)

	it("forgives EdgeMargin past the sides and ends, then counts the root out", function()
		expect(BowlingRules.isOffLane(CONFIG, Vector3.new(22.9, 4, 0), LANE)).toBe(false)
		expect(BowlingRules.isOffLane(CONFIG, Vector3.new(23.1, 4, 0), LANE)).toBe(true)
		expect(BowlingRules.isOffLane(CONFIG, Vector3.new(-23.1, 4, 0), LANE)).toBe(true)
		expect(BowlingRules.isOffLane(CONFIG, Vector3.new(0, 4, 83.1), LANE)).toBe(true)
		expect(BowlingRules.isOffLane(CONFIG, Vector3.new(0, 4, -83.1), LANE)).toBe(true)
	end)

	it("counts a root more than FallDepth below the lane's top as out, even inside its edges", function()
		-- The top is at Y = 1 in the lane's space.
		expect(BowlingRules.isOffLane(CONFIG, Vector3.new(0, -4.9, 0), LANE)).toBe(false)
		expect(BowlingRules.isOffLane(CONFIG, Vector3.new(0, -5.1, 0), LANE)).toBe(true)
	end)

	it("keeps a launched root high above the lane in while it's inside the edges", function()
		expect(BowlingRules.isOffLane(CONFIG, Vector3.new(10, 80, 0), LANE)).toBe(false)
	end)
end)

describe("BowlingRules hits and strikes", function()
	it("lists only the players this ball hasn't hit yet", function()
		local ball = BowlingRules.newBall()
		BowlingRules.recordHit(CONFIG, ball, "a")
		expect(BowlingRules.unhit(ball, { "a", "b", "c" })).toEqual({ "b", "c" })
	end)

	it("counts a player once per ball, however often it touches them", function()
		local ball = BowlingRules.newBall()
		BowlingRules.recordHit(CONFIG, ball, "a")
		BowlingRules.recordHit(CONFIG, ball, "a")
		expect(ball.hits).toBe(1)
	end)

	it("is a strike on the hit that reaches StrikeMinHits, and only once per ball", function()
		local ball = BowlingRules.newBall()
		expect(BowlingRules.recordHit(CONFIG, ball, "a")).toBe(false)
		expect(BowlingRules.recordHit(CONFIG, ball, "b")).toBe(false)
		expect(BowlingRules.recordHit(CONFIG, ball, "c")).toBe(true)
		expect(BowlingRules.recordHit(CONFIG, ball, "d")).toBe(false)
		expect(ball.hits).toBe(4)
		expect(ball.struck).toBe(true)
	end)

	it("keeps each ball's hits separate, so two balls hitting two players each is no strike", function()
		local one, two = BowlingRules.newBall(), BowlingRules.newBall()
		BowlingRules.recordHit(CONFIG, one, "a")
		BowlingRules.recordHit(CONFIG, one, "b")
		BowlingRules.recordHit(CONFIG, two, "c")
		expect(BowlingRules.recordHit(CONFIG, two, "a")).toBe(false)
	end)

	it("launches the player up and away along the ball's roll, pushed to the side they stood on", function()
		local impulse = BowlingRules.hitImpulse(
			CONFIG,
			Vector3.new(0, -3, 40), -- rolling toward +Z
			Vector3.new(0, 5, 0),
			Vector3.new(3, 3, 1)
		)
		expect(impulse.Y).toBe(60)
		local flat = Vector3.new(impulse.X, 0, impulse.Z)
		expect(flat.Magnitude).toBeCloseTo(70)
		expect(impulse.Z > 0).toBe(true)
		expect(impulse.X > 0).toBe(true)
	end)

	it("still launches along the roll when the root is dead centre on the ball", function()
		local impulse = BowlingRules.hitImpulse(CONFIG, Vector3.new(0, 0, -40), Vector3.zero, Vector3.zero)
		expect(impulse.X).toBeCloseTo(0)
		expect(impulse.Z).toBeCloseTo(-70)
		expect(impulse.Y).toBe(60)
	end)
end)

describe("BowlingRules scoring", function()
	it("counts the waves a player outlasted: those ended before they went out", function()
		expect(BowlingRules.wavesSurvived(CONFIG, 2, 60)).toBe(0)
		expect(BowlingRules.wavesSurvived(CONFIG, 10.9, 60)).toBe(0)
		expect(BowlingRules.wavesSurvived(CONFIG, 11, 60)).toBe(1)
		expect(BowlingRules.wavesSurvived(CONFIG, 25, 60)).toBe(2)
	end)

	it("credits a player still in at the end with every wave that started", function()
		expect(BowlingRules.wavesSurvived(CONFIG, nil, 60)).toBe(6)
		expect(BowlingRules.wavesSurvived(CONFIG, nil, 25)).toBe(3)
		expect(BowlingRules.wavesSurvived(CONFIG, nil, 1)).toBe(0)
	end)

	it("scores PointsPerWave per wave survived, in reverse order of going out", function()
		local results = BowlingRules.results(CONFIG, { "a", "b", "c" }, {
			{ player = "a", at = 14 },
			{ player = "b", at = 30 },
		}, {}, 33)
		expect(results.finishOrder).toEqual({ "c", "b", "a" })
		expect(results.points).toEqual({ a = 2, b = 6, c = 8 })
	end)

	it("lets players out in the same check share a place", function()
		local results = BowlingRules.results(CONFIG, { "a", "b", "c" }, {
			{ player = "a", at = 14 },
			{ player = "b", at = 14 },
		}, {}, 30)
		expect(results.finishOrder).toEqual({ "c", "a", "b" })
		expect(results.points.a).toBe(results.points.b)
	end)

	it("gives players who left no place and 0 points", function()
		local results = BowlingRules.results(CONFIG, { "a", "b", "c" }, {
			{ player = "a", at = 40 },
		}, { a = true }, 50)
		expect(results.finishOrder).toEqual({ "b", "c" })
		expect(results.points).toEqual({ a = 0, b = 12, c = 12 })
	end)
end)

return nil
