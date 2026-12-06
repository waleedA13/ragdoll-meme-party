--!strict
-- When the knockout sound plays and how loud.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local KnockoutSound = require(ReplicatedStorage.Shared.Audio.KnockoutSound)
local SoundManifest = require(ReplicatedStorage.Shared.Audio.SoundManifest)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("KnockoutSound", function()
	it("plays when a player goes from Alive to Eliminated", function()
		expect(KnockoutSound.isKnockout("Alive", "Eliminated")).toBe(true)
	end)

	it("stays quiet for a late joiner who starts out, a reset, or a repeat", function()
		expect(KnockoutSound.isKnockout(nil, "Eliminated")).toBe(false)
		expect(KnockoutSound.isKnockout("Eliminated", nil)).toBe(false)
		expect(KnockoutSound.isKnockout("Eliminated", "Eliminated")).toBe(false)
		expect(KnockoutSound.isKnockout(nil, "Alive")).toBe(false)
	end)

	it("plays your own knockout at full volume, other players' quieter", function()
		expect(KnockoutSound.volumeFor(true)).toBe(1)
		expect(KnockoutSound.volumeFor(false)).toBe(SoundManifest.Settings.onlookerVolume)
		expect(SoundManifest.Settings.onlookerVolume).toBeLessThan(1)
	end)
end)
