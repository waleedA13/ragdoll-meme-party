--!strict
-- Soup splash (#67): the ImpactBurst soup recipe (flash, sparks, chips, two surface rings, light) plus a
-- soup plume that shoots up and collapses and a handful of heavy droplet blobs that fall back. Client only,
-- through VfxCore, so its particles count against the Config.Vfx budget. Numbers in SoupFxConfig.Splash.
-- Spec: tests/unit/client/vfx/SoupSplash.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ImpactBurst = require(script.Parent.ImpactBurst)
local SoupFxConfig = require(ReplicatedStorage.Shared.Soup.SoupFxConfig)
local VfxCore = require(script.Parent.VfxCore)

local ns = VfxCore.ns

local SoupSplash = {}

-- Plays the splash on the surface at `position`. `own` is the local player's splash: bigger and never
-- skipped by the budget. Returns true if the plume played.
function SoupSplash.play(position: Vector3, own: boolean): boolean
	local cfg = SoupFxConfig.Splash
	local scale = if own then cfg.Scale else cfg.OtherScale
	ImpactBurst.play(position, Vector3.yAxis, { palette = "soup", scale = scale, important = own })
	if not VfxCore.finite(position) then
		return false
	end
	local life = cfg.PlumeSeconds + 0.7
	local fx = VfxCore.admit("SoupSplash", position, { palette = "soup", scale = scale, important = own }, "soup", life)
	if not fx then
		return false
	end
	local pal, s = fx.pal, fx.scale

	-- Plume: a foam column (Cylinder, axis stood up) that grows fast and sinks back with a squash. Cream, not
	-- broth: a broth column on the broth surface disappears.
	local plume = VfxCore.neonPart("Plume", Enum.PartType.Cylinder, pal.hot, CFrame.new(position), fx.root)
	plume.Material = Enum.Material.SmoothPlastic
	plume.Transparency = 0.1
	local height = cfg.PlumeHeight * s / 1.8
	local width = 2.2 * s

	local blobs = VfxCore.newEmitter(fx.anchor, {
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(35, 35),
		Speed = NumberRange.new(18 * s, 30 * s),
		Acceleration = Vector3.new(0, -90, 0),
		Lifetime = NumberRange.new(0.5, 0.8),
		Size = ns({ { 0, 0.7 * s }, { 1, 0.35 * s } }),
		Transparency = ns({ { 0, 0 }, { 0.85, 0 }, { 1, 1 } }),
		Color = ColorSequence.new(pal.hot, pal.main),
		LightEmission = 0.2,
	})
	VfxCore.burst(fx, blobs, cfg.Droplets)

	fx.step = function(t: number): boolean?
		local u = math.clamp(t / cfg.PlumeSeconds, 0, 1)
		-- up fast (ease out) for the first 40 %, then down while it widens and fades
		local rise = if u < 0.4 then VfxCore.easeOut(u / 0.4, 3) else 1 - VfxCore.easeIn((u - 0.4) / 0.6, 2)
		local h = math.max(0.05, height * rise)
		local w = width * (1 + 0.6 * math.max(0, u - 0.4))
		plume.Size = Vector3.new(h, w, w)
		plume.CFrame = VfxCore.vertical(CFrame.new(position + Vector3.new(0, h / 2, 0)))
		plume.Transparency = if u >= 1 then 1 else 0.1 + 0.6 * math.max(0, u - 0.6) / 0.4
		return nil
	end
	VfxCore.start(fx)
	return true
end

return SoupSplash
