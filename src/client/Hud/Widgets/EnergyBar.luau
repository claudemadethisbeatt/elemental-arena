--!strict
--[[
	The Elemental Energy bar: a label line (ENERGY and the value) over one slanted bar that eases toward the energy,
	with a thin mark at each ability cost of the fighter's style (off-white once the energy pays for it, muted before),
	so a player sees what each ability needs. The value is the published one plus the regeneration the server does not
	publish (HudFeed.energyLook); nothing published yet is an empty bar and "--".

	It is alive the way a resource is: thin diagonal stripes drift slowly inside the fill (faster and brighter while
	charging, in the accent's highlight while Awakened); while charging the fill blends toward the style accent's
	highlight and a thin bright edge leads it; each gain lights a short glow at the leading edge (merged into a soft
	steady glow while charging); a spend leaves the spent stretch as a deep-accent ghost that shrinks away and flashes
	the number; a cost mark that goes out of reach pulses once. Hud/EnergyLook makes those choices. The stripes and the
	glow live in an overlay above the bar, so the bar's own CanvasGroup re-renders only when the bar itself changes.
	The number stays plain on the plate, never under a glow. At MOTION.INTENSITY 0 there is no decorative motion.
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
local PAD = HudStyle.SPACE.XS
local LABEL_H = 10
-- The width of a cost mark and of the charging edge.
local MARK = HudStyle.SHAPE.RULE
-- The flow: a few thin stripes along the bar (a fixed pool), and the width of the gain glow at the leading edge.
local STRIPES = 5
local STRIPE_W = 2
local GLOW_W = 10
-- How solid the gain glow is at full strength, and the spent ghost.
local GLOW_ALPHA = 0.8
local GHOST_TRANSPARENCY = 0.35

type Tick = {
	layer: HudKit.SlantLayer,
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
	local plate = HudKit.plate(group, "EnergyPlate")
	plate.Size = UDim2.fromScale(1, 1)
	local name = HudKit.text(plate, FACE.LABEL, HudStyle.TEXT.LABEL, STYLE.MUTED)
	name.Name = "Label"
	name.Position = UDim2.fromOffset(PAD, 1)
	name.Text = "ENERGY"
	local value =
		HudKit.text(plate, FACE.DISPLAY, HudStyle.TEXT.BODY, STYLE.TEXT, Enum.TextXAlignment.Right)
	value.Name = "Value"
	value.Position = UDim2.fromOffset(PAD, 1)
	value.Text = "--"

	local bar: HudKit.SlantBar? = nil
	local fill: HudKit.SlantLayer? = nil
	local edge: HudKit.SlantLayer? = nil
	local ghost: HudKit.SlantLayer? = nil
	local fillGradient: UIGradient? = nil
	-- The overlay above the bar: the stripes and the gain glow (nil at MOTION.INTENSITY 0).
	local flow: HudKit.SlantBar? = nil
	local glow: HudKit.SlantLayer? = nil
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
	local fillLook: string? = nil
	local stripeColor: Color3? = nil
	local accent = HudKit.accent(nil)

	-- The box comes from the layout and a preset can change it: rebuild the bar to the new size.
	local function layout()
		local width, height = root.Size.X.Offset, root.Size.Y.Offset
		local inner = math.max(1, width - 2 * PAD)
		local barHeight = math.max(1, height - LABEL_H - 4)
		name.Size = UDim2.fromOffset(inner, LABEL_H)
		value.Size = UDim2.fromOffset(inner, LABEL_H)
		if bar then
			bar.group:Destroy()
		end
		if flow then
			flow.group:Destroy()
		end
		-- 1 px above the label line, 1 between it and the bar, 2 below.
		local made = HudKit.slantBar(plate, inner, barHeight, "EnergyTrack")
		made.group.Position = UDim2.fromOffset(PAD, LABEL_H + 2)
		made.layer("Track", STYLE.SURFACE)
		local newGhost = made.layer("Spent", accent.deep, GHOST_TRANSPARENCY)
		newGhost.setPixels(0, 0)
		-- White under a gradient: the gradient carries the fill's colors (ENERGY, toward the highlight while charging).
		local newFill = made.layer("Fill", Color3.new(1, 1, 1))
		newFill.setPixels(0, 0)
		fillGradient = HudKit.blend(newFill.frame, STYLE.ENERGY, STYLE.ENERGY)
		local newEdge = made.layer("Edge", STYLE.TEXT)
		newEdge.setPixels(0, 0)
		bar, fill, edge, ghost = made, newFill, newEdge, newGhost
		table.clear(stripes)
		flow, glow = nil, nil
		if INTENSITY > 0 then
			-- On the widget's frame, outside its CanvasGroup (the plate fills it, so the positions match): the stripes
			-- move every frame, and inside the group each move would re-render the whole widget. Over the content,
			-- under the layout editor's handle; it follows the layout's opacity by hand.
			local over = HudKit.slantBar(root, inner, barHeight, "EnergyFlow")
			over.group.Position = made.group.Position
			over.group.ZIndex = 2
			over.group.GroupTransparency = group.GroupTransparency
			for _ = 1, STRIPES do
				local stripe = over.layer("Stripe", STYLE.TEXT, 1)
				stripe.setPixels(0, 0)
				table.insert(stripes, { layer = stripe, left = -1, width = -1 })
			end
			local newGlow = over.layer("Glow", Color3.new(1, 1, 1), 1)
			newGlow.setPixels(0, 0)
			-- Brightest at the leading edge.
			HudKit.blend(newGlow.frame, STYLE.ENERGY, STYLE.TEXT)
			flow, glow = over, newGlow
		end
		-- The marks went with the old bar: the next update makes them again.
		table.clear(ticks)
		drawnFill, drawnEdge, drawnGhost, fillLook = -1, -1, -1, nil
		drawnGlow, drawnGlowAt, drawnStripeAlpha, stripeColor = -1, -1, -1, nil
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
	local function rebuildTicks(on: HudKit.SlantBar, list: { HudFeed.EnergyTick })
		for _, tick in ticks do
			tick.layer.frame:Destroy()
		end
		table.clear(ticks)
		for _, tick in list do
			local mark = on.layer("CostMark", STYLE.MUTED)
			mark.setPixels(tick.fraction * on.span - MARK / 2, MARK)
			table.insert(ticks, { layer = mark, cost = tick.cost, pulse = math.huge, drawn = 0 })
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
			fillLook, stripeColor, drawnGhost = nil, nil, -1
			ghostLayer.frame.BackgroundColor3 = accent.deep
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
				tick.layer.frame.BackgroundColor3 = if affordable then STYLE.TEXT else STYLE.MUTED
			end
			-- Out of reach: one red pulse over the muted mark, then muted.
			if tick.pulse < LIFE.POP then
				tick.pulse += dt
				local strength = if tick.affordable
					then 0
					else HudMotion.pulse(tick.pulse, LIFE.POP) * INTENSITY
				if strength ~= tick.drawn then
					tick.drawn = strength
					tick.layer.frame.BackgroundColor3 = STYLE.MUTED:Lerp(STYLE.DANGER, strength)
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
				then ColorSequence.new(STYLE.ENERGY, accent.highlight)
				else ColorSequence.new(STYLE.ENERGY)
		end
		-- The edge rides the end of the fill while charging; a stretch of 0 hides it.
		local lead = if look.charging then reach else 0
		if lead ~= drawnEdge then
			drawnEdge = lead
			edgeLayer.setPixels(math.max(0, lead - MARK), math.min(MARK, lead))
		end
		if value.Text ~= look.text then
			value.Text = look.text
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
		local color = if awakened then accent.highlight else STYLE.TEXT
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
			flowClock = (flowClock + dt * speed) % LIFE.STRIPE_PERIOD
		end
		local phase = HudMotion.stripe(flowClock)
		for index, stripe in stripes do
			local left, width = EnergyLook.stripe(index, STRIPES, phase, made.span, reach, STRIPE_W)
			if left ~= stripe.left or width ~= stripe.width then
				stripe.left, stripe.width = left, width
				stripe.layer.setPixels(left, width)
			end
		end
	end
	return { update = update }
end

return EnergyBar
