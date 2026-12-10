--!strict
-- The shared VFX runtime: admission rules, palettes, effect lifetime and cleanup.
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local VfxCore = require(StarterPlayer.StarterPlayerScripts.Client.vfx.VfxCore)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

afterEach(function()
	VfxCore.clear()
end)

local function base(): VfxCore.Situation
	return {
		distance = 10,
		live = 0,
		oneShots = 0,
		important = false,
		quality = 1,
		maxLive = 900,
	}
end

describe("VfxCore.decide", function()
	it("plays at full detail close to the camera", function()
		local ok, detail, deco = VfxCore.decide(base())
		expect(ok).toBe(true)
		expect(detail).toBe(1)
		expect(deco).toBe(true)
	end)

	it("halves detail and drops decoration beyond the low-detail distance", function()
		local s = base()
		s.distance = 180
		local ok, detail, deco = VfxCore.decide(s)
		expect(ok).toBe(true)
		expect(detail).toBe(0.5)
		expect(deco).toBe(false)
	end)

	it("skips other players' effects beyond the cull distance", function()
		local s = base()
		s.distance = 300
		expect((VfxCore.decide(s))).toBe(false)
	end)

	it("never skips an important effect, however far or busy", function()
		local s = base()
		s.distance = 300
		s.live = 5000
		s.oneShots = 50
		s.important = true
		expect((VfxCore.decide(s))).toBe(true)
	end)

	it("skips when too many one-shots are alive", function()
		local s = base()
		s.oneShots = 10
		expect((VfxCore.decide(s))).toBe(false)
	end)

	it("skips at the live particle cap and halves above 75 % of it", function()
		local s = base()
		s.live = 900
		expect((VfxCore.decide(s))).toBe(false)
		s.live = 700
		local ok, detail, deco = VfxCore.decide(s)
		expect(ok).toBe(true)
		expect(detail).toBe(0.5)
		expect(deco).toBe(false)
	end)

	it("drops decoration below quality 0.55 and never goes under 0.25", function()
		local s = base()
		s.quality = 0.1
		local _, detail, deco = VfxCore.decide(s)
		expect(detail).toBe(0.25)
		expect(deco).toBe(false)
	end)

	it("plays with no camera (distance unknown)", function()
		local s = base()
		s.distance = nil
		expect((VfxCore.decide(s))).toBe(true)
	end)
end)

describe("VfxCore.Palettes", function()
	it("gives every palette all six colour roles", function()
		for _, pal in VfxCore.Palettes do
			for _, role in { "main", "hot", "dark", "glow", "spark", "debris" } do
				expect(typeof((pal :: any)[role])).toBe("Color3")
			end
		end
	end)

	it("uses the signature colours: shove white, danger red-orange, win HUD yellow", function()
		expect(VfxCore.Palettes.shove.main).toEqual(Color3.fromRGB(255, 255, 255))
		expect(VfxCore.Palettes.danger.main).toEqual(Color3.fromRGB(255, 85, 50))
		expect(VfxCore.Palettes.win.main).toEqual(Color3.fromRGB(255, 220, 90))
	end)

	it("has an aqua splash palette that is neither the shove's white nor the win yellow (#139)", function()
		local splash = VfxCore.palette("splash", "shove")
		expect(splash).never.toBe(VfxCore.Palettes.shove)
		expect(splash.main.B > splash.main.R).toBe(true)
		expect(splash.main).never.toEqual(VfxCore.Palettes.win.main)
	end)

	it("falls back to the default palette for an unknown name", function()
		expect(VfxCore.palette("nope", "shove")).toBe(VfxCore.Palettes.shove)
		expect(VfxCore.palette(nil, "win")).toBe(VfxCore.Palettes.win)
	end)
end)

describe("VfxCore effects", function()
	it("builds a safe, short-lived model and removes it at the end of its life", function()
		local fx = VfxCore.admit("Probe", Vector3.new(0, 50, 0), { important = true }, "shove", 0.1)
		assert(fx, "an important effect is always admitted")
		local part = VfxCore.newPart("Bit", CFrame.new(0, 50, 0), fx.root)
		VfxCore.burst(fx, VfxCore.newEmitter(fx.anchor, {}), 10)
		VfxCore.start(fx)

		expect(fx.root.Parent).never.toBeNil()
		expect(part.Anchored).toBe(true)
		expect(part.CanCollide).toBe(false)
		expect(part.CanQuery).toBe(false)
		expect(part.CanTouch).toBe(false)
		expect(part.CastShadow).toBe(false)
		expect(VfxCore.liveParticles()).toBe(10)

		VfxCore.step()
		task.wait(0.15)
		VfxCore.step()
		expect(fx.root.Parent).toBeNil()
		expect(VfxCore.liveParticles()).toBe(0)
	end)

	it("cleans up an effect whose step errors", function()
		local fx = VfxCore.admit("Broken", Vector3.new(0, 50, 0), { important = true }, "shove", 5)
		assert(fx, "admitted")
		fx.step = function(): boolean?
			error("boom")
		end
		VfxCore.start(fx)
		VfxCore.step()
		expect(fx.root.Parent).toBeNil()
	end)

	it("clear removes every live effect", function()
		local fx = VfxCore.admit("Long", Vector3.new(0, 50, 0), { important = true }, "shove", 30)
		assert(fx, "admitted")
		VfxCore.start(fx)
		VfxCore.clear()
		expect(fx.root.Parent).toBeNil()
	end)

	it("scales burst counts by detail, at least one", function()
		local fx = VfxCore.admit("Count", Vector3.new(0, 50, 0), { important = true, quality = 0.25 }, "shove", 1)
		assert(fx, "admitted")
		expect(VfxCore.count(fx, 16)).toBe(4)
		expect(VfxCore.count(fx, 1)).toBe(1)
		expect(VfxCore.count(fx, 0)).toBe(0)
		fx.root:Destroy()
	end)
end)
