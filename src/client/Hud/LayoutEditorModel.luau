--!strict
--[[
	What the layout editor (Hud/Widgets/LayoutEditor) decides, without a screen: where a dragged widget lands, how far
	a step moves scale and opacity, which presets the buttons offer, what a reset goes back to, and where the editor's
	own chip sits so it never covers a widget. Every change goes through HudLayoutModel, so the clamp that keeps a
	widget on the screen and the floor that keeps an essential widget visible apply to every edit. Pure: no Roblox APIs.
]]

local HudLayoutModel = require("./HudLayoutModel")

export type Rect = { l: number, t: number, r: number, b: number }

local SCALE_STEP = 0.05
local OPACITY_STEP = 0.05

-- The chip is a small button; its distance from the screen edge matches the widgets' safe margin plus a hair.
local CHIP_WIDTH = 60
local CHIP_HEIGHT = 24
local CHIP_MARGIN = 10

-- "Custom" is what an edit turns the layout into, not a layout to pick: applying it would only be Standard renamed.
local presetButtons: { HudLayoutModel.PresetName } = {}
for _, name in HudLayoutModel.PRESET_ORDER do
	if name ~= "Custom" then
		table.insert(presetButtons, name)
	end
end

local LayoutEditorModel = {}

LayoutEditorModel.SCALE_STEP = SCALE_STEP
LayoutEditorModel.OPACITY_STEP = OPACITY_STEP
LayoutEditorModel.CHIP_WIDTH = CHIP_WIDTH
LayoutEditorModel.CHIP_HEIGHT = CHIP_HEIGHT
LayoutEditorModel.PRESET_BUTTONS = table.freeze(presetButtons)

local function isFinite(value: number): boolean
	return value == value and math.abs(value) ~= math.huge
end

local function overlapArea(a: Rect, b: Rect): number
	local width = math.min(a.r, b.r) - math.max(a.l, b.l)
	local height = math.min(a.b, b.b) - math.max(a.t, b.t)
	return if width > 0 and height > 0 then width * height else 0
end

-- Move a widget to where it was grabbed plus the pointer's travel in pixels. The model clamps the result onto the
-- screen. A pointer position that is not a number leaves the widget where it is (the model would send it to the
-- middle of the screen). Returns whether the widget moved.
function LayoutEditorModel.drag(
	state: HudLayoutModel.LayoutState,
	id: string,
	startX: number,
	startY: number,
	deltaX: number,
	deltaY: number,
	viewportWidth: number,
	viewportHeight: number
): boolean
	if
		not (isFinite(startX) and isFinite(startY) and isFinite(deltaX) and isFinite(deltaY))
		or not (viewportWidth > 0 and viewportHeight > 0)
	then
		return false
	end
	return HudLayoutModel.updateWidget(state, id, {
		posX = startX + deltaX / viewportWidth,
		posY = startY + deltaY / viewportHeight,
	}, viewportWidth, viewportHeight)
end

-- `direction` is 1 (bigger) or -1 (smaller). The model's clamp sets the limits.
function LayoutEditorModel.stepScale(
	state: HudLayoutModel.LayoutState,
	id: string,
	direction: number,
	viewportWidth: number,
	viewportHeight: number
): boolean
	local widget = state.widgets[id]
	if not widget or (direction ~= 1 and direction ~= -1) then
		return false
	end
	local patch = { scale = widget.scale + direction * SCALE_STEP }
	return HudLayoutModel.updateWidget(state, id, patch, viewportWidth, viewportHeight)
end

-- `direction` is 1 (more opaque) or -1. The model keeps an essential widget above its legibility floor.
function LayoutEditorModel.stepOpacity(
	state: HudLayoutModel.LayoutState,
	id: string,
	direction: number,
	viewportWidth: number,
	viewportHeight: number
): boolean
	local widget = state.widgets[id]
	if not widget or (direction ~= 1 and direction ~= -1) then
		return false
	end
	local patch = { opacity = widget.opacity + direction * OPACITY_STEP }
	return HudLayoutModel.updateWidget(state, id, patch, viewportWidth, viewportHeight)
end

