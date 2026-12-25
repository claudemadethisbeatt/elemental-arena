--!strict
-- The way of the camera when a land is seen for the first time, for every land, from all round its border, through the valley
-- as it is really built: one smooth curve, never in the ground, a wall or a tree, that shows what it is there to show.
local BuiltWorld = require("./support/BuiltWorld")
local Engine = require("./support/Engine")
local TestKit = require("./TestKit")
local WorldShape = require("../src/shared/World/WorldShape")

local suite: TestKit.Suite = {}

local CFrame = Engine.roblox.CFrame
local Vector3 = Engine.roblox.Vector3

local engine = Engine.new()
local arrivals = engine.client("World/Arrivals")
local tours = engine.client("World/Tours")
local LEAST = engine.client("Vfx/UltCameras").LEAST
local PACE = 29

type Start = { ground: any, way: any }

local function floorAt(x: number, z: number, cave: boolean): number
	if cave then
		return WorldShape.CAVE.floor
	end
	return (BuiltWorld.support(x, WorldShape.height(x, z) + 6, z))
end

-- The first steps into a land from the valley's side, every 45 degrees of its border.
local function starts(land: string): { Start }
	local sight = tours.SIGHTS[land]
	local out: { Start } = {}
	local middle = Vector3.new(sight.x, 0, sight.z)
	local cave = land == "Cavern"
	for degrees = 0, 315, 45 do
		local way = CFrame.Angles(0, math.rad(degrees), 0) * Vector3.new(0, 0, 1)
		local found: any = nil
		if land == "Shrine" then
			found = way * 12
		elseif cave then
			-- by the one tunnel there is
			way = Vector3.new(1, 0, 1).Unit
			found = if degrees == 0 then middle + way * (sight.within - 2) else nil
		else
			for far = 330, 20, -4 do
				local at = middle + way * far
				if WorldShape.realm(at.X, at.Z) == land then
					found = at
					break
				end
			end
		end
		if found and (cave or land == "Shrine" or found.Magnitude < middle.Magnitude + 10) then
			table.insert(out, {
				ground = Vector3.new(found.X, floorAt(found.X, found.Z, cave), found.Z),
				way = -way,
			})
		end
	end
	return out
end

-- As Arrivals asks for it; nil when something stands in every way.
local function tourFrom(land: string, start: Start, class: string): (any, any)
	local cave = land == "Cavern"
	local ground, way = start.ground, start.way
	local rest = ground + way * 6.5
	rest = Vector3.new(rest.X, floorAt(rest.X, rest.Z, cave), rest.Z)
	-- a camera behind them, over the ground there and where it will be at the end
	local eye = ground - way * 11 + Vector3.new(0, 7, 0)
	if not cave then
		for _, off in { Vector3.zero, rest - ground } do
			local at = eye + off
			eye += Vector3.new(0, math.max(0, WorldShape.height(at.X, at.Z) + 3 - at.Y), 0)
		end
	end
	local view = {
		first = CFrame.lookAt(eye, ground + Vector3.new(0, 4.5, 0)),
		fov = 70,
		ground = ground,
		velocity = way * PACE,
		rest = rest,
		forward = way,
	}
	local function least(at: any): number
		return if cave then rest.Y + LEAST else WorldShape.height(at.X, at.Z) + LEAST
	end
	-- how far from here one gets along `along`, felt every half stud: the player's own camera may stand in a bush
	local function reach(from: any, along: any): number
		local steps = math.max(1, math.ceil(along.Magnitude / 1.5))
		for i = 1, steps do
			local at = from + along * (i / steps)
			local own = math.min(
				(at - view.first.Position).Magnitude,
				(at - (view.first.Position + rest - ground)).Magnitude
			)
			if own > 6 and BuiltWorld.meets(at.X, at.Y - 0.5, at.Y + 0.5, at.Z, 0.5) then
				return along.Magnitude * (i - 1) / steps
			end
		end
		return along.Magnitude
	end
	local face = arrivals.FRAMINGS[class]
	return tours.find(tours.SIGHTS[land], Vector3.zero, view, face, least, reach), view
end

