--!strict
--[[
	The way of the camera when somebody sets foot in a land for the first time. From where it is behind them it rises like a
	crane until the land lies open, goes out to what the land is known for and round it, comes back to their face, and round
	to where it began: one curve from the first frame to the last, without a cut.

	SIGHTS says what each land shows. The curve is a cubic through a few places at given times, begun at the speed the body
	was going at; where the ground would come too near it is lifted, gently, before it gets there. Looked at once as a whole
	(`find`) before the camera is asked for.

	Pure: positions in, a CFrame and a field of view out. World/Arrivals plays it.
]]

local UltCameras = require("../Vfx/UltCameras")

-- What a land shows, on the map (the valley's middle is 0, 0): the place looked at, how near and how high over it the camera
-- goes round, how far round in degrees, how long all of it takes, and how wide it sees.
export type Sight = {
	x: number,
	y: number,
	z: number,
	near: number,
	high: number,
	sweep: number,
	seconds: number,
	fov: number,
	within: number?, -- it begins only this near to the place, on the map
	roofed: boolean?, -- there is no sky to rise into
}
-- How a class is seen at the end (World/Arrivals.FRAMINGS).
export type Face = { off: number, near: number, high: number }
export type View = {
	first: CFrame, -- the player's own camera now
	fov: number,
	ground: Vector3, -- under the body now
	velocity: Vector3, -- of the body, along the ground
	rest: Vector3, -- the ground where it will have come to rest
	forward: Vector3, -- where it faces
}
export type Tour = {
	seconds: number,
	faceAt: number, -- when it is at their face
	frame: (t: number) -> (CFrame, number),
}
-- One of the ways it may take.
type Way = {
	face: Face?, -- how it ends; nil: it goes straight home
	other: boolean, -- round the sight by the longer way
	ahead: boolean, -- it rises before them and not behind: out from under a gate
}

local Tours = {}

local SIGHTS: { [string]: Sight } = {
	-- the hill one arrives on, from outside, with the valley all round it
	Shrine = { x = 0, y = -4, z = 0, near = 205, high = 56, sweep = 92, seconds = 15, fov = 72 },
	Caldera = {
		x = -400,
		y = -16,
		z = 4,
		near = 82,
		high = 58,
		sweep = 80,
		seconds = 13.5,
		fov = 68,
	},
	Cascades = {
		x = 360,
		y = -36,
		z = -40,
		near = 84,
		high = 46,
		sweep = 84,
		seconds = 13.5,
		fov = 66,
	},
	Skybreak = {
		x = 40,
		y = 40,
		z = -440,
		near = 92,
		high = 54,
		sweep = 86,
		seconds = 14.5,
		fov = 72,
	},
	Colosseum = {
		x = -10,
		y = -50,
		z = 346,
		near = 104,
		high = 74,
		sweep = 96,
		seconds = 12.5,
		fov = 70,
	},
	Frost = {
		x = 394,
		y = -40,
		z = -394,
		near = 84,
		high = 46,
		sweep = 78,
		seconds = 12.5,
		fov = 62,
	},
	Fen = {
		x = 410,
		y = -48,
		z = 412,
		near = 78,
		high = 38,
		sweep = 74,
		seconds = 12.5,
		fov = 64,
	},
	Dunes = {
		x = -394,
		y = -46,
		z = 398,
		near = 84,
		high = 44,
		sweep = 84,
		seconds = 12.5,
		fov = 66,
	},
	Hollow = {
		x = -410,
		y = 22,
		z = -410,
		near = 104,
		high = 56,
		sweep = 80,
		seconds = 12.5,
		fov = 66,
	},
	Moor = {
		x = 10,
		y = -24,
		z = -580,
		near = 82,
		high = 54,
		sweep = 84,
		seconds = 12.5,
		fov = 70,
	},
	Mere = {
		x = 582,
		y = -22,
		z = 0,
		near = 84,
		high = 40,
		sweep = 86,
		seconds = 12.5,
		fov = 64,
	},
	Vale = {
		x = 0,
		y = -38,
		z = 598,
		near = 84,
		high = 46,
		sweep = 80,
		seconds = 12.5,
		fov = 64,
	},
	Flats = {
		x = -612,
		y = -40,
		z = 0,
		near = 84,
		high = 44,
		sweep = 82,
		seconds = 12.5,
		fov = 68,
	},
	-- under the hill: a slow turn round what stands in the middle of the dark
	Cavern = {
		x = -410,
		y = -42,
		z = -410,
		near = 22,
		high = 12,
		sweep = 150,
		seconds = 10,
		fov = 74,
		within = 26,
		roofed = true,
	},
}
for _, sight in SIGHTS do
	table.freeze(sight)
end
Tours.SIGHTS = table.freeze(SIGHTS)

local TRAVEL = 130 -- studs: a sight that lies farther off is seen from farther off, instead of being flown to at any speed
local CRANE_BACK, CRANE_AHEAD, CRANE_UP = 15, 16, 23
local AHEAD = 45 -- studs before the body: what the crane looks at
local EVERY = 1 / 20 -- seconds between two places of the curve that is worked out beforehand
local CLEAR = 4 -- studs more over the ground than a camera must be, out on the way
local CLIMB = 34 -- studs a second it may be lifted over a rise
local EVEN = 9 -- places to either side a lift is spread over
local FACE = Vector3.new(0, 4, 0)
-- when it is where, as shares of the whole
local CRANE, OUT, MIDDLE, LAST, BACK, NEAR, ROUND = 0.16, 0.31, 0.44, 0.56, 0.68, 0.8, 0.9

type Key = { t: number, at: Vector3, look: Vector3 }

local function smooth(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

local function flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

local function turned(way: Vector3, degrees: number): Vector3
	return CFrame.Angles(0, math.rad(degrees), 0) * way
end

-- A cubic from `a` to `b` in `span` seconds, leaving at `goes` and arriving at `comes` studs a second.
local function cubic(
	a: Vector3,
	b: Vector3,
	goes: Vector3,
	comes: Vector3,
	span: number,
	u: number
): Vector3
	local u2, u3 = u * u, u * u * u
	return a * (2 * u3 - 3 * u2 + 1)
		+ goes * (span * (u3 - 2 * u2 + u))
		+ b * (3 * u2 - 2 * u3)
		+ comes * (span * (u3 - u2))
end

-- Where the curve through `keys` is at `t`: it goes through each as if it had always been on its way to the next.
local function through(keys: { Key }, what: "at" | "look", start: Vector3, t: number): Vector3
	local i = 1
	while i < #keys - 1 and t >= keys[i + 1].t do
		i += 1
	end
	local function pace(k: number): Vector3
		if k == 1 then
			return start
		elseif k == #keys then
			return Vector3.zero
		end
		local before, after = keys[k - 1], keys[k + 1]
		return ((after :: any)[what] - (before :: any)[what]) / (after.t - before.t)
	end
	local a, b = keys[i], keys[i + 1]
	local span = b.t - a.t
	local u = math.clamp((t - a.t) / span, 0, 1)
	return cubic((a :: any)[what], (b :: any)[what], pace(i), pace(i + 1), span, u)
end

-- The tour of `sight` by this way, and all its places; `least`: the lowest a camera may be over a place.
local function make(
	sight: Sight,
	origin: Vector3,
	view: View,
	way: Way,
	least: (at: Vector3) -> number
): (Tour, { Vector3 })
	local whole, face = sight.seconds, way.face
	local place = origin + Vector3.new(sight.x, sight.y, sight.z)
	local away = flat(view.rest - place)
	-- it comes from where they do; who stands in the middle of it all is left the way they look
	local out = if away.Magnitude > sight.near / 2 then away.Unit else -view.forward
	local radius = math.max(sight.near, away.Magnitude - TRAVEL)
	local head = view.rest + FACE
	local own = view.first.Position - view.ground
	local home = view.rest + own
	local depth = math.max(6, (own - FACE).Magnitude)
	local along = view.first.LookVector * depth

	local function beside(degrees: number, near: number, high: number): Vector3
		return view.rest + turned(view.forward, degrees) * near + Vector3.new(0, high, 0)
	end
	local faceFrom = if face then beside(face.off, face.near, face.high) else home
	-- round the sight so that the way back is the shorter one
	local function round(share: number, hand: number): Vector3
		return place
			+ turned(out, sight.sweep / 2 * share * hand) * radius
			+ Vector3.new(0, sight.high, 0)
	end
	local short = (round(1, 1) - faceFrom).Magnitude <= (round(1, -1) - faceFrom).Magnitude
	local hand = if short ~= way.other then 1 else -1

	local keys: { Key } =
		{ { t = 0, at = view.first.Position, look = view.first.Position + along } }
	if not sight.roofed then
		table.insert(keys, {
			t = CRANE * whole,
			at = view.rest
				+ out * (if way.ahead then -CRANE_AHEAD else CRANE_BACK)
				+ Vector3.new(0, CRANE_UP, 0),
			look = head - out * AHEAD,
		})
	end
	for i, t in { OUT, MIDDLE, LAST } do
		table.insert(keys, { t = t * whole, at = round(i - 2, hand), look = place })
	end
	-- it has found them again long before it is there: a camera that turned while it passed would whirl
	table.insert(keys, {
		t = BACK * whole,
		at = keys[#keys].at:Lerp(faceFrom, 0.62) + Vector3.new(0, 5, 0),
		look = head,
	})
	if face then
		table.insert(keys, { t = NEAR * whole, at = faceFrom, look = head })
		-- and past the shoulder, the short way round
		local from, to = flat(faceFrom - view.rest), flat(own)
		local goal = if to.Magnitude > 0.1 then to.Unit else -view.forward
		local cosine = math.clamp(from.Unit:Dot(goal), -1, 1)
		local side = if from.Unit:Cross(goal).Y >= 0 then 1 else -1
		local half = math.deg(math.acos(cosine)) / 2 * side
		table.insert(keys, {
			t = ROUND * whole,
			at = view.rest
				+ turned(from.Unit, half) * math.max(9, (from.Magnitude + to.Magnitude) / 2)
				+ Vector3.new(0, math.max(face.high, own.Y), 0),
			look = head,
		})
	end
	table.insert(keys, { t = whole, at = home, look = home + along })

	-- worked out beforehand, so that a rise under the way is known before it is there
	local count = math.ceil(whole / EVERY)
	local places, looks, lifts = table.create(count + 1), table.create(count + 1), {}
	for i = 0, count do
		local t = i / count * whole
		places[i + 1] = through(keys, "at", view.velocity, t)
		looks[i + 1] = through(keys, "look", view.velocity, t)
		-- at both ends it is by the body, where a camera may be lower
		local far = smooth(math.min(t, whole - t) / 1.5)
		lifts[i + 1] = math.max(0, least(places[i + 1]) + CLEAR * far - places[i + 1].Y)
	end
	local climb = CLIMB * whole / count
	for i = 2, count + 1 do
		lifts[i] = math.max(lifts[i], lifts[i - 1] - climb)
	end
	for i = count, 1, -1 do
		lifts[i] = math.max(lifts[i], lifts[i + 1] - climb)
	end
	-- spread to either side, and only then evened out: nowhere is it less than it has to be
	local wide = table.create(count + 1)
	for i = 1, count + 1 do
		wide[i] = 0
		for k = math.max(1, i - EVEN), math.min(count + 1, i + EVEN) do
			wide[i] = math.max(wide[i], lifts[k])
		end
	end
	for i = 1, count + 1 do
		local reach = math.min(EVEN, i - 1, count + 1 - i)
		local sum = 0
		for k = i - reach, i + reach do
			sum += wide[k]
		end
		-- the first frame and the last are the player's own
		local mine = smooth(math.min(i - 1, count + 1 - i) / EVEN)
		places[i] += Vector3.new(0, sum / (2 * reach + 1) * mine, 0)
	end

	-- between two of them, as smoothly as through all
	local function read(list: { Vector3 }, t: number): Vector3
		local share = math.clamp(t / whole, 0, 1) * count
		local i = math.min(math.floor(share), count - 1) + 1
		local a, b = list[i], list[i + 1]
		-- at either end it goes on as it goes there
		local before, after = list[i - 1] or a * 2 - b, list[i + 2] or b * 2 - a
		return cubic(a, b, (b - before) / 2, (after - a) / 2, 1, share - (i - 1))
	end
	local tour: Tour = {
		seconds = whole,
		faceAt = NEAR * whole,
		frame = function(t)
			local open = smooth(t / (OUT * whole)) * (1 - smooth((t / whole - LAST) / (1 - LAST)))
			return CFrame.lookAt(read(places, t), read(looks, t)),
				view.fov + (sight.fov - view.fov) * open
		end,
	}
	return tour, places
end

-- The tour of `sight` for this body: the finest of the ways on which nothing stands, or nil if something does on all of them.
-- `face`: how this class is seen at the end. `reach`: how far one gets from a place along a way.
function Tours.find(
	sight: Sight,
	origin: Vector3,
	view: View,
	face: Face,
	least: (at: Vector3) -> number,
	reach: UltCameras.Reach
): Tour?
	local function isFree(places: { Vector3 }): boolean
		for i = 1, #places - 4, 4 do
			local on = places[i + 4] - places[i]
			if reach(places[i], on) < on.Magnitude - 0.05 then
				return false
			end
		end
		return true
	end
	for _, faced in { true, false } do
		local ends: Face? = if faced then face else nil
		for _, ahead in { false, true } do
			for _, other in { false, true } do
				local tour, places =
					make(sight, origin, view, { face = ends, other = other, ahead = ahead }, least)
				if isFree(places) then
					return tour
				end
			end
		end
	end
	return nil
end

return table.freeze(Tours)
