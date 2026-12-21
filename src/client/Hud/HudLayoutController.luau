--!strict
--[[
	The HUD: one ScreenGui holding the widgets of Hud/Widgets, each placed on screen from one layout
	(Hud/HudLayoutModel). The controller owns where a widget sits, how big and how opaque it is, and its removal;
	a widget owns what it draws and reads. Once a frame the controller hands every widget what the server
	published (Shared/Presentation) and the server's clock, and nothing else: the HUD decides no outcome and sends
	nothing of its own. Input leaves only through `controls` (Input.start), the one path every press shares.

	Start order (init.client): HudController first, which hides Roblox's own health bar; this after.

	The layout editor (Widgets/LayoutEditor) edits the layout in place through this controller: while it is open every
	widget shows, can be dragged by a handle, and presses on touch controls do nothing. Edits live in memory only.

	shortcut: the layout preset is chosen once, from the device class at start; a class that changes later (a
	rotation across the tablet line, a keyboard plugged in) keeps it; the player can pick another in the editor, and
	nothing re-picks it for them. Every widget is updated every frame from a single RenderStepped; fine for a
	dozen small frames, to be replaced by attribute-changed events if the HUD ever shows a profile cost.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local AbilityStack = require("./Widgets/AbilityStack")
local AwakeningMeter = require("./Widgets/AwakeningMeter")
local ControlButtons = require("./Widgets/ControlButtons")
local DamageNumbers = require("./DamageNumbers")
local Device = require(ReplicatedStorage.Shared.Device)
local EnergyBar = require("./Widgets/EnergyBar")
local HealthHeader = require("./Widgets/HealthHeader")
local HitCounter = require("./Widgets/HitCounter")
local HudKit = require("./HudKit")
local HudLayoutModel = require("./HudLayoutModel")
local Input = require("../Input")
local LayoutEditor = require("./Widgets/LayoutEditor")
local LayoutEditorModel = require("./LayoutEditorModel")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

-- Above Roblox's own gui at 0, so nothing of the stock interface covers a widget.
local DISPLAY_ORDER = 5

type Placed = {
	root: Frame,
	scale: UIScale,
	group: CanvasGroup,
	-- The layout editor's grab surface and outline, shown only while editing.
	handle: TextButton,
	outline: UIStroke,
	-- What the layout says (a hidden widget still shows while editing, so it can be shown again).
	shown: boolean,
	onHide: (() -> ())?,
}

-- One widget being dragged by one pointer: where the pointer and the widget started.
type Drag = {
	id: HudLayoutModel.WidgetId,
	input: InputObject,
	pointerX: number,
	pointerY: number,
	posX: number,
	posY: number,
}

local HudLayoutController = {}

local started = false
local gui: ScreenGui? = nil
local layout: HudLayoutModel.LayoutState? = nil
local placed: { [string]: Placed } = {}
local widgets: { HudKit.Widget } = {}
local eventHandlers: { (event: Presentation.Event) -> () } = {}
local connections: { RBXScriptConnection } = {}
local cameraConnection: RBXScriptConnection? = nil
-- Layout editor state (shortcut: edits are lost on rejoin; HudLayoutModel.serialize exists, nothing saves it yet).
local editing = false
local selected: HudLayoutModel.WidgetId = "HealthHeader"
local drag: Drag? = nil
local changeHandlers: { () -> () } = {}

-- Put every registered widget where the layout says, kept inside the screen at the current size; then tell the layout
-- editor, which is the only listener. Every change to the layout, the editing state or the screen ends here.
local function placeAll()
	local state = layout
	if not state then
		return
	end
	local width, height = HudKit.viewport()
	for id, widget in placed do
		-- The clamp is for drawing at this size only: storing it would turn a narrow moment (a rotation, a small
		-- window) into the widget's place for good.
		local clamped = HudLayoutModel.place(state, id, width, height)
		widget.root.AnchorPoint = Vector2.new(clamped.anchorX, clamped.anchorY)
		widget.root.Position = UDim2.fromScale(clamped.posX, clamped.posY)
		widget.root.Size = UDim2.fromOffset(clamped.width, clamped.height)
		if widget.shown and not clamped.visible and widget.onHide then
			widget.onHide()
		end
		widget.shown = clamped.visible
		widget.root.Visible = clamped.visible or editing
		widget.scale.Scale = clamped.scale
		widget.group.GroupTransparency = math.clamp(1 - clamped.opacity, 0, 0.75)
		widget.handle.Visible = editing
		widget.outline.Enabled = editing
		-- The selected widget in the editor's accent (Fire's hottest color, as the editor's panel uses).
		widget.outline.Color = if id == selected then HudKit.accent().hot else HudKit.STYLE.LINE
		widget.outline.Thickness = if id == selected then 2 else 1
	end
	for _, handler in changeHandlers do
		handler()
	end
end

-- Let go of every control a finger holds: each widget's `onHide` does it for its own buttons.
local function releaseHolds()
	for _, widget in placed do
		if widget.onHide then
			widget.onHide()
		end
	end
end

local function setEditing(on: boolean)
	if on == editing or not layout then
		return
	end
	if on then
		releaseHolds()
	else
		drag = nil
	end
	editing = on
	placeAll()
end

-- The editor changed the layout (`replacement` when it built a whole new one, a preset or a reset).
local function commit(replacement: HudLayoutModel.LayoutState?)
	if replacement then
		layout = replacement
		-- A drag's origin belongs to the layout it began on: moving on from it would undo the replacement.
		drag = nil
	end
	placeAll()
end

local function beginDrag(id: HudLayoutModel.WidgetId, input: InputObject)
	local state = layout
	if not (editing and state) or drag then
		return -- one drag at a time: another finger on a widget does not take the first one's place
	end
	selected = id
	-- A drag starts from where the widget is drawn, which a lift or a small screen moves from where it is stored.
	local at = HudLayoutModel.place(state, id, HudKit.viewport())
	drag = {
		id = id,
		input = input,
		pointerX = input.Position.X,
		pointerY = input.Position.Y,
		posX = at.posX,
		posY = at.posY,
	}
	placeAll()
end

local function register(id: HudLayoutModel.WidgetId, onHide: (() -> ())?): (Frame, CanvasGroup)
	local screen = gui
	assert(screen and layout, "a widget is built only while the HUD is starting")
	local root = Instance.new("Frame")
	root.Name = "Widget_" .. id
	root.BackgroundTransparency = 1
	root.Parent = screen
	local scale = Instance.new("UIScale")
	scale.Parent = root
	local group = Instance.new("CanvasGroup")
	group.Name = "Content"
	group.Size = UDim2.fromScale(1, 1)
	group.BackgroundTransparency = 1
	group.Parent = root
	local outline = HudKit.stroke(root, HudKit.STYLE.LINE, 1, 0)
	outline.Enabled = false
	-- Over the content, so a press while editing grabs the widget and never reaches the control under it.
	local handle = Instance.new("TextButton")
	handle.Name = "DragHandle"
	handle.Size = UDim2.fromScale(1, 1)
	-- A faint charcoal veil over the widget; the editor tags the selected one with its name (Widgets/LayoutEditor).
	handle.BackgroundColor3 = HudKit.STYLE.BG
	handle.BackgroundTransparency = 0.7
	handle.BorderSizePixel = 0
	handle.AutoButtonColor = false
	handle.Text = ""
	handle.Visible = false
	handle.ZIndex = 20
	handle.Parent = root
	handle.InputBegan:Connect(function(input: InputObject)
		if HudKit.isPress(input) then
			beginDrag(id, input)
		end
	end)
	placed[id] = {
		root = root,
		scale = scale,
		group = group,
		handle = handle,
		outline = outline,
		shown = true,
		onHide = onHide,
	}
	return root, group
end

-- A touch drag follows its own finger, so a second finger elsewhere does not move the widget; a mouse drag follows
-- the cursor, whose moves arrive as their own input.
local function dragMoved(input: InputObject)
	local current, state = drag, layout
	if not (current and state) then
		return
	end
	local follows = if current.input.UserInputType == Enum.UserInputType.Touch
		then input == current.input
		else input.UserInputType == Enum.UserInputType.MouseMovement
	if not follows then
		return
	end
	local width, height = HudKit.viewport()
	LayoutEditorModel.drag(
		state,
		current.id,
		current.posX,
		current.posY,
		input.Position.X - current.pointerX,
		input.Position.Y - current.pointerY,
		width,
		height
	)
	placeAll()
end

local function watchCamera()
	if cameraConnection then
		cameraConnection:Disconnect()
		cameraConnection = nil
	end
	local camera = workspace.CurrentCamera
	if camera then
		cameraConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(placeAll)
	end
	placeAll()
end

-- Build the HUD for this device class and start drawing; `happened` is the CombatHappened remote. Call once, from
-- the client entry point, after HudController.start. Returns false (and warns) when there is no PlayerGui.
function HudLayoutController.start(
	controls: Input.Controls,
	class: string,
	happened: RemoteEvent
): boolean
	if started then
		return true
	end
	local player = Players.LocalPlayer
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	if not (player and playerGui) then
		warn("[Hud] no PlayerGui; the HUD did not start")
		return false
	end
	started = true

	local screen = Instance.new("ScreenGui")
	screen.Name = "ArenaHud"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = DISPLAY_ORDER
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screen.Parent = playerGui
	gui = screen
	HudKit.setArea(screen)

	-- A class that is not one (it should not happen) gets the default preset, which hides the touch buttons.
	local preset = if Device.isClass(class) then Device.preset(class :: Device.Class) else nil
	local initial = HudLayoutModel.new(
		if preset and HudLayoutModel.isPresetName(preset)
			then preset :: HudLayoutModel.PresetName
			else nil
	)
	layout = initial

	local host: HudKit.Host = {
		register = register,
		controls = controls,
		onEvent = function(handler)
			table.insert(eventHandlers, handler)
		end,
		isEditing = function()
			return editing
		end,
		noticeBottom = function(width: number, height: number): number
			local vw, vh = HudKit.viewport()
			return HudLayoutModel.noticeBottom(layout or initial, vw, vh, width, height)
		end,
	}
	-- The editor is not a layout widget: it has no place of its own and nothing to draw per frame, so it is not in
	-- `widgets`. Its chip and drawer die with the ScreenGui; its listener is dropped in `stop`.
	LayoutEditor.build(host, {
		gui = screen,
		devicePreset = initial.preset,
		layout = function()
			local state = layout
			assert(state, "the editor is used only while the HUD runs")
			return state
		end,
		selected = function()
			return selected
		end,
		select = function(id)
			if editing and not drag then
				selected = id
				placeAll()
			end
		end,
		setEditing = setEditing,
		commit = commit,
		onChange = function(handler)
			table.insert(changeHandlers, handler)
		end,
	})
	table.insert(widgets, HealthHeader.build(host))
	table.insert(widgets, ControlButtons.build(host))
	table.insert(widgets, AwakeningMeter.build(host))
	table.insert(widgets, EnergyBar.build(host))
	table.insert(widgets, AbilityStack.build(host))
	table.insert(widgets, HitCounter.build(host))
	-- Not a layout widget (no slot): its world-space numbers live under PlayerGui, and its destroy removes them.
	table.insert(widgets, DamageNumbers.build(host, playerGui))

	table.insert(
		connections,
		happened.OnClientEvent:Connect(function(event: unknown)
			if Presentation.check(event) then
				for _, handler in eventHandlers do
					handler(event :: Presentation.Event)
				end
			end
		end)
	)
	-- The safe area can change without the camera's viewport changing (the top bar, a rotation's notch).
	table.insert(connections, screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeAll))
	table.insert(connections, UserInputService.InputChanged:Connect(dragMoved))
	-- Losing focus can swallow the InputEnded of a drag: a mouse that moves on return would keep dragging.
	table.insert(
		connections,
		UserInputService.WindowFocusReleased:Connect(function()
			drag = nil
		end)
	)
	-- A new life starts with nothing held: a finger still down on a button from the last one would own the action,
	-- and its next press would send nothing (Shared/HeldActions waits for the last holder). Done when the character
	-- goes and when the next one arrives (a press while there is none), at the change itself, so a press made in the
	-- new life is never released by it.
	table.insert(connections, player.CharacterRemoving:Connect(releaseHolds))
	table.insert(connections, player.CharacterAdded:Connect(releaseHolds))
	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			local current = drag
			if not current then
				return
			end
			-- The finger that dragged ends it; the mouse button ends a mouse drag, whichever object reports it.
			local mouseUp = current.input.UserInputType == Enum.UserInputType.MouseButton1
				and input.UserInputType == Enum.UserInputType.MouseButton1
			if input == current.input or mouseUp then
				drag = nil
			end
		end)
	)
	watchCamera()
	table.insert(
		connections,
		workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
	)
	table.insert(
		connections,
		RunService.RenderStepped:Connect(function(dt: number)
			local context: HudKit.Ctx = {
				character = player.Character,
				serverNow = workspace:GetServerTimeNow(),
				dt = dt,
			}
			for _, widget in widgets do
				widget.update(context)
			end
		end)
	)
	return true
end

-- Remove the HUD. Widgets go first so each can let go of what it holds (a finger-held button) before its frame dies.
function HudLayoutController.stop()
	started = false
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	if cameraConnection then
		cameraConnection:Disconnect()
		cameraConnection = nil
	end
	for _, widget in widgets do
		if widget.destroy then
			widget.destroy()
		end
	end
	table.clear(widgets)
	table.clear(eventHandlers)
	table.clear(changeHandlers)
	table.clear(placed)
	editing = false
	selected = "HealthHeader"
	drag = nil
	layout = nil
	if gui then
		gui:Destroy()
		gui = nil
		HudKit.setArea(nil)
	end
end

return HudLayoutController
