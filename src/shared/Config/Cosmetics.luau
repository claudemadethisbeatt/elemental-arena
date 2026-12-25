--!strict
--[[
	Everything a fighter can wear, as data. A LOOK is one armour set of a class in one finish; the catalogue is built here
	from nine sets and four finishes per class, 144 in all, so no look is a model somebody has to keep in step with the
	others: every set is a short list of blocks fixed to limbs, and every finish says what they are made of. An EXTRA is one
	small thing worn over any look, made of the same blocks and in that look's finish.

	Beside them there are drop colours, falls, knockout bursts and titles; hair, gestures and cards are in Config/Expression.
	Shared/Cosmetics says who may wear what. None of it is known to the server's combat code, no block collides or can be
	hit, and no entry carries a combat number (tests/Wardrobe.spec).
]]

export type Shape = "Block" | "Wedge" | "Ball" | "Cylinder"
-- What a block is made of: the finish decides each.
export type Role = "plate" | "trim" | "cloth" | "glow"
export type Block = {
	limb: string, -- a part of the R15 body
	shape: Shape,
	size: { number },
	at: { number }, -- x, y, z from the limb's middle, then degrees about each axis
	role: Role,
	spin: number?, -- turns a minute about its own middle: halos and sigils
	piece: string, -- which piece of the set it belongs to
}
-- `pieces`: the names of what it is made of, for whatever has to make room under it (Config/Personas).
export type Set = { id: string, name: string, pieces: { string }, blocks: { Block } }
export type Finish = {
	id: string,
	name: string,
	plate: string, -- Enum.Material names
	trim: string,
	-- how the class's own colours are bent: 0 keeps them, up to 1 goes all the way to `toward`
	toward: string,
	bend: number,
	dark: number, -- how dark the plates are, 0 to 1
}
export type Look = {
	id: string,
	classId: string,
	name: string,
	level: number,
	set: Set,
	finish: Finish,
	tier: string,
}
-- `instead`: the pieces of a look that make room for it.
export type Extra = {
	id: string,
	name: string,
	level: number,
	hint: string?,
	hex: string?,
	clip: string?,
	blocks: { Block },
	instead: { string },
}
export type Item = {
	id: string,
	name: string,
	level: number,
	hint: string?,
	hex: string?,
	clip: string?,
	place: boolean?, -- found somewhere in the valley (Config/Discoveries), not won
}

local Clothing = require("./Clothing")

local Cosmetics = {}

--------------------------------------------------------------------------------
-- Pieces. Rows of { limb, shape, size, place, role, spin }; a limb without a side is worn on both. A Shell is a band round
-- the limb: { layer, height } and { height above its middle, degrees }, as wide as Config/Clothing says that layer is.
--------------------------------------------------------------------------------

local SIDED = { "Shoulder", "Forearm", "Fist", "Thigh", "Shin", "Boot" }
local LIMBS: { [string]: string } = {
	Shoulder = "UpperArm",
	Forearm = "LowerArm",
	Fist = "Hand",
	Thigh = "UpperLeg",
	Shin = "LowerLeg",
	Boot = "Foot",
	Chest = "UpperTorso",
	Hips = "LowerTorso",
	Head = "Head",
}

type Row = { any }

