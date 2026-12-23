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
export type Rail = { mark: (name: string, on: boolean) -> () }

local Rail = {}

local BUTTON, GAP = 34, 6

function Rail.build(parent: Instance, entries: { Entry }): Rail
	local height = #entries * (BUTTON + GAP) - GAP
	local frame =
		HudKit.frame(parent, "Rail", UDim2.new(0, 14, 0.42, 0), UDim2.fromOffset(BUTTON, height))
	frame.AnchorPoint = Vector2.new(0, 0.5)
	local icons: { [string]: Icons.Icon } = {}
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
	}
end

return Rail
