--!strict
--[[
	Pure reaction lookup. The server alone decides whether a reaction happens (docs/ARCHITECTURE.md);
	this module only answers "which reaction, if any, do these two elements produce?".
]]

local Reactions = require("./Config/Reactions")
local Status = require("./Status")
local Statuses = require("./Config/Statuses")

-- What a status is and how long it lasts: Config/Statuses.
export type StatusDef = Statuses.StatusDef

-- What the hit did: the reaction it caused, the victim's status it used up, the status it gave.
export type Outcome = { reaction: Reactions.Reaction?, consumed: string?, applied: string? }

local ReactionRules = {}

-- Order-independent: find("Water", "Fire") == find("Fire", "Water"). Same element twice: nil.
function ReactionRules.find(a: string, b: string): Reactions.Reaction?
	if a == b then
		return nil
	end
	for _, reaction in Reactions do
		local x, y = reaction.elements[1], reaction.elements[2]
		if (x == a and y == b) or (x == b and y == a) then
			return reaction
		end
	end
	return nil
end

-- One hit of `element` that carries `status` (a kind, or nil for none) on a victim. The order is the
-- rule (T1.0 decision sheet row 6, Provisional): snapshot what the victim has BEFORE changing anything,
-- then a reaction uses up the matching status and the hit's own status is NOT applied; with no reaction
-- the hit's own status is applied, unless the victim did not survive. A reaction still happens on a
-- lethal hit, so a fighter who falls Soaked still makes Steam. Mutates `set`; time is a parameter.
function ReactionRules.applyHit(
	set: Status.Set,
	definitions: { [string]: StatusDef },
	element: string,
	status: string?,
	survives: boolean,
	now: number
): Outcome
	local kinds: { string } = {}
	for kind in definitions do
		table.insert(kinds, kind)
	end
	table.sort(kinds) -- the same victim always gives the same answer

	for _, kind in kinds do
		if Status.isActive(set, kind, now) then
			local reaction = ReactionRules.find(element, definitions[kind].element)
			if reaction then
				Status.consume(set, kind, now)
				return { reaction = reaction, consumed = kind }
			end
		end
	end

	if status and survives then
		local definition = definitions[status]
		assert(definition, "unknown status " .. status)
		Status.apply(set, status, now, definition.seconds)
		return { applied = status }
	end
	return {}
end

return ReactionRules
