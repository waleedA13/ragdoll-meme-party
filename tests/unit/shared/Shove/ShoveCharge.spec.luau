--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local ShoveCharge = require(ReplicatedStorage.Shared.Shove.ShoveCharge)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local S = Config.Shove

describe("ShoveCharge", function()
	describe("press and release", function()
		it("sends how long the button was held", function()
			local charge = ShoveCharge.new()
			ShoveCharge.press(charge, 10)

			expect(ShoveCharge.release(charge, 10.4)).toBeCloseTo(0.4, 5)
		end)

		it("caps a long hold at MaxCharge", function()
			local charge = ShoveCharge.new()
			ShoveCharge.press(charge, 10)

			expect(ShoveCharge.release(charge, 10 + S.MaxCharge * 3)).toBe(S.MaxCharge)
		end)

		it("sends nothing for a release without a press", function()
			expect(ShoveCharge.release(ShoveCharge.new(), 10)).toBeNil()
		end)

		it("sends once per press", function()
			local charge = ShoveCharge.new()
			ShoveCharge.press(charge, 10)
			ShoveCharge.release(charge, 10.1)

			expect(ShoveCharge.release(charge, 10.2)).toBeNil()
		end)

		it("keeps the first press time when the press repeats", function()
			local charge = ShoveCharge.new()
			ShoveCharge.press(charge, 10)
			ShoveCharge.press(charge, 10.5)

			expect(ShoveCharge.release(charge, 11)).toBeCloseTo(1, 5)
		end)
	end)

	describe("cooldown", function()
		it("drops a release inside the cooldown, so spam taps don't reach the server", function()
			local charge = ShoveCharge.new()
			ShoveCharge.press(charge, 10)
			ShoveCharge.release(charge, 10.05)
			ShoveCharge.press(charge, 10.1)

			expect(ShoveCharge.release(charge, 10.2)).toBeNil()
			expect(ShoveCharge.isCharging(charge)).toBe(false)
		end)

		it("lets a hold that started in the cooldown fire once the cooldown is over", function()
			local charge = ShoveCharge.new()
			ShoveCharge.press(charge, 10)
			ShoveCharge.release(charge, 10)
			ShoveCharge.press(charge, 10.2)

			expect(ShoveCharge.release(charge, 11)).toBeCloseTo(0.8, 5)
		end)

		it("counts the cooldown from the last shove sent", function()
			local charge = ShoveCharge.new()
			expect(ShoveCharge.cooldownLeft(charge, 10)).toBe(0)

			ShoveCharge.press(charge, 10)
			ShoveCharge.release(charge, 10)

			expect(ShoveCharge.cooldownLeft(charge, 10)).toBeCloseTo(1, 5)
			expect(ShoveCharge.cooldownLeft(charge, 10 + S.CooldownSeconds / 2)).toBeCloseTo(0.5, 5)
			expect(ShoveCharge.cooldownLeft(charge, 10 + S.CooldownSeconds + 1e-6)).toBe(0)
		end)
	end)

	describe("fill", function()
		it("is 0 when not charging and rises to 1 at MaxCharge", function()
			local charge = ShoveCharge.new()
			expect(ShoveCharge.fill(charge, 10)).toBe(0)

			ShoveCharge.press(charge, 10)
			expect(ShoveCharge.fill(charge, 10 + S.MaxCharge / 2)).toBeCloseTo(0.5, 5)
			expect(ShoveCharge.fill(charge, 10 + S.MaxCharge * 2)).toBe(1)
		end)
	end)

	describe("cancel", function()
		it("drops a hold without sending, for a ragdoll or elimination mid-charge", function()
			local charge = ShoveCharge.new()
			ShoveCharge.press(charge, 10)
			ShoveCharge.cancel(charge)

			expect(ShoveCharge.isCharging(charge)).toBe(false)
			expect(ShoveCharge.release(charge, 11)).toBeNil()
			expect(ShoveCharge.cooldownLeft(charge, 11)).toBe(0)
		end)
	end)

	describe("canShove", function()
		it("is true only for an alive, standing player during Playing", function()
			expect(ShoveCharge.canShove("Playing", "Alive", false, true)).toBe(true)
		end)

		it("is false outside Playing", function()
			expect(ShoveCharge.canShove("Lobby", "Alive", false, true)).toBe(false)
			expect(ShoveCharge.canShove("Results", "Alive", false, true)).toBe(false)
			expect(ShoveCharge.canShove(nil, "Alive", false, true)).toBe(false)
		end)

		it("is false for eliminated players and late joiners", function()
			expect(ShoveCharge.canShove("Playing", "Eliminated", false, true)).toBe(false)
			expect(ShoveCharge.canShove("Playing", nil, false, true)).toBe(false)
		end)

		it("is false while ragdolled or dead", function()
			expect(ShoveCharge.canShove("Playing", "Alive", true, true)).toBe(false)
			expect(ShoveCharge.canShove("Playing", "Alive", false, false)).toBe(false)
		end)
	end)

	describe("strength", function()
		it("maps the server's charge to 0..1 and ignores junk", function()
			expect(ShoveCharge.strength(0)).toBe(0)
			expect(ShoveCharge.strength(S.MaxCharge / 2)).toBeCloseTo(0.5, 5)
			expect(ShoveCharge.strength(S.MaxCharge * 4)).toBe(1)
			expect(ShoveCharge.strength(0 / 0)).toBe(0)
			expect(ShoveCharge.strength("big")).toBe(0)
		end)
	end)
end)
