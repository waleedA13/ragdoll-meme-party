--!strict
-- The round's rules are specced in tests/unit/shared/Rounds/HotPotato/. These specs check the server side:
-- positions read from characters, knockback, elimination, the replicated contract and the results.
-- The clock, heartbeat, random source and services are passed in, so nothing here waits on real time.
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local HotPotatoRound = require(ServerScriptService.Server.rounds.HotPotatoRound)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local CONFIG: HotPotatoRound.RoundConfig = {
	PassRange = 6,
	PassCooldownSeconds = 0.5,
	NoPassBackSeconds = 2,
	FirstDealSeconds = 3,
	CycleGapSeconds = 1.5,
	BestOf3GapSeconds = 3,
	StartFuseSeconds = 25,
	MinFuseSeconds = 10,
	FuseShrinkPerCycle = 3,
	FuseJitterSeconds = 2,
	CapSeconds = 120,
	SecondPotatoAtPlayers = 9,
	WinPoints = 2,
	OutOfBoundsRadius = 250,
	OutOfBoundsHeight = 80,
	OutOfBoundsSeconds = 3,
	PassPushHorizontal = 25,
	PassPushLift = 10,
	ExplodeHorizontal = 40,
	ExplodeLift = 150,
	OutDelaySeconds = 1.5,
}

type FakePlayer = {
	Name: string,
	UserId: number,
	Character: Model?,
	_attributes: { [string]: any },
	_writes: number,
}

local created: { Instance } = {}
local clock = 0
local alive: { [Player]: boolean } = {}
local reasons: { [Player]: string } = {}
local pushes: { { character: Model, impulse: Vector3, source: string?, ragdoll: boolean } } = {}
local knockbackWorks = true
local ragdolled: { Model } = {}
local eliminated: { { player: Player, reason: string } } = {}
local exploded: { number } = {}
local ended: { string } = {}
local delayed: { () -> () } = {}
local stateFolder: Folder

local function makeCharacter(name: string, position: Vector3): Model
	local character = Instance.new("Model")
	character.Name = name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Position = position
	root.Parent = character
	character.PrimaryPart = root
	Instance.new("Humanoid").Parent = character
	character.Parent = workspace
	table.insert(created, character)
	return character
end

local nextUserId = 1000

-- A stand-in for a Player: real Players can't be created in tests. Players start 100 studs apart.
local function makePlayer(name: string): Player
	nextUserId += 1
	local fake: FakePlayer = {
		Name = name,
		UserId = nextUserId,
		Character = makeCharacter(name, Vector3.new(nextUserId * 100, 0, 0)),
		_attributes = {},
		_writes = 0,
	}
	local methods = fake :: any
	function methods.SetAttribute(self: FakePlayer, key: string, value: any)
		self._attributes[key] = value
		self._writes += 1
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

local function moveTo(player: Player, position: Vector3)
	((player.Character :: Model).PrimaryPart :: BasePart).Position = position
end

local function positionOf(player: Player): Vector3
	return ((player.Character :: Model).PrimaryPart :: BasePart).Position
end

-- Moves the clock to `t` and steps the round, like one server Heartbeat.
local function at(t: number)
	clock = t
	HotPotatoRound.step(clock)
end

local function runDelayed()
	local pending = delayed
	delayed = {}
	for _, fn in pending do
		fn()
	end
end

local rollList: { number } = {}

