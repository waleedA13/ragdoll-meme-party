--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local EliminationService = require(ServerScriptService.Server.services.EliminationService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local PAD_POSITION = Vector3.new(0, 300, 0)
local FAR_AWAY = Vector3.new(500, 0, 500)

local created: { Instance } = {}
local stateFolder: Folder
local pad: Part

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
	root.Position = FAR_AWAY
	root.Parent = character
	character.PrimaryPart = root
	Instance.new("Humanoid").Parent = character
	character.Parent = workspace
	return character
end

-- A stand-in for a Player: real Players can't be created in tests.
-- Only Name, Character, CharacterAdded and the attribute methods are used.
type FakePlayer = {
	Name: string,
	Character: Model?,
	CharacterAdded: RBXScriptSignal,
	_added: BindableEvent,
	_attributes: { [string]: any },
}

local function makePlayer(name: string): Player
	local added = track(Instance.new("BindableEvent"))
	local fake: FakePlayer = {
		Name = name,
		Character = makeCharacter(name),
		CharacterAdded = added.Event,
		_added = added,
		_attributes = {},
	}
	local methods = fake :: any
	function methods.SetAttribute(self: FakePlayer, key: string, value: any)
		self._attributes[key] = value
	end
	function methods.GetAttribute(self: FakePlayer, key: string): any
		return self._attributes[key]
	end
	return (fake :: any) :: Player
end

-- Fires CharacterAdded with a new character. Like Roblox, it's parented and placed at a spawn afterwards.
local function respawn(player: Player): Model
	local fake = (player :: any) :: FakePlayer
	local character = makeCharacter(player.Name)
	character.Parent = nil
	fake.Character = character
	fake._added:Fire(character)
	task.defer(function()
		character.Parent = workspace
		character:PivotTo(CFrame.new(FAR_AWAY))
	end)
	return character
end

local function rootOf(player: Player): BasePart
	return (player.Character :: Model).PrimaryPart :: BasePart
end

local function nearPad(player: Player): boolean
	return (rootOf(player).Position - PAD_POSITION).Magnitude < 20
end

-- Lets deferred work (callbacks, respawn moves) run.
local function flush()
	for _ = 1, 3 do
		task.wait()
	end
end

beforeEach(function()
	stateFolder = track(Instance.new("Folder"))
	pad = track(Instance.new("Part"))
	pad.Anchored = true
	pad.Position = PAD_POSITION
	pad.Parent = workspace
	EliminationService.init({
		stateFolder = stateFolder,
		getPad = function()
			return pad
		end,
	})
end)

afterEach(function()
	EliminationService.reset({})
	for _, instance in created do
		instance:Destroy()
	end
	table.clear(created)
end)

describe("EliminationService", function()
	it("marks every round player alive on reset and publishes the alive count", function()
		local a, b = makePlayer("a"), makePlayer("b")

		EliminationService.reset({ a, b })

		expect(EliminationService.isAlive(a)).toBe(true)
		expect(EliminationService.alivePlayers()).toEqual({ a, b })
		expect(a:GetAttribute("RoundStatus")).toBe("Alive")
		expect(stateFolder:GetAttribute("AliveCount")).toBe(2)
	end)

	it("eliminates a player: status, alive count, order and a move to the pad", function()
		local a, b, c = makePlayer("a"), makePlayer("b"), makePlayer("c")
		EliminationService.reset({ a, b, c })

		expect(EliminationService.eliminate(b, "Fell")).toBe(true)

		expect(EliminationService.isAlive(b)).toBe(false)
		expect(b:GetAttribute("RoundStatus")).toBe("Eliminated")
		expect(stateFolder:GetAttribute("AliveCount")).toBe(2)
		expect(EliminationService.alivePlayers()).toEqual({ a, c })
		expect(EliminationService.eliminationOrder()).toEqual({ { player = b, reason = "Fell" } })
		expect(nearPad(b)).toBe(true)
		expect(nearPad(a)).toBe(false)
	end)

	it("ignores a double elimination", function()
		local a, b = makePlayer("a"), makePlayer("b")
		EliminationService.reset({ a, b })
		EliminationService.eliminate(a, "Fell")

		expect(EliminationService.eliminate(a, "Squashed")).toBe(false)
		expect(#EliminationService.eliminationOrder()).toBe(1)
		expect(stateFolder:GetAttribute("AliveCount")).toBe(1)
	end)

	it("treats a player who joined mid-round as not alive and leaves their status unset", function()
		local a, b = makePlayer("a"), makePlayer("b")
		EliminationService.reset({ a, b })
		local late = makePlayer("late")

		expect(EliminationService.isAlive(late)).toBe(false)
		expect(EliminationService.eliminate(late, "Fell")).toBe(false)
		expect(late:GetAttribute("RoundStatus")).toBe(nil)
	end)

	it("counts a player who leaves mid-round as out, without moving them", function()
		local a, b, c = makePlayer("a"), makePlayer("b"), makePlayer("c")
		EliminationService.reset({ a, b, c })

		EliminationService.playerLeft(b)

		expect(EliminationService.isAlive(b)).toBe(false)
		expect(stateFolder:GetAttribute("AliveCount")).toBe(2)
		expect(EliminationService.eliminationOrder()).toEqual({ { player = b, reason = "Left" } })
		expect(nearPad(b)).toBe(false)
	end)

	it("does nothing when an eliminated player leaves", function()
		local a, b = makePlayer("a"), makePlayer("b")
		EliminationService.reset({ a, b })
		EliminationService.eliminate(a, "Fell")

		EliminationService.playerLeft(a)

		expect(#EliminationService.eliminationOrder()).toBe(1)
		expect(stateFolder:GetAttribute("AliveCount")).toBe(1)
	end)

	it("sends an eliminated player who respawns back to the pad", function()
		local a, b = makePlayer("a"), makePlayer("b")
		EliminationService.reset({ a, b })
		EliminationService.eliminate(a, "Fell")

		respawn(a)
		flush()

		expect(nearPad(a)).toBe(true)
	end)

	it("doesn't move a respawned player once the round has been reset", function()
		local a, b = makePlayer("a"), makePlayer("b")
		EliminationService.reset({ a, b })
		EliminationService.eliminate(a, "Fell")

		respawn(a)
		EliminationService.reset({})
		flush()

		expect(nearPad(a)).toBe(false)
	end)

	it("calls the round's last-standing callback once, with who is left", function()
		local a, b, c = makePlayer("a"), makePlayer("b"), makePlayer("c")
		EliminationService.reset({ a, b, c })
		local calls: { { Player } } = {}
		EliminationService.onLastStanding(function(alive)
			table.insert(calls, alive)
		end)

		EliminationService.eliminate(a, "Fell")
		flush()
		expect(#calls).toBe(0)

		EliminationService.eliminate(b, "Fell")
		flush()
		expect(calls).toEqual({ { c } })
	end)

	it("calls the callback once when everyone is eliminated in the same frame", function()
		local a, b = makePlayer("a"), makePlayer("b")
		EliminationService.reset({ a, b })
		local calls: { { Player } } = {}
		EliminationService.onLastStanding(function(alive)
			table.insert(calls, alive)
		end)

		EliminationService.eliminate(a, "Fell")
		EliminationService.eliminate(b, "Fell")
		flush()

		expect(calls).toEqual({ {} })
	end)

	it("drops the callback and pending calls on reset", function()
		local a, b = makePlayer("a"), makePlayer("b")
		EliminationService.reset({ a, b })
		local calls = 0
		EliminationService.onLastStanding(function()
			calls += 1
		end)
		EliminationService.eliminate(a, "Fell")

		EliminationService.reset({ a, b })
		EliminationService.eliminate(a, "Fell")
		flush()

		expect(calls).toBe(0)
	end)

	it("clears the last round's statuses on reset", function()
		local a, b = makePlayer("a"), makePlayer("b")
		EliminationService.reset({ a, b })
		EliminationService.eliminate(a, "Fell")

		EliminationService.reset({ b })

		expect(a:GetAttribute("RoundStatus")).toBe(nil)
		expect(b:GetAttribute("RoundStatus")).toBe("Alive")
		expect(EliminationService.eliminationOrder()).toEqual({})
		expect(stateFolder:GetAttribute("AliveCount")).toBe(1)
	end)
end)

describe("EliminationService default pad", function()
	it("creates a placeholder pad under Workspace.Arenas.Shared when none exists", function()
		local arenas = workspace:FindFirstChild("Arenas")
		local hadArenas = arenas ~= nil
		local shared = arenas and arenas:FindFirstChild("Shared")
		expect(shared and shared:FindFirstChild("EliminatedPad")).toBe(nil)

		EliminationService.init({ stateFolder = stateFolder })
		local a, b = makePlayer("a"), makePlayer("b")
		EliminationService.reset({ a, b })
		EliminationService.eliminate(a, "Fell")

		local placeholder = workspace:FindFirstChild("Arenas")
			and (workspace :: any).Arenas:FindFirstChild("Shared")
			and (workspace :: any).Arenas.Shared:FindFirstChild("EliminatedPad")
		expect(placeholder ~= nil).toBe(true)
		expect((rootOf(a).Position - (placeholder :: BasePart).Position).Magnitude < 20).toBe(true)

		if hadArenas then
			(placeholder :: Instance):Destroy()
		else
			(workspace :: any).Arenas:Destroy()
		end
	end)
end)

return nil
