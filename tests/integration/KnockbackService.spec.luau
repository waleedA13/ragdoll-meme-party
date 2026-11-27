--!strict
-- Physics doesn't simulate in test runs, but velocities set directly still read back, so these check
-- what the service decides and pushes on NPC rigs. How a push looks on a lagging player is checked by playtesting.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local KnockbackService = require(ServerScriptService.Server.services.KnockbackService)
local RagdollService = require(ServerScriptService.Server.services.RagdollService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local MAX = Config.Knockback.MaxImpulse
local IMMUNITY = Config.Knockback.ImmunitySeconds

local function part(name: string, rig: Model): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.new(2, 2, 1)
	p.CanCollide = false
	p.Parent = rig
	return p
end

local function motor(name: string, part0: BasePart, part1: BasePart)
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = part0
	m.Part1 = part1
	m.C0 = CFrame.new(0, 1, 0)
	m.C1 = CFrame.new(0, -1, 0)
	m.Parent = part1
end

-- An unanchored NPC rig: root -> torso -> head, joined into one assembly by Motor6Ds.
local function buildRig(): Model
	local rig = Instance.new("Model")
	rig.Name = "KnockbackDummy"
	local root = part("HumanoidRootPart", rig)
	local torso = part("UpperTorso", rig)
	local head = part("Head", rig)
	motor("Root", root, torso)
	motor("Neck", torso, head)
	Instance.new("Humanoid").Parent = rig
	rig.PrimaryPart = root
	rig.Parent = workspace
	return rig
end

local function velocityOf(rig: Model, name: string): Vector3
	return (rig:FindFirstChild(name) :: BasePart).AssemblyLinearVelocity
end

local function near(a: Vector3, b: Vector3)
	-- Compares as text so a failure shows both vectors.
	expect(`{a} ~ {(a - b).Magnitude < 0.01}`).toBe(`{b} ~ true`)
end

local rig: Model
local clock = 1000

-- Each test starts at a fresh time, so immunity from an earlier test never carries over.
local function now(): number
	clock += 100
	return clock
end

afterEach(function()
	if rig then
		RagdollService.recover(rig)
		rig:Destroy()
	end
end)

describe("KnockbackService.apply", function()
	it("pushes an NPC by the given velocity change", function()
		rig = buildRig()

		local applied = KnockbackService.apply(rig, Vector3.new(0, 30, 40), "test", { now = now() })

		expect(applied).toBe(true)
		near(velocityOf(rig, "HumanoidRootPart"), Vector3.new(0, 30, 40))
	end)

	it("clamps a huge push to the configured maximum", function()
		rig = buildRig()

		KnockbackService.apply(rig, Vector3.new(MAX * 50, 0, 0), "test", { now = now() })

		near(velocityOf(rig, "HumanoidRootPart"), Vector3.new(MAX, 0, 0))
	end)

	it("scales the push by the multiplier option", function()
		rig = buildRig()

		KnockbackService.apply(rig, Vector3.new(10, 0, 0), "test", { now = now(), multiplier = 2 })

		near(velocityOf(rig, "HumanoidRootPart"), Vector3.new(20, 0, 0))
	end)

	it("ignores a second hit in the same frame", function()
		rig = buildRig()
		local t = now()
		KnockbackService.apply(rig, Vector3.new(10, 0, 0), "first", { now = t })

		local applied = KnockbackService.apply(rig, Vector3.new(0, 0, 50), "second", { now = t })

		expect(applied).toBe(false)
		near(velocityOf(rig, "HumanoidRootPart"), Vector3.new(10, 0, 0))
		expect(KnockbackService.lastHitBy(rig)).toBe("first")
	end)

	it("accepts a new hit once the immunity window has passed", function()
		rig = buildRig()
		local t = now()
		KnockbackService.apply(rig, Vector3.new(10, 0, 0), "first", { now = t })

		local applied = KnockbackService.apply(rig, Vector3.new(0, 0, 50), "second", { now = t + IMMUNITY })

		expect(applied).toBe(true)
		expect(KnockbackService.lastHitBy(rig)).toBe("second")
	end)

	it("rejects NaN and infinite pushes without starting immunity", function()
		rig = buildRig()
		local t = now()

		expect(KnockbackService.apply(rig, Vector3.new(0 / 0, 0, 0), "bad", { now = t })).toBe(false)
		expect(KnockbackService.apply(rig, Vector3.new(math.huge, 0, 0), "bad", { now = t })).toBe(false)
		expect(KnockbackService.apply(rig, Vector3.new(5, 0, 0), "good", { now = t })).toBe(true)
	end)

	it("does nothing to a character without a HumanoidRootPart", function()
		rig = buildRig()
		local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart
		root:Destroy()

		expect(KnockbackService.apply(rig, Vector3.new(10, 0, 0), "test", { now = now() })).toBe(false)
	end)

	it("does nothing to a dead character", function()
		rig = buildRig()
		local humanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
		humanoid.Health = 0

		expect(KnockbackService.apply(rig, Vector3.new(10, 0, 0), "test", { now = now() })).toBe(false)
		near(velocityOf(rig, "HumanoidRootPart"), Vector3.zero)
	end)

	it("does nothing to a character that is no longer in the world", function()
		rig = buildRig()
		rig.Parent = nil

		expect(KnockbackService.apply(rig, Vector3.new(10, 0, 0), "test", { now = now() })).toBe(false)
	end)

	it("ragdolls the target when asked", function()
		rig = buildRig()

		KnockbackService.apply(rig, Vector3.new(10, 0, 0), "test", { now = now(), ragdoll = true })

		expect(RagdollService.isRagdolled(rig)).toBe(true)
	end)

	it("pushes every limb of a ragdolled character, not just the root", function()
		rig = buildRig()
		RagdollService.ragdoll(rig)

		local applied = KnockbackService.apply(rig, Vector3.new(0, 0, 25), "test", { now = now() })

		expect(applied).toBe(true)
		near(velocityOf(rig, "HumanoidRootPart"), Vector3.new(0, 0, 25))
		near(velocityOf(rig, "UpperTorso"), Vector3.new(0, 0, 25))
		near(velocityOf(rig, "Head"), Vector3.new(0, 0, 25))
	end)

	it("takes an NPC's physics back from any client, so a nearby player can't overwrite the push", function()
		rig = buildRig()
		RagdollService.ragdoll(rig)

		KnockbackService.apply(rig, Vector3.new(0, 0, 25), "test", { now = now() })

		-- Ragdolled, each limb is its own assembly, so each one is taken.
		for _, name in { "HumanoidRootPart", "UpperTorso", "Head" } do
			local p = rig:FindFirstChild(name) :: BasePart
			expect(`{name} auto={p:GetNetworkOwnershipAuto()}`).toBe(`{name} auto=false`)
		end
	end)

	it("stops an NPC steering for a moment when pushed without a ragdoll", function()
		rig = buildRig()
		local humanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid

		KnockbackService.apply(rig, Vector3.new(0, 0, 25), "test", { now = now() })

		expect(humanoid.PlatformStand).toBe(true)
	end)

	it("doesn't stun when it ragdolls instead", function()
		rig = buildRig()
		local humanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid

		KnockbackService.apply(rig, Vector3.new(0, 0, 25), "test", { now = now(), ragdoll = true })

		expect(humanoid.PlatformStand).toBe(false)
	end)

	it("forgets a character once it is destroyed", function()
		task.wait() -- let earlier tests' destroyed rigs clear first
		local before = KnockbackService.trackedCount()
		rig = buildRig()
		KnockbackService.apply(rig, Vector3.new(10, 0, 0), "test", { now = now() })
		expect(KnockbackService.trackedCount()).toBe(before + 1)

		rig:Destroy()
		task.wait()

		expect(KnockbackService.trackedCount()).toBe(before)
	end)
end)

return nil
