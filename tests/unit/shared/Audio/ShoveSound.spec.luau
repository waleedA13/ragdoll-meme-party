--!strict
-- How loud and how high the shove's sounds play, and who hears them as an onlooker.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ShoveSound = require(ReplicatedStorage.Shared.Audio.ShoveSound)
local SoundManifest = require(ReplicatedStorage.Shared.Audio.SoundManifest)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("ShoveSound.options", function()
	it("plays a tap quiet and high, a full charge loud and low", function()
		local tap = ShoveSound.options(0, true)
		local full = ShoveSound.options(1, true)
		expect(tap.volume).toBeCloseTo(0.6, 5)
		expect(tap.pitch).toBeCloseTo(1.15, 5)
		expect(full.volume).toBeCloseTo(1, 5)
		expect(full.pitch).toBeCloseTo(0.85, 5)
	end)

	it("keeps your own shove at the def's priority", function()
		expect(ShoveSound.options(0.5, true).priority).toBeNil()
	end)

	it("plays other players' shoves at onlooker volume and a lower priority", function()
		local mine = ShoveSound.options(0.5, true)
		local theirs = ShoveSound.options(0.5, false)
		expect(theirs.volume).toBeCloseTo(mine.volume * SoundManifest.Settings.onlookerVolume, 5)
		expect(theirs.pitch).toBeCloseTo(mine.pitch, 5)
		expect(theirs.priority).toBe(ShoveSound.ONLOOKER_PRIORITY)
	end)

	it("clamps strength outside 0..1", function()
		expect(ShoveSound.options(-3, true).volume).toBeCloseTo(0.6, 5)
		expect(ShoveSound.options(5, true).pitch).toBeCloseTo(0.85, 5)
	end)
end)

describe("ShoveSound names", function()
	it("names sounds that exist in the manifest", function()
		expect(SoundManifest.Defs[ShoveSound.HIT]).never.toBeNil()
		expect(SoundManifest.Defs[ShoveSound.WHIFF]).never.toBeNil()
	end)

	it("puts onlookers below both of the shove's own priorities", function()
		for _, name in { ShoveSound.HIT, ShoveSound.WHIFF } do
			local priority = SoundManifest.Defs[name].priority or SoundManifest.Settings.defaultPriority
			expect(ShoveSound.ONLOOKER_PRIORITY).toBeLessThan(priority)
		end
	end)
end)
