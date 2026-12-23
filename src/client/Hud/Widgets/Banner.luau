--!strict
--[[
	Announcements, one at a time, under the compass: a biome entered, a shrine found, a chest opened, a level gained. Each
	slides in fast, holds, and goes; a second one waits its turn, and the same one within Timings.discoveryDebounceMs is
	dropped, so a border walked back and forth does not repeat itself.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudKit = require("../HudKit")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("../Palette")
local SfxController = require("../../Audio/SfxController")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

export type Notice = { title: string, line: string?, color: Color3?, cue: string?, holdMs: number? }

export type Banner = { show: (Notice) -> (), clear: () -> () }

local Banner = {}

local MOST_WAITING = 4

function Banner.build(frame: Frame): Banner
	local group = Instance.new("CanvasGroup")
	group.Name = "Banner"
	group.Size = UDim2.fromScale(1, 1)
	group.BackgroundTransparency = 1
	group.GroupTransparency = 1
	group.Parent = frame
	local title = HudKit.label(
		group,
		"Title",
		"",
		30,
		Palette.TEXT,
		UDim2.new(),
		UDim2.new(1, 0, 0, 36),
		Enum.TextXAlignment.Center,
		HudKit.DISPLAY
	)
	local rule = HudKit.frame(
		group,
		"Rule",
		UDim2.new(0.5, 0, 0, 38),
		UDim2.fromOffset(0, 2),
		Palette.EMBER,
		0
	)
	rule.AnchorPoint = Vector2.new(0.5, 0)
	local line = HudKit.label(
		group,
		"Line",
		"",
		14,
		Palette.MUTED,
		UDim2.fromOffset(0, 44),
		UDim2.new(1, 0, 0, 18),
		Enum.TextXAlignment.Center
	)

	local waiting: { Notice } = {}
	local showing = false
	local lastAt: { [string]: number } = {}
	local alive = true

	local function run()
		showing = true
		while alive and #waiting > 0 do
			local notice = table.remove(waiting, 1) :: Notice
			title.Text = notice.title
			line.Text = notice.line or ""
			rule.BackgroundColor3 = notice.color or Palette.EMBER
			rule.Size = UDim2.fromOffset(0, 2)
			group.Position = UDim2.fromOffset(0, 10)
			local fade = Ms.seconds(Timings.discoveryFadeMs)
			HudKit.tween(group, fade * 0.6, { GroupTransparency = 0, Position = UDim2.new() })
			HudKit.tween(rule, fade, { Size = UDim2.fromOffset(180, 2) })
			if notice.cue then
				SfxController.play(notice.cue)
			end
			task.wait(Ms.seconds(notice.holdMs or Timings.discoveryBannerMs))
			HudKit.tween(group, fade, { GroupTransparency = 1 })
			task.wait(fade)
		end
		showing = false
	end

	return {
		show = function(notice)
			local now = os.clock()
			if
				now - (lastAt[notice.title] or -math.huge) < Ms.seconds(Timings.discoveryDebounceMs)
			then
				return
			end
			lastAt[notice.title] = now
			if #waiting >= MOST_WAITING then
				table.remove(waiting, 1)
			end
			table.insert(waiting, notice)
			if not showing then
				task.spawn(run)
			end
		end,
		clear = function()
			alive = false
			table.clear(waiting)
		end,
	}
end

return Banner
