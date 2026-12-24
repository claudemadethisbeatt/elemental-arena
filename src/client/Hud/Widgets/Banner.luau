--!strict
--[[
	Announcements, one at a time, under the compass: a biome entered, a shrine found, a chest opened, a level gained. Each is a
	small white sheet (Palette.PAPER), as wide as what it says, so that it reads over snow and in a cave alike. It slides in fast, holds, and goes; a second one waits its turn, and the same one within Timings.discoveryDebounceMs is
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
local PAPER = Palette.PAPER
local TITLE, LINE = 26, 13 -- the size of the words
local NARROW, WIDE, SIDES = 200, 460, 56 -- pixels: the least and the most of a sheet, and what is left beside the words
local ALONE, BOTH = 46, 64 -- how tall it is with only a title, and with a line under it

-- How wide a sheet these words need: a little more than they take, by the letters' usual width.
function Banner.width(title: string, line: string): number
	local longest = math.max(utf8.len(title) or #title, 1) * TITLE * 0.52
	local under = (utf8.len(line) or #line) * LINE * 0.54
	return math.clamp(math.ceil(math.max(longest, under)) + SIDES, NARROW, WIDE)
end

function Banner.build(frame: Frame): Banner
	local group = Instance.new("CanvasGroup")
	group.Name = "Banner"
	group.AnchorPoint = Vector2.new(0.5, 0)
	group.Position = UDim2.fromScale(0.5, 0)
	group.Size = UDim2.fromOffset(NARROW, ALONE)
	group.GroupTransparency = 1
	group.Parent = frame
	HudKit.paper(group)
	local title = HudKit.label(
		group,
		"Title",
		"",
		TITLE,
		PAPER.TEXT,
		UDim2.fromOffset(0, 4),
		UDim2.new(1, 0, 0, 32),
		Enum.TextXAlignment.Center,
		HudKit.DISPLAY
	)
	local rule = HudKit.frame(
		group,
		"Rule",
		UDim2.new(0.5, 0, 1, -3),
		UDim2.fromOffset(0, 2),
		Palette.EMBER,
		0
	)
	rule.AnchorPoint = Vector2.new(0.5, 0)
	local line = HudKit.label(
		group,
		"Line",
		"",
		LINE,
		PAPER.MUTED,
		UDim2.fromOffset(0, 37),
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
			local wide = Banner.width(title.Text, line.Text)
			group.Size = UDim2.fromOffset(wide, if line.Text ~= "" then BOTH else ALONE)
			rule.BackgroundColor3 = notice.color or Palette.EMBER
			rule.Size = UDim2.fromOffset(0, 2)
			group.Position = UDim2.new(0.5, 0, 0, 10)
			local fade = Ms.seconds(Timings.discoveryFadeMs)
			local rest = UDim2.fromScale(0.5, 0)
			HudKit.tween(group, fade * 0.6, { GroupTransparency = 0, Position = rest })
			HudKit.tween(rule, fade, { Size = UDim2.new(1, 0, 0, 3) })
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
