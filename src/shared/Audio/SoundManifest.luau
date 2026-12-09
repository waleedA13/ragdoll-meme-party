-- Adapted from third_party/rmp-kit/code/sfx/src/RmpSFX.luau (licensed, see third_party/LICENSES.md)
--!strict
-- The audio manifest (#162): every sound the game can play, its layers and where each real id came from.
-- Pure data plus a check, so it can be specced and read from the client sound kit (src/client/sfx/Sfx.luau).
--
-- Ids: a take is PLACEHOLDER until it holds an id that came back from a Creator Store search (Roblox-licensed
-- audio first) or that a teammate uploaded under the group from a library they hold a licence for. Never guess
-- an id. Every real id needs a `source` on its layer: where it came from, the licence, who uploaded it, the
-- date (vault: Design/SFX Kit; the lihfolk-sfx skill has the full sourcing rules). `check` enforces it.
-- Spec: tests/unit/shared/Audio/SoundManifest.spec.luau

local SoundManifest = {}

SoundManifest.PLACEHOLDER = "rbxassetid://REPLACE_ME"

export type Rolloff = { min: number, max: number }

export type Layer = {
	ids: { string }, -- round-robin takes; placeholders are skipped
	search: string?, -- what to search for in the Creator Store or a licensed library (documentation)
	source: string?, -- required once an id is real
	volume: number?, -- Sound.Volume before jitter (default 0.5)
	pitch: NumberRange?, -- random PlaybackSpeed range; NumberRange.new(1) keeps a learned cue fixed
	volumeJitter: number?, -- +- fraction (default Settings.volumeJitter)
	delay: number?, -- seconds after the trigger
	peak: number?, -- seconds from file start to the transient, skipped on marker plays
	rolloff: string?, -- a key of Rolloff
	group: string?, -- bus override for this layer
}

export type SoundDef = {
	layers: { Layer },
	group: string?, -- bus: "SFX" (default), "UI", "Music", "Ambience"
	rolloff: string?, -- default for the layers
	cooldown: number?, -- minimum seconds between two plays of this name
	maxInstances: number?, -- live voices of this name; the oldest is cut beyond it
	choke: boolean?, -- a new play stops the previous one of this name
	priority: number?, -- 1 (far footstep) .. 5 (your own knockout)
	caption: string?, -- for sounds that carry information; every one also has a visual twin
}

-- Tuning for the sound kit. Lives here, not in Config, because only the client sound kit reads it.
SoundManifest.Settings = {
	maxVoices = 24, -- live voices at once on PC and gamepad
	touchMaxVoices = 16, -- on phones and tablets
	defaultCooldown = 0.03, -- per name: twenty hits in one frame become one, not a phasey stack
	defaultMaxInstances = 4,
	defaultPriority = 2,
	pitch = NumberRange.new(0.96, 1.04), -- +-4 % on small sounds
	volumeJitter = 0.08, -- +-8 % (about +-0.7 dB)
	onlookerVolume = 0.7, -- other players' moments
	unloadedLength = 2, -- seconds a voice counts as busy before its asset has loaded
}

-- Distance presets in studs. InverseTapered fades to nothing at max instead of cutting off.
SoundManifest.Rolloff = {
	footstep = { min = 5, max = 50 },
	melee = { min = 8, max = 100 },
	ability = { min = 12, max = 200 },
	explosion = { min = 30, max = 450 },
} :: { [string]: Rolloff }

-- Bus volumes a 100 % slider gives (SoundService > Master > SFX / Music / UI / Ambience).
-- UI is 0.5, the default SoundGroup volume the UI kit's own group ran at before it moved onto this bus, so its
-- clicks stay as loud as they were.
SoundManifest.BusBase = { Master = 1, SFX = 1, Music = 0.7, UI = 0.5, Ambience = 0.8 } :: { [string]: number }

local FIXED = NumberRange.new(1)

-- The shove's two sounds (#41), shared by your own def and the onlookers' def below. Both are original sounds
-- the team synthesised (no samples), one take each. ShoveController sets their pitch from the shove's strength
-- (ShoveSound.options: 1.15 for a tap down to 0.85 at full charge); the +-5 % here keeps repeated hits from
-- sounding identical and is too small to mix up a tap and a full charge (ShoveSound spec).
local SHOVE_PITCH = NumberRange.new(0.95, 1.05)
local SHOVE_HIT: Layer = {
	ids = { "rbxassetid://75323108129454" },
	source = "Original, synthesised cartoon bonk (Node script, no samples), 'Shove Hit', uploaded by Risotto Games, 2026-12-03",
	volume = 1,
	pitch = SHOVE_PITCH,
}
local SHOVE_WHIFF: Layer = {
	ids = { "rbxassetid://119296089069301" },
	source = "Original, synthesised whoosh (Node script, no samples), 'Shove Whiff', uploaded by Risotto Games, 2026-12-03",
	volume = 0.65, -- under the hit: band-passed noise sits in a phone speaker's strongest band
	pitch = SHOVE_PITCH,
}

SoundManifest.Defs = {
	-- You are knocked out of the round (#42): 2D, full volume. Visual twin: your ELIMINATED banner
	-- (SpectateController). A learned cue, so its sting keeps a fixed pitch.
	Knockout = {
		priority = 5,
		cooldown = 0,
		maxInstances = 4,
		layers = {
			{
				ids = { "rbxassetid://9113263454", "rbxassetid://9113263444", "rbxassetid://9113263649" },
				search = "balloon pop",
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects), Balloon Pop 1, 2 and 3 (SFX), Cartoon category, 0.43 to 0.48 s; picked by hatimthegoat-ui, 2026-12-05",
				volume = 0.6,
				pitch = NumberRange.new(0.95, 1.05),
			},
			{
				ids = { "rbxassetid://1836360707" },
				search = "slide down sting",
				source = "Creator Store, Roblox-licensed (APM Music, uploaded by APMOfficial), Fast Slide Down, 2.0 s; picked by hatimthegoat-ui, 2026-12-05",
				volume = 0.4,
				delay = 0.08,
				pitch = FIXED,
			},
		},
	},
	-- Another player is knocked out. 2D: the server teleports their body to the pad in the same frame it sets
	-- RoundStatus, so their position can't be trusted on this client. Pop only (no sting), about 0.45 of your
	-- own, and throttled, so a Rising Soup wave of eight reads as a couple of pops, not a wall of stings.
	-- Below your own Knockout in priority, so it never takes its voices.
	KnockoutOther = {
		priority = 3,
		cooldown = 0.15,
		maxInstances = 2,
		layers = {
			{
				ids = { "rbxassetid://9113263454", "rbxassetid://9113263444", "rbxassetid://9113263649" },
				search = "balloon pop",
				source = "Creator Store, Roblox-licensed (Pro Sound Effects, uploaded by ProSoundEffects), Balloon Pop 1, 2 and 3 (SFX), Cartoon category, 0.43 to 0.48 s; picked by hatimthegoat-ui, 2026-12-05",
				volume = 0.27, -- 0.45 x your own pop's 0.6
				pitch = NumberRange.new(0.95, 1.05),
			},
		},
	},
	-- The shove (#41, moved onto the kit in #169), layers above. Your own (you shoved or were hit) play 2D under
	-- these names; other players' play where the shove happened under the Onlooker names. The separate defs give
	-- the crowd its own lower priority and its own instance cap (3 and 2), apart from yours (2 and 1), so the
	-- four together hold at most 8 voices, half the touch cap. ShoveSound.ONLOOKER_VOLUME sets their volume.
	-- Visual twins: the hit's flash, burst and "BONK!" word; the whiff's white swing arc.
	ShoveHit = { priority = 4, rolloff = "melee", maxInstances = 2, layers = { SHOVE_HIT } },
	ShoveWhiff = { priority = 3, rolloff = "melee", maxInstances = 1, layers = { SHOVE_WHIFF } },
	ShoveHitOnlooker = { priority = 2, rolloff = "melee", maxInstances = 3, layers = { SHOVE_HIT } },
	ShoveWhiffOnlooker = { priority = 2, rolloff = "melee", maxInstances = 2, layers = { SHOVE_WHIFF } },
} :: { [string]: SoundDef }

function SoundManifest.isRealId(id: string): boolean
	return id ~= "" and string.find(id, "REPLACE_ME", 1, true) == nil
end

-- Problems with a set of defs, one line each; empty when everything is fine. Specs run it on Defs, so a real id
-- without a source, or a typo in a rolloff or bus name, fails CI instead of failing quietly in the game.
function SoundManifest.check(defs: { [string]: SoundDef }): { string }
	local problems: { string } = {}
	local function busOk(name: string?): boolean
		return name == nil or SoundManifest.BusBase[name] ~= nil
	end
	local function rolloffOk(name: string?): boolean
		return name == nil or SoundManifest.Rolloff[name] ~= nil
	end
	for name, def in defs do
		if #def.layers == 0 then
			table.insert(problems, `{name}: no layers`)
		end
		if not busOk(def.group) then
			table.insert(problems, `{name}: unknown bus {def.group}`)
		end
		if not rolloffOk(def.rolloff) then
			table.insert(problems, `{name}: unknown rolloff {def.rolloff}`)
		end
		for i, layer in def.layers do
			if not busOk(layer.group) then
				table.insert(problems, `{name} layer {i}: unknown bus {layer.group}`)
			end
			if not rolloffOk(layer.rolloff) then
				table.insert(problems, `{name} layer {i}: unknown rolloff {layer.rolloff}`)
			end
			local real = false
			for _, id in layer.ids do
				if SoundManifest.isRealId(id) then
					real = true
				end
			end
			if real and (layer.source == nil or layer.source == "") then
				table.insert(problems, `{name} layer {i}: real id with no source`)
			end
		end
	end
	table.sort(problems)
	return problems
end

return SoundManifest
