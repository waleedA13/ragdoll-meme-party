--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SpectateRules = require(ReplicatedStorage.Shared.Spectate.SpectateRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("SpectateRules", function()
	describe("mode", function()
		it("spectates with the ELIMINATED banner once the player is out", function()
			expect(SpectateRules.mode("Eliminated", "Playing", 3)).toBe("Eliminated")
		end)

		it("is off while the player is alive", function()
			expect(SpectateRules.mode("Alive", "Playing", 3)).toBe("Off")
		end)

		it("lets a late joiner watch the round without telling them they lost", function()
			expect(SpectateRules.mode(nil, "Playing", 2)).toBe("Watching")
		end)

		it("is off outside a round, even when the status has not cleared yet", function()
			expect(SpectateRules.mode(nil, "Lobby", 0)).toBe("Off")
			expect(SpectateRules.mode(nil, "Results", 0)).toBe("Off")
			expect(SpectateRules.mode("Eliminated", "Results", 1)).toBe("Off")
		end)

		it("gives a late joiner nothing to watch when nobody is alive", function()
			expect(SpectateRules.mode(nil, "Playing", 0)).toBe("Off")
			expect(SpectateRules.mode(nil, "Playing", nil)).toBe("Off")
		end)

		it("treats a junk status like no status", function()
			expect(SpectateRules.mode(42 :: any, "Playing", 2)).toBe("Watching")
		end)
	end)

	describe("cycle", function()
		it("moves forward and back, wrapping at both ends", function()
			local options = { "a", "b", "c" }
			expect(SpectateRules.cycle(options, "a", 1)).toBe("b")
			expect(SpectateRules.cycle(options, "c", 1)).toBe("a")
			expect(SpectateRules.cycle(options, "a", -1)).toBe("c")
		end)

		it("starts at the first option when nothing is watched yet", function()
			expect(SpectateRules.cycle({ "a", "b" }, nil, 1)).toBe("a")
			expect(SpectateRules.cycle({ "a", "b" }, "gone", -1)).toBe("a")
		end)

		it("returns nil when there is nothing to watch", function()
			expect(SpectateRules.cycle({}, "a", 1)).toBe(nil)
		end)
	end)

	describe("keep", function()
		it("keeps watching someone who is still in", function()
			expect(SpectateRules.keep({ "a", "b" }, "b")).toBe("b")
		end)

		it("switches to the first option when the watched player is out or left", function()
			expect(SpectateRules.keep({ "a", "b" }, "gone")).toBe("a")
			expect(SpectateRules.keep({ "a", "b" }, nil)).toBe("a")
			expect(SpectateRules.keep({}, "gone")).toBe(nil)
		end)
	end)

	describe("overview", function()
		it("looks down at the middle of the players from above and behind", function()
			local view = SpectateRules.overview({ Vector3.new(-10, 0, 0), Vector3.new(10, 0, 0) }) :: CFrame
			expect(view).never.toBe(nil)
			local toMiddle = (Vector3.zero - view.Position).Unit
			expect(view.LookVector:Dot(toMiddle)).toBeGreaterThan(0.999)
			expect(view.Position.Y).toBeGreaterThan(0)
		end)

		it("pulls back further when the players are spread out", function()
			local close = SpectateRules.overview({ Vector3.new(-5, 0, 0), Vector3.new(5, 0, 0) }) :: CFrame
			local far = SpectateRules.overview({ Vector3.new(-80, 0, 0), Vector3.new(80, 0, 0) }) :: CFrame
			expect(far.Position.Magnitude).toBeGreaterThan(close.Position.Magnitude)
		end)

		it("never sits closer than the minimum or further than the maximum", function()
			local one = SpectateRules.overview({ Vector3.new(0, 0, 0) }) :: CFrame
			local huge = SpectateRules.overview({ Vector3.new(-5000, 0, 0), Vector3.new(5000, 0, 0) }) :: CFrame
			expect(one.Position.Magnitude).toBeCloseTo(SpectateRules.OVERVIEW_MIN_DISTANCE, 3)
			expect(huge.Position.Magnitude).toBeCloseTo(SpectateRules.OVERVIEW_MAX_DISTANCE, 3)
		end)

		it("returns nil with no players to frame", function()
			expect(SpectateRules.overview({})).toBe(nil)
		end)
	end)
end)

return nil
