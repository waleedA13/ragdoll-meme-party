--!strict
-- Touch events don't fire without physics, so these specs call the round's handlers directly.
local CollectionService = game:GetService("CollectionService")
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SlipAndSlide = require(ServerScriptService.Server.rounds.SlipAndSlide)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local START_POSITION = Vector3.new(0, 50, 0)

local created: { Instance } = {}

local function tagged(name: string, tag: string, position: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Position = position
	part.Parent = parent
	CollectionService:AddTag(part, tag)
	return part
end

local function makeArena(): Folder
	local arena = Instance.new("Folder")
	arena.Name = "SlipAndSlide"
	tagged("Start", "SlipStart", START_POSITION, arena)
	tagged("Finish", "SlipFinish", Vector3.new(0, 0, 200), arena)
	tagged("Lava", "KillZone", Vector3.new(0, -20, 100), arena)
	arena.Parent = workspace
	table.insert(created, arena)
	return arena
end

-- A stand-in for a Player: real Players can't be created in tests. Only `Name` and `Character` are used.
local function makePlayer(name: string): Player
	local character = Instance.new("Model")
	character.Name = name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = true
	root.Position = Vector3.new(500, 0, 500)
	root.Parent = character
	character.PrimaryPart = root
	Instance.new("Humanoid").Parent = character
	character.Parent = workspace
	table.insert(created, character)
	return ({ Name = name, Character = character } :: any) :: Player
end

local function rootOf(player: Player): BasePart
	return (player.Character :: Model).PrimaryPart :: BasePart
end

afterEach(function()
	SlipAndSlide.stop()
	for _, instance in created do
		instance:Destroy()
	end
	table.clear(created)
end)

describe("SlipAndSlide", function()
	it("is named for the round picker", function()
		expect(SlipAndSlide.name).toBe("SlipAndSlide")
	end)

	it("teleports every player near the start part", function()
		local a, b = makePlayer("a"), makePlayer("b")

		SlipAndSlide.start(makeArena(), { a, b })

		expect((rootOf(a).Position - START_POSITION).Magnitude < 20).toBe(true)
		expect((rootOf(b).Position - START_POSITION).Magnitude < 20).toBe(true)
	end)

	it("records the finish order and scores it on stop", function()
		local a, b, c = makePlayer("a"), makePlayer("b"), makePlayer("c")
		SlipAndSlide.start(makeArena(), { a, b, c })

		SlipAndSlide.onFinish(b)
		SlipAndSlide.onFinish(a)
		local results = SlipAndSlide.stop()

		expect(results.finishOrder).toEqual({ b, a })
		expect(results.points[b]).toBe(10)
		expect(results.points[a]).toBe(7)
		expect(results.points[c]).toBe(0)
	end)

	it("counts each player's finish only once", function()
		local a, b = makePlayer("a"), makePlayer("b")
		SlipAndSlide.start(makeArena(), { a, b })

		SlipAndSlide.onFinish(a)
		SlipAndSlide.onFinish(a)
		SlipAndSlide.onFinish(b)

		expect(SlipAndSlide.stop().finishOrder).toEqual({ a, b })
	end)

	it("ignores finishes from players who are not in the round", function()
		local a, outsider = makePlayer("a"), makePlayer("outsider")
		SlipAndSlide.start(makeArena(), { a })

		SlipAndSlide.onFinish(outsider)
		local results = SlipAndSlide.stop()

		expect(results.finishOrder).toEqual({})
		expect(results.points[outsider]).toBeNil()
	end)

	it("ragdolls a player who hits a kill zone and sends them back to the start", function()
		local a = makePlayer("a")
		SlipAndSlide.start(makeArena(), { a })
		rootOf(a).Position = Vector3.new(0, -20, 100)

		SlipAndSlide.onKillZone(a)

		expect((a.Character :: Model):GetAttribute("Ragdolled")).toBe(true)
		expect((rootOf(a).Position - START_POSITION).Magnitude < 20).toBe(true)
		expect(SlipAndSlide.stop().finishOrder).toEqual({})
	end)

	it("ignores finishes after the round has stopped", function()
		local a = makePlayer("a")
		SlipAndSlide.start(makeArena(), { a })
		SlipAndSlide.stop()

		SlipAndSlide.onFinish(a)

		expect(SlipAndSlide.stop().finishOrder).toEqual({})
	end)
end)

return nil
