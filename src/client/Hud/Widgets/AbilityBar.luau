--!strict
--[[
	Bottom right: the three abilities, the Awakening and the dash, each a slanted plate with its key. A plate shows only
	what the server published: a cooldown sweeps down it with the seconds left, it dims when the energy is short, and it
	snaps when it comes back. Names and accents follow the class; the Awakening's plate fills as the meter does.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AbilitiesConfig = require(ReplicatedStorage.Shared.Config.Abilities)
local AwakeningConfig = require(ReplicatedStorage.Shared.Config.Awakening)
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local CombatActions = require("../../CombatActions")
local DashConfig = require(ReplicatedStorage.Shared.Config.Dash)
local Energy = require(ReplicatedStorage.Shared.Energy)
local EnergyConfig = require(ReplicatedStorage.Shared.Config.Energy)
local HudKit = require("../HudKit")
local LocalFighter = require("../../LocalFighter")
local Palette = require("../Palette")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local SettingsStore = require("../../Settings/SettingsStore")
local SlideConfig = require(ReplicatedStorage.Shared.Config.Slide)
local SlotModel = require("../SlotModel")
local Spring = require("../Spring")
local StaminaConfig = require(ReplicatedStorage.Shared.Config.Stamina)
local UltModeRules = require(ReplicatedStorage.Shared.UltModeRules)

type Plate = {
	action: string,
	slot: number?,
	body: Frame,
	scale: UIScale,
	wipe: Frame,
	time: TextLabel,
	name: TextLabel,
	key: TextLabel,
	edge: UIStroke,
	glow: Frame,
	heat: UIGradient,
	pulse: Spring.Spring,
	flash: number,
	mark: Frame, -- the line that blinks while a press waits (the input buffer indicator)
	queue: number,
	was: string,
}

export type AbilityBar = { step: (dt: number) -> (), setKeys: ((action: string) -> string) -> () }

-- What a finger on a plate calls; nil on a desk, where the keys do.
export type Touch = {
	press: (action: string, owner: any) -> (),
	release: (action: string, owner: any) -> (),
}

local AbilityBar = {}

local ORDER = { "Dash", "Slide", "Ability1", "Ability2", "Ability3", "Awaken" }
local SLOTS: { [string]: number } = { Ability1 = 1, Ability2 = 2, Ability3 = 3 }
local WIDTH, HEIGHT, GAP = 62, 62, 8
local SMALL: { [string]: number } = { Dash = 46, Slide = 46 } -- the small plates: how a fighter moves

local function spaced(id: string): string
	return (string.gsub(id, "(%l)(%u)", "%1 %2"))
end

function AbilityBar.build(frame: Frame, touch: Touch?): AbilityBar
	local plates: { Plate } = {}
	local after = 0
	for _, action in ORDER do
		local big = action == "Awaken"
		local size = SMALL[action] or WIDTH
		local x = after + (if big then 10 else 0)
		after += size + GAP
		local body = HudKit.frame(
			frame,
			action,
			UDim2.fromOffset(x, (HEIGHT - size) / 2),
			UDim2.fromOffset(size, size),
			Color3.new(1, 1, 1),
			0.18
		)
		body.ClipsDescendants = true
		HudKit.corner(body, 6)
		HudKit.gradient(body, Palette.COAL, Palette.INK, 70)
		local edge = HudKit.hairline(body, Palette.EMBER, 45)
		local glow = HudKit.frame(body, "Glow", UDim2.new(), UDim2.fromScale(1, 1), Palette.GOLD, 1)
		-- the element, smouldering at the foot of the plate
		local ember = HudKit.frame(
			body,
			"Ember",
			UDim2.fromScale(0, 0.35),
			UDim2.fromScale(1, 0.65),
			Color3.new(1, 1, 1),
			0
		)
		local heat = HudKit.gradient(ember, Palette.EMBER, Palette.EMBER, 90)
		heat.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0.55),
		})
		local wipe = HudKit.frame(
			body,
			"Wipe",
			UDim2.fromScale(0, 1),
			UDim2.fromScale(1, 0),
			Palette.INK,
			0.25
		)
		wipe.AnchorPoint = Vector2.new(0, 1)
		wipe.ZIndex = 2
		local mark = HudKit.frame(
			body,
			"Queued",
			UDim2.new(0, 0, 1, -3),
			UDim2.new(1, 0, 0, 3),
			Palette.TEXT,
			1
		)
		mark.ZIndex = 4
		local time = HudKit.label(
			body,
			"Time",
			"",
			24,
			Palette.TEXT,
			UDim2.new(),
			UDim2.fromScale(1, 1),
			Enum.TextXAlignment.Center,
			HudKit.DISPLAY
		)
		time.ZIndex = 3
		local name = HudKit.label(
			frame,
			action .. "Name",
			"",
			10,
			Palette.MUTED,
			UDim2.fromOffset(x - 2, HEIGHT + 4),
			UDim2.fromOffset(size + 4, 24),
			Enum.TextXAlignment.Center
		)
		name.TextWrapped = true
		name.TextYAlignment = Enum.TextYAlignment.Top
		local key = HudKit.key(frame, "", UDim2.fromOffset(x + size / 2, -6))
		key.AnchorPoint = Vector2.new(0.5, 0.5)
		key.ZIndex = 4
		table.insert(plates, {
			action = action,
			slot = SLOTS[action],
			body = body,
			scale = HudKit.scale(body),
			wipe = wipe,
			time = time,
			name = name,
			key = key,
			edge = edge,
			glow = glow,
			heat = heat,
			pulse = Spring.new(1),
			flash = 0,
			mark = mark,
			queue = 0,
			was = "Ready",
		})
		if touch then
			local button = Instance.new("TextButton")
			button.Name = "Tap"
			button.Size = UDim2.fromScale(1, 1)
			button.BackgroundTransparency = 1
			button.Text = ""
			button.ZIndex = 5
			button.Parent = body
			local function isFinger(input: InputObject): boolean
				return input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseButton1
			end
			button.InputBegan:Connect(function(input)
				if isFinger(input) then
					touch.press(action, button)
				end
			end)
			button.InputEnded:Connect(function(input)
				if isFinger(input) then
					touch.release(action, button)
				end
			end)
		end
	end

	CombatActions.onUsed(function(action)
		for _, plate in plates do
			if plate.action == action then
				Spring.kick(plate.pulse, -2.6)
			end
		end
	end)
	CombatActions.onDenied(function(action)
		for _, plate in plates do
			if plate.action == action then
				plate.edge.Color = Palette.CRIMSON
				Spring.kick(plate.pulse, 1.4)
			end
		end
	end)

	CombatActions.onQueued(function(action, what)
		if not SettingsStore.get("inputQueue") then
			return
		end
		for _, plate in plates do
			if plate.action == action then
				plate.queue = if what == "held" then 1 elseif what == "fired" then 0.6 else 0
			end
		end
	end)

	local function step(dt: number)
		local player = Players.LocalPlayer
		local character = player.Character
		local serverNow = workspace:GetServerTimeNow()
		local classId = player:GetAttribute("ClassId")
		local class = (if type(classId) == "string" then Classes[classId] else nil)
			or Classes.InfernoBrawler
		local accent = Palette.accent(classId)
		local awakened = LocalFighter.awakened()

		local function attribute(name: string): any
			return if character then character:GetAttribute(name) else nil
		end
		local value = attribute(Presentation.energyAttribute())
		local energy = if type(value) == "number"
			then Energy.predict(
				EnergyConfig,
				value,
				attribute(Presentation.energyAtAttribute()) or serverNow,
				attribute(Presentation.chargeGainAtAttribute()),
				serverNow
			)
			else EnergyConfig.max

		for _, plate in plates do
			local view: SlotModel.View
			local label = ""
			if plate.slot then
				local id, cost = CombatActions.ability(plate.slot)
				local def = if id then AbilitiesConfig.defs[id] else nil
				view = SlotModel.view(
					attribute(Presentation.readyAttribute(plate.slot)),
					if def then def.cooldownSeconds else 1,
					serverNow,
					energy >= cost,
					id == nil
				)
				-- a preview class shows its own names over the default kit
				label = if class.style == nil and class.abilities[plate.slot]
					then class.abilities[plate.slot]
					elseif id then spaced(id)
					else ""
			elseif plate.action == "Dash" then
				view = SlotModel.view(
					attribute(Presentation.dashReadyAttribute()),
					DashConfig.cooldownSeconds,
					serverNow,
					CombatActions.stamina(character) >= CombatActions.dashCost(),
					nil
				)
				label = "Dash"
			elseif plate.action == "Slide" then
				view = SlotModel.view(
					attribute(Presentation.slideReadyAttribute()),
					SlideConfig.cooldownSeconds,
					serverNow,
					CombatActions.stamina(character) >= StaminaConfig.slideCost,
					nil
				)
				label = "Slide"
			else
				local share = CombatActions.meter(character) / AwakeningConfig.meterMax
				label = class.ult.name
				if awakened.active then
					view = {
						state = "Ready",
						fraction = 1 - awakened.remaining / awakened.total,
						label = tostring(math.ceil(awakened.remaining)),
					}
					if attribute(UltModeRules.MODE) then
						-- the same key is the class's special now: its name, and its own cooldown while it has one
						local mode = UltModeRules.modeOf(classId)
						label = mode.special
						local wait = SlotModel.view(
							attribute(UltModeRules.READY),
							mode.specialCooldown,
							serverNow,
							true,
							nil
						)
						if wait.state ~= "Ready" then
							view = wait
						end
					end
				else
					view = {
						state = if share >= 1 then "Ready" else "Locked",
						fraction = 1 - share,
						label = if share >= 1
							then ""
							else string.format("%d%%", math.floor(share * 100)),
					}
				end
			end

			if view.state == "Ready" and plate.was ~= "Ready" then
				Spring.kick(plate.pulse, 2.8)
				plate.flash = 1
			end
			plate.was = view.state
			plate.flash = math.max(0, plate.flash - dt * 3.4)
			plate.scale.Scale = Spring.step(plate.pulse, 1, 24, 0.5, dt)
			plate.wipe.Size = UDim2.fromScale(1, view.fraction)
			plate.time.Text = view.label
			local ready = view.state == "Ready"
			local hot = if plate.action == "Awaken" and awakened.active
				then Palette.GOLD
				else accent.glow
			plate.glow.BackgroundColor3 = accent.core
			plate.heat.Color = ColorSequence.new(if ready then accent.glow else Palette.ASH)
			plate.glow.BackgroundTransparency = 1 - 0.7 * plate.flash
			plate.edge.Color =
				plate.edge.Color:Lerp(if ready then hot else Palette.ASH, math.min(1, dt * 9))
			if plate.queue > 0 then
				-- over the plate's own colours for a tenth of a second or two
				plate.queue = math.max(0, plate.queue - dt * 5)
				plate.edge.Color = Palette.TEXT:Lerp(plate.edge.Color, 1 - plate.queue)
			end
			plate.mark.BackgroundTransparency = 1 - plate.queue
			plate.name.Text = label
			plate.name.TextColor3 = if ready then Palette.TEXT else Palette.FAINT
			plate.time.TextColor3 = if view.state == "Poor" then Palette.FAINT else Palette.TEXT
			plate.body.BackgroundTransparency = if view.state == "Poor" then 0.5 else 0.18
		end
	end

	return {
		step = step,
		setKeys = function(nameOf)
			for _, plate in plates do
				local text = nameOf(plate.action)
				plate.key.Text = text
				plate.key.Visible = text ~= "" and touch == nil
			end
		end,
	}
end

return AbilityBar
