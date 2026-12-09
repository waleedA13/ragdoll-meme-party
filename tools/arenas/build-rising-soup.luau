--!strict
--[[
	Rising Soup arena builder (#67).

	Run this in Studio's command bar (or through execute_luau) in any place, including RMP - Test.
	It (re)builds Workspace.Arenas.RisingSoup from scratch. Tweak the numbers in LAYOUT and run it again.
	A rerun wipes any hand edits made to the arena in Studio, so make lasting changes here. It also deletes
	Workspace.Arenas.RisingSoupBroken (the server's placeholder). The layout is checked first: a failed check
	leaves the old arena where it was.

	Contract with the server round (#64, src/server/rounds/RisingSoupRound.luau):
	  Soup       a BasePart; the top of its world bounding box is the surface. A Cylinder stood on end,
	             CanCollide off. The server moves it up 3 studs per rise. Attribute BowlRadius (the wall's
	             inside) lets the client draw the next-rise line on the wall.
	  Platforms  a Folder of anchored single Parts with +Y up (yaw only). The server sinks and tilts them.
	             The highest top is at most 15 studs above the soup's start (the soup always wins, HANDOFF §7).
	  Spawns     a Folder of Parts. Players start 4 studs above them, facing each spawn's front (-Z), which
	             points at the middle of the bowl, so the soup and the mascot are in the first frame.
	A bowl: ceramic walls taller than anyone can reach (rim 30 studs above the start surface), a floor under the
	soup, and the noodle mascot hanging from chopsticks over the middle.
	Climb (review of PR #181): three rings, outer +8, middle +11, centre +14. Every jump inward is +3 up and
	at most about 4.5 studs edge to edge, so it still works after 3 studs of the server's sinking (default
	JumpHeight 7.2). The outer tops stay above the soup's start when fully sunk (6). Each outer platform sits
	between two middle ones, so it has two ways in.
	Mascot: a placeholder built from parts, a Model named "Mascot" with ThemeId "Noodle". A weekly skin
	replaces it with a Group-owned model of the same name (RisingSoupController bounces whatever is there; the theme's propModelId is not wired, HANDOFF Known issues).
	Nothing in it collides, so nobody can stand on it. All original geometry; no Toolbox assets.
]]

local LAYOUT = {
	surface = Vector3.new(0, 100, -600), -- the soup's starting surface, centre of the bowl
	innerRadius = 34, -- studs from the centre to the inside of the wall: an 8-stud moat past the outer ring
	wall = 4, -- wall thickness
	segments = 24, -- wall blocks around the bowl
	depth = 50, -- floor this far under the start surface: under the soup part's bottom, so it never pokes out
	rimHeight = 30, -- rim this far above it, out of reach from the highest platform
	-- Platforms: { radius, angle (deg), top above the start surface, size, kind }. Each faces the middle, so
	-- the gaps between rings are the same all round.
	platforms = {
		{ 0, 0, 14, Vector3.new(10, 4, 10), "Tofu" },
		{ 14, 0, 11, Vector3.new(9, 4, 9), "Crouton" },
		{ 14, 60, 11, Vector3.new(9, 4, 9), "FishCake" },
		{ 14, 120, 11, Vector3.new(9, 4, 9), "Crouton" },
		{ 14, 180, 11, Vector3.new(9, 4, 9), "FishCake" },
		{ 14, 240, 11, Vector3.new(9, 4, 9), "Crouton" },
		{ 14, 300, 11, Vector3.new(9, 4, 9), "FishCake" },
		{ 22, 30, 8, Vector3.new(8, 4, 8), "Tofu" },
		{ 22, 90, 8, Vector3.new(8, 4, 8), "Crouton" },
		{ 22, 150, 8, Vector3.new(8, 4, 8), "Tofu" },
		{ 22, 210, 8, Vector3.new(8, 4, 8), "Crouton" },
		{ 22, 270, 8, Vector3.new(8, 4, 8), "Tofu" },
		{ 22, 330, 8, Vector3.new(8, 4, 8), "Crouton" },
	},
}

local rgb = Color3.fromRGB
local COLORS = {
	Broth = rgb(225, 115, 40), -- red-orange broth (danger, not the points yellow); matches SoupFxConfig
	Bowl = rgb(246, 242, 232),
	Band = rgb(52, 104, 196),
	Crouton = rgb(170, 105, 45), -- toasted darker than the broth, so it stands out
	Tofu = rgb(250, 240, 205),
	FishCake = rgb(255, 226, 232),
	Noodle = rgb(255, 226, 138), -- pale noodle yellow (vault: Noodle Mascot Prototype)
	Chopstick = rgb(120, 70, 35),
	Ink = rgb(20, 20, 30),
	White = rgb(255, 255, 255),
}
local MATERIALS = {
	Crouton = Enum.Material.Sand,
	Tofu = Enum.Material.SmoothPlastic,
	FishCake = Enum.Material.SmoothPlastic,
}

local arenas: Instance? = workspace:FindFirstChild("Arenas")
if not arenas then
	local folder = Instance.new("Folder")
	folder.Name = "Arenas"
	folder.Parent = workspace
	arenas = folder
end
assert(arenas, "Workspace.Arenas is missing")

-- Check the layout before touching the place, so a bad edit leaves the old arena standing.
for _, spec in LAYOUT.platforms do
	assert(spec[3] <= 15, "the highest platform top must be at most 15 studs above the soup (HANDOFF §7)")
	assert(spec[3] - 6 >= 0, "a fully sunk platform (6 studs) must stay above the soup's start")
	assert(spec[1] + spec[4].X / 2 < LAYOUT.innerRadius, "a platform reaches into the wall")
end

local arena = Instance.new("Model")
arena.Name = "RisingSoup"

local function part(
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	parent: Instance,
	props: { [string]: any }?
): Part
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
	p.Parent = parent
	return p
end

local DECOR = { CanCollide = false, CanQuery = false, CanTouch = false }
local O = LAYOUT.surface
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a Cylinder's axis is its X: stand it on end

-- The old arenas go only now that the layout checked out.
for _, name in { "RisingSoup", "RisingSoupBroken" } do
	local old = arenas:FindFirstChild(name)
	if old then
		old:Destroy()
	end
end

-- Soup: reaches down to the floor's top at the start; as it rises the walls hide the gap under it.
local soupHeight = LAYOUT.depth
local soupRadius = LAYOUT.innerRadius + LAYOUT.wall / 2 -- reaches into the walls, so no gap shows at the corners
local soup = part(
	"Soup",
	Vector3.new(soupHeight, soupRadius * 2, soupRadius * 2),
	CFrame.new(O - Vector3.new(0, soupHeight / 2, 0)) * UPRIGHT,
	COLORS.Broth,
	arena,
	{ Shape = Enum.PartType.Cylinder, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false }
)
soup:SetAttribute("BowlRadius", LAYOUT.innerRadius) -- the client draws the next-rise line on the wall here

-- Bowl: floor, walls, a blue band and a rim lip.
local floorRadius = LAYOUT.innerRadius + LAYOUT.wall
local floor = part(
	"BowlFloor",
	Vector3.new(2, floorRadius * 2, floorRadius * 2),
	CFrame.new(O - Vector3.new(0, LAYOUT.depth + 1, 0)) * UPRIGHT,
	COLORS.Bowl,
	arena,
	{ Shape = Enum.PartType.Cylinder }
)
local wallHeight = LAYOUT.depth + LAYOUT.rimHeight
local wallMid = O.Y + (LAYOUT.rimHeight - LAYOUT.depth) / 2
local outer = LAYOUT.innerRadius + LAYOUT.wall
local segmentWidth = 2 * outer * math.tan(math.pi / LAYOUT.segments) + 0.2
local walls = Instance.new("Folder")
walls.Name = "Bowl"
walls.Parent = arena
for i = 1, LAYOUT.segments do
	local around = CFrame.new(O.X, 0, O.Z) * CFrame.Angles(0, (i - 1) * 2 * math.pi / LAYOUT.segments, 0)
	local inward = LAYOUT.innerRadius + LAYOUT.wall / 2
	part(
		`Wall{i}`,
		Vector3.new(segmentWidth, wallHeight, LAYOUT.wall),
		around * CFrame.new(0, wallMid, -inward),
		COLORS.Bowl,
		walls
	)
	part(
		`Band{i}`,
		Vector3.new(segmentWidth, 3, 0.6),
		around * CFrame.new(0, O.Y + LAYOUT.rimHeight - 6, -(outer + 0.3)),
		COLORS.Band,
		walls,
		DECOR
	)
	part(
		`Rim{i}`,
		Vector3.new(segmentWidth + 0.4, 2, LAYOUT.wall + 2),
		around * CFrame.new(0, O.Y + LAYOUT.rimHeight + 1, -inward),
		COLORS.Bowl,
		walls
	)
end

-- Platforms and their spawns (spawns face the middle of the bowl).
local platformFolder = Instance.new("Folder")
platformFolder.Name = "Platforms"
platformFolder.Parent = arena
local spawnFolder = Instance.new("Folder")
spawnFolder.Name = "Spawns"
spawnFolder.Parent = arena
local highest = -math.huge
for i, spec in LAYOUT.platforms do
	local radius, angle, top, size, kind = spec[1], spec[2], spec[3], spec[4], spec[5]
	local a = math.rad(angle)
	local x, z = O.X + math.sin(a) * radius, O.Z - math.cos(a) * radius
	local at = Vector3.new(x, O.Y + top - size.Y / 2, z)
	-- Faces the middle (yaw only, +Y stays up), so ring-to-ring gaps match all round.
	local facing = if radius > 0 then CFrame.lookAt(at, Vector3.new(O.X, at.Y, O.Z)) else CFrame.new(at)
	local platform = part(`{kind}{i}`, size, facing, COLORS[kind], platformFolder, { Material = MATERIALS[kind] })
	highest = math.max(highest, top)
	if radius > 0 then
		local spawnAt = platform.Position + Vector3.new(0, size.Y / 2 + 1, 0)
		part(
			`Spawn{i}`,
			Vector3.new(4, 1, 4),
			CFrame.lookAt(spawnAt, Vector3.new(O.X, spawnAt.Y, O.Z)),
			COLORS.White,
			spawnFolder,
			{
				Transparency = 1,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
			}
		)
	end
end

-- Mascot placeholder: a noodle hanging from chopsticks over the middle, googly eyes and a chef hat. Its
-- face is +Z; each client turns it about the bowl's axis to face its own player.
-- Nothing collides: it is scenery, never a platform. Every part is a child of the Model, so a weekly skin
-- swaps the whole Model.
local mascot = Instance.new("Model")
mascot.Name = "Mascot"
mascot:SetAttribute("ThemeId", "Noodle")
mascot.Parent = arena
local hangTop = O + Vector3.new(0, 24, 0) -- low enough to be in frame from the platforms during the warning
local strand = 2.4
-- An S-curve: alternate kinks so the shape reads from the front.
for k = 0, 3 do -- ends about 5 studs over the centre tofu
	local kink = math.sin(k * 1.1) * 3
	local p = part(
		`Noodle{k}`,
		Vector3.new(strand, strand, strand),
		CFrame.new(hangTop + Vector3.new(kink, -k * 2.2, 0)),
		COLORS.Noodle,
		mascot,
		DECOR
	)
	p.Shape = Enum.PartType.Ball
end
local headAt = hangTop + Vector3.new(0, 2.6, 0)
local head = part("Head", Vector3.new(6, 6, 6), CFrame.new(headAt), COLORS.Noodle, mascot, DECOR)
head.Shape = Enum.PartType.Ball
for side = -1, 1, 2 do
	local eyeAt = headAt + Vector3.new(side * 1.5, 0.8, 2.4)
	local eye = part(`Eye{side}`, Vector3.new(2.4, 2.4, 2.4), CFrame.new(eyeAt), COLORS.White, mascot, DECOR)
	eye.Shape = Enum.PartType.Ball
	local pupil = part(
		`Pupil{side}`,
		Vector3.new(1.1, 1.1, 1.1),
		CFrame.new(eyeAt + Vector3.new(side * 0.3, -0.3, 1)),
		COLORS.Ink,
		mascot,
		DECOR
	)
	pupil.Shape = Enum.PartType.Ball
end
local hatBand = part(
	"HatBand",
	Vector3.new(1.4, 5, 5),
	CFrame.new(headAt + Vector3.new(0, 3.2, 0)) * UPRIGHT,
	COLORS.White,
	mascot,
	DECOR
)
hatBand.Shape = Enum.PartType.Cylinder
local hatTop =
	part("HatTop", Vector3.new(6, 6, 6), CFrame.new(headAt + Vector3.new(0, 5.4, 0)), COLORS.White, mascot, DECOR)
hatTop.Shape = Enum.PartType.Ball
for side = -1, 1, 2 do
	-- Chopsticks lean in from the rim behind the face (+Z) and pinch the noodle under the hat.
	local from = O + Vector3.new(side * 2, LAYOUT.rimHeight + 2, -(LAYOUT.innerRadius + 6))
	local to = headAt + Vector3.new(side * 0.8, 4, 0)
	local length = (to - from).Magnitude + 6
	local stick = part(
		`Chopstick{side}`,
		Vector3.new(length, 1.2, 1.2),
		CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(0, math.rad(90), 0),
		COLORS.Chopstick,
		mascot,
		DECOR
	)
	stick.Shape = Enum.PartType.Cylinder
end
for _, p in mascot:GetDescendants() do
	if p:IsA("BasePart") then
		p.CastShadow = false
	end
end
mascot.PrimaryPart = head

-- Performance (#138 rule: each builder's last block). The bowl's walls, band and rim still collide, but
-- nothing listens for their touches and they are big shadow casters over the soup, so both are off.
-- Platforms, the floor and the soup keep their settings (the server reads platforms by position).
for _, p in walls:GetChildren() do
	if p:IsA("BasePart") then
		p.CastShadow = false
		p.CanTouch = false
	end
end

arena.PrimaryPart = floor
-- Always streamed in: every client draws the soup and finds the mascot during the round.
arena.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
arena.Parent = arenas
return `Built RisingSoup: {#platformFolder:GetChildren()} platforms, {#spawnFolder:GetChildren()} spawns, soup top {soup.Position.Y + soupHeight / 2}, highest platform +{highest}`