local PIECES: { [string]: { Row } } = {
	-- shoulders
	roundPauldron = {
		{ "Shoulder", "Ball", { 1.2, 1.2, 1.2 }, { 0.16, 0.42, 0 }, "plate" },
		{ "Shoulder", "Shell", { 4, 0.1 }, { 0.02, 0, 0, -6 }, "trim" },
		{ "Shoulder", "Shell", { 2, 0.3 }, { -0.14, 0, 0, -4 }, "plate" },
	},
	spikedPauldron = {
		{ "Shoulder", "Block", { 1.06, 0.3, 1.1 }, { 0.12, 0.62, 0, 0, 0, -14 }, "plate" },
		{ "Shoulder", "Block", { 0.96, 0.24, 1.02 }, { 0.16, 0.36, 0, 0, 0, -20 }, "plate" },
		{ "Shoulder", "Block", { 1.1, 0.08, 1.14 }, { 0.14, 0.48, 0, 0, 0, -14 }, "trim" },
		{ "Shoulder", "Wedge", { 0.36, 0.8, 0.46 }, { 0.36, 1.08, 0, 0, 90, 0 }, "trim" },
	},
	finPauldron = {
		{ "Shoulder", "Block", { 1.02, 0.26, 1.06 }, { 0.12, 0.62, 0, 0, 0, -18 }, "plate" },
		{ "Shoulder", "Block", { 0.9, 0.16, 0.98 }, { 0.17, 0.4, 0, 0, 0, -24 }, "trim" },
		{ "Shoulder", "Wedge", { 0.14, 1.3, 0.8 }, { 0.52, 0.96, 0.1, 0, 0, -24 }, "glow" },
	},
	crystalPauldron = {
		{ "Shoulder", "Shell", { 4, 0.16 }, { 0.3, 0, 0, -8 }, "trim" },
		{ "Shoulder", "Block", { 0.72, 0.84, 0.72 }, { 0.18, 0.66, 0, 20, 45, -18 }, "plate" },
		{ "Shoulder", "Block", { 0.36, 1.1, 0.36 }, { 0.42, 0.86, 0.22, -12, 45, -34 }, "glow" },
	},
	slabPauldron = {
		{ "Shoulder", "Block", { 1.24, 0.26, 1.3 }, { 0.24, 0.72, 0, 0, 0, -10 }, "plate" },
		{ "Shoulder", "Block", { 1.14, 0.22, 1.2 }, { 0.26, 0.46, 0, 0, 0, -16 }, "plate" },
		{ "Shoulder", "Block", { 1.02, 0.2, 1.1 }, { 0.26, 0.24, 0, 0, 0, -22 }, "plate" },
		{ "Shoulder", "Block", { 1.28, 0.08, 1.34 }, { 0.26, 0.88, 0, 0, 0, -10 }, "trim" },
	},
	-- hands and forearms
	wrap = {
		{ "Forearm", "Shell", { 1, 0.72 }, { -0.04 }, "cloth" },
		{ "Forearm", "Shell", { 2, 0.12 }, { 0.18, 0, 0, 5 }, "cloth" },
		{ "Forearm", "Shell", { 2, 0.12 }, { -0.2, 0, 0, -5 }, "cloth" },
	},
	gauntlet = {
		{ "Forearm", "Shell", { 2, 0.78 }, { -0.06 }, "plate" },
		{ "Forearm", "Shell", { 4, 0.2 }, { 0.26 }, "plate" },
		{ "Forearm", "Shell", { 5, 0.08 }, { 0.36 }, "trim" },
		{ "Forearm", "Shell", { 3, 0.08 }, { -0.42 }, "trim" },
		{ "Fist", "Shell", { 2, 0.2 }, { 0.03 }, "plate" },
	},
	bladeBracer = {
		{ "Forearm", "Shell", { 2, 0.72 }, { -0.04 }, "plate" },
		{ "Forearm", "Shell", { 3, 0.08 }, { 0.26 }, "trim" },
		{ "Forearm", "Wedge", { 0.12, 0.66, 0.96 }, { 0.54, 0.06, 0, 0, 180, 0 }, "glow" },
	},
	coilBracer = {
		{ "Forearm", "Shell", { 1, 0.74 }, { -0.04 }, "plate" },
		{ "Forearm", "Shell", { 3, 0.1 }, { 0.26 }, "glow" },
		{ "Forearm", "Shell", { 2, 0.1 }, { 0 }, "trim" },
		{ "Forearm", "Shell", { 3, 0.1 }, { -0.26 }, "glow" },
	},
	-- body
	sash = {
		{ "Hips", "Shell", { 2, 0.4 }, { 0.04 }, "cloth" },
		{ "Hips", "Block", { 0.46, 1.4, 0.08 }, { -0.66, -0.82, -0.74, 6, 0, 0 }, "cloth" },
		{ "Hips", "Block", { 0.36, 1.1, 0.08 }, { -0.34, -0.7, -0.68, 5, 0, 4 }, "cloth" },
	},
	belt = {
		{ "Hips", "Shell", { 2, 0.32 }, { 0.03 }, "plate" },
		{ "Hips", "Block", { 0.44, 0.4, 0.08 }, { 0, 0.05, -0.6 }, "trim" },
	},
	core = {
		{ "Chest", "Block", { 1.6, 0.9, 0.12 }, { 0, 0.24, -0.62 }, "plate" },
		{ "Chest", "Block", { 1.1, 0.4, 0.1 }, { 0, -0.36, -0.6 }, "plate" },
		{ "Chest", "Block", { 1.66, 0.08, 0.16 }, { 0, 0.71, -0.63 }, "trim" },
		{ "Chest", "Cylinder", { 0.14, 0.6, 0.6 }, { 0, 0.24, -0.67, 0, 90, 0 }, "trim" },
		{ "Chest", "Cylinder", { 0.14, 0.42, 0.42 }, { 0, 0.24, -0.7, 0, 90, 0 }, "glow" },
	},
	cuirass = {
		{ "Chest", "Shell", { 2, 1.1 }, { 0.22 }, "plate" },
		{ "Chest", "Shell", { 1, 0.42 }, { -0.52 }, "cloth" },
		{ "Chest", "Shell", { 3, 0.1 }, { -0.34 }, "trim" },
		{ "Chest", "Block", { 0.84, 0.66, 0.1 }, { 0.5, 0.36, -0.62, 0, 0, -7 }, "plate" },
		{ "Chest", "Block", { 0.84, 0.66, 0.1 }, { -0.5, 0.36, -0.62, 0, 0, 7 }, "plate" },
		{ "Chest", "Block", { 1.3, 0.22, 1.28 }, { 0, 0.87, 0 }, "trim" },
		{ "Chest", "Block", { 0.14, 0.9, 0.1 }, { 0, 0.22, -0.66 }, "glow" },
	},
	harness = {
		{ "Chest", "Block", { 0.26, 1.9, 1.28 }, { 0, 0.04, 0, 0, 0, 38 }, "trim" },
		{ "Chest", "Block", { 0.26, 1.9, 1.32 }, { 0, 0.04, 0, 0, 0, -38 }, "trim" },
		{ "Chest", "Cylinder", { 1.38, 0.46, 0.46 }, { 0, 0.04, 0, 0, 90, 0 }, "plate" },
	},
	mantle = {
		{ "Chest", "Wedge", { 1.42, 0.4, 1.06 }, { 0.74, 0.92, 0.02, 0, -90, 0 }, "cloth" },
		{ "Chest", "Wedge", { 1.42, 0.4, 1.06 }, { -0.74, 0.92, 0.02, 0, 90, 0 }, "cloth" },
		{ "Chest", "Block", { 2.58, 0.1, 1.48 }, { 0, 0.71, 0.02 }, "trim" },
		{ "Chest", "Block", { 2.1, 0.8, 0.09 }, { 0, 0.28, 0.72, -4, 0, 0 }, "cloth" },
	},
	cloak = {
		{ "Chest", "Block", { 1.7, 0.34, 1.36 }, { 0, 0.86, 0.07 }, "trim" },
		{ "Chest", "Block", { 2, 1.56, 0.09 }, { 0, 0.02, 0.8, -4, 0, 0 }, "cloth" },
		{ "Hips", "Block", { 2.2, 1.7, 0.09 }, { 0, -0.7, 0.94, -7, 0, 0 }, "cloth" },
		{ "Hips", "Block", { 2.22, 0.12, 0.12 }, { 0, -1.5, 1.04, -7, 0, 0 }, "trim" },
	},
	halfCloak = {
		{ "Chest", "Block", { 1, 0.24, 1.44 }, { -0.74, 0.9, 0.04, 0, 0, 8 }, "trim" },
		{ "Chest", "Block", { 1.06, 2.4, 0.09 }, { -0.66, -0.36, 0.84, -7, 0, 0 }, "cloth" },
		{ "Chest", "Block", { 1.1, 0.1, 0.13 }, { -0.66, -1.53, 0.98, -7, 0, 0 }, "trim" },
	},
	-- legs
	greaves = {
		{ "Shin", "Shell", { 2, 0.84 }, { -0.1 }, "plate" },
		{ "Shin", "Shell", { 3, 0.08 }, { 0.26 }, "trim" },
		{ "Shin", "Shell", { 3, 0.08 }, { -0.46 }, "trim" },
		{ "Shin", "Block", { 0.56, 0.4, 0.14 }, { 0.02, 0.44, -0.54, -8, 0, 0 }, "trim" },
	},
	boots = {
		{ "Shin", "Shell", { 1, 0.8 }, { -0.18 }, "cloth" },
		{ "Shin", "Shell", { 3, 0.26 }, { -0.42 }, "trim" },
		{ "Shin", "Shell", { 2, 0.1 }, { 0.16 }, "trim" },
		{ "Boot", "Block", { 0.98, 0.34, 1.16 }, { 0.02, 0, -0.05 }, "plate" },
		{ "Boot", "Wedge", { 0.9, 0.22, 0.34 }, { 0.02, -0.02, -0.8 }, "plate" },
	},
	tassets = {
		{ "Thigh", "Shell", { 3, 0.34 }, { 0.36, 0, 0, 5 }, "plate" },
		{ "Thigh", "Shell", { 2, 0.4 }, { 0.06, 0, 0, 3 }, "plate" },
		{ "Thigh", "Shell", { 4, 0.07 }, { 0.2, 0, 0, 5 }, "trim" },
	},
	-- head
	band = {
		{ "Head", "Block", { 1.45, 0.22, 1.45 }, { 0, 0.28, 0 }, "cloth" },
		{ "Head", "Block", { 0.2, 0.7, 0.08 }, { 0.2, 0, 0.77, 14, 0, 10 }, "cloth" },
	},
	horns = {
		{ "Head", "Wedge", { 0.2, 0.7, 0.34 }, { 0.42, 0.72, 0, -16, 90, 0 }, "plate" },
		{ "Head", "Wedge", { 0.2, 0.7, 0.34 }, { -0.42, 0.72, 0, -16, -90, 0 }, "plate" },
	},
	visor = {
		{ "Head", "Block", { 1.26, 0.26, 0.3 }, { 0, 0.12, -0.52 }, "plate" },
		{ "Head", "Block", { 1.1, 0.07, 0.06 }, { 0, 0.12, -0.69 }, "glow" },
	},
	crown = {
		{ "Head", "Cylinder", { 0.2, 1.4, 1.4 }, { 0, 0.53, 0, 0, 0, 90 }, "trim" },
		{ "Head", "Wedge", { 0.14, 0.44, 0.24 }, { 0, 0.78, -0.62 }, "glow" },
	},
	-- accents, each class's own
	embers = {
		{ "Shoulder", "Ball", { 0.24, 0.24, 0.24 }, { 0.7, 1.2, 0.2 }, "glow" },
		{ "Shoulder", "Ball", { 0.16, 0.16, 0.16 }, { 0.3, 1.5, -0.2 }, "glow" },
	},
	arcs = {
		{ "Chest", "Block", { 0.1, 1.5, 0.1 }, { 0.8, 1, 0.8, 0, 0, 28 }, "glow", 9 },
		{ "Chest", "Block", { 0.1, 1.5, 0.1 }, { -0.8, 1, 0.8, 0, 0, -28 }, "glow", -9 },
	},
	shards = {
		{ "Chest", "Block", { 0.3, 0.9, 0.3 }, { 1, 0.9, 0.9, 10, 45, 24 }, "glow", 4 },
		{ "Chest", "Block", { 0.3, 0.9, 0.3 }, { -1, 0.9, 0.9, 10, 45, -24 }, "glow", -4 },
		{ "Chest", "Block", { 0.24, 0.7, 0.24 }, { 0, 1.5, 1, 0, 45, 0 }, "glow", 4 },
	},
	sunCrest = {
		{ "Head", "Cylinder", { 0.08, 2.1, 2.1 }, { 0, 0.5, 0.86, 0, 90, 0 }, "glow", 3 },
		{ "Head", "Cylinder", { 0.12, 1.6, 1.6 }, { 0, 0.5, 0.86, 0, 90, 0 }, "trim" },
	},
	sigil = {
		{ "Chest", "Block", { 1.1, 1.1, 0.06 }, { 0, 0.5, 1.3, 0, 0, 45 }, "glow", 5 },
		{ "Chest", "Block", { 0.7, 0.7, 0.08 }, { 0, 0.5, 1.32 }, "trim", -5 },
	},
	-- of the sets past level 500
	collarWings = {
		{ "Chest", "Wedge", { 0.16, 0.95, 0.8 }, { 0.82, 1.2, 0.3, 0, 0, -18 }, "plate" },
		{ "Chest", "Wedge", { 0.16, 0.95, 0.8 }, { -0.82, 1.2, 0.3, 0, 0, 18 }, "plate" },
		{ "Chest", "Wedge", { 0.08, 0.6, 0.5 }, { 0.98, 1.3, 0.36, 0, 0, -18 }, "glow" },
		{ "Chest", "Wedge", { 0.08, 0.6, 0.5 }, { -0.98, 1.3, 0.36, 0, 0, 18 }, "glow" },
	},
	longCoat = {
		{ "Hips", "Block", { 0.98, 1.86, 0.09 }, { 0.55, -0.98, 0.8, -7, 0, 3 }, "cloth" },
		{ "Hips", "Block", { 0.98, 1.86, 0.09 }, { -0.55, -0.98, 0.8, -7, 0, -3 }, "cloth" },
		{ "Hips", "Block", { 0.52, 1.6, 0.09 }, { 0.84, -0.93, -0.76, 5, 0, 4 }, "cloth" },
		{ "Hips", "Block", { 0.52, 1.6, 0.09 }, { -0.84, -0.93, -0.76, 5, 0, -4 }, "cloth" },
		{ "Hips", "Block", { 1, 0.12, 0.12 }, { 0.6, -1.86, 0.91, -7, 0, 3 }, "trim" },
		{ "Hips", "Block", { 1, 0.12, 0.12 }, { -0.6, -1.86, 0.91, -7, 0, -3 }, "trim" },
	},
	kneeCrest = {
		{ "Shin", "Wedge", { 0.32, 0.5, 0.26 }, { 0.02, 0.66, -0.68 }, "glow" },
	},
	coreStar = {
		{ "Chest", "Block", { 0.8, 0.8, 0.08 }, { 0, 0.24, -0.76, 0, 0, 45 }, "trim", 2 },
		{ "Chest", "Block", { 0.46, 0.46, 0.08 }, { 0, 0.24, -0.81 }, "glow", -3 },
	},
	-- extras, worn over any look
	glasses = {
		{ "Head", "Block", { 0.46, 0.06, 0.05 }, { 0.26, 0.22, -0.68 }, "trim" },
		{ "Head", "Block", { 0.46, 0.06, 0.05 }, { -0.26, 0.22, -0.68 }, "trim" },
		{ "Head", "Block", { 0.4, 0.05, 0.05 }, { 0.26, -0.18, -0.68 }, "trim" },
		{ "Head", "Block", { 0.4, 0.05, 0.05 }, { -0.26, -0.18, -0.68 }, "trim" },
		{ "Head", "Block", { 0.05, 0.4, 0.05 }, { 0.49, 0.02, -0.67 }, "trim" },
		{ "Head", "Block", { 0.05, 0.4, 0.05 }, { -0.49, 0.02, -0.67 }, "trim" },
		{ "Head", "Block", { 0.05, 0.06, 0.6 }, { 0.64, 0.14, -0.34 }, "trim" },
		{ "Head", "Block", { 0.05, 0.06, 0.6 }, { -0.64, 0.14, -0.34 }, "trim" },
	},
	earrings = {
		{ "Head", "Ball", { 0.15, 0.15, 0.15 }, { 0.68, -0.18, -0.06 }, "glow" },
		{ "Head", "Ball", { 0.15, 0.15, 0.15 }, { -0.68, -0.18, -0.06 }, "glow" },
		{ "Head", "Block", { 0.08, 0.34, 0.08 }, { 0.69, -0.42, -0.06, 0, 45, 0 }, "trim" },
		{ "Head", "Block", { 0.08, 0.34, 0.08 }, { -0.69, -0.42, -0.06, 0, 45, 0 }, "trim" },
	},
	halfMask = {
		{ "Head", "Block", { 0.94, 0.4, 0.14 }, { 0, -0.36, -0.6 }, "plate" },
		{ "Head", "Block", { 0.98, 0.06, 0.16 }, { 0, -0.18, -0.6 }, "trim" },
		{ "Head", "Block", { 0.08, 0.16, 1 }, { 0.62, -0.26, -0.1 }, "cloth" },
		{ "Head", "Block", { 0.08, 0.16, 1 }, { -0.62, -0.26, -0.1 }, "cloth" },
	},
	headphones = {
		{ "Head", "Block", { 1.3, 0.12, 0.24 }, { 0, 0.76, 0 }, "plate" },
		{ "Head", "Block", { 0.12, 0.66, 0.2 }, { 0.7, 0.46, 0 }, "plate" },
		{ "Head", "Block", { 0.12, 0.66, 0.2 }, { -0.7, 0.46, 0 }, "plate" },
		{ "Head", "Cylinder", { 0.26, 0.6, 0.6 }, { 0.72, 0.06, 0 }, "trim" },
		{ "Head", "Cylinder", { 0.26, 0.6, 0.6 }, { -0.72, 0.06, 0 }, "trim" },
		{ "Head", "Cylinder", { 0.3, 0.32, 0.32 }, { 0.73, 0.06, 0 }, "glow" },
		{ "Head", "Cylinder", { 0.3, 0.32, 0.32 }, { -0.73, 0.06, 0 }, "glow" },
	},
	satchel = {
		{ "Chest", "Block", { 0.18, 2.2, 1.4 }, { 0, 0, 0, 0, 0, -38 }, "trim" },
		{ "Hips", "Block", { 0.34, 0.64, 0.76 }, { 1.2, -0.23, 0.09 }, "cloth" },
		{ "Hips", "Block", { 0.4, 0.26, 0.8 }, { 1.2, 0.03, 0.08 }, "plate" },
		{ "Hips", "Block", { 0.42, 0.12, 0.14 }, { 1.22, -0.08, 0.08 }, "glow" },
	},
	hipLantern = {
		{ "Hips", "Block", { 0.06, 0.34, 0.06 }, { -1.18, -0.16, 0 }, "trim" },
		{ "Hips", "Block", { 0.42, 0.1, 0.42 }, { -1.2, -0.36, 0 }, "plate" },
		{ "Hips", "Block", { 0.3, 0.38, 0.3 }, { -1.2, -0.58, 0 }, "glow" },
		{ "Hips", "Block", { 0.42, 0.1, 0.42 }, { -1.2, -0.8, 0 }, "plate" },
	},
	backFan = {
		{ "Chest", "Block", { 0.34, 1.5, 0.06 }, { 0, 1, 0.86 }, "cloth" },
		{ "Chest", "Block", { 0.34, 1.5, 0.06 }, { 0.46, 0.9, 0.87, 0, 0, -28 }, "plate" },
		{ "Chest", "Block", { 0.34, 1.5, 0.06 }, { -0.46, 0.9, 0.87, 0, 0, 28 }, "plate" },
		{ "Chest", "Block", { 0.34, 1.5, 0.06 }, { 0.84, 0.58, 0.88, 0, 0, -56 }, "cloth" },
		{ "Chest", "Block", { 0.34, 1.5, 0.06 }, { -0.84, 0.58, 0.88, 0, 0, 56 }, "cloth" },
		{ "Chest", "Block", { 0.3, 0.3, 0.12 }, { 0, 0.24, 0.88, 0, 0, 45 }, "glow" },
	},
	spirit = {
		{ "Chest", "Ball", { 0.56, 0.56, 0.56 }, { -1.5, 1.5, 0.2 }, "glow" },
		{ "Chest", "Wedge", { 0.12, 0.3, 0.16 }, { -1.36, 1.84, 0.2, 0, 90, 0 }, "trim" },
		{ "Chest", "Wedge", { 0.12, 0.3, 0.16 }, { -1.64, 1.84, 0.2, 0, -90, 0 }, "trim" },
		{ "Chest", "Block", { 0.06, 0.12, 0.05 }, { -1.4, 1.52, -0.08 }, "plate" },
		{ "Chest", "Block", { 0.06, 0.12, 0.05 }, { -1.6, 1.52, -0.08 }, "plate" },
	},
	backBanners = {
		{ "Chest", "Block", { 0.08, 2.1, 0.08 }, { 0.6, 1.1, 0.78, 0, 0, -9 }, "trim" },
		{ "Chest", "Block", { 0.08, 2.1, 0.08 }, { -0.6, 1.1, 0.78, 0, 0, 9 }, "trim" },
		{ "Chest", "Block", { 0.6, 0.9, 0.05 }, { 1.04, 1.6, 0.78, 0, 0, -9 }, "cloth" },
		{ "Chest", "Block", { 0.6, 0.9, 0.05 }, { -1.04, 1.6, 0.78, 0, 0, 9 }, "cloth" },
		{ "Chest", "Block", { 0.24, 0.24, 0.07 }, { 1.04, 1.64, 0.78, 0, 0, 36 }, "glow" },
		{ "Chest", "Block", { 0.24, 0.24, 0.07 }, { -1.04, 1.64, 0.78, 0, 0, -36 }, "glow" },
	},
	folded = {
		{ "Chest", "Wedge", { 0.1, 1.7, 0.5 }, { 0.42, 0.3, 0.95, 10, 0, 12 }, "trim" },
		{ "Chest", "Wedge", { 0.1, 1.7, 0.5 }, { -0.42, 0.3, 0.95, 10, 0, -12 }, "trim" },
		{ "Chest", "Wedge", { 0.08, 1.5, 0.44 }, { 0.68, 0.44, 0.98, 12, 0, 22 }, "glow" },
		{ "Chest", "Wedge", { 0.08, 1.5, 0.44 }, { -0.68, 0.44, 0.98, 12, 0, -22 }, "glow" },
		{ "Chest", "Wedge", { 0.06, 1.2, 0.36 }, { 0.92, 0.62, 1, 14, 0, 34 }, "glow" },
		{ "Chest", "Wedge", { 0.06, 1.2, 0.36 }, { -0.92, 0.62, 1, 14, 0, -34 }, "glow" },
	},
}

