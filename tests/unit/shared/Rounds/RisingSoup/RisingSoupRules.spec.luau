--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local RisingSoupRules = require(ReplicatedStorage.Shared.Rounds.RisingSoup.RisingSoupRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local CONFIG: RisingSoupRules.Config = {
	RiseEverySeconds = 10,
	RiseStepStuds = 3,
	RiseSeconds = 2,
	SinkStudsPerSecond = 1,
	MaxSinkStuds = 6,
	RecoverStudsPerSecond = 2,
	MaxTiltDegrees = 15,
	TiltDegreesPerSecond = 30,
	StandHeight = 6,
	EdgeMargin = 1,
}

local PLATFORM_SIZE = Vector3.new(10, 2, 10)

describe("RisingSoupRules rise schedule", function()
	it("stays at the start level until the first rise", function()
		expect(RisingSoupRules.levelAt(CONFIG, 5, 0)).toBe(5)
		expect(RisingSoupRules.levelAt(CONFIG, 5, 9.9)).toBe(5)
		expect(RisingSoupRules.levelAt(CONFIG, 5, -1)).toBe(5)
	end)

	it("rises one step smoothly over RiseSeconds, every RiseEverySeconds", function()
		expect(RisingSoupRules.levelAt(CONFIG, 5, 10)).toBe(5)
		expect(RisingSoupRules.levelAt(CONFIG, 5, 11)).toBeCloseTo(6.5)
		expect(RisingSoupRules.levelAt(CONFIG, 5, 12)).toBe(8)
		expect(RisingSoupRules.levelAt(CONFIG, 5, 19.9)).toBe(8)
		expect(RisingSoupRules.levelAt(CONFIG, 5, 21)).toBeCloseTo(9.5)
		expect(RisingSoupRules.levelAt(CONFIG, 5, 35)).toBe(14)
	end)

	it("gives the level the soup is at or rising to", function()
		expect(RisingSoupRules.targetLevelAt(CONFIG, 5, 9.9)).toBe(5)
		expect(RisingSoupRules.targetLevelAt(CONFIG, 5, 10)).toBe(8)
		expect(RisingSoupRules.targetLevelAt(CONFIG, 5, 11)).toBe(8)
		expect(RisingSoupRules.targetLevelAt(CONFIG, 5, 20.5)).toBe(11)
	end)

	it("gives the server time the next rise starts", function()
		expect(RisingSoupRules.nextRiseAt(CONFIG, 100, 100)).toBe(110)
		expect(RisingSoupRules.nextRiseAt(CONFIG, 100, 109.9)).toBe(110)
		expect(RisingSoupRules.nextRiseAt(CONFIG, 100, 110)).toBe(120)
		expect(RisingSoupRules.nextRiseAt(CONFIG, 100, 125)).toBe(130)
	end)
end)

describe("RisingSoupRules.isUnder", function()
	it("is true only when the root is below the surface", function()
		expect(RisingSoupRules.isUnder(4.9, 5)).toBe(true)
		expect(RisingSoupRules.isUnder(5, 5)).toBe(false)
		expect(RisingSoupRules.isUnder(8, 5)).toBe(false)
	end)
end)

describe("RisingSoupRules.isOnPlatform", function()
	-- Offsets are the root's position in the platform's own space (centre of the part).
	it("counts a root above the top within StandHeight", function()
		expect(RisingSoupRules.isOnPlatform(CONFIG, Vector3.new(0, 4, 0), PLATFORM_SIZE)).toBe(true)
		expect(RisingSoupRules.isOnPlatform(CONFIG, Vector3.new(0, 7, 0), PLATFORM_SIZE)).toBe(true)
	end)

	it("doesn't count a root too high above the top (jumping) or below it", function()
		expect(RisingSoupRules.isOnPlatform(CONFIG, Vector3.new(0, 7.1, 0), PLATFORM_SIZE)).toBe(false)
		expect(RisingSoupRules.isOnPlatform(CONFIG, Vector3.new(0, 0.5, 0), PLATFORM_SIZE)).toBe(false)
	end)

	it("counts a root over the edge within EdgeMargin, and not past it", function()
		expect(RisingSoupRules.isOnPlatform(CONFIG, Vector3.new(5.9, 4, 0), PLATFORM_SIZE)).toBe(true)
		expect(RisingSoupRules.isOnPlatform(CONFIG, Vector3.new(0, 4, -5.9), PLATFORM_SIZE)).toBe(true)
		expect(RisingSoupRules.isOnPlatform(CONFIG, Vector3.new(6.1, 4, 0), PLATFORM_SIZE)).toBe(false)
		expect(RisingSoupRules.isOnPlatform(CONFIG, Vector3.new(0, 4, 6.1), PLATFORM_SIZE)).toBe(false)
	end)
end)

describe("RisingSoupRules.stepPlatform", function()
	it("sinks at SinkStudsPerSecond while someone stands on it, down to MaxSinkStuds", function()
		local platform = RisingSoupRules.newPlatform()
		RisingSoupRules.stepPlatform(CONFIG, platform, { Vector3.new(0, 4, 0) }, PLATFORM_SIZE, 2)
		expect(platform.depth).toBeCloseTo(2)
		RisingSoupRules.stepPlatform(CONFIG, platform, { Vector3.new(0, 4, 0) }, PLATFORM_SIZE, 10)
		expect(platform.depth).toBe(6)
	end)

	it("rises back at RecoverStudsPerSecond when empty, up to where it started", function()
		local platform = RisingSoupRules.newPlatform()
		platform.depth = 6
		RisingSoupRules.stepPlatform(CONFIG, platform, {}, PLATFORM_SIZE, 1)
		expect(platform.depth).toBeCloseTo(4)
		RisingSoupRules.stepPlatform(CONFIG, platform, {}, PLATFORM_SIZE, 10)
		expect(platform.depth).toBe(0)
	end)

	it("sinks no faster with more players on it", function()
		local platform = RisingSoupRules.newPlatform()
		local crowd = { Vector3.new(0, 4, 0), Vector3.new(1, 4, 0), Vector3.new(-1, 4, 0) }
		RisingSoupRules.stepPlatform(CONFIG, platform, crowd, PLATFORM_SIZE, 1)
		expect(platform.depth).toBeCloseTo(1)
	end)

	it("dips the side the players stand on, more as it sinks, at most TiltDegreesPerSecond", function()
		local platform = RisingSoupRules.newPlatform()
		platform.depth = 6
		-- At the +X edge of a fully sunk platform the target is the full 15 degrees; 0.25 s allows 7.5.
		RisingSoupRules.stepPlatform(CONFIG, platform, { Vector3.new(5, 4, 0) }, PLATFORM_SIZE, 0.25)
		expect(platform.dipX).toBeCloseTo(7.5)
		expect(platform.dipZ).toBeCloseTo(0)
		RisingSoupRules.stepPlatform(CONFIG, platform, { Vector3.new(5, 4, 0) }, PLATFORM_SIZE, 1)
		expect(platform.dipX).toBeCloseTo(15)
	end)

	it("dips toward the players' average position", function()
		local platform = RisingSoupRules.newPlatform()
		platform.depth = 6
		local players = { Vector3.new(-5, 4, 5), Vector3.new(-5, 4, 0) }
		RisingSoupRules.stepPlatform(CONFIG, platform, players, PLATFORM_SIZE, 10)
		expect(platform.dipX).toBeCloseTo(-15)
		expect(platform.dipZ).toBeCloseTo(7.5)
	end)

	it("levels out again when empty", function()
		local platform = RisingSoupRules.newPlatform()
		platform.depth = 6
		platform.dipX = 15
		platform.dipZ = -15
		RisingSoupRules.stepPlatform(CONFIG, platform, {}, PLATFORM_SIZE, 0.25)
		expect(platform.dipX).toBeCloseTo(7.5)
		expect(platform.dipZ).toBeCloseTo(-7.5)
		RisingSoupRules.stepPlatform(CONFIG, platform, {}, PLATFORM_SIZE, 1)
		expect(platform.dipX).toBe(0)
		expect(platform.dipZ).toBe(0)
	end)
end)

describe("RisingSoupRules.placements", function()
	local everyone = { "a", "b", "c", "d", "e" }

	it("places players in reverse order of going under", function()
		local outs =
			{ { player = "e", at = 1 }, { player = "d", at = 2 }, { player = "c", at = 3 }, { player = "b", at = 4 } }
		local places = RisingSoupRules.placements(everyone, outs, {})
		expect(places).toEqual({ a = 1, b = 2, c = 3, d = 4, e = 5 })
	end)

	it("lets players who go under in the same check share the best place still open", function()
		local outs =
			{ { player = "e", at = 1 }, { player = "c", at = 2 }, { player = "d", at = 2 }, { player = "b", at = 3 } }
		local places = RisingSoupRules.placements(everyone, outs, {})
		expect(places).toEqual({ a = 1, b = 2, c = 3, d = 3, e = 5 })
	end)

	it("gives 1st to every last player who goes under together", function()
		local outs = {
			{ player = "e", at = 1 },
			{ player = "d", at = 2 },
			{ player = "a", at = 3 },
			{ player = "b", at = 3 },
			{ player = "c", at = 3 },
		}
		local places = RisingSoupRules.placements(everyone, outs, {})
		expect(places).toEqual({ a = 1, b = 1, c = 1, d = 4, e = 5 })
	end)

	it("gives every survivor at the timer a shared 1st", function()
		local outs = { { player = "e", at = 1 }, { player = "d", at = 2 } }
		local places = RisingSoupRules.placements(everyone, outs, {})
		expect(places).toEqual({ a = 1, b = 1, c = 1, d = 4, e = 5 })
	end)

	it("drops players who left, without taking a place", function()
		local outs = { { player = "e", at = 1 }, { player = "d", at = 2 } }
		local places = RisingSoupRules.placements(everyone, outs, { b = true, e = true })
		expect(places).toEqual({ a = 1, c = 1, d = 3 })
	end)

	it("drops a player who went under and then left", function()
		local outs = { { player = "c", at = 1 }, { player = "b", at = 2 } }
		local places = RisingSoupRules.placements({ "a", "b", "c" }, outs, { b = true })
		expect(places).toEqual({ a = 1, c = 2 })
	end)
end)

return nil
