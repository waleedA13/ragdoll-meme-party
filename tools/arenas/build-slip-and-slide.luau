--[[
	Slip-and-Slide arena builder (draft for issue #16).

	Run this in Studio's command bar (or via a plugin) in any place, including RMP – Test.
	It (re)builds Workspace.Arenas.SlipAndSlide from scratch. Tweak the numbers in LAYOUT and run it again.

	Named parts the round logic (#15) can use:
	  StartPad     where players are placed at round start
	  StartGate    wall in front of the start pad; open it (CanCollide/Transparency) when the round starts
	  FinishLine   non-collidable zone; touching it = finished
	  OutOfBounds  huge non-collidable zone under the arena; touching it = fell off, respawn at StartPad
	All original geometry; no assets from the toolbox.
]]

local LAYOUT = {
	origin = Vector3.new(0, 180, 300), -- top of the slide, away from the lobby at 0,0,0 (the slide drops ~158 studs in total)
	width = 32, -- slide width (studs)
	thickness = 2,
	railHeight = 6,
	segments = { -- each section of slide: length (studs), downhill angle (degrees), conveyor push (studs/s)
		{ length = 110, angle = 16, push = 38 },
		{ length = 120, angle = 24, push = 46 }, -- bumpers
		{ length = 110, angle = 18, push = 42 }, -- sweepers
	},
	dropHeight = 45, -- cliff from the end of the slide down to the pool: fast enough to ragdoll
	poolSize = Vector3.new(70, 4, 70),
}

local SLIDE_COLOR = Color3.fromRGB(70, 170, 255)
local RAIL_COLOR = Color3.fromRGB(255, 255, 255)
local BUMPER_COLOR = Color3.fromRGB(255, 80, 90)
local SWEEPER_COLOR = Color3.fromRGB(255, 200, 40)

local arenas = workspace:FindFirstChild("Arenas")
if not arenas then
	arenas = Instance.new("Folder")
	arenas.Name = "Arenas"
	arenas.Parent = workspace
end
local old = arenas:FindFirstChild("SlipAndSlide")
if old then
	old:Destroy()
end

local arena = Instance.new("Model")
arena.Name = "SlipAndSlide"

local function part(name: string, size: Vector3, cframe: CFrame, color: Color3, props: { [string]: any }?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for key, value in props or {} do
		(p :: any)[key] = value
	end
	p.Parent = arena
	return p
end

local slippery = PhysicalProperties.new(0.7, 0, 0, 100, 1) -- density, friction 0, elasticity, frictionWeight, elasticityWeight

-- Start pad + gate
local W = LAYOUT.width
local top = LAYOUT.origin
local startPad = part(
	"StartPad",
	Vector3.new(W + 8, 2, 30),
	CFrame.new(top + Vector3.new(0, 0, -15)),
	Color3.fromRGB(90, 220, 120),
	{
		Material = Enum.Material.Plastic,
	}
)
-- Gentle conveyor toward the gate: players bunch up at the gate, then slide off the moment it opens.
startPad.AssemblyLinearVelocity = Vector3.new(0, 0, 18)
startPad:SetAttribute("Conveyor", 18)
part("StartGate", Vector3.new(W + 8, 12, 1), CFrame.new(top + Vector3.new(0, 6, 0)), Color3.fromRGB(255, 255, 255), {
	Transparency = 0.5,
	Material = Enum.Material.ForceField,
})

-- Slide sections
local point = top
local lastDir = Vector3.new(0, 0, 1)
for i, seg in LAYOUT.segments do
	local a = math.rad(seg.angle)
	local dir = Vector3.new(0, -math.sin(a), math.cos(a))
	local mid = point + dir * (seg.length / 2)
	local frame = CFrame.lookAt(mid, mid + dir) -- length runs along the part's Z axis
	local slide = part(`Slide{i}`, Vector3.new(W, LAYOUT.thickness, seg.length), frame, SLIDE_COLOR, {
		Material = Enum.Material.Glass,
		Transparency = 0.15,
		CustomPhysicalProperties = slippery,
	})
	slide.AssemblyLinearVelocity = dir * seg.push -- anchored part acts as a conveyor: pushes players downhill
	slide:SetAttribute("Conveyor", seg.push)

	for side = -1, 1, 2 do
		part(
			`Rail{i}{side < 0 and "L" or "R"}`,
			Vector3.new(1, LAYOUT.railHeight, seg.length),
			frame * CFrame.new(side * (W / 2 + 0.5), LAYOUT.railHeight / 2, 0),
			RAIL_COLOR,
			{ Transparency = 0.4 }
		)
	end

	local up = frame.UpVector
	local surface = function(alongFraction: number, across: number, height: number): Vector3
		return point
			+ dir * (seg.length * alongFraction)
			+ frame.RightVector * across
			+ up * (LAYOUT.thickness / 2 + height)
	end

	if i == 2 then
		-- Bumpers: half-buried balls that shove players sideways (an anchored part with a velocity pushes
		-- whatever touches it). A flat-fronted pillar would trap idle or ragdolled players for good.
		local spots = { { 0.2, -8 }, { 0.2, 8 }, { 0.4, 0 }, { 0.6, -11 }, { 0.6, 11 }, { 0.8, -4 }, { 0.8, 6 } }
		for n, s in spots do
			local pos = surface(s[1], s[2], 1)
			local bumper = part(`Bumper{n}`, Vector3.new(7, 7, 7), CFrame.new(pos), BUMPER_COLOR, {
				Shape = Enum.PartType.Ball,
				Elasticity = 1,
			})
			local away = s[2] >= 0 and 1 or -1 -- push away from the centre (the middle one pushes right)
			bumper.AssemblyLinearVelocity = frame.RightVector * (away * 30) + dir * 10
		end
	elseif i == 3 then
		-- Sweepers: spinning bars driven by a motor hinge (no scripts)
		for n, f in { 0.3, 0.7 } do
			-- The hub is a ball that shoves players sideways, so it can't trap anyone sliding into the middle.
			local hubPos = surface(f, 0, 2)
			local hub =
				part(`SweeperHub{n}`, Vector3.new(4, 4, 4), CFrame.lookAt(hubPos, hubPos + dir, up), SWEEPER_COLOR, {
					Shape = Enum.PartType.Ball,
				})
			hub.AssemblyLinearVelocity = frame.RightVector * 30 + dir * 10
			local bar =
				part(`SweeperBar{n}`, Vector3.new(W - 4, 1.5, 1.5), hub.CFrame * CFrame.new(0, 1, 0), SWEEPER_COLOR, {
					Anchored = false,
					Material = Enum.Material.Neon,
				})
			local a0 = Instance.new("Attachment")
			a0.Parent = hub
			a0.CFrame = CFrame.new(0, 1, 0) * CFrame.Angles(0, 0, math.rad(90)) -- hinge axis (attachment X) points along the slide's up
			local a1 = Instance.new("Attachment")
			a1.Parent = bar
			a1.CFrame = CFrame.Angles(0, 0, math.rad(90))
			local hinge = Instance.new("HingeConstraint")
			hinge.Attachment0 = a0
			hinge.Attachment1 = a1
			hinge.ActuatorType = Enum.ActuatorType.Motor
			hinge.AngularVelocity = n == 1 and 1.6 or -2
			hinge.MotorMaxTorque = 1e7
			hinge.MotorMaxAcceleration = 50
			hinge.Parent = hub
			local noCollide = Instance.new("NoCollisionConstraint")
			noCollide.Part0 = hub
			noCollide.Part1 = bar
			noCollide.Parent = hub
		end
	end

	point = point + dir * seg.length
	lastDir = dir
end

-- Cliff drop into the splash pool
local flat = Vector3.new(lastDir.X, 0, lastDir.Z).Unit
-- The pool starts 10 studs back under the end of the slide: slow players drop almost straight down.
local poolTop = point - Vector3.new(0, LAYOUT.dropHeight, 0) + flat * (LAYOUT.poolSize.Z / 2 - 10)
local pool = part(
	"SplashPool",
	LAYOUT.poolSize,
	CFrame.new(poolTop - Vector3.new(0, LAYOUT.poolSize.Y / 2, 0)),
	Color3.fromRGB(40, 120, 255),
	{
		Material = Enum.Material.Glass,
		Transparency = 0.3,
	}
)
-- A gentle current carries players (even ragdolled ones) toward the finish line.
pool.AssemblyLinearVelocity = flat * 14
pool:SetAttribute("Conveyor", 14)
local finishPos = poolTop + flat * (LAYOUT.poolSize.Z / 2 - 6) + Vector3.new(0, 6, 0)
part(
	"FinishLine",
	Vector3.new(LAYOUT.poolSize.X, 12, 4),
	CFrame.lookAt(finishPos, finishPos + flat),
	Color3.fromRGB(80, 255, 120),
	{
		Material = Enum.Material.Neon,
		Transparency = 0.6,
		CanCollide = false,
		CanQuery = true,
		CanTouch = true,
	}
)

-- Catch players who fly off the sides. Kept 15 studs below the pool so it sits above a baseplate/ground at Y=0.
local minY = poolTop.Y - 15
local centre = (top + poolTop) / 2
part("OutOfBounds", Vector3.new(400, 4, 700), CFrame.new(centre.X, minY, centre.Z), Color3.new(1, 0, 0), {
	Transparency = 1,
	CanCollide = false,
	CanTouch = true,
})

arena.PrimaryPart = arena:FindFirstChild("StartPad") :: BasePart
arena.Parent = arenas
return `Built SlipAndSlide: {#arena:GetChildren()} parts, start at {top}, pool at {poolTop}`
