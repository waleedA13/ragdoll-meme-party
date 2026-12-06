--!strict
-- One impact burst for the shove hit, the Hot Potato blast, the soup splash and a knockout.
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local VfxCore = require(StarterPlayer.StarterPlayerScripts.Client.vfx.VfxCore)
local ImpactBurst = require(StarterPlayer.StarterPlayerScripts.Client.vfx.ImpactBurst)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

afterEach(function()
	VfxCore.clear()
end)

local function liveModel(name: string): Model?
	local folder = workspace:FindFirstChild(VfxCore.FolderName)
	if not folder then
		return nil
	end
	local model = folder:FindFirstChild(name)
	return model :: Model?
end

describe("ImpactBurst.play", function()
	it("plays a burst at the position and counts its particles", function()
		expect(ImpactBurst.play(Vector3.new(0, 40, 0), nil, { important = true })).toBe(true)
		expect(liveModel("ImpactBurst")).never.toBeNil()
		expect(VfxCore.liveParticles()).toBeGreaterThan(0)
	end)

	it("stays inside the mobile budget at full quality", function()
		ImpactBurst.play(Vector3.new(0, 40, 0), nil, { important = true, quality = 1 })
		-- 16 sparks + 8 chips now, 1 flash on the next frame
		expect(VfxCore.liveParticles()).toBeLessThanOrEqual(25)
	end)

	it("emits fewer particles at phone quality", function()
		ImpactBurst.play(Vector3.new(0, 40, 0), nil, { important = true, quality = 0.5 })
		expect(VfxCore.liveParticles()).toBeLessThanOrEqual(8)
	end)

	it("takes any palette by name, and an unknown one falls back to shove", function()
		for _, name in { "shove", "danger", "soup", "win", "nope" } do
			expect(ImpactBurst.play(Vector3.new(0, 40, 0), Vector3.yAxis, { important = true, palette = name })).toBe(
				true
			)
		end
	end)

	it("is gone within a second and a half", function()
		ImpactBurst.play(Vector3.new(0, 40, 0), Vector3.yAxis, { important = true, scale = 2 })
		task.wait(1.5)
		VfxCore.step()
		expect(liveModel("ImpactBurst")).toBeNil()
		expect(VfxCore.liveParticles()).toBe(0)
	end)

	it("ignores a NaN or infinite position", function()
		expect(ImpactBurst.play(Vector3.new(0 / 0, 0, 0), nil, { important = true })).toBe(false)
		expect(ImpactBurst.play(Vector3.new(math.huge, 0, 0), nil, { important = true })).toBe(false)
	end)
end)
