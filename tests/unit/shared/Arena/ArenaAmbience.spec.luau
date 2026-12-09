--!strict
-- Pure rules for the arenas' ambient life (#139): backdrop drift and pool splashes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ArenaAmbience = require(ReplicatedStorage.Shared.Arena.ArenaAmbience)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local T = ArenaAmbience.Tuning

describe("ArenaAmbience", function()
	describe("driftOffset", function()
		it("starts at rest and sways sideways by the amplitude at a quarter period", function()
			expect(ArenaAmbience.driftOffset(0, 20, 80, 0).Magnitude).toBeCloseTo(0, 5)
			local quarter = ArenaAmbience.driftOffset(20, 20, 80, 0)
			expect(quarter.X).toBeCloseTo(20, 5)
			expect(math.abs(quarter.Z)).toBeCloseTo(0, 5)
		end)

		it("never leaves the sway box, so a model stays near where the builder put it", function()
			for t = 0, 200, 0.37 do
				local o = ArenaAmbience.driftOffset(t, 30, 90, 0.4)
				expect(math.abs(o.X) <= 30 + 1e-6).toBe(true)
				expect(math.abs(o.Y) <= 30 * T.BobFraction + 1e-6).toBe(true)
			end
		end)

		it("moves slowly: under 3 studs a second at the default sway", function()
			local a = ArenaAmbience.driftOffset(0, T.DefaultAmplitude, T.DefaultPeriod, 0)
			local b = ArenaAmbience.driftOffset(1, T.DefaultAmplitude, T.DefaultPeriod, 0)
			expect((b - a).Magnitude < 3).toBe(true)
		end)

		it("stays at rest for junk input", function()
			expect(ArenaAmbience.driftOffset(5, 20, 0, 0)).toEqual(Vector3.zero)
			expect(ArenaAmbience.driftOffset(0 / 0, 20, 80, 0)).toEqual(Vector3.zero)
			expect(ArenaAmbience.driftOffset(5, math.huge, 80, 0)).toEqual(Vector3.zero)
		end)
	end)

	describe("poolOf", function()
		it("reads the top surface and the footprint of an unrotated pool", function()
			local pool = ArenaAmbience.poolOf(CFrame.new(0, 20, 600), Vector3.new(70, 4, 70))
			expect(pool.surfaceY).toBeCloseTo(22, 5)
			expect(pool.minX).toBeCloseTo(-35, 5)
			expect(pool.maxX).toBeCloseTo(35, 5)
			expect(pool.minZ).toBeCloseTo(565, 5)
			expect(pool.maxZ).toBeCloseTo(635, 5)
		end)

		it("uses the world bounds of a turned pool", function()
			local pool = ArenaAmbience.poolOf(CFrame.Angles(0, math.rad(90), 0), Vector3.new(10, 2, 40))
			expect(pool.maxX).toBeCloseTo(20, 4)
			expect(pool.maxZ).toBeCloseTo(5, 4)
		end)
	end)

	describe("crossedIn", function()
		local pool = ArenaAmbience.poolOf(CFrame.new(0, 20, 600), Vector3.new(70, 4, 70))
		local line = 22 + T.SplashLine

		it("splashes a root that drops through the line over the pool", function()
			expect(ArenaAmbience.crossedIn(pool, Vector3.new(0, line + 10, 600), Vector3.new(2, 25, 601))).toBe(true)
		end)

		it("splashes a fast fall that skips the line between two samples", function()
			expect(ArenaAmbience.crossedIn(pool, Vector3.new(0, 80, 600), Vector3.new(0, 23, 600))).toBe(true)
		end)

		it("ignores players standing or walking in the pool", function()
			expect(ArenaAmbience.crossedIn(pool, Vector3.new(0, 25, 600), Vector3.new(3, 25, 602))).toBe(false)
		end)

		it("ignores players going up, and drops that stay above the line", function()
			expect(ArenaAmbience.crossedIn(pool, Vector3.new(0, 25, 600), Vector3.new(0, line + 4, 600))).toBe(false)
			expect(ArenaAmbience.crossedIn(pool, Vector3.new(0, 90, 600), Vector3.new(0, line + 1, 600))).toBe(false)
		end)

		it("ignores falls beside the pool", function()
			expect(ArenaAmbience.crossedIn(pool, Vector3.new(60, 80, 600), Vector3.new(60, 23, 600))).toBe(false)
			expect(ArenaAmbience.crossedIn(pool, Vector3.new(0, 80, 700), Vector3.new(0, 23, 700))).toBe(false)
		end)
	end)

	describe("allow", function()
		it("lets one player splash once per cooldown", function()
			local limiter = ArenaAmbience.newLimiter()
			expect(ArenaAmbience.allow(limiter, 1, 10)).toBe(true)
			expect(ArenaAmbience.allow(limiter, 1, 10 + T.PlayerCooldown - 0.1)).toBe(false)
			expect(ArenaAmbience.allow(limiter, 1, 10 + T.PlayerCooldown)).toBe(true)
		end)

		it("caps splashes per second across all players", function()
			local limiter = ArenaAmbience.newLimiter()
			for id = 1, T.MaxPerSecond do
				expect(ArenaAmbience.allow(limiter, id, 5)).toBe(true)
			end
			expect(ArenaAmbience.allow(limiter, 99, 5.5)).toBe(false)
			expect(ArenaAmbience.allow(limiter, 99, 6.01)).toBe(true)
		end)

		it("forgets a player who left", function()
			local limiter = ArenaAmbience.newLimiter()
			ArenaAmbience.allow(limiter, 7, 1)
			ArenaAmbience.forget(limiter, 7)
			expect(limiter.last[7]).toBeNil()
		end)
	end)
end)
