--!strict
--[[
	Who may wear what, pure. A class's level opens its looks, colours, falls, bursts and titles; some titles are earned by
	doing something instead (Shared/ClassSlot keeps those). The server asks this before it lets anything be worn, and the
	wardrobe asks it what to grey out, so the two cannot disagree.
]]

local Config = require("./Config/Cosmetics")

export type Kind = "look" | "aura" | "fall" | "burst" | "title"

local Cosmetics = {}

local LISTS: { [string]: { Config.Item } } = {
	aura = Config.AURAS,
	fall = Config.FALLS,
	burst = Config.BURSTS,
	title = Config.TITLES,
}
local ITEMS: { [string]: { [string]: Config.Item } } = {}
for kind, list in LISTS do
	ITEMS[kind] = {}
	for _, item in list do
		ITEMS[kind][item.id] = item
	end
end

function Cosmetics.list(kind: Kind): { Config.Item }
	return LISTS[kind]
end

function Cosmetics.item(kind: Kind, id: string): Config.Item?
	return if ITEMS[kind] then ITEMS[kind][id] else nil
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
	return LISTS[kind][1].id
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
	if item == nil then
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
	for _, name in { "look", "aura", "fall", "burst", "title" } do
		local kind = name :: any
		local id = chosen[name]
		out[name] = if id and Cosmetics.owns(kind, id, classId, level, titles)
			then id
			else Cosmetics.default(kind, classId)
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

-- The names of everything a class gains between two levels, for the level-up notice.
function Cosmetics.opened(classId: string, from: number, to: number): { string }
	local out: { string } = {}
	for _, look in Config.LOOKS do
		if look.classId == classId and look.level > from and look.level <= to then
			table.insert(out, look.name)
		end
	end
	for _, list in LISTS do
		for _, item in list do
			if item.level > from and item.level <= to and item.level > 1 then
				table.insert(out, item.name)
			end
		end
	end
	return out
end

return table.freeze(Cosmetics)
