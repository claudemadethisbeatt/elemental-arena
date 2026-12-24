--!strict
-- What stands in the workspace, counted by kind and name: two counts tell whether something is left over.
local Census = {}

-- Rings fill up to their number over an evening; past it they may not go.
local CAPS: { [string]: number } = {
	["Part Chunk"] = 48, -- World/DebrisPool on High
	["Number DamageNumber"] = 24, -- Vfx/DamageNumbers, and the look each one carries
	["Number BillboardGui"] = 24,
	["Number TextLabel"] = 24,
	["Number UIGradient"] = 24,
	["Number UIScale"] = 24,
	["Number UIStroke"] = 24,
	["Part Fx"] = 220, -- Vfx/FxParts
	["Part GroundMark"] = 64, -- World/Synergy
	["Part Crack"] = 112, -- Vfx/GroundFx
	["Part Scorch"] = 24,
	["Part RingArc"] = 180, -- World/FxPool, ten rings
	["Part Fracture"] = 60, -- World/InteractFx: twelve lines on each cracked prop, until it heals
}

function Census.take(engine: any): { [string]: number }
	local out = {}
	local numbers = engine.workspace:FindFirstChild("ElementalDamageNumbers")
	for _, item in engine.workspace:GetDescendants() do
		-- a crest and a name have scales and strokes too: the pool is counted for itself
		local pooled = numbers and item:IsDescendantOf(numbers)
		local key = (if pooled then "Number" else item.ClassName) .. " " .. item.Name
		out[key] = (out[key] or 0) + 1
	end
	return out
end

-- What there is more of than there may be, a line each; `spare`: how many more of a thing are chance.
function Census.grown(
	before: { [string]: number },
	after: { [string]: number },
	spare: number
): string
	local list = {}
	for key, count in after do
		local most = CAPS[key] or (before[key] or 0) + spare
		if count > most then
			table.insert(list, string.format("%s: %d, then %d", key, before[key] or 0, count))
		end
	end
	table.sort(list)
	return table.concat(list, "\n      ")
end

return Census
