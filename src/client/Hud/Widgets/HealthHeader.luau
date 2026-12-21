--!strict
--[[
	The health header: the fighter's style, its combat state, the light combo's pips, and the health bar with a ghost
	that drains behind it.
	Everything comes from attributes the server publishes on the character (Shared/Presentation) through HudModel;
	a missing or malformed value shows "--", never a guess. Cut from Developer 2's header: the level crest, the
	server tier and the progression badge (nothing on this server publishes them).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudModel = require("../HudModel")
local HudPolishModel = require("../HudPolishModel")
local HudTheme = require("../HudTheme")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Styles = require(ReplicatedStorage.Shared.Styles)

local COLOR = HudKit.COLOR
local FONT = HudKit.FONT
local SHADOW = Color3.fromHex("#1A0608")

local HealthHeader = {}

local function label(parent: Instance, name: string, position: UDim2, size: UDim2): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.Position = position
	text.Size = size
	text.BackgroundTransparency = 1
	text.TextColor3 = COLOR.TEXT
	text.TextStrokeColor3 = SHADOW
	text.Parent = parent
	return text
end

function HealthHeader.build(host: HudKit.Host): HudKit.Widget
	local _, group = host.register("HealthHeader")

	-- Inset 3 px so the 2.5 px outer stroke is not clipped by the CanvasGroup.
	local card = HudTheme.panel(group, { name = "HealthCard" })
	card.Position = UDim2.fromOffset(3, 3)
	card.Size = UDim2.new(1, -6, 1, -6)

	local styleTag = label(card, "StyleTag", UDim2.fromOffset(12, 2), UDim2.fromOffset(180, 14))
	styleTag.TextXAlignment = Enum.TextXAlignment.Left
	styleTag.Font = FONT.NUM
	styleTag.TextSize = 12
	styleTag.TextStrokeTransparency = 0.2
	styleTag.Text = "--"

	-- The combat state, as an icon and a word so it reads without color (HudModel.state).
	local pill = Instance.new("Frame")
	pill.Name = "StatePill"
	pill.Position = UDim2.fromOffset(12, 17)
	pill.Size = UDim2.fromOffset(104, 13)
	pill.BackgroundColor3 = COLOR.BG_ELEV
	pill.BorderSizePixel = 0
	pill.Parent = card
	HudKit.corner(pill, UDim.new(1, 0))
	local pillStroke = HudKit.stroke(pill, COLOR.BORDER, 1, 0.2)
	local stateLabel = label(pill, "State", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	stateLabel.Font = FONT.TITLE
	stateLabel.TextSize = 9
	stateLabel.TextColor3 = COLOR.MUTED
	stateLabel.TextStrokeTransparency = 1
	stateLabel.Text = "--"

	-- Combo pips, one per stage of the style's own combo (a Brawler has four, a Vanguard three): lit for the stages
	-- already thrown, the last (the finisher) larger and gold. Made again when the style's combo length changes.
	local pips: { { frame: Frame, scale: UIScale, stroke: UIStroke } } = {}
	local function buildPips(total: number)
		for _, pip in pips do
			pip.frame:Destroy()
		end
		table.clear(pips)
		for index = 1, total do
			local finisher = index == total
			local shard = Instance.new("Frame")
			shard.Name = "ComboPip" .. index
			shard.AnchorPoint = Vector2.new(0.5, 0.5)
			shard.Position = UDim2.fromOffset(18 + (index - 1) * 22, 37)
			shard.Size = UDim2.fromOffset(8, 8)
			shard.Rotation = 45
			shard.BackgroundColor3 = if finisher then COLOR.GOLD else COLOR.EMBER
			shard.BackgroundTransparency = 1
			shard.BorderSizePixel = 0
			shard.Parent = card
			local scale = Instance.new("UIScale")
			scale.Scale = if finisher then 1.2 else 1
			scale.Parent = shard
			table.insert(pips, {
				frame = shard,
				scale = scale,
				stroke = HudKit.stroke(shard, SHADOW, 1.5, 1),
			})
		end
	end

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

	local divider = Instance.new("Frame")
	divider.AnchorPoint = Vector2.new(0.5, 0.5)
	divider.Position = UDim2.new(0, 200, 0.5, 0)
	divider.Size = UDim2.fromOffset(3, 34)
	divider.Rotation = 12
	divider.BackgroundColor3 = COLOR.GOLD
	divider.BackgroundTransparency = 0.35
	divider.BorderSizePixel = 0
	divider.Parent = card

	local hpNow = label(card, "HpNumeric", UDim2.fromOffset(208, 2), UDim2.fromOffset(60, 18))
	hpNow.TextXAlignment = Enum.TextXAlignment.Left
	hpNow.Font = FONT.NUM
	hpNow.TextSize = 15
	hpNow.TextStrokeTransparency = 0
	hpNow.Text = "--"

	local hpMax = label(card, "HpMax", UDim2.fromOffset(264, 4), UDim2.fromOffset(86, 14))
	hpMax.TextXAlignment = Enum.TextXAlignment.Right
	hpMax.Font = FONT.NUM
	hpMax.TextSize = 11
	hpMax.TextColor3 = COLOR.MUTED
	hpMax.TextStrokeTransparency = 0.1
	hpMax.Text = "/ --"

	-- A dark outlined track, a ghost that drains from white through gold to crimson, and the bright fill on top.
	local track = Instance.new("Frame")
	track.Name = "HpTrack"
	track.Position = UDim2.fromOffset(208, 22)
	track.Size = UDim2.fromOffset(142, 16)
	track.BackgroundColor3 = Color3.fromHex("#0A0405")
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = card
	HudKit.corner(track, UDim.new(0, 4))
	HudKit.stroke(track, Color3.fromHex("#050203"), 2, 0)

	local ghost = Instance.new("Frame")
	ghost.Name = "Drain"
	ghost.Size = UDim2.fromScale(0, 1)
	ghost.BackgroundColor3 = Color3.new(1, 1, 1)
	ghost.BorderSizePixel = 0
	ghost.ZIndex = 1
	ghost.Parent = track
	local ghostColors = Instance.new("UIGradient")
	ghostColors.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.5, COLOR.GOLD),
		ColorSequenceKeypoint.new(1, COLOR.CRIMSON),
	})
	ghostColors.Parent = ghost

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = COLOR.EMBER
	fill.BorderSizePixel = 0
	fill.ClipsDescendants = true
	fill.ZIndex = 2
	fill.Parent = track
	HudKit.gradient(fill, Color3.new(1, 1, 1), Color3.fromHex("#9A9A9A"), 90)
	for stripe = 0, 13 do
		local hazard = Instance.new("Frame")
		hazard.Name = "Hazard"
		hazard.Position = UDim2.fromOffset(stripe * 11 - 6, -8)
		hazard.Size = UDim2.fromOffset(4, 34)
		hazard.Rotation = 35
		hazard.BackgroundColor3 = Color3.new(1, 1, 1)
		hazard.BackgroundTransparency = 0.86
		hazard.BorderSizePixel = 0
		hazard.ZIndex = 3
		hazard.Parent = fill
	end
	local gloss = Instance.new("Frame")
	gloss.Name = "Gloss"
	gloss.Size = UDim2.fromScale(1, 0.4)
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.BackgroundTransparency = 0.72
	gloss.BorderSizePixel = 0
	gloss.ZIndex = 4
	gloss.Parent = fill

	local drain = HudPolishModel.newDrain(0)
	local wasAvailable = false

	local function update(ctx: HudKit.Ctx)
		local character = ctx.character
		local health = HudModel.health(
			if character then character:GetAttribute("CombatHealth") else nil,
			if character then character:GetAttribute("CombatMaxHealth") else nil
		)
		local state =
			HudModel.state(if character then character:GetAttribute("CombatState") else nil)

		styleTag.Text = if character
			then string.upper(
				Styles.displayNameOf(character:GetAttribute(Presentation.styleAttribute()))
			)
			else "--"
		local combo = HudFeed.combo(
			if character then character:GetAttribute(Presentation.styleAttribute()) else nil,
			comboStage,
			comboAt,
			ctx.serverNow
		)
		if combo.total ~= #pips then
			buildPips(combo.total)
		end
		for index, pip in pips do
			local lit = index <= combo.lit
			pip.scale.Scale = (if index == combo.total then 1.2 else 1) * (if lit then 1 else 0.85)
			pip.frame.BackgroundTransparency = if combo.lit == 0 then 1 elseif lit then 0 else 0.82
			pip.stroke.Transparency = if combo.lit == 0 then 1 elseif lit then 0 else 0.6
		end
		local active = state.known and state.label ~= "IDLE"
		stateLabel.Text = if state.known then state.icon .. " " .. state.label else "--"
		stateLabel.TextColor3 = if active then COLOR.GOLD else COLOR.MUTED
		pillStroke.Color = if active then COLOR.EMBER else COLOR.BORDER

		if not health.available then
			wasAvailable = false
			drain = HudPolishModel.newDrain(0)
			hpNow.Text = "--"
			hpNow.TextColor3 = COLOR.TEXT
			hpMax.Text = "/ --"
			fill.Size = UDim2.fromScale(0, 1)
			ghost.Size = UDim2.fromScale(0, 1)
			return
		end
		local current, maximum = string.match(health.text, "^(%d+)%s*/%s*(%d+)$")
		hpNow.Text = current or "--"
		hpNow.TextColor3 = if health.low then COLOR.CRIMSON else COLOR.TEXT
		hpMax.Text = if maximum then "/ " .. maximum else "/ --"
		if wasAvailable then
			drain = HudPolishModel.stepDrain(drain, health.fraction, ctx.dt)
		else
			wasAvailable = true
			drain = HudPolishModel.newDrain(health.fraction)
		end
		fill.Size = UDim2.fromScale(health.fraction, 1)
		fill.BackgroundColor3 = if health.low then COLOR.CRIMSON else COLOR.EMBER
		ghost.Size = UDim2.fromScale(drain.shownFraction, 1)
	end

	return { update = update }
end

return HealthHeader
