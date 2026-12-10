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
-- A renamed or tagged part is warned about and skipped, never asserted: the old arena is already gone here.
local edgeParts = 0
for _, p in arena:GetChildren() do
	if p:IsA("BasePart") and (p.Name:match("^Rail%d") or p.Name == "PoolEndWall") then
		if #p:GetTags() > 0 then
			warn(`[build-slip-and-slide] {p.Name} is tagged: left as is`)
			continue
		end
		p.CastShadow = false
		p.CanTouch = false
		edgeParts += 1
	end
end
local expectedEdges = #LAYOUT.segments * 2 + 1 -- two rails per section, plus the end wall
if edgeParts ~= expectedEdges then
	warn(`[build-slip-and-slide] performance pass: expected {expectedEdges} rails and end wall, found {edgeParts}`)
end

-- Screenshot pass (#139): backdrop and ambient hooks, so no camera angle frames an empty void. Everything is in
-- the Scenery model, which is rebuilt with the arena (a rerun never doubles it). Decoration only: anchored, with
-- collision, touch, query and shadows off, so it never blocks a player, a shove, the camera or a raycast. Muted
-- greens, blues and sand, kept off the goal's yellow, the hazards' red and the shove's white (vault: Signature
-- Colour Language), so the course stays the clearest thing in frame. ArenaAmbienceController (client) sways the
-- AmbientDrift clouds and splashes players who land on the SplashPool-tagged pool.
do
	local SEA = Color3.fromRGB(40, 125, 150)
	local HILLS = { Color3.fromRGB(96, 160, 118), Color3.fromRGB(72, 132, 106) }
	local SAND = Color3.fromRGB(214, 200, 172)
	local STILT = Color3.fromRGB(150, 172, 196)
	local STAND = { Color3.fromRGB(110, 128, 160), Color3.fromRGB(128, 146, 178) }
	local FANS = { Color3.fromRGB(160, 120, 190), Color3.fromRGB(70, 150, 170), Color3.fromRGB(230, 150, 190) }
	local TRUNK, LEAF = Color3.fromRGB(122, 90, 68), Color3.fromRGB(58, 140, 96)
	local CLOUD = Color3.fromRGB(240, 244, 252) -- a blue tint, so it never reads as the shove's white
	local SEA_TOP = 0.6 -- just over a default Baseplate's top (y 0), so the sea covers it
	local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- turns a Cylinder's axis (X) to point up

	local scenery = Instance.new("Model")
	scenery.Name = "Scenery"
	local count = 0
	local function deco(name: string, size: Vector3, cframe: CFrame, color: Color3, shape: Enum.PartType?): Part
		local p = part(name, size, cframe, color, {
			Shape = shape or Enum.PartType.Block,
			CanCollide = false,
			CanTouch = false,
			CanQuery = false,
			CastShadow = false,
		})
		p.Parent = scenery
		count += 1
		return p
	end

	-- Sea: fills every downward frame, out to the horizon. Four pieces round the lobby (x -80..80, z -80..60),
	-- which is left as it is, with a sand rim on the sea side of that edge.
	local LOBBY_MIN, LOBBY_MAX = Vector2.new(-80, -80), Vector2.new(80, 60)
	local function sea(name: string, minX: number, maxX: number, minZ: number, maxZ: number, color: Color3, y: number)
		local size = Vector3.new(maxX - minX, y, maxZ - minZ)
		deco(name, size, CFrame.new((minX + maxX) / 2, SEA_TOP - 0.5 + (y - 1) / 2, (minZ + maxZ) / 2), color)
	end
	sea("SeaNorth", -1024, 1024, LOBBY_MAX.Y, 1500, SEA, 1)
	sea("SeaSouth", -1024, 1024, -1024, LOBBY_MIN.Y, SEA, 1)
	sea("SeaWest", -1024, LOBBY_MIN.X, LOBBY_MIN.Y, LOBBY_MAX.Y, SEA, 1)
	sea("SeaEast", LOBBY_MAX.X, 1024, LOBBY_MIN.Y, LOBBY_MAX.Y, SEA, 1)
	local rimMinX, rimMaxX = LOBBY_MIN.X - 4, LOBBY_MAX.X + 4
	sea("BeachNorth", rimMinX, rimMaxX, LOBBY_MAX.Y, LOBBY_MAX.Y + 4, SAND, 1.4)
	sea("BeachSouth", rimMinX, rimMaxX, LOBBY_MIN.Y - 4, LOBBY_MIN.Y, SAND, 1.4)
	sea("BeachWest", rimMinX, LOBBY_MIN.X, LOBBY_MIN.Y, LOBBY_MAX.Y, SAND, 1.4)
	sea("BeachEast", LOBBY_MAX.X, rimMaxX, LOBBY_MIN.Y, LOBBY_MAX.Y, SAND, 1.4)

	-- Island hills (x, z, diameter, share above the sea) on both sides and past the pool, framing the course. The
	-- view straight past the finish stays open sea, so the goal has a plain background.
	local hills = {
		{ -330, 420, 300, 0.3 },
		{ -270, 720, 230, 0.3 },
		{ -430, 200, 200, 0.25 },
		{ 340, 570, 280, 0.3 },
		{ 300, 270, 200, 0.25 },
		{ -250, 1000, 320, 0.35 },
		{ 300, 1080, 360, 0.3 },
		{ -520, 1250, 420, 0.25 },
	}
	local domes = {}
	for n, h in hills do
		local radius, rise = h[3] / 2, h[3] * h[4]
		local domeCentre = Vector3.new(h[1], SEA_TOP + rise - radius, h[2])
		deco(`Hill{n}`, Vector3.one * h[3], CFrame.new(domeCentre), HILLS[n % 2 + 1], Enum.PartType.Ball)
		local shore = 2 * math.sqrt(radius ^ 2 - (radius - rise) ^ 2) + 20
		deco(
			`Shore{n}`,
			Vector3.new(1, shore, shore),
			CFrame.new(h[1], SEA_TOP, h[2]) * UPRIGHT,
			SAND,
			Enum.PartType.Cylinder
		)
		domes[n] = { centre = domeCentre, radius = radius }
	end

	-- Palms on the two nearest hills, on the side facing the course: a leaning trunk and four drooping leaves.
	for n, spot in { { 1, 45, -30 }, { 1, 70, 25 }, { 4, -50, -20 }, { 4, -72, 30 } } do
		local dome = domes[spot[1]]
		local dx, dz = spot[2], spot[3]
		local base = dome.centre + Vector3.new(dx, math.sqrt(dome.radius ^ 2 - dx ^ 2 - dz ^ 2) - 2, dz)
		local lean = CFrame.new(base) * CFrame.Angles(0, n, math.rad(8))
		deco(
			`PalmTrunk{n}`,
			Vector3.new(40, 4, 4),
			lean * CFrame.new(0, 20, 0) * UPRIGHT,
			TRUNK,
			Enum.PartType.Cylinder
		)
		local crown = (lean * CFrame.new(0, 40, 0)).Position
		for leaf = 1, 4 do
			local out = CFrame.new(crown)
				* CFrame.Angles(0, leaf * math.pi / 2 + n, 0)
				* CFrame.Angles(math.rad(-25), 0, 0)
			deco(`PalmLeaf{n}_{leaf}`, Vector3.new(5, 0.8, 22), out * CFrame.new(0, 0, -10), LEAF)
		end
	end

	-- Stilts under the start tower and the joins between sections, and a base under the pool, down to the sea:
	-- the slide stands on something. None at the slide's end, where players drop into the pool.
	local stilts = { top + Vector3.new(0, 0, -15) }
	local joint = top
	for i = 1, #LAYOUT.segments - 1 do
		local a = math.rad(LAYOUT.segments[i].angle)
		joint += Vector3.new(0, -math.sin(a), math.cos(a)) * LAYOUT.segments[i].length
		table.insert(stilts, joint)
	end
	for n, at in stilts do
		local height = at.Y - LAYOUT.thickness - SEA_TOP
		local width = if n == 1 then 14 else 6
		local stiltCentre = Vector3.new(at.X, SEA_TOP + height / 2, at.Z)
		deco(
			`Stilt{n}`,
			Vector3.new(height, width, width),
			CFrame.new(stiltCentre) * UPRIGHT,
			STILT,
			Enum.PartType.Cylinder
		)
	end
	local poolBottom = poolTop.Y - LAYOUT.poolSize.Y
	local baseSize = Vector3.new(LAYOUT.poolSize.X - 6, poolBottom - SEA_TOP, LAYOUT.poolSize.Z - 6)
	deco("PoolBase", baseSize, CFrame.new(poolTop.X, SEA_TOP + baseSize.Y / 2, poolTop.Z), STILT)

	-- Stands beside the splash pool with a row of fans, facing the finish: the pile-up shot has an audience.
	-- They start 15 studs out from the pool's edge, so nobody thrown off the pool seems to land on them.
	for side = -1, 1, 2 do
		for tier = 0, 2 do
			local height = poolTop.Y + 2 + tier * 4 - SEA_TOP
			local x = side * (LAYOUT.poolSize.X / 2 + 19 + tier * 8)
			deco(
				`Stand{side}_{tier}`,
				Vector3.new(8, height, 44),
				CFrame.new(x, SEA_TOP + height / 2, poolTop.Z),
				STAND[tier % 2 + 1]
			)
			if tier > 0 then
				for seat = -1, 1 do
					-- A fan: a body and a round head in one colour, a simple silhouette that reads at distance.
					local seatAt = Vector3.new(x, poolTop.Y + 2 + tier * 4, poolTop.Z + seat * 12 + tier * 3)
					local colour = FANS[(seat + tier) % 3 + 1]
					deco(
						`FanBody{side}_{tier}_{seat}`,
						Vector3.new(1.6, 3, 2.6),
						CFrame.new(seatAt + Vector3.yAxis * 1.5),
						colour
					)
					deco(
						`FanHead{side}_{tier}_{seat}`,
						Vector3.one * 2.4,
						CFrame.new(seatAt + Vector3.yAxis * 4.1),
						colour,
						Enum.PartType.Ball
					)
				end
			end
		end
	end

	-- Clouds (the slow-moving element): three puffs each, tagged for the client to sway.
	local clouds = {
		{ -260, 360, 560, 0 },
		{ 320, 390, 420, 0.3 },
		{ 330, 340, 880, 0.55 },
		{ -380, 380, 980, 0.8 },
		{ -60, 400, 1250, 0.15 },
	}
	for n, c in clouds do
		local cloud = Instance.new("Model")
		cloud.Name = `Cloud{n}`
		local at = CFrame.new(c[1], c[2], c[3])
		for i, puff in { { 0, 0, 0, 44 }, { 30, -5, 6, 34 }, { -28, -7, -4, 30 } } do
			deco(
				`Puff{i}`,
				Vector3.one * puff[4],
				at * CFrame.new(puff[1], puff[2], puff[3]),
				CLOUD,
				Enum.PartType.Ball
			).Parent =
				cloud
		end
		cloud.WorldPivot = at
		cloud:SetAttribute("DriftAmplitude", 20 + n * 3)
		cloud:SetAttribute("DriftPeriod", 80 + n * 9)
		cloud:SetAttribute("DriftPhase", c[4])
		cloud:AddTag("AmbientDrift")
		cloud.Parent = scenery
	end

	pool:AddTag("SplashPool") -- the client splashes players who land in it
	scenery.Parent = arena
	print(`[build-slip-and-slide] scenery: {count} decorative parts, {#clouds} drifting clouds`)
end

arena.PrimaryPart = startPad
arena.Parent = arenas
return `Built SlipAndSlide: {#arena:GetChildren()} parts, start at {top}, pool at {poolTop}`
