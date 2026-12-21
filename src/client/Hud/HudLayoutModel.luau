--!strict
--[[
	Pure client HUD layout model (Phase 01 Responsive HUD + Phase 02 Layout Editor foundation).
	Pure module: no Roblox APIs, safe to require under Lune.

	Supports:
	- 8 presets: Desktop, Standard, ThreeFingerClaw, FourFingerClaw, Tablet, LeftHanded, Minimalist, Custom.
	- Per-widget anchor, normalized viewport position (0..1), base size (1080p reference px),
	  UIScale, opacity, visibility (non-essential widgets can be hidden/restored), and essential flag.
	- Safe screen-boundary clamping so essential controls never leave the visible viewport.
	- 1-to-1 customizable keybind labels for legitimate existing actions (zero macros/auto-combos).
	- Reset single widget to preset, Reset All, and Reset Keybinds.
	- Validated round-trip serialization ready for Phase 03 saved layouts (DataStore / client prefs).

	Strictly presentation-only: zero auto-combos, zero macros, zero gameplay authority.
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

export type KeybindAction =
	"LightAttack"
	| "Block"
	| "Dash"
	| "Ability1"
	| "Ability2"
	| "Ability3"
	| "Awaken"
	| "Charge"

export type WidgetId =
	"HealthHeader"
	| "AbilityStack"
	| "AwakeningMeter"
	| "EnergyBar"
	| "LightAttack"
	| "Block"
	| "Dash"
	| "Charge"
	| "HitCounter"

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
	-- Keeps to the ability strip while that is a row on the lower half of the screen: the meters stand on it, and
	-- the health display steps above it when the screen is too narrow to sit beside it.
	docked: boolean?,
}

export type LayoutState = {
	version: number,
	preset: PresetName,
	base: PresetName?, -- the preset last picked, kept while edits make the layout Custom
	widgets: { [string]: WidgetTransform },
	keybinds: { [string]: string },
}

export type SerializedWidget = {
	ax: number,
	ay: number,
	px: number,
	py: number,
	s: number,
	o: number,
	v: boolean,
	-- The widget's box: a preset may give it its own (the ability tiles' row, column or block).
	w: number?,
	h: number?,
}

export type SerializedLayout = {
	version: number,
	preset: string,
	b: string?,
	widgets: { [string]: SerializedWidget },
	kb: { [string]: string },
}

local SCHEMA_VERSION = 1
local MIN_SCALE = 0.65
local MAX_SCALE = 1.45
local MIN_OPACITY = 0.25
local MAX_OPACITY = 1.00
local MIN_VISIBLE_OPACITY = 0.35 -- essential controls stay clearly legible
local SAFE_MARGIN_PX = 8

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

local PRESET_SET: { [string]: boolean } = {
	Desktop = true,
	Standard = true,
	ThreeFingerClaw = true,
	FourFingerClaw = true,
	Tablet = true,
	LeftHanded = true,
	Minimalist = true,
	Custom = true,
}

local WIDGET_IDS: { WidgetId } = {
	"HealthHeader",
	"AbilityStack",
	"AwakeningMeter",
	"EnergyBar",
	"LightAttack",
	"Block",
	"Dash",
	"Charge",
	"HitCounter",
}

local KEYBIND_ACTIONS: { KeybindAction } = {
	"LightAttack",
	"Block",
	"Dash",
	"Ability1",
	"Ability2",
	"Ability3",
	"Awaken",
	"Charge",
}

local DEFAULT_KEYBINDS: { [string]: string } = {
	LightAttack = "M1",
	Block = "F",
	Dash = "Q",
	Ability1 = "1",
	Ability2 = "2",
	Ability3 = "3",
	Awaken = "G",
	Charge = "R",
}

