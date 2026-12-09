--!strict
-- How the shove's sounds play (#169): a bigger shove sounds louder and heavier, and other players' shoves are
-- quieter than yours and play under their own names. Pure, so it can be specced; ShoveController plays them
-- with Sfx.play.
-- Spec: tests/unit/shared/Audio/ShoveSound.spec.luau

local SoundManifest = require(script.Parent.SoundManifest)

local ShoveSound = {}

ShoveSound.HIT = "ShoveHit"
ShoveSound.WHIFF = "ShoveWhiff"

-- Same fields as Sfx.PlayOptions (client only, so not required from here).
export type Options = { volume: number, pitch: number, priority: number?, onBeat: boolean? }

-- The def to play: your own shove (you shoved or were hit) under `sound`, other players' under its Onlooker
-- def, which has a lower priority and its own cooldown and instance cap (SoundManifest).
function ShoveSound.nameFor(sound: string, mine: boolean): string
	return if mine then sound else `{sound}Onlooker`
end

-- `strength` 0..1 (ShoveCharge.strength). `mine`: the local player shoved or was hit.
function ShoveSound.options(strength: number, mine: boolean): Options
	local s = math.clamp(strength, 0, 1)
	local volume = 0.6 + 0.4 * s
	return {
		volume = if mine then volume else volume * SoundManifest.Settings.onlookerVolume,
		pitch = 1.15 - 0.3 * s, -- a bigger shove sounds heavier
	}
end

return ShoveSound
