--!strict
--[[
	Level-gated, swappable loadout options. Each slot holds exactly one equipped option; every option is
	free to switch back and forth once unlocked. PROVISIONAL design: the server should own equipped state.

	Slots
	  ComboStyle  how the M1 chain moves (ClipFamilies styles in src/client/Animation)
	  UltPalette  colour scheme of the sky beam / shockwaves (UltPresentation)
]]

export type Unlock = {
	id: string,
	slot: "ComboStyle" | "UltPalette",
	name: string,
	level: number,
	blurb: string,
}

local Unlocks: { Unlock } = {
	{
		id = "Classic",
		slot = "ComboStyle",
		name = "Classic",
		level = 1,
		blurb = "Crisp and balanced",
	},
	{
		id = "Tempest",
		slot = "ComboStyle",
		name = "Tempest",
		level = 10,
		blurb = "Fast, upright, flowing",
	},
	{
		id = "Ironclad",
		slot = "ComboStyle",
		name = "Ironclad",
		level = 30,
		blurb = "Rooted, wide and heavy",
	},
	{
		id = "Phantom",
		slot = "ComboStyle",
		name = "Phantom",
		level = 60,
		blurb = "Long, low lunges",
	},
	{
		id = "Default",
		slot = "UltPalette",
		name = "Class Colours",
		level = 1,
		blurb = "Your class palette",
	},
	{ id = "Solar", slot = "UltPalette", name = "Solar", level = 20, blurb = "White-gold burn" },
	{
		id = "Voidlight",
		slot = "UltPalette",
		name = "Voidlight",
		level = 80,
		blurb = "Violet-white fracture",
	},
}

for _, unlock in Unlocks do
	table.freeze(unlock)
end

return table.freeze(Unlocks)
