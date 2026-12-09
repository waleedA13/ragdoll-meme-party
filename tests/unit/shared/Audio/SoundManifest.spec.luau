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
