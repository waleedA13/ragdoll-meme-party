--!strict
-- Applies a velocity change to a character. Shared because two sides do it: the server for NPCs
-- (it simulates them) and each client for its own character (KnockbackController).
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

return KnockbackPush
