--!strict
--[[
	Where each HUD widget stands, pure: presets for a desk, a phone held in several ways and a tablet, a player's own
	arrangement on top, and the arithmetic that keeps everything on the screen. Positions are shares of the viewport,
	sizes are pixels on a 1280 x 720 screen, and `fit` scales them to the real one.

	Key bindings are not here: Settings/SettingsStore keeps them.
]]

export type PresetName =
	"Desktop"
	| "Standard"
	| "ThreeFingerClaw"
	| "FourFingerClaw"
	| "Tablet"
	| "LeftHanded"
	| "Minimalist"
	| "Custom"

export type WidgetId =
	"HealthHeader"
	| "AbilityStack"
	| "AwakeningMeter"
	| "LightAttack"
	| "Block"
	| "Dash"
	| "Sprint"
	| "Charge"
	| "Jump"

export type WidgetTransform = {
	anchorX: number,
	anchorY: number,
	posX: number, -- 0..1 of the viewport
	posY: number,
	width: number, -- pixels at scale 1 on a 1280 x 720 screen
	height: number,
	scale: number,
	opacity: number,
	visible: boolean,
	essential: boolean, -- cannot be hidden or lost off-screen
	touch: boolean, -- a button for a finger: never smaller than a fingertip
}

export type LayoutState = {
	version: number,
	preset: PresetName,
	widgets: { [string]: WidgetTransform },
}

export type SerializedWidget = {
	ax: number,
	ay: number,
	px: number,
	py: number,
	s: number,
	o: number,
	v: boolean,
}

export type SerializedLayout = {
	version: number,
	preset: string,
	widgets: { [string]: SerializedWidget },
}

local SCHEMA_VERSION = 2 -- 1 also held key labels and other places; nothing was ever saved with it
local MIN_SCALE, MAX_SCALE = 0.65, 1.45
local MIN_OPACITY, MAX_OPACITY = 0.25, 1
local MIN_VISIBLE_OPACITY = 0.35 -- what is essential stays legible
local SAFE_MARGIN_PX = 8
local TOUCH_FIT = 0.82 -- the least a touch button shrinks to

-- `lift` is the room above the content for what stands on top of it: statuses, key plates, combo marks.
type Size = { w: number, h: number, lift: number, essential: boolean, touch: boolean }

local SIZES: { [string]: Size } = {
	HealthHeader = { w = 340, h = 112, lift = 26, essential = true, touch = false },
	AbilityStack = { w = 394, h = 106, lift = 14, essential = true, touch = false },
	AwakeningMeter = { w = 320, h = 48, lift = 20, essential = true, touch = false },
	LightAttack = { w = 78, h = 78, lift = 0, essential = false, touch = true },
	Block = { w = 60, h = 60, lift = 0, essential = false, touch = true },
	Dash = { w = 60, h = 60, lift = 0, essential = false, touch = true },
	Sprint = { w = 56, h = 56, lift = 0, essential = false, touch = true },
	Charge = { w = 50, h = 50, lift = 0, essential = false, touch = true },
	Jump = { w = 64, h = 64, lift = 0, essential = false, touch = true },
}

local WIDGET_IDS: { WidgetId } = {
	"HealthHeader",
	"AbilityStack",
	"AwakeningMeter",
	"LightAttack",
	"Block",
	"Dash",
	"Sprint",
	"Charge",
	"Jump",
}
local PRESET_ORDER: { PresetName } = {
	"Desktop",
	"Standard",
	"ThreeFingerClaw",
	"FourFingerClaw",
	"Tablet",
	"LeftHanded",
	"Minimalist",
	"Custom",
}

-- { anchorX, anchorY, x, y, scale, opacity, visible }
type Spot = { number | boolean }

local function widget(id: string, spot: Spot): WidgetTransform
	local size = SIZES[id]
	return {
		anchorX = spot[1] :: number,
		anchorY = spot[2] :: number,
		posX = spot[3] :: number,
		posY = spot[4] :: number,
		width = size.w,
		height = size.h,
		scale = spot[5] :: number,
		opacity = spot[6] :: number,
		visible = spot[7] :: boolean,
		essential = size.essential,
		touch = size.touch,
	}
end

