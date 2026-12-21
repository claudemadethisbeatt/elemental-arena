--!strict
--[[
	The ability tiles: one square tile per ability of the fighter's style, and the AWAKEN tile when the style can
	awaken, laid out in the box the layout gives (a hotbar row, a column at the edge, a 2 x 2 phone block; see
	Hud/AbilityTileModel). A tile draws what the server published (Shared/Presentation) and does nothing else: the
	cooldown shade runs from `CombatAbility<n>ReadyAt` against the server's clock, the energy dim is a hint from the
	energy the server last published (the server decides whether a cast happens), and a touch or a click presses the
	same action the key does, through the controls every press shares (HudKit.bindControl).

	The tiles belong to the style: when `CombatStyle` changes they are rebuilt (the old tiles and their bindings go
	first), so a Vanguard shows its own three tiles and no empty fourth. A new box (a preset change) rebuilds them
	too, since the tile size and whether names fit change with it.

	The tiles answer what happens to them (the shapes of every motion are in Hud/AbilityTileModel): a cast of the
	local fighter presses its tile down and sends an accent diamond out of it; a cooldown's shade slides, and its end
	flashes and pops the tile once and lights its keycap; a dim (spent, unaffordable, stunned, dead) fades in and out;
	a cost the fighter just lost shakes once; Awakening crossfades the names, runs a bright band along each top rule
	and draws a thin accent edge. At rest nothing moves and a frame writes nothing. The pulse diamonds and the rule
	bands sit in an overlay beside the widget's CanvasGroup, so their motion does not re-render the tiles.

	shortcut: the AWAKEN tile shows the meter, READY or the time left, never a cooldown: the server publishes none
	(only the meter and `CombatAwakeningUntil`), so there is nothing to count down until it does.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AbilityCards = require(ReplicatedStorage.Shared.AbilityCards)
local AbilityTileModel = require("../AbilityTileModel")
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudMotion = require("../HudMotion")
local HudStyle = require("../HudStyle")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local STYLE = HudKit.STYLE
local FACE = HudKit.FACE
local TEXT = HudStyle.TEXT
local RULE = HudStyle.SHAPE.RULE
local MOTION = HudStyle.MOTION
local LIFE = HudStyle.LIFE
-- Reduced motion turns every decorative motion off: none of that code runs.
local LIVE = MOTION.INTENSITY > 0

-- A dimmed icon or name: faded, still readable.
local DIM_FADE = 0.62
-- How far the ready AWAKEN fill lightens at the top of its one breath.
local BREATH_DEPTH = 0.35
-- The cast flash: an off-white edge this thick, inside the tile so the widget's group does not clip it.
local EDGE = 2
-- The cast pulse: a diamond outline this share of the tile at its start, growing by SPREAD as it fades.
-- How bright the flash across a tile is at the top of its finished-cooldown pop.
local FLASH_PEAK = 0.55
-- How solid the Awakened time-left line's glow is at the top of its slow breath, and how tall it is.
local GLOW_DEPTH = 0.55
local GLOW_HEIGHT = RULE * 4

local STYLE_ATTRIBUTE = Presentation.styleAttribute()
local METER = Presentation.awakeningMeterAttribute()
local UNTIL = Presentation.awakeningUntilAttribute()
local ENERGY = Presentation.energyAttribute()
local ENERGY_AT = Presentation.energyAtAttribute()
local CHARGE_GAIN_AT = Presentation.chargeGainAtAttribute()

type Tile = {
	-- nil for the AWAKEN tile.
	card: HudFeed.Card?,
	frame: Frame,
	-- Outside the widget's CanvasGroup, over the tile: the cast pulse and the awakened rule band.
	overlay: Frame,
	size: number,
	pop: UIScale,
	rule: Frame,
	icon: HudKit.IconView,
	-- Only in a single row of big tiles.
	name: TextLabel?,
	-- Top right: the energy cost, or the meter percent on the AWAKEN tile.
	corner: TextLabel,
	keycap: Frame,
	shade: Frame,
	timer: TextLabel,
	-- Ability tiles only: the cast flash, the cast pulse, the finish flash, the awakened edge and rule band.
	edge: UIStroke?,
	pulse: Frame?,
	pulseStroke: UIStroke?,
	flash: Frame?,
	awakenEdge: UIStroke?,
	band: Frame?,
	bandClip: Frame?,
	-- AWAKEN tile only: the ready fill and flame mark, the charge or time-left line and its glow.
	fill: Frame?,
	flame: Frame?,
	underline: Frame?,
	glow: Frame?,
	binding: HudKit.Binding,
	note: AbilityCards.Note?,
	-- Server time of the local fighter's last cast of this ability.
	flashAt: number,
	-- Server time this ability's cooldown last finished, and it last became unaffordable.
	doneAt: number,
	poorAt: number,
	-- Server time the AWAKEN tile became ready.
	readySince: number,
	-- How far the dim and the awakened look have come in (0 to 1).
	dimIn: number,
	awakeIn: number,
	-- What was last drawn, so a property is set only when it changes.
	lastShade: number,
	lastTenths: number,
	lastReady: boolean?,
	lastPoor: boolean?,
	lastFade: number,
	lastAwake: number,
	lastFlash: number,
	lastScale: number,
	lastPulse: number,
	lastFinish: number,
	lastShake: number,
	lastBand: number,
	lastState: string?,
	lastMeter: number,
	lastUnderline: number,
	lastBreath: number,
	lastGlow: number,
}

type TileSpec = {
	action: string,
	iconId: string,
	name: string,
	card: HudFeed.Card?,
}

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

local function buildTile(
	group: Instance,
	fx: Instance,
	host: HudKit.Host,
	spec: TileSpec,
	slot: AbilityTileModel.Slot,
	size: number,
	named: boolean,
	accent: HudKit.AccentColors
): Tile
	local isAwaken = spec.card == nil
	local frame = HudKit.plate(group, "Tile_" .. spec.action)
	-- Centered on its slot, so a press or a pop scales it about its middle.
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromOffset(slot.x + size / 2, slot.y + size / 2)
	frame.Size = UDim2.fromOffset(size, size)
	frame.ClipsDescendants = true
	local pop = Instance.new("UIScale")
	pop.Parent = frame

	local overlay = layer(fx, "Fx_" .. spec.action, 1)
	overlay.AnchorPoint = frame.AnchorPoint
	overlay.Position = frame.Position
	overlay.Size = frame.Size

	-- Behind everything: the AWAKEN tile's accent fill when it is ready.
	local fill: Frame? = nil
	if isAwaken then
		local ready = layer(frame, "ReadyFill", 1)
		ready.BackgroundTransparency = 0
		ready.BackgroundColor3 = accent.base
		ready.Visible = false
		fill = ready
	end

	local iconSize = math.floor(size * (if named then 0.36 else 0.42))
	local icon = HudKit.icon(frame, spec.iconId, iconSize)
	icon.frame.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.frame.Position = UDim2.fromScale(0.5, if named then 0.44 else 0.56)
	icon.frame.ZIndex = 2

	local name: TextLabel? = nil
	if named then
		local label =
			HudKit.text(frame, FACE.LABEL, TEXT.BODY, STYLE.TEXT, Enum.TextXAlignment.Center)
		label.Name = "Name"
		label.AnchorPoint = Vector2.new(0, 1)
		label.Position = UDim2.new(0, 3, 1, -6)
		label.Size = UDim2.new(1, -6, 0, TEXT.BODY + 2)
		label.TextScaled = true
		label.Text = string.upper(spec.name)
		label.ZIndex = 2
		local fit = Instance.new("UITextSizeConstraint")
		fit.MaxTextSize = TEXT.BODY
		fit.MinTextSize = TEXT.LABEL
		fit.Parent = label
		name = label
	end

	-- The top rule: a hairline of the plate, the accent on the AWAKEN tile and while Awakened.
	local rule = Instance.new("Frame")
	rule.Name = "TopRule"
	rule.Size = UDim2.new(1, 0, 0, RULE)
	rule.BackgroundColor3 = STYLE.LINE
	rule.BorderSizePixel = 0
	rule.ZIndex = 3
	rule.Parent = frame

	-- The cooldown shade covers the share still to run and shrinks toward the top as it runs out.
	local shade = Instance.new("Frame")
	shade.Name = "Shade"
	shade.Size = UDim2.fromScale(1, 0)
	shade.BackgroundColor3 = STYLE.SHADE
	shade.BackgroundTransparency = HudStyle.SHADE_TRANSPARENCY
	shade.BorderSizePixel = 0
	shade.Visible = false
	shade.ZIndex = 4
	shade.Parent = frame

	local timer =
		HudKit.text(frame, FACE.DISPLAY, TEXT.DISPLAY, STYLE.TEXT, Enum.TextXAlignment.Center)
	timer.Name = "Seconds"
	timer.AnchorPoint = Vector2.new(0.5, 0.5)
	timer.Position = icon.frame.Position
	timer.Size = UDim2.new(1, 0, 0, TEXT.DISPLAY + 4)
	timer.Visible = false
	timer.ZIndex = 5

	local keycap = HudKit.keycap(frame, HudFeed.bindingLabel(spec.action) or "--")
	keycap.ZIndex = 5

	local corner =
		HudKit.text(frame, FACE.LABEL, TEXT.LABEL, STYLE.MUTED, Enum.TextXAlignment.Right)
	corner.Name = "Corner"
	corner.AnchorPoint = Vector2.new(1, 0)
	corner.Position = UDim2.new(1, -4, 0, 3)
	corner.Size = UDim2.fromOffset(36, TEXT.LABEL + 3)
	corner.ZIndex = 5
	local card = spec.card
	if card and card.cost > 0 then
		corner.Text = tostring(card.cost)
	end

	local underline: Frame? = nil
	local glow: Frame? = nil
	local flame: Frame? = nil
	local edge: UIStroke? = nil
	local pulse: Frame? = nil
	local pulseStroke: UIStroke? = nil
	local flash: Frame? = nil
	local awakenEdge: UIStroke? = nil
	local band: Frame? = nil
	local bandClip: Frame? = nil
	if isAwaken then
		-- Under the line, a soft rise of the highlight: the Awakened line glows.
		local haze = Instance.new("Frame")
		haze.Name = "TimeGlow"
		haze.AnchorPoint = Vector2.new(0, 1)
		haze.Position = UDim2.fromScale(0, 1)
		haze.Size = UDim2.fromOffset(0, GLOW_HEIGHT)
		haze.BackgroundColor3 = accent.highlight
		haze.BackgroundTransparency = 1
		haze.BorderSizePixel = 0
		haze.Visible = false
		haze.ZIndex = 4
		haze.Parent = frame
		local soft = Instance.new("UIGradient")
		soft.Rotation = 90
		soft.Transparency = NumberSequence.new(1, 0.2)
		soft.Parent = haze
		glow = haze

		-- Along the bottom: the meter while charging, the time left while Awakened.
		local bar = Instance.new("Frame")
		bar.Name = "TimeLeft"
		bar.AnchorPoint = Vector2.new(0, 1)
		bar.Position = UDim2.fromScale(0, 1)
		bar.Size = UDim2.fromOffset(0, RULE + 1)
		bar.BorderSizePixel = 0
		bar.Visible = false
		bar.ZIndex = 5
		bar.Parent = frame
		underline = bar

		-- A small flame on the lit tile, where the meter percent was: a body and a tip.
		local mark = layer(frame, "FlameMark", 5)
		mark.AnchorPoint = Vector2.new(1, 0)
		mark.Position = UDim2.new(1, -5, 0, 4)
		mark.Size = UDim2.fromOffset(10, 14)
		mark.Visible = false
		local body = HudKit.diamond(mark, 7, STYLE.INK, "Body")
		body.Position = UDim2.fromScale(0.5, 0.68)
		body.ZIndex = 5
		local tip = HudKit.diamond(mark, 4, STYLE.INK, "Tip")
		tip.Position = UDim2.fromScale(0.5, 0.22)
		tip.ZIndex = 5
		flame = mark
	else
		local inset = layer(frame, "CastEdge", 6)
		inset.Position = UDim2.fromOffset(EDGE, EDGE)
		inset.Size = UDim2.new(1, -2 * EDGE, 1, -2 * EDGE)
		edge = HudKit.stroke(inset, STYLE.TEXT, EDGE, 1)

		-- The finish flash: a bright wash across the tile, lighter toward its top.
		local wash = layer(frame, "FinishFlash", 6)
		wash.BackgroundTransparency = 1
		wash.BackgroundColor3 = STYLE.TEXT
		wash.Visible = false
		HudKit.blend(wash, STYLE.TEXT, accent.highlight, 90)
		flash = wash

		local line = layer(frame, "AwakenEdge", 6)
		line.Position = UDim2.fromOffset(1, 1)
		line.Size = UDim2.new(1, -2, 1, -2)
		awakenEdge = HudKit.stroke(line, accent.base, 1, 1)

		local ring = layer(overlay, "CastPulse", 1)
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(0.5, 0.5)
		ring.Rotation = 45
		ring.Visible = false
		pulseStroke = HudKit.stroke(ring, accent.highlight, 2, 0)
		pulse = ring

		local clip = layer(overlay, "RuleFlow", 2)
		clip.Size = UDim2.new(1, 0, 0, RULE)
		clip.ClipsDescendants = true
		clip.Visible = false
		local streak = layer(clip, "Band", 2)
		streak.Size = UDim2.fromScale(AbilityTileModel.FLOW_BAND, 1)
		streak.BackgroundTransparency = 0
		streak.BackgroundColor3 = STYLE.TEXT
		HudKit.blend(streak, accent.highlight, HudKit.color(HudStyle.FLAME_CORE))
		band = streak
		bandClip = clip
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
		frame = frame,
		overlay = overlay,
		size = size,
		pop = pop,
		rule = rule,
		icon = icon,
		name = name,
		corner = corner,
		keycap = keycap,
		shade = shade,
		timer = timer,
		edge = edge,
		pulse = pulse,
		pulseStroke = pulseStroke,
		flash = flash,
		awakenEdge = awakenEdge,
		band = band,
		bandClip = bandClip,
		fill = fill,
		flame = flame,
		underline = underline,
		glow = glow,
		binding = HudKit.bindControl(tapButton, spec.action, host),
		note = nil,
		flashAt = -math.huge,
		doneAt = -math.huge,
		poorAt = -math.huge,
		readySince = -math.huge,
		dimIn = 0,
		awakeIn = 0,
		lastShade = 0,
		lastTenths = 0,
		lastReady = nil,
		lastPoor = nil,
		lastFade = -1,
		lastAwake = -1,
		lastFlash = 0,
		lastScale = 1,
		lastPulse = 0,
		lastFinish = 0,
		lastShake = 0,
		lastBand = -1,
		lastState = nil,
		lastMeter = -1,
		lastUnderline = 0,
		lastBreath = -1,
		lastGlow = -1,
	}
end

-- The tile's press-and-pop scale, the same for every tile.
local function drawScale(tile: Tile, serverNow: number)
	local scale = AbilityTileModel.scale(serverNow - tile.flashAt, serverNow - tile.doneAt)
	if scale ~= tile.lastScale then
		tile.lastScale = scale
		tile.pop.Scale = scale
	end
end

-- The cast pulse, the finish flash and keycap, and the cost shake: each moves only inside its short window.
-- `veil` is the widget's group transparency (the layout's opacity), which the overlay outside the group must follow.
local function drawFeedback(
	tile: Tile,
	accent: HudKit.AccentColors,
	serverNow: number,
	veil: number
)
	local pulse = tile.pulse :: Frame
	local spread, strength = AbilityTileModel.ring(serverNow - tile.flashAt)
	local shown = strength * (1 - veil)
	if shown ~= tile.lastPulse then
		tile.lastPulse = shown
		pulse.Visible = shown > 0
		if shown > 0 then
			local side = AbilityTileModel.ringSide(tile.size, spread)
			pulse.Size = UDim2.fromOffset(side, side)
			local stroke = tile.pulseStroke :: UIStroke
			stroke.Transparency = 1 - shown
		end
	end

	local flash = tile.flash :: Frame
	local finish = HudMotion.pulse(serverNow - tile.doneAt, LIFE.POP) * MOTION.INTENSITY
	if finish ~= tile.lastFinish then
		local lit, wasLit = finish > 0, tile.lastFinish > 0
		tile.lastFinish = finish
		flash.Visible = lit
		flash.BackgroundTransparency = 1 - FLASH_PEAK * finish
		if lit ~= wasLit then
			tile.keycap.BackgroundColor3 = if lit then accent.base else STYLE.TEXT
		end
	end

	local dx = AbilityTileModel.shake(serverNow - tile.poorAt)
	if dx ~= tile.lastShake then
		tile.lastShake = dx
		tile.corner.Position = UDim2.new(1, -4 + dx, 0, 3)
	end