local function blocksOf(names: { string }): { Block }
	local out: { Block } = {}
	for _, name in names do
		for _, row in PIECES[name] do
			local limb = row[1] :: string
			local shape: Shape, size: { number }, p: { number } =
				row[2], table.clone(row[3]), row[4]
			if row[2] == "Shell" then
				local shift: number
				size, shift = Clothing.shell(LIMBS[limb], size[1], size[2])
				shape, p = "Block", { shift, p[1], 0, p[2] or 0, p[3] or 0, p[4] or 0 }
			end
			local function add(part: string, side: number)
				table.insert(
					out,
					table.freeze({
						limb = part,
						shape = shape,
						size = table.freeze(table.clone(size)),
						-- a left limb wears the mirror image
						at = table.freeze({
							p[1] * side,
							p[2],
							p[3],
							p[4] or 0,
							(p[5] or 0) * side,
							(p[6] or 0) * side,
						}),
						role = row[5],
						spin = row[6],
						piece = name,
					})
				)
			end
			if table.find(SIDED, limb) then
				add("Right" .. LIMBS[limb], 1)
				add("Left" .. LIMBS[limb], -1)
			else
				add(LIMBS[limb], 1)
			end
		end
	end
	return table.freeze(out) :: any
end

--------------------------------------------------------------------------------
-- The catalogue
--------------------------------------------------------------------------------