local function between(a: any, b: any): number
	return math.deg(math.acos(math.clamp(a.LookVector:Dot(b.LookVector), -1, 1)))
end

suite["every land is shown, for ten seconds and more, by one curve without a cut, a jerk or a whirl"] = function()
	local lands = 0
	for land, sight in tours.SIGHTS do
		lands += 1
		TestKit.truthy(sight.seconds >= 10 and sight.seconds <= 15, land .. ": " .. sight.seconds)
		local seen = 0
		for i, start in starts(land) do
			local class = if i % 2 == 0 then "RimeWarden" else "InfernoBrawler"
			local tour, view = tourFrom(land, start, class)
			seen += 1
			local message = land .. " from start " .. i
			TestKit.truthy(tour, message .. ": something stands in every way")
			-- it begins where the player's camera is, at the pace it goes, and ends where that will be
			local first, fov = tour.frame(0)
			TestKit.truthy((first.Position - view.first.Position).Magnitude < 1e-3, message)
			TestKit.truthy(between(first, view.first) < 0.1 and math.abs(fov - 70) < 1e-6, message)
			local pace = (tour.frame(1 / 60).Position - first.Position).Magnitude * 60
			TestKit.truthy(math.abs(pace - PACE) < 4, message .. " sets off at " .. pace)
			local final, back = tour.frame(tour.seconds)
			local home = view.first.Position + view.rest - view.ground
			TestKit.truthy((final.Position - home).Magnitude < 1e-3, message .. " comes home")
			TestKit.truthy(between(final, view.first) < 0.1 and math.abs(back - 70) < 1e-6, message)
			local last, speed = first, pace
			for frame = 1, math.floor(tour.seconds * 30) do
				local now, wide = tour.frame(frame / 30)
				for _, number in { now:GetComponents() } do
					TestKit.truthy(number == number and math.abs(number) < 2000, message)
				end
				TestKit.truthy(wide >= 50 and wide <= 80, message .. " lens " .. wide)
				local going = (now.Position - last.Position).Magnitude * 30
				TestKit.truthy(going < 170, message .. " flies at " .. going)
				TestKit.truthy(math.abs(going - speed) < 12, message .. " jerks: " .. going - speed)
				local turn = between(last, now) * 30
				TestKit.truthy(turn < 150, message .. " whirls at " .. turn)
				TestKit.truthy(math.abs(now.LookVector.Y) < 0.97, message .. " looks straight down")
				last, speed = now, going
			end
		end
		TestKit.truthy(seen > 0, land .. " can be entered")
	end
	TestKit.equal(lands, 14, "the shrine, the twelve lands and the cavern")
end

suite["what is shown is seen: over the land, from far enough to see it whole, with nothing of the hills in between"] = function()
	for land, sight in tours.SIGHTS do
		if land == "Cavern" then
			continue
		end
		local place = Vector3.new(sight.x, sight.y, sight.z)
		local open, all = 0, 0
		for _, start in starts(land) do
			local tour, view = tourFrom(land, start, "DawnTemplar")
			local high = 0
			for share = 0.31, 0.56, 0.05 do
				local at = tour.frame(tour.seconds * share)
				all += 1
				local clear = true
				for i = 1, 38 do
					local on = at.Position:Lerp(place, i / 40)
					clear = clear and WorldShape.height(on.X, on.Z) < on.Y
				end
				open += if clear then 1 else 0
				high = math.max(high, at.Position.Y - view.rest.Y)
				local off = (place - at.Position).Unit:Dot(at.LookVector)
				TestKit.truthy(off > 0.97, land .. ": it looks at it")
			end
			TestKit.truthy(high > 25, land .. ": from high up: " .. high)
			-- on the way it is over the ground, and well over it once it is out
			for t = 0.5, tour.seconds - 0.5, 0.1 do
				local at = tour.frame(t).Position
				local over = at.Y - WorldShape.height(at.X, at.Z)
				TestKit.truthy(over > 2.9, land .. " at " .. t .. ": " .. over .. " over it")
			end
		end
		TestKit.truthy(open >= all * 0.9, land .. ": seen " .. open .. " times of " .. all)
	end
end

return suite
