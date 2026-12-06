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

			local window = S.CooldownSeconds + ShoveCharge.CLIENT_MARGIN
			expect(ShoveCharge.cooldownLeft(charge, 10)).toBeCloseTo(1, 5)
			expect(ShoveCharge.cooldownLeft(charge, 10 + window / 2)).toBeCloseTo(0.5, 5)
			expect(ShoveCharge.cooldownLeft(charge, 10 + window + 1e-6)).toBe(0)
		end)

		it("waits a little past the server's cooldown, so a late earlier request can't get this one dropped", function()
			expect(ShoveCharge.CLIENT_MARGIN).toBeGreaterThan(0)
			local charge = ShoveCharge.new()
			ShoveCharge.press(charge, 10)
			ShoveCharge.release(charge, 10)

			-- Just past the server's 0.6 s: still cooling down on the client, nothing sent.
			ShoveCharge.press(charge, 10.3)
			expect(ShoveCharge.cooldownLeft(charge, 10 + S.CooldownSeconds + 1e-3)).toBeGreaterThan(0)
			expect(ShoveCharge.release(charge, 10 + S.CooldownSeconds + 1e-3)).toBeNil()

			-- Past the margin too: sent.
			ShoveCharge.press(charge, 10.3)
			expect(ShoveCharge.release(charge, 10 + S.CooldownSeconds + ShoveCharge.CLIENT_MARGIN + 1e-3)).never.toBeNil()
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

	describe("effectsScale", function()
		it("cuts effects back on a touch device left on Automatic graphics", function()
			expect(ShoveCharge.effectsScale(0, true)).toBe(ShoveCharge.TOUCH_EFFECTS)
			expect(ShoveCharge.TOUCH_EFFECTS).toBeLessThan(1)
		end)

		it("plays full effects on Automatic graphics with a keyboard, mouse or gamepad", function()
			expect(ShoveCharge.effectsScale(0, false)).toBe(1)
		end)

		it("follows a graphics level the player picked, between 0.4 and 1", function()
			expect(ShoveCharge.effectsScale(10, true)).toBe(1)
			expect(ShoveCharge.effectsScale(5, false)).toBeCloseTo(0.5, 5)
			expect(ShoveCharge.effectsScale(1, false)).toBe(0.4)
		end)

		it("treats an unreadable level as Automatic", function()
			expect(ShoveCharge.effectsScale(nil, true)).toBe(ShoveCharge.TOUCH_EFFECTS)
			expect(ShoveCharge.effectsScale(0 / 0, false)).toBe(1)
		end)
	end)

	describe("shake", function()
		it("fades out over SHAKE_SECONDS", function()
			local shake = ShoveCharge.addShake(nil, 0.4, 10)
			expect(ShoveCharge.shakeAt(shake, 10)).toBeCloseTo(0.4, 5)
			expect(ShoveCharge.shakeAt(shake, 10 + ShoveCharge.SHAKE_SECONDS / 2)).toBeCloseTo(0.2, 5)
			expect(ShoveCharge.shakeAt(shake, 10 + ShoveCharge.SHAKE_SECONDS + 1e-6)).toBe(0)
		end)

		it("runs one shake at a time and never ends a stronger one early", function()
			local first = ShoveCharge.addShake(nil, 0.4, 10)
			-- A weaker second shake right after keeps the first running to its end.
			local both = ShoveCharge.addShake(first, 0.1, 10.02)
			expect(ShoveCharge.shakeAt(both, 10.1)).toBeCloseTo(ShoveCharge.shakeAt(first, 10.1), 5)
			-- A stronger one, or one arriving as the first fades, takes over from its own start.
			local late = ShoveCharge.addShake(first, 0.3, 10 + ShoveCharge.SHAKE_SECONDS * 0.8)
			expect(ShoveCharge.shakeAt(late, 10 + ShoveCharge.SHAKE_SECONDS * 0.8)).toBeCloseTo(0.3, 5)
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
