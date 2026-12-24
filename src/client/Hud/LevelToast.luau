--!strict
--[[
	A level gained, at the right edge: it slides in, says the level, what it opened and what comes next, and goes. It covers
	nothing in the middle of the screen and takes no input. A white sheet, like everything that has to be read
	(Palette.PAPER). When the rank is a new one its insignia stands on it (Hud/RankMark). At a milestone (Shared/PlayerLevel)
	it is larger, stays longer, and a line of gold runs across it once. Several at once become one, for the last level
	reached.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConserveMotion = require("../Settings/ConserveMotion")
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local HudKit = require("./HudKit")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("./Palette")
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local RankMark = require("./RankMark")
local Ranks = require(ReplicatedStorage.Shared.Config.Ranks)
local SfxController = require("../Audio/SfxController")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local LevelToast = {}

local MOST_NAMED = 4
local LINE = 16
local WIDE = 330
local MARK = 64
local TOP, FOOT = 48, 28 -- the heading, and the line for what comes next
local PAPER = Palette.PAPER

-- The highest milestone passed on the way from one level to another, or nil.
function LevelToast.milestone(from: number, to: number): number?
	local best: number? = nil
	for _, level in PlayerLevel.MILESTONES do
		if from < level and to >= level then
			best = level
		end
	end
	return best
end

-- What the next levels open, in one line: "Next at 120   Outfit: Hoarfrost, Obsidian and 2 more".
function LevelToast.upcoming(classId: string, level: number): string
	local at, names = Cosmetics.nextUnlock(classId, level)
	if at == nil then
		return "Everything is open"
	end
	return string.format("Next at %d   %s", at, names[1])
		.. (if #names > 1 then string.format(" and %d more", #names - 1) else "")
end

export type Show = (level: number, gained: number, opened: { string }, classId: string) -> ()

function LevelToast.build(parent: Instance): Show
	local group = Instance.new("CanvasGroup")
	group.Name = "LevelToast"
	group.AnchorPoint = Vector2.new(1, 0.5)
	group.Position = UDim2.fromScale(1, 0.4)
	group.Size = UDim2.fromOffset(WIDE, TOP + FOOT)
	group.GroupTransparency = 1
	group.Parent = parent
	HudKit.paper(group)
	local edge = HudKit.frame(group, "Edge", UDim2.new(), UDim2.new(0, 3, 1, 0), PAPER.GOLD, 0)
	local sheen = HudKit.frame(
		group,
		"Sheen",
		UDim2.fromScale(-0.4, 0),
		UDim2.fromScale(0.3, 1),
		Palette.GOLD,
		1
	)
	local badge =
		HudKit.frame(group, "Badge", UDim2.fromOffset(12, 10), UDim2.fromOffset(MARK, MARK))
	local heading = HudKit.label(
		group,
		"Heading",
		"",
		28,
		PAPER.TEXT,
		UDim2.fromOffset(18, 8),
		UDim2.new(1, -28, 0, 34),
		nil,
		HudKit.DISPLAY
	)
	local lines = HudKit.label(
		group,
		"Opened",
		"",
		13,
		PAPER.TEXT,
		UDim2.fromOffset(18, TOP),
		UDim2.new(1, -28, 0, LINE)
	)
	lines.TextYAlignment = Enum.TextYAlignment.Top
	lines.TextTruncate = Enum.TextTruncate.AtEnd
	local onward = HudKit.label(
		group,
		"Onward",
		"",
		11,
		PAPER.MUTED,
		UDim2.new(0, 18, 1, -FOOT + 4),
		UDim2.new(1, -28, 0, 16)
	)
	onward.TextTruncate = Enum.TextTruncate.AtEnd
	local turn = 0

	return function(level, gained, opened, classId)
		turn += 1
		local mine = turn
		local milestone = LevelToast.milestone(level - gained, level)
		local rank = Ranks.forLevel(level, classId)
		local promoted = Ranks.forLevel(level - gained, classId).tag ~= rank.tag
		heading.Text = "LEVEL " .. level
		heading.TextColor3 = if milestone then PAPER.GOLD else PAPER.TEXT
		edge.BackgroundColor3 = if milestone then PAPER.GOLD else PAPER.EMBER
		local named: { string } = {}
		if promoted then
			table.insert(named, "Rank: " .. rank.title)
		end
		for i = 1, math.min(#opened, MOST_NAMED) do
			table.insert(named, opened[i])
		end
		if #opened > MOST_NAMED then
			table.insert(named, (#opened - MOST_NAMED) .. " more in the wardrobe")
		end
		lines.Text = table.concat(named, "\n")
		onward.Text = LevelToast.upcoming(classId, level)
		badge:ClearAllChildren()
		if promoted then
			RankMark.draw(badge, classId, level, UDim2.new(), MARK, true)
		end
		local x = if promoted then MARK + 24 else 18
		heading.Position, heading.Size = UDim2.fromOffset(x, 8), UDim2.new(1, -x - 10, 0, 34)
		lines.Position = UDim2.fromOffset(x, TOP)
		lines.Size = UDim2.new(1, -x - 10, 0, #named * LINE + 2)
		onward.Position, onward.Size = UDim2.new(0, x, 1, -FOOT + 4), UDim2.new(1, -x - 10, 0, 16)
		group.Size = UDim2.fromOffset(
			WIDE,
			math.max(TOP + #named * LINE + FOOT, if promoted then MARK + 18 else 0)
		)

		local still = ConserveMotion.isOn()
		local move = Ms.seconds(Timings.panelOpenMs)
		group.Position = UDim2.new(1, if still then 0 else 60, 0.4, 0)
		HudKit.tween(group, move, { GroupTransparency = 0, Position = UDim2.fromScale(1, 0.4) })
		sheen.BackgroundTransparency = 1
		if milestone and not still then
			sheen.BackgroundTransparency = 0.65
			sheen.Position = UDim2.fromScale(-0.4, 0)
			HudKit.tween(sheen, 0.9, { Position = UDim2.fromScale(1.1, 0) }, Enum.EasingStyle.Sine)
		end
		SfxController.play("LevelUp")
		local hold = Timings.levelToastMs
			* (if milestone then 1.8 elseif #named > 0 then 1.3 else 1)
		task.delay(Ms.seconds(hold), function()
			if turn == mine then
				HudKit.tween(group, Ms.seconds(Timings.discoveryFadeMs), { GroupTransparency = 1 })
			end
		end)
	end
end

return LevelToast
