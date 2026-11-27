--!strict
-- Every RemoteEvent in the game, defined in one place. The server creates them; clients wait for them.
-- Each entry says who fires it and what it carries. The server validates everything a client sends.
-- Spec: tests/unit/shared/Remotes.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"
local IS_SERVER = RunService:IsServer()

local folder: Instance
if IS_SERVER then
	folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME) or Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
end

local function remoteEvent(name: string): RemoteEvent
	if IS_SERVER then
		local existing = folder:FindFirstChild(name)
		if existing then
			return existing :: RemoteEvent
		end
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
		return remote
	end
	return folder:WaitForChild(name) :: RemoteEvent
end

return table.freeze({
	-- Server → owning client: (velocityChange: Vector3). The client pushes its own character by this much.
	-- Server-computed (KnockbackService). Clients never fire it.
	Knockback = remoteEvent("Knockback"),
})
