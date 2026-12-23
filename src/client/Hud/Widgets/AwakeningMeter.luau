--!strict
--[[
	Bottom middle: the Awakening. While it builds it is a thin line with nothing to read; full, it says so once and
	breathes; Awakened, it turns gold and runs down with the seconds. The combo's four marks sit above it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AwakeningConfig = require(ReplicatedStorage.Shared.Config.Awakening)
local CombatActions = require("../../CombatActions")
local HudKit = require("../HudKit")
local HudThemeModel = require("../HudThemeModel")
local LocalFighter = require("../../LocalFighter")
local Palette = require("../Palette")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local SettingsStore = require("../../Settings/SettingsStore")
local Spring = require("../Spring")

export type Meter = { step: (dt: number) -> (), setKey: (string) -> () }

local AwakeningMeter = {}

function AwakeningMeter.build(frame: Frame): Meter
	local title = HudKit.label(
		frame,
		"Title",
		"",
		13,
		Palette.GOLD,
		UDim2.fromOffset(0, 0),
		UDim2.new(1, 0, 0, 18),
		Enum.TextXAlignment.Center,
		HudKit.STRONG
	)
	local bar = HudKit.bar(
		frame,
		"Meter",
		UDim2.fromOffset(0, 21),
		UDim2.new(1, 0, 0, 6),
		Palette.CRIMSON,
		Palette.EMBER
	)
	bar.trail.Visible = false
	local edge = HudKit.hairline(bar.track, Palette.EMBER, 0)
	local pips: { { frame: Frame, scale: UIScale, spring: Spring.Spring } } = {}
	for i = 1, 4 do
		local pip = HudKit.frame(
			frame,
			"Pip" .. i,
			UDim2.new(0.5, (i - 2.5) * 18, 0, -12),
			UDim2.fromOffset(if i == 4 then 9 else 7, if i == 4 then 9 else 7),
			Palette.EMBER,
			1
		)
		pip.AnchorPoint = Vector2.new(0.5, 0.5)
		pip.Rotation = 45
		pips[i] = { frame = pip, scale = HudKit.scale(pip), spring = Spring.new(1) }
	end

	-- a strike pressed in the middle of a swing waits for its end: the mark it will light blinks
	CombatActions.onQueued(function(action, what)
		if action == "LightAttack" and what == "held" and SettingsStore.get("inputQueue") then
			local stage = CombatActions.combo()
			Spring.kick(pips[stage].spring, 6)
		end
	end)

	local key = "G"
	local shown = Spring.new(0)
	local lit = 0

	local function step(dt: number)
		local character = Players.LocalPlayer.Character
		local now = os.clock()
		local awakened = LocalFighter.awakened()
		local meter = character and character:GetAttribute(Presentation.awakeningMeterAttribute())
		local share = if type(meter) == "number"
			then math.clamp(meter / AwakeningConfig.meterMax, 0, 1)
			else 0
		if awakened.active then
			local view = HudThemeModel.awakenedView(awakened.remaining, awakened.total, now)
			title.Text = string.format("AWAKENED  %d", math.ceil(awakened.remaining))
			title.TextTransparency = 0
			title.TextColor3 = if view.urgent then Palette.TEXT else Palette.GOLD
			bar.set(view.fraction)
			shown.value, shown.velocity = view.fraction, 0
			bar.tint.Color = ColorSequence.new(
				if view.urgent then Palette.CRIMSON else Palette.EMBER,
				Palette.GOLD
			)
			edge.Color = Palette.GOLD
		else
			bar.set(Spring.step(shown, share, 14, 0.85, dt))
			bar.tint.Color = ColorSequence.new(Palette.CRIMSON, Palette.EMBER)
			local full = share >= 1
			title.Text = if full then "AWAKENING READY  " .. key else ""
			title.TextColor3 = Palette.GOLD
			title.TextTransparency = if full
				then 0.1 + 0.25 * (0.5 + 0.5 * math.sin(now * 4))
				else 1
			edge.Color = if full then Palette.GOLD else Palette.EMBER
		end

		local stage, swungAt = CombatActions.combo()
		local combo = HudThemeModel.comboView(stage, now - swungAt, CombatActions.comboWindow())
		for i, pip in pips do
			local on = combo.alpha > 0 and i <= combo.lit
			if on and i > lit then
				Spring.kick(pip.spring, 9)
			end
			pip.scale.Scale = Spring.step(pip.spring, 1, 26, 0.5, dt)
			pip.frame.BackgroundTransparency = if on
				then 1 - combo.alpha
				else 1 - 0.18 * math.clamp(combo.alpha, 0, 1)
			pip.frame.BackgroundColor3 = if i == 4 then Palette.GOLD else Palette.EMBER
		end
		lit = if combo.alpha > 0 then combo.lit else 0
	end

	return {
		step = step,
		setKey = function(name)
			key = name
		end,
	}
end

return AwakeningMeter
