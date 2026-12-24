--!strict
--[[
	Who may wear what, pure. A class's level opens everything in Config/Cosmetics and Config/Expression; some titles and one
	colour are earned by doing something instead (Shared/ClassSlot keeps those). The server asks this before it lets anything
	be worn, and the wardrobe asks it what to grey out, so the two cannot disagree.

	A kind is one place something is worn in. The emotes have six of the same kind, emote1 to emote6: the row a player
	picks a gesture from.
]]

local Config = require("./Config/Cosmetics")
local Expression = require("./Config/Expression")

export type Kind = string
-- An item of any list. Not every list has every field.
export type Item = {
	id: string,
	name: string,
	level: number,
	hint: string?,
	hex: string?,
	clip: string?,
	classId: string?,
	ink: string?,
	place: boolean?,
}

local Cosmetics = {}

Cosmetics.EMOTE_PLACES = 6
local EMOTE = "emote"

local LISTS: { [string]: { Item } } = {
	hair = Expression.HAIRS,
	extra = Config.EXTRAS,
	emote = Expression.EMOTES,
	idle = Expression.IDLES,
	victory = Expression.VICTORIES,
	entrance = Expression.ENTRANCES,
	aura = Config.AURAS,
	fall = Config.FALLS,
	burst = Config.BURSTS,
	trail = Expression.TRAILS,
	title = Config.TITLES,
	card = Expression.CARDS,
} :: any
-- In the order the wardrobe has them, with what one of them is called.
local NAMES = {
	{ "look", "Outfit" },
	{ "hair", "Hairstyle" },
	{ "extra", "Accessory" },
	{ EMOTE, "Emote" },
	{ "idle", "Idle" },
	{ "victory", "Victory" },
	{ "entrance", "Entrance" },
	{ "aura", "Drop colour" },
	{ "fall", "Fall" },
	{ "burst", "Knockout" },
	{ "trail", "Trail" },
	{ "title", "Title" },
	{ "card", "Card" },
}
-- Every place something is worn in.
local KINDS: { string } = {}
local PLACES: { [string]: string } = {} -- of each: the list it is filled from
for _, entry in NAMES do
	for i = 1, if entry[1] == EMOTE then Cosmetics.EMOTE_PLACES else 1 do
		local kind = if entry[1] == EMOTE then EMOTE .. i else entry[1]
		table.insert(KINDS, kind)
		PLACES[kind] = entry[1]
	end
end
Cosmetics.KINDS = table.freeze(KINDS) :: { Kind }
local ITEMS: { [string]: { [string]: Item } } = {}
for kind, list in LISTS do
	ITEMS[kind] = {}
	for _, item in list do
		ITEMS[kind][item.id] = item
	end
end

-- The list a place is filled from: emote3 and emote are the same list.
local function listOf(kind: Kind): string
	return PLACES[kind] or kind
end

function Cosmetics.isKind(kind: unknown): boolean
	return type(kind) == "string" and PLACES[kind] ~= nil
end

function Cosmetics.list(kind: Kind): { Item }
	return LISTS[listOf(kind)]
end

function Cosmetics.item(kind: Kind, id: string): Item?
	local known = ITEMS[listOf(kind)]
	return if known then known[id] else nil
end

