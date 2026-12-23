--!strict
--[[
	Elemental classes, as looks: names, palettes and which fighting style (Config/Styles) backs them. PROVISIONAL.

	`style` is the server's kit for the class. A class without one is a PREVIEW element: /class shows its colours,
	HUD accent, stance and tinted effects, while the server keeps running the default style underneath. No class
	carries a combat number, and none ever hits harder because of a level.
]]

export type UltWeight = "Light" | "Heavy"

export type ClassDef = {
	id: string,
	name: string,
	element: string,
	-- A key of Config/Styles, when the server can really fight as this class.
	style: string?,
	-- One of the four a player may choose (Server/ClassService), with what the picker says about it in about ten words.
	-- The rest are looks for a Studio test (/class).
	order: string?,
	blurb: string?,
	difficulty: "Easy" | "Standard" | "Hard" | "Hardest",
	status: "Implemented" | "Provisional",
	abilities: { string },
	ult: { id: string, name: string, weight: UltWeight },
	palette: { core: string, glow: string, accent: string },
}

local Classes: { [string]: ClassDef } = {
	InfernoBrawler = {
		id = "InfernoBrawler",
		name = "Inferno Brawler",
		element = "Fire",
		difficulty = "Standard",
		style = "inferno_brawler",
		order = "1",
		blurb = "Close the distance, break their guard, finish it in flames.",
		status = "Implemented",
		abilities = { "Ignition Fist", "Crimson Rush", "Infernal Roar" },
		ult = { id = "InfernoAwakening", name = "Inferno Awakening", weight = "Heavy" },
		palette = { core = "FFE9A8", glow = "FF8A1F", accent = "C8201A" },
	},
	TidalDuelist = {
		id = "TidalDuelist",
		name = "Tidal Duelist",
		element = "Water",
		difficulty = "Easy",
		style = "tidal_vanguard",
		status = "Implemented",
		abilities = { "Tidal Lance", "Current Shift", "Crushing Wave" },
		ult = { id = "TidalSurge", name = "Tidal Surge", weight = "Light" },
		palette = { core = "E2FFFB", glow = "19C7B8", accent = "0F5E9C" },
	},
	TempestDancer = {
		id = "TempestDancer",
		name = "Tempest Dancer",
		element = "Wind",
		difficulty = "Easy",
		status = "Provisional",
		abilities = { "Gale Step", "Razor Spiral", "Cyclone Kick" },
		ult = { id = "CycloneWaltz", name = "Cyclone Waltz", weight = "Light" },
		palette = { core = "F2FFF6", glow = "7DF0B4", accent = "2FA37A" },
	},
	StoneWarden = {
		id = "StoneWarden",
		name = "Stone Warden",
		element = "Earth",
		difficulty = "Hard",
		status = "Provisional",
		abilities = { "Bulwark Slam", "Fault Line", "Avalanche Guard" },
		ult = { id = "TectonicVerdict", name = "Tectonic Verdict", weight = "Heavy" },
		palette = { core = "FFF1D6", glow = "D99B4A", accent = "7A4B1E" },
	},
	EclipseSovereign = {
		id = "EclipseSovereign",
		name = "Eclipse Sovereign",
		element = "Void",
		difficulty = "Hardest",
		status = "Provisional",
		abilities = { "Umbral Palm", "Event Horizon", "Gravity Crown" },
		ult = { id = "TotalEclipse", name = "Total Eclipse", weight = "Heavy" },
		palette = { core = "F4E9FF", glow = "A66BFF", accent = "2A0F5E" },
	},
	VoltHerald = {
		id = "VoltHerald",
		name = "Volt Herald",
		element = "Lightning",
		difficulty = "Hard",
		style = "volt_herald",
		order = "2",
		blurb = "Four snaps and gone. Small hits, never where they swing.",
		status = "Implemented",
		abilities = { "Arc Lash", "Skybolt Step", "Thunder Bell" },
		ult = { id = "StormVerdict", name = "Storm Verdict", weight = "Heavy" },
		palette = { core = "EFFDFF", glow = "22D8FF", accent = "8B46FF" },
	},
	RimeWarden = {
		id = "RimeWarden",
		name = "Rime Warden",
		element = "Ice",
		difficulty = "Standard",
		style = "rime_warden",
		order = "3",
		blurb = "Hold them at the edge of your reach until they shatter.",
		status = "Implemented",
		abilities = { "Frost Fang", "Glacial Lance", "Shatter Nova" },
		ult = { id = "LongWinter", name = "Long Winter", weight = "Heavy" },
		palette = { core = "F4FAFF", glow = "A9CBFF", accent = "37409E" },
	},
	DawnTemplar = {
		id = "DawnTemplar",
		name = "Dawn Templar",
		element = "Light",
		difficulty = "Standard",
		style = "dawn_templar",
		order = "4",
		blurb = "Slow, wide, certain. One clean blow is worth three of theirs.",
		status = "Implemented",
		abilities = { "Dawn Cleave", "Sun Charge", "Daybreak Pillar" },
		ult = { id = "FirstLight", name = "First Light", weight = "Heavy" },
		palette = { core = "FFFDF3", glow = "FFD66B", accent = "B8862B" },
	},
}

for _, class in Classes do
	table.freeze(class.abilities)
	table.freeze(class.ult)
	table.freeze(class.palette)
	table.freeze(class)
end

return table.freeze(Classes)
