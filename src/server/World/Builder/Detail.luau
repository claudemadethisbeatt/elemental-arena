--!strict
--[[
	Sorts small trim into map cells so the client can stop drawing the far ones as a block. Trim is a part that
	neither collides nor casts a shadow, stands on its own (not in a swaying or breakable model) and carries no
	light or particles. Nothing about how the world plays depends on it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require("./Kit")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

local CELL = 96

local Detail = {}

local function isTrim(part: BasePart): boolean
	return not part.CanCollide
		and not part.CastShadow
		and part.Transparency < 1
		and part:FindFirstChildWhichIsA("Instance") == nil
		and part:FindFirstAncestorOfClass("Model") == nil
		and #part:GetTags() == 0
		-- what is tall or wide is scenery meant to be seen from afar, like the forests on the mountains
		and math.max(part.Size.X, part.Size.Y, part.Size.Z) < 14
end

-- Returns how many parts were sorted.
function Detail.sort(root: Folder): number
	local holder = Instance.new("Folder")
	holder.Name = "Detail"
	local cells: { [string]: Folder } = {}
	local moved = 0
	for _, item in root:GetDescendants() do
		if item:IsA("BasePart") and isTrim(item) then
			local x = math.floor(item.CFrame.Position.X / CELL)
			local z = math.floor(item.CFrame.Position.Z / CELL)
			local key = x .. "," .. z
			local known: Folder? = cells[key]
			local cell = known or Instance.new("Folder")
			if not known then
				cell.Name = "Cell " .. key
				cell:SetAttribute("Centre", Vector3.new((x + 0.5) * CELL, 0, (z + 0.5) * CELL))
				cell:SetAttribute("Reach", CELL * 0.71)
				cell.Parent = holder
				Kit.tag(cell, WorldConfig.TAGS.detail)
				cells[key] = cell
			end
			item.Parent = cell
			moved += 1
		end
	end
	holder.Parent = root
	return moved
end

return Detail
