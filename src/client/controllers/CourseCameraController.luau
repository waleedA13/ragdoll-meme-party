--!strict
-- Keeps the camera facing down the course during a course round (#113), so a player who never turns the
-- camera still sees the course and the next hazard after a bumper or sweeper spins them
-- (vault: Design for a Fixed Camera).
-- On while RoundState.RoundId has a course, RoundState.Phase is "Playing" and the local player's
-- RoundStatus is "Alive" (CourseCameraRules.course). Results turns it off and the camera is left as it is.
-- Each frame, just before the default camera updates, it turns the camera's yaw about its focus a little
-- toward the course direction (from the arena's start and finish parts). The default camera reads that look
-- direction back from Camera.CFrame, then places the camera and checks it against walls (Poppercam), so the
-- turn never leaves the camera inside a rail. Pitch, zoom and CameraSubject are left to the default camera,
-- so RagdollController can still follow the head. It does nothing unless the camera is Custom, so it
-- never fights SpectateController's Scriptable camera. It waits after the player turns the camera
-- themselves (touch drag, right-mouse drag or mouse lock, Left or Right
-- arrow, right stick). A course marked cutUnderReducedMotion (Bowling) makes one cut under Reduce Motion instead of
-- easing, then leaves the camera alone; Slip-and-Slide is unchanged.
-- Rules: src/shared/Camera/CourseCameraRules.luau.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CourseCameraRules = require(ReplicatedStorage.Shared.Camera.CourseCameraRules)

local RENDER_STEP = "CourseCamera"
local LOOKUP_INTERVAL = 1 -- seconds between tries to find the course parts (they may stream in late)
local STICK_DEAD_ZONE = 0.2

local CourseCameraController = {}

local localPlayer = Players.LocalPlayer
local state: Instance -- ReplicatedStorage.RoundState, set in start
local course: CourseCameraRules.Course? = nil
local targetYaw: number? = nil
local nextLookup = 0
local lastCameraInput = -math.huge
local cameraTouches: { [InputObject]: boolean } = {} -- touches that began on the world, not on a button
local turnKeysHeld: { [Enum.KeyCode]: boolean } = {} -- Left or Right arrows held down
local cutDone = false -- Reduce Motion: this course's one cut has been made

-- The first part with `tag` inside Workspace.Arenas.<arenaName>, or nil.
local function taggedPart(arena: Instance, tag: string): BasePart?
	for _, instance in CollectionService:GetTagged(tag) do
		if instance:IsA("BasePart") and instance:IsDescendantOf(arena) then
			return instance
		end
	end
	return nil
end

local function lookUpCourse(active: CourseCameraRules.Course)
	local arenas = Workspace:FindFirstChild("Arenas")
	local arena = arenas and arenas:FindFirstChild(active.arenaName)
	if not arena then
		return
	end
	local start = taggedPart(arena, active.startTag)
	local finish = taggedPart(arena, active.finishTag)
	if start and finish then
		targetYaw = CourseCameraRules.downhillYaw(start.Position, finish.Position)
	end
end

local function renderStep(dt: number)
	local active = course
	local camera = Workspace.CurrentCamera
	if not active or not camera or camera.CameraType ~= Enum.CameraType.Custom then
		return
	end
	local now = os.clock()
	if next(turnKeysHeld) ~= nil then
		-- An arrow key turns the camera every frame it's held, with no InputChanged.
		lastCameraInput = now
	end
	if targetYaw == nil then
		if now < nextLookup then
			return
		end
		nextLookup = now + LOOKUP_INTERVAL
		lookUpCourse(active)
		if targetYaw == nil then
			return
		end
	end
	local currentYaw = CourseCameraRules.yawOf(camera.CFrame.LookVector)
	if currentYaw == nil then
		return
	end
	local step
	step, cutDone = CourseCameraRules.turnFor(
		active,
		currentYaw,
		targetYaw :: number,
		dt,
		now - lastCameraInput,
		GuiService.ReducedMotionEnabled,
		cutDone
	)
	if step == 0 then
		return
	end
	-- Turn about the vertical line through the focus, so the subject stays where it is on screen.
	local focus = camera.Focus.Position
	camera.CFrame = CFrame.new(focus) * CFrame.Angles(0, step, 0) * CFrame.new(-focus) * camera.CFrame
end

local function setCourse(newCourse: CourseCameraRules.Course?)
	if newCourse == course then
		return
	end
	if course then
		RunService:UnbindFromRenderStep(RENDER_STEP)
	end
	course = newCourse
	targetYaw = nil
	nextLookup = 0
	cutDone = false
	table.clear(turnKeysHeld)
	if newCourse then
		-- Before the default camera (Camera priority), so it places and occludes the turned camera itself.
		RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value - 1, renderStep)
	end
end

local function refresh()
	setCourse(
		CourseCameraRules.course(
			state:GetAttribute("RoundId"),
			state:GetAttribute("Phase"),
			localPlayer:GetAttribute("RoundStatus")
		)
	)
end

local function markCameraInput()
	lastCameraInput = os.clock()
end

local function onInputBegan(input: InputObject, gameProcessed: boolean)
	-- A touch that starts on a button or the thumbstick isn't a camera drag.
	if input.UserInputType == Enum.UserInputType.Touch and not gameProcessed then
		cameraTouches[input] = true
	elseif
		input.UserInputType == Enum.UserInputType.Keyboard
		and not gameProcessed
		and CourseCameraRules.isTurnKey(input.KeyCode)
	then
		turnKeysHeld[input.KeyCode] = true
	end
end

local function onInputChanged(input: InputObject, gameProcessed: boolean)
	if course == nil then
		return
	end
	local inputType = input.UserInputType
	if inputType == Enum.UserInputType.Touch then
		if cameraTouches[input] then
			markCameraInput()
		end
	elseif inputType == Enum.UserInputType.MouseMovement then
		if
			not gameProcessed
			and (
				UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
				or UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
			)
		then
			markCameraInput()
		end
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		if input.Position.Magnitude > STICK_DEAD_ZONE then
			markCameraInput()
		end
	end
end

local function onInputEnded(input: InputObject)
	cameraTouches[input] = nil
	if input.UserInputType == Enum.UserInputType.Keyboard then
		turnKeysHeld[input.KeyCode] = nil
	end
end

-- A key released while the window is out of focus never sends InputEnded, so forget held keys then.
local function onWindowFocusReleased()
	table.clear(turnKeysHeld)
end

function CourseCameraController.start()
	-- Waits in its own thread, so controllers started after this one don't wait for RoundState to replicate.
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("RoundState")
		state:GetAttributeChangedSignal("RoundId"):Connect(refresh)
		state:GetAttributeChangedSignal("Phase"):Connect(refresh)
		localPlayer:GetAttributeChangedSignal("RoundStatus"):Connect(refresh)
		UserInputService.InputBegan:Connect(onInputBegan)
		UserInputService.InputChanged:Connect(onInputChanged)
		UserInputService.InputEnded:Connect(onInputEnded)
		UserInputService.WindowFocusReleased:Connect(onWindowFocusReleased)
		refresh()
	end)
end

return CourseCameraController
