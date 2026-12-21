--!strict
--[[
	The abilities: one square tile per ability of the fighter's style and, when the style can awaken, one more for
	AWAKEN, in the box the layout gives (Hud/AbilityTileModel.layout). Every tile is the same design on every device: a
	flat dark plate with the icon, the key at its top-left, the energy cost at its top-right, the name under the icon
	when the tiles are one row, and a line in the style's color along its bottom edge.

	The tiles draw what the server published (Shared/Presentation) and nothing else. A cooldown shades the plate from
	the top and grows the line back, with the seconds over it; an unaffordable cost turns red and is struck through, a
	hint from the energy the server last published (the server decides whether a cast happens). AWAKEN's line is the
	meter; full, the plate fills with the style's color; while Awakened the line drains. A touch or a click presses the
	same action the key does (HudKit.bindControl). No state is told by color alone.

	The tiles belong to the style: when `CombatStyle` changes they are rebuilt (the old ones and their bindings go
	first), and a new box (a preset change) rebuilds them too. A cast presses the tile, punches its icon, flashes the
	plate and sends an outline out of it; a finished cooldown pops its icon once.

	shortcut: AWAKEN shows the meter, READY or AWAKENED, never a cooldown: the server publishes none (only the meter
	and `CombatAwakeningUntil`).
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
local MOTION = HudStyle.MOTION
local LIFE = HudStyle.LIFE

local RADIUS = UDim.new(0, HudStyle.SHAPE.RADIUS)
local LINE = 4
-- The energy cost and the key sit this far in from the plate's corners.
local INSET = 6
local COST_TEXT = 15
-- The icon's side and the height of its middle, as shares of the tile: with a name under it, and without.
local NAMED_ICON, NAMED_AT = 0.54, 0.38
local PLAIN_ICON, PLAIN_AT = 0.64, 0.54
-- An icon on cooldown or unaffordable: faded, its shape still readable.
local DIM_FADE = 0.6
-- Stunned or dead: how far the whole tile fades.
local OUT_FADE = 0.55
-- The shade over the part of a tile still cooling down.
local SHADE_TRANSPARENCY = 0.45
-- The flash over a plate at its peak: a cast, and a finished cooldown.
local CAST_PEAK = 0.55
local DONE_PEAK = 0.3
-- How faint the ready AWAKEN tile's rim gets at the top of its one slow breath.
local BREATH_DEPTH = 0.7

local METER = Presentation.awakeningMeterAttribute()
local UNTIL = Presentation.awakeningUntilAttribute()

type Tile = {
	-- Scales on a press or a pop; holds the plate and the tap button.
	box: Frame,
	pop: UIScale,
	plate: CanvasGroup,
	shade: Frame,
	line: Frame,
	flash: Frame,
	icon: HudKit.IconView,
	iconScale: UIScale,
	key: Frame,
	keyText: TextLabel,
	name: TextLabel?,
	-- Outside the widget's CanvasGroup, so the plate does not clip it: the cast's outline.
	ring: Frame,
	ringStroke: UIStroke,
	size: number,
	binding: HudKit.Binding,
	-- Server time of the local fighter's last cast, and of this cooldown's last end.
	castAt: number,
	doneAt: number,
	outIn: number,
	lastOut: number,
	lastScale: number,
	lastPunch: number,
	lastFlash: number,
	lastRing: number,
}

type Slot = {
	card: HudFeed.Card,
	tile: Tile,
	seconds: TextLabel,
	cost: Frame,
	costAt: UDim2,
	costText: TextLabel,
	strike: Frame,
	note: AbilityCards.Note?,
	poorAt: number,
	lastShade: number,
	lastTenths: number,
	lastReady: boolean?,
	lastPoor: boolean?,
	lastFade: number,
	lastShake: number,
	lastAwake: number,
}

type Gem = {
	tile: Tile,
	rim: UIStroke,
	readySince: number,
	lastState: string?,
	lastLevel: number,
	lastBreath: number,
}

local function layer(parent: Instance, name: string, zIndex: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromScale(1, 1)
	frame.ZIndex = zIndex
	frame.Parent = parent
	return frame
end

local function block(parent: Instance, name: string, color: Color3, zIndex: number): Frame
	local frame = layer(parent, name, zIndex)
	frame.BackgroundTransparency = 0
	frame.BackgroundColor3 = color
	return frame
end

local function read(character: Model?, attribute: string): unknown
	return if character then character:GetAttribute(attribute) else nil
end

-- The plate every tile shares, at (x, y) with side `size`.
local function buildTile(
	parent: Instance,
	fx: Instance,
	host: HudKit.Host,
	action: string,
	iconId: string,
	nameText: string?,
	x: number,
	y: number,
	size: number
): Tile
	-- Anchored at its middle, so a press or a pop scales it in place.
	local box = layer(parent, "Tile_" .. iconId, 1)
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromOffset(x + size / 2, y + size / 2)
	box.Size = UDim2.fromOffset(size, size)
	local pop = Instance.new("UIScale")
	pop.Parent = box

	local plate = Instance.new("CanvasGroup")
	plate.Name = "Plate"
	plate.Size = UDim2.fromScale(1, 1)
	plate.BackgroundColor3 = STYLE.SURFACE
	plate.BackgroundTransparency = HudStyle.SURFACE_TRANSPARENCY
	plate.BorderSizePixel = 0
	plate.Parent = box
	HudKit.corner(plate, RADIUS)

	local named = nameText ~= nil
	local iconSize = math.floor(size * (if named then NAMED_ICON else PLAIN_ICON))
	local icon = HudKit.icon(plate, iconId, iconSize)
	icon.frame.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.frame.Position = UDim2.fromScale(0.5, if named then NAMED_AT else PLAIN_AT)
	icon.frame.ZIndex = 2
	local iconScale = Instance.new("UIScale")
	iconScale.Parent = icon.frame

	local shade = block(plate, "Shade", Color3.new(0, 0, 0), 3)
	shade.BackgroundTransparency = SHADE_TRANSPARENCY
	shade.Size = UDim2.fromScale(1, 0)

	local name: TextLabel? = nil
	if nameText then
		local label =
			HudKit.text(plate, FACE.LABEL, TEXT.NAME, STYLE.TEXT, Enum.TextXAlignment.Center)
		label.Name = "Name"
		label.AnchorPoint = Vector2.new(0.5, 1)
		label.Position = UDim2.new(0.5, 0, 1, -LINE - 1)
		label.Size = UDim2.new(1, -6, 0, 2 * AbilityTileModel.NAME_MIN_TEXT + 2)
		label.TextWrapped = true
		label.Text = nameText
		label.ZIndex = 4
		name = label
	end

	local line = block(plate, "Line", STYLE.TEXT, 5)
	line.AnchorPoint = Vector2.new(0, 1)
	line.Position = UDim2.fromScale(0, 1)
	line.Size = UDim2.new(1, 0, 0, LINE)

	local flash = block(plate, "Flash", STYLE.TEXT, 6)
	flash.BackgroundTransparency = 1

	local key = HudKit.keycap(plate, HudFeed.bindingLabel(action) or "--")
	key.Position = UDim2.fromOffset(INSET, INSET)
	key.ZIndex = 7
	local keyText = key:FindFirstChildOfClass("TextLabel") :: TextLabel
	keyText.ZIndex = 7

	local ring = layer(fx, "Ring_" .. iconId, 1)
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = box.Position
	ring.Visible = false
	HudKit.corner(ring, RADIUS)
	local ringStroke = HudKit.stroke(ring, STYLE.TEXT, 2, 0)

	local tap = Instance.new("TextButton")
	tap.Name = "TapButton"
	tap.Size = UDim2.fromScale(1, 1)
	tap.BackgroundTransparency = 1
	tap.Text = ""
	tap.AutoButtonColor = false
	tap.Active = true
	tap.Selectable = false
	tap.ZIndex = 8
	tap.Parent = box

	return {
		box = box,
		pop = pop,
		plate = plate,
		shade = shade,
		line = line,
		flash = flash,
		icon = icon,
		iconScale = iconScale,
		key = key,
		keyText = keyText,
		name = name,
		ring = ring,
		ringStroke = ringStroke,
		size = size,
		binding = HudKit.bindControl(tap, action, host),
		castAt = -math.huge,
		doneAt = -math.huge,
		outIn = 0,
		lastOut = -1,
		lastScale = 1,
		lastPunch = 1,
		lastFlash = 0,
		lastRing = 0,
	}
end

local function buildSlot(
	parent: Instance,
	fx: Instance,
	host: HudKit.Host,
	card: HudFeed.Card,
	x: number,
	y: number,
	size: number,
	named: boolean
): Slot
	local tile = buildTile(
		parent,
		fx,
		host,
		"Ability" .. card.slot,
		card.id,
		if named then string.upper(card.name) else nil,
		x,
		y,
		size
	)

	local seconds = HudKit.outline(
		HudKit.text(tile.plate, FACE.NUMBER, TEXT.DISPLAY, STYLE.TEXT, Enum.TextXAlignment.Center)
	)
	seconds.Name = "Seconds"
	seconds.AnchorPoint = Vector2.new(0.5, 0.5)
	seconds.Position = tile.icon.frame.Position
	seconds.Size = UDim2.new(1, 0, 0, TEXT.DISPLAY + 4)
	seconds.Visible = false
	seconds.ZIndex = 7

	local cost = layer(tile.plate, "Cost", 7)
	cost.AnchorPoint = Vector2.new(1, 0)
	local costAt = UDim2.new(1, -INSET, 0, INSET)
	cost.Position = costAt
	cost.Size = UDim2.fromOffset(28, COST_TEXT + 3)
	local costText = HudKit.outline(
		HudKit.text(cost, FACE.NUMBER, COST_TEXT, STYLE.ENERGY, Enum.TextXAlignment.Right)
	)
	costText.Size = UDim2.fromScale(1, 1)
	costText.Text = if card.cost > 0 then tostring(card.cost) else ""
	costText.ZIndex = 7
	-- shortcut: the strike's width is estimated from the digit count (Oswald's digits are narrow and even).
	local strike = block(cost, "Strike", STYLE.DANGER, 8)
	strike.AnchorPoint = Vector2.new(1, 0.5)
	strike.Position = UDim2.new(1, 1, 0.5, 0)
	strike.Size = UDim2.fromOffset(#costText.Text * 7 + 4, 2)
	strike.Visible = false

	return {
		card = card,
		tile = tile,
		seconds = seconds,
		cost = cost,
		costAt = costAt,
		costText = costText,
		strike = strike,
		note = nil,
		poorAt = -math.huge,
		lastShade = 0,
		lastTenths = 0,
		lastReady = nil,
		lastPoor = nil,
		lastFade = -1,
		lastShake = 0,
		lastAwake = -1,
	}
end

-- What every tile does: fade out while the fighter cannot act, and answer a cast or a finished cooldown.
local function drawTile(
	tile: Tile,
	serverNow: number,
	dt: number,
	unavailable: boolean,
	veil: number
)
	tile.outIn = AbilityTileModel.toward(tile.outIn, if unavailable then 1 else 0, dt, MOTION.BASE)
	local out = OUT_FADE * tile.outIn
	if out ~= tile.lastOut then
		tile.lastOut = out
		tile.plate.GroupTransparency = out
	end

	local sinceCast = serverNow - tile.castAt
	local scale = AbilityTileModel.scale(sinceCast)
	if scale ~= tile.lastScale then
		tile.lastScale = scale
		tile.pop.Scale = scale
	end
	local punch = AbilityTileModel.punch(sinceCast, serverNow - tile.doneAt)
	if punch ~= tile.lastPunch then
		tile.lastPunch = punch
		tile.iconScale.Scale = punch
	end
	local flash = math.max(
		CAST_PEAK * AbilityTileModel.flash(sinceCast),
		DONE_PEAK * HudMotion.pulse(serverNow - tile.doneAt, LIFE.POP) * MOTION.INTENSITY
	)
	if flash ~= tile.lastFlash then
		tile.lastFlash = flash
		tile.flash.BackgroundTransparency = 1 - flash
	end
	local spread, strength = AbilityTileModel.ring(sinceCast)
	local shown = strength * (1 - veil)
	if shown ~= tile.lastRing then
		tile.lastRing = shown
		tile.ring.Visible = shown > 0
		if shown > 0 then
			local side = AbilityTileModel.ringSide(tile.size, spread)
			tile.ring.Size = UDim2.fromOffset(side, side)
			tile.ringStroke.Transparency = 1 - shown
		end
	end
end

local function updateSlot(
	slot: Slot,
	accent: HudKit.AccentColors,
	character: Model?,
	serverNow: number,
	dt: number,
	awake: number,
	energy: number
)
	local card, tile = slot.card, slot.tile
	local readyAt = read(character, Presentation.readyAttribute(card.slot))
	local note = AbilityCards.note(slot.note, readyAt, serverNow)
	slot.note = note
	local cooldown = HudFeed.cooldown(readyAt, serverNow, note.total)
	local poor = not HudFeed.affordable(energy, card.cost)

	local shade =
		HudFeed.approach(slot.lastShade, if cooldown.ready then 0 else cooldown.fraction, dt)
	if shade ~= slot.lastShade or poor ~= slot.lastPoor then
		tile.shade.Size = UDim2.fromScale(1, shade)
		tile.line.Size = UDim2.new(if poor and shade <= 0 then 0 else 1 - shade, 0, 0, LINE)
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
		tile.doneAt = serverNow
	end
	slot.lastReady = cooldown.ready

	if AbilityTileModel.rose(slot.lastPoor, poor) then
		slot.poorAt = serverNow
	end
	if poor ~= slot.lastPoor then
		slot.lastPoor = poor
		slot.costText.TextColor3 = if poor then STYLE.DANGER else STYLE.ENERGY
		slot.strike.Visible = poor and card.cost > 0
	end

	local fade = if poor or not cooldown.ready then DIM_FADE else 0
	if fade ~= slot.lastFade then
		slot.lastFade = fade
		tile.icon.paint(accent.base, fade)
	end

	-- Awakening heats the line and, for an ability that has one, swaps in the awakened name.
	if awake ~= slot.lastAwake then
		slot.lastAwake = awake
		tile.line.BackgroundColor3 = accent.base:Lerp(accent.highlight, awake)
		local name = tile.name
		local awakenedName = card.awakenedName
		if name and awakenedName then
			local showsNew, visible = AbilityTileModel.crossfade(awake)
			name.Text = string.upper(if showsNew then awakenedName else card.name)
			name.TextColor3 = if showsNew then accent.highlight else STYLE.TEXT
			name.TextTransparency = 1 - visible
		end
	end

	local dx = AbilityTileModel.shake(serverNow - slot.poorAt)
	if dx ~= slot.lastShake then
		slot.lastShake = dx
		slot.cost.Position = slot.costAt + UDim2.fromOffset(dx, 0)
	end
end

local function updateGem(
	gem: Gem,
	accent: HudKit.AccentColors,
	view: HudFeed.AwakeningView,
	serverNow: number,
	dt: number
)
	local tile = gem.tile
	local state = view.state
	if state ~= gem.lastState then
		if state == "ready" then
			gem.readySince = serverNow
		end
		gem.lastState = state
		local ready = state == "ready"
		-- Full: the plate itself takes the style's color, with the icon and the words in ink.
		tile.plate.BackgroundColor3 = if ready then accent.base else STYLE.SURFACE
		tile.plate.BackgroundTransparency = if ready then 0 else HudStyle.SURFACE_TRANSPARENCY
		tile.icon.paint(accent.base, 0, if ready then STYLE.INK else nil)
		tile.line.Visible = not ready
		tile.line.BackgroundColor3 = if state == "active" then accent.highlight else accent.base
		gem.rim.Enabled = ready
		gem.lastBreath = -1
		local name = tile.name
		if name then
			name.Text = AbilityTileModel.awakenLabel(state)
			name.TextColor3 = if ready then STYLE.INK else STYLE.TEXT
		end
	end

	local reach = if state == "charging"
		then view.meterFraction
		elseif state == "active" then view.fractionLeft
		else 1
	local level = if gem.lastLevel < 0 then reach else HudFeed.approach(gem.lastLevel, reach, dt)
	if level ~= gem.lastLevel then
		gem.lastLevel = level
		tile.line.Size = UDim2.new(math.clamp(level, 0, 1), 0, 0, LINE)
	end

	if state == "ready" then
		local breath = AbilityTileModel.breath(serverNow - gem.readySince)
		if breath ~= gem.lastBreath then
			gem.lastBreath = breath
			gem.rim.Transparency = BREATH_DEPTH * breath
		end
	end
end

local AbilityStack = {}

function AbilityStack.build(host: HudKit.Host): HudKit.Widget
	local slots: { Slot } = {}
	local gem: Gem? = nil
	-- Every top-level instance a render made, destroyed together.
	local built: { Instance } = {}
	local shownStyle: string? = nil
	-- The character the tiles were drawn for: a new one shows nothing of the old one's style.
	local shownCharacter: Model? = nil
	local accent = HudKit.accent(nil)
	-- How far the awakened look has come in (0 to 1).
	local awakeIn = 0

	local function releaseAll()
		for _, slot in slots do
			slot.tile.binding.releaseAll()
		end
		if gem then
			gem.tile.binding.releaseAll()
		end
	end
	local root, group = host.register("AbilityStack", releaseAll)
	-- Over the group and under the layout editor's handle; it takes no input, so a press reaches the tile below.
	local fx = layer(root, "Effects", 2)

	-- A style's tiles are not another style's: the old frames and their bindings go before the new ones exist.
	local function clear()
		for _, slot in slots do
			slot.tile.binding.destroy()
		end
		if gem then
			gem.tile.binding.destroy()
		end
		for _, instance in built do
			instance:Destroy()
		end
		table.clear(slots)
		table.clear(built)
		gem = nil
	end

	local function render(stack: AbilityCards.Stack)
		-- A new box for the same style keeps each cooldown's noted total, so its shade does not restart.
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
		local cards = stack.cards
		local count = #cards + (if stack.awaken then 1 else 0)
		if count == 0 then
			return
		end
		local layout = AbilityTileModel.layout(count, root.Size.X.Offset, root.Size.Y.Offset)
		local holder = layer(group, "Abilities", 1)
		local effects = layer(fx, "Abilities", 1)
		table.insert(built, holder)
		table.insert(built, effects)
		for index, card in cards do
			local at = layout.slots[index]
			local slot =
				buildSlot(holder, effects, host, card, at.x, at.y, layout.size, layout.named)
			slot.note = notes[card.id]
			table.insert(slots, slot)
		end
		if stack.awaken then
			local at = layout.slots[count]
			local tile = buildTile(
				holder,
				effects,
				host,
				"Awaken",
				"Awaken",
				if layout.named then AbilityTileModel.AWAKEN_LABEL else nil,
				at.x,
				at.y,
				layout.size
			)
			local rim = HudKit.stroke(tile.plate, STYLE.TEXT, 3, 0)
			rim.Enabled = false
			gem = {
				tile = tile,
				rim = rim,
				readySince = -math.huge,
				lastState = nil,
				lastLevel = -1,
				lastBreath = -1,
			}
		end
	end

	-- A preset can hand the widget a new box: the tiles are rebuilt to fit it. The connection dies with the root.
	root:GetPropertyChangedSignal("Size"):Connect(function()
		if shownStyle then
			render(AbilityCards.stack(shownStyle))
		end
	end)

	-- The local fighter's casts move their tile. `who` is a UserId (Shared/Presentation).
	local localId = Players.LocalPlayer.UserId
	host.onEvent(function(event)
		if event.kind ~= "Cast" or event.who ~= localId then
			return
		end
		for _, slot in slots do
			if slot.card.id == event.ability then
				slot.tile.castAt = workspace:GetServerTimeNow()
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
			for _, slot in slots do
				slot.lastReady = nil
				slot.lastPoor = nil
				slot.poorAt = -math.huge
				slot.tile.castAt = -math.huge
				slot.tile.doneAt = -math.huge
			end
		end
		shownCharacter = character
		local styleId = AbilityCards.settle(
			read(character, Presentation.styleAttribute()),
			shownStyle,
			sameCharacter
		)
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
			read(character, Presentation.energyAttribute()),
			read(character, Presentation.energyAtAttribute()),
			read(character, Presentation.chargeGainAtAttribute()),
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
		for _, slot in slots do
			updateSlot(slot, accent, character, serverNow, ctx.dt, awakeIn, energy.value)
			drawTile(slot.tile, serverNow, ctx.dt, unavailable, veil)
		end
		if gem then
			updateGem(gem, accent, awakening, serverNow, ctx.dt)
			drawTile(gem.tile, serverNow, ctx.dt, unavailable, veil)
		end
	end

	local function destroy()
		for _, slot in slots do
			slot.tile.binding.destroy()
		end
		if gem then
			gem.tile.binding.destroy()
		end
		table.clear(slots)
		gem = nil
	end

	return { update = update, destroy = destroy }
end

return AbilityStack
