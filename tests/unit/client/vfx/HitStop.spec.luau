--!strict
-- Hit-stop: freeze animation tracks for a few frames, then put their speed back.
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local VfxCore = require(StarterPlayer.StarterPlayerScripts.Client.vfx.VfxCore)
local HitStop = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HitStop)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

-- A stand-in for an AnimationTrack: only the members HitStop uses.
local function fakeTrack(speed: number): any
	local track = { IsPlaying = true, Speed = speed }
	function track.AdjustSpeed(self: any, s: number)
		self.Speed = s
	end
	return track
end

afterEach(function()
	VfxCore.Settings.reducedMotion = false
end)

describe("HitStop.freeze", function()
	it("freezes the tracks and restores their speed afterwards", function()
		local a, b = fakeTrack(1), fakeTrack(1.5)
		HitStop.freeze({ a, b }, 0.06)
		expect(a.Speed).toBe(0)
		expect(b.Speed).toBe(0)
		task.wait(0.15)
		expect(a.Speed).toBe(1)
		expect(b.Speed).toBe(1.5)
	end)

	it("keeps the original speed when two stops overlap", function()
		local a = fakeTrack(1)
		HitStop.freeze({ a }, 0.06)
		HitStop.freeze({ a }, 0.06)
		task.wait(0.2)
		expect(a.Speed).toBe(1)
	end)

	it("clamps the stop speed to 0..1", function()
		local a, b = fakeTrack(1), fakeTrack(1)
		HitStop.freeze({ a }, 0.06, { speed = 3 })
		HitStop.freeze({ b }, 0.06, { speed = -2 })
		expect(a.Speed).toBe(1)
		expect(b.Speed).toBe(0)
		task.wait(0.15)
		expect(a.Speed).toBe(1)
		expect(b.Speed).toBe(1)
	end)

	it("skips tracks that are not playing", function()
		local a = fakeTrack(1)
		a.IsPlaying = false
		HitStop.freeze({ a }, 0.06)
		expect(a.Speed).toBe(1)
	end)

	it("caps the stop at the configured maximum", function()
		expect(HitStop.clampDuration(5)).toBe(0.2)
		expect(HitStop.clampDuration(0.05)).toBe(0.05)
	end)

	it("does nothing under reduced motion or for a bad duration", function()
		local a = fakeTrack(1)
		VfxCore.Settings.reducedMotion = true
		HitStop.freeze({ a }, 0.06)
		expect(a.Speed).toBe(1)
		VfxCore.Settings.reducedMotion = false
		HitStop.freeze({ a }, 0 / 0)
		expect(a.Speed).toBe(1)
	end)
end)
