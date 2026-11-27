--!strict
-- Physics doesn't simulate in test runs, but velocities set directly still read back.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local KnockbackPush = require(ReplicatedStorage.Shared.Knockback.KnockbackPush)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local function part(name: string, model: Model): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.CanCollide = false
	p.Parent = model
	return p
end

local function velocity(model: Model, name: string): string
	return tostring((model:FindFirstChild(name) :: BasePart).AssemblyLinearVelocity)
end

local model: Model

afterEach(function()
	if model then
		model:Destroy()
	end
end)

describe("KnockbackPush.applyTo", function()
	it("gives every separate assembly the velocity change", function()
		model = Instance.new("Model")
		part("A", model)
		part("B", model)
		model.Parent = workspace

		KnockbackPush.applyTo(model, Vector3.new(1, 2, 3))

		expect(velocity(model, "A")).toBe("1, 2, 3")
		expect(velocity(model, "B")).toBe("1, 2, 3")
	end)

	it("pushes a welded assembly once, not once per part", function()
		model = Instance.new("Model")
		local a = part("A", model)
		local b = part("B", model)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = a
		weld.Part1 = b
		weld.Parent = a
		model.Parent = workspace

		KnockbackPush.applyTo(model, Vector3.new(0, 10, 0))

		expect(velocity(model, "A")).toBe("0, 10, 0")
		expect(velocity(model, "B")).toBe("0, 10, 0")
	end)

	it("leaves anchored parts alone", function()
		model = Instance.new("Model")
		part("A", model).Anchored = true
		model.Parent = workspace

		KnockbackPush.applyTo(model, Vector3.new(5, 0, 0))

		expect(velocity(model, "A")).toBe("0, 0, 0")
	end)
end)

describe("KnockbackPush.stun", function()
	local function humanoidIn(m: Model): Humanoid
		local h = Instance.new("Humanoid")
		h.Parent = m
		m.Parent = workspace
		return h
	end

	it("stops the Humanoid steering for the given time, then gives control back", function()
		-- Without this, a standing Humanoid cancels a sideways push within a few frames.
		model = Instance.new("Model")
		local humanoid = humanoidIn(model)

		KnockbackPush.stun(humanoid, 0.05)
		expect(humanoid.PlatformStand).toBe(true)

		task.wait(0.2)
		expect(humanoid.PlatformStand).toBe(false)
	end)

	it("lets a newer stun run its full time", function()
		model = Instance.new("Model")
		local humanoid = humanoidIn(model)

		KnockbackPush.stun(humanoid, 0.05)
		KnockbackPush.stun(humanoid, 0.5)

		task.wait(0.2)
		expect(humanoid.PlatformStand).toBe(true)
	end)

	it("leaves a ragdolled character alone", function()
		model = Instance.new("Model")
		local humanoid = humanoidIn(model)
		model:SetAttribute("Ragdolled", true)

		KnockbackPush.stun(humanoid, 0.05)

		expect(humanoid.PlatformStand).toBe(false)
	end)
end)

return nil
