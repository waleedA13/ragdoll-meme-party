--!strict
-- The server simulates every part tagged `ServerOwned` (#93), starting with the Slip-and-Slide sweeper bars.
-- An unanchored part otherwise goes to the nearest player's client, which can then stall or speed up a hazard
-- that hits everyone, and watchers see it jitter each time ownership moves.
-- Each tagged part's assembly gets SetNetworkOwner(nil): on start, when a part is tagged later, and when a
-- tagged part moves into Workspace (ownership can only be set there). See HANDOFF §7.
-- `start(tag)` takes another tag only for specs: jest gives each spec its own copy of this module, and the copy
-- init.server started keeps pinning everything tagged ServerOwned.
-- Spec: tests/integration/ServerOwnedService.spec.luau

local CollectionService = game:GetService("CollectionService")

local ServerOwnedService = {}

ServerOwnedService.TAG = "ServerOwned"

local tracked: { [Instance]: RBXScriptConnection } = {}
local activeTag = ServerOwnedService.TAG
local signals: { RBXScriptConnection } = {}

local function pin(part: BasePart)
	local root = part.AssemblyRootPart
	if root and not root.Anchored and root:IsDescendantOf(workspace) then
		-- Still throws in some cases (welded to something anchored). The part stays automatic, so say which one.
		local ok, err = pcall(root.SetNetworkOwner, root, nil)
		if not ok then
			warn(`[ServerOwnedService] couldn't pin {part:GetFullName()} to the server: {err}`)
		end
	end
end

local function onAdded(instance: Instance)
	if not instance:IsA("BasePart") or tracked[instance] then
		return
	end
	tracked[instance] = instance.AncestryChanged:Connect(function()
		pin(instance)
	end)
	pin(instance)
end

-- Fires when the tag is removed or the part leaves the DataModel (including Destroy).
local function onRemoved(instance: Instance)
	local connection = tracked[instance]
	if connection then
		connection:Disconnect()
		tracked[instance] = nil
	end
end

function ServerOwnedService.start(tag: string?)
	if #signals > 0 then
		return
	end
	activeTag = tag or ServerOwnedService.TAG
	table.insert(signals, CollectionService:GetInstanceAddedSignal(activeTag):Connect(onAdded))
	table.insert(signals, CollectionService:GetInstanceRemovedSignal(activeTag):Connect(onRemoved))
	for _, instance in CollectionService:GetTagged(activeTag) do
		onAdded(instance)
	end
end

-- For tests: disconnects everything. Parts already pinned keep their owner.
function ServerOwnedService.stop()
	for _, connection in signals do
		connection:Disconnect()
	end
	table.clear(signals)
	for instance in tracked do
		onRemoved(instance)
	end
end

function ServerOwnedService.trackedCount(): number
	local n = 0
	for _ in tracked do
		n += 1
	end
	return n
end

return ServerOwnedService