-- Core combat telemetry stays essential; optional touch action buttons may be hidden in LAYOUT editor.
local BASE_SIZES: { [string]: { w: number, h: number, essential: boolean } } = {
	-- Style, state, health bar, numbers, combo pips and the status chips, in one block.
	HealthHeader = { w = 340, h = 84, essential = true },
	-- A 2 x 2 block of tiles by default; a preset gives the hotbar row or the column its own size.
	AbilityStack = { w = 186, h = 152, essential = true },
	-- The meter and the energy bar sit side by side, meeting at the screen's center line.
	AwakeningMeter = { w = 180, h = 26, essential = true },
	EnergyBar = { w = 180, h = 26, essential = true },
	LightAttack = { w = 74, h = 74, essential = false },
	Block = { w = 60, h = 60, essential = false },
	Dash = { w = 60, h = 60, essential = false },
	Charge = { w = 60, h = 60, essential = false },
	-- The hit counter: the count of the local fighter's confirmed hits in a row, at the side of the view. Not
	-- essential, so a player can hide it.
	HitCounter = { w = 200, h = 84, essential = false },
}

-- The desktop presets' bottom line, as a share of the screen: a comfortable margin above the edge.
local DESKTOP_FLOOR = 0.976

local function makeWidget(
	id: WidgetId,
	ax: number,
	ay: number,
	px: number,
	py: number,
	scale: number?,
	opacity: number?,
	visible: boolean?,
	width: number?,
	height: number?,
	docked: boolean?
): WidgetTransform
	local meta = BASE_SIZES[id]
	return {
		anchorX = ax,
		anchorY = ay,
		posX = px,
		posY = py,
		width = width or meta.w,
		height = height or meta.h,
		scale = scale or 1.0,
		opacity = opacity or 0.94,
		visible = if visible == nil then true else visible,
		essential = meta.essential,
		docked = docked,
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
		docked = w.docked,
	}
end

