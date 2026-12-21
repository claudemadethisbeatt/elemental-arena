--!strict
--[[
	The Awakening meter: no plate, floating on the world. A thin slanted gauge along the bottom of the box (one cell per
	step the server publishes the meter in) and, over it, a band that changes with the state, so each state differs in
	size and color, not only in its words. Everything comes from the two attributes the server publishes
	(Shared/Presentation) through HudFeed.awakeningLook: ready only at a full meter, the time left on the server's
	clock, nothing at all for a style with nothing to awaken (the frame stays registered so the layout stays valid,
	its content is hidden).
	Charging, a small quiet AWAKENING label and a big percent sit on the gauge. The lit cells carry the style's
	gradient (deep, base, highlight) flowing slowly, and warm with the meter; behind the text, inside the box, flames
	rise from the gauge: small embers at first, then more, taller, faster and hotter toward a blaze at full. Close to
	ready the label and the percent take the accent and the percent grows. Ready, a bright sweep crosses the cells
	once, a large AWAKENING READY headline in the style's gradient pops in with a PRESS <key> chip beside it (not on a
	touch screen), a one-time AWAKENING READY banner sweeps in above the dock at the screen's center and fades, and
	the gauge breathes slowly under a full blaze. This widget alone shows the percent and the Awakened seconds.
	Awakened, the transformation's name takes the band at a smaller size with the seconds, the gauge drains with the
	time left, deeper and with faster flames in the last stretch; when it ends the name fades as the flames die down.
	The look by element is data in Hud/AwakeningLook; all of this motion is cosmetic and runs on the frame time, never
	compared with a published value.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")
local AwakeningConfig = require(ReplicatedStorage.Shared.Config.Awakening)
local AwakeningLook = require("../AwakeningLook")
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudMotion = require("../HudMotion")
local HudShapes = require("../HudShapes")
local HudStyle = require("../HudStyle")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local STYLE = HudKit.STYLE
local FACE = HudKit.FACE
local MOTION = HudStyle.MOTION
local CELLS = HudFeed.AWAKENING_CELLS
local CAST_NAME = string.upper(AwakeningConfig.cast.displayName)
local CHIP_TEXT = "PRESS " .. (HudFeed.bindingLabel("Awaken") or "--")
local PAD = HudStyle.SPACE.XS
local GAP = HudStyle.SPACE.S
-- The headline's ink outline: solid, since its gradient fill can sit on a sky as bright as its gold end. May belong in
-- HudStyle beside TEXT_STROKE.
local HEADLINE_STROKE = 2.5
-- The ready banner: its text size, its box, how far it sweeps in from the left, and the gap to the widget below.
local BANNER_SIZE = 44
local BANNER_BOX = Vector2.new(560, 56)
local BANNER_SWEEP = 160
local BANNER_GAP = 8
-- How far the gauge fades at the bottom of a ready breath, before MOTION.INTENSITY.
local BREATH_DEPTH = 0.35
-- The largest flame's side and an ember's, as shares of the box's height; under TIP_FROM pixels a flame is a bare
-- ember, without the tip that makes it a tongue.
local MOTE_SIZE = 0.5
local EMBER_SIZE = 0.09
local TIP_FROM = 7
-- How far the flames' roots are tucked under the gauge's top edge, and the least of the gauge they spread over.
local ROOT_TUCK = 3
local LEAST_REACH = 0.12
-- The gauge's gradient flows at least this hard while any of it is lit, one cell behind the other.
local FLOW_LEAST = 0.4
local FLOW_LAG = 0.18
-- The motes' gradients run bottom to top on screen: they are diamonds, turned 45 degrees.
local MOTE_ROTATION = -135
local WHITE = Color3.new(1, 1, 1)

-- shortcut: GetTextSize knows only the Enum fonts (regular weight, upright), so the bold faces are measured with the
-- regular one of the same family and widened by BOLD_WIDTH; switch to GetTextBoundsAsync (it yields) if text clips.
local BOLD_WIDTH = 1.1
local function textWidth(text: string, size: number, font: Enum.Font): number
	return TextService:GetTextSize(text, size, font, Vector2.new(2000, 200)).X * BOLD_WIDTH
end

-- The style's ramp (deep, base, highlight) at `at` along the gauge, 0 to 1.
local function ramp(low: Color3, mid: Color3, high: Color3, at: number): Color3
	return if at < 0.5 then low:Lerp(mid, at * 2) else mid:Lerp(high, at * 2 - 1)
end

type Cell = {
	layer: HudKit.SlantLayer,
	blend: UIGradient,
	left: number,
	span: number,
	drawn: number,
	shimmer: number,
}
-- One mote of the flame pool: a teardrop (a body diamond under a smaller tip) or, for a spark or an ember, the body.
type Mote = { box: Frame, body: Frame, tip: Frame, bodyBlend: UIGradient, tipBlend: UIGradient }
-- What the band shows: the charging line, the ready headline, the Awakened title, or that title fading out.
type Mode = "charging" | "ready" | "active" | "ending"

local AwakeningMeter = {}

function AwakeningMeter.build(host: HudKit.Host): HudKit.Widget
	-- How far into the ready banner we are (nil: not showing), and the banner itself (built below).
	local bannerAge: number? = nil
	local banner: TextLabel? = nil
	local function endBanner()
		bannerAge = nil
		if banner and banner.Visible then
			banner.Visible = false
		end
	end
	local root, group = host.register("AwakeningMeter", endBanner)

	-- Charging: the tracked label on the left and the percent on the right, both standing on the gauge.
	local stateText =
		HudKit.outline(HudKit.text(group, FACE.LABEL, HudStyle.TEXT.LABEL, STYLE.MUTED))
	stateText.Name = "State"
	stateText.TextYAlignment = Enum.TextYAlignment.Bottom
	local percentText = HudKit.outline(
		HudKit.text(group, FACE.NUMBER, HudStyle.TEXT.BODY, STYLE.MUTED, Enum.TextXAlignment.Right)
	)
	percentText.Name = "Percent"
	percentText.TextYAlignment = Enum.TextYAlignment.Bottom
	-- Solid ink around the percent: flames burn behind it.
	percentText.TextStrokeTransparency = 0

	-- Ready and Awakened: the headline, anchored on its right so its pop grows out of the gem's side.
	local headline = Instance.new("Frame")
	headline.Name = "Headline"
	headline.BackgroundTransparency = 1
	headline.AnchorPoint = Vector2.new(1, 0.5)
	headline.Visible = false
	headline.Parent = group
	local headScale = Instance.new("UIScale")
	headScale.Parent = headline
	-- White text under the style's gradient (a UIGradient multiplies the text's own color), fitted to its box.
	local title = HudKit.text(headline, FACE.DISPLAY, HudStyle.TEXT.TITLE, WHITE)
	title.Name = "Title"
	title.TextScaled = true
	local titleLimit = Instance.new("UITextSizeConstraint")
	titleLimit.Parent = title
	local titleBlend = HudKit.blend(title, WHITE, WHITE)
	local titleStroke = HudKit.stroke(title, STYLE.INK, HEADLINE_STROKE, 0)
	titleStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	local seconds = HudKit.outline(
		HudKit.text(
			headline,
			FACE.NUMBER,
			HudStyle.TEXT.DISPLAY,
			STYLE.TEXT,
			Enum.TextXAlignment.Right
		)
	)
	seconds.Name = "Seconds"
	seconds.Size = UDim2.fromScale(1, 1)

	-- The banner sits above the widget, outside its CanvasGroup (which would clip it), and follows the widget's
	-- opacity by hand. A label takes no input.
	local bannerLabel =
		HudKit.text(root, FACE.DISPLAY, BANNER_SIZE, WHITE, Enum.TextXAlignment.Center)
	bannerLabel.Name = "ReadyBanner"
	bannerLabel.AnchorPoint = Vector2.new(0.5, 1)
	bannerLabel.Size = UDim2.fromOffset(BANNER_BOX.X, BANNER_BOX.Y)
	bannerLabel.Text = "AWAKENING READY"
	bannerLabel.ZIndex = 3
	bannerLabel.Visible = false
	local bannerBlend = HudKit.blend(bannerLabel, WHITE, WHITE)
	local bannerStroke = HudKit.stroke(bannerLabel, STYLE.INK, HEADLINE_STROKE, 0)
	bannerStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	banner = bannerLabel

	-- The flames live in an overlay on the widget's own frame, outside its CanvasGroup: they move every frame while
	-- they burn, and inside the group each of those frames would re-render the whole meter. Under the content, so
	-- they burn behind the text and the gauge, and inside the box, so they cover no other widget.
	local overlay = Instance.new("Frame")
	overlay.Name = "Flames"
	overlay.BackgroundTransparency = 1
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.ZIndex = 0
	overlay.Visible = false
	overlay.Parent = root
	local motes: { Mote } = {}
	-- The flame records, filled in place every frame (no new tables while the meter burns).
	local flameData: { HudMotion.Flame } = {}
	for index = 1, AwakeningLook.POOL do
		local box = Instance.new("Frame")
		box.Name = "Mote" .. index
		box.BackgroundTransparency = 1
		box.AnchorPoint = Vector2.new(0.5, 1)
		box.Visible = false
		box.Parent = overlay
		local body = HudKit.diamond(box, 0, WHITE, "Body")
		body.Size = UDim2.fromScale(0.62, 0.62)
		body.Position = UDim2.fromScale(0.5, 0.62)
		local tip = HudKit.diamond(box, 0, WHITE, "Tip")
		tip.Size = UDim2.fromScale(0.4, 0.4)
		tip.Position = UDim2.fromScale(0.5, 0.3)
		table.insert(motes, {
			box = box,
			body = body,
			tip = tip,
			bodyBlend = HudKit.blend(body, WHITE, WHITE, MOTE_ROTATION),
			tipBlend = HudKit.blend(tip, WHITE, WHITE, MOTE_ROTATION),
		})
	end

	local gauge: HudKit.SlantBar? = nil
	local sweepLayer: HudKit.SlantLayer? = nil
	local chip: HudKit.SlantBar? = nil
	local cells: { Cell } = {}
	local metrics = AwakeningLook.metrics(1)
	local inner, chipWidth, secondsWidth = 1, 0, 0
	-- Where the gauge's top edge starts and its length, where the flames' roots are, the box's height, and where the
	-- percent begins.
	local flameLeft, flameSpan, flameBase, boxHeight, percentLeft = 0, 0, 1, 1, 0
	-- What is drawn, so a frame where nothing moved changes nothing inside a CanvasGroup.
	local cellsKey: number? = nil
	local breathDrawn = 0
	local modeKey: string? = nil
	local titleKey: string? = nil
	local wordDrawn: string? = nil
	local fadeDrawn = 0
	local stageDrawn: string? = nil

	local sweepAge: number? = nil

	-- The box comes from the layout and a preset can change it: rebuild the gauge and the chip to the new size.
	local function layout()
		local width, height = root.Size.X.Offset, root.Size.Y.Offset
		metrics = AwakeningLook.metrics(height)
		local m = metrics
		inner = math.max(1, width - 2 * PAD)
		local percentWidth = textWidth("100%", m.percentNear, Enum.Font.Oswald)
		stateText.Position = UDim2.fromOffset(PAD, 0)
		stateText.Size = UDim2.fromOffset(math.max(1, inner - percentWidth - GAP), m.band)
		stateText.TextSize = m.label
		percentText.Position = UDim2.fromOffset(PAD, 0)
		percentText.Size = UDim2.fromOffset(inner, m.band)
		headline.Position = UDim2.fromOffset(PAD + inner, m.band / 2)
		headline.Size = UDim2.fromOffset(inner, m.band)
		-- The seconds read larger than the name: the time is what the player watches while Awakened.
		seconds.TextSize = m.percentNear
		secondsWidth = textWidth(
			string.format("%.1fs", AwakeningConfig.durationSeconds),
			m.percentNear,
			Enum.Font.Oswald
		)

		-- A rebuilt box starts clean: no half-run sweep or banner.
		sweepAge = nil
		endBanner()

		if chip then
			chip.group:Destroy()
		end
		local chipSize = math.max(7, m.chip - 3)
		chipWidth = textWidth(CHIP_TEXT, chipSize, Enum.Font.TitilliumWeb)
			+ GAP
			+ m.chip * HudStyle.SHAPE.SLANT_RATIO
		local press = HudKit.slantBar(headline, chipWidth, m.chip, "PressChip")
		press.group.AnchorPoint = Vector2.new(1, 0.5)
		press.group.Position = UDim2.fromOffset(inner, m.band / 2)
		press.group.Visible = false
		press.layer("Fill", STYLE.TEXT)
		local chipText =
			HudKit.text(press.group, FACE.LABEL, chipSize, STYLE.INK, Enum.TextXAlignment.Center)
		chipText.Size = UDim2.fromScale(1, 1)
		chipText.ZIndex = 2
		chipText.Text = CHIP_TEXT
		chip = press

		if gauge then
			gauge.group:Destroy()
		end
		local bar = HudKit.slantBar(group, inner, m.gauge, "Gauge")
		bar.group.Position = UDim2.fromOffset(PAD, m.gaugeTop)
		table.clear(cells)
		for index, cell in HudShapes.cells(bar.span, CELLS, HudStyle.SHAPE.CELL_GAP) do
			bar.layer("Cell" .. index, STYLE.BG, HudStyle.TRACK_TRANSPARENCY)
				.setPixels(cell.left, cell.span)
			-- White under a gradient that carries the color: a UIGradient multiplies the frame's own color.
			local lit = bar.layer("Lit" .. index, WHITE)
			lit.setPixels(cell.left, 0)
			table.insert(cells, {
				layer = lit,
				blend = HudKit.blend(lit.frame, WHITE, WHITE),
				left = cell.left,
				span = cell.span,
				drawn = 0,
				shimmer = 0,
			})
		end
		local sweep = bar.layer("Sweep", HudKit.color(HudStyle.FLAME_CORE), 1)
		sweep.set(0, 0)
		gauge = bar
		sweepLayer = sweep
		-- Along the gauge's top edge (shifted right by the slant), standing on its bottom.
		flameLeft = PAD + m.gauge * HudStyle.SHAPE.SLANT_RATIO
		flameSpan = bar.span
		flameBase = m.gaugeTop + ROOT_TUCK
		boxHeight = height
		percentLeft = PAD + inner - percentWidth
		cellsKey, modeKey, stageDrawn = nil, nil, nil
		breathDrawn = 0
	end
	layout()
	root:GetPropertyChangedSignal("Size"):Connect(layout)

	local lastStyle: unknown = nil
	local lastCharacter: Model? = nil
	local accent = HudKit.accent(nil)
	local theme = AwakeningLook.theme(nil)
	-- The motes' colors drawn: the theme and the temperature they were painted for.
	local motesTheme: AwakeningLook.Theme? = nil
	local motesKey: number? = nil
	local shown = 0
	local breath = 0
	-- The state seen last frame (nil while nothing is drawn), and how long ago each one-time motion started.
	local previous: AwakeningLook.State? = nil
	local popAge: number? = nil
	local dieAge: number? = nil
	-- The flames' and the shimmer's own clocks: the flames' runs faster in the last stretch without a jump.
	local flameClock, heatClock = 0, 0

	local function hideFlames()
		if overlay.Visible then
			overlay.Visible = false
		end
	end

	-- Deep red embers warm to the accent with a near-white core; the last stretch of an Awakening is deep again.
	local function paintMotes(temperature: number, urgent: boolean)
		local key = if urgent then -1 else temperature
		if motesTheme == theme and motesKey == key then
			return
		end
		motesTheme, motesKey = theme, key
		local hot = if theme.core then HudKit.color(theme.core) else accent.highlight
		local core = if urgent then accent.base else accent.base:Lerp(hot, temperature)
		local edge = if urgent then accent.deep else accent.deep:Lerp(accent.base, temperature)
		local mid = core:Lerp(edge, 0.5)
		for _, mote in motes do
			mote.bodyBlend.Color = ColorSequence.new(core, edge)
			mote.tipBlend.Color = ColorSequence.new(mid, edge)
		end
	end

	local function drawFlames(
		intensity: number,
		reach: number,
		state: AwakeningLook.State,
		urgent: boolean,
		dt: number
	)
		if MOTION.INTENSITY <= 0 or intensity <= 0 or reach <= 0 then
			hideFlames()
			return
		end
		paintMotes(AwakeningLook.temperature(intensity), urgent)
		if not overlay.Visible then
			overlay.Visible = true
		end
		flameClock += math.max(0, dt) * AwakeningLook.speed(state, urgent, intensity)
		-- The layout's opacity setting fades the widget's group; the overlay is outside it, so it follows by hand.
		local opacity = (1 - group.GroupTransparency) * MOTION.INTENSITY
		local lick = AwakeningLook.lick(intensity)
		local largest = boxHeight * MOTE_SIZE * AwakeningLook.girth(intensity)
		local textFloor = metrics.band - metrics.percent * 0.25
		local count = #motes
		local lit = math.max(LEAST_REACH, reach)
		for index, flame in HudMotion.flames(flameClock, count, lit, intensity, flameData) do
			local mote = motes[index]
			if flame.alpha <= 0 then
				if mote.box.Visible then
					mote.box.Visible = false
				end
				continue
			end
			local ember = AwakeningLook.isEmber(theme, index, count)
			local side = math.floor(
				math.max(2, if ember then boxHeight * EMBER_SIZE else largest * flame.size) + 0.5
			)
			-- A flame climbs part of the way to the top of the box, an ember farther: neither leaves it.
			local room = math.max(0, flameBase - side)
			local climb = if ember then 1 else theme.rise / theme.emberRise
			local up = math.floor(flame.rise * lick * climb * room + 0.5)
			local half = side / 2
			local x = math.floor(flameLeft + half + flame.x * math.max(0, flameSpan - side) + 0.5)
			local veil = AwakeningLook.veil(flameBase - up - side < textFloor, x > percentLeft)
			local alpha = math.clamp(flame.alpha * opacity * veil, 0, 1)
			if not mote.box.Visible then
				mote.box.Visible = true
			end
			local tongue = theme.shape == "flame" and not ember and side >= TIP_FROM
			if mote.tip.Visible ~= tongue then
				mote.tip.Visible = tongue
			end
			mote.box.Position = UDim2.fromOffset(x, flameBase - up)
			mote.box.Size = UDim2.fromOffset(side, side)
			mote.body.BackgroundTransparency = 1 - alpha
			mote.tip.BackgroundTransparency = 1 - alpha
		end
	end

	-- The banner over the dock, centered on the screen's center line wherever the widget sits (on the desktop dock
	-- that is the widget's left edge).
	local function drawBanner(dt: number)
		local age = bannerAge
		if not age then
			return
		end
		age += dt
		local sweepLeft, alpha = AwakeningLook.banner(age)
		if not sweepLeft or host.isEditing() then
			endBanner()
			return
		end
		bannerAge = age
		local screenWidth, screenHeight = HudKit.viewport()
		local uiScale = root:FindFirstChildOfClass("UIScale")
		local scale = math.max(0.01, if uiScale then uiScale.Scale else 1)
		local center = root.AnchorPoint.X * root.Size.X.Offset
			+ (0.5 - root.Position.X.Scale) * screenWidth / scale
		local x = math.floor(center - sweepLeft * BANNER_SWEEP * MOTION.INTENSITY + 0.5)
		local transparency = 1 - alpha * (1 - group.GroupTransparency)
		-- Above the meter, or under it when the player put the meter too near the top.
		local top = root.Position.Y.Scale * screenHeight
			- root.AnchorPoint.Y * root.Size.Y.Offset * scale
		local height = bannerLabel.Size.Y.Offset
		local y = if top >= (height + BANNER_GAP) * scale
			then -BANNER_GAP
			else root.Size.Y.Offset + BANNER_GAP + height
		bannerLabel.Position = UDim2.fromOffset(x, y)
		bannerLabel.TextTransparency = transparency
		bannerStroke.Transparency = transparency
		bannerBlend.Offset = Vector2.new(-math.floor(sweepLeft * 20 + 0.5) / 20, 0)
		bannerLabel.Visible = true
	end

	-- Show the band's parts for a mode, and size the title for it: the ready headline fills the band and hugs the chip
	-- on the gem's side; the Awakened title is smaller, on the left, with the seconds on the right.
	local function applyMode(mode: Mode, chipShown: boolean)
		local key = mode .. (if chipShown then "+chip" else "")
		if key == modeKey then
			return
		end
		modeKey = key
		local charging = mode == "charging"
		stateText.Visible = charging
		percentText.Visible = charging
		headline.Visible = not charging
		seconds.Visible = mode == "active"
		if chip then
			chip.group.Visible = mode == "ready" and chipShown
		end
		if mode == "ready" then
			local right = inner - (if chipShown then chipWidth + GAP else 0)
			title.AnchorPoint = Vector2.new(1, 0)
			title.Position = UDim2.fromOffset(right, 0)
			title.Size = UDim2.fromOffset(math.max(1, right), metrics.band)
			title.TextXAlignment = Enum.TextXAlignment.Right
			titleLimit.MaxTextSize = metrics.headline
		else
			title.AnchorPoint = Vector2.new(0, 0)
			title.Position = UDim2.fromOffset(0, 0)
			title.Size = UDim2.fromOffset(math.max(1, inner - secondsWidth - GAP), metrics.band)
			title.TextXAlignment = Enum.TextXAlignment.Left
			titleLimit.MaxTextSize = metrics.title
		end
	end

	-- An animation cut short (hidden, a new life, another style) must not stay frozen half way.
	local function settle()
		if sweepAge and sweepLayer then
			sweepLayer.set(0, 0)
		end
		if popAge then
			headScale.Scale = 1
		end
	end

	local function update(ctx: HudKit.Ctx)
		local character = ctx.character
		local styleId = if character
			then character:GetAttribute(Presentation.styleAttribute())
			else nil
		local meter = if character
			then character:GetAttribute(Presentation.awakeningMeterAttribute())
			else nil
		local look = HudFeed.awakeningLook(
			styleId,
			meter,
			if character
				then character:GetAttribute(Presentation.awakeningUntilAttribute())
				else nil,
			ctx.serverNow
		)
		if group.Visible ~= look.visible then
			group.Visible = look.visible
		end
		local bar = gauge
		if not look.visible or not bar then
			shown = 0
			settle()
			previous, sweepAge, popAge, dieAge = nil, nil, nil, nil
			endBanner()
			hideFlames()
			return
		end
		if styleId ~= lastStyle or character ~= lastCharacter then
			lastStyle, lastCharacter = styleId, character
			-- Another style's or a new life's full meter did not just fill.
			shown = 0
			settle()
			previous, sweepAge, popAge, dieAge = nil, nil, nil, nil
			endBanner()
			local element = HudFeed.element(styleId)
			accent = HudKit.accent(element)
			theme = AwakeningLook.theme(element)
			cellsKey, titleKey, stageDrawn, motesTheme = nil, nil, nil, nil
			bannerBlend.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, accent.highlight),
				ColorSequenceKeypoint.new(0.5, accent.hot),
				ColorSequenceKeypoint.new(1, accent.base),
			})
		end
		local dt = math.max(0, ctx.dt)
		local state: AwakeningLook.State = look.state
		if state ~= previous then
			local events = AwakeningLook.events(previous, state)
			-- Until the server publishes a meter nothing has been seen, so a full one arriving after a respawn is not
			-- a meter that just filled.
			previous = if type(meter) == "number" or state == "active" then state else nil
			if state ~= "ready" then
				endBanner()
			end
			-- One-time motion is decoration: none at all when motion is turned off.
			if MOTION.INTENSITY > 0 then
				if events.sweep then
					-- A readiness sound would play here, once, if an authorized sound asset is ever added.
					sweepAge = 0
					if not host.isEditing() then
						bannerAge = 0
					end
				end
				if events.pop then
					popAge = 0
				end
				if events.dieDown then
					dieAge = 0
				end
			end
		end
		local active = state == "active"
		local ready = state == "ready"
		local urgent = active and look.urgent
		shown = HudFeed.approach(shown, look.fill, ctx.dt)
		for index, cell in cells do
			local share = HudFeed.cellShare(shown, index, CELLS)
			if share ~= cell.drawn then
				cell.drawn = share
				cell.layer.setPixels(cell.left, cell.span * share)
			end
		end

		-- Heat: the lit cells carry the style's ramp, its deep end coming in as the meter builds; the last stretch
		-- deepens it. Each cell takes its own stretch of the ramp, so the gauge reads as one gradient.
		local heat = AwakeningLook.heat(state, look.fill, look.urgent)
		-- The heat moves in steps; urgent is a separate ramp, so it counts as a heat of its own.
		local key = if urgent then -1 else heat
		if key ~= cellsKey then
			cellsKey = key
			local low, mid, high
			if urgent then
				low, mid, high = accent.deep, accent.deep, accent.base
			else
				low, mid, high = accent.base:Lerp(accent.deep, heat), accent.base, accent.highlight
			end
			local span = math.max(1, bar.span)
			for _, cell in cells do
				cell.blend.Color = ColorSequence.new(
					ramp(low, mid, high, cell.left / span),
					ramp(low, mid, high, (cell.left + cell.span) / span)
				)
			end
		end
		-- The gradient flows along the gauge, each cell a little behind the one before it; still when nothing is lit.
		local flow = 0
		if MOTION.INTENSITY > 0 and shown > 0 then
			heatClock += dt
			flow = math.max(FLOW_LEAST, heat) * MOTION.INTENSITY
		end
		for index, cell in cells do
			local shimmer = AwakeningLook.shimmer(heatClock - index * FLOW_LAG, flow)
			if shimmer ~= cell.shimmer then
				cell.shimmer = shimmer
				cell.blend.Offset = Vector2.new(shimmer, 0)
			end
		end

		-- The ready sweep: one bright band across every cell, over the lit ones.
		local sweepAt = sweepAge
		local sweep = sweepLayer
		if sweepAt and sweep then
			sweepAt += dt
			local band = AwakeningLook.sweep(sweepAt)
			if band then
				sweepAge = sweepAt
				sweep.set(band.from, band.to)
				sweep.frame.BackgroundTransparency = 1 - band.strength * MOTION.INTENSITY
			else
				sweepAge = nil
				sweep.set(0, 0)
			end
		end

		-- One slow breath per READY_PERIOD while ready; still otherwise.
		breath = if ready then (breath + dt / MOTION.READY_PERIOD) % 1 else 0
		local fade = BREATH_DEPTH * MOTION.INTENSITY * (0.5 - 0.5 * math.cos(2 * math.pi * breath))
		if fade ~= breathDrawn then
			breathDrawn = fade
			bar.group.GroupTransparency = fade
		end

		-- Flames along the lit part: by the meter while charging, a blaze ready and Awakened, then dying down.
		local intensity = AwakeningLook.intensity(state, look.fill)
		local reach = shown
		local glow = 0
		local dieAt = dieAge
		if dieAt then
			dieAt += dt
			local glowReach
			glow, glowReach = AwakeningLook.afterglow(dieAt)
			dieAge = if glow > 0 then dieAt else nil
			intensity = math.max(intensity, glow)
			reach = math.max(reach, glowReach)
		end
		drawFlames(intensity, reach, state, urgent, dt)
		drawBanner(dt)

		-- The band. An Awakening that just ended keeps its name, fading with the flames, before the charging line
		-- comes back.
		local ending = dieAge ~= nil and not (active or ready)
		local mode: Mode = if active
			then "active"
			elseif ready then "ready"
			elseif ending then "ending"
			else "charging"
		applyMode(mode, ready and UserInputService.KeyboardEnabled)
		if mode == "charging" then
			local stage = AwakeningLook.stage(state, look.fill, look.urgent)
			if stage ~= stageDrawn then
				stageDrawn = stage
				stateText.TextColor3 = if stage == "near" then accent.highlight else STYLE.MUTED
				percentText.TextColor3 = if stage == "empty"
					then STYLE.MUTED
					elseif stage == "near" then accent.highlight
					else STYLE.TEXT
				percentText.TextSize = if stage == "near"
					then metrics.percentNear
					else metrics.percent
			end
			-- Tracked only when the word changes: spacing it out builds a table.
			if look.statusText ~= wordDrawn then
				wordDrawn = look.statusText
				stateText.Text = AwakeningLook.tracked(look.statusText)
			end
			local percent =
				AwakeningLook.percent(if type(meter) == "number" then look.fill else nil)
			if percentText.Text ~= percent then
				percentText.Text = percent
			end
		else
			local name = if ready then look.statusText else CAST_NAME
			if title.Text ~= name then
				title.Text = name
			end
			-- The style's gradient, gold to red across the title; deeper in the last stretch.
			local titleLook = if urgent then "urgent" else "lit"
			if titleLook ~= titleKey then
				titleKey = titleLook
				titleBlend.Color = if urgent
					then ColorSequence.new({
						ColorSequenceKeypoint.new(0, accent.base),
						ColorSequenceKeypoint.new(0.5, accent.deep),
						ColorSequenceKeypoint.new(1, accent.deep),
					})
					else ColorSequence.new({
						ColorSequenceKeypoint.new(0, accent.highlight),
						ColorSequenceKeypoint.new(0.5, accent.base),
						ColorSequenceKeypoint.new(1, accent.deep),
					})
			end
			local titleFade = if mode == "ending" then 1 - glow else 0
			if titleFade ~= fadeDrawn then
				fadeDrawn = titleFade
				title.TextTransparency = titleFade
				titleStroke.Transparency = titleFade
			end
			if active and seconds.Text ~= look.valueText then
				seconds.Text = look.valueText
			end
		end
		local popAt = popAge
		if popAt then
			popAt += dt
			popAge = if popAt < HudStyle.LIFE.POP then popAt else nil
			headScale.Scale = 1 + (AwakeningLook.pop(popAt) - 1) * MOTION.INTENSITY
		end
	end
	return { update = update }
end

return AwakeningMeter