beforeEach(function()
	clock = 0
	table.clear(alive)
	table.clear(reasons)
	table.clear(pushes)
	table.clear(ragdolled)
	table.clear(eliminated)
	table.clear(exploded)
	table.clear(ended)
	delayed = {}
	rollList = {}
	knockbackWorks = true
	stateFolder = Instance.new("Folder")
	table.insert(created, stateFolder)
	local neverFires = Instance.new("BindableEvent")
	table.insert(created, neverFires)

	HotPotatoRound.init({
		config = CONFIG,
		now = function()
			return clock
		end,
		-- Rolls queued with `rollList`, then 0 (the first candidate, the shortest fuse in the window).
		random = function()
			return table.remove(rollList, 1) or 0
		end,
		heartbeat = neverFires.Event,
		stateFolder = stateFolder,
		knockback = function(character, impulse, source, opts)
			table.insert(pushes, {
				character = character,
				impulse = impulse,
				source = source,
				ragdoll = opts ~= nil and opts.ragdoll == true,
			})
			return knockbackWorks
		end,
		ragdoll = function(character)
			table.insert(ragdolled, character)
		end,
		eliminate = function(player, reason)
			table.insert(eliminated, { player = player, reason = reason })
			alive[player] = false
			reasons[player] = reason
			return true
		end,
		isAlive = function(player)
			return alive[player] == true
		end,
		reasonOut = function(player)
			return reasons[player]
		end,
		fireExploded = function(userId)
			table.insert(exploded, userId)
		end,
		endRound = function(reason)
			table.insert(ended, reason)
		end,
		after = function(_seconds, fn)
			table.insert(delayed, fn)
		end,
	})
end)

afterEach(function()
	HotPotatoRound.stop()
	HotPotatoRound.init(nil)
	for _, instance in created do
		instance:Destroy()
	end
	table.clear(created)
end)

