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

	describe("hitFeel", function()
		it("keeps the shake the old position nudge had: visible on a tap, under 1 degree at full charge", function()
			-- The kit's shake is trauma squared: 0.12 peaked at 0.02 degrees in Studio, too small to see, and
			-- 0.5 only 0.15 on a single hit. 0.65 sits near 0.3 degrees (#41's tap), 1 peaked at 0.9.
			local tap = ShoveCharge.hitFeel(0)
			local full = ShoveCharge.hitFeel(1)
			expect(tap.shake).toBeCloseTo(0.65, 5)
			expect(full.shake).toBeCloseTo(1, 5)
			expect(tap.shakeSeconds).toBeGreaterThan(0)
			expect(full.shakeSeconds).toBeGreaterThanOrEqual(tap.shakeSeconds)
		end)

		it("gives a tap the kit's 0.06 s hit-stop, a little longer at full charge", function()
			expect(ShoveCharge.hitFeel(0).hitStop).toBeCloseTo(0.06, 5)
			local full = ShoveCharge.hitFeel(1).hitStop
			expect(full).toBeGreaterThan(0.06)
			expect(full).toBeLessThanOrEqual(0.09)
		end)

		it("grows the burst with the charge, as #41's burst did", function()
			-- ImpactBurst's scale sizes the flash, sparks, rings and light, never the particle count.
			expect(ShoveCharge.hitFeel(0).burstScale).toBeCloseTo(0.8, 5)
			expect(ShoveCharge.hitFeel(0.5).burstScale).toBeCloseTo(1.05, 5)
			expect(ShoveCharge.hitFeel(1).burstScale).toBeCloseTo(1.3, 5)
		end)

		it("plays the shake and hit-stop unless the player turned on Reduce Motion", function()
			expect(ShoveCharge.hitFeel(1).motion).toBe(true)
			expect(ShoveCharge.hitFeel(1, false).motion).toBe(true)
			expect(ShoveCharge.hitFeel(1, true).motion).toBe(false)
			-- The burst is not motion: it keeps its size under Reduce Motion.
			expect(ShoveCharge.hitFeel(1, true).burstScale).toBeCloseTo(1.3, 5)
		end)

		it("clamps a strength outside 0..1 or junk", function()
			expect(ShoveCharge.hitFeel(5).burstScale).toBeCloseTo(ShoveCharge.hitFeel(1).burstScale, 5)
			expect(ShoveCharge.hitFeel(0 / 0).burstScale).toBeCloseTo(ShoveCharge.hitFeel(0).burstScale, 5)
			expect(ShoveCharge.hitFeel(5).shake).toBeCloseTo(ShoveCharge.hitFeel(1).shake, 5)
			expect(ShoveCharge.hitFeel(-1).shake).toBeCloseTo(ShoveCharge.hitFeel(0).shake, 5)
			expect(ShoveCharge.hitFeel(0 / 0).shake).toBeCloseTo(ShoveCharge.hitFeel(0).shake, 5)
		end)
	end)

	describe("hitStops", function()
		it("never freezes your own character: its tracks replicate, so onlookers would see it twice", function()
			expect(ShoveCharge.hitStops(true, 5)).toBe(false)
			expect(ShoveCharge.hitStops(true, nil)).toBe(false)
		end)

		it("freezes another character in range", function()
			expect(ShoveCharge.hitStops(false, 5)).toBe(true)
			expect(ShoveCharge.hitStops(false, Config.Vfx.CullDistance)).toBe(true)
		end)

		it("skips another character past the VFX cull distance", function()
			expect(ShoveCharge.hitStops(false, Config.Vfx.CullDistance + 1)).toBe(false)
		end)

		it("freezes without a camera distance, and skips a junk distance", function()
			expect(ShoveCharge.hitStops(false, nil)).toBe(true)
			expect(ShoveCharge.hitStops(false, 0 / 0)).toBe(false)
		end)
	end)

	describe("hitPoint", function()
		it("puts the burst on the side of the target facing the shover, aimed along the push", function()
			local contact, direction = ShoveCharge.hitPoint(Vector3.new(0, 3, 0), Vector3.new(0, 3, -4))
			expect(direction).never.toBeNil()
			local dir = direction :: Vector3
			expect(dir.Z).toBeCloseTo(-1, 5)
			expect(dir.Magnitude).toBeCloseTo(1, 5)
			expect(contact.Z).toBeCloseTo(-4 + ShoveCharge.CONTACT_INSET, 5)
			expect(contact.Y).toBeCloseTo(3, 5)
		end)

		it("aims level even when the shover stands higher or lower", function()
			local _, direction = ShoveCharge.hitPoint(Vector3.new(0, 10, 0), Vector3.new(3, 3, 0))
			local dir = direction :: Vector3
			expect(dir.Y).toBe(0)
			expect(dir.X).toBeCloseTo(1, 5)
		end)

		it("falls back to the target's centre and no direction without a usable shover", function()
			local target = Vector3.new(1, 2, 3)
			local contact, direction = ShoveCharge.hitPoint(nil, target)
			expect(contact).toEqual(target)
			expect(direction).toBeNil()
			local onTop, none = ShoveCharge.hitPoint(Vector3.new(1, 8, 3), target)
			expect(onTop).toEqual(target)
			expect(none).toBeNil()
			local _, bad = ShoveCharge.hitPoint(Vector3.new(0 / 0, 0, 0), target)
			expect(bad).toBeNil()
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
