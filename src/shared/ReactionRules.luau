--!strict
--[[
	Pure reaction lookup. The server alone decides whether a reaction happens (docs/ARCHITECTURE.md);
	this module only answers "which reaction, if any, do these two elements produce?".
]]

local Reactions = require("./Config/Reactions")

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

return ReactionRules
