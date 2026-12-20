--!strict
--[[
	Pure client HUD layout model (Phase 01 Responsive HUD + Phase 02 Layout Editor foundation).
	Pure module: no Roblox APIs, safe to require under Lune.

	Supports:
	- 7 presets: Standard, ThreeFingerClaw, FourFingerClaw, Tablet, LeftHanded, Minimalist, Custom.
	- Per-widget anchor, normalized viewport position (0..1), base size (1080p reference px),
	  UIScale, opacity, and essential flag.
	- Safe screen-boundary clamping so essential controls never leave the visible viewport.
	- Reset single widget to preset & Reset All.
	- Validated round-trip serialization ready for Phase 03 saved layouts (DataStore / client prefs).

	Strictly presentation-only: zero auto-combos, zero macros, zero gameplay authority.
]]

export type PresetName =
	"Standard"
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
	| "Jump"

export type WidgetTransform = {
	anchorX: number,
	anchorY: number,
	posX: number, -- normalized 0..1 viewport X
	posY: number, -- normalized 0..1 viewport Y
	width: number, -- base width in px at scale 1.0
	height: number, -- base height in px at scale 1.0
	scale: number, -- UIScale multiplier [MIN_SCALE, MAX_SCALE]
	opacity: number, -- [MIN_OPACITY, MAX_OPACITY]
	visible: boolean,
	essential: boolean, -- if true, cannot be hidden or pushed off-screen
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

local SCHEMA_VERSION = 1
local MIN_SCALE = 0.65
local MAX_SCALE = 1.45
local MIN_OPACITY = 0.25
local MAX_OPACITY = 1.00
local MIN_VISIBLE_OPACITY = 0.35 -- essential controls stay clearly legible
local SAFE_MARGIN_PX = 8

local PRESET_ORDER: { PresetName } = {
	"Standard",
	"ThreeFingerClaw",
	"FourFingerClaw",
	"Tablet",
	"LeftHanded",
	"Minimalist",
	"Custom",
}

local PRESET_SET: { [string]: boolean } = {
	Standard = true,
	ThreeFingerClaw = true,
	FourFingerClaw = true,
	Tablet = true,
	LeftHanded = true,
	Minimalist = true,
	Custom = true,
}

-- Only legitimate existing actions + display clusters (zero macros / auto-combos).
local WIDGET_IDS: { WidgetId } = {
	"HealthHeader",
	"AbilityStack",
	"AwakeningMeter",
	"LightAttack",
	"Block",
	"Dash",
	"Jump",
}

local BASE_SIZES: { [string]: { w: number, h: number, essential: boolean } } = {
	HealthHeader = { w = 280, h = 68, essential = true },
	AbilityStack = { w = 156, h = 216, essential = true },
	AwakeningMeter = { w = 340, h = 38, essential = true },
	LightAttack = { w = 78, h = 78, essential = true },
	Block = { w = 64, h = 64, essential = true },
	Dash = { w = 64, h = 64, essential = true },
	Jump = { w = 68, h = 68, essential = true },
}

local function makeWidget(
	id: WidgetId,
	ax: number,
	ay: number,
	px: number,
	py: number,
	scale: number?,
	opacity: number?,
	visible: boolean?
): WidgetTransform
	local meta = BASE_SIZES[id]
	return {
		anchorX = ax,
		anchorY = ay,
		posX = px,
		posY = py,
		width = meta.w,
		height = meta.h,
		scale = scale or 1.0,
		opacity = opacity or 0.94,
		visible = if visible == nil then true else visible,
		essential = meta.essential,
	}
end

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function cloneWidget(w: WidgetTransform): WidgetTransform
	return {
		anchorX = w.anchorX,
		anchorY = w.anchorY,
		posX = w.posX,
		posY = w.posY,
		width = w.width,
		height = w.height,
		scale = w.scale,
		opacity = w.opacity,
		visible = w.visible,
		essential = w.essential,
	}
end

-- All 7 presets using normalized 0..1 coordinates anchored to screen edges/center.
local PRESETS: { [string]: { [string]: WidgetTransform } } = {
	-- Desktop & default reference matching Yosuel's combat HUD spec:
	-- top-right Inferno Brawler HP/state header, vertical right ability stack, bottom-center Awakening bar.
	Standard = {
		HealthHeader = makeWidget("HealthHeader", 1, 0, 0.985, 0.025, 1.0, 0.95, true),
		AbilityStack = makeWidget("AbilityStack", 1, 0.5, 0.985, 0.46, 1.0, 0.95, true),
		AwakeningMeter = makeWidget("AwakeningMeter", 0.5, 1, 0.50, 0.96, 1.0, 0.95, true),
		LightAttack = makeWidget("LightAttack", 1, 1, 0.87, 0.84, 0.92, 0.85, false),
		Block = makeWidget("Block", 1, 1, 0.78, 0.88, 0.90, 0.85, false),
		Dash = makeWidget("Dash", 1, 1, 0.78, 0.74, 0.90, 0.85, false),
		Jump = makeWidget("Jump", 1, 1, 0.95, 0.90, 0.92, 0.85, false),
	},

	-- Three-finger claw (mobile): right index handles Light/Block/Dash at upper-right; thumb hits Jump.
	ThreeFingerClaw = {
		HealthHeader = makeWidget("HealthHeader", 1, 0, 0.98, 0.03, 0.86, 0.94, true),
		AbilityStack = makeWidget("AbilityStack", 0, 0.5, 0.02, 0.44, 0.84, 0.92, true),
		AwakeningMeter = makeWidget("AwakeningMeter", 0.5, 1, 0.50, 0.97, 0.84, 0.94, true),
		LightAttack = makeWidget("LightAttack", 1, 0, 0.95, 0.24, 0.96, 0.90, true),
		Block = makeWidget("Block", 1, 0, 0.84, 0.26, 0.90, 0.88, true),
		Dash = makeWidget("Dash", 1, 1, 0.83, 0.82, 0.94, 0.90, true),
		Jump = makeWidget("Jump", 1, 1, 0.96, 0.86, 0.96, 0.90, true),
	},

	-- Four-finger claw (mobile): both top corners active for high-APM combat without thumb congestion.
	FourFingerClaw = {
		HealthHeader = makeWidget("HealthHeader", 0.5, 0, 0.50, 0.025, 0.84, 0.94, true),
		AbilityStack = makeWidget("AbilityStack", 0, 0.5, 0.02, 0.48, 0.80, 0.90, true),
		AwakeningMeter = makeWidget("AwakeningMeter", 0.5, 1, 0.50, 0.97, 0.82, 0.92, true),
		LightAttack = makeWidget("LightAttack", 1, 0, 0.96, 0.16, 0.92, 0.88, true),
		Block = makeWidget("Block", 0, 0, 0.04, 0.16, 0.90, 0.88, true),
		Dash = makeWidget("Dash", 1, 1, 0.84, 0.80, 0.90, 0.88, true),
		Jump = makeWidget("Jump", 1, 1, 0.96, 0.85, 0.92, 0.88, true),
	},

	-- Tablet: roomier spacing and slightly larger readable headers/bars.
	Tablet = {
		HealthHeader = makeWidget("HealthHeader", 1, 0, 0.98, 0.03, 1.08, 0.95, true),
		AbilityStack = makeWidget("AbilityStack", 1, 0.5, 0.98, 0.46, 1.04, 0.95, true),
		AwakeningMeter = makeWidget("AwakeningMeter", 0.5, 1, 0.50, 0.955, 1.06, 0.95, true),
		LightAttack = makeWidget("LightAttack", 1, 1, 0.86, 0.82, 1.05, 0.90, true),
		Block = makeWidget("Block", 1, 1, 0.77, 0.87, 1.00, 0.88, true),
		Dash = makeWidget("Dash", 1, 1, 0.77, 0.73, 1.00, 0.88, true),
		Jump = makeWidget("Jump", 1, 1, 0.95, 0.89, 1.05, 0.90, true),
	},

	-- Left-handed mirror: HP header top-left, ability stack left edge, action buttons lower-left.
	LeftHanded = {
		HealthHeader = makeWidget("HealthHeader", 0, 0, 0.015, 0.025, 1.0, 0.95, true),
		AbilityStack = makeWidget("AbilityStack", 0, 0.5, 0.015, 0.46, 1.0, 0.95, true),
		AwakeningMeter = makeWidget("AwakeningMeter", 0.5, 1, 0.50, 0.96, 1.0, 0.95, true),
		LightAttack = makeWidget("LightAttack", 0, 1, 0.13, 0.84, 0.92, 0.88, true),
		Block = makeWidget("Block", 0, 1, 0.22, 0.88, 0.90, 0.86, true),
		Dash = makeWidget("Dash", 0, 1, 0.22, 0.74, 0.90, 0.86, true),
		Jump = makeWidget("Jump", 0, 1, 0.05, 0.90, 0.92, 0.88, true),
	},

	-- Minimalist: compact, lower-opacity peripheral elements keeping maximum arena sightline open.
	Minimalist = {
		HealthHeader = makeWidget("HealthHeader", 1, 0, 0.985, 0.02, 0.84, 0.82, true),
		AbilityStack = makeWidget("AbilityStack", 1, 0.5, 0.985, 0.52, 0.80, 0.78, true),
		AwakeningMeter = makeWidget("AwakeningMeter", 0.5, 1, 0.50, 0.975, 0.82, 0.82, true),
		LightAttack = makeWidget("LightAttack", 1, 1, 0.88, 0.86, 0.82, 0.72, false),
		Block = makeWidget("Block", 1, 1, 0.80, 0.89, 0.80, 0.72, false),
		Dash = makeWidget("Dash", 1, 1, 0.80, 0.77, 0.80, 0.72, false),
		Jump = makeWidget("Jump", 1, 1, 0.95, 0.91, 0.82, 0.72, false),
	},

	-- Custom starts from Standard and captures user edits without mutating Standard.
	Custom = {
		HealthHeader = makeWidget("HealthHeader", 1, 0, 0.985, 0.025, 1.0, 0.95, true),
		AbilityStack = makeWidget("AbilityStack", 1, 0.5, 0.985, 0.46, 1.0, 0.95, true),
		AwakeningMeter = makeWidget("AwakeningMeter", 0.5, 1, 0.50, 0.96, 1.0, 0.95, true),
		LightAttack = makeWidget("LightAttack", 1, 1, 0.87, 0.84, 0.92, 0.85, false),
		Block = makeWidget("Block", 1, 1, 0.78, 0.88, 0.90, 0.85, false),
		Dash = makeWidget("Dash", 1, 1, 0.78, 0.74, 0.90, 0.85, false),
		Jump = makeWidget("Jump", 1, 1, 0.95, 0.90, 0.92, 0.85, false),
	},
}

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

function HudLayoutModel.isPresetName(value: unknown): boolean
	return type(value) == "string" and PRESET_SET[value] == true
end

function HudLayoutModel.clampScale(scale: unknown, fallback: number?): number
	if not isFinite(scale) then
		return fallback or 1.0
	end
	return math.clamp(scale :: number, MIN_SCALE, MAX_SCALE)
end

function HudLayoutModel.clampOpacity(opacity: unknown, essential: boolean?): number
	local minOp = if essential then MIN_VISIBLE_OPACITY else MIN_OPACITY
	if not isFinite(opacity) then
		return MAX_OPACITY
	end
	return math.clamp(opacity :: number, minOp, MAX_OPACITY)
end

-- Clamp normalized (posX, posY) so the scaled widget box stays fully within the viewport minus safe margin.
function HudLayoutModel.clampToScreen(
	widget: WidgetTransform,
	viewportWidth: unknown,
	viewportHeight: unknown
): WidgetTransform
	local vw = if isFinite(viewportWidth) and (viewportWidth :: number) > 0
		then viewportWidth :: number
		else 1920
	local vh = if isFinite(viewportHeight) and (viewportHeight :: number) > 0
		then viewportHeight :: number
		else 1080

	local scale = HudLayoutModel.clampScale(widget.scale, 1.0)
	local opacity = HudLayoutModel.clampOpacity(widget.opacity, widget.essential)
	local ax = if isFinite(widget.anchorX) then math.clamp(widget.anchorX, 0, 1) else 0.5
	local ay = if isFinite(widget.anchorY) then math.clamp(widget.anchorY, 0, 1) else 0.5
	local px = if isFinite(widget.posX) then widget.posX else 0.5
	local py = if isFinite(widget.posY) then widget.posY else 0.5

	local scaledW = widget.width * scale
	local scaledH = widget.height * scale

	-- Pixel-space bounds for the anchor point so [left >= margin, right <= vw - margin].
	local minXpx = SAFE_MARGIN_PX + ax * scaledW
	local maxXpx = (vw - SAFE_MARGIN_PX) - (1 - ax) * scaledW
	local minYpx = SAFE_MARGIN_PX + ay * scaledH
	local maxYpx = (vh - SAFE_MARGIN_PX) - (1 - ay) * scaledH

	local clampedX = if minXpx <= maxXpx then math.clamp(px * vw, minXpx, maxXpx) / vw else 0.5
	local clampedY = if minYpx <= maxYpx then math.clamp(py * vh, minYpx, maxYpx) / vh else 0.5

	return {
		anchorX = ax,
		anchorY = ay,
		posX = clampedX,
		posY = clampedY,
		width = widget.width,
		height = widget.height,
		scale = scale,
		opacity = opacity,
		visible = if widget.essential then true else widget.visible,
		essential = widget.essential,
	}
end

function HudLayoutModel.new(presetName: PresetName?): LayoutState
	local chosen: PresetName = if presetName and PRESET_SET[presetName]
		then presetName
		else "Standard"
	local template = PRESETS[chosen]
	local widgets: { [string]: WidgetTransform } = {}
	for _, id in WIDGET_IDS do
		widgets[id] = cloneWidget(template[id])
	end
	return {
		version = SCHEMA_VERSION,
		preset = chosen,
		widgets = widgets,
	}
end

function HudLayoutModel.applyPreset(_state: LayoutState, presetName: PresetName): LayoutState
	local chosen: PresetName = if PRESET_SET[presetName] then presetName else "Standard"
	local template = PRESETS[chosen]
	local widgets: { [string]: WidgetTransform } = {}
	for _, id in WIDGET_IDS do
		widgets[id] = cloneWidget(template[id])
	end
	return {
		version = SCHEMA_VERSION,
		preset = chosen,
		widgets = widgets,
	}
end

function HudLayoutModel.resetWidgetToPreset(
	state: LayoutState,
	widgetId: string,
	presetName: PresetName?
): boolean
	local targetPreset: PresetName = if presetName and PRESET_SET[presetName]
		then presetName
		else state.preset
	local template = PRESETS[targetPreset][widgetId]
	if not template then
		return false
	end
	state.widgets[widgetId] = cloneWidget(template)
	return true
end

function HudLayoutModel.resetAll(state: LayoutState, presetName: PresetName?): LayoutState
	return HudLayoutModel.applyPreset(state, presetName or "Standard")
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
	viewportHeight: number
): boolean
	local current = state.widgets[widgetId]
	if not current then
		return false
	end
	local updated: WidgetTransform = {
		anchorX = current.anchorX,
		anchorY = current.anchorY,
		posX = if patch.posX ~= nil then patch.posX else current.posX,
		posY = if patch.posY ~= nil then patch.posY else current.posY,
		width = current.width,
		height = current.height,
		scale = if patch.scale ~= nil then patch.scale else current.scale,
		opacity = if patch.opacity ~= nil then patch.opacity else current.opacity,
		visible = if patch.visible ~= nil then patch.visible else current.visible,
		essential = current.essential,
	}
	state.widgets[widgetId] = HudLayoutModel.clampToScreen(updated, viewportWidth, viewportHeight)
	state.preset = "Custom"
	return true
