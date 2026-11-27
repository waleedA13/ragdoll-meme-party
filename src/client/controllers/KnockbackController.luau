--!strict
-- Applies knockback to the local character. The client simulates its own character, so the server
-- (KnockbackService) sends the velocity change it computed, and the push is applied here.
-- The client never chooses a push: it only applies what the server sent, checked again against the same rules.
-- Spec: tests/unit/client/KnockbackController.spec.luau

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local KnockbackPush = require(ReplicatedStorage.Shared.Knockback.KnockbackPush)
local KnockbackRules = require(ReplicatedStorage.Shared.Knockback.KnockbackRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local KnockbackController = {}

-- Applies one push from the server. `target` is the character the server pushed; if the player has
-- respawned since, it isn't `localCharacter` any more and the push is dropped. `stun` is true for a push
-- without a ragdoll (see KnockbackPush.stun). Returns true if applied.
function KnockbackController.handle(
	target: unknown,
	velocityChange: unknown,
	stun: unknown,
	localCharacter: Model?
): boolean
	if not localCharacter or typeof(target) ~= "Instance" or target ~= localCharacter then
		return false
	end
	if typeof(velocityChange) ~= "Vector3" then
		return false
	end
	local safe = KnockbackRules.resolve(velocityChange)
	if not safe then
		return false
	end
	local humanoid = localCharacter:FindFirstChildOfClass("Humanoid")
	if stun == true and humanoid then
		KnockbackPush.stun(humanoid, Config.Knockback.StunSeconds)
	end
	KnockbackPush.applyTo(localCharacter, safe)
	return true
end

function KnockbackController.start()
	Remotes.Knockback.OnClientEvent:Connect(function(target: unknown, velocityChange: unknown, stun: unknown)
		KnockbackController.handle(target, velocityChange, stun, Players.LocalPlayer.Character)
	end)
end

return KnockbackController
