--!strict
--[[
	The four on-screen action buttons (light attack, block, dash, charge): round charcoal discs a finger presses, each
	with its action's icon. Which of them show, where and how big, is the layout's call (the touch presets show them,
	the keyboard ones hide them); this only draws them. A press leaves through HudKit.bindControl and the host's
	controls (Input.start), the one path a key press takes too, so nothing here sends or decides anything. Block and
	Charge are held: a finger that lifts, a hidden frame and the HUD closing all let go (the binding's releaseAll and
	destroy).

	Drawn only from what the server published and the finger: an off-white disc while a finger is down, an accent ring
	while the combat state is the action's own, the seconds left on Block and Dash cooldowns, and a dimmed button when
	ControlLook calls it unavailable (a hint: the server still decides what a press does).
	Cut from Developer 2's buttons: the Jump button (Roblox's own touch controls keep jump and the stick), the
	touch-enabled test (the device class chose the preset) and every local trigger.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local ControlLook = require(ReplicatedStorage.Shared.ControlLook)
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudLayoutModel = require("../HudLayoutModel")
local HudStyle = require("../HudStyle")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local STYLE = HudKit.STYLE
local MOTION = HudStyle.MOTION

-- Room around the disc for its ring: a stroke is drawn outside its element, and the widget's CanvasGroup clips there.
local RING_ROOM = HudStyle.SHAPE.RULE
-- The icon's share of the disc's side.
local ICON_SHARE = 0.46
-- How faint the icon is under a cooldown's seconds, and how faint an unavailable button is.
local COOLING_FADE = 0.7
local UNAVAILABLE_FADE = 0.6
-- How far a press shrinks the disc at full motion intensity.
local POP = 0.08
local POP_TWEEN = TweenInfo.new(MOTION.FAST, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

type Spec = {
	-- Also the semantic action the button holds (Config/Input) and its icon (Hud/HudIcons).
	id: HudLayoutModel.WidgetId,
	-- The attribute whose ReadyAt the seconds follow, for a button with a cooldown.
	readyAttribute: string?,
}

local SPECS: { Spec } = {
	{ id = "LightAttack" },
	{ id = "Block", readyAttribute = Presentation.blockReadyAttribute() },
	{ id = "Dash", readyAttribute = Presentation.dashReadyAttribute() },
	{ id = "Charge" },
}

-- What a button's look is drawn from; `drawn` is the copy last put on screen, so a frame that changed nothing sets
-- nothing (the CanvasGroup re-renders on any child change).
type Look = {
	pressed: boolean,
	lit: boolean,
	cooling: boolean,
	unavailable: boolean,
	accent: Color3,
}

type Button = {
	spec: Spec,
	disc: TextButton,
	ring: UIStroke,
	pop: UIScale,
	icon: HudKit.IconView?,
	seconds: TextLabel,
	tenths: number,
	-- The owners (fingers, the mouse) the binding pressed with and has not let go yet.
	down: { [any]: boolean },
	look: Look,
	drawn: Look?,
	binding: HudKit.Binding,
}

local ControlButtons = {}

local function read(character: Model?, name: string): unknown
	if character then
		return character:GetAttribute(name)
	end
	return nil
end

-- shortcut: HudKit.icon paints its text-tone shapes off-white only; this inks every shape for a pressed disc, and
-- `paint` puts them back. Move it into HudKit as a color argument once a second widget needs it.
local function inkIcon(icon: HudKit.IconView)
	for _, part in icon.frame:GetChildren() do
		if part:IsA("Frame") then
			local stroke = part:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = STYLE.INK
				stroke.Transparency = 0
			else
				part.BackgroundColor3 = STYLE.INK
				part.BackgroundTransparency = 0
			end
		end
	end
end

local function same(a: Look, b: Look?): boolean
	return b ~= nil
		and a.pressed == b.pressed
		and a.lit == b.lit
		and a.cooling == b.cooling
		and a.unavailable == b.unavailable
		and a.accent == b.accent
end

local function draw(button: Button)
	local look = button.look
	if same(look, button.drawn) then
		return
	end
	button.drawn = table.clone(look)
	-- A press answers on the finger whatever else is going on; the rest fades with the button.
	local fade = if look.unavailable and not look.pressed then UNAVAILABLE_FADE else 0
	local disc = button.disc
	disc.BackgroundColor3 = if look.pressed then STYLE.TEXT else STYLE.BG
	disc.BackgroundTransparency = if look.pressed
		then 0
		else HudStyle.PLATE_TRANSPARENCY + (1 - HudStyle.PLATE_TRANSPARENCY) * fade
	button.ring.Color = if look.lit then look.accent else STYLE.LINE
	button.ring.Thickness = if look.lit then HudStyle.SHAPE.RULE else HudStyle.SHAPE.HAIRLINE
	button.ring.Transparency = fade
	button.seconds.TextColor3 = if look.pressed then STYLE.INK else STYLE.TEXT
	button.seconds.TextTransparency = fade
	local icon = button.icon
	if icon then
		if look.pressed then
			inkIcon(icon)
		else
			icon.paint(STYLE.TEXT, math.max(fade, if look.cooling then COOLING_FADE else 0))
		end
	end
end

-- The icon is drawn in pixels, so it is redrawn when the layout gives the button a new size.
local function fitIcon(button: Button, root: Frame)
	if button.icon then
		button.icon.frame:Destroy()
	end
	local side = math.min(root.Size.X.Offset, root.Size.Y.Offset) - 2 * RING_ROOM
	local icon = HudKit.icon(button.disc, button.spec.id, math.max(0, side * ICON_SHARE))
	icon.frame.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.frame.Position = UDim2.fromScale(0.5, 0.5)
	button.icon = icon
	button.drawn = nil
	draw(button)
end

local function buildButton(host: HudKit.Host, spec: Spec): Button
	-- The layout calls the hook below when it hides the frame: whatever a finger still holds is let go then.
	local bound: HudKit.Binding? = nil
	local root, group = host.register(spec.id, function()
		if bound then
			bound.releaseAll()
		end
	end)

	local disc = Instance.new("TextButton")
	disc.Name = "Disc"
	disc.AnchorPoint = Vector2.new(0.5, 0.5)
	disc.Position = UDim2.fromScale(0.5, 0.5)
	disc.Size = UDim2.new(1, -2 * RING_ROOM, 1, -2 * RING_ROOM)
	disc.BorderSizePixel = 0
	disc.AutoButtonColor = false
	disc.Active = true
	disc.Selectable = false
	disc.Text = ""
	disc.Parent = group
	-- The one round shape in the HUD: a thumb finds a disc without looking.
	HudKit.corner(disc, UDim.new(0.5, 0))
	local ring = HudKit.stroke(disc, STYLE.LINE, HudStyle.SHAPE.HAIRLINE, 0)
	local pop = Instance.new("UIScale")
	pop.Parent = disc

	local seconds = HudKit.text(
		disc,
		HudKit.FACE.DISPLAY,
		HudStyle.TEXT.DISPLAY,
		STYLE.TEXT,
		Enum.TextXAlignment.Center
	)
	seconds.Name = "Seconds"
	seconds.Size = UDim2.fromScale(1, 1)
	seconds.ZIndex = 2

	local button: Button
	-- The binding presses through these, so the disc knows a finger is down from the binding's own bookkeeping
	-- (editing guard, focus loss, release on hide) instead of a second listener. Every call goes on unchanged.
	local function pressedChanged()
		local pressed = next(button.down) ~= nil
		if pressed == button.look.pressed then
			return
		end
		button.look.pressed = pressed
		local scale = if pressed then 1 - POP * MOTION.INTENSITY else 1
		TweenService:Create(pop, POP_TWEEN, { Scale = scale }):Play()
		draw(button)
	end
	local controls = host.controls
	local through: HudKit.Host = {
		register = host.register,
		onEvent = host.onEvent,
		isEditing = host.isEditing,
		controls = {
			press = function(action: string, owner: any)
				button.down[owner] = true
				controls.press(action, owner)
				pressedChanged()
			end,
			release = function(action: string, owner: any)
				button.down[owner] = nil
				controls.release(action, owner)
				pressedChanged()
			end,
			releaseOwner = function(owner: any)
				button.down[owner] = nil
				controls.releaseOwner(owner)
				pressedChanged()
			end,
		},
	}

	-- No layout editor yet, so nothing disables a press (the `enabled` argument); add it with the editor.
	local binding = HudKit.bindControl(disc, spec.id, through, nil)
	bound = binding
	button = {
		spec = spec,
		disc = disc,
		ring = ring,
		pop = pop,
		icon = nil,
		seconds = seconds,
		tenths = 0,
		down = {},
		look = {
			pressed = false,
			lit = false,
			cooling = false,
			unavailable = false,
			accent = HudKit.accent(nil).base,
		},
		drawn = nil,
		binding = binding,
	}
	fitIcon(button, root)
	-- The connection dies with the root, which the controller destroys.
	root:GetPropertyChangedSignal("Size"):Connect(function()
		fitIcon(button, root)
	end)
	return button
end

function ControlButtons.build(host: HudKit.Host): HudKit.Widget
	local buttons: { Button } = {}
	for _, spec in SPECS do
		table.insert(buttons, buildButton(host, spec))
	end
	-- Recomputed only when the style changes.
	local shownStyle: unknown = nil
	local accent = HudKit.accent(nil).base

	local function update(ctx: HudKit.Ctx)
		local character = ctx.character
		local style = read(character, Presentation.styleAttribute())
		if style ~= shownStyle then
			shownStyle = style
			accent = HudKit.accent(HudFeed.element(style)).base
		end
		local state = read(character, "CombatState")
		local energy = HudFeed.energy(
			read(character, Presentation.energyAttribute()),
			read(character, Presentation.energyAtAttribute()),
			read(character, Presentation.chargeGainAtAttribute()),
			ctx.serverNow
		)
		for _, button in buttons do
			local spec = button.spec
			local tenths = 0
			if spec.readyAttribute then
				tenths = ControlLook.tenths(
					HudFeed.secondsLeft(read(character, spec.readyAttribute), ctx.serverNow)
				)
			end
			if tenths ~= button.tenths then
				button.tenths = tenths
				button.seconds.Text = ControlLook.secondsText(tenths)
			end
			local look = button.look
			look.lit = ControlLook.lit(spec.id, state)
			look.cooling = tenths > 0
			look.unavailable = ControlLook.unavailable(spec.id, state, energy.fraction)
			look.accent = accent
			draw(button)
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
