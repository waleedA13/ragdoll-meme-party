--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local RoundService = require(ServerScriptService.Server.services.RoundService)
local Types = require(ReplicatedStorage.Shared.Types)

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
local function setup(playerCount: number, round: RoundService.RoundSetup?)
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
		round = round,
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

	describe("running a round", function()
		local arena = Instance.new("Folder")
		local roundPlayers = ({ { Name = "a" }, { Name = "b" } } :: any) :: { Player }
		local results = ({ finishOrder = {}, points = {} } :: any) :: Types.RoundResults

		-- A fake round that records how RoundService called it.
		local function fakeRound()
			local calls: { string } = {}
			local startedWith: { any } = {}
			local round: Types.Round = {
				name = "Fake",
				start = function(a, p)
					table.insert(calls, "start")
					startedWith = { a, p }
				end,
				stop = function()
					table.insert(calls, "stop")
					return results
				end,
			}
			local setupInfo: RoundService.RoundSetup = {
				round = round,
				getArena = function()
					return arena
				end,
				getPlayers = function()
					return roundPlayers
				end,
			}
			return setupInfo, calls, function()
				return startedWith
			end
		end

		it("starts the round with its arena and players when the phase becomes Playing", function()
			local roundSetup, calls, startedWith = fakeRound()
			local _, _, _, advance = setup(4, roundSetup)

			advance(config.LobbySeconds)
			expect(calls).toEqual({})
			advance(config.VoteSeconds)

			expect(calls).toEqual({ "start" })
			expect(startedWith()[1]).toBe(arena)
			expect(startedWith()[2]).toBe(roundPlayers)
		end)

		it("stops the round and keeps its results when the phase becomes Results", function()
			local roundSetup, calls = fakeRound()
			local service, _, _, advance = setup(4, roundSetup)

			advance(config.LobbySeconds)
			advance(config.VoteSeconds)
			expect(service:getLastResults()).toBeNil()
			advance(config.RoundSeconds)

			expect(calls).toEqual({ "start", "stop" })
			expect(service:getLastResults()).toBe(results)
		end)

		it("keeps the phases moving when the round errors", function()
			local roundSetup = fakeRound()
			roundSetup.round.start = function()
				error("start broke")
			end
			roundSetup.round.stop = function(): Types.RoundResults
				error("stop broke")
			end
			local service, folder, fired, advance = setup(4, roundSetup)

			advance(config.LobbySeconds)
			advance(config.VoteSeconds)
			advance(config.RoundSeconds)
			flush()

			expect(fired).toEqual({ "Voting", "Playing", "Results" })
			expect(folder:GetAttribute("Phase")).toBe("Results")
			expect(service:getLastResults()).toBeNil()
		end)

		it("resets eliminations before the round starts and after it stops", function()
			local roundSetup, calls = fakeRound()
			local resets: { any } = {}
			roundSetup.resetEliminations = function(players)
				table.insert(calls, "reset")
				table.insert(resets, players)
			end
			local _, _, _, advance = setup(4, roundSetup)

			advance(config.LobbySeconds)
			advance(config.VoteSeconds)
			advance(config.RoundSeconds)

			expect(calls).toEqual({ "reset", "start", "stop", "reset" })
			expect(resets[1]).toBe(roundPlayers)
			expect(resets[2]).toEqual({})
		end)

		it("keeps the phases moving when resetting eliminations errors", function()
			local roundSetup, calls = fakeRound()
			roundSetup.resetEliminations = function()
				error("reset broke")
			end
			local _, folder, _, advance = setup(4, roundSetup)

			advance(config.LobbySeconds)
			advance(config.VoteSeconds)
			advance(config.RoundSeconds)

			expect(calls).toEqual({ "start", "stop" })
			expect(folder:GetAttribute("Phase")).toBe("Results")
		end)

		it("skips the round when its arena is missing", function()
			local roundSetup, calls = fakeRound()
			roundSetup.getArena = function()
				return nil
			end
			local service, _, _, advance = setup(4, roundSetup)

			advance(config.LobbySeconds)
			advance(config.VoteSeconds)
			advance(config.RoundSeconds)

			expect(calls).toEqual({})
			expect(service:getLastResults()).toBeNil()
		end)
	end)
end)

return nil
