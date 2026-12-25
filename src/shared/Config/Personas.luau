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

	`shirt`, where there is one, is the chest: skin under an open vest.

	Bands round a limb are written as a layer and a height ("Shell"), and Config/Clothing knows how wide that is: that is what
	keeps cloth off cloth. The waist is left to the sign of rank worn there (Clothing.WAIST).

	`part` says what of it lives: eyes blink, lids and brows follow the mood, tails of cloth and hair hang and trail, and a hem
	(`lead`) goes with the tail it is sewn to.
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
	lead: Block?,
	hair: boolean, -- of the hair: gone when another style is worn (Config/Hairs)
}
export type Paint = { hex: string, material: string }
export type Persona = {
	classId: string,
	palette: { [string]: Paint },
	blocks: { Block },
}

local Clothing = require("./Clothing")
local Hairs = require("./Hairs")

local Personas = {}

Personas.MOST = 84 -- blocks of one persona

--------------------------------------------------------------------------------
-- A row is "[2] Limb Shape | size | place and turn | paint | what else". 2: one on each side, the left the mirror image of
-- the right. The size of a Shell is its layer and its height, its place a height and degrees about each axis. What else: a
-- Part, `fine`, `hem` (sewn to the tail of the row before), and after a minus a piece of armour, or a place of the body with
-- all the pieces that go there.
--------------------------------------------------------------------------------

local PLACES: { [string]: { string } } = {
	forearm = { "gauntlet", "bladeBracer", "coilBracer", "wrap" },
	shin = { "greaves", "boots" },
	foot = { "boots" },
	shoulder = {
		"roundPauldron",
		"spikedPauldron",
		"finPauldron",
		"crystalPauldron",
		"slabPauldron",
	},
	collar = { "mantle", "cloak", "halfCloak", "collarWings" },
	chest = { "cuirass" },
	breast = { "cuirass", "core", "coreStar", "harness" },
	skirt = { "longCoat", "cloak" },
	apron = { "longCoat", "tassets", "sash" },
}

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
	if shape == "Shell" then
		local shift: number
		size, shift = Clothing.shell(limb, size[1], size[2])
		at = { shift, at[1], 0, at[2] or 0, at[3] or 0, at[4] or 0 }
		shape = "Block"
	end
	local paint = string.match(fields[4], "%a+") :: string
	local part: Part? = nil
	local fine, hem = false, false
	local hair = limb == "Head" and (string.sub(paint, 1, 4) == "hair" or paint == "shaved")
	local under: { string } = {}
	for word in string.gmatch(fields[5] or "", "%S+") do
		if string.sub(word, 1, 1) == "-" then
			local piece = string.sub(word, 2)
			local all = PLACES[piece] or { piece }
			table.move(all, 1, #all, #under + 1, under)
		elseif word == "hem" then
			hem, part = true, "tail"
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
	local before = #into - #sides
	for i, side in sides do
		local lead: Block? = if hem then into[before + i] else nil
		assert(not hem or lead and lead.part == "tail", "a hem without its tail: " .. row)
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
			under = if lead then lead.under else under, -- what takes the tail takes its hem
			lead = lead,
			hair = hair,
		})
	end
end

