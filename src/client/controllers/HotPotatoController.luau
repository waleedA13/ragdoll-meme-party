--!strict
-- Hot Potato on the client (#66): who holds the potato, readable with the sound off, and the bang.
-- Reads only what the server sets (#63): RoundState attributes PotatoHolderUserId / PotatoHolder2UserId
-- (0 = nobody), PotatoCycle, PotatoSuddenDeath (all nil when the round isn't running), each player's
-- RoundScore, and Remotes.PotatoExploded(userId). Sends nothing. The fuse is hidden, so nothing here times it.
-- Spec (pure parts): tests/unit/client/HotPotatoController.spec.luau

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local RoundDefinitions = require(ReplicatedStorage.Shared.Round.RoundDefinitions)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local CameraShake = require(script.Parent.Parent.vfx.CameraShake)
local ExplosionBurst = require(script.Parent.Parent.vfx.ExplosionBurst)

local HotPotatoController = {}

local DANGER = Color3.fromRGB(255, 85, 50) -- knockout red-orange (vault: Signature Colour Language)
local INK = Color3.fromRGB(20, 20, 30)
local WIN = Color3.fromRGB(255, 220, 90) -- HUD yellow, the round timer's colour

local SPEED_PER_CYCLE = 0.08
local MAX_CYCLE_SPEED = 1.4
local SUDDEN_DEATH_SPEED = 1.5

-- Every player holding a potato, from the two holder attributes. 0, nil and non-numbers mean nobody.
function HotPotatoController.holderIds(state: Instance): { number }
	local ids = {}
	for _, name in { "PotatoHolderUserId", "PotatoHolder2UserId" } do
		local id = state:GetAttribute(name)
		if typeof(id) == "number" and id ~= 0 and not table.find(ids, id) then
			table.insert(ids, id)
		end
	end
	return ids
end

-- Music PlaybackSpeed: faster each cycle, fastest in sudden death. Never timed to the hidden fuse.
function HotPotatoController.musicSpeed(cycle: any, suddenDeath: any): number
	if suddenDeath == true then
		return SUDDEN_DEATH_SPEED
	end
	if typeof(cycle) ~= "number" or cycle < 1 then
		return 1
	end
	return math.min(1 + SPEED_PER_CYCLE * (cycle - 1), MAX_CYCLE_SPEED)
end

-- The round's theme (#38): music and sound ids. A weekly skin swaps the theme in RoundDefinitions.
local function theme(): Types.RoundTheme?
	for _, def in RoundDefinitions do
		if def.id == "HotPotato" then
			return def.theme
		end
	end
	return nil
end

-- The potato the holder carries. A theme's model (a Group Package placed in Studio at
-- ReplicatedStorage.RoundAssets.<ThemeId>.Potato) wins; otherwise a small one built from parts.
local function potatoModel(state: Instance): Model
	local themeId = state:GetAttribute("ThemeId")
	local assets = ReplicatedStorage:FindFirstChild("RoundAssets")
	local themed = assets and typeof(themeId) == "string" and assets:FindFirstChild(themeId)
	local packaged = themed and themed:FindFirstChild("Potato")
	if packaged and packaged:IsA("Model") and packaged.PrimaryPart then
		return packaged:Clone()
	end

	local model = Instance.new("Model")
	model.Name = "Potato"
	local function part(name: string, size: Vector3, color: Color3, offset: CFrame, material: Enum.Material?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = Enum.PartType.Ball
		p.Size = size
		p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.CFrame = offset
		p.Parent = model
		return p
	end
	local body = part("Body", Vector3.new(2.2, 1.6, 1.6), Color3.fromRGB(196, 140, 70), CFrame.identity)
	-- panicking face: wide eyes on the front (-Z), a small open mouth
	for _, side in { -1, 1 } do
		part("Eye", Vector3.one * 0.55, Color3.new(1, 1, 1), CFrame.new(0.38 * side, 0.2, -0.62))
		part("Pupil", Vector3.one * 0.2, INK, CFrame.new(0.38 * side, 0.22, -0.86))
	end
	part("Mouth", Vector3.new(0.35, 0.4, 0.2), Color3.fromRGB(60, 15, 10), CFrame.new(0, -0.3, -0.74))
	model.PrimaryPart = body
	return model
end

local function quiet(model: Model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			d.CastShadow = false
		end
	end
end

local function weldAll(model: Model, to: BasePart, at: CFrame)
	local primary = model.PrimaryPart :: BasePart
	local base = primary.CFrame
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CFrame = to.CFrame * at * base:ToObjectSpace(d.CFrame)
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = to
			weld.Part1 = d
			weld.Parent = d
		end
	end
end

type Visual = { character: Model, instances: { Instance } }

-- Potato held above the head (seen from any side, also from behind by the holder's own camera), a red outline, and a big marker over the head, visible through walls.
local function decorate(character: Model, state: Instance): { Instance }
	local made: { Instance } = {}
	local torso = (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")) :: BasePart?
	local head = character:FindFirstChild("Head") :: BasePart? -- lihfolk-ignore: findfirstchild-chain (nil-checked below)
	if torso then
		local potato = potatoModel(state)
		quiet(potato)
		weldAll(potato, torso, CFrame.new(0, 3.4, -0.4) * CFrame.Angles(0, math.pi, 0))
		potato.Parent = character
		table.insert(made, potato)
	end

	local highlight = Instance.new("Highlight")
	highlight.Name = "PotatoHighlight"
	highlight.FillColor = DANGER
	highlight.FillTransparency = 0.7
	highlight.OutlineColor = DANGER
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Adornee = character
	highlight.Parent = character
	table.insert(made, highlight)

	if head then
		local marker = Instance.new("BillboardGui")
		marker.Name = "PotatoMarker"
		marker.Adornee = head
		marker.AlwaysOnTop = true
		marker.Size = UDim2.fromOffset(150, 70) -- pixels, so it stays readable from across the arena
		marker.StudsOffsetWorldSpace = Vector3.new(0, 5, 0) -- above the potato
		marker.LightInfluence = 0
		marker.ResetOnSpawn = false
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
		text.Text = "HOT!\n▼"
		text.TextScaled = true
		text.TextColor3 = DANGER
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 3
		stroke.Color = INK
		stroke.Parent = text
		text.Parent = marker
		marker.Parent = head
		table.insert(made, marker)
	end
	return made
end

local function label(name: string, parent: Instance, position: UDim2, size: UDim2, maxText: number): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.Position = position
	text.Size = size
	text.BackgroundTransparency = 1
	text.FontFace = Font.fromEnum(Enum.Font.FredokaOne)
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.Visible = false
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = maxText
	limit.MinTextSize = 18
	limit.Parent = text
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = INK
	stroke.Parent = text
	Instance.new("UIScale").Parent = text
	text.Parent = parent
	return text
end

type Hud = { edge: Frame, hold: TextLabel, banner: TextLabel, score: TextLabel }

local function buildHud(playerGui: Instance): Hud
	-- Edge tint draws edge to edge, so it sits in its own gui with no insets and takes no input.
	local edgeGui = Instance.new("ScreenGui")
	edgeGui.Name = "HotPotatoEdge"
	edgeGui.ResetOnSpawn = false
	edgeGui.ScreenInsets = Enum.ScreenInsets.None
	edgeGui.DisplayOrder = 5
	-- Four bars, not a UIStroke: a stroke fades with its frame's BackgroundTransparency, so on an empty frame it never shows.
	local edge = Instance.new("Frame")
	edge.Name = "Edge"
	edge.Size = UDim2.fromScale(1, 1)
	edge.BackgroundTransparency = 1
	edge.Active = false
	edge.Visible = false
	for _, bar in
		{
			{ UDim2.new(1, 0, 0, 14), UDim2.fromScale(0, 0) },
			{ UDim2.new(1, 0, 0, 14), UDim2.new(0, 0, 1, -14) },
			{ UDim2.new(0, 14, 1, 0), UDim2.fromScale(0, 0) },
			{ UDim2.new(0, 14, 1, 0), UDim2.new(1, -14, 0, 0) },
		}
	do
		local f = Instance.new("Frame")
		f.Size = bar[1]
		f.Position = bar[2]
		f.BackgroundColor3 = DANGER
		f.BackgroundTransparency = 0.25
		f.BorderSizePixel = 0
		f.Active = false
		f.Parent = edge
	end
	edge.Parent = edgeGui
	edgeGui.Parent = playerGui

	local gui = Instance.new("ScreenGui")
	gui.Name = "HotPotatoHud"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.DisplayOrder = 6
	local hold = label("YouHaveIt", gui, UDim2.fromScale(0.5, 0.72), UDim2.fromScale(0.8, 0.12), 64)
	hold.Text = "YOU HAVE IT! PASS IT!"
	hold.TextColor3 = DANGER
	local banner = label("Banner", gui, UDim2.fromScale(0.5, 0.32), UDim2.fromScale(0.85, 0.14), 72)
	-- under the round pill (RoundHudController: 8 px down, at most 110 px tall)
	local score = label("Score", gui, UDim2.new(0.5, 0, 0, 140), UDim2.new(0.5, 0, 0, 40), 30)
	score.TextColor3 = WIN
	gui.Parent = playerGui
	return { edge = edge, hold = hold, banner = banner, score = score }
end

local function pop(text: TextLabel)
	local scale = text:FindFirstChildOfClass("UIScale") :: UIScale -- lihfolk-ignore: findfirstchild-chain (label() always adds it)
	if GuiService.ReducedMotionEnabled then
		scale.Scale = 1
		return
	end
	scale.Scale = 0.6
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
end

local function groundUnder(root: BasePart): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local characters = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(characters, p.Character)
		end
	end
	params.FilterDescendantsInstances = characters
	local hit = Workspace:Raycast(root.Position, Vector3.new(0, -40, 0), params)
	return if hit then hit.Position else root.Position - Vector3.new(0, 3, 0)
end

local function sound(id: number?, parent: Instance, looped: boolean): Sound?
	if not id then
		return nil -- the theme has no sound yet; never guess an id
	end
	local s = Instance.new("Sound")
	s.SoundId = `rbxassetid://{id}`
	s.Looped = looped
	s.Parent = parent
	return s
end

function HotPotatoController.start()
	-- Connect PotatoExploded now: Roblox queues remote events with no listener and would replay old bangs later.
	local queued: { number } = {}
	local onBang: ((userId: number) -> ())? = nil
	Remotes.PotatoExploded.OnClientEvent:Connect(function(userId: any)
		if typeof(userId) ~= "number" then
			return
		end
		if onBang then
			onBang(userId)
		else
			table.insert(queued, userId)
		end
	end)

	task.spawn(function()
		local localPlayer = Players.LocalPlayer :: Player
		local state = ReplicatedStorage:WaitForChild("RoundState") :: Folder
		local hud = buildHud(localPlayer:WaitForChild("PlayerGui"))
		local visuals: { [number]: Visual } = {}
		local music: Sound? = nil
		local bannerToken = 0
		local holding = false

		local function showBanner(text: string, color: Color3, seconds: number)
			bannerToken += 1
			local token = bannerToken
			hud.banner.Text = text
			hud.banner.TextColor3 = color
			hud.banner.Visible = true
			pop(hud.banner)
			task.delay(seconds, function()
				if bannerToken == token then
					hud.banner.Visible = false
				end
			end)
		end

		local function clearVisual(userId: number)
			local v = visuals[userId]
			if v then
				for _, inst in v.instances do
					inst:Destroy()
				end
				visuals[userId] = nil
			end
		end

		local function refreshHolders()
			local running = state:GetAttribute("PotatoCycle") ~= nil
			local ids: { number } = if running then HotPotatoController.holderIds(state) else {}
			for userId in visuals do
				if not table.find(ids, userId) then
					clearVisual(userId)
				end
			end
			for _, userId in ids do
				local player = Players:GetPlayerByUserId(userId)
				local character = player and player.Character
				local v: Visual? = visuals[userId]
				if v and v.character ~= character then
					clearVisual(userId)
					v = nil
				end
				if character and not v then
					visuals[userId] = { character = character, instances = decorate(character, state) }
				end
			end

			local wasHolding = holding
			holding = table.find(ids, localPlayer.UserId) ~= nil
			hud.edge.Visible = holding
			hud.hold.Visible = holding
			if holding and not wasHolding then
				pop(hud.hold)
			elseif wasHolding and not holding and #ids > 0 then
				showBanner("PASSED!", Color3.new(1, 1, 1), 1) -- someone else has it now, so it was a pass
			end
		end

		-- Best of 3 (a round that started with 2 players): both players' points under the round pill.
		local function refreshScore()
			local inRound = {}
			if state:GetAttribute("PotatoCycle") ~= nil then
				for _, p in Players:GetPlayers() do
					if p:GetAttribute("RoundStatus") ~= nil then
						table.insert(inRound, p)
					end
				end
			end
			if #inRound ~= 2 then
				hud.score.Visible = false
				return
			end
			-- you first, so the score reads the same way on both screens' left side
			if inRound[2] == localPlayer then
				inRound[1], inRound[2] = inRound[2], inRound[1]
			end
			local function points(p: Player): number
				local s = p:GetAttribute("RoundScore")
				return if typeof(s) == "number" then s else 0
			end
			hud.score.Text =
				`{inRound[1].DisplayName} {points(inRound[1])} - {points(inRound[2])} {inRound[2].DisplayName}`
			hud.score.Visible = true
		end

		local function refreshMusic()
			local cycle = state:GetAttribute("PotatoCycle")
			if cycle == nil then
				if music then
					music:Destroy()
					music = nil
				end
				return
			end
			if not music then
				local t = theme()
				music = sound(t and t.musicId, SoundService, true)
				if music then
					music:Play()
				end
			end
			if music then
				music.PlaybackSpeed = HotPotatoController.musicSpeed(cycle, state:GetAttribute("PotatoSuddenDeath"))
			end
		end

		local function refreshAll()
			refreshHolders()
			refreshScore()
			refreshMusic()
		end

		local function bang(userId: number)
			if state:GetAttribute("PotatoCycle") == nil then
				return -- a stale bang from a round that already stopped
			end
			local player = Players:GetPlayerByUserId(userId)
			local character = player and player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart? -- lihfolk-ignore: findfirstchild-chain (nil-checked below)
			if root then
				local at = groundUnder(root)
				ExplosionBurst.play(at, { important = player == localPlayer })
				CameraShake.shake(0.35, 0.3, { position = at })
				local t = theme()
				local boom = sound(t and t.sfxIds and t.sfxIds.Explosion, Workspace.Terrain, false)
				if boom then
					local att = Instance.new("Attachment")
					att.WorldPosition = at
					att.Parent = Workspace.Terrain
					boom.Parent = att
					boom.RollOffMode = Enum.RollOffMode.InverseTapered
					boom.RollOffMinDistance = 30
					boom.RollOffMaxDistance = 450
					boom.Ended:Once(function()
						att:Destroy()
					end)
					boom:Play()
				end
			end
			local name = if player == localPlayer then "YOU" else (player and player.DisplayName or "SOMEONE")
			showBanner(`{string.upper(name)} EXPLODED!`, DANGER, 2)
		end
		onBang = bang
		for _, userId in queued do
			bang(userId)
		end
		table.clear(queued)

		state:GetAttributeChangedSignal("PotatoHolderUserId"):Connect(refreshHolders)
		state:GetAttributeChangedSignal("PotatoHolder2UserId"):Connect(refreshHolders)
		state:GetAttributeChangedSignal("PotatoCycle"):Connect(refreshAll)
		state:GetAttributeChangedSignal("PotatoSuddenDeath"):Connect(function()
			refreshMusic()
			if state:GetAttribute("PotatoSuddenDeath") == true then
				showBanner("SUDDEN DEATH", DANGER, 2.5)
			end
		end)

		local function watch(player: Player)
			player:GetAttributeChangedSignal("RoundScore"):Connect(refreshScore)
			player:GetAttributeChangedSignal("RoundStatus"):Connect(refreshScore)
			-- a holder's new character (respawn) gets the potato back
			player.CharacterAdded:Connect(function()
				task.defer(refreshHolders)
			end)
		end
		for _, p in Players:GetPlayers() do
			watch(p)
		end
		Players.PlayerAdded:Connect(watch)
		Players.PlayerRemoving:Connect(function(player)
			clearVisual(player.UserId)
			task.defer(refreshScore)
		end)

		refreshAll() -- joining mid-round
	end)
end

return HotPotatoController
