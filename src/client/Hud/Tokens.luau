--!strict
--[[
	The interface's measures, once. Three corner sizes and one stroke. HudKit takes every corner and every
	stroke from here, so a panel cannot have its own (tests/HudTokens.spec looks at the built screens).
]]

local Tokens = {}

Tokens.RADII = table.freeze({ 2, 4, 8 }) -- hairline bars; plates, keys and buttons; sheets
Tokens.STROKE = 1
Tokens.ICON_STROKE = 2 -- on the icons' 24-unit grid

-- The corner size nearest to the one asked for.
function Tokens.radius(pixels: number): number
	local best = Tokens.RADII[1]
	for _, radius in Tokens.RADII do
		if math.abs(radius - pixels) < math.abs(best - pixels) then
			best = radius
		end
	end
	return best
end

return table.freeze(Tokens)
