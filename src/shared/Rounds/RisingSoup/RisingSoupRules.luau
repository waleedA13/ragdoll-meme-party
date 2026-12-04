--!strict
-- Rising Soup's rules. Pure: no services, no yields, no clock. The server round (RisingSoupRound) feeds it the
-- time, platform sizes and where players stand, and moves the soup and the platforms to match.
--   The soup rises RiseStepStuds every RiseEverySeconds, each rise taking RiseSeconds. The first rise starts
--   RiseEverySeconds into the round.
--   A platform with anyone on it sinks at SinkStudsPerSecond, down to MaxSinkStuds, and rises back at
--   RecoverStudsPerSecond when empty. More players don't sink it faster. It also dips toward where its players
--   stand (their average position), more the deeper it is, up to MaxTiltDegrees, turning at most
--   TiltDegreesPerSecond, so a ragdolled body slides off. Empty, it levels out at the same rate.
--   A root counts as on a platform when it's within EdgeMargin of the top face sideways and no more than
--   StandHeight above it. A player straddling two platforms counts on both.
--   A player is under the soup when their root is below its surface.
-- Placement is reverse order of going under. Players who go under in the same server check share the best place
-- still open; everyone still in at the end shares 1st. Players who left are dropped from the placements.
-- Spec: tests/unit/shared/Rounds/RisingSoup/RisingSoupRules.spec.luau

export type Config = {
	RiseEverySeconds: number,
	RiseStepStuds: number,
	RiseSeconds: number,
	SinkStudsPerSecond: number,
	MaxSinkStuds: number,
	RecoverStudsPerSecond: number,
	MaxTiltDegrees: number,
	TiltDegreesPerSecond: number,
	StandHeight: number,
	EdgeMargin: number,
}

-- How far a platform has sunk (studs) and how far its +X and +Z edges dip (degrees; negative lifts them).
export type Platform = {
	depth: number,
	dipX: number,
	dipZ: number,
}

-- A player who went under (or out some other way) at server time `at`.
export type Out<P> = { player: P, at: number }

local RisingSoupRules = {}

-- Rises started by `elapsed` seconds into the round, and how far through the latest one is (0 to 1).
local function risesAt(config: Config, elapsed: number): (number, number)
	if elapsed < config.RiseEverySeconds then
		return 0, 0
	end
	local started = elapsed // config.RiseEverySeconds
	local into = elapsed - started * config.RiseEverySeconds
	return started, math.min(into / config.RiseSeconds, 1)
end

-- The surface's height `elapsed` seconds into the round, moving smoothly during a rise.
function RisingSoupRules.levelAt(config: Config, startLevel: number, elapsed: number): number
	local started, progress = risesAt(config, elapsed)
	if started == 0 then
		return startLevel
	end
	return startLevel + (started - 1 + progress) * config.RiseStepStuds
end

-- The height the soup is at, or rising to.
function RisingSoupRules.targetLevelAt(config: Config, startLevel: number, elapsed: number): number
	local started = risesAt(config, elapsed)
	return startLevel + started * config.RiseStepStuds
end

-- Server time the next rise starts, for a round that started at `startedAt`.
function RisingSoupRules.nextRiseAt(config: Config, startedAt: number, now: number): number
	local started = risesAt(config, now - startedAt)
	return startedAt + (started + 1) * config.RiseEverySeconds
end

function RisingSoupRules.isUnder(rootY: number, level: number): boolean
	return rootY < level
end

-- `offset` is the root's position in the platform's own space; `size` is the platform's size.
function RisingSoupRules.isOnPlatform(config: Config, offset: Vector3, size: Vector3): boolean
	local half = size / 2
	local aboveTop = offset.Y - half.Y
	return math.abs(offset.X) <= half.X + config.EdgeMargin
		and math.abs(offset.Z) <= half.Z + config.EdgeMargin
		and aboveTop > 0
		and aboveTop <= config.StandHeight
end

function RisingSoupRules.newPlatform(): Platform
	return { depth = 0, dipX = 0, dipZ = 0 }
end

local function approach(current: number, target: number, maxStep: number): number
	if current < target then
		return math.min(current + maxStep, target)
	end
	return math.max(current - maxStep, target)
end

-- Moves `platform` on by `dt` seconds with players standing at `occupants` (offsets in its own space).
function RisingSoupRules.stepPlatform(
	config: Config,
	platform: Platform,
	occupants: { Vector3 },
	size: Vector3,
	dt: number
)
	local targetX, targetZ = 0, 0
	if #occupants > 0 then
		platform.depth = math.min(platform.depth + config.SinkStudsPerSecond * dt, config.MaxSinkStuds)
		local sum = Vector3.zero
		for _, offset in occupants do
			sum += offset
		end
		local mean = sum / #occupants
		local tilt = config.MaxTiltDegrees * platform.depth / config.MaxSinkStuds
		targetX = math.clamp(mean.X / (size.X / 2), -1, 1) * tilt
		targetZ = math.clamp(mean.Z / (size.Z / 2), -1, 1) * tilt
	else
		platform.depth = math.max(platform.depth - config.RecoverStudsPerSecond * dt, 0)
	end
	local turn = config.TiltDegreesPerSecond * dt
	platform.dipX = approach(platform.dipX, targetX, turn)
	platform.dipZ = approach(platform.dipZ, targetZ, turn)
end

-- Each player's place (1 = first), for everyone in `everyone` who didn't leave.
function RisingSoupRules.placements<P>(everyone: { P }, outs: { Out<P> }, left: { [P]: boolean }): { [P]: number }
	local places: { [P]: number } = {}
	local outAt: { [P]: number } = {}
	for _, out in outs do
		outAt[out.player] = out.at
	end

	local nextPlace = 1
	for _, player in everyone do
		if not left[player] and outAt[player] == nil then
			places[player] = 1
			nextPlace += 1
		end
	end

	-- Latest group first. Players out at the same time share the best place still open.
	local times: { number } = {}
	for _, out in outs do
		if not table.find(times, out.at) then
			table.insert(times, out.at)
		end
	end
	table.sort(times, function(a, b)
		return a > b
	end)
	for _, at in times do
		local count = 0
		for _, player in everyone do
			if outAt[player] == at and not left[player] then
				places[player] = nextPlace
				count += 1
			end
		end
		nextPlace += count
	end
	return places
end

return RisingSoupRules
