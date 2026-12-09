--!strict
-- The shove: a player presses (or holds and releases) the shove button, and the server decides who gets hit.
-- The client sends only how long it held (Remotes.Shove). Target, direction and strength come from
-- server-side positions, and the push goes through KnockbackService.
-- It only works while the round phase is Playing (`onPhaseChanged`, wired to RoundService in init.server).
-- During Playing, rounds turn it off with `setEnabled(false)` or scale it with `setMultiplier(n)`. Both go back
-- to normal when Playing ends, even if the round's stop never put them back.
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

-- Fires (player, result) for every shove that happened ("Hit" or "Whiff"), never for an ignored request.
ShoveService.Shoved = Instance.new("BindableEvent")

-- Two flags, because RoundService starts the round (which may call setEnabled(false)) before it fires
-- PhaseChanged("Playing"): the phase handler must not undo the round's choice.
local inPlaying = false
local playingSince = -math.huge -- when the current Playing phase began
local roundEnabled = true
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

-- Handles one shove request from `player`. Returns "Hit" or "Whiff", the character hit and the charge used when a
-- shove happened, or nil when the request was ignored. Checks, in order: rate limit, payload, shove turned off
-- (outside Playing or by the round), shover eliminated, dead, ragdolled or without a character, cooldown.
-- `now` defaults to os.clock() (tests pass their own).
function ShoveService.request(player: Player, chargeSeconds: unknown, now: number?): (Result?, Model?, number?)
	local t = now or os.clock()
	local state = stateOf(player)
	if not ShoveRules.allowRequest(state.limit, t) then
		return nil
	end
	local claimed = ShoveRules.charge(chargeSeconds)
	if claimed == nil or not inPlaying or not roundEnabled then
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
	-- Nobody can have held the button longer than it's been since their last shove, or since Playing began
	-- (the shove is off before that), so a modified client can't send a full charge on every cooldown or join.
	local chargingSince = math.max(state.lastShoveAt or -math.huge, playingSince)
	local charge = math.min(claimed, t - chargingSince)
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

	Remotes.ShoveFx:FireAllClients(player.UserId, hit, charge)
	local result: Result = if hit then "Hit" else "Whiff"
	ShoveService.Shoved:Fire(player, result)
	return result, hit, charge
end

-- For the current round, during Playing. Off: every request is ignored. Reset to on when Playing ends.
function ShoveService.setEnabled(on: boolean)
	roundEnabled = on
end

-- Scales every shove's push (passed to KnockbackService as its multiplier). 1 is normal. Reset when Playing ends.
function ShoveService.setMultiplier(n: number)
	multiplier = n
end

-- RoundService's PhaseChanged. The shove only works during Playing. Leaving Playing resets the round's settings.
-- `now` defaults to os.clock() (tests pass their own).
function ShoveService.onPhaseChanged(phase: string, now: number?)
	inPlaying = phase == "Playing"
	if inPlaying then
		playingSince = now or os.clock()
	else
		roundEnabled = true
		multiplier = 1
	end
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
