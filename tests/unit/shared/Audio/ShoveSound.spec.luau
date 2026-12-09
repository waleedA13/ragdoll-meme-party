--!strict
-- How loud and how high the shove's sounds play, and who hears them as an onlooker.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ShoveSound = require(ReplicatedStorage.Shared.Audio.ShoveSound)
local SoundManifest = require(ReplicatedStorage.Shared.Audio.SoundManifest)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local Defs = SoundManifest.Defs
local Settings = SoundManifest.Settings

describe("ShoveSound.options", function()
	it("plays a tap quiet and high, a full charge loud and low", function()
		local tap = ShoveSound.options(0, true)
		local full = ShoveSound.options(1, true)
		expect(tap.volume).toBeCloseTo(0.6, 5)
		expect(tap.pitch).toBeCloseTo(1.15, 5)
		expect(full.volume).toBeCloseTo(1, 5)
		expect(full.pitch).toBeCloseTo(0.85, 5)
	end)

	it("plays other players' shoves at onlooker volume and the same pitch", function()
		local mine = ShoveSound.options(0.5, true)
		local theirs = ShoveSound.options(0.5, false)
		expect(theirs.volume).toBeCloseTo(mine.volume * Settings.onlookerVolume, 5)
		expect(theirs.pitch).toBeCloseTo(mine.pitch, 5)
	end)

	it("clamps strength outside 0..1", function()
		expect(ShoveSound.options(-3, true).volume).toBeCloseTo(0.6, 5)
		expect(ShoveSound.options(5, true).pitch).toBeCloseTo(0.85, 5)
	end)
end)

describe("ShoveSound.nameFor", function()
	it("plays your own shove under its own name and other players' under an onlooker name", function()
		for _, sound in { ShoveSound.HIT, ShoveSound.WHIFF } do
			expect(ShoveSound.nameFor(sound, true)).toBe(sound)
			local onlooker = ShoveSound.nameFor(sound, false)
			-- A separate name, so the onlookers' per-name cooldown and instance cap never drop or cut yours.
			expect(onlooker).never.toBe(sound)
			expect(Defs[onlooker]).never.toBeNil()
			expect(Defs[onlooker].layers).toEqual(Defs[sound].layers)
		end
	end)

	it("puts every onlooker sound below both of your own", function()
		for _, sound in { ShoveSound.HIT, ShoveSound.WHIFF } do
			local onlooker = Defs[ShoveSound.nameFor(sound, false)].priority or Settings.defaultPriority
			for _, own in { ShoveSound.HIT, ShoveSound.WHIFF } do
				expect(onlooker).toBeLessThan(Defs[own].priority or Settings.defaultPriority)
			end
		end
	end)
end)

describe("ShoveSound in a crowd", function()
	it("never holds more than half the touch voice cap, however many players shove", function()
		local total = 0
		for _, sound in { ShoveSound.HIT, ShoveSound.WHIFF } do
			for _, mine in { true, false } do
				local def = Defs[ShoveSound.nameFor(sound, mine)]
				total += (def.maxInstances or Settings.defaultMaxInstances) * #def.layers
			end
		end
		expect(total).toBeLessThanOrEqual(Settings.touchMaxVoices / 2)
	end)

	it("varies the pitch a little per play, never enough to mix up a tap and a full charge", function()
		for _, sound in { ShoveSound.HIT, ShoveSound.WHIFF } do
			local range = Defs[sound].layers[1].pitch or Settings.pitch
			expect(range.Min).toBeLessThan(1)
			expect(range.Max).toBeGreaterThan(1)
			local lowestTap = ShoveSound.options(0, true).pitch * range.Min
			local highestFull = ShoveSound.options(1, true).pitch * range.Max
			expect(lowestTap).toBeGreaterThan(highestFull)
		end
	end)
end)
