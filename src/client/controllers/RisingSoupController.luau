--!strict
-- Rising Soup on the client (#67). Reads the server's contract (#64), no remotes:
--   RoundState.RoundId == "RisingSoup", RoundState.SoupLevel (the level a rise goes to, set when it starts),
--   RoundState.SoupNextRiseAt (server time), Player.RoundStatus, Workspace.Arenas.RisingSoup.Soup.
-- Draws:
--   * a local copy of the soup that follows SoupLevel smoothly (the replicated part is hidden locally),
--     sloshes when a rise lands, glows, and has floating fat, steam and bubbles from a few vents near you;
--   * the rise warning, wordless: the surface pulses faster and turns danger red-orange by the last beat, a
--     red line on the bowl wall shows how high the rise will reach, bubbles pop on each second, the mascot
--     hops, a big bowl-and-arrow icon bounces with three pips that empty, and when the rise will reach you
--     the screen edge glows red and the icon shakes;
--   * the souped beat for the local player: splash (SoupSplash), screen flash, camera shake and FOV punch
--     with the camera held above the surface on the splash, then a bouncy "SOUPED!" card with a soup drip,
--     which hands over to SpectateController's ELIMINATED banner (#43) when RoundStatus turns "Eliminated";
--     and a smaller splash when anyone else goes under.
-- The souped guess runs only for roots seen above the surface in the bowl this round, and is dropped if the
-- server hasn't confirmed it (still "Alive") after Splash.GuessSeconds.
-- Theme hooks (#38): sounds come from the round theme's sfxIds ("SoupWarn", "SoupRise", "SoupSplash"). The
-- mascot is whatever Model is named "Mascot" in the arena (the theme's propModelId is not wired: loading a
-- model by id needs the server, see HANDOFF Known issues). Tuning: Shared.Soup.SoupFxConfig.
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
local RISE_EVERY = Config.RisingSoup.RiseEverySeconds
local RISE_STEP = Config.RisingSoup.RiseStepStuds
local FX = SoupFxConfig
local BACK_OUT = TweenInfo.new(FX.Screen.InSeconds, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local QUICK_IN = TweenInfo.new(FX.Screen.OutSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a Cylinder's axis is its X: stand it on end

local RisingSoupController = {}

local localPlayer = Players.LocalPlayer
local state: Instance -- ReplicatedStorage.RoundState, set in start

-- The running round's view. `soup` is nil when it isn't running.
local soup: BasePart? = nil
local arenaModel: Instance? = nil
local folder: Folder? = nil
local surface: BasePart
local skin: Part
local moving: { BasePart } = {} -- moved with the level in one BulkMoveTo: surface, skin, fat discs
local offsets: { CFrame } = {} -- each one's CFrame with the level at 0
local targets: { CFrame } = {} -- reused for BulkMoveTo, so a rise allocates nothing per frame
local vents: { Attachment } = {}
local bubbleEmitters: { ParticleEmitter } = {}
local linePart: Part
local line: CylinderHandleAdornment
local centre = Vector3.zero -- the bowl's middle (XZ), from the soup part
local radius = 0 -- the bowl's inside
local fromLevel, toLevel, riseStartedAt = 0, 0, -math.huge
local shownLevel = math.huge
local lastBeat: number? = nil
local pulsePhase = 0
local armed = false -- the local root has been seen above the surface in the bowl this round
local soupedAt: number? = nil -- os.clock() of the local splash (the guess)
local eliminatedAt: number? = nil -- seconds after the splash
local cameraHeld = false
local screenState: SoupView.ScreenState = "Hidden"
local armedOthers: { [Player]: boolean } = {}
local splashedAt: { [Player]: number } = {}
local otherCheckIn = 0
local mascot: Model? = nil
local mascotHome = CFrame.identity -- turned to face the local player
local mascotBuilt = CFrame.identity -- as the arena placed it
local mascotHopAt = -math.huge
local mascotLifted = false
local connections: { RBXScriptConnection } = {}
local sounds: { [number]: Sound } = {} -- one reused Sound per asset id

-- UI (built once)
local gui: ScreenGui
local edgeGui: ScreenGui -- full-bleed layer: flash, drip and danger edge, no interactive parts
local warnIcon: Frame
local warnScale: UIScale
local pips: { Frame } = {}
local card: Frame
local cardScale: UIScale
local drip: Frame
local flash: Frame
local edge: Frame -- the danger glow round the screen edge
local edgeBands: { Frame } = {}

local function reducedMotion(): boolean
	return GuiService.ReducedMotionEnabled or VfxCore.Settings.reducedMotion
end

local function phone(): boolean
	return VfxCore.Settings.maxLiveParticles < Config.Vfx.MaxLiveParticles
end

-- One Sound per asset id, made once and replayed, so a sound that fails to load can't pile up.
local function playThemeSound(name: string)
	local id = SoupView.themeSound(RoundDefinitions, state:GetAttribute("ThemeId") :: string?, name)
	if not id then
		return
	end
	local sound = sounds[id]
	if not sound then
		local new = Instance.new("Sound")
		new.Name = `Soup{name}`
		new.SoundId = `rbxassetid://{id}`
		new.Parent = SoundService
		sounds[id] = new
		sound = new
	end
	sound:Play()
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function glyph(name: string, parent: Instance, text: string, maxSize: number): TextLabel
	local label = UiKit.label(name, parent, maxSize)
	label.Text = text
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	return label
end

-- A danger-coloured band on one screen edge that fades inward.
local function edgeBand(name: string, anchor: Vector2, size: UDim2, rotation: number)
	local band = Instance.new("Frame")
	band.Name = name
	band.BackgroundColor3 = FX.Surface.DangerGlow
	band.BorderSizePixel = 0
	band.AnchorPoint = anchor
	band.Position = UDim2.fromScale(anchor.X, anchor.Y)
	band.Size = size
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = rotation
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = band
	band.Parent = edge
	table.insert(edgeBands, band)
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
	-- High on the screen, clear of the plume and of the ELIMINATED banner (y 0.31 to 0.49).
	card = Instance.new("Frame")
	card.Name = "Souped"
	card.BackgroundTransparency = 1
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.2)
	card.Size = UDim2.fromScale(0.6, 0.28)
	card.Visible = false
	card.Parent = gui
	cardScale = Instance.new("UIScale")
	cardScale.Parent = card
	local cardBowl = glyph("Bowl", card, "🍜", 130)
	cardBowl.Position = UDim2.fromScale(0.5, 0.28)
	cardBowl.Size = UDim2.fromScale(0.4, 0.56)
	local word = glyph("Word", card, "SOUPED!", 100)
	word.TextColor3 = FX.Surface.Danger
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

	-- Danger edge: four bands that glow red-orange round the screen while the next rise will reach you.
	edge = Instance.new("Frame")
	edge.Name = "DangerEdge"
	edge.BackgroundTransparency = 1
	edge.Size = UDim2.fromScale(1, 1)
	edge.Visible = false
	edge.Parent = edgeGui
	edgeBand("Top", Vector2.new(0.5, 0), UDim2.fromScale(1, 0.16), 90)
	edgeBand("Bottom", Vector2.new(0.5, 1), UDim2.fromScale(1, 0.16), -90)
	edgeBand("Left", Vector2.new(0, 0.5), UDim2.fromScale(0.1, 1), 0)
	edgeBand("Right", Vector2.new(1, 0.5), UDim2.fromScale(0.1, 1), 180)

	local playerGui = localPlayer:WaitForChild("PlayerGui")
	edgeGui.Parent = playerGui
	gui.Parent = playerGui
end

local function moveSurface(level: number)
	if not SoupView.finite(level) or math.abs(level - shownLevel) < 1e-3 then
		return -- nothing moved (or a junk level): no write, no render update
	end
	shownLevel = level
	local lift = Vector3.new(0, level, 0)
	for i, offset in offsets do
		targets[i] = offset + lift
	end
	Workspace:BulkMoveTo(moving, targets, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Puts the steam and bubble vents on the surface within VentSpread studs of the local player, so the soup
-- looks alive where they are looking.
local function placeVents()
	local root = rootOf(localPlayer)
	local at = if root then root.Position else centre
	local spread = FX.Steam.VentSpread
	for i, vent in vents do
		local angle = (i / #vents) * 2 * math.pi
		local x = at.X + math.cos(angle) * spread * (0.4 + 0.6 * (i % 2))
		local z = at.Z + math.sin(angle) * spread * (0.4 + 0.6 * ((i + 1) % 2))
		local flat = Vector3.new(x - centre.X, 0, z - centre.Z)
		if flat.Magnitude > radius - 3 then
			flat = flat.Unit * (radius - 3)
		end
		-- The skin is a Cylinder stood up: its local X is world up, local Y is world -X, local Z is world Z.
		vent.Position = Vector3.new(0.2, -flat.X, flat.Z)
	end
end

local function popIcon(shake: boolean)
	if reducedMotion() then
		return
	end
	warnScale.Scale = FX.Warning.IconBounce
	TweenService:Create(warnScale, BACK_OUT, { Scale = 1 }):Play()
	if shake then
		warnIcon.Rotation = if (lastBeat or 0) % 2 == 0 then 14 else -14
		TweenService:Create(warnIcon, BACK_OUT, { Rotation = 0 }):Play()
	end
end

-- Turns the mascot about the bowl's vertical axis so its face (+Z) looks at the local player.
local function faceLocalPlayer()
	local model, root = mascot, rootOf(localPlayer)
	if model and root then
		local yaw = SoupView.faceYaw(mascotBuilt.Position, root.Position)
		mascotHome = CFrame.new(mascotBuilt.Position) * CFrame.Angles(0, yaw, 0) * mascotBuilt.Rotation
		model:PivotTo(mascotHome)
	end
end

local function localInDanger(): boolean
	local root = rootOf(localPlayer)
	return root ~= nil
		and soupedAt == nil
		and localPlayer:GetAttribute("RoundStatus") == "Alive"
		and SoupView.inDanger(root.Position.Y, toLevel, RISE_STEP)
end

local function onBeat(beat: number)
	for i, pip in pips do
		pip.BackgroundTransparency = if i <= beat then 0 else 0.8
	end
	popIcon(localInDanger())
	if beat == 3 then
		faceLocalPlayer()
		placeVents()
	end
	local count = math.max(1, math.floor(FX.Warning.BubblesPerBeat * VfxCore.Settings.quality + 0.5))
	for _, emitter in bubbleEmitters do
		emitter:Emit(count)
	end
	mascotHopAt = os.clock()
	playThemeSound("SoupWarn")
end

local function setWarning(progress: number?, now: number, dt: number)
	if not progress then
		if lastBeat then
			lastBeat = nil
			warnIcon.Visible = false
			edge.Visible = false
			line.Visible = false
			surface.Color = FX.Surface.Broth
			skin.Color = FX.Surface.Broth
			skin.Transparency = FX.Surface.GlowTransparency
		end
		return
	end
	if not lastBeat then
		-- The line on the wall: how high this rise will reach.
		linePart.CFrame = CFrame.new(centre.X, toLevel + RISE_STEP, centre.Z)
		line.Visible = true
	end
	local calm = reducedMotion()
	local hz = FX.Warning.PulseHz + (FX.Warning.PulseHzEnd - FX.Warning.PulseHz) * progress
	pulsePhase = (pulsePhase + dt * hz) % 1
	local pulse = if calm then 0.5 else 0.5 + 0.5 * math.sin(pulsePhase * 2 * math.pi)
	skin.Color = SoupView.tint(progress, FX.Surface, true)
	skin.Transparency = FX.Surface.GlowTransparency - (FX.Surface.GlowTransparency - 0.15) * pulse
	surface.Color = SoupView.tint(progress, FX.Surface)
	line.Transparency = 0.2 + 0.4 * (1 - pulse)
	warnIcon.Visible = SoupView.warningVisible(progress, soupedAt ~= nil)
	edge.Visible = localInDanger()
	if edge.Visible then
		for _, band in edgeBands do
			band.BackgroundTransparency = 0.3 * (1 - pulse)
		end
	end
	local beat = SoupView.beat(now, state:GetAttribute("SoupNextRiseAt") :: number)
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
	if u >= 0 and u < 1 and not reducedMotion() then
		model:PivotTo(mascotHome + Vector3.new(0, FX.Mascot.Hop * math.sin(u * math.pi), 0))
		mascotLifted = true
	elseif mascotLifted then
		model:PivotTo(mascotHome) -- close the hop even if the last frame landed short of its end
		mascotLifted = false
	end
end

local function showScreen(new: SoupView.ScreenState)
	if new == screenState then
		return
	end
	screenState = new
	local calm = reducedMotion()
	if new == "In" then
		card.Visible, drip.Visible = true, true
		warnIcon.Visible = false
		cardScale.Scale = if calm then 1 else 0.3
		card.Rotation = if calm then 0 else -10
		TweenService:Create(cardScale, BACK_OUT, { Scale = 1 }):Play()
		TweenService:Create(card, BACK_OUT, { Rotation = 0 }):Play()
		if calm then
			drip.Position = UDim2.fromScale(0, 0)
			drip.BackgroundTransparency = 1
			TweenService:Create(drip, BACK_OUT, { BackgroundTransparency = 0 }):Play()
		else
			drip.BackgroundTransparency = 0
			drip.Position = UDim2.fromScale(0, -0.3)
			TweenService:Create(drip, BACK_OUT, { Position = UDim2.fromScale(0, 0) }):Play()
		end
	elseif new == "Out" then
		TweenService:Create(cardScale, QUICK_IN, { Scale = 0 }):Play()
		TweenService:Create(drip, QUICK_IN, { Position = UDim2.fromScale(0, -0.3) }):Play()
	elseif new == "Hidden" then
		card.Visible, drip.Visible = false, false
	end
end

-- Gives the camera back to the default camera on the local character.
local function releaseCamera()
	if not cameraHeld then
		return
	end
	cameraHeld = false
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		local character = localPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
end

local function souped(position: Vector3, level: number)
	soupedAt = os.clock()
	local splashAt = Vector3.new(position.X, level, position.Z)
	SoupSplash.play(splashAt, true)
	flash.BackgroundTransparency = if reducedMotion() then 0.65 else 0.3
	TweenService:Create(flash, TweenInfo.new(FX.Splash.FlashSeconds), { BackgroundTransparency = 1 }):Play()
	playThemeSound("SoupSplash")
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	-- Hold the camera above the surface on the splash, so the player who fell sees it, not the grey under
	-- the soup. No camera motion, so it stays under Reduce Motion; released on every exit path.
	local from = camera.CFrame.Position
	if from.Y < level + FX.Splash.CameraLift then
		from = Vector3.new(from.X, level + FX.Splash.CameraLift, from.Z)
	end
	cameraHeld = true
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(from, splashAt)
	if not reducedMotion() then
		CameraShake.shake(FX.Splash.Shake, FX.Splash.ShakeSeconds)
		local fov = camera.FieldOfView
		camera.FieldOfView = fov - FX.Splash.FovPunch
		TweenService:Create(camera, TweenInfo.new(FX.Splash.FovSeconds, Enum.EasingStyle.Back), { FieldOfView = fov })
			:Play()
	end
end

-- Drops a souped guess (the server kept the player in, or the round stopped).
local function clearGuess()
	soupedAt, eliminatedAt = nil, nil
	armed = false
	releaseCamera()
end

local function checkLocal(level: number)
	local root = rootOf(localPlayer)
	local status = localPlayer:GetAttribute("RoundStatus")
	if soupedAt then
		if SoupView.guessStale(os.clock() - soupedAt, status, FX.Splash.GuessSeconds) then
			clearGuess()
		end
		return
	end
	if not root or status ~= "Alive" then
		return
	end
	armed = SoupView.arm(armed, root.Position, level, centre, radius)
	if SoupView.guess(armed, root.Position, level, centre, radius) then
		souped(root.Position, level)
	end
end

-- Someone else went under: a smaller splash, and a short freeze on their character only (a freeze on your
-- own character replicates to everyone, vault I-171).
local function checkOthers(level: number)
	local camera = Workspace.CurrentCamera
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		local status = player:GetAttribute("RoundStatus")
		if player == localPlayer or not root then
			continue
		end
		local at = splashedAt[player]
		if at then
			if SoupView.guessStale(now - at, status, FX.Splash.GuessSeconds) then
				splashedAt[player], armedOthers[player] = nil, false
			end
			continue
		end
		if status ~= "Alive" then
			continue
		end
		local isArmed = SoupView.arm(armedOthers[player] == true, root.Position, level, centre, radius)
		armedOthers[player] = isArmed
		if SoupView.guess(isArmed, root.Position, level, centre, radius) then
			splashedAt[player] = now
			SoupSplash.play(Vector3.new(root.Position.X, level, root.Position.Z), false)
			local animator = root.Parent and root.Parent:FindFirstChildWhichIsA("Animator", true)
			local near = camera and (camera.CFrame.Position - root.Position).Magnitude <= Config.Vfx.CullDistance
			if animator and near and not reducedMotion() then
				HitStop.freeze(animator, FX.Splash.OtherHitStop)
			end
		end
	end
end

local function step(dt: number)
	local now = Workspace:GetServerTimeNow()
	local level = SoupView.levelAt(fromLevel, toLevel, riseStartedAt, now, RISE_SECONDS)
	moveSurface(level + SoupView.slosh(now - riseStartedAt - RISE_SECONDS, FX.Surface))

	setWarning(SoupView.warning(now, state:GetAttribute("SoupNextRiseAt") :: number?, FX.Warning.Seconds), now, dt)
	stepMascot()

	checkLocal(level)
	otherCheckIn -= dt
	if otherCheckIn <= 0 then
		otherCheckIn = FX.Splash.OtherCheckSeconds
		checkOthers(level)
	end
	showScreen(SoupView.screen(if soupedAt then os.clock() - soupedAt else nil, eliminatedAt, FX.Screen))
end

local function onLevel()
	local new = state:GetAttribute("SoupLevel")
	if not SoupView.finite(new) or not soup then
		return
	end
	local now = Workspace:GetServerTimeNow()
	fromLevel = SoupView.levelAt(fromLevel, toLevel, riseStartedAt, now, RISE_SECONDS)
	toLevel = new :: number
	-- Rises start on the server's schedule; if SoupNextRiseAt hasn't caught up yet, start now and let
	-- onNext correct it when it arrives.
	riseStartedAt = SoupView.riseStart(state:GetAttribute("SoupNextRiseAt") :: number?, now, RISE_EVERY, RISE_SECONDS)
		or now
	if toLevel > fromLevel then
		mascotHopAt = os.clock()
		playThemeSound("SoupRise")
	end
end

local function onNext()
	local now = Workspace:GetServerTimeNow()
	local startedAt = SoupView.riseStart(state:GetAttribute("SoupNextRiseAt") :: number?, now, RISE_EVERY, RISE_SECONDS)
	if startedAt and toLevel > fromLevel then
		riseStartedAt = startedAt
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
	releaseCamera()
	soup, arenaModel, folder, mascot = nil, nil, nil, nil
	soupedAt, eliminatedAt, lastBeat, armed, mascotLifted = nil, nil, nil, false, false
	shownLevel = math.huge
	table.clear(moving)
	table.clear(offsets)
	table.clear(targets)
	table.clear(vents)
	table.clear(bubbleEmitters)
	table.clear(splashedAt)
	table.clear(armedOthers)
	warnIcon.Visible = false
	edge.Visible = false
	showScreen("Hidden")
end

local function begin(arena: Instance, part: BasePart)
	soup, arenaModel = part, arena
	local top = SoupView.topOf(part.CFrame, part.Size)
	local width = math.max(part.Size.Y, part.Size.Z)
	centre = Vector3.new(part.Position.X, top, part.Position.Z)
	local bowlRadius = part:GetAttribute("BowlRadius")
	radius = if SoupView.finite(bowlRadius) then bowlRadius :: number else width / 2 - 2
	local now = Workspace:GetServerTimeNow()
	local level = state:GetAttribute("SoupLevel")
	toLevel = if SoupView.finite(level) then level :: number else top
	-- Joined mid-rise: the server rises in steps of RiseStepStuds on a fixed schedule, so pick it up there.
	local startedAt = SoupView.riseStart(state:GetAttribute("SoupNextRiseAt") :: number?, now, RISE_EVERY, RISE_SECONDS)
	fromLevel = if startedAt then toLevel - RISE_STEP else toLevel
	riseStartedAt = startedAt or -math.huge

	local view = Instance.new("Folder")
	view.Name = "RisingSoupView"
	folder = view
	surface = part:Clone()
	surface:ClearAllChildren()
	surface.Name = "SoupSurface"
	surface.Anchored = true
	surface.CanCollide, surface.CanQuery, surface.CanTouch = false, false, false
	surface.Material = Enum.Material.SmoothPlastic
	surface.Reflectance = 0.1
	surface.Color = FX.Surface.Broth
	surface.Parent = view
	part.LocalTransparencyModifier = 1
	skin = VfxCore.neonPart("SoupSkin", Enum.PartType.Cylinder, FX.Surface.Broth, CFrame.identity, view)
	skin.Size = Vector3.new(0.2, width - 0.5, width - 0.5)
	skin.Transparency = FX.Surface.GlowTransparency
	moving = { surface, skin }
	offsets = {
		part.CFrame - Vector3.new(0, top, 0),
		CFrame.new(centre.X, skin.Size.X / 2, centre.Z) * UPRIGHT,
	}

	-- Floating fat: a few still discs, so the surface reads as broth even with no particles.
	local random = Random.new(67)
	for i = 1, FX.Surface.FatDiscs do
		local size = random:NextNumber(2, 5)
		local angle, distance = random:NextNumber(0, 2 * math.pi), random:NextNumber(4, radius - 4)
		local disc = VfxCore.neonPart(`Fat{i}`, Enum.PartType.Cylinder, FX.Surface.Fat, CFrame.identity, view)
		disc.Material = Enum.Material.SmoothPlastic
		disc.Transparency = 0.3
		disc.Size = Vector3.new(0.12, size, size * random:NextNumber(0.7, 1))
		table.insert(moving, disc)
		table.insert(
			offsets,
			CFrame.new(centre.X + math.cos(angle) * distance, 0.25, centre.Z + math.sin(angle) * distance) * UPRIGHT
		)
	end

	-- Vents: steam and bubbles from a few points near the local player (placeVents), not the whole disc.
	local cfg = FX.Steam
	for i = 1, cfg.Vents do
		local vent = Instance.new("Attachment")
		vent.Name = `Vent{i}`
		vent.Parent = skin
		vents[i] = vent
		VfxCore.newEmitter(vent, {
			Enabled = true,
			Rate = if phone() then cfg.TouchRate else cfg.Rate,
			Lifetime = NumberRange.new(cfg.LifetimeMin, cfg.LifetimeMax),
			EmissionDirection = Enum.NormalId.Right, -- the skin is a Cylinder stood up: its +X is world up
			Speed = NumberRange.new(2, 4),
			Size = VfxCore.ns({ { 0, 5 }, { 1, 14 } }),
			Transparency = VfxCore.ns({ { 0, 1 }, { 0.2, 0.55 }, { 1, 1 } }),
			Color = ColorSequence.new(Color3.fromRGB(255, 248, 235)),
			RotSpeed = NumberRange.new(-20, 20),
		})
		bubbleEmitters[i] = VfxCore.newEmitter(vent, {
			EmissionDirection = Enum.NormalId.Right,
			SpreadAngle = Vector2.new(60, 60),
			Speed = NumberRange.new(2, 5),
			Lifetime = NumberRange.new(0.3, 0.5),
			Size = VfxCore.ns({ { 0, 1 }, { 0.8, 2.5 }, { 1, 0 } }),
			Color = ColorSequence.new(FX.Surface.DangerGlow),
			LightEmission = 0.3,
		})
	end

	-- The next-rise line on the wall: a thin ring, shown during the warning.
	linePart = Instance.new("Part")
	linePart.Name = "NextRiseLine"
	linePart.Anchored = true
	linePart.CanCollide, linePart.CanQuery, linePart.CanTouch = false, false, false
	linePart.Transparency = 1
	linePart.Size = Vector3.new(1, 1, 1)
	linePart.Parent = view
	line = Instance.new("CylinderHandleAdornment")
	line.Name = "Ring"
	line.Adornee = linePart
	line.CFrame = CFrame.Angles(math.rad(90), 0, 0) -- its axis is Z: lay it flat
	line.Radius = radius - 0.05
	line.InnerRadius = radius - 0.6
	line.Height = 0.35
	line.Color3 = FX.Surface.Danger
	line.Transparency = 0.4
	line.Visible = false
	line.Parent = linePart
	view.Parent = Workspace
	moveSurface(SoupView.levelAt(fromLevel, toLevel, riseStartedAt, now, RISE_SECONDS))
	placeVents()

	local model = arena:FindFirstChild("Mascot")
	if model and model:IsA("Model") then
		mascot = model
		mascotBuilt = model:GetPivot()
		mascotHome = mascotBuilt
		faceLocalPlayer()
	end
	-- The server's move to the spawn can land after the round starts: face the player and move the vents again.
	task.delay(0.6, function()
		if soup == part then
			faceLocalPlayer()
			placeVents()
		end
	end)
	table.insert(connections, RunService.Heartbeat:Connect(step))
	table.insert(connections, state:GetAttributeChangedSignal("SoupLevel"):Connect(onLevel))
	table.insert(connections, state:GetAttributeChangedSignal("SoupNextRiseAt"):Connect(onNext))
	table.insert(
		connections,
		localPlayer:GetAttributeChangedSignal("RoundStatus"):Connect(function()
			if soupedAt and not eliminatedAt and localPlayer:GetAttribute("RoundStatus") == "Eliminated" then
				eliminatedAt = os.clock() - soupedAt
				releaseCamera() -- before SpectateController takes it after its banner
			end
		end)
	)
	table.insert(
		connections,
		Players.PlayerRemoving:Connect(function(player)
			splashedAt[player], armedOthers[player] = nil, nil
		end)
	)
end

-- A Soup part that streams back in is a new instance: hide it too, and keep the running view.
local function adopt(part: BasePart)
	local old = soup
	if old and old.Parent then
		old.LocalTransparencyModifier = 0
	end
	soup = part
	part.LocalTransparencyModifier = 1
end

-- Starts the view when a Rising Soup round is running (RoundId and SoupLevel set) and its arena is there,
-- and stops it when the round stops (SoupLevel removed) or another round is picked.
local retrying = false

local function refresh()
	local arenas = Workspace:FindFirstChild("Arenas")
	local arena = arenas and arenas:FindFirstChild(ROUND_ID)
	local part = arena and arena:FindFirstChild("Soup")
	local running = state:GetAttribute("RoundId") == ROUND_ID and SoupView.finite(state:GetAttribute("SoupLevel"))
	if running and arena and part and part:IsA("BasePart") then
		if soup and arena == arenaModel then
			if soup ~= part then
				adopt(part)
			end
		elseif soup ~= part then
			stop()
			begin(arena, part)
			table.insert(
				connections,
				arena.ChildAdded:Connect(function(child)
					if child.Name == "Soup" then
						refresh()
					end
				end)
			)
		end
	elseif soup and not running then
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
