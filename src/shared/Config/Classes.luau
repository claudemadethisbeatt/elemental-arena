--!strict
--[[
	Fighting classes. PROVISIONAL design (docs/DECISIONS.md): only InfernoBrawler is implemented in game;
	the other classes carry data, animation sets and presentation palettes so presentation code can already
	be driven by class, but their abilities have no server runtime yet.

	Tradeoff axes:
	  xpRate    levels gained per XP (higher = ramps up faster)
	  powerCap  peak impact multiplier reached at max level (higher = heavier abilities and ults)
	Easy classes level quickly and cap low; hard classes level slowly and hit much harder.
]]

export type UltWeight = "Light" | "Heavy"

export type ClassDef = {
	id: string,
	name: string,
	element: string,
	difficulty: "Easy" | "Standard" | "Hard" | "Hardest",
	status: "Implemented" | "Provisional",
	xpRate: number,
	powerCap: number,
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
		status = "Implemented",
		xpRate = 1.0,
		powerCap = 1.0,
		abilities = { "Ignition Fist", "Crimson Rush", "Infernal Roar" },
		ult = { id = "InfernoAwakening", name = "Inferno Awakening", weight = "Heavy" },
		palette = { core = "FFE9A8", glow = "FF8A1F", accent = "C8201A" },
	},
	TidalDuelist = {
		id = "TidalDuelist",
		name = "Tidal Duelist",
		element = "Water",
		difficulty = "Easy",
		status = "Provisional",
		xpRate = 1.3,
		powerCap = 0.85,
		abilities = { "Riptide Slash", "Undertow", "Crashing Wave" },
		ult = { id = "TidalSurge", name = "Tidal Surge", weight = "Light" },
		palette = { core = "E6FBFF", glow = "35B6FF", accent = "1A5BC8" },
	},
	TempestDancer = {
		id = "TempestDancer",
		name = "Tempest Dancer",
		element = "Wind",
		difficulty = "Easy",
		status = "Provisional",
		xpRate = 1.2,
		powerCap = 0.9,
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
		xpRate = 0.75,
		powerCap = 1.2,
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
		xpRate = 0.55,
		powerCap = 1.4,
		abilities = { "Umbral Palm", "Event Horizon", "Gravity Crown" },
		ult = { id = "TotalEclipse", name = "Total Eclipse", weight = "Heavy" },
		palette = { core = "F4E9FF", glow = "A66BFF", accent = "2A0F5E" },
	},
}

for _, class in Classes do
	table.freeze(class.abilities)
	table.freeze(class.ult)
	table.freeze(class.palette)
	table.freeze(class)
end

return table.freeze(Classes)
