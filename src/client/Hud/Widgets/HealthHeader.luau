--!strict
--[[
	The health header, top to bottom: the style's name with its element's tick and the combat state tag; the slanted
	health bar with a red ghost that trails behind the fill; the health numbers and the light combo's pips; and a row
	of the statuses on the fighter (Burning, Soaked), each with its seconds left and an underline that drains.
	Everything comes from what the server publishes on the character (Shared/Presentation) through HudModel and
	HudFeed; a missing or malformed value shows "--", never a guess. Hud/HeaderLook holds the pure choices (danger,
	the easing, the ghost, the fill's colors, the hit flash and nudge, the heal glint, the low-health heartbeat, the
	state tag's slide, the Awakened accent, the pip pop).

	Alive, but still at rest: every highlight is a layer made with the bar (never per frame), hidden until an event
	(a hit, a heal, a new pip, a state change, an Awakening) or low health moves it, and every property is written only
	when its value changed, so a frame where nothing happens writes nothing into the CanvasGroups.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HeaderLook = require("../HeaderLook")
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudModel = require("../HudModel")
local HudStyle = require("../HudStyle")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local StatusesConfig = require(ReplicatedStorage.Shared.Config.Statuses)
local Styles = require(ReplicatedStorage.Shared.Styles)

local STYLE = HudKit.STYLE
local FACE = HudKit.FACE
local TEXT = HudStyle.TEXT
local PAD = HudStyle.SPACE.S

-- Rows, from the top of the box (84 px tall in every preset).
local TITLE_Y, TITLE_H = 5, 16
local BAR_Y, BAR_H = 24, 12
local NUMBERS_Y, NUMBERS_H = 38, 22
local CHIPS_Y, CHIPS_H = 63, 16

local TAG_W = 86
local GHOST_TRANSPARENCY = 0.35
-- Pip sides before the 45 degree turn; the finisher is larger. PIP_STEP is center to center.
local PIP, FINISHER, PIP_STEP = 8, 11, 15
local CHIP_W, CHIP_GAP = 92, HudStyle.SPACE.S
local DOT = 6
-- The fill's bright leading edge and a heal's glint, in pixels along the bar.
local EDGE_W, GLINT_W = 2, 14
local LOW_COLOR = HudKit.color(HudStyle.HEALTH.LOW)

-- The "/ max" part of the numbers, smaller and muted, in the same label as the current value.
local MAX_FORMAT = '%s <font size="%d" color="%s">/ %s</font>'

type Chip = {
	frame: Frame,
	dot: Frame,
	seconds: TextLabel,
	underline: Frame,
	-- Its place in the row (1 = leftmost), 0 while hidden; `on` is this frame's answer.
	slot: number,
	on: boolean,
	colorHex: string,
	tenths: number,
	fraction: number,
}

local HealthHeader = {}

local function buildChip(parent: Instance, kind: string): Chip
	local frame = Instance.new("Frame")
	frame.Name = "Status_" .. kind
	frame.Size = UDim2.fromOffset(CHIP_W, CHIPS_H)
	frame.BackgroundColor3 = STYLE.SURFACE
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = parent

	local dot = HudKit.diamond(frame, DOT, STYLE.TEXT, "Element")
	dot.Position = UDim2.fromOffset(8, CHIPS_H / 2 - 1)

	local label = HudKit.text(frame, FACE.LABEL, TEXT.LABEL, STYLE.TEXT)
	label.Position = UDim2.fromOffset(15, 0)
	label.Size = UDim2.new(1, -15, 1, -HudStyle.SHAPE.RULE)
	label.Text = string.upper(kind)

	local seconds =
		HudKit.text(frame, FACE.LABEL, TEXT.LABEL, STYLE.MUTED, Enum.TextXAlignment.Right)
	seconds.Position = UDim2.fromOffset(0, 0)
	seconds.Size = UDim2.new(1, -PAD, 1, -HudStyle.SHAPE.RULE)

	local underline = Instance.new("Frame")
	underline.Name = "Remaining"
	underline.AnchorPoint = Vector2.new(0, 1)
	underline.Position = UDim2.fromScale(0, 1)
	underline.Size = UDim2.fromOffset(0, HudStyle.SHAPE.RULE)
	underline.BorderSizePixel = 0
	underline.Parent = frame

	return {
		frame = frame,
		dot = dot,
		seconds = seconds,
		underline = underline,
		slot = 0,
		on = false,
		colorHex = "",
		tenths = -1,
		fraction = -1,
	}
end

function HealthHeader.build(host: HudKit.Host): HudKit.Widget
	local root, group = host.register("HealthHeader")

	local plate = HudKit.plate(group, "HealthPlate")
	plate.Size = UDim2.fromScale(1, 1)

	-- Title line: the element's tick, the style's name, the state tag on the right.
	local tick = Instance.new("Frame")
	tick.Name = "ElementTick"
	tick.AnchorPoint = Vector2.new(0.5, 0.5)
	tick.Position = UDim2.fromOffset(PAD + 3, TITLE_Y + TITLE_H / 2)
	tick.Size = UDim2.fromOffset(4, 14)
	tick.Rotation = 15
	tick.BorderSizePixel = 0
	tick.Parent = plate

	local styleTag = HudKit.text(plate, FACE.TITLE, TEXT.TITLE, STYLE.TEXT)
	styleTag.Name = "StyleTag"
	styleTag.Position = UDim2.fromOffset(PAD + 12, TITLE_Y)
	styleTag.Size = UDim2.new(1, -(PAD + 12 + PAD + TAG_W + PAD), 0, TITLE_H)
	styleTag.TextTruncate = Enum.TextTruncate.AtEnd
	styleTag.Text = "--"

	local stateChip = Instance.new("Frame")
	stateChip.Name = "StateTag"
	stateChip.AnchorPoint = Vector2.new(1, 0)
	stateChip.Position = UDim2.new(1, -PAD, 0, TITLE_Y)
	stateChip.Size = UDim2.fromOffset(TAG_W, TITLE_H)
	stateChip.BackgroundColor3 = STYLE.TEXT
	stateChip.BackgroundTransparency = 1
	stateChip.BorderSizePixel = 0
	stateChip.Parent = plate
	local stateLabel =
		HudKit.text(stateChip, FACE.LABEL, TEXT.BODY, STYLE.MUTED, Enum.TextXAlignment.Center)
	stateLabel.Size = UDim2.fromScale(1, 1)
	stateLabel.Text = "--"

	-- A thin accent rule under the title, lit only while Awakened.
	local rule = Instance.new("Frame")
	rule.Name = "AwakenedRule"
	rule.Position = UDim2.fromOffset(PAD, TITLE_Y + TITLE_H)
	rule.Size = UDim2.new(1, -(PAD + PAD + TAG_W + PAD), 0, HudStyle.SHAPE.RULE)
	rule.BorderSizePixel = 0
	rule.Visible = false
	rule.Parent = plate

	-- The numbers: the current value big, "/ max" smaller and muted.
	local numbers = HudKit.text(plate, FACE.DISPLAY, TEXT.DISPLAY, STYLE.TEXT)
	numbers.Name = "HpNumeric"
	numbers.Position = UDim2.fromOffset(PAD, NUMBERS_Y)
	numbers.Size = UDim2.fromOffset(200, NUMBERS_H)
	numbers.RichText = true

	local chipRow = Instance.new("Frame")
	chipRow.Name = "Statuses"
	chipRow.Position = UDim2.fromOffset(PAD, CHIPS_Y)
	chipRow.Size = UDim2.new(1, -2 * PAD, 0, CHIPS_H)
	chipRow.BackgroundTransparency = 1
	chipRow.Parent = plate

	-- One chip per kind of status, made once (Config/Statuses, so a new status needs no change here).
	local chips: { [string]: Chip } = {}
	for kind in StatusesConfig do
		chips[kind] = buildChip(chipRow, kind)
	end

	-- The bar and the pips depend on the box's width, which a preset can change.
	local width = 0
	local function makeBar()
		local bar = HudKit.slantBar(plate, width - 2 * PAD, BAR_H, "HealthBar")
		bar.group.Position = UDim2.fromOffset(PAD, BAR_Y)
		bar.layer("Track", STYLE.SURFACE)
		local ghost = bar.layer("Drain", STYLE.DANGER, GHOST_TRANSPARENCY)
		-- White under the blend: the gradient carries the fill's color.
		local fill = bar.layer("Fill", Color3.new(1, 1, 1))
		local gradient = HudKit.blend(fill.frame, STYLE.TEXT, STYLE.TEXT)
		local edge = bar.layer("Edge", HudKit.color(HudStyle.HEALTH.EDGE))
		-- The brief highlights over the fill, hidden until an event or low health shows them.
		local beat = bar.layer("Heartbeat", STYLE.TEXT, 1)
		local glint = bar.layer("Glint", STYLE.TEXT, 1)
		local flash = bar.layer("Flash", STYLE.TEXT, 1)
		for _, layer in { ghost, fill, edge, beat, glint, flash } do
			layer.set(0, 0)
		end
		return {
			bar = bar,
			ghost = ghost,
			fill = fill,
			gradient = gradient,
			edge = edge,
			beat = beat,
			glint = glint,
			flash = flash,
		}
	end

	-- What is on screen, so a property is set only when its value changes. -1 and "" mean "draw next frame".
	local drawnFill, drawnGhost, drawnNudge = -1, -1, 0
	local drawnColor = ""
	local drawnFlash, drawnGlint, drawnBeat, drawnBeatFill = -1, -1, -1, -1
	local drawnLow: boolean? = nil
	local drawnHealth = ""
	local drawnState = ""
	local drawnTagFade = -1
	local drawnLit = -1
	local drawnGlow = -1
	local drawnStyle: unknown = nil
	local drawnHasCharacter: boolean? = nil
	local accent = HudKit.accent(nil)

	-- Combo pips, one per stage of the style's own combo (a Brawler has four, a Vanguard three), right-aligned on
	-- the numbers' line, the last (the finisher) larger. Made again when the style's combo length changes. Each has
	-- a UIScale for its pop; only the newest lit pip pops.
	local pips: { Frame } = {}
	local pipScales: { UIScale } = {}
	local litBefore = 0
	local popIndex, sincePop, drawnPop = 0, math.huge, 1
	local function placePips()
		local total = #pips
		for index, pip in pips do
			local x = width - PAD - FINISHER * 0.75 - (total - index) * PIP_STEP
			pip.Position = UDim2.fromOffset(x, NUMBERS_Y + NUMBERS_H / 2 + 1)
		end
	end
	local function buildPips(total: number)
		for _, pip in pips do
			pip:Destroy()
		end
		table.clear(pips)
		table.clear(pipScales)
		for index = 1, total do
			local side = if index == total then FINISHER else PIP
			local pip = HudKit.diamond(plate, side, STYLE.SURFACE, "ComboPip" .. index)
			local scale = Instance.new("UIScale")
			scale.Parent = pip
			table.insert(pips, pip)
			table.insert(pipScales, scale)
		end
		placePips()
		drawnLit = -1
		litBefore, popIndex, drawnPop = 0, 0, 1
	end

	width = root.Size.X.Offset
	local drawn = makeBar()
	root:GetPropertyChangedSignal("Size"):Connect(function()
		width = root.Size.X.Offset
		drawn.bar.group:Destroy()
		drawn = makeBar()
		drawnFill, drawnGhost, drawnNudge, drawnLow = -1, -1, 0, nil
		drawnColor = ""
		drawnFlash, drawnGlint, drawnBeat, drawnBeatFill = -1, -1, -1, -1
		placePips()
	end)

	-- The last swing of the local fighter and when it began (server time). Any other action or a break in the combo
	-- ends it, as it does on the server (Shared/LightCombo), so the pips do not outlast it.
	local comboStage = 0
	local comboAt = 0
	local localId = Players.LocalPlayer.UserId
	host.onEvent(function(event)
		if event.who ~= localId then
			return
		end
		if event.kind == "Swing" then
			comboStage = event.stage or 0
			comboAt = workspace:GetServerTimeNow()
		elseif event.kind == "Cast" or event.kind == "Dash" or event.kind == "Interrupted" then
			comboStage = 0
		end
	end)

	local ghost = HeaderLook.newGhost(0)
	local wasAvailable = false
	local sinceHit = math.huge
	-- The fill as drawn, easing toward the published share.
	local fillShown = 0
	local flash: HeaderLook.Flash = HeaderLook.flash(0)
	local sinceFlash, sinceGlint = math.huge, math.huge
	local tagActive = false
	local sinceTag = math.huge
	-- How Awakened the header looks, 0 to 1, easing in and out.
	local awakeMix = 0
	-- A steady local clock for the slow idle motion (the heartbeat, the Awakened shimmer).
	local clock = 0
	-- The character and style last drawn: a new life or a new style starts with nothing carried over, even when the
	-- replacement arrives with its attributes already published.
	local lastCharacter: Model? = nil
	local lastStyle: unknown = nil

	local function update(ctx: HudKit.Ctx)
		clock += ctx.dt
		local character = ctx.character
		local styleId = if character
			then character:GetAttribute(Presentation.styleAttribute())
			else nil
		-- A new life starts the health feedback over; a new style keeps the same health (the server carries it).
		local fresh = character ~= lastCharacter
		local restyled = styleId ~= lastStyle
		lastCharacter, lastStyle = character, styleId
		if fresh or restyled then
			-- The server ends the combo on a new life or style (Shared/LightCombo), so the pips do too, and a pip
			-- still popping settles at once.
			comboStage = 0
			local popping = pipScales[popIndex]
			if popping then
				popping.Scale = 1
			end
			popIndex, sincePop, drawnPop = 0, math.huge, 1
		end

		-- The style's name and accent change only with the style (or a life starting or ending).
		local hasCharacter = character ~= nil
		if styleId ~= drawnStyle or hasCharacter ~= drawnHasCharacter then
			drawnStyle, drawnHasCharacter = styleId, hasCharacter
			styleTag.Text = if hasCharacter
				then string.upper(Styles.displayNameOf(styleId))
				else "--"
			accent = HudKit.accent(HudFeed.element(styleId))
			rule.BackgroundColor3 = accent.highlight
			drawnGlow = -1
			drawnLit = -1
		end

		-- Awakened: the tick and the rule under the title take the accent's highlight, with a slow breath.
		local awake = character ~= nil
			and HeaderLook.awakened(
				character:GetAttribute(Presentation.awakeningUntilAttribute()),
				ctx.serverNow
			)
		awakeMix = HeaderLook.ease(awakeMix, if awake then 1 else 0, ctx.dt)
		local glow = HeaderLook.awakenGlow(awakeMix, clock)
		if glow ~= drawnGlow then
			drawnGlow = glow
			tick.BackgroundColor3 = accent.base:Lerp(accent.highlight, glow)
			rule.Visible = glow > 0
			rule.BackgroundTransparency = 1 - glow
		end

		local tag =
			HeaderLook.stateTag(if character then character:GetAttribute("CombatState") else nil)
		if tag.text ~= drawnState then
			drawnState = tag.text
			stateLabel.Text = tag.text
			stateLabel.TextColor3 = if tag.active then STYLE.INK else STYLE.MUTED
			tagActive = tag.active
			sinceTag = 0
			drawnTagFade = -1
		end
		sinceTag += ctx.dt
		local slide = HeaderLook.tagIn(sinceTag)
		if slide.fade ~= drawnTagFade then
			drawnTagFade = slide.fade
			stateLabel.TextTransparency = slide.fade
			stateLabel.Position = UDim2.fromOffset(slide.offset, 0)
			stateChip.BackgroundTransparency = if tagActive then slide.fade else 1
		end

		local combo = HudFeed.combo(styleId, comboStage, comboAt, ctx.serverNow)
		if combo.total ~= #pips then
			buildPips(combo.total)
		end
		if combo.lit ~= litBefore then
			local popped = HeaderLook.newPip(litBefore, combo.lit)
			litBefore = combo.lit
			if popped then
				-- A pip still mid-pop settles at once, so only one pip is ever scaled.
				local previous = pipScales[popIndex]
				if previous and popIndex ~= popped then
					previous.Scale = 1
				end
				popIndex, sincePop, drawnPop = popped, 0, -1
			end
		end
		sincePop += ctx.dt
		local popScale = if popIndex > 0 then HeaderLook.pipScale(sincePop) else 1
		if popScale ~= drawnPop then
			drawnPop = popScale
			local scale = pipScales[popIndex]
			if scale then
				scale.Scale = popScale
			end
		end
		if combo.lit ~= drawnLit then
			drawnLit = combo.lit
			for index, pip in pips do
				local lit = index <= combo.lit
				pip.BackgroundColor3 = if not lit
					then STYLE.SURFACE
					elseif index == combo.total then accent.highlight
					else STYLE.TEXT
			end
		end

		local health = HudModel.health(
			if character then character:GetAttribute("CombatHealth") else nil,
			if character then character:GetAttribute("CombatMaxHealth") else nil
		)
		local fraction = if health.available then health.fraction else 0
		local low = health.available and HeaderLook.low(fraction)
		if health.text ~= drawnHealth then
			drawnHealth = health.text
			local current, maximum = string.match(health.text, "^(%d+)%s*/%s*(%d+)$")
			numbers.Text = string.format(
				MAX_FORMAT,
				current or "--",
				TEXT.TITLE,
				HudStyle.COLOR.MUTED,
				maximum or "--"
			)
		end
		if low ~= drawnLow then
			drawnLow = low
			numbers.TextColor3 = if low then LOW_COLOR else STYLE.TEXT
		end

		if not health.available then
			wasAvailable = false
			ghost = HeaderLook.newGhost(0)
			fillShown = 0
			sinceFlash, sinceGlint = math.huge, math.huge
		elseif wasAvailable and not fresh then
			local change = fraction - ghost.last
			if change < 0 then
				sinceHit = 0
				flash = HeaderLook.flash(-change)
				sinceFlash = 0
			elseif change > 0 and HeaderLook.glint(sinceGlint) == nil then
				-- A heal glints once; a heal while it still sweeps does not restart it.
				sinceGlint = 0
			end
			ghost = HeaderLook.stepGhost(ghost, fraction, ctx.dt)
			fillShown = HeaderLook.ease(fillShown, fraction, ctx.dt)
		else
			-- The first value of a life: nothing was lost, so no ghost, no flash and no nudge.
			wasAvailable = true
			ghost = HeaderLook.newGhost(fraction)
			fillShown = fraction
			sinceFlash, sinceGlint, sinceHit = math.huge, math.huge, math.huge
		end
		local span = drawn.bar.span
		if fillShown ~= drawnFill then
			drawnFill = fillShown
			drawn.fill.set(0, fillShown)
			local pixels = fillShown * span
			drawn.edge.setPixels(math.max(0, pixels - EDGE_W), math.min(EDGE_W, pixels))
			local deep, bright = HeaderLook.fillColors(fillShown)
			if bright ~= drawnColor then
				drawnColor = bright
				drawn.gradient.Color = ColorSequence.new(HudKit.color(deep), HudKit.color(bright))
			end
		end
		local ghostWidth = HeaderLook.ghostDrawn(ghost, fillShown)
		if ghostWidth ~= drawnGhost then
			drawnGhost = ghostWidth
			drawn.ghost.set(0, ghostWidth)
		end
		sinceHit += ctx.dt
		sinceFlash += ctx.dt
		sinceGlint += ctx.dt
		local nudge = HeaderLook.nudge(sinceHit)
		if nudge ~= drawnNudge then
			drawnNudge = nudge
			drawn.bar.group.Position = UDim2.fromOffset(PAD + nudge, BAR_Y)
		end

		-- The hit's flash covers only the stretch just lost (the fill's value up to the held ghost).
		local flashAlpha = HeaderLook.flashAlpha(flash, sinceFlash)
		if flashAlpha ~= drawnFlash then
			drawnFlash = flashAlpha
			if flashAlpha > 0 then
				drawn.flash.set(fraction, ghostWidth)
				drawn.flash.frame.BackgroundTransparency = 1 - flashAlpha
			else
				drawn.flash.set(0, 0)
			end
		end

		local glint = HeaderLook.glint(sinceGlint)
		local glintAlpha = if glint then glint.alpha else 0
		if glintAlpha ~= drawnGlint then
			drawnGlint = glintAlpha
			if glint and glintAlpha > 0 then
				local pixels = fillShown * span
				local left = math.clamp(glint.at * pixels - GLINT_W / 2, 0, pixels)
				drawn.glint.setPixels(left, math.min(GLINT_W, pixels - left))
				drawn.glint.frame.BackgroundTransparency = 1 - glintAlpha
			else
				drawn.glint.set(0, 0)
			end
		end

		local beat = HeaderLook.heartbeat(clock, fraction)
		if beat ~= drawnBeat or (beat > 0 and fillShown ~= drawnBeatFill) then
			drawnBeat, drawnBeatFill = beat, fillShown
			if beat > 0 then
				drawn.beat.set(0, fillShown)
				drawn.beat.frame.BackgroundTransparency = 1 - beat
			else
				drawn.beat.set(0, 0)
			end
		end

		-- The statuses, left to right, longest first (HudFeed.statuses orders them).
		local active = HudFeed.statuses(function(kind: string): unknown
			return if character
				then character:GetAttribute(Presentation.statusAttribute(kind))
				else nil
		end, ctx.serverNow)
		for _, chip in chips do
			chip.on = false
		end
		for index, status in active do
			local chip = chips[status.kind]
			chip.on = true
			if chip.slot ~= index then
				chip.slot = index
				chip.frame.Position = UDim2.fromOffset((index - 1) * (CHIP_W + CHIP_GAP), 0)
				chip.frame.Visible = true
			end
			if status.color ~= chip.colorHex then
				chip.colorHex = status.color
				local color = Color3.fromHex(status.color)
				chip.dot.BackgroundColor3 = color
				chip.underline.BackgroundColor3 = color
			end
			local tenths = math.round(status.secondsLeft * 10)
			if tenths ~= chip.tenths then
				chip.tenths = tenths
				chip.seconds.Text = string.format("%.1fs", tenths / 10)
			end
			if status.fraction ~= chip.fraction then
				chip.fraction = status.fraction
				chip.underline.Size = UDim2.new(status.fraction, 0, 0, HudStyle.SHAPE.RULE)
			end
		end
		for _, chip in chips do
			if not chip.on and chip.slot ~= 0 then
				chip.frame.Visible = false
				chip.slot = 0
			end
		end
	end

	return { update = update }
end

return HealthHeader
