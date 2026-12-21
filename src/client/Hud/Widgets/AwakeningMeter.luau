--!strict
--[[
	The Awakening meter: a bar that fills as the fighter lands and takes hits, a mark at its end where it is full,
	READY and the Awaken key once it is, and a gold banner with a draining timer while Awakened. Everything comes
	from the two attributes the server publishes (Shared/Presentation) through HudFeed.awakeningLook: ready only at
	a full meter, the time left on the server's clock, nothing at all for a style with nothing to awaken (the frame
	stays registered so the layout stays valid, its content is hidden). Cut from Developer 2's meter: the local
	meter, the consumed flag and the 75 percent gate, none of which this server has.
	The pulse is cosmetic and runs on the frame time; it is never compared with a published value.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudTheme = require("../HudTheme")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local COLOR = HudKit.COLOR
local FONT = HudKit.FONT
local SHADOW = Color3.fromHex("#1A0608")
local TRACK_DARK = Color3.fromHex("#0A0405")
-- Radians of pulse per second: a slow breath while ready or Awakened, a fast one in the last stretch.
local PULSE_CALM = 3.2
local PULSE_URGENT = 9
local AwakeningMeter = {}
local function label(
	parent: Instance,
	name: string,
	position: UDim2,
	size: UDim2,
	align: Enum.TextXAlignment,
	font: Enum.Font,
	text: string,
	color: Color3
): TextLabel
	local item = Instance.new("TextLabel")
	item.Name = name
	item.Position = position
	item.Size = size
	item.BackgroundTransparency = 1
	item.TextXAlignment = align
	item.Font = font
	item.TextSize = 9
	item.TextColor3 = color
	item.TextStrokeTransparency = 0.1
	item.TextStrokeColor3 = SHADOW
	item.Text = text
	item.Parent = parent
	return item
end
-- The gold diamond at the meter's left: a halo, a core and a letter.
local function mark(parent: Instance, position: UDim2, size: number)
	local root = Instance.new("Frame")
	root.Name = "Mark"
	root.Position = position
	root.Size = UDim2.fromOffset(size, size)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Parent = parent
	local halo = Instance.new("Frame")
	halo.Name = "Halo"
	halo.AnchorPoint = Vector2.new(0.5, 0.5)
	halo.Position = UDim2.fromScale(0.5, 0.5)
	halo.Size = UDim2.fromOffset(size * 0.78, size * 0.78)
	halo.Rotation = 45
	halo.BackgroundTransparency = 1
	halo.BorderSizePixel = 0
	halo.Parent = root
	HudKit.corner(halo, UDim.new(0, 4))
	HudKit.stroke(halo, COLOR.GOLD, 2, 0.4)
	local core = Instance.new("Frame")
	core.Name = "Core"
	core.AnchorPoint = Vector2.new(0.5, 0.5)
	core.Position = UDim2.fromScale(0.5, 0.5)
	core.Size = UDim2.fromOffset(size * 0.6, size * 0.6)
	core.Rotation = 45
	core.BackgroundColor3 = COLOR.GOLD
	core.BorderSizePixel = 0
	core.Parent = root
	HudKit.corner(core, UDim.new(0, 4))
	HudKit.gradient(core, Color3.new(1, 1, 1), Color3.fromHex("#8A6A6A"), 90)
	HudKit.stroke(core, COLOR.EMBER, 2, 0)
	local glyph = Instance.new("TextLabel")
	glyph.Name = "Letter"
	glyph.AnchorPoint = Vector2.new(0.5, 0.5)
	glyph.Position = UDim2.fromScale(0.5, 0.5)
	glyph.Size = UDim2.fromOffset(size, size * 0.5)
	glyph.BackgroundTransparency = 1
	glyph.Font = FONT.NUM
	glyph.TextSize = 10
	glyph.TextColor3 = COLOR.INK
	glyph.Text = "A"
	glyph.ZIndex = 3
	glyph.Parent = root
end
local INSET_Y = 2
local STROKE_REST = 1.6
local STROKE_PULSE = INSET_Y - STROKE_REST

function AwakeningMeter.build(host: HudKit.Host): HudKit.Widget
	local _, group = host.register("AwakeningMeter")
	-- Config/Input does not change while the HUD runs: read the key once.
	local key = HudFeed.bindingLabel("Awaken")
	local card, panelStroke = HudTheme.panel(group, { name = "AwakeningCard" })
	-- The stroke is drawn outside the panel and the widget clips at its own edge, so the thickest the stroke gets
	-- (STROKE_REST + STROKE_PULSE) must not exceed the smaller inset, the vertical one.
	card.Position = UDim2.fromOffset(3, INSET_Y)
	card.Size = UDim2.new(1, -6, 1, -2 * INSET_Y)
	-- Invisible until Awakened, then a gold tint that breathes (crimson in the last stretch).
	local banner = Instance.new("Frame")
	banner.Name = "AwakenedBanner"
	banner.Size = UDim2.fromScale(1, 1)
	banner.BackgroundColor3 = COLOR.GOLD
	banner.BackgroundTransparency = 1
	banner.BorderSizePixel = 0
	banner.Parent = card
	mark(card, UDim2.fromOffset(3, 0), 26)
	local title = label(
		card,
		"Title",
		UDim2.fromOffset(32, 0),
		UDim2.fromOffset(150, 13),
		Enum.TextXAlignment.Left,
		FONT.NUM,
		"Awakening",
		COLOR.GOLD
	)
	local value = label(
		card,
		"Value",
		UDim2.fromOffset(184, 0),
		UDim2.fromOffset(62, 13),
		Enum.TextXAlignment.Center,
		FONT.MONO,
		"-- / --",
		COLOR.TEXT
	)
	value.TextStrokeTransparency = 0.2
	local status = label(
		card,
		"Status",
		UDim2.fromOffset(248, 0),
		UDim2.fromOffset(100, 13),
		Enum.TextXAlignment.Right,
		FONT.MONO,
		"--",
		COLOR.MUTED
	)
	status.TextStrokeTransparency = 0.2
	local track = Instance.new("Frame")
	track.Name = "MeterTrack"
	track.Position = UDim2.fromOffset(32, 13)
	track.Size = UDim2.fromOffset(316, 9)
	track.BackgroundColor3 = TRACK_DARK
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = card
	HudKit.corner(track, UDim.new(0, 3))
	HudKit.stroke(track, Color3.fromHex("#050203"), 1.5, 0)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.BorderSizePixel = 0
	fill.ZIndex = 1
	fill.Parent = track
	local fire = Instance.new("UIGradient")
	fire.Color = HudTheme.FIRE
	fire.Parent = fill
	local gloss = Instance.new("Frame")
	gloss.Name = "Gloss"
	gloss.Size = UDim2.fromScale(1, 0.4)
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.BackgroundTransparency = 0.7
	gloss.BorderSizePixel = 0
	gloss.ZIndex = 2
	gloss.Parent = fill
	-- A thin sliver under the bar that drains over the whole Awakening (empty otherwise).
	local timerTrack = Instance.new("Frame")
	timerTrack.Name = "AwakenedTimer"
	timerTrack.Position = UDim2.fromOffset(32, 24)
	timerTrack.Size = UDim2.fromOffset(316, 2)
	timerTrack.BackgroundColor3 = TRACK_DARK
	timerTrack.BorderSizePixel = 0
	timerTrack.Parent = card
	local timerFill = Instance.new("Frame")
	timerFill.Name = "Fill"
	timerFill.Size = UDim2.fromScale(0, 1)
	timerFill.BackgroundColor3 = COLOR.GOLD
	timerFill.BorderSizePixel = 0
	timerFill.Parent = timerTrack
	-- The meter is ready only when full, so the gate is the end of the bar.
	local gate = Instance.new("Frame")
	gate.Name = "FullMark"
	gate.Position = UDim2.new(1, -3, -0.3, 0)
	gate.Size = UDim2.new(0, 3, 1.6, 0)
	gate.BackgroundColor3 = Color3.new(1, 1, 1)
	gate.BorderSizePixel = 0
	gate.ZIndex = 3
	gate.Parent = track
	local shown = 0
	local pulse = 0
	local function update(ctx: HudKit.Ctx)
		local character = ctx.character
		local look = HudFeed.awakeningLook(
			if character then character:GetAttribute(Presentation.styleAttribute()) else nil,
			if character
				then character:GetAttribute(Presentation.awakeningMeterAttribute())
				else nil,
			if character
				then character:GetAttribute(Presentation.awakeningUntilAttribute())
				else nil,
			ctx.serverNow,
			key
		)
		group.Visible = look.visible
		if not look.visible then
			shown = 0
			return
		end
		shown = HudFeed.approach(shown, look.fill, ctx.dt)
		pulse = (pulse + math.max(0, ctx.dt) * (if look.urgent then PULSE_URGENT else PULSE_CALM))
			% (2 * math.pi)
		local glow = 0.5 + 0.5 * math.sin(pulse)
		local active = look.state == "active"
		local lit = look.state ~= "charging"
		fill.Size = UDim2.fromScale(shown, 1)
		value.Text = look.valueText
		status.Text = look.statusText
		status.TextColor3 = if lit then COLOR.GOLD else COLOR.MUTED
		title.Text = if active then "AWAKENED" else "Awakening"
		title.TextColor3 = if active and look.urgent then COLOR.TEXT else COLOR.GOLD
		panelStroke.Color = if not lit
			then HudTheme.EDGE
			elseif look.urgent and glow > 0.5 then COLOR.CRIMSON
			else COLOR.GOLD
		panelStroke.Thickness = if lit then STROKE_REST + STROKE_PULSE * glow else STROKE_REST
		panelStroke.Transparency = if lit then 0.25 * (1 - glow) else 0
		banner.BackgroundColor3 = if look.urgent then COLOR.CRIMSON else COLOR.GOLD
		banner.BackgroundTransparency = if not active
			then 1
			elseif look.urgent then 0.55 - 0.3 * glow
			else 0.78 - 0.25 * glow
		timerFill.Size = UDim2.fromScale(look.timerFraction, 1)
		timerFill.BackgroundColor3 = if look.urgent then COLOR.CRIMSON else COLOR.GOLD
	end
	return { update = update }
end
return AwakeningMeter
