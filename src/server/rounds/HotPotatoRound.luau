--!strict
-- Hot Potato: one player holds a potato and passes it by getting close to someone. When the hidden fuse runs
-- out the holder launches sky-high and is out (or, in a round that started with 2 players, the other player
-- scores; best of 3). The rules are pure in Shared.Rounds.HotPotato.HotPotatoRules; this module feeds them the
-- server's clock and character positions every Heartbeat and acts on what they return.
-- No arena needed: it plays wherever the players are.
-- Contract for clients (#66), all set by the server only:
--   ReplicatedStorage.RoundState attributes, set while the round runs and removed when it stops:
--     PotatoHolderUserId: number, the holder's UserId, 0 = nobody (between cycles)
--     PotatoHolder2UserId: number, the second potato's holder, 0 = none (only from SecondPotatoAtPlayers)
--     PotatoCycle: number, 0 before the first potato, then 1, 2, ...
--     PotatoSuddenDeath: boolean, true for the deciding cycle of a tied 2-player round
--   Player attribute RoundScore: number, best-of-3 points (0 in bigger rounds), removed when the round stops
--   Remotes.PotatoExploded(userId) to every client when a potato explodes. The fuse time is never sent.
-- Decisions (PR for #63): a ragdolled holder can still pass (only the root position counts). A holder who
-- leaves, or is knocked out another way, hands the potato to a random alive player with a fresh fuse.
-- The round ends itself (deps.endRound, RoundService:endRoundEarly in the game) OutDelaySeconds after it's
-- decided, so the last explosion plays before Results. The reason is "LastStanding", "BestOfThree" or "TimeUp".
-- Spec: tests/integration/HotPotatoRound.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local EliminationService = require(script.Parent.Parent.services.EliminationService)
local HotPotatoRules = require(ReplicatedStorage.Shared.Rounds.HotPotato.HotPotatoRules)
local KnockbackService = require(script.Parent.Parent.services.KnockbackService)
local RagdollService = require(script.Parent.Parent.services.RagdollService)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Scoring = require(ReplicatedStorage.Shared.Round.Scoring)
local Types = require(ReplicatedStorage.Shared.Types)

export type RoundConfig = HotPotatoRules.Config & {
	PassPushHorizontal: number,
	PassPushLift: number,
	ExplodeHorizontal: number,
	ExplodeLift: number,
	OutDelaySeconds: number,
}

-- Everything the round touches outside itself. `init` fills in the game's services for anything left out.
export type Deps = {
	config: RoundConfig?,
	now: (() -> number)?,
	random: (() -> number)?,
	heartbeat: RBXScriptSignal?,
	stateFolder: Folder?,
	knockback: ((character: Model, impulse: Vector3, source: string?, opts: any) -> boolean)?,
	ragdoll: ((character: Model) -> ())?,
	eliminate: ((player: Player, reason: string) -> boolean)?,
	isAlive: ((player: Player) -> boolean)?,
	reasonOut: ((player: Player) -> string?)?,
	fireExploded: ((userId: number) -> ())?,
	endRound: ((reason: string) -> ())?,
	after: ((seconds: number, fn: () -> ()) -> ())?,
}

local HotPotatoRound = {
	name = "HotPotato",
}

local deps: Deps = {}

local randomGenerator = Random.new()

local function reasonFromElimination(player: Player): string?
	for _, out in EliminationService.eliminationOrder() do
		if out.player == player then
			return out.reason
		end
	end
	return nil
end

-- Typed, not cast: a key missing from or misspelled in Config.HotPotato fails the type check.
local defaultConfig: RoundConfig = Config.HotPotato

local function cfg(): RoundConfig
	return deps.config or defaultConfig
end

local function now(): number
	return if deps.now then deps.now() else workspace:GetServerTimeNow()
end

local function random(): number
	return if deps.random then deps.random() else randomGenerator:NextNumber()
end

-- The running round. `state` is nil when no round is running.
local state: HotPotatoRules.State<Player>? = nil
local roundPlayers: { Player } = {}
local folder: Instance? = nil
local connection: RBXScriptConnection? = nil
-- Bumped on every start and stop, so delayed work from an old round (eliminations, ending) is dropped.
local generation = 0
local endScheduled = false

-- Sets the game's services for anything `newDeps` leaves out. `init(nil)` goes back to all defaults.
function HotPotatoRound.init(newDeps: Deps?)
	deps = newDeps or {}
end

local function later(seconds: number, fn: () -> ())
	local mine = generation
	local function run()
		if generation == mine then
			fn()
		end
	end
	if deps.after then
		deps.after(seconds, run)
	else
		task.delay(seconds, run)
	end
end

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

-- A living character with no root: a client can delete its own root and the deletion replicates. A dead or
-- respawning player (no character, or a dead Humanoid after falling into the void) doesn't count.
local function hasLivingRootlessCharacter(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

local function knockback(character: Model, impulse: Vector3, source: string, opts: any): boolean
	if deps.knockback then
		return deps.knockback(character, impulse, source, opts)
	end
	return KnockbackService.apply(character, impulse, source, opts)
end

local function userIdOf(player: Player?): number
	return if player then player.UserId else 0
end

local function publish()
	local current = state
	if not folder or not current then
		return
	end
	folder:SetAttribute("PotatoHolderUserId", userIdOf(HotPotatoRules.holder(current, 1)))
	folder:SetAttribute("PotatoHolder2UserId", userIdOf(HotPotatoRules.holder(current, 2)))
	folder:SetAttribute("PotatoCycle", current.cycle)
	folder:SetAttribute("PotatoSuddenDeath", current.suddenDeath)
	for _, player in roundPlayers do
		player:SetAttribute("RoundScore", current.scores[player] or 0)
	end
end

-- A small push away from the giver, so the pass reads.
local function onPassed(from: Player, to: Player)
	local character = to.Character
	local fromAt, toAt = rootPosition(from), rootPosition(to)
	if not character or not fromAt or not toAt then
		return
	end
	local flat = Vector3.new(toAt.X - fromAt.X, 0, toAt.Z - fromAt.Z)
	local direction = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.xAxis
	local config = cfg()
	knockback(
		character,
		direction * config.PassPushHorizontal + Vector3.yAxis * config.PassPushLift,
		"HotPotato:Pass",
		nil
	)
end

-- The holder launches sky-high and ragdolls. In an elimination round they go to the pad after a beat, so the
-- launch is seen first.
local function onExploded(holder: Player, eliminated: boolean)
	if deps.fireExploded then
		deps.fireExploded(holder.UserId)
	else
		Remotes.PotatoExploded:FireAllClients(holder.UserId)
	end
	local character = holder.Character
	if character then
		local config = cfg()
		local angle = random() * math.pi * 2
		local impulse = Vector3.new(
			math.cos(angle) * config.ExplodeHorizontal,
			config.ExplodeLift,
			math.sin(angle) * config.ExplodeHorizontal
		)
		-- Refused within the knockback immunity window (a pass just before the bang): still ragdoll.
		if not knockback(character, impulse, "HotPotato:Explode", { ragdoll = true }) then
			if deps.ragdoll then
				deps.ragdoll(character)
			else
				RagdollService.ragdoll(character)
			end
		end
	end
	if eliminated then
		later(cfg().OutDelaySeconds, function()
			if deps.eliminate then
				deps.eliminate(holder, "Exploded")
			else
				EliminationService.eliminate(holder, "Exploded")
			end
		end)
	end
end

-- Why the round ended, as a short fixed word (RoundService:endRoundEarly's reason, shown to clients by #115).
local function endReason(current: HotPotatoRules.State<Player>): string
	if #HotPotatoRules.alive(current) < 2 then
		return "LastStanding"
	elseif current.mode == "BestOf3" then
		return "BestOfThree"
	end
	return "TimeUp"
end

local function onDecided()
	local current = state
	if endScheduled or not current then
		return
	end
	endScheduled = true
	local reason = endReason(current)
	later(cfg().OutDelaySeconds, function()
		if deps.endRound then
			deps.endRound(reason)
		else
			warn("[HotPotatoRound] decided, but no endRound is wired; waiting for the round timer")
		end
	end)
end

-- Acts on what the rules returned. The contract is published only when something happened, not every Heartbeat.
local function handle(events: { HotPotatoRules.Event<Player> })
	if #events > 0 then
		publish()
	end
	for _, event in events do
		if event.kind == "Passed" then
			onPassed(event.from :: Player, event.to :: Player)
		elseif event.kind == "Exploded" then
			onExploded(event.holder :: Player, event.eliminated == true)
		elseif event.kind == "Decided" then
			onDecided()
		end
	end
end

local function isAlive(player: Player): boolean
	return if deps.isAlive then deps.isAlive(player) else EliminationService.isAlive(player)
end

-- Players the elimination service has out (left, or knocked out some other way) but the rules still count.
-- Called with the same time as the step that follows, so they share a place with anyone who explodes in it.
local function syncEliminations(current: HotPotatoRules.State<Player>, t: number)
	for _, player in HotPotatoRules.alive(current) do
		if not isAlive(player) then
			local reason = if deps.reasonOut then deps.reasonOut(player) else reasonFromElimination(player)
			handle(HotPotatoRules.removePlayer(current, player, reason or "Left", t, random))
		end
	end
end

-- One server step at time `t`. Called from Heartbeat while the round runs; specs call it directly.
function HotPotatoRound.step(t: number)
	local current = state
	if not current then
		return
	end
	syncEliminations(current, t)
	local positions: { [Player]: Vector3 } = {}
	local hidden: { [Player]: boolean } = {}
	for _, player in HotPotatoRules.alive(current) do
		local at = rootPosition(player)
		if at then
			positions[player] = at
		elseif hasLivingRootlessCharacter(player) then
			hidden[player] = true
		end
	end
	handle(HotPotatoRules.step(current, t, positions, random, hidden))
end

function HotPotatoRound.start(_arena: Instance, players: { Player })
	HotPotatoRound.stop()
	generation += 1
	endScheduled = false
	roundPlayers = table.clone(players)
	state = HotPotatoRules.new(roundPlayers, now(), cfg())
	folder = deps.stateFolder or ReplicatedStorage:FindFirstChild("RoundState") :: Folder?
	publish()
	local heartbeat = deps.heartbeat or RunService.Heartbeat
	connection = heartbeat:Connect(function()
		HotPotatoRound.step(now())
	end)
end

-- Places become points with the Slip-and-Slide table (1st 10, 2nd 7, 3rd 5, others 2). Players who left get 0.
function HotPotatoRound.stop(): Types.RoundResults
	generation += 1
	if connection then
		connection:Disconnect()
		connection = nil
	end
	local current = state
	local places = if current then HotPotatoRules.placements(current) else {}
	local finishOrder: { Player } = {}
	local points: { [Player]: number } = {}
	for _, player in roundPlayers do
		points[player] = 0
		if places[player] then
			table.insert(finishOrder, player)
			points[player] = Scoring.pointsFor(places[player])
		end
	end
	-- Stable: players with the same place stay in starting order.
	local startIndex: { [Player]: number } = {}
	for i, player in roundPlayers do
		startIndex[player] = i
	end
	table.sort(finishOrder, function(a, b)
		if places[a] ~= places[b] then
			return places[a] < places[b]
		end
		return startIndex[a] < startIndex[b]
	end)

	if folder then
		for _, name in { "PotatoHolderUserId", "PotatoHolder2UserId", "PotatoCycle", "PotatoSuddenDeath" } do
			folder:SetAttribute(name, nil)
		end
	end
	for _, player in roundPlayers do
		player:SetAttribute("RoundScore", nil)
	end
	state = nil
	roundPlayers = {}
	folder = nil
	return { finishOrder = finishOrder, points = points }
end

return HotPotatoRound
