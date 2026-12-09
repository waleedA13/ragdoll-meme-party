--!strict
-- Tuning for the Rising Soup client (#67): the soup surface, the rise warning, the splash and the souped
-- screen. Client only; the server's numbers (rise step and timing) stay in Config.RisingSoup.
-- Particle caps follow the vault's VFX Budget for Mobile: bursts through VfxCore (counted against
-- Config.Vfx), and the one ambient stream (steam) capped here by rate x lifetime.

local rgb = Color3.fromRGB

local SoupFxConfig = {
	Surface = {
		Broth = rgb(236, 165, 60), -- the arena's soup colour (VfxCore soup palette)
		Danger = rgb(255, 85, 50), -- knockout red-orange (Signature Colour Language)
		GlowTransparency = 0.85, -- the surface skin at rest (Neon: lower washes the broth out to lemon yellow); the warning pulses it toward 0.15
		SloshAmplitude = 0.6, -- studs the surface overshoots when a rise lands
		SloshSeconds = 0.9,
		SloshHz = 2.2,
	},

	Warning = {
		Seconds = 3, -- the warning starts this long before each rise
		PulseHz = 2, -- surface pulses per second at the start of the window ...
		PulseHzEnd = 5, -- ... and at the rise
		BubblesPerBeat = 3, -- surface bubbles emitted on each second of the countdown (per phone quality)
		IconBounce = 1.35, -- the warning icon's scale on each beat, eased back to 1 with Back overshoot
	},

	Steam = {
		Rate = 6, -- particles per second on PC
		TouchRate = 3, -- phones and tablets
		LifetimeMin = 1.8,
		LifetimeMax = 2.6,
		MaxLive = 16, -- Rate x LifetimeMax must stay under these (spec-checked)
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
	},

	Screen = {
		InSeconds = 0.35, -- pop in with Back overshoot
		HoldSeconds = 1.1,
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
