--!strict
--[[
	The rank a level earns, for the nametag and the profile card: a title, a tag and two colours. Display only,
	read from the level the SERVER publishes (Shared/PlayerLevel). There is no client experience, equipping or
	cooldown reduction here: a level never helps in a fight, so this module only names a number the server already
	decided. Data only.
]]

export type Rank = {
	title: string,
	tag: string,
	accentHex: string,
	bgHex: string,
}

local RANKS: { { minLevel: number, rank: Rank } } = {
	{
		minLevel = 1,
		rank = { title = "Ember Initiate", tag = "I", accentHex = "#FF6A1A", bgHex = "#2A1510" },
	},
	{
		minLevel = 15,
		rank = { title = "Ash Strider", tag = "II", accentHex = "#94A3B8", bgHex = "#1E293B" },
	},
	{
		minLevel = 35,
		rank = { title = "Cinder Brawler", tag = "III", accentHex = "#FB923C", bgHex = "#3B180A" },
	},
	{
		minLevel = 50,
		rank = { title = "Inferno Vanguard", tag = "IV", accentHex = "#D7263D", bgHex = "#2C0B14" },
	},
	{
		minLevel = 100,
		rank = { title = "Blazing Champion", tag = "V", accentHex = "#FFB627", bgHex = "#3A2108" },
	},
	{
		minLevel = 175,
		rank = { title = "Phoenix Ascendant", tag = "VI", accentHex = "#F43F5E", bgHex = "#350A28" },
	},
	{
		minLevel = 250,
		rank = { title = "Solar Sovereign", tag = "VII", accentHex = "#FFF4D6", bgHex = "#5A1F0B" },
	},
	{
		minLevel = 325,
		rank = {
			title = "Cataclysm Herald",
			tag = "VIII",
			accentHex = "#FF8A5C",
			bgHex = "#4A120C",
		},
	},
	{
		minLevel = 400,
		rank = { title = "Primordial Flame", tag = "IX", accentHex = "#FFD27A", bgHex = "#54140A" },
	},
	{
		minLevel = 500,
		rank = {
			title = "Elemental Eternal",
			tag = "MAX",
			accentHex = "#FFFFFF",
			bgHex = "#6A1808",
		},
	},
}

local Ranks = {}

Ranks.ALL = RANKS

-- The highest rank whose level has been reached. A bad level (NaN, negative, not a number) is level 1.
function Ranks.forLevel(level: unknown): Rank
	local value = if type(level) == "number" and level == level then level else 1
	local found = RANKS[1].rank
	for _, entry in RANKS do
		if value >= entry.minLevel then
			found = entry.rank
		end
	end
	return found
end

for _, entry in RANKS do
	table.freeze(entry.rank)
	table.freeze(entry)
end
table.freeze(RANKS)

return table.freeze(Ranks)