type SetRow = { name: string, pieces: { string } }

local SETS: { [string]: { SetRow } } = {
	InfernoBrawler = {
		{ name = "Ring Wraps", pieces = { "wrap", "sash", "band" } },
		{ name = "Pit Fighter", pieces = { "wrap", "harness", "belt", "boots" } },
		{ name = "Kiln Guard", pieces = { "gauntlet", "core", "sash", "greaves" } },
		{ name = "Cinder Mantle", pieces = { "gauntlet", "mantle", "belt", "greaves", "embers" } },
		{
			name = "Forge Lord",
			pieces = { "spikedPauldron", "gauntlet", "cuirass", "belt", "boots", "embers" },
		},
		{
			name = "Horned Pyre",
			pieces = {
				"spikedPauldron",
				"gauntlet",
				"core",
				"halfCloak",
				"greaves",
				"horns",
				"embers",
			},
		},
		{
			name = "Caldera Sovereign",
			pieces = {
				"slabPauldron",
				"gauntlet",
				"cuirass",
				"cloak",
				"greaves",
				"horns",
				"sigil",
				"embers",
			},
		},
		{
			name = "Ashen Emperor",
			pieces = {
				"spikedPauldron",
				"gauntlet",
				"coreStar",
				"collarWings",
				"longCoat",
				"greaves",
				"band",
				"embers",
			},
		},
		{
			name = "Heart of the Volcano",
			pieces = {
				"slabPauldron",
				"gauntlet",
				"cuirass",
				"coreStar",
				"collarWings",
				"longCoat",
				"kneeCrest",
				"greaves",
				"horns",
				"embers",
			},
		},
	},
	VoltHerald = {
		{ name = "Courier", pieces = { "coilBracer", "harness", "band" } },
		{ name = "Stormrunner", pieces = { "coilBracer", "sash", "boots", "visor" } },
		{ name = "Conductor", pieces = { "bladeBracer", "core", "belt", "greaves" } },
		{ name = "Livewire", pieces = { "finPauldron", "coilBracer", "harness", "boots", "arcs" } },
		{
			name = "Thunderhead",
			pieces = { "finPauldron", "bladeBracer", "core", "halfCloak", "greaves", "arcs" },
		},
		{
			name = "Tempest Crown",
			pieces = { "finPauldron", "bladeBracer", "cuirass", "belt", "greaves", "visor", "arcs" },
		},
		{
			name = "Voice of the Storm",
			pieces = {
				"finPauldron",
				"bladeBracer",
				"cuirass",
				"cloak",
				"greaves",
				"crown",
				"arcs",
				"sigil",
			},
		},
		{
			name = "Stormcaller",
			pieces = {
				"finPauldron",
				"coilBracer",
				"coreStar",
				"collarWings",
				"longCoat",
				"boots",
				"visor",
				"arcs",
			},
		},
		{
			name = "The Last Thunder",
			pieces = {
				"finPauldron",
				"bladeBracer",
				"cuirass",
				"coreStar",
				"collarWings",
				"longCoat",
				"kneeCrest",
				"greaves",
				"crown",
				"arcs",
				"sigil",
			},
		},
	},
	RimeWarden = {
		{ name = "Snowbound", pieces = { "wrap", "mantle", "sash" } },
		{ name = "Lake Watch", pieces = { "bladeBracer", "sash", "boots", "band" } },
		{ name = "Hoarfrost", pieces = { "gauntlet", "core", "belt", "greaves" } },
		{
			name = "Icebound",
			pieces = { "crystalPauldron", "gauntlet", "harness", "greaves", "shards" },
		},
		{
			name = "Glacier Guard",
			pieces = { "crystalPauldron", "gauntlet", "cuirass", "tassets", "boots", "shards" },
		},
		{
			name = "Winter Regent",
			pieces = {
				"crystalPauldron",
				"bladeBracer",
				"core",
				"cloak",
				"greaves",
				"crown",
				"shards",
			},
		},
		{
			name = "The Long Cold",
			pieces = {
				"crystalPauldron",
				"gauntlet",
				"cuirass",
				"cloak",
				"greaves",
				"horns",
				"shards",
				"sigil",
			},
		},
		{
			name = "Aurora Court",
			pieces = {
				"crystalPauldron",
				"bladeBracer",
				"mantle",
				"coreStar",
				"longCoat",
				"boots",
				"crown",
				"shards",
			},
		},
		{
			name = "Midwinter Sovereign",
			pieces = {
				"crystalPauldron",
				"gauntlet",
				"cuirass",
				"coreStar",
				"collarWings",
				"longCoat",
				"kneeCrest",
				"greaves",
				"horns",
				"shards",
			},
		},
	},
	DawnTemplar = {
		{ name = "Novice", pieces = { "wrap", "sash", "mantle" } },
		{ name = "Pilgrim Guard", pieces = { "gauntlet", "sash", "boots", "band" } },
		{ name = "Vigil Plate", pieces = { "roundPauldron", "gauntlet", "core", "belt" } },
		{
			name = "Sunward",
			pieces = { "roundPauldron", "gauntlet", "cuirass", "tassets", "boots" },
		},
		{
			name = "Noon Bastion",
			pieces = { "slabPauldron", "gauntlet", "cuirass", "tassets", "greaves", "sunCrest" },
		},
		{
			name = "Golden Hour",
			pieces = {
				"slabPauldron",
				"gauntlet",
				"cuirass",
				"halfCloak",
				"greaves",
				"visor",
				"sunCrest",
			},
		},
		{
			name = "Crown of Morning",
			pieces = {
				"slabPauldron",
				"gauntlet",
				"cuirass",
				"cloak",
				"greaves",
				"crown",
				"sunCrest",
				"sigil",
			},
		},
		{
			name = "Solar Vanguard",
			pieces = {
				"roundPauldron",
				"gauntlet",
				"coreStar",
				"longCoat",
				"tassets",
				"boots",
				"band",
				"sunCrest",
			},
		},
		{
			name = "The Unsetting Sun",
			pieces = {
				"slabPauldron",
				"gauntlet",
				"cuirass",
				"coreStar",
				"collarWings",
				"longCoat",
				"kneeCrest",
				"greaves",
				"crown",
				"sunCrest",
			},
		},
	},
}

