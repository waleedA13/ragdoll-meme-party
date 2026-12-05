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

-- Builds a service with a fake clock and player count. `advance(seconds)` moves the clock and steps once,
-- and `setPlayers(n)` changes the player count. `stateFolder` replaces the fresh Folder.
local function setup(playerCount: number, round: RoundService.RoundSetup?, stateFolder: Folder?)
	local clock = 1000
	local players = playerCount
	local folder = stateFolder or Instance.new("Folder")
	local service = RoundService.new({
		config = config,
		now = function()
			return clock
		end,
		getPlayerCount = function()
			return players
		end,
		stateFolder = folder,
		rounds = if round then { round } else {},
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
	local function setPlayers(count: number)
		players = count
	end
	return service, folder, fired, advance, now, setPlayers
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

	describe("waiting for players", function()
		it("publishes MinPlayers from the config", function()
			local _, folder = setup(1)

			expect(folder:GetAttribute("MinPlayers")).toBe(config.MinPlayers)
		end)

		it("is true at start with too few players and false with enough", function()
			local _, alone = setup(config.MinPlayers - 1)
			local _, full = setup(config.MinPlayers)

			expect(alone:GetAttribute("WaitingForPlayers")).toBe(true)
			expect(full:GetAttribute("WaitingForPlayers")).toBe(false)
		end)

		it("flips as soon as the count crosses MinPlayers mid-lobby, without waiting for the timer", function()
			local _, folder, _, advance, _, setPlayers = setup(config.MinPlayers - 1)

			setPlayers(config.MinPlayers)
			advance(0.1)
			expect(folder:GetAttribute("WaitingForPlayers")).toBe(false)
			expect(folder:GetAttribute("Phase")).toBe("Lobby")

			setPlayers(config.MinPlayers - 1)
			advance(0.1)
			expect(folder:GetAttribute("WaitingForPlayers")).toBe(true)
		end)

		it("is false in Voting, Playing and Results, even if players leave", function()
			local _, folder, _, advance, _, setPlayers = setup(config.MinPlayers)

			advance(config.LobbySeconds)
			setPlayers(config.MinPlayers - 1)
			advance(0.1)
			expect(folder:GetAttribute("Phase")).toBe("Voting")
			expect(folder:GetAttribute("WaitingForPlayers")).toBe(false)

			advance(config.VoteSeconds)
			expect(folder:GetAttribute("Phase")).toBe("Playing")
			expect(folder:GetAttribute("WaitingForPlayers")).toBe(false)

			advance(config.RoundSeconds)
			expect(folder:GetAttribute("Phase")).toBe("Results")
			expect(folder:GetAttribute("WaitingForPlayers")).toBe(false)

			-- Back in the Lobby with too few players, it's waiting again straight away.
			advance(config.ResultsSeconds)
			expect(folder:GetAttribute("Phase")).toBe("Lobby")
			expect(folder:GetAttribute("WaitingForPlayers")).toBe(true)
		end)

		it("only sets the attribute when the value changes", function()
			-- A Folder stand-in that counts SetAttribute calls, since Roblox may skip the changed
			-- signal for an unchanged value but would still replicate the write.
			local real = Instance.new("Folder")
			local writes = 0
			local counting = {
				SetAttribute = function(_, name: string, value: any)
					if name == "WaitingForPlayers" then
						writes += 1
					end
					real:SetAttribute(name, value)
				end,
				GetAttribute = function(_, name: string)
					return real:GetAttribute(name)
				end,
			}
			local _, _, _, advance, _, setPlayers = setup(config.MinPlayers - 1, nil, (counting :: any) :: Folder)
			expect(writes).toBe(1)

			for _ = 1, 10 do
				advance(0.1)
			end
			-- The lobby timer restarting doesn't count as a change either.
			advance(config.LobbySeconds)
			expect(writes).toBe(1)

			setPlayers(config.MinPlayers)
			advance(0.1)
			advance(0.1)
			expect(writes).toBe(2)
			expect(real:GetAttribute("WaitingForPlayers")).toBe(false)
		end)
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

		describe("with round definitions", function()
			-- Like `setup`, but with definitions. The fake round's name is "Fake", so a definition with id "Fake" is its own.
			local function setupWithDefs(definitions: { any }, failLoudly: boolean?)
				local roundSetup, calls = fakeRound()
				local clock = 1000
				local folder = Instance.new("Folder")
				local service = RoundService.new({
					config = config,
					now = function()
						return clock
					end,
					getPlayerCount = function()
						return 4
					end,
					stateFolder = folder,
					rounds = { roundSetup },
					definitions = definitions,
					failLoudly = failLoudly or false,
				})
				local function advance(seconds: number)
					clock += seconds
					service:step(seconds)
				end
				return service, folder, calls, advance
			end

			local function fakeDef(durationSeconds: number?): any
				return {
					id = "Fake",
					displayName = "Fake Round",
					durationSeconds = durationSeconds,
					minPlayers = 2,
					theme = { id = "Spooky", displayName = "Spooky" },
				}
			end

			it("runs Playing for the round's own duration", function()
				local service, _, calls, advance = setupWithDefs({ fakeDef(120) })

				advance(config.LobbySeconds)
				advance(config.VoteSeconds)
				advance(config.RoundSeconds)
				expect(service:getPhase()).toBe("Playing")
				advance(120 - config.RoundSeconds)

				expect(service:getPhase()).toBe("Results")
				expect(calls).toEqual({ "start", "stop" })
			end)

			it("publishes PhaseEndsAt from the round's own duration", function()
				local _, folder, _, advance = setupWithDefs({ fakeDef(30) })

				advance(config.LobbySeconds)
				advance(config.VoteSeconds)

				expect(folder:GetAttribute("PhaseEndsAt")).toBe(1000 + config.LobbySeconds + config.VoteSeconds + 30)
			end)

			it("falls back to Config.Round.RoundSeconds when the round sets no duration", function()
				local service, _, _, advance = setupWithDefs({ fakeDef(nil) })

				advance(config.LobbySeconds)
				advance(config.VoteSeconds)
				advance(config.RoundSeconds - 1)
				expect(service:getPhase()).toBe("Playing")
				advance(1)

				expect(service:getPhase()).toBe("Results")
			end)

			it("falls back when no definition matches the round", function()
				local otherDef = fakeDef(120)
				otherDef.id = "Other"
				local service, folder, _, advance = setupWithDefs({ otherDef })

				advance(config.LobbySeconds)
				advance(config.VoteSeconds)
				advance(config.RoundSeconds)

				expect(service:getPhase()).toBe("Results")
				expect(folder:GetAttribute("RoundId")).toBe("Fake")
				expect(folder:GetAttribute("ThemeId")).toBeNil()
			end)

			it("publishes the picked round's id and theme id for clients, none before the first pick", function()
				local _, folder, _, advance = setupWithDefs({ fakeDef(60) })

				expect(folder:GetAttribute("RoundId")).toBeNil()
				expect(folder:GetAttribute("ThemeId")).toBeNil()
				advance(config.LobbySeconds)
				advance(config.VoteSeconds)

				expect(folder:GetAttribute("RoundId")).toBe("Fake")
				expect(folder:GetAttribute("ThemeId")).toBe("Spooky")
			end)

			it("keeps the round id and theme id through Results and the next Lobby", function()
				local _, folder, _, advance = setupWithDefs({ fakeDef(60) })

				advance(config.LobbySeconds)
				advance(config.VoteSeconds)
				advance(60)
				advance(config.ResultsSeconds)

				expect(folder:GetAttribute("Phase")).toBe("Lobby")
				expect(folder:GetAttribute("RoundId")).toBe("Fake")
				expect(folder:GetAttribute("ThemeId")).toBe("Spooky")
			end)

			it("keeps the round id and theme id set mid-round, for players who join late", function()
				local _, folder, _, advance = setupWithDefs({ fakeDef(60) })

				advance(config.LobbySeconds)
				advance(config.VoteSeconds)
				advance(10)

				expect(folder:GetAttribute("Phase")).toBe("Playing")
				expect(folder:GetAttribute("RoundId")).toBe("Fake")
				expect(folder:GetAttribute("ThemeId")).toBe("Spooky")
			end)

			it("skips an invalid definition in live and falls back", function()
				local service, folder, _, advance = setupWithDefs({ fakeDef(-5) }, false)

				advance(config.LobbySeconds)
				advance(config.VoteSeconds)
				advance(config.RoundSeconds)

				expect(service:getPhase()).toBe("Results")
				expect(folder:GetAttribute("ThemeId")).toBeNil()
			end)

			it("errors on an invalid definition in Studio", function()
				expect(function()
					setupWithDefs({ fakeDef(1e9) }, true)
				end).toThrow("durationSeconds")
			end)
		end)

		describe("ending early", function()
			-- Lobby and Voting with enough players, so the round is in Playing with 10 s gone.
			local function toPlaying(advance: (number) -> ())
				advance(config.LobbySeconds)
				advance(config.VoteSeconds)
				advance(10)
			end

			it("ends Playing with the same phases, attributes and results as a timed end", function()
				local roundSetup, calls = fakeRound()
				local resets: { any } = {}
				roundSetup.resetEliminations = function(players)
					table.insert(calls, "reset")
					table.insert(resets, players)
				end
				local service, folder, fired, advance, now = setup(4, roundSetup)
				toPlaying(advance)

				expect(service:endRoundEarly("LastStanding")).toBe(true)
				flush()

				expect(service:getPhase()).toBe("Results")
				expect(folder:GetAttribute("Phase")).toBe("Results")
				expect(folder:GetAttribute("PhaseEndsAt")).toBe(now() + config.ResultsSeconds)
				expect(fired).toEqual({ "Voting", "Playing", "Results" })
				expect(calls).toEqual({ "reset", "start", "stop", "reset" })
				expect(resets[2]).toEqual({})
				expect(service:getLastResults()).toBe(results)

				-- Results then runs its full time and the loop goes on.
				advance(config.ResultsSeconds - 1)
				expect(service:getPhase()).toBe("Results")
				advance(1)
				expect(service:getPhase()).toBe("Lobby")
			end)

			it("does nothing outside Playing", function()
				local roundSetup, calls = fakeRound()
				local service, folder, fired, advance = setup(4, roundSetup)

				expect(service:endRoundEarly("LastStanding")).toBe(false)
				advance(config.LobbySeconds)
				expect(service:endRoundEarly("LastStanding")).toBe(false)
				advance(config.VoteSeconds)
				advance(config.RoundSeconds)
				expect(service:endRoundEarly("LastStanding")).toBe(false)
				flush()

				expect(folder:GetAttribute("Phase")).toBe("Results")
				expect(fired).toEqual({ "Voting", "Playing", "Results" })
				expect(calls).toEqual({ "start", "stop" })
			end)

			it("only ends the round once when called twice", function()
				local roundSetup, calls = fakeRound()
				local service, _, fired, advance = setup(4, roundSetup)
				toPlaying(advance)

				expect(service:endRoundEarly("LastStanding")).toBe(true)
				expect(service:endRoundEarly("LastStanding")).toBe(false)
				flush()

				expect(calls).toEqual({ "start", "stop" })
				expect(fired).toEqual({ "Voting", "Playing", "Results" })
			end)

			it("waits for start to finish when called from inside the round's start", function()
				local roundSetup, calls = fakeRound()
				local service: any
				local returned: boolean? = nil
				roundSetup.round.start = function()
					table.insert(calls, "start")
					returned = service:endRoundEarly("LastStanding")
					table.insert(calls, "start done")
				end
				local s, _, fired, advance = setup(4, roundSetup)
				service = s

				advance(config.LobbySeconds)
				advance(config.VoteSeconds)
				flush()

				expect(returned).toBe(true)
				expect(calls).toEqual({ "start", "start done", "stop" })
				expect(service:getPhase()).toBe("Results")
				expect(fired).toEqual({ "Voting", "Playing", "Results" })
			end)

			it("does not stop the round twice when called from the round's own stop", function()
				local roundSetup, calls = fakeRound()
				local service: any
				local returned: boolean? = nil
				roundSetup.round.stop = function()
					table.insert(calls, "stop")
					returned = service:endRoundEarly("LastStanding")
					return results
				end
				local s, _, fired, advance = setup(4, roundSetup)
				service = s
				toPlaying(advance)

				service:endRoundEarly("LastStanding")
				flush()

				expect(returned).toBe(false)
				expect(calls).toEqual({ "start", "stop" })
				expect(fired).toEqual({ "Voting", "Playing", "Results" })
			end)

			it("does not end again when called from a PhaseChanged handler", function()
				local roundSetup, calls = fakeRound()
				local service, _, fired, advance = setup(4, roundSetup)
				local fromHandler: { boolean } = {}
				service.PhaseChanged.Event:Connect(function(phase: string)
					if phase == "Results" then
						table.insert(fromHandler, service:endRoundEarly("LastStanding"))
					end
				end)
				toPlaying(advance)

				service:endRoundEarly("LastStanding")
				flush()

				expect(fromHandler).toEqual({ false })
				expect(calls).toEqual({ "start", "stop" })
				expect(fired).toEqual({ "Voting", "Playing", "Results" })
			end)

			it("still moves to Results when the round errors in stop", function()
				local roundSetup = fakeRound()
				roundSetup.round.stop = function(): Types.RoundResults
					error("stop broke")
				end
				local service, folder, fired, advance = setup(4, roundSetup)
				toPlaying(advance)

				expect(service:endRoundEarly("LastStanding")).toBe(true)
				flush()

				expect(folder:GetAttribute("Phase")).toBe("Results")
				expect(fired).toEqual({ "Voting", "Playing", "Results" })
				expect(service:getLastResults()).toBeNil()
			end)

			it("does not end a round that started with fewer than 2 players", function()
				local roundSetup, calls = fakeRound()
				roundSetup.getPlayers = function()
					return { roundPlayers[1] }
				end
				local service, _, _, advance = setup(4, roundSetup)
				toPlaying(advance)

				expect(service:endRoundEarly("LastStanding")).toBe(false)
				expect(service:getPhase()).toBe("Playing")
				expect(calls).toEqual({ "start" })

				-- It still ends on its timer.
				advance(config.RoundSeconds - 10)
				expect(service:getPhase()).toBe("Results")
			end)

			describe("from last standing", function()
				-- A fake EliminationService.onLastStanding: keeps the callback, cleared by reset like the real one.
				local function withLastStanding(roundSetup: RoundService.RoundSetup)
					local callback: (({ Player }) -> ())? = nil
					local order: { string } = {}
					roundSetup.resetEliminations = function()
						callback = nil
						table.insert(order, "reset")
					end
					roundSetup.onLastStanding = function(fn)
						callback = fn
						table.insert(order, "register")
					end
					local start = roundSetup.round.start
					roundSetup.round.start = function(a, p)
						table.insert(order, "start")
						start(a, p)
					end
					return function(alive: { Player })
						if callback then
							callback(alive)
						end
					end,
						order
				end

				it("registers after resetting eliminations and before the round starts", function()
					local roundSetup = fakeRound()
					local _, order = withLastStanding(roundSetup)
					local _, _, _, advance = setup(4, roundSetup)
					toPlaying(advance)

					expect(order).toEqual({ "reset", "register", "start" })
				end)

				it("ends the round when the last player is standing", function()
					local roundSetup, calls = fakeRound()
					local lastStanding = withLastStanding(roundSetup)
					local service, _, fired, advance = setup(4, roundSetup)
					toPlaying(advance)

					lastStanding({ roundPlayers[2] })
					flush()

					expect(service:getPhase()).toBe("Results")
					expect(calls).toEqual({ "start", "stop" })
					expect(fired).toEqual({ "Voting", "Playing", "Results" })
				end)

				it("does not end a 1-player round when last standing fires at its start", function()
					local roundSetup = fakeRound()
					roundSetup.getPlayers = function()
						return { roundPlayers[1] }
					end
					local lastStanding = withLastStanding(roundSetup)
					local service, _, _, advance = setup(4, roundSetup)
					toPlaying(advance)

					lastStanding({ roundPlayers[1] })

					expect(service:getPhase()).toBe("Playing")
				end)

				it("lets a round replace the callback in its own start", function()
					local roundSetup, calls = fakeRound()
					local lastStanding = withLastStanding(roundSetup)
					local own = 0
					local start = roundSetup.round.start
					roundSetup.round.start = function(a, p)
						start(a, p)
						assert(roundSetup.onLastStanding, "registers")(function()
							own += 1
						end)
					end
					local service, _, _, advance = setup(4, roundSetup)
					toPlaying(advance)

					lastStanding({ roundPlayers[2] })

					expect(own).toBe(1)
					expect(service:getPhase()).toBe("Playing")
					expect(calls).toEqual({ "start" })
				end)
			end)
		end)

		describe("end reason", function()
			local function toPlaying(advance: (number) -> ())
				advance(config.LobbySeconds)
				advance(config.VoteSeconds)
				advance(10)
			end

			-- Records EndReason at the moment Phase changes, as a client reacting to Phase would read it.
			local function watchPhase(folder: Folder): { { phase: any, reason: any } }
				local seen = {}
				folder:GetAttributeChangedSignal("Phase"):Connect(function()
					table.insert(
						seen,
						{ phase = folder:GetAttribute("Phase"), reason = folder:GetAttribute("EndReason") }
					)
				end)
				return seen
			end

			it("is not set before any round has ended", function()
				local _, folder, _, advance = setup(4, (fakeRound()))

				expect(folder:GetAttribute("EndReason")).toBeNil()
				toPlaying(advance)
				expect(folder:GetAttribute("EndReason")).toBeNil()
			end)

			it("is TimeUp after a timed end", function()
				local _, folder, _, advance = setup(4, (fakeRound()))

				advance(config.LobbySeconds)
				advance(config.VoteSeconds)
				advance(config.RoundSeconds)

				expect(folder:GetAttribute("Phase")).toBe("Results")
				expect(folder:GetAttribute("EndReason")).toBe("TimeUp")
			end)

			it("is the reason given to endRoundEarly after an early end", function()
				local service, folder, _, advance = setup(4, (fakeRound()))
				toPlaying(advance)

				service:endRoundEarly("LastStanding")

				expect(folder:GetAttribute("Phase")).toBe("Results")
				expect(folder:GetAttribute("EndReason")).toBe("LastStanding")
			end)

			it("is set before Phase changes to Results, on timed and early ends", function()
				local service, folder, _, advance = setup(4, (fakeRound()))
				local seen = watchPhase(folder)

				advance(config.LobbySeconds)
				advance(config.VoteSeconds)
				advance(config.RoundSeconds)
				advance(config.ResultsSeconds)
				toPlaying(advance)
				service:endRoundEarly("LastStanding")
				flush()

				local atResults = {}
				for _, entry in seen do
					if entry.phase == "Results" then
						table.insert(atResults, entry.reason)
					end
				end
				expect(atResults).toEqual({ "TimeUp", "LastStanding" })
			end)

			it("is cleared before Phase changes to Playing, so a late joiner never sees the last one", function()
				local _, folder, _, advance = setup(4, (fakeRound()))
				local seen = watchPhase(folder)

				advance(config.LobbySeconds)
				advance(config.VoteSeconds)
				advance(config.RoundSeconds)
				advance(config.ResultsSeconds)
				-- Kept through the Lobby and Voting that follow, until the next Playing.
				expect(folder:GetAttribute("EndReason")).toBe("TimeUp")
				advance(config.LobbySeconds)
				expect(folder:GetAttribute("EndReason")).toBe("TimeUp")
				advance(config.VoteSeconds)
				flush()

				expect(folder:GetAttribute("Phase")).toBe("Playing")
				expect(folder:GetAttribute("EndReason")).toBeNil()
				local last = seen[#seen]
				expect(last.phase).toBe("Playing")
				expect(last.reason).toBeNil()
			end)

			it("publishes a junk or too long reason as Ended", function()
				for _, junk in { "Last Standing!" :: any, string.rep("a", 21), "", 42 } do
					local service, folder, _, advance = setup(4, (fakeRound()))
					toPlaying(advance)

					expect(service:endRoundEarly(junk)).toBe(true)

					expect(folder:GetAttribute("EndReason")).toBe("Ended")
				end
			end)

			it("publishes a nil reason as Ended", function()
				local service, folder, _, advance = setup(4, (fakeRound()))
				toPlaying(advance)

				expect(service:endRoundEarly((nil :: any) :: string)).toBe(true)

				expect(folder:GetAttribute("Phase")).toBe("Results")
				expect(folder:GetAttribute("EndReason")).toBe("Ended")
			end)

			it("still ends a round given a nil reason during its own start", function()
				local roundSetup = fakeRound()
				local service: any
				roundSetup.round.start = function()
					service:endRoundEarly(nil)
				end
				local s, folder, _, advance = setup(4, roundSetup)
				service = s

				advance(config.LobbySeconds)
				advance(config.VoteSeconds)

				expect(folder:GetAttribute("Phase")).toBe("Results")
				expect(folder:GetAttribute("EndReason")).toBe("Ended")
			end)

			it("is the early reason when the round ends during its own start", function()
				local roundSetup = fakeRound()
				local service: any
				roundSetup.round.start = function()
					service:endRoundEarly("LastStanding")
				end
				local s, folder, _, advance = setup(4, roundSetup)
				service = s

				advance(config.LobbySeconds)
				advance(config.VoteSeconds)

				expect(folder:GetAttribute("Phase")).toBe("Results")
				expect(folder:GetAttribute("EndReason")).toBe("LastStanding")
			end)

			it("is still set when the round errors in stop", function()
				local roundSetup = fakeRound()
				roundSetup.round.stop = function(): Types.RoundResults
					error("stop broke")
				end
				local service, folder, _, advance = setup(4, roundSetup)
				toPlaying(advance)

				service:endRoundEarly("LastStanding")

				expect(folder:GetAttribute("EndReason")).toBe("LastStanding")
			end)

			it("is TimeUp when the round was skipped for a missing arena", function()
				local roundSetup = fakeRound()
				roundSetup.getArena = function()
					return nil
				end
				local _, folder, _, advance = setup(4, roundSetup)

				advance(config.LobbySeconds)
				advance(config.VoteSeconds)
				advance(config.RoundSeconds)

				expect(folder:GetAttribute("EndReason")).toBe("TimeUp")
			end)

			it("is not touched while the lobby timer restarts", function()
				local _, folder, _, advance, _, setPlayers = setup(4, (fakeRound()))
				advance(config.LobbySeconds)
				advance(config.VoteSeconds)
				advance(config.RoundSeconds)
				advance(config.ResultsSeconds)

				setPlayers(config.MinPlayers - 1)
				advance(config.LobbySeconds)
				advance(config.LobbySeconds)

				expect(folder:GetAttribute("Phase")).toBe("Lobby")
				expect(folder:GetAttribute("EndReason")).toBe("TimeUp")
			end)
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

	describe("picking a round", function()
		local arena = Instance.new("Folder")
		local twoPlayers = ({ { Name = "a" }, { Name = "b" } } :: any) :: { Player }

		local function def(id: string, durationSeconds: number, minPlayers: number, themeId: string): any
			return {
				id = id,
				displayName = id,
				durationSeconds = durationSeconds,
				minPlayers = minPlayers,
				theme = { id = themeId, displayName = themeId },
			}
		end

		-- Rounds "A" (30 s, 1 player, theme "Red") and "B" (60 s, 3 players, theme "Blue") unless `defs` says
		-- otherwise. `log` records every start, stop and reset with the round's name, in order.
		local function setupPick(opts: {
			defs: { any }?,
			names: { string }?,
			pickRound: ((eligible: { RoundService.RoundSetup }, playerCount: number) -> RoundService.RoundSetup)?,
			random: (() -> number)?,
		})
			local clock = 1000
			local players = 4
			local log: { string } = {}
			local results: { [string]: Types.RoundResults } = {}
			local setups: { RoundService.RoundSetup } = {}
			local names: { string } = opts.names or { "A", "B" }
			for _, name in names do
				local roundResults = ({ finishOrder = {}, points = {}, from = name } :: any) :: Types.RoundResults
				results[name] = roundResults
				table.insert(setups, {
					round = {
						name = name,
						start = function()
							table.insert(log, `start {name}`)
						end,
						stop = function()
							table.insert(log, `stop {name}`)
							return roundResults
						end,
					},
					getArena = function()
						return arena
					end,
					getPlayers = function()
						return twoPlayers
					end,
					resetEliminations = function(p: { Player })
						table.insert(log, `reset {name} {#p}`)
					end,
				})
			end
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
				rounds = setups,
				definitions = opts.defs or { def("A", 30, 1, "Red"), def("B", 60, 3, "Blue") },
				failLoudly = true,
				pickRound = opts.pickRound,
				random = opts.random,
			})
			local function advance(seconds: number)
				clock += seconds
				service:step(seconds)
			end
			local function setPlayers(count: number)
				players = count
			end
			local function now()
				return clock
			end
			return service, folder, log, advance, setPlayers, now, setups, results
		end

		-- A pickRound that takes rounds by name, in turn: one name per pick.
		local function inTurn(names: { string }, seen: { any }?)
			local turn = 0
			return function(eligible: { RoundService.RoundSetup }, playerCount: number): RoundService.RoundSetup
				turn += 1
				if seen then
					local ids = {}
					for _, entry in eligible do
						table.insert(ids, entry.round.name)
					end
					table.insert(seen, { ids = ids, playerCount = playerCount })
				end
				for _, entry in eligible do
					if entry.round.name == names[turn] then
						return entry
					end
				end
				error(`{names[turn]} was not eligible`)
			end
		end

		local function toPlaying(advance: (number) -> ())
			advance(config.LobbySeconds)
			advance(config.VoteSeconds)
		end

		it("starts the round picked at the end of Voting", function()
			local service, _, log, advance = setupPick({ pickRound = inTurn({ "B" }) })

			advance(config.LobbySeconds)
			expect(log).toEqual({})
			advance(config.VoteSeconds)

			expect(service:getPhase()).toBe("Playing")
			expect(log).toEqual({ "reset B 2", "start B" })
		end)

		it("picks at random through the random dep by default", function()
			local _, _, lowLog, lowAdvance = setupPick({
				random = function()
					return 0
				end,
			})
			local _, _, highLog, highAdvance = setupPick({
				random = function()
					return 0.99
				end,
			})
			toPlaying(lowAdvance)
			toPlaying(highAdvance)

			expect(lowLog[2]).toBe("start A")
			expect(highLog[2]).toBe("start B")
		end)

		it("never picks a round needing more players than the server has when Voting ends", function()
			local seen = {}
			local _, _, log, advance, setPlayers = setupPick({ pickRound = inTurn({ "A" }, seen) })

			advance(config.LobbySeconds)
			setPlayers(2) -- someone leaves during Voting; B needs 3
			advance(config.VoteSeconds)

			expect(seen).toEqual({ { ids = { "A" }, playerCount = 2 } })
			expect(log[2]).toBe("start A")
		end)

		it("offers every round that fits", function()
			local seen = {}
			local _, _, _, advance = setupPick({ pickRound = inTurn({ "B" }, seen) })
			toPlaying(advance)

			expect(seen).toEqual({ { ids = { "A", "B" }, playerCount = 4 } })
		end)

		it("runs the round with the lowest minPlayers when none fits, and the solo guard keeps it going", function()
			local service, _, log, advance, setPlayers = setupPick({
				defs = { def("A", 30, 3, "Red"), def("B", 60, 2, "Blue") },
				random = function()
					return 0
				end,
			})

			advance(config.LobbySeconds)
			setPlayers(1)
			advance(config.VoteSeconds)

			expect(log[2]).toBe("start B")
			expect(service:getPhase()).toBe("Playing")
		end)

		it("runs Playing for the picked round's length, with PhaseEndsAt to match", function()
			local service, folder, log, advance, _, now = setupPick({ pickRound = inTurn({ "A", "B" }) })

			toPlaying(advance)
			expect(folder:GetAttribute("PhaseEndsAt")).toBe(now() + 30)
			advance(29)
			expect(service:getPhase()).toBe("Playing")
			advance(1)
			expect(service:getPhase()).toBe("Results")

			advance(config.ResultsSeconds)
			toPlaying(advance)
			expect(folder:GetAttribute("PhaseEndsAt")).toBe(now() + 60)
			advance(59)
			expect(service:getPhase()).toBe("Playing")
			advance(1)
			expect(service:getPhase()).toBe("Results")
			expect(log).toEqual({
				"reset A 2",
				"start A",
				"stop A",
				"reset A 0",
				"reset B 2",
				"start B",
				"stop B",
				"reset B 0",
			})
		end)

		it("sets RoundId and ThemeId to the picked round's before Phase becomes Playing", function()
			local _, folder, _, advance = setupPick({ pickRound = inTurn({ "A", "B" }) })
			local atPlaying = {}
			folder:GetAttributeChangedSignal("Phase"):Connect(function()
				if folder:GetAttribute("Phase") == "Playing" then
					table.insert(atPlaying, { folder:GetAttribute("RoundId"), folder:GetAttribute("ThemeId") })
				end
			end)

			expect(folder:GetAttribute("RoundId")).toBeNil()
			toPlaying(advance)
			advance(30)
			advance(config.ResultsSeconds)
			toPlaying(advance)

			expect(atPlaying).toEqual({ { "A", "Red" }, { "B", "Blue" } })
		end)

		it("publishes no ThemeId for a picked round without a definition", function()
			local _, folder, _, advance = setupPick({ names = { "A", "Plain" }, pickRound = inTurn({ "A", "Plain" }) })

			toPlaying(advance)
			expect(folder:GetAttribute("ThemeId")).toBe("Red")
			advance(30)
			advance(config.ResultsSeconds)
			toPlaying(advance)

			expect(folder:GetAttribute("RoundId")).toBe("Plain")
			expect(folder:GetAttribute("ThemeId")).toBeNil()
		end)

		it("keeps each round's results, and ends either round early", function()
			local service, _, _, advance, _, _, _, results = setupPick({ pickRound = inTurn({ "A", "B" }) })

			toPlaying(advance)
			expect(service:endRoundEarly("LastStanding")).toBe(true)
			expect(service:getLastResults()).toBe(results.A)
			advance(config.ResultsSeconds)
			toPlaying(advance)
			expect(service:endRoundEarly("LastStanding")).toBe(true)

			expect(service:getLastResults()).toBe(results.B)
		end)

		it("never picks a round whose arena is missing", function()
			local seen = {}
			local _, folder, log, advance, _, _, setups = setupPick({ pickRound = inTurn({ "A" }, seen) })
			setups[2].getArena = function()
				return nil
			end

			toPlaying(advance)

			expect(seen).toEqual({ { ids = { "A" }, playerCount = 4 } })
			expect(folder:GetAttribute("RoundId")).toBe("A")
			expect(log).toEqual({ "reset A 2", "start A" })
		end)

		it("runs no round and clears the ids when no round has an arena", function()
			local service, folder, log, advance, _, _, setups = setupPick({ pickRound = inTurn({ "A", "A" }) })
			toPlaying(advance)
			advance(30)
			advance(config.ResultsSeconds)
			for _, entry in setups do
				entry.getArena = function()
					return nil
				end
			end

			toPlaying(advance)

			expect(service:getPhase()).toBe("Playing")
			expect(folder:GetAttribute("RoundId")).toBeNil()
			expect(folder:GetAttribute("ThemeId")).toBeNil()
			expect(log).toEqual({ "reset A 2", "start A", "stop A", "reset A 0" })
		end)

		it("picks at random when pickRound errors, and the loop keeps going", function()
			local service, _, log, advance = setupPick({
				pickRound = function(): RoundService.RoundSetup
					error("vote broke")
				end,
				random = function()
					return 0
				end,
			})

			toPlaying(advance)
			expect(service:getPhase()).toBe("Playing")
			advance(30)

			expect(service:getPhase()).toBe("Results")
			expect(log).toEqual({ "reset A 2", "start A", "stop A", "reset A 0" })
		end)

		it("picks at random when pickRound returns nil or a round that doesn't fit", function()
			local _, _, nilLog, nilAdvance = setupPick({
				pickRound = function(): RoundService.RoundSetup
					return (nil :: any) :: RoundService.RoundSetup
				end,
				random = function()
					return 0
				end,
			})
			local unfit: { RoundService.RoundSetup } = {}
			local _, _, unfitLog, unfitAdvance, setPlayers, _, unfitSetups = setupPick({
				pickRound = function(): RoundService.RoundSetup
					return unfit[2] -- B needs 3
				end,
				random = function()
					return 0
				end,
			})
			table.move(unfitSetups, 1, #unfitSetups, 1, unfit)
			setPlayers(2)

			toPlaying(nilAdvance)
			toPlaying(unfitAdvance)

			expect(nilLog[2]).toBe("start A")
			expect(unfitLog[2]).toBe("start A")
		end)

		it("loads the definitions once, not on every pick", function()
			local reads = 0
			local defs = setmetatable({}, {
				__index = function(_, i)
					reads += 1
					return ({ def("A", 30, 1, "Red"), def("B", 60, 3, "Blue") })[i]
				end,
				__len = function()
					return 2
				end,
				__iter = function(t): any
					local i = 0
					return function(): (number?, any)
						i += 1
						if i <= 2 then
							return i, t[i]
						end
						return nil
					end
				end,
			})
			local _, _, _, advance = setupPick({ defs = defs :: any, pickRound = inTurn({ "A", "A", "A" }) })
			local afterNew = reads

			for _ = 1, 3 do
				toPlaying(advance)
				advance(30)
				advance(config.ResultsSeconds)
			end

			expect(afterNew > 0).toBe(true)
			expect(reads).toBe(afterNew)
		end)
	end)
end)

return nil
