--!strict
-- The one way for a round to knock a player out, and to ask who is still in.
--   reset(players)          RoundService calls it when a round starts (and with {} when it stops)
--   eliminate(player, why)  moves the player to Workspace.Arenas.Shared.EliminatedPad; true if they were alive
--   isAlive(player)         false once out, and for anyone who joined after the round started
--   alivePlayers(), eliminationOrder()  for scoring (order is first out first)
--   onLastStanding(fn)      the current round's callback, called once when 1 or 0 players are left
-- Rounds and the shove must check isAlive before letting a player act or score.
-- Eliminated players control their own characters, so keepOnPad (run from the server's Heartbeat through
-- step) sends anyone who walks or falls off the pad back to their spot.
-- A round that also moves respawned players (SlipAndSlide sends them to its start) must skip players who
-- are out, or the two CharacterAdded handlers race.
-- Replicated as attributes, so clients need no remote:
--   Player.RoundStatus: "Alive" | "Eliminated" (Types.RoundStatus), nil when not in the round
--   Player.RoundStatusReason: why they are out ("Exploded", "Souped", "Reset", "Left"; "Out" if the round's word isn't 1 to 20 letters),
--     set before RoundStatus so a client reacting to RoundStatus already has it; nil otherwise (#98)
--   stateFolder.AliveCount (ReplicatedStorage.RoundState in the game)
-- Spec: tests/integration/EliminationService.spec.luau (rules: tests/unit/shared/Elimination/)

local Players = game:GetService("Players")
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
local PAD_MARGIN = 4 -- studs past the pad's edge before a player counts as off it
local PAD_CHECK_SECONDS = 0.25 -- how often step runs keepOnPad

local EliminationService = {}

local deps: Deps? = nil
local state: EliminationRules.State<Player> = EliminationRules.new({})
local lastStanding: (({ Player }) -> ())? = nil
local lastStandingCalled = false
-- Bumped on every reset, so work deferred during one round (callbacks, respawn moves) is dropped after it.
local generation = 0
local respawnConnections: { [Player]: RBXScriptConnection } = {}
-- Each eliminated player's spot on the pad (0, 1, 2, ...), kept for respawns and keepOnPad.
local slots: { [Player]: number } = {}
local slotCount = 0
local sinceCheck = 0

local function setStatus(player: Player, status: Types.RoundStatus?)
	player:SetAttribute("RoundStatus", status)
end

local function setReason(player: Player, reason: string?)
	player:SetAttribute("RoundStatusReason", reason)
end

local function publishCount()
	if deps then
		deps.stateFolder:SetAttribute("AliveCount", #EliminationRules.alive(state))
	end
end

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

-- Workspace.Arenas.Shared.EliminatedPad is built in Studio (#43). Until it exists, a plain anchored part
-- high above the map stands in, sized for a full server, so eliminations still work.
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
	local rows = math.ceil(math.max(Players.MaxPlayers, 1) / PAD_COLUMNS)
	placeholder.Size = Vector3.new(24, 1, math.max(24, rows * PAD_SPACING + 8))
	placeholder.Position = Vector3.new(0, 500, 0)
	placeholder.Parent = shared
	return placeholder
end

local function getPad(): BasePart
	return if deps and deps.getPad then deps.getPad() else defaultPad()
end

-- Rows alternate either side of the pad's centre (0, +1, -1, +2, ...), so the pad fills evenly.
local function spotFor(pad: BasePart, slot: number): CFrame
	local column = slot % PAD_COLUMNS - (PAD_COLUMNS - 1) / 2
	local row = slot // PAD_COLUMNS
	local z = (row + 1) // 2 * (if row % 2 == 1 then 1 else -1)
	return pad.CFrame * CFrame.new(column * PAD_SPACING, PAD_HEIGHT, z * PAD_SPACING)
end

local function moveToPad(player: Player, character: Model)
	local slot = slots[player]
	if slot then
		character:PivotTo(spotFor(getPad(), slot))
	end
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
	moveToPad(player, character)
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
		setReason(player, nil)
		setStatus(player, nil)
	end
	state = EliminationRules.new(players)
	table.clear(slots)
	slotCount = 0
	lastStanding = nil
	lastStandingCalled = false
	for _, player in players do
		setStatus(player, "Alive")
	end
	publishCount()
	-- A round can start with 0 or 1 players (someone left during Voting). Deferred, so the round's start
	-- registers its callback first.
	checkLastStanding()
end

function EliminationService.eliminate(player: Player, reason: string): boolean
	if not EliminationRules.eliminate(state, player, reason) then
		return false
	end
	setReason(player, EliminationRules.sanitizeReason(reason))
	setStatus(player, "Eliminated")
	publishCount()
	if reason ~= "Left" then
		slots[player] = slotCount
		slotCount += 1
		local character = player.Character
		if character then
			moveToPad(player, character)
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

-- Sends every eliminated player who has left the pad's area (walked off, fell) back to their spot.
function EliminationService.keepOnPad()
	if next(slots) == nil then
		return
	end
	local pad = getPad()
	local half = pad.Size / 2
	for player, slot in slots do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if character and root and root:IsA("BasePart") then
			local offset = pad.CFrame:PointToObjectSpace(root.Position)
			local off = math.abs(offset.X) > half.X + PAD_MARGIN
				or math.abs(offset.Z) > half.Z + PAD_MARGIN
				or offset.Y < -(half.Y + PAD_MARGIN)
			if off then
				character:PivotTo(spotFor(pad, slot))
			end
		end
	end
end

-- Call once per frame (server Heartbeat). Runs keepOnPad every PAD_CHECK_SECONDS.
function EliminationService.step(dt: number)
	sinceCheck += dt
	if sinceCheck >= PAD_CHECK_SECONDS then
		sinceCheck = 0
		EliminationService.keepOnPad()
	end
end

-- The current round's callback for when 1 or 0 players are left (the round decides whether to end).
-- Called at most once per round. reset() clears it.
function EliminationService.onLastStanding(callback: ({ Player }) -> ())
	lastStanding = callback
end

return EliminationService
