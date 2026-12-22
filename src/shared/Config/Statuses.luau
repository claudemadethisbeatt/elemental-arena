--!strict
--[[
	Elemental statuses, as data. Provisional (docs/T1_0_DECISION_SHEET.md, Developer 2's revision 2):
	nobody has played them. Burning is damage over time; Soaked only marks the victim so that a Fire hit
	makes Steam. Shared/Status holds a fighter's set, Shared/ReactionRules decides what a hit does to it.
	A status refreshes, never stacks.
]]

local Elements = require("./Elements")

export type StatusDef = {
	element: Elements.ElementId, -- the element that causes it, and that a reaction pairs it with
	seconds: number, -- how long one application lasts
	-- Damage over time: tickDamage every tickSeconds while it lasts. Both nil for a pure marker.
	tickSeconds: number?,
	tickDamage: number?,
}

local Statuses: { [string]: StatusDef } = {
	-- 1 damage per 0.5 s for 3 s: 6 in all, and a block does not reduce it.
	Burning = { element = "Fire", seconds = 3, tickSeconds = 0.5, tickDamage = 1 },
	Soaked = { element = "Water", seconds = 4 },
	-- The other classes' marks: shorter, quicker, or fewer ticks than Burning, and less in all.
	Shocked = { element = "Lightning", seconds = 2, tickSeconds = 0.4, tickDamage = 1 }, -- 5 in all
	Chilled = { element = "Ice", seconds = 3, tickSeconds = 1, tickDamage = 1 }, -- 3
	Dazzled = { element = "Light", seconds = 3, tickSeconds = 0.75, tickDamage = 1 }, -- 4
}

for _, status in Statuses do
	table.freeze(status)
end

return table.freeze(Statuses)
