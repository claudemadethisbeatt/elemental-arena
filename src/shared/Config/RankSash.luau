--!strict
--[[
	The rank of a fighter, worn round the waist: a woven sash that begins as raw linen in one plain knot and ends, a thousand
	levels later, as a layered obi with stitched seams, a clasp and a braided hip cord. It is part of the clothes: the same kind
	of blocks as an outfit (Config/Personas), on the band every outfit leaves free (Config/Clothing.WAIST), put on by the same hand
	(client Cosmetics/Dresser).

	Its make follows the six orders of Config/Ranks; the ranks within an order are told apart by bars woven into the longer end,
	one more for each. Its colours are the class's own from the second order on. Looks only: it reads the level the server
	publishes for the class being played, and nothing reads it.
]]

local Personas = require("./Personas")
local Ranks = require("./Ranks")

local RankSash = {}

RankSash.MOST = 36 -- blocks of the richest

--------------------------------------------------------------------------------
-- The make, order by order. Rows are Config/Personas' own; everything hangs on LowerTorso, whose middle is the hips'.
--------------------------------------------------------------------------------

local LONG = { 0.6, 0.76, 0.86, 0.96, 1.04, 1.12 } -- studs the longer end hangs, by order

-- Something that hangs from the hips: where its middle is from side to side and how far before the body, how long it is, and
-- its lean in degrees, to the side and forward.
type Hanging = { x: number, z: number, long: number, turn: number, lean: number }
local TOP = -0.06 -- where all of it begins

-- The knot sits over the left hip bone, a little off the middle, where a sash is tied to stay out of the way of the hands.
local KNOT = -0.42

local format = string.format

-- The place on it that is `share` of the way down, as a row writes a place.
local function on(it: Hanging, share: number): string
	local down = (share - 0.5) * it.long
	local side, fore = math.rad(it.turn), math.rad(it.lean)
	return format(
		"%.4f %.4f %.4f %g 0 %g",
		it.x + math.sin(side) * down,
		TOP - it.long / 2 - math.cos(side) * math.cos(fore) * down,
		it.z - math.sin(fore) * down,
		it.lean,
		it.turn
	)
end

local function make(order: number, bars: number): { string }
	local rows: { string } = {}
	local function band(layer: number, tall: number, place: string, paint: string)
		table.insert(rows, format("LowerTorso Shell | %d %g | %s | %s", layer, tall, place, paint))
	end
	local function piece(size: string, place: string, paint: string)
		table.insert(rows, format("LowerTorso Block | %s | %s | %s", size, place, paint))
	end
	-- the wrap: one band; from the second order on a line is woven into it, from the fourth a broader band shows under it
	-- and a seam of metal thread runs along either edge
	band(3, 0.3, "0.09", "sash")
	if order >= 2 then
		band(4, 0.06, "0.085", "sashAccent")
	end
	if order >= 4 then
		band(2, 0.44, "0.08", "sashUnder")
		band(4, 0.05, "0.205", "sashMetal | fine")
		band(4, 0.05, "-0.025", "sashMetal | fine")
	end
	-- the knot, and from the second order on the two loops drawn through it
	piece("0.26 0.26 0.3", format("%g 0.07 -0.8 0 0 8", KNOT), "sash")
	if order >= 2 then
		piece("0.3 0.13 0.14", format("%g 0.13 -0.84 0 0 24", KNOT - 0.2), "sash")
		piece("0.3 0.13 0.14", format("%g 0.13 -0.84 0 0 -24", KNOT + 0.2), "sash")
		piece("0.12 0.3 0.33", format("%g 0.07 -0.8 0 0 8", KNOT), "sashAccent")
	end
	-- the two ends, bound at the tip from the second order on; the bars are on the longer one
	local edge = if order >= 4 then "sashMetal" else "sashAccent"
	local long = LONG[order]
	local ends: { Hanging } = {
		{ x = KNOT + 0.13, z = -0.92, long = long * 0.78, turn = 7, lean = 5 },
		{ x = KNOT - 0.1, z = -1, long = long, turn = -5, lean = 6 },
	}
	if order >= 6 then
		-- a legend's is tied twice
		table.insert(ends, { x = KNOT + 0.02, z = -1.08, long = long * 0.56, turn = 2, lean = 7 })
	end
	for i, it in ends do
		piece(format("0.24 %g 0.06", it.long), on(it, 0.5), "sash | tail")
		if order >= 2 then
			piece("0.27 0.07 0.09", on(it, 0.93), edge .. " | hem fine")
		end
		for bar = 1, if i == 2 then bars else 0 do
			piece("0.26 0.05 0.08", on(it, 0.86 - bar * 0.1), "sashAccent | hem fine")
		end
	end
	-- a braided cord round the wrap, and what of it hangs from the other hip: a ferrule and a tassel, later two of them
	local cords: { Hanging } = {
		{ x = 0.62, z = -0.88, long = 0.62, turn = 4, lean = 4 },
		{ x = 0.78, z = -0.96, long = 0.44, turn = 7, lean = 4 },
	}
	if order >= 3 then
		band(5, 0.06, "0.02 0 0 1.4", "sashCord")
	end
	for i, it in cords do
		if order >= i * 2 + 1 then
			piece(format("0.07 %g 0.07", it.long), on(it, 0.5), "sashCord | tail")
			piece("0.12 0.14 0.12", on(it, 1 - 0.05 / it.long), "sashMetal | hem fine")
			piece("0.15 0.22 0.15", on(it, 1 + 0.12 / it.long), "sashAccent | hem fine")
		end
	end
	-- a clasp over the middle; and at the very end one lit thread in the weave, and no more light than that
	if order >= 5 then
		piece("0.4 0.34 0.1", "0.14 0.09 -0.76", "sashMetal")
		local sign = if order >= 6 then "sashSheen" else "sashAccent"
		piece("0.19 0.19 0.06", "0.14 0.09 -0.81 0 0 45", sign)
	end
	if order >= 6 then
		band(4, 0.05, "0.15", "sashSheen")
	end
	return rows
