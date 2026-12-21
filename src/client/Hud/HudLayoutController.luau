--!strict
--[[
	The HUD: one ScreenGui holding the widgets of Hud/Widgets, each placed on screen from one layout
	(Hud/HudLayoutModel). The controller owns where a widget sits, how big and how opaque it is, and its removal;
	a widget owns what it draws and reads. Once a frame the controller hands every widget what the server
	published (Shared/Presentation) and the server's clock, and nothing else: the HUD decides no outcome and sends
	nothing of its own. Input leaves only through `controls` (Input.start), the one path every press shares.

	Start order (init.client): HudController first, which hides Roblox's own health bar; this after.

	shortcut: the layout preset is chosen once, from the device class at start; a class that changes later (a
	rotation across the tablet line, a keyboard plugged in) keeps it, until the layout editor (N3, docs/TASKS.md) can
	re-pick it without undoing an edit. Every widget is updated every frame from a single RenderStepped; fine for a
	dozen small frames, to be replaced by attribute-changed events if the HUD ever shows a profile cost.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AbilityStack = require("./Widgets/AbilityStack")
local AwakeningMeter = require("./Widgets/AwakeningMeter")
local ControlButtons = require("./Widgets/ControlButtons")
local Device = require(ReplicatedStorage.Shared.Device)
local EnergyBar = require("./Widgets/EnergyBar")
local HealthHeader = require("./Widgets/HealthHeader")
local HudKit = require("./HudKit")
local HudLayoutModel = require("./HudLayoutModel")
local Input = require("../Input")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local StatusPills = require("./Widgets/StatusPills")

-- Above Roblox's own gui at 0, so nothing of the stock interface covers a widget.
local DISPLAY_ORDER = 5

type Placed = {
	root: Frame,
	scale: UIScale,
	group: CanvasGroup,
	shown: boolean,
	onHide: (() -> ())?,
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

-- Put every registered widget where the layout says, kept inside the screen at the current size.
local function placeAll()
	local state = layout
	if not state then
		return
	end
	local width, height = HudKit.viewport()
	for id, widget in placed do
		-- The clamp is for drawing at this size only: storing it would turn a narrow moment (a rotation, a small
		-- window) into the widget's place for good.
		local clamped = HudLayoutModel.clampToScreen(state.widgets[id], width, height)
		widget.root.AnchorPoint = Vector2.new(clamped.anchorX, clamped.anchorY)
		widget.root.Position = UDim2.fromScale(clamped.posX, clamped.posY)
		widget.root.Size = UDim2.fromOffset(clamped.width, clamped.height)
		if widget.shown and not clamped.visible and widget.onHide then
			widget.onHide()
		end
		widget.shown = clamped.visible
		widget.root.Visible = clamped.visible
		widget.scale.Scale = clamped.scale
		widget.group.GroupTransparency = math.clamp(1 - clamped.opacity, 0, 0.75)
	end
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
	placed[id] = { root = root, scale = scale, group = group, shown = true, onHide = onHide }
	return root, group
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

	-- A class that is not one (it should not happen) gets the default preset, which hides the touch buttons.
	local preset = if Device.isClass(class) then Device.preset(class :: Device.Class) else nil
	layout = HudLayoutModel.new(
		if preset and HudLayoutModel.isPresetName(preset)
			then preset :: HudLayoutModel.PresetName
			else nil
	)

	local host: HudKit.Host = {
		register = register,
		controls = controls,
		onEvent = function(handler)
			table.insert(eventHandlers, handler)
		end,
	}
	table.insert(widgets, HealthHeader.build(host))
	table.insert(widgets, StatusPills.build(host))
	table.insert(widgets, ControlButtons.build(host))
	table.insert(widgets, AwakeningMeter.build(host))
	table.insert(widgets, EnergyBar.build(host))
	table.insert(widgets, AbilityStack.build(host))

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
	table.clear(placed)
	layout = nil
	if gui then
		gui:Destroy()
		gui = nil
	end
end

return HudLayoutController
