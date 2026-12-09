--!strict
--[[
	Slip-and-Slide arena builder (draft for issue #16).

	Run this in Studio's command bar (or via a plugin) in any place, including RMP – Test.
	It (re)builds Workspace.Arenas.SlipAndSlide from scratch. Tweak the numbers in LAYOUT and run it again.
	A rerun wipes any hand edits made to the arena in Studio, so make lasting changes here.

	CollectionService tags the round logic (#15) looks up:
	  SlipStart    StartPad: where players are placed at round start
	  SlipFinish   FinishLine: non-collidable zone; touching it = finished
	  KillZone     OutOfBounds: non-collidable zone under the arena; touching it = fell off, respawn at the start
	  ServerOwned  SweeperBar1/2: unanchored, so ServerOwnedService gives them to the server at runtime (#93)
	  SlipGate     StartGate: opened by the round at start and restored at stop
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
local SWEEPER_COLOR = BUMPER_COLOR -- hazards share one colour; yellow is kept for the goal (#101)

local arenas: Instance? = workspace:FindFirstChild("Arenas")
if not arenas then
	local folder = Instance.new("Folder")
	folder.Name = "Arenas"
	folder.Parent = workspace
	arenas = folder
end
assert(arenas, "Workspace.Arenas is missing")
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
	if props then
		for key, value in props do
			(p :: any)[key] = value
		end
	end
	p.Parent = arena
	return p
end

local slippery = PhysicalProperties.new(0.7, 0, 0, 100, 1) -- density, friction 0, elasticity, frictionWeight, elasticityWeight
local bouncy = PhysicalProperties.new(0.7, 0.2, 1, 1, 1) -- SmoothPlastic, but with full bounce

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
startPad:AddTag("SlipStart")
local gate = part(
	"StartGate",
	Vector3.new(W + 8, 12, 1),
	CFrame.new(top + Vector3.new(0, 6, 0)),
	Color3.fromRGB(255, 255, 255),
	{
		Transparency = 0.5,
		Material = Enum.Material.ForceField,
	}
)
gate:AddTag("SlipGate")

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
				CustomPhysicalProperties = bouncy,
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
					Anchored = false, -- SmoothPlastic, like the bumpers: only the goal glows
				})
			bar:AddTag("ServerOwned") -- ServerOwnedService makes the server simulate it (#93)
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
-- The finish line sits 14 studs before the far edge, leaving room for finished players to pile up at the end wall
-- without blocking the line for anyone still coming.
local finishPos = poolTop + flat * (LAYOUT.poolSize.Z / 2 - 14) + Vector3.new(0, 6, 0)
local finishLine = part(
	"FinishLine",
	Vector3.new(LAYOUT.poolSize.X, 12, 4),
	CFrame.lookAt(finishPos, finishPos + flat),
	Color3.fromRGB(255, 220, 90), -- HUD yellow: the goal reads as "go here" with no words (#101, Signature Colour Language)
	{
		Material = Enum.Material.Neon,
		Transparency = 0.6,
		CanCollide = false,
		CanQuery = true,
		CanTouch = true,
	}
)
finishLine:AddTag("SlipFinish")

-- End wall: the current never stops, so without it finished players drift off the pool into OutOfBounds.
local wallHeight = 10
local wallPos = poolTop + flat * (LAYOUT.poolSize.Z / 2 - 1) + Vector3.new(0, wallHeight / 2, 0)
part(
	"PoolEndWall",
	Vector3.new(LAYOUT.poolSize.X, wallHeight, 2),
	CFrame.lookAt(wallPos, wallPos + flat),
	RAIL_COLOR,
	{ Transparency = 0.4 }
)

-- Catch players who fly off the sides. The top sits 2 studs under the pool's underside; the zone is 30 studs thick
-- so a fast fall can't skip it between position updates. It is non-collidable, so it can run below the ground at
-- Y = 0: anyone who lands on a baseplate under the arena is still inside it.
local killTop = poolTop.Y - LAYOUT.poolSize.Y - 2
local killThickness = 30
local centre = (top + poolTop) / 2
local outOfBounds = part(
	"OutOfBounds",
	Vector3.new(400, killThickness, 700),
	CFrame.new(centre.X, killTop - killThickness / 2, centre.Z),
	Color3.new(1, 0, 0),
	{
		Transparency = 1,
		CanCollide = false,
		CanQuery = false, -- invisible slab: keep it out of raycasts (shove targeting, ground checks)
		CanTouch = true,
	}
)
outOfBounds:AddTag("KillZone")
-- For a below-height check in the round logic (#15), in case a touch is missed.
arena:SetAttribute("KillBelowY", killTop)

-- Performance pass (#138). Every part is a plain Part (no MeshParts or unions), so CollisionFidelity and
-- RenderFidelity don't apply, and the bumpers and sweeper hubs are Ball shapes, which already collide as exact
-- spheres. The static parts sit apart or at different angles, so none can merge into one Part (that needs an
-- uploaded mesh, and unions cost more than they save). What's left: the
-- rails and the pool's end wall cast no shadows (see-through, thin, along the edges) and fire no Touched events
-- (no script listens to them). They still collide. Tagged parts and the hazards keep their settings.
for _, p in arena:GetChildren() do
	if p:IsA("BasePart") and (p.Name:match("^Rail%d") or p.Name == "PoolEndWall") then
		assert(#p:GetTags() == 0, `{p.Name} is tagged: leave tagged parts alone`)
		p.CastShadow = false
		p.CanTouch = false
	end
end

arena.PrimaryPart = startPad
arena.Parent = arenas
return `Built SlipAndSlide: {#arena:GetChildren()} parts, start at {top}, pool at {poolTop}`
