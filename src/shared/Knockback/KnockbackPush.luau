--!strict
-- Applies a velocity change to a character, and the short stun that lets it carry. Shared because two sides
-- do it: the server for NPCs (it simulates them) and each client for its own character (KnockbackController).
-- Only KnockbackService decides the velocity change.
-- Spec: tests/unit/shared/Knockback/KnockbackPush.spec.luau

local KnockbackPush = {}

-- Gives every assembly in `model` the same velocity change. A ragdoll is several assemblies (ball sockets
-- aren't rigid), so pushing only the root would leave the limbs behind.
-- Adding to AssemblyLinearVelocity is the same as ApplyImpulse(velocityChange * AssemblyMass) at the centre
-- of mass, but it takes effect now: ApplyImpulse waits for the next physics step, which never comes in test runs.
function KnockbackPush.applyTo(model: Model, velocityChange: Vector3)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.AssemblyRootPart == d and not d.Anchored then
			d.AssemblyLinearVelocity += velocityChange
		end
	end
end

-- The newest stun on each Humanoid. Only that one gives control back; the entry is removed when it ends.
local stuns: { [Humanoid]: {} } = {}

-- Stops `humanoid` steering for `seconds`. A standing Humanoid pulls its horizontal speed back toward the
-- move direction, which cancels most of a sideways push within a few frames (playtested: about 3 studs
-- instead of 40). A ragdolled character is left alone: its Humanoid is already off.
function KnockbackPush.stun(humanoid: Humanoid, seconds: number)
	local character = humanoid.Parent
	if character and character:GetAttribute("Ragdolled") then
		return
	end
	local token = {}
	stuns[humanoid] = token
	humanoid.PlatformStand = true
	task.delay(seconds, function()
		if stuns[humanoid] == token then
			stuns[humanoid] = nil
			humanoid.PlatformStand = false
		end
	end)
end

return KnockbackPush
