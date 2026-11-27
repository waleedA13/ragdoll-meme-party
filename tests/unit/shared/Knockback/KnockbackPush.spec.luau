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

return nil
