--!strict
-- The client half of a push: what it accepts from the server. Runs on plain models, no player needed.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local KnockbackController = require(StarterPlayer.StarterPlayerScripts.Client.controllers.KnockbackController)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local made: { Instance } = {}

local function character(): Model
	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Parent = model
	Instance.new("Humanoid").Parent = model
	model.Parent = workspace
	table.insert(made, model)
	return model
end

local function velocityOf(model: Model): Vector3
	return (model:FindFirstChild("HumanoidRootPart") :: BasePart).AssemblyLinearVelocity
end

afterEach(function()
	for _, m in made do
		m:Destroy()
	end
	table.clear(made)
end)

describe("KnockbackController.handle", function()
	it("pushes the local character when the push is meant for it", function()
		local me = character()

		expect(KnockbackController.handle(me, Vector3.new(0, 0, 40), false, me)).toBe(true)
		expect(velocityOf(me)).toEqual(Vector3.new(0, 0, 40))
	end)

	it("stops the local Humanoid steering when the server asks for a stun", function()
		local me = character()
		local humanoid = me:FindFirstChildOfClass("Humanoid") :: Humanoid

		KnockbackController.handle(me, Vector3.new(0, 0, 40), true, me)

		expect(humanoid.PlatformStand).toBe(true)
	end)

	it("doesn't stun unless the server asks", function()
		local me = character()
		local humanoid = me:FindFirstChildOfClass("Humanoid") :: Humanoid

		KnockbackController.handle(me, Vector3.new(0, 0, 40), false, me)

		expect(humanoid.PlatformStand).toBe(false)
	end)

	it("ignores a push meant for a character the player no longer has", function()
		-- Sent before a respawn, arriving after it: the new character must not be flung.
		local old = character()
		local new = character()

		expect(KnockbackController.handle(old, Vector3.new(0, 0, 40), true, new)).toBe(false)
		expect(velocityOf(new)).toEqual(Vector3.zero)
	end)

	it("ignores a push with no local character", function()
		local target = character()

		expect(KnockbackController.handle(target, Vector3.new(0, 0, 40), false, nil)).toBe(false)
	end)

	it("ignores a malformed push", function()
		local me = character()

		expect(KnockbackController.handle(me, "fast" :: any, false, me)).toBe(false)
		expect(KnockbackController.handle(me, Vector3.new(0 / 0, 0, 0), false, me)).toBe(false)
		expect(velocityOf(me)).toEqual(Vector3.zero)
	end)
end)

return nil
