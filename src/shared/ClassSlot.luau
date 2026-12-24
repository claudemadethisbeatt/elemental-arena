--!strict
--[[
	One class's save, pure: how far this player has taken it and how it looks. A player has one for each class they have
	played (Shared/ProfileSchema), and nothing in one is seen by another: a new class starts at Level 1 with its own
	starter looks. Like the whole profile it never errors, and progress in it only grows when two copies are merged.
]]

local LevelCurve = require("./LevelCurve")

export type Set = { [string]: boolean }
export type Stats = {
	kos: number,
	duelWins: number,
	duelLosses: number,
	bestParries: number, -- the longest run of parries without being hit
	bestStreak: number, -- duels won in a row
	fastestWinMs: number, -- 0: none yet
}
export type Slot = {
	xp: number,
	worn: { [string]: string }, -- by kind (Shared/Cosmetics KINDS): what is chosen, checked again when it is used
	titles: Set, -- earned by doing something; those a level gives are not stored
	practice: Set, -- the practice milestones reached (Shared/Challenges), each worth its XP once
	stats: Stats,
	runs: { [string]: number }, -- parkour: best time in ms, by course
	layout: any, -- this class's HUD layout, kept as sent
}

local ClassSlot = {}

local COUNTS = table.freeze({ "kos", "duelWins", "duelLosses", "bestParries", "bestStreak" })
local MOST = 200
local MOST_WORN = 40
local MAX_ID = 48

local function whole(value: unknown): number
	if type(value) ~= "number" or value ~= value then
		return 0
	end
	return math.floor(math.clamp(value, 0, 1e9))
end

local function isId(value: unknown): boolean
	return type(value) == "string" and #value > 0 and #value <= MAX_ID
end

local function set(raw: unknown): Set
	local out: Set = {}
	if type(raw) == "table" then
		local count = 0
		for id, on in raw :: { [any]: any } do
			if isId(id) and on == true and count < MOST then
				count += 1
				out[id :: string] = true
			end
		end
	end
	return out
end

function ClassSlot.new(): Slot
	return {
		xp = 0,
		worn = {},
		titles = {},
		practice = {},
		stats = {
			kos = 0,
			duelWins = 0,
			duelLosses = 0,
			bestParries = 0,
			bestStreak = 0,
			fastestWinMs = 0,
		},
		runs = {},
		layout = nil,
	}
end

function ClassSlot.clean(raw: unknown): Slot
	local slot = ClassSlot.new()
	if type(raw) ~= "table" then
		return slot
	end
	local source = raw :: { [string]: any }
	slot.xp = LevelCurve.clampXp(source.xp)
	if type(source.worn) == "table" then
		-- a kind of a newer version is kept: what it chose is there again when it is known
		local count = 0
		for kind, id in source.worn :: { [any]: any } do
			if isId(kind) and isId(id) and count < MOST_WORN then
				count += 1
				slot.worn[kind] = id
			end
		end
	end
	slot.titles, slot.practice = set(source.titles), set(source.practice)
	if type(source.stats) == "table" then
		for _, key in COUNTS do
			(slot.stats :: any)[key] = whole(source.stats[key])
		end
		slot.stats.fastestWinMs = whole(source.stats.fastestWinMs)
	end
	if type(source.runs) == "table" then
		local count = 0
		for id, ms in source.runs :: { [any]: any } do
			if isId(id) and whole(ms) > 0 and count < MOST then
				count += 1
				slot.runs[id] = whole(ms)
			end
		end
	end
	slot.layout = if type(source.layout) == "table" then source.layout else nil
	return slot
end

-- The better of two times, where 0 or nil is no time.
function ClassSlot.faster(a: number?, b: number?): number
	local x, y = a or 0, b or 0
	if x <= 0 then
		return y
	end
	return if y <= 0 then x else math.min(x, y)
end

-- Two copies of one slot: the progress of both, the choices of `session`, which is newer.
function ClassSlot.merge(stored: Slot, session: Slot): Slot
	local merged = ClassSlot.clean(session)
	merged.xp = math.max(stored.xp, session.xp)
	for id in stored.titles do
		merged.titles[id] = true
	end
	for id in stored.practice do
		merged.practice[id] = true
	end
	for _, key in COUNTS do
		(merged.stats :: any)[key] =
			math.max((stored.stats :: any)[key], (session.stats :: any)[key])
	end
	merged.stats.fastestWinMs =
		ClassSlot.faster(stored.stats.fastestWinMs, session.stats.fastestWinMs)
	for id, ms in stored.runs do
		merged.runs[id] = ClassSlot.faster(ms, merged.runs[id])
	end
	return merged
end

return table.freeze(ClassSlot)
