--!strict
-- A small line in the corner: frames per second, ping and the graphics preset in use. Off unless asked for.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Graphics = require("../../World/Graphics")
local HudKit = require("../HudKit")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("../Palette")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

export type Telemetry = { step: (dt: number) -> () }

local Telemetry = {}

function Telemetry.build(frame: Frame): Telemetry
	local text = HudKit.label(
		frame,
		"Text",
		"",
		12,
		Palette.MUTED,
		UDim2.new(),
		UDim2.fromScale(1, 1),
		Enum.TextXAlignment.Right
	)
	text.TextStrokeTransparency = 0.7
	local waited = math.huge
	return {
		step = function(dt)
			waited += dt
			if not frame.Visible or waited < Ms.seconds(Timings.telemetryMs) then
				return
			end
			waited = 0
			local status = Graphics.status()
			local ping = Players.LocalPlayer:GetNetworkPing() * 1000
			text.Text = string.format(
				"%d fps   %d ms   %s%s",
				status.fps,
				math.floor(ping + 0.5),
				status.active,
				if status.active ~= status.chosen or status.relief > 0 then " (guard)" else ""
			)
		end,
	}
end

return Telemetry
