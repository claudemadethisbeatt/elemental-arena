--!strict
--[[
	The sheet every menu stands on: a white one (Palette.PAPER) in the middle of the screen, on a soft shadow, with a
	heading and a way out. The HUD is dark because one looks through it; a menu is there to be read. One is open at a time; opening another closes the first. It moves in
	Timings.panelOpenMs and out in panelCloseMs, and a toggle pressed again within buttonDebounceMs is ignored. The body is
	built once and only hidden.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudKit = require("./HudKit")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("./Palette")
local SfxController = require("../Audio/SfxController")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

export type Panel = {
	body: Frame,
	isOpen: () -> boolean,
	open: () -> (),
	close: () -> (),
	toggle: () -> (),
	fit: (viewport: Vector2) -> (),
	resize: (size: Vector2) -> (), -- another shape of sheet, for another shape of screen; fit it afterwards
}

local Panel = {}

local SHADOW = 14 -- pixels the shadow shows round the sheet

local current: Panel? = nil

function Panel.closeAll()
	if current then
		current.close()
	end
end

function Panel.anyOpen(): boolean
	return current ~= nil
end

function Panel.build(
	screen: ScreenGui,
	name: string,
	heading: string,
	designed: Vector2,
	onToggle: ((open: boolean) -> ())?
): Panel
	local size = designed
	local group = Instance.new("CanvasGroup")
	group.Name = name
	group.AnchorPoint = Vector2.new(0.5, 0.5)
	group.Position = UDim2.fromScale(0.5, 0.5)
	group.Size = UDim2.fromOffset(size.X, size.Y)
	group.BackgroundColor3 = Color3.new(1, 1, 1)
	group.BackgroundTransparency = 0.04
	group.BorderSizePixel = 0
	group.GroupTransparency = 1
	group.Visible = false
	group.Active = true -- a press on the sheet is not a press on the game
	group.Parent = screen
	group.ZIndex = 2
	HudKit.paper(group)
	local shadow = HudKit.shadow(screen, name .. "Shadow", group)
	local scale = HudKit.scale(group)
	HudKit.label(
		group,
		"Heading",
		heading,
		28,
		Palette.PAPER.TEXT,
		UDim2.fromOffset(24, 14),
		UDim2.new(1, -120, 0, 36),
		nil,
		HudKit.DISPLAY
	)
	local rule = HudKit.frame(
		group,
		"Rule",
		UDim2.fromOffset(24, 54),
		UDim2.fromOffset(64, 2),
		Palette.EMBER,
		0
	)
	HudKit.gradient(rule, Palette.PAPER.EMBER, Palette.FLAME, 0)
	local body = HudKit.frame(group, "Body", UDim2.fromOffset(24, 66), UDim2.new(1, -48, 1, -84))

	local open = false
	local fitted = 1
	local changedAt = -math.huge
	local panel: Panel
	local function set(wanted: boolean)
		if wanted == open then
			return
		end
		open = wanted
		changedAt = os.clock()
		if wanted then
			local other = current
			if other and other ~= panel then
				other.close()
			end
			current = panel
			group.Visible = true
			shadow.Visible = true
			scale.Scale = fitted * 0.96
			HudKit.tween(group, Ms.seconds(Timings.panelOpenMs), { GroupTransparency = 0 })
			HudKit.tween(
				scale,
				Ms.seconds(Timings.panelOpenMs),
				{ Scale = fitted },
				Enum.EasingStyle.Back
			)
		else
			if current == panel then
				current = nil
			end
			HudKit.tween(group, Ms.seconds(Timings.panelCloseMs), { GroupTransparency = 1 })
			task.delay(Ms.seconds(Timings.panelCloseMs), function()
				if not open then
					group.Visible = false
					shadow.Visible = false
				end
			end)
		end
		SfxController.play("UiToggle")
		if onToggle then
			onToggle(wanted)
		end
	end
	panel = {
		body = body,
		isOpen = function()
			return open
		end,
		open = function()
			set(true)
		end,
		close = function()
			set(false)
		end,
		toggle = function()
			if os.clock() - changedAt >= Ms.seconds(Timings.buttonDebounceMs) then
				set(not open)
			end
		end,
		resize = function(wanted)
			size = wanted
			group.Size = UDim2.fromOffset(size.X, size.Y)
		end,
		fit = function(viewport)
			fitted = math.clamp(
				math.min((viewport.X - 24) / size.X, (viewport.Y - 24) / size.Y),
				0.4,
				1.15
			)
			scale.Scale = fitted
			shadow.Size = UDim2.fromOffset(size.X * fitted + SHADOW, size.Y * fitted + SHADOW)
		end,
	}
	local close = HudKit.button(
		group,
		"Close",
		"CLOSE",
		UDim2.new(1, -96, 0, 12),
		UDim2.fromOffset(74, 36),
		function()
			set(false)
		end,
		"plain"
	)
	close.TextSize = 12
	return panel
end

return Panel
