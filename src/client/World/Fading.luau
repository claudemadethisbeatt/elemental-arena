--!strict
--[[
	Small scenery that comes and goes without a jump. A part put down under somebody's eyes grows out of nothing over a
	moment, and one that is taken up goes the same way before its owner has it back. `band` is the other half: how solid a
	thing at the edge of what a preset draws should be, so that nothing begins at a line on the ground.

	Each owner has a list of its own and steps it; a part is in a list only while it changes.
]]

local Fading = {}

export type Fading = {
	-- From nothing to this transparency.
	rise: (part: BasePart, to: number) -> (),
	-- Another transparency for a part that may still be on its way up: taken over smoothly then, at once otherwise.
	aim: (part: BasePart, to: number) -> (),
	-- To nothing, and then `done`.
	sink: (part: BasePart, done: (part: BasePart) -> ()) -> (),
	-- Out of the list, and not to be seen: for a part that is put away at once.
	drop: (part: BasePart) -> (),
	step: (dt: number) -> (),
	count: () -> number, -- parts on their way, either way
	leaving: () -> number, -- those that go
	clear: () -> (), -- forget them all; `done` is not called
}

type Change = { from: number, to: number, gone: number, done: ((part: BasePart) -> ())? }

Fading.INNER = 0.6 -- of the reach: everything nearer is wholly there

-- 1 wholly there, 0 not at all, for something `far` away of `reach` at most. Falls all the way, never rises.
function Fading.band(far: number, reach: number): number
	if reach <= 0 then
		return 0
	end
	local t = math.clamp((far / reach - Fading.INNER) / (1 - Fading.INNER), 0, 1)
	return 1 - t * t * (3 - 2 * t)
end

function Fading.new(seconds: number): Fading
	local changes: { [BasePart]: Change } = {}
	local n = 0
	return {
		rise = function(part, to)
			n += if changes[part] then 0 else 1
			changes[part] = { from = 1, to = to, gone = 0, done = nil }
			part.Transparency = 1
		end,
		aim = function(part, to)
			local change = changes[part]
			if change == nil then
				part.Transparency = to
			elseif change.done == nil then
				change.to = to
			end
		end,
		sink = function(part, done)
			n += if changes[part] then 0 else 1
			changes[part] = { from = part.Transparency, to = 1, gone = 0, done = done }
		end,
		drop = function(part)
			n -= if changes[part] then 1 else 0
			changes[part] = nil
			part.Transparency = 1
		end,
		step = function(dt)
			for part, change in changes do
				change.gone += dt
				local t = math.min(1, change.gone / seconds)
				part.Transparency = change.from + (change.to - change.from) * t * (2 - t)
				if t >= 1 then
					changes[part] = nil
					n -= 1
					if change.done then
						change.done(part)
					end
				end
			end
		end,
		count = function()
			return n
		end,
		leaving = function()
			local going = 0
			for _, change in changes do
				going += if change.done then 1 else 0
			end
			return going
		end,
		clear = function()
			table.clear(changes)
			n = 0
		end,
	}
end

return Fading