-- What is worn when nothing was chosen, or when the choice may not be worn (any more, or by this class).
function Cosmetics.default(kind: Kind, classId: string): string
	if kind == "look" then
		for _, look in Config.LOOKS do
			if look.classId == classId then
				return look.id
			end
		end
		return Config.LOOKS[1].id
	end
	local place = if listOf(kind) == EMOTE then tonumber(string.sub(kind, #EMOTE + 1)) else nil
	return LISTS[listOf(kind)][place or 1].id
end

function Cosmetics.owns(
	kind: Kind,
	id: string,
	classId: string,
	level: number,
	titles: { [string]: boolean }
): boolean
	if kind == "look" then
		local look = Config.BY_ID[id]
		return look ~= nil and look.classId == classId and level >= look.level
	end
	local item = Cosmetics.item(kind, id)
	if item == nil or (item.classId ~= nil and item.classId ~= classId) then
		return false
	end
	if item.level <= 0 then
		return titles[id] == true
	end
	return level >= item.level
end

-- What a slot really shows: each choice if it may be worn, else the default.
function Cosmetics.worn(
	chosen: { [string]: string },
	classId: string,
	level: number,
	titles: { [string]: boolean }
): { [string]: string }
	local out: { [string]: string } = {}
	for _, kind in KINDS do
		local id = chosen[kind]
		out[kind] = if id and Cosmetics.owns(kind, id, classId, level, titles)
			then id
			else Cosmetics.default(kind, classId)
	end
	return out
end

-- What changes when `id` is put in the place `kind`, over what is worn now. A gesture is in the row once: one that is there
-- already changes places with what it replaces.
function Cosmetics.put(worn: { [string]: string }, kind: Kind, id: string): { [string]: string }
	local out = { [kind] = id }
	if listOf(kind) == EMOTE then
		for _, other in KINDS do
			if other ~= kind and listOf(other) == EMOTE and worn[other] == id then
				out[other] = worn[kind]
			end
		end
	end
	return out
end

export type Changes = { limbs: { [string]: "shape" | "finish" }, shapes: number, finish: boolean }

local function piecesOf(id: string): { [string]: string }
	local out: { [string]: string } = {}
	local look = Config.BY_ID[id]
	local blocks: { Config.Block } = if look then look.set.blocks else {}
	for _, block in blocks do
		local place = table.concat(block.size, " ") .. "|" .. table.concat(block.at, " ")
		out[block.limb] = (out[block.limb] or "") .. block.shape .. block.role .. place .. ";"
	end
	return out
end

-- What another look changes, limb by limb: other pieces on it, or the same ones in another finish.
function Cosmetics.changes(fromId: string, toId: string): Changes
	local from, to = Config.BY_ID[fromId], Config.BY_ID[toId]
	local finish = (from and from.finish.id) ~= (to and to.finish.id)
		or (from and from.classId) ~= (to and to.classId)
	local out: Changes = { limbs = {}, shapes = 0, finish = finish }
	local before, after = piecesOf(fromId), piecesOf(toId)
	for limb in before do
		if after[limb] ~= before[limb] then
			out.limbs[limb] = "shape"
			out.shapes += 1
		elseif finish then
			out.limbs[limb] = "finish"
		end
	end
	for limb in after do
		if before[limb] == nil then
			out.limbs[limb] = "shape"
			out.shapes += 1
		end
	end
	return out
end

-- Everything a level opens for a class, once each: visit(level, "Hairstyle", name).
local function eachOpened(classId: string, visit: (level: number, what: string, name: string) -> ())
	for _, entry in NAMES do
		local kind, what = entry[1], entry[2]
		if kind == "look" then
			for _, look in Config.LOOKS do
				if look.classId == classId then
					visit(look.level, what, look.name)
				end
			end
		else
			for _, item in LISTS[kind] do
				if item.level > 1 and (item.classId == nil or item.classId == classId) then
					visit(item.level, what, item.name)
				end
			end
		end
	end
end

-- Everything a class gains between two levels, in words for the level-up notice: "Hairstyle: Cropped".
function Cosmetics.opened(classId: string, from: number, to: number): { string }
	local out: { string } = {}
	eachOpened(classId, function(level, what, name)
		if level > from and level <= to then
			table.insert(out, what .. ": " .. name)
		end
	end)
	return out
end

-- The next level that opens something for a class, and what; nil when everything is open.
function Cosmetics.nextUnlock(classId: string, level: number): (number?, { string })
	local best = math.huge
	eachOpened(classId, function(at)
		if at > level and at < best then
			best = at
		end
	end)
	if best == math.huge then
		return nil, {}
	end
	return best, Cosmetics.opened(classId, best - 1, best)
end

return table.freeze(Cosmetics)
