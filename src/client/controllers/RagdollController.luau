--!strict
-- Reacts to the server's "Ragdolled" attribute on the local character.
-- The client owns its own Humanoid, so the Humanoid state and camera are set here.
-- The server decides when to ragdoll (src/server/services/RagdollService.luau).

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local RagdollController = {}

local function apply(character: Model)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local camera = Workspace.CurrentCamera

	if character:GetAttribute("Ragdolled") then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		-- The root part floats free while limp; follow the head instead.
		local head = character:FindFirstChild("Head")
		if camera and head then
			camera.CameraSubject = head :: BasePart
		end
	else
		humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, true)
		humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		if camera then
			camera.CameraSubject = humanoid
		end
	end
end

local function watch(character: Model)
	character:GetAttributeChangedSignal("Ragdolled"):Connect(function()
		apply(character)
	end)
end

function RagdollController.start()
	local player = Players.LocalPlayer
	player.CharacterAdded:Connect(watch)
	if player.Character then
		watch(player.Character)
	end
end

return RagdollController
