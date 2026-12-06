--!strict
-- Pure client-side shove timing (#41): how long the button was held, the cooldown the button shows, when
-- the shove button is usable, and how strong the hit effects and camera shake are. No Roblox services, so it can be unit tested. The server re-checks all of it
-- (ShoveRules, ShoveService); this only keeps the button honest and spam taps off the network.
-- Spec: tests/unit/shared/Shove/ShoveCharge.spec.luau

local Config = require(script.Parent.Parent.Config)

local S = Config.Shove

local ShoveCharge = {}

-- The client waits this much past the server's cooldown before sending again. The server times its 0.6 s
-- from when each request arrives, so a request that arrived late followed by one that arrives fast could
-- look early and be dropped: the player would see a swing that did nothing (review of PR #130).
ShoveCharge.CLIENT_MARGIN = 0.1

-- Effect strength on a phone left on the Automatic graphics level, which most low-end phones are on.
ShoveCharge.TOUCH_EFFECTS = 0.6

ShoveCharge.SHAKE_SECONDS = 0.2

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
	local window = S.CooldownSeconds + ShoveCharge.CLIENT_MARGIN
	if last == nil or now - last >= window then
		return 0
	end
	return math.clamp(1 - (now - last) / window, 0, 1)
end

-- Ends a hold. Returns the charge to send with Remotes.Shove, or nil when there was no hold or the cooldown
-- (with the client margin) isn't over. A hold that began during the cooldown still fires after it.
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

-- How strong the burst and shake are, 0.4..1. `qualityLevel` is UserGameSettings.SavedQualityLevel's value
-- (0 = Automatic, 1..10 = picked by the player); `touch` is whether the player is on touch input.
function ShoveCharge.effectsScale(qualityLevel: unknown, touch: boolean): number
	local level = if typeof(qualityLevel) == "number" and qualityLevel == qualityLevel then qualityLevel else 0
	if level <= 0 then
		return if touch then ShoveCharge.TOUCH_EFFECTS else 1
	end
	return math.clamp(level / 10, 0.4, 1)
end

export type Shake = { amplitude: number, startedAt: number }

-- The shake's strength at `now`, fading linearly to 0 over SHAKE_SECONDS.
function ShoveCharge.shakeAt(shake: Shake?, now: number): number
	if shake == nil then
		return 0
	end
	local t = (now - shake.startedAt) / ShoveCharge.SHAKE_SECONDS
	if t >= 1 or t < 0 then
		return 0
	end
	return shake.amplitude * (1 - t)
end

-- One shake at a time: a new shake takes over only if it is stronger than what is left of the current one,
-- so a weak second hit never cuts a strong shake short.
function ShoveCharge.addShake(current: Shake?, amplitude: number, now: number): Shake
	if current and ShoveCharge.shakeAt(current, now) >= amplitude then
		return current
	end
	return { amplitude = amplitude, startedAt = now }
end

-- A ShoveFx charge as 0..1, for sizing the effects. Anything that isn't a finite number counts as 0.
function ShoveCharge.strength(charge: unknown): number
	if typeof(charge) ~= "number" or charge ~= charge then
		return 0
	end
	return math.clamp(charge / S.MaxCharge, 0, 1)
end

return ShoveCharge
