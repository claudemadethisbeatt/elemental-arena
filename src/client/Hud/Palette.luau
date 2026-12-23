--!strict
--[[
	The interface's colours. The game's own identity is ember on charcoal: warm orange, gold and crimson over dark
	plates, whatever class is played. A class only lends its accent (Config/Classes palette) to what is about its power:
	the ability plates, the energy line, the Awakening.

	PAPER is the other side of it: the white sheets for what has to be read and not looked through (the result of a fight,
	the profile). On a sheet every word is dark; the accents are the ember's own, deepened until they read on white
	(tests/HudPaper.spec measures the contrast of every word on every sheet).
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

Palette.PAPER = table.freeze({
	SHEET = hex("FFFFFF"), -- the top of a sheet
	SHEET_LOW = hex("F3EDE7"), -- and its foot
	CELL = hex("EEE6DE"), -- a field on a sheet, a button
	CELL_LIT = hex("E2D5C8"), -- the same under the pointer
	TRACK = hex("D9CCC0"), -- the empty part of a bar
	TEXT = hex("1B1315"),
	MUTED = hex("54443F"),
	FAINT = hex("66544D"),
	EMBER = hex("A83A08"),
	CRIMSON = hex("A01322"),
	GOLD = hex("7A4F00"),
	BUTTON = hex("FFC46B"), -- the one thing to press: gold, with dark words
	BUTTON_LIT = hex("FFD28C"),
	CLEAR = 0.04, -- how much of the world shows through a sheet
})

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
