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
]]

local ClassSlot = require("./ClassSlot")
local Classes = require("./Config/Classes")
local LevelCurve = require("./LevelCurve")
local PlayerLevel = require("./PlayerLevel")
local SettingsRules = require("./SettingsRules")

export type Claims = { [string]: boolean }
export type Profile = {
	version: number,
	-- The class being played, nil until this player has chosen one (then the first-time picker is shown).
	active: string?,
	slots: { [string]: ClassSlot.Slot },
	treasures: Claims, -- XP treasures collected, once each, for good
	shrines: Claims, -- shrines discovered: where this player may fast travel
	settings: SettingsRules.Values,
	keybinds: SettingsRules.Keybinds,
	extra: { [string]: any },
	future: boolean,
}

local VERSION = 3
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
	profile.settings = SettingsRules.sanitize(source.settings)
	profile.keybinds = SettingsRules.sanitizeKeybinds(source.keybinds)
	if version >= 3 then
		if type(source.slots) == "table" then
			for id, raw_ in source.slots :: { [any]: any } do
				-- a class this version does not offer keeps its save
				if type(id) == "string" and #id <= MAX_ID then
					profile.slots[id] = ClassSlot.clean(raw_)
				end
			end
		end
		profile.active = if ProfileSchema.isClass(source.active)
			then source.active :: string
			else nil
	else
		local slot = ProfileSchema.slot(profile, FIRST_CLASS)
		slot.xp = if version >= 1 then LevelCurve.clampXp(source.xp) else legacyXp(source)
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
	merged.settings = session.settings
	merged.keybinds = session.keybinds
	return merged
end

return table.freeze(ProfileSchema)
