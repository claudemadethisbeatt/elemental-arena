--!strict
--[[
	The layout editor: a LAYOUT chip that opens a settings panel where the player picks a preset, sets the selected
	widget's scale and opacity, hides or shows it, and resets one widget or all of them. Dragging a widget is the
	controller's (its handle is on the widget's own frame); this draws the chip, the panel, and the name tag and hot
	outline over the selected widget, and reads and writes the layout through the Session the controller gives it, so
	every change passes the model's clamp.

	The panel docks to the side away from the selected widget (LayoutEditorModel.panelSide) and scrolls when the
	screen is shorter than its content. The editor's accent is Fire's whatever the style: it is a settings screen,
	not part of a fighter. It is the one solid plate of the HUD (a settings screen needs a calm backing); its buttons
	are slanted chips: the primary action filled with the accent's gradient, the current choice lit off-white, the
	rest outlined in the accent on wine.

	Presentation only: it moves no fighter and sends nothing. Cut from Developer 2's editor: the key-rebind row (keys
	belong to Input), the profile drawer, the TAGS chip, and every sound.

	shortcut: edits are lost on rejoin; HudLayoutModel.serialize exists, nothing saves it yet
]]

local HudKit = require("../HudKit")
local HudLayoutModel = require("../HudLayoutModel")
local HudStyle = require("../HudStyle")
local LayoutEditorModel = require("../LayoutEditorModel")

local STYLE = HudKit.STYLE
local FACE = HudKit.FACE
local TEXT = HudStyle.TEXT
local SHAPE = HudStyle.SHAPE
local ACCENT = HudKit.accent(nil)

-- Panel geometry in pixels (the ScreenGui is not scaled). Every control is ROW tall: a thumb's target.
local PANEL_WIDTH = 280
local MARGIN = 10
local PAD = 10
local ROW = 32
local GAP = 6
local CELL_GAP = 4
local LABEL_WIDTH = 92
-- The small label's share of a stepper's label column; its value takes the rest.
local STEPPER_LABEL = 48
-- A slanted chip loses SLANT_RATIO of its height to its leaning ends, so the small square buttons are wider than tall.
local STEP_WIDTH = 40
local BAR_HEIGHT = 8
local ZINDEX = 30
-- Two resets side by side, then DONE across the panel under them: the primary action is the biggest target.
local FOOTER_HEIGHT = 2 * ROW + GAP

-- A chip's slanted ends lean by this angle; its outline is HAIRLINE thick measured across the slant.
local SLANT_ANGLE = math.atan(SHAPE.SLANT_RATIO)
local EDGE = SHAPE.HAIRLINE / math.cos(SLANT_ANGLE)
local FIRE_GRADIENT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, ACCENT.deep),
	ColorSequenceKeypoint.new(0.5, ACCENT.base),
	ColorSequenceKeypoint.new(1, ACCENT.highlight),
})

-- What the controller lends the editor. The layout is read through a function because a preset replaces it.
export type Session = {
	-- The ScreenGui the chip and the panel sit in.
	gui: ScreenGui,
	-- The preset the HUD started with; RESET goes back to it.
	devicePreset: HudLayoutModel.PresetName,
	layout: () -> HudLayoutModel.LayoutState,
	selected: () -> HudLayoutModel.WidgetId,
	-- Select a widget without touching it (the panel may cover it on a small screen). Ignored during a drag.
	select: (id: HudLayoutModel.WidgetId) -> (),
	-- Open or close the editor. Opening lets go of every held control first.
	setEditing: (editing: boolean) -> (),
	-- The editor changed the layout (`replacement` when it built a whole new one): place every widget again.
	commit: (replacement: HudLayoutModel.LayoutState?) -> (),
	-- Called after any change of the layout, the selection, the editing state or the screen.
	onChange: (handler: () -> ()) -> (),
}

local LayoutEditor = {}

-- Primary: filled with the accent's gradient, ink text (DONE, the LAYOUT chip). Lit: off-white, ink text (the
-- current preset, a shown widget). Secondary: wine outlined in the accent. Bare: no chip, muted text (a row that
-- only informs). Each kind differs by fill as well as by color.
type ChipKind = "Primary" | "Lit" | "Secondary" | "Bare"
type Chip = { button: TextButton, label: TextLabel, setKind: (kind: ChipKind) -> () }

