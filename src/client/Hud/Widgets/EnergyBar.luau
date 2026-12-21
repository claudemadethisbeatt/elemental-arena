--!strict
--[[
	The Elemental Energy bar, floating on the world with no plate. Above the rail: a spark mark and a large ENERGY
	label in the energy color, a charging cue ("CHARGING >>>", or the chevrons where the word does not fit) while
	charging, and at the right the value big in the number face with a small "/max" from Config/Energy. Below them a
	thick slanted rail on the box's bottom edge, so it meets the ability strip on the desktop dock, filled amber to
	spark yellow (ENERGY_DEEP to ENERGY), with a thin white mark at each ability cost of the fighter's style (solid
	once the energy pays for it, faint before; the ability strip's cost text says the same in words). The value is the
	published one plus the regeneration the server does not publish (HudFeed.energyLook); nothing published yet is an
	empty rail and "--". The fill eases to the value and the number counts along with it, exact once it arrives.

	It is alive the way a resource is: a soft sheen (an animated gradient) and thin diagonal streaks drift inside the
	fill (faster while charging; the streaks brighter then, and in the style's deep color while Awakened); while
	charging the fill's leading end heats toward the style accent's highlight and a thin bright edge leads it; each
	gain lights a short glow at the leading edge (merged into a soft steady glow while charging); a spend leaves the
	spent stretch as an orange ghost that shrinks away and flashes the number; a cost mark that goes out of reach
	pulses red once. Hud/EnergyLook makes those choices and the layout. The sheen, streaks and glow live in an overlay
	above the bar, so the widget's CanvasGroup re-renders only when the bar itself changes. The number is never under a
	glow. At MOTION.INTENSITY 0 there is no decorative motion.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local EnergyConfig = require(ReplicatedStorage.Shared.Config.Energy)
local EnergyLook = require("../EnergyLook")
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudMotion = require("../HudMotion")
local HudStyle = require("../HudStyle")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local STYLE = HudKit.STYLE
local FACE = HudKit.FACE
local LIFE = HudStyle.LIFE
local INTENSITY = HudStyle.MOTION.INTENSITY
local WHITE = Color3.new(1, 1, 1)
-- The spark mark's zigzag, in shares of its side.
local BOLT = {
	Vector2.new(0.66, 0.08),
	Vector2.new(0.3, 0.54),
	Vector2.new(0.7, 0.46),
	Vector2.new(0.34, 0.92),
}
-- How solid the sheen crossing the fill is at its brightest.
local SHEEN_ALPHA = 0.55
-- The width of a cost mark and of the charging edge.
local MARK = HudStyle.SHAPE.RULE
-- How see-through a cost mark is while the energy does not pay for it.
local TICK_FAINT = 0.65
-- The width of a flow streak and of the gain glow at the leading edge.
local STRIPE_W = 3
local GLOW_W = 18
-- How solid the gain glow is at full strength, and the spent ghost.
local GLOW_ALPHA = 0.8
local GHOST_TRANSPARENCY = 0.45
-- The spent ghost: orange, apart from the spark-yellow fill for every style. May belong in HudStyle (ENERGY_SPENT).
local SPENT = HudKit.color("#FF7A1A")

type Tick = {
	frame: Frame,
	cost: number,
	affordable: boolean?,
	-- Seconds into its out-of-reach pulse (math.huge: none), and the strength last drawn.
	pulse: number,
	drawn: number,
}
type Stripe = { layer: HudKit.SlantLayer, left: number, width: number }

local EnergyBar = {}

function EnergyBar.build(host: HudKit.Host): HudKit.Widget
	local root, group = host.register("EnergyBar")
	local function label(labelName: string, face: Font, color: Color3, alignX: Enum.TextXAlignment?)
		local made = HudKit.outline(HudKit.text(group, face, HudStyle.TEXT.LABEL, color, alignX))
		made.Name = labelName
		made.TextYAlignment = Enum.TextYAlignment.Bottom
		return made
	end
	local value = label("Value", FACE.NUMBER, STYLE.TEXT, Enum.TextXAlignment.Right)
	value.Text = "--"
	local maximum = label("Max", FACE.NUMBER, STYLE.MUTED)
	maximum.Text = `/{EnergyConfig.max}`
	local name = label("Label", FACE.DISPLAY, STYLE.ENERGY)
	name.Text = "ENERGY"
	local charge = label("Charging", FACE.LABEL, STYLE.TEXT)
	charge.Visible = false
	-- The spark mark: a bolt of three strokes, sized by the layout.
	local spark = Instance.new("Frame")
	spark.Name = "Spark"
	spark.BackgroundTransparency = 1
	spark.Parent = group
	local strokes: { Frame } = {}
	for _ = 1, #BOLT - 1 do
		local stroke = Instance.new("Frame")
		stroke.AnchorPoint = Vector2.new(0.5, 0.5)
		stroke.BackgroundColor3 = STYLE.ENERGY
		stroke.BorderSizePixel = 0
		stroke.Parent = spark
		table.insert(strokes, stroke)
	end

	local box = EnergyLook.layout(1, 1, EnergyConfig.max)
	local bar: HudKit.SlantBar? = nil
	local fill: HudKit.SlantLayer? = nil
	local edge: HudKit.SlantLayer? = nil
	local ghost: HudKit.SlantLayer? = nil
	local fillGradient: UIGradient? = nil
	-- The overlay above the bar: the streaks and the gain glow (nil at MOTION.INTENSITY 0).
	local flow: HudKit.SlantBar? = nil
	local glow: HudKit.SlantLayer? = nil
	local sheen: HudKit.SlantLayer? = nil
	local sheenGradient: UIGradient? = nil
	local stripes: { Stripe } = {}
	-- One mark per distinct ability cost of the style; rebuilt only when the style's set of costs changes.
	local ticks: { Tick } = {}
	-- What is drawn, so a frame where nothing moved changes nothing inside a CanvasGroup.
	local drawnFill = -1
	local drawnEdge = -1
	local drawnGhost = -1
	local drawnGlow = -1
	local drawnGlowAt = -1
	local drawnFlash = -1
	local drawnStripeAlpha = -1
	local drawnSheen = -1
	local drawnSheenAt = -math.huge
	local fillLook: string? = nil
	local stripeColor: Color3? = nil
	local accent = HudKit.accent(nil)

	local function clearTicks()
		for _, tick in ticks do
			tick.frame:Destroy()
		end
		table.clear(ticks)
	end

	-- The box comes from the layout and a preset can change it: rebuild the bar to the new size.
	local function layout()
		box = EnergyLook.layout(root.Size.X.Offset, root.Size.Y.Offset, EnergyConfig.max)
		local function place(text: TextLabel, x: number, width: number, size: number)
			text.TextSize = size
			text.Position = UDim2.fromOffset(x, 0)
			text.Size = UDim2.fromOffset(width, box.row)
		end
		place(value, box.numberX, box.numberWidth, box.number)
		place(maximum, box.maxX, box.maxWidth, box.maxSize)
		place(name, box.labelX, box.labelWidth, box.labelSize)
		place(charge, box.chargeX, box.chargeWidth, box.chargeSize)
		charge.Text = box.chargeText
		local side = box.mark
		spark.Position = UDim2.fromOffset(0, box.row - (box.labelSize + side) / 2)
		spark.Size = UDim2.fromOffset(side, side)
		for index, stroke in strokes do
			local run = (BOLT[index + 1] - BOLT[index]) * side
			local middle = (BOLT[index + 1] + BOLT[index]) * side / 2
			stroke.Position = UDim2.fromOffset(middle.X, middle.Y)
			stroke.Size = UDim2.fromOffset(run.Magnitude, math.max(2, side * 0.18))
			stroke.Rotation = math.deg(math.atan2(run.Y, run.X))
		end
		if bar then
			bar.group:Destroy()
		end
		if flow then
			flow.group:Destroy()
		end
		local made = HudKit.slantBar(group, box.railWidth, box.railHeight, "EnergyRail")
		made.group.Position = UDim2.fromOffset(0, box.railY)
		made.layer("Track", STYLE.BG, HudStyle.TRACK_TRANSPARENCY)
		local newGhost = made.layer("Spent", SPENT, GHOST_TRANSPARENCY)
		newGhost.setPixels(0, 0)
		-- White under a gradient: the gradient carries the fill's colors (toward the highlight while charging).
		local newFill = made.layer("Fill", WHITE)
		newFill.setPixels(0, 0)
		fillGradient = HudKit.blend(newFill.frame, STYLE.ENERGY_DEEP, STYLE.ENERGY)
		local newEdge = made.layer("Edge", STYLE.TEXT)
		newEdge.setPixels(0, 0)
		bar, fill, edge, ghost = made, newFill, newEdge, newGhost
		table.clear(stripes)
		flow, glow, sheen, sheenGradient = nil, nil, nil, nil
		if INTENSITY > 0 then
			-- On the widget's frame, outside its CanvasGroup (at the same offset): the streaks move every frame, and
			-- inside the group each move would re-render the whole widget. Over the content, under the layout
			-- editor's handle; it follows the layout's opacity by hand.
			local over = HudKit.slantBar(root, box.railWidth, box.railHeight, "EnergyFlow")
			over.group.Position = made.group.Position
			over.group.ZIndex = 2
			over.group.GroupTransparency = group.GroupTransparency
			-- A soft band of light that crosses the fill: the animated gradient, out here with the streaks.
			local newSheen = over.layer("Sheen", WHITE, 1 - SHEEN_ALPHA * INTENSITY)
			newSheen.setPixels(0, 0)
			local band = HudKit.blend(newSheen.frame, WHITE, WHITE)
			band.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.3, 1),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(0.7, 1),
				NumberSequenceKeypoint.new(1, 1),
			})
			sheen, sheenGradient = newSheen, band
			for _ = 1, box.stripes do
				local stripe = over.layer("Stripe", WHITE, 1)
				stripe.setPixels(0, 0)
				table.insert(stripes, { layer = stripe, left = -1, width = -1 })
			end
			local newGlow = over.layer("Glow", WHITE, 1)
			newGlow.setPixels(0, 0)
			-- Brightest at the leading edge.
			HudKit.blend(newGlow.frame, STYLE.ENERGY, WHITE)
			flow, glow = over, newGlow
		end
		-- The marks are placed for the old rail: the next update makes them again.
		clearTicks()
		drawnFill, drawnEdge, drawnGhost, fillLook = -1, -1, -1, nil
		drawnGlow, drawnGlowAt, drawnStripeAlpha, stripeColor = -1, -1, -1, nil
		drawnSheen, drawnSheenAt = -1, -math.huge
	end
	layout()
	root:GetPropertyChangedSignal("Size"):Connect(layout)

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
	-- The marks stand out of the rail above and below, so they live beside it in the widget's group (the rail's own
	-- CanvasGroup would clip them to its height), leaning with its slant.
	local function rebuildTicks(on: HudKit.SlantBar, list: { HudFeed.EnergyTick })
		clearTicks()
		local slant = box.railHeight * HudStyle.SHAPE.SLANT_RATIO
		for _, tick in list do
			local mark = Instance.new("Frame")
			mark.Name = "CostMark"
			mark.AnchorPoint = Vector2.new(0.5, 0.5)
			mark.Position = UDim2.fromOffset(slant / 2 + tick.fraction * on.span, box.tickY)
			mark.Size = UDim2.fromOffset(MARK, box.tickHeight)
			mark.Rotation = math.deg(math.atan(HudStyle.SHAPE.SLANT_RATIO))
			mark.BackgroundColor3 = STYLE.TEXT
			mark.BackgroundTransparency = TICK_FAINT
			mark.BorderSizePixel = 0
			mark.ZIndex = 2
			mark.Parent = group
			table.insert(ticks, { frame = mark, cost = tick.cost, pulse = math.huge, drawn = 0 })
		end
	end

	local lastStyle: unknown = nil
	local lastCharacter: Model? = nil
	local shown = 0
	local track = EnergyLook.new()
	-- The stripes' own clock, advanced at the flow's speed so a change of speed never jumps them.
	local flowClock = 0
	local function update(ctx: HudKit.Ctx)
		local made, fillLayer, edgeLayer, ghostLayer = bar, fill, edge, ghost
		if not (made and fillLayer and edgeLayer and ghostLayer) then
			return
		end
		local character = ctx.character
		local styleId = if character
			then character:GetAttribute(Presentation.styleAttribute())
			else nil
		local look = HudFeed.energyLook(
			styleId,
			if character then character:GetAttribute(Presentation.energyAttribute()) else nil,
			if character then character:GetAttribute(Presentation.energyAtAttribute()) else nil,
			if character then character:GetAttribute(Presentation.chargeGainAtAttribute()) else nil,
			ctx.serverNow
		)
		local awakened = EnergyLook.awakened(
			if character
				then character:GetAttribute(Presentation.awakeningUntilAttribute())
				else nil,
			ctx.serverNow
		)
		local dt = if ctx.dt == ctx.dt then math.max(0, ctx.dt) else 0
		if styleId ~= lastStyle then
			lastStyle = styleId
			accent = HudKit.accent(HudFeed.element(styleId))
			fillLook, stripeColor = nil, nil
		end
		local newLife = character ~= lastCharacter
		if newLife then
			-- A new life starts fresh even when its energy is already published: no glow, ghost or eased fill from the
			-- last one, and its first affordability is a first look, not a mark going out of reach.
			lastCharacter = character
			EnergyLook.forget(track)
			for _, tick in ticks do
				tick.affordable = nil
				tick.pulse = math.huge
			end
		end
		EnergyLook.step(track, if look.known then look.value else nil, dt)
		if not sameTicks(look.ticks) then
			rebuildTicks(made, look.ticks)
		end
		for _, tick in ticks do
			local affordable = HudFeed.affordable(look.value, tick.cost)
			if affordable ~= tick.affordable then
				if EnergyLook.lost(tick.affordable, affordable) and INTENSITY > 0 then
					tick.pulse = 0
				end
				tick.affordable = affordable
				tick.drawn = 0
				tick.frame.BackgroundColor3 = STYLE.TEXT
				tick.frame.BackgroundTransparency = if affordable then 0 else TICK_FAINT
			end
			-- Out of reach: one solid red pulse over the faint mark, then faint.
			if tick.pulse < LIFE.POP then
				tick.pulse += dt
				local strength = if tick.affordable
					then 0
					else HudMotion.pulse(tick.pulse, LIFE.POP) * INTENSITY
				if strength ~= tick.drawn then
					tick.drawn = strength
					tick.frame.BackgroundColor3 = STYLE.TEXT:Lerp(STYLE.DANGER, strength)
					tick.frame.BackgroundTransparency = TICK_FAINT * (1 - strength)
				end
			end
		end
		shown = if newLife then look.fraction else HudFeed.approach(shown, look.fraction, ctx.dt)
		local reach = shown * made.span
		if reach ~= drawnFill then
			drawnFill = reach
			fillLayer.setPixels(0, reach)
		end
		local wanted = if look.charging then "charging" else "rest"
		if wanted ~= fillLook and fillGradient then
			fillLook = wanted
			fillGradient.Color = if look.charging
				then ColorSequence.new({
					ColorSequenceKeypoint.new(0, STYLE.ENERGY_DEEP),
					ColorSequenceKeypoint.new(0.5, STYLE.ENERGY),
					ColorSequenceKeypoint.new(1, accent.highlight),
				})
				else ColorSequence.new(STYLE.ENERGY_DEEP, STYLE.ENERGY)
		end
		-- The edge rides the end of the fill while charging; a stretch of 0 hides it.
		local lead = if look.charging then reach else 0
		if lead ~= drawnEdge then
			drawnEdge = lead
			edgeLayer.setPixels(math.max(0, lead - MARK), math.min(MARK, lead))
		end
		-- The number counts along with the fill and is exact once it arrives.
		local valueText = if look.known
			then tostring(EnergyLook.count(shown, look.fraction, look.value, EnergyConfig.max))
			else "--"
		if value.Text ~= valueText then
			value.Text = valueText
		end
		if charge.Visible ~= look.charging then
			charge.Visible = look.charging
		end
		if INTENSITY <= 0 then
			return
		end

		-- The spent stretch, from the fill's end up to what there was; whole pixels so it moves a few times only.
		local top = EnergyLook.ghost(track)
		local ghostReach = if top then math.floor(top / EnergyConfig.max * made.span) else 0
		if ghostReach ~= drawnGhost then
			drawnGhost = ghostReach
			ghostLayer.setPixels(0, ghostReach)
		end
		-- The number flashes toward the accent's highlight after a spend and settles back to plain text.
		local flash = EnergyLook.flash(track) * INTENSITY
		if flash ~= drawnFlash then
			drawnFlash = flash
			value.TextColor3 = STYLE.TEXT:Lerp(accent.highlight, flash)
		end

		local glowLayer = glow
		if not glowLayer then
			return
		end
		-- The gain glow at the leading edge.
		local strength = EnergyLook.glow(track) * INTENSITY
		if strength ~= drawnGlow then
			drawnGlow = strength
			glowLayer.frame.BackgroundTransparency = 1 - GLOW_ALPHA * strength
		end
		local glowAt = if strength > 0 then math.floor(reach) else 0
		if glowAt ~= drawnGlowAt then
			drawnGlowAt = glowAt
			local width = math.min(GLOW_W, glowAt)
			glowLayer.setPixels(glowAt - width, width)
		end
		if flow and flow.group.GroupTransparency ~= group.GroupTransparency then
			flow.group.GroupTransparency = group.GroupTransparency
		end
		-- The flow inside the fill: always drifting slowly, only while there is a fill to drift in.
		local speed, alpha = EnergyLook.flow(look.charging, awakened)
		-- White streaks; the style's deep color while Awakened, which reads on the yellow (its highlight would not).
		local color = if awakened then accent.deep else WHITE
		if color ~= stripeColor then
			stripeColor = color
			for _, stripe in stripes do
				stripe.layer.frame.BackgroundColor3 = color
			end
		end
		local stripeAlpha = alpha * INTENSITY
		if stripeAlpha ~= drawnStripeAlpha then
			drawnStripeAlpha = stripeAlpha
			for _, stripe in stripes do
				stripe.layer.frame.BackgroundTransparency = 1 - stripeAlpha
			end
		end
		if reach > 0 then
			flowClock = (flowClock + dt * speed) % EnergyLook.SHEEN_PERIOD
		end
		local sheenLayer, band = sheen, sheenGradient
		if sheenLayer and band then
			local length = math.floor(reach)
			if length ~= drawnSheen then
				drawnSheen = length
				sheenLayer.setPixels(0, length)
			end
			local offset = EnergyLook.sheen(flowClock)
			if offset ~= drawnSheenAt then
				drawnSheenAt = offset
				band.Offset = Vector2.new(offset, 0)
			end
		end
		local phase = HudMotion.stripe(flowClock)
		for index, stripe in stripes do
			local left, width =
				EnergyLook.stripe(index, #stripes, phase, made.span, reach, STRIPE_W)
			if left ~= stripe.left or width ~= stripe.width then
				stripe.left, stripe.width = left, width
				stripe.layer.setPixels(left, width)
			end
		end
	end
	return { update = update }
end

return EnergyBar
