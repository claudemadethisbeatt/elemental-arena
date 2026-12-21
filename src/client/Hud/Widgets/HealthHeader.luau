--!strict
--[[
	The health display, floating on the world with no panel behind it, as one compact group. From the top: the chips
	(only when needed: LOW HP and the statuses on the fighter, each with the time left draining, and at the right the
	state tag while the fighter is doing something), the fighting style's name behind a small block of its accent, the
	health number with "/ max" and the light combo's pips at the right, and the bar, with a red stretch that trails
	behind what was just lost. The number counts with the fill. The health colors are the HUD's own, the same for
	every style.
	Everything comes from what the server publishes on the character (Shared/Presentation) through HudModel and
	HudFeed; a missing or malformed value shows "--", never a guess. Hud/HeaderLook holds the pure choices (danger,
	the easing, the ghost, the hit flash and nudge, the heal glint, the low-health heartbeat, the state tag's slide,
	the Awakened breath, the status fills, the pip pop).

	Every highlight is a layer made with the bar (never per frame), hidden until an event or low health moves it, and
	every property is written only when its value changed, so a frame where nothing happens writes nothing into the
	CanvasGroups.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HeaderLook = require("../HeaderLook")
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudModel = require("../HudModel")
local HudMotion = require("../HudMotion")
local HudStyle = require("../HudStyle")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local StatusesConfig = require(ReplicatedStorage.Shared.Config.Statuses)
local Styles = require(ReplicatedStorage.Shared.Styles)

local STYLE = HudKit.STYLE
local FACE = HudKit.FACE
local TEXT = HudStyle.TEXT

-- The group from the top of the box, as heights: the chips, the name, the number's row, the bar. The number and the
-- row grow in a taller box. X0 keeps an outline inside the widget's clip.
local X0 = 2
local CHIPS_H, NAME_H, BAR_H, ROW_GAP = 16, 18, 14, 2
local NUMBER_SIZE, TALL_NUMBER_SIZE, TALL = 40, 52, 96
-- A text's line box reaches about this share of its size under the digits' baseline.
local DESCENT = 0.16
local ACCENT_W, ACCENT_H, NAME_X = 4, 14, 10
local PIP_H, PIP_W, FINISHER_W, PIP_GAP = 5, 14, 20, 4
local TAG_W, CHIP_W, LOW_W, CHIP_GAP = 76, 76, 52, 6

local MAX_SIZE = 20
local SECONDS_SIZE = 12
-- The ghost is nearly solid: it has to read as lost health over a translucent track.
local GHOST_TRANSPARENCY = 0.2
-- An unlit pip: the off-white, mostly see-through, so lit and unlit differ in more than hue.
local PIP_UNLIT = 0.72
-- A heal's glint, in pixels along the bar.
local GLINT_W = 14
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

	local label = inkLabel(bar.group, FACE.LABEL, TEXT.BODY)
	label.Position = UDim2.fromOffset(5, 0)
	label.Size = UDim2.fromScale(1, 1)
	label.Text = string.upper(kind)

	local seconds = inkLabel(bar.group, FACE.NUMBER, SECONDS_SIZE, Enum.TextXAlignment.Right)
	seconds.Size = UDim2.new(1, -5, 1, 0)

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

	-- The style's name behind a small block of its accent.
	local mark = Instance.new("Frame")
	mark.Name = "Accent"
	mark.BorderSizePixel = 0
	mark.Size = UDim2.fromOffset(ACCENT_W, ACCENT_H)
	mark.Parent = group
	HudKit.corner(mark, UDim.new(0, 2))
	local styleTag = HudKit.outline(HudKit.text(group, FACE.TITLE, TEXT.TITLE, STYLE.TEXT))
	styleTag.Name = "StyleTag"
	styleTag.TextTruncate = Enum.TextTruncate.AtEnd
	styleTag.Text = "--"

	-- The state tag: a light chip with the state's word in ink, at the right end of the chip row.
	local tagBar = HudKit.slantBar(group, TAG_W, CHIPS_H, "StateTag")
	tagBar.group.AnchorPoint = Vector2.new(1, 0)
	tagBar.layer("Chip", STYLE.TEXT)
	tagBar.group.GroupTransparency = 1
	local stateLabel = inkLabel(tagBar.group, FACE.LABEL, TEXT.BODY, Enum.TextXAlignment.Center)
	stateLabel.Size = UDim2.fromScale(1, 1)
	stateLabel.Text = "--"

	-- The numbers: the current value big, "/ max" smaller and muted, outlined over the world.
	local numbers = HudKit.outline(HudKit.text(group, FACE.NUMBER, NUMBER_SIZE, STYLE.TEXT))
	numbers.Name = "HpNumeric"
	numbers.TextYAlignment = Enum.TextYAlignment.Bottom
	numbers.ZIndex = 3
	numbers.RichText = true

	local chipRow = Instance.new("Frame")
	chipRow.Name = "Statuses"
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

	-- The rows are placed from the box's bottom, and the bar and the pips depend on its width: a preset changes both.
	local width, barY, numberY, numberSize, pipY = 0, 0, 0, NUMBER_SIZE, 0
	local function makeBar()
		local bar = HudKit.slantBar(group, width - 2 * X0, BAR_H, "HealthBar")
		bar.group.Position = UDim2.fromOffset(X0, barY)
		bar.layer("Track", STYLE.BG, HudStyle.TRACK_TRANSPARENCY)
		local ghost = bar.layer("Drain", STYLE.DANGER, GHOST_TRANSPARENCY)
		local fill = bar.layer("Fill", STYLE.TEXT)
		-- The brief highlights over the fill, hidden until an event or low health shows them.
		local beat = bar.layer("Heartbeat", STYLE.TEXT, 1)
		local glint = bar.layer("Glint", STYLE.TEXT, 1)
		local flash = bar.layer("Flash", STYLE.TEXT, 1)
		for _, layer in { ghost, fill, beat, glint, flash } do
			layer.set(0, 0)
		end
		return {
			bar = bar,
			ghost = ghost,
			fill = fill,
			beat = beat,
			glint = glint,
			flash = flash,
		}
	end
	local function place()
		width = root.Size.X.Offset
		local height = root.Size.Y.Offset
		numberSize = if height >= TALL then TALL_NUMBER_SIZE else NUMBER_SIZE
		barY = height - BAR_H
		-- The number's baseline sits just over the bar.
		numberY = barY - ROW_GAP + math.floor(numberSize * DESCENT) - numberSize
		local nameY = numberY + math.floor(numberSize * DESCENT) - NAME_H
		chipRow.Position = UDim2.fromOffset(X0, nameY - CHIPS_H - ROW_GAP)
		tagBar.group.Position = UDim2.fromOffset(width - X0, nameY - CHIPS_H - ROW_GAP)
		mark.Position = UDim2.fromOffset(X0, nameY + (NAME_H - ACCENT_H) / 2)
		styleTag.Position = UDim2.fromOffset(X0 + NAME_X, nameY)
		styleTag.Size = UDim2.fromOffset(math.max(0, width - 2 * X0 - NAME_X), NAME_H)
		numbers.Position = UDim2.fromOffset(X0, numberY)
		numbers.Size = UDim2.fromOffset(width - 2 * X0, numberSize)
		numbers.TextSize = numberSize
		pipY = barY - ROW_GAP - PIP_H - math.floor(numberSize * DESCENT / 2)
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

	-- Combo pips, one per stage of the style's own combo (a Brawler has four, a Vanguard three): small ticks
	-- right-aligned over the bar's end, the last (the finisher) wider. Made again when the style's combo length
	-- changes. Each has a UIScale for its pop; only the newest lit pip pops.
	local pips: { Pip } = {}
	local litBefore = 0
	local popIndex, sincePop, drawnPop = 0, math.huge, 1
	local function placePips()
		local right = width - X0
		for index = #pips, 1, -1 do
			local pip = pips[index]
			pip.group.Position = UDim2.fromOffset(right - pip.width / 2, pipY)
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

	place()
	local drawn = makeBar()
	root:GetPropertyChangedSignal("Size"):Connect(function()
		place()
		drawn.bar.group:Destroy()
		drawn = makeBar()
		drawnFill, drawnGhost, drawnNudge, drawnLow = -1, -1, -1, nil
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
			accent = HudKit.accent(element)
			drawnGlow = -1
			drawnLit = -1
		end

		-- Awakened: the accent block and the name turn to the highlight, with a slow breath (the header's one cue).
		local awake = character ~= nil
			and HeaderLook.awakened(
				character:GetAttribute(Presentation.awakeningUntilAttribute()),
				ctx.serverNow
			)
		awakeMix = HeaderLook.ease(awakeMix, if awake then 1 else 0, ctx.dt)
		local glow = HeaderLook.awakenGlow(awakeMix, clock)
		if glow ~= drawnGlow then
			drawnGlow = glow
			mark.BackgroundColor3 = accent.base:Lerp(accent.highlight, glow)
			styleTag.TextColor3 = STYLE.TEXT:Lerp(accent.highlight, glow)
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
			local row = chipRow.Position.Y.Offset
			tagBar.group.Position = UDim2.fromOffset(width - X0 + slide.offset, row)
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
			local color = HudMotion.healthColor(fillShown)
			if color ~= drawnColor then
				drawnColor = color
				drawn.fill.frame.BackgroundColor3 = HudKit.color(color)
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
			drawn.bar.group.Position = UDim2.fromOffset(X0 + nudge, barY)
			numbers.Position = UDim2.fromOffset(X0 + nudge, numberY)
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