-- On a phone the lower left is the thumbstick and the lower right corner Roblox's own jump button: nothing of ours
-- stands there. Health goes to the top left, where the desk's stands at the bottom left.
local DESK_BUTTONS: { [string]: Spot } = {
	LightAttack = { 1, 1, 0.87, 0.78, 0.92, 0.85, false },
	Block = { 1, 1, 0.78, 0.8, 0.9, 0.85, false },
	Dash = { 1, 1, 0.78, 0.66, 0.9, 0.85, false },
	Sprint = { 1, 1, 0.7, 0.8, 0.9, 0.85, false },
	Charge = { 1, 1, 0.7, 0.68, 0.9, 0.85, false },
	Jump = { 1, 1, 0.95, 0.78, 0.92, 0.85, false },
}
local PHONE_BUTTONS: { [string]: Spot } = {
	LightAttack = { 1, 1, 0.862, 0.965, 1, 0.9, true },
	Block = { 1, 1, 0.768, 0.965, 1, 0.88, true },
	Dash = { 1, 1, 0.972, 0.715, 1, 0.9, true },
	Sprint = { 1, 1, 0.688, 0.965, 1, 0.86, true },
	Charge = { 1, 1, 0.768, 0.79, 1, 0.84, true },
	Jump = { 1, 1, 0.972, 0.965, 1, 0.9, false },
}

local function with(base: { [string]: Spot }, own: { [string]: Spot }): { [string]: Spot }
	local out = table.clone(base)
	for id, spot in own do
		out[id] = spot
	end
	return out
end

local SPOTS: { [string]: { [string]: Spot } } = {
	Desktop = with(DESK_BUTTONS, {
		HealthHeader = { 0, 1, 0.014, 0.976, 1, 1, true },
		AbilityStack = { 1, 1, 0.986, 0.982, 1, 1, true },
		AwakeningMeter = { 0.5, 1, 0.5, 0.965, 1, 1, true },
	}),
	Standard = with(PHONE_BUTTONS, {
		HealthHeader = { 0, 0, 0.014, 0.1, 1, 1, true },
		AbilityStack = { 1, 0, 0.986, 0.17, 1, 1, true },
		AwakeningMeter = { 0.5, 1, 0.45, 0.965, 0.9, 1, true },
	}),
	-- the right index finger strikes and blocks from the top edge, the thumb keeps dash and jump
	ThreeFingerClaw = with(PHONE_BUTTONS, {
		HealthHeader = { 0, 0, 0.014, 0.1, 0.95, 1, true },
		AbilityStack = { 1, 1, 0.986, 0.64, 0.95, 1, true },
		AwakeningMeter = { 0.5, 1, 0.5, 0.965, 0.9, 1, true },
		LightAttack = { 1, 0, 0.965, 0.1, 0.96, 0.9, true },
		Block = { 1, 0, 0.862, 0.1, 0.95, 0.88, true },
		Dash = { 1, 1, 0.862, 0.965, 1, 0.9, true },
		Sprint = { 1, 1, 0.772, 0.965, 1, 0.86, true },
		Charge = { 1, 0, 0.775, 0.1, 0.95, 0.84, true },
	}),
	-- both index fingers work the top corners
	FourFingerClaw = with(PHONE_BUTTONS, {
		HealthHeader = { 0.5, 0, 0.5, 0.1, 0.9, 1, true },
		AbilityStack = { 1, 1, 0.986, 0.64, 0.95, 1, true },
		AwakeningMeter = { 0.5, 1, 0.5, 0.965, 0.9, 1, true },
		LightAttack = { 1, 0, 0.972, 0.1, 0.96, 0.88, true },
		Block = { 0, 0, 0.022, 0.1, 1, 0.88, true },
		Dash = { 1, 1, 0.862, 0.965, 1, 0.88, true },
		Sprint = { 0, 0, 0.112, 0.1, 1, 0.86, true },
		Charge = { 1, 1, 0.772, 0.965, 1, 0.84, true },
	}),
	Tablet = with(PHONE_BUTTONS, {
		HealthHeader = { 0, 0, 0.014, 0.08, 1.15, 1, true },
		AbilityStack = { 1, 1, 0.986, 0.57, 1.1, 1, true },
		AwakeningMeter = { 0.5, 1, 0.48, 0.97, 1, 1, true },
		LightAttack = { 1, 1, 0.82, 0.955, 1.15, 0.9, true },
		Block = { 1, 1, 0.71, 0.955, 1.1, 0.88, true },
		Dash = { 1, 1, 0.95, 0.7, 1.1, 0.88, true },
		Sprint = { 1, 1, 0.71, 0.845, 1.1, 0.86, true },
		Charge = { 1, 1, 0.81, 0.8, 1.1, 0.84, true },
	}),
	-- for a player who moves with the right hand: buttons on the left, over a stick turned off or moved
	LeftHanded = {
		HealthHeader = { 1, 0, 0.986, 0.1, 1, 1, true },
		AbilityStack = { 0, 0, 0.014, 0.17, 1, 1, true },
		AwakeningMeter = { 0.5, 1, 0.55, 0.965, 0.9, 1, true },
		LightAttack = { 0, 1, 0.138, 0.965, 1, 0.9, true },
		Block = { 0, 1, 0.236, 0.965, 1, 0.88, true },
		Dash = { 0, 1, 0.028, 0.715, 1, 0.9, true },
		Sprint = { 0, 1, 0.316, 0.965, 1, 0.86, true },
		Charge = { 0, 1, 0.236, 0.79, 1, 0.84, true },
		Jump = { 0, 1, 0.028, 0.965, 1, 0.9, true },
	},
	Minimalist = with(DESK_BUTTONS, {
		HealthHeader = { 0, 1, 0.012, 0.98, 0.8, 0.8, true },
		AbilityStack = { 1, 1, 0.988, 0.985, 0.76, 0.76, true },
		AwakeningMeter = { 0.5, 1, 0.5, 0.975, 0.8, 0.8, true },
	}),
}
SPOTS.Custom = SPOTS.Desktop -- where a player's own arrangement starts from

