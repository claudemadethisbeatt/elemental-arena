--!strict
--[[
	Who each class is under the armour, as data: a face, hair and everyday clothes, built from small blocks like the looks of
	Config/Cosmetics and put on by the same hand (client Cosmetics/Dresser). Every fighter of a class has it, whatever look
	is worn over it; none of it is earned, sold or known to the server.

	  Inferno  hair like a fire in a wind, amber eyes set hard, a long red scarf over bare arms
	  Volt     swept all to one side, a tail behind, narrow bright eyes, a short jacket with a high collar
	  Rime     long and straight to the shoulder blades, half-closed eyes, a fur collar and a coat that falls to the knee
	  Dawn     short, combed back under a thin circlet, open golden eyes, a tabard and a cape over one shoulder

	Three paints are for more than their own pieces: `cloth` is the trousers and the shirt under everything, `boots` the
	feet, and `wear` the cloth of whatever armour is worn over it.

	`part` says what of it lives: eyes blink, lids and brows follow the mood, tails of cloth and hair hang and trail.
	`fine` is what nobody sees from afar. `under`: pieces of armour that take this one's place. Whatever of the head is
	painted as hair, or says `hair`, makes room for another style.
]]

export type Part = "eye" | "lid" | "brow" | "mouth" | "tail"
export type Block = {
	limb: string,
	shape: string,
	size: { number },
	at: { number }, -- x, y, z from the limb's middle, then degrees about each axis
	paint: string, -- a key of the persona's palette
	part: Part?,
	fine: boolean,
	under: { string },
	hair: boolean, -- of the hair: gone when another style is worn (Config/Hairs)
}
export type Paint = { hex: string, material: string }
export type Persona = {
	classId: string,
	palette: { [string]: Paint },
	blocks: { Block },
}

local Hairs = require("./Hairs")

local Personas = {}

Personas.MOST = 56 -- blocks of one persona

--------------------------------------------------------------------------------
-- A row is "[2] Limb Shape | size | place and turn | paint | what else". 2: one on each side, the left the mirror image of
-- the right. What else: a Part, `fine`, and a piece of armour after a minus.
--------------------------------------------------------------------------------

local SIDED: { [string]: boolean } =
	{ UpperArm = true, LowerArm = true, Hand = true, UpperLeg = true, LowerLeg = true, Foot = true }
local PARTS: { [string]: boolean } =
	{ eye = true, lid = true, brow = true, mouth = true, tail = true }

local function numbers(text: string): { number }
	local out: { number } = {}
	for word in string.gmatch(text, "%S+") do
		local number = tonumber(word)
		assert(number, "not a number in a persona: " .. text)
		table.insert(out, number)
	end
	return out
end

