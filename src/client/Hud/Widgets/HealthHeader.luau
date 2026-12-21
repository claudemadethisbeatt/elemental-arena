--!strict
--[[
	The health header, floating on the world with no panel behind it. Top row: the identity chip (a slanted chip
	filled with the style's slowly drifting gradient, a hot gem and the style's name in ink) and, beside it, the white
	state tag, shown only when the fighter is doing something. Middle: health as one object, the number (big, with
	"/ max" small on its baseline) standing on the slanted bar, which runs the box's full width, with a red ghost that
	trails behind the fill and the light combo's pips under its right end. The number counts with the fill. Bottom row, only when needed: a LOW HP chip and the statuses on the fighter (Burning, Soaked), each a
	chip in its element's color whose paler stretch grows as its seconds run out.
	Everything comes from what the server publishes on the character (Shared/Presentation) through HudModel and
	HudFeed; a missing or malformed value shows "--", never a guess. Hud/HeaderLook holds the pure choices (danger,
	the easing, the ghost, the fill's colors, the hit flash and nudge, the heal glint, the low-health heartbeat, the
	state tag's slide, the Awakened chip, the status fills, the pip pop).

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
local SLANT = HudStyle.SHAPE.SLANT_RATIO

-- Rows, from the top of the box (84 px tall in every preset). X0 keeps the number's outline inside the widget's clip.
local X0 = 2
local ID_Y, ID_H = 0, 20
local TAG_Y, TAG_H, TAG_W, TAG_GAP = 2, 16, 86, 4
local BAR_Y, BAR_H = 46, 16
-- The number stands on the bar, its left edge at the bar's top-left corner. Its line box reaches NUM_DROP under the
-- bar's top, so the digits' baseline (about a fifth of the text size above the box's bottom) meets the bar with no gap.
local NUMBER_SIZE, NUM_DROP, NUM_W = 44, 10, 200
local NUM_X = X0 + math.ceil(BAR_H * SLANT)
-- PIP_Y is the pips' center.
local PIP_Y, PIP_H, PIP_W, FINISHER_W, PIP_GAP = 67, 5, 12, 18, 4
local CHIPS_Y, CHIPS_H, CHIP_W, LOW_W, CHIP_GAP = 65, 18, 88, 60, HudStyle.SPACE.S

local MAX_SIZE = 16
-- A status's seconds, in the number face, a little larger than its name.
local SECONDS_SIZE = 12
-- The identity chip: the gem's center and the name's start from the chip's left, and the room past the name.
local GEM, GEM_X, NAME_X, NAME_PAD = 8, 16, 24, 8
-- The ghost is nearly solid: it has to read as lost health over a translucent track.
local GHOST_TRANSPARENCY = 0.2
-- An unlit pip: the off-white, mostly see-through, so lit and unlit differ in more than hue.
local PIP_UNLIT = 0.72
-- The fill's bright leading edge and a heal's glint, in pixels along the bar.
local EDGE_W, GLINT_W = 3, 14
local LOW_COLOR = HudKit.color(HudStyle.HEALTH.LOW)

-- The "/ max" part of the numbers, smaller and muted, in the same label as the current value.
local MAX_FORMAT = '%s<font size="%d" color="%s"> / %s</font>'

type Chip = {
	group: CanvasGroup,
	left: HudKit.SlantLayer,
	spent: HudKit.SlantLayer,
	seconds: TextLabel,
	-- Its x in the row, -1 while hidden; `on` is this frame's answer.
	x: number,
	on: boolean,
	colorHex: string,
	tenths: number,
}

type Pip = { group: CanvasGroup, fill: Frame, scale: UIScale, width: number }

local HealthHeader = {}

-- Ink text on a colored or light chip (no outline), drawn above the chip's layers.
local function inkLabel(
	parent: Instance,
	face: Font,
	size: number,
	alignX: Enum.TextXAlignment?
): TextLabel
	local label = HudKit.text(parent, face, size, STYLE.INK, alignX)
	label.ZIndex = 2
	return label
end

-- A status chip: a fixed size, so it is made once and only moved, recolored and shown.
local function buildChip(parent: Instance, kind: string): Chip
	local bar = HudKit.slantBar(parent, CHIP_W, CHIPS_H, "Status_" .. kind)
	bar.group.Visible = false
	local spent = bar.layer("Spent", STYLE.TEXT)
	local left = bar.layer("Left", STYLE.TEXT)
	local slant = CHIPS_H * SLANT

	local label = inkLabel(bar.group, FACE.LABEL, TEXT.BODY)
	label.Position = UDim2.fromOffset(slant / 2 + 5, 0)
	label.Size = UDim2.fromScale(1, 1)
	label.Text = string.upper(kind)

	local seconds = inkLabel(bar.group, FACE.NUMBER, SECONDS_SIZE, Enum.TextXAlignment.Right)
	seconds.Size = UDim2.new(1, -(slant / 2 + 5), 1, 0)

	return {
		group = bar.group,
		left = left,
		spent = spent,
		seconds = seconds,
		x = -1,
		on = false,
		colorHex = "",
		tenths = -1,
	}
end

function HealthHeader.build(host: HudKit.Host): HudKit.Widget
	local root, group = host.register("HealthHeader")

	-- The identity chip's gem and name sit over the chip, which is made again when its width changes.
	local gem = HudKit.diamond(group, GEM, STYLE.TEXT, "Gem")
	gem.Position = UDim2.fromOffset(X0 + GEM_X, ID_Y + ID_H / 2)
	gem.ZIndex = 2
	HudKit.stroke(gem, STYLE.INK, 1.5, 0)

	local styleTag = inkLabel(group, FACE.TITLE, TEXT.TITLE)
	styleTag.Name = "StyleTag"
	styleTag.Position = UDim2.fromOffset(X0 + NAME_X, ID_Y)
	styleTag.TextTruncate = Enum.TextTruncate.AtEnd
	styleTag.Text = "--"

	-- The state tag: a white slanted chip with the state's word in ink, moved beside the identity chip.
	local tagBar = HudKit.slantBar(group, TAG_W, TAG_H, "StateTag")
	tagBar.layer("Chip", STYLE.TEXT)
	tagBar.group.GroupTransparency = 1
	local stateLabel = inkLabel(tagBar.group, FACE.LABEL, TEXT.BODY, Enum.TextXAlignment.Center)
	stateLabel.Size = UDim2.fromScale(1, 1)
	stateLabel.Text = "--"

	-- The numbers: the current value big, "/ max" smaller and muted, outlined over the world.
	local numbers = HudKit.outline(HudKit.text(group, FACE.NUMBER, NUMBER_SIZE, STYLE.TEXT))
	numbers.Name = "HpNumeric"
	numbers.Position = UDim2.fromOffset(NUM_X, BAR_Y + NUM_DROP - NUMBER_SIZE)
	numbers.Size = UDim2.fromOffset(NUM_W, NUMBER_SIZE)
	numbers.TextYAlignment = Enum.TextYAlignment.Bottom
	numbers.ZIndex = 3
	numbers.RichText = true

	local chipRow = Instance.new("Frame")
	chipRow.Name = "Statuses"
	chipRow.Position = UDim2.fromOffset(X0, CHIPS_Y)
	chipRow.Size = UDim2.new(1, -X0, 0, CHIPS_H)
	chipRow.BackgroundTransparency = 1
	chipRow.Parent = group

	-- Low health says so in a word and a shape, not by the red alone.
	local lowBar = HudKit.slantBar(chipRow, LOW_W, CHIPS_H, "LowHealth")
	lowBar.layer("Chip", STYLE.DANGER)
	lowBar.group.Visible = false
	local lowLabel = inkLabel(lowBar.group, FACE.LABEL, TEXT.BODY, Enum.TextXAlignment.Center)
	lowLabel.Size = UDim2.fromScale(1, 1)
	lowLabel.Text = "LOW HP"

	-- One chip per kind of status, made once (Config/Statuses, so a new status needs no change here).
	local chips: { [string]: Chip } = {}
	for kind in StatusesConfig do
		chips[kind] = buildChip(chipRow, kind)
	end

	-- The bar, the identity chip and the pips depend on the box's width, which a preset can change.
	local width = 0
	local function makeBar()
		local bar = HudKit.slantBar(group, width - 2 * X0, BAR_H, "HealthBar")
		bar.group.Position = UDim2.fromOffset(X0, BAR_Y)
		bar.layer("Track", STYLE.BG, HudStyle.TRACK_TRANSPARENCY)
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

	-- The identity chip, as wide as the name needs, never so wide that the state tag leaves the box.
	local chipWidth = 0
	local function makeIdChip()
		local most = math.max(NAME_X + NAME_PAD, width - X0 - TAG_GAP - TAG_W)
		local slant = ID_H * SLANT
		-- The name's room first: a name too long for it is cut, and its bounds are the cut text's.
		styleTag.Size = UDim2.fromOffset(math.max(0, most - NAME_X - slant / 2), ID_H)
		local wanted = NAME_X + styleTag.TextBounds.X + NAME_PAD + slant / 2
		chipWidth = math.clamp(wanted, NAME_X + NAME_PAD, most)
		local bar = HudKit.slantBar(group, chipWidth, ID_H, "IdentityChip")
		bar.group.Position = UDim2.fromOffset(X0, ID_Y)
		local fill = bar.layer("Fill", Color3.new(1, 1, 1))
		return { bar = bar, gradient = HudKit.blend(fill.frame, STYLE.TEXT, STYLE.TEXT) }
	end

	-- What is on screen, so a property is set only when its value changes. -1 and "" mean "draw next frame".
	local drawnFill, drawnGhost, drawnNudge = -1, -1, 0
	local drawnColor = ""
	local drawnFlash, drawnGlint, drawnBeat, drawnBeatFill = -1, -1, -1, -1
	local drawnLow: boolean? = nil
	local drawnHealth = ""
	local drawnDrift = math.huge
	local drawnState = ""
	local drawnTagFade = -1
	local drawnLit = -1
	local drawnGlow = -1
	local drawnStyle: unknown = nil
	local drawnHasCharacter: boolean? = nil
	local accentHex = HudStyle.accent(nil)
	local accent = HudKit.accent(nil)

	-- Combo pips, one per stage of the style's own combo (a Brawler has four, a Vanguard three): small slanted ticks
	-- right-aligned under the bar's end, the last (the finisher) wider. Made again when the style's combo length
	-- changes. Each has a UIScale for its pop; only the newest lit pip pops.
	local pips: { Pip } = {}
	local litBefore = 0
	local popIndex, sincePop, drawnPop = 0, math.huge, 1
	local function placePips()
		-- Under the bar's bottom-right corner, which sits a slant in from its top-right.
		local right = width - X0 - BAR_H * SLANT
		for index = #pips, 1, -1 do
			local pip = pips[index]
			pip.group.Position = UDim2.fromOffset(right - pip.width / 2, PIP_Y)
			right -= pip.width + PIP_GAP
		end
	end
	local function buildPips(total: number)
		for _, pip in pips do
			pip.group:Destroy()
		end
		table.clear(pips)
		for index = 1, total do
			local pipWidth = if index == total then FINISHER_W else PIP_W
			local bar = HudKit.slantBar(group, pipWidth, PIP_H, "ComboPip" .. index)
			bar.group.AnchorPoint = Vector2.new(0.5, 0.5)
			local scale = Instance.new("UIScale")
			scale.Parent = bar.group
			local fill = bar.layer("Fill", STYLE.TEXT, PIP_UNLIT)
			table.insert(
				pips,
				{ group = bar.group, fill = fill.frame, scale = scale, width = pipWidth }
			)
		end
		placePips()
		drawnLit = -1
		litBefore, popIndex, drawnPop = 0, 0, 1
	end

	width = root.Size.X.Offset
	local drawn = makeBar()
	local idChip = makeIdChip()
	local remaking = false
	local function remakeIdChip()
		-- makeIdChip resizes the name, which can fire TextBounds again at once: it reads the new bounds itself.
		if remaking then
			return
		end
		remaking = true
		idChip.bar.group:Destroy()
		idChip = makeIdChip()
		remaking = false
		drawnGlow = -1
		drawnDrift = math.huge
		-- The state tag sits just past the chip's lower corner.
		drawnTagFade = -1
	end
	root:GetPropertyChangedSignal("Size"):Connect(function()
		width = root.Size.X.Offset
		drawn.bar.group:Destroy()
		drawn = makeBar()
		drawnFill, drawnGhost, drawnNudge, drawnLow = -1, -1, -1, nil
		drawnColor = ""
		drawnFlash, drawnGlint, drawnBeat, drawnBeatFill = -1, -1, -1, -1
		remakeIdChip()
		placePips()
	end)
	-- The name's width is known only once it is laid out (and its font loaded): fit the chip to it then.
	styleTag:GetPropertyChangedSignal("TextBounds"):Connect(remakeIdChip)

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
			local popping = pips[popIndex]
			if popping then
				popping.scale.Scale = 1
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
			local element = HudFeed.element(styleId)
			accentHex = HudStyle.accent(element)
			accent = HudKit.accent(element)
			gem.BackgroundColor3 = accent.hot
			drawnGlow = -1
			drawnLit = -1
		end

		-- Awakened: the identity chip deepens and heats, with a slow breath (the one Awakened cue of the header).
		local awake = character ~= nil
			and HeaderLook.awakened(
				character:GetAttribute(Presentation.awakeningUntilAttribute()),
				ctx.serverNow
			)
		awakeMix = HeaderLook.ease(awakeMix, if awake then 1 else 0, ctx.dt)
		local glow = HeaderLook.awakenGlow(awakeMix, clock)
		if glow ~= drawnGlow then
			drawnGlow = glow
			local left, middle, right = HeaderLook.chipColors(accentHex, glow)
			idChip.gradient.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, HudKit.color(left)),
				ColorSequenceKeypoint.new(0.6, HudKit.color(middle)),
				ColorSequenceKeypoint.new(1, HudKit.color(right)),
			})
		end

		local drift = HeaderLook.chipDrift(clock)
		if drift ~= drawnDrift then
			drawnDrift = drift
			idChip.gradient.Offset = Vector2.new(drift, 0)
		end

		-- The state tag shows only while the fighter does something; it fades and slides in when the word changes.
		local tag =
			HeaderLook.stateTag(if character then character:GetAttribute("CombatState") else nil)
		if tag.text ~= drawnState then
			drawnState = tag.text
			stateLabel.Text = tag.text
			tagActive = tag.active
			sinceTag = 0
			drawnTagFade = -1
		end
		sinceTag += ctx.dt
		local slide = HeaderLook.tagIn(sinceTag)
		if slide.fade ~= drawnTagFade then
			drawnTagFade = slide.fade
			tagBar.group.GroupTransparency = if tagActive then slide.fade else 1
			tagBar.group.Position = UDim2.fromOffset(X0 + chipWidth + TAG_GAP + slide.offset, TAG_Y)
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
				local previous = pips[popIndex]
				if previous and popIndex ~= popped then
					previous.scale.Scale = 1
				end
				popIndex, sincePop, drawnPop = popped, 0, -1
			end
		end
		sincePop += ctx.dt
		local popScale = if popIndex > 0 then HeaderLook.pipScale(sincePop) else 1
		if popScale ~= drawnPop then
			drawnPop = popScale
			local pip = pips[popIndex]
			if pip then
				pip.scale.Scale = popScale
			end
		end
		if combo.lit ~= drawnLit then
			drawnLit = combo.lit
			for index, pip in pips do
				local lit = index <= combo.lit
				pip.fill.BackgroundColor3 = if lit then accent.highlight else STYLE.TEXT
				pip.fill.BackgroundTransparency = if lit then 0 else PIP_UNLIT
			end
		end

		local health = HudModel.health(
			if character then character:GetAttribute("CombatHealth") else nil,
			if character then character:GetAttribute("CombatMaxHealth") else nil
		)
		local fraction = if health.available then health.fraction else 0
		local low = health.available and HeaderLook.low(fraction)
		if low ~= drawnLow then
			drawnLow = low
			numbers.TextColor3 = if low then LOW_COLOR else STYLE.TEXT
			lowBar.group.Visible = low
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
		local current, maximum = string.match(health.text, "^(%d+)%s*/%s*(%d+)$")
		local value, most = tonumber(current), tonumber(maximum)
		local healthText = "--"
		if value and most then
			healthText = tostring(HeaderLook.shownHealth(fillShown, fraction, value, most))
		end
		local healthKey = healthText .. "/" .. (maximum or "--")
		if healthKey ~= drawnHealth then
			drawnHealth = healthKey
			numbers.Text = string.format(
				MAX_FORMAT,
				healthText,
				MAX_SIZE,
				HudStyle.COLOR.MUTED,
				maximum or "--"
			)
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
			-- The number and the bar are one object: they are knocked together.
			drawn.bar.group.Position = UDim2.fromOffset(X0 + nudge, BAR_Y)
			numbers.Position = UDim2.fromOffset(NUM_X + nudge, BAR_Y + NUM_DROP - NUMBER_SIZE)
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

		-- The chips, left to right: LOW HP first while health is low, then the statuses, longest first
		-- (HudFeed.statuses orders them).
		local active = HudFeed.statuses(function(kind: string): unknown
			return if character
				then character:GetAttribute(Presentation.statusAttribute(kind))
				else nil
		end, ctx.serverNow)
		for _, chip in chips do
			chip.on = false
		end
		local x = if low then LOW_W + CHIP_GAP else 0
		for _, status in active do
			local chip = chips[status.kind]
			chip.on = true
			if chip.x ~= x then
				chip.x = x
				chip.group.Position = UDim2.fromOffset(x, 0)
				chip.group.Visible = true
			end
			x += CHIP_W + CHIP_GAP
			if status.color ~= chip.colorHex then
				chip.colorHex = status.color
				local fill, spent = HeaderLook.statusFill(status.color)
				chip.left.frame.BackgroundColor3 = HudKit.color(fill)
				chip.spent.frame.BackgroundColor3 = HudKit.color(spent)
			end
			-- The seconds and the drain move together, ten times a second, not every frame.
			local tenths = math.round(status.secondsLeft * 10)
			if tenths ~= chip.tenths then
				chip.tenths = tenths
				chip.seconds.Text = string.format("%.1fs", tenths / 10)
				chip.left.set(0, status.fraction)
			end
		end
		for _, chip in chips do
			if not chip.on and chip.x ~= -1 then
				chip.group.Visible = false
				chip.x = -1
			end
		end
	end

	return { update = update }
end

return HealthHeader
