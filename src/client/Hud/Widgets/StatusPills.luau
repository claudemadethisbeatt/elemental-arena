--!strict
--[[
	The statuses on the local fighter (Burning, Soaked): one small capsule per active status, in its element's color,
	with the seconds left and a thin bar that drains. Nothing is drawn while no status is on. The list of statuses is
	Config/Statuses, so a new status needs no change here; the server publishes when each ends
	(Shared/Presentation, CombatStatus<kind>Until) and HudFeed turns that into what to show.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local StatusesConfig = require(ReplicatedStorage.Shared.Config.Statuses)

local COLOR = HudKit.COLOR
local FONT = HudKit.FONT

local CHIP_WIDTH = 72
local CHIP_GAP = 6
local BAR_HEIGHT = 2

type Chip = { frame: Frame, label: TextLabel, bar: Frame, stroke: UIStroke }

local StatusPills = {}

local function buildChip(parent: Instance, kind: string): Chip
	local frame = Instance.new("Frame")
	frame.Name = "Status_" .. kind
	frame.Size = UDim2.fromOffset(CHIP_WIDTH, 26)
	frame.BackgroundColor3 = COLOR.BG
	frame.BackgroundTransparency = 0.22
	frame.BorderSizePixel = 0
	frame.ClipsDescendants = true
	frame.Visible = false
	frame.Parent = parent
	HudKit.corner(frame, UDim.new(0, 7))
	local stroke = HudKit.stroke(frame, COLOR.BORDER, 1, 0.3)

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 1, -BAR_HEIGHT)
	label.BackgroundTransparency = 1
	label.Font = FONT.TITLE
	label.TextSize = 9
	label.TextColor3 = COLOR.TEXT
	label.Text = ""
	label.Parent = frame

	local bar = Instance.new("Frame")
	bar.Name = "Remaining"
	bar.AnchorPoint = Vector2.new(0, 1)
	bar.Position = UDim2.fromScale(0, 1)
	bar.Size = UDim2.new(1, 0, 0, BAR_HEIGHT)
	bar.BackgroundColor3 = COLOR.EMBER
	bar.BorderSizePixel = 0
	bar.Parent = frame
	return { frame = frame, label = label, bar = bar, stroke = stroke }
end

function StatusPills.build(host: HudKit.Host): HudKit.Widget
	local _, group = host.register("StatusPills")

	-- One chip per kind of status, made once; the active ones are shown in order, longest first.
	local kinds: { string } = {}
	for kind in StatusesConfig do
		table.insert(kinds, kind)
	end
	table.sort(kinds)
	local chips: { [string]: Chip } = {}
	for _, kind in kinds do
		chips[kind] = buildChip(group, kind)
	end

	local function update(ctx: HudKit.Ctx)
		local character = ctx.character
		local active = HudFeed.statuses(function(kind: string): unknown
			return if character
				then character:GetAttribute(Presentation.statusAttribute(kind))
				else nil
		end, ctx.serverNow)
		for _, chip in chips do
			chip.frame.Visible = false
		end
		for index, status in active do
			local chip = chips[status.kind]
			local color = Color3.fromHex(status.color)
			chip.frame.Position = UDim2.fromOffset((index - 1) * (CHIP_WIDTH + CHIP_GAP), 0)
			chip.frame.Visible = true
			chip.label.Text =
				string.format("%s  %.1fs", string.upper(status.kind), status.secondsLeft)
			chip.stroke.Color = color
			chip.bar.BackgroundColor3 = color
			chip.bar.Size = UDim2.new(status.fraction, 0, 0, BAR_HEIGHT)
		end
	end

	return { update = update }
end

return StatusPills
