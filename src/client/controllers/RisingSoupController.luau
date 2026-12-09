--!strict
-- Rising Soup on the client (#67). Reads the server's contract (#64), no remotes:
--   RoundState.RoundId == "RisingSoup", RoundState.SoupLevel (the level a rise goes to, set when it starts),
--   RoundState.SoupNextRiseAt (server time), Player.RoundStatus, Workspace.Arenas.RisingSoup.Soup.
-- Draws:
--   * a local copy of the soup that follows SoupLevel smoothly (the replicated part is hidden locally),
--     sloshes when a rise lands, steams, and glows;
--   * the rise warning, wordless: the surface pulses faster and shifts to danger red-orange, bubbles pop on
--     each second, the mascot hops, and a big bowl-and-arrow icon bounces with three countdown pips;
--   * the souped beat for the local player: splash (SoupSplash), screen flash, camera shake, FOV punch and a
--     bouncy "SOUPED!" card with a soup drip, which hands over to SpectateController's ELIMINATED banner
--     (#43) as soon as RoundStatus turns "Eliminated"; and a smaller splash when anyone else goes under.
-- Theme hooks (#38): sounds come from the round theme's sfxIds ("SoupWarn", "SoupRise", "SoupSplash"), and
-- the mascot is whatever Model is named "Mascot" in the arena. Tuning: Shared.Soup.SoupFxConfig.
-- Pure rules: Shared.Soup.SoupView.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local CameraShake = require(script.Parent.Parent.vfx.CameraShake)
local Config = require(ReplicatedStorage.Shared.Config)
local HitStop = require(script.Parent.Parent.vfx.HitStop)
local RoundDefinitions = require(ReplicatedStorage.Shared.Round.RoundDefinitions)
local SoupFxConfig = require(ReplicatedStorage.Shared.Soup.SoupFxConfig)
local SoupSplash = require(script.Parent.Parent.vfx.SoupSplash)
local SoupView = require(ReplicatedStorage.Shared.Soup.SoupView)
local UiKit = require(script.Parent.Parent.ui.UiKit)
local VfxCore = require(script.Parent.Parent.vfx.VfxCore)

local ROUND_ID = "RisingSoup"
local RISE_SECONDS = Config.RisingSoup.RiseSeconds
local FX = SoupFxConfig
local BACK_OUT = TweenInfo.new(FX.Screen.InSeconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local QUICK_IN = TweenInfo.new(FX.Screen.OutSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local RisingSoupController = {}

local localPlayer = Players.LocalPlayer
local state: Instance -- ReplicatedStorage.RoundState, set in start

-- The running round's view. `soup` is nil when it isn't running.
local soup: BasePart? = nil
local folder: Folder? = nil
local surface: BasePart
local skin: Part
local bubbles: ParticleEmitter
local base = CFrame.identity -- the soup part's CFrame with its top at Y = 0
local fromLevel, toLevel, riseStartedAt = 0, 0, -math.huge
local seenNext: number? = nil -- SoupNextRiseAt as of the last frame: the start of the rise that's arriving
local shownLevel = math.huge
local lastBeat: number? = nil
local pulsePhase = 0
local soupedAt: number? = nil -- os.clock() of the local splash
local eliminatedAt: number? = nil -- seconds after the splash
local screenState: SoupView.ScreenState = "Hidden"
local splashed: { [Player]: boolean } = {}
local otherCheckIn = 0
local mascot: Model? = nil
local mascotHome = CFrame.identity -- turned to face the local player
local mascotBuilt = CFrame.identity -- as the arena placed it
local mascotHopAt = -math.huge
local connections: { RBXScriptConnection } = {}

-- UI (built once)
local gui: ScreenGui
local edgeGui: ScreenGui -- full-bleed layer: flash and drip, no interactive parts
local warnIcon: Frame
local warnScale: UIScale
local pips: { Frame } = {}
local card: Frame
local cardScale: UIScale
local drip: Frame
local flash: Frame

local function reducedMotion(): boolean
	return GuiService.ReducedMotionEnabled or VfxCore.Settings.reducedMotion
end

local function phone(): boolean
	return VfxCore.Settings.maxLiveParticles < Config.Vfx.MaxLiveParticles
end

local function playThemeSound(name: string)
	local id = SoupView.themeSound(RoundDefinitions :: any, state:GetAttribute("ThemeId") :: string?, name)
	if id then
		local sound = Instance.new("Sound")
		sound.SoundId = `rbxassetid://{id}`
		sound.Parent = SoundService
		sound:Play()
		sound.Ended:Once(function()
			sound:Destroy()
		end)
	end
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function topOf(part: BasePart): number -- same as the server's: the top of the world bounding box
	local cf, size = part.CFrame, part.Size
	local half = math.abs(cf.RightVector.Y) * size.X
		+ math.abs(cf.UpVector.Y) * size.Y
		+ math.abs(cf.LookVector.Y) * size.Z
	return part.Position.Y + half / 2
end

local function glyph(name: string, parent: Instance, text: string, maxSize: number): TextLabel
	local label = UiKit.label(name, parent, maxSize)
	label.Text = text
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	return label
end

local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "RisingSoup"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	edgeGui = Instance.new("ScreenGui")
	edgeGui.Name = "RisingSoupEdge"
	edgeGui.ResetOnSpawn = false
	edgeGui.ScreenInsets = Enum.ScreenInsets.None
	edgeGui.DisplayOrder = -1

	-- Warning: a big bowl with a red-orange up arrow, under the round HUD pill, and three pips that empty.
	warnIcon = Instance.new("Frame")
	warnIcon.Name = "Warning"
	warnIcon.BackgroundTransparency = 1
	warnIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	warnIcon.Position = UDim2.fromScale(0.5, 0.27)
	warnIcon.Size = UDim2.fromScale(0.16, 0.16)
	warnIcon.Visible = false
	warnIcon.Parent = gui
	Instance.new("UIAspectRatioConstraint").Parent = warnIcon
	local minSize = Instance.new("UISizeConstraint")
	minSize.MinSize = Vector2.new(80, 80)
	minSize.Parent = warnIcon
	warnScale = Instance.new("UIScale")
	warnScale.Parent = warnIcon
	local bowl = glyph("Bowl", warnIcon, "🍜", 120)
	bowl.Position = UDim2.fromScale(0.5, 0.5)
	bowl.Size = UDim2.fromScale(0.8, 0.8)
	local arrow = glyph("Arrow", warnIcon, "⬆", 90)
	arrow.TextColor3 = UiKit.Colors.Danger
	arrow.Position = UDim2.fromScale(0.88, 0.2)
	arrow.Size = UDim2.fromScale(0.5, 0.5)
	for i = 1, 3 do
		local pip = Instance.new("Frame")
		pip.Name = `Pip{i}`
		pip.AnchorPoint = Vector2.new(0.5, 0)
		pip.Position = UDim2.fromScale(0.5 + (i - 2) * 0.24, 1)
		pip.Size = UDim2.fromScale(0.16, 0.16)
		pip.BackgroundColor3 = UiKit.Colors.Danger
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = pip
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = UiKit.OUTLINE
		stroke.Color = UiKit.Colors.Ink
		stroke.Parent = pip
		pip.Parent = warnIcon
		pips[i] = pip
	end

	-- Souped card: the bowl and one big word (for clips; the bowl carries it for players who can't read).
	card = Instance.new("Frame")
	card.Name = "Souped"
	card.BackgroundTransparency = 1
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.36)
	card.Size = UDim2.fromScale(0.7, 0.34)
	card.Visible = false
	card.Parent = gui
	cardScale = Instance.new("UIScale")
	cardScale.Parent = card
	local cardBowl = glyph("Bowl", card, "🍜", 140)
	cardBowl.Position = UDim2.fromScale(0.5, 0.28)
	cardBowl.Size = UDim2.fromScale(0.4, 0.56)
	local word = glyph("Word", card, "SOUPED!", 110)
	word.TextColor3 = FX.Surface.Broth
	word.Position = UDim2.fromScale(0.5, 0.78)
	word.Size = UDim2.fromScale(1, 0.44)

	-- Drip: a band of broth that slides down from the top edge with round drips hanging off it.
	drip = Instance.new("Frame")
	drip.Name = "Drip"
	drip.BackgroundColor3 = FX.Surface.Broth
	drip.BorderSizePixel = 0
	drip.Size = UDim2.fromScale(1, 0.12)
	drip.Position = UDim2.fromScale(0, -0.3)
	drip.Visible = false
	drip.Parent = edgeGui
	for i = 0, 8 do
		local blob = Instance.new("Frame")
		blob.BackgroundColor3 = FX.Surface.Broth
		blob.BorderSizePixel = 0
		blob.AnchorPoint = Vector2.new(0.5, 0.5)
		blob.Position = UDim2.fromScale(i / 8, 1)
		blob.Size = UDim2.fromScale(0.05 + (i % 3) * 0.02, 0.6 + (i % 2) * 0.5)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = blob
		blob.Parent = drip
	end
	flash = Instance.new("Frame")
	flash.Name = "Flash"
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 1
	flash.Size = UDim2.fromScale(1, 1)
	flash.Parent = edgeGui

	local playerGui = localPlayer:WaitForChild("PlayerGui")
	edgeGui.Parent = playerGui
	gui.Parent = playerGui
end

local function moveSurface(level: number)
	if math.abs(level - shownLevel) < 1e-3 then
		return -- nothing moved: no write, no render update
	end
	shownLevel = level
	local cf = base + Vector3.new(0, level, 0)
	Workspace:BulkMoveTo(
		{ surface, skin },
		{ cf, CFrame.new(cf.X, level + skin.Size.X / 2, cf.Z) * CFrame.Angles(0, 0, math.rad(90)) },
		Enum.BulkMoveMode.FireCFrameChanged
	)
end

local function popIcon()
	if reducedMotion() then
		return
	end
	warnScale.Scale = FX.Warning.IconBounce
	TweenService:Create(warnScale, BACK_OUT, { Scale = 1 }):Play()
end

-- Turns the mascot about the bowl's vertical axis so its face (+Z) looks at the local player.
local function faceLocalPlayer()
	local model, root = mascot, rootOf(localPlayer)
	if model and root then
		local to = root.Position - mascotBuilt.Position
		mascotHome = CFrame.new(mascotBuilt.Position)
			* CFrame.Angles(0, math.atan2(to.X, to.Z), 0)
			* mascotBuilt.Rotation
		model:PivotTo(mascotHome)
	end
end

local function onBeat(beat: number)
	for i, pip in pips do
		pip.BackgroundTransparency = if i <= beat then 0 else 0.8
	end
	popIcon()
	if beat == 3 then
		faceLocalPlayer()
	end
	local count = math.max(1, math.floor(FX.Warning.BubblesPerBeat * VfxCore.Settings.quality + 0.5))
	bubbles:Emit(count)
	mascotHopAt = os.clock()
	playThemeSound("SoupWarn")
end

local function setWarning(progress: number?, now: number, dt: number)
	if not progress then
		if lastBeat then
			lastBeat = nil
			warnIcon.Visible = false
			surface.Color = FX.Surface.Broth
			skin.Color = FX.Surface.Broth
			skin.Transparency = FX.Surface.GlowTransparency
		end
		return
	end
	local hz = FX.Warning.PulseHz + (FX.Warning.PulseHzEnd - FX.Warning.PulseHz) * progress
	pulsePhase = (pulsePhase + dt * hz) % 1
	local pulse = 0.5 + 0.5 * math.sin(pulsePhase * 2 * math.pi)
	skin.Color = SoupView.tint(progress, FX.Surface)
	skin.Transparency = FX.Surface.GlowTransparency - (FX.Surface.GlowTransparency - 0.15) * pulse
	surface.Color = SoupView.tint(progress * 0.6, FX.Surface)
	warnIcon.Visible = soupedAt == nil -- out of the round: the souped card owns the screen
	local beat = SoupView.beat(now, seenNext :: number)
	if beat ~= lastBeat then
		lastBeat = beat
		onBeat(beat)
	end
end

local function stepMascot()
	local model = mascot
	if not model then
		return
	end
	local u = (os.clock() - mascotHopAt) / FX.Mascot.HopSeconds
	if u >= 0 and u <= 1.05 then
		local lift = if reducedMotion() then 0 else FX.Mascot.Hop * math.sin(math.min(u, 1) * math.pi)
		model:PivotTo(mascotHome + Vector3.new(0, lift, 0))
	end
end

local function showScreen(new: SoupView.ScreenState)
	if new == screenState then
		return
	end
	screenState = new
	if new == "In" then
		card.Visible, drip.Visible = true, true
		warnIcon.Visible = false
		cardScale.Scale = if reducedMotion() then 1 else 0.3
		card.Rotation = if reducedMotion() then 0 else -10
		TweenService:Create(cardScale, BACK_OUT, { Scale = 1 }):Play()
		TweenService:Create(card, BACK_OUT, { Rotation = 0 }):Play()
		drip.Position = UDim2.fromScale(0, -0.3)
		TweenService:Create(drip, BACK_OUT, { Position = UDim2.fromScale(0, 0) }):Play()
	elseif new == "Out" then
		TweenService:Create(cardScale, QUICK_IN, { Scale = 0 }):Play()
		TweenService:Create(drip, QUICK_IN, { Position = UDim2.fromScale(0, -0.3) }):Play()
	elseif new == "Hidden" then
		card.Visible, drip.Visible = false, false
	end
end

local function souped(position: Vector3, level: number)
	soupedAt = os.clock()
	SoupSplash.play(Vector3.new(position.X, level, position.Z), true)
	flash.BackgroundTransparency = 0.3
	TweenService:Create(flash, TweenInfo.new(FX.Splash.FlashSeconds), { BackgroundTransparency = 1 }):Play()
	playThemeSound("SoupSplash")
	local camera = Workspace.CurrentCamera
	if camera and not reducedMotion() then
		CameraShake.shake(FX.Splash.Shake, FX.Splash.ShakeSeconds)
		local fov = camera.FieldOfView
		camera.FieldOfView = fov - FX.Splash.FovPunch
		TweenService:Create(camera, TweenInfo.new(FX.Splash.FovSeconds, Enum.EasingStyle.Back), { FieldOfView = fov })
			:Play()
	end
end

-- Someone else went under: a smaller splash, and a short freeze on their character only (a freeze on your
-- own character replicates to everyone, vault I-171).
local function checkOthers(level: number)
	local camera = Workspace.CurrentCamera
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if
			player ~= localPlayer
			and root
			and not splashed[player]
			and player:GetAttribute("RoundStatus") == "Alive"
		then
			if SoupView.isSouped(root.Position.Y, level) then
				splashed[player] = true
				SoupSplash.play(Vector3.new(root.Position.X, level, root.Position.Z), false)
				local animator = root.Parent and root.Parent:FindFirstChildWhichIsA("Animator", true)
				local near = camera and (camera.CFrame.Position - root.Position).Magnitude <= Config.Vfx.CullDistance
				if animator and near then
					HitStop.freeze(animator, FX.Splash.OtherHitStop)
				end
			end
		end
	end
end

local function step(dt: number)
	local now = Workspace:GetServerTimeNow()
	local level = SoupView.levelAt(fromLevel, toLevel, riseStartedAt, now, RISE_SECONDS)
	moveSurface(level + SoupView.slosh(now - riseStartedAt - RISE_SECONDS, FX.Surface))

	local next = state:GetAttribute("SoupNextRiseAt")
	seenNext = if typeof(next) == "number" then next else nil
	setWarning(SoupView.warning(now, seenNext, FX.Warning.Seconds), now, dt)
	stepMascot()

	local root = rootOf(localPlayer)
	if not soupedAt and root and localPlayer:GetAttribute("RoundStatus") == "Alive" then
		if SoupView.isSouped(root.Position.Y, level) then
			souped(root.Position, level)
		end
	end
	otherCheckIn -= dt
	if otherCheckIn <= 0 then
		otherCheckIn = FX.Splash.OtherCheckSeconds
		checkOthers(level)
	end
	showScreen(SoupView.screen(if soupedAt then os.clock() - soupedAt else nil, eliminatedAt, FX.Screen))
end

local function onLevel()
	local new = state:GetAttribute("SoupLevel")
	if typeof(new) ~= "number" or not soup then
		return
	end
	local now = Workspace:GetServerTimeNow()
	fromLevel = SoupView.levelAt(fromLevel, toLevel, riseStartedAt, now, RISE_SECONDS)
	toLevel = new
	riseStartedAt = SoupView.riseStart(seenNext, now, RISE_SECONDS)
	if new > fromLevel then
		mascotHopAt = os.clock()
		playThemeSound("SoupRise")
	end
end

local function stop()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	local part = soup
	if part then
		part.LocalTransparencyModifier = 0
	end
	if mascot then
		mascot:PivotTo(mascotBuilt)
	end
	if folder then
		folder:Destroy()
	end
	soup, folder, mascot = nil, nil, nil
	soupedAt, eliminatedAt, lastBeat, seenNext = nil, nil, nil, nil
	shownLevel = math.huge
	table.clear(splashed)
	warnIcon.Visible = false
	showScreen("Hidden")
end

local function begin(arena: Instance, part: BasePart)
	soup = part
	local top = topOf(part)
	base = part.CFrame - Vector3.new(0, top, 0)
	local level = state:GetAttribute("SoupLevel")
	-- Joined mid-rise: start from where the part is now and finish the rise from there.
	fromLevel, toLevel, riseStartedAt =
		top, if typeof(level) == "number" then level else top, Workspace:GetServerTimeNow()

	local view = Instance.new("Folder")
	view.Name = "RisingSoupView"
	folder = view
	surface = part:Clone()
	surface:ClearAllChildren()
	surface.Name = "SoupSurface"
	surface.Anchored = true
	surface.Parent = view
	part.LocalTransparencyModifier = 1
	local width = math.max(part.Size.Y, part.Size.Z)
	skin = VfxCore.neonPart("SoupSkin", Enum.PartType.Cylinder, FX.Surface.Broth, CFrame.identity, view)
	skin.Size = Vector3.new(0.2, width - 0.5, width - 0.5)
	skin.Transparency = FX.Surface.GlowTransparency
	local cfg = FX.Steam
	VfxCore.newEmitter(skin, {
		Enabled = true,
		Rate = if phone() then cfg.TouchRate else cfg.Rate,
		Lifetime = NumberRange.new(cfg.LifetimeMin, cfg.LifetimeMax),
		EmissionDirection = Enum.NormalId.Right, -- the skin is a Cylinder stood up: its +X is world up
		Speed = NumberRange.new(2, 4),
		Size = VfxCore.ns({ { 0, 3 }, { 1, 9 } }),
		Transparency = VfxCore.ns({ { 0, 1 }, { 0.2, 0.75 }, { 1, 1 } }),
		Color = ColorSequence.new(Color3.fromRGB(255, 248, 235)),
		RotSpeed = NumberRange.new(-20, 20),
	})
	bubbles = VfxCore.newEmitter(skin, {
		EmissionDirection = Enum.NormalId.Right,
		Speed = NumberRange.new(1, 3),
		Lifetime = NumberRange.new(0.3, 0.5),
		Size = VfxCore.ns({ { 0, 0.8 }, { 0.8, 1.6 }, { 1, 0 } }),
		Color = ColorSequence.new(FX.Surface.Danger),
		LightEmission = 0.3,
	})
	view.Parent = Workspace

	local model = arena:FindFirstChild("Mascot")
	if model and model:IsA("Model") then
		mascot = model
		mascotBuilt = model:GetPivot()
		mascotHome = mascotBuilt
		faceLocalPlayer()
	end
	table.insert(connections, RunService.Heartbeat:Connect(step))
	table.insert(connections, state:GetAttributeChangedSignal("SoupLevel"):Connect(onLevel))
	table.insert(
		connections,
		localPlayer:GetAttributeChangedSignal("RoundStatus"):Connect(function()
			if soupedAt and not eliminatedAt and localPlayer:GetAttribute("RoundStatus") == "Eliminated" then
				eliminatedAt = os.clock() - soupedAt
			end
		end)
	)
end

-- Starts the view when a Rising Soup round is running (RoundId and SoupLevel set) and its arena is there,
-- and stops it when the round stops (SoupLevel removed) or another round is picked.
local retrying = false

local function refresh()
	local arenas = Workspace:FindFirstChild("Arenas")
	local arena = arenas and arenas:FindFirstChild(ROUND_ID)
	local part = arena and arena:FindFirstChild("Soup")
	local running = state:GetAttribute("RoundId") == ROUND_ID and typeof(state:GetAttribute("SoupLevel")) == "number"
	if running and arena and part and part:IsA("BasePart") then
		if soup ~= part then
			stop()
			begin(arena, part)
		end
	elseif soup then
		stop()
	end
	if running and not soup and not retrying then
		retrying = true -- the arena hasn't streamed in or been built yet
		task.delay(0.5, function()
			retrying = false
			refresh()
		end)
	end
end

function RisingSoupController.start()
	-- Waits in its own thread, so controllers started after this one don't wait for RoundState.
	task.spawn(function()
		build()
		state = ReplicatedStorage:WaitForChild("RoundState")
		state:GetAttributeChangedSignal("RoundId"):Connect(refresh)
		state:GetAttributeChangedSignal("SoupLevel"):Connect(refresh)
		refresh()
	end)
end

return RisingSoupController
