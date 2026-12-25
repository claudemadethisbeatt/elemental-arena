--!strict
--[[
	The rank a level earns, for the nametag, the profile card, the sash a fighter wears (Config/RankSash) and the end of a duel: a
	title of the class's own, a tag, two colours, and the `order` its insignia is drawn in (client Hud/RankMark): 1 below level
	100, then one more at 100, 250, 500, 750 and 1,000. `step`: how many ranks of the same order came before it. Display only, read from the level the SERVER publishes (Shared/PlayerLevel).
	A rank never helps in a fight; this module only names a number the server already decided. Data only.
]]

export type Rank = {
	title: string,
	tag: string,
	order: number,
	step: number,
	accentHex: string,
	bgHex: string,
}
export type Entry = { minLevel: number, rank: Rank }

-- Level, tag, order, the bright colour and the dark one | the title for Inferno, Volt, Rime and Dawn.
local ROWS: { string } = {
	"1 I 1 #FF6A1A #2A1510 | Ember Initiate | Loose Spark | First Frost | Early Light",
	"15 II 1 #94A3B8 #1E293B | Ash Strider | Wire Runner | Snow Walker | Lamp Bearer",
	"35 III 1 #FB923C #3B180A | Cinder Brawler | Quick Current | Lake Sentinel | Oath Keeper",
	"50 IV 1 #D7263D #2C0B14 | Inferno Vanguard | Storm Vanguard | Frost Vanguard | Dawn Vanguard",
	"100 V 2 #FFB627 #3A2108 | Blazing Champion | Thunder Champion | Glacial Champion | Radiant Champion",
	"175 VI 2 #F43F5E #350A28 | Phoenix Ascendant | Skybreaker | Avalanche | Morningstar",
	"250 VII 3 #FFF4D6 #5A1F0B | Solar Sovereign | Tempest Sovereign | Winter Sovereign | Golden Sovereign",
	"325 VIII 3 #FF8A5C #4A120C | Cataclysm Herald | Bolt Herald | Glacier Herald | Sun Herald",
	"400 IX 3 #FFD27A #54140A | Primordial Flame | Primordial Storm | Primordial Cold | Primordial Light",
	"500 X 4 #FFFFFF #6A1808 | Elemental Eternal | Voice of Thunder | The Long Winter | The Risen Day",
	"625 XI 4 #FFC1A1 #5C1420 | Heart of the Forge | Eye of the Storm | Heart of the Glacier | Heart of the Sun",
	"750 XII 5 #FFE08A #5A2A06 | Volcano's Heir | Heaven's Lightning | Aurora Regent | Zenith",
	"875 XIII 5 #FFD0E0 #4A0F2C | The Undying Fire | The Endless Storm | The Silent Cold | The Unsetting Sun",
	"1000 MAX 6 #FFF6D8 #3B2A08 | Legend of Fire | Legend of Storms | Legend of Winter | Legend of Dawn",
}
local CLASSES = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }

local Ranks = {}

local LADDERS: { [string]: { Entry } } = {}
for i, classId in CLASSES do
	local ladder: { Entry } = {}
	local last, step = "", 0
	for _, row in ROWS do
		local fields = string.split(row, " | ")
		local level, tag, order, bright, dark =
			string.match(fields[1], "^(%d+) (%u+) (%d) (#%x+) (#%x+)$")
		assert(level and tag and order and bright and dark, "not a rank: " .. row)
		step = if order == last then step + 1 else 0
		last = order
		table.insert(ladder, {
			minLevel = tonumber(level) :: number,
			rank = {
				title = fields[1 + i],
				tag = tag,
				order = tonumber(order) :: number,
				step = step,
				accentHex = bright,
				bgHex = dark,
			},
		})
	end
	for _, entry in ladder do
		table.freeze(entry.rank)
		table.freeze(entry)
	end
	LADDERS[classId] = table.freeze(ladder) :: any
end

-- The first class's ladder; the levels, tags and colours are the same on all four.
Ranks.ALL = LADDERS.InfernoBrawler
Ranks.LADDERS = table.freeze(LADDERS)

-- The highest rank whose level has been reached, as this class calls it. A bad level (NaN, negative, not a number) is
-- level 1, and an unknown class the first.
function Ranks.forLevel(level: unknown, classId: unknown): Rank
	local value = if type(level) == "number" and level == level then level else 1
	local ladder = (if type(classId) == "string" then LADDERS[classId] else nil) or Ranks.ALL
	local found = ladder[1].rank
	for _, entry in ladder do
		if value >= entry.minLevel then
			found = entry.rank
		end
	end
	return found
end

return table.freeze(Ranks)
