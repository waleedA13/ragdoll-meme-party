--!strict
-- Pure checks for round definitions (Types.RoundDefinition). No services, so it's easy to test.
-- RoundService loads the game's list (RoundDefinitions.luau) with `loadAll`: in Studio a bad definition
-- errors, in live it's skipped with a warning so the other rounds still run.
-- Spec: tests/unit/shared/Round/RoundDefinition.spec.luau

local Types = require(script.Parent.Parent.Types)

local MIN_SECONDS = 15
local MAX_SECONDS = 300

local RoundDefinition = {}

local function isWholeAtLeast(value: any, min: number): boolean
	return type(value) == "number" and value == value and value >= min and value % 1 == 0 and value ~= math.huge
end

local function isNonEmptyString(value: any): boolean
	return type(value) == "string" and value ~= ""
end

local function validateTheme(theme: any): string?
	if type(theme) ~= "table" or not isNonEmptyString(theme.id) then
		return "theme needs a table with a non-empty id"
	end
	if type(theme.displayName) ~= "string" then
		return "theme.displayName must be a string"
	end
	for _, field in { "propModelId", "musicId" } do
		local id = theme[field]
		if id ~= nil and not isWholeAtLeast(id, 1) then
			return `theme.{field} must be a positive whole number`
		end
	end
	if theme.sfxIds ~= nil then
		if type(theme.sfxIds) ~= "table" then
			return "theme.sfxIds must be a table of name -> asset id"
		end
		for name, id in theme.sfxIds do
			if type(name) ~= "string" or not isWholeAtLeast(id, 1) then
				return `theme.sfxIds.{name} must be a positive whole number`
			end
		end
	end
	return nil
end

-- Returns nil for a valid definition, or what's wrong with it.
function RoundDefinition.validate(def: any): string?
	if type(def) ~= "table" then
		return "a round definition must be a table"
	end
	if not isNonEmptyString(def.id) then
		return "id must be a non-empty string"
	end
	if type(def.displayName) ~= "string" then
		return "displayName must be a string"
	end
	local seconds = def.durationSeconds
	if seconds ~= nil and not (type(seconds) == "number" and seconds >= MIN_SECONDS and seconds <= MAX_SECONDS) then
		-- NaN fails both comparisons, so it lands here too.
		return `durationSeconds must be {MIN_SECONDS} to {MAX_SECONDS}, got {seconds}`
	end
	if not isWholeAtLeast(def.minPlayers, 1) then
		return `minPlayers must be a whole number of at least 1, got {def.minPlayers}`
	end
	return validateTheme(def.theme)
end

-- Checks every definition and returns the valid ones by id, plus one line per problem.
-- The first definition with an id wins; later ones with the same id are problems.
-- With `failLoudly` (Studio), any problem is an error instead.
function RoundDefinition.loadAll(defs: { any }, failLoudly: boolean): ({ [string]: Types.RoundDefinition }, { string })
	local byId: { [string]: Types.RoundDefinition } = {}
	local problems: { string } = {}
	for index, def in defs do
		local label = if type(def) == "table" and type(def.id) == "string" then def.id else `#{index}`
		local problem = RoundDefinition.validate(def)
		if not problem and byId[def.id] then
			problem = "duplicate id"
		end
		if problem then
			table.insert(problems, `round definition {label}: {problem}`)
		else
			byId[def.id] = def
		end
	end
	if failLoudly and #problems > 0 then
		error(table.concat(problems, "\n"), 2)
	end
	return byId, problems
end

-- How long the round's Playing phase lasts: its own duration, or `fallback` (Config.Round.RoundSeconds).
function RoundDefinition.durationOf(def: Types.RoundDefinition?, fallback: number): number
	return def and def.durationSeconds or fallback
end

return RoundDefinition
