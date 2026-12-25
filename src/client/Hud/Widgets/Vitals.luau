--!strict
--[[
	Bottom left: who I am and how I am. The health figure and its bar are the largest thing on the screen edge; stamina
	and energy are two fine lines under it. The level and the way to the next one stand on a small white sheet of their own
	(Palette.PAPER), so that they read over a bright field and a dark cave alike; its edge burns brighter with rank. What was
	just earned is said on the sheet too. Statuses line up above. Everything is read from the character's published
	attributes each frame, and the way to the next level from the profile.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatActions = require("../../CombatActions")
local EnergyConfig = require(ReplicatedStorage.Shared.Config.Energy)
local Gathering = require("../../Gathering")
local HudKit = require("../HudKit")
local HudModel = require("../HudModel")
local HudPolishModel = require("../HudPolishModel")
local HudThemeModel = require("../HudThemeModel")
local Ms = require(ReplicatedStorage.Shared.Ms)
local OwnerLook = require("../../Vfx/OwnerLook")
local Palette = require("../Palette")
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local Profile = require("../../Profile")
local Ranks = require(ReplicatedStorage.Shared.Config.Ranks)
local Spring = require("../Spring")
local StaminaConfig = require(ReplicatedStorage.Shared.Config.Stamina)

export type Vitals = { step: (dt: number) -> () }

local Vitals = {}

local STATUS_SLOTS = 3
local HURT = Color3.fromHex("FFFFFF")
local PAPER = Palette.PAPER
local GAIN_MS = 1800 -- how long an earning is said
local FILL_RATE = 7 -- how quickly the bar follows what was earned: the share of the way still to go, a second
local ROUND_RATE = 16 -- and how quickly it fills up for a level gained, before it begins again

function Vitals.build(frame: Frame): Vitals
	-- the level's own sheet; what is on it lies over it, whatever else the widget draws
	local sheet =
		HudKit.sheet(frame, "LevelSheet", UDim2.fromOffset(2, 2), UDim2.fromOffset(54, 80))
	local edge = sheet:FindFirstChildOfClass("UIStroke")
	local function onSheet(
		name: string,
		size: number,
		color: Color3,
		y: number,
		font: Enum.Font
	): TextLabel
		local made = HudKit.label(
			sheet,
			name,
			"",
			size,
			color,
			UDim2.fromOffset(2, y),
			UDim2.new(1, -4, 0, size + 4),
			Enum.TextXAlignment.Center,
			font
		)
		made.ZIndex = 3
		return made
	end
	local above = onSheet("Above", 12, PAPER.MUTED, 4, HudKit.STRONG)
	local level = onSheet("Level", 22, PAPER.TEXT, 19, HudKit.DISPLAY)
	local onward = onSheet("Onward", 12, PAPER.MUTED, 60, HudKit.STRONG)
	local xp = HudKit.bar(
		sheet,
		"XpBar",
		UDim2.fromOffset(6, 50),
		UDim2.new(1, -12, 0, 7),
		PAPER.EMBER,
		PAPER.GOLD
	)
	xp.track.BackgroundColor3, xp.track.BackgroundTransparency = PAPER.TRACK, 0
	xp.track.ZIndex, xp.fill.ZIndex = 2, 3
	xp.trail.Visible = false
	-- quarters, so that the way is read and not only guessed
	for i = 1, 3 do
		local mark = HudKit.frame(
			xp.track,
			"Quarter" .. i,
			UDim2.fromScale(i / 4, 0),
			UDim2.new(0, 1, 1, 0),
			PAPER.SHEET,
			0.2
		)
		mark.ZIndex = 4
	end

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
	-- said only while it counts
	local home = HudKit.label(
		frame,
		"HomeGround",
		"HOME GROUND",
		12,
		Palette.TEXT,
		UDim2.new(1, -120, 0, 79),
		UDim2.fromOffset(120, 14),
		Enum.TextXAlignment.Right,
		HudKit.STRONG
	)
	home.Visible = false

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
	local gathered, breath = 0, 0 -- the energy as the bar shows it, and where its breath is
	local lastLevel = 0
	local lastClass: string? = nil
	local filled = 0 -- the way to the next level as the bar shows it
	local reached = 0 -- the level the bar was last filled for
	local rounding = false -- it is filling up for a level gained
	local filledFor: string? = nil -- the class it was filled for
	local earned, said = nil :: number?, -math.huge -- all the XP at the last look, and when a gain was said
	local slot: string? = nil -- whose XP that was: every class has its own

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
		local value = character and Gathering.energy(character)
		gathered = HudPolishModel.settle(gathered, (value or 0) / EnergyConfig.max, dt)
		energy.set(gathered)
		-- while charging the bar breathes, so it is seen to be filling; quicker where it fills quicker
		local factor = character and Gathering.factor(character)
		breath += dt * 9 * (factor or 0)
		gather.Transparency = if factor then 0.35 + 0.3 * math.sin(breath) else 1
		home.Visible = factor ~= nil and factor > 1
		home.TextColor3 = accent.glow

		-- the profile tells class, level and XP in one message; the attributes come one by one, and between two of them a new
		-- class would stand at the old one's level
		local profile = Profile.get()
		local now = if profile then profile.level else PlayerLevel.get(player)
		local classId = if profile then profile.classId else OwnerLook.classOf(player)
		if now ~= lastLevel or classId ~= lastClass then
			lastLevel, lastClass = now, classId
			level.Text = tostring(now)
			level.TextSize = if now >= 1000 then 17 elseif now >= 100 then 20 else 22
			rank.Text = Ranks.forLevel(now, classId).title
			local look = HudThemeModel.emblem(now)
			if edge then
				edge.Color = Color3.fromHex(look.glowHex)
				edge.Transparency = 0.45 - 0.4 * look.intensity
			end
		end
		local way = if profile and profile.needed > 0
			then profile.into / profile.needed
			elseif profile then 1
			else 0
		if now ~= reached or classId ~= filledFor then
			-- a level gained is seen to be filled up; anything else (another class, a preview) just begins
			rounding = classId == filledFor and now > reached and reached > 0
			filled = if rounding then filled else 0
			reached, filledFor = now, classId
		end
		local goal, rate = way, FILL_RATE
		if rounding then
			goal, rate = 1.02, ROUND_RATE -- a little past the end, so that the end is reached
		end
		filled += (goal - filled) * math.min(1, dt * rate)
		if rounding and filled >= 1 then
			rounding, filled = false, 0
		end
		xp.set(filled)
		onward.Text = if profile and profile.needed <= 0
			then "MAX"
			else math.floor(way * 100) .. "%"
		if profile and (profile.xp ~= earned or profile.classId ~= slot) then
			local before = if profile.classId == slot then earned else nil
			slot = profile.classId
			earned = profile.xp
			if before and profile.xp > before then
				said = os.clock()
				above.Text = "+" .. (profile.xp - before)
				above.TextColor3 = PAPER.EMBER
			end
		end
		if os.clock() - said > Ms.seconds(GAIN_MS) then
			above.Text = "LV"
			above.TextColor3 = PAPER.MUTED
		end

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
