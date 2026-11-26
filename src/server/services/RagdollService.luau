--!strict
-- Server owns ragdoll state. Rounds and hazards call `RagdollService.ragdoll(character)`.
-- The client never decides to ragdoll: it only reacts to the "Ragdolled" attribute
-- (see src/client/controllers/RagdollController.luau).
-- Spec: tests/integration/RagdollService.spec.luau

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RagdollRules = require(ReplicatedStorage.Shared.Ragdoll.RagdollRules)

type Record = {
	startedAt: number,
	created: { Instance },
	collide: { [BasePart]: boolean },
}

local RagdollService = {}

local records: { [Model]: Record } = {}
local lastVelocityY: { [Model]: number } = {}

-- Joint limits in degrees. Loose enough to be funny, tight enough not to fold in half.
local UPPER_ANGLE = 60
local TWIST_LIMIT = 45

local function humanoidOf(character: Model): Humanoid?
	return character:FindFirstChildOfClass("Humanoid")
end

-- Players' humanoids are simulated by their own client; the server only drives NPCs.
local function isNpc(character: Model): boolean
	return Players:GetPlayerFromCharacter(character) == nil
end

local function addSocket(motor: Motor6D, created: { Instance })
	local part0 = motor.Part0 :: BasePart
	local part1 = motor.Part1 :: BasePart

	local a0 = Instance.new("Attachment")
	a0.Name = "RagdollAttachment"
	a0.CFrame = motor.C0
	a0.Parent = part0

	local a1 = Instance.new("Attachment")
	a1.Name = "RagdollAttachment"
	a1.CFrame = motor.C1
	a1.Parent = part1

	local socket = Instance.new("BallSocketConstraint")
	socket.Name = "RagdollSocket"
	socket.Attachment0 = a0
	socket.Attachment1 = a1
	socket.LimitsEnabled = true
	socket.UpperAngle = UPPER_ANGLE
	socket.TwistLimitsEnabled = true
	socket.TwistLowerAngle = -TWIST_LIMIT
	socket.TwistUpperAngle = TWIST_LIMIT
	socket.Parent = part1

	-- Neighbouring limbs overlap at the joint; stop them pushing each other apart.
	local noCollide = Instance.new("NoCollisionConstraint")
	noCollide.Name = "RagdollNoCollide"
	noCollide.Part0 = part0
	noCollide.Part1 = part1
	noCollide.Parent = part1

	table.insert(created, a0)
	table.insert(created, a1)
	table.insert(created, socket)
	table.insert(created, noCollide)
end

function RagdollService.isRagdolled(character: Model): boolean
	return records[character] ~= nil
end

-- Makes the character go limp. `now` defaults to the current clock (tests pass their own).
function RagdollService.ragdoll(character: Model, now: number?)
	local humanoid = humanoidOf(character)
	if not humanoid or records[character] then
		return
	end

	local record: Record = { startedAt = now or os.clock(), created = {}, collide = {} }
	for _, d in character:GetDescendants() do
		if d:IsA("Motor6D") and d.Part0 and d.Part1 then
			d.Enabled = false
			addSocket(d, record.created)
		elseif d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			record.collide[d] = d.CanCollide
			d.CanCollide = true
		end
	end
	records[character] = record

	humanoid.RequiresNeck = false
	character:SetAttribute("Ragdolled", true)
	if isNpc(character) then
		humanoid:ChangeState(Enum.HumanoidStateType.Physics)
	end
end

-- Puts the character back together exactly as it was before `ragdoll`.
function RagdollService.recover(character: Model)
	local record = records[character]
	if not record then
		return
	end
	records[character] = nil

	for _, instance in record.created do
		instance:Destroy()
	end
	for part, canCollide in record.collide do
		part.CanCollide = canCollide
	end
	for _, d in character:GetDescendants() do
		if d:IsA("Motor6D") then
			d.Enabled = true
		end
	end

	character:SetAttribute("Ragdolled", false)
	local humanoid = humanoidOf(character)
	if humanoid then
		humanoid.RequiresNeck = true
		if isNpc(character) then
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end
end

-- Gets up every character that has been ragdolled long enough.
function RagdollService.update(now: number)
	for character, record in records do
		if not character.Parent then
			records[character] = nil
		elseif RagdollRules.shouldRecover(now - record.startedAt) then
			RagdollService.recover(character)
		end
	end
end

-- Ragdolls players who land hard. Runs on the server from replicated velocities.
local function checkLandings()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if character and root then
			local y = root.AssemblyLinearVelocity.Y
			local previous = lastVelocityY[character]
			lastVelocityY[character] = y
			if previous and not records[character] then
				local speed = RagdollRules.landingSpeed(previous, y)
				if speed > 0 and RagdollRules.shouldRagdoll(speed, false) then
					RagdollService.ragdoll(character)
				end
			end
		end
	end
end

function RagdollService.start()
	Players.PlayerRemoving:Connect(function(player)
		local character = player.Character
		if character then
			records[character] = nil
			lastVelocityY[character] = nil
		end
	end)
	RunService.Heartbeat:Connect(function()
		checkLandings()
		RagdollService.update(os.clock())
	end)
end

return RagdollService