end

local function updateAbility(
	tile: Tile,
	card: HudFeed.Card,
	accent: HudKit.AccentColors,
	character: Model?,
	serverNow: number,
	dt: number,
	awakened: boolean,
	energy: number,
	unavailable: boolean,
	veil: number
)
	local readyAt = read(character, Presentation.readyAttribute(card.slot))
	local note = AbilityCards.note(tile.note, readyAt, serverNow)
	tile.note = note
	local cooldown = HudFeed.cooldown(readyAt, serverNow, note.total)

	-- The shade slides to where the cooldown is (a new cooldown sweeps down, the end eases out).
	local shade =
		HudFeed.approach(tile.lastShade, if cooldown.ready then 0 else cooldown.fraction, dt)
	if shade ~= tile.lastShade then
		tile.lastShade = shade
		tile.shade.Size = UDim2.fromScale(1, shade)
		tile.shade.Visible = shade > 0
	end
	local tenths = if cooldown.ready then 0 else AbilityTileModel.tenths(cooldown.remaining)
	if tenths ~= tile.lastTenths then
		tile.lastTenths = tenths
		tile.timer.Visible = tenths > 0
		if tenths > 0 then
			tile.timer.Text = AbilityTileModel.secondsText(tenths)
		end
	end
	if AbilityTileModel.rose(tile.lastReady, cooldown.ready) then
		tile.doneAt = serverNow
	end
	tile.lastReady = cooldown.ready

	local poor = not HudFeed.affordable(energy, card.cost)
	if AbilityTileModel.rose(tile.lastPoor, poor) then
		tile.poorAt = serverNow
	end
	if poor ~= tile.lastPoor then
		tile.lastPoor = poor
		tile.corner.TextColor3 = if poor then STYLE.DANGER else STYLE.MUTED
	end

	local dim = poor or unavailable or not cooldown.ready
	tile.dimIn = AbilityTileModel.toward(tile.dimIn, if dim then 1 else 0, dt, MOTION.BASE)
	tile.awakeIn = AbilityTileModel.toward(
		tile.awakeIn,
		if awakened then 1 else 0,
		dt,
		AbilityTileModel.AWAKEN_FADE
	)
	local fade = DIM_FADE * tile.dimIn
	local awake = tile.awakeIn
	if fade ~= tile.lastFade or awake ~= tile.lastAwake then
		if fade ~= tile.lastFade then
			tile.icon.paint(accent.base, fade)
		end
		local name = tile.name
		if name then
			local awakenedName = card.awakenedName
			local showsNew, visible = AbilityTileModel.crossfade(awake)
			name.Text = string.upper(if showsNew and awakenedName then awakenedName else card.name)
			name.TextColor3 = if showsNew then accent.highlight else STYLE.TEXT
			-- A card that keeps its name while Awakened only changes color: no dip to nothing.
			name.TextTransparency = 1 - (1 - fade) * (if awakenedName then visible else 1)
		end
		if awake ~= tile.lastAwake then
			tile.rule.BackgroundColor3 = STYLE.LINE:Lerp(accent.highlight, awake)
			local awakenEdge = tile.awakenEdge :: UIStroke
			awakenEdge.Transparency = 1 - awake
		end
		tile.lastFade = fade
		tile.lastAwake = awake
	end

	local edge = tile.edge
	if edge then
		local flash = AbilityTileModel.flash(serverNow - tile.flashAt)
		if flash ~= tile.lastFlash then
			tile.lastFlash = flash
			edge.Transparency = 1 - flash
		end
	end

	if LIVE then
		drawScale(tile, serverNow)
		drawFeedback(tile, accent, serverNow, veil)
		-- The band runs only while the awakened look is in, in the overlay.
		local band = tile.band :: Frame
		local shown = awake * (1 - veil)
		local left = if shown > 0 then AbilityTileModel.flow(serverNow) else -1
		if left ~= tile.lastBand then
			local wasOn = tile.lastBand ~= -1
			tile.lastBand = left
			if (shown > 0) ~= wasOn then
				local clip = tile.bandClip :: Frame
				clip.Visible = shown > 0
			end
			if shown > 0 then
				band.Position = UDim2.fromScale(left, 0)
				band.BackgroundTransparency = 1 - shown
			end
		end
	end
