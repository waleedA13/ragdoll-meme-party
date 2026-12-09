--!strict
-- Pure client-side shove timing (#41): how long the button was held, the cooldown the button shows, when
-- the shove button is usable, and how hard and where the hit lands for the VFX kit (src/client/vfx). No Roblox
-- services, so it can be unit tested. The server re-checks all of it
-- (ShoveRules, ShoveService); this only keeps the button honest and spam taps off the network.
-- Spec: tests/unit/shared/Shove/ShoveCharge.spec.luau

local Config = require(script.Parent.Parent.Config)

local S = Config.Shove

local ShoveCharge = {}

-- The client waits this much past the server's cooldown before sending again. The server times its 0.6 s
-- from when each request arrives, so a request that arrived late followed by one that arrives fast could
-- look early and be dropped: the player would see a swing that did nothing (review of PR #130).
ShoveCharge.CLIENT_MARGIN = 0.1

-- How far in from the target's centre, toward the shover, the hit burst plays (about the torso's front).
ShoveCharge.CONTACT_INSET = 1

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

export type HitFeel = { shake: number, shakeSeconds: number, hitStop: number, burstScale: number, motion: boolean }

-- How a hit of `strength` 0..1 feels: the camera shake (CameraShake intensity and seconds), the hit-stop
-- (seconds), the ImpactBurst scale, and whether the shake and hit-stop play at all (`motion`).
-- The kit's shake is trauma squared, so its 0.12 shove recipe peaked at 0.02 degrees in Studio: invisible,
-- and 0.5 only 0.15 degrees on a single hit in play. 0.65 (tap, about 0.3 degrees in the calibration sweep,
-- #41's tap) to 1 (full charge, peaked at 0.9 degrees in calibration, 0.56 on a single hit in play).
-- The hit-stop is the kit's 0.06 s, up to 0.08 s at full charge.
-- The burst grows with the charge like #41's did: 0.8 (tap) to 1.3 (full). ImpactBurst's scale sizes the
-- flash, sparks, rings and light only; how many particles play on a phone is VfxCore's call (Config.Vfx).
-- `reducedMotion` is GuiService.ReducedMotionEnabled: when true, no shake and no hit-stop (the flash, burst
-- and word still play: they are not motion, and they carry the hit with the sound off).
function ShoveCharge.hitFeel(strength: number, reducedMotion: boolean?): HitFeel
	local s = if strength == strength then math.clamp(strength, 0, 1) else 0
	return {
		shake = 0.65 + 0.35 * s,
		shakeSeconds = 0.2 + 0.1 * s,
		hitStop = 0.06 + 0.02 * s,
		burstScale = 0.8 + 0.5 * s,
		motion = reducedMotion ~= true,
	}
end

-- Whether this client freezes a character's animation for the hit-stop. Never your own character: the
-- owner's AnimationTrack speed changes replicate, so onlookers would get its freeze on top of their own, at
-- another time (review of PR #173). Others' characters only within the VFX cull distance (studs from the
-- camera; nil when there is no camera), like the burst.
function ShoveCharge.hitStops(isOwnCharacter: boolean, distance: number?): boolean
	if isOwnCharacter then
		return false
	end
	if distance == nil then
		return true
	end
	return distance == distance and distance <= Config.Vfx.CullDistance
end

local function finite(v: Vector3): boolean
	return v.X == v.X and v.Y == v.Y and v.Z == v.Z and v.Magnitude < math.huge
end

-- Where the hit burst plays and which way it faces: on the side of the target facing the shover, aimed level
-- along the push. Without a usable shover position (left, no root, standing right on top) it is the target's
-- centre with no direction, and ImpactBurst faces up.
function ShoveCharge.hitPoint(shoverPosition: Vector3?, targetPosition: Vector3): (Vector3, Vector3?)
	if shoverPosition == nil or not finite(shoverPosition) then
		return targetPosition, nil
	end
	local flat = Vector3.new(targetPosition.X - shoverPosition.X, 0, targetPosition.Z - shoverPosition.Z)
	if flat.Magnitude < 1e-3 then
		return targetPosition, nil
	end
	local direction = flat.Unit
	return targetPosition - direction * ShoveCharge.CONTACT_INSET, direction
end

-- A ShoveFx charge as 0..1, for sizing the effects. Anything that isn't a finite number counts as 0.
function ShoveCharge.strength(charge: unknown): number
	if typeof(charge) ~= "number" or charge ~= charge then
		return 0
	end
	return math.clamp(charge / S.MaxCharge, 0, 1)
end

return ShoveCharge
