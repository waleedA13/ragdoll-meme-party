--!strict
-- Pure shove decisions: how much charge a request may claim, how often a player may shove, how hard the
-- shove pushes, and who it hits. No Roblox services here, so it can be unit tested without a running game.
-- The client only sends how long it held the button. Everything else is decided from server-side values.
-- Spec: tests/unit/shared/Shove/ShoveRules.spec.luau

local Config = require(script.Parent.Parent.Config)

local S = Config.Shove

local ShoveRules = {}

export type Limit = { windowStart: number, count: number }
export type Candidate<T> = { id: T, position: Vector3 }

local function isFinite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- The charge to use for a client's request, clamped to 0..MaxCharge.
-- nil for anything that isn't a finite number (NaN, infinities, strings, tables, vectors).
function ShoveRules.charge(value: unknown): number?
	if typeof(value) ~= "number" or not isFinite(value) then
		return nil
	end
	return math.clamp(value, 0, S.MaxCharge)
end

-- True while a player who last shoved at `lastShoveAt` must wait.
function ShoveRules.isOnCooldown(lastShoveAt: number?, now: number): boolean
	return lastShoveAt ~= nil and now - lastShoveAt < S.CooldownSeconds
end

function ShoveRules.newLimit(): Limit
	return { windowStart = -math.huge, count = 0 }
end

-- Counts one request against a player's limit and says whether to handle it. A fixed one-second window:
-- the first MaxRequestsPerSecond requests in it go through, the rest are dropped unread.
function ShoveRules.allowRequest(limit: Limit, now: number): boolean
	if now - limit.windowStart >= 1 then
		limit.windowStart = now
		limit.count = 0
	end
	if limit.count >= S.MaxRequestsPerSecond then
		return false
	end
	limit.count += 1
	return true
end

-- The velocity change (studs/s) for a shove along `direction` with `charge` seconds of charge.
-- Only the flat part of `direction` is used, and the lift always points up.
function ShoveRules.impulse(direction: Vector3, charge: number): Vector3
	local t = math.clamp(charge / S.MaxCharge, 0, 1)
	local horizontal = S.MinHorizontal + (S.MaxHorizontal - S.MinHorizontal) * t
	local lift = S.MinLift + (S.MaxLift - S.MinLift) * t
	local away = flat(direction)
	away = if away.Magnitude > 1e-6 then away.Unit else Vector3.zero
	return away * horizontal + Vector3.new(0, lift, 0)
end

-- A full charge ragdolls the target as well as pushing it.
function ShoveRules.ragdolls(charge: number): boolean
	return charge >= S.MaxCharge
end

-- The nearest candidate within Range of `origin` and inside the cone around `look`.
-- The cone is measured on flat ground, so a target on a step above or below still counts.
function ShoveRules.pickTarget<T>(origin: Vector3, look: Vector3, candidates: { Candidate<T> }): T?
	local facing = flat(look)
	if facing.Magnitude < 1e-6 then
		return nil
	end
	facing = facing.Unit
	local minDot = math.cos(math.rad(S.ConeHalfAngle))

	local best: T? = nil
	local bestDistance = math.huge
	for _, candidate in candidates do
		local offset = candidate.position - origin
		local distance = offset.Magnitude
		local across = flat(offset)
		-- NaN fails every comparison, so a NaN position never gets past these checks.
		if distance <= S.Range and distance < bestDistance and across.Magnitude > 1e-6 then
			if across.Unit:Dot(facing) >= minDot then
				best = candidate.id
				bestDistance = distance
			end
		end
	end
	return best
end

return ShoveRules
