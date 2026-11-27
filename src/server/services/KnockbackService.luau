--!strict
-- The one way to push a character. Rounds, hazards and the shove call
-- `KnockbackService.apply(character, impulse, source, opts)`. Only server code calls it: the client never
-- sends an impulse, a direction or a strength.
-- `impulse` is a velocity change in studs/s, the same for every avatar whatever its mass.
-- Spec: tests/integration/KnockbackService.spec.luau (rules: tests/unit/shared/Knockback/)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KnockbackRules = require(ReplicatedStorage.Shared.Knockback.KnockbackRules)
local RagdollService = require(script.Parent.RagdollService)

export type Options = {
	ragdoll: boolean?, -- also ragdoll the target (through RagdollService)
	multiplier: number?, -- scales the push before clamping (rounds turning the shove up or down)
	now: number?, -- clock for the immunity window; tests pass their own
}

type Hit = { at: number, source: string? }

local KnockbackService = {}

-- Weak keys: a destroyed character (respawn, leaving) drops out on its own.
local lastHit: { [Model]: Hit } = setmetatable({}, { __mode = "k" }) :: any

-- Gives every assembly in the character the same velocity change. A ragdoll is several assemblies
-- (ball sockets aren't rigid), so pushing only the root would leave the limbs behind.
local function pushAssemblies(character: Model, velocityChange: Vector3)
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") and d.AssemblyRootPart == d and not d.Anchored then
			-- Same as ApplyImpulse(velocityChange * AssemblyMass) at the centre of mass, but it takes effect
			-- now: ApplyImpulse waits for the next physics step, which never comes in test runs.
			d.AssemblyLinearVelocity += velocityChange
		end
	end
end

-- How a player's character gets pushed. Their client simulates it, so a server ApplyImpulse alone does nothing.
local function pushPlayer(_player: Player, character: Model, velocityChange: Vector3)
	pushAssemblies(character, velocityChange)
end

-- Pushes `character` by `impulse` (studs/s). Returns true if the push was applied.
-- Ignored: dead or missing characters, no HumanoidRootPart, NaN/infinite/zero pushes, and hits during
-- the immunity window after the last one (so stacked hits can't fling someone into the void).
function KnockbackService.apply(character: Model, impulse: Vector3, source: string?, opts: Options?): boolean
	local options: Options = opts or {}
	if typeof(character) ~= "Instance" or not character:IsA("Model") or typeof(impulse) ~= "Vector3" then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or humanoid.Health <= 0 or not root or not character:IsDescendantOf(workspace) then
		return false
	end

	local now = options.now or os.clock()
	local previous = lastHit[character]
	if KnockbackRules.isImmune(previous and previous.at, now) then
		return false
	end
	local velocityChange = KnockbackRules.resolve(impulse, options.multiplier)
	if not velocityChange then
		return false
	end
	lastHit[character] = { at = now, source = source }

	-- Ragdoll first, so the push lands on the limp body and the Humanoid doesn't fight it.
	if options.ragdoll then
		RagdollService.ragdoll(character)
	end
	local player = Players:GetPlayerFromCharacter(character)
	if player then
		pushPlayer(player, character, velocityChange)
	else
		pushAssemblies(character, velocityChange) -- NPCs are simulated by the server
	end
	return true
end

-- Who pushed this character last (the `source` given to `apply`), for logs and elimination credit.
function KnockbackService.lastHitBy(character: Model): string?
	local hit = lastHit[character]
	return hit and hit.source
end

return KnockbackService
