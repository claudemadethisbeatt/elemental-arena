--!strict
--[[
	The layout editor: a LAYOUT chip that opens a settings panel where the player picks a preset, sets the selected
	widget's scale and opacity, hides or shows it, and resets one widget or all of them. Dragging a widget is the
	controller's (its handle is on the widget's own frame); this draws the chip, the panel and the name tag over the
	selected widget, and reads and writes the layout through the Session the controller gives it, so every change
	passes the model's clamp.

	The panel docks to the side away from the selected widget (LayoutEditorModel.panelSide) and scrolls when the
	screen is shorter than its content. The editor's accent is Fire's whatever the style: it is a settings screen,
	not part of a fighter.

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
local ACCENT = HudKit.accent(nil)

-- Panel geometry in pixels (the ScreenGui is not scaled). Every control is ROW tall: a thumb's target.
local PANEL_WIDTH = 280
local MARGIN = 10
local PAD = 10
local ROW = 32
local GAP = 6
local CELL_GAP = 4
local LABEL_WIDTH = 92
local BAR_HEIGHT = 8
local ZINDEX = 30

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

-- A flat square button: charcoal with off-white text unless the caller paints it.
local function button(parent: Instance, text: string, onClick: () -> ()): TextButton
	local control = Instance.new("TextButton")
	control.Size = UDim2.fromOffset(ROW, ROW)
	control.BackgroundColor3 = STYLE.SURFACE
	control.BorderSizePixel = 0
	control.TextColor3 = STYLE.TEXT
	control.FontFace = FACE.LABEL
	control.TextSize = TEXT.BODY
	control.Text = text
	control.AutoButtonColor = true
	control.Parent = parent
	control.MouseButton1Click:Connect(onClick)
	return control
end

-- The secondary look: charcoal with a hairline edge.
local function secondary(parent: Instance, text: string, onClick: () -> ()): TextButton
	local control = button(parent, text, onClick)
	HudKit.stroke(control, STYLE.LINE, HudStyle.SHAPE.HAIRLINE, 0)
	return control
end

local function sectionLabel(parent: Instance, text: string): TextLabel
	local label = HudKit.text(parent, FACE.LABEL, TEXT.LABEL, STYLE.MUTED)
	label.Text = text
	return label
end

-- A stepper row: the readout on the left, then "-", a slanted bar of where the value sits, "+".
type Stepper = { row: Frame, readout: TextLabel, fill: HudKit.SlantLayer, shown: number }

local function stepper(parent: Instance, width: number, onStep: (direction: number) -> ()): Stepper
	local row = Instance.new("Frame")
	row.Size = UDim2.fromOffset(width, ROW)
	row.BackgroundTransparency = 1
	row.Parent = parent
	local readout = HudKit.text(row, FACE.LABEL, TEXT.BODY, STYLE.TEXT)
	readout.Size = UDim2.fromOffset(LABEL_WIDTH, ROW)
	local minus = secondary(row, "-", function()
		onStep(-1)
	end)
	minus.Position = UDim2.fromOffset(LABEL_WIDTH, 0)
	local plus = secondary(row, "+", function()
		onStep(1)
	end)
	plus.Position = UDim2.fromOffset(width - ROW, 0)
	local barWidth = width - LABEL_WIDTH - 2 * ROW - 2 * GAP
	local bar = HudKit.slantBar(row, barWidth, BAR_HEIGHT, "Bar")
	bar.group.Position = UDim2.fromOffset(LABEL_WIDTH + ROW + GAP, (ROW - BAR_HEIGHT) / 2)
	bar.layer("Track", STYLE.SURFACE)
	local fill = bar.layer("Fill", STYLE.TEXT)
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
	-- The chip: a small charcoal plate with an accent edge, placed where it covers no widget.
	local toggle = Instance.new("TextButton")
	toggle.Name = "LayoutEditorToggle"
	toggle.Size = UDim2.fromOffset(LayoutEditorModel.CHIP_WIDTH, LayoutEditorModel.CHIP_HEIGHT)
	toggle.BackgroundColor3 = STYLE.BG
	toggle.BackgroundTransparency = HudStyle.PLATE_TRANSPARENCY
	toggle.BorderSizePixel = 0
	toggle.AutoButtonColor = true
	toggle.FontFace = FACE.LABEL
	toggle.TextSize = TEXT.BODY
	toggle.TextColor3 = STYLE.TEXT
	toggle.Text = "LAYOUT"
	toggle.ZIndex = ZINDEX
	toggle.Parent = session.gui
	local edge = Instance.new("Frame")
	edge.Name = "Edge"
	edge.Size = UDim2.new(0, HudStyle.SHAPE.RULE, 1, 0)
	edge.BackgroundColor3 = ACCENT.base
	edge.BorderSizePixel = 0
	edge.Parent = toggle
	toggle.MouseButton1Click:Connect(function()
		session.setEditing(true)
	end)

	-- The selected widget's name, just above its outline. Not Active, so a press on it reaches the drag handle.
	local tag =
		HudKit.text(session.gui, FACE.LABEL, TEXT.LABEL, STYLE.INK, Enum.TextXAlignment.Center)
	tag.Name = "LayoutEditorTag"
	tag.BackgroundTransparency = 0
	tag.BackgroundColor3 = STYLE.TEXT
	tag.AutomaticSize = Enum.AutomaticSize.X
	tag.Size = UDim2.fromOffset(0, 16)
	tag.ZIndex = ZINDEX
	tag.Visible = false
	local tagPadding = Instance.new("UIPadding")
	tagPadding.PaddingLeft = UDim.new(0, HudStyle.SPACE.S)
	tagPadding.PaddingRight = UDim.new(0, HudStyle.SPACE.S)
	tagPadding.Parent = tag

	-- Active, so a press on a gap in the panel never reaches a drag handle beneath it.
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
	panel.ScrollBarImageColor3 = STYLE.LINE
	panel.Parent = session.gui

	local inner = PANEL_WIDTH - 2 * PAD

	local title = HudKit.text(panel, FACE.TITLE, TEXT.TITLE, STYLE.TEXT)
	title.Text = "HUD LAYOUT"
	title.Position = UDim2.fromOffset(PAD, PAD)
	title.Size = UDim2.fromOffset(inner, 18)
	local widgetName = HudKit.text(panel, FACE.LABEL, TEXT.BODY, STYLE.MUTED)
	widgetName.Position = UDim2.fromOffset(PAD, PAD + 20)
	widgetName.Size = UDim2.fromOffset(inner - 2 * ROW - CELL_GAP, 14)
	-- Step through the widgets: the only way to reach one the panel covers on a small phone.
	for index, step in { -1, 1 } do
		local picker = button(panel, if step < 0 then "<" else ">", function()
			session.select(LayoutEditorModel.cycle(session.selected(), step))
		end)
		picker.Name = if step < 0 then "PreviousWidget" else "NextWidget"
		picker.Position =
			UDim2.fromOffset(PAD + inner - (3 - index) * ROW - (2 - index) * CELL_GAP, PAD)
	end

	local presetLabel = sectionLabel(panel, "PRESET")
	presetLabel.Position = UDim2.fromOffset(PAD, PAD + 44)
	presetLabel.Size = UDim2.fromOffset(inner, 14)

	local presetTop = PAD + 62
	local presetFrame = Instance.new("Frame")
	presetFrame.Position = UDim2.fromOffset(PAD, presetTop)
	presetFrame.BackgroundTransparency = 1
	presetFrame.Parent = panel
	-- The grid skips hidden cells, so the presets this screen does not offer leave no gap.
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0.5, -CELL_GAP / 2, 0, ROW)
	grid.CellPadding = UDim2.fromOffset(CELL_GAP, CELL_GAP)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = presetFrame

	local presetButtons: { [string]: TextButton } = {}
	for order, name in LayoutEditorModel.PRESET_BUTTONS do
		local preset = button(presetFrame, LayoutEditorModel.PRESET_NAMES[name], function()
			local width, height = HudKit.viewport()
			local replacement = LayoutEditorModel.applyPreset(session.layout(), name, width, height)
			if replacement then
				session.commit(replacement)
			end
		end)
		preset.Name = "Preset_" .. name
		preset.LayoutOrder = order
		preset.TextXAlignment = Enum.TextXAlignment.Left
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0, HudStyle.SPACE.M)
		padding.Parent = preset
		presetButtons[name] = preset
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

	local scale = stepper(panel, inner, function(direction)
		edit(function(state, id, width, height)
			return LayoutEditorModel.stepScale(state, id, direction, width, height)
		end)
	end)
	local opacity = stepper(panel, inner, function(direction)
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
	local visibility = button(visibilityRow, "", function()
		edit(LayoutEditorModel.toggleVisible)
	end)
	visibility.Position = UDim2.fromOffset(LABEL_WIDTH, 0)
	visibility.Size = UDim2.fromOffset(inner - LABEL_WIDTH, ROW)

	local footer = Instance.new("Frame")
	footer.Size = UDim2.fromOffset(inner, ROW)
	footer.BackgroundTransparency = 1
	footer.Parent = panel
	local footerWidth = (inner - 2 * GAP) / 3
	local resetSelected = secondary(footer, "RESET WIDGET", function()
		LayoutEditorModel.resetWidget(session.layout(), session.selected(), session.devicePreset)
		session.commit()
	end)
	local resetAll = secondary(footer, "RESET ALL", function()
		session.commit(LayoutEditorModel.resetAll(session.layout(), session.devicePreset))
	end)
	local done = button(footer, "DONE", function()
		session.setEditing(false)
	end)
	done.BackgroundColor3 = ACCENT.base
	done.TextColor3 = STYLE.INK
	for index, control in { resetSelected, resetAll, done } do
		control.Size = UDim2.fromOffset(footerWidth, ROW)
		control.Position = UDim2.fromOffset((index - 1) * (footerWidth + GAP), 0)
	end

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
		local content = y - GAP + PAD + ROW + PAD
		panel.CanvasSize = UDim2.fromOffset(0, content)
		panel.Size = UDim2.fromOffset(PANEL_WIDTH, math.min(content, height - 2 * MARGIN))
		local x = if side == "Left" then MARGIN else width - MARGIN - PANEL_WIDTH
		panel.Position = UDim2.fromOffset(x, MARGIN)
	end

	local function refresh()
		local editing = host.isEditing()
		toggle.Visible = not editing
		panel.Visible = editing
		tag.Visible = editing
		local state = session.layout()
		local width, height = HudKit.viewport()
		if not editing then
			-- Placed where the layout leaves room, again whenever the layout or the screen changes.
			local x, y = LayoutEditorModel.chipPosition(state, width, height)
			toggle.Position = UDim2.fromOffset(x, y)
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

		scale.readout.Text = LayoutEditorModel.scaleText(widget)
		opacity.readout.Text = LayoutEditorModel.opacityText(widget)
		showFraction(scale, LayoutEditorModel.scaleFraction(widget))
		showFraction(opacity, LayoutEditorModel.opacityFraction(widget))

		visibility.Text = LayoutEditorModel.visibilityText(widget)
		local lit = widget.visible and not widget.essential
		visibility.AutoButtonColor = not widget.essential
		visibility.BackgroundTransparency = if widget.essential then 1 else 0
		visibility.BackgroundColor3 = if lit then STYLE.TEXT else STYLE.SURFACE
		visibility.TextColor3 = if lit
			then STYLE.INK
			elseif widget.essential then STYLE.MUTED
			else STYLE.TEXT

		local count = 0
		for presetName, preset in presetButtons do
			local offered = LayoutEditorModel.offered(presetName, width, height)
			preset.Visible = offered
			count += if offered then 1 else 0
			local current = presetName == state.preset
			preset.BackgroundColor3 = if current then STYLE.TEXT else STYLE.SURFACE
			preset.TextColor3 = if current then STYLE.INK else STYLE.TEXT
		end
		placePanel(count, LayoutEditorModel.panelSide(state, id, width, height), width, height)
	end
	session.onChange(refresh)
	refresh()
end

return LayoutEditor