-- All 8 presets using normalized 0..1 coordinates anchored to screen edges/center.
local PRESETS: { [string]: { [string]: WidgetTransform } } = {
	-- Desktop PC: health top-left, the abilities as a hotbar row at bottom center with the meters above it, the
	-- touch buttons hidden.
	Desktop = {
		-- Bottom left, level with the hotbar: the style, the health number and bar, its statuses, as one group.
		HealthHeader = makeWidget(
			"HealthHeader",
			0,
			1,
			0.0125,
			DESKTOP_FLOOR,
			1.0,
			0.96,
			true,
			300,
			96,
			true
		),
		-- The dock: the ability tiles at the bottom center; the energy rail (left of center) and the Awakening gauge
		-- (right of center) stand on them.
		AbilityStack = makeWidget(
			"AbilityStack",
			0.5,
			1,
			0.50,
			DESKTOP_FLOOR,
			1.0,
			0.96,
			true,
			408,
			96
		),
		AwakeningMeter = makeWidget(
			"AwakeningMeter",
			0,
			1,
			0.502,
			1,
			1.0,
			0.96,
			true,
			200,
			46,
			true
		),
		EnergyBar = makeWidget("EnergyBar", 1, 1, 0.498, 1, 1.0, 0.96, true, 200, 46, true),
		LightAttack = makeWidget("LightAttack", 1, 1, 0.87, 0.84, 0.92, 0.85, false),
		Block = makeWidget("Block", 1, 1, 0.78, 0.88, 0.90, 0.85, false),
		Dash = makeWidget("Dash", 1, 1, 0.78, 0.74, 0.90, 0.85, false),
		Charge = makeWidget("Charge", 1, 1, 0.95, 0.90, 0.92, 0.85, false),
		HitCounter = makeWidget("HitCounter", 1, 0.5, 0.985, 0.42, 1.0, 0.96, true),
	},

	-- The touch default and the reference: health top-left, the abilities in a column on the right, the meters
	-- bottom center.
	Standard = {
		HealthHeader = makeWidget("HealthHeader", 0, 0, 0.012, 0.025, 1.0, 0.95, true),
		AbilityStack = makeWidget("AbilityStack", 1, 0.5, 0.988, 0.48, 1.0, 0.95, true, 80, 338),
		AwakeningMeter = makeWidget("AwakeningMeter", 1, 0, 0.50, 0.91, 1.0, 0.95, true),
		EnergyBar = makeWidget("EnergyBar", 0, 0, 0.50, 0.91, 1.0, 0.95, true),
		LightAttack = makeWidget("LightAttack", 1, 1, 0.87, 0.84, 0.92, 0.85, false),
		Block = makeWidget("Block", 1, 1, 0.78, 0.88, 0.90, 0.85, false),
		Dash = makeWidget("Dash", 1, 1, 0.78, 0.74, 0.90, 0.85, false),
		Charge = makeWidget("Charge", 1, 1, 0.95, 0.90, 0.92, 0.85, false),
		HitCounter = makeWidget("HitCounter", 0, 0.5, 0.012, 0.42, 1.0, 0.95, true),
	},

	-- Three-finger claw (mobile): right index handles Light/Block/Charge at upper-right, the thumb Dash.
	ThreeFingerClaw = {
		HealthHeader = makeWidget("HealthHeader", 0, 0, 0.02, 0.03, 0.86, 0.94, true),
		AbilityStack = makeWidget("AbilityStack", 0, 0.5, 0.02, 0.5, 0.84, 0.92, true),
		AwakeningMeter = makeWidget("AwakeningMeter", 1, 0, 0.50, 0.91, 0.84, 0.94, true),
		EnergyBar = makeWidget("EnergyBar", 0, 0, 0.50, 0.91, 0.84, 0.94, true),
		LightAttack = makeWidget("LightAttack", 1, 0, 0.95, 0.24, 0.96, 0.90, true),
		Block = makeWidget("Block", 1, 0, 0.84, 0.26, 0.90, 0.88, true),
		Dash = makeWidget("Dash", 1, 1, 0.83, 0.82, 0.94, 0.90, true),
		Charge = makeWidget("Charge", 1, 0, 0.73, 0.28, 0.90, 0.88, true),
		HitCounter = makeWidget("HitCounter", 1, 0.5, 0.985, 0.56, 0.82, 0.92, true),
	},

	-- Four-finger claw (mobile): both top corners active for high-APM combat without thumb congestion.
	FourFingerClaw = {
		HealthHeader = makeWidget("HealthHeader", 0.5, 0, 0.50, 0.025, 0.84, 0.94, true),
		AbilityStack = makeWidget("AbilityStack", 0, 0.5, 0.02, 0.55, 0.80, 0.90, true),
		AwakeningMeter = makeWidget("AwakeningMeter", 1, 0, 0.50, 0.91, 0.82, 0.92, true),
		EnergyBar = makeWidget("EnergyBar", 0, 0, 0.50, 0.91, 0.82, 0.92, true),
		LightAttack = makeWidget("LightAttack", 1, 0, 0.96, 0.16, 0.92, 0.88, true),
		Block = makeWidget("Block", 0, 0, 0.04, 0.16, 0.90, 0.88, true),
		Dash = makeWidget("Dash", 1, 1, 0.84, 0.80, 0.90, 0.88, true),
		Charge = makeWidget("Charge", 0, 0, 0.13, 0.17, 0.90, 0.88, true),
		HitCounter = makeWidget("HitCounter", 1, 0.5, 0.985, 0.5, 0.8, 0.92, true),
	},

	-- Tablet: roomier spacing and slightly larger readable headers/bars.
	Tablet = {
		HealthHeader = makeWidget("HealthHeader", 0, 0, 0.02, 0.03, 1.08, 0.95, true),
		AbilityStack = makeWidget("AbilityStack", 1, 0.5, 0.98, 0.46, 1.04, 0.95, true),
		AwakeningMeter = makeWidget("AwakeningMeter", 1, 0, 0.50, 0.91, 1.06, 0.95, true),
		EnergyBar = makeWidget("EnergyBar", 0, 0, 0.50, 0.91, 1.06, 0.95, true),
		LightAttack = makeWidget("LightAttack", 1, 1, 0.86, 0.82, 1.05, 0.90, true),
		Block = makeWidget("Block", 1, 1, 0.77, 0.87, 1.00, 0.88, true),
		Dash = makeWidget("Dash", 1, 1, 0.77, 0.73, 1.00, 0.88, true),
		Charge = makeWidget("Charge", 1, 1, 0.68, 0.80, 1.00, 0.88, true),
		HitCounter = makeWidget("HitCounter", 0, 0.5, 0.02, 0.42, 1.0, 0.95, true),
	},

	-- Left-handed mirror: HP header top-left, ability stack left edge, action buttons lower-left.
	LeftHanded = {
		HealthHeader = makeWidget("HealthHeader", 1, 0, 0.985, 0.025, 1.0, 0.95, true),
		AbilityStack = makeWidget("AbilityStack", 0, 0, 0.015, 0.17, 1.0, 0.95, true),
		AwakeningMeter = makeWidget("AwakeningMeter", 1, 0, 0.50, 0.91, 1.0, 0.95, true),
		EnergyBar = makeWidget("EnergyBar", 0, 0, 0.50, 0.91, 1.0, 0.95, true),
		LightAttack = makeWidget("LightAttack", 0, 0, 0.02, 0.58, 0.92, 0.88, true),
		Block = makeWidget("Block", 0, 0, 0.13, 0.58, 0.90, 0.86, true),
		Dash = makeWidget("Dash", 0, 0, 0.02, 0.80, 0.90, 0.86, true),
		Charge = makeWidget("Charge", 0, 0, 0.13, 0.80, 0.90, 0.86, true),
		HitCounter = makeWidget("HitCounter", 1, 0.5, 0.985, 0.42, 1.0, 0.95, true),
	},

	-- Minimalist: compact, lower-opacity peripheral elements keeping maximum arena sightline open.
	Minimalist = {
		HealthHeader = makeWidget("HealthHeader", 0, 0, 0.012, 0.02, 0.84, 0.82, true),
		AbilityStack = makeWidget(
			"AbilityStack",
			0.5,
			1,
			0.50,
			DESKTOP_FLOOR,
			0.84,
			0.8,
			true,
			408,
			96
		),
		AwakeningMeter = makeWidget(
			"AwakeningMeter",
			0,
			1,
			0.502,
			1,
			0.84,
			0.82,
			true,
			200,
			46,
			true
		),
		EnergyBar = makeWidget("EnergyBar", 1, 1, 0.498, 1, 0.84, 0.82, true, 200, 46, true),
		LightAttack = makeWidget("LightAttack", 1, 1, 0.88, 0.86, 0.82, 0.72, false),
		Block = makeWidget("Block", 1, 1, 0.80, 0.89, 0.80, 0.72, false),
		Dash = makeWidget("Dash", 1, 1, 0.80, 0.77, 0.80, 0.72, false),
		Charge = makeWidget("Charge", 1, 1, 0.95, 0.91, 0.80, 0.72, false),
		HitCounter = makeWidget("HitCounter", 1, 0.5, 0.985, 0.42, 0.84, 0.82, true),
	},

	-- Custom starts from Standard and captures user edits without mutating Standard.
	Custom = {
		HealthHeader = makeWidget("HealthHeader", 0, 0, 0.012, 0.025, 1.0, 0.95, true),
		AbilityStack = makeWidget("AbilityStack", 1, 0.5, 0.988, 0.48, 1.0, 0.95, true, 80, 338),
		AwakeningMeter = makeWidget("AwakeningMeter", 1, 0, 0.50, 0.91, 1.0, 0.95, true),
		EnergyBar = makeWidget("EnergyBar", 0, 0, 0.50, 0.91, 1.0, 0.95, true),
		LightAttack = makeWidget("LightAttack", 1, 1, 0.87, 0.84, 0.92, 0.85, false),
		Block = makeWidget("Block", 1, 1, 0.78, 0.88, 0.90, 0.85, false),
		Dash = makeWidget("Dash", 1, 1, 0.78, 0.74, 0.90, 0.85, false),
		Charge = makeWidget("Charge", 1, 1, 0.95, 0.90, 0.92, 0.85, false),
		HitCounter = makeWidget("HitCounter", 0, 0.5, 0.012, 0.42, 1.0, 0.95, true),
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
HudLayoutModel.KEYBIND_ACTIONS = table.freeze(KEYBIND_ACTIONS)
HudLayoutModel.DEFAULT_KEYBINDS = table.freeze(DEFAULT_KEYBINDS)

local function cloneKeybinds(source: { [string]: string }?): { [string]: string }
	local out: { [string]: string } = {}
	for _, action in KEYBIND_ACTIONS do
		local raw = source and source[action]
		out[action] = if type(raw) == "string" and raw ~= "" then raw else DEFAULT_KEYBINDS[action]
	end
	return out
end

-- Sanitizes a 1-to-1 keybind label (1..6 uppercase alphanumeric chars). Returns nil if invalid.
function HudLayoutModel.sanitizeKeybindLabel(raw: unknown): string?
	if type(raw) ~= "string" then
		return nil
	end
	local trimmed = string.upper(string.match(raw, "^%s*(.-)%s*$") or "")
	if #trimmed < 1 or #trimmed > 6 then
		return nil
	end
	if string.match(trimmed, "^[A-Z0-9]+$") == nil then
		return nil
	end
	return trimmed
end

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

-- The shorter side, in pixels, from which the Tablet preset fits (the same number as Config/Device.tabletMinShortSide;
-- tests/HudLayoutModel.spec compares them): below it the preset's pixel sizes do not fit the screen.
HudLayoutModel.TABLET_MIN_SHORT_SIDE = 600

-- Whether a preset fits a screen of this size. Only the Tablet one is bound to a size.
function HudLayoutModel.presetFits(
	name: string,
	viewportWidth: number,
	viewportHeight: number
): boolean
	return name ~= "Tablet"
		or math.min(viewportWidth, viewportHeight) >= HudLayoutModel.TABLET_MIN_SHORT_SIDE
end

-- The smallest landscape screen the presets are laid out for (a phone's usable area); tests/HudLayoutModel.spec checks
-- them there and at the smaller sizes of the smallest phones.
local FIT_WIDTH = 733
local FIT_HEIGHT = 391

local function screenSize(viewportWidth: unknown, viewportHeight: unknown): (number, number)
	local vw = if isFinite(viewportWidth) and (viewportWidth :: number) > 0
		then viewportWidth :: number
		else 1920
	local vh = if isFinite(viewportHeight) and (viewportHeight :: number) > 0
		then viewportHeight :: number
		else 1080
	return vw, vh
end

local function fitFor(vw: number, vh: number): number
	return math.min(1, vw / FIT_WIDTH, vh / FIT_HEIGHT)
end

-- Clamp normalized (posX, posY) so the scaled widget box stays fully within the viewport minus safe margin.
function HudLayoutModel.clampToScreen(
	widget: WidgetTransform,
	viewportWidth: unknown,
	viewportHeight: unknown
): WidgetTransform
	local vw, vh = screenSize(viewportWidth, viewportHeight)

	-- The presets are laid out for a screen of at least FIT_WIDTH x FIT_HEIGHT; on a smaller one (the smallest phones,
	-- held sideways) every widget shrinks by the same factor, so the positions, which are fractions of the screen, keep
	-- their gaps. The stored scale stays what the player chose; only what is drawn is fitted.
	local fit = fitFor(vw, vh)
	-- And never drawn larger than the screen: a widget the player scaled up on a small screen would hide part of
	-- itself (the strip's AWAKEN button is at its end).
	local scale = math.max(
		0,
		math.min(
			HudLayoutModel.clampScale(widget.scale, 1.0) * fit,
			(vw - 2 * SAFE_MARGIN_PX) / widget.width,
			(vh - 2 * SAFE_MARGIN_PX) / widget.height
		)
	)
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

	-- A widget wider (or taller) than the screen cannot sit inside the margins: center it, so it overflows evenly on
	-- both sides, whatever its anchor (an anchor at the edge would push it all off one side).
	local clampedX = if minXpx <= maxXpx
		then math.clamp(px * vw, minXpx, maxXpx) / vw
		else ((vw - scaledW) / 2 + ax * scaledW) / vw
	local clampedY = if minYpx <= maxYpx
		then math.clamp(py * vh, minYpx, maxYpx) / vh
		else ((vh - scaledH) / 2 + ay * scaledH) / vh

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

-- The strip is a hotbar row (the shape AbilityTileModel.strip draws as one), not a column or a 2 x 2 block.
local function isRow(strip: WidgetTransform): boolean
	return strip.width >= 4 * strip.height
end

-- Where `id` is drawn on this screen. A docked meter stands on the ability strip's drawn top edge, whatever size the
-- player made the strip and however the screen was resized; with the strip moved to the upper half, or laid out as a
-- column (another preset's), it keeps its own place.
function HudLayoutModel.place(
	state: LayoutState,
	id: string,
	viewportWidth: unknown,
	viewportHeight: unknown
): WidgetTransform
	local widget = state.widgets[id]
	local placed = HudLayoutModel.clampToScreen(widget, viewportWidth, viewportHeight)
	local strip = state.widgets.AbilityStack
	if widget.docked and strip and isRow(strip) then
		local vw, vh = screenSize(viewportWidth, viewportHeight)
		local drawn = HudLayoutModel.clampToScreen(strip, vw, vh)
		local height = drawn.height * drawn.scale
		local top = drawn.posY * vh - drawn.anchorY * height
		local bottom = top + height
		if top + height / 2 > vh / 2 then
			local ownWidth, ownHeight = placed.width * placed.scale, placed.height * placed.scale
			local below = (1 - placed.anchorY) * ownHeight
			if id ~= "HealthHeader" then
				placed.posY = (top - below) / vh
			else
				local left = placed.posX * vw - placed.anchorX * ownWidth
				local stripLeft = drawn.posX * vw - drawn.anchorX * drawn.width * drawn.scale
				-- The dock as drawn: the strip and whatever stands on it, each at its own size.
				local dockLeft, dockTop = stripLeft, top
				local dockRight = stripLeft + drawn.width * drawn.scale
				for _, name in { "EnergyBar", "AwakeningMeter" } do
					local other = state.widgets[name]
					if other.docked and other.visible then
						local meter = HudLayoutModel.clampToScreen(other, vw, vh)
						local meterWidth = meter.width * meter.scale
						local meterLeft = meter.posX * vw - meter.anchorX * meterWidth
						dockLeft = math.min(dockLeft, meterLeft)
						dockRight = math.max(dockRight, meterLeft + meterWidth)
						dockTop = math.min(dockTop, top - meter.height * meter.scale)
					end
				end
				local own = placed.posY * vh - placed.anchorY * ownHeight
				local overlaps = left < dockRight
					and left + ownWidth > dockLeft
					and own < bottom
					and own + ownHeight > dockTop
				-- With no room above the dock (a dock the player dragged up), health keeps its own place.
				if overlaps and dockTop - ownHeight >= HudLayoutModel.SAFE_MARGIN_PX then
					placed.posY = (dockTop - below) / vh
				end
			end
		end
	end
	return placed
end

-- The screen y a `width` x `height` notice centered across the screen ends at: the lowest free space above the dock
-- (or the bottom margin), clear of every widget under that stretch; never so high that the notice leaves the screen.
-- shortcut: with no free space at all (a crowded custom layout, some touch presets on a small phone) it stops at the top
-- margin and covers what is there for its two seconds.
function HudLayoutModel.noticeBottom(
	state: LayoutState,
	viewportWidth: unknown,
	viewportHeight: unknown,
	width: number,
	height: number
): number
	local vw, vh = screenSize(viewportWidth, viewportHeight)
	local margin = HudLayoutModel.SAFE_MARGIN_PX
	local left, right = (vw - width) / 2, (vw + width) / 2
	local lowest = vh - margin
	local overDock = lowest
	-- The top and bottom of every widget under the notice.
	local spans: { { number } } = {}
	for id, widget in state.widgets do
		if widget.visible then
			local placed = HudLayoutModel.place(state, id, vw, vh)
			local ownWidth, ownHeight = placed.width * placed.scale, placed.height * placed.scale
			local x = placed.posX * vw - placed.anchorX * ownWidth
			local y = placed.posY * vh - placed.anchorY * ownHeight
			if x < right and x + ownWidth > left then
				table.insert(spans, { y, y + ownHeight })
				-- A column of tiles at the side is not the dock: only the meters and a hotbar row are.
				local dock = id == "EnergyBar"
					or id == "AwakeningMeter"
					or (id == "AbilityStack" and isRow(widget))
				-- A notice belongs over the dock, not in the margin under it.
				if dock and y + ownHeight / 2 > vh / 2 then
					overDock = math.min(overDock, y - margin)
				end
			end
		end
	end
	-- Up from `bottom` past whatever is in the way (it only ever rises, so this ends); nil when that leaves the screen.
	local function climb(bottom: number): number?
		local moved = true
		while moved do
			moved = false
			for _, span in spans do
				if span[1] < bottom and span[2] > bottom - height then
					bottom = span[1] - margin
					moved = true
				end
			end
		end
		return if bottom - height >= margin then bottom else nil
	end
	-- Over the dock, else any free space, else the top margin.
	return climb(overDock) or climb(lowest) or margin + height
end

-- What a layout keeps: the position clamped onto this screen, and the scale the player chose. The fit to a small screen
-- (clampToScreen) is applied when drawing only; keeping it here would apply it again at every edit and every draw.
local function clampForStorage(
	widget: WidgetTransform,
	viewportWidth: unknown,
	viewportHeight: unknown
): WidgetTransform
	local clamped = HudLayoutModel.clampToScreen(widget, viewportWidth, viewportHeight)
	clamped.docked = widget.docked
	clamped.scale = HudLayoutModel.clampScale(widget.scale, 1.0)
	return clamped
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
		base = if chosen ~= "Custom" then chosen else nil,
		widgets = widgets,
		keybinds = cloneKeybinds(nil),
	}
end

function HudLayoutModel.applyPreset(state: LayoutState, presetName: PresetName): LayoutState
	local chosen: PresetName = if PRESET_SET[presetName] then presetName else "Standard"
	local template = PRESETS[chosen]
	local widgets: { [string]: WidgetTransform } = {}
	for _, id in WIDGET_IDS do
		widgets[id] = cloneWidget(template[id])
	end
	return {
		version = SCHEMA_VERSION,
		preset = chosen,
		base = if chosen ~= "Custom" then chosen else nil,
		widgets = widgets,
		keybinds = cloneKeybinds(state.keybinds),
	}
end

function HudLayoutModel.setKeybind(state: LayoutState, action: string, label: unknown): boolean
	if DEFAULT_KEYBINDS[action] == nil then
		return false
	end
	local clean = HudLayoutModel.sanitizeKeybindLabel(label)
	if not clean then
		return false
	end
	state.keybinds[action] = clean
	return true
end

function HudLayoutModel.resetKeybinds(state: LayoutState)
	state.keybinds = cloneKeybinds(nil)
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
	-- A meter that stands on a row has no place beside a column or a block: give it the one of the preset picked, else it
	-- lands on the other meter.
	local strip = state.widgets.AbilityStack
	local base = state.base
	if template.docked and not isRow(strip) and base then
		targetPreset = base :: PresetName
		template = PRESETS[base][widgetId]
	end
	state.widgets[widgetId] = cloneWidget(template)
	-- One widget from another preset makes a mixed layout, which is no longer either preset.
	if targetPreset ~= state.preset then
		state.preset = "Custom"
	end
	return true
end

function HudLayoutModel.resetAll(_state: LayoutState, presetName: PresetName?): LayoutState
	local nextState = HudLayoutModel.new(presetName or "Standard")
	return nextState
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
		-- A height the player chose (a drag gives one, from where the widget was drawn) takes it off the dock.
		docked = if patch.posY == nil then current.docked else nil,
	}
	local stored = clampForStorage(updated, viewportWidth, viewportHeight)
	-- A widget pinned to the top or bottom edge stays pinned: keeping this screen's margin would leave the dock
	-- floating on a taller one.
	if patch.posY == nil and (current.posY == 0 or current.posY == 1) then
		stored.posY = current.posY
	end
	stored.docked = updated.docked
	state.widgets[widgetId] = stored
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
			w = w.width,
			h = w.height,
			d = w.docked,
		}
	end
	return {
		version = SCHEMA_VERSION,
		preset = state.preset,
		b = state.base,
		widgets = outWidgets,
		kb = cloneKeybinds(state.keybinds),
	}
end

-- Whether `width` x `height` is a box some preset gives widget `id`: a stored box is restored only then, so a saved
-- layout cannot make a widget any size it likes.
local function knownBox(id: string, width: unknown, height: unknown): WidgetTransform?
	for _, preset in PRESETS do
		local widget = preset[id]
		if widget and widget.width == width and widget.height == height then
			return widget
		end
	end
	return nil
end

-- A stored dock is restored only for a widget some preset docks.
local function knownDock(id: string, docked: unknown): boolean?
	for _, preset in PRESETS do
		local widget = preset[id]
		if docked == true and widget and widget.docked then
			return true
		end
	end
	return nil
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
	local matchedPreset: PresetName? = if rawPreset == "Desktop"
		then "Desktop"
		elseif rawPreset == "Standard" then "Standard"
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
			local box = knownBox(id, entry.w, entry.h)
			local candidate: WidgetTransform = {
				anchorX = if isFinite(entry.ax) then entry.ax :: number else base.anchorX,
				anchorY = if isFinite(entry.ay) then entry.ay :: number else base.anchorY,
				posX = if isFinite(entry.px) then entry.px :: number else base.posX,
				posY = if isFinite(entry.py) then entry.py :: number else base.posY,
				width = if box then box.width else base.width,
				height = if box then box.height else base.height,
				docked = knownDock(id, entry.d),
				scale = if isFinite(entry.s) then entry.s :: number else base.scale,
				opacity = if isFinite(entry.o) then entry.o :: number else base.opacity,
				visible = if type(entry.v) == "boolean" then entry.v else base.visible,
				essential = base.essential,
			}
			state.widgets[id] = clampForStorage(candidate, viewportWidth, viewportHeight)
		else
			allValid = false
		end
	end

	if type(payload.kb) == "table" then
		local rawKb = payload.kb :: { [string]: unknown }
		for _, action in KEYBIND_ACTIONS do
			local clean = HudLayoutModel.sanitizeKeybindLabel(rawKb[action])
			if clean then
				state.keybinds[action] = clean
			end
		end
	end

	if payload.b ~= "Custom" and HudLayoutModel.isPresetName(payload.b) then
		state.base = payload.b :: PresetName
	end

	return state, allValid
end

return table.freeze(HudLayoutModel)
