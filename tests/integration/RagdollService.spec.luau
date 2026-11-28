--!strict
-- Physics doesn't simulate in test runs, so these check the rig changes only.
-- How the ragdoll feels is checked by playtesting.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local RagdollService = require(ServerScriptService.Server.services.RagdollService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local function part(name: string, rig: Model): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.Parent = rig
	return p
end

local function motor(name: string, part0: BasePart, part1: BasePart): Motor6D
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = part0
	m.Part1 = part1
	m.C0 = CFrame.new(0, 1, 0)
	m.C1 = CFrame.new(0, -1, 0)
	m.Parent = part1
	return m
end

-- A minimal R15-shaped rig: root -> lower torso -> upper torso -> head.
local function buildRig(): Model
	local rig = Instance.new("Model")
	rig.Name = "TestRig"
	local root = part("HumanoidRootPart", rig)
	local lower = part("LowerTorso", rig)
	local upper = part("UpperTorso", rig)
	local head = part("Head", rig)
	motor("Root", root, lower)
	motor("Waist", lower, upper)
	motor("Neck", upper, head)
	Instance.new("Humanoid").Parent = rig
	rig.PrimaryPart = root
	rig.Parent = workspace
	return rig
end

local function motorsOf(rig: Model): { Motor6D }
	local list = {}
	for _, d in rig:GetDescendants() do
		if d:IsA("Motor6D") then
			table.insert(list, d)
		end
	end
	return list
end

local function countOf(rig: Model, className: string): number
	local n = 0
	for _, d in rig:GetDescendants() do
		if d.ClassName == className then
			n += 1
		end
	end
	return n
end

local rig: Model

afterEach(function()
	if rig then
		RagdollService.recover(rig)
		rig:Destroy()
	end
end)

describe("RagdollService", function()
	it("disables every Motor6D but the root and adds a matching BallSocketConstraint", function()
		rig = buildRig()

		RagdollService.ragdoll(rig, 0)

		for _, m in motorsOf(rig) do
			expect(m.Enabled).toBe(m.Name == "Root")
		end
		local sockets = {}
		for _, d in rig:GetDescendants() do
			if d:IsA("BallSocketConstraint") then
				table.insert(sockets, d)
			end
		end
		expect(#sockets).toBe(2)
		for _, s in sockets do
			local a0 = s.Attachment0 :: Attachment
			local a1 = s.Attachment1 :: Attachment
			expect(a0).never.toBeNil()
			expect(a1).never.toBeNil()
			expect(s.LimitsEnabled).toBe(true)
		end
	end)

	it("marks the character as ragdolled", function()
		rig = buildRig()

		RagdollService.ragdoll(rig, 0)

		expect(RagdollService.isRagdolled(rig)).toBe(true)
		expect(rig:GetAttribute("Ragdolled")).toBe(true)
	end)

	it("does nothing extra when ragdolled twice", function()
		rig = buildRig()

		RagdollService.ragdoll(rig, 0)
		RagdollService.ragdoll(rig, 1)

		expect(countOf(rig, "BallSocketConstraint")).toBe(2)
	end)

	it("restores the rig exactly on recover", function()
		rig = buildRig()
		local before = #rig:GetDescendants()

		RagdollService.ragdoll(rig, 0)
		RagdollService.recover(rig)

		for _, m in motorsOf(rig) do
			expect(m.Enabled).toBe(true)
		end
		expect(#rig:GetDescendants()).toBe(before)
		expect((rig :: any).Head.CanCollide).toBe(false)
		expect(RagdollService.isRagdolled(rig)).toBe(false)
		expect(rig:GetAttribute("Ragdolled")).toBe(false)
	end)

	it("recovers automatically after the recover time, not before", function()
		rig = buildRig()
		RagdollService.ragdoll(rig, 100)

		RagdollService.update(100 + Config.Ragdoll.RecoverSeconds - 0.5)
		expect(RagdollService.isRagdolled(rig)).toBe(true)

		RagdollService.update(100 + Config.Ragdoll.RecoverSeconds)
		expect(RagdollService.isRagdolled(rig)).toBe(false)
	end)

	it("restarts the recover time when ragdolled again", function()
		-- A second hit near the end of a ragdoll must not let the character get up mid-flight.
		rig = buildRig()
		RagdollService.ragdoll(rig, 100)
		RagdollService.ragdoll(rig, 102)

		RagdollService.update(100 + Config.Ragdoll.RecoverSeconds)
		expect(RagdollService.isRagdolled(rig)).toBe(true)

		RagdollService.update(102 + Config.Ragdoll.RecoverSeconds)
		expect(RagdollService.isRagdolled(rig)).toBe(false)
	end)

	it("ragdolls a new-style rig by turning off its AnimationConstraints", function()
		-- Roblox's upgraded avatars use AnimationConstraints plus built-in BallSocketConstraints, not Motor6Ds.
		rig = buildRig()
		for _, m in motorsOf(rig) do
			local joint = Instance.new("AnimationConstraint")
			joint.Name = m.Name
			joint.Parent = m.Parent
			local socket = Instance.new("BallSocketConstraint")
			socket.Name = m.Name .. "BallSocket"
			socket.Parent = m.Parent
			m:Destroy()
		end
		local before = #rig:GetDescendants()

		RagdollService.ragdoll(rig, 0)

		for _, d in rig:GetDescendants() do
			if d:IsA("AnimationConstraint") then
				expect(d.Enabled).toBe(d.Name == "Root")
			end
		end
		expect(countOf(rig, "BallSocketConstraint")).toBe(3)

		RagdollService.recover(rig)

		for _, d in rig:GetDescendants() do
			if d:IsA("AnimationConstraint") then
				expect(d.Enabled).toBe(true)
			end
		end
		expect(#rig:GetDescendants()).toBe(before)
	end)

	it("forgets a character that is destroyed while ragdolled", function()
		-- Players respawn every round; a destroyed character must not stay referenced (memory leak).
		rig = buildRig()
		RagdollService.ragdoll(rig, 0)
		expect(RagdollService.trackedCount()).toBe(1)

		rig:Destroy()
		task.wait()

		expect(RagdollService.trackedCount()).toBe(0)
	end)

	it("leaves accessory handles non-collidable", function()
		-- A colliding hat or hair handle can prop the body up or fling it.
		rig = buildRig()
		local accessory = Instance.new("Accessory")
		local handle = Instance.new("Part")
		handle.Name = "Handle"
		handle.CanCollide = false
		handle.Parent = accessory
		accessory.Parent = rig

		RagdollService.ragdoll(rig, 0)

		expect(handle.CanCollide).toBe(false)
	end)

	it("only re-enables the Motor6Ds it disabled", function()
		rig = buildRig()
		local neck = (rig :: any).Head.Neck :: Motor6D
		neck.Enabled = false -- turned off by something else before the ragdoll

		RagdollService.ragdoll(rig, 0)
		RagdollService.recover(rig)

		expect(neck.Enabled).toBe(false)
		expect(((rig :: any).LowerTorso.Root :: Motor6D).Enabled).toBe(true)
	end)

	it("restores RequiresNeck to what it was before the ragdoll", function()
		rig = buildRig()
		local humanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
		humanoid.RequiresNeck = false -- e.g. an NPC that never needs its neck

		RagdollService.ragdoll(rig, 0)
		RagdollService.recover(rig)

		expect(humanoid.RequiresNeck).toBe(false)
	end)

	it("ignores a model without a Humanoid", function()
		rig = buildRig()
		local humanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
		humanoid:Destroy()

		RagdollService.ragdoll(rig, 0)

		expect(RagdollService.isRagdolled(rig)).toBe(false)
		expect(countOf(rig, "BallSocketConstraint")).toBe(0)
	end)

	describe("network ownership (#14)", function()
		-- A ragdoll is one assembly per limb. Left on automatic ownership, Roblox can hand a limb to a
		-- nearby player's client, so two clients fight over one body. Every limb gets a fixed owner instead.
		local function unanchoredRig(): Model
			local r = buildRig()
			for _, d in r:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = false
				end
			end
			return r
		end

		local function assemblyRoots(r: Model): { BasePart }
			local roots = {}
			for _, d in r:GetDescendants() do
				if d:IsA("BasePart") and d.AssemblyRootPart == d then
					table.insert(roots, d)
				end
			end
			return roots
		end

		it("gives every limb of a ragdolled NPC a fixed owner (the server)", function()
			rig = unanchoredRig()

			RagdollService.ragdoll(rig, 0)

			local roots = assemblyRoots(rig)
			expect(#roots).toBe(3) -- the loose joints split it; the root part stays with the lower torso
			for _, root in roots do
				expect(root:GetNetworkOwnershipAuto()).toBe(false)
				expect(root:GetNetworkOwner()).toBe(nil)
			end
		end)

		it("keeps the root part in the same assembly as the lower torso", function()
			-- Otherwise the root part slides away while limp and the body snaps back to it on get-up.
			rig = unanchoredRig()

			RagdollService.ragdoll(rig, 0)

			local r = rig :: any
			expect(r.HumanoidRootPart.AssemblyRootPart).toBe(r.LowerTorso.AssemblyRootPart)
			expect(r.UpperTorso.AssemblyRootPart).never.toBe(r.LowerTorso.AssemblyRootPart)
		end)

		it("hands ownership back to automatic when the ragdoll recovers", function()
			rig = unanchoredRig()

			RagdollService.ragdoll(rig, 0)
			RagdollService.recover(rig)

			for _, root in assemblyRoots(rig) do
				expect(root:GetNetworkOwnershipAuto()).toBe(true)
			end
		end)

		it("ragdolls an anchored rig without erroring on ownership", function()
			-- SetNetworkOwner throws on anchored parts.
			rig = buildRig()

			expect(function()
				RagdollService.ragdoll(rig, 0)
			end).never.toThrow()
			expect(RagdollService.isRagdolled(rig)).toBe(true)
		end)
	end)
end)

return nil
