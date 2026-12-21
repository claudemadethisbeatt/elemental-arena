--!strict
--[[
	The speed and jump a planted fighter gets back, pure. While a hold runs (Server/Invulnerable) the Humanoid reads 0,
	so whatever else changes how fast the fighter walks (a Steam slow) edits the saved speed instead, and there is one
	place the speed comes back from.
]]

export type Hold = { walk: number, height: number, power: number, endsAt: number }

local HoldRules = {}

-- A new hold saves what the fighter has; one that starts while another runs keeps those and the later end.
function HoldRules.begin(
	current: Hold?,
	walk: number,
	height: number,
	power: number,
	endsAt: number
): Hold
	if current then
		current.endsAt = math.max(current.endsAt, endsAt)
		return current
	end
	return { walk = walk, height = height, power = power, endsAt = endsAt }
end

-- A slow on a walk speed: the speed the fighter has now, and the speed to give back (nil while not slowed).
function HoldRules.slow(
	walk: number,
	base: number?,
	inside: boolean,
	fraction: number
): (number, number?)
	if inside and base == nil then
		return walk * (1 - fraction), walk
	end
	if not inside and base ~= nil then
		return base, nil
	end
	return walk, base
end

return table.freeze(HoldRules)
