--!strict
--[[
	The row of small round-cornered buttons at the left edge: every menu one press away, an icon each, its name beside it
	under the pointer. A press within Timings.buttonDebounceMs of the last is ignored.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudKit = require("./HudKit")
local Icons = require("./Icons")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("./Palette")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

export type Entry = { icon: string, name: string, press: () -> (), key: (() -> string)? }
export type Rail = {
	mark: (name: string, on: boolean) -> (),
	-- a wait round a button's edge: `share` of it is left, `seconds` to go (0 shows no number)
	cool: (name: string, share: number, seconds: number) -> (),
	fit: () -> (),
}

local Rail = {}

local BUTTON, GAP = 34, 6
local EDGE = 2 -- pixels, of the line that runs round a button while it waits

type Wait = { sides: { Frame }, time: TextLabel }

-- Four lines round a button, that shorten one after another: clockwise from the top left corner. Each is held by its far end.
local function wait_(button: Instance): Wait
	local sides = {}
	for i, at in { Vector2.new(1, 0), Vector2.new(1, 1), Vector2.new(0, 1), Vector2.new(0, 0) } do
		local side = HudKit.frame(
			button,
			"Wait" .. i,
			UDim2.fromScale(at.X, at.Y),
			UDim2.new(),
			Palette.GOLD,
			0
		)
		side.AnchorPoint = at
		side.Visible = false
		side.ZIndex = 3
		sides[i] = side
	end
	local time = HudKit.label(
		button,
		"WaitTime",
		"",
		11,
		Palette.GOLD,
		UDim2.new(1, -16, 1, -14),
		UDim2.fromOffset(14, 12),
		Enum.TextXAlignment.Right,
		HudKit.STRONG
	)
	time.TextStrokeTransparency = 0.3
	time.ZIndex = 3
	time.Visible = false
	return { sides = sides, time = time }
end

function Rail.build(parent: Instance, entries: { Entry }): Rail
	local height = #entries * (BUTTON + GAP) - GAP
	local frame =
		HudKit.frame(parent, "Rail", UDim2.new(0, 14, 0.42, 0), UDim2.fromOffset(BUTTON, height))
	frame.AnchorPoint = Vector2.new(0, 0.5)
	local icons: { [string]: Icons.Icon } = {}
	local waits: { [string]: Wait } = {}
	local buttons: { [string]: TextButton } = {}
	local scale = HudKit.scale(frame)
	local pressedAt = -math.huge
	for i, entry in entries do
		local button = HudKit.button(
			frame,
			entry.name,
			"",
			UDim2.fromOffset(0, (i - 1) * (BUTTON + GAP)),
			UDim2.fromOffset(BUTTON, BUTTON),
			function()
				local now = os.clock()
				if now - pressedAt >= Ms.seconds(Timings.buttonDebounceMs) then
					pressedAt = now
					entry.press()
				end
			end
		)
		button.BackgroundTransparency = 0.35
		local icon = Icons.draw(
			button,
			entry.icon,
			UDim2.fromOffset(7, 7),
			BUTTON - 14,
			Palette.TEXT,
			Palette.EMBER
		)
		icons[entry.name] = icon
		buttons[entry.name] = button
		local tag = HudKit.label(
			button,
			"Tag",
			"",
			13,
			Palette.TEXT,
			UDim2.new(1, 10, 0.5, -10),
			UDim2.fromOffset(150, 20),
			nil,
			HudKit.STRONG
		)
		tag.TextStrokeTransparency = 0.5
		tag.Visible = false
		button.MouseEnter:Connect(function()
			local key = if entry.key then entry.key() else ""
			tag.Text = if key ~= "" then entry.name .. "   " .. key else entry.name
			tag.Visible = true
		end)
		button.MouseLeave:Connect(function()
			tag.Visible = false
		end)
	end
	return {
		mark = function(name, on)
			local icon = icons[name]
			if icon then
				icon.tint(if on then Palette.GOLD else Palette.TEXT, Palette.EMBER)
			end
		end,
		cool = function(name, share, seconds)
			local button = buttons[name]
			if not button or (not waits[name] and share <= 0) then
				return
			end
			local wait = waits[name] or wait_(button)
			waits[name] = wait
			for i, side in wait.sides do
				-- the first side goes first
				local left = math.clamp(share * 4 - (4 - i), 0, 1)
				side.Visible = left > 0
				side.Size = if i % 2 == 1
					then UDim2.new(left, 0, 0, EDGE)
					else UDim2.new(0, EDGE, left, 0)
			end
			wait.time.Visible = share > 0 and seconds > 0
			wait.time.Text = tostring(math.ceil(seconds))
		end,
		-- a screen too low for the whole row gets a smaller one, in its middle
		fit = function()
			local camera = workspace.CurrentCamera
			local tall = if camera then camera.ViewportSize.Y else 720
			local room = tall - 64
			scale.Scale = math.clamp(room / height, 0.6, 1)
			frame.Position = UDim2.new(0, 14, if height > tall * 0.8 then 0.5 else 0.42, 0)
		end,
	}
end

return Rail
