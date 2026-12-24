--!strict
--[[
	The shape of a saved profile and how any older one becomes it, pure. Rules that keep saves safe:

	  - Nothing here errors, whatever was stored: a missing or broken field gets its default, one field at a time.
	  - Nothing is thrown away. A key this version does not know is carried in `extra` and written back.
	  - A profile from a NEWER version is read but marked `future`, and the service then never overwrites it.
	  - Claims only grow. Merging two copies of one player keeps every treasure and shrine either has and the higher XP,
	    so two overlapping sessions cannot give a treasure back or lose progress.

	Versions
	  0  anything without a version: { level } or { PlayerLevel } or { Level }, with or without the old in-level xp
	  2  { version, xp, treasures, shrines, settings, keybinds, layout }
	  3  one save per class: { version, active, slots = { [classId] = ClassSlot }, treasures, shrines, settings, keybinds }.
	     An older save becomes the Inferno Brawler's, the only class there was
	     `duels`, the last few duels, came later and needed no new number: a save without it has none yet, and a server
	     that does not know it carries it along in `extra`. A higher number would lock such a server out of the save
	  4  the same shape, with XP counted on the curve that goes to level 1,000. The XP of an older save is brought over
	     level for level (LevelCurve.fromFirst). Here the lock is wanted: a server that still counts on the first curve would
	     read this XP as less than it is and cut off what is past its cap, so it must not write
]]

local ClassSlot = require("./ClassSlot")
local Classes = require("./Config/Classes")
local LevelCurve = require("./LevelCurve")
local PlayerLevel = require("./PlayerLevel")
local SettingsRules = require("./SettingsRules")

export type Claims = { [string]: boolean }
-- One finished duel, as the profile shows it.
export type Duel = {
	at: number, -- os.time at its end: also what tells two of them apart
	foe: string, -- the name the opponent showed; "Somebody" when there was none to show
	foeClass: string,
	class: string,
	won: boolean,
	left: boolean, -- it ended because one of them went away
	ring: boolean, -- it was decided over the edge; false in a save from before that was kept
	parries: number,
	fastestKoMs: number, -- of this player's, from the bell; 0: none
}
export type Profile = {
	version: number,
	-- The class being played, nil until this player has chosen one (then the first-time picker is shown).
	active: string?,
	slots: { [string]: ClassSlot.Slot },
	treasures: Claims, -- XP treasures collected, once each, for good
	shrines: Claims, -- shrines discovered: where this player may fast travel
	duels: { Duel }, -- the last MOST_DUELS, the newest first
	settings: SettingsRules.Values,
	keybinds: SettingsRules.Keybinds,
	extra: { [string]: any },
	future: boolean,
}

local VERSION = 4
local NEW_CURVE = 4 -- the first version whose XP is counted on today's LevelCurve
local FIRST_CLASS = "InfernoBrawler"
local MAX_CLAIMS = 400
local MAX_ID = 48
local KNOWN: { [string]: boolean } = {
	version = true,
	active = true,
	slots = true,
	xp = true,
	treasures = true,
	shrines = true,
	duels = true,
	settings = true,
	keybinds = true,
	layout = true,
	-- version 0, folded into xp
	level = true,
	Level = true,
	PlayerLevel = true,
}

local ProfileSchema = {}

ProfileSchema.VERSION = VERSION
ProfileSchema.MOST_DUELS = 5
local MAX_NAME = 24

-- A class a player may choose.
function ProfileSchema.isClass(id: unknown): boolean
	local class = if type(id) == "string" then Classes[id] else nil
	return class ~= nil and class.order ~= nil
end

-- The class this profile plays: the chosen one, or the first class while none is.
function ProfileSchema.classOf(profile: Profile): string
	return profile.active or FIRST_CLASS
end

-- The save of a class, made on first use. Without a class: the one being played.
function ProfileSchema.slot(profile: Profile, classId: string?): ClassSlot.Slot
	local id = classId or ProfileSchema.classOf(profile)
	local slot = profile.slots[id]
	if slot == nil then
		slot = ClassSlot.new()
		profile.slots[id] = slot
	end
	return slot
end

-- A set of ids, from { [id] = true } or from a list of ids.
local function claims(raw: unknown): Claims
	local out: Claims = {}
	if type(raw) ~= "table" then
		return out
	end
	local count = 0
	for key, value in raw :: { [unknown]: unknown } do
		local id = if type(key) == "number" then value else (if value == true then key else nil)
		if type(id) == "string" and #id > 0 and #id <= MAX_ID and not out[id] then
			count += 1
			if count > MAX_CLAIMS then
				break
			end
			out[id] = true
		end
	end
	return out
end

local function finite(value: unknown): number?
	if type(value) == "number" and value == value and math.abs(value) < math.huge then
		return value
	end
	return nil
end

local function count(value: unknown, most: number): number
	local number = finite(value) or 0
	return math.floor(math.clamp(number, 0, most))
end

-- One duel, with everything about it valid; nil when it says neither when it was nor against which class.
function ProfileSchema.duel(raw: unknown): Duel?
	if type(raw) ~= "table" then
		return nil
	end
	local source = raw :: { [string]: unknown }
	local at = count(source.at, 1e11)
	if at <= 0 or not ProfileSchema.isClass(source.foeClass) then
		return nil
	end
	local name = if type(source.foe) == "string"
		then string.gsub(source.foe :: string, "[%c<>]", "")
		else ""
	-- cut by letters, not by bytes: half a letter cannot be saved
	local long = utf8.len(name)
	if long == nil then
		name = ""
	elseif long > MAX_NAME then
		name = string.sub(name, 1, (utf8.offset(name, MAX_NAME + 1) :: number) - 1)
	end
	return {
		at = at,
		foe = if string.find(name, "%S") then name else "Somebody",
		foeClass = source.foeClass :: string,
		class = if ProfileSchema.isClass(source.class) then source.class :: string else FIRST_CLASS,
		won = source.won == true,
		left = source.left == true,
		ring = source.ring == true,
		parries = count(source.parries, 999),
		fastestKoMs = count(source.fastestKoMs, 36e5),
	}
