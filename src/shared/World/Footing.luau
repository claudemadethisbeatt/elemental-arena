--!strict
--[[
	Where a body can stand and walk, pure. Whoever asks brings a probe that answers for the world it knows: the server's and
	the client's cast rays, a test looks at the built valley (tests/support/BuiltWorld). No height is ever written down: a
	body arrives on what is really there, clear of every wall and post, facing open space; and the people of the shrine
	walk only where the ground goes on under every step.
]]

export type Spot = { x: number, y: number, z: number }

export type Probe = {
	-- The height of dry, solid ground a body near `y` would stand on; nil for a hole, water, or nothing within reach.
	ground: (x: number, y: number, z: number) -> number?,
	-- Is there room for a whole body on this ground?
	free: (x: number, ground: number, z: number) -> boolean,
	-- How far a body on this ground sees along (dx, dz) before something solid, up to `far`.
	open: (x: number, ground: number, z: number, dx: number, dz: number, far: number) -> number,
}

export type Arrival = { x: number, y: number, z: number, dx: number, dz: number }

local Footing = {}

Footing.OPEN = 12 -- studs of view that count as open space

local ARRIVE_RISE = 3 -- how much higher or lower than asked for the ground may be
local RINGS = table.freeze({ 0, 2, 3.5, 5, 7, 9 }) -- how far aside a body may be put, nearest first
local TURNS = table.freeze({ 0, 30, -30, 60, -60, 90, -90, 135, -135, 180 })
local STEP = 1 -- studs between two looks at the ground of a walk
local STEP_RISE = 0.55 -- the most the ground may rise or fall between them
local SHORTEST = 14 -- a walk shorter than this is not worth having somebody on

-- Where to put a body that was meant to stand at `at` looking along (dx, dz): the nearest place with ground and room, and
-- the way nearest to the one meant that is open. nil when there is no such place.
function Footing.arrival(at: Spot, dx: number, dz: number, probe: Probe): Arrival?
	local long = math.sqrt(dx * dx + dz * dz)
	if long < 1e-6 then
		dx, dz, long = 0, -1, 1
	end
	dx, dz = dx / long, dz / long
	for _, ring in RINGS do
		local around = if ring == 0 then 1 else 8
		for i = 0, around - 1 do
			-- the first look is straight ahead: a body stands before a shrine, not behind it
			local angle = i / around * math.pi * 2
			local cos, sin = math.cos(angle), math.sin(angle)
			local x = at.x + (dx * cos - dz * sin) * ring
			local z = at.z + (dx * sin + dz * cos) * ring
			local y = probe.ground(x, at.y, z)
			if y == nil or math.abs(y - at.y) > ARRIVE_RISE or not probe.free(x, y, z) then
				continue
			end
			local best, bestX, bestZ = -1, dx, dz
			for _, turn in TURNS do
				local c, s = math.cos(math.rad(turn)), math.sin(math.rad(turn))
				local wayX, wayZ = dx * c - dz * s, dx * s + dz * c
				local clear = probe.open(x, y, z, wayX, wayZ, Footing.OPEN)
				if clear > best then
					best, bestX, bestZ = clear, wayX, wayZ
				end
				if clear >= Footing.OPEN then
					break
				end
			end
			return { x = x, y = y, z = z, dx = bestX, dz = bestZ }
		end
	end
	return nil
end

-- The parts of a round (a closed ring of points) that can really be walked: each a list of spots a step apart, on the
-- ground, with no hole, water, wall, post or ledge between two of them.
function Footing.walks(round: { Spot }, probe: Probe): { { Spot } }
	local walks: { { Spot } } = {}
	local current: { Spot } = {}
	local broken = false
	local function finish()
		if #current > 0 then
			table.insert(walks, current)
			current = {}
		end
	end
	for i, from in round do
		local to = round[i % #round + 1]
		local dx, dz = to.x - from.x, to.z - from.z
		local steps = math.max(1, math.ceil(math.sqrt(dx * dx + dz * dz) / STEP))
		for k = 0, steps - 1 do
			local t = k / steps
			local x, z = from.x + dx * t, from.z + dz * t
			local y = probe.ground(x, from.y + (to.y - from.y) * t, z)
			local last = current[#current]
			if y == nil or not probe.free(x, y, z) then
				finish()
				broken = true
			else
				if last and math.abs(y - last.y) > STEP_RISE then
					finish()
					broken = true
				end
				table.insert(current, { x = x, y = y, z = z })
			end
		end
	end
	finish()
	-- the round is closed: what ends it goes on where it began
	local first, last = walks[1], walks[#walks]
	if broken and #walks > 1 then
		local a, b = last[#last], first[1]
		local dx, dz = a.x - b.x, a.z - b.z
		if dx * dx + dz * dz <= (STEP * 1.5) ^ 2 and math.abs(a.y - b.y) <= STEP_RISE then
			table.move(first, 1, #first, #last + 1, last)
			table.remove(walks, 1)
		end
	end
	local out = {}
	for _, walk in walks do
		if #walk >= SHORTEST then
			table.insert(out, walk)
		end
	end
	return out
end

return table.freeze(Footing)
