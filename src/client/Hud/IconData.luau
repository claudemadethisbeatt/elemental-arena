--!strict
--[[
	The game's icons and class crests as line drawings on a 24 by 24 grid: straight strokes, rings, bars and dots, all of one
	weight. No image and no asset id; Hud/Icons draws them from plain frames at any size and in any colour. `second` marks a
	stroke drawn in the lighter of an icon's two tones.
]]

export type Stroke = {
	kind: "line" | "ring" | "dot" | "bar",
	a: { number }, -- line: x1 y1 x2 y2.  ring, dot: x y radius.  bar: x y width height (from its middle), degrees
	second: boolean?,
}

local function line(x1: number, y1: number, x2: number, y2: number, second: boolean?): Stroke
	return table.freeze({
		kind = "line" :: "line",
		a = table.freeze({ x1, y1, x2, y2 }),
		second = second,
	})
end
local function ring(x: number, y: number, r: number, second: boolean?): Stroke
	return table.freeze({ kind = "ring" :: "ring", a = table.freeze({ x, y, r }), second = second })
end
local function dot(x: number, y: number, r: number, second: boolean?): Stroke
	return table.freeze({ kind = "dot" :: "dot", a = table.freeze({ x, y, r }), second = second })
end
local function bar(
	x: number,
	y: number,
	w: number,
	h: number,
	turn: number?,
	second: boolean?
): Stroke
	return table.freeze({
		kind = "bar" :: "bar",
		a = table.freeze({ x, y, w, h, turn or 0 }),
		second = second,
	})
end

local function poly(points: { number }, closed: boolean, second: boolean?): { Stroke }
	local out = {}
	local count = #points / 2
	for i = 1, if closed then count else count - 1 do
		local j = i % count + 1
		table.insert(
			out,
			line(points[i * 2 - 1], points[i * 2], points[j * 2 - 1], points[j * 2], second)
		)
	end
	return out
end

local function join(...: { Stroke }): { Stroke }
	local out = {}
	for _, list in { ... } do
		for _, stroke in list do
			table.insert(out, stroke)
		end
	end
	return table.freeze(out) :: any
end

local function around(
	count: number,
	from: number,
	to: number,
	second: boolean?,
	turn: number?
): { Stroke }
	local out = {}
	for i = 1, count do
		local angle = (i - 1) / count * math.pi * 2 + (turn or 0)
		local x, y = math.sin(angle), -math.cos(angle)
		table.insert(out, line(12 + x * from, 12 + y * from, 12 + x * to, 12 + y * to, second))
	end
	return out
end

local IconData = {}

IconData.GRID = 24

