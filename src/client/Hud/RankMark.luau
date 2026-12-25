--!strict
--[[
	The insignia of a rank, drawn with plain frames like every icon here: the class's crest on a dark diamond, and round it,
	by the rank's order (Shared/Config/Ranks), what the levels have added:

	  1  the diamond alone
	  2  a wing to each side      from level 100
	  3  a point above            250
	  4  a second pair of wings   500
	  5  a chevron below          750
	  6  three stars over all     1,000

	The profile and the duel's ribbon draw it here, so a rank looks the same on every sheet. On a fighter it is worn, not
	drawn (Shared/Config/RankSash). On a white sheet (`paper`) its bright metal is deepened until it reads.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudKit = require("./HudKit")
local Icons = require("./Icons")
local Palette = require("./Palette")
local Ranks = require(ReplicatedStorage.Shared.Config.Ranks)
local Tokens = require("./Tokens")

local RankMark = {}

-- Bars on a square of 100: the middle, the length, the thickness, degrees; and the order they come with.
local BARS: { { number } } = {
	{ 14, 50, 26, 6, 28, 2 },
	{ 86, 50, 26, 6, -28, 2 },
	{ 16, 62, 20, 5, 28, 2 },
	{ 84, 62, 20, 5, -28, 2 },
	{ 44, 10, 18, 5, -62, 3 },
	{ 56, 10, 18, 5, 62, 3 },
	{ 13, 37, 30, 6, 28, 4 },
	{ 87, 37, 30, 6, -28, 4 },
	{ 41, 90, 24, 6, 34, 5 },
	{ 59, 90, 24, 6, -34, 5 },
}
local STARS = { { 34, 6 }, { 50, -4 }, { 66, 6 } }

-- Two marks with the same key are the same drawing.
function RankMark.key(classId: string, level: number): string
	return classId .. " " .. Ranks.forLevel(level, classId).tag
end

function RankMark.draw(
	parent: Instance,
	classId: string,
	level: number,
	position: UDim2,
	pixels: number,
	paper: boolean?
): Frame
	local rank = Ranks.forLevel(level, classId)
	local bright, deep = Color3.fromHex(rank.accentHex), Color3.fromHex(rank.bgHex)
	local metal = if paper then bright:Lerp(deep, 0.55) else bright
	local frame = HudKit.frame(parent, "RankMark", position, UDim2.fromOffset(pixels, pixels))
	local function middle(made: GuiObject)
		made.AnchorPoint = Vector2.new(0.5, 0.5)
	end
	for i, bar in BARS do
		if rank.order >= bar[6] then
			local made = HudKit.frame(
				frame,
				"Bar" .. i,
				UDim2.fromScale(bar[1] / 100, bar[2] / 100),
				UDim2.fromScale(bar[3] / 100, bar[4] / 100),
				metal,
				0
			)
			made.Rotation = bar[5]
			middle(made)
		end
	end
	if rank.order >= 6 then
		for i, star in STARS do
			local made = HudKit.frame(
				frame,
				"Star" .. i,
				UDim2.fromScale(star[1] / 100, star[2] / 100),
				UDim2.fromScale(0.09, 0.09),
				metal,
				0
			)
			made.Rotation = 45
			middle(made)
		end
	end
	local plate = HudKit.frame(
		frame,
		"Plate",
		UDim2.fromScale(0.5, 0.5),
		UDim2.fromScale(0.5, 0.5),
		Palette.INK:Lerp(deep, 0.5),
		0
	)
	plate.Rotation = 45
	middle(plate)
	local rim = Instance.new("UIStroke")
	rim.Color = metal
	rim.Thickness = Tokens.STROKE
	rim.Parent = plate
	local crest = Icons.crest(frame, classId, UDim2.fromScale(0.5, 0.5), pixels * 0.4)
	middle(crest.frame)
	crest.frame.ZIndex = 2
	return frame
end

return table.freeze(RankMark)