-- Hide a shown widget or show a hidden one. An essential widget (health, abilities, meters) cannot be hidden.
function LayoutEditorModel.toggleVisible(
	state: HudLayoutModel.LayoutState,
	id: string,
	viewportWidth: number,
	viewportHeight: number
): boolean
	local widget = state.widgets[id]
	if not widget or widget.essential then
		return false
	end
	local patch = { visible = not widget.visible }
	return HudLayoutModel.updateWidget(state, id, patch, viewportWidth, viewportHeight)
end

-- A whole new layout for a preset button, or nil for a name the buttons do not offer.
-- Whether the button for a preset is offered on a screen of this size (a Tablet layout does not fit a phone).
function LayoutEditorModel.offered(
	name: string,
	viewportWidth: number,
	viewportHeight: number
): boolean
	return table.find(LayoutEditorModel.PRESET_BUTTONS, name) ~= nil
		and HudLayoutModel.presetFits(name, viewportWidth, viewportHeight)
end

function LayoutEditorModel.applyPreset(
	state: HudLayoutModel.LayoutState,
	name: string,
	viewportWidth: number,
	viewportHeight: number
): HudLayoutModel.LayoutState?
	if not LayoutEditorModel.offered(name, viewportWidth, viewportHeight) then
		return nil
	end
	return HudLayoutModel.applyPreset(state, name :: HudLayoutModel.PresetName)
end

-- Back to the preset the HUD started with (the device's), not to a fixed one.
function LayoutEditorModel.resetAll(
	state: HudLayoutModel.LayoutState,
	devicePreset: HudLayoutModel.PresetName
): HudLayoutModel.LayoutState
	return HudLayoutModel.resetAll(state, devicePreset)
end

function LayoutEditorModel.resetWidget(
	state: HudLayoutModel.LayoutState,
	id: string,
	devicePreset: HudLayoutModel.PresetName
): boolean
	return HudLayoutModel.resetWidgetToPreset(state, id, devicePreset)
end

function LayoutEditorModel.scaleText(widget: HudLayoutModel.WidgetTransform): string
	return string.format("SCALE  %.2fx", widget.scale)
end

function LayoutEditorModel.opacityText(widget: HudLayoutModel.WidgetTransform): string
	return string.format("OPACITY  %d%%", math.floor(widget.opacity * 100 + 0.5))
end

function LayoutEditorModel.visibilityText(widget: HudLayoutModel.WidgetTransform): string
	if widget.essential then
		return "LOCKED ON"
	end
	return if widget.visible then "HIDE" else "SHOW"
end

-- The top-left corner, in pixels, of the editor's chip: the corner where it covers the least of any widget (all of
-- them count, a hidden one too, because the editor shows it). Top left first, as the corner a thumb in combat
-- reaches least; then bottom right, bottom left, top right. Every preset has a corner that covers nothing at 733x391
-- and up (tests/LayoutEditorModel.spec), so a tie at zero is the usual case.
function LayoutEditorModel.chipPosition(
	state: HudLayoutModel.LayoutState,
	viewportWidth: number,
	viewportHeight: number
): (number, number)
	local boxes: { Rect } = {}
	for _, id in HudLayoutModel.WIDGET_IDS do
		local widget =
			HudLayoutModel.clampToScreen(state.widgets[id], viewportWidth, viewportHeight)
		local width, height = widget.width * widget.scale, widget.height * widget.scale
		local left = widget.posX * viewportWidth - widget.anchorX * width
		local top = widget.posY * viewportHeight - widget.anchorY * height
		table.insert(boxes, { l = left, t = top, r = left + width, b = top + height })
	end
	local right = viewportWidth - CHIP_MARGIN - CHIP_WIDTH
	local bottom = viewportHeight - CHIP_MARGIN - CHIP_HEIGHT
	local corners = {
		{ CHIP_MARGIN, CHIP_MARGIN },
		{ right, bottom },
		{ CHIP_MARGIN, bottom },
		{ right, CHIP_MARGIN },
	}
	local bestX, bestY, bestArea = CHIP_MARGIN, CHIP_MARGIN, math.huge
	for _, corner in corners do
		local chip: Rect = {
			l = corner[1],
			t = corner[2],
			r = corner[1] + CHIP_WIDTH,
			b = corner[2] + CHIP_HEIGHT,
		}
		local area = 0
		for _, box in boxes do
			area += overlapArea(chip, box)
		end
		if area < bestArea then
			bestX, bestY, bestArea = corner[1], corner[2], area
		end
	end
	return bestX, bestY
end

return table.freeze(LayoutEditorModel)
