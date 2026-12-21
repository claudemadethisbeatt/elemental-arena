--!strict
--[[
	How the ability tiles (Hud/Widgets/AbilityStack) are laid out and what they read, pure, so Lune checks it: where
	each square tile sits in the box the layout gives (a hotbar row, a column, a 2 x 2 phone block), when names fit,
	the cooldown seconds and meter percent a tile shows, and how strong its flash and breath are at a moment.
	Presentation only: the server owns every outcome.
]]

local HudShapes = require("./HudShapes")
local HudStyle = require("./HudStyle")

export type Slot = { x: number, y: number }

export type Layout = {
	-- The tile's side in whole pixels.
	size: number,
	-- Names under the icons: only when the tiles are one row and big enough to hold them.
	named: boolean,
	-- Each tile's top-left in whole pixels, in order.
	slots: { Slot },
}

local AbilityTileModel = {}

-- The smallest tile an ability name still fits under its icon.
AbilityTileModel.NAME_MIN_TILE = 64

AbilityTileModel.AWAKEN_LABEL = "AWAKEN"
AbilityTileModel.AWAKENED_LABEL = "AWAKENED"

local function finite(value: number): boolean
	return value == value and value ~= math.huge and value ~= -math.huge
end

-- `count` square tiles in a `width` x `height` box, the gap between them HudStyle's tile gap.
function AbilityTileModel.layout(count: number, width: number, height: number): Layout
	local grid = HudShapes.grid(count, width, height, HudStyle.SHAPE.TILE_GAP)
	local slots: { Slot } = {}
	for index = 1, count do
		local x, y = HudShapes.tile(grid, index, count, width, height)
		table.insert(slots, { x = math.floor(x), y = math.floor(y) })
	end
	return {
		size = math.floor(grid.tile),
		named = grid.columns == count and grid.tile >= AbilityTileModel.NAME_MIN_TILE,
		slots = slots,
	}
end

-- The cooldown left in tenths of a second, rounded up so a tile never reads 0 while it still waits: the widget
-- formats the text only when this changes. 0 when nothing is left (or the time is malformed).
function AbilityTileModel.tenths(remaining: number): number
	if not finite(remaining) or remaining <= 0 then
		return 0
	end
	return math.ceil(remaining * 10 - 1e-9)
end

-- The seconds a tile reads for `tenths`: one decimal under ten seconds ("2.4"), whole seconds above ("12").
function AbilityTileModel.secondsText(tenths: number): string
	if tenths < 100 then
		return string.format("%.1f", tenths / 10)
	end
	return tostring(math.ceil(tenths / 10))
end

-- The Awakening meter as the AWAKEN tile reads it while charging ("60%"), never 100% before it is full.
function AbilityTileModel.percent(fraction: number): string
	local share = if finite(fraction) then math.clamp(fraction, 0, 1) else 0
	return string.format("%d%%", math.floor(share * 100 + 1e-9))
end

function AbilityTileModel.awakenLabel(state: string): string
	return if state == "active"
		then AbilityTileModel.AWAKENED_LABEL
		else AbilityTileModel.AWAKEN_LABEL
end

-- The activation flash `elapsed` seconds after a cast: 1 at once, gone after MOTION.FAST, times MOTION.INTENSITY.
function AbilityTileModel.flash(elapsed: number): number
	local fast = HudStyle.MOTION.FAST
	if not finite(elapsed) or elapsed < 0 or elapsed >= fast then
		return 0
	end
	return math.clamp((1 - elapsed / fast) * HudStyle.MOTION.INTENSITY, 0, 1)
end

-- One slow breath of a ready AWAKEN tile, `elapsed` seconds after it became ready: up to 1 and back to 0 over
-- MOTION.READY_PERIOD, then still (no continuous pulse), times MOTION.INTENSITY.
function AbilityTileModel.breath(elapsed: number): number
	local period = HudStyle.MOTION.READY_PERIOD
	if not finite(elapsed) or elapsed < 0 or elapsed >= period then
		return 0
	end
	return math.clamp(math.sin(math.pi * elapsed / period) * HudStyle.MOTION.INTENSITY, 0, 1)
end

return table.freeze(AbilityTileModel)
