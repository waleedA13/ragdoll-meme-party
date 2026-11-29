--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local ShoveRules = require(ReplicatedStorage.Shared.Shove.ShoveRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local S = Config.Shove

describe("ShoveRules", function()
	describe("charge", function()
		it("keeps a charge inside 0..MaxCharge unchanged", function()
			expect(ShoveRules.charge(0)).toBe(0)
			expect(ShoveRules.charge(S.MaxCharge / 2)).toBe(S.MaxCharge / 2)
		end)

		it("clamps huge and negative charges", function()
			expect(ShoveRules.charge(1e12)).toBe(S.MaxCharge)
			expect(ShoveRules.charge(-5)).toBe(0)
		end)

		it("rejects NaN, infinities and anything that isn't a number", function()
			expect(ShoveRules.charge(0 / 0)).toBeNil()
			expect(ShoveRules.charge(math.huge)).toBeNil()
			expect(ShoveRules.charge(-math.huge)).toBeNil()
			expect(ShoveRules.charge("1")).toBeNil()
			expect(ShoveRules.charge(nil)).toBeNil()
			expect(ShoveRules.charge({ 1 })).toBeNil()
			expect(ShoveRules.charge(Vector3.one)).toBeNil()
		end)
	end)

	describe("isOnCooldown", function()
		it("is ready if never used", function()
			expect(ShoveRules.isOnCooldown(nil, 100)).toBe(false)
		end)

		it("is on cooldown until CooldownSeconds have passed", function()
			-- Base time 0 keeps the sums exact (100.6 - 100 is a hair under 0.6 in floating point).
			expect(ShoveRules.isOnCooldown(0, 0)).toBe(true)
			expect(ShoveRules.isOnCooldown(0, S.CooldownSeconds - 0.01)).toBe(true)
			expect(ShoveRules.isOnCooldown(0, S.CooldownSeconds)).toBe(false)
		end)
	end)

	describe("allowRequest", function()
		it("allows MaxRequestsPerSecond in one second, then drops the rest", function()
			local limit = ShoveRules.newLimit()
			for i = 1, S.MaxRequestsPerSecond do
				expect(ShoveRules.allowRequest(limit, 10 + i * 0.001)).toBe(true)
			end
			expect(ShoveRules.allowRequest(limit, 10.5)).toBe(false)
		end)

		it("allows requests again in the next second", function()
			local limit = ShoveRules.newLimit()
			for _ = 1, 100 do
				ShoveRules.allowRequest(limit, 10)
			end
			expect(ShoveRules.allowRequest(limit, 11)).toBe(true)
		end)

		it("lets at most MaxRequestsPerSecond through when spammed 100 times a second", function()
			local limit = ShoveRules.newLimit()
			local allowed = 0
			for i = 0, 99 do
				if ShoveRules.allowRequest(limit, 20 + i / 100) then
					allowed += 1
				end
			end
			expect(allowed).toBe(S.MaxRequestsPerSecond)
		end)
	end)

	describe("impulse", function()
		local forward = Vector3.new(0, 0, -1)

		it("pushes along the flat direction plus a lift, weakest at zero charge", function()
			local v = ShoveRules.impulse(forward, 0)

			expect(math.abs(v.Z + S.MinHorizontal) < 1e-3).toBe(true)
			expect(math.abs(v.Y - S.MinLift) < 1e-3).toBe(true)
			expect(math.abs(v.X) < 1e-3).toBe(true)
		end)

		it("is strongest at full charge", function()
			local v = ShoveRules.impulse(forward, S.MaxCharge)

			expect(math.abs(v.Z + S.MaxHorizontal) < 1e-3).toBe(true)
			expect(math.abs(v.Y - S.MaxLift) < 1e-3).toBe(true)
		end)

		it("ignores the height of the direction, so a shove never pushes into the floor", function()
			local v = ShoveRules.impulse(Vector3.new(0, -5, -1), 0)

			expect(math.abs(v.Y - S.MinLift) < 1e-3).toBe(true)
			expect(math.abs(v.Z + S.MinHorizontal) < 1e-3).toBe(true)
		end)
	end)

	describe("ragdolls", function()
		it("ragdolls only a full charge", function()
			expect(ShoveRules.ragdolls(S.MaxCharge)).toBe(true)
			expect(ShoveRules.ragdolls(S.MaxCharge * 0.99)).toBe(false)
			expect(ShoveRules.ragdolls(0)).toBe(false)
		end)
	end)

	describe("pickTarget", function()
		local origin = Vector3.zero
		local look = Vector3.new(0, 0, -1)

		local function at(id: string, x: number, y: number, z: number)
			return { id = id, position = Vector3.new(x, y, z) }
		end

		it("picks the nearest target in front, in range and in the cone", function()
			local picked = ShoveRules.pickTarget(origin, look, {
				at("far", 0, 0, -(S.Range - 0.5)),
				at("near", 0, 0, -3),
			})
			expect(picked).toBe("near")
		end)

		it("ignores targets out of range", function()
			expect(ShoveRules.pickTarget(origin, look, { at("out", 0, 0, -(S.Range + 0.5)) })).toBeNil()
		end)

		it("ignores targets behind or beside the shover", function()
			expect(ShoveRules.pickTarget(origin, look, { at("behind", 0, 0, 3) })).toBeNil()
			expect(ShoveRules.pickTarget(origin, look, { at("beside", 3, 0, 0) })).toBeNil()
		end)

		it("accepts a target just inside the cone and rejects one just outside", function()
			local half = math.rad(S.ConeHalfAngle)
			local inside = math.rad(S.ConeHalfAngle - 2)
			local outside = half + math.rad(2)
			local d = 4

			expect(ShoveRules.pickTarget(origin, look, {
				at("in", math.sin(inside) * d, 0, -math.cos(inside) * d),
			})).toBe("in")
			expect(ShoveRules.pickTarget(origin, look, {
				at("out", math.sin(outside) * d, 0, -math.cos(outside) * d),
			})).toBeNil()
		end)

		it("judges the cone on the flat ground, so a target on a step below still counts", function()
			expect(ShoveRules.pickTarget(origin, look, { at("below", 0, -3, -3) })).toBe("below")
		end)

		it("whiffs with no candidates", function()
			expect(ShoveRules.pickTarget(origin, look, {})).toBeNil()
		end)

		it("ignores candidates at NaN positions", function()
			local nan = 0 / 0
			expect(ShoveRules.pickTarget(origin, look, { at("nan", nan, 0, -2) })).toBeNil()
		end)
	end)
end)

return nil
