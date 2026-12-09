--!strict
-- The round's rules are specced in tests/unit/shared/Rounds/Bowling/. These specs check the server side: balls
-- spawned, rolled and cleaned up in Workspace, the hit query, lane-out, strikes, the replicated contract and the
-- results. The clock, heartbeat, delays, knockback, the strike remote and elimination are passed in, so nothing
-- here waits on real time. The spec never yields, so physics doesn't move a ball between two steps.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local BowlingRound = require(ServerScriptService.Server.rounds.BowlingRound)
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local CONFIG: BowlingRound.RoundConfig = {
	WaveCount = 6,
	FirstWaveSeconds = 3,
	WaveEverySeconds = 9,
	WaveSeconds = 8,
	FirstWaveBalls = 1,
	BallsPerWave = 1,
	BallGapSeconds = 0.5,
	FirstWaveSpeed = 30,
	SpeedPerWave = 6,
	CurveFromWave = 5,
	CurveAcceleration = 10,
	MaxCurveSpeed = 15,
	MaxActiveBalls = 8,
	HitMargin = 1,
	StrikeMinHits = 3,
	HitHorizontal = 70,
	HitLift = 60,
	EdgeMargin = 3,
	FallDepth = 6,
	PointsPerWave = 2,
	BallDiameter = 10,
	HitQueryMaxParts = 64,
	OutDelaySeconds = 1,
	NoRootGraceSeconds = 2,
	SettleSeconds = 2,
	SettleRadius = 6,
}

type FakePlayer = {
	Name: string,
	UserId: number,
	Character: Model?,
}

type Push = { character: Model, impulse: Vector3, source: string?, opts: any }

local created: { Instance } = {}
local clock = 0
local randomValue = 0
local knockbackResult = true
local alive: { [Player]: boolean } = {}
local reasons: { [Player]: string } = {}
local eliminated: { { player: Player, reason: string } } = {}
local delayed: { () -> () } = {}
local pushes: { Push } = {}
local strikes: { { hitCount: number, position: Vector3 } } = {}
local stateFolder: Folder
local heartbeat: BindableEvent

local function track<T>(instance: T & Instance): T
	table.insert(created, instance)
	return instance
end

local function makeCharacter(name: string): Model
	local character = track(Instance.new("Model"))
	character.Name = name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Size = Vector3.new(2, 2, 1)
	root.Position = Vector3.new(0, 4, 0)
	root.Parent = character
	character.PrimaryPart = root
	Instance.new("Humanoid").Parent = character
	character.Parent = workspace
	return character
end

local nextUserId = 3000

-- A stand-in for a Player: real Players can't be created in tests.
local function makePlayer(name: string): Player
	nextUserId += 1
	local fake: FakePlayer = { Name = name, UserId = nextUserId, Character = makeCharacter(name) }
	local player = (fake :: any) :: Player
	alive[player] = true
	return player
end

local function makePlayers(count: number): { Player }
	local players = {}
	for i = 1, count do
		table.insert(players, makePlayer(`p{i}`))
	end
	return players
end

local function rootOf(player: Player): BasePart
	return (player.Character :: Model).PrimaryPart :: BasePart
end

local function moveTo(player: Player, position: Vector3)
	rootOf(player).Position = position
end

local function makePart(name: string, size: Vector3, position: Vector3, parent: Instance): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = position
	part.Parent = parent
	return part
end

-- A 40 x 160 lane with its top at Y = 1, one ball spawn at the -Z end and two player spawns at the +Z end,
-- so balls roll toward +Z.
local function makeArena(): (Model, BasePart)
	local arena = track(Instance.new("Model"))
	arena.Name = "Bowling"
	local lane = makePart("Lane", Vector3.new(40, 2, 160), Vector3.zero, arena)
	local ballSpawns = Instance.new("Folder")
	ballSpawns.Name = "BallSpawns"
	ballSpawns.Parent = arena
	makePart("BallSpawnA", Vector3.new(2, 1, 2), Vector3.new(0, 1, -70), ballSpawns)
	local spawns = Instance.new("Folder")
	spawns.Name = "Spawns"
	spawns.Parent = arena
	makePart("SpawnA", Vector3.new(4, 1, 4), Vector3.new(-10, 1, 60), spawns)
	makePart("SpawnB", Vector3.new(4, 1, 4), Vector3.new(10, 1, 60), spawns)
	arena.Parent = workspace
	return arena, lane
