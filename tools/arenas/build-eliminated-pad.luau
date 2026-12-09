--!strict
--[[
	Eliminated pad builder (issue #43).

	Run this in Studio's command bar in any place, including RMP – Test. It (re)builds
	Workspace.Arenas.Shared.EliminatedPad, where EliminationService sends knocked-out players.
	A rerun wipes hand edits, so make lasting changes here. After building it in RMP – Test, convert
	EliminatedPad to a Group Package (right-click → Convert to Package, owner Risotto Games) so every
	round reuses the same pad; after a rerun, publish the package again.

	What EliminationService (#42) needs:
	  - EliminatedPad is a BasePart (the floor). Walls and the sign are its children.
	  - Players stand in rows of 4, 4 studs apart, 4 studs above the floor, rows alternating either side of
	    the centre, facing the floor's LookVector. Anyone 4 studs past the floor's edge is sent back, so the
	    walls sit on the edge and nobody walks off.
	All original geometry; no assets from the toolbox.
]]

local Players = game:GetService("Players")

local LAYOUT = {
	-- Beside the Slip-and-Slide course (it runs along +Z from 0, 180, 300) and level with its middle,
	-- facing it, so a player who never turns the camera still watches the round.
	position = Vector3.new(90, 150, 450),
	faceToward = Vector3.new(0, 150, 450),
	width = 24, -- across the rows (4 players, plus room at the sides)
	thickness = 2,
	-- Measured in Studio (default jump): a jump lifts the feet about 8.4 studs, so 7-stud walls were
	-- jumped onto and over. From another player's head the feet reach about 13.8. 16 clears both.
	wallHeight = 16,
}

local FLOOR_COLOR = Color3.fromRGB(45, 45, 70)
local STRIPE_COLOR = Color3.fromRGB(255, 220, 90) -- HUD yellow
local DANGER = Color3.fromRGB(255, 85, 50) -- knockout red-orange (vault: Signature Colour Language)

local function folderIn(parent: Instance, name: string): Instance
	local existing = parent:FindFirstChild(name)
	if existing then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

local shared = folderIn(folderIn(workspace, "Arenas"), "Shared")
local old = shared:FindFirstChild("EliminatedPad")
if old then
	old:Destroy()
end

-- Same sizing as EliminationService's placeholder: deep enough for a full server.
local rows = math.ceil(math.max(Players.MaxPlayers, 1) / 4)
local depth = math.max(24, rows * 4 + 8)

local floor = Instance.new("Part")
floor.Name = "EliminatedPad"
floor.Size = Vector3.new(LAYOUT.width, LAYOUT.thickness, depth)
floor.CFrame = CFrame.lookAt(LAYOUT.position, LAYOUT.faceToward)
floor.Anchored = true
floor.Color = FLOOR_COLOR
floor.Material = Enum.Material.SmoothPlastic
floor.TopSurface = Enum.SurfaceType.Smooth
floor.BottomSurface = Enum.SurfaceType.Smooth

local function child(name: string, size: Vector3, offset: CFrame, color: Color3, props: { [string]: any }?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = floor.CFrame * offset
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
	p.Parent = floor
	return p
end

local W, D, T, H = LAYOUT.width, depth, LAYOUT.thickness, LAYOUT.wallHeight
local wallY = T / 2 + H / 2
local glass = { Material = Enum.Material.Glass, Transparency = 0.6 }

-- Clear walls on every edge: they keep players on the pad without blocking the view.
child("WallFront", Vector3.new(W, H, 1), CFrame.new(0, wallY, -D / 2 + 0.5), Color3.new(1, 1, 1), glass)
child("WallBack", Vector3.new(W, H, 1), CFrame.new(0, wallY, D / 2 - 0.5), Color3.new(1, 1, 1), glass)
child("WallLeft", Vector3.new(1, H, D), CFrame.new(-W / 2 + 0.5, wallY, 0), Color3.new(1, 1, 1), glass)
child("WallRight", Vector3.new(1, H, D), CFrame.new(W / 2 - 0.5, wallY, 0), Color3.new(1, 1, 1), glass)

-- Solid top rails, so the walls read as walls on a phone screen.
local rail = { Material = Enum.Material.SmoothPlastic, CanCollide = false }
child("RailFront", Vector3.new(W, 0.6, 1.2), CFrame.new(0, T / 2 + H, -D / 2 + 0.5), STRIPE_COLOR, rail)
child("RailBack", Vector3.new(W, 0.6, 1.2), CFrame.new(0, T / 2 + H, D / 2 - 0.5), STRIPE_COLOR, rail)
child("RailLeft", Vector3.new(1.2, 0.6, D), CFrame.new(-W / 2 + 0.5, T / 2 + H, 0), STRIPE_COLOR, rail)
child("RailRight", Vector3.new(1.2, 0.6, D), CFrame.new(W / 2 - 0.5, T / 2 + H, 0), STRIPE_COLOR, rail)

-- Hazard stripes along the floor's long edges.
local stripe = { CanCollide = false, CanQuery = false, CanTouch = false }
child("StripeLeft", Vector3.new(1.5, 0.1, D - 2), CFrame.new(-W / 2 + 2, T / 2 + 0.05, 0), DANGER, stripe)
child("StripeRight", Vector3.new(1.5, 0.1, D - 2), CFrame.new(W / 2 - 2, T / 2 + 0.05, 0), DANGER, stripe)

-- "OUT!" sign hanging under the front edge, facing the course, so the pad reads in a clip.
local sign = child("Sign", Vector3.new(W - 4, 5, 0.6), CFrame.new(0, -T / 2 - 3, -D / 2 + 0.3), DANGER, stripe)
local gui = Instance.new("SurfaceGui")
gui.Face = Enum.NormalId.Front
gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
gui.PixelsPerStud = 40
gui.LightInfluence = 0
gui.Parent = sign
local label = Instance.new("TextLabel")
label.Size = UDim2.fromScale(1, 1)
label.BackgroundTransparency = 1
label.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
label.Text = "OUT!"
label.TextColor3 = Color3.new(1, 1, 1)
label.TextScaled = true
label.Parent = gui

-- Performance pass (#138): plain Parts only, so CollisionFidelity and RenderFidelity don't apply. Everything on the
-- pad except the floor is thin, see-through or flat on the floor: no shadows, and no Touched events (nothing listens).
-- The glass walls still collide; the floor (what EliminationService reads) keeps its defaults.
-- Tagged parts are left alone (something reads them), and a count that doesn't match is warned about, never
-- asserted: the old pad is already gone here.
local padParts = 0
for _, p in floor:GetChildren() do
	if p:IsA("BasePart") then
		if #p:GetTags() > 0 then
			warn(`[build-eliminated-pad] {p.Name} is tagged: left as is`)
			continue
		end
		p.CastShadow = false
		p.CanTouch = false
		padParts += 1
	end
end
if padParts ~= 11 then -- 4 walls, 4 rails, 2 stripes, the sign
	warn(`[build-eliminated-pad] performance pass: expected 11 pad parts, found {padParts}`)
end

-- Screenshot pass (#139): the pad stands on a pillar down to the sea (the Slip-and-Slide builder's, top at
-- y 0.6) instead of floating, and diamond pennants hang on the long walls so a knockout frame reads as a
-- party, not a cage. Decoration only: collision, touch, query and shadows off, rebuilt with the pad.
do
	local PILLAR = Color3.fromRGB(150, 172, 196) -- the course's stilts
	local PENNANTS = { Color3.fromRGB(70, 170, 175), Color3.fromRGB(160, 120, 190) } -- teal and lilac
	local deco = { CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false }
	local pillarHeight = LAYOUT.position.Y - T / 2
	local upright = CFrame.Angles(0, 0, math.rad(90)) -- a Cylinder's axis (X) pointing up
	local pillar = child(
		"Pillar",
		Vector3.new(pillarHeight, 8, 8),
		CFrame.new(0, -T / 2 - pillarHeight / 2, 0) * upright,
		PILLAR,
		deco
	)
	pillar.Shape = Enum.PartType.Cylinder
	local collar = child("Collar", Vector3.new(3, 16, 16), CFrame.new(0, -T / 2 - 1.5, 0) * upright, PILLAR, deco)
	collar.Shape = Enum.PartType.Cylinder
	local perSide = 6
	for side = -1, 1, 2 do
		for i = 1, perSide do
			local z = -D / 2 + D * (i - 0.5) / perSide
			local at = CFrame.new(side * (W / 2 + 0.2), T / 2 + H - 1.4, z) * CFrame.Angles(math.rad(45), 0, 0)
			child(`Pennant{side}_{i}`, Vector3.new(0.2, 1.4, 1.4), at, PENNANTS[i % 2 + 1], deco)
		end
	end
end

floor.Parent = shared
print(`[build-eliminated-pad] built {floor:GetFullName()} ({W} x {D}, room for {rows * 4} players)`)
