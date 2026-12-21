--!strict
--[[
	The Awakening meter: a label line (the state word on the left, the meter or the time left on the right) over a
	slanted gauge with one cell per step the server publishes the meter in. Everything comes from the two attributes
	the server publishes (Shared/Presentation) through HudFeed.awakeningLook: ready only at a full meter, the time
	left on the server's clock, nothing at all for a style with nothing to awaken (the frame stays registered so the
	layout stays valid, its content is hidden).
	Charging, the lit cells are off-white. Ready, every cell takes the accent's highlight and the gauge breathes
	slowly. Awakened, the cells drain with the time left in the highlight (the deep accent in the last stretch), and
	the state word becomes a slab with the transformation's name when it fits. The breath is cosmetic and runs on the
	frame time; it is never compared with a published value.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local AwakeningConfig = require(ReplicatedStorage.Shared.Config.Awakening)
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudShapes = require("../HudShapes")
local HudStyle = require("../HudStyle")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local STYLE = HudKit.STYLE
local FACE = HudKit.FACE
local CELLS = math.max(1, math.floor(AwakeningConfig.meterMax / AwakeningConfig.publicStep))
local CAST_NAME = string.upper(AwakeningConfig.cast.displayName)
local PAD = HudStyle.SPACE.XS
local LABEL_H = 10
-- How far the gauge fades at the bottom of a ready breath, before MOTION.INTENSITY.
local BREATH_DEPTH = 0.35

-- shortcut: measured with the Enum font nearest FACE.DISPLAY (same family and weight, upright) because the exact
-- measure, GetTextBoundsAsync, yields; switch to it if a name is ever clipped.
local function textWidth(text: string, size: number): number
	return TextService:GetTextSize(text, size, Enum.Font.GothamBlack, Vector2.new(1000, 100)).X
end

type Cell = { layer: HudKit.SlantLayer, left: number, span: number, drawn: number }

local AwakeningMeter = {}

function AwakeningMeter.build(host: HudKit.Host): HudKit.Widget
	local root, group = host.register("AwakeningMeter")
	local plate = HudKit.plate(group, "AwakeningPlate")
	plate.Size = UDim2.fromScale(1, 1)
	local stateText = HudKit.text(plate, FACE.LABEL, HudStyle.TEXT.LABEL, STYLE.MUTED)
	stateText.Name = "State"
	stateText.Position = UDim2.fromOffset(PAD, 1)
	local value =
		HudKit.text(plate, FACE.DISPLAY, HudStyle.TEXT.BODY, STYLE.TEXT, Enum.TextXAlignment.Right)
	value.Name = "Value"
	value.Position = UDim2.fromOffset(PAD, 1)
	-- The transformation's name on an accent slab, in place of the state word while Awakened.
	local slabWidth = textWidth(CAST_NAME, HudStyle.TEXT.LABEL)
		+ 2 * PAD
		+ LABEL_H * HudStyle.SHAPE.SLANT_RATIO
	local slab = HudKit.slantBar(plate, slabWidth, LABEL_H, "NameSlab")
	slab.group.Position = UDim2.fromOffset(PAD, 1)
	slab.group.Visible = false
	local slabFill = slab.layer("Fill", STYLE.TEXT)
	local slabText = HudKit.text(
		slab.group,
		FACE.DISPLAY,
		HudStyle.TEXT.LABEL,
		STYLE.INK,
		Enum.TextXAlignment.Center
	)
	slabText.Size = UDim2.fromScale(1, 1)
	slabText.ZIndex = 2
	slabText.Text = CAST_NAME
	local widestValue =
		textWidth(string.format("%.1fs", AwakeningConfig.durationSeconds), HudStyle.TEXT.BODY)

	local gauge: HudKit.SlantBar? = nil
	local cells: { Cell } = {}
	local slabFits = false
	-- What is drawn, so a frame where nothing moved changes nothing inside a CanvasGroup.
	local litColor: Color3? = nil
	local breathDrawn = 0

	-- The box comes from the layout and a preset can change it: rebuild the gauge to the new size.
	local function layout()
		local width, height = root.Size.X.Offset, root.Size.Y.Offset
		local inner = math.max(1, width - 2 * PAD)
		stateText.Size = UDim2.fromOffset(inner, LABEL_H)
		value.Size = UDim2.fromOffset(inner, LABEL_H)
		slabFits = slabWidth + HudStyle.SPACE.S + widestValue <= inner
		if gauge then
			gauge.group:Destroy()
		end
		-- 1 px above the label line, 1 between it and the gauge, 2 below.
		local bar = HudKit.slantBar(plate, inner, math.max(1, height - LABEL_H - 4), "Gauge")
		bar.group.Position = UDim2.fromOffset(PAD, LABEL_H + 2)
		table.clear(cells)
		for index, cell in HudShapes.cells(bar.span, CELLS, HudStyle.SHAPE.CELL_GAP) do
			bar.layer("Cell" .. index, STYLE.SURFACE).setPixels(cell.left, cell.span)
			local lit = bar.layer("Lit" .. index, STYLE.TEXT)
			lit.setPixels(cell.left, 0)
			table.insert(cells, { layer = lit, left = cell.left, span = cell.span, drawn = 0 })
		end
		gauge = bar
		litColor = nil
		breathDrawn = 0
	end
	layout()
	root:GetPropertyChangedSignal("Size"):Connect(layout)

	local lastStyle: unknown = nil
	local accent = HudKit.accent(nil)
	local shown = 0
	local breath = 0
	local function update(ctx: HudKit.Ctx)
		local character = ctx.character
		local styleId = if character
			then character:GetAttribute(Presentation.styleAttribute())
			else nil
		local look = HudFeed.awakeningLook(
			styleId,
			if character
				then character:GetAttribute(Presentation.awakeningMeterAttribute())
				else nil,
			if character
				then character:GetAttribute(Presentation.awakeningUntilAttribute())
				else nil,
			ctx.serverNow
		)
		group.Visible = look.visible
		local bar = gauge
		if not look.visible or not bar then
			shown = 0
			return
		end
		if styleId ~= lastStyle then
			lastStyle = styleId
			accent = HudKit.accent(HudFeed.element(styleId))
			litColor = nil
		end
		local active = look.state == "active"
		local ready = look.state == "ready"
		local tone = if active and look.urgent
			then accent.deep
			elseif active or ready then accent.highlight
			else STYLE.TEXT
		shown = HudFeed.approach(shown, look.fill, ctx.dt)
		if tone ~= litColor then
			litColor = tone
			for _, cell in cells do
				cell.layer.frame.BackgroundColor3 = tone
			end
		end
		for index, cell in cells do
			local share = math.clamp(shown * CELLS - (index - 1), 0, 1)
			if share ~= cell.drawn then
				cell.drawn = share
				cell.layer.setPixels(cell.left, cell.span * share)
			end
		end
		-- One slow breath per READY_PERIOD while ready; still otherwise.
		breath = if ready
			then (breath + math.max(0, ctx.dt) / HudStyle.MOTION.READY_PERIOD) % 1
			else 0
		local fade = BREATH_DEPTH
			* HudStyle.MOTION.INTENSITY
			* (0.5 - 0.5 * math.cos(2 * math.pi * breath))
		if fade ~= breathDrawn then
			breathDrawn = fade
			bar.group.GroupTransparency = fade
		end
		local showSlab = active and slabFits
		if slab.group.Visible ~= showSlab then
			slab.group.Visible = showSlab
			stateText.Visible = not showSlab
		end
		if showSlab then
			local slabColor = if look.urgent then accent.deep else accent.base
			if slabFill.frame.BackgroundColor3 ~= slabColor then
				slabFill.frame.BackgroundColor3 = slabColor
			end
		end
		local wordColor = if active or ready then tone else STYLE.MUTED
		if stateText.Text ~= look.statusText then
			stateText.Text = look.statusText
		end
		if stateText.TextColor3 ~= wordColor then
			stateText.TextColor3 = wordColor
		end
		if value.Text ~= look.valueText then
			value.Text = look.valueText
		end
	end
	return { update = update }
end

return AwakeningMeter
