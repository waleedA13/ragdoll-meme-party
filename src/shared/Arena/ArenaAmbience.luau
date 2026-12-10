--!strict
-- Pure rules for the round arenas' ambient life (#139): how far a tagged backdrop model has drifted, and when
-- a player landing in the Slip-and-Slide pool makes a splash. No services: ArenaAmbienceController samples the
-- clock and the players' positions and asks these functions what to do.
-- Spec: tests/unit/shared/Arena/ArenaAmbience.spec.luau

local ArenaAmbience = {}

ArenaAmbience.Tuning = table.freeze({
	DriftTag = "AmbientDrift", -- Models that sway (attributes DriftAmplitude, DriftPeriod, DriftPhase)
	SplashTag = "SplashPool", -- BaseParts whose top face splashes
	MaxDrifting = 8, -- models moved at once; extras stay put
	DriftHz = 15, -- moves per second (at 300+ studs a step is well under a pixel)
	DefaultAmplitude = 24, -- studs to each side
	DefaultPeriod = 90, -- seconds for one sway
	BobFraction = 0.15, -- vertical bob, as a share of the amplitude
	SplashHz = 10, -- checks per second over the player list
	SplashLine = 6, -- studs above the pool's top; a root resting in the pool sits about 3 above it
	PlayerCooldown = 1.5, -- seconds between one player's splashes
	MaxPerSecond = 4, -- splashes per second for everyone together
	SplashScale = 1.6, -- ImpactBurst scale (sizes, never the particle count)
})

local T = ArenaAmbience.Tuning

local function finite(x: number): boolean
	return x == x and math.abs(x) ~= math.huge
end

-- Offset from the model's built pivot, in the model's own space: a slow side-to-side sway with a small bob.
function ArenaAmbience.driftOffset(t: number, amplitude: number, period: number, phase: number): Vector3
	if not (finite(t) and finite(amplitude) and finite(period) and finite(phase)) or period <= 0 then
		return Vector3.zero
	end
	local a = 2 * math.pi * (t / period + phase)
	return Vector3.new(math.sin(a) * amplitude, math.sin(2 * a) * amplitude * T.BobFraction, 0)
end

export type Pool = { minX: number, maxX: number, minZ: number, maxZ: number, surfaceY: number }

-- World bounds of a pool part: its footprint and the height of its top.
function ArenaAmbience.poolOf(cframe: CFrame, size: Vector3): Pool
	local h = size / 2
	local r, u, l = cframe.RightVector, cframe.UpVector, cframe.LookVector
	local ex = math.abs(r.X) * h.X + math.abs(u.X) * h.Y + math.abs(l.X) * h.Z
	local ey = math.abs(r.Y) * h.X + math.abs(u.Y) * h.Y + math.abs(l.Y) * h.Z
	local ez = math.abs(r.Z) * h.X + math.abs(u.Z) * h.Y + math.abs(l.Z) * h.Z
	local p = cframe.Position
	return { minX = p.X - ex, maxX = p.X + ex, minZ = p.Z - ez, maxZ = p.Z + ez, surfaceY = p.Y + ey }
end

-- True when a root went from above the splash line to on or below it, over the pool, between two samples.
-- Works at any sample rate: a fast fall that skips the line still crosses it.
function ArenaAmbience.crossedIn(pool: Pool, previous: Vector3, now: Vector3): boolean
	local line = pool.surfaceY + T.SplashLine
	return now.X >= pool.minX
		and now.X <= pool.maxX
		and now.Z >= pool.minZ
		and now.Z <= pool.maxZ
		and previous.Y > line
		and now.Y <= line
end

export type Limiter = { last: { [number]: number }, recent: { number } }

function ArenaAmbience.newLimiter(): Limiter
	return { last = {}, recent = {} }
end

-- Records and returns true when this player may splash now: once per PlayerCooldown each, MaxPerSecond in all.
function ArenaAmbience.allow(limiter: Limiter, id: number, now: number): boolean
	local last = limiter.last[id]
	if last and now - last < T.PlayerCooldown then
		return false
	end
	local recent = limiter.recent
	while recent[1] and now - recent[1] >= 1 do
		table.remove(recent, 1)
	end
	if #recent >= T.MaxPerSecond then
		return false
	end
	table.insert(recent, now)
	limiter.last[id] = now
	return true
end

function ArenaAmbience.forget(limiter: Limiter, id: number)
	limiter.last[id] = nil
end

return ArenaAmbience
