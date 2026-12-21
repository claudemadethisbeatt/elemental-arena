--!strict
--[[
	The Elemental Energy bar: a label line (ENERGY and the value) over one slanted bar that eases toward the energy,
	with a thin mark at each ability cost of the fighter's style (off-white once the energy pays for it, muted before),
	so a player sees what each ability needs. While the fighter charges, the fill takes the style accent's highlight
	and a thin bright edge leads it; nothing flashes. The value is the published one plus the regeneration the server
	does not publish (HudFeed.energyLook); nothing published yet is an empty bar and "--".
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudStyle = require("../HudStyle")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local STYLE = HudKit.STYLE
local FACE = HudKit.FACE
local PAD = HudStyle.SPACE.XS
local LABEL_H = 10
-- The width of a cost mark and of the charging edge.
local MARK = HudStyle.SHAPE.RULE

type Tick = { layer: HudKit.SlantLayer, cost: number, affordable: boolean? }

local EnergyBar = {}

function EnergyBar.build(host: HudKit.Host): HudKit.Widget
	local root, group = host.register("EnergyBar")
	local plate = HudKit.plate(group, "EnergyPlate")
	plate.Size = UDim2.fromScale(1, 1)
	local name = HudKit.text(plate, FACE.LABEL, HudStyle.TEXT.LABEL, STYLE.MUTED)
	name.Name = "Label"
	name.Position = UDim2.fromOffset(PAD, 1)
	name.Text = "ENERGY"
	local value =
		HudKit.text(plate, FACE.DISPLAY, HudStyle.TEXT.BODY, STYLE.TEXT, Enum.TextXAlignment.Right)
	value.Name = "Value"
	value.Position = UDim2.fromOffset(PAD, 1)
	value.Text = "--"

	local bar: HudKit.SlantBar? = nil
	local fill: HudKit.SlantLayer? = nil
	local edge: HudKit.SlantLayer? = nil
	-- One mark per distinct ability cost of the style; rebuilt only when the style's set of costs changes.
	local ticks: { Tick } = {}
	-- What is drawn, so a frame where nothing moved changes nothing inside a CanvasGroup.
	local drawnFill = -1
	local drawnEdge = -1
	local fillColor: Color3? = nil

	-- The box comes from the layout and a preset can change it: rebuild the bar to the new size.
	local function layout()
		local width, height = root.Size.X.Offset, root.Size.Y.Offset
		local inner = math.max(1, width - 2 * PAD)
		name.Size = UDim2.fromOffset(inner, LABEL_H)
		value.Size = UDim2.fromOffset(inner, LABEL_H)
		if bar then
			bar.group:Destroy()
		end
		-- 1 px above the label line, 1 between it and the bar, 2 below.
		local made = HudKit.slantBar(plate, inner, math.max(1, height - LABEL_H - 4), "EnergyTrack")
		made.group.Position = UDim2.fromOffset(PAD, LABEL_H + 2)
		made.layer("Track", STYLE.SURFACE)
		local newFill = made.layer("Fill", STYLE.ENERGY)
		newFill.setPixels(0, 0)
		local newEdge = made.layer("Edge", STYLE.TEXT)
		newEdge.setPixels(0, 0)
		bar, fill, edge = made, newFill, newEdge
		-- The marks went with the old bar: the next update makes them again.
		table.clear(ticks)
		drawnFill, drawnEdge, fillColor = -1, -1, nil
	end
	layout()
	root:GetPropertyChangedSignal("Size"):Connect(layout)

	local function sameTicks(list: { HudFeed.EnergyTick }): boolean
		if #list ~= #ticks then
			return false
		end
		for index, tick in list do
			if ticks[index].cost ~= tick.cost then
				return false
			end
		end
		return true
	end
	local function rebuildTicks(on: HudKit.SlantBar, list: { HudFeed.EnergyTick })
		for _, tick in ticks do
			tick.layer.frame:Destroy()
		end
		table.clear(ticks)
		for _, tick in list do
			local mark = on.layer("CostMark", STYLE.MUTED)
			mark.setPixels(tick.fraction * on.span - MARK / 2, MARK)
			table.insert(ticks, { layer = mark, cost = tick.cost })
		end
	end

	local lastStyle: unknown = nil
	local accent = HudKit.accent(nil)
	local shown = 0
	local function update(ctx: HudKit.Ctx)
		local made, fillLayer, edgeLayer = bar, fill, edge
		if not (made and fillLayer and edgeLayer) then
			return
		end
		local character = ctx.character
		local styleId = if character
			then character:GetAttribute(Presentation.styleAttribute())
			else nil
		local look = HudFeed.energyLook(
			styleId,
			if character then character:GetAttribute(Presentation.energyAttribute()) else nil,
			if character then character:GetAttribute(Presentation.energyAtAttribute()) else nil,
			if character then character:GetAttribute(Presentation.chargeGainAtAttribute()) else nil,
			ctx.serverNow
		)
		if styleId ~= lastStyle then
			lastStyle = styleId
			accent = HudKit.accent(HudFeed.element(styleId))
			fillColor = nil
		end
		if not sameTicks(look.ticks) then
			rebuildTicks(made, look.ticks)
		end
		for _, tick in ticks do
			local affordable = HudFeed.affordable(look.value, tick.cost)
			if affordable ~= tick.affordable then
				tick.affordable = affordable
				tick.layer.frame.BackgroundColor3 = if affordable then STYLE.TEXT else STYLE.MUTED
			end
		end
		shown = HudFeed.approach(shown, look.fraction, ctx.dt)
		local reach = shown * made.span
		if reach ~= drawnFill then
			drawnFill = reach
			fillLayer.setPixels(0, reach)
		end
		local color = if look.charging then accent.highlight else STYLE.ENERGY
		if color ~= fillColor then
			fillColor = color
			fillLayer.frame.BackgroundColor3 = color
		end
		-- The edge rides the end of the fill while charging; a stretch of 0 hides it.
		local lead = if look.charging then reach else 0
		if lead ~= drawnEdge then
			drawnEdge = lead
			edgeLayer.setPixels(math.max(0, lead - MARK), math.min(MARK, lead))
		end
		if value.Text ~= look.text then
			value.Text = look.text
		end
	end
	return { update = update }
end

return EnergyBar