end

local function ballsIn(arena: Instance): { BasePart }
	local balls = {}
	local folder = arena:FindFirstChild("Balls")
	if folder then
		for _, child in folder:GetChildren() do
			if child:IsA("BasePart") then
				table.insert(balls, child)
			end
		end
	end
	return balls
end

-- Moves the clock to `t` and steps the round, like one server Heartbeat.
local function at(t: number)
	clock = t
	BowlingRound.step(clock)
end

local function runDelayed()
	local pending = delayed
	delayed = {}
	for _, fn in pending do
		fn()
	end
end

beforeEach(function()
	clock = 0
	randomValue = 0
	knockbackResult = true
	table.clear(alive)
	table.clear(reasons)
	table.clear(eliminated)
	table.clear(pushes)
	table.clear(strikes)
	delayed = {}
	stateFolder = track(Instance.new("Folder"))
	heartbeat = track(Instance.new("BindableEvent"))
	BowlingRound.init({
		config = CONFIG,
		now = function()
			return clock
		end,
		heartbeat = heartbeat.Event,
		stateFolder = stateFolder,
		random = function()
			return randomValue
		end,
		knockback = function(character: Model, impulse: Vector3, source: string?, opts: any): boolean
			if knockbackResult then
				table.insert(pushes, { character = character, impulse = impulse, source = source, opts = opts })
			end
			return knockbackResult
		end,
		fireStrike = function(hitCount: number, position: Vector3)
			table.insert(strikes, { hitCount = hitCount, position = position })
		end,
		eliminate = function(player: Player, reason: string): boolean
			if not alive[player] then
				return false
			end
			alive[player] = false
			reasons[player] = reason
			table.insert(eliminated, { player = player, reason = reason })
			return true
		end,
		isAlive = function(player: Player): boolean
			return alive[player] == true
		end,
		reasonOut = function(player: Player): string?
			return reasons[player]
		end,
		after = function(_seconds: number, fn: () -> ())
			table.insert(delayed, fn)
		end,
	})
end)

afterEach(function()
	BowlingRound.stop()
	BowlingRound.init(nil)
	for _, instance in created do
		instance:Destroy()
	end
	table.clear(created)
end)

