--!strict
--[[
	Element definitions: data only. Everything here is a PROVISIONAL design proposal
	(docs/GAME_DESIGN.md, docs/DECISIONS.md D-008), not a confirmed decision.
	Names are concepts; no ability has mechanics yet. Phase 1 implements one ability per element.
	Colors are hex strings so this module stays pure (Color3.fromHex converts them on Roblox).
	Animation, VFX and audio references are added when real, imported assets exist. Never invent IDs.
]]

export type ElementId = "Fire" | "Water"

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
}

return table.freeze(Elements)
