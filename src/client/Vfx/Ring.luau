--!strict
--[[
	A ring of things made once and used again. `take` gives the next one, making it the first time round; when all are in use
	the oldest is taken back, so a long fight costs what a short one does. `most` is asked at every take: a lower graphics
	preset uses fewer from then on.
]]

export type Ring<T> = {
	take: () -> T,
	each: (visit: (T) -> ()) -> (),
	made: () -> number,
	clear: () -> (),
}

local Ring = {}

function Ring.new<T>(most: () -> number, make: (index: number) -> T, drop: (T) -> ()): Ring<T>
	local slots: { T } = {}
	local at = 0
	return {
		take = function(): T
			at = at % math.max(1, math.floor(most())) + 1
			local slot = slots[at]
			if slot == nil then
				slot = make(at)
				slots[at] = slot
			end
			return slot
		end,
		each = function(visit)
			for _, slot in slots do
				visit(slot)
			end
		end,
		made = function()
			return #slots
		end,
		clear = function()
			for _, slot in slots do
				drop(slot)
			end
			table.clear(slots)
			at = 0
		end,
	}
end

return table.freeze(Ring)
