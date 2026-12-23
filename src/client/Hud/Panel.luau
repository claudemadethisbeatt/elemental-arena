--!strict
--[[
	The sheet every menu stands on: a plate in the middle of the screen with a heading and a way out, dark like the HUD or
	white (`paper`) when it is there to be read. One is open at a time; opening another closes the first. It moves in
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
}

local Panel = {}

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
	size: Vector2,
	onToggle: ((open: boolean) -> ())?,
	paper: boolean?
): Panel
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
	if paper then
		HudKit.paper(group)
	else
		HudKit.corner(group, 8)
		HudKit.gradient(group, Palette.COAL, Palette.INK, 90)
		HudKit.hairline(group, Palette.EMBER, 20)
	end
	local scale = HudKit.scale(group)
	HudKit.label(
		group,
		"Heading",
		heading,
		28,
		if paper then Palette.PAPER.TEXT else Palette.TEXT,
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
	HudKit.gradient(rule, if paper then Palette.PAPER.EMBER else Palette.GOLD, Palette.FLAME, 0)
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
		fit = function(viewport)
			fitted = math.clamp(
				math.min((viewport.X - 24) / size.X, (viewport.Y - 24) / size.Y),
				0.45,
				1.15
			)
			scale.Scale = fitted
		end,
	}
	local close = HudKit.button(
		group,
		"Close",
		"CLOSE",
		UDim2.new(1, -88, 0, 18),
		UDim2.fromOffset(66, 28),
		function()
			set(false)
		end,
		if paper then "plain" else nil
	)
	close.TextSize = 12
	return panel
end

return Panel
