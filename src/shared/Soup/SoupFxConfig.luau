--!strict
-- Tuning for the Rising Soup client (#67): the soup surface, the rise warning, the splash and the souped
-- screen. Client only; the server's numbers (rise step and timing) stay in Config.RisingSoup.
-- Particle caps follow the vault's VFX Budget for Mobile: bursts through VfxCore (counted against
-- Config.Vfx), and the one ambient stream (steam) capped here by rate x lifetime.

local rgb = Color3.fromRGB

local SoupFxConfig = {
	Surface = {
		Broth = rgb(225, 115, 40), -- the arena's soup colour: red-orange broth, away from the points yellow
		Danger = rgb(255, 85, 50), -- knockout red-orange (Signature Colour Language), the surface at the last beat
		DangerGlow = rgb(255, 60, 30), -- the Neon skin's danger colour: deeper, so bloom keeps it red
		Fat = rgb(255, 214, 120), -- the floating fat discs that make the surface read as broth
		FatDiscs = 10,
		GlowTransparency = 0.85, -- the surface skin at rest (Neon: lower washes the broth out to lemon yellow); the warning pulses it toward 0.15
		SloshAmplitude = 0.6, -- studs the surface overshoots when a rise lands
		SloshSeconds = 0.9,
		SloshHz = 2.2,
	},

	Warning = {
		Seconds = 3, -- the warning starts this long before each rise
		PulseHz = 2, -- surface pulses per second at the start of the window ...
		PulseHzEnd = 5, -- ... and at the rise
		BubblesPerBeat = 6, -- bubbles per vent on each second of the countdown (scaled by VfxCore quality)
		BubbleMaxLive = 36, -- all vents together (bubbles live 0.5 s at most, so one beat's worth)
		IconBounce = 1.35, -- the warning icon's scale on each beat, eased back to 1 with Back overshoot
	},

	Steam = {
		Vents = 5, -- steam and bubbles come from this many points on the surface near the local player
		VentSpread = 14, -- studs from the player the vents sit at most
		Rate = 1, -- particles per second per vent on PC
		TouchRate = 0.6, -- per vent on phones and tablets
		LifetimeMin = 1.8,
		LifetimeMax = 2.6,
		MaxLive = 16, -- Vents x Rate x LifetimeMax must stay under these (spec-checked)
		TouchMaxLive = 8,
	},

	Splash = {
		Scale = 1.8, -- your own splash (ImpactBurst soup recipe)
		OtherScale = 1.3, -- someone else's
		Droplets = 12, -- blobs thrown up by the plume, before VfxCore quality scaling
		PlumeHeight = 9, -- studs the soup column shoots up
		PlumeSeconds = 0.45,
		Shake = 0.8, -- CameraShake intensity for your own splash (0.5 to 1 reads, vault I-171)
		ShakeSeconds = 0.45,
		FlashSeconds = 0.18, -- the white screen flash
		FovPunch = 8, -- degrees the camera punches in on your own splash, the hit-stop stand-in
		FovSeconds = 0.25,
		OtherHitStop = 0.08, -- freeze on someone else's character only (your own replicates, vault I-171)
		OtherCheckSeconds = 0.1, -- how often other players are checked against the surface (not every frame)
		GuessSeconds = 1.5, -- a souped guess the server hasn't confirmed by now (still Alive) is dropped
		CameraLift = 6, -- the held camera stays at least this far above the surface, looking at the splash
	},

	Screen = {
		DelaySeconds = 0.18, -- the plume's peak (40 % of PlumeSeconds): splash first, then the word
		InSeconds = 0.35, -- pop in with Back overshoot
		HoldSeconds = 1.1, -- solo; in a round the server eliminates about 1 s after the check, so ~0.5 s
		OutSeconds = 0.2, -- exits are faster than entrances
	},

	Mascot = {
		Hop = 1.6, -- studs the mascot bobs on each warning beat
		HopSeconds = 0.3,
	},
}

export type SurfaceConfig = typeof(SoupFxConfig.Surface)
export type ScreenConfig = typeof(SoupFxConfig.Screen)

return table.freeze(SoupFxConfig)
