--!strict
-- Pure knockback decisions: how hard a hit may push, and when a character can be hit again.
-- No Roblox services here, so it can be unit tested without a running game.
-- An "impulse" here is a velocity change in studs/s, so it moves every avatar the same whatever its mass.
-- Spec: tests/unit/shared/Knockback/KnockbackRules.spec.luau

local Config = require(script.Parent.Parent.Config)

local KnockbackRules = {}

local function isFinite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

-- Returns the impulse to apply: scaled by `multiplier` (default 1), then clamped to Config.Knockback.MaxImpulse.
-- Returns nil for anything that must not be applied: NaN or infinite parts, zero, or a bad multiplier.
function KnockbackRules.resolve(impulse: Vector3, multiplier: number?): Vector3?
	local scale = multiplier or 1
	if not isFinite(scale) or scale <= 0 then
		return nil
	end
	if not (isFinite(impulse.X) and isFinite(impulse.Y) and isFinite(impulse.Z)) then
		return nil
	end
	local scaled = impulse * scale
	local size = scaled.Magnitude
	if size == 0 then
		return nil
	end
	if size > Config.Knockback.MaxImpulse then
		return scaled.Unit * Config.Knockback.MaxImpulse
	end
	return scaled
end

-- True while a character hit at `lastHitAt` still ignores new hits. Two hits in the same frame: the second is ignored.
function KnockbackRules.isImmune(lastHitAt: number?, now: number): boolean
	return lastHitAt ~= nil and now - lastHitAt < Config.Knockback.ImmunitySeconds
end

return KnockbackRules