-- Four finishes for each class, from six materials, in the order they are earned.
local FINISHES: { [string]: Finish } = {
	Obsidian = {
		id = "Obsidian",
		name = "Obsidian",
		plate = "Glass",
		trim = "Metal",
		toward = "0C0A0E",
		bend = 0.55,
		dark = 0.85,
	},
	Brass = {
		id = "Brass",
		name = "Brushed Brass",
		plate = "Metal",
		trim = "DiamondPlate",
		toward = "C9973F",
		bend = 0.6,
		dark = 0.25,
	},
	Crystal = {
		id = "Crystal",
		name = "Frosted Crystal",
		plate = "Glacier",
		trim = "Glass",
		toward = "E8F6FF",
		bend = 0.55,
		dark = 0.1,
	},
	Ash = {
		id = "Ash",
		name = "Charred Ash",
		plate = "Slate",
		trim = "Basalt",
		toward = "4A4340",
		bend = 0.5,
		dark = 0.6,
	},
	Ceramic = {
		id = "Ceramic",
		name = "Gilded Ceramic",
		plate = "Marble",
		trim = "Metal",
		toward = "F6EFE2",
		bend = 0.7,
		dark = 0,
	},
	Veined = {
		id = "Veined",
		name = "Veined Slate",
		plate = "Slate",
		trim = "Neon",
		toward = "23212B",
		bend = 0.45,
		dark = 0.7,
	},
}
for _, finish in FINISHES do
	table.freeze(finish)
