--!strict
-- Physics doesn't simulate in test runs, so nothing moves the parts here. These check the ownership itself
-- (GetNetworkOwnershipAuto, GetNetworkOwner). The sweeper bars' motion is checked by playtesting (#93).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ServerOwnedService = require(ServerScriptService.Server.services.ServerOwnedService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

-- The local test backend runs init.server, whose own copy of the service pins every part tagged ServerOwned.
-- A separate tag keeps these specs testing this copy only.
local TAG = "ServerOwnedSpec"

local created: { Instance } = {}

local function newPart(anchored: boolean, parent: Instance?): Part
	local p = Instance.new("Part")
	p.Anchored = anchored
	p.CanCollide = false
	p.Position = Vector3.new(0, 500, 0) -- out of the way of anything else in the test place
	p.Parent = parent
	table.insert(created, p)
	return p
end

local function isServerOwned(p: BasePart): boolean
	return p:GetNetworkOwnershipAuto() == false and p:GetNetworkOwner() == nil
end

describe("ServerOwnedService", function()
	afterEach(function()
		ServerOwnedService.stop()
		for _, instance in created do
			instance:Destroy()
		end
		table.clear(created)
	end)

	it("gives a part tagged before start a fixed owner: the server", function()
		local p = newPart(false, workspace)
		CollectionService:AddTag(p, TAG)
		expect(p:GetNetworkOwnershipAuto()).toBe(true) -- a new unanchored part starts on automatic

		ServerOwnedService.start(TAG)

		expect(isServerOwned(p)).toBe(true)
	end)

	it("gives a part tagged after start a fixed owner", function()
		ServerOwnedService.start(TAG)
		local p = newPart(false, workspace)

		CollectionService:AddTag(p, TAG)
		task.wait()

		expect(isServerOwned(p)).toBe(true)
	end)

	it("pins the whole assembly when the tagged part isn't its root", function()
		local root = newPart(false, workspace)
		local child = newPart(false, workspace)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = child
		weld.Parent = root
		CollectionService:AddTag(child, TAG)

		ServerOwnedService.start(TAG)

		local assemblyRoot = child.AssemblyRootPart :: BasePart
		expect(isServerOwned(assemblyRoot)).toBe(true)
	end)

	it("pins a tagged part once it moves into Workspace", function()
		-- Arena models can be built in ServerStorage and parented into Workspace when a round loads.
		ServerOwnedService.start(TAG)
		local holder = Instance.new("Folder")
		holder.Parent = ReplicatedStorage
		table.insert(created, holder)
		local p = newPart(false, holder)
		CollectionService:AddTag(p, TAG)
		task.wait()

		p.Parent = workspace
		task.wait()

		expect(isServerOwned(p)).toBe(true)
	end)

	it("doesn't throw for an anchored tagged part", function()
		-- SetNetworkOwner throws on anchored parts.
		local p = newPart(true, workspace)
		CollectionService:AddTag(p, TAG)

		expect(function()
			ServerOwnedService.start(TAG)
		end).never.toThrow()
	end)

	it("forgets a tagged part that is destroyed", function()
		-- Arenas are rebuilt; a destroyed part must not stay referenced (memory leak).
		ServerOwnedService.start(TAG)
		local p = newPart(false, workspace)
		CollectionService:AddTag(p, TAG)
		task.wait()
		expect(ServerOwnedService.trackedCount()).toBe(1)

		p:Destroy()
		task.wait()

		expect(ServerOwnedService.trackedCount()).toBe(0)
	end)
end)

return nil
