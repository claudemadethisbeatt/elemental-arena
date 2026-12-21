--!strict
--[[
	The Elemental Energy bar: a slim bar under the Awakening meter, with a readout, a mark at each ability cost of the
	fighter's style (so a player sees what each ability needs, and the mark lights once it is paid for), and a gold
	tint with a slow shimmer while the fighter charges. Developer 2's HUD has no energy bar; this follows the look of
	the meter above it. The value is the published one plus the regeneration the server does not publish
	(HudFeed.energyLook); nothing published yet is an empty bar and "--". The shimmer is cosmetic and runs on the
	frame time.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudTheme = require("../HudTheme")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local COLOR = HudKit.COLOR
local FONT = HudKit.FONT
-- The resting tint: cool, so the bar is not mistaken for health (ember) or the Awakening meter (fire), and charging
-- (gold) is a different color at a glance.
local CALM = Color3.fromHex("#4E9BD1")
local SECONDS_PER_SWEEP = 1.6
local EnergyBar = {}
type Tick = { frame: Frame, cost: number }
function EnergyBar.build(host: HudKit.Host): HudKit.Widget
	local _, group = host.register("EnergyBar")
	-- Inset so the rim stroke is not clipped by the CanvasGroup.
	local track = Instance.new("Frame")
	track.Name = "EnergyTrack"
	track.Position = UDim2.fromOffset(3, 2)
	track.Size = UDim2.new(1, -6, 1, -4)
	track.BackgroundColor3 = Color3.fromHex("#0A0405")
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = group
	HudKit.corner(track, UDim.new(0, 4))
	local rim = HudKit.stroke(track, HudTheme.EDGE_SHADE, 1.5, 0)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = CALM
	fill.BorderSizePixel = 0
	fill.ClipsDescendants = true
	fill.ZIndex = 1
	fill.Parent = track
	HudKit.gradient(fill, Color3.new(1, 1, 1), Color3.fromHex("#9A9A9A"), 90)
	local gloss = Instance.new("Frame")
	gloss.Name = "Gloss"
	gloss.Size = UDim2.fromScale(1, 0.4)
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.BackgroundTransparency = 0.72
	gloss.BorderSizePixel = 0
	gloss.ZIndex = 2
	gloss.Parent = fill
	-- A bright band that sweeps along the filled part while charging.
	local shimmer = Instance.new("Frame")
	shimmer.Name = "Shimmer"
	shimmer.Size = UDim2.fromScale(1, 1)
	shimmer.BackgroundColor3 = Color3.new(1, 1, 1)
	shimmer.BorderSizePixel = 0
	shimmer.Visible = false
	shimmer.ZIndex = 3
	shimmer.Parent = fill
	local sweep = Instance.new("UIGradient")
	sweep.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.4, 1),
		NumberSequenceKeypoint.new(0.5, 0.6),
		NumberSequenceKeypoint.new(0.6, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	sweep.Parent = shimmer
	local readout = Instance.new("TextLabel")
	readout.Name = "Readout"
	readout.Position = UDim2.fromOffset(0, 0)
	readout.Size = UDim2.new(1, -8, 1, 0)
	readout.BackgroundTransparency = 1
	readout.TextXAlignment = Enum.TextXAlignment.Right
	readout.Font = FONT.NUM
	readout.TextSize = 10
	readout.TextColor3 = COLOR.TEXT
	readout.TextStrokeColor3 = Color3.fromHex("#1A0608")
	readout.TextStrokeTransparency = 0.1
	readout.Text = "ENERGY  --"
	readout.ZIndex = 5
	readout.Parent = track
	-- One mark per distinct ability cost of the style; rebuilt only when the style's set of costs changes.
	local ticks: { Tick } = {}
	local function sameTicks(list: { HudFeed.EnergyTick }): boolean
		if #list ~= #ticks then
			return false
		end
		for index, tick in list do
			if ticks[index].cost ~= tick.cost then
				return false
			end
		end
		return true
	end
	local function rebuildTicks(list: { HudFeed.EnergyTick })
		for _, tick in ticks do
			tick.frame:Destroy()
		end
		table.clear(ticks)
		for _, tick in list do
			local mark = Instance.new("Frame")
			mark.Name = "CostMark"
			mark.AnchorPoint = Vector2.new(0.5, 0)
			mark.Position = UDim2.fromScale(tick.fraction, 0)
			mark.Size = UDim2.new(0, 2, 1, 0)
			mark.BackgroundColor3 = COLOR.TEXT
			mark.BorderSizePixel = 0
			mark.ZIndex = 4
			mark.Parent = track
			table.insert(ticks, { frame = mark, cost = tick.cost })
		end
	end
	local phase = 0
	local function update(ctx: HudKit.Ctx)
		local character = ctx.character
		local look = HudFeed.energyLook(
			if character then character:GetAttribute(Presentation.styleAttribute()) else nil,
			if character then character:GetAttribute(Presentation.energyAttribute()) else nil,
			if character then character:GetAttribute(Presentation.energyAtAttribute()) else nil,
			if character then character:GetAttribute(Presentation.chargeGainAtAttribute()) else nil,
			ctx.serverNow
		)
		if not sameTicks(look.ticks) then
			rebuildTicks(look.ticks)
		end
		for _, tick in ticks do
			-- A mark is bright once the energy pays for its ability.
			tick.frame.BackgroundTransparency = if HudFeed.affordable(look.value, tick.cost)
				then 0.05
				else 0.6
		end
		fill.Size = UDim2.fromScale(look.fraction, 1)
		fill.BackgroundColor3 = if look.charging then COLOR.GOLD else CALM
		rim.Color = if look.charging then COLOR.GOLD else HudTheme.EDGE_SHADE
		readout.Text = "ENERGY  " .. look.text
		phase = (phase + math.max(0, ctx.dt) / SECONDS_PER_SWEEP) % 1
		sweep.Offset = Vector2.new(phase * 2 - 1, 0)
		shimmer.Visible = look.charging
	end
	return { update = update }
end
return EnergyBar
