--!strict
--[[
	The Awakening meter: a label line (the state word on the left, the meter or the time left on the right) over a
	slanted gauge with one cell per step the server publishes the meter in. Everything comes from the two attributes
	the server publishes (Shared/Presentation) through HudFeed.awakeningLook: ready only at a full meter, the time
	left on the server's clock, nothing at all for a style with nothing to awaken (the frame stays registered so the
	layout stays valid, its content is hidden).
	Charging, the lit cells are off-white and warm toward the accent as the meter builds (a slow heat shimmer), and
	from CHARGE_START flames lick along the lit part of the meter's top edge, more and taller toward full. Ready, a
	bright sweep crosses the cells once, the AWAKENING READY slab pops in, every cell takes the accent and the gauge
	breathes slowly under a full blaze. Awakened, the cells drain with the time left, the transformation's name and
	the seconds stay on the label line, and the flames burn along what remains (the deep accent and faster in the
	last stretch); when it ends they die down. The look by element is data in Hud/AwakeningLook; all of this motion
	is cosmetic and runs on the frame time, never compared with a published value.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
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
-- HudFeed's ready word, here only to size the slab before the first frame.
local READY_NAME = "AWAKENING READY"
local PAD = HudStyle.SPACE.XS
local LABEL_H = 10
-- The seconds left read a size up while Awakened: the time is what the player watches then.
local ACTIVE_VALUE_SIZE = HudStyle.TEXT.BODY + 2
-- How far the gauge fades at the bottom of a ready breath, before MOTION.INTENSITY.
local BREATH_DEPTH = 0.35
-- An ember's side, as a share of the gauge's height.
local EMBER_SIZE = 0.28
-- A lit cell's frame is taller than the gauge (Hud/HudShapes.slab), so its heat gradient keeps its two colors in the
-- middle, the part the gauge shows.
local HEAT_LOW_AT, HEAT_HIGH_AT = 0.3, 0.7
-- The gradients run bottom to top on screen: -90 for an upright cell layer, and -135 for a mote's diamonds, which
-- are turned 45 degrees.
local HEAT_ROTATION = -90
local MOTE_ROTATION = -135
local WHITE = Color3.new(1, 1, 1)

-- shortcut: measured with the Enum font nearest FACE.DISPLAY (same family and weight, upright) because the exact
-- measure, GetTextBoundsAsync, yields; switch to it if a name is ever clipped.
local function textWidth(text: string, size: number): number
	return TextService:GetTextSize(text, size, Enum.Font.GothamBlack, Vector2.new(1000, 100)).X
end

local function heatSequence(low: Color3, high: Color3): ColorSequence
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, low),
		ColorSequenceKeypoint.new(HEAT_LOW_AT, low),
		ColorSequenceKeypoint.new(HEAT_HIGH_AT, high),
		ColorSequenceKeypoint.new(1, high),
	})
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

local AwakeningMeter = {}