local function read(row: string, into: { Block })
	local fields = string.split(row, "|")
	local twice, limb, shape = string.match(fields[1], "^(2?)%s*(%u%a+) (%u%a+)")
	assert(limb and shape and #fields >= 4, "not a row of a persona: " .. row)
	local size, at = numbers(fields[2]), numbers(fields[3])
	local paint = string.match(fields[4], "%a+") :: string
	local part: Part? = nil
	local fine = false
	local hair = limb == "Head" and (string.sub(paint, 1, 4) == "hair" or paint == "shaved")
	local under: { string } = {}
	for word in string.gmatch(fields[5] or "", "%S+") do
		if string.sub(word, 1, 1) == "-" then
			table.insert(under, string.sub(word, 2))
		elseif word == "fine" then
			fine = true
		elseif word == "hair" then
			hair = true
		else
			assert(PARTS[word], "no such part of a persona: " .. word)
			part = word :: any
			hair = hair and word ~= "brow"
		end
	end
	local sides: { number } = if twice == "2" then { 1, -1 } else { 1 }
	for _, side in sides do
		table.insert(into, {
			limb = if SIDED[limb] then (if side == 1 then "Right" else "Left") .. limb else limb,
			shape = shape,
			size = size,
			at = {
				at[1] * side,
				at[2],
				at[3],
				at[4] or 0,
				(at[5] or 0) * side,
				(at[6] or 0) * side,
			},
			paint = paint,
			part = part,
			fine = fine,
			under = under,
			hair = hair,
		})
	end
end

-- The look of a pair of eyes: `slant` in degrees, positive for the inner end down; `low`: how far the lid covers them.
type Eyes = {
	tall: number,
	wide: number,
	slant: number,
	low: number,
	brow: number,
	browSlant: number,
}

local function face(eyes: Eyes, mouth: { number }): { string }
	local tall, wide, y = eyes.tall, eyes.wide, 0.02
	local f = string.format
	return {
		f("2 Head Block | %g %g 0.05 | 0.25 %g -0.6 0 -8 | white | eye", wide, tall, y),
		f(
			"2 Head Block | %g %g 0.05 | 0.235 %g -0.615 0 -8 | iris | eye",
			wide * 0.62,
			tall * 0.88,
			y
		),
		f(
			"2 Head Block | %g %g 0.05 | 0.23 %g -0.63 0 -8 | ink | eye fine",
			wide * 0.26,
			tall / 2,
			y
		),
		-- the light falls from one side: the same in both eyes
		f("Head Block | 0.07 0.08 0.05 | 0.28 %g -0.645 | shine | eye fine", y + tall * 0.2),
		f("Head Block | 0.07 0.08 0.05 | -0.19 %g -0.645 | shine | eye fine", y + tall * 0.2),
		f(
			"2 Head Block | %g 0.07 0.07 | 0.255 %g -0.625 0 -8 %g | ink | lid",
			wide + 0.07,
			y + tall / 2 - eyes.low,
			eyes.slant
		),
		f(
			"2 Head Block | %g 0.06 0.06 | 0.255 %g -0.62 0 -8 %g | hair | brow",
			wide + 0.05,
			y + eyes.brow,
			eyes.browSlant
		),
		"Head Block | 0.06 0.1 0.07 | 0 -0.14 -0.625 | skin | fine",
		f(
			"Head Block | %g 0.05 0.05 | 0.02 -0.3 -0.61 0 0 %g | ink | mouth fine",
			mouth[1],
			mouth[2]
		),
	}
end

local SMOOTH, FABRIC, HAIR = "SmoothPlastic", "Fabric", "Sand"

local function paint(hex: string, material: string?): Paint
	return table.freeze({ hex = hex, material = material or SMOOTH })
end

type Draft = {
	palette: { [string]: Paint },
	eyes: Eyes,
	mouth: { number }, -- its width and its slant
	rows: { string },
}

local function persona(classId: string, draft: Draft): Persona
	local palette = draft.palette
	palette.white = palette.white or paint("F7F3EE")
	palette.ink = palette.ink or paint("1B1417")
	palette.shine = paint("FFFFFF", "Neon")
	local blocks: { Block } = {}
	for _, list in { face(draft.eyes, draft.mouth), draft.rows } do
		for _, row in list do
			read(row, blocks)
		end
	end
	for _, block in blocks do
		table.freeze(block)
	end
	return table.freeze({
		classId = classId,
		palette = table.freeze(palette),
		blocks = table.freeze(blocks),
	}) :: any
end

Personas.BY_CLASS = table.freeze({
	InfernoBrawler = persona("InfernoBrawler", {
		palette = {
			skin = paint("C98C66"),
			hair = paint("5E1518", HAIR),
			hairLight = paint("E2571D", HAIR),
			iris = paint("F2A21B"),
			scarf = paint("A8201C", FABRIC),
			scarfLight = paint("D8452A", FABRIC),
			coat = paint("2B2023", "Leather"),
			cloth = paint("3B2C2C", FABRIC),
			wear = paint("8E211C", FABRIC),
			boots = paint("241A1B", "Leather"),
		},
		eyes = { tall = 0.27, wide = 0.3, slant = 13, low = 0.02, brow = 0.27, browSlant = 17 },
		mouth = { 0.2, 6 },
		rows = {
			-- hair: a cap, and flames that stand off it
			"Head Block | 1.27 0.42 1.24 | 0 0.46 0.05 | hair",
			"Head Block | 1.22 0.7 0.34 | 0 0.02 0.5 | hair",
			"Head Wedge | 0.42 0.95 0.5 | 0 0.98 -0.2 -6 | hair",
			"2 Head Wedge | 0.36 0.85 0.46 | 0.36 0.9 -0.14 6 0 -20 | hair",
			"2 Head Wedge | 0.36 0.95 0.44 | 0.3 0.86 0.28 34 0 -14 | hairLight",
			"2 Head Wedge | 0.32 0.8 0.4 | 0.56 0.52 0.24 46 0 -44 | hair",
			"Head Wedge | 0.4 1 0.44 | 0 0.7 0.56 58 | hairLight",
			"2 Head Block | 0.24 0.34 0.1 | 0.42 0.36 -0.62 0 0 -20 | hair",
			"Head Block | 0.22 0.3 0.1 | 0.06 0.42 -0.64 0 0 14 | hairLight",
			"2 Head Block | 0.1 0.5 0.26 | 0.63 0.06 -0.26 8 | hair",
			-- the scarf, its two ends over the back
			"UpperTorso Block | 1.5 0.4 1.24 | 0 0.84 0 4 | scarf | -mantle",
			"UpperTorso Block | 0.9 0.3 0.3 | -0.2 0.7 -0.58 0 0 10 | scarfLight | -mantle",
			"UpperTorso Block | 0.42 1.9 0.09 | 0.36 -0.1 0.72 -14 | scarf | tail -mantle -cloak -halfCloak",
			"UpperTorso Block | 0.36 1.5 0.09 | -0.12 0.08 0.76 -20 | scarfLight | tail -mantle -cloak -halfCloak",
			-- an open vest and rolled trousers
			"2 UpperTorso Block | 0.56 1.44 0.1 | 0.68 -0.06 -0.53 | coat | -cuirass -mantle -cloak",
			"UpperTorso Block | 2.06 1.44 0.1 | 0 -0.06 0.53 | coat | -cuirass -mantle -cloak",
			"2 LowerLeg Block | 1.12 0.24 1.12 | 0 0.1 0 | coat | -greaves",
			"2 Hand Block | 1.05 0.14 1.06 | 0 0.12 0 | scarf | -gauntlet",
		},
	}),
	VoltHerald = persona("VoltHerald", {
		palette = {
			skin = paint("E0B08E"),
			hair = paint("2A1E52", HAIR),
			hairLight = paint("35C6F0", HAIR),
			shaved = paint("3A3058", HAIR),
			iris = paint("38E1FF"),
			coat = paint("332A5C", FABRIC),
			spark = paint("57DDFF", "Neon"),
			metal = paint("C9D2E6", "Metal"),
			cloth = paint("221E38", FABRIC),
			wear = paint("43387C", FABRIC),
			boots = paint("16142A", "Leather"),
		},
		eyes = { tall = 0.23, wide = 0.31, slant = 9, low = 0.03, brow = 0.25, browSlant = 8 },
		mouth = { 0.24, 9 },
		rows = {
			-- hair: everything goes over to the left, in long flat blades
			"Head Block | 1.27 0.38 1.25 | 0 0.46 0.04 | hair",
			"Head Block | 1.23 0.6 0.32 | 0 0.1 0.5 | hair",
			"Head Wedge | 0.3 1.1 0.72 | 0.2 0.78 -0.2 0 0 64 | hair",
			"Head Wedge | 0.26 1.2 0.6 | -0.2 0.74 -0.36 0 8 78 | hairLight",
			"Head Wedge | 0.26 1 0.56 | -0.36 0.7 0.2 14 0 72 | hair",
			"Head Wedge | 0.24 0.7 0.4 | -0.68 0.44 -0.24 0 0 128 | hair",
			"Head Block | 0.5 0.26 0.1 | -0.36 0.38 -0.65 0 0 24 | hair",
			"Head Block | 0.44 0.2 0.1 | 0.12 0.42 -0.65 0 0 16 | hairLight",
			"Head Block | 0.08 0.62 0.3 | 0.64 0.12 0 0 0 0 | shaved",
			-- the tail, tied high
			"Head Block | 0.26 0.2 0.26 | 0 0.52 0.72 30 | metal | hair",
			"Head Wedge | 0.36 1.1 0.3 | 0 0.1 1 190 | hair | tail",
			"Head Wedge | 0.24 0.8 0.2 | -0.16 0.2 1.06 200 0 10 | hairLight | tail",
			-- a mark under one eye
			"Head Block | 0.05 0.16 0.05 | 0.34 -0.19 -0.6 0 -12 24 | spark | fine",
			-- a short jacket, closed off centre, its collar up
			"UpperTorso Block | 1.34 0.46 0.14 | 0 0.92 0.5 -10 | coat | -mantle",
			"2 UpperTorso Block | 0.14 0.5 0.8 | 0.62 0.92 0.08 0 0 -10 | coat | -mantle",
			"UpperTorso Block | 2.08 1.1 1.1 | 0 0.22 0 | coat | -cuirass -mantle -cloak",
			"UpperTorso Block | 0.1 1.1 0.08 | 0.34 0.22 -0.56 0 0 9 | spark | -cuirass -mantle -cloak -core",
			"2 UpperArm Block | 1.1 0.7 1.1 | 0 0.22 0 | coat",
			"2 UpperArm Block | 1.14 0.09 1.14 | 0 -0.1 0 | spark",
			"2 LowerLeg Block | 1.08 0.12 1.08 | 0 0.3 0 | spark | -greaves",
		},
	}),
	RimeWarden = persona("RimeWarden", {
		palette = {
			skin = paint("E9CDBD"),
			hair = paint("C9D8EE", HAIR),
			hairLight = paint("EEF5FF", HAIR),
			iris = paint("5C86E8"),
			ink = paint("26305C"),
			fur = paint("F1F4F8", "Sand"),
			coat = paint("2D3A78", FABRIC),
			metal = paint("BFD4F2", "Metal"),
			cloth = paint("1F2850", FABRIC),
			wear = paint("35448C", FABRIC),
			boots = paint("191F3E", "Leather"),
		},
		eyes = { tall = 0.28, wide = 0.29, slant = 3, low = 0.08, brow = 0.3, browSlant = -3 },
		mouth = { 0.14, 0 },
		rows = {
			-- hair: a level fringe, two locks that frame the face, and all the rest straight down the back
			"Head Block | 1.28 0.42 1.28 | 0 0.44 0.02 | hair",
			"Head Block | 1.26 1.1 0.36 | 0 -0.1 0.5 | hair",
			"Head Block | 0.27 0.36 0.09 | -0.42 0.34 -0.645 0 0 3 | hair",
			"Head Block | 0.27 0.3 0.09 | -0.14 0.34 -0.645 0 0 1 | hairLight",
			"Head Block | 0.27 0.36 0.09 | 0.14 0.34 -0.645 0 0 -1 | hair",
			"Head Block | 0.27 0.3 0.09 | 0.42 0.34 -0.645 0 0 -3 | hairLight",
			"2 Head Block | 0.2 1.3 0.24 | 0.6 -0.22 -0.42 0 0 3 | hair",
			"2 Head Wedge | 0.2 0.5 0.24 | 0.62 -1.08 -0.42 180 | hairLight",
			"Head Block | 1.12 1.5 0.16 | 0 -1 0.68 -5 | hair | tail",
			"Head Block | 0.62 1.7 0.1 | 0 -1.12 0.8 -7 | hairLight | tail",
			"Head Block | 0.42 0.12 0.08 | 0.44 0.52 -0.66 0 0 30 | metal",
			-- fur, and a coat to the knee, open in front
			"UpperTorso Block | 1.76 0.42 1.36 | 0 0.82 0 | fur | -mantle",
			"UpperTorso Block | 1.4 0.26 1.5 | 0 0.98 0.02 6 | fur | -mantle",
			"UpperTorso Block | 2.08 1.3 1.1 | 0 0 0 | coat | -cuirass -mantle -cloak",
			"2 LowerTorso Block | 0.72 1.7 0.12 | 0.68 -0.8 -0.6 5 0 4 | coat | tail -sash -tassets -longCoat",
			"LowerTorso Block | 2.1 1.9 0.12 | 0 -0.86 0.62 -7 | coat | tail -cloak -longCoat",
			"2 LowerArm Block | 1.1 0.9 1.1 | 0 0.1 0 | coat | -gauntlet -bladeBracer -wrap",
			"2 LowerArm Block | 1.2 0.22 1.2 | 0 -0.36 0 | fur | -gauntlet -bladeBracer -wrap",
		},
	}),
	DawnTemplar = persona("DawnTemplar", {
		palette = {
			skin = paint("8D5A3E"),
			hair = paint("C9973F", HAIR),
			hairLight = paint("F0CD78", HAIR),
			hairDark = paint("7E5A2A", HAIR),
			iris = paint("E8B53A"),
			coat = paint("EFE6D2", FABRIC),
			cape = paint("9A2F2B", FABRIC),
			gold = paint("D9A93E", "Metal"),
			gem = paint("FFE9A0", "Neon"),
			leather = paint("4A3524", "Leather"),
			cloth = paint("4B4038", FABRIC),
			wear = paint("DCCFB4", FABRIC),
			boots = paint("3A2A1E", "Leather"),
		},
		eyes = { tall = 0.29, wide = 0.3, slant = 5, low = 0, brow = 0.29, browSlant = 5 },
		mouth = { 0.22, -2 },
		rows = {
			-- hair: short, combed back in three broad waves, close at the sides, a thin circlet
			"Head Block | 1.24 0.36 1.2 | 0 0.44 0.06 | hair",
			"Head Block | 1.18 0.6 0.3 | 0 0.1 0.5 | hair",
			"2 Head Wedge | 0.4 0.52 1.1 | 0.36 0.72 0.02 -10 180 0 | hair",
			"Head Wedge | 0.4 0.42 1.1 | 0 0.72 0.02 -10 180 0 | hairLight",
			"Head Block | 0.3 0.22 0.1 | 0.3 0.46 -0.62 0 0 -26 | hairLight",
			"2 Head Block | 0.08 0.46 0.5 | 0.62 0.12 0 | hairDark",
			"Head Block | 1.3 0.08 1.3 | 0 0.32 0 | gold",
			"Head Block | 0.16 0.16 0.08 | 0 0.34 -0.68 0 0 45 | gem",
			-- the tabard, front and back, and a short cape over the left shoulder
			"UpperTorso Block | 1.24 1.56 0.1 | 0 -0.02 -0.55 | coat | -cuirass -mantle -cloak -core",
			"UpperTorso Block | 0.5 0.5 0.06 | 0 0.24 -0.62 | gold | -cuirass -mantle -cloak -core",
			"UpperTorso Block | 0.5 0.5 0.05 | 0 0.24 -0.62 0 0 45 | gold | -cuirass -mantle -cloak -core",
			"UpperTorso Block | 1.24 1.56 0.1 | 0 -0.02 0.55 | coat | -cuirass -mantle -cloak",
			"LowerTorso Block | 1.2 1.6 0.1 | 0 -0.84 -0.58 4 | coat | tail -sash -tassets -longCoat",
			"LowerTorso Block | 1.2 1.6 0.1 | 0 -0.84 0.58 -4 | coat | tail -cloak -longCoat",
			"UpperTorso Block | 1 0.22 1.36 | -0.76 0.86 0 0 0 8 | cape | -mantle -cloak -halfCloak",
			"UpperTorso Block | 1.06 2 0.1 | -0.66 -0.16 0.7 -8 | cape | tail -mantle -cloak -halfCloak",
			"LowerTorso Block | 2.1 0.3 1.12 | 0 0.08 0 | leather | -belt -sash",
			"LowerTorso Block | 0.36 0.36 0.08 | 0 0.08 -0.6 | gold | -belt -sash",
			"2 LowerArm Block | 1.08 0.14 1.08 | 0 0.3 0 | gold | -gauntlet",
		},
	}),
}) :: { [string]: Persona }

local STYLES: { [string]: { Block } } = {}
for id, rows in Hairs do
	local blocks: { Block } = {}
	for _, row in rows do
		-- said of every piece, whatever it is painted with
		read(row .. (if #string.split(row, "|") > 4 then " hair" else " | hair"), blocks)
	end
	for _, block in blocks do
		table.freeze(block)
	end
	STYLES[id] = table.freeze(blocks) :: any
end
Personas.STYLES = table.freeze(STYLES)

-- What of a persona shows under armour made of these pieces (Config/Cosmetics `Set.pieces`); from afar without the fine.
-- `hair`: another style than their own (an id of Config/Hairs).
function Personas.shown(who: Persona, pieces: { string }, fine: boolean, hair: string?): { Block }
	local out: { Block } = {}
	local style: { Block }? = if hair then STYLES[hair] else nil
	if style then
		table.move(style, 1, #style, 1, out)
	end
	for _, block in who.blocks do
		local covered = block.hair and style ~= nil
		for _, piece in block.under do
			covered = covered or table.find(pieces, piece) ~= nil
		end
		if not covered and (fine or not block.fine) then
			table.insert(out, block)
		end
	end
	return out
end

return table.freeze(Personas)
