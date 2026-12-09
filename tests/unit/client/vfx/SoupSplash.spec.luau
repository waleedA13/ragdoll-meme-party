--!strict
-- The souped splash: ImpactBurst's soup recipe plus a plume and droplets, inside the VFX budget.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SoupSplash = require(StarterPlayer.StarterPlayerScripts.Client.vfx.SoupSplash)
local VfxCore = require(StarterPlayer.StarterPlayerScripts.Client.vfx.VfxCore)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

afterEach(function()
	VfxCore.clear()
end)

local function live(name: string): Instance?
	local folder = workspace:FindFirstChild(VfxCore.FolderName)
	return folder and folder:FindFirstChild(name)
end

describe("SoupSplash.play", function()
	it("layers a plume on the soup ImpactBurst", function()
		expect(SoupSplash.play(Vector3.new(0, 40, 0), true)).toBe(true)
		expect(live("SoupSplash")).never.toBeNil()
		expect(live("ImpactBurst")).never.toBeNil()
	end)

	it("stays inside a small slice of the phone budget", function()
		SoupSplash.play(Vector3.new(0, 40, 0), true)
		-- ImpactBurst's 24 plus at most 12 droplets, at any quality
		expect(VfxCore.liveParticles()).toBeLessThanOrEqual(36)
	end)

	it("is gone within two seconds", function()
		SoupSplash.play(Vector3.new(0, 40, 0), true)
		task.wait(1.6)
		VfxCore.step()
		expect(live("SoupSplash")).toBeNil()
		expect(VfxCore.liveParticles()).toBe(0)
	end)

	it("draws the plume in foam cream, which reads on the broth surface", function()
		SoupSplash.play(Vector3.new(0, 40, 0), true)
		local splash = live("SoupSplash")
		local plume = splash and splash:FindFirstChild("Plume", true)
		assert(plume and plume:IsA("BasePart"), "no plume")
		expect(plume.Color).toEqual(VfxCore.Palettes.soup.hot)
	end)

	it("ignores a NaN position", function()
		expect(SoupSplash.play(Vector3.new(0 / 0, 0, 0), true)).toBe(false)
	end)
end)
