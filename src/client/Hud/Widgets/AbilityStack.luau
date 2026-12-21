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

	shortcut: the AWAKEN tile shows the meter, READY or the time left, never a cooldown: the server publishes none
	(only the meter and `CombatAwakeningUntil`), so there is nothing to count down until it does.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AbilityCards = require(ReplicatedStorage.Shared.AbilityCards)
local AbilityTileModel = require("../AbilityTileModel")
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudStyle = require("../HudStyle")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local STYLE = HudKit.STYLE
local FACE = HudKit.FACE
local TEXT = HudStyle.TEXT
local RULE = HudStyle.SHAPE.RULE

-- A dimmed icon or name: faded, still readable.
local DIM_FADE = 0.62
-- How far the ready AWAKEN fill lightens at the top of its one breath.
local BREATH_DEPTH = 0.35
-- The cast flash: an off-white edge this thick, inside the tile so the widget's group does not clip it.
local EDGE = 2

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
	rule: Frame,
	icon: HudKit.IconView,
	-- Only in a single row of big tiles.
	name: TextLabel?,
	-- Top right: the energy cost, or the meter percent on the AWAKEN tile.
	corner: TextLabel,
	shade: Frame,
	timer: TextLabel,
	-- Ability tiles only.
	edge: UIStroke?,
	-- AWAKEN tile only: the ready fill and the Awakened time left.
	fill: Frame?,
	underline: Frame?,
	binding: HudKit.Binding,
	note: AbilityCards.Note?,
	-- Server time of the local fighter's last cast of this ability.
	flashAt: number,
	-- Server time the AWAKEN tile became ready.
	readySince: number,
	-- What was last drawn, so a property is set only when it changes.
	lastShade: number,
	lastTenths: number,
	lastDim: boolean?,
	lastPoor: boolean?,
	lastAwakened: boolean?,
	lastFlash: number,
	lastState: string?,
	lastMeter: number,
	lastUnderline: number,
	lastBreath: number,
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

local function buildTile(
	group: Instance,
	host: HudKit.Host,
	spec: TileSpec,
	slot: AbilityTileModel.Slot,
	size: number,
	named: boolean
): Tile
	local isAwaken = spec.card == nil
	local frame = HudKit.plate(group, "Tile_" .. spec.action)
	frame.Position = UDim2.fromOffset(slot.x, slot.y)
	frame.Size = UDim2.fromOffset(size, size)
	frame.ClipsDescendants = true

	-- Behind everything: the AWAKEN tile's accent fill when it is ready.
	local fill: Frame? = nil
	if isAwaken then
		local ready = Instance.new("Frame")
		ready.Name = "ReadyFill"
		ready.Size = UDim2.fromScale(1, 1)
		ready.BorderSizePixel = 0
		ready.Visible = false
		ready.ZIndex = 1
		ready.Parent = frame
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
	local edge: UIStroke? = nil
	if isAwaken then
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
	else
		local inset = Instance.new("Frame")
		inset.Name = "CastEdge"
		inset.Position = UDim2.fromOffset(EDGE, EDGE)
		inset.Size = UDim2.new(1, -2 * EDGE, 1, -2 * EDGE)
		inset.BackgroundTransparency = 1
		inset.ZIndex = 6
		inset.Parent = frame
		edge = HudKit.stroke(inset, STYLE.TEXT, EDGE, 1)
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
		rule = rule,
		icon = icon,
		name = name,
		corner = corner,
		shade = shade,
		timer = timer,
		edge = edge,
		fill = fill,
		underline = underline,
		binding = HudKit.bindControl(tapButton, spec.action, host),
		note = nil,
		flashAt = -math.huge,
		readySince = -math.huge,
		lastShade = 0,
		lastTenths = 0,
		lastDim = nil,
		lastPoor = nil,
		lastAwakened = nil,
		lastFlash = 0,
		lastState = nil,
		lastMeter = -1,
		lastUnderline = -1,
		lastBreath = -1,
	}
end