end

local function updateAwaken(
	tile: Tile,
	accent: HudKit.AccentColors,
	view: HudFeed.AwakeningView,
	serverNow: number,
	dt: number,
	unavailable: boolean
)
	local state = view.state
	local fill = tile.fill :: Frame
	local underline = tile.underline :: Frame
	local glow = tile.glow :: Frame
	local flame = tile.flame :: Frame
	if state ~= tile.lastState then
		if state == "ready" then
			tile.readySince = serverNow
		end
		tile.lastState = state
		-- The icon's colors change with the state: repaint it.
		tile.lastFade = -1
		fill.Visible = state == "ready"
		flame.Visible = state == "ready"
		underline.Visible = state ~= "ready"
		underline.BackgroundColor3 = if state == "active" then accent.highlight else accent.base
		glow.Visible = LIVE and state == "active"
		tile.corner.Visible = state == "charging"
		tile.rule.BackgroundColor3 = if state == "charging" then accent.base else accent.highlight
		local name = tile.name
		if name then
			name.Text = AbilityTileModel.awakenLabel(state)
			name.TextColor3 = if state == "ready"
				then STYLE.INK
				elseif state == "active" then accent.highlight
				else STYLE.TEXT
		end
	end

	-- Charging cannot be pressed to any effect yet, so it dims like a spent ability.
	local dim = unavailable or state == "charging"
	tile.dimIn = AbilityTileModel.toward(tile.dimIn, if dim then 1 else 0, dt, MOTION.BASE)
	local fade = DIM_FADE * tile.dimIn
	if fade ~= tile.lastFade then
		tile.lastFade = fade
		local ink = state == "ready"
		tile.icon.paint(
			if ink then STYLE.INK else accent.base,
			fade,
			if ink then STYLE.INK else nil
		)
		local name = tile.name
		if name then
			name.TextTransparency = fade
		end
	end

	-- The line along the bottom: it rises with the meter while charging and drains while Awakened, sliding.
	local reach = if state == "charging"
		then view.meterFraction
		elseif state == "active" then view.fractionLeft
		else tile.lastUnderline
	local drawn = HudFeed.approach(tile.lastUnderline, reach, dt)
	if drawn ~= tile.lastUnderline then
		tile.lastUnderline = drawn
		underline.Size = UDim2.new(drawn, 0, 0, RULE + 1)
		glow.Size = UDim2.new(drawn, 0, 0, GLOW_HEIGHT)
	end

	if state == "charging" and view.meterFraction ~= tile.lastMeter then
		tile.lastMeter = view.meterFraction
		tile.corner.Text = AbilityTileModel.percent(view.meterFraction)
	elseif state == "ready" then
		local breath = AbilityTileModel.breath(serverNow - tile.readySince)
		if breath ~= tile.lastBreath then
			tile.lastBreath = breath
			fill.BackgroundTransparency = BREATH_DEPTH * breath
		end
	elseif state == "active" and LIVE then
		-- Two decimals: the slow glow changes a few times a second, not every frame.
		local soft = math.round(AbilityTileModel.glow(serverNow) * 100) / 100
		if soft ~= tile.lastGlow then
			tile.lastGlow = soft
			glow.BackgroundTransparency = 1 - GLOW_DEPTH * soft
		end
	end