local PRESETS: { [string]: { [string]: WidgetTransform } } = {}
for name, spots in SPOTS do
	local widgets: { [string]: WidgetTransform } = {}
	for _, id in WIDGET_IDS do
		widgets[id] = widget(id, spots[id])
	end
	PRESETS[name] = widgets
end

local HudLayoutModel = {}

HudLayoutModel.SCHEMA_VERSION = SCHEMA_VERSION
HudLayoutModel.MIN_SCALE = MIN_SCALE
HudLayoutModel.MAX_SCALE = MAX_SCALE
HudLayoutModel.MIN_OPACITY = MIN_OPACITY
HudLayoutModel.MAX_OPACITY = MAX_OPACITY
HudLayoutModel.MIN_VISIBLE_OPACITY = MIN_VISIBLE_OPACITY
HudLayoutModel.SAFE_MARGIN_PX = SAFE_MARGIN_PX
HudLayoutModel.PRESET_ORDER = table.freeze(PRESET_ORDER)
HudLayoutModel.WIDGET_IDS = table.freeze(WIDGET_IDS)

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function usable(value: unknown, fallback: number): number
	return if isFinite(value) and (value :: number) > 0 then value :: number else fallback
end

-- The room a widget keeps above its content, in its own pixels.
function HudLayoutModel.lift(id: string): number
	return SIZES[id].lift
end

function HudLayoutModel.isPresetName(value: unknown): boolean
	return type(value) == "string" and PRESETS[value] ~= nil
end

function HudLayoutModel.clampScale(scale: unknown, fallback: number?): number
	return if isFinite(scale)
		then math.clamp(scale :: number, MIN_SCALE, MAX_SCALE)
		else fallback or 1
end

function HudLayoutModel.clampOpacity(opacity: unknown, essential: boolean?): number
	return if isFinite(opacity)
		then math.clamp(
			opacity :: number,
			if essential then MIN_VISIBLE_OPACITY else MIN_OPACITY,
			MAX_OPACITY
		)
		else MAX_OPACITY
end

-- How much a widget is scaled for this screen, with the player's HUD scale (1 is 100%) on top of the widget's own.
function HudLayoutModel.pixelScale(
	widget_: WidgetTransform,
	viewportWidth: number,
	viewportHeight: number,
	hudScale: number
): number
	local fit = math.clamp(math.min(viewportWidth / 1280, viewportHeight / 720), 0.6, 1.5)
	if widget_.touch then
		fit = math.max(fit, TOUCH_FIT)
	end
	return HudLayoutModel.clampScale(widget_.scale, 1) * fit * math.clamp(hudScale, 0.8, 1.2)
end

-- The widget with everything in range and its whole box on the screen, inside the safe margin.
function HudLayoutModel.clampToScreen(
	source: WidgetTransform,
	viewportWidth: unknown,
	viewportHeight: unknown,
	hudScale: number?
): WidgetTransform
	local vw, vh = usable(viewportWidth, 1920), usable(viewportHeight, 1080)
	local out = table.clone(source)
	out.scale = HudLayoutModel.clampScale(source.scale, 1)
	out.opacity = HudLayoutModel.clampOpacity(source.opacity, source.essential)
	out.anchorX = if isFinite(source.anchorX) then math.clamp(source.anchorX, 0, 1) else 0.5
	out.anchorY = if isFinite(source.anchorY) then math.clamp(source.anchorY, 0, 1) else 0.5
	out.visible = source.essential or source.visible
	local pixels = HudLayoutModel.pixelScale(out, vw, vh, hudScale or 1)
	local function along(share: number, anchor: number, size: number, room: number): number
		local at = if isFinite(share) then share else 0.5
		local least = SAFE_MARGIN_PX + anchor * size
		local most = room - SAFE_MARGIN_PX - (1 - anchor) * size
		return if least <= most then math.clamp(at * room, least, most) / room else 0.5
	end
	out.posX = along(source.posX, out.anchorX, source.width * pixels, vw)
	out.posY = along(source.posY, out.anchorY, source.height * pixels, vh)
	return out
