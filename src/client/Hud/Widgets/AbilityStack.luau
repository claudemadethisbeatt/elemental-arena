--!strict
--[[
	The abilities: one slot per ability of the fighter's style, and the AWAKEN gem when the style can awaken, drawn in
	the box the layout gives (Hud/AbilityTileModel). A wide box (the Desktop and Minimalist dock) is one integrated
	strip: a translucent wine band with the style's gradient along its top rule, the slots on it split by thin slanted
	dividers, and the gem at its right end, rising over the band. Any other box (the touch presets' 2 x 2 block, the
	column) gets the same pieces without the band: each slot a colored tile, the gem a tile of its own.

	A slot is an icon plate (a parallelogram filled with the style's gradient, the icon in ink and hot), its keycap at
	the plate's top-left, its name and energy cost, and a hot underline while it is ready. An ability with an uploaded
	illustration (Config/HudImages) keeps the art's colors: its plate is a dark ember, the style's gradient is only its
	top rim and its underline, and the underline grows back as the cooldown runs. The slots draw what the
	server published (Shared/Presentation) and do nothing else: a cooldown refills the plate from `CombatAbility<n>
	ReadyAt` against the server's clock, the unaffordable hatching is a hint from the energy the server last published
	(the server decides whether a cast happens), and a touch or a click presses the same action the key does, through
	the controls every press shares (HudKit.bindControl). No state is told by color alone: a cooldown shows its seconds,
	an unaffordable cost is struck through and its plate hatched, the gem says AWAKEN, READY or AWAKENED. The gem
	shows no percent and no seconds (the Awakening gauge does): its flame grows and brightens with the meter.

	The slots belong to the style: when `CombatStyle` changes they are rebuilt (the old ones and their bindings go
	first), so a Vanguard shows its own slots and no empty one. A new box (a preset change) rebuilds them too.

	The slots answer what happens to them (the shapes of every motion are in Hud/AbilityTileModel): a cast of the local
	fighter presses its plate down, punches its icon, sweeps a flash across the plate, sends a diamond and a few embers
	out of it and flares its name; a cooldown's fill slides, and its end pops the plate once, shines across it and
	lights its keycap; a dim (spent, unaffordable, stunned, dead) fades in and out; a cost the fighter just lost shakes
	once; Awakening turns the band ember, heats the top rule, crossfades the names and runs a bright band along the
	rule. At rest only the strip's top rule shines now and then, and a ready gem turns its gradient and flickers. The
	pulse diamonds, embers and the rule's shine sit in an overlay beside the widget's CanvasGroup, so their motion does
	not re-render the slots.

	shortcut: the AWAKEN gem shows the meter's fill, READY or AWAKENED, never a cooldown: the server publishes none
	(only the meter and `CombatAwakeningUntil`).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AbilityCards = require(ReplicatedStorage.Shared.AbilityCards)
local AbilityTileModel = require("../AbilityTileModel")
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudIcons = require("../HudIcons")
local HudImages = require(ReplicatedStorage.Shared.Config.HudImages)
local HudKit = require("../HudKit")
local HudMotion = require("../HudMotion")
local HudShapes = require("../HudShapes")
local HudStyle = require("../HudStyle")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local STYLE = HudKit.STYLE
local FACE = HudKit.FACE
local TEXT = HudStyle.TEXT
local MOTION = HudStyle.MOTION
local LIFE = HudStyle.LIFE
local LEAN = AbilityTileModel.LEAN
-- Reduced motion turns every decorative motion off: none of that code runs.
local LIVE = MOTION.INTENSITY > 0

-- An icon on cooldown, unaffordable or out of reach: faded, its shape still readable.
local DIM_FADE = 0.62
-- Stunned or dead: how far the whole slot (plate, name, cost, keycap) and the gem fade.
local OUT_FADE = 0.55
-- The share of a cooldown already run: the style's gradient at this transparency, so the seconds on it read.
local COOL_FILL = 0.45
-- The pale wine wash under a refilling or unaffordable plate.
local WASH_TRANSPARENCY = 0.35
-- The red hatching of an unaffordable plate: stripes leaning with the plate, each this share of its length.
local HATCH = 5
local HATCH_WIDTH = 0.07
local HATCH_TRANSPARENCY = 0.2
-- The band's top rule, the ready underline and the cost's strike, in pixels.
local TOP_RULE = 3
local UNDERLINE = AbilityTileModel.UNDERLINE
local STRIKE = 2
-- The energy cost's size: well under a name's (TEXT.NAME). It may belong in HudStyle.
local COST_TEXT = 12
-- The icon's share of its plate's height, on the strip and on a touch tile.
local STRIP_ICON = 0.94
local TILE_ICON = 0.86
-- How far an illustrated icon's plate moves from the style's deep color toward ink: a deep ember under warm art.
local EMBER_PLATE = 0.55
-- How far the band's wine moves toward the style's deep and base colors while Awakened: ember, still dark enough for
-- white names.
local EMBER_MIX = 0.5
-- The slanted dividers between slots: hairlines, inset from the band's edges.
local DIVIDER_TRANSPARENCY = 0.82
local DIVIDER_INSET = 12
-- The gem's wine body: nearly solid, so its rising fill reads on a bright sky. It may belong in HudStyle.
local GEM_TRANSPARENCY = 0.18
-- The gem's inner rim, as a share of its body.
local RIM_SHARE = 0.62
-- How far the ready gem's rim fades at the top of its one breath; the fill under the ink text stays solid.
local BREATH_DEPTH = 0.35
-- How dim the Awakened gem's rim is at the low of its slow breath (it rises to solid).
local GLOW_DEPTH = 0.55
-- The flash over a whole plate at its peak: a cast, and a finished cooldown.
local CAST_PEAK = 0.5
local FLASH_PEAK = 0.3
-- The stripe that sweeps across a plate (its width as a share of the plate, its peak): a cast's, and the smaller one
-- of a finished cooldown.
local CAST_BAND = 0.45
local CAST_SHINE = 0.85
local DONE_BAND = 0.22
local DONE_SHINE = 0.65
-- A cast's embers: how many a slot keeps, their side in pixels, and how far they reach (a share of the plate's
-- height).
local SPARKS = 7
local SPARK_SIZE = 7
local SPARK_REACH = 0.75
-- How much a name grows as it flares.
local FLARE_GROW = 0.06
-- How strong the resting shine on the strip's top rule is (1 while Awakened).
local REST_SHINE = 0.6
-- The AWAKEN gem's flame: its side and the height of its middle (shares of the gem's box), its size when the meter is
-- empty, how much it flickers when ready, and how far an image of it fades when empty.
local EMBLEM = 0.48
local EMBLEM_AT = 0.36
local EMBLEM_MIN = 0.65
local FLICKER = 0.08
local EMBLEM_DIM = 0.45
-- The gem's word: READY is read first. It may belong in HudStyle.
local READY_TEXT = 14
-- The ready gem's gradient turns once in this many seconds, written in steps of this many degrees.
local TURN_PERIOD = 8
local TURN_STEP = 3

local STYLE_ATTRIBUTE = Presentation.styleAttribute()
local METER = Presentation.awakeningMeterAttribute()
local UNTIL = Presentation.awakeningUntilAttribute()
local ENERGY = Presentation.energyAttribute()
local ENERGY_AT = Presentation.energyAtAttribute()
local CHARGE_GAIN_AT = Presentation.chargeGainAtAttribute()

-- A bright band sliding along a rule, in the overlay: while Awakened, and at rest too when `rests` (the strip's rule).
type Flow = { clip: Frame, band: Frame, rests: boolean, last: number }

type Slot = {
	card: HudFeed.Card,
	-- The plate, its icon, keycap, seconds and underline: what a press and a pop scale.
	box: Frame,
	pop: UIScale,
	plate: CanvasGroup,
	-- The plate's usable length in pixels.
	span: number,
	wash: Frame,
	fill: HudKit.SlantLayer,
	hatch: { Frame },
	flash: Frame,
	sweep: HudKit.SlantLayer,
	-- An illustrated icon: a dark plate, the style's gradient on its top rim and underline only.
	image: boolean,
	rim: Frame?,
	icon: HudKit.IconView,
	iconScale: UIScale,
	-- Outside the widget's CanvasGroup, over the plate: the cast's embers.
	sparks: { Frame },
	sparking: boolean,
	seconds: TextLabel,
	underline: Frame,
	keycap: Frame,
	keyText: TextLabel,
	name: TextLabel?,
	nameScale: UIScale,
	cost: Frame,
	costAt: UDim2,
	costText: TextLabel,
	costMark: Frame,
	strike: Frame,
	-- Outside the widget's CanvasGroup, over the plate: the cast pulse.
	pulse: Frame,
	pulseStroke: UIStroke,
	-- The plate's height, which the pulse is sized from.
	size: number,
	binding: HudKit.Binding,
	note: AbilityCards.Note?,
	-- Server time of the local fighter's last cast of this ability.
	flashAt: number,
	-- Server time this ability's cooldown last finished, and it last became unaffordable.
	doneAt: number,
	poorAt: number,
	-- How far the dim and the out-of-reach fade have come in (0 to 1).
	dimIn: number,
	outIn: number,
	-- What was last drawn, so a property is set only when it changes.
	lastShade: number,
	lastTenths: number,
	lastReady: boolean?,
	lastPoor: boolean?,
	lastLit: boolean?,
	lastCooling: boolean?,
	lastFade: number,
	lastOut: number,
	lastAwake: number,
	lastScale: number,
	lastPulse: number,
	lastFlash: number,
	lastPunch: number,
	lastSweep: number,
	lastFlare: number,
	lastKeyLit: boolean,
	lastShake: number,
}

type Gem = {
	group: CanvasGroup,
	fill: Frame,
	rise: UIGradient,
	rim: UIStroke,
	-- The flame: an illustration, or shapes (painted as it grows), and the scale of both it and its ink outline.
	flame: HudKit.IconView,
	image: boolean,
	grow: UIScale,
	caption: TextLabel,
	binding: HudKit.Binding,
	-- Server time the gem became ready.
	readySince: number,
	outIn: number,
	lastState: string?,
	-- -1 until the first frame.
	lastRise: number,
	lastGrown: number,
	lastScale: number,
	lastTurn: number,
	lastOut: number,
	lastBreath: number,
	lastGlow: number,
}

type Band = { tint: UIGradient, ruleTint: UIGradient }

local AbilityStack = {}

local function read(character: Model?, name: string): unknown
	if character == nil then
		return nil
	end
	return character:GetAttribute(name)
end

local function layer(parent: Instance, name: string, zIndex: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.ZIndex = zIndex
	frame.Parent = parent
	return frame
end

-- A parallelogram `width` x `height` leaning by LEAN of its height: HudKit.slantBar's construction (rotated slabs from
-- Hud/HudShapes, clipped by a CanvasGroup) at the abilities' gentler lean.
local function slanted(
	parent: Instance,
	width: number,
	height: number,
	name: string
): HudKit.SlantBar
	local slant = height * LEAN
	local group = Instance.new("CanvasGroup")
	group.Name = name
	group.Size = UDim2.fromOffset(width, height)
	group.BackgroundTransparency = 1
	group.BorderSizePixel = 0
	group.Parent = parent
	local span = HudShapes.span(width, slant)
	local function addLayer(
		layerName: string,
		color: Color3,
		transparency: number?
	): HudKit.SlantLayer
		local frame = Instance.new("Frame")
		frame.Name = layerName
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.BackgroundColor3 = color
		frame.BackgroundTransparency = transparency or 0
		frame.BorderSizePixel = 0
		frame.Parent = group
		local function setPixels(left: number, length: number)
			local slab = HudShapes.slab(height, slant, left, length)
			frame.Visible = slab.width > 0
			frame.Position = UDim2.fromOffset(slab.x, slab.y)
			frame.Size = UDim2.fromOffset(slab.width, slab.height)
			frame.Rotation = slab.rotation
		end
		local function set(from: number, to: number)
			local a = math.clamp(from, 0, 1)
			local b = math.clamp(to, a, 1)
			setPixels(a * span, (b - a) * span)
		end
		set(0, 1)
		return { frame = frame, set = set, setPixels = setPixels }
	end
	return { group = group, span = span, layer = addLayer }
end

-- The style's gradient, deep to base to highlight.
local function styleColors(accent: HudKit.AccentColors): ColorSequence
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, accent.deep),
		ColorSequenceKeypoint.new(0.55, accent.base),
		ColorSequenceKeypoint.new(1, accent.highlight),
	})