end

function AbilityStack.build(host: HudKit.Host): HudKit.Widget
	local tiles: { Tile } = {}
	local shownStyle: string? = nil
	-- The character the tiles were drawn for: a new one shows nothing of the old one's style.
	local shownCharacter: Model? = nil
	local accent = HudKit.accent(nil)

	local function releaseAll()
		for _, tile in tiles do
			tile.binding.releaseAll()
		end
	end
	local root, group = host.register("AbilityStack", releaseAll)
	-- Over the group and under the layout editor's handle; it takes no input, so a press reaches the tile below.
	local fx = layer(root, "Effects", 2)

	-- A style's tiles are not another style's: the old frames and their bindings go before the new ones exist.
	local function clear()
		for _, tile in tiles do
			tile.binding.destroy()
			tile.frame:Destroy()
			tile.overlay:Destroy()
		end
		table.clear(tiles)
	end

	local function render(stack: AbilityCards.Stack)
		-- A new box for the same style keeps each cooldown's noted total, so its shade does not restart.
		local notes: { [string]: AbilityCards.Note } = {}
		if stack.styleId == shownStyle then
			for _, tile in tiles do
				local card, note = tile.card, tile.note
				if card and note then
					notes[card.id] = note
				end
			end
		end
		clear()
		shownStyle = stack.styleId
		accent = HudKit.accent(HudFeed.element(stack.styleId))
		local specs: { TileSpec } = {}
		for _, card in stack.cards do
			table.insert(
				specs,
				{ action = "Ability" .. card.slot, iconId = card.id, name = card.name, card = card }
			)
		end
		if stack.awaken then
			table.insert(specs, {
				action = "Awaken",
				iconId = "Awaken",
				name = AbilityTileModel.AWAKEN_LABEL,
				card = nil,
			})
		end
		if #specs == 0 then
			return
		end
		local layout = AbilityTileModel.layout(#specs, root.Size.X.Offset, root.Size.Y.Offset)
		for index, spec in specs do
			local tile = buildTile(
				group,
				fx,
				host,
				spec,
				layout.slots[index],
				layout.size,
				layout.named,
				accent
			)
			local card = spec.card
			if card then
				tile.note = notes[card.id]
			end
			table.insert(tiles, tile)
		end
	end

	-- A preset can hand the widget a new box: the tiles are rebuilt to fit it. The connection dies with the root.
	root:GetPropertyChangedSignal("Size"):Connect(function()
		if shownStyle then
			render(AbilityCards.stack(shownStyle))
		end
	end)

	-- The local fighter's casts press their tile, flash its edge and send out its pulse. `who` is a UserId
	-- (Shared/Presentation).
	local localId = Players.LocalPlayer.UserId
	host.onEvent(function(event)
		if event.kind ~= "Cast" or event.who ~= localId then
			return
		end
		for _, tile in tiles do
			local card = tile.card
			if card and card.id == event.ability then
				tile.flashAt = workspace:GetServerTimeNow()
			end
		end
	end)

	local function update(ctx: HudKit.Ctx)
		local character = ctx.character
		local serverNow = ctx.serverNow
		-- Keep the tiles that are up until a real style is published: between lives, or while it replicates, another
		-- style's tiles must not flash. Before the first one, nothing is drawn.
		local sameCharacter = character ~= nil and character == shownCharacter
		if character ~= nil and character ~= shownCharacter then
			-- A new life starts with no edges seen: the last life's cooldown ending, or its energy, is not this one's.
			for _, tile in tiles do
				tile.lastReady = nil
				tile.lastPoor = nil
				tile.flashAt = -math.huge
				tile.doneAt = -math.huge
				tile.poorAt = -math.huge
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
		for _, tile in tiles do
			local card = tile.card
			if card then
				updateAbility(
					tile,
					card,
					accent,
					character,
					serverNow,
					ctx.dt,
					awakening.state == "active",
					energy.value,
					unavailable,
					veil
				)
			else
				updateAwaken(tile, accent, awakening, serverNow, ctx.dt, unavailable)
			end
		end
	end

	local function destroy()
		for _, tile in tiles do
			tile.binding.destroy()
		end
		table.clear(tiles)
	end

	return { update = update, destroy = destroy }
end

return AbilityStack
