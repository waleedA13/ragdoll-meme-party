--!strict
-- The one way for a round to knock a player out, and to ask who is still in.
--   reset(players)          RoundService calls it when a round starts (and with {} when it stops)
--   eliminate(player, why)  moves the player to Workspace.Arenas.Shared.EliminatedPad; true if they were alive
--   isAlive(player)         false once out, and for anyone who joined after the round started
--   alivePlayers(), eliminationOrder()  for scoring (order is first out first)
--   onLastStanding(fn)      the current round's callback, called once when 1 or 0 players are left
-- Rounds and the shove must check isAlive before letting a player act or score.
-- Replicated as attributes, so clients need no remote:
--   Player.RoundStatus: "Alive" | "Eliminated" (Types.RoundStatus), nil when not in the round
--   stateFolder.AliveCount (ReplicatedStorage.RoundState in the game)
-- Spec: tests/integration/EliminationService.spec.luau (rules: tests/unit/shared/Elimination/)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EliminationRules = require(ReplicatedStorage.Shared.Elimination.EliminationRules)
local Types = require(ReplicatedStorage.Shared.Types)

export type Deps = {
	stateFolder: Instance,
	getPad: (() -> BasePart)?, -- tests pass their own; the default finds or makes the shared pad
}

local PAD_HEIGHT = 4 -- studs above the pad
local PAD_SPACING = 4 -- studs between players on the pad
local PAD_COLUMNS = 4

local EliminationService = {}

local deps: Deps? = nil
local state: EliminationRules.State<Player> = EliminationRules.new({})
local lastStanding: (({ Player }) -> ())? = nil
local lastStandingCalled = false
-- Bumped on every reset, so work deferred during one round (callbacks, respawn moves) is dropped after it.
local generation = 0
local respawnConnections: { [Player]: RBXScriptConnection } = {}

local function setStatus(player: Player, status: Types.RoundStatus?)
	player:SetAttribute("RoundStatus", status)
end

local function publishCount()
	if deps then
		deps.stateFolder:SetAttribute("AliveCount", #EliminationRules.alive(state))
	end
end

-- Workspace.Arenas.Shared.EliminatedPad is built in Studio (#43). Until it exists, a plain anchored part
-- high above the map stands in, so eliminations still work.
-- Finds the folder `name` under `parent`, or makes it.
local function folderIn(parent: Instance, name: string): Instance
	local existing = parent:FindFirstChild(name)
	if existing then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local function defaultPad(): BasePart
	local shared = folderIn(folderIn(workspace, "Arenas"), "Shared")
	local pad = shared:FindFirstChild("EliminatedPad")
	if pad and pad:IsA("BasePart") then
		return pad
	end
	warn("[EliminationService] no Workspace.Arenas.Shared.EliminatedPad, using a placeholder")
	local placeholder = Instance.new("SpawnLocation")
	placeholder.Name = "EliminatedPad"
	placeholder.Enabled = false -- never a real spawn point
	placeholder.Anchored = true
	placeholder.Size = Vector3.new(24, 1, 24)
	placeholder.Position = Vector3.new(0, 500, 0)
	placeholder.Parent = shared
	return placeholder
end

local function moveToPad(character: Model)
	local getPad: () -> BasePart = (deps and deps.getPad) or defaultPad
	local slot = #EliminationRules.order(state) - 1
	local column = slot % PAD_COLUMNS - (PAD_COLUMNS - 1) / 2
	local row = slot // PAD_COLUMNS
	character:PivotTo(getPad().CFrame * CFrame.new(column * PAD_SPACING, PAD_HEIGHT, row * PAD_SPACING))
end

-- Spawn placement runs after CharacterAdded and parenting (as in SlipAndSlide): move on the frame after.
local function onRespawn(player: Player, character: Model)
	local round = generation
	local deadline = os.clock() + 5
	repeat
		task.wait()
		if generation ~= round or player.Character ~= character or os.clock() >= deadline then
			return
		end
	until character:IsDescendantOf(workspace)
	moveToPad(character)
end

-- Deferred, so several eliminations in one frame (everyone hit at once) give one call with the final list.
local function checkLastStanding()
	local round = generation
	task.defer(function()
		local callback = lastStanding
		if generation ~= round or lastStandingCalled or not callback then
			return
		end
		if EliminationRules.isLastStanding(state) then
			lastStandingCalled = true
			callback(EliminationRules.alive(state))
		end
	end)
end

local function forget(player: Player)
	local connection = respawnConnections[player]
	if connection then
		connection:Disconnect()
		respawnConnections[player] = nil
	end
end

function EliminationService.init(newDeps: Deps)
	deps = newDeps
	publishCount()
end

-- Starts a new round with `players` alive. Clears the last round: statuses, order, callback, pending work.
function EliminationService.reset(players: { Player })
	generation += 1
	for _, player in state.players do
		forget(player)
		setStatus(player, nil)
	end
	state = EliminationRules.new(players)
	lastStanding = nil
	lastStandingCalled = false
	for _, player in players do
		setStatus(player, "Alive")
	end
	publishCount()
end

function EliminationService.eliminate(player: Player, reason: string): boolean
	if not EliminationRules.eliminate(state, player, reason) then
		return false
	end
	setStatus(player, "Eliminated")
	publishCount()
	if reason ~= "Left" then
		local character = player.Character
		if character then
			moveToPad(character)
		end
		respawnConnections[player] = player.CharacterAdded:Connect(function(newCharacter)
			onRespawn(player, newCharacter)
		end)
	end
	checkLastStanding()
	return true
end

-- Players.PlayerRemoving. A player who leaves while alive counts as out ("Left"), so the round can end.
function EliminationService.playerLeft(player: Player)
	EliminationService.eliminate(player, "Left")
	forget(player)
end

function EliminationService.isAlive(player: Player): boolean
	return EliminationRules.isAlive(state, player)
end

function EliminationService.alivePlayers(): { Player }
	return EliminationRules.alive(state)
end

function EliminationService.eliminationOrder(): { EliminationRules.Elimination<Player> }
	return EliminationRules.order(state)
end

-- The current round's callback for when 1 or 0 players are left (the round decides whether to end).
-- Called at most once per round. reset() clears it.
function EliminationService.onLastStanding(callback: ({ Player }) -> ())
	lastStanding = callback
end

return EliminationService
