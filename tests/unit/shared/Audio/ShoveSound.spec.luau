--!strict
-- How loud and how high the shove's sounds play, where they play, and who hears them as an onlooker.
-- The same defs run through the real kit in tests/unit/client/sfx/ShoveSfx.spec.luau.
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

	it("plays other players' shoves at the shove's own onlooker volume and the same pitch", function()
		local mine = ShoveSound.options(0.5, true)
		local theirs = ShoveSound.options(0.5, false)
		expect(theirs.volume).toBeCloseTo(mine.volume * ShoveSound.ONLOOKER_VOLUME, 5)
		expect(theirs.pitch).toBeCloseTo(mine.pitch, 5)
	end)

	it("keeps a stranger's loudest shove under your own quietest, volume jitter included", function()
		for _, sound in { ShoveSound.HIT, ShoveSound.WHIFF } do
			local layer = Defs[sound].layers[1]
			local onlookerLayer = Defs[ShoveSound.nameFor(sound, false)].layers[1]
			local jitter = layer.volumeJitter or Settings.volumeJitter
			local onlookerJitter = onlookerLayer.volumeJitter or Settings.volumeJitter
			local quietestOwn = ShoveSound.options(0, true).volume * (layer.volume or 0.5) * (1 - jitter)
			local loudestTheirs = ShoveSound.options(1, false).volume
				* (onlookerLayer.volume or 0.5)
				* (1 + onlookerJitter)
			expect(loudestTheirs).toBeLessThan(quietestOwn)
		end
	end)

	it("clamps strength outside 0..1", function()
		expect(ShoveSound.options(-3, true).volume).toBeCloseTo(0.6, 5)
		expect(ShoveSound.options(5, true).pitch).toBeCloseTo(0.85, 5)
	end)
end)

describe("ShoveSound.at", function()
	local spot = Vector3.new(4, 5, 6)

	it("plays your own shove 2D, with or without a position", function()
		local play, at = ShoveSound.at(true, spot)
		expect(play).toBe(true)
		expect(at).toBeNil()
		play, at = ShoveSound.at(true, nil)
		expect(play).toBe(true)
		expect(at).toBeNil()
	end)

	it("plays another player's shove where it happened", function()
		local play, at = ShoveSound.at(false, spot)
		expect(play).toBe(true)
		expect(at).toBe(spot)
	end)

	it("skips another player's shove with no position instead of playing it 2D", function()
		local play, at = ShoveSound.at(false, nil)
		expect(play).toBe(false)
		expect(at).toBeNil()
	end)
end)

describe("ShoveSound.nameFor", function()
	it("plays your own shove under its own name and other players' under an onlooker name", function()
		for _, sound in { ShoveSound.HIT, ShoveSound.WHIFF } do
			expect(ShoveSound.nameFor(sound, true)).toBe(sound)
			local onlooker = ShoveSound.nameFor(sound, false)
			-- A separate def, so the crowd has its own priority and instance cap, apart from yours.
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
				total += def.maxInstances or Settings.defaultMaxInstances
			end
		end
		expect(total).toBeLessThanOrEqual(Settings.touchMaxVoices / 2)
	end)

	it("varies the pitch by 5 % per play, never enough to mix up a tap and a full charge", function()
		for _, sound in { ShoveSound.HIT, ShoveSound.WHIFF } do
			local range = Defs[sound].layers[1].pitch or Settings.pitch
			expect(range.Min).toBeCloseTo(0.95, 5)
			expect(range.Max).toBeCloseTo(1.05, 5)
			local lowestTap = ShoveSound.options(0, true).pitch * range.Min
			local highestFull = ShoveSound.options(1, true).pitch * range.Max
			expect(lowestTap).toBeGreaterThan(highestFull)
		end
	end)

	it("plays a whiff well under a hit", function()
		local hit = Defs[ShoveSound.HIT].layers[1].volume or 0.5
		local whiff = Defs[ShoveSound.WHIFF].layers[1].volume or 0.5
		expect(whiff).toBeCloseTo(0.65, 5)
		expect(whiff).toBeLessThan(hit)
	end)
end)