describe("BowlingRound", function()
	describe("start", function()
		it("puts players on the spawns facing the ball end, and publishes BowlingWave 0", function()
			local arena = makeArena()
			local players = makePlayers(2)
			BowlingRound.start(arena, players)

			expect(rootOf(players[1]).Position.X).toBeCloseTo(-10)
			expect(rootOf(players[2]).Position.X).toBeCloseTo(10)
			expect(rootOf(players[1]).Position.Y).toBeGreaterThan(1)
			-- Balls come from -Z, so players look toward -Z.
			expect(rootOf(players[1]).CFrame.LookVector.Z).toBeCloseTo(-1)
			expect(stateFolder:GetAttribute("BowlingWave")).toBe(0)
		end)
	end)

	describe("waves", function()
		it("rolls the first wave's ball from a ball spawn at its start, tagged BowlingBall", function()
			local arena = makeArena()
			BowlingRound.start(arena, makePlayers(2))

			at(2.9)
			expect(#ballsIn(arena)).toBe(0)
			at(3)
			local balls = ballsIn(arena)
			expect(#balls).toBe(1)
			expect(stateFolder:GetAttribute("BowlingWave")).toBe(1)
			expect(CollectionService:HasTag(balls[1], "BowlingBall")).toBe(true)
			expect(balls[1].Anchored).toBe(false)
			expect(balls[1].Position.Z).toBeCloseTo(-70)
			expect(balls[1].Position.Y).toBeCloseTo(6) -- resting on the spawn: its radius above it
		end)

		it("rolls a ball down the lane toward the players at the wave's speed", function()
			local arena = makeArena()
			BowlingRound.start(arena, makePlayers(2))
			at(3)
			local ball = ballsIn(arena)[1]
			ball.Anchored = true -- the spec checks the velocity the server set, not physics
			at(3.1)

			expect(ball.AssemblyLinearVelocity.Z).toBeCloseTo(30)
			expect(ball.AssemblyLinearVelocity.X).toBeCloseTo(0)
		end)

		it("releases each wave's balls BallGapSeconds apart, one more per wave", function()
			local arena = makeArena()
			BowlingRound.start(arena, makePlayers(2))
			at(12)
			expect(#ballsIn(arena)).toBe(1)
			at(12.5)
			expect(#ballsIn(arena)).toBe(2)
			expect(stateFolder:GetAttribute("BowlingWave")).toBe(2)
		end)

		it("curves a centre ball of the last waves sideways, the way the random roll says", function()
			local arena = makeArena()
			randomValue = 0.9
			BowlingRound.start(arena, makePlayers(2))
			at(39)
			local ball = ballsIn(arena)[1]
			ball.Anchored = true
			at(40)
			expect(ball.AssemblyLinearVelocity.X).toBeCloseTo(10)
			expect(ball:GetAttribute("CurveSign")).toBe(1)
			BowlingRound.stop()

			randomValue = 0.1
			clock = 0
			BowlingRound.start(arena, makePlayers(2))
			at(39)
			local other = ballsIn(arena)[1]
			other.Anchored = true
			at(40)
			expect(other.AssemblyLinearVelocity.X).toBeCloseTo(-10)
		end)

		it("curves an off-centre ball toward the lane's centre, whatever the random roll", function()
			local arena = makeArena()
			local ballSpawn = (arena:FindFirstChild("BallSpawns") :: Instance):FindFirstChild("BallSpawnA") :: BasePart
			ballSpawn.Position = Vector3.new(14, 1, -70)
			randomValue = 0.9
			BowlingRound.start(arena, makePlayers(2))
			at(39)
			local ball = ballsIn(arena)[1]
			ball.Anchored = true
			at(40)

			expect(ball.AssemblyLinearVelocity.X).toBeCloseTo(-10)
			expect(ball:GetAttribute("CurveSign")).toBe(-1)
		end)

		it("marks each ball with its wave, and counts its landed hits on it", function()
			local arena = makeArena()
			local players = makePlayers(2)
			BowlingRound.start(arena, players)
			at(3)
			local ball = ballsIn(arena)[1]
			ball.Anchored = true
			expect(ball:GetAttribute("Wave")).toBe(1)
			expect(ball:GetAttribute("Hits")).toBe(0)
			moveTo(players[1], ball.Position + Vector3.new(1, 0, 2))
			at(3.1)
			moveTo(players[2], ball.Position + Vector3.new(-1, 0, 2))
			at(3.2)

			expect(ball:GetAttribute("Hits")).toBe(2)
		end)

		it("publishes when the next wave starts, in server time, and clears it after the last one", function()
			local arena = makeArena()
			clock = 100
			BowlingRound.start(arena, makePlayers(2))
			expect(stateFolder:GetAttribute("BowlingNextWaveAt")).toBe(103)
			at(103)
			expect(stateFolder:GetAttribute("BowlingNextWaveAt")).toBe(112)
			at(148)
			expect(stateFolder:GetAttribute("BowlingWave")).toBe(6)
			expect(stateFolder:GetAttribute("BowlingNextWaveAt")).toBeNil()
			BowlingRound.stop()
			expect(stateFolder:GetAttribute("BowlingNextWaveAt")).toBeNil()
		end)

		it("cleans up a wave's balls when it ends", function()
			local arena = makeArena()
			BowlingRound.start(arena, makePlayers(2))
			at(3)
			at(10.9)
			expect(#ballsIn(arena)).toBe(1)
			at(11)
			expect(#ballsIn(arena)).toBe(0)
		end)

		it("removes a ball as soon as it leaves the lane", function()
			local arena = makeArena()
			BowlingRound.start(arena, makePlayers(2))
			at(3)
			local ball = ballsIn(arena)[1]
			ball.Anchored = true
			ball.Position = Vector3.new(0, 6, 90)
			at(3.1)

			expect(#ballsIn(arena)).toBe(0)
			expect(ball.Parent).toBeNil()
		end)

		it("never has more than MaxActiveBalls rolling, even when waves overlap", function()
			local config = table.clone(CONFIG)
			config.MaxActiveBalls = 3
			config.WaveSeconds = 12 -- each wave's balls are still rolling when the next wave starts
			local arena = makeArena()
			BowlingRound.init({
				config = config,
				now = function()
					return clock
				end,
				stateFolder = stateFolder,
				heartbeat = heartbeat.Event,
			})
			BowlingRound.start(arena, makePlayers(2))
			for _, t in { 3, 12, 12.5, 21, 21.5, 22 } do
				at(t)
				for _, ball in ballsIn(arena) do
					ball.Anchored = true -- stays on the lane, so only the cap removes or holds back balls
				end
			end

			-- Wave 2's 2 balls are still rolling, so wave 3 gets 1 of its 3.
			expect(#ballsIn(arena)).toBe(3)
		end)
	end)

	describe("hits", function()
		it("launches and ragdolls a player the ball touches, once per ball", function()
			local arena = makeArena()
			local players = makePlayers(2)
			BowlingRound.start(arena, players)
			at(3)
			local ball = ballsIn(arena)[1]
			ball.Anchored = true
			moveTo(players[1], ball.Position + Vector3.new(3, 0, 1))

			at(3.1)
			at(3.2)

			expect(#pushes).toBe(1)
			expect(pushes[1].character).toBe(players[1].Character)
			expect(pushes[1].source).toBe("Bowling")
			expect(pushes[1].opts.ragdoll).toBe(true)
			expect(pushes[1].impulse.Y).toBe(60)
			expect(pushes[1].impulse.Z > 0).toBe(true)
		end)

		it("leaves players the ball doesn't reach alone", function()
			local arena = makeArena()
			local players = makePlayers(2)
			BowlingRound.start(arena, players)
			at(3)
			local ball = ballsIn(arena)[1]
			ball.Anchored = true
			moveTo(players[1], ball.Position + Vector3.new(9, 0, 0))
			at(3.1)

			expect(#pushes).toBe(0)
		end)

		it(
			"tries again next step when the push is refused (knockback immunity), and counts it once it lands",
			function()
				local arena = makeArena()
				local players = makePlayers(3)
				BowlingRound.start(arena, players)
				at(3)
				local ball = ballsIn(arena)[1]
				ball.Anchored = true
				for i, player in players do
					moveTo(player, ball.Position + Vector3.new(i - 2, 0, 2))
				end
				knockbackResult = false
				at(3.1)
				expect(#strikes).toBe(0)

				knockbackResult = true
				at(3.2)
				expect(#pushes).toBe(3)
				expect(#strikes).toBe(1)
			end
		)

		it(
			"fires one strike with the hit count and the ball's position when one ball hits StrikeMinHits players",
			function()
				local arena = makeArena()
				local players = makePlayers(4)
				BowlingRound.start(arena, players)
				at(3)
				local ball = ballsIn(arena)[1]
				ball.Anchored = true
				for i = 1, 3 do
					moveTo(players[i], ball.Position + Vector3.new(i - 2, 0, 2))
				end
				at(3.1)
				ball.Position += Vector3.new(0, 0, 1)
				moveTo(players[4], ball.Position + Vector3.new(0, 0, 3))
				at(3.2)

				expect(#strikes).toBe(1)
				expect(strikes[1].hitCount).toBe(3)
				expect((strikes[1].position - (ball.Position - Vector3.new(0, 0, 1))).Magnitude).toBeCloseTo(0)
				expect(#pushes).toBe(4)
			end
		)

		it("doesn't fire a strike for fewer hits", function()
			local arena = makeArena()
			local players = makePlayers(2)
			BowlingRound.start(arena, players)
			at(3)
			local ball = ballsIn(arena)[1]
			ball.Anchored = true
			moveTo(players[1], ball.Position + Vector3.new(1, 0, 2))
			moveTo(players[2], ball.Position + Vector3.new(-1, 0, 2))
			at(3.1)

			expect(#pushes).toBe(2)
			expect(#strikes).toBe(0)
		end)

		it("never hits a player who is out", function()
			local arena = makeArena()
			local players = makePlayers(2)
			BowlingRound.start(arena, players)
			at(3)
			local ball = ballsIn(arena)[1]
			ball.Anchored = true
			alive[players[1]] = false
			moveTo(players[1], ball.Position + Vector3.new(1, 0, 2))
			at(3.1)

			expect(#pushes).toBe(0)
		end)
	end)

	describe("lane-out", function()
		it("knocks out a player whose root leaves the lane, OutDelaySeconds later", function()
			local arena = makeArena()
			local players = makePlayers(2)
			BowlingRound.start(arena, players)
			at(0.1) -- the server sees everyone on their spawn
			moveTo(players[1], Vector3.new(30, 4, 0))
			at(0.2)
			expect(eliminated).toEqual({})

			runDelayed()
			expect(eliminated).toEqual({ { player = players[1], reason = "LaneOut" } })
		end)

		it("knocks out a player who falls below the lane", function()
			local arena = makeArena()
			local players = makePlayers(2)
			BowlingRound.start(arena, players)
			at(0.1)
			moveTo(players[2], Vector3.new(0, -20, 0))
			at(0.2)
			runDelayed()

			expect(eliminated).toEqual({ { player = players[2], reason = "LaneOut" } })
		end)

		it("knocks out a player whose character died, or who has had no root for too long", function()
			local arena = makeArena()
			local players = makePlayers(3)
			BowlingRound.start(arena, players)
			local humanoid = (players[1].Character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
			humanoid.Health = 0
			rootOf(players[2]):Destroy()
			at(1)
			at(2.9)
			runDelayed()
			expect(#eliminated).toBe(1)
			at(3.5)
			runDelayed()

			expect(eliminated).toEqual({
				{ player = players[1], reason = "Reset" },
				{ player = players[2], reason = "Reset" },
			})
		end)

		it("keeps a player in while their move to the spawn hasn't reached the server yet", function()
			local arena = makeArena()
			local players = makePlayers(2)
			BowlingRound.start(arena, players)
			moveTo(players[1], Vector3.new(0, 4, 300)) -- the lobby, from a packet sent before the move reached them
			at(0.5)
			at(1.9)
			runDelayed()

			expect(eliminated).toEqual({})
		end)

		it("counts lane-out at once after the server has seen the player on their spawn", function()
			local arena = makeArena()
			local players = makePlayers(2)
			BowlingRound.start(arena, players)
			at(0.1)
			moveTo(players[1], Vector3.new(0, 4, 300))
			at(0.2)
			runDelayed()

			expect(eliminated).toEqual({ { player = players[1], reason = "LaneOut" } })
		end)

		it("places a player still stale at SettleSeconds again once, and only then counts lane-out", function()
			local arena = makeArena()
			local players = makePlayers(2)
			BowlingRound.start(arena, players)
			moveTo(players[1], Vector3.new(0, 4, 300))
			at(2.1)
			runDelayed()
			expect(eliminated).toEqual({})
			expect(rootOf(players[1]).Position.Z).toBeCloseTo(60) -- back on the spawn

			moveTo(players[1], Vector3.new(0, 4, 300)) -- still stale
			at(4)
			runDelayed()
			expect(eliminated).toEqual({})
			at(4.2)
			runDelayed()
			expect(eliminated).toEqual({ { player = players[1], reason = "LaneOut" } })
		end)

		it("uses the placeholder when the arena has no Spawns or no BallSpawns, so nobody is put out", function()
			for _, folderName in { "Spawns", "BallSpawns" } do
				local arena = makeArena()
				local folder = arena:FindFirstChild(folderName) :: Instance
				folder:ClearAllChildren()
				local hadArenas = workspace:FindFirstChild("Arenas") ~= nil
				local players = makePlayers(2)
				clock = 0
				BowlingRound.start(arena, players)
				local arenas = workspace:FindFirstChild("Arenas") :: Instance
				local placeholder = arenas:FindFirstChild("Bowling") :: Instance
				track(placeholder)
				if not hadArenas then
					track(arenas)
				end
				at(0.1)
				at(3)
				runDelayed()

				expect(eliminated).toEqual({})
				expect(rootOf(players[1]).Position.X).toBeGreaterThan(500)
				expect(#ballsIn(placeholder)).toBe(1)
				BowlingRound.stop()
				placeholder:Destroy()
			end
		end)

		it("keeps players standing on the lane in", function()
			local arena = makeArena()
			local players = makePlayers(2)
			BowlingRound.start(arena, players)
			at(1)
			at(2)
			runDelayed()

			expect(eliminated).toEqual({})
		end)
	end)

	describe("stop", function()
		it("removes the balls and BowlingWave mid-wave, and drops knockouts still waiting", function()
			local arena = makeArena()
			local players = makePlayers(2)
			BowlingRound.start(arena, players)
			at(3)
			moveTo(players[1], Vector3.new(30, 4, 0))
			at(3.1)

			BowlingRound.stop()
			runDelayed()

			expect(#ballsIn(arena)).toBe(0)
			expect(arena:FindFirstChild("Balls")).toBeNil()
			expect(stateFolder:GetAttribute("BowlingWave")).toBeNil()
			expect(eliminated).toEqual({})
		end)

		it("scores waves survived, in reverse order of going out, and 0 for players who left", function()
			local arena = makeArena()
			local players = makePlayers(3)
			BowlingRound.start(arena, players)
			at(12)
			moveTo(players[1], Vector3.new(30, 4, 0))
			at(14) -- out after wave 1 ended: 1 wave
			runDelayed()
			alive[players[2]] = false
			reasons[players[2]] = "Left"
			at(30)

			local results = BowlingRound.stop()

			expect(results.finishOrder).toEqual({ players[3], players[1] })
			expect(results.points[players[3]]).toBe(8) -- waves 1 to 4 started
			expect(results.points[players[1]]).toBe(2)
			expect(results.points[players[2]]).toBe(0)
		end)
	end)

	describe("the arena's own Balls child", function()
		it("keeps an arena part that happens to be named Balls, and still rolls balls in the round's folder", function()
			local arena = makeArena()
			local theirs = makePart("Balls", Vector3.new(1, 1, 1), Vector3.new(0, 30, 0), arena)
			BowlingRound.start(arena, makePlayers(2))
			at(3)

			expect(theirs.Parent).toBe(arena)
			expect(#ballsIn(arena)).toBe(1)
		end)
	end)

	describe("getArena", function()
		it("builds a placeholder arena with the contract's parts when Workspace has none", function()
			local arenas = workspace:FindFirstChild("Arenas")
			local existing = arenas and arenas:FindFirstChild("Bowling")
			if existing then
				return -- a real arena is in this place; nothing to build
			end
			local arena = BowlingRound.getArena()
			track(arena)
			if not arenas then
				track(workspace:FindFirstChild("Arenas") :: Instance)
			end

			expect(arena:IsDescendantOf(workspace)).toBe(true)
			expect((arena:FindFirstChild("Lane") :: Instance):IsA("BasePart")).toBe(true)
			expect(#(arena:FindFirstChild("BallSpawns") :: Instance):GetChildren()).toBeGreaterThan(0)
			expect(#(arena:FindFirstChild("Spawns") :: Instance):GetChildren()).toBeGreaterThan(0)
			expect(BowlingRound.getArena()).toBe(arena)
		end)

		it(
			"rolls a placeholder ball when the arena has no Ball, and clones the arena's Ball when it has one",
			function()
				local arena = makeArena()
				BowlingRound.start(arena, makePlayers(2))
				at(3)
				expect(ballsIn(arena)[1].Size).toEqual(Vector3.new(10, 10, 10))
				BowlingRound.stop()

				local template = makePart("Ball", Vector3.new(8, 8, 8), Vector3.new(0, 50, 0), arena)
				template.Color = Color3.fromRGB(255, 0, 255)
				Instance.new("Script").Parent = template -- a mistake in the arena: must not run per ball
				local eye = makePart("Eye", Vector3.new(2, 2, 1), Vector3.new(0, 52, -4), template) -- left anchored
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = template
				weld.Part1 = eye
				weld.Parent = eye
				local outside = makePart("Outside", Vector3.new(1, 1, 1), Vector3.new(0, 60, 0), arena)
				local stray = Instance.new("WeldConstraint") -- welds the ball to a part outside it
				stray.Part0 = template
				stray.Part1 = outside
				stray.Parent = template
				clock = 0
				BowlingRound.start(arena, makePlayers(2))
				at(3)
				local ball = ballsIn(arena)[1]

				expect(ball.Size).toEqual(Vector3.new(8, 8, 8))
				expect(ball.Color).toEqual(template.Color)
				expect(ball.Position.Y).toBeCloseTo(5)
				expect(template.Parent).toBe(arena)
				expect(ball:FindFirstChildWhichIsA("BaseScript", true)).toBeNil()
				local ballEye = ball:FindFirstChild("Eye") :: BasePart
				expect(ballEye.Anchored).toBe(false)
				for _, d in ball:GetDescendants() do
					if d:IsA("WeldConstraint") then
						local part1: Instance? = d.Part1
						expect(part1 and part1:IsDescendantOf(ball)).toBe(true)
					end
				end
			end
		)
	end)
end)

return nil