local function line(parent: Instance, x: number, y: number, width: number): Frame
	local frame = Instance.new("Frame")
	frame.Position = UDim2.fromOffset(x, y)
	frame.Size = UDim2.fromOffset(width, SHAPE.HAIRLINE)
	frame.BackgroundColor3 = ACCENT.base
	frame.BorderSizePixel = 0
	frame.ZIndex = 2
	frame.Parent = parent
	return frame
end

-- A slanted chip `width` x `height`. The shape is a slanted bar (HudKit.slantBar): a full layer that is the fill or
-- the outline, a body inset by the outline's width, and two hairlines for the flat top and bottom edges.
local function chip(
	parent: Instance,
	text: string,
	width: number,
	height: number,
	kind: ChipKind,
	onClick: () -> ()
): Chip
	local control = Instance.new("TextButton")
	control.Size = UDim2.fromOffset(width, height)
	control.BackgroundTransparency = 1
	control.BorderSizePixel = 0
	control.AutoButtonColor = false
	control.Text = ""
	control.Parent = parent
	control.MouseButton1Click:Connect(onClick)

	local bar = HudKit.slantBar(control, width, height, "Shape")
	local edge = bar.layer("Edge", ACCENT.base)
	local body = bar.layer("Body", STYLE.SURFACE)
	body.setPixels(EDGE, bar.span - 2 * EDGE)
	local slant = height * SHAPE.SLANT_RATIO
	local top = line(bar.group, slant, 0, width - slant)
	local bottom = line(bar.group, 0, height - SHAPE.HAIRLINE, width - slant)
	-- Turned against the layer's own lean, so the gradient runs left to right on screen.
	local gradient = Instance.new("UIGradient")
	gradient.Color = FIRE_GRADIENT
	gradient.Rotation = -math.deg(SLANT_ANGLE)
	gradient.Parent = edge.frame

	local label =
		HudKit.text(control, FACE.LABEL, TEXT.BODY, STYLE.TEXT, Enum.TextXAlignment.Center)
	label.Size = UDim2.fromScale(1, 1)
	label.ZIndex = 2
	label.Text = text

	local shown: ChipKind? = nil
	local function setKind(new: ChipKind)
		if new == shown then
			return
		end
		shown = new
		local filled = new == "Primary" or new == "Lit"
		bar.group.Visible = new ~= "Bare"
		gradient.Enabled = new == "Primary"
		edge.frame.BackgroundColor3 = if new == "Primary"
			then Color3.new(1, 1, 1)
			elseif new == "Lit" then STYLE.TEXT
			else ACCENT.base
		body.frame.Visible = not filled
		top.Visible = not filled
		bottom.Visible = not filled
		label.TextColor3 = if filled
			then STYLE.INK
			elseif new == "Bare" then STYLE.MUTED
			else STYLE.TEXT
	end
	setKind(kind)
	return { button = control, label = label, setKind = setKind }
end

local function sectionLabel(parent: Instance, text: string): TextLabel
	local label = HudKit.text(parent, FACE.LABEL, TEXT.LABEL, STYLE.MUTED)
	label.Text = text
	return label
end

-- A stepper row: a small label and its value on the left, then "-", a slanted bar of where the value sits, "+".
type Stepper = { row: Frame, readout: TextLabel, fill: HudKit.SlantLayer, shown: number }

local function stepper(
	parent: Instance,
	width: number,
	name: string,
	onStep: (direction: number) -> ()
): Stepper
	local row = Instance.new("Frame")
	row.Size = UDim2.fromOffset(width, ROW)
	row.BackgroundTransparency = 1
	row.Parent = parent
	local label = sectionLabel(row, name)
	label.Size = UDim2.fromOffset(STEPPER_LABEL, ROW)
	local readout = HudKit.text(row, FACE.NUMBER, TEXT.TITLE + 2, STYLE.TEXT)
	readout.Position = UDim2.fromOffset(STEPPER_LABEL, 0)
	readout.Size = UDim2.fromOffset(LABEL_WIDTH - STEPPER_LABEL, ROW)
	local minus = chip(row, "-", STEP_WIDTH, ROW, "Secondary", function()
		onStep(-1)
	end)
	minus.button.Position = UDim2.fromOffset(LABEL_WIDTH, 0)
	local plus = chip(row, "+", STEP_WIDTH, ROW, "Secondary", function()
		onStep(1)
	end)
	plus.button.Position = UDim2.fromOffset(width - STEP_WIDTH, 0)
	local barWidth = width - LABEL_WIDTH - 2 * STEP_WIDTH - 2 * GAP
	local bar = HudKit.slantBar(row, barWidth, BAR_HEIGHT, "Bar")
	bar.group.Position = UDim2.fromOffset(LABEL_WIDTH + STEP_WIDTH + GAP, (ROW - BAR_HEIGHT) / 2)
	bar.layer("Track", STYLE.LINE)
	local fill = bar.layer("Fill", Color3.new(1, 1, 1))
	HudKit.blend(fill.frame, ACCENT.base, ACCENT.highlight, -math.deg(SLANT_ANGLE))
	return { row = row, readout = readout, fill = fill, shown = -1 }
