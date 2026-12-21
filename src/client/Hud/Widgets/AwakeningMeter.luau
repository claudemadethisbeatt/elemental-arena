--!strict
--[[
	The Awakening meter: no plate, floating on the world. A thin slanted gauge along the bottom of the box (one cell per
	step the server publishes the meter in) and, over it, a band that changes with the state, so each state differs in
	size and color, not only in its words. Everything comes from the two attributes the server publishes
	(Shared/Presentation) through HudFeed.awakeningLook: ready only at a full meter, the time left on the server's
	clock, nothing at all for a style with nothing to awaken (the frame stays registered so the layout stays valid,
	its content is hidden).
	Charging, a small tracked AWAKENING label and the percent sit on the gauge. The lit cells carry the style's
	gradient (deep, base, highlight) and heat with the meter (a slow shimmer); from CHARGE_START flames lick inside the
	gauge, more and taller toward full; close to ready the label and the percent take the accent and the percent
	grows. Ready, a bright sweep crosses the cells once, a large AWAKENING READY headline in the style's gradient pops
	in with a PRESS <key> chip beside it (not on a touch screen), and the gauge breathes slowly under a full blaze.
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
local CHIP_TEXT = AwakeningLook.tracked("PRESS " .. (HudFeed.bindingLabel("Awaken") or "--"))
local PAD = HudStyle.SPACE.XS
local GAP = HudStyle.SPACE.S
-- The headline's ink outline: solid, since its gradient fill can sit on a sky as bright as its gold end. May belong in
-- HudStyle beside TEXT_STROKE.
local HEADLINE_STROKE = 1.5
-- How far the gauge fades at the bottom of a ready breath, before MOTION.INTENSITY.
local BREATH_DEPTH = 0.35
-- An ember's side, as a share of the gauge's height.
local EMBER_SIZE = 0.28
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
}
-- One mote of the flame pool: a teardrop (a body diamond under a smaller tip) or, for a spark or an ember, the body.
type Mote = { box: Frame, body: Frame, tip: Frame, bodyBlend: UIGradient, tipBlend: UIGradient }
-- What the band shows: the charging line, the ready headline, the Awakened title, or that title fading out.
type Mode = "charging" | "ready" | "active" | "ending"

local AwakeningMeter = {}

function AwakeningMeter.build(host: HudKit.Host): HudKit.Widget
	local root, group = host.register("AwakeningMeter")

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

	-- The flames live in an overlay on the widget's own frame, outside its CanvasGroup: they move every frame while
	-- they burn, and inside the group each of those frames would re-render the whole meter. They burn inside the
	-- gauge's height, so they cover neither the text above it nor the widget above the meter. Over the content, under
	-- the layout editor's handle.
	local overlay = Instance.new("Frame")
	overlay.Name = "Flames"
	overlay.BackgroundTransparency = 1
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.ZIndex = 2
	overlay.Visible = false
	overlay.Parent = root
	local motes: { Mote } = {}
	-- The flame records, filled in place every frame (no new tables while the meter burns).
	local flameData: { HudMotion.Flame } = {}
	for index = 1, HudStyle.LIFE.FLAMES do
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
	-- Where the gauge's top edge starts, its length and size, for the flames.
	local flameLeft, flameSpan, gaugeHeight, gaugeBottom = 0, 0, 1, 1
	-- What is drawn, so a frame where nothing moved changes nothing inside a CanvasGroup.
	local cellsKey: number? = nil
	local shimmerDrawn = 0
	local breathDrawn = 0
	local modeKey: string? = nil
	local titleKey: string? = nil
	local wordDrawn: string? = nil
	local fadeDrawn = 0
	local stageDrawn: string? = nil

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

		if chip then
			chip.group:Destroy()
		end
		local chipSize = math.max(7, m.chip - 3)
		chipWidth = textWidth(CHIP_TEXT, chipSize, Enum.Font.TitilliumWeb)
			+ 2 * GAP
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
			})
		end
		local sweep = bar.layer("Sweep", HudKit.color(HudStyle.FLAME_CORE), 1)
		sweep.set(0, 0)
		gauge = bar
		sweepLayer = sweep
		-- Along the gauge's top edge (shifted right by the slant), standing on its bottom.
		flameLeft = PAD + m.gauge * HudStyle.SHAPE.SLANT_RATIO
		flameSpan = bar.span
		gaugeHeight = m.gauge
		gaugeBottom = m.gaugeTop + m.gauge
		cellsKey, modeKey, stageDrawn = nil, nil, nil
		shimmerDrawn = 0
		breathDrawn = 0
	end
	layout()
	root:GetPropertyChangedSignal("Size"):Connect(layout)

	local lastStyle: unknown = nil
	local accent = HudKit.accent(nil)
	local theme = AwakeningLook.theme(nil)
	-- The motes' colors drawn: the theme and the edge color they were painted for.
	local motesTheme: AwakeningLook.Theme? = nil
	local motesEdge: Color3? = nil
	local shown = 0
	local breath = 0
	-- The state seen last frame (nil while nothing is drawn), and how long ago each one-time motion started.
	local previous: AwakeningLook.State? = nil
	local sweepAge: number? = nil
	local popAge: number? = nil
	local dieAge: number? = nil
	-- The flames' and the shimmer's own clocks: the flames' runs faster in the last stretch without a jump.
	local flameClock, heatClock = 0, 0

	local function hideFlames()
		if overlay.Visible then
			overlay.Visible = false
		end
	end

	local function paintMotes(edge: Color3)
		if motesTheme == theme and motesEdge == edge then
			return
		end
		motesTheme, motesEdge = theme, edge
		local core = if theme.core then HudKit.color(theme.core) else accent.highlight
		local mid = core:Lerp(edge, 0.5)
		for index, mote in motes do
			local whole = theme.shape == "flame" and not AwakeningLook.isEmber(theme, index, #motes)
			mote.tip.Visible = whole
			mote.bodyBlend.Color = ColorSequence.new(core, edge)
			mote.tipBlend.Color = ColorSequence.new(mid, edge)
		end
	end

	local function drawFlames(
		intensity: number,
		reach: number,
		edge: Color3,
		dt: number,
		speed: number
	)
		if MOTION.INTENSITY <= 0 or intensity <= 0 or reach <= 0 then
			hideFlames()
			return
		end
		paintMotes(edge)
		if not overlay.Visible then
			overlay.Visible = true
		end
		flameClock += math.max(0, dt) * speed
		-- The layout's opacity setting fades the widget's group; the overlay is outside it, so it follows by hand.
		local opacity = (1 - group.GroupTransparency) * MOTION.INTENSITY
		local lick = AwakeningLook.lick(intensity)
		local count = #motes
		for index, flame in HudMotion.flames(flameClock, count, reach, intensity, flameData) do
			local mote = motes[index]
			local alpha = math.clamp(flame.alpha * opacity, 0, 1)
			if alpha <= 0.02 then
				if mote.box.Visible then
					mote.box.Visible = false
				end
				continue
			end
			local ember = AwakeningLook.isEmber(theme, index, count)
			local side = if ember
				then math.max(2, gaugeHeight * EMBER_SIZE)
				else math.max(3, gaugeHeight * 0.9 * flame.size)
			-- The theme's rise sets how far up the gauge a mote climbs; it never leaves the gauge.
			local room = math.max(0, gaugeHeight - side)
			local climb = math.min(
				1,
				(if ember then theme.emberRise else theme.rise) / HudStyle.LIFE.FLAME_RISE
			)
			local up = math.floor(flame.rise * lick * climb * room + 0.5)
			if not mote.box.Visible then
				mote.box.Visible = true
			end
			mote.box.Position = UDim2.fromOffset(flameLeft + flame.x * flameSpan, gaugeBottom - up)
			mote.box.Size = UDim2.fromOffset(side, side)
			mote.body.BackgroundTransparency = 1 - alpha
			mote.tip.BackgroundTransparency = 1 - alpha
		end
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
			-- An animation cut short by hiding must not come back frozen: end the sweep and the pop where they are.
			if sweepAge and sweepLayer then
				sweepLayer.set(0, 0)
			end
			if popAge then
				headScale.Scale = 1
			end
			previous, sweepAge, popAge, dieAge = nil, nil, nil, nil
			hideFlames()
			return
		end
		if styleId ~= lastStyle then
			lastStyle = styleId
			local element = HudFeed.element(styleId)
			accent = HudKit.accent(element)
			theme = AwakeningLook.theme(element)
			cellsKey, titleKey, stageDrawn = nil, nil, nil
		end
		local dt = math.max(0, ctx.dt)
		local state: AwakeningLook.State = look.state
		if state ~= previous then
			local events = AwakeningLook.events(previous, state)
			previous = state
			-- One-time motion is decoration: none at all when motion is turned off.
			if MOTION.INTENSITY > 0 then
				if events.sweep then
					-- A readiness sound would play here, once, if an authorized sound asset is ever added.
					sweepAge = 0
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
		local shimmer = 0
		if MOTION.INTENSITY > 0 and heat > 0 then
			heatClock += dt
			shimmer = AwakeningLook.shimmer(heatClock, heat * MOTION.INTENSITY)
		end
		if shimmer ~= shimmerDrawn then
			shimmerDrawn = shimmer
			local offset = Vector2.new(shimmer, 0)
			for _, cell in cells do
				cell.blend.Offset = offset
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
		drawFlames(
			intensity,
			reach,
			if urgent then accent.deep else accent.base,
			dt,
			AwakeningLook.speed(state, look.urgent)
		)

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
				local tone = if stage == "empty"
					then STYLE.MUTED
					elseif stage == "near" then accent.highlight
					else STYLE.TEXT
				stateText.TextColor3 = tone
				percentText.TextColor3 = tone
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
