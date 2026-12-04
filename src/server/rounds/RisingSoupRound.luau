--!strict
-- Rising Soup: the soup rises every few seconds, platforms sink while someone stands on them, and anyone whose
-- root goes below the surface is out. The rules are pure in Shared.Rounds.RisingSoup.RisingSoupRules; this module
-- feeds them the server's clock and character positions every Heartbeat and moves the soup and platforms.
-- Arena contract (Workspace.Arenas.RisingSoup, built in Studio by the client & content issue, #67):
--   Soup: a BasePart, any shape or rotation (a Cylinder on its side works). The top of its bounding box is the
--     surface; the server moves the part up. Keep it CanCollide off.
--   Platforms: a Folder of anchored BaseParts (MeshParts are fine). Each one's own +Y face is its top: the server
--     sinks it along its own -Y and tilts it from there, so build them unrotated or with +Y up.
--   Spawns: a Folder of BaseParts. Players start above them, spread over them in order.
-- Without that arena, getArena builds a plain placeholder (with a warning), so the round works before #67.
-- Contract for clients (#67), set by the server only, on ReplicatedStorage.RoundState while the round runs and
-- removed when it stops:
--   SoupLevel: number, the surface's Y that the soup is at, or rising to. Set when a rise starts.
--   SoupNextRiseAt: number, server time (workspace:GetServerTimeNow()) the next rise starts.
-- The Soup part's position replicates by itself and moves smoothly over a rise.
-- Knockouts go through EliminationService (#42), OutDelaySeconds after the check that found them, so the splash
-- is seen before the pad move: "Souped" (root below the surface) or "Reset" (their character died). Their place is
-- fixed at the check, not at the delayed call. Late joiners aren't in the round and are never checked.
-- A round player with no HumanoidRootPart (loading, or deleted by their own client) is skipped for up to
-- NoRootGraceSeconds, then knocked out as "Reset". One whose character loads after the start goes to a spawn.
-- The round doesn't end itself: with `onLastStanding` in its setup, RoundService ends it when 1 or 0 are left.
-- Spec: tests/integration/RisingSoupRound.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local EliminationService = require(script.Parent.Parent.services.EliminationService)
local RisingSoupRules = require(ReplicatedStorage.Shared.Rounds.RisingSoup.RisingSoupRules)
local Scoring = require(ReplicatedStorage.Shared.Round.Scoring)
local Types = require(ReplicatedStorage.Shared.Types)

export type RoundConfig = RisingSoupRules.Config & {
	OutDelaySeconds: number,
	NoRootGraceSeconds: number,
}

-- Everything the round touches outside itself. `init` fills in the game's services for anything left out.
export type Deps = {
	config: RoundConfig?,
	now: (() -> number)?,
	heartbeat: RBXScriptSignal?,
	stateFolder: Folder?,
	eliminate: ((player: Player, reason: string) -> boolean)?,
	isAlive: ((player: Player) -> boolean)?,
	reasonOut: ((player: Player) -> string?)?,
	after: ((seconds: number, fn: () -> ()) -> ())?,
}

local SPAWN_HEIGHT = 4 -- studs above a spawn part
local SPAWN_SPACING = 4 -- studs between players sharing a spawn
local MOVE_EPSILON = 1e-3 -- smaller changes don't rewrite a part's CFrame (no replication for nothing)
local PLACEHOLDER_ORIGIN = Vector3.new(0, 100, -600) -- the placeholder soup's surface, away from other arenas

local RisingSoupRound = {
	name = "RisingSoup",
}

local deps: Deps = {}

-- Typed, not cast: a key missing from or misspelled in Config.RisingSoup fails the type check.
local defaultConfig: RoundConfig = Config.RisingSoup

local function cfg(): RoundConfig
	return deps.config or defaultConfig
end

local function now(): number
	return if deps.now then deps.now() else workspace:GetServerTimeNow()
end

type PlatformEntry = {
	part: BasePart,
	home: CFrame,
	state: RisingSoupRules.Platform,
	depth: number, -- what was last written to the part
	dipX: number,
	dipZ: number,
}

-- The running round. `soup` is nil when no round is running.
local soup: BasePart? = nil
local soupHome = CFrame.identity
local startLevel = 0
local startedAt = 0
local lastStep = 0
local shownLevel = 0 -- the level last written to the Soup part
local publishedTarget: number? = nil
local platforms: { PlatformEntry } = {}
local roundPlayers: { Player } = {}
local spawns: { BasePart } = {}
local placed: { [Player]: boolean } = {} -- put on a spawn this round
local rootlessSince: { [Player]: number } = {}
local outs: { RisingSoupRules.Out<Player> } = {}
local isOut: { [Player]: boolean } = {}
local folder: Instance? = nil
local connection: RBXScriptConnection? = nil
-- Bumped on every start and stop, so delayed knockouts from an old round are dropped.
local generation = 0

-- Sets the game's services for anything `newDeps` leaves out. `init(nil)` goes back to all defaults.
function RisingSoupRound.init(newDeps: Deps?)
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

local function isAlive(player: Player): boolean
	return if deps.isAlive then deps.isAlive(player) else EliminationService.isAlive(player)
end

local function reasonOut(player: Player): string?
	if deps.reasonOut then
		return deps.reasonOut(player)
	end
	for _, out in EliminationService.eliminationOrder() do
		if out.player == player then
			return out.reason
		end
	end
	return nil
end

local function eliminate(player: Player, reason: string)
	if deps.eliminate then
		deps.eliminate(player, reason)
	else
		EliminationService.eliminate(player, reason)
	end
end

-- The top of the part's world bounding box, so a rotated soup (a Cylinder on its side) works too.
-- (ExtentsSize is in the part's own space, so it doesn't help here.)
local function topOf(part: BasePart): number
	local cf, size = part.CFrame, part.Size
	local halfHeight = (
		math.abs(cf.RightVector.Y) * size.X
		+ math.abs(cf.UpVector.Y) * size.Y
		+ math.abs(cf.LookVector.Y) * size.Z
	) / 2
	return part.Position.Y + halfHeight
end

local function makePart(name: string, size: Vector3, position: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = position
	part.Parent = parent
	return part
end

-- A plain bowl-less arena: soup, a centre platform with six around it at different heights, a spawn above each.
local function buildPlaceholder(parent: Instance): Model
	local arena = Instance.new("Model")
	arena.Name = RisingSoupRound.name
	local o = PLACEHOLDER_ORIGIN
	local soupPart = makePart("Soup", Vector3.new(160, 20, 160), o - Vector3.new(0, 10, 0), arena)
	soupPart.CanCollide = false
	soupPart.CanTouch = false
	soupPart.CanQuery = false
	soupPart.Transparency = 0.3
	soupPart.Color = Color3.fromRGB(230, 160, 60)
	soupPart.Material = Enum.Material.Glass

	local platformFolder = Instance.new("Folder")
	platformFolder.Name = "Platforms"
	platformFolder.Parent = arena
	local spawnFolder = Instance.new("Folder")
	spawnFolder.Name = "Spawns"
	spawnFolder.Parent = arena
	for i = 0, 6 do
		local angle = i * math.pi / 3
		local radius = if i == 0 then 0 else 24
		local height = 6 + (i % 3) * 3
		local at = o + Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
		local platform = makePart(`Crouton{i}`, Vector3.new(12, 2, 12), at, platformFolder)
		platform.Color = Color3.fromRGB(200, 150, 90)
		local spawnPart = makePart(`Spawn{i}`, Vector3.new(4, 1, 4), at + Vector3.new(0, 1.5, 0), spawnFolder)
		spawnPart.CanCollide = false
		spawnPart.Transparency = 1
	end
	arena.PrimaryPart = soupPart
	arena.Parent = parent
	return arena
end

-- Workspace.Arenas.RisingSoup, or a placeholder built there (once) if it's missing or has no Soup part.
function RisingSoupRound.getArena(): Instance
	local arenas = workspace:FindFirstChild("Arenas")
	if not arenas then
		arenas = Instance.new("Folder")
		arenas.Name = "Arenas"
		arenas.Parent = workspace
	end
	local arenasFolder = arenas :: Instance
	local arena = arenasFolder:FindFirstChild(RisingSoupRound.name)
	local soupPart = arena and arena:FindFirstChild("Soup")
	if arena and soupPart and soupPart:IsA("BasePart") then
		return arena
	end
	warn("[RisingSoupRound] no Workspace.Arenas.RisingSoup with a Soup part, using a placeholder")
	if arena then
		arena.Name = `{RisingSoupRound.name}Broken`
	end
	return buildPlaceholder(arenasFolder)
end

local function partsIn(arena: Instance, folderName: string): { BasePart }
	local parts = {}
	local container = arena:FindFirstChild(folderName)
	if container then
		for _, child in container:GetChildren() do
			if child:IsA("BasePart") then
				table.insert(parts, child)
			end
		end
	end
	return parts
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Puts the round's `index`th player above a spawn, spread over them in order. True once they've been placed.
local function placeAtSpawn(player: Player, index: number): boolean
	local character = player.Character
	if not character or #spawns == 0 then
		return false
	end
	local spawnPart = spawns[(index - 1) % #spawns + 1]
	local shared = (index - 1) // #spawns -- how many players already went to this spawn
	local side = (shared + 1) // 2 * (if shared % 2 == 1 then 1 else -1)
	character:PivotTo(spawnPart.CFrame * CFrame.new(side * SPAWN_SPACING, SPAWN_HEIGHT, 0))
	placed[player] = true
	return true
end

local function publish(t: number)
	local target = RisingSoupRules.targetLevelAt(cfg(), startLevel, t - startedAt)
	if folder and target ~= publishedTarget then
		publishedTarget = target
		folder:SetAttribute("SoupLevel", target)
		folder:SetAttribute("SoupNextRiseAt", RisingSoupRules.nextRiseAt(cfg(), startedAt, t))
	end
end

local function moveSoup(level: number)
	local part = soup
	if part and math.abs(level - shownLevel) > MOVE_EPSILON then
		shownLevel = level
		part.CFrame = soupHome + Vector3.new(0, level - startLevel, 0)
	end
end

local function knockOut(player: Player, reason: string, t: number)
	isOut[player] = true
	table.insert(outs, { player = player, at = t })
	later(cfg().OutDelaySeconds, function()
		eliminate(player, reason)
	end)
end

-- Round players still in, by this round's own record and EliminationService's. Players EliminationService has out
-- (left, or out some other way) are recorded at time `t`, so they share a place with anyone souped in this check.
local function stillIn(t: number): { Player }
	local list = {}
	for _, player in roundPlayers do
		if not isOut[player] then
			if isAlive(player) then
				table.insert(list, player)
			else
				isOut[player] = true
				table.insert(outs, { player = player, at = t })
			end
		end
	end
	return list
end

local function checkPlayers(players: { Player }, level: number, t: number): { BasePart }
	local roots = {}
	for _, player in players do
		local character = player.Character
		local root = rootOf(player)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health <= 0 then
			knockOut(player, "Reset", t)
		elseif not root then
			local since = rootlessSince[player] or t
			rootlessSince[player] = since
			if t - since > cfg().NoRootGraceSeconds then
				knockOut(player, "Reset", t)
			end
		else
			rootlessSince[player] = nil
			if not placed[player] then
				placeAtSpawn(player, table.find(roundPlayers, player) :: number)
			end
			if RisingSoupRules.isUnder(root.Position.Y, level) then
				knockOut(player, "Souped", t)
			else
				table.insert(roots, root)
			end
		end
	end
	return roots
end

local function stepPlatforms(roots: { BasePart }, dt: number)
	local config = cfg()
	for _, entry in platforms do
		local occupants = {}
		for _, root in roots do
			local offset = entry.part.CFrame:PointToObjectSpace(root.Position)
			if RisingSoupRules.isOnPlatform(config, offset, entry.part.Size) then
				table.insert(occupants, offset)
			end
		end
		local state = entry.state
		RisingSoupRules.stepPlatform(config, state, occupants, entry.part.Size, dt)
		local moved = math.abs(state.depth - entry.depth) > MOVE_EPSILON
			or math.abs(state.dipX - entry.dipX) > MOVE_EPSILON
			or math.abs(state.dipZ - entry.dipZ) > MOVE_EPSILON
		if moved then
			entry.depth, entry.dipX, entry.dipZ = state.depth, state.dipX, state.dipZ
			-- Turning about local X by +a dips the +Z edge; about local Z by -a dips the +X edge.
			entry.part.CFrame = entry.home
				* CFrame.new(0, -state.depth, 0)
				* CFrame.Angles(math.rad(state.dipZ), 0, -math.rad(state.dipX))
		end
	end
end

-- One server step at time `t`. Called from Heartbeat while the round runs; specs call it directly.
function RisingSoupRound.step(t: number)
	if not soup then
		return
	end
	local dt = math.max(t - lastStep, 0)
	lastStep = t
	local level = RisingSoupRules.levelAt(cfg(), startLevel, t - startedAt)
	moveSoup(level)
	publish(t)
	local roots = checkPlayers(stillIn(t), level, t)
	stepPlatforms(roots, dt)
end

function RisingSoupRound.start(arena: Instance, players: { Player })
	RisingSoupRound.stop()
	generation += 1

	local soupPart = arena:FindFirstChild("Soup")
	if not soupPart or not soupPart:IsA("BasePart") then
		arena = RisingSoupRound.getArena()
		soupPart = arena:FindFirstChild("Soup")
	end
	local part = soupPart :: BasePart
	soup = part
	soupHome = part.CFrame
	startLevel = topOf(part)
	shownLevel = startLevel
	startedAt = now()
	lastStep = startedAt
	for _, platform in partsIn(arena, "Platforms") do
		table.insert(platforms, {
			part = platform,
			home = platform.CFrame,
			state = RisingSoupRules.newPlatform(),
			depth = 0,
			dipX = 0,
			dipZ = 0,
		})
	end
	roundPlayers = table.clone(players)
	folder = deps.stateFolder or ReplicatedStorage:FindFirstChild("RoundState")
	spawns = partsIn(arena, "Spawns")
	if #spawns == 0 then
		warn(`[RisingSoupRound] no parts in {arena:GetFullName()}.Spawns`)
	end
	for index, player in roundPlayers do
		placeAtSpawn(player, index)
	end
	publish(startedAt)

	local heartbeat = deps.heartbeat or RunService.Heartbeat
	connection = heartbeat:Connect(function()
		RisingSoupRound.step(now())
	end)
end

-- Places become points with the Slip-and-Slide table (1st 10, 2nd 7, 3rd 5, others 2). Players who left get 0.
function RisingSoupRound.stop(): Types.RoundResults
	generation += 1
	if connection then
		connection:Disconnect()
		connection = nil
	end

	local left: { [Player]: boolean } = {}
	for _, player in roundPlayers do
		if not isAlive(player) and reasonOut(player) == "Left" then
			left[player] = true
		end
	end
	local places = RisingSoupRules.placements(roundPlayers, outs, left)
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

	local part = soup
	if part then
		part.CFrame = soupHome
	end
	-- A platform snapped back up through a standing character drops them through it, so carry them with it
	-- (once: a player on the seam of two goes with the first).
	local carried: { [Player]: boolean } = {}
	for _, entry in platforms do
		local move = entry.home * entry.part.CFrame:Inverse()
		for _, player in roundPlayers do
			local root = rootOf(player)
			local character = player.Character
			if root and character and not carried[player] then
				local offset = entry.part.CFrame:PointToObjectSpace(root.Position)
				if RisingSoupRules.isOnPlatform(cfg(), offset, entry.part.Size) then
					carried[player] = true
					character:PivotTo(move * character:GetPivot())
				end
			end
		end
		entry.part.CFrame = entry.home
	end
	if folder then
		folder:SetAttribute("SoupLevel", nil)
		folder:SetAttribute("SoupNextRiseAt", nil)
	end

	soup = nil
	platforms = {}
	roundPlayers = {}
	spawns = {}
	placed = {}
	rootlessSince = {}
	outs = {}
	isOut = {}
	folder = nil
	publishedTarget = nil
	return { finishOrder = finishOrder, points = points }
end

return RisingSoupRound
