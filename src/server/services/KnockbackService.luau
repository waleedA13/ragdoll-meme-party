--!strict
-- The one way to push a character. Rounds, hazards and the shove call
-- `KnockbackService.apply(character, impulse, source, opts)`. Only server code calls it: the client never
-- sends an impulse, a direction or a strength.
-- `impulse` is a velocity change in studs/s, the same for every avatar whatever its mass.
-- Spec: tests/integration/KnockbackService.spec.luau (rules: tests/unit/shared/Knockback/)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local KnockbackPush = require(ReplicatedStorage.Shared.Knockback.KnockbackPush)
local KnockbackRules = require(ReplicatedStorage.Shared.Knockback.KnockbackRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RagdollService = require(script.Parent.RagdollService)

export type Options = {
	ragdoll: boolean?, -- also ragdoll the target (through RagdollService)
	multiplier: number?, -- scales the push before clamping (rounds turning the shove up or down)
	now: number?, -- clock for the immunity window; tests pass their own
}

type Hit = { at: number, source: string?, destroying: RBXScriptConnection }

local KnockbackService = {}

-- Strong keys, cleared on Destroying (like RagdollService). Not weak keys: Roblox can drop the Lua handle of
-- an Instance that is still alive, which would lose the entry early and break immunity and lastHitBy.
local lastHit: { [Model]: Hit } = {}

-- A player's client simulates their character, so a push applied here would be overwritten.
-- The server sends the computed velocity change, and that client applies it (KnockbackController).
-- Chosen over taking network ownership: see HANDOFF §7 (#39).
-- The character goes along so a push sent before a respawn isn't applied to the new one.
local function pushPlayer(player: Player, character: Model, velocityChange: Vector3, stun: boolean)
	Remotes.Knockback:FireClient(player, character, velocityChange, stun)
end

-- The server simulates NPCs, but Roblox hands an unanchored NPC to a nearby player's client by default, and
-- that client would overwrite the push. So every assembly is taken back first (a ragdoll is several).
local function pushNpc(character: Model, humanoid: Humanoid, velocityChange: Vector3, stun: boolean)
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") and d.AssemblyRootPart == d and not d.Anchored then
			pcall(d.SetNetworkOwner, d, nil) -- throws for parts welded to something anchored
		end
	end
	if stun then
		KnockbackPush.stun(humanoid, Config.Knockback.StunSeconds)
	end
	KnockbackPush.applyTo(character, velocityChange)
end

-- Remembers the hit until the character is destroyed (respawn, leaving).
local function record(character: Model, at: number, source: string?)
	local previous = lastHit[character]
	local destroying = if previous
		then previous.destroying
		else character.Destroying:Connect(function()
			lastHit[character] = nil
		end)
	lastHit[character] = { at = at, source = source, destroying = destroying }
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
	record(character, now, source)

	-- Ragdoll first, so the push lands on the limp body and the Humanoid doesn't fight it.
	-- Without a ragdoll, the Humanoid is stunned briefly instead, for the same reason.
	if options.ragdoll then
		RagdollService.ragdoll(character)
	end
	local stun = not options.ragdoll
	local player = Players:GetPlayerFromCharacter(character)
	if player then
		pushPlayer(player, character, velocityChange, stun)
	else
		pushNpc(character, humanoid, velocityChange, stun)
	end
	return true
end

-- Who pushed this character last (the `source` given to `apply`), for logs and elimination credit.
function KnockbackService.lastHitBy(character: Model): string?
	local hit = lastHit[character]
	return hit and hit.source
end

-- How many characters the service is holding on to. Used by specs to catch leaks.
function KnockbackService.trackedCount(): number
	local n = 0
	for _ in lastHit do
		n += 1
	end
	return n
end

return KnockbackService
