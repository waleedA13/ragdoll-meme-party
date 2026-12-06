--!strict
-- Camera shake: trauma that decays, distance falloff, off under reduced motion.
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local VfxCore = require(StarterPlayer.StarterPlayerScripts.Client.vfx.VfxCore)
local CameraShake = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CameraShake)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

afterEach(function()
	CameraShake.clear()
	VfxCore.Settings.reducedMotion = false
	VfxCore.Settings.shakeScale = 1
end)

describe("CameraShake.falloff", function()
	it("is full strength inside near and nothing beyond far", function()
		expect(CameraShake.falloff(10, 30, 150)).toBe(1)
		expect(CameraShake.falloff(150, 30, 150)).toBe(0)
		expect(CameraShake.falloff(400, 30, 150)).toBe(0)
	end)

	it("is half strength halfway (smoothstep)", function()
		expect(CameraShake.falloff(90, 30, 150)).toBeCloseTo(0.5, 5)
	end)
end)

describe("CameraShake.shake", function()
	it("adds a shake that ends after its duration", function()
		expect(CameraShake.shake(0.35, 0.2)).toBe(true)
		expect(CameraShake.activeCount()).toBe(1)
		task.wait(0.25)
		CameraShake.angles(os.clock())
		expect(CameraShake.activeCount()).toBe(0)
	end)

	it("never rotates the camera more than the caps", function()
		CameraShake.shake(1, 1)
		CameraShake.shake(1, 1)
		CameraShake.shake(1, 1)
		for i = 1, 20 do
			local p, y, r = CameraShake.angles(os.clock() + i * 0.01)
			expect(math.abs(p)).toBeLessThanOrEqual(math.rad(1.6) + 1e-9)
			expect(math.abs(y)).toBeLessThanOrEqual(math.rad(1.6) + 1e-9)
			expect(math.abs(r)).toBeLessThanOrEqual(math.rad(0.9) + 1e-9)
		end
	end)

	it("does nothing under reduced motion or with the shake scale at 0", function()
		VfxCore.Settings.reducedMotion = true
		expect(CameraShake.shake(0.5, 0.3)).toBe(false)
		VfxCore.Settings.reducedMotion = false
		VfxCore.Settings.shakeScale = 0
		expect(CameraShake.shake(0.5, 0.3)).toBe(false)
		expect(CameraShake.activeCount()).toBe(0)
	end)

	it("ignores bad numbers", function()
		expect(CameraShake.shake(0 / 0, 0.3)).toBe(false)
		expect(CameraShake.shake(0.5, -1)).toBe(false)
		expect(CameraShake.shake(0.5, math.huge)).toBe(false)
	end)

	it("leaves the aim where it was after many shakes (no drift)", function()
		local cam = Instance.new("Camera")
		local start = CFrame.lookAt(Vector3.new(0, 10, 0), Vector3.new(30, 5, 40))
		cam.CFrame = start
		for _ = 1, 20 do
			CameraShake.shake(0.35, 0.3)
		end
		local now = os.clock()
		for i = 1, 60 do
			CameraShake.undo(cam)
			-- the default camera rebuilds from last frame's look vector and world up
			cam.CFrame = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + cam.CFrame.LookVector)
			CameraShake.apply(cam, now + i * 0.01)
		end
		CameraShake.clear()
		CameraShake.undo(cam)
		expect(cam.CFrame.LookVector:Dot(start.LookVector)).toBeCloseTo(1, 5)
		cam:Destroy()
	end)
end)
