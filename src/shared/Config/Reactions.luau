--!strict
--[[
	Elemental reaction definitions: data only.
	Steam as the only Phase 1 reaction is Confirmed (docs/DECISIONS.md D-007). Its gameplay
	consequences are NOT decided yet (Q-01, docs/TASKS.md T1.0): do not implement Steam before that.
	maxActive is a hard safety cap per server, not a balance value: the server refuses a new
	instance of a reaction once this many are alive. The cap is an agent Recommendation and the
	value 8 is Temporary (D-009).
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

for _, reaction in Reactions do
	table.freeze(reaction.elements)
	table.freeze(reaction)
end

return table.freeze(Reactions)
