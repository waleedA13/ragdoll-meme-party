--!strict
-- The shove: a player presses (or holds and releases) the shove button, and the server decides who gets hit.
-- The client sends only how long it held (Remotes.Shove). Target, direction and strength come from
-- server-side positions, and the push goes through KnockbackService.
-- Rounds turn it off with `setEnabled(false)` or scale it with `setMultiplier(n)`.
-- Spec: tests/integration/ShoveService.spec.luau (rules: tests/unit/shared/Shove/)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ShoveRules = require(ReplicatedStorage.Shared.Shove.ShoveRules)
local KnockbackService = require(script.Parent.KnockbackService)
local RagdollService = require(script.Parent.RagdollService)

export type Result = "Hit" | "Whiff"

type PlayerState = { limit: ShoveRules.Limit, lastShoveAt: number? }

local ShoveService = {}

local enabled = true
local multiplier = 1
-- Keyed by Player, cleared on PlayerRemoving (forget).
local states: { [Player]: PlayerState } = {}

local function stateOf(player: Player): PlayerState
	local state = states[player]
	if not state then
		state = { limit = ShoveRules.newLimit(), lastShoveAt = nil }
		states[player] = state
	end
	return state
end

local function rootOf(character: Model): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function isStanding(character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0 and not RagdollService.isRagdolled(character)
end

-- Every living character with a root part near `origin`, except the shover. Server positions only.
local function candidatesNear(shover: Model, origin: Vector3): { ShoveRules.Candidate<Model> }
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { shover }
	local seen: { [Model]: boolean } = {}
	local out: { ShoveRules.Candidate<Model> } = {}
	-- A little extra radius: the query touches parts, and the rules measure root to root.
	for _, part in workspace:GetPartBoundsInRadius(origin, Config.Shove.Range + 2, params) do
		local model = part:FindFirstAncestorOfClass("Model")
		while model and not model:FindFirstChildOfClass("Humanoid") do
			model = model:FindFirstAncestorOfClass("Model")
		end
		if model and not seen[model] then
			seen[model] = true
			local root = rootOf(model)
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if root and humanoid and humanoid.Health > 0 then
				table.insert(out, { id = model, position = root.Position })
			end
		end
	end
	return out
end

-- Handles one shove request from `player`. Returns "Hit" or "Whiff" (and the character hit) when a shove
-- happened, or nil when the request was ignored. Checks, in order: rate limit, payload, shove turned off,
-- shover eliminated, dead, ragdolled or without a character, cooldown.
-- `now` defaults to os.clock() (tests pass their own).
function ShoveService.request(player: Player, chargeSeconds: unknown, now: number?): (Result?, Model?)
	local t = now or os.clock()
	local state = stateOf(player)
	if not ShoveRules.allowRequest(state.limit, t) then
		return nil
	end
	local charge = ShoveRules.charge(chargeSeconds)
	if charge == nil or not enabled then
		return nil
	end
	-- RoundStatus is set only by the server (EliminationService, #42); attributes a client sets don't replicate.
	if player:GetAttribute("RoundStatus") == "Eliminated" then
		return nil
	end
	local character = player.Character
	local root = character and rootOf(character)
	if not character or not root or not isStanding(character) then
		return nil
	end
	if ShoveRules.isOnCooldown(state.lastShoveAt, t) then
		return nil
	end
	state.lastShoveAt = t

	local origin = root.Position
	local target = ShoveRules.pickTarget(origin, root.CFrame.LookVector, candidatesNear(character, origin))
	local hit: Model? = nil
	if target then
		local targetRoot = rootOf(target) :: BasePart
		local impulse = ShoveRules.impulse(targetRoot.Position - origin, charge)
		-- False when the target is immune (hit by someone else a moment ago): that shove lands on nobody.
		if
			KnockbackService.apply(target, impulse, `Shove:{player.UserId}`, {
				ragdoll = ShoveRules.ragdolls(charge),
				multiplier = multiplier,
				now = t,
			})
		then
			hit = target
		end
	end

	local targetPlayer = hit and Players:GetPlayerFromCharacter(hit)
	Remotes.ShoveFx:FireAllClients(player.UserId, targetPlayer and targetPlayer.UserId, charge)
	return if hit then "Hit" else "Whiff", hit
end

-- Rounds call this when they start and stop. Off: every request is ignored.
function ShoveService.setEnabled(on: boolean)
	enabled = on
end

-- Scales every shove's push (passed to KnockbackService as its multiplier). 1 is normal.
function ShoveService.setMultiplier(n: number)
	multiplier = n
end

function ShoveService.forget(player: Player)
	states[player] = nil
end

-- How many players the service is holding state for. Used by specs to catch leaks.
function ShoveService.trackedCount(): number
	local n = 0
	for _ in states do
		n += 1
	end
	return n
end

function ShoveService.start()
	Remotes.Shove.OnServerEvent:Connect(function(player: Player, chargeSeconds: unknown)
		ShoveService.request(player, chargeSeconds)
	end)
	Players.PlayerRemoving:Connect(ShoveService.forget)
end

return ShoveService