end

-- Compact validated payload ready for Phase 03 saved layouts (DataStore / client settings).
function HudLayoutModel.serialize(state: LayoutState): SerializedLayout
	local outWidgets: { [string]: SerializedWidget } = {}
	for _, id in WIDGET_IDS do
		local w = state.widgets[id] or PRESETS["Standard"][id]
		outWidgets[id] = {
			ax = w.anchorX,
			ay = w.anchorY,
			px = w.posX,
			py = w.posY,
			s = HudLayoutModel.clampScale(w.scale, 1.0),
			o = HudLayoutModel.clampOpacity(w.opacity, w.essential),
			v = if w.essential then true else w.visible,
		}
	end
	return {
		version = SCHEMA_VERSION,
		preset = state.preset,
		widgets = outWidgets,
	}
end

-- Safely restores a serialized layout; malformed inputs fall back cleanly to Standard preset.
function HudLayoutModel.deserialize(
	raw: unknown,
	viewportWidth: number?,
	viewportHeight: number?
): (LayoutState, boolean)
	if type(raw) ~= "table" then
		return HudLayoutModel.new("Standard"), false
	end
	local payload = raw :: { [string]: unknown }
	if payload.version ~= SCHEMA_VERSION then
		return HudLayoutModel.new("Standard"), false
	end
	local rawPreset = payload.preset
	local matchedPreset: PresetName? = if rawPreset == "Standard"
		then "Standard"
		elseif rawPreset == "ThreeFingerClaw" then "ThreeFingerClaw"
		elseif rawPreset == "FourFingerClaw" then "FourFingerClaw"
		elseif rawPreset == "Tablet" then "Tablet"
		elseif rawPreset == "LeftHanded" then "LeftHanded"
		elseif rawPreset == "Minimalist" then "Minimalist"
		elseif rawPreset == "Custom" then "Custom"
		else nil
	if matchedPreset == nil then
		return HudLayoutModel.new("Standard"), false
	end
	local rawWidgets = payload.widgets
	if type(rawWidgets) ~= "table" then
		return HudLayoutModel.new("Standard"), false
	end

	local state = HudLayoutModel.new(matchedPreset)
	local widgetMap = rawWidgets :: { [string]: unknown }
	local allValid = true

	for _, id in WIDGET_IDS do
		local item = widgetMap[id]
		if type(item) == "table" then
			local entry = item :: { [string]: unknown }
			local base = state.widgets[id]
			local candidate: WidgetTransform = {
				anchorX = if isFinite(entry.ax) then entry.ax :: number else base.anchorX,
				anchorY = if isFinite(entry.ay) then entry.ay :: number else base.anchorY,
				posX = if isFinite(entry.px) then entry.px :: number else base.posX,
				posY = if isFinite(entry.py) then entry.py :: number else base.posY,
				width = base.width,
				height = base.height,
				scale = if isFinite(entry.s) then entry.s :: number else base.scale,
				opacity = if isFinite(entry.o) then entry.o :: number else base.opacity,
				visible = if type(entry.v) == "boolean" then entry.v else base.visible,
				essential = base.essential,
			}
			state.widgets[id] =
				HudLayoutModel.clampToScreen(candidate, viewportWidth, viewportHeight)
		else
			allValid = false
		end
	end

	return state, allValid
end

return table.freeze(HudLayoutModel)
