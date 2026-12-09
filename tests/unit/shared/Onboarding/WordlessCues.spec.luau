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

	describe("shouldPromptShove", function()
		local all = WordlessCues.forRound(1)
		local near = WordlessCues.Tuning.ShoveNearStuds - 1

		it("prompts when another player is near in a cue round", function()
			expect(WordlessCues.shouldPromptShove(all, false, false, near)).toBe(true)
		end)

		it("doesn't prompt when nobody is near enough", function()
			expect(WordlessCues.shouldPromptShove(all, false, false, WordlessCues.Tuning.ShoveNearStuds + 1)).toBe(
				false
			)
			expect(WordlessCues.shouldPromptShove(all, false, false, nil)).toBe(false)
			expect(WordlessCues.shouldPromptShove(all, false, false, 0 / 0)).toBe(false)
		end)

		it("prompts only once per round", function()
			expect(WordlessCues.shouldPromptShove(all, true, false, near)).toBe(false)
		end)

		it("stops for good once the player has shoved by themselves", function()
			expect(WordlessCues.shouldPromptShove(all, false, true, near)).toBe(false)
		end)

		it("doesn't prompt after the cue rounds", function()
			expect(WordlessCues.shouldPromptShove(WordlessCues.forRound(4), false, false, near)).toBe(false)
		end)
	end)
end)
