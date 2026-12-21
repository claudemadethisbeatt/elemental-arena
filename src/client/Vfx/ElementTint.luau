--!strict
--[[
	Which part of a flame a colour is, pure: "core" for the near-white heart, "glow" for the oranges and golds, "accent"
	for the deep reds. nil for what is no part of it (smoke, ash, steel, steam) and keeps its colour. The second result
	is how much of the authored colour stays in the mix, so highlights inside a role still differ from each other.
]]

local ElementTint = {}

function ElementTint.role(r: number, g: number, b: number): (string?, number)
	local most, least = math.max(r, g, b), math.min(r, g, b)
	local chroma = most - least
	if most < 0.3 then
		return nil, 0 -- smoke and char
	end
	if chroma < 0.06 then
		-- pure white is every element's hottest point; greys are steel and steam
		return nil, 0
	end
	if r < most or b >= g then
		-- not led by red: already cool. A red with more blue than green is still crimson.
		if r < most then
			return nil, 0
		end
	end
	if least > 0.6 then
		return "core", 0.15
	end
	-- how orange it is: green against red
	return if g / most >= 0.34 then "glow" else "accent", 0.08
end

return table.freeze(ElementTint)
