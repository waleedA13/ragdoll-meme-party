--!strict
--[[
	Ragdoll Bowling arena builder (issue #68).

	Run this in Studio's command bar in any place, including RMP – Test. It creates Workspace.Arenas if it's missing
	and (re)builds Workspace.Arenas.Bowling: the new arena is built first and swapped in at the end, so an error
	midway leaves the old one, and one Ctrl+Z undoes a run. Tweak the numbers in LAYOUT and run it again. A rerun
	wipes hand edits, so make lasting changes here, except the Ball: an existing Ball (for example the Group Package
	made from it: right-click Ball, Convert to Package, owner Risotto Games) is kept and moved into the new arena,
	so a rerun never breaks its package link.

	What BowlingRound (#65) needs:
	  Lane        a BasePart. Its length runs along its own Z (LookVector points from the ball end to the players),
	              its top face is the surface. Players 3 studs past an edge or end, or 6 below the top, are out.
	  BallSpawns  parts across the ball end. A ball starts one radius above one and rolls along the lane.
	  Spawns      parts in a pin triangle at the other end. Players start 4 studs above them, facing the balls,
	              the first player on the front pin.
	  Ball        the googly ball template, cloned for every ball with its welded children. It sits behind the
	              tunnel's back wall, anchored and out of sight (so nobody takes it for the next ball); the server
	              never moves it.
	Tags for the client (#68): BowlingPinEnd on the front pin spot and BowlingBallEnd on the middle ball spawn, so
	CourseCameraController faces players up the lane. Decoration has CanTouch and CastShadow off (#179).
	The players are the pins. Edges glow knockout red-orange (vault: Signature Colour Language) and have no rails:
	off the side or the end is out. All original geometry; no assets from the toolbox.
]]

local LAYOUT = {
	origin = Vector3.new(600, 100, 0), -- the lane's centre; BowlingRound's placeholder uses the same spot
	laneSize = Vector3.new(44, 2, 180),
	ballDiameter = 12, -- 2.4x a standard R15 character, so it reads from the far end on a phone
	ballSpawnZ = -78, -- from the centre, toward the ball end
	ballSpawnX = { -14, -7, 0, 7, 14 },
	pinFrontZ = 50, -- the front pin; rows go back from here
	pinRowGap = 8,
	pinSpacing = 10,
}

local WOOD = Color3.fromRGB(226, 178, 118)
local WOOD_DARK = Color3.fromRGB(150, 96, 52)
local DANGER = Color3.fromRGB(255, 85, 50) -- knockout red-orange
local PANEL = Color3.fromRGB(60, 60, 92) -- UiKit PanelLight
local BACKDROP = Color3.fromRGB(25, 25, 40) -- UiKit Panel
local BALL = Color3.fromRGB(140, 80, 255) -- GooglyBall theme violet (BowlingFxConfig.Colors.Ball)
local INK = Color3.fromRGB(20, 20, 30)
local WHITE = Color3.new(1, 1, 1)

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local CollectionService = game:GetService("CollectionService")

local recording = ChangeHistoryService:TryBeginRecording("Build Bowling arena")

local arenas: Instance? = workspace:FindFirstChild("Arenas")
if not arenas then
	local folder = Instance.new("Folder")
	folder.Name = "Arenas"
	folder.Parent = workspace
	arenas = folder
end
assert(arenas, "Workspace.Arenas is missing")
local old = arenas:FindFirstChild("Bowling")

local arena = Instance.new("Model")
arena.Name = "Bowling"
arena.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- clients always have the lane and the ball end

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
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for key, value in props do
			(p :: any)[key] = value
		end
	end
	p.Parent = parent
	return p
end

local function folder(name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = arena
	return f
end

local decor = { CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }
local solid = { CanTouch = false, CastShadow = false } -- decoration players can still bump into
local marker = { CanCollide = false, CanQuery = false, CanTouch = false, Transparency = 1 }

-- Lane: length along +Z, from the ball end (-Z) to the pins (+Z).
local o = LAYOUT.origin
local size = LAYOUT.laneSize
local lane =
	part("Lane", size, CFrame.lookAt(o, o + Vector3.zAxis), WOOD, arena, { Material = Enum.Material.WoodPlanks })
local top = o.Y + size.Y / 2
local halfW, halfL = size.X / 2, size.Z / 2

-- "Fall off here": a red-orange strip on each edge and a see-through glowing gutter below it that catches nobody.
for _, side in { -1, 1 } do
	local tag = if side < 0 then "L" else "R"
	part(
		`EdgeStripe{tag}`,
		Vector3.new(1.5, 0.1, size.Z),
		CFrame.new(o.X + side * (halfW - 0.75), top + 0.05, o.Z),
		DANGER,
		arena,
		decor
	)
	part(
		`Gutter{tag}`,
		Vector3.new(6, 1, size.Z),
		CFrame.new(o.X + side * (halfW + 3), top - 2.5, o.Z),
		DANGER,
		arena,
		{
			Material = Enum.Material.Neon,
			Transparency = 0.45,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
		}
	)
end
part("EndStripe", Vector3.new(size.X, 0.1, 1.5), CFrame.new(o.X, top + 0.05, o.Z + halfL - 0.75), DANGER, arena, decor)

-- Lane arrows (aiming marks), so the lane reads as a bowling lane from the pins' end.
for i, x in { -12, -6, 0, 6, 12 } do
	local z = o.Z - 20 + math.abs(x) * 0.8
	part(
		`Arrow{i}`,
		Vector3.new(2, 0.1, 2),
		CFrame.new(o.X + x, top + 0.05, z) * CFrame.Angles(0, math.rad(45), 0),
		WOOD_DARK,
		arena,
		decor
	)
end

-- Ball end: a tunnel the balls roll out of, dark inside so the violet ball pops.
local tunnelZ = o.Z - halfL
local archHeight = 22
for _, side in { -1, 1 } do
	part(
		`TunnelPillar{if side < 0 then "L" else "R"}`,
		Vector3.new(4, archHeight, 4),
		CFrame.new(o.X + side * (halfW + 2), top + archHeight / 2, tunnelZ),
		PANEL,
		arena,
		solid
	)
end
local beam = part(
	"TunnelBeam",
	Vector3.new(size.X + 8, 4, 4),
	CFrame.new(o.X, top + archHeight + 2, tunnelZ),
	PANEL,
	arena,
	solid
)
part("TunnelStripe", Vector3.new(size.X + 8.2, 1, 4.2), beam.CFrame, BALL, arena, decor)
part(
	"TunnelBack",
	Vector3.new(size.X + 8, archHeight + 4, 2),
	CFrame.new(o.X, top + (archHeight + 4) / 2, tunnelZ - 4),
	BACKDROP,
	arena,
	solid
)

-- Pit backdrop behind the pins: players launched off the end smack into it and drop out of the round.
part("PitCurtain", Vector3.new(size.X + 40, 34, 2), CFrame.new(o.X, top + 7, o.Z + halfL + 18), BACKDROP, arena, solid)

local ballSpawns = folder("BallSpawns")
for i, x in LAYOUT.ballSpawnX do
	local spawnPart = part(
		`BallSpawn{i}`,
		Vector3.new(2, 1, 2),
		CFrame.new(o.X + x, top + 0.5, o.Z + LAYOUT.ballSpawnZ),
		WHITE,
		ballSpawns,
		marker
	)
	if x == 0 then
		CollectionService:AddTag(spawnPart, "BowlingBallEnd")
	end
end

-- Pin triangle, front pin first: rows of 1, 2, 3 and 4. Each spawn is a white pin spot on the lane.
local spawns = folder("Spawns")
local n = 0
for row = 1, 4 do
	for k = 1, row do
		n += 1
		local x = (k - (row + 1) / 2) * LAYOUT.pinSpacing
		local z = LAYOUT.pinFrontZ + (row - 1) * LAYOUT.pinRowGap
		local spawnPart = part(
			`Spawn{n}`,
			Vector3.new(0.2, 4, 4),
			CFrame.new(o.X + x, top + 0.1, o.Z + z) * CFrame.Angles(0, 0, math.rad(90)),
			WHITE,
			spawns,
			{
				Shape = Enum.PartType.Cylinder,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
			}
		)
		if n == 1 then
			CollectionService:AddTag(spawnPart, "BowlingPinEnd")
		end
	end
end

-- The googly ball template: a violet ball, a googly-eyed face on +Z (toward the players when the server spawns it
-- unrotated on this lane) and three finger holes on the back. 8 parts, no scripts. The server makes its own
-- physics (density 10), so the face parts are massless and don't collide.
local r = LAYOUT.ballDiameter / 2
local ballAt = CFrame.new(o.X, top + r + 1, tunnelZ - 6 - r) -- behind TunnelBack, hidden from the lane
local kept = old and old:FindFirstChild("Ball")
local ball: BasePart
if kept and kept:IsA("BasePart") then
	kept:PivotTo(ballAt)
	kept.Parent = arena
	ball = kept
else
	ball = part("Ball", Vector3.one * LAYOUT.ballDiameter, ballAt, BALL, arena, { Shape = Enum.PartType.Ball })
end
local face =
	{ Anchored = false, CanCollide = false, CanQuery = false, CanTouch = false, Massless = true, CastShadow = false }

-- A disc (a flat Cylinder) on the ball, facing out along `dir` (in the ball's space), shifted in its own plane.
local function disc(name: string, dir: Vector3, out: number, diameter: number, color: Color3, shift: Vector2?)
	local centre = ballAt:PointToWorldSpace(dir.Unit * out)
	local facing = CFrame.lookAt(centre, centre + ballAt:VectorToWorldSpace(dir.Unit))
	local offset = shift or Vector2.zero
	local cf = facing * CFrame.new(offset.X, offset.Y, 0) * CFrame.Angles(0, math.rad(90), 0) -- Cylinder axis is X
	local p = part(name, Vector3.new(0.5, diameter, diameter), cf, color, ball, face)
	p.Shape = Enum.PartType.Cylinder
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = ball
	weld.Part1 = p
	weld.Parent = p
end

local function dress()
	local eyes = {
		{ name = "L", dir = Vector3.new(-0.36, 0.3, 0.88), pupil = Vector2.new(0.7, -0.6) }, -- looking down and in
		{ name = "R", dir = Vector3.new(0.36, 0.3, 0.88), pupil = Vector2.new(0.4, 0.75) }, -- looking up: cross-eyed
	}
	for _, eye in eyes do
		disc(`Eye{eye.name}`, eye.dir, r - 0.1, 4.4, WHITE)
		disc(`Pupil{eye.name}`, eye.dir, r + 0.2, 2, INK, eye.pupil)
	end
	for i, dir in { Vector3.new(-0.3, 0.35, -0.88), Vector3.new(0.3, 0.35, -0.88), Vector3.new(0, -0.1, -1) } do
		disc(`Hole{i}`, dir, r - 0.15, 1.5, INK)
	end
end
if not (kept and kept:IsA("BasePart")) then
	dress()
end

arena.PrimaryPart = lane
-- Swap: the old arena goes only now that the new one is whole.
if old then
	old:Destroy()
end
arena.Parent = arenas
if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
local keptNote = if kept and kept:IsA("BasePart") then " (kept the existing Ball)" else ""
return `Built Bowling: lane at {o}, {#ballSpawns:GetChildren()} ball spawns, {n} pin spawns, ball template {#ball:GetDescendants() // 2 + 1} parts{keptNote}`
