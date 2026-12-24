--!strict
--[[
	The elements and their colours: data only. PROVISIONAL (docs/DECISIONS.md D-008, docs/ART_DIRECTION.md).
	Colors are hex strings so this module stays pure (Color3.fromHex converts them on Roblox).
]]

export type ElementId = "Fire" | "Lightning" | "Ice" | "Light"

export type Element = {
	palette: { string }, -- hex colors, primary first
}

local Elements: { [ElementId]: Element } = {
	Fire = { palette = { "#FF6A1A", "#D7263D", "#FFB627" } }, -- orange, red, amber
	Light = { palette = { "#FFD66B", "#B8862B", "#FFFDF3" } }, -- sun gold, brass, ivory
	Lightning = { palette = { "#22D8FF", "#8B46FF", "#FFD24A" } }, -- electric cyan, violet, a gold spark
	Ice = { palette = { "#A9CBFF", "#37409E", "#F4FAFF" } }, -- ice blue, indigo, frost white
}

-- Freeze every level so no consumer can change the shared definitions at runtime.
for _, element in Elements do
	table.freeze(element.palette)
	table.freeze(element)
end

return table.freeze(Elements)
