--!strict
-- How the shove's sounds play (#169): a bigger shove sounds louder and heavier, your own plays 2D, and other
-- players' play where the shove happened, quieter, under their own defs. Pure, so it can be specced;
-- ShoveController plays them with Sfx.play.
-- Spec: tests/unit/shared/Audio/ShoveSound.spec.luau (and the real kit: tests/unit/client/sfx/ShoveSfx.spec.luau)

local ShoveSound = {}

ShoveSound.HIT = "ShoveHit"
ShoveSound.WHIFF = "ShoveWhiff"
-- Other players' shoves, times your own volume. Below the kit's shared 0.7 so a stranger's full charge near
-- your camera (melee rolloff barely fades inside 8 studs) still stays under your own tap, jitter included.
ShoveSound.ONLOOKER_VOLUME = 0.5

-- Same fields as Sfx.PlayOptions, which is client only. Strict mode needs every field listed to pass it on.
export type Options = { volume: number, pitch: number, priority: number?, onBeat: boolean? }

-- The def to play: your own shove (you shoved or were hit) under `sound`, other players' under its Onlooker
-- def, which has its own lower priority and its own instance cap (SoundManifest).
function ShoveSound.nameFor(sound: string, mine: boolean): string
	return if mine then sound else `{sound}Onlooker`
end

-- Where to play it: your own plays 2D (nil), because the listener is the camera, 15 to 25 studs behind you.
-- Another player's plays at `position`, and is skipped when there is none (never 2D, which would read as yours).
function ShoveSound.at(mine: boolean, position: Vector3?): (boolean, Vector3?)
	if mine then
		return true, nil
	end
	return position ~= nil, position
end

-- `strength` 0..1 (ShoveCharge.strength). `mine`: the local player shoved or was hit.
-- Not capped at 1: the kit's +-8 % volume jitter can take a full charge to 1.08 (+0.7 dB), a valid Volume.
function ShoveSound.options(strength: number, mine: boolean): Options
	local s = math.clamp(strength, 0, 1)
	local volume = 0.6 + 0.4 * s
	return {
		volume = if mine then volume else volume * ShoveSound.ONLOOKER_VOLUME,
		pitch = 1.15 - 0.3 * s, -- a bigger shove sounds heavier
	}
end

return ShoveSound
