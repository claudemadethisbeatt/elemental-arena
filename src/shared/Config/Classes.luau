--!strict
--[[
	The four classes a player may choose: names, palettes and which fighting style (Config/Styles) backs each. PROVISIONAL.
	No class carries a combat number, and none ever hits harder because of a level.
]]

export type ClassDef = {
	id: string,
	name: string,
	element: string,
	style: string, -- a key of Config/Styles
	order: string, -- in the picker, with what it says about the class in about ten words
	blurb: string,
	abilities: { string },
	ult: { id: string, name: string },
	palette: { core: string, glow: string, accent: string },
}

local Classes: { [string]: ClassDef } = {
	InfernoBrawler = {
		id = "InfernoBrawler",
		name = "Inferno Brawler",
		element = "Fire",
		style = "inferno_brawler",
		order = "1",
		blurb = "Close the distance, break their guard, finish it in flames.",
		abilities = { "Ignition Fist", "Crimson Rush", "Infernal Roar" },
		ult = { id = "InfernoAwakening", name = "Inferno Awakening" },
		palette = { core = "FFE9A8", glow = "FF8A1F", accent = "C8201A" },
	},
	VoltHerald = {
		id = "VoltHerald",
		name = "Volt Herald",
		element = "Lightning",
		style = "volt_herald",
		order = "2",
		blurb = "Four snaps and gone. Small hits, never where they swing.",
		abilities = { "Arc Lash", "Skybolt Step", "Thunder Bell" },
		ult = { id = "StormVerdict", name = "Storm Verdict" },
		palette = { core = "EFFDFF", glow = "22D8FF", accent = "8B46FF" },
	},
	RimeWarden = {
		id = "RimeWarden",
		name = "Rime Warden",
		element = "Ice",
		style = "rime_warden",
		order = "3",
		blurb = "Hold them at the edge of your reach until they shatter.",
		abilities = { "Frost Fang", "Glacial Lance", "Shatter Nova" },
		ult = { id = "LongWinter", name = "Long Winter" },
		palette = { core = "F4FAFF", glow = "A9CBFF", accent = "37409E" },
	},
	DawnTemplar = {
		id = "DawnTemplar",
		name = "Dawn Templar",
		element = "Light",
		style = "dawn_templar",
		order = "4",
		blurb = "Slow, wide, certain. One clean blow is worth three of theirs.",
		abilities = { "Dawn Cleave", "Sun Charge", "Daybreak Pillar" },
		ult = { id = "FirstLight", name = "First Light" },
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
