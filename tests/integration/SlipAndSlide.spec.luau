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
	local gate = tagged("Gate", "SlipGate", START_POSITION + Vector3.new(0, 6, 10), arena)
	gate.Transparency = 0.5
	arena.Parent = workspace
	table.insert(created, arena)
	return arena
end

local function makeCharacter(name: string): Model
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
	return character
end

-- A stand-in for a Player: real Players can't be created in tests.
-- Only `Name`, `Character`, `CharacterAdded` and `DevTouchCameraMode` are used; `respawn` fires CharacterAdded with a new character.
local function makePlayer(name: string): Player
	local characterAdded = Instance.new("BindableEvent")
	table.insert(created, characterAdded)
	local player = {
		Name = name,
		Character = makeCharacter(name),
		CharacterAdded = characterAdded.Event,
		DevTouchCameraMode = Enum.DevTouchCameraMovementMode.UserChoice,
	}
	return (player :: any) :: Player
end

local function respawn(player: Player): Model
	local character = makeCharacter(player.Name)
	character.Parent = nil
	local fake = player :: any
	fake.Character = character
	for _, instance in created do
		if instance:IsA("BindableEvent") and fake.CharacterAdded == instance.Event then
			instance:Fire(character)
		end
	end
	-- Roblox parents the character and applies spawn placement after CharacterAdded.
	task.defer(function()
		character.Parent = workspace
		character:PivotTo(CFrame.new(500, 0, 500))
	end)
	return character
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

	it("opens the start gate when the round starts and closes it when it stops", function()
		local arena = makeArena()
		local gate = arena:FindFirstChild("Gate") :: BasePart

		SlipAndSlide.start(arena, { makePlayer("a") })
		expect(gate.CanCollide).toBe(false)
		expect(gate.Transparency).toBe(1)

		SlipAndSlide.stop()
		expect(gate.CanCollide).toBe(true)
		expect(gate.Transparency).toBe(0.5)
	end)

	it("sends a player who respawns during the round back to the start", function()
		local a = makePlayer("a")
		SlipAndSlide.start(makeArena(), { a })

		local character = respawn(a)
		task.wait()
		task.wait()

		local root = character.PrimaryPart :: BasePart
		expect((root.Position - START_POSITION).Magnitude < 20).toBe(true)
	end)

	it("does not teleport a pending respawn after the round stops", function()
		local a = makePlayer("a")
		SlipAndSlide.start(makeArena(), { a })

		local character = respawn(a)
		SlipAndSlide.stop()
		task.wait()
		task.wait()

		local root = character.PrimaryPart :: BasePart
		expect((root.Position - START_POSITION).Magnitude > 100).toBe(true)
	end)

	it("leaves players alone when they respawn after the round", function()
		local a = makePlayer("a")
		SlipAndSlide.start(makeArena(), { a })
		SlipAndSlide.stop()

		local character = respawn(a)
		task.wait()
		task.wait()

		local root = character.PrimaryPart :: BasePart
		expect((root.Position - START_POSITION).Magnitude > 100).toBe(true)
	end)

	it("gives round players the Classic touch camera and puts theirs back on stop", function()
		local a, outsider = makePlayer("a"), makePlayer("outsider")
		SlipAndSlide.start(makeArena(), { a })

		expect(a.DevTouchCameraMode).toBe(Enum.DevTouchCameraMovementMode.Classic)
		expect(outsider.DevTouchCameraMode).toBe(Enum.DevTouchCameraMovementMode.UserChoice)

		SlipAndSlide.stop()
		expect(a.DevTouchCameraMode).toBe(Enum.DevTouchCameraMovementMode.UserChoice)
	end)

	it("keeps the Classic touch camera for a player who respawns during the round", function()
		local a = makePlayer("a")
		SlipAndSlide.start(makeArena(), { a });
		(a :: any).DevTouchCameraMode = Enum.DevTouchCameraMovementMode.Follow

		respawn(a)
		task.wait()
		task.wait()

		expect(a.DevTouchCameraMode).toBe(Enum.DevTouchCameraMovementMode.Classic)
		SlipAndSlide.stop()
		expect(a.DevTouchCameraMode).toBe(Enum.DevTouchCameraMovementMode.UserChoice)
	end)

	it("does not touch the camera of a player who left mid-round", function()
		local a = makePlayer("a")
		SlipAndSlide.start(makeArena(), { a })

		SlipAndSlide.onPlayerRemoving(a)
		SlipAndSlide.stop()

		expect(a.DevTouchCameraMode).toBe(Enum.DevTouchCameraMovementMode.Classic)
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
