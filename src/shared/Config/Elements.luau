--!strict
--[[
	Element definitions: data only. Elements, names and identity are PROVISIONAL proposals from the
	brief (docs/DECISIONS.md D-008); the hex palettes are agent Recommendations (docs/ART_DIRECTION.md).
	Names are concepts; no ability has mechanics yet. Phase 1 implements one ability per element.
	Colors are hex strings so this module stays pure (Color3.fromHex converts them on Roblox).
	Animation, VFX and audio references are added when real, imported assets exist. Never invent IDs.
]]

export type ElementId = "Fire" | "Water" | "Lightning" | "Ice" | "Light"

export type Kit = {
	passive: string,
	abilities: { string }, -- exactly 4, in slot order
	ultimate: string,
}

export type Element = {
	id: ElementId,
	displayName: string,
	identity: { string },
	palette: { string }, -- hex colors, primary first
	kit: Kit,
}

local Elements: { [ElementId]: Element } = {
	Fire = {
		id = "Fire",
		displayName = "Fire",
		identity = {
			"Offensive pressure",
			"Expressive movement",
			"Persistent elemental effects",
		},
		palette = { "#FF6A1A", "#D7263D", "#FFB627" }, -- orange, red, amber
		kit = {
			passive = "Ember Momentum",
			abilities = { "Ember Burst", "Flame Rush", "Blazing Arc", "Inferno Field" },
			ultimate = "Solar Cataclysm",
		},
	},
	Water = {
		id = "Water",
		displayName = "Water",
		identity = {
			"Adaptive positioning",
			"Fluid movement",
			"Area control",
		},
		palette = { "#1E6FD9", "#22D3EE", "#2EC4B6" }, -- blue, cyan, turquoise
		kit = {
			passive = "Flow State",
			abilities = { "Tidal Pulse", "Current Shift", "Whirlpool", "Rising Tide" },
			ultimate = "Ocean's Dominion",
		},
	},
	Light = {
		id = "Light",
		displayName = "Light",
		identity = { "Weight", "Wide arcs", "Certain blows" },
		palette = { "#FFD66B", "#B8862B", "#FFFDF3" }, -- sun gold, brass, ivory
		kit = {
			passive = "Morning Vigil",
			abilities = { "Dawn Cleave", "Sun Charge", "Daybreak Pillar", "Vesper Ward" },
			ultimate = "Sun at Its Height",
		},
	},
	Lightning = {
		id = "Lightning",
		displayName = "Lightning",
		identity = { "Speed", "Snap decisions", "Hit and gone" },
		palette = { "#22D8FF", "#8B46FF", "#FFD24A" }, -- electric cyan, violet, a gold spark
		kit = {
			passive = "Static Step",
			abilities = { "Arc Lash", "Skybolt Step", "Thunder Bell", "Stormwire" },
			ultimate = "Storm Verdict",
		},
	},
	Ice = {
		id = "Ice",
		displayName = "Ice",
		identity = { "Reach", "Patience", "Holding ground" },
		palette = { "#A9CBFF", "#37409E", "#F4FAFF" }, -- ice blue, indigo, frost white
		kit = {
			passive = "Hoarfrost",
			abilities = { "Frost Fang", "Glacial Lance", "Shatter Nova", "Still Lake" },
			ultimate = "Endless Winter",
		},
	},
}

-- Freeze every level so no consumer can change the shared definitions at runtime.
for _, element in Elements do
	table.freeze(element.identity)
	table.freeze(element.palette)
	table.freeze(element.kit.abilities)
	table.freeze(element.kit)
	table.freeze(element)
end

return table.freeze(Elements)
