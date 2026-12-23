--!strict
--[[
	The interface's building blocks: plates, bars, labels, key plates and buttons. One set of proportions everywhere:
	hairline strokes that fade along their length, soft two-stop gradients, small corners, no icons and no images. These
	functions make instances under a parent the caller owns and keep no state.
]]

local TweenService = game:GetService("TweenService")

local Palette = require("./Palette")
local Tokens = require("./Tokens")

local HudKit = {}

HudKit.DISPLAY = Enum.Font.Oswald -- numbers and headings: narrow, heavy, quick to read
HudKit.BODY = Enum.Font.GothamMedium
HudKit.STRONG = Enum.Font.GothamBold

function HudKit.frame(
	parent: Instance,
	name: string,
	position: UDim2,
	size: UDim2,
	color: Color3?,
	transparency: number?
): Frame
	local made = Instance.new("Frame")
	made.Name = name
	made.Position = position
	made.Size = size
	made.BackgroundColor3 = color or Palette.INK
	made.BackgroundTransparency = if color then transparency or 0 else 1
	made.BorderSizePixel = 0
	made.Parent = parent
	return made
end

function HudKit.corner(parent: Instance, pixels: number)
	local made = Instance.new("UICorner")
	made.CornerRadius = UDim.new(0, Tokens.radius(pixels))
	made.Parent = parent
end

function HudKit.gradient(parent: Instance, from: Color3, to: Color3, rotation: number): UIGradient
	local made = Instance.new("UIGradient")
	made.Color = ColorSequence.new(from, to)
	made.Rotation = rotation
	made.Parent = parent
	return made
end

-- A hairline that is brightest at one end and gone at the other.
function HudKit.hairline(parent: Instance, color: Color3, rotation: number?): UIStroke
	local made = Instance.new("UIStroke")
	made.Color = color
	made.Thickness = Tokens.STROKE
	made.Transparency = 0.25
	made.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	made.Parent = parent
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.55, 0.55),
		NumberSequenceKeypoint.new(1, 0.9),
	})
	fade.Rotation = rotation or 0
	fade.Parent = made
	return made
end

-- A dark plate, deeper toward one end.
function HudKit.plate(parent: Instance, name: string, position: UDim2, size: UDim2): Frame
	local made = HudKit.frame(parent, name, position, size, Color3.new(1, 1, 1), 0.22)
	HudKit.corner(made, 5)
	HudKit.gradient(made, Palette.COAL, Palette.INK, 90)
	HudKit.hairline(made, Palette.EMBER, 0)
	return made
end

-- A white sheet, for what must be read over anything behind it (Palette.PAPER). Works on a CanvasGroup too: `dress` it.
function HudKit.paper(made: GuiObject)
	made.BackgroundColor3 = Color3.new(1, 1, 1)
	made.BackgroundTransparency = Palette.PAPER.CLEAR
	made.BorderSizePixel = 0
	HudKit.corner(made, 8)
	HudKit.gradient(made, Palette.PAPER.SHEET, Palette.PAPER.SHEET_LOW, 90)
	HudKit.hairline(made, Palette.PAPER.EMBER, 0)
end

function HudKit.sheet(parent: Instance, name: string, position: UDim2, size: UDim2): Frame
	local made = HudKit.frame(parent, name, position, size, Color3.new(1, 1, 1), 0)
	HudKit.paper(made)
	return made
end

-- A soft edge of dark behind a sheet, so that it lifts off whatever is under it. It stands beside the sheet, not in it:
-- a CanvasGroup cuts off what leaves it.
function HudKit.shadow(parent: Instance, name: string, sheet: GuiObject): Frame
	local made = HudKit.frame(
		parent,
		name,
		sheet.Position + UDim2.fromOffset(0, 4),
		UDim2.new(),
		Palette.INK,
		0.72
	)
	made.AnchorPoint = sheet.AnchorPoint
	made.Size = sheet.Size + UDim2.fromOffset(14, 14)
	made.Visible = sheet.Visible
	made.ZIndex = 1
	HudKit.corner(made, 8)
	return made
end

-- A row or field on a white sheet; `lit` for the one that is chosen.
function HudKit.cell(
	parent: Instance,
	name: string,
	position: UDim2,
	size: UDim2,
	lit: boolean?
): Frame
	local made = HudKit.frame(
		parent,
		name,
		position,
		size,
		if lit then Palette.PAPER.CELL_LIT else Palette.PAPER.CELL,
		0
	)
	HudKit.corner(made, 4)
	return made
end

-- Keeps something `size` pixels large inside the screen: call the result now and then (it only works when the screen
-- has changed). `room` is what must stay free, across and down.
function HudKit.fitted(parent: Instance, size: Vector2, room: Vector2): () -> ()
	local scale = HudKit.scale(parent)
	local last: Vector2? = nil
	return function()
		local camera = workspace.CurrentCamera
		local view = if camera then camera.ViewportSize else Vector2.new(1280, 720)
		if view ~= last then
			last = view
			scale.Scale =
				math.clamp(math.min((view.X - room.X) / size.X, (view.Y - room.Y) / size.Y), 0.4, 1)
		end
	end
