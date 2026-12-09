--!strict
-- Ragdoll Bowling: waves of giant balls roll down a lane at the players. A hit launches and ragdolls you; leaving
-- the lane knocks you out. The rules are pure in Shared.Rounds.Bowling.BowlingRules; this module feeds them the
-- server's clock and positions every Heartbeat, spawns and rolls the balls, and cleans them up.
-- Arena contract (Workspace.Arenas.Bowling, built by the client & content issue, #68):
--   Lane: a BasePart. Its length runs along its own Z, its top face is the surface, its own X is sideways.
--   BallSpawns: a Folder of BaseParts at one end. A ball starts with its centre one radius above a spawn and
--     rolls along the lane's Z toward the other end.
--   Spawns: a Folder of BaseParts at the other end. Players start above them, facing the ball end.
--   Ball (optional): a BasePart template, cloned for every ball and never moved. Without it, a plain sphere.
-- Without that arena, getArena builds a plain placeholder (with a warning), so the round works before #68.
-- Contract for clients (#68), set by the server only:
--   RoundState.BowlingWave: number, 0 until the first wave, then the wave that's on. Removed when the round stops.
--   Balls: BaseParts tagged BowlingBall in the arena's Balls folder, simulated by the server, removed when their
--     wave ends, when they leave the lane, or when the round stops.
--   Remotes.BowlingStrike(hitCount, position): once per ball, when it has hit StrikeMinHits players.
-- Hits are found on the server with one GetPartBoundsInRadius per ball over the round's alive characters only, not
-- Touched, and go through KnockbackService (ragdoll). A push refused by its immunity window is tried again next
-- step. Knockouts go through EliminationService OutDelaySeconds after the check: "LaneOut", or "Reset" for a
-- character that died or has had no HumanoidRootPart for NoRootGraceSeconds. Lane-out waits SettleSeconds after
-- the round puts a player on a spawn: until their client hears of the move, the server still gets old positions.
-- Cost per Heartbeat: one overlap query and one velocity write per ball (at most MaxActiveBalls, each query
-- capped at HitQueryMaxParts), and one point transform per round player. Nothing scans the world.
-- The round doesn't end itself: with `onLastStanding` in its setup, RoundService ends it when 1 or 0 are left.
-- Spec: tests/integration/BowlingRound.spec.luau

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BowlingRules = require(ReplicatedStorage.Shared.Rounds.Bowling.BowlingRules)
local Config = require(ReplicatedStorage.Shared.Config)
local EliminationService = require(script.Parent.Parent.services.EliminationService)
local KnockbackService = require(script.Parent.Parent.services.KnockbackService)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

export type RoundConfig = BowlingRules.Config & {
	BallDiameter: number,
	HitQueryMaxParts: number,
	OutDelaySeconds: number,
	NoRootGraceSeconds: number,
	SettleSeconds: number,
}

-- Everything the round touches outside itself. `init` fills in the game's services for anything left out.
export type Deps = {
	config: RoundConfig?,
	now: (() -> number)?,
	heartbeat: RBXScriptSignal?,
	stateFolder: Folder?,
	random: (() -> number)?,
	knockback: ((character: Model, impulse: Vector3, source: string?, opts: any) -> boolean)?,
	fireStrike: ((hitCount: number, position: Vector3) -> ())?,
	eliminate: ((player: Player, reason: string) -> boolean)?,
	isAlive: ((player: Player) -> boolean)?,
	reasonOut: ((player: Player) -> string?)?,
	after: ((seconds: number, fn: () -> ()) -> ())?,
}

type BallEntry = {
	part: BasePart,
	wave: BowlingRules.Wave,
	releasedAt: number, -- seconds into the round
	curveSign: number,
	state: BowlingRules.Ball<Player>,
}

local TAG = "BowlingBall"
local SPAWN_HEIGHT = 4 -- studs above a spawn part
local SPAWN_SPACING = 4 -- studs between players sharing a spawn
local PLACEHOLDER_ORIGIN = Vector3.new(600, 100, 0) -- the placeholder lane's centre, away from other arenas

local BowlingRound = {
	name = "Bowling",
}

local deps: Deps = {}
local randomGenerator = Random.new()

-- Typed, not cast: a key missing from or misspelled in Config.Bowling fails the type check.
local defaultConfig: RoundConfig = Config.Bowling

local function cfg(): RoundConfig
	return deps.config or defaultConfig
end

local function now(): number
	return if deps.now then deps.now() else workspace:GetServerTimeNow()
end

local function random(): number
	return if deps.random then deps.random() else randomGenerator:NextNumber()
end

-- The running round. `lane` is nil when no round is running.
local lane: BasePart? = nil
local template: BasePart? = nil
local ballFolder: Folder? = nil
local rollDirection = Vector3.zAxis -- world direction balls roll, flat
local startedAt = 0
local publishedWave: number? = nil
local released: { [number]: number } = {} -- balls released so far, by wave number
local balls: { BallEntry } = {}
local ballSpawns: { BasePart } = {}
local spawns: { BasePart } = {}
local firstSpawn = 0 -- which ball spawn a wave's first ball uses, picked at random per wave
local roundPlayers: { Player } = {}
local placedAt: { [Player]: number } = {} -- when the round last put each player on a spawn, seconds in
local rootlessSince: { [Player]: number } = {}
local outs: { BowlingRules.Out<Player> } = {}
local isOut: { [Player]: boolean } = {}
local folder: Instance? = nil
local connection: RBXScriptConnection? = nil
local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Include
-- Bumped on every start and stop, so delayed knockouts from an old round are dropped.
local generation = 0
local warnedNoBall = false

function BowlingRound.init(newDeps: Deps?)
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

local function knockback(character: Model, impulse: Vector3): boolean
	local opts = { ragdoll = true }
	if deps.knockback then
		return deps.knockback(character, impulse, "Bowling", opts)
	end
	return KnockbackService.apply(character, impulse, "Bowling", opts)
end

local function fireStrike(hitCount: number, position: Vector3)
	if deps.fireStrike then
		deps.fireStrike(hitCount, position)
	else
		Remotes.BowlingStrike:FireAllClients(hitCount, position)
	end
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

local function makeFolder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- A plain lane with no gutters: ball spawns across the -Z end, player spawns across the +Z end.
local function buildPlaceholder(parent: Instance): Model
	local arena = Instance.new("Model")
	arena.Name = BowlingRound.name
	local o = PLACEHOLDER_ORIGIN
	local lanePart = makePart("Lane", Vector3.new(40, 2, 160), o, arena)
	lanePart.Color = Color3.fromRGB(205, 160, 105)
	lanePart.Material = Enum.Material.WoodPlanks
	local ballSpawnFolder = makeFolder("BallSpawns", arena)
	local spawnFolder = makeFolder("Spawns", arena)
	for i = -2, 2 do
		local ballSpawn =
			makePart(`BallSpawn{i + 3}`, Vector3.new(2, 1, 2), o + Vector3.new(i * 7, 1, -72), ballSpawnFolder)
		ballSpawn.CanCollide = false
		ballSpawn.Transparency = 1
	end
	for i = 1, 4 do
		local spawnPart = makePart(`Spawn{i}`, Vector3.new(4, 1, 4), o + Vector3.new(i * 8 - 20, 1.5, 55), spawnFolder)
		spawnPart.CanCollide = false
		spawnPart.Transparency = 1
	end
	arena.PrimaryPart = lanePart
	arena.Parent = parent
	return arena
end

-- Workspace.Arenas.Bowling, or a placeholder built there (once) if it's missing or has no Lane part.
function BowlingRound.getArena(): Instance
	local arenas = workspace:FindFirstChild("Arenas")
	if not arenas then
		arenas = Instance.new("Folder")
		arenas.Name = "Arenas"
		arenas.Parent = workspace
	end
	local arenasFolder = arenas :: Instance
	local arena = arenasFolder:FindFirstChild(BowlingRound.name)
	local lanePart = arena and arena:FindFirstChild("Lane")
	if arena and lanePart and lanePart:IsA("BasePart") then
		return arena
	end
	warn("[BowlingRound] no Workspace.Arenas.Bowling with a Lane part, using a placeholder")
	if arena then
		arena.Name = `{BowlingRound.name}Broken`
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

-- Puts the round's `index`th player above a spawn, facing the ball end. The player's client simulates their
-- character, so a position it sent before the move reached it can still arrive here for about a ping.
local function placeAtSpawn(player: Player, index: number, elapsed: number)
	local character = player.Character
	if not character or #spawns == 0 then
		return
	end
	local spawnPart = spawns[(index - 1) % #spawns + 1]
	local shared = (index - 1) // #spawns
	local side = (shared + 1) // 2 * (if shared % 2 == 1 then 1 else -1)
	local at = spawnPart.Position + Vector3.new(0, SPAWN_HEIGHT, 0)
	local facing = CFrame.lookAt(at, at - rollDirection)
	character:PivotTo(facing * CFrame.new(side * SPAWN_SPACING, 0, 0))
	placedAt[player] = elapsed
end

local function publishWave(wave: number)
	if folder and wave ~= publishedWave then
		publishedWave = wave
		folder:SetAttribute("BowlingWave", wave)
	end
end

local function offsetOnLane(position: Vector3): Vector3
	return (lane :: BasePart).CFrame:PointToObjectSpace(position)
end

local function newBallPart(): BasePart
	local part: BasePart
	if template then
		part = template:Clone()
	else
		if not warnedNoBall then
			warnedNoBall = true
			warn("[BowlingRound] the arena has no Ball, rolling a placeholder sphere")
		end
		local sphere = Instance.new("Part")
		sphere.Shape = Enum.PartType.Ball
		sphere.Size = Vector3.one * cfg().BallDiameter
		sphere.Color = Color3.fromRGB(40, 40, 60)
		sphere.Material = Enum.Material.SmoothPlastic
		part = sphere
	end
	part.Name = "BowlingBall"
	part.Anchored = false
	-- Heavy, so a crowd of characters can't stop it.
	part.CustomPhysicalProperties = PhysicalProperties.new(10, 0.3, 0.2)
	return part
end

local function spawnBall(wave: BowlingRules.Wave, index: number, elapsed: number)
	if #ballSpawns == 0 or #balls >= cfg().MaxActiveBalls then
		return
	end
	local spawnPart = ballSpawns[(firstSpawn + index - 1) % #ballSpawns + 1]
	local part = newBallPart()
	local radius = part.Size.Y / 2
	part.CFrame = CFrame.new(spawnPart.Position + Vector3.new(0, radius, 0))
	part.Parent = ballFolder
	-- The server simulates it (#93); throws for a part welded to something anchored, which then stays automatic.
	pcall(part.SetNetworkOwner, part, nil)
	CollectionService:AddTag(part, TAG)
	table.insert(balls, {
		part = part,
		wave = wave,
		releasedAt = elapsed,
		curveSign = if random() < 0.5 then -1 else 1,
		state = BowlingRules.newBall(),
	})
end

local function spawnDue(elapsed: number)
	local n = BowlingRules.waveAt(cfg(), elapsed)
	publishWave(n)
	if n == 0 then
		return
	end
	local wave = BowlingRules.wave(cfg(), n)
	if elapsed >= wave.endsAt then
		return
	end
	local count = released[n]
	if count == nil then
		count = 0
		firstSpawn = math.floor(random() * math.max(#ballSpawns, 1))
	end
	while count < wave.balls and elapsed >= BowlingRules.releaseAt(cfg(), n, count + 1) do
		count += 1
		spawnBall(wave, count, elapsed)
	end
	released[n] = count
end

local function knockOut(player: Player, reason: string, elapsed: number)
	isOut[player] = true
	table.insert(outs, { player = player, at = elapsed })
	later(cfg().OutDelaySeconds, function()
		eliminate(player, reason)
	end)
end

local function stillIn(elapsed: number): { Player }
	local list = {}
	for _, player in roundPlayers do
		if not isOut[player] then
			if isAlive(player) then
				table.insert(list, player)
			else
				isOut[player] = true
				table.insert(outs, { player = player, at = elapsed })
			end
		end
	end
	return list
end

-- Knocks out anyone off the lane, dead or rootless too long. Returns the characters still in play, by model.
local function checkPlayers(players: { Player }, elapsed: number): { [Model]: Player }
	local inPlay: { [Model]: Player } = {}
	local config = cfg()
	local laneSize = (lane :: BasePart).Size
	for _, player in players do
		local character = player.Character
		local root = rootOf(player)
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health <= 0 then
			knockOut(player, "Reset", elapsed)
		elseif not root then
			local since = rootlessSince[player] or elapsed
			rootlessSince[player] = since
			if elapsed - since > config.NoRootGraceSeconds then
				knockOut(player, "Reset", elapsed)
			end
		else
			rootlessSince[player] = nil
			if not placedAt[player] then
				placeAtSpawn(player, table.find(roundPlayers, player) :: number, elapsed)
			end
			local at = placedAt[player]
			local settling = at ~= nil and elapsed - at < config.SettleSeconds
			if not settling and BowlingRules.isOffLane(config, offsetOnLane(root.Position), laneSize) then
				knockOut(player, "LaneOut", elapsed)
			elseif character then
				inPlay[character] = player
			end
		end
	end
	return inPlay
end

local function removeBall(i: number)
	local entry = table.remove(balls, i) :: BallEntry
	entry.part:Destroy()
end

-- Rolls each ball, removes the ones whose wave ended or that left the lane, and hits who they touch.
local function stepBalls(inPlay: { [Model]: Player }, elapsed: number)
	local config = cfg()
	local laneSize = (lane :: BasePart).Size
	local laneCFrame = (lane :: BasePart).CFrame
	local characters: { Instance } = {}
	for character in inPlay do
		table.insert(characters, character)
	end
	overlap.FilterDescendantsInstances = characters
	overlap.MaxParts = config.HitQueryMaxParts

	for i = #balls, 1, -1 do
		local entry = balls[i]
		local part = entry.part
		if elapsed >= entry.wave.endsAt or BowlingRules.isOffLane(config, offsetOnLane(part.Position), laneSize) then
			removeBall(i)
			continue
		end
		local forward, side = BowlingRules.ballVelocity(config, entry.wave, elapsed - entry.releasedAt, entry.curveSign)
		local flat = rollDirection * forward + laneCFrame.RightVector * side
		local velocity = Vector3.new(flat.X, part.AssemblyLinearVelocity.Y, flat.Z)
		part.AssemblyLinearVelocity = velocity
		local radius = part.Size.Y / 2
		-- Spin to match the roll: up x velocity, over the radius (no slip at the bottom).
		part.AssemblyAngularVelocity = Vector3.new(flat.Z, 0, -flat.X) / radius

		if #characters == 0 then
			continue
		end
		local touched: { Player } = {}
		local seen: { [Player]: boolean } = {}
		for _, hitPart in workspace:GetPartBoundsInRadius(part.Position, radius + config.HitMargin, overlap) do
			local character = hitPart:FindFirstAncestorOfClass("Model")
			-- Limbs can sit in accessories or tools inside the character, so walk up to the character model.
			while character and not inPlay[character] do
				character = character:FindFirstAncestorOfClass("Model")
			end
			local player = character and inPlay[character]
			if player and not seen[player] then
				seen[player] = true
				table.insert(touched, player)
			end
		end
		for _, player in BowlingRules.unhit(entry.state, touched) do
			local character = player.Character :: Model
			local root = rootOf(player) :: BasePart
			local impulse = BowlingRules.hitImpulse(config, velocity, part.Position, root.Position)
			-- Refused inside the knockback immunity window: not counted, so the next step tries again.
			if knockback(character, impulse) and BowlingRules.recordHit(config, entry.state, player) then
				fireStrike(entry.state.hits, part.Position)
			end
		end
	end
end

-- One server step at time `t`. Called from Heartbeat while the round runs; specs call it directly.
function BowlingRound.step(t: number)
	if not lane then
		return
	end
	local elapsed = t - startedAt
	spawnDue(elapsed)
	local inPlay = checkPlayers(stillIn(elapsed), elapsed)
	stepBalls(inPlay, elapsed)
end

function BowlingRound.start(arena: Instance, players: { Player })
	BowlingRound.stop()
	generation += 1

	local lanePart = arena:FindFirstChild("Lane")
	if not lanePart or not lanePart:IsA("BasePart") then
		arena = BowlingRound.getArena()
		lanePart = arena:FindFirstChild("Lane")
	end
	local laneBase = lanePart :: BasePart
	lane = laneBase
	local ballTemplate = arena:FindFirstChild("Ball")
	template = if ballTemplate and ballTemplate:IsA("BasePart") then ballTemplate else nil
	ballSpawns = partsIn(arena, "BallSpawns")
	spawns = partsIn(arena, "Spawns")
	if #ballSpawns == 0 then
		warn(`[BowlingRound] no parts in {arena:GetFullName()}.BallSpawns, so no balls will roll`)
	end
	if #spawns == 0 then
		warn(`[BowlingRound] no parts in {arena:GetFullName()}.Spawns`)
	end
	-- Along the lane's Z, from the ball end toward its centre.
	local look = laneBase.CFrame.LookVector
	local fromBalls = laneBase.Position - (if #ballSpawns > 0 then ballSpawns[1].Position else laneBase.Position)
	rollDirection = if fromBalls:Dot(look) < 0 then -look else look

	local existing = arena:FindFirstChild("Balls")
	if existing then
		existing:Destroy()
	end
	ballFolder = makeFolder("Balls", arena)
	startedAt = now()
	roundPlayers = table.clone(players)
	folder = deps.stateFolder or ReplicatedStorage:FindFirstChild("RoundState")
	for index, player in roundPlayers do
		placeAtSpawn(player, index, 0)
	end
	publishWave(0)

	local heartbeat = deps.heartbeat or RunService.Heartbeat
	connection = heartbeat:Connect(function()
		BowlingRound.step(now())
	end)
end

-- Points per wave survived (Config.Bowling.PointsPerWave), finish order by place. Players who left get 0.
function BowlingRound.stop(): Types.RoundResults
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
	local results = BowlingRules.results(cfg(), roundPlayers, outs, left, now() - startedAt)

	for _, entry in balls do
		entry.part:Destroy()
	end
	if ballFolder then
		ballFolder:Destroy()
	end
	if folder then
		folder:SetAttribute("BowlingWave", nil)
	end

	lane = nil
	template = nil
	ballFolder = nil
	balls = {}
	released = {}
	ballSpawns = {}
	spawns = {}
	roundPlayers = {}
	placedAt = {}
	rootlessSince = {}
	outs = {}
	isOut = {}
	folder = nil
	publishedWave = nil
	overlap.FilterDescendantsInstances = {}
	return results
end

return BowlingRound
