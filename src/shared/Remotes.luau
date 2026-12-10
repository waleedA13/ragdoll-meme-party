--!strict
-- Every RemoteEvent in the game, defined in one place. The server creates them; clients wait for them.
-- Each entry says who fires it and what it carries. The server validates everything a client sends.
-- Spec: tests/unit/shared/Remotes.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"
local IS_SERVER = RunService:IsServer()

local folder: Instance
if IS_SERVER then
	folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME) or Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
end

local function remoteEvent(name: string): RemoteEvent
	if IS_SERVER then
		local existing = folder:FindFirstChild(name)
		if existing then
			assert(existing:IsA("RemoteEvent"), `Remotes: {name} is a {existing.ClassName}, not a RemoteEvent`)
			return existing
		end
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
		return remote
	end
	return folder:WaitForChild(name) :: RemoteEvent
end

return table.freeze({
	-- Server → owning client: (character: Model, velocityChange: Vector3, stun: boolean). The client pushes its
	-- own character by this much, if `character` is still the one it has, and stuns it briefly if `stun`.
	-- Server-computed (KnockbackService). Clients never fire it.
	Knockback = remoteEvent("Knockback"),

	-- Client → server: (chargeSeconds: number). "I shoved, after holding for this long." Nothing else: the
	-- server picks the target, direction and strength from its own positions (ShoveService). It clamps the
	-- charge to Config.Shove.MaxCharge, and drops anything that isn't a finite number.
	Shove = remoteEvent("Shove"),

	-- Server → all clients: (shoverUserId: number, target: Model?, charge: number). A shove happened, so play its
	-- effects. `target` is the character hit (a player's or an NPC's), nil for a whiff, and can also arrive nil if
	-- that model hasn't streamed in on this client. `charge` is the charge the server used, 0 to
	-- Config.Shove.MaxCharge (a full charge ragdolls). Clients never fire it.
	ShoveFx = remoteEvent("ShoveFx"),

	-- Server → all clients: (userId: number). The Hot Potato held by this player just exploded, so play the bang.
	-- The holder's launch arrives through Knockback. Clients never fire it, and never learn the fuse time.
	PotatoExploded = remoteEvent("PotatoExploded"),

	-- Client → server: (action: "skip" | "hint", stepId: string?). "Stop the tutorial", or "the stuck nudge for
	-- this step just showed" (analytics only). TutorialService rate limits it and checks the action, the id and that
	-- the step is open (hints: only for a step with a stuck nudge); neither action grants anything. Progress itself only moves from server signals.
	Tutorial = remoteEvent("Tutorial"),

	-- Server → all clients: (hitCount: number, position: Vector3). One Ragdoll Bowling ball just hit
	-- Config.Bowling.StrikeMinHits or more players: a strike. `position` is that ball's server position at the
	-- strike, for the slow-motion camera when several balls roll. Once per ball. Clients never fire it.
	BowlingStrike = remoteEvent("BowlingStrike"),
})
