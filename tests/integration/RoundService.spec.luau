--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local RoundService = require(ServerScriptService.Server.services.RoundService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local config = {
	LobbySeconds = 20,
	VoteSeconds = 10,
	RoundSeconds = 75,
	ResultsSeconds = 8,
	MinPlayers = 2,
}

-- Builds a service with a fake clock and player count. `advance(seconds)` moves the clock and steps once.
local function setup(playerCount: number)
	local clock = 1000
	local players = playerCount
	local folder = Instance.new("Folder")
	local service = RoundService.new({
		config = config,
		now = function()
			return clock
		end,
		getPlayerCount = function()
			return players
		end,
		stateFolder = folder,
	})
	local fired: { string } = {}
	service.PhaseChanged.Event:Connect(function(phase: string)
		table.insert(fired, phase)
	end)
	local function advance(seconds: number)
		clock += seconds
		service:step(seconds)
	end
	local function now()
		return clock
	end
	return service, folder, fired, advance, now
end

-- PhaseChanged is a BindableEvent; with deferred signals its handlers run at the next yield.
local function flush()
	task.wait()
end

describe("RoundService", function()
	it("sets the starting attributes when created", function()
		local _, folder, _, _, now = setup(4)

		expect(folder:GetAttribute("Phase")).toBe("Lobby")
		expect(folder:GetAttribute("PhaseEndsAt")).toBe(now() + config.LobbySeconds)
	end)

	it("does not change phase or fire while the timer is still running", function()
		local _, folder, fired, advance = setup(4)

		advance(5)
		flush()

		expect(folder:GetAttribute("Phase")).toBe("Lobby")
		expect(#fired).toBe(0)
	end)

	it("updates the attributes and fires PhaseChanged once when the phase changes", function()
		local _, folder, fired, advance, now = setup(4)

		advance(config.LobbySeconds)
		advance(1)
		flush()

		expect(folder:GetAttribute("Phase")).toBe("Voting")
		expect(folder:GetAttribute("PhaseEndsAt")).toBe(now() - 1 + config.VoteSeconds)
		expect(#fired).toBe(1)
		expect(fired[1]).toBe("Voting")
	end)

	it("runs the full cycle Lobby -> Voting -> Playing -> Results -> Lobby", function()
		local _, folder, fired, advance = setup(4)

		advance(config.LobbySeconds)
		advance(config.VoteSeconds)
		advance(config.RoundSeconds)
		advance(config.ResultsSeconds)
		flush()

		expect(fired).toEqual({ "Voting", "Playing", "Results", "Lobby" })
		expect(folder:GetAttribute("Phase")).toBe("Lobby")
	end)

	it("stays in the Lobby without firing when there are too few players", function()
		local _, folder, fired, advance, now = setup(config.MinPlayers - 1)

		advance(config.LobbySeconds)
		flush()

		expect(folder:GetAttribute("Phase")).toBe("Lobby")
		expect(#fired).toBe(0)
		-- The lobby timer restarts, so the countdown shown to players restarts too.
		expect(folder:GetAttribute("PhaseEndsAt")).toBe(now() + config.LobbySeconds)
	end)
end)

return nil