end

-- Lists of duels as one: each once, the newest first, no more than are kept.
function ProfileSchema.duels(...: unknown): { Duel }
	local out: { Duel } = {}
	local known: { [string]: boolean } = {}
	for _, list in { ... } do
		if type(list) ~= "table" then
			continue
		end
		for i, raw in list :: { [any]: any } do
			local duel = if type(i) == "number" then ProfileSchema.duel(raw) else nil
			local key = if duel then duel.at .. " " .. duel.foe else ""
			if duel and not known[key] then
				known[key] = true
				table.insert(out, duel)
			end
		end
	end
	table.sort(out, function(a, b)
		return if a.at == b.at then a.foe < b.foe else a.at > b.at
	end)
	for i = #out, ProfileSchema.MOST_DUELS + 1, -1 do
		out[i] = nil
	end
	return out
end

-- The XP of a profile without a version. The old saves held a level, and xp counted inside it.
local function legacyXp(source: { [string]: unknown }): number
	local level = finite(source.level) or finite(source.PlayerLevel) or finite(source.Level)
	local xp = math.max(0, finite(source.xp) or 0)
	if level == nil then
		return LevelCurve.clampXp(xp)
	end
	local start = PlayerLevel.clamp(level)
	-- never past the end of the level it was saved in
	return LevelCurve.clampXp(
		LevelCurve.totalFor(start) + math.min(xp, math.max(0, LevelCurve.stepAt(start) - 1))
	)
end

function ProfileSchema.new(): Profile
	return {
		version = VERSION,
		active = nil,
		slots = {},
		treasures = {},
		shrines = {},
		duels = {},
		settings = SettingsRules.defaults(),
		keybinds = {},
		extra = {},
		future = false,
	}
end

-- Any stored value, as a profile of this version.
function ProfileSchema.migrate(raw: unknown): Profile
	local profile = ProfileSchema.new()
	if type(raw) ~= "table" then
		return profile
	end
	local source = raw :: { [string]: unknown }
	local version = finite(source.version) or 0
	profile.future = version > VERSION
	profile.version = if profile.future then version else VERSION
	profile.treasures = claims(source.treasures)
	profile.shrines = claims(source.shrines)
	profile.duels = ProfileSchema.duels(source.duels)
	profile.settings = SettingsRules.sanitize(source.settings)
	profile.keybinds = SettingsRules.sanitizeKeybinds(source.keybinds)
	if version >= 3 then
		if type(source.slots) == "table" then
			for id, raw_ in source.slots :: { [any]: any } do
				-- a class this version does not offer keeps its save
				if type(id) == "string" and #id <= MAX_ID then
					local slot = raw_
					if version < NEW_CURVE and type(raw_) == "table" then
						slot = table.clone(raw_)
						slot.xp = LevelCurve.fromFirst(raw_.xp)
					end
					profile.slots[id] = ClassSlot.clean(slot)
				end
			end
		end
		profile.active = if ProfileSchema.isClass(source.active)
			then source.active :: string
			else nil
	else
		local slot = ProfileSchema.slot(profile, FIRST_CLASS)
		slot.xp = if version >= 1 then LevelCurve.fromFirst(source.xp) else legacyXp(source)
		slot.layout = if type(source.layout) == "table" then source.layout else nil
		if slot.xp > 0 or next(profile.treasures) or next(profile.shrines) then
			profile.active = FIRST_CLASS -- somebody who has played already is not asked again
		end
	end
	for key, value in source :: { [any]: any } do
		if type(key) == "string" and not KNOWN[key] then
			profile.extra[key] = value
		end
	end
	return profile
end

-- What to store: plain tables only, with the unknown keys put back.
function ProfileSchema.serialize(profile: Profile): { [string]: any }
	local out: { [string]: any } = table.clone(profile.extra)
	out.version = VERSION
	out.active = profile.active
	out.slots = {}
	for id, slot in profile.slots do
		out.slots[id] = ClassSlot.clean(slot)
	end
	out.treasures = table.clone(profile.treasures)
	out.shrines = table.clone(profile.shrines)
	out.duels = ProfileSchema.duels(profile.duels)
	out.settings = SettingsRules.sanitize(profile.settings)
	out.keybinds = SettingsRules.sanitizeKeybinds(profile.keybinds)
	return out
end

-- The stored copy and this session's, as one. Progress from both; settings from the session, which is newer.
function ProfileSchema.merge(stored: Profile, session: Profile): Profile
	local merged = ProfileSchema.new()
	merged.active = session.active or stored.active
	for _, from in { stored, session } do
		for id in from.treasures do
			merged.treasures[id] = true
		end
		for id in from.shrines do
			merged.shrines[id] = true
		end
		for id, slot in from.slots do
			local other = merged.slots[id]
			merged.slots[id] = if other then ClassSlot.merge(other, slot) else ClassSlot.clean(slot)
		end
		for key, value in from.extra do
			merged.extra[key] = value
		end
	end
	merged.duels = ProfileSchema.duels(session.duels, stored.duels)
	merged.settings = session.settings
	merged.keybinds = session.keybinds
	return merged
end

return table.freeze(ProfileSchema)
