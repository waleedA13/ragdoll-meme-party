-- Adapted from third_party/rmp-kit/code/vfx/src/RmpVFX_Abilities.luau (licensed, see third_party/LICENSES.md)
--!strict
-- Shared runtime for every effect in src/client/vfx (#161): palettes, budget checks, one Heartbeat
-- loop for all live effects, and the part, emitter and ring helpers the effects build from.
-- Client only. Each effect is a Model in Workspace.Vfx, destroyed at the end of its life (Debris as a
-- safety net), and a step that errors cleans its effect up. Bursts use ParticleEmitter:Emit(); nothing
-- stays enabled. Every part is Anchored with CanCollide, CanQuery, CanTouch and CastShadow off.
-- Spec: tests/unit/client/vfx/VfxCore.spec.luau

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local VfxCore = {}

VfxCore.FolderName = "Vfx"

-- shortcut: read once at load, and a tablet with a keyboard gets PC quality; switch to
-- UserInputService.PreferredInput if players report it.
local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

-- Player-facing settings (a settings menu can change these at runtime; Config stays frozen).
VfxCore.Settings = {
	quality = if touch then Config.Vfx.TouchQuality else Config.Vfx.Quality,
	maxLiveParticles = if touch then Config.Vfx.TouchMaxLiveParticles else Config.Vfx.MaxLiveParticles,
	reducedMotion = false, -- CameraShake and HitStop do nothing
	shakeScale = 1, -- 0..1 for CameraShake
}

-------------------------------------------------------------------------------
-- Palettes: one per signature colour (vault: Signature Colour Language)
-------------------------------------------------------------------------------
export type Palette = {
	main: Color3, -- body
	hot: Color3, -- white-hot core and rims
	dark: Color3, -- saturated ink (outlines), never grey
	glow: Color3, -- soft glow, lights
	spark: Color3, -- accent sparks
	debris: Color3, -- flecks
	debrisLight: number?,
}

local rgb = Color3.fromRGB
VfxCore.Palettes = {
	-- shove: white flash with a short arc, works on any theme
	shove = {
		main = rgb(255, 255, 255),
		hot = rgb(255, 255, 255),
		dark = rgb(20, 20, 30),
		glow = rgb(235, 240, 255),
		spark = rgb(210, 225, 255),
		debris = rgb(20, 20, 30),
	},
	-- danger: knockout and explosions, hot red-orange (same as SpectateController's DANGER)
	danger = {
		main = rgb(255, 85, 50),
		hot = rgb(255, 240, 210),
		dark = rgb(60, 10, 5),
		glow = rgb(255, 120, 60),
		spark = rgb(255, 190, 110),
		debris = rgb(40, 10, 6),
	},
	-- soup: the Rising Soup surface colour, for splashes
	soup = {
		main = rgb(225, 115, 40), -- the broth (SoupFxConfig.Surface.Broth)
		hot = rgb(255, 245, 215),
		dark = rgb(90, 35, 10),
		glow = rgb(255, 150, 70),
		spark = rgb(255, 220, 150),
		debris = rgb(150, 70, 25),
		debrisLight = 0.3,
	},
	-- win: HUD yellow (the round timer's colour)
	win = {
		main = rgb(255, 220, 90),
		hot = rgb(255, 255, 240),
		dark = rgb(70, 48, 18),
		glow = rgb(255, 228, 150),
		spark = rgb(255, 246, 205),
		debris = rgb(255, 240, 205),
		debrisLight = 0.4,
	},
	-- splash: pool water for a player landing in it (#139); aqua, kept off the shove's white and the win yellow
	splash = {
		main = rgb(110, 215, 240),
		hot = rgb(210, 245, 255),
		dark = rgb(15, 70, 110),
		glow = rgb(140, 225, 250),
		spark = rgb(170, 235, 255),
		debris = rgb(60, 160, 210),
		debrisLight = 0.3,
	},
} :: { [string]: Palette }

function VfxCore.palette(name: string?, default: string): Palette
	return (name and VfxCore.Palettes[name]) or VfxCore.Palettes[default]
end

-------------------------------------------------------------------------------
-- Small helpers
-------------------------------------------------------------------------------
function VfxCore.finite(v: Vector3): boolean
	for _, x in { v.X, v.Y, v.Z } do
		if x ~= x or math.abs(x) == math.huge then
			return false
		end
	end
	return true
end

function VfxCore.easeOut(x: number, p: number): number
	return 1 - (1 - math.clamp(x, 0, 1)) ^ p
end

function VfxCore.easeIn(x: number, p: number): number
	return math.clamp(x, 0, 1) ^ p
end

function VfxCore.lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

function VfxCore.ns(points: { { number } }): NumberSequence
	local kps: { NumberSequenceKeypoint } = {}
	for _, p in points do
		table.insert(kps, NumberSequenceKeypoint.new(p[1], p[2], p[3] or 0))
	end
	return NumberSequence.new(kps)
end

function VfxCore.cs(points: { { any } }): ColorSequence
	local kps: { ColorSequenceKeypoint } = {}
	for _, p in points do
		table.insert(kps, ColorSequenceKeypoint.new(p[1] :: number, p[2] :: Color3))
	end
	return ColorSequence.new(kps)
end

function VfxCore.aim(pos: Vector3, dir: Vector3): CFrame
	local d = if dir.Magnitude > 1e-4 then dir.Unit else Vector3.new(0, 0, -1)
	local up = if math.abs(d.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	return CFrame.lookAt(pos, pos + d, up)
end

-- frame whose Y axis is `up` and whose -Z follows `forward` projected onto that plane
function VfxCore.surfaceFrame(pos: Vector3, up: Vector3, forward: Vector3): CFrame
	local u = if up.Magnitude > 1e-4 then up.Unit else Vector3.yAxis
	local f = forward - u * forward:Dot(u)
	if f.Magnitude < 1e-3 then
		local axis = if math.abs(u.Y) < 0.9 then Vector3.new(0, 1, 0) else Vector3.new(1, 0, 0)
		f = axis:Cross(u)
	end
	return CFrame.lookAt(pos, pos + f.Unit, u)
end

-- Part cylinders run along X: stand them up
function VfxCore.vertical(cf: CFrame): CFrame
	return cf * CFrame.Angles(0, 0, math.rad(90))
end

function VfxCore.rootOf(character: Model): BasePart?
	local r = character:FindFirstChild("HumanoidRootPart")
	if r and r:IsA("BasePart") then
		return r
	end
	return character.PrimaryPart
end

-- studs from the root part's centre down to the feet
function VfxCore.feetOffset(character: Model, root: BasePart): number
	local hum = character:FindFirstChildOfClass("Humanoid")
	if hum and hum.HipHeight > 0 then
		return -(root.Size.Y * 0.5 + hum.HipHeight)
	end
	return -3
end

function VfxCore.newPart(name: string, cf: CFrame, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.CFrame = cf
	p.Parent = parent
	return p
end

function VfxCore.neonPart(name: string, shape: Enum.PartType, color: Color3, cf: CFrame, parent: Instance): Part
	local p = VfxCore.newPart(name, cf, parent)
	p.Shape = shape
	p.Material = Enum.Material.Neon
	p.Color = color
	return p
end

function VfxCore.newAttachment(name: string, parent: Instance, cf: CFrame?): Attachment
	local a = Instance.new("Attachment")
	a.Name = name
	if cf then
		a.CFrame = cf
	end
	a.Parent = parent
	return a
end

-- Emitters start disabled; bursts use Emit.
-- shortcut: every emitter uses the engine's default sprite, upload the kit's VFX textures in a later issue if it looks too soft.
function VfxCore.newEmitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Rate = 0
	e.LightInfluence = 0
	e.LockedToPart = false
	e.VelocityInheritance = 0
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = parent
	return e
end

function VfxCore.newLight(parent: Instance, color: Color3, brightness: number, range: number): PointLight
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = brightness
	l.Range = range
	l.Shadows = false
	l.Parent = parent
	return l
end

-- flat ring or disc on a surface frame (Y up). CylinderHandleAdornment lies along its own Z.
VfxCore.FLAT = CFrame.Angles(math.rad(90), 0, 0)

function VfxCore.setDisc(a: CylinderHandleAdornment, outer: number, width: number?)
	local r = math.max(0.01, outer)
	a.Radius = r
	a.InnerRadius = if width then math.clamp(r - width, 0, r - 0.005) else 0
end

function VfxCore.newDisc(
	parent: Instance,
	adornee: BasePart,
	cf: CFrame,
	outer: number,
	inner: number,
	color: Color3,
	transparency: number
): CylinderHandleAdornment
	local a = Instance.new("CylinderHandleAdornment")
	a.Adornee = adornee
	a.CFrame = cf * VfxCore.FLAT
	a.Height = 0.03
	a.Radius = math.max(0.01, outer)
	a.InnerRadius = math.clamp(inner, 0, a.Radius - 0.005)
	a.Color3 = color
	a.Transparency = transparency
	a.AlwaysOnTop = false
	a.Parent = parent
	return a
end

-- expanding ring that fades (eased out). Returns a step piece; call it with the effect's local time.
function VfxCore.ringStep(
	a: CylinderHandleAdornment,
	t0: number,
	dur: number,
	r0: number,
	r1: number,
	w0: number,
	w1: number,
	tr0: number
): (t: number) -> ()
	return function(t: number)
		local u = (t - t0) / dur
		if u < 0 then
			a.Visible = false
			return
		end
		a.Visible = u <= 1
		local e = VfxCore.easeOut(u, 3)
		VfxCore.setDisc(a, VfxCore.lerp(r0, r1, e), VfxCore.lerp(w0, w1, e))
		a.Transparency = VfxCore.lerp(tr0, 1, VfxCore.easeIn(u, 1.4))
	end
end

-------------------------------------------------------------------------------
-- Budget: decide once per effect whether it plays, and at what detail
-------------------------------------------------------------------------------
export type Situation = {
	distance: number?, -- studs from the camera; nil when there is no camera
	live: number, -- particles alive now
	oneShots: number, -- effects alive now
	important: boolean, -- the local player's own effect or a gameplay cue: never skipped
	quality: number,
	maxLive: number,
}

-- Returns whether to play, the detail factor for burst counts, and whether decoration layers play.
function VfxCore.decide(s: Situation): (boolean, number, boolean)
	local cfg = Config.Vfx
	local detail = math.clamp(s.quality, 0.25, 1)
	local deco = detail >= 0.55
	if not s.important then
		if s.oneShots >= cfg.MaxActive then
			return false, 0, false
		end
		local d = s.distance
		if d then
			if d > cfg.CullDistance then
				return false, 0, false
			elseif d > cfg.LowDetailDistance then
				detail *= 0.5
				deco = false
			end
		end
		if s.live >= s.maxLive then
			return false, 0, false
		end
	end
	if s.live > s.maxLive * 0.75 then
		detail *= 0.5
		deco = false
	end
	return true, detail, deco
end

-------------------------------------------------------------------------------
-- Timeline engine: one Heartbeat for every live effect, disconnected when idle
-------------------------------------------------------------------------------
export type Options = {
	palette: string?, -- a key of VfxCore.Palettes
	scale: number?,
	important: boolean?,
	seed: number?, -- deterministic variation
	quality: number?, -- overrides Settings.quality for this effect
}

export type Fx = {
	name: string,
	t0: number,
	life: number,
	root: Model,
	anchor: Part,
	particles: number,
	step: ((t: number, dt: number) -> boolean?)?, -- return true to finish early
	cleanup: { () -> () },
	finished: boolean,
	pal: Palette,
	scale: number,
	detail: number,
	deco: boolean,
	rng: Random,
}

local active: { Fx } = {}
local heartbeat: RBXScriptConnection? = nil
-- Counts each effect's particles until the whole effect ends, not as each particle dies. This
-- over-counts on purpose (safe for the budget): do not tune the Config.Vfx caps against it.
local live = 0
local container: Folder? = nil

local function getContainer(): Folder
	local c = container
	if c and c.Parent then
		return c
	end
	-- reuse one left by an earlier copy of this module (a fresh require after a reset)
	local existing = Workspace:FindFirstChild(VfxCore.FolderName)
	if existing and existing:IsA("Folder") then
		container = existing
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = VfxCore.FolderName
	f.Parent = Workspace
	container = f
	return f
end

local function finish(fx: Fx)
	if fx.finished then
		return
	end
	fx.finished = true
	live = math.max(0, live - fx.particles)
	fx.particles = 0
	for _, fn in fx.cleanup do
		xpcall(fn, function(err: any)
			warn("[Vfx] cleanup failed: " .. tostring(err))
		end)
	end
	fx.root:Destroy()
end

-- Advances every live effect once. The Heartbeat loop calls it; specs call it directly.
function VfxCore.step(dt: number?)
	local now = os.clock()
	for i = #active, 1, -1 do
		local fx = active[i]
		local t = now - fx.t0
		local done = fx.finished or t >= fx.life
		local step = fx.step
		if not done and step then
			local ok, res = pcall(step, t, dt or 0)
			if not ok then
				warn("[Vfx] " .. fx.name .. " step failed, cleaning up: " .. tostring(res))
				done = true
			elseif res == true then
				done = true
			end
		end
		if done then
			finish(fx)
			table.remove(active, i)
		end
	end
	local hb = heartbeat
	if #active == 0 and hb then
		hb:Disconnect()
		heartbeat = nil
	end
end

-- Builds the effect's Model, or returns nil when the budget skips it. Parent it with VfxCore.start.
function VfxCore.admit(name: string, pos: Vector3, opts: Options, defaultPalette: string, life: number): Fx?
	local cam = Workspace.CurrentCamera
	local ok, detail, deco = VfxCore.decide({
		distance = if cam then (cam.CFrame.Position - pos).Magnitude else nil,
		live = live,
		oneShots = #active,
		important = opts.important == true,
		quality = opts.quality or VfxCore.Settings.quality,
		maxLive = VfxCore.Settings.maxLiveParticles,
	})
	if not ok then
		return nil
	end
	local root = Instance.new("Model")
	root.Name = name
	local anchor = VfxCore.newPart("Anchor", CFrame.new(pos), root)
	return {
		name = name,
		t0 = os.clock(),
		life = life,
		root = root,
		anchor = anchor,
		particles = 0,
		step = nil,
		cleanup = {},
		finished = false,
		pal = VfxCore.palette(opts.palette, defaultPalette),
		scale = opts.scale or 1,
		detail = detail,
		deco = deco,
		rng = Random.new(opts.seed or math.floor(os.clock() * 1e6) % 2147483647),
	}
end

function VfxCore.start(fx: Fx)
	fx.root.Parent = getContainer()
	Debris:AddItem(fx.root, fx.life + 3) -- safety net if the loop ever dies
	table.insert(active, fx)
	if not heartbeat then
		heartbeat = RunService.Heartbeat:Connect(VfxCore.step)
	end
end

function VfxCore.count(fx: Fx, n: number): number
	if n <= 0 then
		return 0
	end
	return math.max(1, math.floor(n * fx.detail + 0.5))
end

function VfxCore.burst(fx: Fx, e: ParticleEmitter?, n: number)
	if e then
		local k = VfxCore.count(fx, n)
		e:Emit(k)
		fx.particles += k
		live += k
	end
end

function VfxCore.liveParticles(): number
	return live
end

-- Stops and removes every live effect (round end, respawn, teleport).
function VfxCore.clear()
	for _, fx in active do
		finish(fx)
	end
	table.clear(active)
	local hb = heartbeat
	if hb then
		hb:Disconnect()
		heartbeat = nil
	end
end

return VfxCore
