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
		local DT = 1 / 60
		local A = Vector3.new(600, 107, 40)
		local B = A + Vector3.new(28, 0, 6) -- another ball's strike, a spawn spacing or more away
		local ROLL = Vector3.new(0, 0, 1)

		-- Steps a shot at 60 fps from `from` to `to`, calling events[frame time] on the way, and returns the
		-- biggest change between two frames of the weight, the shot frame's position and the FOV offset.
		local function run(
			shot: BowlingView.Shot,
			from: number,
			to: number,
			events: { [number]: (now: number) -> () }?
		): (number, number, number)
			local worstW, worstPos, worstFov = 0, 0, 0
			local lastW, lastPos, lastFov = nil, nil, nil
			local frame = 0
			local now = from
			while now < to do
				frame += 1
				now = from + frame * DT
				if events then
					for at, event in events do
						if math.abs(now - at) < DT / 2 then
							event(now)
						end
					end
				end
				BowlingView.step(shot, SHOT, now, DT)
				local w = BowlingView.weight(shot)
				local pos = BowlingView.shotFrame(shot.aim, ROLL, shot.progress, SHOT).Position
				local fov = BowlingView.fovOffset(shot, SHOT, now, 10, 0, fx.Strike.KickSeconds)
				if lastW then
					worstW = math.max(worstW, math.abs(w - lastW))
					worstPos = math.max(worstPos, (pos - (lastPos :: Vector3)).Magnitude)
					worstFov = math.max(worstFov, math.abs(fov - (lastFov :: number)))
				end
				lastW, lastPos, lastFov = w, pos, fov
			end
			return worstW, worstPos, worstFov
		end

		-- Bounds between two frames at 60 fps: the weight's eased blend, the shot frame (before blending with
		-- the player's camera), and the FOV (the strike kick ramps in over KickAttackSeconds).
		local MAX_W, MAX_POS, MAX_FOV = 0.15, 1.5, 3

		it("blends in, holds, then hands back by itself", function()
			local shot = BowlingView.newShot()
			expect(BowlingView.weight(shot)).toBe(0)
			expect(BowlingView.trigger(shot, SHOT, 10, A)).toBe(true)
			run(shot, 10, 10 + SHOT.BlendInSeconds + 0.05)
			expect(BowlingView.weight(shot)).toBeCloseTo(1, 5)
			run(shot, 10.3, 10 + SHOT.BlendInSeconds + SHOT.HoldSeconds - 0.05)
			expect(BowlingView.weight(shot)).toBeCloseTo(1, 5)
			run(shot, 11.6, 10 + SHOT.BlendInSeconds + SHOT.HoldSeconds + SHOT.HandBackSeconds + 0.05)
			expect(BowlingView.weight(shot)).toBe(0)
			expect(shot.active).toBe(false)
		end)

		it("moves less than a set bound per frame through a whole shot", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0, A)
			local w, pos, fov = run(shot, 0, 3)
			expect(w).toBeLessThan(MAX_W)
			expect(pos).toBeLessThan(MAX_POS)
			expect(fov).toBeLessThan(MAX_FOV)
		end)

		it("stays within the bound for a second strike at 1 s from another ball", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0, A)
			local w, pos, fov = run(shot, 0, 4, {
				[1] = function(now)
					BowlingView.trigger(shot, SHOT, now, B)
				end,
			})
			expect(w).toBeLessThan(MAX_W)
			expect(pos).toBeLessThan(MAX_POS)
			expect(fov).toBeLessThan(MAX_FOV)
		end)

		it("stays within the bound for a quick release at 0.5 s (a mode change to Punch)", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0, A)
			local w, pos, fov = run(shot, 0, 1.5, {
				[0.5] = function()
					BowlingView.release(shot, SHOT, true)
				end,
			})
			expect(w).toBeLessThan(MAX_W)
			expect(pos).toBeLessThan(MAX_POS)
			expect(fov).toBeLessThan(MAX_FOV)
			expect(shot.active).toBe(false)
		end)

		it("only moves its progress forward, whatever strikes and releases do", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0, A)
			local last = 0
			local backwards = false
			local frame = 0
			while frame < 240 do
				frame += 1
				local now = frame * DT
				if frame == 60 or frame == 90 then
					BowlingView.trigger(shot, SHOT, now, if frame == 60 then B else A)
				elseif frame == 120 then
					BowlingView.release(shot, SHOT, false)
				elseif frame == 130 then
					BowlingView.trigger(shot, SHOT, now, A)
				end
				BowlingView.step(shot, SHOT, now, DT)
				if shot.progress < last then
					backwards = true
				end
				last = shot.progress
			end
			expect(backwards).toBe(false)
		end)

		it("eases its aim to a new strike position instead of swapping it", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0, A)
			BowlingView.step(shot, SHOT, DT, DT)
			BowlingView.trigger(shot, SHOT, 2 * DT, B)
			BowlingView.step(shot, SHOT, 2 * DT, DT)
			expect((shot.aim - A).Magnitude).toBeLessThan(1.5)
			run(shot, 2 * DT, 1.5)
			expect((shot.aim - B).Magnitude).toBeLessThan(0.01)
		end)

		it("extends the hold for a second strike, never past MaxSeconds from the first", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0, A)
			run(shot, 0, 3.4, {
				[1] = function(now)
					BowlingView.trigger(shot, SHOT, now, A)
				end,
				[2] = function(now)
					BowlingView.trigger(shot, SHOT, now, A)
				end,
				[3] = function(now)
					BowlingView.trigger(shot, SHOT, now, A)
				end,
			})
			-- Hand-back started at MaxSeconds and is done within HandBackSeconds of it.
			run(shot, 3.4, SHOT.MaxSeconds + SHOT.HandBackSeconds + 0.05)
			expect(shot.active).toBe(false)
		end)

		it("blends back in without a jump when a strike lands during the hand-back", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0, A)
			local midHandBack = SHOT.BlendInSeconds + SHOT.HoldSeconds + SHOT.HandBackSeconds / 2
			run(shot, 0, midHandBack)
			local before = BowlingView.weight(shot)
			expect(before > 0 and before < 1).toBe(true)
			local w = run(shot, midHandBack, midHandBack + 1, {
				[midHandBack + DT] = function(now)
					BowlingView.trigger(shot, SHOT, now, A)
				end,
			})
			expect(w).toBeLessThan(MAX_W)
			expect(BowlingView.weight(shot)).toBeCloseTo(1, 5)
		end)

		it("never lets a release make the hand-back slower", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0, A)
			BowlingView.release(shot, SHOT, true)
			BowlingView.release(shot, SHOT, false)
			run(shot, 0, SHOT.QuickHandBackSeconds + 0.05)
			expect(shot.active).toBe(false)
		end)

		it("does nothing on a release with no shot running", function()
			local shot = BowlingView.newShot()
			BowlingView.release(shot, SHOT, true)
			BowlingView.step(shot, SHOT, 5, DT)
			expect(shot.active).toBe(false)
			expect(BowlingView.weight(shot)).toBe(0)
		end)

		it("stops at once on reset (Reduce Motion, controller stop, character removed)", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0, A)
			run(shot, 0, 0.5)
			BowlingView.reset(shot)
			expect(BowlingView.weight(shot)).toBe(0)
			expect(shot.active).toBe(false)
		end)
	end)

	describe("strike limits", function()
		local A = Vector3.new(600, 107, 40)

		it("drops a strike that comes less than MinGapSeconds after the last one it handled", function()
			local shot = BowlingView.newShot()
			expect(BowlingView.acceptStrike(shot, SHOT, 10)).toBe(true)
			expect(BowlingView.acceptStrike(shot, SHOT, 10 + SHOT.MinGapSeconds / 2)).toBe(false)
			expect(BowlingView.acceptStrike(shot, SHOT, 10 + SHOT.MinGapSeconds + 0.01)).toBe(true)
		end)

		it("handles at most one strike per MinGapSeconds when the server fires every frame", function()
			local shot = BowlingView.newShot()
			local handled = 0
			for frame = 1, 600 do -- 10 s at 60 fps
				if BowlingView.acceptStrike(shot, SHOT, frame / 60) then
					handled += 1
				end
			end
			expect(handled).toBeLessThanOrEqual(math.ceil(10 / SHOT.MinGapSeconds) + 1)
		end)

		it("cools down after a chain reaches MaxSeconds: no new shot for CooldownSeconds", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0, A)
			local now = 0
			-- A strike every 0.6 s (balls 0.6 s apart) keeps the chain going until its cap.
			local frame = 0
			while shot.active or frame == 0 do
				frame += 1
				now = frame / 60
				if frame % 36 == 0 then
					BowlingView.trigger(shot, SHOT, now, A)
				end
				BowlingView.step(shot, SHOT, now, 1 / 60)
			end
			expect(now).toBeLessThan(SHOT.MaxSeconds + SHOT.HandBackSeconds + 0.1)
			expect(BowlingView.trigger(shot, SHOT, now + 0.1, A)).toBe(false)
			expect(BowlingView.trigger(shot, SHOT, now + SHOT.CooldownSeconds - 0.1, A)).toBe(false)
			expect(BowlingView.trigger(shot, SHOT, now + SHOT.CooldownSeconds + 0.1, A)).toBe(true)
		end)

		it("lets a short chain (one strike) start again straight after it ends", function()
			local shot = BowlingView.newShot()
			BowlingView.trigger(shot, SHOT, 0, A)
			local frame = 0
			while shot.active do
				frame += 1
				BowlingView.step(shot, SHOT, frame / 60, 1 / 60)
			end
			expect(BowlingView.trigger(shot, SHOT, frame / 60 + 0.05, A)).toBe(true)
		end)
	end)

	describe("shotFrame", function()
		local target = Vector3.new(600, 107, 40)
		local roll = Vector3.new(0, 0, 1)
		local lane = { center = Vector3.new(600, 100, 0), halfLength = 90 }

		it("looks just past the strike from above it", function()
			for _, progress in { 0, 0.5, 1 } do
				local frame = BowlingView.shotFrame(target, roll, progress, SHOT, lane)
				expect(frame.Position.Y > target.Y).toBe(true)
				local look = target + roll * SHOT.LookAheadStuds
				expect(frame.LookVector:Dot((look - frame.Position).Unit) > 0.99).toBe(true)
			end
		end)

		it("shoots from the side, so the launched players cross the frame", function()
			local frame = BowlingView.shotFrame(target, roll, 0.5, SHOT, lane)
			local flat = Vector3.new(frame.LookVector.X, 0, frame.LookVector.Z).Unit
			expect(math.abs(flat:Dot(roll))).toBeLessThan(0.5)
		end)

		it("pushes in over the shot", function()
			local far = (BowlingView.shotFrame(target, roll, 0, SHOT, lane).Position - target).Magnitude
			local near = (BowlingView.shotFrame(target, roll, 1, SHOT, lane).Position - target).Magnitude
			expect(near < far).toBe(true)
		end)

		it("keeps the camera inside the lane's end, even for a strike at the very end", function()
			local atEnd = Vector3.new(600, 107, 89)
			for _, progress in { 0, 0.3, 0.6, 1 } do
				local frame = BowlingView.shotFrame(atEnd, roll, progress, SHOT, lane)
				expect((frame.Position - lane.center):Dot(roll)).toBeLessThanOrEqual(
					lane.halfLength - SHOT.EndMarginStuds + 1e-3
				)
			end
		end)

		it("stays finite for no roll direction and no lane", function()
			local frame = BowlingView.shotFrame(target, Vector3.zero, 0.5, SHOT, nil)
			expect(frame.Position.X == frame.Position.X).toBe(true)
		end)
	end)

	describe("fovOffset", function()
		it("narrows with the shot's weight and the strike kick, and is 0 at rest", function()
			local shot = BowlingView.newShot()
			expect(BowlingView.fovOffset(shot, SHOT, 0, 0, nil, 0.35)).toBe(0)
			BowlingView.trigger(shot, SHOT, 0, Vector3.zero)
			local t = 0
			while t < 1 do
				t += 1 / 60
				BowlingView.step(shot, SHOT, t, 1 / 60)
			end
			expect(BowlingView.fovOffset(shot, SHOT, 1, 0, nil, 0.35)).toBeCloseTo(-SHOT.FovPushIn, 5)
			BowlingView.reset(shot)
			local peak = BowlingView.fovOffset(shot, SHOT, SHOT.KickAttackSeconds, 10, 0, 0.35)
			expect(peak).toBeCloseTo(-10, 5)
			expect(BowlingView.fovOffset(shot, SHOT, 0, 10, 0, 0.35)).toBe(0)
			expect(BowlingView.fovOffset(shot, SHOT, 0.35, 10, 0, 0.35)).toBe(0)
		end)
	end)

	describe("waveNumber", function()
		it("accepts a whole wave from 0 (before the first) to the wave count", function()
			expect(BowlingView.waveNumber(0)).toBe(0)
			expect(BowlingView.waveNumber(1)).toBe(1)
			expect(BowlingView.waveNumber(Config.Bowling.WaveCount)).toBe(Config.Bowling.WaveCount)
		end)

		it("reads anything else as no round", function()
			for _, bad in { -1, 2.5, Config.Bowling.WaveCount + 1, 1e9, 0 / 0, math.huge, "3" } :: { any } do
				expect(BowlingView.waveNumber(bad)).toBeNil()
			end
			expect(BowlingView.waveNumber(nil)).toBeNil()
		end)
	end)

	describe("nearLane", function()
		local laneCf = CFrame.new(600, 100, 0)
		local size = Vector3.new(44, 2, 180)

		it("accepts a position on or around the lane", function()
			expect(BowlingView.nearLane(Vector3.new(600, 107, 40), laneCf, size, 60)).toBe(true)
			expect(BowlingView.nearLane(Vector3.new(650, 140, 120), laneCf, size, 60)).toBe(true)
		end)

		it("rejects a position far outside the arena", function()
			expect(BowlingView.nearLane(Vector3.new(1e30, 0, 0), laneCf, size, 60)).toBe(false)
			expect(BowlingView.nearLane(Vector3.new(600, 107, 400), laneCf, size, 60)).toBe(false)
		end)
	end)

	describe("laneDirection", function()
		it("points from the ball end to the pin end, flat", function()
			local dir = BowlingView.laneDirection(Vector3.new(600, 101, -72), Vector3.new(600, 102, 55), Vector3.zAxis)
			expect(dir.Z).toBeCloseTo(1, 5)
			expect(dir.Y).toBe(0)
		end)

		it("works for a lane whose LookVector points the other way (the server's placeholder)", function()
			local dir = BowlingView.laneDirection(Vector3.new(0, 0, 72), Vector3.new(0, 0, -55), Vector3.new(0, 0, -1))
			expect(dir.Z).toBeCloseTo(-1, 5)
		end)

		it("falls back to the given direction when an end is missing", function()
			expect(BowlingView.laneDirection(nil, Vector3.zero, Vector3.xAxis)).toBe(Vector3.xAxis)
		end)
	end)

	describe("hitPair", function()
		it("pairs the local ragdoll with a ball's Hits rising within the window, either order", function()
			expect(BowlingView.hitPair(10, 10.1, 0.5)).toBe(true)
			expect(BowlingView.hitPair(10.3, 10, 0.5)).toBe(true)
		end)

		it("doesn't pair far apart events or a missing one (a fall or a shove)", function()
			expect(BowlingView.hitPair(10, 11, 0.5)).toBe(false)
			expect(BowlingView.hitPair(10, nil, 0.5)).toBe(false)
			expect(BowlingView.hitPair(nil, 10, 0.5)).toBe(false)
		end)
	end)

	describe("countdownBeat", function()
		it("builds up: each second is a bigger pop than the one before", function()
			local three = BowlingView.countdownBeat(3)
			local two = BowlingView.countdownBeat(2)
			local one = BowlingView.countdownBeat(1)
			expect(three.pop < two.pop and two.pop < one.pop).toBe(true)
			expect(three.color).toBe(1)
			expect(one.color).toBe(3)
		end)

		it("is quiet with no countdown", function()
			expect(BowlingView.countdownBeat(0).pop).toBe(1)
		end)
	end)

	describe("curveScreenSign", function()
		local laneRight = Vector3.new(-1, 0, 0) -- the built lane's RightVector

		it("points the way the ball will curve, as the camera sees it", function()
			-- CurveSign 1 curves toward the lane's +RightVector, world -X here. A camera looking up the lane
			-- (its RightVector is world -X) sees it go right.
			expect(BowlingView.curveScreenSign(1, laneRight, Vector3.new(-1, 0, 0))).toBe(1)
			expect(BowlingView.curveScreenSign(-1, laneRight, Vector3.new(-1, 0, 0))).toBe(-1)
			-- From the other side, the same ball goes left on screen.
			expect(BowlingView.curveScreenSign(1, laneRight, Vector3.new(1, 0, 0))).toBe(-1)
		end)

		it("is 0 for a straight ball or a bad value", function()
			expect(BowlingView.curveScreenSign(0, laneRight, Vector3.xAxis)).toBe(0)
			expect(BowlingView.curveScreenSign(0 / 0, laneRight, Vector3.xAxis)).toBe(0)
			expect(BowlingView.curveScreenSign("1", laneRight, Vector3.xAxis)).toBe(0)
		end)
	end)

	describe("doubleHit", function()
		it("is a ball's second hit, below the strike", function()
			expect(BowlingView.doubleHit(2)).toBe(Config.Bowling.StrikeMinHits > 2)
			expect(BowlingView.doubleHit(1)).toBe(false)
			expect(BowlingView.doubleHit(Config.Bowling.StrikeMinHits)).toBe(false)
		end)
	end)
end)
