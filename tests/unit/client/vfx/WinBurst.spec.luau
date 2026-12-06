--!strict
-- The win moment: foot rings, a rising scan ring, a light pillar above the head and sparkles.
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local VfxCore = require(StarterPlayer.StarterPlayerScripts.Client.vfx.VfxCore)
local WinBurst = require(StarterPlayer.StarterPlayerScripts.Client.vfx.WinBurst)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local made: { Instance } = {}

local function character(): (Model, Part)
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Size = Vector3.new(2, 2, 1)
	root.CFrame = CFrame.new(0, 60, 0)
	root.Parent = model
	local humanoid = Instance.new("Humanoid")
	humanoid.HipHeight = 2
	humanoid.Parent = model
	model.Parent = workspace
	table.insert(made, model)
	return model, root
end

afterEach(function()
	VfxCore.clear()
	for _, m in made do
		m:Destroy()
	end
	table.clear(made)
end)

describe("WinBurst.play", function()
	it("plays on a character and leaves nothing on it afterwards", function()
		local model, root = character()
		expect(WinBurst.play(model, { important = true })).toBe(true)
		expect(#root:GetChildren()).toBeGreaterThan(0)

		VfxCore.clear()
		expect(#root:GetChildren()).toBe(0)
	end)

	it("returns false for a model with no root part", function()
		local model = Instance.new("Model")
		table.insert(made, model)
		expect(WinBurst.play(model, { important = true })).toBe(false)
	end)

	it("ends on its own within 2.5 seconds", function()
		local model, root = character()
		WinBurst.play(model, { important = true })
		task.wait(2.5)
		VfxCore.step()
		expect(#root:GetChildren()).toBe(0)
		expect(VfxCore.liveParticles()).toBe(0)
	end)

	it("stops early when the character is removed", function()
		local model = character()
		WinBurst.play(model, { important = true })
		model:Destroy()
		VfxCore.step()
		local folder = workspace:FindFirstChild(VfxCore.FolderName)
		expect(folder and folder:FindFirstChild("WinBurst")).toBeFalsy()
	end)
end)
