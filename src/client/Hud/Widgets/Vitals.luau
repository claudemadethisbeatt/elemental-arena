--!strict
--[[
	Bottom left: who I am and how I am. The health figure and its bar are the largest thing on the screen edge; stamina
	and energy are two fine lines under it; the level sits in a diamond that burns brighter with rank. Statuses line up
	above. Everything is read from the character's published attributes each frame.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local CombatActions = require("../../CombatActions")
local Energy = require(ReplicatedStorage.Shared.Energy)
local EnergyConfig = require(ReplicatedStorage.Shared.Config.Energy)
local HudKit = require("../HudKit")
local HudModel = require("../HudModel")
local HudPolishModel = require("../HudPolishModel")
local HudThemeModel = require("../HudThemeModel")
local OwnerLook = require("../../Vfx/OwnerLook")
local Palette = require("../Palette")
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Profile = require("../../Profile")
local Ranks = require(ReplicatedStorage.Shared.Config.Ranks)
local Spring = require("../Spring")
local StaminaConfig = require(ReplicatedStorage.Shared.Config.Stamina)

export type Vitals = { step: (dt: number) -> () }

local Vitals = {}

local STATUS_SLOTS = 3
local HURT = Color3.fromHex("FFFFFF")

function Vitals.build(frame: Frame): Vitals
	-- the level diamond
	local crest = HudKit.frame(frame, "Crest", UDim2.fromOffset(6, 30), UDim2.fromOffset(46, 46))
	local gem = HudKit.frame(
		crest,
		"Gem",
		UDim2.fromScale(0.5, 0.5),
		UDim2.fromOffset(32, 32),
		Palette.INK,
		0.1
	)
	gem.AnchorPoint = Vector2.new(0.5, 0.5)
	gem.Rotation = 45
	HudKit.corner(gem, 3)
	local gemEdge = HudKit.hairline(gem, Palette.EMBER, 45)
	local level = HudKit.label(
		crest,
		"Level",
		"1",
		17,
		Palette.TEXT,
		UDim2.new(),
		UDim2.fromScale(1, 1),
		Enum.TextXAlignment.Center,
		HudKit.DISPLAY
	)

	local health = HudKit.label(
		frame,
		"Health",
		"",
		40,
		Palette.TEXT,
		UDim2.fromOffset(62, 0),
		UDim2.fromOffset(66, 44),
		Enum.TextXAlignment.Right, -- so the "/ 100" stays beside it whatever its width
		HudKit.DISPLAY
	)
	local healthScale = HudKit.scale(health)
	local most = HudKit.label(
		frame,
		"Most",
		"",
		14,
		Palette.MUTED,
		UDim2.fromOffset(134, 20),
		UDim2.fromOffset(60, 18)
	)
	local rank = HudKit.label(
		frame,
		"Rank",
		"",
		12,
		Palette.MUTED,
		UDim2.new(1, -170, 0, 22),
		UDim2.fromOffset(170, 16),
		Enum.TextXAlignment.Right
	)
	local bar = HudKit.bar(
		frame,
		"HealthBar",
		UDim2.fromOffset(62, 46),
		UDim2.new(1, -62, 0, 14),
		Palette.FLAME,
		Palette.EMBER
	)
	HudKit.hairline(bar.track, Palette.EMBER, 0)
	local stamina = HudKit.bar(
		frame,
		"StaminaBar",
		UDim2.fromOffset(62, 64),
		UDim2.new(1, -62, 0, 5),
		Palette.STAMINA,
		Palette.GOLD
	)
	stamina.trail.Visible = false
	-- where the next dash's price falls
	local price = HudKit.frame(
		stamina.track,
		"DashPrice",
		UDim2.new(),
		UDim2.new(0, 1, 1, 0),
		Palette.INK,
		0.2
	)
	price.ZIndex = 3
	local energy = HudKit.bar(
		frame,
		"EnergyBar",
		UDim2.fromOffset(62, 72),
		UDim2.new(1, -62, 0, 5),
		Palette.CRIMSON,
		Palette.EMBER
	)
	energy.trail.Visible = false
	local gather = HudKit.hairline(energy.track, Palette.TEXT)
	gather.Transparency = 1
	local xp = HudKit.bar(
		frame,
		"XpBar",
		UDim2.fromOffset(6, 80),
		UDim2.fromOffset(46, 2),
		Palette.GOLD,
		Palette.TEXT
	)
	xp.trail.Visible = false

	local statuses: { { frame: Frame, label: TextLabel } } = {}
	for i = 1, STATUS_SLOTS do
		local chip = HudKit.plate(
			frame,
			"Status" .. i,
			UDim2.fromOffset(62 + (i - 1) * 104, -24),
			UDim2.fromOffset(98, 18)
		)
		chip.Visible = false
		local text = HudKit.label(
			chip,
			"Text",
			"",
			12,
			Palette.GOLD,
			UDim2.fromOffset(6, 0),
			UDim2.new(1, -12, 1, 0),
			nil,
			HudKit.STRONG
		)
		statuses[i] = { frame = chip, label = text }
	end

	local drain = HudPolishModel.newDrain(1)
	local punch = Spring.new(1)
	local shown = -1
	local lastLevel = 0
	local lastClass: string? = nil

	local function number(character: Model, name: string): number?
		local value = character:GetAttribute(name)
		return if type(value) == "number" then value else nil
	end

	local function step(dt: number)
		local player = Players.LocalPlayer
		local character = player.Character
		local serverNow = workspace:GetServerTimeNow()

		local view = HudModel.health(
			character and character:GetAttribute("CombatHealth"),
			character and character:GetAttribute("CombatMaxHealth")
		)
		if view.available and character then
			local now = number(character, "CombatHealth") or 0
			if shown >= 0 and now < shown - 0.01 then
				Spring.kick(punch, 3.5) -- a hit jolts the figure
				health.TextColor3 = HURT
			end
			shown = now
			drain = HudPolishModel.stepDrain(drain, view.fraction, dt)
			health.Text = tostring(math.max(0, math.ceil(now - 1e-6)))
			most.Text = "/ " .. tostring(math.ceil(number(character, "CombatMaxHealth") or 100))
			bar.set(view.fraction)
			bar.setTrail(drain.shownFraction)
			local calm = if view.low then Palette.CRIMSON else Palette.TEXT
			health.TextColor3 = health.TextColor3:Lerp(calm, math.min(1, dt * 7))
		else
			shown = -1
			drain = HudPolishModel.newDrain(1)
			health.Text, most.Text = "--", ""
			bar.set(0)
			bar.setTrail(0)
		end
		healthScale.Scale = Spring.step(punch, 1, 22, 0.55, dt)

		local left = CombatActions.stamina(character) / StaminaConfig.max
		stamina.set(left)
		price.Position =
			UDim2.fromScale(math.min(1, CombatActions.dashCost() / StaminaConfig.max), 0)
		stamina.fill.BackgroundTransparency = if left * StaminaConfig.max
				< CombatActions.dashCost()
			then 0.45
			else 0

		local accent = Palette.accent(player:GetAttribute("ClassId"))
		energy.tint.Color = ColorSequence.new(accent.deep, accent.glow)
		local value = character and number(character, Presentation.energyAttribute())
		if character and value then
			local at = number(character, Presentation.energyAtAttribute()) or serverNow
			local gainAt = number(character, Presentation.chargeGainAtAttribute())
			energy.set(
				Energy.predict(EnergyConfig, value, at, gainAt, serverNow) / EnergyConfig.max
			)
			-- while charging the bar breathes, so it is seen to be filling
			gather.Transparency = if gainAt then 0.35 + 0.3 * math.sin(os.clock() * 9) else 1
		else
			energy.set(0)
		end

		local now = PlayerLevel.get(player)
		local classId = OwnerLook.classOf(player)
		if now ~= lastLevel or classId ~= lastClass then
			lastLevel, lastClass = now, classId
			level.Text = tostring(now)
			level.TextSize = if now >= 100 then 14 else 17
			-- the ranks are written for fire: any other class goes by its own name
			local class = if classId then Classes[classId] else nil
			rank.Text = if class and class.element ~= "Fire"
				then class.name
				else Ranks.forLevel(now).title
			local look = HudThemeModel.emblem(now)
			gemEdge.Color = Color3.fromHex(look.glowHex)
			gemEdge.Transparency = 0.45 - 0.4 * look.intensity
		end
		local profile = Profile.get()
		xp.set(
			if profile and profile.needed > 0
				then profile.into / profile.needed
				elseif profile then 1
				else 0
		)

		-- the statuses with longest to run
		local active: { { name: string, left: number } } = {}
		if character then
			for name, endsAt in character:GetAttributes() do
				local kind = string.match(name, "^CombatStatus(%a+)Until$")
				if kind and type(endsAt) == "number" and endsAt > serverNow then
					table.insert(active, { name = kind, left = endsAt - serverNow })
				end
			end
		end
		table.sort(active, function(a, b)
			return a.left > b.left
		end)
		for i, chip in statuses do
			local status = active[i]
			chip.frame.Visible = status ~= nil
			if status then
				chip.label.Text = string.format("%s  %.1f", status.name, status.left)
			end
		end
	end

	return { step = step }
end

return Vitals