function AwakeningMeter.build(host: HudKit.Host): HudKit.Widget
	local root, group = host.register("AwakeningMeter")
	local plate = HudKit.plate(group, "AwakeningPlate")
	plate.Size = UDim2.fromScale(1, 1)
	local stateText = HudKit.text(plate, FACE.LABEL, HudStyle.TEXT.LABEL, STYLE.MUTED)
	stateText.Name = "State"
	stateText.Position = UDim2.fromOffset(PAD, 1)
	local value =
		HudKit.text(plate, FACE.DISPLAY, HudStyle.TEXT.BODY, STYLE.TEXT, Enum.TextXAlignment.Right)
	value.Name = "Value"
	value.Position = UDim2.fromOffset(PAD, 1)
	-- A slab on the label line in place of the state word: AWAKENING READY, then the transformation's name.
	local slabWidth = math.max(
		textWidth(CAST_NAME, HudStyle.TEXT.LABEL),
		textWidth(READY_NAME, HudStyle.TEXT.LABEL)
	) + 2 * PAD + LABEL_H * HudStyle.SHAPE.SLANT_RATIO
	local slab = HudKit.slantBar(plate, slabWidth, LABEL_H, "NameSlab")
	-- Centered on the label line so its pop grows from the middle of the line.
	slab.group.AnchorPoint = Vector2.new(0, 0.5)
	slab.group.Position = UDim2.fromOffset(PAD, 1 + LABEL_H / 2)
	slab.group.Visible = false
	local slabScale = Instance.new("UIScale")
	slabScale.Parent = slab.group
	local slabFill = slab.layer("Fill", STYLE.TEXT)
	local slabText = HudKit.text(
		slab.group,
		FACE.DISPLAY,
		HudStyle.TEXT.LABEL,
		STYLE.INK,
		Enum.TextXAlignment.Center
	)
	slabText.Size = UDim2.fromScale(1, 1)
	slabText.ZIndex = 2
	slabText.Text = CAST_NAME
	local widestValue =
		textWidth(string.format("%.1fs", AwakeningConfig.durationSeconds), ACTIVE_VALUE_SIZE)

	-- The flames live in an overlay on the widget's own frame, outside its CanvasGroup: they move every frame while
	-- they burn, and inside the group each of those frames would re-render the whole meter. They burn over the gauge's
	-- cells, inside its height, so they cover neither its text nor the widget above it (the desktop hotbar sits
	-- just over the meters). Over the content, under the layout editor's handle.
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
	local cells: { Cell } = {}
	local slabFits = false
	-- Where the gauge's lit part starts along the meter's top edge, and the gauge's size, for the flames.
	local flameLeft, flameSpan, gaugeHeight, gaugeBottom = 0, 0, 1, 1
	-- What is drawn, so a frame where nothing moved changes nothing inside a CanvasGroup.
	local heatLow: Color3? = nil
	local heatAt, heatTone = 0, Color3.new()
	local shimmerDrawn = 0
	local breathDrawn = 0

	-- The box comes from the layout and a preset can change it: rebuild the gauge to the new size.
	local function layout()
		local width, height = root.Size.X.Offset, root.Size.Y.Offset
		local inner = math.max(1, width - 2 * PAD)
		stateText.Size = UDim2.fromOffset(inner, LABEL_H)
		value.Size = UDim2.fromOffset(inner, LABEL_H)
		slabFits = slabWidth + HudStyle.SPACE.S + widestValue <= inner
		if gauge then
			gauge.group:Destroy()
		end
		-- 1 px above the label line, 1 between it and the gauge, 2 below.
		local barHeight = math.max(1, height - LABEL_H - 4)
		local bar = HudKit.slantBar(plate, inner, barHeight, "Gauge")
		bar.group.Position = UDim2.fromOffset(PAD, LABEL_H + 2)
		table.clear(cells)
		for index, cell in HudShapes.cells(bar.span, CELLS, HudStyle.SHAPE.CELL_GAP) do
			bar.layer("Cell" .. index, STYLE.SURFACE).setPixels(cell.left, cell.span)
			-- White under a gradient that carries the color: a UIGradient multiplies the frame's own color.
			local lit = bar.layer("Lit" .. index, WHITE)
			lit.setPixels(cell.left, 0)
			table.insert(cells, {
				layer = lit,
				blend = HudKit.blend(lit.frame, STYLE.TEXT, STYLE.TEXT, HEAT_ROTATION),
				left = cell.left,
				span = cell.span,
				drawn = 0,
			})
		end
		local sweep = bar.layer("Sweep", HudKit.color(HudStyle.FLAME_CORE), 1)
		sweep.set(0, 0)
		gauge = bar
		sweepLayer = sweep
		-- Over the gauge's top edge (shifted right by the slant), so the flames stand above the lit cells.
		flameLeft = PAD + barHeight * HudStyle.SHAPE.SLANT_RATIO
		flameSpan = bar.span
		gaugeHeight = barHeight
		gaugeBottom = LABEL_H + 2 + barHeight
		heatLow = nil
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

	local function update(ctx: HudKit.Ctx)
		local character = ctx.character
		local styleId = if character
			then character:GetAttribute(Presentation.styleAttribute())
			else nil
		local look = HudFeed.awakeningLook(
			styleId,
			if character
				then character:GetAttribute(Presentation.awakeningMeterAttribute())
				else nil,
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
				slabScale.Scale = 1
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
			heatLow = nil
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
		local tone = if active and look.urgent
			then accent.deep
			elseif active or ready then accent.highlight
			else STYLE.TEXT
		shown = HudFeed.approach(shown, look.fill, ctx.dt)
		for index, cell in cells do
			local share = HudFeed.cellShare(shown, index, CELLS)
			if share ~= cell.drawn then
				cell.drawn = share
				cell.layer.setPixels(cell.left, cell.span * share)
			end
		end

		-- Heat: the lit cells blend from the deep accent to the highlight, more as the meter builds, and drift slowly.
		local heat = AwakeningLook.heat(state, look.fill, look.urgent)
		-- Heat moves in steps, so the colors are worked out only when the step or the tone changes.
		if heatLow == nil or heat ~= heatAt or tone ~= heatTone then
			heatAt, heatTone = heat, tone
			local low, high = tone:Lerp(accent.deep, heat), tone:Lerp(accent.highlight, heat)
			heatLow = low
			local sequence = heatSequence(low, high)
			for _, cell in cells do
				cell.blend.Color = sequence
			end
		end
		local shimmer = 0
		if MOTION.INTENSITY > 0 and heat > 0 then
			heatClock += dt
			shimmer = AwakeningLook.shimmer(heatClock, heat * MOTION.INTENSITY)
		end
		if shimmer ~= shimmerDrawn then
			shimmerDrawn = shimmer
			local offset = Vector2.new(0, shimmer)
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
		local dieAt = dieAge
		if dieAt then
			dieAt += dt
			local glow, glowReach = AwakeningLook.afterglow(dieAt)
			dieAge = if glow > 0 then dieAt else nil
			intensity = math.max(intensity, glow)
			reach = math.max(reach, glowReach)
		end
		drawFlames(
			intensity,
			reach,
			if active and look.urgent then accent.deep else accent.base,
			dt,
			AwakeningLook.speed(state, look.urgent)
		)

		local showSlab = (active or ready) and slabFits
		if slab.group.Visible ~= showSlab then
			slab.group.Visible = showSlab
			stateText.Visible = not showSlab
		end
		if showSlab then
			local slabColor = if look.urgent then accent.deep else accent.base
			if slabFill.frame.BackgroundColor3 ~= slabColor then
				slabFill.frame.BackgroundColor3 = slabColor
			end
			local slabName = if active then CAST_NAME else look.statusText
			if slabText.Text ~= slabName then
				slabText.Text = slabName
			end
		end
		local popAt = popAge
		if popAt then
			popAt += dt
			popAge = if popAt < HudStyle.LIFE.POP then popAt else nil
			slabScale.Scale = 1 + (AwakeningLook.pop(popAt) - 1) * MOTION.INTENSITY
		end
		local wordColor = if active or ready then tone else STYLE.MUTED
		if stateText.Text ~= look.statusText then
			stateText.Text = look.statusText
		end
		if stateText.TextColor3 ~= wordColor then
			stateText.TextColor3 = wordColor
		end
		local valueSize = if active then ACTIVE_VALUE_SIZE else HudStyle.TEXT.BODY
		if value.TextSize ~= valueSize then
			value.TextSize = valueSize
		end
		if value.Text ~= look.valueText then
			value.Text = look.valueText
		end
	end
	return { update = update }
end

return AwakeningMeter
