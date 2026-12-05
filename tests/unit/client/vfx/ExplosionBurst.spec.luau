--!strict
-- The Hot Potato blast: an impact burst plus a fireball that swells and fades, and a fountain of embers.
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local VfxCore = require(StarterPlayer.StarterPlayerScripts.Client.vfx.VfxCore)
local ExplosionBurst = require(StarterPlayer.StarterPlayerScripts.Client.vfx.ExplosionBurst)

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

describe("ExplosionBurst.play", function()
	it("plays the impact burst and its own fireball layer", function()
		expect(ExplosionBurst.play(Vector3.new(0, 40, 0), { important = true })).toBe(true)
		expect(liveModel("ImpactBurst")).never.toBeNil()
		local blast = liveModel("ExplosionBurst")
		assert(blast, "the explosion layer is live")
		expect(blast:FindFirstChild("Fireball")).never.toBeNil()
	end)

	it("adds embers on top of the impact and stays inside the budget", function()
		ExplosionBurst.play(Vector3.new(0, 40, 0), { important = true, quality = 1 })
		local full = VfxCore.liveParticles()
		expect(full).toBeGreaterThan(24)
		expect(full).toBeLessThanOrEqual(45)
	end)

	it("grows the fireball, then hides it", function()
		ExplosionBurst.play(Vector3.new(0, 40, 0), { important = true, scale = 2 })
		local blast = liveModel("ExplosionBurst")
		assert(blast, "live")
		local found = blast:FindFirstChild("Fireball")
		assert(found and found:IsA("Part"), "fireball part")
		local fireball = found
		task.wait(0.15)
		VfxCore.step()
		expect(fireball.Size.X).toBeGreaterThan(1)
		task.wait(0.4)
		VfxCore.step()
		expect(fireball.Transparency).toBe(1)
	end)

	it("is gone within a second and a half", function()
		ExplosionBurst.play(Vector3.new(0, 40, 0), { important = true })
		task.wait(1.5)
		VfxCore.step()
		expect(liveModel("ExplosionBurst")).toBeNil()
		expect(liveModel("ImpactBurst")).toBeNil()
		expect(VfxCore.liveParticles()).toBe(0)
	end)

	it("ignores a NaN or infinite position", function()
		expect(ExplosionBurst.play(Vector3.new(0 / 0, 0, 0), { important = true })).toBe(false)
		expect(ExplosionBurst.play(Vector3.new(0, -math.huge, 0), { important = true })).toBe(false)
	end)
end)
