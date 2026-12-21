--!strict
--[[
	The energy meter: ENERGY, the value over the maximum, and one solid bar, on the meters' shared flat face
	(HudKit.meter). A mark stands on the bar at each ability cost of the style: solid while the energy pays for it,
	faint when not, with one red pulse as it goes out of reach. Spending leaves the spent stretch behind for a moment;
	a gain brightens the fill; while charging the label says CHARGING. Everything comes from what the server published
	(Shared/Presentation) through HudFeed.energyLook; the server decides whether a cast happens.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local EnergyConfig = require(ReplicatedStorage.Shared.Config.Energy)
local EnergyLook = require("../EnergyLook")
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudMotion = require("../HudMotion")
local HudStyle = require("../HudStyle")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local STYLE = HudKit.STYLE
local INTENSITY = HudStyle.MOTION.INTENSITY
local LIFE = HudStyle.LIFE
local WHITE = Color3.new(1, 1, 1)
-- The width of a cost mark, how far it stands out of the bar above and below, and how see-through it is while the
-- energy does not pay for it.
local MARK = 2
local MARK_OVER = 2
local TICK_FAINT = 0.65
-- How far the fill brightens toward white at the peak of a gain.
local GAIN_LIFT = 0.7
-- The spent stretch: orange, apart from the yellow fill for every style.
local SPENT = HudKit.color("#FF7A1A")

type Tick = {
	frame: Frame,
	cost: number,
	affordable: boolean?,
	-- Seconds into its out-of-reach pulse (math.huge: none), and the strength last drawn.
	pulse: number,
	drawn: number,
}

local EnergyBar = {}

function EnergyBar.build(host: HudKit.Host): HudKit.Widget
	local root, group = host.register("EnergyBar")
	local meter = HudKit.meter(group)
	meter.label.TextColor3 = STYLE.ENERGY
	meter.label.Text = "ENERGY"
	meter.value.Text = "--"
	local ghost = Instance.new("Frame")
	ghost.Name = "Spent"
	ghost.BackgroundColor3 = SPENT
	ghost.BorderSizePixel = 0
	ghost.Size = UDim2.fromScale(0, 1)
	ghost.Parent = meter.track
	meter.fill.BackgroundColor3 = STYLE.ENERGY
	meter.fill.Size = UDim2.fromScale(0, 1)
	local function layout()
		meter.layout(root.Size.X.Offset, root.Size.Y.Offset)
	end
	layout()
	root:GetPropertyChangedSignal("Size"):Connect(layout)

	-- One mark per distinct ability cost of the style; rebuilt only when the style's set of costs changes.
	local ticks: { Tick } = {}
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
	local function rebuildTicks(list: { HudFeed.EnergyTick })
		for _, tick in ticks do
			tick.frame:Destroy()
		end
		table.clear(ticks)
		for _, tick in list do
			local mark = Instance.new("Frame")
			mark.Name = "CostMark"
			mark.AnchorPoint = Vector2.new(0.5, 0.5)
			mark.Position = UDim2.fromScale(tick.fraction, 0.5)
			mark.Size = UDim2.new(0, MARK, 1, 2 * MARK_OVER)
			mark.BackgroundColor3 = STYLE.TEXT
			mark.BackgroundTransparency = TICK_FAINT
			mark.BorderSizePixel = 0
			mark.ZIndex = 3
			mark.Parent = meter.track
			table.insert(ticks, { frame = mark, cost = tick.cost, pulse = math.huge, drawn = 0 })
		end
	end

	local lastStyle: unknown = nil
	local lastCharacter: Model? = nil
	local shown = 0
	local track = EnergyLook.new()
	local accent = HudKit.accent(nil)
	local function update(ctx: HudKit.Ctx)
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
		local dt = if ctx.dt == ctx.dt then math.max(0, ctx.dt) else 0
		if styleId ~= lastStyle then
			lastStyle = styleId
			accent = HudKit.accent(HudFeed.element(styleId))
		end
		local newLife = character ~= lastCharacter
		if newLife then
			-- A new life starts fresh even when its energy is already published: no glow, ghost or eased fill from the
			-- last one, and its first affordability is a first look, not a mark going out of reach.
			lastCharacter = character
			EnergyLook.forget(track)
			for _, tick in ticks do
				tick.affordable = nil
				tick.pulse = math.huge
			end
		end
		EnergyLook.step(track, if look.known then look.value else nil, dt)
		if not sameTicks(look.ticks) then
			rebuildTicks(look.ticks)
		end
		for _, tick in ticks do
			local affordable = HudFeed.affordable(look.value, tick.cost)
			if affordable ~= tick.affordable then
				if EnergyLook.lost(tick.affordable, affordable) and INTENSITY > 0 then
					tick.pulse = 0
				end
				tick.affordable = affordable
				tick.drawn = 0
				tick.frame.BackgroundColor3 = STYLE.TEXT
				tick.frame.BackgroundTransparency = if affordable then 0 else TICK_FAINT
			end
			-- Out of reach: one solid red pulse over the faint mark, then faint.
			if tick.pulse < LIFE.POP then
				tick.pulse += dt
				local strength = if tick.affordable
					then 0
					else HudMotion.pulse(tick.pulse, LIFE.POP) * INTENSITY
				if strength ~= tick.drawn then
					tick.drawn = strength
					tick.frame.BackgroundColor3 = STYLE.TEXT:Lerp(STYLE.DANGER, strength)
					tick.frame.BackgroundTransparency = TICK_FAINT * (1 - strength)
				end
			end
		end

		-- Equal values set nothing, so a still meter costs no redraw.
		shown = if newLife then look.fraction else HudFeed.approach(shown, look.fraction, ctx.dt)
		meter.fill.Size = UDim2.fromScale(shown, 1)
		meter.label.Text = if look.charging then "CHARGING" else "ENERGY"
		-- The number counts along with the fill and is exact once it arrives.
		meter.value.Text = if look.known
			then string.format(
				'%d<font color="#D3CDDA" transparency="0.2"> /%d</font>',
				EnergyLook.count(shown, look.fraction, look.value, EnergyConfig.max),
				EnergyConfig.max
			)
			else "--"
		if INTENSITY <= 0 then
			return
		end
		local top = EnergyLook.ghost(track)
		ghost.Size = UDim2.fromScale(if top then top / EnergyConfig.max else 0, 1)
		meter.value.TextColor3 =
			STYLE.TEXT:Lerp(accent.highlight, EnergyLook.flash(track) * INTENSITY)
		meter.fill.BackgroundColor3 =
			STYLE.ENERGY:Lerp(WHITE, GAIN_LIFT * EnergyLook.glow(track) * INTENSITY)
	end
	return { update = update }
end

return EnergyBar