local function updateAbility(
	tile: Tile,
	card: HudFeed.Card,
	accent: HudKit.AccentColors,
	character: Model?,
	serverNow: number,
	awakened: boolean,
	energy: number,
	unavailable: boolean
)
	local readyAt = read(character, Presentation.readyAttribute(card.slot))
	local note = AbilityCards.note(tile.note, readyAt, serverNow)
	tile.note = note
	local cooldown = HudFeed.cooldown(readyAt, serverNow, note.total)

	local shade = if cooldown.ready then 0 else cooldown.fraction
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

	local poor = not HudFeed.affordable(energy, card.cost)
	if poor ~= tile.lastPoor then
		tile.lastPoor = poor
		tile.corner.TextColor3 = if poor then STYLE.DANGER else STYLE.MUTED
	end

	local dim = poor or unavailable or not cooldown.ready
	if dim ~= tile.lastDim or awakened ~= tile.lastAwakened then
		tile.lastDim = dim
		local fade = if dim then DIM_FADE else 0
		tile.icon.paint(accent.base, fade)
		local name = tile.name
		if name then
			if awakened ~= tile.lastAwakened then
				name.Text = string.upper(
					if awakened and card.awakenedName then card.awakenedName else card.name
				)
			end
			name.TextColor3 = if awakened then accent.highlight else STYLE.TEXT
			name.TextTransparency = fade
		end
		tile.rule.BackgroundColor3 = if awakened then accent.highlight else STYLE.LINE
		tile.lastAwakened = awakened
	end

	local edge = tile.edge
	if edge then
		local flash = AbilityTileModel.flash(serverNow - tile.flashAt)
		if flash ~= tile.lastFlash then
			tile.lastFlash = flash
			edge.Transparency = 1 - flash
		end
	end
end

local function updateAwaken(
	tile: Tile,
	accent: HudKit.AccentColors,
	view: HudFeed.AwakeningView,
	serverNow: number,
	unavailable: boolean
)
	local state = view.state
	local fill = tile.fill :: Frame
	local underline = tile.underline :: Frame
	if state ~= tile.lastState then
		if state == "ready" then
			tile.readySince = serverNow
		end
		tile.lastState = state
		tile.lastDim = nil
		fill.Visible = state == "ready"
		underline.Visible = state == "active"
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
	if dim ~= tile.lastDim then
		tile.lastDim = dim
		local fade = if dim then DIM_FADE else 0
		tile.icon.paint(if state == "ready" then STYLE.INK else accent.base, fade)
		local name = tile.name
		if name then
			name.TextTransparency = fade
		end
	end

	if state == "charging" and view.meterFraction ~= tile.lastMeter then
		tile.lastMeter = view.meterFraction
		tile.corner.Text = AbilityTileModel.percent(view.meterFraction)
	elseif state == "active" and view.fractionLeft ~= tile.lastUnderline then
		tile.lastUnderline = view.fractionLeft
		underline.Size = UDim2.new(view.fractionLeft, 0, 0, RULE + 1)
	elseif state == "ready" then
		local breath = AbilityTileModel.breath(serverNow - tile.readySince)
		if breath ~= tile.lastBreath then
			tile.lastBreath = breath
			fill.BackgroundTransparency = BREATH_DEPTH * breath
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

	-- A style's tiles are not another style's: the old frames and their bindings go before the new ones exist.
	local function clear()
		for _, tile in tiles do
			tile.binding.destroy()
			tile.frame:Destroy()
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
			local tile =
				buildTile(group, host, spec, layout.slots[index], layout.size, layout.named)
			local card = spec.card
			if card then
				tile.note = notes[card.id]
			end
			local fill = tile.fill
			if fill then
				fill.BackgroundColor3 = accent.base
			end
			local underline = tile.underline
			if underline then
				underline.BackgroundColor3 = accent.highlight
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

	-- The local fighter's casts flash their tile's edge. `who` is a UserId (Shared/Presentation).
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
		local newLife = character ~= nil and character ~= shownCharacter
		if character ~= nil then
			shownCharacter = character
		end
		local styleId = AbilityCards.settle(read(character, STYLE_ATTRIBUTE), shownStyle, newLife)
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
		for _, tile in tiles do
			local card = tile.card
			if card then
				updateAbility(
					tile,
					card,
					accent,
					character,
					serverNow,
					awakening.state == "active",
					energy.value,
					unavailable
				)
			else
				updateAwaken(tile, accent, awakening, serverNow, unavailable)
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
