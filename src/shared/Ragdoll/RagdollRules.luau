--!strict
-- Pure ragdoll decisions: when to ragdoll and when to get back up.
-- No Roblox services here, so it can be unit tested without a running game.
-- Spec: tests/unit/shared/Ragdoll/RagdollRules.spec.luau

local Config = require(script.Parent.Parent.Config)

local RagdollRules = {}

-- A landing is a fast downward speed that loses most of itself in one frame.
local LANDING_SLOWDOWN = 0.3

-- True when the character should go limp: it was hit, or it landed faster than the threshold.
function RagdollRules.shouldRagdoll(fallSpeed: number, wasHit: boolean): boolean
	return wasHit or fallSpeed > Config.Ragdoll.FallSpeedThreshold
end

-- True once the character has been ragdolled long enough to get up.
function RagdollRules.shouldRecover(ragdolledFor: number): boolean
	return ragdolledFor >= Config.Ragdoll.RecoverSeconds
end

-- Given the vertical velocity last frame and this frame, returns how fast the character
-- was falling if it just hit the ground, or 0 if it didn't land this frame.
function RagdollRules.landingSpeed(previousY: number, currentY: number): number
	if previousY >= 0 then
		return 0
	end
	if currentY > previousY * LANDING_SLOWDOWN then
		return -previousY
	end
	return 0
end

return RagdollRules