end

-- The Awakened gem's ember: a darkened deep to deep to base.
local function emberColors(accent: HudKit.AccentColors): ColorSequence
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, accent.deep:Lerp(STYLE.INK, 0.3)),
		ColorSequenceKeypoint.new(0.5, accent.deep),
		ColorSequenceKeypoint.new(1, accent.base),
	})
end

-- Fade a label that floats on the world, its ink outline with it.
local function fadeText(label: TextLabel, transparency: number)
	label.TextTransparency = transparency
	label.TextStrokeTransparency = 1 - (1 - HudStyle.TEXT_STROKE) * (1 - transparency)
end

local function outlined(
	parent: Instance,
	face: Font,
	size: number,
	color: Color3,
	alignX: Enum.TextXAlignment?
): TextLabel
	return HudKit.outline(HudKit.text(parent, face, size, color, alignX))
end

local function newFlow(
	fx: Instance,
	x: number,
	y: number,
	width: number,
	height: number,
	rests: boolean
): Flow
	local clip = layer(fx, "RuleFlow", 2)
	clip.Position = UDim2.fromOffset(x, y)
	clip.Size = UDim2.fromOffset(width, height)
	clip.ClipsDescendants = true
	clip.Visible = false
	local streak = layer(clip, "Band", 2)
	streak.Size = UDim2.fromScale(AbilityTileModel.FLOW_BAND, 1)
	streak.BackgroundTransparency = 0
	streak.BackgroundColor3 = STYLE.TEXT
	local tint = HudKit.blend(streak, STYLE.TEXT, HudKit.color(HudStyle.FLAME_CORE))
	-- Soft ends.
	tint.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	return { clip = clip, band = streak, rests = rests, last = -1 }
