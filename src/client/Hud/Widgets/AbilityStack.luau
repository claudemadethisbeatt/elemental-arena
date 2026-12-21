--!strict
--[[
	The battle cards: one heavy plate per ability of the fighter's style, and the Awaken card when the style can
	awaken. A card draws what the server published (Shared/Presentation) and does nothing else: the cooldown wipe
	runs from `CombatAbility<n>ReadyAt` against the server's clock, the dim is a hint from the energy the server
	last published (the server decides whether a cast happens), and a touch or a click presses the same action
	the key does, through the controls every press shares (HudKit.bindControl).

	The cards belong to the style: when `CombatStyle` changes the stack is rebuilt (the old cards and their
	bindings go first), so a Vanguard shows its own three cards and no empty fourth. Cut from Developer 2's cards:
	local cooldowns and their defaults, the ultimate's weight tag, rebinding, and the tap handlers that sent
	requests themselves.

	shortcut: the Awaken card shows LOCKED, READY or the seconds left, never a cooldown: the server publishes
	none (only the meter and `CombatAwakeningUntil`), so there is nothing to count down until it does.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AbilityCards = require(ReplicatedStorage.Shared.AbilityCards)
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudPolishModel = require("../HudPolishModel")
local HudTheme = require("../HudTheme")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local COLOR = HudKit.COLOR
local FONT = HudKit.FONT
local SHADOW = Color3.fromHex("#1A0608")

local CELL_WIDTH = 186
local CELL_HEIGHT = 34
local CELL_GAP = 3
-- A dimmed card: its plate darkens, its text stays readable.
local DIM_TRANSPARENCY = 0.45

local STYLE = Presentation.styleAttribute()
local METER = Presentation.awakeningMeterAttribute()
local UNTIL = Presentation.awakeningUntilAttribute()
local ENERGY = Presentation.energyAttribute()
local ENERGY_AT = Presentation.energyAtAttribute()
local CHARGE_GAIN_AT = Presentation.chargeGainAtAttribute()

type CardUi = {
	-- nil for the Awaken card.
	card: HudFeed.Card?,
	-- The name shown outside Awakening (the card's own, or the Awaken card's).
	name: string,
	cell: Frame,
	nameLabel: TextLabel,
	dim: Frame,
	wipe: Frame,
	wipeEdge: Frame,
	ring: Frame,
	timer: TextLabel,
	stroke: UIStroke,
	keyPlate: TextLabel,
	keyScale: UIScale,
	flare: Frame,
	binding: HudKit.Binding,
	note: AbilityCards.Note?,
	pulse: AbilityCards.Pulse,
	-- The Awakened state the name label was last written for.
	awakenedShown: boolean,
}

type CardSpec = {
	order: number,
	key: string,
	action: string,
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

local function buildCard(group: Instance, host: HudKit.Host, spec: CardSpec): CardUi
	local isAwaken = spec.card == nil
	local accent = if isAwaken then COLOR.GOLD else COLOR.EMBER

	-- Each card sits in a 186x34 cell with the plate inset 3 px so its thick stroke is not clipped.
	local cell = Instance.new("Frame")
	cell.Name = "Cell_" .. spec.key
	cell.LayoutOrder = spec.order
	cell.Size = UDim2.fromOffset(CELL_WIDTH, CELL_HEIGHT)
	cell.BackgroundTransparency = 1
	cell.Parent = group

	local slot = Instance.new("Frame")
	slot.Name = "Slot_" .. spec.key
	slot.Position = UDim2.fromOffset(3, 3)
	slot.Size = UDim2.new(1, -6, 1, -6)
	slot.BackgroundColor3 = Color3.new(1, 1, 1)
	slot.BackgroundTransparency = 0.04
	slot.BorderSizePixel = 0
	slot.ClipsDescendants = true
	slot.Parent = cell
	HudKit.corner(slot, UDim.new(0, 6))
	local heat = Instance.new("UIGradient")
	heat.Rotation = 0
	heat.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromHex(if isAwaken then "#B01C22" else "#7A1A12")),
		ColorSequenceKeypoint.new(0.6, Color3.fromHex(if isAwaken then "#4A1410" else "#2A0E10")),
		ColorSequenceKeypoint.new(1, Color3.fromHex("#12080A")),
	})
	heat.Parent = slot

	-- Tint strip down the left edge (fire for abilities, gold to red for the Awaken card).
	local accentBar = Instance.new("Frame")
	accentBar.Name = "AccentBar"
	accentBar.Size = UDim2.new(0, 6, 1, 0)
	accentBar.BackgroundColor3 = Color3.new(1, 1, 1)
	accentBar.BorderSizePixel = 0
	accentBar.ZIndex = 2
	accentBar.Parent = slot
	HudKit.gradient(
		accentBar,
		if isAwaken then COLOR.GOLD else COLOR.EMBER,
		if isAwaken then COLOR.CRIMSON else Color3.fromHex("#B0141C"),
		90
	)
	local topShine = Instance.new("Frame")
	topShine.Name = "TopShine"
	topShine.Size = UDim2.new(1, 0, 0, 2)
	topShine.BackgroundColor3 = Color3.new(1, 1, 1)
	topShine.BackgroundTransparency = 0.75
	topShine.BorderSizePixel = 0
	topShine.ZIndex = 2
	topShine.Parent = slot
	local slab = Instance.new("Frame")
	slab.Name = "Slab"
	slab.AnchorPoint = Vector2.new(0.5, 0.5)
	slab.Position = UDim2.new(0, 142, 0.5, 0)
	slab.Size = UDim2.fromOffset(8, 60)
	slab.Rotation = 20
	slab.BackgroundColor3 = accent
	slab.BackgroundTransparency = 0.82
	slab.BorderSizePixel = 0
	slab.ZIndex = 1
	slab.Parent = slot
	if isAwaken then
		-- Crown: a gold bar and three notches across the top.
		local crown = Instance.new("Frame")
		crown.Name = "CrownBar"
		crown.Size = UDim2.new(1, 0, 0, 3)
		crown.BackgroundColor3 = COLOR.GOLD
		crown.BorderSizePixel = 0
		crown.ZIndex = 3
		crown.Parent = slot
		for notchIndex = 0, 2 do
			local notch = Instance.new("Frame")
			notch.Name = "CrownNotch"
			notch.AnchorPoint = Vector2.new(0.5, 0.5)
			notch.Position = UDim2.fromOffset(44 + notchIndex * 22, 1)
			notch.Size = UDim2.fromOffset(8, 8)
			notch.Rotation = 45
			notch.BackgroundColor3 = COLOR.GOLD
			notch.BorderSizePixel = 0
			notch.ZIndex = 3
			notch.Parent = slot
		end
	end

	local stroke = HudKit.stroke(slot, accent, 2, 0.1)

	-- The cooldown wipe fills the whole card from the bottom and drains away as the cooldown runs out.
	local wipe = Instance.new("Frame")
	wipe.Name = "Wipe"
	wipe.AnchorPoint = Vector2.new(0, 1)
	wipe.Position = UDim2.fromScale(0, 1)
	wipe.Size = UDim2.fromScale(1, 0)
	wipe.BackgroundColor3 = COLOR.WIPE
	wipe.BackgroundTransparency = 0.1
	wipe.BorderSizePixel = 0
	wipe.ZIndex = 3
	wipe.Parent = slot

	local wipeEdge = Instance.new("Frame")
	wipeEdge.Name = "WipeEdge"
	wipeEdge.Position = UDim2.fromScale(0, 0)
	wipeEdge.Size = UDim2.new(1, 0, 0, 2)
	wipeEdge.BackgroundColor3 = accent
	wipeEdge.BackgroundTransparency = 0.05
	wipeEdge.BorderSizePixel = 0
	wipeEdge.Visible = false
	wipeEdge.ZIndex = 4
	wipeEdge.Parent = wipe

	-- Over the plate and the wipe, under the text: a card the energy does not pay for looks spent, still readable.
	local dim = Instance.new("Frame")
	dim.Name = "Dim"
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 1
	dim.BorderSizePixel = 0
	dim.ZIndex = 4
	dim.Parent = slot
	HudKit.corner(dim, UDim.new(0, 6))

	-- Golden flare burst: flashes on a cast and when the cooldown ends.
	local flare = Instance.new("Frame")
	flare.Name = "Flare"
	flare.Size = UDim2.fromScale(1, 1)
	flare.BackgroundColor3 = COLOR.GOLD
	flare.BackgroundTransparency = 1
	flare.BorderSizePixel = 0
	flare.ZIndex = 5
	flare.Parent = slot
	HudKit.gradient(flare, Color3.new(1, 1, 1), Color3.fromHex("#FF8A1F"), 0)

	local keyPlate = HudTheme.keycap(slot, HudFeed.bindingLabel(spec.action) or "--", 22)
	keyPlate.AnchorPoint = Vector2.new(0, 0.5)
	keyPlate.Position = UDim2.new(0, 11, 0.5, 0)
	keyPlate.Rotation = -6
	keyPlate.BackgroundColor3 = if isAwaken then COLOR.CRIMSON else COLOR.EMBER
	keyPlate.TextColor3 = if isAwaken then COLOR.TEXT else COLOR.INK
	keyPlate.ZIndex = 6
	local keyScale = Instance.new("UIScale")
	keyScale.Parent = keyPlate

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "Name"
	nameLabel.AnchorPoint = Vector2.new(0, 0.5)
	nameLabel.Position = UDim2.new(0, 40, 0.5, 0)
	nameLabel.Size = UDim2.fromOffset(98, 14)
	nameLabel.BackgroundTransparency = 1
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.TextScaled = true
	nameLabel.TextColor3 = COLOR.TEXT
	nameLabel.TextStrokeTransparency = 0.25
	nameLabel.TextStrokeColor3 = SHADOW
	nameLabel.Font = FONT.NUM
	nameLabel.Text = spec.name
	nameLabel.ZIndex = 6
	nameLabel.Parent = slot
	local nameFit = Instance.new("UITextSizeConstraint")
	nameFit.MaxTextSize = 11
	nameFit.MinTextSize = 6
	nameFit.Parent = nameLabel

	-- The countdown ring: only while there is something to count or say (a cooldown, the Awaken card's state).
	local ring = Instance.new("Frame")
	ring.Name = "CdRing"
	ring.AnchorPoint = Vector2.new(1, 0.5)
	ring.Position = UDim2.new(1, -8, 0.5, 0)
	ring.Size = UDim2.fromOffset(24, 24)
	ring.BackgroundColor3 = Color3.fromHex("#0A0405")
	ring.BackgroundTransparency = 0.3
	ring.Visible = false
	ring.ZIndex = 5
	ring.Parent = slot
	HudKit.corner(ring, UDim.new(1, 0))
	HudKit.stroke(ring, accent, 1.5, 0.2)

	-- Oversized countdown: scales itself down to fit when the text is long.
	local timer = Instance.new("TextLabel")
	timer.Name = "Timer"
	timer.AnchorPoint = Vector2.new(0.5, 0.5)
	timer.Position = UDim2.fromScale(0.5, 0.5)
	timer.Size = UDim2.fromOffset(40, 26)
	timer.BackgroundTransparency = 1
	timer.TextXAlignment = Enum.TextXAlignment.Center
	timer.TextColor3 = COLOR.MUTED
	timer.Font = FONT.MONO
	timer.TextScaled = true
	timer.TextStrokeTransparency = 0.2
	timer.TextStrokeColor3 = SHADOW
	timer.Text = ""
	timer.ZIndex = 7
	timer.Parent = ring
	local timerFit = Instance.new("UITextSizeConstraint")
	timerFit.MaxTextSize = 16
	timerFit.MinTextSize = 6
	timerFit.Parent = timer

	local tapButton = Instance.new("TextButton")
	tapButton.Name = "TapButton"
	tapButton.Size = UDim2.fromScale(1, 1)
	tapButton.BackgroundTransparency = 1
	tapButton.Text = ""
	tapButton.AutoButtonColor = false
	tapButton.Active = true
	tapButton.Selectable = false
	tapButton.ZIndex = 8
	tapButton.Parent = slot

	return {
		card = spec.card,
		name = spec.name,
		cell = cell,
		nameLabel = nameLabel,
		dim = dim,
		wipe = wipe,
		wipeEdge = wipeEdge,
		ring = ring,
		timer = timer,
		stroke = stroke,
		keyPlate = keyPlate,
		keyScale = keyScale,
		flare = flare,
		binding = HudKit.bindControl(tapButton, spec.action, host),
		note = nil,
		pulse = AbilityCards.newPulse(),
		awakenedShown = false,
	}
end

-- What every card does with its pulse: the key's pop and the flare, from AbilityCards.pulseView.
local function paintPulse(ui: CardUi, scale: number, burst: number)
	ui.keyScale.Scale = scale
	ui.flare.BackgroundTransparency = 1 - 0.55 * burst
end

local function paintDim(ui: CardUi, dimmed: boolean)
	ui.dim.BackgroundTransparency = if dimmed then DIM_TRANSPARENCY else 1
	ui.keyPlate.BackgroundTransparency = if dimmed then 0.4 else 0
end

-- The card border is always a little heavy: the plate look.
local function paintStroke(ui: CardUi, color: Color3, thickness: number)
	ui.stroke.Color = color
	ui.stroke.Thickness = thickness + 1.2
end

local function updateAbility(
	ui: CardUi,
	card: HudFeed.Card,
	character: Model?,
	serverNow: number,
	awakened: boolean,
	energy: number
)
	local readyAt = read(character, Presentation.readyAttribute(card.slot))
	local note = AbilityCards.note(ui.note, readyAt, serverNow)
	ui.note = note
	local cooldown = HudFeed.cooldown(readyAt, serverNow, note.total)
	ui.pulse = AbilityCards.stepPulse(ui.pulse, not cooldown.ready, serverNow)
	local scale, burst = AbilityCards.pulseView(ui.pulse, serverNow)
	local flash = burst > 0
	local dimmed = not HudFeed.affordable(energy, card.cost)

	if ui.awakenedShown ~= awakened then
		ui.awakenedShown = awakened
		ui.nameLabel.Text = if awakened and card.awakenedName then card.awakenedName else card.name
	end
	ui.nameLabel.TextColor3 = if awakened
		then COLOR.GOLD
		elseif dimmed then COLOR.MUTED
		else COLOR.TEXT

	if cooldown.ready then
		ui.ring.Visible = false
		ui.wipe.Size = UDim2.fromScale(1, 0)
		ui.wipeEdge.Visible = false
		paintStroke(
			ui,
			if awakened or flash then COLOR.GOLD else COLOR.EMBER,
			if flash then 2.4 elseif awakened then 1.6 else 1.1
		)
		ui.keyPlate.BackgroundColor3 = if awakened then COLOR.GOLD else COLOR.EMBER
		ui.keyPlate.TextColor3 = COLOR.INK
	else
		ui.ring.Visible = true
		ui.wipe.Size = UDim2.fromScale(1, cooldown.fraction)
		ui.wipeEdge.Visible = true
		ui.wipeEdge.BackgroundColor3 = if awakened then COLOR.GOLD else COLOR.EMBER
		ui.timer.Font = FONT.NUM
		ui.timer.Text = HudPolishModel.cooldownLabel(cooldown.remaining)
		ui.timer.TextColor3 = COLOR.TEXT
		-- A cast shows in gold for its first moments, then the border settles to the spent colour.
		paintStroke(
			ui,
			if flash or awakened then COLOR.GOLD else COLOR.SPENT,
			if flash then 2.6 else 1.2
		)
		ui.keyPlate.BackgroundColor3 = COLOR.BG_ELEV
		ui.keyPlate.TextColor3 = COLOR.MUTED
	end
	paintDim(ui, dimmed)
	paintPulse(ui, scale, burst)
end

local function updateAwaken(ui: CardUi, awakening: HudFeed.AwakeningView, serverNow: number)
	local state = awakening.state
	ui.pulse = AbilityCards.stepPulse(ui.pulse, state ~= "ready", serverNow)
	local scale, burst = AbilityCards.pulseView(ui.pulse, serverNow)
	local flash = burst > 0
	local active = state == "active"

	if ui.awakenedShown ~= active then
		ui.awakenedShown = active
		ui.nameLabel.Text = if active then AbilityCards.AWAKENED_NAME else ui.name
	end
	ui.nameLabel.TextColor3 = if active then COLOR.GOLD else COLOR.TEXT
	-- No cooldown is published for Awakening, so there is no wipe to draw.
	ui.wipe.Size = UDim2.fromScale(1, 0)
	ui.wipeEdge.Visible = false
	ui.ring.Visible = true

	if active then
		ui.timer.Font = FONT.MONO
		ui.timer.Text = HudPolishModel.cooldownLabel(awakening.secondsLeft)
		ui.timer.TextColor3 = COLOR.GOLD
		paintStroke(ui, COLOR.GOLD, 2.0)
		ui.keyPlate.BackgroundColor3 = COLOR.GOLD
		ui.keyPlate.TextColor3 = COLOR.INK
	elseif state == "ready" then
		ui.timer.Font = FONT.MONO
		ui.timer.Text = "READY"
		ui.timer.TextColor3 = COLOR.GOLD
		paintStroke(ui, COLOR.GOLD, if flash then 2.6 else 1.8)
		ui.keyPlate.BackgroundColor3 = COLOR.GOLD
		ui.keyPlate.TextColor3 = COLOR.INK
	else
		ui.timer.Font = FONT.MONO
		ui.timer.Text = "LOCKED"
		ui.timer.TextColor3 = COLOR.MUTED
		paintStroke(ui, if flash then COLOR.GOLD else COLOR.SPENT, if flash then 2.6 else 1.5)
		ui.keyPlate.BackgroundColor3 = COLOR.CRIMSON
		ui.keyPlate.TextColor3 = COLOR.TEXT
	end
	paintDim(ui, state ~= "ready")
	paintPulse(ui, scale, burst)
end

function AbilityStack.build(host: HudKit.Host): HudKit.Widget
	local cards: { CardUi } = {}
	local shownStyle: string? = nil

	local function releaseAll()
		for _, ui in cards do
			ui.binding.releaseAll()
		end
	end
	local _, group = host.register("AbilityStack", releaseAll)

	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Vertical
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, CELL_GAP)
	list.Parent = group

	-- A style's cards are not another style's: the old frames and their bindings go before the new ones exist.
	local function clear()
		for _, ui in cards do
			ui.binding.destroy()
			ui.cell:Destroy()
		end
		table.clear(cards)
	end

	local function render(stack: AbilityCards.Stack)
		clear()
		for order, card in stack.cards do
			table.insert(
				cards,
				buildCard(group, host, {
					order = order,
					key = tostring(card.slot),
					action = "Ability" .. card.slot,
					name = card.name,
					card = card,
				})
			)
		end
		if stack.awaken then
			table.insert(
				cards,
				buildCard(group, host, {
					order = #stack.cards + 1,
					key = "Awaken",
					action = "Awaken",
					name = stack.awakenName,
					card = nil,
				})
			)
		end
		shownStyle = stack.styleId
	end

	local function update(ctx: HudKit.Ctx)
		local character = ctx.character
		local serverNow = ctx.serverNow
		-- Keep the cards that are up until a real style is published: between lives, or while it replicates, another
		-- style's cards must not flash. Before the first one, nothing is drawn.
		local styleId = AbilityCards.settle(read(character, STYLE), shownStyle)
		if styleId == nil then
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
		for _, ui in cards do
			local card = ui.card
			if card then
				updateAbility(
					ui,
					card,
					character,
					serverNow,
					awakening.state == "active",
					energy.value
				)
			else
				updateAwaken(ui, awakening, serverNow)
			end
		end
	end

	local function destroy()
		for _, ui in cards do
			ui.binding.destroy()
		end
		table.clear(cards)
	end

	return { update = update, destroy = destroy }
end

return AbilityStack
