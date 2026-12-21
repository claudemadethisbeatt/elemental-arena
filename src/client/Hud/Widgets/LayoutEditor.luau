--!strict
--[[
	The layout editor: a LAYOUT chip that opens a drawer where the player picks a preset, sets the selected widget's
	scale and opacity, hides or shows it, and resets one widget or all of them. Dragging a widget is the controller's
	(its handle is on the widget's own frame); this draws the chip and the drawer and reads and writes the layout
	through the Session the controller gives it, so every change passes the model's clamp.

	Presentation only: it moves no fighter and sends nothing. Cut from Developer 2's editor: the key-rebind row (keys
	belong to Input), the profile drawer, the TAGS chip, and every sound.

	shortcut: edits are lost on rejoin; HudLayoutModel.serialize exists, nothing saves it yet
]]

local HudKit = require("../HudKit")
local HudLayoutModel = require("../HudLayoutModel")
local HudTheme = require("../HudTheme")
local LayoutEditorModel = require("../LayoutEditorModel")

local COLOR = HudKit.COLOR
local FONT = HudKit.FONT
local CONTROL_CORNER = UDim.new(0, 8)

-- What the controller lends the editor. The layout is read through a function because a preset replaces it.
export type Session = {
	-- The ScreenGui the chip and the drawer sit in.
	gui: ScreenGui,
	-- The preset the HUD started with; RESET goes back to it.
	devicePreset: HudLayoutModel.PresetName,
	layout: () -> HudLayoutModel.LayoutState,
	selected: () -> HudLayoutModel.WidgetId,
	-- Open or close the editor. Opening lets go of every held control first.
	setEditing: (editing: boolean) -> (),
	-- The editor changed the layout (`replacement` when it built a whole new one): place every widget again.
	commit: (replacement: HudLayoutModel.LayoutState?) -> (),
	-- Called after any change of the layout, the selection, the editing state or the screen.
	onChange: (handler: () -> ()) -> (),
}

local LayoutEditor = {}

local function label(
	parent: Instance,
	position: UDim2,
	size: UDim2,
	font: Enum.Font,
	textSize: number
)
	local text = Instance.new("TextLabel")
	text.Position = position
	text.Size = size
	text.BackgroundTransparency = 1
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.Font = font
	text.TextSize = textSize
	text.TextColor3 = COLOR.TEXT
	text.Parent = parent
	return text
end

local function button(
	parent: Instance,
	position: UDim2,
	size: UDim2,
	textSize: number,
	onClick: () -> ()
): TextButton
	local control = Instance.new("TextButton")
	control.Position = position
	control.Size = size
	control.BackgroundColor3 = COLOR.BG_ELEV
	control.TextColor3 = COLOR.TEXT
	control.Font = FONT.TITLE
	control.TextSize = textSize
	control.AutoButtonColor = true
	control.Parent = parent
	HudKit.corner(control, CONTROL_CORNER)
	HudKit.stroke(control, COLOR.BORDER, 1, 0.55)
	control.MouseButton1Click:Connect(onClick)
	return control
end