end

-- Redraw a stepper's bar only when its value moved: the bar is a CanvasGroup, which re-renders on any change.
local function showFraction(step: Stepper, value: number)
	if value ~= step.shown then
		step.shown = value
		step.fill.set(0, value)
	end
end

function LayoutEditor.build(host: HudKit.Host, session: Session)
	-- The chip: a slanted gradient chip, placed where it covers no widget.
	local toggle = chip(
		session.gui,
		"LAYOUT",
		LayoutEditorModel.CHIP_WIDTH,
		LayoutEditorModel.CHIP_HEIGHT,
		"Primary",
		function()
			session.setEditing(true)
		end
	)
	toggle.button.Name = "LayoutEditorToggle"
	toggle.button.ZIndex = ZINDEX
	toggle.label.FontFace = FACE.TITLE

	-- The selected widget's outline, in the accent's hottest color over the controller's own. Not Active, so a press
	-- on it reaches the drag handle.
	local selection = Instance.new("Frame")
	selection.Name = "LayoutEditorSelection"
	selection.BackgroundTransparency = 1
	selection.ZIndex = ZINDEX
	selection.Visible = false
	selection.Parent = session.gui
	HudKit.stroke(selection, ACCENT.hot, SHAPE.RULE, 0)

	-- The selected widget's name, just above its outline. Not Active, so a press on it reaches the drag handle.
	local tag =
		HudKit.text(session.gui, FACE.LABEL, TEXT.LABEL, STYLE.INK, Enum.TextXAlignment.Center)
	tag.Name = "LayoutEditorTag"
	tag.BackgroundTransparency = 0
	tag.BackgroundColor3 = ACCENT.hot
	tag.AutomaticSize = Enum.AutomaticSize.X
	tag.Size = UDim2.fromOffset(0, 16)
	tag.ZIndex = ZINDEX
	tag.Visible = false
	local tagPadding = Instance.new("UIPadding")
	tagPadding.PaddingLeft = UDim.new(0, HudStyle.SPACE.S)
	tagPadding.PaddingRight = UDim.new(0, HudStyle.SPACE.S)
	tagPadding.Parent = tag

	-- Active, so a press on a gap in the panel never reaches a drag handle beneath it. The plate's color and
	-- transparency (HudKit.plate's), on a ScrollingFrame so a short screen scrolls it.
	local panel = Instance.new("ScrollingFrame")
	panel.Name = "LayoutEditorPanel"
	panel.BackgroundColor3 = STYLE.BG
	panel.BackgroundTransparency = HudStyle.PLATE_TRANSPARENCY
	panel.BorderSizePixel = 0
	panel.Active = true
	panel.Visible = false
	panel.ZIndex = ZINDEX
	panel.ScrollingDirection = Enum.ScrollingDirection.Y
	panel.ScrollBarThickness = 3
	panel.ScrollBarImageColor3 = ACCENT.base
	panel.Parent = session.gui

	-- The accent's rule along the top: the panel belongs to the same family as the ability strip.
	local rule = Instance.new("Frame")
	rule.Name = "Rule"
	rule.Size = UDim2.fromOffset(PANEL_WIDTH, SHAPE.RULE)
	rule.BackgroundColor3 = Color3.new(1, 1, 1)
	rule.BorderSizePixel = 0
	rule.Parent = panel
	local ruleGradient = Instance.new("UIGradient")
	ruleGradient.Color = FIRE_GRADIENT
	ruleGradient.Parent = rule

	local inner = PANEL_WIDTH - 2 * PAD

	local title = HudKit.text(panel, FACE.TITLE, TEXT.TITLE, STYLE.TEXT)
	title.Text = "HUD LAYOUT"
	title.Position = UDim2.fromOffset(PAD, PAD)
	title.Size = UDim2.fromOffset(inner, 18)
	local widgetName = HudKit.text(panel, FACE.TITLE, TEXT.BODY, ACCENT.highlight)
	widgetName.Position = UDim2.fromOffset(PAD, PAD + 20)
	widgetName.Size = UDim2.fromOffset(inner - 2 * STEP_WIDTH - CELL_GAP, 14)
	-- Step through the widgets: the only way to reach one the panel covers on a small phone.
	for index, step in { -1, 1 } do
		local picker = chip(
			panel,
			if step < 0 then "<" else ">",
			STEP_WIDTH,
			ROW,
			"Secondary",
			function()
				session.select(LayoutEditorModel.cycle(session.selected(), step))
			end
		)
		picker.button.Name = if step < 0 then "PreviousWidget" else "NextWidget"
		picker.button.Position =
			UDim2.fromOffset(PAD + inner - (3 - index) * STEP_WIDTH - (2 - index) * CELL_GAP, PAD)
	end

	local presetLabel = sectionLabel(panel, "PRESET")
	presetLabel.Position = UDim2.fromOffset(PAD, PAD + 44)
	presetLabel.Size = UDim2.fromOffset(inner, 14)

	local presetTop = PAD + 62
	local presetFrame = Instance.new("Frame")
	presetFrame.Position = UDim2.fromOffset(PAD, presetTop)
	presetFrame.BackgroundTransparency = 1
	presetFrame.Parent = panel
	-- The grid skips hidden cells, so the presets this screen does not offer leave no gap. Cells are in pixels: a
	-- chip's shape is drawn for its size.
	local cellWidth = (inner - CELL_GAP) / 2
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(cellWidth, ROW)
	grid.CellPadding = UDim2.fromOffset(CELL_GAP, CELL_GAP)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = presetFrame

	local presetChips: { [string]: Chip } = {}
	for order, name in LayoutEditorModel.PRESET_BUTTONS do
		local preset = chip(
			presetFrame,
			LayoutEditorModel.PRESET_NAMES[name],
			cellWidth,
			ROW,
			"Secondary",
			function()
				local width, height = HudKit.viewport()
				local replacement =
					LayoutEditorModel.applyPreset(session.layout(), name, width, height)
				if replacement then
					session.commit(replacement)
				end
			end
		)
		preset.button.Name = "Preset_" .. name
		preset.button.LayoutOrder = order
		presetChips[name] = preset
	end

	local function edit(change: (
		state: HudLayoutModel.LayoutState,
		id: string,
		width: number,
		height: number
	) -> boolean)
		local width, height = HudKit.viewport()
		change(session.layout(), session.selected(), width, height)
		session.commit()
	end

	local scale = stepper(panel, inner, "SCALE", function(direction)
		edit(function(state, id, width, height)
			return LayoutEditorModel.stepScale(state, id, direction, width, height)
		end)
	end)
	local opacity = stepper(panel, inner, "OPACITY", function(direction)
		edit(function(state, id, width, height)
			return LayoutEditorModel.stepOpacity(state, id, direction, width, height)
		end)
	end)

	-- Health, abilities and the meters are essential: the row says so and a press does nothing for them.
	local visibilityRow = Instance.new("Frame")
	visibilityRow.Size = UDim2.fromOffset(inner, ROW)
	visibilityRow.BackgroundTransparency = 1
	visibilityRow.Parent = panel
	local visibilityLabel = sectionLabel(visibilityRow, "VISIBLE")
	visibilityLabel.Size = UDim2.fromOffset(LABEL_WIDTH, ROW)
	local visibility = chip(visibilityRow, "", inner - LABEL_WIDTH, ROW, "Secondary", function()
		edit(LayoutEditorModel.toggleVisible)
	end)
	visibility.button.Position = UDim2.fromOffset(LABEL_WIDTH, 0)

	local footer = Instance.new("Frame")
	footer.Size = UDim2.fromOffset(inner, FOOTER_HEIGHT)
	footer.BackgroundTransparency = 1
	footer.Parent = panel
	local resetWidth = (inner - GAP) / 2
	local resetSelected = chip(footer, "RESET WIDGET", resetWidth, ROW, "Secondary", function()
		LayoutEditorModel.resetWidget(session.layout(), session.selected(), session.devicePreset)
		session.commit()
	end)
	local resetAll = chip(footer, "RESET ALL", resetWidth, ROW, "Secondary", function()
		session.commit(LayoutEditorModel.resetAll(session.layout(), session.devicePreset))
	end)
	resetAll.button.Position = UDim2.fromOffset(resetWidth + GAP, 0)
	local done = chip(footer, "DONE", inner, ROW, "Primary", function()
		session.setEditing(false)
	end)
	done.button.Position = UDim2.fromOffset(0, ROW + GAP)
	done.label.FontFace = FACE.TITLE
	done.label.TextSize = TEXT.TITLE
	resetSelected.button.Name = "ResetWidget"
	resetAll.button.Name = "ResetAll"
	done.button.Name = "Done"

	-- Stack the rows under the presets and size the panel; only when the preset count, the side or the screen moved.
	local placed = { count = -1, side = "", width = -1, height = -1 }
	local function placePanel(
		presetCount: number,
		side: "Left" | "Right",
		width: number,
		height: number
	)
		if
			presetCount == placed.count
			and side == placed.side
			and width == placed.width
			and height == placed.height
		then
			return
		end
		placed.count, placed.side, placed.width, placed.height = presetCount, side, width, height
		local rows = math.ceil(presetCount / 2)
		local presetHeight = math.max(0, rows * ROW + (rows - 1) * CELL_GAP)
		presetFrame.Size = UDim2.fromOffset(inner, presetHeight)
		local y = presetTop + presetHeight + PAD
		for _, row in { scale.row, opacity.row, visibilityRow } do
			row.Position = UDim2.fromOffset(PAD, y)
			y += ROW + GAP
		end
		footer.Position = UDim2.fromOffset(PAD, y - GAP + PAD)
		local content = y - GAP + PAD + FOOTER_HEIGHT + PAD
		panel.CanvasSize = UDim2.fromOffset(0, content)
		panel.Size = UDim2.fromOffset(PANEL_WIDTH, math.min(content, height - 2 * MARGIN))
		local x = if side == "Left" then MARGIN else width - MARGIN - PANEL_WIDTH
		panel.Position = UDim2.fromOffset(x, MARGIN)
	end

	local function refresh()
		local editing = host.isEditing()
		toggle.button.Visible = not editing
		panel.Visible = editing
		tag.Visible = editing
		selection.Visible = editing
		local state = session.layout()
		local width, height = HudKit.viewport()
		if not editing then
			-- Placed where the layout leaves room, again whenever the layout or the screen changes.
			local x, y = LayoutEditorModel.chipPosition(state, width, height)
			toggle.button.Position = UDim2.fromOffset(x, y)
			return
		end
		local id = session.selected()
		local widget = state.widgets[id]
		local name = LayoutEditorModel.WIDGET_NAMES[id]
		widgetName.Text = string.upper(name)
		presetLabel.Text = if state.preset == "Custom" then "PRESET  ·  CUSTOM" else "PRESET"

		-- Above the outline, or just under the widget's top edge when there is no room above it.
		local box = LayoutEditorModel.widgetBox(state, id, width, height)
		tag.Text = string.upper(name)
		tag.Position = UDim2.fromOffset(box.l - 2, if box.t >= 20 then box.t - 20 else box.t + 4)
		selection.Position = UDim2.fromOffset(box.l, box.t)
		selection.Size = UDim2.fromOffset(box.r - box.l, box.b - box.t)

		scale.readout.Text = LayoutEditorModel.scaleText(widget)
		opacity.readout.Text = LayoutEditorModel.opacityText(widget)
		showFraction(scale, LayoutEditorModel.scaleFraction(widget))
		showFraction(opacity, LayoutEditorModel.opacityFraction(widget))

		visibility.label.Text = LayoutEditorModel.visibilityText(widget)
		visibility.setKind(
			if widget.essential then "Bare" elseif widget.visible then "Lit" else "Secondary"
		)

		local count = 0
		for presetName, preset in presetChips do
			local offered = LayoutEditorModel.offered(presetName, width, height)
			preset.button.Visible = offered
			count += if offered then 1 else 0
			preset.setKind(if presetName == state.preset then "Lit" else "Secondary")
		end
		placePanel(count, LayoutEditorModel.panelSide(state, id, width, height), width, height)
	end
	session.onChange(refresh)
	refresh()
end

return LayoutEditor
