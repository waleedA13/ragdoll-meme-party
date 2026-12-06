-- Adapted from third_party/rmp-kit/code/vfx/src/RmpVFX_Abilities.luau (licensed, see third_party/LICENSES.md)
--!strict
-- The win moment (kit LevelUp): two escalating foot rings, a scan ring rising round the body, a light
-- pillar above the head, a sparkle fountain, confetti and rising motes, one light above. HUD yellow by
-- default. The character stays clean: rings and pillar sit at the feet and above the head. About 2.4 s.
-- Spec: tests/unit/client/vfx/WinBurst.spec.luau

local Players = game:GetService("Players")

local VfxCore = require(script.Parent.VfxCore)

local ns, cs, lerp = VfxCore.ns, VfxCore.cs, VfxCore.lerp
local easeIn, easeOut = VfxCore.easeIn, VfxCore.easeOut

local WinBurst = {}

local LIFE = 2.4 -- the last mote pulse (1.08 s) lives 1.3 s; ending sooner pops them out
local HEAD = 2.2 -- studs above the root centre to the top of the head (R15 and R6)

-- Plays on `character`. The local player's own win is always important. Returns true if it played.
function WinBurst.play(character: Model, options: VfxCore.Options?): boolean
	local opts: VfxCore.Options = options or {}
	if opts.important == nil and Players.LocalPlayer and character == Players.LocalPlayer.Character then
		opts = table.clone(opts)
		opts.important = true
	end
	local root = VfxCore.rootOf(character)
	if not root then
		return false
	end
	local fx = VfxCore.admit("WinBurst", root.Position, opts, "win", LIFE)
	if not fx then
		return false
	end
	local pal, s = fx.pal, fx.scale
	local feet = VfxCore.feetOffset(character, root)
	local made: { Instance } = {}
	table.insert(fx.cleanup, function()
		for _, inst in made do
			inst:Destroy()
		end
	end)
	local function att(name: string, cf: CFrame): Attachment
		local a = VfxCore.newAttachment(name, root, cf)
		table.insert(made, a)
		return a
	end
	local feetAtt = att("WinFeet", CFrame.new(0, feet + 0.2, 0))
	local headAtt = att("WinHead", CFrame.new(0, HEAD, 0))
	local steps: { (t: number) -> () } = {}
	local base = CFrame.new(0, feet + 0.06, 0)

	-- 1. two foot rings: a slower body ring, then a bigger, faster, thinner hot ring
	local r1 = VfxCore.newDisc(fx.root, root, base * CFrame.new(0, 0.01, 0), 1 * s, 0.6 * s, pal.main, 0.15)
	table.insert(steps, VfxCore.ringStep(r1, 0, 0.6, 1 * s, 7 * s, 0.6 * s, 0.12 * s, 0.15))
	local r2 = VfxCore.newDisc(fx.root, root, base * CFrame.new(0, 0.02, 0), 1 * s, 0.25 * s, pal.hot, 0)
	r2.Visible = false
	table.insert(steps, VfxCore.ringStep(r2, 0.12, 0.45, 1 * s, 10 * s, 0.25 * s, 0.05 * s, 0))

	-- 2. scan ring: rises from the feet to above the head and widens (a rim, no wash over the body)
	local scan = VfxCore.newDisc(fx.root, root, base, 2 * s, 0.18 * s, pal.hot:Lerp(pal.main, 0.3), 0.1)
	table.insert(steps, function(t: number)
		local u = t / 0.55
		scan.Visible = u <= 1
		local y = lerp(feet + 0.1, HEAD + 1.2, easeOut(u, 2))
		scan.CFrame = CFrame.new(0, y, 0) * VfxCore.FLAT
		VfxCore.setDisc(scan, lerp(2, 2.8, u) * s, 0.18 * s)
		scan.Transparency = lerp(0.1, 1, easeIn(u, 2))
	end)

	-- 3. light pillar above the head (reads from far away, leaves the character clear)
	local pillar = VfxCore.neonPart("Pillar", Enum.PartType.Cylinder, pal.main, CFrame.new(), fx.root)
	local pillarCore = VfxCore.neonPart("PillarCore", Enum.PartType.Cylinder, pal.hot, CFrame.new(), fx.root)
	table.insert(steps, function(t: number)
		local hp = root.Position + Vector3.new(0, HEAD + 1, 0)
		local grow = easeOut(t / 0.25, 3)
		local thin = 1 - easeIn((t - 0.15) / 0.85, 1.4)
		local h = math.max(0.1, 15 * s * grow)
		pillar.CFrame = VfxCore.vertical(CFrame.new(hp + Vector3.new(0, h * 0.5, 0)))
		pillarCore.CFrame = pillar.CFrame
		pillar.Size = Vector3.new(h, math.max(0.05, 1.5 * s * thin), math.max(0.05, 1.5 * s * thin))
		pillarCore.Size = Vector3.new(h, math.max(0.05, 0.45 * s * thin), math.max(0.05, 0.45 * s * thin))
		pillar.Transparency = if thin <= 0 then 1 else lerp(0.45, 0.85, 1 - thin)
		pillarCore.Transparency = if thin <= 0 then 1 else lerp(0, 0.5, 1 - thin)
	end)

	-- 4. sparkles fountain up and fall; confetti tumbles (decoration); motes rise round the body
	local sparkles = VfxCore.newEmitter(headAtt, {
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(28, 28),
		Speed = NumberRange.new(22 * s, 36 * s),
		Acceleration = Vector3.new(0, -32, 0),
		Drag = 1.4,
		Lifetime = NumberRange.new(1.1, 1.6),
		Size = ns({ { 0, 0.5 * s }, { 0.5, 0.35 * s }, { 1, 0 } }),
		Transparency = ns({ { 0, 0 }, { 0.75, 0.1 }, { 1, 1 } }),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-180, 180),
		Color = cs({ { 0, pal.hot }, { 1, pal.spark } }),
		LightEmission = 1,
	})
	local confetti = if fx.deco
		then VfxCore.newEmitter(headAtt, {
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(40, 40),
			Speed = NumberRange.new(18 * s, 28 * s),
			Acceleration = Vector3.new(0, -26, 0),
			Drag = 2,
			Lifetime = NumberRange.new(1.2, 1.7),
			Size = ns({ { 0, 0.22 * s }, { 1, 0.16 * s } }),
			Transparency = ns({ { 0, 0 }, { 0.85, 0 }, { 1, 1 } }),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-500, 500),
			Color = cs({ { 0, pal.main }, { 0.5, pal.spark }, { 1, pal.main:Lerp(pal.dark, 0.4) } }),
			LightEmission = 0.3,
		})
		else nil
	local motes = VfxCore.newEmitter(feetAtt, {
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(55, 55),
		Speed = NumberRange.new(3 * s, 6 * s),
		Acceleration = Vector3.new(0, 2, 0),
		Drag = 1,
		Lifetime = NumberRange.new(0.9, 1.3),
		Size = ns({ { 0, 0 }, { 0.2, 0.3 * s }, { 1, 0 } }),
		Transparency = ns({ { 0, 0.1 }, { 1, 1 } }),
		Color = cs({ { 0, pal.main }, { 1, pal.hot } }),
		LightEmission = 1,
		LockedToPart = true,
	})
	local fired = false
	local motePulses = 0
	table.insert(steps, function(t: number)
		if not fired and t >= 0.08 then
			fired = true
			VfxCore.burst(fx, sparkles, 30)
			VfxCore.burst(fx, confetti, 16)
		end
		while motePulses < 10 and t >= motePulses * 0.12 do
			motePulses += 1
			VfxCore.burst(fx, motes, 3)
		end
	end)

	-- 5. one light above the head
	local light = VfxCore.newLight(att("WinLight", CFrame.new(0, HEAD + 3, 0)), pal.glow, 0, 16 * s)
	table.insert(steps, function(t: number)
		light.Brightness = 2.5 * easeOut(t / 0.08, 2) * (1 - easeOut((t - 0.1) / 0.8, 2))
	end)

	fx.step = function(t: number, _dt: number): boolean?
		if not root.Parent then
			return true
		end
		for _, f in steps do
			f(t)
		end
		return nil
	end
	VfxCore.start(fx)
	return true
end

return WinBurst