end

local function copyOf(preset: string): { [string]: WidgetTransform }
	local widgets: { [string]: WidgetTransform } = {}
	for _, id in WIDGET_IDS do
		widgets[id] = table.clone(PRESETS[preset][id])
	end
	return widgets
end

function HudLayoutModel.new(presetName: PresetName?): LayoutState
	local chosen: PresetName = if presetName and PRESETS[presetName] then presetName else "Standard"
	return { version = SCHEMA_VERSION, preset = chosen, widgets = copyOf(chosen) }
end

-- The preset a device starts with (Shared/Device's class names).
function HudLayoutModel.presetFor(deviceClass: string): PresetName
	return if deviceClass == "Phone"
		then "Standard"
		elseif deviceClass == "Tablet" then "Tablet"
		else "Desktop"
end

function HudLayoutModel.resetWidgetToPreset(
	state: LayoutState,
	widgetId: string,
	presetName: PresetName?
): boolean
	local from: PresetName = if presetName and PRESETS[presetName] then presetName else state.preset
	local template = PRESETS[from][widgetId]
	if not template then
		return false
	end
	state.widgets[widgetId] = table.clone(template)
	return true
end

function HudLayoutModel.updateWidget(
	state: LayoutState,
	widgetId: string,
	patch: {
		posX: number?,
		posY: number?,
		scale: number?,
		opacity: number?,
		visible: boolean?,
	},
	viewportWidth: number,
	viewportHeight: number,
	hudScale: number?
): boolean
	local current = state.widgets[widgetId]
	if not current then
		return false
	end
	local updated: any = table.clone(current)
	for key, value in patch :: any do
		updated[key] = value
	end
	state.widgets[widgetId] =
		HudLayoutModel.clampToScreen(updated, viewportWidth, viewportHeight, hudScale)
	state.preset = "Custom"
	return true
end

function HudLayoutModel.serialize(state: LayoutState): SerializedLayout
	local widgets: { [string]: SerializedWidget } = {}
	for _, id in WIDGET_IDS do
		local w = state.widgets[id]
		widgets[id] = {
			ax = w.anchorX,
			ay = w.anchorY,
			px = w.posX,
			py = w.posY,
			s = HudLayoutModel.clampScale(w.scale, 1),
			o = HudLayoutModel.clampOpacity(w.opacity, w.essential),
			v = w.essential or w.visible,
		}
	end
	return { version = SCHEMA_VERSION, preset = state.preset, widgets = widgets }
end

-- A saved layout, or `fallback` and false when it is not one. Bad numbers in it become the preset's own.
function HudLayoutModel.deserialize(
	raw: unknown,
	viewportWidth: number?,
	viewportHeight: number?,
	fallback: PresetName?
): (LayoutState, boolean)
	local payload = raw :: { [string]: unknown }
	if
		type(raw) ~= "table"
		or payload.version ~= SCHEMA_VERSION
		or not HudLayoutModel.isPresetName(payload.preset)
		or type(payload.widgets) ~= "table"
	then
		return HudLayoutModel.new(fallback or "Standard"), false
	end
	local state = HudLayoutModel.new(payload.preset :: PresetName)
	local whole = true
	for _, id in WIDGET_IDS do
		local item = (payload.widgets :: { [string]: unknown })[id]
		if type(item) ~= "table" then
			whole = false
			continue
		end
		local entry = item :: { [string]: any }
		local own = state.widgets[id]
		local function number(value: unknown, else_: number): number
			return if isFinite(value) then value :: number else else_
		end
		own.anchorX = number(entry.ax, own.anchorX)
		own.anchorY = number(entry.ay, own.anchorY)
		own.posX = number(entry.px, own.posX)
		own.posY = number(entry.py, own.posY)
		own.scale = number(entry.s, own.scale)
		own.opacity = number(entry.o, own.opacity)
		if type(entry.v) == "boolean" then
			own.visible = entry.v
		end
		state.widgets[id] = HudLayoutModel.clampToScreen(own, viewportWidth, viewportHeight)
	end
	return state, whole
end

return table.freeze(HudLayoutModel)