end

function HudKit.label(
	parent: Instance,
	name: string,
	text: string,
	size: number,
	color: Color3,
	position: UDim2,
	area: UDim2,
	align: Enum.TextXAlignment?,
	font: Enum.Font?
): TextLabel
	local made = Instance.new("TextLabel")
	made.Name = name
	made.Position = position
	made.Size = area
	made.BackgroundTransparency = 1
	made.Font = font or HudKit.BODY
	made.TextSize = size
	made.TextColor3 = color
	made.TextXAlignment = align or Enum.TextXAlignment.Left
	made.Text = text
	made.Parent = parent
	return made
end

export type Bar = {
	track: Frame,
	fill: Frame,
	trail: Frame,
	tint: UIGradient,
	set: (number) -> (),
	setTrail: (number) -> (),
}

-- A bar: a dark track, a paler trail for what was just lost, and the fill over it.
function HudKit.bar(
	parent: Instance,
	name: string,
	position: UDim2,
	size: UDim2,
	from: Color3,
	to: Color3
): Bar
	local track = HudKit.frame(parent, name, position, size, Palette.INK, 0.35)
	HudKit.corner(track, 2)
	track.ClipsDescendants = true
	local trail =
		HudKit.frame(track, "Trail", UDim2.new(), UDim2.fromScale(1, 1), Palette.TEXT, 0.45)
	HudKit.corner(trail, 2)
	local fill =
		HudKit.frame(track, "Fill", UDim2.new(), UDim2.fromScale(1, 1), Color3.new(1, 1, 1), 0)
	HudKit.corner(fill, 2)
	local tint = HudKit.gradient(fill, from, to, 0)
	local shine =
		HudKit.frame(fill, "Shine", UDim2.new(), UDim2.new(1, 0, 0, 1), Color3.new(1, 1, 1), 0.6)
	shine.ZIndex = 2
	return {
		track = track,
		fill = fill,
		trail = trail,
		tint = tint,
		set = function(fraction: number)
			fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
		end,
		setTrail = function(fraction: number)
			trail.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
		end,
	}
end

-- A small plate with a key's name.
function HudKit.key(parent: Instance, text: string, position: UDim2): TextLabel
	local made = HudKit.label(
		parent,
		"Key",
		text,
		11,
		Palette.TEXT,
		position,
		UDim2.fromOffset(18, 16),
		Enum.TextXAlignment.Center,
		HudKit.STRONG
	)
	made.AutomaticSize = Enum.AutomaticSize.X
	made.BackgroundTransparency = 0.15
	made.BackgroundColor3 = Palette.INK
	HudKit.corner(made, 3)
	local inset = Instance.new("UIPadding")
	inset.PaddingLeft = UDim.new(0, 4)
	inset.PaddingRight = UDim.new(0, 4)
	inset.Parent = made
	HudKit.hairline(made, Palette.GOLD, 90)
	return made
end

function HudKit.scale(parent: Instance): UIScale
	local made = Instance.new("UIScale")
	made.Parent = parent
	return made
end

-- A flat text button that answers the pointer at once. `onPress` runs on release over it; the caller debounces. On a white
-- sheet it is "plain" (a field with dark words) or "primary" (gold with dark words).
function HudKit.button(
	parent: Instance,
	name: string,
	text: string,
	position: UDim2,
	size: UDim2,
	onPress: () -> (),
	paper: ("plain" | "primary")?
): TextButton
	local rest, lit, words = Palette.COAL, Palette.ASH, Palette.TEXT
	if paper == "primary" then
		rest, lit, words = Palette.PAPER.BUTTON, Palette.PAPER.BUTTON_LIT, Palette.PAPER.TEXT
	elseif paper then
		rest, lit, words = Palette.PAPER.CELL, Palette.PAPER.CELL_LIT, Palette.PAPER.TEXT
	end
	local made = Instance.new("TextButton")
	made.Name = name
	made.Position = position
	made.Size = size
	made.AutoButtonColor = false
	made.BackgroundColor3 = rest
	made.BackgroundTransparency = if paper then 0 else 0.1
	made.BorderSizePixel = 0
	made.Font = HudKit.STRONG
	made.TextSize = 13
	made.TextColor3 = words
	made.Text = text
	made.Parent = parent
	HudKit.corner(made, 4)
	HudKit.hairline(made, if paper then Palette.PAPER.EMBER else Palette.EMBER, 0)
	made.MouseEnter:Connect(function()
		made.BackgroundColor3 = lit
	end)
	made.MouseLeave:Connect(function()
		made.BackgroundColor3 = rest
	end)
	made.Activated:Connect(onPress)
	return made
end

function HudKit.tween(
	instance: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?
)
	TweenService:Create(
		instance,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		goal
	):Play()
end

function HudKit.screen(playerGui: Instance, name: string, order: number, inset: boolean): ScreenGui
	local made = Instance.new("ScreenGui")
	made.Name = name
	made.ResetOnSpawn = false
	made.IgnoreGuiInset = not inset
	made.DisplayOrder = order
	made.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	made.Parent = playerGui
	return made
end

return table.freeze(HudKit)
