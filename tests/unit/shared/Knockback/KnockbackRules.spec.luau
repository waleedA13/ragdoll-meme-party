--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local KnockbackRules = require(ReplicatedStorage.Shared.Knockback.KnockbackRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local MAX = Config.Knockback.MaxImpulse
local IMMUNITY = Config.Knockback.ImmunitySeconds

local function near(a: Vector3, b: Vector3)
	expect((a - b).Magnitude < 1e-3).toBe(true)
end

describe("KnockbackRules", function()
	describe("resolve", function()
		it("keeps an impulse under the limit unchanged", function()
			local v = Vector3.new(10, 20, 0)
			near(KnockbackRules.resolve(v) :: Vector3, v)
		end)

		it("clamps an impulse over the limit to the limit, keeping its direction", function()
			local out = KnockbackRules.resolve(Vector3.new(0, 0, MAX * 10)) :: Vector3

			near(out, Vector3.new(0, 0, MAX))
		end)

		it("scales by the multiplier before clamping", function()
			near(KnockbackRules.resolve(Vector3.new(10, 0, 0), 2) :: Vector3, Vector3.new(20, 0, 0))
			near(KnockbackRules.resolve(Vector3.new(MAX, 0, 0), 3) :: Vector3, Vector3.new(MAX, 0, 0))
		end)

		it("rejects NaN and infinite impulses", function()
			local nan = 0 / 0
			expect(KnockbackRules.resolve(Vector3.new(nan, 0, 0))).toBeNil()
			expect(KnockbackRules.resolve(Vector3.new(0, math.huge, 0))).toBeNil()
			expect(KnockbackRules.resolve(Vector3.new(0, 0, -math.huge))).toBeNil()
		end)

		it("rejects a zero impulse", function()
			expect(KnockbackRules.resolve(Vector3.zero)).toBeNil()
		end)

		it("rejects a negative, zero, NaN or infinite multiplier", function()
			local v = Vector3.new(10, 0, 0)
			expect(KnockbackRules.resolve(v, -1)).toBeNil()
			expect(KnockbackRules.resolve(v, 0)).toBeNil()
			expect(KnockbackRules.resolve(v, 0 / 0)).toBeNil()
			expect(KnockbackRules.resolve(v, math.huge)).toBeNil()
		end)
	end)

	describe("isImmune", function()
		it("is not immune if never hit", function()
			expect(KnockbackRules.isImmune(nil, 100)).toBe(false)
		end)

		it("is immune right after a hit, including the same frame", function()
			expect(KnockbackRules.isImmune(100, 100)).toBe(true)
			expect(KnockbackRules.isImmune(100, 100 + IMMUNITY - 0.01)).toBe(true)
		end)

		it("is no longer immune once the window has passed", function()
			expect(KnockbackRules.isImmune(100, 100 + IMMUNITY)).toBe(false)
		end)
	end)
end)

return nil
