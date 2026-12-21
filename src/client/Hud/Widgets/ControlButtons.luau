--!strict
--[[
	The four on-screen action buttons (light attack, block, dash, charge): the only round things in the HUD, so a thumb
	finds them without looking. The light attack, where the thumb rests, is a disc filled with the style's gradient
	and an ink icon; the others are translucent wine discs with a ring in the style's color. Which of them show, where
	and how big, is the layout's call (the touch presets show them, the keyboard ones hide them); this only draws them.
	A press leaves through HudKit.bindControl and the host's controls (Input.start), the one path a key press takes
	too, so nothing here sends or decides anything. Block and Charge are held: a finger that lifts, a hidden frame and
	the HUD closing all let go (the binding's releaseAll and destroy).

	Drawn only from what the server published and the finger (ControlLook.paint names the look): a quick shrink and a
	brighter fill while a finger is down, a wide hot ring while the combat state is the action's own, the energy color
	and a slow ripple while charging, a wash that fills the disc as a Block or Dash cooldown runs out under its seconds,
	and a dimmed disc with a fainter icon when ControlLook calls it unavailable (a hint: the server still decides what a
	press does).
	Cut from Developer 2's buttons: the Jump button (Roblox's own touch controls keep jump and the stick), the
	touch-enabled test (the device class chose the preset) and every local trigger.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local AbilityCards = require(ReplicatedStorage.Shared.AbilityCards)
local ControlLook = require(ReplicatedStorage.Shared.ControlLook)
local HudFeed = require(ReplicatedStorage.Shared.HudFeed)
local HudKit = require("../HudKit")
local HudLayoutModel = require("../HudLayoutModel")
local HudStyle = require("../HudStyle")
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local STYLE = HudKit.STYLE
local MOTION = HudStyle.MOTION

-- Room around the disc for its wide ring: a stroke is drawn outside its element, and the widget's CanvasGroup clips
-- there.
local RING_ROOM = HudStyle.SHAPE.RULE + 1
-- The icon's share of the disc's side.
local ICON_SHARE = 0.46
-- How far a press shrinks the disc at full motion intensity.
local POP = 0.08
local POP_TWEEN = TweenInfo.new(MOTION.FAST, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
-- A pressed wine button fills with its style's color, near solid so the ink icon reads on it.
local PRESSED_TRANSPARENCY = 0.1
-- The cooldown wash: the style's color, light enough that the seconds and the faint icon read through it.
local WASH_TRANSPARENCY = 0.45
-- The charging ripple: one slow ring outward from the disc, a breath rather than a flash. It grows by RIPPLE_GROW of
-- the disc and starts at RIPPLE_ALPHA opacity, both scaled by MOTION.INTENSITY.
-- shortcut: local timing tokens, may belong in HudStyle.LIFE
local RIPPLE_PERIOD = 0.9
local RIPPLE_GROW = 0.16
local RIPPLE_ALPHA = 0.7
-- The main button's gradient runs from its lower left (deep) to its upper right (highlight), like light from above.
local GRADIENT_ROTATION = -45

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
type Look = ControlLook.State & { accent: HudKit.AccentColors }

type Button = {
	spec: Spec,
	group: CanvasGroup,
	disc: TextButton,
	gradient: UIGradient,
	ring: UIStroke,
	pop: UIScale,
	icon: HudKit.IconView?,
	seconds: TextLabel,
	wash: Frame,
	-- Outside the CanvasGroup: it moves every frame while charging, and grows past the widget's edge.
	ripple: Frame,
	rippleStroke: UIStroke,
	rippleScale: UIScale,
	tenths: number,
	-- The cooldown's noted total (AbilityCards.note), so the wash knows how far along it is.
	note: AbilityCards.Note?,
	washShown: number,
	-- The owners (fingers, the mouse) the binding pressed with and has not let go yet.
	down: { [any]: boolean },
	look: Look,
	drawn: Look?,
	pulse: boolean,
	binding: HudKit.Binding,
}

local ControlButtons = {}

local function read(character: Model?, name: string): unknown
	if character then
		return character:GetAttribute(name)
	end
	return nil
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
	local accent = look.accent
	local paint = ControlLook.paint(button.spec.id, look)
	local fade = paint.fade
	local disc = button.disc

	local gradient = button.gradient
	if paint.fill == "Gradient" or paint.fill == "Bright" then
		disc.BackgroundColor3 = Color3.new(1, 1, 1)
		disc.BackgroundTransparency = fade
		gradient.Enabled = true
		gradient.Color = if paint.fill == "Bright"
			then ColorSequence.new({
				ColorSequenceKeypoint.new(0, accent.base),
				ColorSequenceKeypoint.new(0.55, accent.highlight),
				ColorSequenceKeypoint.new(1, accent.hot),
			})
			else ColorSequence.new({
				ColorSequenceKeypoint.new(0, accent.deep),
				ColorSequenceKeypoint.new(0.5, accent.base),
				ColorSequenceKeypoint.new(1, accent.highlight),
			})
	else
		gradient.Enabled = false
		local pressed = paint.fill == "Accent"
		local rest = if pressed then PRESSED_TRANSPARENCY else HudStyle.SURFACE_TRANSPARENCY
		disc.BackgroundColor3 = if pressed then accent.base else STYLE.SURFACE
		disc.BackgroundTransparency = rest + (1 - rest) * fade
	end

	local ring = button.ring
	ring.Color = if paint.ring == "Energy"
		then STYLE.ENERGY
		elseif paint.ring == "Hot" then accent.hot
		else accent.base
	ring.Thickness = if paint.wide then RING_ROOM else HudStyle.SHAPE.RULE
	ring.Transparency = if paint.ring == "None" then 1 else fade

	button.wash.BackgroundColor3 = accent.base
	button.wash.Visible = look.cooling
	button.seconds.TextTransparency = fade
	button.seconds.TextStrokeTransparency = HudStyle.TEXT_STROKE + (1 - HudStyle.TEXT_STROKE) * fade

	local icon = button.icon
	if icon then
		if paint.icon == "Ink" then
			icon.paint(STYLE.INK, paint.iconFade, STYLE.INK)
		elseif paint.icon == "Energy" then
			icon.paint(STYLE.ENERGY, paint.iconFade, STYLE.ENERGY)
		else
			icon.paint(accent.hot, paint.iconFade)
		end
	end

	button.pulse = paint.pulse and MOTION.INTENSITY > 0
	button.ripple.Visible = button.pulse
	button.rippleStroke.Color = STYLE.ENERGY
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
	-- Over the cooldown wash, under the seconds.
	icon.frame.ZIndex = 2
	button.icon = icon
	button.drawn = nil
	draw(button)
end

local function round(parent: Instance, name: string): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.BorderSizePixel = 0
	frame.Parent = parent
	HudKit.corner(frame, UDim.new(0.5, 0))
	return frame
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
	HudKit.corner(disc, UDim.new(0.5, 0))
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = GRADIENT_ROTATION
	gradient.Enabled = false
	gradient.Parent = disc
	local ring = HudKit.stroke(disc, STYLE.LINE, HudStyle.SHAPE.RULE, 0)
	local pop = Instance.new("UIScale")
	pop.Parent = disc

	-- Grows from the middle as the cooldown runs out: full means ready.
	local wash = round(disc, "Wash")
	wash.BackgroundTransparency = WASH_TRANSPARENCY
	wash.Size = UDim2.fromScale(0, 0)
	wash.Visible = false

	local seconds = HudKit.outline(
		HudKit.text(
			disc,
			HudKit.FACE.NUMBER,
			HudStyle.TEXT.DISPLAY,
			STYLE.TEXT,
			Enum.TextXAlignment.Center
		)
	)
	seconds.Name = "Seconds"
	seconds.Size = UDim2.fromScale(1, 1)
	seconds.ZIndex = 3

	local ripple = round(root, "ChargeRipple")
	ripple.Size = UDim2.new(1, -2 * RING_ROOM, 1, -2 * RING_ROOM)
	ripple.BackgroundTransparency = 1
	ripple.ZIndex = 2
	ripple.Visible = false
	local rippleStroke = HudKit.stroke(ripple, STYLE.ENERGY, HudStyle.SHAPE.RULE, 1)
	local rippleScale = Instance.new("UIScale")
	rippleScale.Parent = ripple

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
		group = group,
		disc = disc,
		gradient = gradient,
		ring = ring,
		pop = pop,
		icon = nil,
		seconds = seconds,
		wash = wash,
		ripple = ripple,
		rippleStroke = rippleStroke,
		rippleScale = rippleScale,
		tenths = 0,
		note = nil,
		washShown = -1,
		down = {},
		look = {
			pressed = false,
			lit = false,
			cooling = false,
			unavailable = false,
			accent = HudKit.accent(nil),
		},
		drawn = nil,
		pulse = false,
		binding = binding,
	}
	fitIcon(button, root)
	-- The connection dies with the root, which the controller destroys.
	root:GetPropertyChangedSignal("Size"):Connect(function()
		fitIcon(button, root)
	end)
	return button
end

-- One ripple a period: it grows out of the disc and fades. It carries the widget's opacity by hand, since it sits
-- outside the CanvasGroup that applies it.
local function rippleStep(button: Button, clock: number)
	local phase = (clock % RIPPLE_PERIOD) / RIPPLE_PERIOD
	local alpha = (1 - phase)
		* RIPPLE_ALPHA
		* MOTION.INTENSITY
		* (1 - button.group.GroupTransparency)
	button.rippleScale.Scale = 1 + RIPPLE_GROW * MOTION.INTENSITY * phase
	button.rippleStroke.Transparency = 1 - alpha
end

function ControlButtons.build(host: HudKit.Host): HudKit.Widget
	local buttons: { Button } = {}
	for _, spec in SPECS do
		table.insert(buttons, buildButton(host, spec))
	end
	-- Recomputed only when the style changes.
	local shownStyle: unknown = nil
	local accent = HudKit.accent(nil)
	local clock = 0

	local function update(ctx: HudKit.Ctx)
		clock += ctx.dt
		local character = ctx.character
		local style = read(character, Presentation.styleAttribute())
		if style ~= shownStyle then
			shownStyle = style
			accent = HudKit.accent(HudFeed.element(style))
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
			local washScale = 0
			if spec.readyAttribute then
				local readyAt = read(character, spec.readyAttribute)
				local note = AbilityCards.note(button.note, readyAt, ctx.serverNow)
				button.note = note
				local cooldown = HudFeed.cooldown(readyAt, ctx.serverNow, note.total)
				tenths = ControlLook.tenths(cooldown.remaining)
				-- In whole hundredths: a wash that did not visibly move sets nothing.
				washScale = math.floor((1 - cooldown.fraction) * 100 + 0.5) / 100
			end
			if tenths ~= button.tenths then
				button.tenths = tenths
				button.seconds.Text = ControlLook.secondsText(tenths)
			end
			if washScale ~= button.washShown then
				button.washShown = washScale
				button.wash.Size = UDim2.fromScale(washScale, washScale)
			end
			local look = button.look
			look.lit = ControlLook.lit(spec.id, state)
			look.cooling = tenths > 0
			look.unavailable = ControlLook.unavailable(spec.id, state, energy.fraction)
			look.accent = accent
			draw(button)
			if button.pulse then
				rippleStep(button, clock)
			end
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