describe("HotPotatoRound", function()
	it("is named after its RoundDefinition", function()
		expect(HotPotatoRound.name).toBe("HotPotato")
	end)

	it("publishes the contract with nobody holding when it starts", function()
		local players = makePlayers(3)

		HotPotatoRound.start(workspace, players)

		expect(stateFolder:GetAttribute("PotatoHolderUserId")).toBe(0)
		expect(stateFolder:GetAttribute("PotatoHolder2UserId")).toBe(0)
		expect(stateFolder:GetAttribute("PotatoCycle")).toBe(0)
		expect(stateFolder:GetAttribute("PotatoSuddenDeath")).toBe(false)
		for _, player in players do
			expect(player:GetAttribute("RoundScore")).toBe(0)
		end
	end)

	it("publishes the holder's UserId and the cycle when the potato is dealt", function()
		local players = makePlayers(3)
		HotPotatoRound.start(workspace, players)

		at(3)

		expect(stateFolder:GetAttribute("PotatoHolderUserId")).toBe(players[1].UserId)
		expect(stateFolder:GetAttribute("PotatoCycle")).toBe(1)
	end)

	it("passes on the server from character positions and pushes the receiver away from the giver", function()
		local players = makePlayers(3)
		HotPotatoRound.start(workspace, players)
		at(3)
		moveTo(players[2], positionOf(players[1]) + Vector3.new(4, 0, 0))

		at(3.5) -- a dealt holder holds PassCooldownSeconds first

		expect(stateFolder:GetAttribute("PotatoHolderUserId")).toBe(players[2].UserId)
		expect(#pushes).toBe(1)
		expect(pushes[1].character).toBe(players[2].Character)
		expect(pushes[1].source).toBe("HotPotato:Pass")
		expect(pushes[1].impulse.X > 0).toBe(true)
		expect(pushes[1].impulse.Y).toBe(CONFIG.PassPushLift)
		expect(pushes[1].ragdoll).toBe(false)
	end)

	it("passes from a ragdolled holder too, since only the root position counts", function()
		local players = makePlayers(3)
		HotPotatoRound.start(workspace, players)
		at(3)
		local character = players[1].Character :: Model
		character:SetAttribute("Ragdolled", true)
		moveTo(players[2], positionOf(players[1]) + Vector3.new(4, 0, 0))

		at(3.5) -- a dealt holder holds PassCooldownSeconds first

		expect(stateFolder:GetAttribute("PotatoHolderUserId")).toBe(players[2].UserId)
	end)

	it("skips players with no character", function()
		local players = makePlayers(3)
		HotPotatoRound.start(workspace, players)
		at(3)
		local fake = players[2] :: any
		fake.Character = nil

		expect(function()
			at(3.5) -- a dealt holder holds PassCooldownSeconds first
		end).never.toThrow()
	end)

	it("explodes the holder: PotatoExploded to clients, a ragdolling launch, then eliminated after a beat", function()
		local players = makePlayers(3)
		HotPotatoRound.start(workspace, players)
		at(3) -- p1 holds, fuse 23 s (roll 0)

		at(26)

		expect(exploded).toEqual({ players[1].UserId })
		expect(stateFolder:GetAttribute("PotatoHolderUserId")).toBe(0)
		expect(#pushes).toBe(1)
		expect(pushes[1].character).toBe(players[1].Character)
		expect(pushes[1].source).toBe("HotPotato:Explode")
		expect(pushes[1].ragdoll).toBe(true)
		expect(pushes[1].impulse.Y).toBe(CONFIG.ExplodeLift)
		expect(eliminated).toEqual({})

		runDelayed()

		expect(eliminated).toEqual({ { player = players[1], reason = "Exploded" } })
	end)

	it("ragdolls the holder directly when the knockback is refused (immunity right after a pass)", function()
		local players = makePlayers(3)
		HotPotatoRound.start(workspace, players)
		at(3)
		knockbackWorks = false

		at(26)

		expect(ragdolled).toEqual({ players[1].Character })
	end)

	it("does not take an exploded player for someone who left on the next step", function()
		local players = makePlayers(3)
		HotPotatoRound.start(workspace, players)
		at(3)
		at(26)
		runDelayed() -- p1 eliminated as "Exploded"

		at(27.5) -- next cycle
		local results = HotPotatoRound.stop()

		expect(results.points[players[1]]).toBe(5)
	end)

	it("ends the round a beat after it is decided", function()
		local players = makePlayers(3)
		HotPotatoRound.start(workspace, players)
		at(3)
		at(26) -- p1 out
		at(27.5) -- p2 holds, 20 s (cycle 2, roll 0)
		at(47.5) -- p2 out, p3 wins
		expect(ended).toEqual({})

		runDelayed()

		expect(ended).toEqual({ "LastStanding" })
	end)

	it("ends a decided best of 3 with the reason BestOfThree", function()
		local players = makePlayers(2)
		HotPotatoRound.start(workspace, players)
		at(3)
		at(26) -- p2 1-0
		at(29) -- p1 holds, 20 s (BestOf3GapSeconds after the bang)
		at(49) -- p2 2-0

		runDelayed()

		expect(ended).toEqual({ "BestOfThree" })
	end)

	it("ends at the cap with the reason TimeUp when several players are still in", function()
		local players = makePlayers(4)
		HotPotatoRound.start(workspace, players)
		at(3)
		at(26) -- p1 out
		at(27.5) -- p2 holds

		at(120)
		runDelayed()

		expect(ended).toEqual({ "TimeUp" })
	end)

	it("counts best-of-3 points in RoundScore and eliminates nobody", function()
		local players = makePlayers(2)
		HotPotatoRound.start(workspace, players)
		at(3)

		at(26)
		runDelayed()

		expect(players[2]:GetAttribute("RoundScore")).toBe(1)
		expect(players[1]:GetAttribute("RoundScore")).toBe(0)
		expect(eliminated).toEqual({})
		expect(exploded).toEqual({ players[1].UserId })
	end)

	it("publishes PotatoSuddenDeath when the cap leaves a 2-player round tied", function()
		local players = makePlayers(2)
		HotPotatoRound.start(workspace, players)
		at(3) -- p1 holds
		at(26) -- p2 1-0
		at(29) -- p1 holds again
		moveTo(players[2], positionOf(players[1]) + Vector3.new(4, 0, 0))
		at(29.5) -- p1 -> p2: the leader holds
		moveTo(players[2], Vector3.new(0, 0, 5000))

		at(120)

		expect(players[1]:GetAttribute("RoundScore")).toBe(1)
		expect(players[2]:GetAttribute("RoundScore")).toBe(1)
		expect(stateFolder:GetAttribute("PotatoSuddenDeath")).toBe(true)
	end)

	it("re-deals the potato when its holder leaves", function()
		local players = makePlayers(3)
		HotPotatoRound.start(workspace, players)
		at(3)
		alive[players[1]] = false
		reasons[players[1]] = "Left"

		at(4)

		expect(stateFolder:GetAttribute("PotatoHolderUserId")).toBe(players[2].UserId)
		local results = HotPotatoRound.stop()
		expect(results.points[players[1]]).toBe(0)
		expect(table.find(results.finishOrder, players[1])).toBeNil()
	end)

	it("publishes the second potato's holder from SecondPotatoAtPlayers players", function()
		local players = makePlayers(9)
		HotPotatoRound.start(workspace, players)

		at(3)

		expect(stateFolder:GetAttribute("PotatoHolderUserId")).toBe(players[1].UserId)
		expect(stateFolder:GetAttribute("PotatoHolder2UserId")).toBe(players[2].UserId)
	end)

	it("scores reverse elimination order with the Slip-and-Slide points table", function()
		local players = makePlayers(4)
		HotPotatoRound.start(workspace, players)
		at(3)
		at(26) -- p1 out
		at(27.5) -- p2 holds, 20 s
		at(47.5) -- p2 out

		local results = HotPotatoRound.stop()

		expect(results.points[players[3]]).toBe(10)
		expect(results.points[players[4]]).toBe(10)
		expect(results.points[players[2]]).toBe(5)
		expect(results.points[players[1]]).toBe(2)
		expect(results.finishOrder[4]).toBe(players[1])
	end)

	it("writes the contract only when something changed, not every Heartbeat", function()
		local players = makePlayers(3)
		HotPotatoRound.start(workspace, players)
		at(3)
		local writes = (players[1] :: any)._writes

		at(3.1)
		at(3.2)

		expect((players[1] :: any)._writes).toBe(writes)
		at(26) -- the bang
		expect((players[1] :: any)._writes).toBeGreaterThan(writes)
	end)

	it("hands the potato to a player who stays far above everyone, read from their character", function()
		local players = makePlayers(3)
		HotPotatoRound.start(workspace, players)
		at(3) -- p1 holds; the start's center is p2
		moveTo(players[3], positionOf(players[2]) + Vector3.new(0, 500, 0))
		at(4)

		at(7)

		expect(stateFolder:GetAttribute("PotatoHolderUserId")).toBe(players[3].UserId)
	end)

	it("hands the potato to a living player who deleted their root part", function()
		local players = makePlayers(3)
		HotPotatoRound.start(workspace, players)
		at(3) -- p1 holds
		local root = (players[3].Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
		root:Destroy()
		at(4)

		at(7)

		expect(stateFolder:GetAttribute("PotatoHolderUserId")).toBe(players[3].UserId)
	end)

	it("never hands the potato to a dead player with no root part", function()
		local players = makePlayers(3)
		HotPotatoRound.start(workspace, players)
		at(3) -- p1 holds, 23 s
		local character = players[3].Character :: Model
		local humanoid = character:FindFirstChildOfClass("Humanoid") :: Humanoid
		humanoid.Health = 0
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
		root:Destroy()
		at(4)

		at(20)

		expect(stateFolder:GetAttribute("PotatoHolderUserId")).toBe(players[1].UserId)
	end)

	it("clears the contract and stops stepping when the round stops", function()
		local players = makePlayers(3)
		HotPotatoRound.start(workspace, players)
		at(3)
		at(26)

		HotPotatoRound.stop()
		runDelayed()
		at(60)

		expect(eliminated).toEqual({})
		expect(ended).toEqual({})
		expect(stateFolder:GetAttribute("PotatoHolderUserId")).toBeNil()
		expect(stateFolder:GetAttribute("PotatoCycle")).toBeNil()
		expect(stateFolder:GetAttribute("PotatoSuddenDeath")).toBeNil()
		expect(players[1]:GetAttribute("RoundScore")).toBeNil()
	end)
end)

return nil
