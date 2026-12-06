-- Adapted from third_party/rmp-kit/code/vfx/src/RmpVFX_Abilities.luau (licensed, see third_party/LICENSES.md)
--!strict
-- The Hot Potato blast (#66): an ImpactBurst on the ground, plus a fireball that swells fast and fades
-- (hot core inside a red-orange shell) and a fountain of embers that arc up and fall. Two strong layers
-- on top of the impact rather than many small ones (lihfolk-vfx: grandeur without clutter). About 1.2 s.
-- Pair with CameraShake.shake(0.35, 0.3, { position = position }).
-- Spec: tests/unit/client/vfx/ExplosionBurst.spec.luau

local VfxCore = require(script.Parent.VfxCore)
local ImpactBurst = require(script.Parent.ImpactBurst)

local ns, cs, lerp = VfxCore.ns, VfxCore.cs, VfxCore.lerp
local easeIn, easeOut = VfxCore.easeIn, VfxCore.easeOut

local ExplosionBurst = {}

local LIFE = 1.2
local GROW = 0.18 -- seconds for the fireball to reach full size
local FADE = 0.4 -- seconds until it is gone

-- Plays the blast at `position` (the ground under the potato). Default palette "danger", default scale
-- 2.5. Returns true if it played, false if the budget skipped it or the position is bad.
function ExplosionBurst.play(position: Vector3, options: VfxCore.Options?): boolean
	if not VfxCore.finite(position) then
		return false
	end
	local opts: VfxCore.Options = table.clone(options or {})
	opts.palette = opts.palette or "danger"
	opts.scale = opts.scale or 2.5
	if not ImpactBurst.play(position, Vector3.yAxis, opts) then
		return false
	end
	local fx = VfxCore.admit("ExplosionBurst", position, opts, "danger", LIFE)
	if not fx then
		return true -- the impact layer still played
	end
	local pal, s = fx.pal, fx.scale
	local centre = position + Vector3.new(0, 0.6 * s, 0)

	-- 1. fireball: red-orange shell around a white-hot core, swells then fades
	local shell = VfxCore.neonPart("Fireball", Enum.PartType.Ball, pal.main, CFrame.new(centre), fx.root)
	local core = VfxCore.neonPart("FireballCore", Enum.PartType.Ball, pal.hot, CFrame.new(centre), fx.root)
	local function size(t: number)
		local grow = easeOut(t / GROW, 3)
		local fade = easeIn(t / FADE, 1.6)
		shell.Size = Vector3.one * lerp(0.4 * s, 3.2 * s, grow)
		core.Size = Vector3.one * lerp(0.3 * s, 1.6 * s, grow) * (1 - fade)
		shell.Transparency = if t >= FADE then 1 else lerp(0.15, 1, fade)
		core.Transparency = if t >= FADE * 0.7 then 1 else lerp(0, 1, easeIn(t / (FADE * 0.7), 1.2))
	end
	size(0)

	-- 2. embers: a fountain that arcs up and falls, hot to body colour
	local att = VfxCore.newAttachment("Embers", fx.anchor)
	att.WorldCFrame = VfxCore.aim(centre, Vector3.yAxis)
	local embers = VfxCore.newEmitter(att, {
		EmissionDirection = Enum.NormalId.Front,
		SpreadAngle = Vector2.new(50, 50),
		Speed = NumberRange.new(10 * s, 18 * s),
		Acceleration = Vector3.new(0, -50, 0),
		Drag = 1.5,
		Lifetime = NumberRange.new(0.6, 1),
		Size = ns({ { 0, 0.3 * s }, { 1, 0.05 * s } }),
		Transparency = ns({ { 0, 0 }, { 0.8, 0.2 }, { 1, 1 } }),
		Color = cs({ { 0, pal.hot }, { 0.35, pal.spark }, { 1, pal.main } }),
		LightEmission = 1,
		ZOffset = 1,
	})
	VfxCore.burst(fx, embers, 20)

	fx.step = function(t: number, _dt: number): boolean?
		size(t)
		return nil
	end
	VfxCore.start(fx)
	return true
end

return ExplosionBurst
