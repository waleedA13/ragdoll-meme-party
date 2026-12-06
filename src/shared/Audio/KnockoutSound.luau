--!strict
-- When the knockout sound plays (#162) and how loud. Pure, so it can be specced; the client side is
-- KnockoutSoundController. Spec: tests/unit/shared/Audio/KnockoutSound.spec.luau

local SoundManifest = require(script.Parent.SoundManifest)

local KnockoutSound = {}

-- Only the change from Alive to Eliminated is a knockout. A late joiner who starts out, the reset to nil at
-- the end of a round and a repeated value are not.
function KnockoutSound.isKnockout(previous: unknown, current: unknown): boolean
	return previous == "Alive" and current == "Eliminated"
end

-- Your own knockout at full volume, everyone else's quieter.
function KnockoutSound.volumeFor(isLocalPlayer: boolean): number
	return if isLocalPlayer then 1 else SoundManifest.Settings.onlookerVolume
end

return KnockoutSound