function LayoutEditor.build(host: HudKit.Host, session: Session)
	local toggle = Instance.new("TextButton")
	toggle.Name = "LayoutEditorToggle"
	toggle.Size = UDim2.fromOffset(LayoutEditorModel.CHIP_WIDTH, LayoutEditorModel.CHIP_HEIGHT)
	toggle.TextSize = 9
	toggle.Text = "LAYOUT"
	toggle.ZIndex = 30
	toggle.Parent = session.gui
	HudTheme.chip(toggle, COLOR.GOLD)

	-- Active, so a press on a gap in the drawer never reaches a drag handle beneath it.
	local drawer = Instance.new("Frame")
	drawer.Name = "LayoutEditorDrawer"
	drawer.AnchorPoint = Vector2.new(0.5, 0.5)
	drawer.Position = UDim2.fromScale(0.5, 0.5)
	drawer.Size = UDim2.fromOffset(440, 156)
	drawer.BackgroundColor3 = COLOR.BG
	drawer.BackgroundTransparency = 0.06
	drawer.Active = true
	drawer.Visible = false
	drawer.ZIndex = 30
	drawer.Parent = session.gui
	HudKit.corner(drawer, UDim.new(0, 12))
	HudKit.stroke(drawer, COLOR.BORDER, 1.3, 0.3)

	local title = label(drawer, UDim2.fromOffset(14, 9), UDim2.fromOffset(354, 18), FONT.TITLE, 11)
	title.TextColor3 = COLOR.GOLD

	local done = button(drawer, UDim2.fromOffset(378, 7), UDim2.fromOffset(50, 22), 10, function()
		session.setEditing(false)
	end)
	done.BackgroundColor3 = COLOR.CRIMSON
	done.Text = "DONE"

	local presetFrame = Instance.new("Frame")
	presetFrame.Position = UDim2.fromOffset(12, 34)
	presetFrame.Size = UDim2.fromOffset(416, 50)
	presetFrame.BackgroundTransparency = 1
	presetFrame.Parent = drawer
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(100, 22)
	grid.CellPadding = UDim2.fromOffset(5, 5)
	grid.Parent = presetFrame

	local presetButtons: { [string]: TextButton } = {}
	for _, name in LayoutEditorModel.PRESET_BUTTONS do
		local preset = button(presetFrame, UDim2.new(), UDim2.new(), 10, function()
			local width, height = HudKit.viewport()
			local replacement = LayoutEditorModel.applyPreset(session.layout(), name, width, height)
			if replacement then
				session.commit(replacement)
			end
		end)
		preset.Name = "Preset_" .. name
		preset.Font = FONT.BODY
		preset.Text = name
		presetButtons[name] = preset
	end

	local scaleReadout =
		label(drawer, UDim2.fromOffset(14, 92), UDim2.fromOffset(104, 20), FONT.MONO, 11)
	local opacityReadout =
		label(drawer, UDim2.fromOffset(204, 92), UDim2.fromOffset(118, 20), FONT.MONO, 11)

	-- A "-" or "+" of the readout on its left: `x` is its place in the drawer, `change` is the model's step.
	local function stepper(
		x: number,
		text: string,
		change: (
			state: HudLayoutModel.LayoutState,
			id: string,
			width: number,
			height: number
		) -> boolean
	)
		local control = button(
			drawer,
			UDim2.fromOffset(x, 91),
			UDim2.fromOffset(30, 22),
			10,
			function()
				local width, height = HudKit.viewport()
				change(session.layout(), session.selected(), width, height)
				session.commit()
			end
		)
		control.Text = text
	end
	stepper(122, "-", function(state, id, width, height)
		return LayoutEditorModel.stepScale(state, id, -1, width, height)
	end)
	stepper(156, "+", function(state, id, width, height)
		return LayoutEditorModel.stepScale(state, id, 1, width, height)
	end)
	stepper(326, "-", function(state, id, width, height)
		return LayoutEditorModel.stepOpacity(state, id, -1, width, height)
	end)
	stepper(360, "+", function(state, id, width, height)
		return LayoutEditorModel.stepOpacity(state, id, 1, width, height)
	end)

	local resetSelected = button(
		drawer,
		UDim2.fromOffset(12, 121),
		UDim2.fromOffset(128, 22),
		10,
		function()
			LayoutEditorModel.resetWidget(
				session.layout(),
				session.selected(),
				session.devicePreset
			)
			session.commit()
		end
	)
	resetSelected.Text = "RESET SELECTED"

	-- Health, abilities and the meters are essential: the button says so and does nothing for them.
	local visibility = button(
		drawer,
		UDim2.fromOffset(146, 121),
		UDim2.fromOffset(108, 22),
		10,
		function()
			local width, height = HudKit.viewport()
			LayoutEditorModel.toggleVisible(session.layout(), session.selected(), width, height)
			session.commit()
		end
	)

	local resetAll = button(
		drawer,
		UDim2.fromOffset(260, 121),
		UDim2.fromOffset(168, 22),
		10,
		function()
			session.commit(LayoutEditorModel.resetAll(session.layout(), session.devicePreset))
		end
	)
	resetAll.Text = "RESET ALL"

	toggle.MouseButton1Click:Connect(function()
		session.setEditing(true)
	end)

	local function refresh()
		local editing = host.isEditing()
		toggle.Visible = not editing
		drawer.Visible = editing
		local state = session.layout()
		if not editing then
			-- Placed where the layout leaves room, again whenever the layout or the screen changes.
			local width, height = HudKit.viewport()
			local x, y = LayoutEditorModel.chipPosition(state, width, height)
			toggle.Position = UDim2.fromOffset(x, y)
			return
		end
		local id = session.selected()
		local widget = state.widgets[id]
		title.Text = string.format("LAYOUT  •  %s  (%s)", state.preset, id)
		scaleReadout.Text = LayoutEditorModel.scaleText(widget)
		opacityReadout.Text = LayoutEditorModel.opacityText(widget)
		local visibleText = LayoutEditorModel.visibilityText(widget)
		visibility.Text = visibleText
		visibility.BackgroundColor3 = if visibleText == "SHOW" then COLOR.EMBER else COLOR.BG_ELEV
		visibility.TextColor3 = if visibleText == "SHOW"
			then COLOR.INK
			elseif widget.essential then COLOR.MUTED
			else COLOR.TEXT
		local width, height = HudKit.viewport()
		for name, preset in presetButtons do
			preset.Visible = LayoutEditorModel.offered(name, width, height)
			local active = name == state.preset
			preset.BackgroundColor3 = if active then COLOR.EMBER else COLOR.BG_ELEV
			preset.TextColor3 = if active then COLOR.INK else COLOR.TEXT
		end
	end
	session.onChange(refresh)
	refresh()
end

return LayoutEditor
