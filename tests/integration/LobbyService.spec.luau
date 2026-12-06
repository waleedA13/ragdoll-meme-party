--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local LobbyService = require(ServerScriptService.Server.services.LobbyService)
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

-- Stand-ins for Players: real ones can't be created in tests. Only their identity is used.
local function fakePlayers(count: number): { Player }
	local list = {}
	for i = 1, count do
		table.insert(list, ({ Name = `Player{i}` } :: any) :: Player)
	end
	return list
end

-- A LobbyService with fake players and a fake respawn that records who was respawned, and when (`log`).
local function setupLobby(players: { Player }, log: { string }?)
	local respawned: { Player } = {}
	local left: { [Player]: boolean } = {}
	local failFor: { [Player]: boolean } = {}
	local lobby = LobbyService.new({
		getPlayers = function()
			return players
		end,
		isInGame = function(player)
			return not left[player]
		end,
		respawn = function(player)
			if failFor[player] then
				error("LoadCharacter failed")
			end
			table.insert(respawned, player)
			if log then
				table.insert(log, `respawn {(player :: any).Name}`)
			end
		end,
	})
	return lobby, respawned, left, failFor
end

describe("LobbyService", function()
	it("respawns every player once when the Lobby begins after Results", function()
		local players = fakePlayers(3)
		local lobby, respawned = setupLobby(players)

		lobby:onPhaseChanged("Voting")
		lobby:onPhaseChanged("Playing")
		lobby:onPhaseChanged("Results")
		expect(#respawned).toBe(0)
		lobby:onPhaseChanged("Lobby")

		expect(respawned).toEqual(players)
	end)

	it("respawns nobody in Voting, Playing or Results", function()
		local lobby, respawned = setupLobby(fakePlayers(3))

		lobby:onPhaseChanged("Voting")
		lobby:onPhaseChanged("Playing")
		lobby:onPhaseChanged("Results")

		expect(#respawned).toBe(0)
	end)

	it("respawns nobody on a Lobby that didn't come from Results", function()
		local lobby, respawned = setupLobby(fakePlayers(3))

		lobby:onPhaseChanged("Lobby")

		expect(#respawned).toBe(0)
	end)

	it("respawns again after every round, not only the first", function()
		local players = fakePlayers(2)
		local lobby, respawned = setupLobby(players)

		for _ = 1, 2 do
			lobby:onPhaseChanged("Voting")
			lobby:onPhaseChanged("Playing")
			lobby:onPhaseChanged("Results")
			lobby:onPhaseChanged("Lobby")
		end

		expect(#respawned).toBe(4)
	end)

	it("skips a player who left between Results and the Lobby", function()
		local players = fakePlayers(3)
		local lobby, respawned, left = setupLobby(players)

		lobby:onPhaseChanged("Results")
		left[players[2]] = true
		lobby:onPhaseChanged("Lobby")

		expect(respawned).toEqual({ players[1], players[3] })
	end)

	it("still respawns the others when one respawn errors", function()
		local players = fakePlayers(3)
		local lobby, respawned, _, failFor = setupLobby(players)
		failFor[players[1]] = true

		lobby:onPhaseChanged("Results")
		lobby:onPhaseChanged("Lobby")

		expect(respawned).toEqual({ players[2], players[3] })
	end)

	describe("with RoundService", function()
		local results: Types.RoundResults = { finishOrder = {}, points = {} }

		-- The real round loop with a fake round, wired like init.server.luau. `log` records the order of the
		-- round's stop, the elimination reset and each respawn.
		local function setupLoop(playerCount: number)
			local log: { string } = {}
			local clock = 1000
			local players = fakePlayers(playerCount)
			local round: Types.Round = {
				name = "Fake",
				start = function() end,
				stop = function()
					table.insert(log, "stop")
					return results
				end,
			}
			local folder = Instance.new("Folder")
			local service = RoundService.new({
				config = config,
				now = function()
					return clock
				end,
				getPlayerCount = function()
					return playerCount
				end,
				stateFolder = folder,
				rounds = {
					{
						round = round,
						getArena = function()
							return folder
						end,
						getPlayers = function()
							return players
						end,
						resetEliminations = function(list)
							if #list == 0 then
								table.insert(log, "reset")
							end
						end,
					},
				},
			})
			local lobby, respawned, _, failFor = setupLobby(players, log)
			service.PhaseChanged.Event:Connect(function(phase)
				lobby:onPhaseChanged(phase)
			end)
			local function advance(seconds: number)
				clock += seconds
				service:step(seconds)
				task.wait() -- PhaseChanged handlers may be deferred
			end
			return service, folder, players, log, respawned, advance, failFor
		end

		it("respawns after the round's stop and the eliminations reset", function()
			local _, _, players, log, _, advance = setupLoop(3)

			advance(config.LobbySeconds)
			advance(config.VoteSeconds)
			advance(config.RoundSeconds)
			expect(log).toEqual({ "stop", "reset" })
			advance(config.ResultsSeconds)

			expect(log).toEqual({ "stop", "reset", "respawn Player1", "respawn Player2", "respawn Player3" })
			expect(#players).toBe(3)
		end)

		it("respawns nobody at server start or while the Lobby waits for players", function()
			local _, folder, _, _, respawned, advance = setupLoop(1)

			advance(config.LobbySeconds)
			advance(config.LobbySeconds)

			expect(folder:GetAttribute("Phase")).toBe("Lobby")
			expect(#respawned).toBe(0)
		end)

		it("leaves the round results and EndReason as they were", function()
			local service, folder, players, _, respawned, advance = setupLoop(2)

			advance(config.LobbySeconds)
			advance(config.VoteSeconds)
			advance(config.RoundSeconds)
			local reason = folder:GetAttribute("EndReason")
			advance(config.ResultsSeconds)

			expect(respawned).toEqual(players)
			expect(service:getLastResults()).toBe(results)
			expect(folder:GetAttribute("EndReason")).toBe(reason)
		end)
	end)
end)
