--!strict
-- Applies knockback to the local character. The client simulates its own character, so the server
-- (KnockbackService) sends the velocity change it computed, and the push is applied here.
-- The client never chooses a push: it only applies what the server sent, checked again against the same rules.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KnockbackPush = require(ReplicatedStorage.Shared.Knockback.KnockbackPush)
local KnockbackRules = require(ReplicatedStorage.Shared.Knockback.KnockbackRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local KnockbackController = {}

function KnockbackController.start()
	Remotes.Knockback.OnClientEvent:Connect(function(velocityChange: unknown)
		if typeof(velocityChange) ~= "Vector3" then
			return
		end
		local safe = KnockbackRules.resolve(velocityChange)
		local character = Players.LocalPlayer.Character
		if safe and character then
			KnockbackPush.applyTo(character, safe)
		end
	end)
end

return KnockbackController
