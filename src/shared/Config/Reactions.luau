--!strict
--[[
	Elemental reaction definitions: data only.
	Steam as the only Phase 1 reaction is Confirmed (docs/DECISIONS.md D-007). Its gameplay
	consequences (Q-01) are PROVISIONAL since 2026-12-19 (Developer 1 accepted the minimum decisions
	M1 to M7 of docs/ELEMENTAL_SLICE_PLAN.md; Developer 2 has not confirmed them): the Scald cloud of
	Developer 2's revision 2. maxActive is a hard safety cap per server, not a balance value: the
	server refuses a new instance of a reaction once this many are alive. The cap is an agent
	Recommendation and the value 8 is Temporary (D-009).
	The cloud: radiusStuds across, for durationSeconds, hurting everyone in it tickDamage every
	tickSeconds and slowing them by slowFraction. Shared/SteamRules decides whether a new one appears
	from the limits below, in order: dedupe, refresh, maxPerOwner, maxActive.
]]

local Elements = require("./Elements")

export type Reaction = {
	id: string,
	elements: { Elements.ElementId }, -- exactly 2, order does not matter
	maxActive: number,
	radiusStuds: number,
	durationSeconds: number,
	tickSeconds: number,
	tickDamage: number,
	slowFraction: number, -- 0.2 = 20% slower, never stacking across clouds
	dedupeSeconds: number,
	dedupeRadiusStuds: number,
	refreshRadiusStuds: number,
	refreshHeightStuds: number,
	maxPerOwner: number,
}

local Reactions: { [string]: Reaction } = {
	Steam = {
		id = "Steam",
		elements = { "Fire", "Water" },
		maxActive = 8,
		radiusStuds = 8,
		durationSeconds = 5,
		tickSeconds = 0.5,
		tickDamage = 2,
		slowFraction = 0.2,
		dedupeSeconds = 1,
		dedupeRadiusStuds = 4,
		refreshRadiusStuds = 6,
		refreshHeightStuds = 6,
		maxPerOwner = 2,
	},
}

for _, reaction in Reactions do
	table.freeze(reaction.elements)
	table.freeze(reaction)
end

return table.freeze(Reactions)
