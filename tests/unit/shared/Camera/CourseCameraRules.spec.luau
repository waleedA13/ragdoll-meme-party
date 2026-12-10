--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CourseCameraRules = require(ReplicatedStorage.Shared.Camera.CourseCameraRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local PAUSE = CourseCameraRules.INPUT_PAUSE_SECONDS

describe("CourseCameraRules", function()
	describe("course", function()
		it("follows the Slip-and-Slide course while the player is in the round", function()
			local course = CourseCameraRules.course("SlipAndSlide", "Playing", "Alive")
			expect(course).toBeDefined()
			expect((course :: any).arenaName).toBe("SlipAndSlide")
			expect((course :: any).startTag).toBe("SlipStart")
			expect((course :: any).finishTag).toBe("SlipFinish")
		end)

		it("is off outside Playing, so Results hands the camera back", function()
			expect(CourseCameraRules.course("SlipAndSlide", "Lobby", "Alive")).toBeNil()
			expect(CourseCameraRules.course("SlipAndSlide", "Voting", "Alive")).toBeNil()
			expect(CourseCameraRules.course("SlipAndSlide", "Results", "Alive")).toBeNil()
		end)

		it("is off for players who are out or not in the round, so it never fights spectate", function()
			expect(CourseCameraRules.course("SlipAndSlide", "Playing", "Eliminated")).toBeNil()
			expect(CourseCameraRules.course("SlipAndSlide", "Playing", nil)).toBeNil()
		end)

		it("is off for rounds without a course and for junk attributes", function()
			expect(CourseCameraRules.course("HotPotato", "Playing", "Alive")).toBeNil()
			expect(CourseCameraRules.course(nil, "Playing", "Alive")).toBeNil()
			expect(CourseCameraRules.course(42, "Playing", "Alive")).toBeNil()
		end)
	end)

	describe("yawOf", function()
		it("matches the yaw of CFrame.Angles", function()
			for _, yaw in { 0, 0.5, -1.2, 2.5, -3 } do
				local look = CFrame.Angles(0, yaw, 0).LookVector
				expect(CourseCameraRules.yawOf(look)).toBeCloseTo(yaw, 5)
			end
		end)

		it("ignores the pitch", function()
			local look = (CFrame.Angles(0, 1, 0) * CFrame.Angles(-0.6, 0, 0)).LookVector
			expect(CourseCameraRules.yawOf(look)).toBeCloseTo(1, 5)
		end)

		it("has no yaw when looking straight down or up", function()
			expect(CourseCameraRules.yawOf(Vector3.new(0, -1, 0))).toBeNil()
			expect(CourseCameraRules.yawOf(Vector3.new(0, 1, 0))).toBeNil()
		end)
	end)

	describe("isTurnKey", function()
		it("counts the arrow keys that turn the PC camera", function()
			expect(CourseCameraRules.isTurnKey(Enum.KeyCode.Left)).toBe(true)
			expect(CourseCameraRules.isTurnKey(Enum.KeyCode.Right)).toBe(true)
		end)

		it("ignores movement, jump and other keys", function()
			expect(CourseCameraRules.isTurnKey(Enum.KeyCode.A)).toBe(false)
			expect(CourseCameraRules.isTurnKey(Enum.KeyCode.D)).toBe(false)
			expect(CourseCameraRules.isTurnKey(Enum.KeyCode.Up)).toBe(false)
			expect(CourseCameraRules.isTurnKey(Enum.KeyCode.Space)).toBe(false)
			expect(CourseCameraRules.isTurnKey(Enum.KeyCode.E)).toBe(false)
		end)
	end)

	describe("downhillYaw", function()
		it("faces from the start toward the finish on flat ground", function()
			-- The slide runs along +Z, dropping about 160 studs.
			local yaw = CourseCameraRules.downhillYaw(Vector3.new(0, 180, 285), Vector3.new(0, 20, 640))
			local look = CFrame.Angles(0, yaw :: number, 0).LookVector
			expect(look.X).toBeCloseTo(0, 5)
			expect(look.Z).toBeCloseTo(1, 5)
		end)

		it("works for a course built facing another way", function()
			local yaw = CourseCameraRules.downhillYaw(Vector3.new(10, 50, 0), Vector3.new(110, 0, 0))
			local look = CFrame.Angles(0, yaw :: number, 0).LookVector
			expect(look.X).toBeCloseTo(1, 5)
			expect(look.Z).toBeCloseTo(0, 5)
		end)

		it("has no direction when the finish is straight below the start", function()
			expect(CourseCameraRules.downhillYaw(Vector3.new(0, 100, 0), Vector3.new(0.1, 0, 0))).toBeNil()
		end)
	end)

	describe("yawStep", function()
		it("turns part of the way toward the course each frame", function()
			local step = CourseCameraRules.yawStep(0, 1, 1 / 60, PAUSE + 1)
			expect(step > 0).toBe(true)
			expect(step < 1).toBe(true)
		end)

		it("gets the camera close to the course within about a second", function()
			local yaw = 0
			for _ = 1, 60 do
				yaw += CourseCameraRules.yawStep(yaw, 1.5, 1 / 60, PAUSE + 1)
			end
			expect(math.abs(yaw - 1.5) < 0.1).toBe(true)
		end)

		it("never overshoots, even after a long frame", function()
			expect(CourseCameraRules.yawStep(0, 1, 10, PAUSE + 1)).toBeCloseTo(1, 3)
			expect(CourseCameraRules.yawStep(0, 1, 10, PAUSE + 1) <= 1).toBe(true)
		end)

		it("turns the short way round", function()
			-- From just under +pi to just over -pi is a small turn through pi, not a full spin.
			local step = CourseCameraRules.yawStep(3, -3, 10, PAUSE + 1)
			expect(step).toBeCloseTo(2 * math.pi - 6, 3)
		end)

		it("waits while the player is turning the camera themselves", function()
			expect(CourseCameraRules.yawStep(0, 1, 1 / 60, 0)).toBe(0)
			expect(CourseCameraRules.yawStep(0, 1, 1 / 60, PAUSE - 0.1)).toBe(0)
			expect(CourseCameraRules.yawStep(0, 1, 1 / 60, PAUSE) > 0).toBe(true)
		end)

		it("does nothing for a bad frame time or yaw", function()
			expect(CourseCameraRules.yawStep(0, 1, 0, PAUSE + 1)).toBe(0)
			expect(CourseCameraRules.yawStep(0, 1, -1, PAUSE + 1)).toBe(0)
			expect(CourseCameraRules.yawStep(0, 1, 0 / 0, PAUSE + 1)).toBe(0)
			expect(CourseCameraRules.yawStep(0 / 0, 1, 1 / 60, PAUSE + 1)).toBe(0)
			expect(CourseCameraRules.yawStep(0, math.huge, 1 / 60, PAUSE + 1)).toBe(0)
		end)
	end)

	describe("Bowling", function()
		it("faces up the bowling lane, from the pin end toward the ball end (#68)", function()
			local course = CourseCameraRules.course("Bowling", "Playing", "Alive")
			expect(course).never.toBeNil()
			expect((course :: any).arenaName).toBe("Bowling")
			expect((course :: any).startTag).toBe("BowlingPinEnd")
			expect((course :: any).finishTag).toBe("BowlingBallEnd")
			expect(CourseCameraRules.course("Bowling", "Playing", "Eliminated")).toBeNil()
		end)
	end)

	describe("cutStep", function()
		it("turns all the way in one step, the short way round (Reduce Motion: one cut, no ease)", function()
			expect(CourseCameraRules.cutStep(0, 1)).toBeCloseTo(1, 5)
			expect(CourseCameraRules.cutStep(3, -3)).toBeCloseTo(2 * math.pi - 6, 5)
		end)

		it("is 0 for a bad yaw", function()
			expect(CourseCameraRules.cutStep(0 / 0, 1)).toBe(0)
			expect(CourseCameraRules.cutStep(0, math.huge)).toBe(0)
		end)
	end)

	describe("turnFor", function()
		local slip = CourseCameraRules.course("SlipAndSlide", "Playing", "Alive") :: CourseCameraRules.Course
		local bowling = CourseCameraRules.course("Bowling", "Playing", "Alive") :: CourseCameraRules.Course

		it("keeps Slip-and-Slide exactly as before: the ease, with or without Reduce Motion", function()
			for _, reduced in { false, true } do
				for _, case in { { 0, 1, 1 / 60, 5 }, { 3, -3, 0.1, 2 }, { 0, 1, 1 / 60, 0.5 } } do
					local step, cut =
						CourseCameraRules.turnFor(slip, case[1], case[2], case[3], case[4], reduced, false)
					expect(step).toBe(CourseCameraRules.yawStep(case[1], case[2], case[3], case[4]))
					expect(cut).toBe(false)
				end
			end
			expect(slip.cutUnderReducedMotion).toBeNil()
		end)

		it("eases on Bowling without Reduce Motion", function()
			local step = CourseCameraRules.turnFor(bowling, 0, 1, 1 / 60, 5, false, false)
			expect(step).toBe(CourseCameraRules.yawStep(0, 1, 1 / 60, 5))
		end)

		it("cuts once on Bowling under Reduce Motion, then leaves the camera alone", function()
			local step, cut = CourseCameraRules.turnFor(bowling, 0, 1, 1 / 60, 0, true, false)
			expect(step).toBeCloseTo(1, 5)
			expect(cut).toBe(true)
			local again, still = CourseCameraRules.turnFor(bowling, 0.2, 1, 1 / 60, 5, true, true)
			expect(again).toBe(0)
			expect(still).toBe(true)
		end)
	end)
end)
