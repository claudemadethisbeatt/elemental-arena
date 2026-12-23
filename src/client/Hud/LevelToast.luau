--!strict
--[[
	"LVL UP" at the right edge: it slides in, says the level and what it opened, and goes. It covers nothing in the middle of
	the screen and takes no input. At 50, 100, 250 and 500 it is larger and stays longer. Several at once become one, for the
	last level reached.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConserveMotion = require("../Settings/ConserveMotion")
local HudKit = require("./HudKit")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("./Palette")
local SfxController = require("../Audio/SfxController")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local LevelToast = {}

LevelToast.MILESTONES = table.freeze({ 50, 100, 250, 500 })
local MOST_NAMED = 3

-- The highest milestone passed on the way from one level to another, or nil.
function LevelToast.milestone(from: number, to: number): number?
	local best: number? = nil
	for _, level in LevelToast.MILESTONES do
		if from < level and to >= level then
			best = level
		end
	end
	return best
end

function LevelToast.build(
	parent: Instance
): (level: number, gained: number, opened: { string }) -> ()
	local group = Instance.new("CanvasGroup")
	group.Name = "LevelToast"
	group.AnchorPoint = Vector2.new(1, 0.5)
	group.Position = UDim2.fromScale(1, 0.4)
	group.Size = UDim2.fromOffset(300, 92)
	group.BackgroundColor3 = Color3.new(1, 1, 1)
	group.BackgroundTransparency = 0.12
	group.BorderSizePixel = 0
	group.GroupTransparency = 1
	group.Parent = parent
	HudKit.corner(group, 4)
	HudKit.gradient(group, Palette.COAL, Palette.INK, 0)
	local edge = HudKit.frame(group, "Edge", UDim2.new(), UDim2.new(0, 3, 1, 0), Palette.GOLD, 0)
	local heading = HudKit.label(
		group,
		"Heading",
		"",
		28,
		Palette.TEXT,
		UDim2.fromOffset(18, 8),
		UDim2.new(1, -28, 0, 34),
		nil,
		HudKit.DISPLAY
	)
	local lines = HudKit.label(
		group,
		"Opened",
		"",
		12,
		Palette.MUTED,
		UDim2.fromOffset(18, 44),
		UDim2.new(1, -28, 0, 42)
	)
	lines.TextWrapped = true
	lines.TextYAlignment = Enum.TextYAlignment.Top
	local turn = 0

	return function(level, gained, opened)
		turn += 1
		local mine = turn
		local milestone = LevelToast.milestone(level - gained, level)
		heading.Text = "LVL UP -> " .. level
		heading.TextColor3 = if milestone then Palette.GOLD else Palette.TEXT
		edge.BackgroundColor3 = if milestone then Palette.GOLD else Palette.EMBER
		local named: { string } = {}
		for i = 1, math.min(#opened, MOST_NAMED) do
			table.insert(named, opened[i])
		end
		if #opened > MOST_NAMED then
			table.insert(named, (#opened - MOST_NAMED) .. " more in the wardrobe")
		end
		lines.Text = table.concat(named, "\n")
		local move = Ms.seconds(Timings.panelOpenMs)
		group.Position = UDim2.new(1, if ConserveMotion.isOn() then 0 else 60, 0.4, 0)
		HudKit.tween(group, move, { GroupTransparency = 0, Position = UDim2.fromScale(1, 0.4) })
		SfxController.play("LevelUp")
		local hold = Timings.levelToastMs * (if milestone then 1.8 else 1)
		task.delay(Ms.seconds(hold), function()
			if turn == mine then
				HudKit.tween(group, Ms.seconds(Timings.discoveryFadeMs), { GroupTransparency = 1 })
			end
		end)
	end
end

return LevelToast
