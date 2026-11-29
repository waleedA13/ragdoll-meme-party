--!strict
-- Pure ragdoll decisions: when to ragdoll and when to get back up.
-- No Roblox services here, so it can be unit tested without a running game.
-- Spec: tests/unit/shared/Ragdoll/RagdollRules.spec.luau

local Config = require(script.Parent.Parent.Config)

local RagdollRules = {}

-- Below this downward speed (studs/s) the character counts as no longer falling.
local STOPPED_SPEED = 10

-- True when the character should go limp: it was hit, or it landed faster than the threshold.
function RagdollRules.shouldRagdoll(fallSpeed: number, wasHit: boolean): boolean
	return wasHit or fallSpeed > Config.Ragdoll.FallSpeedThreshold
end

-- True once the character has been ragdolled long enough to get up.
function RagdollRules.shouldRecover(ragdolledFor: number): boolean
	return ragdolledFor >= Config.Ragdoll.RecoverSeconds
end

-- Joints that stay on while ragdolled: the root joint ties the HumanoidRootPart to the body.
-- Loose, the root part slides away on its own (27 studs in a playtest) and the body snaps back to it on get-up.
local KEPT_JOINTS = {
	Root = true, -- R15 Motor6D, and the upgraded avatar's AnimationConstraint
	RootJoint = true, -- R6
}

function RagdollRules.keepsJoint(jointName: string): boolean
	return KEPT_JOINTS[jointName] == true
end

-- Call once per frame with this frame's vertical velocity.
-- `peak` is the fastest fall speed seen since the last landing (start at 0).
-- Returns the new peak, and the landing speed if the character just stopped falling (else 0).
-- The server sees landings smoothed over several frames, so this uses the peak, not the last frame.
function RagdollRules.trackFall(peak: number, currentY: number): (number, number)
	if currentY < -STOPPED_SPEED then
		return math.max(peak, -currentY), 0
	end
	return 0, peak
end

return RagdollRules
