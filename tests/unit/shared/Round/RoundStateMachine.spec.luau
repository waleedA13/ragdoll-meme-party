--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local RoundStateMachine = require(ReplicatedStorage.Shared.Round.RoundStateMachine)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local config: RoundStateMachine.RoundConfig = {
	LobbySeconds = 20,
	VoteSeconds = 10,
	RoundSeconds = 75,
	ResultsSeconds = 8,
	MinPlayers = 2,
}

local ENOUGH_PLAYERS = 4

-- Ticks the machine from `state` until the current phase's timer runs out.
local function finishPhase(state: RoundStateMachine.State, playerCount: number): RoundStateMachine.State
	return RoundStateMachine.tick(state, config, state.timeLeft, playerCount)
end

describe("RoundStateMachine", function()
	describe("new", function()
		it("starts in the Lobby with the full lobby timer", function()
			local state = RoundStateMachine.new(config)

			expect(state.phase).toBe("Lobby")
			expect(state.timeLeft).toBe(config.LobbySeconds)
		end)
	end)

	describe("tick", function()
		it("counts the timer down without changing phase", function()
			local state = RoundStateMachine.tick(RoundStateMachine.new(config), config, 5, ENOUGH_PLAYERS)

			expect(state.phase).toBe("Lobby")
			expect(state.timeLeft).toBe(config.LobbySeconds - 5)
		end)

		it("does not change the state it was given", function()
			local before = RoundStateMachine.new(config)

			RoundStateMachine.tick(before, config, 5, ENOUGH_PLAYERS)

			expect(before.phase).toBe("Lobby")
			expect(before.timeLeft).toBe(config.LobbySeconds)
		end)

		it("moves from Lobby to Voting when the lobby timer ends", function()
			local state = finishPhase(RoundStateMachine.new(config), ENOUGH_PLAYERS)

			expect(state.phase).toBe("Voting")
			expect(state.timeLeft).toBe(config.VoteSeconds)
		end)

		it("stays in the Lobby and restarts the timer when there are too few players", function()
			local state = finishPhase(RoundStateMachine.new(config), config.MinPlayers - 1)

			expect(state.phase).toBe("Lobby")
			expect(state.timeLeft).toBe(config.LobbySeconds)
		end)

		it("moves from Voting to Playing when the vote timer ends", function()
			local voting = finishPhase(RoundStateMachine.new(config), ENOUGH_PLAYERS)
			local state = finishPhase(voting, ENOUGH_PLAYERS)

			expect(state.phase).toBe("Playing")
			expect(state.timeLeft).toBe(config.RoundSeconds)
		end)

		it("moves from Playing to Results when the round timer ends", function()
			local voting = finishPhase(RoundStateMachine.new(config), ENOUGH_PLAYERS)
			local playing = finishPhase(voting, ENOUGH_PLAYERS)
			local state = finishPhase(playing, ENOUGH_PLAYERS)

			expect(state.phase).toBe("Results")
			expect(state.timeLeft).toBe(config.ResultsSeconds)
		end)

		it("goes back to the Lobby after Results", function()
			local voting = finishPhase(RoundStateMachine.new(config), ENOUGH_PLAYERS)
			local playing = finishPhase(voting, ENOUGH_PLAYERS)
			local results = finishPhase(playing, ENOUGH_PLAYERS)
			local state = finishPhase(results, ENOUGH_PLAYERS)

			expect(state.phase).toBe("Lobby")
			expect(state.timeLeft).toBe(config.LobbySeconds)
		end)
	end)

	describe("endPlaying", function()
		it("moves Playing straight to Results with the full results timer", function()
			local voting = finishPhase(RoundStateMachine.new(config), ENOUGH_PLAYERS)
			local playing = RoundStateMachine.tick(finishPhase(voting, ENOUGH_PLAYERS), config, 10, ENOUGH_PLAYERS)

			local state = RoundStateMachine.endPlaying(playing, config)

			expect(state.phase).toBe("Results")
			expect(state.timeLeft).toBe(config.ResultsSeconds)
			-- The same state a timed end gives.
			expect(state).toEqual(finishPhase(playing, ENOUGH_PLAYERS))
		end)

		it("returns the state unchanged outside Playing", function()
			local lobby = RoundStateMachine.new(config)
			local voting = finishPhase(lobby, ENOUGH_PLAYERS)
			local results = finishPhase(finishPhase(voting, ENOUGH_PLAYERS), ENOUGH_PLAYERS)

			for _, state in { lobby, voting, results } do
				expect(RoundStateMachine.endPlaying(state, config)).toBe(state)
			end
		end)

		it("does not change the state it was given", function()
			local voting = finishPhase(RoundStateMachine.new(config), ENOUGH_PLAYERS)
			local playing = finishPhase(voting, ENOUGH_PLAYERS)

			RoundStateMachine.endPlaying(playing, config)

			expect(playing.phase).toBe("Playing")
			expect(playing.timeLeft).toBe(config.RoundSeconds)
		end)
	end)
end)

return nil