end

-- The band runs while the awakened look is in; a resting rule also gets a slow pass now and then. `veil` is the
-- widget's group transparency (the layout's opacity), which the overlay outside the group must follow.
local function drawFlow(flow: Flow, awake: number, veil: number, serverNow: number)
	local strength = if flow.rests then REST_SHINE + (1 - REST_SHINE) * awake else awake
	local shown = strength * (1 - veil)
	local left = -1
	if shown > 0 then
		local at = if awake > 0
			then AbilityTileModel.flow(serverNow)
			else AbilityTileModel.shine(serverNow)
		if at < 1 then
			left = math.round(at * 256) / 256
		end
	end
	if left == flow.last then
		return
	end
	local on = left ~= -1
	if on ~= (flow.last ~= -1) then
		flow.clip.Visible = on
	end
	flow.last = left
	if on then
		flow.band.Position = UDim2.fromScale(left, 0)
		flow.band.BackgroundTransparency = 1 - shown
	end
end

-- The band, its top rule and the dividers between `cells`, in `parent`; returns what Awakening recolors.
local function buildBand(parent: Instance, strip: AbilityTileModel.Strip): Band
	local rect = strip.band
	local shape = slanted(parent, rect.width, rect.height, "Band")
	shape.group.Position = UDim2.fromOffset(rect.x, rect.y)
	shape.group.ZIndex = 1
	-- White under a gradient: the gradient alone sets the color, wine at rest and ember while Awakened.
	local surface = shape.layer("Surface", STYLE.TEXT, HudStyle.SURFACE_TRANSPARENCY)
	local tint = Instance.new("UIGradient")
	tint.Color = ColorSequence.new(STYLE.SURFACE)
	tint.Parent = surface.frame

	-- The top edge of the band runs from its slant to its right end.
	local slant = rect.height * LEAN
	local rule = Instance.new("Frame")
	rule.Name = "TopRule"
	rule.Position = UDim2.fromOffset(rect.x + slant, rect.y)
	rule.Size = UDim2.fromOffset(rect.width - slant, TOP_RULE)
	rule.BackgroundColor3 = STYLE.TEXT
	rule.BorderSizePixel = 0
	rule.ZIndex = 2
	rule.Parent = parent
	local ruleTint = Instance.new("UIGradient")
	ruleTint.Parent = rule

	local angle = math.deg(math.atan(LEAN))
	for index = 2, #strip.cells do
		local cell = strip.cells[index]
		local divider = Instance.new("Frame")
		divider.Name = "Divider"
		divider.AnchorPoint = Vector2.new(0.5, 0.5)
		divider.Position = UDim2.fromOffset(cell.x - 3, rect.y + rect.height / 2)
		divider.Size = UDim2.fromOffset(1, rect.height - 2 * DIVIDER_INSET)
		divider.Rotation = angle
		divider.BackgroundColor3 = STYLE.TEXT
		divider.BackgroundTransparency = DIVIDER_TRANSPARENCY
		divider.BorderSizePixel = 0
		divider.ZIndex = 2
		divider.Parent = parent
	end
	return { tint = tint, ruleTint = ruleTint }
end

-- Wine at rest, ember while Awakened (`awake` 0 to 1); the rule heats from the style's gradient toward `hot`.
local function paintBand(band: Band, accent: HudKit.AccentColors, awake: number)
	band.tint.Color = ColorSequence.new(
		STYLE.SURFACE:Lerp(accent.deep, EMBER_MIX * awake),
		STYLE.SURFACE:Lerp(accent.base, EMBER_MIX * awake)
	)
	band.ruleTint.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, accent.deep:Lerp(accent.base, awake)),
		ColorSequenceKeypoint.new(0.55, accent.base:Lerp(accent.highlight, awake)),
		ColorSequenceKeypoint.new(1, accent.highlight:Lerp(accent.hot, awake)),
	})
end