local icons: { [string]: { Stroke } } = {
	Settings = join({ ring(12, 12, 6), dot(12, 12, 1.8, true) }, around(8, 7.5, 10)),
	Wardrobe = join( -- a shoulder guard over a chest plate
		poly({ 4, 8, 9, 4, 15, 4, 20, 8, 17.5, 11.5, 17, 20, 7, 20, 6.5, 11.5 }, true),
		{ line(12, 8, 12, 16, true) }
	),
	Profile = join(
		{ ring(12, 8, 4), dot(12, 8, 1.2, true) },
		poly({ 4, 20, 6, 15.5, 18, 15.5, 20, 20 }, false)
	),
	Slots = join( -- two stacked cards
		poly({ 4, 9, 15, 9, 15, 20, 4, 20 }, true),
		poly({ 9, 6, 9, 4, 20, 4, 20, 15, 17.5, 15 }, false, true)
	),
	Home = join( -- a gate, and the way back in under it
		poly({ 4, 20, 4, 9, 12, 4, 20, 9, 20, 20 }, false),
		{ line(12, 9, 12, 17, true), line(8.5, 14, 12, 17.5, true), line(15.5, 14, 12, 17.5, true) }
	),
	-- a training dummy's moods, chalked on a board (World/DummyFaces)
	FaceCalm = join(
		poly({ 5, 10.5, 6.5, 9, 8, 10.5 }, false),
		poly({ 16, 10.5, 17.5, 9, 19, 10.5 }, false),
		poly({ 8, 15.5, 10, 17, 14, 17, 16, 15.5 }, false, true)
	),
	FaceAnnoyed = join({
		line(4.5, 6.5, 9, 9),
		line(19.5, 6.5, 15, 9),
		dot(7.5, 11.5, 1.4),
		dot(16.5, 11.5, 1.4),
	}, poly({ 7, 17.5, 9.5, 16, 12, 17.5, 14.5, 16, 17, 17.5 }, false, true)),
	FaceDizzy = join({
		ring(7, 10, 3.4),
		ring(7, 10, 1.4, true),
		ring(17, 10, 3.4),
		ring(17, 10, 1.4, true),
		ring(12, 18, 2.2),
		dot(3.5, 4, 1, true),
		dot(20.5, 4, 1, true),
		dot(12, 3, 1, true),
	}),
	-- what a blow does to that face for a moment: a light one, a heavy one, a wave through the ground, an Awakening
	FaceWince = join(
		poly({ 5, 8, 9, 10.5, 5, 13 }, false),
		poly({ 19, 8, 15, 10.5, 19, 13 }, false),
		{ line(9.5, 17, 14.5, 17, true) }
	),
	FaceShock = join({
		ring(7, 9.5, 2.8),
		dot(7, 9.5, 0.9),
		ring(17, 9.5, 2.8),
		dot(17, 9.5, 0.9),
		ring(12, 17.5, 2.6, true),
	}),
	FaceBlown = join({
		line(4.5, 7.5, 9, 12.5),
		line(9, 7.5, 4.5, 12.5),
		line(15, 7.5, 19.5, 12.5),
		line(19.5, 7.5, 15, 12.5),
	}, poly({ 6.5, 18, 8.5, 16, 10.5, 18, 12.5, 16, 14.5, 18, 16.5, 16 }, false, true)),
	FaceAwe = join(
		poly({ 7, 6, 8.1, 9, 11, 10, 8.1, 11, 7, 14, 5.9, 11, 3, 10, 5.9, 9 }, true, true),
		poly({ 17, 6, 18.1, 9, 21, 10, 18.1, 11, 17, 14, 15.9, 11, 13, 10, 15.9, 9 }, true, true),
		poly({ 8.5, 16, 15.5, 16, 14, 19.5, 10, 19.5 }, true)
	),
	-- and for whoever is polite to it
	FaceGlad = join(
		poly({ 4.5, 11, 6.5, 8, 8.5, 11 }, false),
		poly({ 15.5, 11, 17.5, 8, 19.5, 11 }, false),
		poly({ 7, 14.5, 9, 18, 12, 19, 15, 18, 17, 14.5 }, false, true),
		{ dot(4, 14, 1, true), dot(20, 14, 1, true) }
	),
	View = join( -- an eye
		poly({ 2, 12, 7, 7, 12, 5.5, 17, 7, 22, 12, 17, 17, 12, 18.5, 7, 17 }, true),
		{ ring(12, 12, 3, true) }
	),
	Leaders = join({ -- three steps
		bar(12, 13, 5, 14),
		bar(5.5, 16, 4, 8, 0, true),
		bar(18.5, 17.5, 4, 5, 0, true),
	}),
	Spectate = join( -- a lens on a stand
		{
			ring(11, 9, 6),
			line(11, 15, 7, 21),
			line(11, 15, 15, 21),
			line(17, 9, 22, 6, true),
			line(17, 9, 22, 12, true),
		}
	),
	Audio = join(
		poly({ 3, 9, 7, 9, 12, 4.5, 12, 19.5, 7, 15, 3, 15 }, true),
		{ line(16, 9, 16, 15, true), line(20, 6.5, 20, 17.5, true) }
	),
	Travel = join(poly({ 12, 2.5, 19, 12, 12, 21.5, 5, 12 }, true), { dot(12, 12, 2, true) }),
	Duel = join({ -- two blades crossed
		line(4, 4, 17, 17),
		line(20, 4, 7, 17),
		line(14, 19, 19, 14, true),
		line(10, 19, 5, 14, true),
	}),
	Lock = join(
		poly({ 5, 11, 19, 11, 19, 21, 5, 21 }, true),
		poly({ 8, 11, 8, 6, 10, 3.5, 14, 3.5, 16, 6, 16, 11 }, false, true)
	),
	Close = join({ line(5, 5, 19, 19), line(19, 5, 5, 19) }),
	Check = join({ line(4, 13, 10, 19), line(10, 19, 20, 6) }),
	Camera = join(
		poly({ 3, 7, 21, 7, 21, 19, 3, 19 }, true),
		{ ring(12, 13, 3.5, true), line(8, 4, 16, 4) }
	),

	-- Class crests
	InfernoBrawler = join( -- a flame standing in a broken ring
		poly(
			{ 12, 3, 16.5, 9, 16.5, 14, 14, 17.5, 10, 17.5, 7.5, 14, 7.5, 10.5, 10, 11.5, 12, 3 },
			false
		),
		{
			line(12, 17, 12, 12.5, true),
			line(3, 14, 5, 19.5, true),
			line(5, 19.5, 10, 22, true),
			line(21, 14, 19, 19.5, true),
			line(19, 19.5, 14, 22, true),
		}
	),
	VoltHerald = join( -- a bolt cut through a chevron
		poly({ 14, 2, 7, 12.5, 12.5, 12.5, 10, 22 }, false),
		poly({ 10, 22, 18, 10, 12.5, 10, 14, 2 }, false),
		{
			line(2.5, 8, 6, 12, true),
			line(6, 12, 2.5, 16, true),
			line(21.5, 8, 18, 12, true),
			line(18, 12, 21.5, 16, true),
		}
	),
	RimeWarden = join( -- a shard in a hexagon
		poly({ 12, 2, 20.7, 7, 20.7, 17, 12, 22, 3.3, 17, 3.3, 7 }, true),
		poly({ 12, 6, 15, 12, 12, 18, 9, 12 }, true, true),
		{ line(3.3, 7, 9, 12, true), line(20.7, 7, 15, 12, true) }
	),
	DawnTemplar = join( -- a blade raised in front of the sun
		{ line(12, 1.5, 12, 22), line(8.5, 17, 15.5, 17), ring(12, 9.5, 4.5, true) },
		{
			line(3.5, 9.5, 6, 9.5, true),
			line(18, 9.5, 20.5, 9.5, true),
			line(6, 3.5, 7.8, 5.3, true),
			line(18, 3.5, 16.2, 5.3, true),
			line(6, 15.5, 7.8, 13.7, true),
			line(18, 15.5, 16.2, 13.7, true),
		}
	),
}
IconData.ICONS = table.freeze(icons) :: { [string]: { Stroke } }
IconData.CRESTS = table.freeze({ "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" })

return table.freeze(IconData)
