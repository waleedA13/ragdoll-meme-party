-- Adapted from third_party/rmp-kit/code/vfx/src/RmpVFX_Abilities.luau (licensed, see third_party/LICENSES.md)
--!strict
-- One impact burst: a 1-frame flash one frame after contact, directional sparks, chips, a bright
-- surface ring over a dark outline ring and a short light pulse. Client only, about 0.9 s.
-- Recipes for the rounds (pair with CameraShake and HitStop where noted):
--   shove hit (#41, #171):  play(contact, shoverToTarget, { palette = "shove", scale = 0.8..1.3, important = mine }),
--                           where mine is your own shove or a shove on you (never skipped), + ShoveCharge.hitFeel's
--                           HitStop and CameraShake. ShoveController is the wiring.
--   Hot Potato blast (#66): use ExplosionBurst.play(groundUnderPotato), which layers a fireball and embers on this
--   soup splash (#67):      play(surfacePoint, Vector3.yAxis, { palette = "soup", scale = 1.8 })
--   knockout:               play(root.Position, Vector3.yAxis, { palette = "danger", scale = 1.4 })
-- Spec: tests/unit/client/vfx/ImpactBurst.spec.luau

local VfxCore = require(script.Parent.VfxCore)

local ns, cs = VfxCore.ns, VfxCore.cs

local ImpactBurst = {}

local LIFE = 0.9

-- Plays the burst at `position`, facing `normal` (the hit direction or the surface normal; up when
-- nil). Returns true if it played, false if the budget skipped it or the position is bad.
function ImpactBurst.play(position: Vector3, normal: Vector3?, options: VfxCore.Options?): boolean
	if not VfxCore.finite(position) then
		return false
	end
	local opts: VfxCore.Options = options or {}
	local fx = VfxCore.admit("ImpactBurst", position, opts, "shove", LIFE)
	if not fx then
		return false
	end
	local pal, s = fx.pal, fx.scale
	local n = if normal and VfxCore.finite(normal) and normal.Magnitude > 1e-3 then normal.Unit else Vector3.yAxis
	local steps: { (t: number) -> () } = {}

	local hitAtt = VfxCore.newAttachment("Impact", fx.anchor)
	hitAtt.WorldCFrame = VfxCore.aim(position + n * 0.2, n)

	local flash = VfxCore.newEmitter(hitAtt, {
		Lifetime = NumberRange.new(0.05, 0.07), -- 2 frames
		Speed = NumberRange.new(0),
		Size = ns({ { 0, 2.6 * s }, { 1, 3.25 * s } }),
		Transparency = ns({ { 0, 0 }, { 1, 1 } }),
		Rotation = NumberRange.new(0, 360),
		Color = ColorSequence.new(pal.hot),
		LightEmission = 1,
		Brightness = 3,
		ZOffset = 2,
	})
	local sparks = VfxCore.newEmitter(hitAtt, {
		EmissionDirection = Enum.NormalId.Front,
		SpreadAngle = Vector2.new(65, 65),
		Speed = NumberRange.new(22 * s, 40 * s),
		Drag = 6,
		Lifetime = NumberRange.new(0.16, 0.3),
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Size = ns({ { 0, 0.22 * s }, { 1, 0 } }),
		Squash = ns({ { 0, 1.2 }, { 1, 0.6 } }),
		Transparency = ns({ { 0, 0 }, { 0.7, 0.2 }, { 1, 1 } }),
		Color = cs({ { 0, pal.hot }, { 0.4, pal.spark }, { 1, pal.main } }),
		LightEmission = 1,
		Brightness = 2,
		ZOffset = 1,
	})
	VfxCore.burst(fx, sparks, 16)
	if fx.deco then
		local chips = VfxCore.newEmitter(hitAtt, {
			EmissionDirection = Enum.NormalId.Front,
			SpreadAngle = Vector2.new(55, 55),
			Speed = NumberRange.new(10 * s, 20 * s),
			Drag = 2.5,
			Acceleration = Vector3.new(0, -40, 0),
			Lifetime = NumberRange.new(0.35, 0.55),
			Size = ns({ { 0, 0.18 * s }, { 1, 0.05 * s } }),
			Transparency = ns({ { 0, 0 }, { 0.8, 0 }, { 1, 1 } }),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-360, 360),
			Color = ColorSequence.new(pal.debris),
			LightEmission = pal.debrisLight or 0,
		})
		VfxCore.burst(fx, chips, 8)
	end

	-- flash one frame after contact
	local flashed = false
	table.insert(steps, function(t: number)
		if not flashed and t >= 0.016 then
			flashed = true
			VfxCore.burst(fx, flash, 1)
		end
	end)

	-- surface rings: bright fast ring, then a dark slower outline ring (decoration)
	local surf = VfxCore.surfaceFrame(position + n * 0.05, n, Vector3.zAxis)
	local ringAnchor = VfxCore.newPart("RingAnchor", surf, fx.root)
	local r1 =
		VfxCore.newDisc(fx.root, ringAnchor, CFrame.identity, 0.4 * s, 0.35 * s, pal.hot:Lerp(pal.main, 0.35), 0.1)
	table.insert(steps, VfxCore.ringStep(r1, 0, 0.3, 0.4 * s, 3.6 * s, 0.35 * s, 0.08 * s, 0.1))
	if fx.deco then
		local r2 = VfxCore.newDisc(fx.root, ringAnchor, CFrame.new(0, -0.01, 0), 0.6 * s, 0.4 * s, pal.dark, 0.35)
		table.insert(steps, VfxCore.ringStep(r2, 0.03, 0.42, 0.6 * s, 4.4 * s, 0.4 * s, 0.1 * s, 0.35))
	end

	-- one short light pulse, no shadows
	local light = VfxCore.newLight(hitAtt, pal.glow, 3, 9 * s)
	table.insert(steps, function(t: number)
		light.Brightness = 3 * (1 - VfxCore.easeOut(t / 0.2, 2))
		light.Enabled = t < 0.2
	end)

	fx.step = function(t: number, _dt: number): boolean?
		for _, f in steps do
			f(t)
		end
		return nil
	end
	VfxCore.start(fx)
	return true
end

return ImpactBurst
