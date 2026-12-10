--!strict
-- Pure rules for the course camera (CourseCameraController, #113): when it's on, which way is down the
-- course, and how far to turn the camera each frame. No Roblox services here, so it can be unit tested.
-- Spec: tests/unit/shared/Camera/CourseCameraRules.spec.luau

-- Where a round's course is: Workspace.Arenas.<arenaName>, from the part tagged startTag toward the part
-- tagged finishTag (the same tags the round's server module uses).
export type Course = {
	arenaName: string,
	startTag: string,
	finishTag: string,
	-- Under Reduce Motion: one cut to the course direction instead of the ease, then the camera is left alone.
	-- Off (nil) for Slip-and-Slide, which keeps its ease under Reduce Motion exactly as before (#68).
	cutUnderReducedMotion: boolean?,
}

local CourseCameraRules = {}

-- After the player turns the camera themselves, wait this long before easing back.
CourseCameraRules.INPUT_PAUSE_SECONDS = 1.5
-- How fast the camera eases toward the course (per second). About 98% of the way in one second.
CourseCameraRules.TURN_RATE = 4

local MIN_HORIZONTAL = 1e-3 -- a look direction this close to vertical has no yaw
local MIN_COURSE_LENGTH = 1 -- studs of flat distance between start and finish

-- Rounds with a course to face, by RoundState.RoundId.
local COURSES: { [string]: Course } = {
	SlipAndSlide = table.freeze({ arenaName = "SlipAndSlide", startTag = "SlipStart", finishTag = "SlipFinish" }),
	-- Ragdoll Bowling (#68): face up the lane, from the pin end toward the ball end, so the balls come at the
	-- camera (tags set by tools/arenas/build-bowling.luau; the server's placeholder arena has none).
	Bowling = table.freeze({
		arenaName = "Bowling",
		startTag = "BowlingPinEnd",
		finishTag = "BowlingBallEnd",
		cutUnderReducedMotion = true,
	}),
}

local function isFinite(value: number): boolean
	return value == value and value ~= math.huge and value ~= -math.huge
end

-- The course to face, or nil when the camera is the player's own. `roundId` is RoundState.RoundId,
-- `phase` RoundState.Phase and `status` the local player's RoundStatus (any type, they're attributes).
-- Only players still in the round get it, so it's off whenever SpectateController is on.
function CourseCameraRules.course(roundId: any, phase: any, status: any): Course?
	if typeof(roundId) ~= "string" or phase ~= "Playing" or status ~= "Alive" then
		return nil
	end
	return COURSES[roundId]
end

-- Whether holding `keyCode` turns the default PC camera (Left and Right arrows in Classic), so it counts as
-- the player turning the camera themselves.
function CourseCameraRules.isTurnKey(keyCode: Enum.KeyCode): boolean
	return keyCode == Enum.KeyCode.Left or keyCode == Enum.KeyCode.Right
end

-- The yaw (radians) of a look direction, matching CFrame.Angles(0, yaw, 0). Nil when looking straight
-- up or down.
function CourseCameraRules.yawOf(look: Vector3): number?
	if math.abs(look.X) < MIN_HORIZONTAL and math.abs(look.Z) < MIN_HORIZONTAL then
		return nil
	end
	-- CFrame.Angles(0, yaw, 0).LookVector is (-sin yaw, 0, -cos yaw).
	return math.atan2(-look.X, -look.Z)
end

-- The yaw that looks from `start` toward `finish` on flat ground, or nil when they're stacked.
function CourseCameraRules.downhillYaw(start: Vector3, finish: Vector3): number?
	local flat = Vector3.new(finish.X - start.X, 0, finish.Z - start.Z)
	if flat.Magnitude < MIN_COURSE_LENGTH then
		return nil
	end
	return CourseCameraRules.yawOf(flat)
end

-- How much to add to the camera's yaw this frame to ease from `current` toward `target`, the short way
-- round. 0 while the player turned the camera less than INPUT_PAUSE_SECONDS ago (`sinceInput`), and for
-- a bad frame time or yaw. Frame-rate independent and never past the target.
function CourseCameraRules.yawStep(current: number, target: number, dt: number, sinceInput: number): number
	if not (isFinite(current) and isFinite(target) and isFinite(dt)) or dt <= 0 then
		return 0
	end
	if not (sinceInput >= CourseCameraRules.INPUT_PAUSE_SECONDS) then
		return 0
	end
	-- The difference wrapped into [-pi, pi).
	local difference = (target - current + math.pi) % (2 * math.pi) - math.pi
	return difference * (1 - math.exp(-CourseCameraRules.TURN_RATE * dt))
end

-- Reduce Motion: the whole turn in one step (a cut, no ease), the short way round. 0 for a bad yaw.
function CourseCameraRules.cutStep(current: number, target: number): number
	if not (isFinite(current) and isFinite(target)) then
		return 0
	end
	return (target - current + math.pi) % (2 * math.pi) - math.pi
end

-- This frame's turn for `course`, and whether its Reduce Motion cut has been made. A course with
-- cutUnderReducedMotion cuts once under Reduce Motion and then does nothing; every other course (and any course
-- without Reduce Motion) eases by yawStep, exactly as before.
function CourseCameraRules.turnFor(
	course: Course,
	current: number,
	target: number,
	dt: number,
	sinceInput: number,
	reducedMotion: boolean,
	cutDone: boolean
): (number, boolean)
	if reducedMotion and course.cutUnderReducedMotion then
		if cutDone then
			return 0, true
		end
		return CourseCameraRules.cutStep(current, target), true
	end
	return CourseCameraRules.yawStep(current, target, dt, sinceInput), cutDone
end

return table.freeze(CourseCameraRules)
