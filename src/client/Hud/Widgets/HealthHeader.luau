--!strict
--[[
	The health header, top to bottom: the style's name with its element's tick and the combat state tag; the slanted
	health bar with a red ghost that trails behind the fill; the health numbers and the light combo's pips; and a row
	of the statuses on the fighter (Burning, Soaked), each with its seconds left and an underline that drains.
	Everything comes from what the server publishes on the character (Shared/Presentation) through HudModel and
	HudFeed; a missing or malformed value shows "--", never a guess. Hud/HeaderLook holds the pure choices (danger,
	the ghost, the hit nudge, the state tag).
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

	local dot = Instance.new("Frame")
	dot.Name = "Element"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromOffset(8, CHIPS_H / 2 - 1)
	dot.Size = UDim2.fromOffset(DOT, DOT)
	dot.Rotation = 45
	dot.BorderSizePixel = 0
	dot.Parent = frame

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
		local fill = bar.layer("Fill", STYLE.TEXT)
		ghost.set(0, 0)
		fill.set(0, 0)
		return { bar = bar, ghost = ghost, fill = fill }
	end

	-- What is on screen, so a property is set only when its value changes. -1 and "" mean "draw next frame".
	local drawnFill, drawnGhost, drawnNudge = -1, -1, 0
	local drawnLow: boolean? = nil
	local drawnHealth = ""
	local drawnState = ""
	local drawnLit = -1
	local drawnStyle: unknown = nil
	local drawnHasCharacter: boolean? = nil
	local accent = HudKit.accent(nil)

	-- Combo pips, one per stage of the style's own combo (a Brawler has four, a Vanguard three), right-aligned on
	-- the numbers' line, the last (the finisher) larger. Made again when the style's combo length changes.
	local pips: { Frame } = {}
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
		for index = 1, total do
			local side = if index == total then FINISHER else PIP
			local pip = Instance.new("Frame")
			pip.Name = "ComboPip" .. index
			pip.AnchorPoint = Vector2.new(0.5, 0.5)
			pip.Size = UDim2.fromOffset(side, side)
			pip.Rotation = 45
			pip.BorderSizePixel = 0
			pip.Parent = plate
			table.insert(pips, pip)
		end
		placePips()
		drawnLit = -1
	end

	width = root.Size.X.Offset
	local drawn = makeBar()
	root:GetPropertyChangedSignal("Size"):Connect(function()
		width = root.Size.X.Offset
		drawn.bar.group:Destroy()
		drawn = makeBar()
		drawnFill, drawnGhost, drawnNudge, drawnLow = -1, -1, 0, nil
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

	local function update(ctx: HudKit.Ctx)
		local character = ctx.character
		local styleId = if character
			then character:GetAttribute(Presentation.styleAttribute())
			else nil

		-- The style's name and accent change only with the style (or a life starting or ending).
		local hasCharacter = character ~= nil
		if styleId ~= drawnStyle or hasCharacter ~= drawnHasCharacter then
			drawnStyle, drawnHasCharacter = styleId, hasCharacter
			styleTag.Text = if hasCharacter
				then string.upper(Styles.displayNameOf(styleId))
				else "--"
			accent = HudKit.accent(HudFeed.element(styleId))
			tick.BackgroundColor3 = accent.base
			drawnLit = -1
		end

		local tag =
			HeaderLook.stateTag(if character then character:GetAttribute("CombatState") else nil)
		if tag.text ~= drawnState then
			drawnState = tag.text
			stateLabel.Text = tag.text
			stateLabel.TextColor3 = if tag.active then STYLE.INK else STYLE.MUTED
			stateChip.BackgroundTransparency = if tag.active then 0 else 1
		end

		local combo = HudFeed.combo(styleId, comboStage, comboAt, ctx.serverNow)
		if combo.total ~= #pips then
			buildPips(combo.total)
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
			numbers.TextColor3 = if low then STYLE.DANGER else STYLE.TEXT
			drawn.fill.frame.BackgroundColor3 = if low then STYLE.DANGER else STYLE.TEXT
		end

		if not health.available then
			wasAvailable = false
			ghost = HeaderLook.newGhost(0)
		elseif wasAvailable then
			if fraction < ghost.last then
				sinceHit = 0
			end
			ghost = HeaderLook.stepGhost(ghost, fraction, ctx.dt)
		else
			-- The first value of a life: nothing was lost, so no ghost and no nudge.
			wasAvailable = true
			ghost = HeaderLook.newGhost(fraction)
		end
		if fraction ~= drawnFill then
			drawnFill = fraction
			drawn.fill.set(0, fraction)
		end
		if ghost.shown ~= drawnGhost then
			drawnGhost = ghost.shown
			drawn.ghost.set(0, ghost.shown)
		end
		sinceHit += ctx.dt
		local nudge = HeaderLook.nudge(sinceHit)
		if nudge ~= drawnNudge then
			drawnNudge = nudge
			drawn.bar.group.Position = UDim2.fromOffset(PAD + nudge, BAR_Y)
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
