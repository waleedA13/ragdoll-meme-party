-- Adapted from third_party/rmp-kit/code/sfx/src/RmpSFX.luau (licensed, see third_party/LICENSES.md)
--!strict
-- The client sound kit (#162): buses, pooled voices, round-robin takes, cooldowns, instance caps, chokes and a
-- priority voice cap. Cosmetic only: every sound here plays on this client, from events the server already
-- replicates. Which sounds exist and where their ids came from: src/shared/Audio/SoundManifest.luau.
-- Ported from the kit without its sword defs and marker maps (no sword in this game).
-- Spec: tests/unit/client/sfx/Sfx.spec.luau

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local SoundManifest = require(ReplicatedStorage.Shared.Audio.SoundManifest)

type SoundDef = SoundManifest.SoundDef
type Layer = SoundManifest.Layer

export type Target = BasePart | Attachment | Vector3
export type PlayOptions = {
	volume: number?, -- multiplies the layer volume (onlookers: Settings.onlookerVolume)
	pitch: number?, -- multiplies the random PlaybackSpeed
	priority: number?, -- overrides the def's priority
	onBeat: boolean?, -- start each layer at its `peak` so the transient lands on the trigger
}
export type Cancel = (stopPlaying: boolean?) -> ()
-- The kit's bind options; only volume is ported (autoUnbind and onPlay stay in third_party, see HANDOFF).
export type BindOptions = { volume: number? }
export type MarkerMap = { [string]: string | (param: string) -> string? }

type Voice = {
	sound: Sound,
	anchor: Attachment?,
	name: string,
	priority: number,
	startedAt: number,
	busyUntil: number,
	serial: number, -- bumped on release, so an old cancel never stops a voice that was reused
}

type Bag = { queue: { string }, last: string? }
type Play = { cancelled: boolean, started: { { voice: Voice, serial: number } } }

local Settings = SoundManifest.Settings
local BUS_CHILDREN = { "SFX", "Music", "UI", "Ambience" }

local Sfx = {}

local defs: { [string]: SoundDef } = table.clone(SoundManifest.Defs)
local voices: { Voice } = {}
local buses: { [string]: SoundGroup } = {}
local bags: { [Layer]: Bag } = setmetatable({}, { __mode = "k" }) :: any
local lastPlayed: { [string]: { at: number, priority: number } } = {}
local warned: { [string]: boolean } = {}
local rng = Random.new()
local poolFolder: Folder? = nil
local captionHandler: ((text: string, position: Vector3?) -> ())? = nil
local maxVoicesOverride: number? = nil

local function warnOnce(key: string, message: string)
	if not warned[key] then
		warned[key] = true
		warn(`[Sfx] {message}`)
	end
end

local function getPool(): Folder
	local f = poolFolder
	if f and f.Parent then
		return f
	end
	local folder = Instance.new("Folder")
	folder.Name = "SfxVoices"
	folder.Parent = SoundService
	poolFolder = folder
	return folder
end

-- Buses ------------------------------------------------------------------------------------------------------

local function findOrMakeGroup(parent: Instance, name: string): SoundGroup
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("SoundGroup") then
		return existing
	end
	local g = Instance.new("SoundGroup")
	g.Name = name
	g.Volume = SoundManifest.BusBase[name] or 1
	g.Parent = parent
	return g
end

-- SoundService.Master with SFX, Music, UI and Ambience inside (made once, or adopted if it's already there).
function Sfx.setupBuses(): SoundGroup
	local cached = buses.Master
	if cached and cached.Parent then
		return cached
	end
	local master = findOrMakeGroup(SoundService, "Master")
	buses.Master = master
	for _, name in BUS_CHILDREN do
		buses[name] = findOrMakeGroup(master, name)
	end
	return master
end

function Sfx.getBus(name: string): SoundGroup?
	Sfx.setupBuses()
	return buses[name]
end

-- A volume slider: 0..1 becomes base * value^2, which sounds even across the slider.
function Sfx.setBusVolume(name: string, slider: number)
	local bus = Sfx.getBus(name)
	if not bus then
		warnOnce(`bus:{name}`, `unknown bus {name}`)
		return
	end
	local v = math.clamp(slider, 0, 1)
	bus.Volume = (SoundManifest.BusBase[name] or 1) * v * v
end

-- Voices -----------------------------------------------------------------------------------------------------

function Sfx.maxVoicesFor(input: Enum.PreferredInput): number
	return if input == Enum.PreferredInput.Touch then Settings.touchMaxVoices else Settings.maxVoices
end

-- Lowers the cap for specs; nil goes back to the device's cap.
function Sfx.setMaxVoicesOverride(n: number?)
	maxVoicesOverride = n
end

local function maxVoices(): number
	return maxVoicesOverride or Sfx.maxVoicesFor(UserInputService.PreferredInput)
end

local function newVoice(): Voice
	local sound = Instance.new("Sound")
	sound.Name = "SfxVoice"
	sound.Parent = getPool()
	local voice: Voice = {
		sound = sound,
		anchor = nil,
		name = "",
		priority = 0,
		startedAt = 0,
		busyUntil = 0,
		serial = 0,
	}
	-- Back to the pool when it finishes (a sound that was played again is still playing: leave it).
	sound.Ended:Connect(function()
		if not sound.IsPlaying then
			voice.busyUntil = 0
			sound.Parent = getPool()
		end
	end)
	-- Destroyed with the part it played from: forget it and its anchor, so the pool never holds dead sounds.
	-- Bumping the serial makes a later cancel skip it (reparenting a destroyed Sound throws).
	sound.Destroying:Connect(function()
		voice.serial += 1
		local i = table.find(voices, voice)
		if i then
			table.remove(voices, i)
		end
		local a = voice.anchor
		if a then
			voice.anchor = nil
			a:Destroy()
		end
	end)
	return voice
end

-- A sound whose part left the world without being destroyed (a respawned character parented to nil) may
-- never end, so past its expected length it counts as free wherever IsPlaying stands.
local function inWorld(s: Sound): boolean
	return s:IsDescendantOf(Workspace) or s:IsDescendantOf(SoundService)
end

local function isFree(v: Voice, now: number): boolean
	return now >= v.busyUntil and (not v.sound.IsPlaying or not inWorld(v.sound))
end

local function acquire(priority: number, now: number): Voice?
	-- A voice destroyed with its part earlier this frame can still be listed (Destroying is deferred): drop it,
	-- since reparenting a destroyed Sound throws. Pooled voices always have a parent otherwise.
	for i = #voices, 1, -1 do
		if voices[i].sound.Parent == nil then
			voices[i].serial += 1
			table.remove(voices, i)
		end
	end
	for _, v in voices do
		if isFree(v, now) then
			return v
		end
	end
	if #voices < maxVoices() then
		local v = newVoice()
		table.insert(voices, v)
		return v
	end
	-- Full: steal the lowest-priority voice (oldest first) that isn't above the new sound.
	local victim: Voice? = nil
	for _, v in voices do
		if v.priority <= priority then
			if
				victim == nil
				or v.priority < victim.priority
				or (v.priority == victim.priority and v.startedAt < victim.startedAt)
			then
				victim = v
			end
		end
	end
	return victim
end

local function release(v: Voice)
	v.serial += 1
	v.busyUntil = 0
	v.sound:Stop()
	v.sound.Parent = getPool()
end

local function liveOf(name: string, now: number): { Voice }
	local list = {}
	for _, v in voices do
		if v.name == name and not isFree(v, now) then
			table.insert(list, v)
		end
	end
	table.sort(list, function(a: Voice, b: Voice): boolean
		return a.startedAt < b.startedAt
	end)
	return list
end

-- Makes room for one more voice of this name under its instance cap by cutting copies at or below `priority`,
-- lowest priority first, then oldest. A play never cuts a higher-priority copy (your own over another
-- player's). Returns false when every live copy outranks it, so the new layer is dropped instead.
local function roomFor(name: string, def: SoundDef, priority: number, now: number): boolean
	local cap = def.maxInstances or Settings.defaultMaxInstances
	local live = liveOf(name, now)
	local extra = #live + 1 - cap
	if extra <= 0 then
		return true
	end
	local cuttable = {}
	for _, v in live do
		if v.priority <= priority then
			table.insert(cuttable, v)
		end
	end
	table.sort(cuttable, function(a: Voice, b: Voice): boolean
		if a.priority ~= b.priority then
			return a.priority < b.priority
		end
		return a.startedAt < b.startedAt
	end)
	for i = 1, math.min(extra, #cuttable) do
		release(cuttable[i])
	end
	return extra <= #cuttable
end

-- Voices of this name still playing (or still loading).
function Sfx.liveCount(name: string): number
	return #liveOf(name, os.clock())
end

-- The priorities of this name's live voices, lowest first. For specs and debugging.
function Sfx.livePriorities(name: string): { number }
	local list = {}
	for _, v in liveOf(name, os.clock()) do
		table.insert(list, v.priority)
	end
	table.sort(list)
	return list
end

-- Voices playing (or still loading) of any name.
function Sfx.voiceCount(): number
	local now = os.clock()
	local n = 0
	for _, v in voices do
		if not isFree(v, now) then
			n += 1
		end
	end
	return n
end

-- Layers -----------------------------------------------------------------------------------------------------

-- Round-robin bag: shuffle the takes, draw without putting back, never the same take twice in a row.
function Sfx.nextTake(layer: Layer): string?
	local n = #layer.ids
	if n == 0 then
		return nil
	end
	if n == 1 then
		return layer.ids[1]
	end
	local bag = bags[layer]
	if not bag then
		bag = { queue = {}, last = nil }
		bags[layer] = bag
	end
	if #bag.queue == 0 then
		local q = table.clone(layer.ids)
		for i = #q, 2, -1 do
			local j = rng:NextInteger(1, i)
			q[i], q[j] = q[j], q[i]
		end
		if q[#q] == bag.last then
			q[1], q[#q] = q[#q], q[1]
		end
		bag.queue = q
	end
	local id = table.remove(bag.queue)
	bag.last = id
	return id
end

local function targetPosition(at: Target): Vector3?
	if typeof(at) == "Vector3" then
		return at
	end
	local inst = at :: Instance
	if not inst:IsDescendantOf(Workspace) then
		return nil
	end
	if inst:IsA("Attachment") then
		return inst.WorldPosition
	elseif inst:IsA("BasePart") then
		return inst.Position
	end
	return nil
end

local function startLayer(name: string, def: SoundDef, layer: Layer, at: Target?, opts: PlayOptions, token: Play)
	if token.cancelled then
		return
	end
	local id = Sfx.nextTake(layer)
	if id == nil or not SoundManifest.isRealId(id) then
		warnOnce(`id:{name}`, `'{name}' has placeholder ids (search: {layer.search or "?"}): see SoundManifest`)
		return
	end
	if layer.source == nil then
		warnOnce(`src:{name}`, `'{name}' has real ids with no source: note where they came from and their licence`)
	end
	local roll = SoundManifest.Rolloff[layer.rolloff or def.rolloff or ""]
	if at ~= nil then
		local position = targetPosition(at)
		if position == nil then
			return -- the part left the world (a delayed layer after its owner was removed)
		end
		local camera = Workspace.CurrentCamera
		if roll and camera and (camera.CFrame.Position - position).Magnitude > roll.max then
			return -- distance gate: never start a sound nobody can hear
		end
	end

	local now = os.clock()
	local priority = opts.priority or def.priority or Settings.defaultPriority
	-- The instance cap is checked per layer as it starts, so a delayed layer counts too (a crowd of knockouts
	-- in one frame used to start every delayed sting past the cap).
	if not roomFor(name, def, priority, now) then
		return
	end
	local voice = acquire(priority, now)
	if not voice then
		return
	end
	release(voice)
	local s = voice.sound
	local pitchRange = layer.pitch or Settings.pitch
	local jitter = layer.volumeJitter or Settings.volumeJitter
	local speed = rng:NextNumber(pitchRange.Min, pitchRange.Max) * (opts.pitch or 1)
	s.SoundId = id
	s.SoundGroup = Sfx.getBus(layer.group or def.group or "SFX")
	s.Volume = (layer.volume or 0.5) * (1 + rng:NextNumber(-jitter, jitter)) * (opts.volume or 1)
	s.PlaybackSpeed = speed
	if roll then
		s.RollOffMode = Enum.RollOffMode.InverseTapered
		s.RollOffMinDistance = roll.min
		s.RollOffMaxDistance = roll.max
	else -- a reused voice must not keep the last play's rolloff: back to the engine defaults
		s.RollOffMode = Enum.RollOffMode.Inverse
		s.RollOffMinDistance = 10
		s.RollOffMaxDistance = 10000
	end
	local skip = if opts.onBeat then (layer.peak or 0) else 0
	s.TimePosition = skip

	if at == nil then
		s.Parent = getPool() -- not under a part or attachment: 2D
	elseif typeof(at) == "Vector3" then
		local anchor = voice.anchor
		if not anchor then
			local a = Instance.new("Attachment")
			a.Name = "SfxAnchor"
			a.Parent = Workspace.Terrain
			voice.anchor = a
			anchor = a
		end
		(anchor :: Attachment).WorldPosition = at
		s.Parent = anchor
	else
		s.Parent = at :: Instance -- follows the part or attachment
	end

	voice.name = name
	voice.priority = priority
	voice.startedAt = now
	local length = if s.TimeLength > 0 then (s.TimeLength - skip) / speed else Settings.unloadedLength
	voice.busyUntil = now + math.max(0.05, length)
	s:Play()
	table.insert(token.started, { voice = voice, serial = voice.serial })
end

-- Public API -------------------------------------------------------------------------------------------------

-- Adds or replaces a sound at runtime. It passes the same check as the manifest (a real id needs a `source`,
-- rolloff and bus names must exist), so a def added here can't skip the licence trail.
function Sfx.register(name: string, def: SoundDef)
	local problems = SoundManifest.check({ [name] = def })
	if #problems > 0 then
		error(`[Sfx] register refused: {table.concat(problems, "; ")}`, 2)
	end
	defs[name] = def
end

-- Shows `text` for sounds with a caption (and a position for 3D ones).
function Sfx.setCaptionHandler(handler: ((text: string, position: Vector3?) -> ())?)
	captionHandler = handler
end

-- Plays a named sound. `at`: a BasePart or Attachment (follows it) or a Vector3 (fixed point); nil = 2D.
-- Returns cancel(stopPlaying?): drops delayed layers and stops started ones unless stopPlaying is false.
function Sfx.play(name: string, at: Target?, options: PlayOptions?): Cancel
	local token: Play = { cancelled = false, started = {} }
	local function cancel(stopPlaying: boolean?)
		token.cancelled = true
		if stopPlaying ~= false then
			for _, entry in token.started do
				if entry.voice.serial == entry.serial then
					release(entry.voice)
				end
			end
		end
		table.clear(token.started)
	end

	local def = defs[name]
	if not def then
		warnOnce(`def:{name}`, `no sound named {name}`)
		return cancel
	end
	local opts: PlayOptions = options or {}
	local now = os.clock()
	local priority = opts.priority or def.priority or Settings.defaultPriority
	-- Cooldown: a play inside it is dropped unless it outranks the last one (another player's sound never
	-- blocks your own).
	local last = lastPlayed[name]
	if last and now - last.at < (def.cooldown or Settings.defaultCooldown) and priority <= last.priority then
		return cancel
	end
	lastPlayed[name] = { at = now, priority = priority }

	if def.choke then -- a new play stops the previous ones, never a higher-priority one
		for _, v in liveOf(name, now) do
			if v.priority <= priority then
				release(v)
			end
		end
	end

	local handler = captionHandler
	if def.caption and handler then
		local pos = if at ~= nil then targetPosition(at) else nil
		task.spawn(handler, def.caption, pos)
	end

	for _, layer in def.layers do
		local d = layer.delay or 0
		if d > 0 then
			task.delay(d, startLayer, name, def, layer, at, opts, token)
		else
			startLayer(name, def, layer, at, opts, token)
		end
	end
	return cancel
end

-- Plays sounds on an AnimationTrack's KeyframeMarkers. map: marker name to sound name, or a function of the
-- marker's value that returns one (nil = silent). Marker plays are on the beat. Stopping the track drops
-- layers that haven't started yet; the returned function stops listening.
function Sfx.bindToTrack(track: AnimationTrack, map: MarkerMap, at: Target?, options: BindOptions?): () -> ()
	local opts: PlayOptions = { onBeat = true, volume = if options then options.volume else nil }
	local conns: { RBXScriptConnection } = {}
	local pending: { Cancel } = {}

	for marker, entry in map do
		table.insert(
			conns,
			track:GetMarkerReachedSignal(marker):Connect(function(param: string)
				local name: string? = if type(entry) == "function" then entry(param) else entry
				if name then
					table.insert(pending, Sfx.play(name, at, opts))
					if #pending > 8 then
						table.remove(pending, 1)
					end
				end
			end)
		)
	end
	table.insert(
		conns,
		track.Stopped:Connect(function()
			for _, c in pending do
				c(false) -- an interrupted move drops its scheduled layers; ringing tails finish
			end
			table.clear(pending)
		end)
	)

	return function()
		for _, c in conns do
			c:Disconnect()
		end
		table.clear(conns)
	end
end

-- Each real id of these sounds once, placeholders left out.
function Sfx.preloadList(names: { string }): { string }
	local list: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, n in names do
		local def = defs[n]
		if def then
			for _, layer in def.layers do
				for _, id in layer.ids do
					if SoundManifest.isRealId(id) and not seen[id] then
						seen[id] = true
						table.insert(list, id)
					end
				end
			end
		end
	end
	return list
end

-- One unparented Sound per real id, for PreloadAsync: given a bare id string it loads an image, so audio ids
-- failed with "Asset type does not match requested type" and nothing was fetched (Studio check, #162).
function Sfx.preloadSounds(names: { string }): { Sound }
	local sounds: { Sound } = {}
	for _, id in Sfx.preloadList(names) do
		local s = Instance.new("Sound")
		s.SoundId = id
		table.insert(sounds, s)
	end
	return sounds
end

-- Fetches these sounds in the background so the first play isn't late. Call when the round's sounds are needed.
function Sfx.preload(names: { string })
	local sounds = Sfx.preloadSounds(names)
	if #sounds > 0 then
		task.spawn(function()
			local ok, err = pcall(ContentProvider.PreloadAsync, ContentProvider, sounds)
			if not ok then
				warnOnce("preload", `preload failed: {err}`)
			end
			for _, s in sounds do
				s:Destroy()
			end
		end)
	end
end

-- Stops every live voice (menu, cutscene, leaving the round).
function Sfx.stopAll()
	for _, v in voices do
		release(v)
	end
end

-- Back to a clean kit: no voices, the manifest's defs, default cap and bus volumes. For specs.
function Sfx.reset()
	for _, v in table.clone(voices) do
		v.sound:Destroy()
	end
	table.clear(voices)
	defs = table.clone(SoundManifest.Defs)
	table.clear(bags)
	table.clear(lastPlayed)
	maxVoicesOverride = nil
	captionHandler = nil
	for name, bus in buses do
		bus.Volume = SoundManifest.BusBase[name] or 1
	end
end

return Sfx
