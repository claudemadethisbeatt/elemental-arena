--!strict
--[[
	Draws Hud/IconData with plain frames: sharp at any size, no image, two tones. Also the game's own mark: the four crests
	over the name, for the loading screen, the class picker and the duel board.
]]

local HudKit = require("./HudKit")
local IconData = require("./IconData")
local Palette = require("./Palette")
local Tokens = require("./Tokens")

export type Icon = { frame: Frame, tint: (main: Color3, second: Color3?) -> () }

local Icons = {}

function Icons.draw(
	parent: Instance,
	name: string,
	position: UDim2,
	pixels: number,
	main: Color3,
	second: Color3?
): Icon
	local frame = HudKit.frame(parent, "Icon" .. name, position, UDim2.fromOffset(pixels, pixels))
	local unit = 1 / IconData.GRID
	local weight = math.max(1, Tokens.ICON_STROKE * pixels / IconData.GRID)
	local paint: { { set: (Color3) -> (), second: boolean } } = {}
	local strokes: { IconData.Stroke } = IconData.ICONS[name] or {}
	for i, stroke in strokes do
		local a = stroke.a
		if stroke.kind == "ring" then
			local made = HudKit.frame(
				frame,
				"Ring" .. i,
				UDim2.fromScale(a[1] * unit, a[2] * unit),
				UDim2.fromScale(a[3] * 2 * unit, a[3] * 2 * unit)
			)
			made.AnchorPoint = Vector2.new(0.5, 0.5)
			local round = Instance.new("UICorner")
			round.CornerRadius = UDim.new(1, 0)
			round.Parent = made
			local line = Instance.new("UIStroke")
			line.Thickness = weight
			line.Parent = made
			table.insert(paint, {
				set = function(color)
					line.Color = color
				end,
				second = stroke.second == true,
			})
			continue
		end
		local made: Frame
		if stroke.kind == "line" then
			local dx, dy = a[3] - a[1], a[4] - a[2]
			local length = math.sqrt(dx * dx + dy * dy)
			made = HudKit.frame(
				frame,
				"Line" .. i,
				UDim2.fromScale((a[1] + a[3]) / 2 * unit, (a[2] + a[4]) / 2 * unit),
				UDim2.new(length * unit, weight, 0, weight), -- half a stroke over at each end closes the corners
				main,
				0
			)
			made.Rotation = math.deg(math.atan2(dy, dx))
		elseif stroke.kind == "dot" then
			made = HudKit.frame(
				frame,
				"Dot" .. i,
				UDim2.fromScale(a[1] * unit, a[2] * unit),
				UDim2.fromScale(a[3] * 2 * unit, a[3] * 2 * unit),
				main,
				0
			)
			local round = Instance.new("UICorner")
			round.CornerRadius = UDim.new(1, 0)
			round.Parent = made
		else
			made = HudKit.frame(
				frame,
				"Bar" .. i,
				UDim2.fromScale(a[1] * unit, a[2] * unit),
				UDim2.fromScale(a[3] * unit, a[4] * unit),
				main,
				0
			)
			made.Rotation = a[5]
		end
		made.AnchorPoint = Vector2.new(0.5, 0.5)
		table.insert(paint, {
			set = function(color)
				made.BackgroundColor3 = color
			end,
			second = stroke.second == true,
		})
	end
	local function tint(first: Color3, other: Color3?)
		local light = other or first
		for _, part in paint do
			part.set(if part.second then light else first)
		end
	end
	tint(main, second)
	return { frame = frame, tint = tint }
end

-- A class's crest in its own colours.
function Icons.crest(parent: Instance, classId: string, position: UDim2, pixels: number): Icon
	local accent = Palette.accent(classId)
	local known = if IconData.ICONS[classId] then classId else "InfernoBrawler"
	return Icons.draw(parent, known, position, pixels, accent.glow, accent.core)
end

-- The mark: ELEMENTAL over ARENA between two rules, the four crests above. `width` is the whole of it.
function Icons.lockup(parent: Instance, position: UDim2, width: number): Frame
	local frame = HudKit.frame(parent, "Lockup", position, UDim2.fromOffset(width, width * 0.44))
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	local crest = width * 0.085
	for i, classId in IconData.CRESTS do
		local at = Icons.crest(
			frame,
			classId,
			UDim2.new(0.5, (i - 2.5) * crest * 1.7, 0, crest / 2),
			crest
		)
		at.frame.AnchorPoint = Vector2.new(0.5, 0.5)
	end
	local function word(
		name: string,
		text: string,
		y: number,
		size: number,
		color: Color3
	): TextLabel
		return HudKit.label(
			frame,
			name,
			text,
			size,
			color,
			UDim2.fromOffset(0, y),
			UDim2.new(1, 0, 0, size),
			Enum.TextXAlignment.Center,
			HudKit.DISPLAY
		)
	end
	word("Elemental", "ELEMENTAL", width * 0.13, math.floor(width * 0.1), Palette.TEXT)
	word("Arena", "ARENA", width * 0.24, math.floor(width * 0.19), Palette.GOLD)
	for _, side in { 0, 1 } do
		local rule = HudKit.frame(
			frame,
			"Rule",
			UDim2.new(side, 0, 0, width * 0.335),
			UDim2.fromOffset(width * 0.18, Tokens.ICON_STROKE),
			Palette.EMBER,
			0
		)
		rule.AnchorPoint = Vector2.new(side, 0.5)
	end
	return frame
end

return table.freeze(Icons)
