--!strict
--[[
	The four on-screen action buttons (light attack, block, dash, charge): round plates a finger presses, with the
	key each one stands for. Which of them show, and where, is the layout's call (the touch presets show them, the
	keyboard ones hide them); this only draws them. A press leaves through HudKit.bindControl and the host's controls
	(Input.start), the one path a key press takes too, so nothing here sends or decides anything. Block and Charge are
	held: a finger that lifts, a hidden frame and the HUD closing all let go (the binding's releaseAll and destroy).

	Drawn only from what the server published: a cooldown wipe on Block and Dash, a lit rim while the combat state is
	the action's own, and a dimmed Charge at full energy (a hint: the server still decides what a press does).
	Cut from Developer 2's buttons: the Jump button (Roblox's own touch controls keep jump), the touch-enabled test
	(the device class chose the preset) and every local trigger.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ControlLook = require(ReplicatedStorage.Shared.ControlLook)
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudLayoutModel = require("../HudLayoutModel")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local COLOR = HudKit.COLOR
local FONT = HudKit.FONT

-- Room around the plate for its rim: a stroke is drawn outside its element, and the widget's CanvasGroup clips there.
local RIM_ROOM = 3
local REST_THICKNESS = 2
local REST_TRANSPARENCY = 0.3
local LIT_THICKNESS = 3
local DIMMED = 0.6
local FLASH = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

type Spec = {
	-- Also the semantic action the button holds (Config/Input).
	id: HudLayoutModel.WidgetId,
	label: string,
	-- The strong button: gold label, ember rim.
	primary: boolean,
	-- The attribute whose ReadyAt the wipe follows, for a button with a cooldown.
	readyAttribute: string?,
}

local SPECS: { Spec } = {
	{ id = "LightAttack", label = "M1", primary = true },
	{
		id = "Block",
		label = "BLK",
		primary = false,
		readyAttribute = Presentation.blockReadyAttribute(),
	},
	{
		id = "Dash",
		label = "DASH",
		primary = false,
		readyAttribute = Presentation.dashReadyAttribute(),
	},
	{ id = "Charge", label = "CHG", primary = false },
}

type Button = {
	spec: Spec,
	plate: TextButton,
	rim: UIStroke,
	wipe: Frame,
	note: ControlLook.Note,
	binding: HudKit.Binding,
}

local ControlButtons = {}

local function read(character: Model?, name: string): unknown
	if character then
		return character:GetAttribute(name)
	end
	return nil
end

local function overlay(plate: TextButton, name: string, color: Color3, transparency: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = transparency
	frame.BorderSizePixel = 0
	frame.Parent = plate
	return frame
end

local function buildButton(host: HudKit.Host, spec: Spec): Button
	-- The layout calls the hook below when it hides the frame: whatever a finger still holds is let go then.
	local bound: HudKit.Binding? = nil
	local _, group = host.register(spec.id, function()
		if bound then
			bound.releaseAll()
		end
	end)

	local plate = Instance.new("TextButton")
	plate.Name = "Plate"
	plate.Position = UDim2.fromOffset(RIM_ROOM, RIM_ROOM)
	plate.Size = UDim2.new(1, -2 * RIM_ROOM, 1, -2 * RIM_ROOM)
	plate.BackgroundColor3 = COLOR.BG
	plate.BackgroundTransparency = 0.14
	plate.Active = true
	plate.Selectable = false
	plate.ClipsDescendants = true
	plate.Font = FONT.NUM
	plate.TextSize = if spec.primary then 13 else 11
	plate.Text = spec.label
	plate.Parent = group
	HudKit.corner(plate, UDim.new(1, 0))
	local rim = HudKit.stroke(
		plate,
		if spec.primary then COLOR.EMBER else COLOR.BORDER,
		REST_THICKNESS,
		REST_TRANSPARENCY
	)

	local keyTag = Instance.new("TextLabel")
	keyTag.Name = "KeyTag"
	keyTag.AnchorPoint = Vector2.new(0.5, 1)
	keyTag.Position = UDim2.new(0.5, 0, 1, -4)
	keyTag.Size = UDim2.fromOffset(38, 12)
	keyTag.BackgroundTransparency = 1
	keyTag.Font = FONT.MONO
	keyTag.TextSize = 8
	keyTag.TextColor3 = COLOR.MUTED
	keyTag.Text = HudFeed.bindingLabel(spec.id) or ""
	keyTag.Parent = plate

	-- Over the label and key, under the press flash: the cooldown cover, shrinking as the cooldown runs out.
	local wipe = overlay(plate, "Wipe", COLOR.WIPE, 0.35)
	wipe.Size = UDim2.fromScale(1, 0)
	-- The press answers at once on the finger, ahead of the server's state lighting the rim. One short fade that
	-- cannot stick, whatever happens to the finger afterwards.
	local flash = overlay(plate, "PressFlash", Color3.new(1, 1, 1), 1)
	plate.MouseButton1Down:Connect(function()
		flash.BackgroundTransparency = 0.6
		TweenService:Create(flash, FLASH, { BackgroundTransparency = 1 }):Play()
	end)

	-- No layout editor yet, so nothing disables a press (the `enabled` argument); add it with the editor.
	local binding = HudKit.bindControl(plate, spec.id, host, nil)
	bound = binding
	return {
		spec = spec,
		plate = plate,
		rim = rim,
		wipe = wipe,
		note = {},
		binding = binding,
	}
end

function ControlButtons.build(host: HudKit.Host): HudKit.Widget
	local buttons: { Button } = {}
	for _, spec in SPECS do
		table.insert(buttons, buildButton(host, spec))
	end

	local function update(ctx: HudKit.Ctx)
		local character = ctx.character
		local state = read(character, "CombatState")
		local energy = HudFeed.energy(
			read(character, Presentation.energyAttribute()),
			read(character, Presentation.energyAtAttribute()),
			read(character, Presentation.chargeGainAtAttribute()),
			ctx.serverNow
		)
		for _, button in buttons do
			local spec = button.spec
			local fraction = 0
			if spec.readyAttribute then
				local readyAt = read(character, spec.readyAttribute)
				button.note = ControlLook.noteCooldown(button.note, readyAt, ctx.serverNow)
				fraction = HudFeed.cooldown(readyAt, ctx.serverNow, button.note.total).fraction
			end
			button.wipe.Size = UDim2.fromScale(1, fraction)

			local lit = ControlLook.lit(spec.id, state)
			button.rim.Color = if lit
				then COLOR.GOLD
				elseif spec.primary then COLOR.EMBER
				else COLOR.BORDER
			button.rim.Thickness = if lit then LIT_THICKNESS else REST_THICKNESS
			button.rim.Transparency = if lit then 0 else REST_TRANSPARENCY
			button.plate.BackgroundColor3 = if lit then COLOR.BG_ELEV else COLOR.BG
			button.plate.TextColor3 = if lit or spec.primary then COLOR.GOLD else COLOR.TEXT
			button.plate.TextTransparency = if ControlLook.dimmed(spec.id, energy.fraction)
				then DIMMED
				else 0
		end
	end

	return {
		update = update,
		destroy = function()
			for _, button in buttons do
				button.binding.destroy()
			end
		end,
	}
end

return ControlButtons