end

--------------------------------------------------------------------------------
-- Its colours
--------------------------------------------------------------------------------

local function paint(hex: string, material: string): Personas.Paint
	return table.freeze({ hex = hex, material = material })
end

-- cloth, the band under it, what is woven in, metal, cord, the lit thread
local COLOURS: { [string]: { string } } = {
	InfernoBrawler = { "9A2418", "35120F", "F0A23C", "C08A3E", "D9B98A", "FF7A2A" },
	VoltHerald = { "2F46B4", "161B48", "6FE3FF", "C4CEE2", "8C7FE0", "57DDFF" },
	RimeWarden = { "DCE8F6", "4E6FB0", "2B3A7C", "B7CBE8", "8FA9D8", "9FDCFF" },
	DawnTemplar = { "8C2B26", "3A2118", "F2D48A", "D8A63E", "E9DCC0", "FFE09A" },
}
local RAW = { cloth = "CDBF9F", accent = "8A7350" } -- linen as it comes off the loom

local PAINTS: { [string]: { [string]: Personas.Paint } } = {}
for classId, own in COLOURS do
	PAINTS[classId] = table.freeze({
		sash = paint(own[1], "Fabric"),
		sashUnder = paint(own[2], "Fabric"),
		sashAccent = paint(own[3], "Fabric"),
		sashMetal = paint(own[4], "Metal"),
		sashCord = paint(own[5], "Fabric"),
		sashSheen = paint(own[6], "Neon"),
	})
end
local LINEN = table.freeze({
	sash = paint(RAW.cloth, "Fabric"),
	sashAccent = paint(RAW.accent, "Fabric"),
})

export type Sash = { blocks: { Personas.Block }, palette: { [string]: Personas.Paint } }

--------------------------------------------------------------------------------

-- One for each rank: made when the module is read, so that nothing is worked out in play.
local MADE: { [string]: { Personas.Block } } = {}
for _, entry in Ranks.ALL do
	MADE[entry.rank.tag] = Personas.blocks(make(entry.rank.order, entry.rank.step))
end

-- What a fighter of this class wears at this level.
function RankSash.of(classId: string, level: unknown): Sash
	local rank = Ranks.forLevel(level, classId)
	return {
		blocks = MADE[rank.tag],
		palette = if rank.order == 1 then LINEN else PAINTS[classId] or PAINTS.InfernoBrawler,
	}
end

return table.freeze(RankSash)
