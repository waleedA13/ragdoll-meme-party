--!strict
-- When the knockout sound plays and which one (#162). Pure, so it can be specced; the client side is
-- KnockoutSoundController. Spec: tests/unit/shared/Audio/KnockoutSound.spec.luau

local KnockoutSound = {}

KnockoutSound.OWN = "Knockout" -- SoundManifest.Defs: yours, 2D at full volume
KnockoutSound.OTHER = "KnockoutOther" -- another player's: 2D, quieter, pop only, throttled

-- Only the change from Alive to Eliminated is a knockout. A late joiner who starts out, the reset to nil at
-- the end of a round and a repeated value are not.
function KnockoutSound.isKnockout(previous: unknown, current: unknown): boolean
	return previous == "Alive" and current == "Eliminated"
end

-- The sound def to play: your own knockout, or the quieter one for everyone else's.
function KnockoutSound.soundFor(isLocalPlayer: boolean): string
	return if isLocalPlayer then KnockoutSound.OWN else KnockoutSound.OTHER
end

return KnockoutSound