end
local WEARS: { [string]: { string } } = {
	InfernoBrawler = { "Ash", "Brass", "Obsidian", "Veined" },
	VoltHerald = { "Ceramic", "Obsidian", "Brass", "Veined" },
	RimeWarden = { "Crystal", "Ash", "Ceramic", "Obsidian" },
	DawnTemplar = { "Brass", "Ceramic", "Ash", "Veined" },
}

-- The level each look opens at: a row per set, a column per finish. The first three cost nothing.
local LEVELS = {
	{ 1, 1, 10, 50 },
	{ 1, 15, 30, 100 },
	{ 20, 35, 50, 120 },
	{ 40, 60, 80, 150 },
	{ 75, 100, 125, 200 },
	{ 150, 175, 210, 250 },
	{ 275, 325, 400, 500 },
	{ 550, 600, 675, 750 },
	{ 800, 850, 925, 1000 },
}

local TIERS: { { any } } = {
	{ 1000, "Eternal" },
	{ 750, "Ascendant" },
	{ 500, "Sovereign" },
	{ 250, "Mythic" },
	{ 100, "Champion" },
	{ 50, "Veteran" },
	{ 2, "Fighter" },
	{ 1, "Starter" },
}

function Cosmetics.tierOf(level: number): string
	for _, row in TIERS do
		if level >= (row[1] :: number) then
			return row[2] :: string
		end
	end
	return "Starter"
