--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local WordlessCues = require(ReplicatedStorage.Shared.Onboarding.WordlessCues)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("WordlessCues", function()
	describe("forRound", function()
		it("shows every cue in a player's first three rounds", function()
			for round = 1, 3 do
				expect(WordlessCues.forRound(round)).toEqual({ goalArrow = true, shovePrompt = true })
			end
		end)

		it("shows nothing from the fourth round on", function()
			expect(WordlessCues.forRound(4)).toEqual({ goalArrow = false, shovePrompt = false })
			expect(WordlessCues.forRound(50)).toEqual({ goalArrow = false, shovePrompt = false })
		end)

		it("shows nothing for a round number that isn't a whole number of at least 1", function()
			local none = { goalArrow = false, shovePrompt = false }
			expect(WordlessCues.forRound(0)).toEqual(none)
			expect(WordlessCues.forRound(-1)).toEqual(none)
			expect(WordlessCues.forRound(1.5)).toEqual(none)
			expect(WordlessCues.forRound(0 / 0)).toEqual(none)
			expect(WordlessCues.forRound(math.huge)).toEqual(none)
			expect(WordlessCues.forRound("1")).toEqual(none)
			expect(WordlessCues.forRound(nil)).toEqual(none)
		end)
	end)

	describe("observe", function()
		it("counts a round once Playing starts with the player Alive in it", function()
			local counter = WordlessCues.newCounter()
			expect(WordlessCues.observe(counter, "Lobby", nil)).toBe(nil)
			expect(WordlessCues.observe(counter, "Playing", "Alive")).toBe(1)
		end)

		it("counts it whichever of Phase and RoundStatus arrives first", function()
			local statusFirst = WordlessCues.newCounter()
			expect(WordlessCues.observe(statusFirst, "Voting", "Alive")).toBe(nil)
			expect(WordlessCues.observe(statusFirst, "Playing", "Alive")).toBe(1)

			local phaseFirst = WordlessCues.newCounter()
			expect(WordlessCues.observe(phaseFirst, "Playing", nil)).toBe(nil)
			expect(WordlessCues.observe(phaseFirst, "Playing", "Alive")).toBe(1)
		end)

		it("counts each round only once, even when it's seen again or the player is knocked out", function()
			local counter = WordlessCues.newCounter()
			expect(WordlessCues.observe(counter, "Playing", "Alive")).toBe(1)
			expect(WordlessCues.observe(counter, "Playing", "Alive")).toBe(nil)
			expect(WordlessCues.observe(counter, "Playing", "Eliminated")).toBe(nil)
			expect(WordlessCues.observe(counter, "Playing", "Alive")).toBe(nil)
		end)

		it("counts the next round after Playing ends", function()
			local counter = WordlessCues.newCounter()
			WordlessCues.observe(counter, "Playing", "Alive")
			WordlessCues.observe(counter, "Results", nil)
			WordlessCues.observe(counter, "Lobby", nil)
			expect(WordlessCues.observe(counter, "Playing", "Alive")).toBe(2)
			WordlessCues.observe(counter, "Results", "Alive")
			expect(WordlessCues.observe(counter, "Playing", "Alive")).toBe(3)
			WordlessCues.observe(counter, "Results", nil)
			expect(WordlessCues.observe(counter, "Playing", "Alive")).toBe(4)
		end)

		it("doesn't count a round the player only watched (late joiner, no RoundStatus)", function()
			local counter = WordlessCues.newCounter()
			expect(WordlessCues.observe(counter, "Playing", nil)).toBe(nil)
			WordlessCues.observe(counter, "Results", nil)
			expect(WordlessCues.observe(counter, "Playing", "Alive")).toBe(1)
		end)

		it("ignores junk attribute values", function()
			local counter = WordlessCues.newCounter()
			expect(WordlessCues.observe(counter, 5, "Alive")).toBe(nil)
			expect(WordlessCues.observe(counter, "Playing", true)).toBe(nil)
			expect(WordlessCues.observe(counter, "Playing", "Alive")).toBe(1)
		end)
	end)

	describe("goalTag", function()
		it("names the tag of the part a round's goal is on", function()
			expect(WordlessCues.goalTag("SlipAndSlide")).toBe("SlipFinish")
		end)

		it("has no goal for rounds without a place to reach, or junk", function()
			expect(WordlessCues.goalTag("HotPotato")).toBe(nil)
			expect(WordlessCues.goalTag("RisingSoup")).toBe(nil)
			expect(WordlessCues.goalTag(nil)).toBe(nil)
			expect(WordlessCues.goalTag(42)).toBe(nil)
		end)
	end)

	describe("pickGoal", function()
		local function arenaWithGoal(): (Folder, Part)
			local arena = Instance.new("Folder")
			arena.Name = "SlipAndSlide"
			local goal = Instance.new("Part")
			goal.Parent = arena
			return arena, goal
		end

		it("picks the tagged part inside the round's own arena", function()
			local arena, goal = arenaWithGoal()
			local elsewhere = Instance.new("Part")
			expect(WordlessCues.pickGoal({ elsewhere, goal }, arena)).toBe(goal)
		end)

		it("has no goal while the arena isn't there (streaming), never a part from somewhere else", function()
			local _, goal = arenaWithGoal()
			local loose = Instance.new("Part")
			expect(WordlessCues.pickGoal({ loose, goal }, nil)).toBe(nil)
		end)

		it("has no goal while the goal part isn't there yet", function()
			local arena = Instance.new("Folder")
			expect(WordlessCues.pickGoal({}, arena)).toBe(nil)
			local notAPart = Instance.new("Folder")
			notAPart.Parent = arena
			expect(WordlessCues.pickGoal({ notAPart }, arena)).toBe(nil)
		end)
	end)

	describe("markerPose", function()
		local T = WordlessCues.Tuning

		it("pops in with an overshoot, then holds full size", function()
			expect(WordlessCues.markerPose(0, false).scale).toBe(0)
			expect(WordlessCues.markerPose(T.MarkerPopSeconds * 0.6, false).scale > 1).toBe(true)
			expect(WordlessCues.markerPose(T.MarkerPopSeconds, false).scale).toBeCloseTo(1, 5)
			expect(WordlessCues.markerPose(2, false).scale).toBe(1)
		end)

		it("bounces up toward the goal and never below its rest spot", function()
			for t = 0, T.MarkerSeconds, 0.05 do
				local offset = WordlessCues.markerPose(t, false).offset
				expect(offset <= 0 and offset >= -T.MarkerBouncePx).toBe(true)
			end
			local quarter = 0.5 / T.MarkerBouncesPerSecond
			expect(WordlessCues.markerPose(quarter, false).offset).toBeCloseTo(-T.MarkerBouncePx, 3)
		end)

		it("fades over its last moments and is done after MarkerSeconds", function()
			expect(WordlessCues.markerPose(1, false).transparency).toBe(0)
			expect(WordlessCues.markerPose(T.MarkerSeconds - 0.01, false).transparency > 0.9).toBe(true)
			expect(WordlessCues.markerPose(T.MarkerSeconds - 0.01, false).done).toBe(false)
			expect(WordlessCues.markerPose(T.MarkerSeconds, false).done).toBe(true)
		end)

		it("doesn't move or pop with reduced motion", function()
			local pose = WordlessCues.markerPose(0.1, true)
			expect(pose.scale).toBe(1)
			expect(pose.offset).toBe(0)
		end)
	end)

	describe("markerPlace", function()
		local screen = Vector2.new(800, 600)
		local edge = WordlessCues.Tuning.MarkerEdgePx

		it("sits on the goal, pointing down, when the goal is on screen", function()
			local at, rotation, onScreen = WordlessCues.markerPlace(Vector3.new(400, 300, 50), screen)
			expect(at).toEqual(Vector2.new(400, 300))
			expect(rotation).toBe(0)
			expect(onScreen).toBe(true)
		end)

		it("keeps inside the screen edge and turns toward a goal off to the right", function()
			local at, rotation, onScreen = WordlessCues.markerPlace(Vector3.new(1600, 300, 50), screen)
			expect(at.X).toBeCloseTo(800 - edge, 3)
			expect(at.Y).toBeCloseTo(300, 3)
			expect(rotation).toBeCloseTo(-90, 3)
			expect(onScreen).toBe(false)
		end)

		it("points down from the bottom edge at a goal below the screen", function()
			local at, rotation = WordlessCues.markerPlace(Vector3.new(400, 1400, 50), screen)
			expect(at.Y).toBeCloseTo(600 - edge, 3)
			expect(rotation).toBeCloseTo(0, 3)
		end)

		it("flips a goal behind the camera, so the marker points the way to turn", function()
			-- Behind the camera the projection lands mirrored: up the screen means down.
			local at, rotation = WordlessCues.markerPlace(Vector3.new(400, 100, -50), screen)
			expect(at.Y).toBeCloseTo(600 - edge, 3)
			expect(rotation).toBeCloseTo(0, 3)
		end)

		it("stays in the middle for a goal straight behind", function()
			local at = WordlessCues.markerPlace(Vector3.new(400, 300, -50), screen)
			expect(at.Y).toBeCloseTo(600 - edge, 3)
		end)
	end)

	describe("cueEnds", function()
		it("ends the cues when Playing ends or the player is out", function()
			expect(WordlessCues.cueEnds("Results", "Alive")).toBe(true)
			expect(WordlessCues.cueEnds("Playing", "Eliminated")).toBe(true)
			expect(WordlessCues.cueEnds("Playing", nil)).toBe(true)
			expect(WordlessCues.cueEnds("Playing", "Alive")).toBe(false)
		end)
	end)

	describe("inShoveReach", function()
		local reach = WordlessCues.Tuning.ShoveReachStuds
		local origin = Vector3.zero
		local look = Vector3.new(0, 0, -1)

		it("is in reach when someone stands in front within the shove's range plus a stud", function()
			expect(WordlessCues.inShoveReach(origin, look, { Vector3.new(0, 0, -(reach - 0.5)) })).toBe(true)
		end)

		it("isn't in reach past that, beside or behind the player", function()
			expect(WordlessCues.inShoveReach(origin, look, { Vector3.new(0, 0, -(reach + 1)) })).toBe(false)
			expect(WordlessCues.inShoveReach(origin, look, { Vector3.new(4, 0, 0) })).toBe(false)
			expect(WordlessCues.inShoveReach(origin, look, { Vector3.new(0, 0, 4) })).toBe(false)
			expect(WordlessCues.inShoveReach(origin, look, {})).toBe(false)
		end)

		it("ignores junk positions", function()
			expect(WordlessCues.inShoveReach(origin, look, { Vector3.new(0 / 0, 0, -3) })).toBe(false)
		end)
	end)

	describe("shouldPromptShove", function()
		local all = WordlessCues.forRound(1)

		it("prompts when someone is in reach in a cue round", function()
			expect(WordlessCues.shouldPromptShove(all, false, false, "Alive", true)).toBe(true)
		end)

		it("doesn't prompt when nobody is in reach", function()
			expect(WordlessCues.shouldPromptShove(all, false, false, "Alive", false)).toBe(false)
		end)

		it("prompts only once per round", function()
			expect(WordlessCues.shouldPromptShove(all, true, false, "Alive", true)).toBe(false)
		end)

		it("stops for good once the player has landed a shove", function()
			expect(WordlessCues.shouldPromptShove(all, false, true, "Alive", true)).toBe(false)
		end)

		it("doesn't prompt a player who is out", function()
			expect(WordlessCues.shouldPromptShove(all, false, false, "Eliminated", true)).toBe(false)
			expect(WordlessCues.shouldPromptShove(all, false, false, nil, true)).toBe(false)
		end)

		it("doesn't prompt after the cue rounds", function()
			expect(WordlessCues.shouldPromptShove(WordlessCues.forRound(4), false, false, "Alive", true)).toBe(false)
		end)
	end)

	describe("isCompetentShove", function()
		local hit = Instance.new("Model")

		it("counts the player's own shove only when it hit someone", function()
			expect(WordlessCues.isCompetentShove(7, hit, 7)).toBe(true)
		end)

		it("doesn't count a whiff or someone else's shove", function()
			expect(WordlessCues.isCompetentShove(7, nil, 7)).toBe(false)
			expect(WordlessCues.isCompetentShove(8, hit, 7)).toBe(false)
			expect(WordlessCues.isCompetentShove("7", hit, 7)).toBe(false)
			expect(WordlessCues.isCompetentShove(7, "not a model", 7)).toBe(false)
		end)
	end)

	describe("promptKind", function()
		it("pulses the button on touch, shows the R2 image on gamepad and the F key otherwise", function()
			expect(WordlessCues.promptKind(Enum.PreferredInput.Touch)).toBe("Rings")
			expect(WordlessCues.promptKind(Enum.PreferredInput.Gamepad)).toBe("Gamepad")
			expect(WordlessCues.promptKind(Enum.PreferredInput.KeyboardAndMouse)).toBe("Key")
			expect(WordlessCues.promptKind(nil)).toBe("Key")
		end)
	end)

	describe("ringPulses", function()
		it("pulses for as long as the PC key shows", function()
			local T = WordlessCues.Tuning
			local pulses = WordlessCues.ringPulses(false)
			expect(pulses * T.ShovePulseEvery >= T.ShovePromptSeconds).toBe(true)
			expect((pulses - 1) * T.ShovePulseEvery < T.ShovePromptSeconds).toBe(true)
		end)

		it("shows one still ring with reduced motion", function()
			expect(WordlessCues.ringPulses(true)).toBe(1)
		end)
	end)

	describe("shoveDelay", function()
		it("waits for the goal marker only when one is showing", function()
			expect(WordlessCues.shoveDelay(true)).toBe(WordlessCues.Tuning.MarkerSeconds)
			expect(WordlessCues.shoveDelay(false)).toBe(0)
		end)
	end)
end)
