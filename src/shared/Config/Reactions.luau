--!strict
--[[
	Elemental reaction definitions: data only. PROVISIONAL (docs/DECISIONS.md D-009).
	Phase 1 ships exactly one reaction, Steam. Its gameplay consequences are NOT decided yet
	(docs/TASKS.md T1.0): do not implement Steam until that task is done.
	maxActive is a hard safety cap per server, not a balance value: the server refuses a new
	instance of a reaction once this many are alive.
]]

local Elements = require("./Elements")

export type Reaction = {
	id: string,
	elements: { Elements.ElementId }, -- exactly 2, order does not matter
	maxActive: number,
}

local Reactions: { [string]: Reaction } = {
	Steam = {
		id = "Steam",
		elements = { "Fire", "Water" },
		maxActive = 8,
	},
}

return table.freeze(Reactions)