end

local looks: { Look } = {}
local byId: { [string]: Look } = {}
for _, classId in { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" } do
	for i, row in SETS[classId] do
		local set: Set = table.freeze({
			id = classId .. i,
			name = row.name,
			pieces = table.freeze(row.pieces) :: any,
			blocks = blocksOf(row.pieces),
		})
		for j, finish in WEARS[classId] do
			local level = LEVELS[i][j]
			local look: Look = table.freeze({
				id = classId .. "." .. i .. "." .. finish,
				classId = classId,
				name = row.name .. ", " .. FINISHES[finish].name,
				level = level,
				set = set,
				finish = FINISHES[finish],
				tier = Cosmetics.tierOf(level),
			})
			table.insert(looks, look)
			byId[look.id] = look
		end
	end
end
Cosmetics.LOOKS = table.freeze(looks) :: { Look }
Cosmetics.BY_ID = table.freeze(byId) :: { [string]: Look }

local function items(list: { Item }): { Item }
	for _, item in list do
		table.freeze(item)
	end
	return table.freeze(list) :: any
end

type ExtraRow = { id: string, name: string, level: number, piece: string?, instead: { string }? }
local extras: { Extra } = {}
for _, row in
	{
		{ id = "None", name = "Nothing", level = 1 },
		{
			id = "Glasses",
			name = "Round glasses",
			level = 18,
			piece = "glasses",
			instead = { "visor" },
		},
		{ id = "Earrings", name = "Drop earrings", level = 38, piece = "earrings" },
		{ id = "HalfMask", name = "Half mask", level = 65, piece = "halfMask" },
		{
			id = "Headphones",
			name = "Headphones",
			level = 95,
			piece = "headphones",
			instead = { "crown", "horns", "band" },
		},
		{
			id = "Satchel",
			name = "Courier's satchel",
			level = 135,
			piece = "satchel",
			instead = { "harness" },
		},
		{ id = "Lantern", name = "Hip lantern", level = 195, piece = "hipLantern" },
		{
			id = "Fan",
			name = "Great fan",
			level = 290,
			piece = "backFan",
			instead = { "sigil", "sunCrest" },
		},
		{
			id = "Spirit",
			name = "Shoulder spirit",
			level = 440,
			piece = "spirit",
			instead = { "embers", "shards" },
		},
		{
			id = "Banners",
			name = "Two banners",
			level = 640,
			piece = "backBanners",
			instead = { "sigil", "arcs", "shards", "sunCrest" },
		},
		{
			id = "Wings",
			name = "Folded light",
			level = 1000,
			piece = "folded",
			instead = { "sigil", "arcs", "shards", "cloak", "halfCloak" },
		},
	} :: { ExtraRow }
do
	table.insert(
		extras,
		table.freeze({
			id = row.id,
			name = row.name,
			level = row.level,
			blocks = if row.piece then blocksOf({ row.piece }) else table.freeze({}) :: any,
			instead = table.freeze(row.instead or {}) :: any,
		}) :: any
	)
end
Cosmetics.EXTRAS = table.freeze(extras) :: { Extra }

-- The colour of the dive and its slam.
Cosmetics.AURAS = items({
	{ id = "Class", name = "Class colours", level = 1 },
	{ id = "Ivory", name = "Ivory", level = 25, hex = "FFF4DC" },
	{ id = "Verdant", name = "Verdant", level = 50, hex = "6BE58A" },
	{ id = "Rose", name = "Rose", level = 100, hex = "FF7FA6" },
	{ id = "Abyss", name = "Abyss", level = 250, hex = "4B6BFF" },
	{ id = "Eclipse", name = "Eclipse", level = 500, hex = "B06BFF" },
	{ id = "Aurora", name = "Aurora", level = 750, hex = "5FF0C4" },
	{ id = "Everlight", name = "Everlight", level = 1000, hex = "FFE7B0" },
	-- no level opens it (Config/Discoveries)
	{
		id = "Wanderlight",
		name = "Wanderlight",
		level = 0,
		hint = "Find four of the valley's quiet places",
		hex = "9FE8D2",
	},
})
-- How the fall itself looks (Animation/ClassClips).
Cosmetics.FALLS = items({
	{ id = "Standard", name = "Standard drop", level = 1, clip = "SkyDive" },
	{ id = "Freefall", name = "Freefall dive", level = 25, clip = "FallFreefall" },
	{ id = "Meteor", name = "Meteor spin", level = 100, clip = "FallMeteor" },
	{ id = "Sovereign", name = "Sovereign glide", level = 250, clip = "FallSovereign" },
	{ id = "Spear", name = "Falling spear", level = 625, clip = "FallSpear" },
})
-- What an opponent goes down in.
Cosmetics.BURSTS = items({
	{ id = "Plain", name = "Plain", level = 1 },
	{ id = "Embers", name = "Shattering embers", level = 50 },
	{ id = "Lightning", name = "Lightning pillar", level = 100 },
	{ id = "Fracture", name = "Frost fracture", level = 250 },
	{ id = "Sunfall", name = "Sunfall", level = 500 },
	{ id = "Starfall", name = "Starfall", level = 725 },
})
-- `level` 0 is earned by doing something, said in `hint`; the server grants it (Server/TitleService).
Cosmetics.TITLES = items({
	{ id = "None", name = "", level = 1 },
	{ id = "Contender", name = "Contender", level = 10 },
	{ id = "Veteran", name = "Veteran", level = 50 },
	{ id = "Champion", name = "Champion", level = 100 },
	{ id = "Mythic", name = "Mythic", level = 250 },
	{ id = "Sovereign", name = "Sovereign", level = 500 },
	{ id = "Storied", name = "Storied", level = 625 },
	{ id = "Ascendant", name = "Ascendant", level = 750 },
	{ id = "Eternal", name = "Eternal", level = 1000 },
	{ id = "ParryWall", name = "Parry Wall", level = 0, hint = "Parry five blows in a row" },
	{
		id = "SkyWalker",
		name = "Sky Walker",
		level = 0,
		hint = "Stand on the North spire of Skybreak",
	},
	{ id = "RingOut", name = "Ring Out", level = 0, hint = "Win a round by the edge" },
	{
		id = "IronWill",
		name = "Iron Will",
		level = 0,
		hint = "Win a round with less than 15 health",
	},
	{ id = "Untouched", name = "Untouched", level = 0, hint = "Win a round without losing health" },
	{
		id = "RunItBack",
		name = "Run It Back",
		level = 0,
		hint = "Win a rematch you asked for after a loss",
	},
	-- found, not won (Config/Discoveries)
	{
		id = "GoodManners",
		name = "Good Manners",
		level = 0,
		hint = "Somebody made of straw has never been bowed to",
		place = true,
	},
	{
		id = "StoneListener",
		name = "Stone Listener",
		level = 0,
		hint = "On the moor they stand in a ring. Be still among them",
		place = true,
	},
	{
		id = "LeafReader",
		name = "Leaf Reader",
		level = 0,
		hint = "Rest under the oldest tree above the lanterns",
		place = true,
	},
	{
		id = "StillWater",
		name = "Still Water",
		level = 0,
		hint = "Few go to the far islet, and nobody stays",
		place = true,
	},
	{
		id = "GlassEcho",
		name = "Glass Echo",
		level = 0,
		hint = "Something fell here once. Stand where it lies",
		place = true,
	},
	{
		id = "Hearthkeeper",
		name = "Hearthkeeper",
		level = 0,
		hint = "Inferno: rest where two rivers of fire pass by",
		place = true,
	},
	{
		id = "LightningRod",
		name = "Lightning Rod",
		level = 0,
		hint = "Volt: wait on the highest of three tors",
		place = true,
	},
	{
		id = "MirrorWalker",
		name = "Mirror Walker",
		level = 0,
		hint = "Rime: stand still where nobody else can stand",
		place = true,
	},
	{
		id = "Lamplighter",
		name = "Lamplighter",
		level = 0,
		hint = "Dawn: be the only light under the hill",
		place = true,
	},
})

return table.freeze(Cosmetics)
