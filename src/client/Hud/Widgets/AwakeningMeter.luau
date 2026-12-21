--!strict
--[[
	The Awakening meter, on the meters' shared face (HudKit.meter): AWAKENING and the percent while charging; full,
	AWAKENING READY with the key to press (not on a touch screen), one plain banner over the dock and a slow breath of
	the bar; Awakened, the transformation's name with the seconds left as the bar drains. Small flames burn behind the
	text, up from the bar's lit share, more and taller as the meter builds. Everything comes from the two attributes
	the server publishes (Shared/Presentation) through HudFeed.awakeningLook: ready only at a full meter, the time left
	on the server's clock, nothing at all for a style with nothing to awaken. This widget alone shows the percent and
	the Awakened seconds. The flames' look by element is data in Hud/AwakeningLook; all motion is cosmetic and runs on
	the frame time, never compared with a published value.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local AwakeningConfig = require(ReplicatedStorage.Shared.Config.Awakening)
local AwakeningLook = require("../AwakeningLook")
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudMotion = require("../HudMotion")
local HudStyle = require("../HudStyle")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local STYLE = HudKit.STYLE
local FACE = HudKit.FACE
local MOTION = HudStyle.MOTION
local CAST_NAME = string.upper(AwakeningConfig.cast.displayName)
local KEY_TEXT = "PRESS " .. (HudFeed.bindingLabel("Awaken") or "--")
-- The ready banner: its text size, its box, how far it sweeps in from the left, and the gap to the widget below
-- (high enough to clear the health display where a narrow window raises it over the dock).
local BANNER_SIZE = 34
local BANNER_BOX = Vector2.new(560, 44)
local BANNER_SWEEP = 160
local BANNER_GAP = 112
-- How far the bar fades at the bottom of a ready breath, before MOTION.INTENSITY.
local BREATH_DEPTH = 0.35
-- The largest flame and an ember, and how high a flame climbs above the bar, in pixels; under TIP_FROM pixels a
-- flame is a bare ember, without the tip that makes it a tongue.
local MOTE_SIZE = 16
local EMBER_SIZE = 4
local FLAME_ROOM = 16
local TIP_FROM = 7
-- How solid a flame is at most (the text stands in front of it), how far its root is tucked under the bar's top
-- edge, and the least of the bar the flames spread over.
local FLAME_ALPHA = 0.8
local ROOT_TUCK = 2
local LEAST_REACH = 0.12

-- One flame of the pool: a teardrop (a round body under a turned square tip) or, for an ember, the body alone.
type Mote = { box: Frame, body: Frame, tip: Frame }

local AwakeningMeter = {}

function AwakeningMeter.build(host: HudKit.Host): HudKit.Widget
	-- How far into the ready banner we are (nil: not showing), and the banner itself (built below).
	local bannerAge: number? = nil
	local banner: TextLabel? = nil
	local function endBanner()
		bannerAge = nil
		if banner then
			banner.Visible = false
		end
	end
	local root, group = host.register("AwakeningMeter", endBanner)

	local meter = HudKit.meter(group)
	local valueScale = Instance.new("UIScale")
	valueScale.Parent = meter.value
	meter.fill.Size = UDim2.fromScale(0, 1)

	-- The banner sits above the widget, outside its CanvasGroup (which would clip it), and follows the widget's
	-- opacity by hand. A label takes no input.
	local bannerLabel = HudKit.outline(
		HudKit.text(root, FACE.DISPLAY, BANNER_SIZE, STYLE.TEXT, Enum.TextXAlignment.Center)
	)
	bannerLabel.Name = "ReadyBanner"
	bannerLabel.AnchorPoint = Vector2.new(0.5, 1)
	bannerLabel.Size = UDim2.fromOffset(BANNER_BOX.X, BANNER_BOX.Y)
	bannerLabel.Text = "AWAKENING READY"
	bannerLabel.ZIndex = 3
	bannerLabel.Visible = false
	banner = bannerLabel

	-- The flames live on the widget's own frame, outside its CanvasGroup: they move every frame while they burn, and
	-- inside the group each of those frames would re-render the whole meter.
	local overlay = Instance.new("Frame")
	overlay.Name = "Flames"
	overlay.BackgroundTransparency = 1
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.ZIndex = 0
	overlay.Visible = false
	overlay.Parent = root
	local motes: { Mote } = {}
	-- The flame records, filled in place every frame (no new tables while the meter burns).
	local flameData: { HudMotion.Flame } = {}
	for index = 1, AwakeningLook.POOL do
		local box = Instance.new("Frame")
		box.Name = "Mote" .. index
		box.BackgroundTransparency = 1
		box.AnchorPoint = Vector2.new(0.5, 1)
		box.Visible = false
		box.Parent = overlay
		local body = Instance.new("Frame")
		body.Name = "Body"
		body.AnchorPoint = Vector2.new(0.5, 1)
		body.Position = UDim2.fromScale(0.5, 1)
		body.Size = UDim2.fromScale(0.7, 0.7)
		body.BorderSizePixel = 0
		body.Parent = box
		HudKit.corner(body, UDim.new(0.5, 0))
		local tip = HudKit.diamond(box, 0, STYLE.TEXT, "Tip")
		tip.Size = UDim2.fromScale(0.49, 0.49)
		tip.Position = UDim2.fromScale(0.5, 0.4)
		table.insert(motes, { box = box, body = body, tip = tip })
	end

	local function layout()
		meter.layout(root.Size.X.Offset, root.Size.Y.Offset)
		-- A rebuilt box starts clean: no half-run banner.
		endBanner()
	end
	layout()
	root:GetPropertyChangedSignal("Size"):Connect(layout)

	local lastStyle: unknown = nil
	local lastCharacter: Model? = nil
	local accent = HudKit.accent(nil)
	local theme = AwakeningLook.theme(nil)
	local shown = 0
	local breath = 0
	-- The state seen last frame (nil while nothing is drawn), and how long ago each one-time motion started.
	local previous: AwakeningLook.State? = nil
	local popAge: number? = nil
	local dieAge: number? = nil
	-- The flames' own clock: it runs faster in the last stretch without a jump.
	local flameClock = 0

	local function drawFlames(
		intensity: number,
		reach: number,
		state: AwakeningLook.State,
		urgent: boolean,
		dt: number
	)
		if MOTION.INTENSITY <= 0 or intensity <= 0 or reach <= 0 then
			overlay.Visible = false
			return
		end
		overlay.Visible = true
		flameClock += dt * AwakeningLook.speed(state, urgent, intensity)
		-- Deep embers warm toward the accent; the last stretch of an Awakening is deep again.
		local temperature = AwakeningLook.temperature(intensity)
		local hot = if theme.core then HudKit.color(theme.core) else accent.highlight
		local color = if urgent then accent.deep else accent.deep:Lerp(accent.base, temperature)
		local ember = if urgent then accent.base else accent.base:Lerp(hot, temperature)
		-- The layout's opacity setting fades the widget's group; the overlay is outside it, so it follows by hand.
		local opacity = FLAME_ALPHA * (1 - group.GroupTransparency) * MOTION.INTENSITY
		local rootY = meter.track.Position.Y.Offset + ROOT_TUCK
		local width = root.Size.X.Offset
		local lick = AwakeningLook.lick(intensity)
		local largest = MOTE_SIZE * AwakeningLook.girth(intensity)
		local count = #motes
		local lit = math.max(LEAST_REACH, reach)
		for index, flame in HudMotion.flames(flameClock, count, lit, intensity, flameData) do
			local mote = motes[index]
			if flame.alpha <= 0 then
				mote.box.Visible = false
				continue
			end
			local spark = AwakeningLook.isEmber(theme, index, count)
			local side =
				math.floor(math.max(2, if spark then EMBER_SIZE else largest * flame.size) + 0.5)
			local climb = if spark then 1 else theme.rise / theme.emberRise
			local up = math.floor(flame.rise * lick * climb * FLAME_ROOM + 0.5)
			local x = math.floor(side / 2 + flame.x * math.max(0, width - side) + 0.5)
			local alpha = math.clamp(flame.alpha * opacity, 0, 1)
			local tongue = theme.shape == "flame" and not spark and side >= TIP_FROM
			mote.box.Visible = true
			mote.box.Position = UDim2.fromOffset(x, rootY - up)
			mote.box.Size = UDim2.fromOffset(side, side)
			mote.tip.Visible = tongue
			mote.body.BackgroundColor3 = if spark then ember else color
			mote.tip.BackgroundColor3 = color
			mote.body.BackgroundTransparency = 1 - alpha
			mote.tip.BackgroundTransparency = 1 - alpha
		end
	end

	-- The banner over the dock, centered on the screen's center line wherever the widget sits.
	local function drawBanner(dt: number)
		local age = bannerAge
		if not age then
			return
		end
		age += dt
		local sweepLeft, alpha = AwakeningLook.banner(age)
		if not sweepLeft or host.isEditing() then
			endBanner()
			return
		end
		bannerAge = age
		local screenWidth, screenHeight = HudKit.viewport()
		local uiScale = root:FindFirstChildOfClass("UIScale")
		local scale = math.max(0.01, if uiScale then uiScale.Scale else 1)
		local center = root.AnchorPoint.X * root.Size.X.Offset
			+ (0.5 - root.Position.X.Scale) * screenWidth / scale
		local x = math.floor(center - sweepLeft * BANNER_SWEEP * MOTION.INTENSITY + 0.5)
		local transparency = 1 - alpha * (1 - group.GroupTransparency)
		-- Above the meter, or under it when the player put the meter too near the top.
		local top = root.Position.Y.Scale * screenHeight
			- root.AnchorPoint.Y * root.Size.Y.Offset * scale
		local height = bannerLabel.Size.Y.Offset
		local y = if top >= (height + BANNER_GAP) * scale
			then -BANNER_GAP
			else root.Size.Y.Offset + BANNER_GAP + height
		bannerLabel.Position = UDim2.fromOffset(x, y)
		bannerLabel.TextTransparency = transparency
		bannerLabel.TextStrokeTransparency = math.max(transparency, HudStyle.TEXT_STROKE)
		bannerLabel.Visible = true
	end

	-- A one-time motion cut short (hidden, a new life, another style) must not stay frozen half way.
	local function settle()
		previous, popAge, dieAge = nil, nil, nil
		valueScale.Scale = 1
		shown = 0
		endBanner()
	end

	local function update(ctx: HudKit.Ctx)
		local character = ctx.character
		local styleId = if character
			then character:GetAttribute(Presentation.styleAttribute())
			else nil
		local published = if character
			then character:GetAttribute(Presentation.awakeningMeterAttribute())
			else nil
		local look = HudFeed.awakeningLook(
			styleId,
			published,
			if character
				then character:GetAttribute(Presentation.awakeningUntilAttribute())
				else nil,
			ctx.serverNow
		)
		group.Visible = look.visible
		if not look.visible then
			settle()
			overlay.Visible = false
			return
		end
		if styleId ~= lastStyle or character ~= lastCharacter then
			lastStyle, lastCharacter = styleId, character
			-- Another style's or a new life's full meter did not just fill.
			settle()
			local element = HudFeed.element(styleId)
			accent = HudKit.accent(element)
			theme = AwakeningLook.theme(element)
		end
		local dt = math.max(0, ctx.dt)
		local state: AwakeningLook.State = look.state
		if state ~= previous then
			local events = AwakeningLook.events(previous, state)
			-- Until the server publishes a meter nothing has been seen, so a full one arriving after a respawn is not
			-- a meter that just filled.
			previous = if type(published) == "number" or state == "active" then state else nil
			if state ~= "ready" then
				endBanner()
			end
			-- One-time motion is decoration: none at all when motion is turned off.
			if MOTION.INTENSITY > 0 then
				-- A readiness sound would play here, once, if an authorized sound asset is ever added.
				if events.sweep and not host.isEditing() then
					bannerAge = 0
				end
				if events.pop then
					popAge = 0
				end
				if events.dieDown then
					dieAge = 0
				end
			end
		end
		local active = state == "active"
		local ready = state == "ready"
		local urgent = active and look.urgent
		shown = HudFeed.approach(shown, look.fill, ctx.dt)
		meter.fill.Size = UDim2.fromScale(shown, 1)
		meter.fill.BackgroundColor3 = if urgent
			then accent.deep
			elseif ready then accent.highlight
			else accent.base

		-- One slow breath per READY_PERIOD while ready; still otherwise.
		breath = if ready then (breath + dt / MOTION.READY_PERIOD) % 1 else 0
		meter.fill.BackgroundTransparency = BREATH_DEPTH
			* MOTION.INTENSITY
			* (0.5 - 0.5 * math.cos(2 * math.pi * breath))

		-- Each state differs in its words, not only its color.
		local stage = AwakeningLook.stage(state, look.fill, look.urgent)
		local lit = stage == "near" or ready
		meter.label.TextColor3 = if lit or active then accent.highlight else STYLE.TEXT
		meter.value.TextColor3 = if stage == "near" then accent.highlight else STYLE.TEXT
		if ready then
			meter.label.Text = look.statusText
			meter.value.Text = if UserInputService.KeyboardEnabled then KEY_TEXT else ""
		elseif active then
			meter.label.Text = CAST_NAME
			meter.value.Text = look.valueText
		else
			meter.label.Text = "AWAKENING"
			meter.value.Text =
				AwakeningLook.percent(if type(published) == "number" then look.fill else nil)
		end

		local popAt = popAge
		if popAt then
			popAt += dt
			popAge = if popAt < HudStyle.LIFE.POP then popAt else nil
			valueScale.Scale = 1 + (AwakeningLook.pop(popAt) - 1) * MOTION.INTENSITY
		end

		-- Flames over the lit share: by the meter while charging, a full fire ready and Awakened, then dying down.
		local intensity = AwakeningLook.intensity(state, look.fill)
		local reach = shown
		local dieAt = dieAge
		if dieAt then
			dieAt += dt
			local glow, glowReach = AwakeningLook.afterglow(dieAt)
			dieAge = if glow > 0 then dieAt else nil
			intensity = math.max(intensity, glow)
			reach = math.max(reach, glowReach)
		end
		drawFlames(intensity, reach, state, urgent, dt)
		drawBanner(dt)
	end
	return { update = update }
end

return AwakeningMeter
