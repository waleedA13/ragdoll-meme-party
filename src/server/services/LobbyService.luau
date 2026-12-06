--!strict
-- Sends everyone back to the lobby between rounds: when the phase becomes Lobby after Results, every player's
-- character is respawned (player:LoadCharacterAsync() in the game), so nobody waits out Lobby and Voting in the pool,
-- on a soup platform or on the eliminated pad, and the next round starts with everyone on the same floor.
-- Wired to RoundService's PhaseChanged in init.server.luau, which fires after the round's stop and the
-- eliminations reset, so the rounds' own CharacterAdded handlers are already gone. A respawn picks an
-- enabled SpawnLocation (the lobby's); the eliminated pad placeholder is a disabled one, so it's never picked.
-- Nobody is respawned at server start, in Voting, Playing or Results, or when the lobby timer restarts
-- (PhaseChanged doesn't fire then). A player who left is skipped, and an error respawning one player is only
-- warned about, so the others still respawn.
-- Spec: tests/integration/LobbyService.spec.luau

local Players = game:GetService("Players")

local LobbyService = {}
LobbyService.__index = LobbyService

export type Deps = {
	getPlayers: () -> { Player },
	-- Defaults: player:LoadCharacterAsync() (LoadCharacter is deprecated), and "still in the game" = parented to Players.
	respawn: ((player: Player) -> ())?,
	isInGame: ((player: Player) -> boolean)?,
}

export type LobbyService = typeof(setmetatable({} :: { _deps: Deps, _lastPhase: string? }, LobbyService))

local function loadCharacter(player: Player)
	player:LoadCharacterAsync()
end

local function isInGame(player: Player): boolean
	return player.Parent == Players
end

function LobbyService.new(deps: Deps): LobbyService
	return setmetatable({ _deps = deps, _lastPhase = nil :: string? }, LobbyService)
end

-- Each respawn runs in its own thread: a respawn yields, and one slow or failing player mustn't hold up
-- the rest.
local function respawnAll(deps: Deps)
	local respawn: (Player) -> () = deps.respawn or loadCharacter
	local inGame: (Player) -> boolean = deps.isInGame or isInGame
	for _, player in deps.getPlayers() do
		task.spawn(function()
			if not inGame(player) then
				return
			end
			xpcall(respawn, function(err)
				warn(`[LobbyService] respawning {player.Name} failed: {err}`)
			end, player)
		end)
	end
end

-- RoundService.PhaseChanged handler.
function LobbyService.onPhaseChanged(self: LobbyService, phase: string)
	local cameFrom = self._lastPhase
	self._lastPhase = phase
	if phase == "Lobby" and cameFrom == "Results" then
		respawnAll(self._deps)
	end
end

return LobbyService
