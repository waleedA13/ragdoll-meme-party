--!strict
-- The round's rules are specced in tests/unit/shared/Rounds/RisingSoup/. These specs check the server side:
-- the soup and platforms moving in Workspace, the height check, elimination, the replicated contract and the results.
-- The clock, heartbeat, delays and elimination are passed in, so nothing here waits on real time.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local RisingSoupRound = require(ServerScriptService.Server.rounds.RisingSoupRound)
local RoundService = require(ServerScriptService.Server.services.RoundService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local CONFIG: RisingSoupRound.RoundConfig = {
	RiseEverySeconds = 10,
	RiseStepStuds = 3,
	RiseSeconds = 2,
	SinkStudsPerSecond = 1,
	MaxSinkStuds = 6,
	RecoverStudsPerSecond = 2,
	MaxTiltDegrees = 15,
	TiltDegreesPerSecond = 30,
	StandHeight = 6,
	EdgeMargin = 1,
	OutDelaySeconds = 1,
	NoRootGraceSeconds = 2,
}

local SOUP_TOP = 0 -- the soup part's top face starts here

type FakePlayer = {
	Name: string,
	UserId: number,
	Character: Model?,
	_attributes: { [string]: any },
}

local created: { Instance } = {}
local clock = 0
local alive: { [Player]: boolean } = {}
local reasons: { [Player]: string } = {}
local eliminated: { { player: Player, reason: string } } = {}
local delayed: { () -> () } = {}
local lastStanding: (({ Player }) -> ())? = nil
local stateFolder: Folder
local heartbeat: BindableEvent

local function track<T>(instance: T & Instance): T
	table.insert(created, instance)
	return instance
end

local function makeCharacter(name: string, position: Vector3): Model
	local character = track(Instance.new("Model"))
	character.Name = name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Size = Vector3.new(2, 2, 1)
	root.Position = position
	root.Parent = character
	character.PrimaryPart = root
	Instance.new("Humanoid").Parent = character
	character.Parent = workspace
	return character
end

local nextUserId = 2000

-- A stand-in for a Player: real Players can't be created in tests. Players start well above the soup.
local function makePlayer(name: string): Player
	nextUserId += 1
	local fake: FakePlayer = {
		Name = name,
		UserId = nextUserId,
		Character = makeCharacter(name, Vector3.new(0, 50, 0)),
		_attributes = {},
	}
	local methods = fake :: any
	function methods.SetAttribute(self: FakePlayer, key: string, value: any)
		self._attributes[key] = value
	end
	function methods.GetAttribute(self: FakePlayer, key: string): any
		return self._attributes[key]
	end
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

-- Workspace-free arena: Soup (top face at SOUP_TOP), two platforms side by side (tops at Y = 11), two spawns.
local function makeArena(): (Model, BasePart, BasePart, BasePart)
	local arena = track(Instance.new("Model"))
	arena.Name = "RisingSoup"
	local soup = makePart("Soup", Vector3.new(100, 10, 100), Vector3.new(0, SOUP_TOP - 5, 0), arena)
	local platforms = Instance.new("Folder")
	platforms.Name = "Platforms"
	platforms.Parent = arena
	local left = makePart("Left", Vector3.new(10, 2, 10), Vector3.new(-5, 10, 0), platforms)
	local right = makePart("Right", Vector3.new(10, 2, 10), Vector3.new(5, 10, 0), platforms)
	local spawns = Instance.new("Folder")
	spawns.Name = "Spawns"
	spawns.Parent = arena
	makePart("SpawnA", Vector3.new(4, 1, 4), Vector3.new(-20, 20, 0), spawns)
	makePart("SpawnB", Vector3.new(4, 1, 4), Vector3.new(20, 20, 0), spawns)
	arena.Parent = workspace
	return arena, soup, left, right
end

local function soupTop(soup: BasePart): number
	return soup.Position.Y + soup.Size.Y / 2
end

-- Moves the clock to `t` and steps the round, like one server Heartbeat.
local function at(t: number)
	clock = t
	RisingSoupRound.step(clock)
end

local function runDelayed()
	local pending = delayed
	delayed = {}
	for _, fn in pending do
		fn()
	end
end

local function aliveCount(): { Player }
	local list = {}
	for player, isIn in alive do
		if isIn then
			table.insert(list, player)
		end
	end
	return list
end

local function leave(player: Player)
	alive[player] = false
	reasons[player] = "Left"
end

beforeEach(function()
	clock = 0
	table.clear(alive)
	table.clear(reasons)
	table.clear(eliminated)
	delayed = {}
	lastStanding = nil
	stateFolder = track(Instance.new("Folder"))
	heartbeat = track(Instance.new("BindableEvent"))
	RisingSoupRound.init({
		config = CONFIG,
		now = function()
			return clock
		end,
		heartbeat = heartbeat.Event,
		stateFolder = stateFolder,
		eliminate = function(player: Player, reason: string): boolean
			if not alive[player] then
				return false
			end
			alive[player] = false
			reasons[player] = reason
			table.insert(eliminated, { player = player, reason = reason })
			local left = aliveCount()
			if #left <= 1 and lastStanding then
				lastStanding(left)
			end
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
	RisingSoupRound.stop()
	RisingSoupRound.init(nil)
	for _, instance in created do
		instance:Destroy()
	end
	table.clear(created)
end)

describe("RisingSoupRound", function()
	describe("start", function()
		it("puts players above the spawns, spread over them", function()
			local arena = makeArena()
			local players = makePlayers(3)
			RisingSoupRound.start(arena, players)

			expect(rootOf(players[1]).Position.X).toBeCloseTo(-20)
			expect(rootOf(players[2]).Position.X).toBeCloseTo(20)
			expect(rootOf(players[3]).Position.X).never.toBeCloseTo(-20)
			for _, player in players do
				expect(rootOf(player).Position.Y).toBeGreaterThan(20)
			end
		end)
	end)

	describe("the soup", function()
		it("finds the surface of a rotated soup part (a cylinder on its side)", function()
			local arena, soup = makeArena()
			local cylinder = soup :: Part
			cylinder.Shape = Enum.PartType.Cylinder
			soup.Size = Vector3.new(10, 100, 100) -- the cylinder's length is along its own X
			soup.CFrame = CFrame.new(0, SOUP_TOP - 5, 0) * CFrame.Angles(0, 0, math.rad(90))
			RisingSoupRound.start(arena, makePlayers(2))

			expect(stateFolder:GetAttribute("SoupLevel")).toBeCloseTo(SOUP_TOP)
		end)

		it("publishes SoupLevel and SoupNextRiseAt at start", function()
			local arena = makeArena()
			clock = 100
			RisingSoupRound.start(arena, makePlayers(2))

			expect(stateFolder:GetAttribute("SoupLevel")).toBe(SOUP_TOP)
			expect(stateFolder:GetAttribute("SoupNextRiseAt")).toBe(110)
		end)

		it("rises smoothly from the server, and publishes the new level once when a rise starts", function()
			local arena, soup = makeArena()
			clock = 100
			RisingSoupRound.start(arena, makePlayers(2))

			at(109)
			expect(soupTop(soup)).toBeCloseTo(SOUP_TOP)
			at(110)
			expect(stateFolder:GetAttribute("SoupLevel")).toBe(SOUP_TOP + 3)
			expect(stateFolder:GetAttribute("SoupNextRiseAt")).toBe(120)
			at(111)
			expect(soupTop(soup)).toBeCloseTo(SOUP_TOP + 1.5)
			at(112)
			expect(soupTop(soup)).toBeCloseTo(SOUP_TOP + 3)
		end)

		it("goes back down and clears the contract when the round stops mid-rise", function()
			local arena, soup = makeArena()
			clock = 100
			RisingSoupRound.start(arena, makePlayers(2))
			at(121)

			RisingSoupRound.stop()

			expect(soupTop(soup)).toBeCloseTo(SOUP_TOP)
			expect(stateFolder:GetAttribute("SoupLevel")).toBeNil()
			expect(stateFolder:GetAttribute("SoupNextRiseAt")).toBeNil()
		end)
	end)

	describe("platforms", function()
		it("sink while someone stands on them and rise back when empty", function()
			local arena, _, left, right = makeArena()
			local players = makePlayers(2)
			RisingSoupRound.start(arena, players)
			moveTo(players[1], Vector3.new(-5, 14, 0)) -- on Left, centre
			moveTo(players[2], Vector3.new(30, 14, 0)) -- on nothing

			at(0.5)
			at(2.5)
			expect(left.Position.Y).toBeCloseTo(7.5)
			expect(right.Position.Y).toBeCloseTo(10)

			moveTo(players[1], Vector3.new(30, 14, 0))
			at(3.5)
			expect(left.Position.Y).toBeCloseTo(9.5)
		end)

		it("dip toward the side a player stands on", function()
			local arena, _, left = makeArena()
			local players = makePlayers(2)
			RisingSoupRound.start(arena, players)
			moveTo(players[2], Vector3.new(30, 14, 0))

			-- Stands near the +X edge of Left and rides it down.
			for t = 0.5, 8, 0.5 do
				moveTo(players[1], Vector3.new(-1, left.Position.Y + 4, 0))
				at(t)
			end

			local rightEdge = left.CFrame:PointToWorldSpace(Vector3.new(5, 1, 0))
			local leftEdge = left.CFrame:PointToWorldSpace(Vector3.new(-5, 1, 0))
			expect(rightEdge.Y).toBeLessThan(leftEdge.Y - 1)
		end)

		it("both sink under a player straddling them", function()
			local arena, _, left, right = makeArena()
			local players = makePlayers(2)
			RisingSoupRound.start(arena, players)
			moveTo(players[1], Vector3.new(0, 14, 0)) -- on the seam
			moveTo(players[2], Vector3.new(30, 14, 0))

			at(0.5)
			at(1.5)
			expect(left.Position.Y).toBeLessThan(10)
			expect(right.Position.Y).toBeLessThan(10)
		end)

		it("go back where they were when the round stops", function()
			local arena, _, left = makeArena()
			local before = left.CFrame
			local players = makePlayers(2)
			RisingSoupRound.start(arena, players)
			moveTo(players[1], Vector3.new(-4, 14, 0))
			at(0.5)
			at(3)

			RisingSoupRound.stop()

			expect(left.CFrame).toEqual(before)
		end)

		it("carry a player standing on one back up with it when the round stops", function()
			-- Snapping a sunk platform up through a standing character drops them through it into the void
			-- (Studio check: the winner died at Results).
			local arena, _, left = makeArena()
			local players = makePlayers(2)
			RisingSoupRound.start(arena, players)
			moveTo(players[2], Vector3.new(30, 14, 0))
			for t = 0.5, 8, 0.5 do
				moveTo(players[1], Vector3.new(-5, left.Position.Y + 4, 0)) -- rides it down, centre
				at(t)
			end
			expect(left.Position.Y).toBeCloseTo(4)
			local onPlatform = rootOf(players[1]).Position.Y - (left.Position.Y + left.Size.Y / 2)

			RisingSoupRound.stop()

			local afterStop = rootOf(players[1]).Position.Y - (left.Position.Y + left.Size.Y / 2)
			expect(afterStop).toBeCloseTo(onPlatform)
			expect(rootOf(players[2]).Position.Y).toBeCloseTo(14) -- not on a platform: left alone
		end)

		it("carry a player on the seam of two up once, not twice", function()
			local arena, _, left, right = makeArena()
			local players = makePlayers(2)
			RisingSoupRound.start(arena, players)
			moveTo(players[2], Vector3.new(30, 14, 0))
			for t = 0.5, 8, 0.5 do
				moveTo(players[1], Vector3.new(0, left.Position.Y + 4, 0)) -- on the seam, riding both down
				at(t)
			end
			expect(right.Position.Y).toBeCloseTo(left.Position.Y)
			local before = left.CFrame:PointToObjectSpace(rootOf(players[1]).Position)

			RisingSoupRound.stop()

			-- Same spot relative to the platform it was carried with; lifted twice would put it 6 studs higher.
			local after = left.CFrame:PointToObjectSpace(rootOf(players[1]).Position)
			expect(after.X).toBeCloseTo(before.X)
			expect(after.Y).toBeCloseTo(before.Y)
		end)
	end)

	describe("going under", function()
		it("knocks out a player whose root is below the surface, after OutDelaySeconds", function()
			local arena = makeArena()
			local players = makePlayers(3)
			RisingSoupRound.start(arena, players)
			moveTo(players[1], Vector3.new(30, SOUP_TOP - 1, 0))

			at(1)
			expect(eliminated).toEqual({})
			runDelayed()
			expect(eliminated).toEqual({ { player = players[1], reason = "Souped" } })
		end)

		it("leaves players above the surface in", function()
			local arena = makeArena()
			local players = makePlayers(2)
			RisingSoupRound.start(arena, players)
			moveTo(players[1], Vector3.new(30, SOUP_TOP + 0.5, 0))

			at(1)
			runDelayed()
			expect(eliminated).toEqual({})
		end)

		it("checks against the risen soup, mid-rise too", function()
			local arena = makeArena()
			local players = makePlayers(2)
			RisingSoupRound.start(arena, players)
			moveTo(players[1], Vector3.new(30, SOUP_TOP + 1, 0)) -- under once the soup passes 1 stud

			at(10.5) -- 0.75 studs up
			runDelayed()
			expect(eliminated).toEqual({})
			at(11) -- 1.5 studs up
			runDelayed()
			expect(eliminated).toEqual({ { player = players[1], reason = "Souped" } })
		end)

		it("counts a player only once while the knockout is delayed", function()
			local arena = makeArena()
			local players = makePlayers(3)
			RisingSoupRound.start(arena, players)
			moveTo(players[1], Vector3.new(30, SOUP_TOP - 1, 0))

			at(1)
			at(1.5)
			runDelayed()
			expect(#eliminated).toBe(1)
		end)

		it("knocks out a player whose character died (reset)", function()
			local arena = makeArena()
			local players = makePlayers(3)
			RisingSoupRound.start(arena, players)
			local humanoid = (players[1].Character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
			humanoid.Health = 0

			at(1)
			runDelayed()
			expect(eliminated).toEqual({ { player = players[1], reason = "Reset" } })
		end)

		it("skips a player with no character (loading) for up to NoRootGraceSeconds", function()
			local arena = makeArena()
			local players = makePlayers(2)
			RisingSoupRound.start(arena, players)
			local loading = players[1] :: any
			loading.Character = nil

			at(1)
			at(2.5)
			runDelayed()
			expect(eliminated).toEqual({})
		end)

		it("knocks out a player with no root for longer than NoRootGraceSeconds", function()
			-- A client can delete its own root; without a limit it would never be checked against the soup.
			local arena = makeArena()
			local players = makePlayers(3)
			RisingSoupRound.start(arena, players)
			local root = rootOf(players[1])
			root:Destroy()

			at(1)
			at(2.9)
			runDelayed()
			expect(eliminated).toEqual({})
			at(3.1)
			runDelayed()
			expect(eliminated).toEqual({ { player = players[1], reason = "Reset" } })
		end)

		it("starts the grace again once the root is back", function()
			local arena = makeArena()
			local players = makePlayers(2)
			RisingSoupRound.start(arena, players)
			local loading = players[1] :: any
			local character = loading.Character
			loading.Character = nil
			at(1.5)
			loading.Character = character
			at(2)
			loading.Character = nil
			at(3.5)
			runDelayed()
			expect(eliminated).toEqual({})
		end)

		it("puts a player whose character loads late on a spawn", function()
			local arena = makeArena()
			local players = makePlayers(2)
			local loading = players[2] :: any
			local character = loading.Character
			loading.Character = nil
			RisingSoupRound.start(arena, players)
			at(0.5)
			character:PivotTo(CFrame.new(0, -50, 0)) -- wherever the lobby put it, under the soup
			loading.Character = character

			at(1)
			runDelayed()
			expect(eliminated).toEqual({})
			expect(rootOf(players[2]).Position.X).toBeCloseTo(20) -- the second spawn
			expect(rootOf(players[2]).Position.Y).toBeGreaterThan(20)
		end)

		it("ignores a player who joined after the round started", function()
			local arena = makeArena()
			local players = makePlayers(2)
			RisingSoupRound.start(arena, players)
			local late = makePlayer("late")
			moveTo(late, Vector3.new(30, SOUP_TOP - 5, 0))

			at(1)
			runDelayed()
			expect(eliminated).toEqual({})
		end)

		it("drops a delayed knockout once the round has stopped", function()
			local arena = makeArena()
			local players = makePlayers(2)
			RisingSoupRound.start(arena, players)
			moveTo(players[1], Vector3.new(30, SOUP_TOP - 1, 0))
			at(1)

			RisingSoupRound.stop()
			runDelayed()
			expect(eliminated).toEqual({})
		end)
	end)

	describe("results", function()
		it("scores in reverse order of going under", function()
			local arena = makeArena()
			local players = makePlayers(3)
			RisingSoupRound.start(arena, players)
			moveTo(players[3], Vector3.new(30, SOUP_TOP - 1, 0))
			at(1)
			moveTo(players[2], Vector3.new(30, SOUP_TOP - 1, 0))
			at(2)
			runDelayed()

			local results = RisingSoupRound.stop()
			expect(results.finishOrder).toEqual({ players[1], players[2], players[3] })
			expect(results.points[players[1]]).toBe(10)
			expect(results.points[players[2]]).toBe(7)
			expect(results.points[players[3]]).toBe(5)
		end)

		it("gives the last players who go under in the same check a shared 1st", function()
			local arena = makeArena()
			local players = makePlayers(3)
			RisingSoupRound.start(arena, players)
			moveTo(players[3], Vector3.new(30, SOUP_TOP - 1, 0))
			at(1)
			moveTo(players[1], Vector3.new(30, SOUP_TOP - 1, 0))
			moveTo(players[2], Vector3.new(-30, SOUP_TOP - 1, 0))
			at(2)
			runDelayed()

			local results = RisingSoupRound.stop()
			expect(results.points[players[1]]).toBe(10)
			expect(results.points[players[2]]).toBe(10)
			expect(results.points[players[3]]).toBe(5)
		end)

		it("knocks everyone out when they all go under in the same frame, sharing 1st", function()
			local arena = makeArena()
			local players = makePlayers(3)
			RisingSoupRound.start(arena, players)
			for _, player in players do
				moveTo(player, Vector3.new(30, SOUP_TOP - 1, 0))
			end
			at(1)
			runDelayed()

			expect(#eliminated).toBe(3)
			local results = RisingSoupRound.stop()
			for _, player in players do
				expect(results.points[player]).toBe(10)
			end
		end)

		it("gives every survivor at the timer a shared 1st", function()
			local arena = makeArena()
			local players = makePlayers(4)
			RisingSoupRound.start(arena, players)
			moveTo(players[4], Vector3.new(30, SOUP_TOP - 1, 0))
			at(1)
			runDelayed()

			local results = RisingSoupRound.stop()
			expect(results.points[players[1]]).toBe(10)
			expect(results.points[players[2]]).toBe(10)
			expect(results.points[players[3]]).toBe(10)
			expect(results.points[players[4]]).toBe(2)
		end)

		it("gives players who left 0 points and no place, even after going under", function()
			local arena = makeArena()
			local players = makePlayers(4)
			RisingSoupRound.start(arena, players)
			leave(players[2])
			at(1)
			moveTo(players[3], Vector3.new(30, SOUP_TOP - 1, 0))
			at(2)
			leave(players[3]) -- left while the knockout was delayed
			moveTo(players[4], Vector3.new(30, SOUP_TOP - 1, 0))
			at(3)
			runDelayed()

			local results = RisingSoupRound.stop()
			expect(results.finishOrder).toEqual({ players[1], players[4] })
			expect(results.points[players[1]]).toBe(10)
			expect(results.points[players[2]]).toBe(0)
			expect(results.points[players[3]]).toBe(0)
			expect(results.points[players[4]]).toBe(7)
		end)

		it("never knocks out a player who left", function()
			local arena = makeArena()
			local players = makePlayers(3)
			RisingSoupRound.start(arena, players)
			leave(players[1])
			moveTo(players[1], Vector3.new(30, SOUP_TOP - 1, 0))
			at(1)
			runDelayed()

			expect(eliminated).toEqual({})
		end)
	end)

	describe("in the round loop", function()
		it("ends Playing early once one player is left", function()
			local arena = makeArena()
			local players = makePlayers(2)
			local folder = track(Instance.new("Folder"))
			local service = RoundService.new({
				config = { LobbySeconds = 20, VoteSeconds = 10, RoundSeconds = 75, ResultsSeconds = 8, MinPlayers = 2 },
				now = function()
					return clock
				end,
				getPlayerCount = function()
					return #players
				end,
				stateFolder = folder,
				failLoudly = true,
				rounds = {
					{
						round = {
							name = RisingSoupRound.name,
							start = RisingSoupRound.start,
							stop = RisingSoupRound.stop,
						},
						getArena = function()
							return arena
						end,
						getPlayers = function()
							return players
						end,
						onLastStanding = function(callback)
							lastStanding = callback
						end,
					},
				},
			})
			for _ = 1, 30 do
				clock += 1
				service:step(1)
			end
			expect(service:getPhase()).toBe("Playing")

			moveTo(players[1], Vector3.new(30, SOUP_TOP - 1, 0))
			at(clock + 1)
			runDelayed()
			task.wait() -- the early end is deferred

			expect(service:getPhase()).toBe("Results")
			expect(folder:GetAttribute("EndReason")).toBe("LastStanding")
			local results = service:getLastResults() :: any
			expect(results.points[players[2]]).toBe(10)
			expect(results.points[players[1]]).toBe(7)
		end)
	end)

	describe("getArena", function()
		it("builds a placeholder arena with the contract's parts when Workspace has none, and warns", function()
			local arenas = workspace:FindFirstChild("Arenas")
			local existing = arenas and arenas:FindFirstChild("RisingSoup")
			if existing then
				return -- a real arena is in this place; nothing to build
			end
			local arena = RisingSoupRound.getArena()
			track(arena)
			if not arenas then
				track(workspace:FindFirstChild("Arenas") :: Instance)
			end

			expect(arena:IsDescendantOf(workspace)).toBe(true)
			expect(arena:FindFirstChild("Soup")).never.toBeNil()
			expect(#(arena:FindFirstChild("Platforms") :: Instance):GetChildren()).toBeGreaterThan(0)
			expect(#(arena:FindFirstChild("Spawns") :: Instance):GetChildren()).toBeGreaterThan(0)
			expect(RisingSoupRound.getArena()).toBe(arena)
		end)
	end)
end)

return nil