-- Rows as blocks, for what is worn over a persona and made the same way (Config/RankSash).
function Personas.blocks(rows: { string }): { Block }
	local out: { Block } = {}
	for _, row in rows do
		read(row, out)
	end
	for _, block in out do
		table.freeze(block)
	end
	return table.freeze(out) :: any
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
			shirt = paint("C98C66"),
			vest = paint("7A1F1B", FABRIC),
			wrap = paint("D8C3A0", FABRIC),
			brass = paint("B5792F", "Metal"),
			cloth = paint("3B2C2C", FABRIC),
			wear = paint("8E211C", FABRIC),
			boots = paint("241A1B", "Leather"),
		},
		eyes = { tall = 0.27, wide = 0.3, slant = 13, low = 0.02, brow = 0.27, browSlant = 17 },
		mouth = { 0.2, 6 },
		rows = {
			-- hair: a cap, and flames that stand off it
			"Head Block | 1.27 0.42 1.24 | 0 0.46 0.05 | hair",
			"Head Block | 1.22 0.7 0.36 | 0 0.02 0.5 | hair",
			"Head Wedge | 0.42 0.95 0.5 | 0 0.98 -0.2 -6 | hair",
			"2 Head Wedge | 0.36 0.85 0.46 | 0.36 0.9 -0.14 6 0 -20 | hair",
			"2 Head Wedge | 0.36 0.95 0.44 | 0.3 0.86 0.28 34 0 -14 | hairLight",
			"2 Head Wedge | 0.32 0.8 0.4 | 0.56 0.52 0.24 46 0 -44 | hair",
			"Head Wedge | 0.4 1 0.44 | 0 0.7 0.56 58 | hairLight",
			"2 Head Block | 0.24 0.34 0.1 | 0.42 0.36 -0.62 0 0 -20 | hair",
			"Head Block | 0.22 0.3 0.1 | 0.06 0.42 -0.64 0 0 14 | hairLight",
			"2 Head Block | 0.1 0.5 0.26 | 0.63 0.06 -0.26 8 | hair",
			-- a fighter's vest, open over a bandaged waist: broad lapels, sloped shoulders, a split skirt
			"UpperTorso Shell | 1 0.62 | -0.46 | wrap | -chest",
			"UpperTorso Shell | 2 0.1 | -0.34 0 0 4 | coat | fine -chest",
			"UpperTorso Block | 2.12 1.42 0.1 | 0 0.02 0.58 | vest | -chest",
			"2 UpperTorso Block | 0.07 1.42 1.1 | 1.055 0.02 0 | vest | -chest",
			"2 UpperTorso Block | 0.74 1.42 0.1 | 0.7 0.02 -0.58 | vest | -chest",
			"2 UpperTorso Block | 0.2 1.5 0.08 | 0.36 0.04 -0.65 0 0 -8 | coat | -breast",
			"2 UpperTorso Wedge | 1.16 0.3 0.84 | 0.67 0.93 0 0 -90 0 | vest | -mantle -cloak",
			"2 UpperArm Shell | 3 0.26 | 0.5 | vest | -shoulder",
			"2 UpperArm Shell | 4 0.07 | 0.38 | coat | fine -shoulder",
			"2 LowerTorso Block | 0.76 0.94 0.09 | 0.62 -0.58 -0.7 5 0 4 | vest | tail -apron",
			"2 LowerTorso Block | 0.8 0.1 0.13 | 0.65 -1.01 -0.74 5 0 4 | coat | hem fine",
			"LowerTorso Block | 1.94 1.04 0.09 | 0 -0.62 0.72 -7 | vest | tail -skirt",
			"LowerTorso Block | 1.98 0.1 0.13 | 0 -1.1 0.78 -7 | coat | hem fine",
			-- the scarf: two turns, a knot, and its ends over the back
			"UpperTorso Block | 1.44 0.3 1.3 | 0 0.9 -0.02 0 5 | scarf | -mantle",
			"UpperTorso Block | 1.3 0.24 1.44 | 0 1.06 0.01 3 -6 | scarfLight | -mantle",
			"UpperTorso Block | 0.32 0.34 0.22 | 0.42 0.76 -0.78 0 0 22 | scarfLight | fine -mantle",
			"UpperTorso Block | 0.4 1.9 0.08 | 0.36 -0.02 0.84 -13 0 3 | scarf | tail -collar",
			"UpperTorso Block | 0.34 1.5 0.08 | -0.14 0.14 0.93 -19 0 -4 | scarfLight | tail -collar",
			-- fists: bandages to the elbow, leather bands and a guard along the arm
			"2 LowerArm Shell | 1 0.74 | -0.06 | wrap | -forearm",
			"2 LowerArm Shell | 2 0.1 | 0.2 0 0 5 | coat | -forearm",
			"2 LowerArm Shell | 2 0.1 | -0.3 0 0 -5 | coat | -forearm",
			"2 LowerArm Block | 0.1 0.56 0.5 | 0.5 -0.05 0 | coat | -forearm",
			"2 LowerArm Block | 0.06 0.15 0.15 | 0.57 -0.05 0 45 | brass | fine -forearm",
			"2 Hand Shell | 1 0.16 | 0.05 | wrap | -gauntlet",
			-- wide trousers gathered under the knee, bound shins, heavy shoes
			"2 UpperLeg Shell | 2 0.84 | -0.06 | cloth | -tassets",
			"2 LowerLeg Shell | 4 0.4 | 0.3 | cloth | -shin",
			"2 LowerLeg Shell | 5 0.1 | 0.1 | coat | fine -shin",
			"2 LowerLeg Shell | 1 0.5 | -0.2 | wrap | -shin",
			"2 LowerLeg Shell | 2 0.08 | -0.16 0 0 6 | coat | fine -shin",
			"2 Foot Block | 0.98 0.34 1.18 | 0.02 0 -0.06 | boots | -foot",
			"2 Foot Wedge | 0.9 0.2 0.3 | 0.02 -0.03 -0.8 | coat | -foot",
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
			lining = paint("5B4FA8", FABRIC),
			leather = paint("1B1730", "Leather"),
			cloth = paint("221E38", FABRIC),
			wear = paint("43387C", FABRIC),
			boots = paint("16142A", "Leather"),
		},
		eyes = { tall = 0.23, wide = 0.31, slant = 9, low = 0.03, brow = 0.25, browSlant = 8 },
		mouth = { 0.24, 9 },
		rows = {
			-- hair: everything goes over to the left, in long flat blades
			"Head Block | 1.27 0.38 1.25 | 0 0.46 0.04 | hair",
			"Head Block | 1.23 0.6 0.34 | 0 0.1 0.51 | hair",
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
			-- a rider's jacket closed off centre: a high split collar, sloped shoulders, two long points behind
			"UpperTorso Shell | 1 1.36 | 0.1 | coat | -chest",
			"UpperTorso Shell | 2 0.12 | -0.53 | leather | -chest",
			"UpperTorso Block | 1.2 1.18 0.08 | -0.4 0.15 -0.6 | lining | -breast",
			"UpperTorso Block | 0.08 1.24 0.07 | 0.24 0.14 -0.65 0 0 9 | spark | -breast",
			"2 UpperTorso Wedge | 1.14 0.24 0.8 | 0.65 0.9 0 0 -90 0 | coat | -mantle -cloak",
			"2 UpperTorso Block | 0.1 0.6 0.86 | 0.7 1.04 0.1 0 0 -16 | coat | -collar",
			"2 UpperTorso Block | 0.06 0.5 0.78 | 0.6 1.05 0.08 0 0 -16 | lining | fine -collar",
			"UpperTorso Block | 1.36 0.62 0.1 | 0 1.03 0.62 -12 | coat | -collar",
			"2 UpperArm Block | 0.86 0.12 0.94 | 0.09 0.64 0 0 0 -11 | metal | -shoulder",
			"2 UpperArm Block | 0.5 0.06 0.98 | 0.2 0.57 0 0 0 -11 | spark | fine -shoulder",
			"2 LowerTorso Block | 0.62 1.34 0.08 | 0.52 -0.74 0.74 -8 0 5 | coat | tail -skirt",
			"2 LowerTorso Block | 0.66 0.08 0.12 | 0.575 -1.37 0.83 -8 0 5 | spark | hem fine",
			"UpperTorso Block | 0.5 1.7 0.07 | -0.6 -0.1 0.86 -9 0 3 | lining | tail -collar",
			-- sleeves to the elbow, and long gloves with a flared cuff
			"2 UpperArm Shell | 1 0.86 | 0.12 | coat",
			"2 UpperArm Shell | 2 0.08 | -0.2 | spark",
			"2 LowerArm Shell | 2 0.62 | -0.2 | leather | -forearm",
			"2 LowerArm Shell | 3 0.2 | 0.18 | leather | -forearm",
			"2 LowerArm Shell | 4 0.07 | 0.27 | metal | -forearm",
			"2 Hand Shell | 2 0.18 | 0.05 | leather | -gauntlet",
			"2 Hand Block | 0.1 0.12 0.5 | 0.42 0.05 0 | metal | fine -gauntlet",
			-- close trousers with a lit seam, guarded knees, boots with a fin
			"2 UpperLeg Block | 0.05 1 0.12 | 0.46 0 0 | spark | fine -tassets",
			"2 UpperLeg Shell | 1 0.12 | -0.16 0 0 -6 | leather | -tassets",
			"2 LowerLeg Block | 0.6 0.34 0.12 | 0.02 0.42 -0.5 -8 | metal | -shin",
			"2 LowerLeg Shell | 1 0.74 | -0.2 | leather | -shin",
			"2 LowerLeg Shell | 2 0.12 | 0.14 | metal | -shin",
			"2 LowerLeg Wedge | 0.07 0.56 0.36 | 0.5 -0.12 0.24 0 180 | spark | -shin",
			"2 Foot Block | 0.96 0.34 1.14 | 0.02 0 -0.04 | leather | -foot",
			"2 Foot Wedge | 0.88 0.22 0.36 | 0.02 -0.02 -0.79 | lining | -foot",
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
			lining = paint("A9C2EA", FABRIC),
			leather = paint("23294C", "Leather"),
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
			"2 Head Block | 0.2 1.3 0.24 | 0.6 -0.22 -0.43 0 0 3 | hair",
			"2 Head Wedge | 0.2 0.5 0.24 | 0.62 -1.08 -0.43 180 | hairLight",
			"Head Block | 1.12 1.5 0.16 | 0 -1 0.68 -5 | hair | tail",
			"Head Block | 0.62 1.7 0.1 | 0 -1.12 0.8 -7 | hairLight | tail",
			"Head Block | 0.42 0.12 0.08 | 0.44 0.52 -0.66 0 0 30 | metal",
			-- a long winter robe: a crossed collar, fur round the shoulders, skirts to the shin in four panels
			"UpperTorso Shell | 1 1.54 | 0 | coat | -chest",
			"UpperTorso Block | 0.24 1.36 0.08 | 0.3 0.1 -0.6 0 0 -26 | lining | -breast",
			"UpperTorso Block | 0.24 1.5 0.08 | -0.24 0.03 -0.65 0 0 26 | lining | -breast",
			"UpperTorso Block | 1.72 0.36 1.38 | 0 0.86 0 | fur | -mantle -cloak",
			"UpperTorso Block | 1.4 0.24 1.5 | 0 1.05 0.02 5 | fur | -mantle -cloak",
			"2 UpperTorso Ball | 0.56 0.56 0.56 | 0.9 0.88 -0.3 | fur | -mantle -cloak",
			"2 UpperTorso Ball | 0.62 0.62 0.62 | 0.92 0.88 0.26 | fur | -mantle -cloak",
			"UpperTorso Block | 0.3 0.3 0.1 | 0 0.66 -0.72 0 0 45 | metal | fine -mantle -cloak",
			"2 LowerTorso Block | 0.84 1.8 0.09 | 0.6 -1 -0.76 5 0 3 | coat | tail -apron",
			"2 LowerTorso Block | 0.88 0.12 0.13 | 0.644 -1.86 -0.834 5 0 3 | lining | hem",
			"LowerTorso Block | 2 1.9 0.09 | 0 -1.04 0.76 -6 | coat | tail -skirt",
			"LowerTorso Block | 2.04 0.12 0.13 | 0 -1.94 0.855 -6 | lining | hem",
			"2 LowerTorso Block | 0.09 1.5 1 | 1.12 -0.88 0 0 0 5 | coat | -apron -skirt",
			-- sleeves that widen to a cuff of fur, dark gloves
			"2 UpperArm Shell | 2 1 | 0.04 | coat | -shoulder",
			"2 LowerArm Shell | 4 0.46 | 0.1 | coat | -forearm",
			"2 LowerArm Block | 0.94 0.3 1.16 | 0.06 -0.24 0.05 | coat | -forearm",
			"2 LowerArm Block | 0.98 0.16 1.24 | 0.08 -0.42 0.06 | fur | -forearm",
			"2 Hand Shell | 1 0.22 | 0 | leather | -gauntlet",
			-- high boots turned over with fur
			"2 LowerLeg Shell | 2 0.8 | -0.16 | leather | -shin",
			"2 LowerLeg Shell | 3 0.14 | 0.26 | fur | -shin",
			"2 LowerLeg Block | 0.3 0.3 0.08 | 0.02 0.02 -0.54 0 0 45 | metal | fine -shin",
			"2 Foot Block | 0.98 0.34 1.12 | 0.02 0 -0.04 | leather | -foot",
			"2 Foot Wedge | 0.9 0.2 0.32 | 0.02 -0.03 -0.76 | coat | -foot",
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
			steel = paint("B8B2A6", "Metal"),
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
			"Head Block | 1.43 0.08 1.43 | 0 0.32 0 | gold",
			"Head Block | 0.16 0.16 0.08 | 0 0.34 -0.71 0 0 45 | gem",
			-- a templar's coat under half a harness: gorget, breastplate, lames on the shoulders, plates at the hip
			"UpperTorso Shell | 1 1.54 | 0 | coat | -chest",
			"UpperTorso Block | 1.56 0.86 0.1 | 0 0.24 -0.61 | steel | -breast",
			"UpperTorso Block | 1.2 0.24 0.09 | 0 -0.29 -0.59 | steel | -breast",
			"UpperTorso Block | 0.74 0.2 0.09 | 0 -0.5 -0.575 | steel | -breast",
			"UpperTorso Block | 1.6 0.08 0.14 | 0 0.65 -0.62 | gold | -breast",
			"UpperTorso Block | 0.44 0.44 0.06 | 0 0.26 -0.69 | gold | -breast",
			"UpperTorso Block | 0.44 0.44 0.05 | 0 0.26 -0.705 0 0 45 | gold | -breast",
			"UpperTorso Block | 1.26 0.3 1.26 | 0 0.93 0 | steel | -mantle",
			"UpperTorso Block | 1.42 0.08 1.42 | 0 1.09 0 | gold | -mantle",
			"2 UpperTorso Wedge | 1.12 0.2 0.76 | 0.66 0.88 0 0 -90 0 | coat | -mantle -cloak",
			"2 UpperArm Block | 0.94 0.16 1 | 0.1 0.68 0 0 0 -10 | steel | -shoulder",
			"2 UpperArm Block | 0.9 0.16 0.95 | 0.13 0.52 0 0 0 -14 | steel | -shoulder",
			"2 UpperArm Block | 0.86 0.16 0.9 | 0.15 0.36 0 0 0 -18 | gold | -shoulder",
			"2 LowerTorso Block | 0.1 0.62 0.86 | 1.16 -0.46 0 0 0 11 | steel | -apron",
			"2 LowerTorso Block | 0.13 0.08 0.9 | 1.215 -0.74 0 0 0 11 | gold | fine -apron",
			-- the tabard before and behind, and a cape from the left shoulder
			"LowerTorso Block | 1.16 1.7 0.08 | 0 -0.98 -0.72 4 | coat | tail -apron",
			"LowerTorso Block | 1.2 0.12 0.12 | 0 -1.78 -0.776 4 | gold | hem",
			"LowerTorso Block | 1.16 1.7 0.08 | 0 -0.98 0.72 -4 | coat | tail -skirt",
			"LowerTorso Block | 1.2 0.12 0.12 | 0 -1.78 0.776 -4 | gold | hem",
			"UpperTorso Block | 1 0.2 1.42 | -0.8 0.95 0.02 0 0 9 | cape | -collar",
			"UpperTorso Block | 0.26 0.26 0.1 | -0.5 0.84 -0.74 0 0 45 | gold | fine -collar",
			"UpperTorso Block | 1.04 2.3 0.08 | -0.68 -0.3 0.82 -8 | cape | tail -collar",
			"UpperTorso Block | 1.08 0.1 0.12 | -0.68 -1.38 0.97 -8 | gold | hem",
			-- vambraces and knee boots, rimmed in gold
			"2 UpperArm Shell | 1 0.8 | -0.12 | coat",
			"2 LowerArm Shell | 2 0.72 | -0.06 | steel | -forearm",
			"2 LowerArm Shell | 3 0.08 | 0.28 | gold | -forearm",
			"2 LowerArm Shell | 3 0.08 | -0.36 | gold | -forearm",
			"2 Hand Shell | 1 0.2 | 0.02 | leather | -gauntlet",
			"2 LowerLeg Shell | 2 0.86 | -0.14 | leather | -shin",
			"2 LowerLeg Shell | 3 0.1 | 0.28 | gold | -shin",
			"2 LowerLeg Block | 0.62 0.36 0.12 | 0.02 0.46 -0.54 -8 | steel | -shin",
			"2 Foot Block | 0.98 0.34 1.14 | 0.02 0 -0.05 | leather | -foot",
			"2 Foot Wedge | 0.9 0.2 0.34 | 0.02 -0.03 -0.79 | steel | -foot",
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
