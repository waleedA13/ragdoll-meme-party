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
	joints: { AnimationConstraint },
	motors: { Motor6D },
	pinned: { BasePart },
	requiresNeck: boolean,
	destroying: RBXScriptConnection,
}

local RagdollService = {}

local records: { [Model]: Record } = {}
-- Keyed by Player, not character: characters are replaced on every respawn, players aren't.
local fallPeak: { [Player]: number } = {}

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

-- A ragdoll is one assembly per limb, and each new assembly starts on automatic ownership. A ragdolled NPC's
-- limbs then go to a nearby player's client. Every limb gets a fixed owner instead: the character's player,
-- or the server for an NPC. (Players' limbs stayed with them in playtests anyway; this keeps it that way.)
-- See HANDOFF §7 (#14).
local function pinOwnership(character: Model, pinned: { BasePart })
	local owner = Players:GetPlayerFromCharacter(character)
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") and d.AssemblyRootPart == d and not d.Anchored then
			-- Throws for parts welded to something anchored, or not in Workspace.
			if pcall(d.SetNetworkOwner, d, owner) then
				table.insert(pinned, d)
			end
		end
	end
end

function RagdollService.isRagdolled(character: Model): boolean
	return records[character] ~= nil
end

-- Makes the character go limp, or restarts the recover time if it already is.
-- `now` defaults to the current clock (tests pass their own).
function RagdollService.ragdoll(character: Model, now: number?)
	local humanoid = humanoidOf(character)
	if not humanoid then
		return
	end
	local existing = records[character]
	if existing then
		-- Already limp: restart the recover time, so a new hit can't end in getting up mid-flight.
		existing.startedAt = now or os.clock()
		return
	end

	-- Set before any joint is disabled, so the Humanoid never sees a broken neck. The old value is restored on recover.
	local requiresNeck = humanoid.RequiresNeck
	humanoid.RequiresNeck = false

	local record: Record = {
		startedAt = now or os.clock(),
		created = {},
		collide = {},
		joints = {},
		motors = {},
		pinned = {},
		requiresNeck = requiresNeck,
		-- A character destroyed while ragdolled (respawn, leaving) must not stay referenced.
		destroying = character.Destroying:Connect(function()
			records[character] = nil
		end),
	}
	for _, d in character:GetDescendants() do
		if (d:IsA("Motor6D") or d:IsA("AnimationConstraint")) and RagdollRules.keepsJoint(d.Name) then
			continue -- the root part rides with the body (see RagdollRules.keepsJoint)
		elseif d:IsA("Motor6D") and d.Enabled and d.Part0 and d.Part1 then
			-- Classic rigs: swap the joint for a ball socket we create.
			d.Enabled = false
			table.insert(record.motors, d)
			addSocket(d, record.created)
		elseif d:IsA("AnimationConstraint") and d.Enabled then
			-- Upgraded avatars already have ball sockets; the AnimationConstraint overrides them while on.
			d.Enabled = false
			table.insert(record.joints, d)
		elseif
			d:IsA("BasePart")
			and d.Name ~= "HumanoidRootPart"
			and not d:FindFirstAncestorOfClass("Accessory") -- colliding hats/hair can prop the body up or fling it
		then
			record.collide[d] = d.CanCollide
			d.CanCollide = true
		end
	end
	records[character] = record
	-- After the joints are loose, so every limb is already its own assembly.
	pinOwnership(character, record.pinned)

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
	record.destroying:Disconnect()

	for _, instance in record.created do
		instance:Destroy()
	end
	for part, canCollide in record.collide do
		part.CanCollide = canCollide
	end
	-- Only the joints this ragdoll turned off: anything disabled by other code stays off.
	for _, motor in record.motors do
		motor.Enabled = true
	end
	for _, joint in record.joints do
		joint.Enabled = true
	end
	-- One assembly again: back to how Roblox owned it before the ragdoll.
	for _, part in record.pinned do
		pcall(part.SetNetworkOwnershipAuto, part)
	end

	character:SetAttribute("Ragdolled", false)
	local humanoid = humanoidOf(character)
	if humanoid then
		humanoid.RequiresNeck = record.requiresNeck
		if isNpc(character) then
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end
end

-- Gets up every character that has been ragdolled long enough.
function RagdollService.update(now: number)
	for character, record in records do
		if not character.Parent then
			record.destroying:Disconnect()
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
			local peak, landed = RagdollRules.trackFall(fallPeak[player] or 0, root.AssemblyLinearVelocity.Y)
			fallPeak[player] = peak
			if landed > 0 and not records[character] and RagdollRules.shouldRagdoll(landed, false) then
				RagdollService.ragdoll(character)
			end
		end
	end
end

-- How many characters and players the service is holding on to. Used by specs to catch leaks.
function RagdollService.trackedCount(): number
	local n = 0
	for _ in records do
		n += 1
	end
	for _ in fallPeak do
		n += 1
	end
	return n
end

function RagdollService.start()
	local function watch(player: Player)
		-- A new character starts with no fall in progress.
		player.CharacterAdded:Connect(function()
			fallPeak[player] = nil
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	-- Characters clean themselves up through `Destroying` (see ragdoll); players only need their fall peak dropped.
	Players.PlayerRemoving:Connect(function(player)
		fallPeak[player] = nil
	end)
	RunService.Heartbeat:Connect(function()
		checkLandings()
		RagdollService.update(os.clock())
	end)
end

return RagdollService
