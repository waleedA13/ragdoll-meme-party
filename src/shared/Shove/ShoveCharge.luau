--!strict
-- Pure client-side shove timing (#41): how long the button was held, the cooldown the button shows, and when
-- the shove button is usable. No Roblox services, so it can be unit tested. The server re-checks all of it
-- (ShoveRules, ShoveService); this only keeps the button honest and spam taps off the network.
-- Spec: tests/unit/shared/Shove/ShoveCharge.spec.luau

local Config = require(script.Parent.Parent.Config)

local S = Config.Shove

local ShoveCharge = {}

export type State = { pressedAt: number?, lastSentAt: number? }

function ShoveCharge.new(): State
	return { pressedAt = nil, lastSentAt = nil }
end

-- Starts a hold. A repeated press while already holding keeps the first press time.
function ShoveCharge.press(state: State, now: number)
	if state.pressedAt == nil then
		state.pressedAt = now
	end
end

function ShoveCharge.isCharging(state: State): boolean
	return state.pressedAt ~= nil
end

-- Ends a hold without sending anything (ragdolled, eliminated or the shove turned off mid-charge).
function ShoveCharge.cancel(state: State)
	state.pressedAt = nil
end

-- 1 right after a shove is sent, falling to 0 when the cooldown is over.
function ShoveCharge.cooldownLeft(state: State, now: number): number
	local last = state.lastSentAt
	-- Same comparison as the server's ShoveRules.isOnCooldown, so rounding can't keep the button grey.
	if last == nil or now - last >= S.CooldownSeconds then
		return 0
	end
	return math.clamp(1 - (now - last) / S.CooldownSeconds, 0, 1)
end

-- Ends a hold. Returns the charge to send with Remotes.Shove, or nil when there was no hold or the cooldown
-- isn't over (the server would drop it anyway). A hold that began during the cooldown still fires after it.
function ShoveCharge.release(state: State, now: number): number?
	local pressedAt = state.pressedAt
	state.pressedAt = nil
	if pressedAt == nil or ShoveCharge.cooldownLeft(state, now) > 0 then
		return nil
	end
	state.lastSentAt = now
	return math.min(now - pressedAt, S.MaxCharge)
end

-- How full the charge meter is, 0..1.
function ShoveCharge.fill(state: State, now: number): number
	local pressedAt = state.pressedAt
	if pressedAt == nil then
		return 0
	end
	return math.clamp((now - pressedAt) / S.MaxCharge, 0, 1)
end

-- Whether the shove button shows and takes input. Mirrors the server's checks that a client can see:
-- Playing, in the round and not out, standing, alive. A round that turns the shove off isn't visible to
-- clients yet (HANDOFF Known issues).
function ShoveCharge.canShove(phase: unknown, roundStatus: unknown, ragdolled: boolean, alive: boolean): boolean
	return phase == "Playing" and roundStatus == "Alive" and not ragdolled and alive
end

-- A ShoveFx charge as 0..1, for sizing the effects. Anything that isn't a finite number counts as 0.
function ShoveCharge.strength(charge: unknown): number
	if typeof(charge) ~= "number" or charge ~= charge then
		return 0
	end
	return math.clamp(charge / S.MaxCharge, 0, 1)
end

return ShoveCharge
