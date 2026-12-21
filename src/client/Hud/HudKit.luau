--!strict
--[[
	What every HUD widget shares: the palette, the fonts, a few draw helpers, and the two types that make a widget
	(what the controller gives it, what it gives back). Presentation only: no state of its own, no connections, and
	nothing here reads the game.

	A widget is one file in Hud/Widgets: `build(host)` makes its frame through `host.register` (so the controller owns
	its place on screen and its removal) and returns a Widget whose `update` the controller calls once a frame with
	what the server published. A widget keeps its state in its own closure, so starting the HUD twice starts clean.
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local HudIcons = require("./HudIcons")
local HudImages = require(ReplicatedStorage.Shared.Config.HudImages)
local HudLayoutModel = require("./HudLayoutModel")
local HudShapes = require("./HudShapes")
local HudStyle = require("./HudStyle")
local Input = require("../Input")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

export type Ctx = {
	-- The local fighter, nil between lives.
	character: Model?,
	-- workspace:GetServerTimeNow(): the clock every published ReadyAt and Until value is on.
	serverNow: number,
	dt: number,
}

export type Widget = {
	update: (ctx: Ctx) -> (),
	-- Called before the HUD's frames are destroyed: let go of what the widget holds (a finger-held button).
	destroy: (() -> ())?,
}

export type Host = {
	-- The frame a widget draws in, and its CanvasGroup. The controller places it from the layout and destroys it.
	-- `onHide` is called when the layout hides the frame (a preset or an edit): let go of anything held through it.
	register: (id: HudLayoutModel.WidgetId, onHide: (() -> ())?) -> (Frame, CanvasGroup),
	controls: Input.Controls,
	-- Called with every well-formed CombatHappened event (Presentation.check has passed it), for the whole life of
	-- the HUD. The event is about anyone: compare `who` with the local character's CombatFighterId.
	onEvent: (handler: (event: Presentation.Event) -> ()) -> (),
	-- True while the layout editor is open. Every control is let go when it opens (the `onHide` of each widget), and a
	-- press does nothing until it closes (`bindControl` checks it).
	isEditing: () -> boolean,
}

local HudKit = {}

export type Binding = {
	-- Let go of every hold this control has (it is about to be hidden, or the layout editor opened).
	releaseAll: () -> (),
	-- Release, then stop listening. The widget calls it from its own destroy.
	destroy: () -> (),
}

function HudKit.corner(parent: Instance, radius: UDim): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = parent
	return corner
end

function HudKit.stroke(
	parent: Instance,
	color: Color3,
	thickness: number,
	transparency: number
): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

-- A finger or the primary mouse button going down: the two inputs a touch control and a drag handle answer to.
function HudKit.isPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch
		or input.UserInputType == Enum.UserInputType.MouseButton1
end

-- Make `button` hold `action` for as long as a finger or the mouse button is down on it, through the controls every
-- press shares (Input.start). The finger is the owner, so two fingers on one button release it when the last lifts
-- (Shared/HeldActions). Lifting ends the hold wherever the finger is by then: sliding off the button does not.
-- A press never counts while the layout editor is open (`host.isEditing`); `enabled` adds a reason of the widget's own.
function HudKit.bindControl(
	button: GuiButton,
	action: string,
	host: Host,
	enabled: (() -> boolean)?
): Binding
	local held: { [InputObject]: boolean } = {}
	local began = button.InputBegan:Connect(function(input: InputObject)
		-- No check for a hold already in `held`: a window that lost focus released every hold (Input.start) and may
		-- hand the same InputObject out again; pressing twice by one owner is a no-op in Shared/HeldActions.
		if not HudKit.isPress(input) or host.isEditing() or (enabled and not enabled()) then
			return
		end
		held[input] = true
		host.controls.press(action, input)
	end)
	local ended = UserInputService.InputEnded:Connect(function(input: InputObject)
		if held[input] then
			held[input] = nil
			host.controls.release(action, input)
		end
	end)
	local function releaseAll()
		for input in held do
			held[input] = nil
			host.controls.releaseOwner(input)
		end
	end
	-- Losing focus can swallow the InputEnded (alt-tab with a finger or the mouse down), and Input lets go of every
	-- hold then. Forget ours too, or the stale entry would swallow the next press of the same InputObject.
	local unfocused = UserInputService.WindowFocusReleased:Connect(releaseAll)
	return {
		releaseAll = releaseAll,
		destroy = function()
			releaseAll()
			began:Disconnect()
			ended:Disconnect()
			unfocused:Disconnect()
		end,
	}
end

-- The HUD's ScreenGui, once it exists: its real size is the screen the widgets have.
local area: ScreenGui? = nil

function HudKit.setArea(gui: ScreenGui?)
	area = gui
end

-- The pixels the HUD's ScreenGui has. It keeps Roblox's safe space (under the top bar, inside a notch), so its own
-- size is the truth; before it is laid out, the camera's viewport less the inset, and a placeholder before there is a
-- camera. Never zero.
function HudKit.viewport(): (number, number)
	local gui = area
	if gui and gui.AbsoluteSize.X > 1 and gui.AbsoluteSize.Y > 1 then
		return gui.AbsoluteSize.X, gui.AbsoluteSize.Y
	end
	local camera = workspace.CurrentCamera
	if camera then
		local topLeft, bottomRight = GuiService:GetGuiInset()
		return math.max(1, camera.ViewportSize.X - topLeft.X - bottomRight.X),
			math.max(1, camera.ViewportSize.Y - topLeft.Y - bottomRight.Y)
	end
	return 1920, 1080
end

-- The design tokens (Hud/HudStyle) as Roblox values. Widgets read colors and fonts only from here.
local function hex(value: string): Color3
	return Color3.fromHex(value)
end

HudKit.STYLE = table.freeze({
	BG = hex(HudStyle.COLOR.BG),
	SURFACE = hex(HudStyle.COLOR.SURFACE),
	LINE = hex(HudStyle.COLOR.LINE),
	TEXT = hex(HudStyle.COLOR.TEXT),
	MUTED = hex(HudStyle.COLOR.MUTED),
	INK = hex(HudStyle.COLOR.INK),
	DANGER = hex(HudStyle.COLOR.DANGER),
	ENERGY = hex(HudStyle.ENERGY),
	ENERGY_DEEP = hex(HudStyle.ENERGY_DEEP),
})

export type AccentColors = { base: Color3, deep: Color3, highlight: Color3, hot: Color3 }

-- The accent colors of an element (Fire's for an unknown one or nil).
function HudKit.accent(element: string?): AccentColors
	local accent = HudStyle.accent(element)
	return {
		base = hex(accent.base),
		deep = hex(accent.deep),
		highlight = hex(accent.highlight),
		hot = hex(accent.hot),
	}
end

-- Two families, both shipped with Roblox, both upright. Oswald (condensed) for every value: health, energy, seconds,
-- costs, the hit count. Builder Sans for every word: extra bold for events and titles, bold for labels.
local NUMBER_FAMILY = Font.fromEnum(Enum.Font.Oswald).Family
local TEXT_FAMILY = Font.fromEnum(Enum.Font.BuilderSans).Family
HudKit.FACE = table.freeze({
	NUMBER = Font.new(NUMBER_FAMILY, Enum.FontWeight.Bold, Enum.FontStyle.Normal),
	DISPLAY = Font.new(TEXT_FAMILY, Enum.FontWeight.ExtraBold, Enum.FontStyle.Normal),
	TITLE = Font.new(TEXT_FAMILY, Enum.FontWeight.ExtraBold, Enum.FontStyle.Normal),
	LABEL = Font.new(TEXT_FAMILY, Enum.FontWeight.Bold, Enum.FontStyle.Normal),
})

-- Give text that floats on the world (no surface behind it) its thin ink outline. Returns the label.
function HudKit.outline(label: TextLabel): TextLabel
	label.TextStrokeColor3 = HudKit.STYLE.INK
	label.TextStrokeTransparency = HudStyle.TEXT_STROKE
	return label
end

-- A text label with no box of its own.
function HudKit.text(
	parent: Instance,
	face: Font,
	size: number,
	color: Color3,
	alignX: Enum.TextXAlignment?
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.FontFace = face
	label.TextSize = size
	label.TextColor3 = color
	label.TextXAlignment = alignX or Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Text = ""
	label.Parent = parent
	return label
end

-- A "#RRGGBB" token as a Color3 (for the tokens HudKit.STYLE does not carry: HudStyle.HEALTH, FLAME_CORE, a mix).
function HudKit.color(value: string): Color3
	return hex(value)
end

-- A two-color blend across a frame (`rotation` in degrees, 0 left to right): a fill's light end, a flame's hot core.
-- Color, not glow: transparency stays the frame's own.
function HudKit.blend(frame: GuiObject, from: Color3, to: Color3, rotation: number?): UIGradient
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(from, to)
	gradient.Rotation = rotation or 0
	gradient.Parent = frame
	return gradient
end

-- A square turned 45 degrees, `side` pixels a side, centered on its Position (pips, status dots, gauge marks).
function HudKit.diamond(parent: Instance, side: number, color: Color3, name: string?): Frame
	local diamond = Instance.new("Frame")
	diamond.Name = name or "Diamond"
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.Size = UDim2.fromOffset(side, side)
	diamond.Rotation = 45
	diamond.BackgroundColor3 = color
	diamond.BorderSizePixel = 0
	diamond.Parent = parent
	return diamond
end

-- An off-white key chip with dark text ("1", "G", "R"). Its width follows the label; set Position yourself.
function HudKit.keycap(parent: Instance, label: string): Frame
	local size = HudStyle.SHAPE.KEYCAP
	local chip = Instance.new("Frame")
	chip.Name = "Keycap"
	chip.Size = UDim2.fromOffset(math.max(size, 7 * #label + 8), size)
	chip.BackgroundColor3 = HudKit.STYLE.TEXT
	chip.BorderSizePixel = 0
	chip.Parent = parent
	HudKit.corner(chip, UDim.new(0, 4))
	local text = HudKit.text(
		chip,
		HudKit.FACE.LABEL,
		HudStyle.TEXT.KEY,
		HudKit.STYLE.INK,
		Enum.TextXAlignment.Center
	)
	text.Size = UDim2.fromScale(1, 1)
	text.Text = label
	return chip
end

export type SlantLayer = {
	frame: Frame,
	-- Draw the stretch from `from` to `to` of the bar (fractions, 0 to 1).
	set: (from: number, to: number) -> (),
	-- Draw the stretch [left, left + span] in pixels along the bar.
	setPixels: (left: number, span: number) -> (),
}

export type SlantBar = {
	group: CanvasGroup,
	-- The usable length in pixels (the bar's width less its slant).
	span: number,
	-- A layer drawn over the ones before it.
	layer: (name: string, color: Color3, transparency: number?) -> SlantLayer,
}

-- A slanted bar `width` x `height` (pixels inside the widget, before its scale), leaning right by the style's slant:
-- a CanvasGroup that clips rotated frames to the bar's height (Hud/HudShapes has the geometry). Add a track, a ghost
-- and a fill as layers, or one layer per cell of a gauge.
function HudKit.slantBar(parent: Instance, width: number, height: number, name: string?): SlantBar
	local slant = height * HudStyle.SHAPE.SLANT_RATIO
	local group = Instance.new("CanvasGroup")
	group.Name = name or "SlantBar"
	group.Size = UDim2.fromOffset(width, height)
	group.BackgroundTransparency = 1
	group.BorderSizePixel = 0
	group.Parent = parent
	HudKit.corner(group, UDim.new(0, HudStyle.SHAPE.BAR_RADIUS))
	local span = HudShapes.span(width, slant)
	local function layer(layerName: string, color: Color3, transparency: number?): SlantLayer
		local frame = Instance.new("Frame")
		frame.Name = layerName
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.BackgroundColor3 = color
		frame.BackgroundTransparency = transparency or 0
		frame.BorderSizePixel = 0
		frame.Parent = group
		local function setPixels(left: number, length: number)
			local slab = HudShapes.slab(height, slant, left, length)
			frame.Visible = slab.width > 0
			frame.Position = UDim2.fromOffset(slab.x, slab.y)
			frame.Size = UDim2.fromOffset(slab.width, slab.height)
			frame.Rotation = slab.rotation
		end
		local function set(from: number, to: number)
			local a = math.clamp(from, 0, 1)
			local b = math.clamp(to, a, 1)
			setPixels(a * span, (b - a) * span)
		end
		set(0, 1)
		return { frame = frame, set = set, setPixels = setPixels }
	end
	return { group = group, span = span, layer = layer }
end

export type IconView = {
	frame: Frame,
	-- Recolor the "accent" shapes (a style change) and fade the whole icon (0 bright, 1 gone). `base` replaces the
	-- off-white and muted shapes' colors (ink on a lit button).
	paint: (accent: Color3, fade: number, base: Color3?) -> (),
}

-- The icon for `id`, `size` pixels square: its uploaded illustration (Config/HudImages) when there is one, else the
-- shapes in Hud/HudIcons drawn with frames.
function HudKit.icon(parent: Instance, id: string, size: number): IconView
	local image = HudImages.images[id]
	if image then
		return HudIcons.build(parent, image, size)
	end
	local box = Instance.new("Frame")
	box.Name = "Icon"
	box.Size = UDim2.fromOffset(size, size)
	box.BackgroundTransparency = 1
	box.Parent = parent
	local parts: { { shape: HudIcons.Shape, frame: Frame, stroke: UIStroke? } } = {}
	for _, shape in HudIcons.of(id) do
		local part = Instance.new("Frame")
		part.AnchorPoint = Vector2.new(0.5, 0.5)
		part.Position = UDim2.fromOffset(shape.x * size, shape.y * size)
		part.BorderSizePixel = 0
		if shape.kind == "disc" then
			HudKit.corner(part, UDim.new(0.5, 0))
		end
		local turned = shape.kind == "diamond" or shape.kind == "frame"
		local side = if turned then shape.w * size / math.sqrt(2) else 0
		part.Size = if turned
			then UDim2.fromOffset(side, side)
			else UDim2.fromOffset(shape.w * size, shape.h * size)
		part.Rotation = (shape.rotation or 0) + (if turned then 45 else 0)
		local stroke: UIStroke? = nil
		if shape.kind == "frame" or shape.kind == "ring" then
			part.BackgroundTransparency = 1
			stroke = HudKit.stroke(part, HudKit.STYLE.TEXT, math.max(1.5, size * 0.06), 0)
			if shape.kind == "ring" then
				HudKit.corner(part, UDim.new(0.5, 0))
			end
		end
		part.Parent = box
		table.insert(parts, { shape = shape, frame = part, stroke = stroke })
	end
	local function paint(accent: Color3, fade: number, base: Color3?)
		-- The accent's darker and lighter partners: a flame's skin and core. Warm hues go toward red and yellow,
		-- cool ones toward blue and cyan.
		local hue, saturation, value = accent:ToHSV()
		local warm = hue < 0.2 or hue > 0.9
		local deep = Color3.fromHSV((hue + (if warm then -0.055 else 0.06)) % 1, saturation, value)
		local hot = Color3.fromHSV((hue + (if warm then 0.065 else -0.04)) % 1, saturation * 0.6, 1)
		for _, part in parts do
			local tone = part.shape.tone
			local color = if tone == "accent"
				then accent
				elseif base then base
				elseif tone == "deep" then deep
				elseif tone == "hot" then hot
				elseif tone == "ink" then HudKit.STYLE.INK
				elseif tone == "muted" then HudKit.STYLE.MUTED
				else HudKit.STYLE.TEXT
			local stroke = part.stroke
			if stroke then
				stroke.Color = color
				stroke.Transparency = fade
			else
				part.frame.BackgroundColor3 = color
				part.frame.BackgroundTransparency = fade
			end
		end
	end
	paint(HudKit.accent(nil).base, 0)
	return { frame = box, paint = paint }
end

-- The face both dock meters share: a flat plate with the name at the left, the value at the right and one bar along
-- the bottom. `layout` fits it to the widget's box (the touch presets' boxes are about half as tall).
export type Meter = {
	plate: Frame,
	label: TextLabel,
	value: TextLabel,
	track: Frame,
	fill: Frame,
	layout: (width: number, height: number) -> (),
}

function HudKit.meter(parent: Instance): Meter
	local function bar(holder: Instance, name: string, color: Color3): Frame
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.BackgroundColor3 = color
		frame.BorderSizePixel = 0
		frame.Parent = holder
		HudKit.corner(frame, UDim.new(0, HudStyle.SHAPE.BAR_RADIUS))
		return frame
	end
	local plate = bar(parent, "Plate", HudKit.STYLE.SURFACE)
	plate.BackgroundTransparency = HudStyle.SURFACE_TRANSPARENCY
	plate.Size = UDim2.fromScale(1, 1)
	local corner = plate:FindFirstChildOfClass("UICorner")
	if corner then
		corner.CornerRadius = UDim.new(0, HudStyle.SHAPE.RADIUS)
	end
	local label = HudKit.text(plate, HudKit.FACE.LABEL, 13, HudKit.STYLE.TEXT)
	label.Name = "Label"
	local value =
		HudKit.text(plate, HudKit.FACE.NUMBER, 22, HudKit.STYLE.TEXT, Enum.TextXAlignment.Right)
	value.Name = "Value"
	value.RichText = true
	local track = bar(plate, "Track", HudKit.STYLE.LINE)
	track.BackgroundTransparency = HudStyle.TRACK_TRANSPARENCY
	local fill = bar(track, "Fill", HudKit.STYLE.TEXT)
	fill.ZIndex = 2
	local function layout(width: number, height: number)
		local roomy = height >= 40
		local pad, side, thick = 3, 6, 6
		if roomy then
			pad, side, thick = 6, 10, 8
		end
		local row = math.max(1, height - thick - 2 * pad)
		label.TextSize = if roomy then 13 else 10
		value.TextSize = if roomy then 22 else 13
		for _, text in { label, value } do
			text.Position = UDim2.fromOffset(side, pad - 1)
			text.Size = UDim2.fromOffset(math.max(1, width - 2 * side), row)
		end
		track.Position = UDim2.fromOffset(side, height - pad - thick)
		track.Size = UDim2.fromOffset(math.max(1, width - 2 * side), thick)
	end
	return {
		plate = plate,
		label = label,
		value = value,
		track = track,
		fill = fill,
		layout = layout,
	}
end

return HudKit