-- One ability's slot in `cell` (pixels in the widget), its plate at `plate` inside the cell. On the strip the name
-- and cost sit right of the plate; on a touch tile the name sits under it and the cost on a chip at its top-right.
local function buildSlot(
	parent: Instance,
	fx: Instance,
	host: HudKit.Host,
	card: HudFeed.Card,
	cell: AbilityTileModel.Rect,
	plate: AbilityTileModel.Rect,
	named: boolean,
	onStrip: boolean,
	accent: HudKit.AccentColors
): Slot
	local frame = layer(parent, "Slot_" .. card.id, 3)
	frame.Position = UDim2.fromOffset(cell.x, cell.y)
	frame.Size = UDim2.fromOffset(cell.width, cell.height)

	-- Centered on the plate, so a press or a pop scales it about its middle.
	local box = layer(frame, "PlateBox", 3)
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromOffset(plate.x + plate.width / 2, plate.y + plate.height / 2)
	box.Size = UDim2.fromOffset(plate.width, plate.height)
	local pop = Instance.new("UIScale")
	pop.Parent = box

	local image = HudImages.images[card.id]
	local shape = slanted(box, plate.width, plate.height, "Plate")
	shape.group.ZIndex = 1
	local span = shape.span
	-- Later layers draw over earlier ones: the wash, the fill, the hatching, the flash.
	local wash = shape.layer("Wash", STYLE.LINE, WASH_TRANSPARENCY)
	wash.frame.Visible = false
	local fill = shape.layer("Fill", STYLE.TEXT)
	local sheen = HudKit.blend(fill.frame, accent.deep, accent.highlight, 225)
	-- Warm art would be lost on the style's gradient: an illustrated plate is a dark ember.
	sheen.Color = if image
		then ColorSequence.new(STYLE.SURFACE, accent.deep:Lerp(STYLE.INK, EMBER_PLATE))
		else styleColors(accent)
	if image then
		wash.frame.BackgroundColor3 = STYLE.INK
	end
	local hatch: { Frame } = {}
	local stripe = span * HATCH_WIDTH
	for index = 1, HATCH do
		local line = shape.layer("Hatch", STYLE.DANGER, HATCH_TRANSPARENCY)
		line.setPixels(span * (index - 0.5) / HATCH - stripe / 2, stripe)
		line.frame.Visible = false
		table.insert(hatch, line.frame)
	end
	local flash = shape.layer("Flash", STYLE.TEXT, 1)
	flash.frame.Visible = false
	local sweep = shape.layer("Sweep", STYLE.TEXT, 1)
	sweep.frame.Visible = false
	local soft = Instance.new("UIGradient")
	soft.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.6, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	soft.Parent = sweep.frame

	local iconSize = math.floor(plate.height * (if onStrip then STRIP_ICON else TILE_ICON))
	local icon: HudKit.IconView = if image
		then HudIcons.build(box, image, iconSize)
		else HudKit.icon(box, card.id, iconSize)
	icon.frame.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.frame.Position = UDim2.fromScale(0.5, 0.5)
	icon.frame.ZIndex = 2
	icon.paint(accent.hot, 0, STYLE.INK)
	local iconScale = Instance.new("UIScale")
	iconScale.Parent = icon.frame

	local seconds = outlined(box, FACE.NUMBER, TEXT.DISPLAY, STYLE.TEXT, Enum.TextXAlignment.Center)
	seconds.Name = "Seconds"
	seconds.Size = UDim2.fromScale(1, 1)
	seconds.Visible = false
	seconds.ZIndex = 3

	-- Along the plate's bottom edge, which runs from 0 to its span.
	local underline = Instance.new("Frame")
	underline.Name = "Ready"
	underline.Position = UDim2.fromOffset(0, plate.height + AbilityTileModel.UNDERLINE_GAP)
	underline.Size = UDim2.fromOffset(span, UNDERLINE)
	underline.BackgroundColor3 = accent.hot
	underline.BorderSizePixel = 0
	underline.Visible = false
	underline.ZIndex = 2
	underline.Parent = box

	local rim: Frame? = nil
	if image then
		underline.BackgroundColor3 = STYLE.TEXT
		HudKit.blend(underline, accent.base, accent.highlight)
		local top = Instance.new("Frame")
		top.Name = "Rim"
		top.Position = UDim2.fromOffset(plate.height * LEAN, 0)
		top.Size = UDim2.fromOffset(span, UNDERLINE)
		top.BackgroundColor3 = STYLE.TEXT
		top.BorderSizePixel = 0
		top.ZIndex = 2
		top.Parent = box
		HudKit.blend(top, accent.base, accent.highlight)
		rim = top
	end

	-- On the plate's top-left corner.
	local keycap = HudKit.keycap(box, HudFeed.bindingLabel("Ability" .. card.slot) or "--")
	if onStrip then
		-- The strip's plate reaches near the box's top, so the cap sits inside the corner, mostly left of the slant and
		-- clear of the icon.
		keycap.Position = UDim2.fromOffset(0, -2)
	else
		keycap.AnchorPoint = Vector2.new(0.5, 0.5)
		keycap.Position = UDim2.fromOffset(plate.height * LEAN, 0)
	end
	keycap.ZIndex = 4
	local keyText = keycap:FindFirstChildOfClass("TextLabel") :: TextLabel
	keyText.ZIndex = 4

	-- Right of the plate on the strip: the name above, its cost on the plate's bottom line.
	local beside = plate.x + plate.width + AbilityTileModel.COST_GAP
	local costTop = plate.y + plate.height - (COST_TEXT + 3)
	local name: TextLabel? = nil
	local nameScale = Instance.new("UIScale")
	if named then
		local label = outlined(
			frame,
			FACE.DISPLAY,
			TEXT.NAME,
			STYLE.TEXT,
			if onStrip then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
		)
		label.Name = "Name"
		if onStrip then
			-- Anchored at its middle left, so a flare grows it away from the plate. Two lines of a two-word name fit.
			local top = plate.y - 2
			label.AnchorPoint = Vector2.new(0, 0.5)
			label.Position = UDim2.fromOffset(beside, (top + costTop) / 2)
			label.Size = UDim2.fromOffset(cell.width - beside - 2, costTop - top)
			label.TextYAlignment = Enum.TextYAlignment.Bottom
		else
			local top = plate.y
				+ plate.height
				+ AbilityTileModel.UNDERLINE_GAP
				+ UNDERLINE
				+ AbilityTileModel.NAME_GAP
			label.AnchorPoint = Vector2.new(0.5, 0.5)
			label.Position =
				UDim2.fromOffset(cell.width / 2, top + AbilityTileModel.NAME_HEIGHT / 2)
			label.Size = UDim2.fromOffset(cell.width, AbilityTileModel.NAME_HEIGHT)
		end
		label.TextScaled = true
		label.Text = string.upper(card.name)
		label.ZIndex = 4
		local fit = Instance.new("UITextSizeConstraint")
		fit.MaxTextSize = if onStrip then TEXT.NAME else AbilityTileModel.NAME_MIN_TEXT
		fit.MinTextSize = AbilityTileModel.NAME_MIN_TEXT
		fit.Parent = label
		nameScale.Parent = label
		name = label
	end

	-- The energy cost: a small energy diamond and the number; struck through when it cannot be paid.
	local cost = Instance.new("Frame")
	cost.Name = "Cost"
	cost.Size = UDim2.fromOffset(AbilityTileModel.COST_WIDTH, COST_TEXT + 3)
	cost.BorderSizePixel = 0
	cost.ZIndex = 5
	local costAt: UDim2
	if onStrip then
		cost.BackgroundTransparency = 1
		costAt = UDim2.fromOffset(beside, costTop)
	else
		-- A small solid chip at the plate's top-right corner, readable on the colored plate.
		cost.BackgroundColor3 = STYLE.INK
		cost.AnchorPoint = Vector2.new(1, 0.5)
		costAt = UDim2.fromOffset(plate.x + plate.width, plate.y)
	end
	cost.Position = costAt
	cost.Parent = frame
	local costMark = HudKit.diamond(cost, 6, STYLE.ENERGY, "Spark")
	costMark.Position = UDim2.fromOffset(6, (COST_TEXT + 3) / 2)
	costMark.ZIndex = 5
	local costText = outlined(cost, FACE.NUMBER, COST_TEXT, STYLE.ENERGY)
	costText.Position = UDim2.fromOffset(12, 0)
	costText.Size = UDim2.new(1, -12, 1, 0)
	costText.Text = if card.cost > 0 then tostring(card.cost) else ""
	costText.ZIndex = 5
	cost.Visible = card.cost > 0
	-- shortcut: the strike's width is estimated from the digit count (Oswald's digits are narrow and even), not
	-- measured; measure TextBounds if costs ever carry other characters.
	local strike = Instance.new("Frame")
	strike.Name = "Strike"
	strike.AnchorPoint = Vector2.new(0, 0.5)
	strike.Position = UDim2.new(0, 10, 0.5, 0)
	strike.Size = UDim2.fromOffset(#costText.Text * 6 + 4, STRIKE)
	strike.BackgroundColor3 = STYLE.DANGER
	strike.BorderSizePixel = 0
	strike.Visible = false
	strike.ZIndex = 6
	strike.Parent = cost

	-- The cast pulse, outside the group, centered on the plate.
	local overlay = layer(fx, "Fx_" .. card.id, 1)
	overlay.AnchorPoint = Vector2.new(0.5, 0.5)
	overlay.Position =
		UDim2.fromOffset(cell.x + plate.x + plate.width / 2, cell.y + plate.y + plate.height / 2)
	overlay.Size = UDim2.fromOffset(plate.width, plate.height)
	local ring = layer(overlay, "CastPulse", 1)
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Rotation = 45
	ring.Visible = false
	local pulseStroke = HudKit.stroke(ring, accent.highlight, 2, 0)
	local sparks: { Frame } = {}
	if LIVE then
		local tones = { accent.hot, accent.highlight, accent.base }
		for index = 1, SPARKS do
			local ember = HudKit.diamond(overlay, SPARK_SIZE, tones[index % #tones + 1], "Ember")
			ember.Visible = false
			table.insert(sparks, ember)
		end
	end

	local tapButton = Instance.new("TextButton")
	tapButton.Name = "TapButton"
	tapButton.Size = UDim2.fromScale(1, 1)
	tapButton.BackgroundTransparency = 1
	tapButton.Text = ""
	tapButton.AutoButtonColor = false
	tapButton.Active = true
	tapButton.Selectable = false
	tapButton.ZIndex = 7
	tapButton.Parent = frame

	return {
		card = card,
		box = box,
		pop = pop,
		plate = shape.group,
		span = span,
		wash = wash.frame,
		fill = fill,
		hatch = hatch,
		flash = flash.frame,
		sweep = sweep,
		image = image ~= nil,
		rim = rim,
		icon = icon,
		iconScale = iconScale,
		sparks = sparks,
		sparking = false,
		seconds = seconds,
		underline = underline,
		keycap = keycap,
		keyText = keyText,
		name = name,
		nameScale = nameScale,
		cost = cost,
		costAt = costAt,
		costText = costText,
		costMark = costMark,
		strike = strike,
		pulse = ring,
		pulseStroke = pulseStroke,
		size = plate.height,
		binding = HudKit.bindControl(tapButton, "Ability" .. card.slot, host),
		note = nil,
		flashAt = -math.huge,
		doneAt = -math.huge,
		poorAt = -math.huge,
		dimIn = 0,
		outIn = 0,
		lastShade = 0,
		lastTenths = 0,
		lastReady = nil,
		lastPoor = nil,
		lastLit = nil,
		lastCooling = nil,
		lastFade = -1,
		lastOut = -1,
		lastAwake = -1,
		lastScale = 1,
		lastPulse = 0,
		lastFlash = 0,
		lastPunch = 1,
		lastSweep = 0,
		lastFlare = 0,
		lastKeyLit = false,
		lastShake = 0,
	}
end

-- The AWAKEN gem in the square `rect`: a wine diamond whose fill rises with the meter, a rim, a flame and one word in
-- it, and its keycap under it.
local function buildGem(
	parent: Instance,
	host: HudKit.Host,
	rect: AbilityTileModel.Rect,
	accent: HudKit.AccentColors
): Gem
	local bound = rect.height
	local side = bound / math.sqrt(2)
	local group = Instance.new("CanvasGroup")
	group.Name = "AwakenGem"
	group.Position = UDim2.fromOffset(rect.x, rect.y)
	group.Size = UDim2.fromOffset(bound, bound)
	group.BackgroundTransparency = 1
	group.BorderSizePixel = 0
	group.ZIndex = 4
	group.Parent = parent

	local body = HudKit.diamond(group, side, STYLE.SURFACE, "Body")
	body.Position = UDim2.fromScale(0.5, 0.5)
	body.BackgroundTransparency = GEM_TRANSPARENCY
	body.ZIndex = 1
	-- One frame turned 45 degrees whose gradient has a hard transparency step at the meter's level. The gradient's
	-- 225 degrees plus the frame's 45 run it from the gem's bottom tip (time 0) to its top tip.
	local fill = HudKit.diamond(group, side, STYLE.TEXT, "Fill")
	fill.Position = UDim2.fromScale(0.5, 0.5)
	fill.ZIndex = 2
	local rise = HudKit.blend(fill, accent.deep, accent.highlight, 225)
	rise.Color = styleColors(accent)
	rise.Transparency = NumberSequence.new(1)

	local rimFrame = HudKit.diamond(group, side * RIM_SHARE, STYLE.TEXT, "Rim")
	rimFrame.Position = UDim2.fromScale(0.5, 0.5)
	rimFrame.BackgroundTransparency = 1
	rimFrame.ZIndex = 3
	local rim = HudKit.stroke(rimFrame, STYLE.TEXT, 2, 0.1)

	local size = math.floor(bound * EMBLEM)
	local emblem = layer(group, "Emblem", 4)
	emblem.AnchorPoint = Vector2.new(0.5, 0.5)
	emblem.Position = UDim2.fromScale(0.5, EMBLEM_AT)
	emblem.Size = UDim2.fromOffset(size, size)
	local grow = Instance.new("UIScale")
	grow.Parent = emblem
	local function centered(view: HudKit.IconView, zIndex: number): HudKit.IconView
		view.frame.AnchorPoint = Vector2.new(0.5, 0.5)
		view.frame.Position = UDim2.fromScale(0.5, 0.5)
		view.frame.ZIndex = zIndex
		return view
	end
	local image = HudImages.images.Awaken
	local flame: HudKit.IconView
	if image then
		flame = centered(HudIcons.build(emblem, image, size), 2)
	else
		-- An ink copy behind, so the flame reads on the lit fill as well as on the wine.
		local halo = centered(HudKit.icon(emblem, "Awaken", size + 4), 1)
		halo.paint(STYLE.INK, 0, STYLE.INK)
		flame = centered(HudKit.icon(emblem, "Awaken", size), 2)
	end

	local caption = outlined(group, FACE.LABEL, TEXT.LABEL, STYLE.TEXT, Enum.TextXAlignment.Center)
	caption.Name = "Caption"
	caption.AnchorPoint = Vector2.new(0.5, 0.5)
	caption.Position = UDim2.fromScale(0.5, 0.66)
	caption.Size = UDim2.fromOffset(bound * 0.8, READY_TEXT + 2)
	caption.Text = AbilityTileModel.AWAKEN_LABEL
	caption.ZIndex = 5

	-- Under the gem, over its bottom tip, outside the group so it is not clipped.
	local keycap = HudKit.keycap(parent, HudFeed.bindingLabel("Awaken") or "--")
	keycap.AnchorPoint = Vector2.new(0.5, 1)
	keycap.Position = UDim2.fromOffset(rect.x + bound / 2, rect.y + bound)
	keycap.ZIndex = 5

	local tapButton = Instance.new("TextButton")
	tapButton.Name = "TapButton"
	tapButton.Position = group.Position
	tapButton.Size = group.Size
	tapButton.BackgroundTransparency = 1
	tapButton.Text = ""
	tapButton.AutoButtonColor = false
	tapButton.Active = true
	tapButton.Selectable = false
	tapButton.ZIndex = 7
	tapButton.Parent = parent

	return {
		group = group,
		fill = fill,
		rise = rise,
		rim = rim,
		flame = flame,
		image = image ~= nil,
		grow = grow,
		caption = caption,
		binding = HudKit.bindControl(tapButton, "Awaken", host),
		readySince = -math.huge,
		outIn = 0,
		lastState = nil,
		lastRise = -1,
		lastGrown = -1,
		lastScale = -1,
		lastTurn = 0,
		lastOut = -1,
		lastBreath = -1,
		lastGlow = -1,
	}
end

-- The plate's press-and-pop scale, the icon's punch, the cast pulse and embers, the flash, sweep and keycap, and the
-- cost shake: each moves only inside its short window.
local function drawFeedback(
	slot: Slot,
	accent: HudKit.AccentColors,
	serverNow: number,
	veil: number
)
	local scale = AbilityTileModel.scale(serverNow - slot.flashAt, serverNow - slot.doneAt)
	if scale ~= slot.lastScale then
		slot.lastScale = scale
		slot.pop.Scale = scale
	end

	local sinceCast = serverNow - slot.flashAt
	local punch = AbilityTileModel.punch(sinceCast)
	if punch ~= slot.lastPunch then
		slot.lastPunch = punch
		slot.iconScale.Scale = punch
	end

	local from, to, shine = AbilityTileModel.sweep(sinceCast, MOTION.SLOW, CAST_BAND)
	local peak = CAST_SHINE
	if shine == 0 then
		from, to, shine = AbilityTileModel.sweep(serverNow - slot.doneAt, MOTION.SLOW, DONE_BAND)
		peak = DONE_SHINE
	end
	shine *= peak
	if shine ~= slot.lastSweep then
		slot.lastSweep = shine
		if shine > 0 then
			slot.sweep.set(from, to)
			slot.sweep.frame.BackgroundTransparency = 1 - shine
		else
			slot.sweep.frame.Visible = false
		end
	end

	local sparking = sinceCast >= 0 and sinceCast < MOTION.SLOW
	if sparking or slot.sparking then
		slot.sparking = sparking
		local reach = slot.size * SPARK_REACH
		for index, ember in slot.sparks do
			local dx, dy, size, alpha = AbilityTileModel.spark(index, #slot.sparks, sinceCast)
			alpha *= 1 - veil
			ember.Visible = alpha > 0
			if alpha > 0 then
				ember.Position = UDim2.new(0.5, dx * reach, 0.5, dy * reach)
				ember.Size = UDim2.fromOffset(SPARK_SIZE * size, SPARK_SIZE * size)
				ember.BackgroundTransparency = 1 - alpha
			end
		end
	end

	local spread, strength = AbilityTileModel.ring(sinceCast)
	local shown = strength * (1 - veil)
	if shown ~= slot.lastPulse then
		slot.lastPulse = shown
		slot.pulse.Visible = shown > 0
		if shown > 0 then
			local side = AbilityTileModel.ringSide(slot.size, spread)
			slot.pulse.Size = UDim2.fromOffset(side, side)
			slot.pulseStroke.Transparency = 1 - shown
		end
	end

	local cast = AbilityTileModel.flash(serverNow - slot.flashAt)
	local finish = HudMotion.pulse(serverNow - slot.doneAt, LIFE.POP) * MOTION.INTENSITY
	local flash = math.max(CAST_PEAK * cast, FLASH_PEAK * finish)
	if flash ~= slot.lastFlash then
		slot.lastFlash = flash
		slot.flash.Visible = flash > 0
		slot.flash.BackgroundTransparency = 1 - flash
		local lit = flash > 0
		if lit ~= slot.lastKeyLit then
			slot.lastKeyLit = lit
			slot.keycap.BackgroundColor3 = if lit then accent.highlight else STYLE.TEXT
		end
	end

	local dx = AbilityTileModel.shake(serverNow - slot.poorAt)
	if dx ~= slot.lastShake then
		slot.lastShake = dx
		slot.cost.Position = slot.costAt + UDim2.fromOffset(dx, 0)
	end
end

local function updateSlot(
	slot: Slot,
	accent: HudKit.AccentColors,
	character: Model?,
	serverNow: number,
	dt: number,
	awake: number,
	energy: number,
	unavailable: boolean,
	veil: number
)
	local card = slot.card
	local readyAt = read(character, Presentation.readyAttribute(card.slot))
	local note = AbilityCards.note(slot.note, readyAt, serverNow)
	slot.note = note
	local cooldown = HudFeed.cooldown(readyAt, serverNow, note.total)
	local poor = not HudFeed.affordable(energy, card.cost)

	-- The plate refills in the style's colors as the cooldown runs (a new cooldown empties it, the end eases in);
	-- an unaffordable ready plate is the pale wash under its hatching.
	local shade =
		HudFeed.approach(slot.lastShade, if cooldown.ready then 0 else cooldown.fraction, dt)
	local cooling = shade > 0
	if shade ~= slot.lastShade or poor ~= slot.lastPoor then
		slot.fill.setPixels(0, slot.span * (if poor and not cooling then 0 else 1 - shade))
		slot.fill.frame.BackgroundTransparency = if cooling and not slot.image then COOL_FILL else 0
		slot.wash.Visible = cooling or poor
		if slot.image then
			-- The dark plate's cooldown reads on its underline: it grows back in the style's colors.
			slot.underline.Size = UDim2.fromOffset(slot.span * (1 - shade), UNDERLINE)
		end
	end
	slot.lastShade = shade
	local tenths = if cooldown.ready then 0 else AbilityTileModel.tenths(cooldown.remaining)
	if tenths ~= slot.lastTenths then
		slot.lastTenths = tenths
		slot.seconds.Visible = tenths > 0
		if tenths > 0 then
			slot.seconds.Text = AbilityTileModel.secondsText(tenths)
		end
	end
	if AbilityTileModel.rose(slot.lastReady, cooldown.ready) then
		slot.doneAt = serverNow
	end
	slot.lastReady = cooldown.ready

	if AbilityTileModel.rose(slot.lastPoor, poor) then
		slot.poorAt = serverNow
	end
	if poor ~= slot.lastPoor then
		slot.lastPoor = poor
		local color = if poor then STYLE.DANGER else STYLE.ENERGY
		slot.costText.TextColor3 = color
		slot.costMark.BackgroundColor3 = color
		slot.strike.Visible = poor
		for _, line in slot.hatch do
			line.Visible = poor
		end
	end
	local lit = (cooldown.ready and not poor) or (slot.image and cooling)
	if lit ~= slot.lastLit then
		slot.lastLit = lit
		slot.underline.Visible = lit
	end

	local dim = poor or unavailable or not cooldown.ready
	slot.dimIn = AbilityTileModel.toward(slot.dimIn, if dim then 1 else 0, dt, MOTION.BASE)
	slot.outIn = AbilityTileModel.toward(slot.outIn, if unavailable then 1 else 0, dt, MOTION.BASE)
	local fade = DIM_FADE * slot.dimIn
	local out = OUT_FADE * slot.outIn
	if fade ~= slot.lastFade then
		slot.lastFade = fade
		slot.icon.paint(accent.hot, fade, STYLE.INK)
	end
	local outChanged = out ~= slot.lastOut
	if outChanged then
		slot.lastOut = out
		slot.plate.GroupTransparency = out
		slot.keycap.BackgroundTransparency = out
		slot.keyText.TextTransparency = out
		slot.costMark.BackgroundTransparency = out
		fadeText(slot.costText, out)
		fadeText(slot.seconds, out)
		if slot.rim then
			slot.rim.BackgroundTransparency = out
		end
	end
	local name = slot.name
	-- In twentieths: the name is written a few times over a flare, not every frame.
	local flare = math.round(
		HudMotion.pulse(serverNow - slot.flashAt, MOTION.SLOW) * MOTION.INTENSITY * 20
	) / 20
	if
		name
		and (
			outChanged
			or awake ~= slot.lastAwake
			or cooling ~= slot.lastCooling
			or flare ~= slot.lastFlare
		)
	then
		local awakenedName = card.awakenedName
		local showsNew, visible = AbilityTileModel.crossfade(awake)
		name.Text = string.upper(if showsNew and awakenedName then awakenedName else card.name)
		local color = if cooling
			then STYLE.MUTED
			elseif showsNew then accent.highlight
			else STYLE.TEXT
		name.TextColor3 = color:Lerp(accent.highlight, flare)
		name.TextStrokeColor3 = STYLE.INK:Lerp(accent.deep, flare)
		slot.nameScale.Scale = 1 + FLARE_GROW * flare
		-- A card that keeps its name while Awakened only changes color: no dip to nothing.
		fadeText(name, 1 - (1 - out) * (if awakenedName then visible else 1))
	end
	slot.lastAwake = awake
	slot.lastCooling = cooling
	slot.lastFlare = flare

	if LIVE then
		drawFeedback(slot, accent, serverNow, veil)
	end
end

local function updateGem(
	gem: Gem,
	accent: HudKit.AccentColors,
	view: HudFeed.AwakeningView,
	serverNow: number,
	dt: number,
	unavailable: boolean
)
	local state = view.state
	if state ~= gem.lastState then
		if state == "ready" then
			gem.readySince = serverNow
		end
		gem.lastState = state
		gem.rise.Color = if state == "active" then emberColors(accent) else styleColors(accent)
		gem.rim.Color = if state == "charging" then STYLE.TEXT else accent.hot
		gem.rim.Thickness = if state == "ready" then 3 else 2
		gem.rim.Transparency = if state == "charging" then 0.1 else 0
		gem.fill.BackgroundTransparency = 0
		gem.rise.Rotation = 225
		gem.lastTurn = 0
		-- On the lit gem the word is ink, with no outline.
		local ready = state == "ready"
		gem.caption.FontFace = if ready then FACE.DISPLAY else FACE.LABEL
		gem.caption.TextSize = if ready then READY_TEXT else TEXT.LABEL
		gem.caption.TextColor3 = if ready then STYLE.INK else STYLE.TEXT
		gem.caption.TextStrokeTransparency = if ready then 1 else HudStyle.TEXT_STROKE
		gem.caption.Text = AbilityTileModel.awakenLabel(state)
		gem.lastBreath = -1
		gem.lastGlow = -1
	end

	-- The fill rises with the meter while charging, is full when ready and drains while Awakened, sliding.
	local reach = if state == "charging"
		then view.meterFraction
		elseif state == "active" then view.fractionLeft
		else 1
	-- A new gem (a rebuild) starts where the meter is, so a ready gem is never drawn empty under its ink word.
	local level = if gem.lastRise < 0 then reach else HudFeed.approach(gem.lastRise, reach, dt)
	if level ~= gem.lastRise then
		gem.lastRise = level
		local keypoints = {}
		for _, step in AbilityTileModel.riseSteps(level) do
			table.insert(keypoints, NumberSequenceKeypoint.new(step[1], step[2]))
		end
		gem.rise.Transparency = NumberSequence.new(keypoints)
	end

	-- The flame grows and brightens with the fill, in steps.
	local grown = math.floor(math.clamp(level, 0, 1) * 40 + 0.5) / 40
	if grown ~= gem.lastGrown then
		gem.lastGrown = grown
		gem.flame.paint(
			accent.base:Lerp(accent.hot, grown),
			if gem.image then EMBLEM_DIM * (1 - grown) else 0,
			accent.deep:Lerp(accent.highlight, grown)
		)
	end
	local flicker = if state == "ready" and LIVE
		then math.round(AbilityTileModel.glow(serverNow) * 20) / 20
		else 0
	local scale = EMBLEM_MIN + (1 - EMBLEM_MIN) * grown + FLICKER * flicker
	if scale ~= gem.lastScale then
		gem.lastScale = scale
		gem.grow.Scale = scale
	end
	-- The ready gem's gradient turns slowly, once it is full (a turning gradient would tilt the meter's level).
	if state == "ready" and LIVE and level >= 1 then
		local turn = math.floor((serverNow % TURN_PERIOD) / TURN_PERIOD * 360 / TURN_STEP)
			* TURN_STEP
		if turn ~= gem.lastTurn then
			gem.lastTurn = turn
			gem.rise.Rotation = 225 + turn
		end
	end

	gem.outIn = AbilityTileModel.toward(gem.outIn, if unavailable then 1 else 0, dt, MOTION.BASE)
	local out = OUT_FADE * gem.outIn
	if out ~= gem.lastOut then
		gem.lastOut = out
		gem.group.GroupTransparency = out
	end

	if state == "ready" then
		local breath = AbilityTileModel.breath(serverNow - gem.readySince)
		if breath ~= gem.lastBreath then
			gem.lastBreath = breath
			gem.rim.Transparency = BREATH_DEPTH * breath
		end
	elseif state == "active" and LIVE then
		-- Two decimals: the slow glow changes a few times a second, not every frame.
		local soft = math.round(AbilityTileModel.glow(serverNow) * 100) / 100
		if soft ~= gem.lastGlow then
			gem.lastGlow = soft
			gem.rim.Transparency = GLOW_DEPTH * (1 - soft)
		end
	end
end

function AbilityStack.build(host: HudKit.Host): HudKit.Widget
	local slots: { Slot } = {}
	local gem: Gem? = nil
	local band: Band? = nil
	local flows: { Flow } = {}
	-- Every top-level instance a render made, destroyed together.
	local built: { Instance } = {}
	local shownStyle: string? = nil
	-- The character the slots were drawn for: a new one shows nothing of the old one's style.
	local shownCharacter: Model? = nil
	local accent = HudKit.accent(nil)
	-- How far the awakened look has come in (0 to 1), and what the band last drew.
	local awakeIn = 0
	local lastBand = -1

	local function releaseAll()
		for _, slot in slots do
			slot.binding.releaseAll()
		end
		if gem then
			gem.binding.releaseAll()
		end
	end
	local root, group = host.register("AbilityStack", releaseAll)
	-- Over the group and under the layout editor's handle; it takes no input, so a press reaches the slot below.
	local fx = layer(root, "Effects", 2)

	-- A style's slots are not another style's: the old frames and their bindings go before the new ones exist.
	local function clear()
		for _, slot in slots do
			slot.binding.destroy()
		end
		if gem then
			gem.binding.destroy()
		end
		for _, instance in built do
			instance:Destroy()
		end
		table.clear(slots)
		table.clear(flows)
		table.clear(built)
		gem = nil
		band = nil
	end

	local function render(stack: AbilityCards.Stack)
		-- A new box for the same style keeps each cooldown's noted total, so its fill does not restart.
		local notes: { [string]: AbilityCards.Note } = {}
		if stack.styleId == shownStyle then
			for _, slot in slots do
				if slot.note then
					notes[slot.card.id] = slot.note
				end
			end
		end
		clear()
		shownStyle = stack.styleId
		accent = HudKit.accent(HudFeed.element(stack.styleId))
		lastBand = -1
		local cards = stack.cards
		local count = #cards + (if stack.awaken then 1 else 0)
		if count == 0 then
			return
		end
		local width, height = root.Size.X.Offset, root.Size.Y.Offset
		-- Strip and slots are drawn in one holder in the group, their pulses and flows in one in the overlay.
		local holder = layer(group, "Abilities", 1)
		local effects = layer(fx, "Abilities", 1)
		table.insert(built, holder)
		table.insert(built, effects)

		local strip = AbilityTileModel.strip(#cards, stack.awaken, width, height)
		if strip then
			band = buildBand(holder, strip)
			local rule = strip.band
			local slant = rule.height * LEAN
			table.insert(
				flows,
				newFlow(effects, rule.x + slant, rule.y, rule.width - slant, TOP_RULE, true)
			)
			for index, card in cards do
				table.insert(
					slots,
					buildSlot(
						holder,
						effects,
						host,
						card,
						strip.cells[index],
						strip.plate,
						strip.named,
						true,
						accent
					)
				)
			end
			local gemRect = strip.gem
			if gemRect then
				gem = buildGem(holder, host, gemRect, accent)
			end
		else
			local layout = AbilityTileModel.layout(count, width, height)
			local size = layout.size
			local plate = AbilityTileModel.tilePlate(size, layout.named)
			for index, card in cards do
				local at = layout.slots[index]
				local cell = { x = at.x, y = at.y, width = size, height = size }
				table.insert(
					slots,
					buildSlot(holder, effects, host, card, cell, plate, layout.named, false, accent)
				)
				-- Each tile's flow runs along its underline.
				local span = HudShapes.span(plate.width, plate.height * LEAN)
				table.insert(
					flows,
					newFlow(
						effects,
						at.x + plate.x,
						at.y + plate.y + plate.height + 3,
						span,
						UNDERLINE,
						false
					)
				)
			end
			if stack.awaken then
				local at = layout.slots[count]
				gem = buildGem(
					holder,
					host,
					{ x = at.x, y = at.y, width = size, height = size },
					accent
				)
			end
		end
		for _, slot in slots do
			slot.note = notes[slot.card.id]
		end
	end

	-- A preset can hand the widget a new box: the slots are rebuilt to fit it. The connection dies with the root.
	root:GetPropertyChangedSignal("Size"):Connect(function()
		if shownStyle then
			render(AbilityCards.stack(shownStyle))
		end
	end)

	-- The local fighter's casts press their plate, flash it and send out its pulse. `who` is a UserId
	-- (Shared/Presentation).
	local localId = Players.LocalPlayer.UserId
	host.onEvent(function(event)
		if event.kind ~= "Cast" or event.who ~= localId then
			return
		end
		for _, slot in slots do
			if slot.card.id == event.ability then
				slot.flashAt = workspace:GetServerTimeNow()
			end
		end
	end)

	local function update(ctx: HudKit.Ctx)
		local character = ctx.character
		local serverNow = ctx.serverNow
		-- Keep the slots that are up until a real style is published: between lives, or while it replicates, another
		-- style's slots must not flash. Before the first one, nothing is drawn.
		local sameCharacter = character ~= nil and character == shownCharacter
		if character ~= nil and character ~= shownCharacter then
			-- A new life starts with no edges seen: the last life's cooldown ending, or its energy, is not this one's.
			for _, slot in slots do
				slot.lastReady = nil
				slot.lastPoor = nil
				slot.flashAt = -math.huge
				slot.doneAt = -math.huge
				slot.poorAt = -math.huge
			end
		end
		shownCharacter = character
		local styleId =
			AbilityCards.settle(read(character, STYLE_ATTRIBUTE), shownStyle, sameCharacter)
		if styleId == nil then
			if shownStyle ~= nil then
				clear()
				shownStyle = nil
			end
			return
		end
		if styleId ~= shownStyle then
			render(AbilityCards.stack(styleId))
		end

		local awakening =
			HudFeed.awakening(styleId, read(character, METER), read(character, UNTIL), serverNow)
		local energy = HudFeed.energy(
			read(character, ENERGY),
			read(character, ENERGY_AT),
			read(character, CHARGE_GAIN_AT),
			serverNow
		)
		local unavailable = AbilityCards.unavailable(read(character, "CombatState"))
		local veil = group.GroupTransparency
		awakeIn = AbilityTileModel.toward(
			awakeIn,
			if awakening.state == "active" then 1 else 0,
			ctx.dt,
			AbilityTileModel.AWAKEN_FADE
		)
		if band and awakeIn ~= lastBand then
			lastBand = awakeIn
			paintBand(band, accent, awakeIn)
		end
		for _, slot in slots do
			updateSlot(
				slot,
				accent,
				character,
				serverNow,
				ctx.dt,
				awakeIn,
				energy.value,
				unavailable,
				veil
			)
		end
		if gem then
			updateGem(gem, accent, awakening, serverNow, ctx.dt, unavailable)
		end
		if LIVE then
			for _, flow in flows do
				drawFlow(flow, awakeIn, veil, serverNow)
			end
		end
	end

	local function destroy()
		for _, slot in slots do
			slot.binding.destroy()
		end
		if gem then
			gem.binding.destroy()
		end
		table.clear(slots)
		gem = nil
	end

	return { update = update, destroy = destroy }
end

return AbilityStack
