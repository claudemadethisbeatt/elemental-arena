--!strict
--[[
	Moving the HUD about: every widget gets a frame that can be dragged, and a bar scales, fades, hides or puts back the
	chosen one, or loads another preset. It edits the model (Hud/HudLayoutModel) and asks the HUD to apply it; leaving
	saves.
]]

local UserInputService = game:GetService("UserInputService")

local HudKit = require("./HudKit")
local HudLayoutModel = require("./HudLayoutModel")
local Palette = require("./Palette")
local SfxController = require("../Audio/SfxController")

export type Host = {
	screen: ScreenGui,
	frames: { [string]: GuiObject },
	state: () -> HudLayoutModel.LayoutState,
	setState: (HudLayoutModel.LayoutState) -> (),
	viewport: () -> Vector2,
	hudScale: () -> number,
	apply: () -> (),
	done: () -> (),
}

local LayoutEditor = {}

local connections: { RBXScriptConnection } = {}
local instances: { Instance } = {}
local open = false

function LayoutEditor.isOpen(): boolean
	return open
end

function LayoutEditor.close()
	if not open then
		return
	end
	open = false
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for _, instance in instances do
		instance:Destroy()
	end
	table.clear(instances)
end

function LayoutEditor.open(host: Host)
	if open then
		return
	end
	open = true
	local chosen: string = "HealthHeader"
	local edges: { [string]: UIStroke } = {}
	local dragging: { id: string, from: Vector2, x: number, y: number }? = nil

	local bar = HudKit.plate(
		host.screen,
		"LayoutBar",
		UDim2.new(0.5, -300, 0, 8),
		UDim2.fromOffset(600, 40)
	)
	bar.ZIndex = 40
	table.insert(instances, bar)
	local name = HudKit.label(
		bar,
		"Name",
		"",
		13,
		Palette.GOLD,
		UDim2.fromOffset(12, 0),
		UDim2.new(0, 150, 1, 0),
		nil,
		HudKit.STRONG
	)

	local function refresh()
		local state = host.state()
		local w = state.widgets[chosen]
		name.Text = string.format("%s  %d%%", chosen, math.floor(w.scale * 100 + 0.5))
		for id, edge in edges do
			edge.Color = if id == chosen then Palette.GOLD else Palette.EMBER
			edge.Thickness = if id == chosen then 2 else 1
		end
	end
	local function patch(change: any)
		local size = host.viewport()
		HudLayoutModel.updateWidget(host.state(), chosen, change, size.X, size.Y, host.hudScale())
		host.apply()
		refresh()
	end
	local function tool(text: string, x: number, width: number, act: () -> ())
		HudKit.button(
			bar,
			text,
			text,
			UDim2.fromOffset(x, 7),
			UDim2.fromOffset(width, 26),
			function()
				SfxController.play("UiClick")
				act()
			end
		)
	end
	tool("SIZE -", 160, 54, function()
		patch({ scale = host.state().widgets[chosen].scale - 0.05 })
	end)
	tool("SIZE +", 218, 54, function()
		patch({ scale = host.state().widgets[chosen].scale + 0.05 })
	end)
	tool("FADE", 276, 48, function()
		local w = host.state().widgets[chosen]
		patch({ opacity = if w.opacity <= 0.4 then 1 else w.opacity - 0.15 })
	end)
	tool("HIDE", 328, 48, function()
		patch({ visible = not host.state().widgets[chosen].visible })
	end)
	tool("PUT BACK", 380, 72, function()
		HudLayoutModel.resetWidgetToPreset(host.state(), chosen)
		host.apply()
		refresh()
	end)
	tool("PRESET", 456, 62, function()
		local order = HudLayoutModel.PRESET_ORDER
		local at = table.find(order, host.state().preset) or 1
		host.setState(HudLayoutModel.new(order[at % (#order - 1) + 1]))
		host.apply()
		refresh()
	end)
	tool("DONE", 522, 66, function()
		LayoutEditor.close()
		host.done()
	end)

	for id, frame in host.frames do
		local cover = Instance.new("TextButton")
		cover.Name = "Drag"
		cover.Size = UDim2.fromScale(1, 1)
		cover.BackgroundColor3 = Palette.EMBER
		cover.BackgroundTransparency = 0.88
		cover.AutoButtonColor = false
		cover.Text = id
		cover.Font = HudKit.STRONG
		cover.TextSize = 13
		cover.TextColor3 = Palette.TEXT
		cover.ZIndex = 30
		cover.Parent = frame
		edges[id] = HudKit.hairline(cover, Palette.EMBER, 0)
		table.insert(instances, cover)
		table.insert(
			connections,
			cover.InputBegan:Connect(function(input)
				if
					input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch
				then
					chosen = id
					local w = host.state().widgets[id]
					dragging = {
						id = id,
						from = Vector2.new(input.Position.X, input.Position.Y),
						x = w.posX,
						y = w.posY,
					}
					refresh()
				end
			end)
		)
	end
	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input: InputObject)
			local drag = dragging
			if
				drag
				and (
					input.UserInputType == Enum.UserInputType.MouseMovement
					or input.UserInputType == Enum.UserInputType.Touch
				)
			then
				local size = host.viewport()
				patch({
					posX = drag.x + (input.Position.X - drag.from.X) / size.X,
					posY = drag.y + (input.Position.Y - drag.from.Y) / size.Y,
				})
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				dragging = nil
			end
		end)
	)
	refresh()
end

return LayoutEditor
