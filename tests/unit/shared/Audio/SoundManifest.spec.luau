--!strict
-- The audio manifest: every sound the game can play, with where each real id came from.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SoundManifest = require(ReplicatedStorage.Shared.Audio.SoundManifest)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("SoundManifest", function()
	it("passes its own check: every real id has a source, every rolloff and bus exists", function()
		expect(SoundManifest.check(SoundManifest.Defs)).toEqual({})
	end)

	it("has the knockout sound, the first one wired end to end", function()
		local knockout = SoundManifest.Defs.Knockout
		expect(knockout).never.toBeNil()
		expect(#knockout.layers).toBeGreaterThan(0)
	end)

	it("has the shove's hit and whiff (#169) with their Group-owned ids and a source", function()
		local expected: { [string]: string } =
			{ ShoveHit = "rbxassetid://75323108129454", ShoveWhiff = "rbxassetid://119296089069301" }
		for name, id in expected do
			local def = SoundManifest.Defs[name]
			expect(def).never.toBeNil()
			expect(def.layers[1].ids).toEqual({ id })
			expect(def.layers[1].source).toMatch("Risotto Games")
		end
	end)

	it("gives the shove sounds a small pitch range of their own, narrower than the kit's default", function()
		for _, name in { "ShoveHit", "ShoveWhiff" } do
			local pitch = SoundManifest.Defs[name].layers[1].pitch
			expect(pitch).never.toBeNil()
			local range = pitch :: NumberRange
			expect(range.Max - range.Min).toBeGreaterThan(0)
			expect(range.Max - range.Min).toBeLessThan(
				SoundManifest.Settings.pitch.Max - SoundManifest.Settings.pitch.Min
			)
		end
	end)

	it("ships the knockout sound with real, sourced ids in every layer (no placeholders left)", function()
		for i, layer in SoundManifest.Defs.Knockout.layers do
			expect(#layer.ids).toBeGreaterThan(0)
			for _, id in layer.ids do
				expect(`layer {i}: {id} real={SoundManifest.isRealId(id)}`).toBe(`layer {i}: {id} real=true`)
			end
			expect(layer.source).toEqual(expect.any("string"))
		end
	end)

	-- Other players' knockouts play 2D (their body is teleported to the pad in the same server frame, so their
	-- position can't be trusted), quieter, pop only, and throttled so a crowd of them reads as a couple of pops.
	it("has a quieter, throttled, 2D KnockoutOther for other players' knockouts", function()
		local own = SoundManifest.Defs.Knockout
		local other = SoundManifest.Defs.KnockoutOther
		expect(other).never.toBeNil()
		expect(other.rolloff).toBeNil()
		expect(#other.layers).toBe(1)
		expect(other.layers[1].delay).toBeNil()
		expect(other.layers[1].rolloff).toBeNil()
		expect(other.cooldown).toBeGreaterThanOrEqual(0.15)
		expect(other.maxInstances).toBeLessThanOrEqual(2)
		expect(other.priority).toBeLessThan(own.priority :: number)
		expect(other.layers[1].volume).toBeLessThan(own.layers[1].volume :: number)
		expect(other.layers[1].source).toEqual(expect.any("string"))
	end)

	-- The UI kit's old SoundGroup ran at the default volume 0.5; the UI bus keeps that so clicks stay as loud.
	it("keeps the UI bus at 0.5, the UI kit's level before it moved onto the bus", function()
		expect(SoundManifest.BusBase.UI).toBe(0.5)
	end)

	it("plays your own Knockout 2D: no rolloff on the def or its layers", function()
		local own = SoundManifest.Defs.Knockout
		expect(own.rolloff).toBeNil()
		for _, layer in own.layers do
			expect(layer.rolloff).toBeNil()
		end
	end)

	it("treats placeholders and empty strings as not real", function()
		expect(SoundManifest.isRealId(SoundManifest.PLACEHOLDER)).toBe(false)
		expect(SoundManifest.isRealId("")).toBe(false)
		expect(SoundManifest.isRealId("rbxassetid://123")).toBe(true)
	end)

	it("reports a real id with no source", function()
		local problems = SoundManifest.check({
			Test = { layers = { { ids = { "rbxassetid://123" }, search = "thing" } } },
		})
		expect(#problems).toBe(1)
		expect(problems[1]).toMatch("source")
	end)

	it("reports an unknown rolloff preset and an unknown bus", function()
		local problems = SoundManifest.check({
			Test = { rolloff = "huge", group = "Radio", layers = { { ids = { SoundManifest.PLACEHOLDER } } } },
		})
		expect(#problems).toBe(2)
	end)

	it("reports a def with no layers", function()
		expect(#SoundManifest.check({ Empty = { layers = {} } })).toBe(1)
	end)
end)
