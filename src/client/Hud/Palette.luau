--!strict
--[[
	The interface's colours. The game's own identity is ember on charcoal: warm orange, gold and crimson over dark
	plates, whatever class is played. A class only lends its accent (Config/Classes palette) to what is about its power:
	the ability plates, the energy line, the Awakening.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)

export type Accent = { core: Color3, glow: Color3, deep: Color3 }

local Palette = {}

local function hex(value: string): Color3
	return Color3.fromHex(value)
end

Palette.INK = hex("0E0A0B") -- plates
Palette.COAL = hex("1C1315") -- raised plates
Palette.ASH = hex("3A2A2A") -- tracks
Palette.EMBER = hex("FF7A2B")
Palette.FLAME = hex("F2451C")
Palette.CRIMSON = hex("C8202F")
Palette.GOLD = hex("FFC46B")
Palette.STAMINA = hex("F4D9A6")
Palette.TEXT = hex("FFF6EC")
Palette.MUTED = hex("C9B8AC")
Palette.FAINT = hex("8C7B73")

-- The accent of a class id; ember for the default and for anything unknown.
function Palette.accent(classId: unknown): Accent
	local class = (if type(classId) == "string" then Classes[classId] else nil)
		or Classes.InfernoBrawler
	return {
		core = hex(class.palette.core),
		glow = hex(class.palette.glow),
		deep = hex(class.palette.accent),
	}
end

return table.freeze(Palette)
