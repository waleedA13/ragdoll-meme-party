--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local BowlingFxConfig = require(ReplicatedStorage.Shared.Bowling.BowlingFxConfig)
local BowlingView = require(ReplicatedStorage.Shared.Bowling.BowlingView)
local Config = require(ReplicatedStorage.Shared.Config)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local fx = BowlingFxConfig
local SHOT = fx.Shot

describe("BowlingView", function()
	describe("roundStart", function()
		it("is the Playing phase's end minus the round's length", function()
			expect(BowlingView.roundStart(1056, 56)).toBe(1000) -- the round is 56 s (RoundDefinitions)
		end)

		it("is nil without a numeric PhaseEndsAt", function()
			expect(BowlingView.roundStart(nil, 56)).toBeNil()
			expect(BowlingView.roundStart("soon", 56)).toBeNil()
			expect(BowlingView.roundStart(0 / 0, 56)).toBeNil()
		end)
	end)

	describe("waveCue", function()
		-- Config.Bowling: waves start 3, 12, 21, 30, 39, 48 s into the round.
		it("counts down to the first wave during wave 0", function()
			local cue = BowlingView.waveCue(Config.Bowling, 1000, 1000.5, 0, 3)
			expect(cue.wave).toBe(0)
			expect(cue.nextWave).toBe(1)
			expect(cue.nextIn).toBeCloseTo(2.5, 5)
			expect(cue.warning).toBe(true)
			expect(cue.dots).toBe(3)
		end)

		it("warns only in the last WarnSeconds before the next wave, with one dot per second left", function()
			local calm = BowlingView.waveCue(Config.Bowling, 1000, 1005, 1, 3) -- wave 2 at 12 s
			expect(calm.warning).toBe(false)
			expect(calm.dots).toBe(0)
			local soon = BowlingView.waveCue(Config.Bowling, 1000, 1010.2, 1, 3)
			expect(soon.warning).toBe(true)
			expect(soon.dots).toBe(2)
			local now = BowlingView.waveCue(Config.Bowling, 1000, 1011.9, 1, 3)
			expect(now.dots).toBe(1)
		end)

		it("prefers the server's BowlingNextWaveAt over the round clock", function()
			-- The server says wave 2 starts at 2000, whatever the round's start says.
			local cue = BowlingView.waveCue(Config.Bowling, 1000, 1998.4, 1, 3, 2000)
			expect(cue.nextIn).toBeCloseTo(1.6, 5)
			expect(cue.dots).toBe(2)
			local noStart = BowlingView.waveCue(Config.Bowling, nil, 1998.4, 1, 3, 2000)
			expect(noStart.dots).toBe(2)
		end)

		it("falls back to the round clock when BowlingNextWaveAt is missing or not finite", function()
			local missing = BowlingView.waveCue(Config.Bowling, 1000, 1010.2, 1, 3, nil)
			expect(missing.dots).toBe(2)
			local nan = BowlingView.waveCue(Config.Bowling, 1000, 1010.2, 1, 3, 0 / 0)
			expect(nan.dots).toBe(2)
			local text = BowlingView.waveCue(Config.Bowling, 1000, 1010.2, 1, 3, "soon")
			expect(text.dots).toBe(2)
		end)

		it("has no next wave after the last one", function()
			local cue = BowlingView.waveCue(Config.Bowling, 1000, 1050, 6, 3)
			expect(cue.nextWave).toBeNil()
			expect(cue.warning).toBe(false)
		end)

		it("has no countdown without a round start (joined before PhaseEndsAt replicated)", function()
			local cue = BowlingView.waveCue(Config.Bowling, nil, 1050, 2, 3)
			expect(cue.wave).toBe(2)
			expect(cue.warning).toBe(false)
		end)

		it("treats a missing or bad wave attribute as 0", function()
			expect(BowlingView.waveCue(Config.Bowling, nil, 0, nil, 3).wave).toBe(0)
			expect(BowlingView.waveCue(Config.Bowling, nil, 0, "two", 3).wave).toBe(0)
		end)
	end)

	describe("pipStates", function()
		it("marks waves before the current one done, the current one live, the rest to come", function()
			expect(BowlingView.pipStates(6, 3)).toEqual({ "Done", "Done", "Live", "Todo", "Todo", "Todo" })
			expect(BowlingView.pipStates(6, 0)).toEqual({ "Todo", "Todo", "Todo", "Todo", "Todo", "Todo" })
		end)
	end)

	describe("wavePop", function()
		it("pops when a new wave starts while watching", function()
			expect(BowlingView.wavePop(1, 2)).toBe(true)
			expect(BowlingView.wavePop(0, 1)).toBe(true)
		end)

		it("doesn't pop for a player joining mid-round, at wave 0, or when the round stops", function()
			expect(BowlingView.wavePop(nil, 3)).toBe(false)
			expect(BowlingView.wavePop(nil, 0)).toBe(false)
			expect(BowlingView.wavePop(4, nil)).toBe(false)
		end)
	end)

	describe("counterTop", function()
		it("sits under the round HUD pill, which is 13 % of the height clamped to 64..110 px", function()
			expect(BowlingView.counterTop(375, 6)).toBe(8 + 64 + 6) -- small phone: pill at its minimum
			expect(BowlingView.counterTop(700, 6)).toBe(8 + 91 + 6)
			expect(BowlingView.counterTop(1080, 6)).toBe(8 + 110 + 6) -- PC: pill at its maximum
		end)
	end)

	describe("outCue", function()
		it("maps LaneOut to the lane cue", function()
			expect(BowlingView.outCue("LaneOut")).toBe("LaneOut")
		end)

		it("gives the generic cue for nil, Out, Reset and unknown words, never the raw string", function()
			expect(BowlingView.outCue(nil)).toBe("Generic")
			expect(BowlingView.outCue("Out")).toBe("Generic")
			expect(BowlingView.outCue("Reset")).toBe("Generic")
			expect(BowlingView.outCue("<font>hacked</font>")).toBe("Generic")
			expect(BowlingView.outCue(42)).toBe("Generic")
		end)
	end)

	describe("ballHits", function()
		it("reads a ball's replicated Hits attribute as a whole number", function()
			expect(BowlingView.ballHits(6)).toBe(6)
			expect(BowlingView.ballHits(4.7)).toBe(4)
		end)

		it("reads anything else as 0", function()
			expect(BowlingView.ballHits(nil)).toBe(0)
			expect(BowlingView.ballHits(0 / 0)).toBe(0)
			expect(BowlingView.ballHits(math.huge)).toBe(0)
			expect(BowlingView.ballHits(-2)).toBe(0)
			expect(BowlingView.ballHits("6")).toBe(0)
		end)
	end)

	describe("strikeTier", function()
		it("keeps a 6-player strike visibly bigger than a 3-player one", function()
			local small = BowlingView.strikeTier(fx, 3)
			local big = BowlingView.strikeTier(fx, 6)
			expect(big.scale - small.scale >= 0.4).toBe(true)
			expect(big.burstScale - small.burstScale >= 1).toBe(true)
			expect(big.kickFov > small.kickFov).toBe(true)
			expect(big.shake > small.shake).toBe(true)
			expect(small.pins).toBe(3)
			expect(big.pins).toBe(6)
			expect(small.mega).toBe(false)
			expect(big.mega).toBe(true)
		end)

		it("clamps silly counts", function()
			expect(BowlingView.strikeTier(fx, 99).pins).toBe(fx.Strike.MaxCount)
			expect(BowlingView.strikeTier(fx, 0 / 0).pins).toBe(Config.Bowling.StrikeMinHits)
			expect(BowlingView.strikeTier(fx, 1).pins).toBe(Config.Bowling.StrikeMinHits)
		end)
	end)

	describe("nearest", function()
		it("picks the closest point within the radius", function()
			local points = { Vector3.new(0, 0, 0), Vector3.new(10, 0, 0), Vector3.new(4, 0, 0) }
			expect(BowlingView.nearest(points, Vector3.new(5, 0, 0), 3)).toBe(3)
		end)

		it("is nil when nothing is close enough", function()
			expect(BowlingView.nearest({ Vector3.new(50, 0, 0) }, Vector3.zero, 10)).toBeNil()
			expect(BowlingView.nearest({}, Vector3.zero, 10)).toBeNil()
		end)
	end)

	describe("shotMode", function()
		it("is a full shot for a player who isn't in danger", function()
			expect(BowlingView.shotMode(false, false)).toBe("Full")
		end)

		it("keeps control with a player still in danger: only a short FOV kick", function()
			expect(BowlingView.shotMode(false, true)).toBe("Punch")
		end)

		it("moves nothing under Reduce Motion", function()
			expect(BowlingView.shotMode(true, false)).toBe("None")
			expect(BowlingView.shotMode(true, true)).toBe("None")
		end)
	end)

	describe("inDanger", function()
		it("is a player still in the round, on their feet, with balls rolling", function()
			expect(BowlingView.inDanger("Alive", false, 2)).toBe(true)
			expect(BowlingView.inDanger("Alive", nil, 1)).toBe(true)
		end)

		it(
			"isn't a ragdolled player (just hit), one who is out or not in the round, or a lane with no balls",
			function()
				expect(BowlingView.inDanger("Alive", true, 2)).toBe(false)
				expect(BowlingView.inDanger("Eliminated", false, 2)).toBe(false)
				expect(BowlingView.inDanger(nil, false, 2)).toBe(false)
				expect(BowlingView.inDanger("Alive", false, 0)).toBe(false)
			end
		)
	end)

	describe("shot", function()
		local function maxJump(shot: BowlingView.Shot, from: number, to: number): number
			local worst = 0
			local last = BowlingView.weight(shot, SHOT, from)
			local t = from
			while t < to do
				t += 1 / 60
				local w = BowlingView.weight(shot, SHOT, t)
				worst = math.max(worst, math.abs(w - last))
				last = w
			end
			return worst
		end

		it("blends in, holds, then hands back by itself", function()
			local shot = BowlingView.newShot()
			expect(BowlingView.weight(shot, SHOT, 0)).toBe(0)
			BowlingView.trigger(shot, SHOT, 10)
			expect(BowlingView.weight(shot, SHOT, 10)).toBe(0)
			expect(BowlingView.weight(shot, SHOT, 10 + SHOT.BlendInSeconds)).toBeCloseTo(1, 5)
			expect(BowlingView.weight(shot, SHOT, 10 + SHOT.HoldSeconds)).toBeCloseTo(1, 5)
			local done = 10 + SHOT.HoldSeconds + SHOT.HandBackSeconds
			expect(BowlingView.active(shot, done - 0.01)).toBe(true)
			expect(BowlingView.weight(shot, SHOT, done)).toBe(0)
			expect(BowlingView.active(shot, done)).toBe(false)
		end)

		it("never jumps more than a smooth step per frame", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0)
			expect(maxJump(shot, 0, 3) < 0.15).toBe(true)
		end)

		it("extends the hold for a second strike close behind, capped at MaxSeconds from the first", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0)
			BowlingView.trigger(shot, SHOT, 1)
			expect(BowlingView.weight(shot, SHOT, 1 + SHOT.HoldSeconds - 0.01)).toBeCloseTo(1, 5)
			BowlingView.trigger(shot, SHOT, 2)
			BowlingView.trigger(shot, SHOT, 2.5)
			expect(BowlingView.active(shot, SHOT.MaxSeconds + SHOT.HandBackSeconds + 0.01)).toBe(false)
		end)

		it("blends back in without a jump when a strike lands during the hand-back", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0)
			local midHandBack = SHOT.HoldSeconds + SHOT.HandBackSeconds / 2
			local before = BowlingView.weight(shot, SHOT, midHandBack)
			expect(before > 0 and before < 1).toBe(true)
			BowlingView.trigger(shot, SHOT, midHandBack)
			expect(BowlingView.weight(shot, SHOT, midHandBack)).toBeCloseTo(before, 3)
			expect(maxJump(shot, midHandBack, midHandBack + 2)).toBeLessThan(0.15)
			expect(BowlingView.weight(shot, SHOT, midHandBack + SHOT.BlendInSeconds)).toBeCloseTo(1, 5)
		end)

		it("hands back quickly from wherever it is when released (danger, round over)", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0)
			BowlingView.release(shot, SHOT, 0.5)
			expect(BowlingView.weight(shot, SHOT, 0.5)).toBeCloseTo(1, 5)
			expect(BowlingView.weight(shot, SHOT, 0.5 + SHOT.QuickHandBackSeconds)).toBe(0)
			expect(BowlingView.active(shot, 0.5 + SHOT.QuickHandBackSeconds)).toBe(false)
		end)

		it("never lets a release make the hand-back slower", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0)
			local late = SHOT.HoldSeconds + SHOT.HandBackSeconds - 0.05
			BowlingView.release(shot, SHOT, late)
			expect(BowlingView.active(shot, SHOT.HoldSeconds + SHOT.HandBackSeconds)).toBe(false)
		end)

		it("does nothing on a release with no shot running", function()
			local shot = BowlingView.newShot()
			BowlingView.release(shot, SHOT, 5)
			expect(BowlingView.active(shot, 5)).toBe(false)
		end)

		it("stops at once on reset (controller stop, character removed)", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0)
			BowlingView.reset(shot)
			expect(BowlingView.weight(shot, SHOT, 0.5)).toBe(0)
			expect(BowlingView.active(shot, 0.5)).toBe(false)
		end)
	end)

	describe("laneFacing", function()
		-- The lane rolls along +Z (toward the players); the balls come from -Z.
		local roll = Vector3.new(0, 0, 1)

		it("puts the camera behind the player, looking up the lane at the ball end", function()
			local cf = BowlingView.laneFacing(Vector3.new(10, 5, 50), roll, 12, 4)
			expect(cf.LookVector.Z).toBeLessThan(-0.9)
			expect(cf.Position.Z).toBeGreaterThan(50) -- behind the player, on the player end's side
			expect(cf.Position.Y).toBeGreaterThan(5)
			expect(cf.Position.X).toBeCloseTo(10, 5)
		end)

		it("looks level-ish, not at the floor", function()
			local cf = BowlingView.laneFacing(Vector3.new(0, 5, 50), roll, 12, 4)
			expect(math.abs(cf.LookVector.Y)).toBeLessThan(0.35)
		end)

		it("ignores the roll's height and survives a zero roll", function()
			local tilted = BowlingView.laneFacing(Vector3.zero, Vector3.new(0, 0.5, 1), 12, 4)
			expect(tilted.LookVector.Z).toBeLessThan(-0.9)
			local zero = BowlingView.laneFacing(Vector3.zero, Vector3.zero, 12, 4)
			expect(zero.Position.X == zero.Position.X).toBe(true)
		end)
	end)

	describe("shotFrame", function()
		local target = Vector3.new(100, 20, 50)
		local roll = Vector3.new(0, 0, 1)

		it("looks at the ball from above it", function()
			for _, progress in { 0, 0.5, 1 } do
				local frame = BowlingView.shotFrame(target, roll, progress, SHOT)
				expect(frame.Position.Y > target.Y).toBe(true)
				local toBall = (target - frame.Position).Unit
				expect(frame.LookVector:Dot(toBall) > 0.99).toBe(true)
			end
		end)

		it("pushes in over the shot", function()
			local far = (BowlingView.shotFrame(target, roll, 0, SHOT).Position - target).Magnitude
			local near = (BowlingView.shotFrame(target, roll, 1, SHOT).Position - target).Magnitude
			expect(near < far).toBe(true)
		end)

		it("sits ahead of the ball, so the face and the flying players come toward the camera", function()
			local frame = BowlingView.shotFrame(target, roll, 1, SHOT)
			expect((frame.Position - target):Dot(roll) > 0).toBe(true)
		end)

		it("stays finite for a ball with no roll direction", function()
			local frame = BowlingView.shotFrame(target, Vector3.zero, 0.5, SHOT)
			expect(frame.Position.X == frame.Position.X).toBe(true)
		end)
	end)

	describe("fovOffset", function()
		it("narrows with the shot's weight and the strike kick, and is 0 at rest", function()
			local shot = BowlingView.newShot()
			expect(BowlingView.fovOffset(shot, SHOT, 0, "Full", 0, 0, 0.35)).toBe(0)
			BowlingView.trigger(shot, SHOT, 0)
			local held = BowlingView.fovOffset(shot, SHOT, 1, "Full", 0, 0, 0.35)
			expect(held).toBeCloseTo(-SHOT.FovPushIn, 5)
			local kicked = BowlingView.fovOffset(shot, SHOT, 0, "Punch", 10, 0, 0.35)
			expect(kicked).toBeCloseTo(-10, 5)
			expect(BowlingView.fovOffset(shot, SHOT, 0.35, "Punch", 10, 0, 0.35)).toBe(0)
			expect(BowlingView.fovOffset(shot, SHOT, 1, "None", 10, 0.9, 0.35)).toBe(0)
		end)
	end)
end)
