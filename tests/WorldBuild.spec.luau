--!strict
--[[
	The real world builder, run in the mock engine: what it makes, and that it can be walked, found and downloaded. It
	cannot show how the valley looks, collides or performs in Roblox (docs/STUDIO_TEST_PLAN.md).
]]
local fs = require("@lune/fs")
local serde = require("@lune/serde")

local BuiltWorld = require("./support/BuiltWorld")
local Engine = require("./support/Engine")
local Footing = require("../src/shared/World/Footing")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local CFrame = Engine.roblox.CFrame

local function tagged(tag: string): { any }
	local list = {}
	for _, item in BuiltWorld.get().world:GetDescendants() do
		if item:HasTag(tag) then
			table.insert(list, item)
		end
	end
	return list
end

suite["the valley holds what it promises, inside its part budget"] = function()
	local built = BuiltWorld.get()
	for tag, least in
		{
			ReactiveProp = 140,
			TrainingTarget = 12,
			ValleyGate = 3,
			ValleySwitch = 6,
			ValleyUpdraft = 12,
			ValleyLaunchPad = 10,
			ValleySway = 300,
			ValleyFalls = 10,
			ValleyDuelArena = 4,
			ValleyQueuePad = 2,
			ValleySparRing = 2,
			ValleyDojo = 1,
			ValleyChime = 2,
			ValleySeat = 80,
			ValleyPath = 20,
			ValleySecret = 6,
		}
	do
		TestKit.truthy(#tagged(tag) >= least, tag .. ": " .. #tagged(tag))
	end
	-- The land inside the ring grew by 64 % in version 3 (966,000 to 1,585,000 square studs) and by a third again in version
	-- 7, on the same number of parts. The second bound is the one that keeps the client's work in hand: how densely any
	-- of it is built.
	TestKit.truthy(built.stats.parts < 32000, "part budget: " .. built.stats.parts)
	local area = 0
	for degrees = 0, 359 do
		area += built.shape.edge(math.rad(degrees)) ^ 2 / 2 * math.rad(1)
	end
	TestKit.truthy(area > 2e6, "room to explore: " .. area)
	TestKit.truthy(built.stats.parts / area < 0.016, "parts to the square stud")
	TestKit.truthy(built.engine.terrain.voxels > 5e6, "the land was written")
	for _, part in built.parts do
		TestKit.truthy(part.Anchored, part:GetFullName() .. " is anchored")
		local at = part.CFrame.Position
		TestKit.truthy(at.X == at.X and at.Y == at.Y, part:GetFullName() .. " has a place")
	end
	for _, item in built.world:GetDescendants() do
		TestKit.falsy(item:IsA("Humanoid"), "scenery is never taken for a fighter")
		TestKit.falsy(item:IsA("BillboardGui"), "names are written on things, not hung in the air")
	end
end

suite["scenery costs nothing to touch or to look for, and small things cast no shadow"] = function()
	local casting = 0
	for _, part in BuiltWorld.get().parts do
		TestKit.falsy(part.CanTouch, part:GetFullName() .. " fires touch events")
		TestKit.equal(part.CanQuery, part.CanCollide, part:GetFullName() .. " is found by rays")
		if part.CastShadow then
			casting += 1
			local size = part.Size
			TestKit.truthy(
				math.max(size.X, size.Y, size.Z) >= 2.65,
				part:GetFullName() .. " casts a shadow nobody can see"
			)
		end
	end
	TestKit.truthy(casting < 8500, "shadow casters: " .. casting)
end

suite["light is an accent: nothing glows by the yard, nothing looks like plastic, and no two strokes make a cross"] = function()
	local built = BuiltWorld.get()
	local strokes: { [any]: { any } } = {}
	local glowing = 0
	for _, part in built.parts do
		if part.Transparency > 0.9 then
			continue
		end
		local material, size = part.Material.Name, part.Size
		TestKit.falsy(
			material == "SmoothPlastic" or material == "Plastic",
			part:GetFullName() .. " is plastic"
		)
		if material == "Neon" then
			glowing += 1
			local face = math.max(size.X * size.Y, size.Y * size.Z, size.X * size.Z)
			TestKit.truthy(face < 30, part:GetFullName() .. " is a sheet of light: " .. face)
			local list = strokes[part.Parent] or {}
			strokes[part.Parent] = list
			table.insert(list, part)
		end
	end
	TestKit.truthy(glowing > 1000, "and there is light: " .. glowing)
	-- the longest way a stroke runs, and how long it is; nil: it is no stroke
	local function run(part: any): (any, number)
		local size, frame = part.Size, part.CFrame
		local long = math.max(size.X, size.Y, size.Z)
		local middle = size.X + size.Y + size.Z - long - math.min(size.X, size.Y, size.Z)
		if part.Shape.Name ~= "Block" or long < middle * 2 then
			return nil, 0
		end
		local way = if long == size.X
			then frame.RightVector
			elseif long == size.Y then frame.UpVector
			else frame.LookVector
		return way, long
	end
	for parent, list in strokes do
		for i, a in list do
			local wayA, longA = run(a)
			if wayA == nil then
				continue
			end
			local met = 0
			local cross = nil
			for k, b in list do
				if k == i or (a.CFrame.Position - b.CFrame.Position).Magnitude > longA / 2 then
					continue
				end
				met += 1
				local wayB, longB = run(b)
				-- one shorter stroke square across a longer one
				if wayB and math.abs(wayA:Dot(wayB)) < 0.1 and longB < longA then
					local off = b.CFrame.Position - a.CFrame.Position
					if (off - wayA * off:Dot(wayA)).Magnitude < longB * 0.2 then
						cross = b
					end
				end
			end
			-- a sign of many strokes (a snowflake, a seal) is not one
			TestKit.falsy(cross and met < 4, string.format("%s: %s", parent:GetFullName(), a.Name))
		end
	end
end

suite["what one walks up to is built in layers: a broad foot, a narrower body, a head that stands out over it"] = function()
	local built = BuiltWorld.get()
	local function wide(model: any, name: string): number
		local part = model:FindFirstChild(name)
		TestKit.truthy(part, model.Name .. " has no " .. name)
		-- a round stone lies on its axis
		return if part.Shape.Name == "Cylinder" then part.Size.Y else part.Size.X
	end
	local shrines = tagged("ValleyBeacon")
	TestKit.truthy(#shrines >= 29)
	for _, model in shrines do
		local body = wide(model, "AltarStem")
		TestKit.truthy(wide(model, "AltarFoot") > body * 3, "its foot")
		TestKit.truthy(wide(model, "AltarBase") > body * 1.3, "its base")
		TestKit.truthy(wide(model, "AltarTable") > body * 1.5, "its table")
		local crystal = model:FindFirstChild("Crystal")
		TestKit.falsy(crystal.CanCollide, "the crystal is in nobody's way")
	end
	-- both outer walls of the shrine are broken up, all the way round
	local piers, fields = 0, 0
	for _, part in built.world.ConfluenceShrine:GetDescendants() do
		piers += if part.Name == "WallPier" then 1 else 0
		fields += if part.Name == "WallField" then 1 else 0
	end
	TestKit.truthy(piers >= 32 and fields >= 60, piers .. " piers, " .. fields .. " fields")
end

suite["a tree is many tones and leaves nobody can bump into, and stands in the ground on its roots"] = function()
	local built = BuiltWorld.get()
	local trees, hues = 0, {}
	for _, tree in built.world:GetDescendants() do
		if tree.Name ~= "ShrineTree" and tree.Name ~= "ElderTree" then
			continue
		end
		trees += 1
		local tones: { [string]: boolean } = {}
		local count, casting, feet = 0, 0, 0
		for _, part in tree:GetDescendants() do
			if not part:IsA("BasePart") then
				continue
			end
			local at = part.CFrame.Position
			if part.Name == "Leaves" or part.Name == "Heart" then
				TestKit.falsy(
					part.CanCollide or part.CanQuery or part.CanTouch,
					"leaves in the way"
				)
				count += 1
				casting += if part.CastShadow then 1 else 0
				tones[string.format("%.1f %.1f %.1f", part.Color.R, part.Color.G, part.Color.B)] =
					true
			elseif part.Name == "Root" and part.Shape.Name == "Wedge" then
				local low = (part.CFrame * CFrame.new(0, -part.Size.Y / 2, -part.Size.Z / 2)).Position
				TestKit.truthy(
					low.Y < built.shape.height(low.X, low.Z) + 0.1,
					string.format("a root ends in the air at %.0f, %.0f", at.X, at.Z)
				)
				feet += 1
			end
		end
		local n = 0
		for _ in tones do
			n += 1
		end
		TestKit.truthy(n >= 4, tree.Name .. " has " .. n .. " tones")
		TestKit.truthy(casting >= 2 and casting < count / 2, "its shadow has holes")
		TestKit.truthy(tree.Name == "ElderTree" or feet == 5, "five roots: " .. feet)
		hues[tree:GetFullName()] = n
	end
	TestKit.truthy(trees > 90, "trees looked at: " .. trees)
end

-- Down the middle of every road and near both its edges: is the way clear at head height and even underfoot?
suite["no ground comes up through paving, steps, kerbs, plinths or gate feet, and none of them hangs in the air"] = function()
	local built = BuiltWorld.get()
	local land = built.land
	local n = land.columns
	-- the drawn ground: a smooth sheet between the middles of columns four studs apart (not the ideal height)
	local function ground(x: number, z: number): number
		local a, b = (x + n * 2 - 2) / 4, (z + n * 2 - 2) / 4
		local i, k = math.floor(a), math.floor(b)
		local function at(row: number, column: number): number
			return buffer.readf32(land.heights, (row * n + column) * 4)
		end
		local near = at(i, k) + (at(i + 1, k) - at(i, k)) * (a - i)
		local far = at(i, k + 1) + (at(i + 1, k + 1) - at(i, k + 1)) * (a - i)
		return near + (far - near) * (b - k)
	end
	local natural = {
		Crust = true,
		IcePlate = true,
		IceBlade = true,
		FrozenFall = true,
		Rubble = true,
		Trunk = true,
		Root = true,
		Cap = true,
		Gills = true,
		CapCrown = true,
		Stem = true,
		GlassBlade = true,
	}
	local looked, showing = 0, {}
	for _, item in built.solids do
		local part = item.part
		local round = part.Shape.Name == "Cylinder"
		local up = if round then part.CFrame.RightVector.Y else part.CFrame.UpVector.Y
		if
			math.abs(up) < 0.999
			or part.Transparency > 0.5
			or natural[part.Name]
			or part.Shape.Name == "Ball"
			or part.Shape.Name == "Wedge"
		then
			continue
		end
		local wide, deep = (if round then part.Size.Y else part.Size.X), part.Size.Z
		local top = item.at.Y + (if round then part.Size.X else part.Size.Y) / 2
		if math.min(wide, deep) < 1.2 or built.shape.inCave(item.at.X, item.at.Y, item.at.Z) then
			continue
		end
		local over, all = 0, 0
		for i = -4, 4 do
			for k = -4, 4 do
				local a, b = i / 4.1 * wide / 2, k / 4.1 * deep / 2
				if round and a * a + b * b > wide * wide / 4 then
					continue
				end
				local spot = if round
					then item.at + Vector3.new(a, 0, b)
					else part.CFrame * Vector3.new(a, 0, b)
				all += 1
				if ground(spot.X, spot.Z) > top - 0.2 then
					over += 1
				end
			end
		end
		looked += 1
		-- one that lies wholly under the ground is a foundation
		if over > 0 and over < all then
			table.insert(
				showing,
				string.format(
					"%s (%d of %d) at %.0f, %.0f",
					part.Name,
					over,
					all,
					item.at.X,
					item.at.Z
				)
			)
		end
	end
	TestKit.truthy(looked > 2500, "slabs looked at: " .. looked)
	TestKit.equal(
		#showing,
		0,
		"ground through: " .. table.concat(showing, "; ", 1, math.min(8, #showing))
	)
	-- under the edges of what was cut free there is stone, not air
	TestKit.truthy(built.stats.carved > 300 and built.stats.skirts > 100, "carved and skirted")
	for _, skirt in built.parts do
		if skirt.Name == "Skirt" then
			local round = skirt.Shape.Name == "Cylinder"
			local tall = if round then skirt.Size.X else skirt.Size.Y
			local reach = (if round then skirt.Size.Y else math.min(skirt.Size.X, skirt.Size.Z)) / 2
			local at = skirt.CFrame.Position
			for i = 0, 7 do
				local x = at.X + math.cos(i * math.pi / 4) * reach
				local z = at.Z + math.sin(i * math.pi / 4) * reach
				TestKit.truthy(
					at.Y - tall / 2 < ground(x, z),
					string.format("a skirt hangs at %.0f, %.0f", x, z)
				)
			end
		end
	end
end

suite["every road can be run along from end to end"] = function()
	local built = BuiltWorld.get()
	for _, path in built.shape.PATHS do
		for i = 1, #path.points - 1 do
			local a, b = path.points[i], path.points[i + 1]
			local long = math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
			if long > 0.1 then
				for _, side in { -0.4, 0, 0.4 } do
					local x = (a.x + b.x) / 2 - (b.z - a.z) / long * side * path.width
					local z = (a.z + b.z) / 2 + (b.x - a.x) / long * side * path.width
					local ground = built.shape.height(x, z)
					local top, part = BuiltWorld.support(x, ground + 7, z)
					TestKit.truthy(
						top - ground < 2.6,
						string.format(
							"%s is blocked at %.0f, %.0f by %s",
							path.name,
							x,
							z,
							if part then part:GetFullName() else "?"
						)
					)
				end
			end
		end
	end
end

suite["each outland has two shrines, a road from both sides, and a wind pad into it"] = function()
	local built = BuiltWorld.get()
	local shape = built.shape
	local shrines = built.engine.shared("Config/Shrines")
	local chests = built.engine.shared("Config/Treasures")
	for name, land in shape.OUTLANDS do
		TestKit.equal(shape.realm(land.x, land.z), name, "its middle is its own")
		local counts = { shrines = 0, chests = 0, roads = 0, pads = 0 }
		for _, shrine in shrines.LIST do
			counts.shrines += if shrine.biome == name then 1 else 0
		end
		for _, chest in chests.LIST do
			counts.chests += if chest.biome == name then 1 else 0
		end
		for _, path in shape.PATHS do
			local first, last = path.points[1], path.points[#path.points]
			if shape.realm(last.x, last.z) == name and shape.realm(first.x, first.z) ~= name then
				counts.roads += 1
			end
		end
		for _, pad in tagged("ValleyLaunchPad") do
			local target, from = pad:GetAttribute("Target"), pad.CFrame.Position
			if shape.realm(target.X, target.Z) == name and shape.realm(from.X, from.Z) ~= name then
				counts.pads += 1
			end
		end
		TestKit.equal(counts.shrines, 2, name .. "'s shrines")
		TestKit.truthy(counts.chests >= 2, name .. "'s chests")
		TestKit.equal(counts.roads, 2, name .. "'s roads")
		TestKit.truthy(counts.pads >= 1, name .. "'s way in by wind")
	end
end

suite["the land survives being packed into a place, and a damaged pack is refused"] = function()
	local built = BuiltWorld.get()
	local code = built.engine.server("World/Builder/LandCode")
	local land = built.land
	local strings = code.encode(land)
	for _, text in strings do
		TestKit.truthy(#text < 190000, "fits a StringValue")
	end
	local back = code.decode(strings)
	TestKit.equal(back.columns, land.columns, "as wide")
	TestKit.equal(#back.balls, #land.balls, "every outcrop")
	local worst, wrong = 0, 0
	for i = 0, land.columns ^ 2 - 1 do
		local off = buffer.readf32(land.heights, i * 4) - buffer.readf32(back.heights, i * 4)
		worst = math.max(worst, math.abs(off))
		if
			buffer.readu8(land.materials, i) ~= buffer.readu8(back.materials, i)
			or buffer.readu8(land.waters, i) ~= buffer.readu8(back.waters, i)
		then
			wrong += 1
		end
	end
	TestKit.truthy(worst <= 1 / 256, "heights are off by " .. worst)
	TestKit.equal(wrong, 0, "material and water")
	TestKit.equal(table.concat(back.names, " "), table.concat(land.names, " "), "the names")
	local short = table.clone(strings)
	table.remove(short)
	TestKit.equal(code.decode(short), nil, "a strip is missing")
	short = table.clone(strings)
	short[3] = string.sub(short[3], 1, -2)
	TestKit.equal(code.decode(short), nil, "a character is missing")
	short[3] = string.rep("~", #strings[3])
	TestKit.equal(code.decode(short), nil, "characters the code does not use")
	TestKit.equal(code.decode({}), nil, "nothing at all")
	TestKit.equal(code.decode({ "480|Rock|x|" }), nil, "a header that is not one")
end

suite["every shrine stands where Config/Shrines says, on something, with room to arrive"] = function()
	local built = BuiltWorld.get()
	local shrines = built.engine.shared("Config/Shrines")
	local seen: { [string]: boolean } = {}
	for _, model in tagged("ValleyBeacon") do
		local id = model:GetAttribute("BeaconId")
		TestKit.falsy(seen[id], id .. " stands once")
		seen[id] = true
		local shrine = shrines.BY_ID[id]
		local place = model:GetAttribute("Place")
		local at = place.Position
		TestKit.truthy(
			(at - Vector3.new(shrine.x, shrine.y, shrine.z)).Magnitude < 0.3,
			string.format("%s is at %.1f, %.1f, %.1f", id, at.X, at.Y, at.Z)
		)
		TestKit.equal(built.shape.realm(at.X, at.Z), shrine.biome, id .. "'s biome")
		local under = BuiltWorld.support(at.X, at.Y + 3, at.Z, model)
		TestKit.truthy(math.abs(under - at.Y) < 0.4, id .. " floats or is buried: " .. under)
		local front = (place * CFrame.new(0, 0, -7)).Position
		local stand = BuiltWorld.support(front.X, front.Y + 8, front.Z, model)
		TestKit.truthy(
			math.abs(stand - at.Y) < 2,
			string.format("%s: a traveller would arrive %.1f studs off", id, stand - at.Y)
		)
	end
	for _, shrine in shrines.LIST do
		TestKit.truthy(seen[shrine.id], shrine.id .. " is built")
	end
end

suite["whoever travels, begins or duels stands on solid ground, in nothing, and looks into the open"] = function()
	local probe = BuiltWorld.probe()
	local arrivals = 0
	for _, model in tagged("ValleyBeacon") do
		local id = model:GetAttribute("BeaconId")
		-- as Server/World/ShrineService.arrival gives it
		local front = model:GetAttribute("Place") * CFrame.new(0, 0, -7)
		local at, look = front.Position, front.LookVector
		local spot = Footing.arrival({ x = at.X, y = at.Y, z = at.Z }, look.X, look.Z, probe)
		assert(spot, id .. ": nowhere to arrive")
		arrivals += 1
		TestKit.truthy(
			math.abs(BuiltWorld.support(spot.x, spot.y + 2, spot.z) - spot.y) < 0.01,
			id .. ": feet on the ground"
		)
		TestKit.equal(BuiltWorld.meets(spot.x, spot.y + 1, spot.y + 5, spot.z, 1), nil, id)
		TestKit.truthy(
			(spot.x - at.X) ^ 2 + (spot.z - at.Z) ^ 2 <= 5 * 5,
			id .. ": still at its shrine"
		)
		TestKit.truthy(
			probe.open(spot.x, spot.y, spot.z, spot.dx, spot.dz, Footing.OPEN) >= 8,
			id .. ": a wall before its eyes"
		)
	end
	TestKit.truthy(arrivals >= 29, "every shrine: " .. arrivals)
	-- the spawn, over the whole of its plate (Server/World), and the marks of every arena
	for dx = -7, 7, 3.5 do
		for dz = -7, 7, 3.5 do
			local ground = probe.ground(dx, 1, 26 + dz)
			TestKit.truthy(ground and math.abs(ground) < 0.3, "level floor at the spawn")
			TestKit.truthy(probe.free(dx, ground, 26 + dz), "and nothing on it")
		end
	end
	TestKit.truthy(probe.open(0, 0, 26, 0, -1, Footing.OPEN) >= Footing.OPEN, "a view from it")
	local arenas = tagged("ValleyDuelArena")
	TestKit.truthy(#arenas >= 2, "rings to duel in: " .. #arenas)
	for _, model in arenas do
		for _, name in { "MarkA", "MarkB" } do
			local mark = model:GetAttribute(name)
			local at, look = mark.Position, mark.LookVector
			local ground = probe.ground(at.X, at.Y, at.Z)
			assert(ground, "a floor under " .. name)
			TestKit.truthy(math.abs(at.Y - ground - 3.2) < 0.3, "it is where the floor is")
			TestKit.truthy(probe.free(at.X, ground, at.Z), "and free")
			TestKit.truthy(probe.open(at.X, ground, at.Z, look.X, look.Z, 12) >= 12, "eye to eye")
		end
	end
end

suite["the people of the shrine have clean ground under every step of their walks"] = function()
	local probe = BuiltWorld.probe()
	local points = {}
	for _, part in tagged("ValleyPath") do
		local at = part.CFrame.Position
		table.insert(points, {
			index = part:GetAttribute("Index"),
			at = { x = at.X, y = at.Y, z = at.Z },
		})
	end
	table.sort(points, function(a, b)
		return a.index < b.index
	end)
	local round = {}
	for _, point in points do
		table.insert(round, point.at)
	end
	local walks = Footing.walks(round, probe)
	TestKit.truthy(#walks >= 4, "a walk in every quarter: " .. #walks)
	for _, walk in walks do
		TestKit.truthy(#walk >= 60, "long enough to stroll: " .. #walk)
		for i = 1, #walk - 1 do
			local a, b = walk[i], walk[i + 1]
			for _, t in { 0, 0.5 } do -- and between two spots as well
				local x, z = a.x + (b.x - a.x) * t, a.z + (b.z - a.z) * t
				local y = a.y + (b.y - a.y) * t
				local under = BuiltWorld.support(x, y + 2, z)
				TestKit.truthy(math.abs(under - y) < 0.6, "feet on it at " .. x .. ", " .. z)
				TestKit.equal(BuiltWorld.meets(x, y + 1, y + 5, z, 0.8), nil, "through something")
			end
		end
	end
end

suite["what sits and hangs round the shrine has something to sit on"] = function()
	local perches = tagged("ValleyPerch")
	TestKit.truthy(#perches >= 4, "perches: " .. #perches)
	for _, perch in perches do
		local at = perch.CFrame.Position
		local under, part = BuiltWorld.support(at.X, at.Y + 1, at.Z)
		TestKit.truthy(
			part and math.abs(at.Y - under) < 0.5,
			string.format("a bird would sit %.1f studs over %.0f, %.0f", at.Y - under, at.X, at.Z)
		)
	end
end

suite["every chest rests on something level, in the biome it names, and off the water"] = function()
	local built = BuiltWorld.get()
	local treasures = built.engine.shared("Config/Treasures")
	TestKit.truthy(#treasures.LIST >= 20, "enough to look for")
	for _, treasure in treasures.LIST do
		local model = built.world.Treasures:FindFirstChild("Treasure_" .. treasure.id)
		TestKit.truthy(model, treasure.id .. " is built")
		local y = treasure.y or built.shape.height(treasure.x, treasure.z)
		local under = BuiltWorld.support(treasure.x, y + 4, treasure.z, model)
		TestKit.truthy(
			math.abs(under - y) < 0.4,
			string.format("%s stands %.2f studs off its support", treasure.id, y - under)
		)
		if treasure.y == nil then
			TestKit.truthy(
				built.shape.slope(treasure.x, treasure.z) < 0.4,
				treasure.id .. " lies on a slope"
			)
			local level = built.shape.waterLevel(treasure.x, treasure.z)
			TestKit.truthy(level == nil or y > level, treasure.id .. " is under water")
		end
		TestKit.equal(
			built.shape.realm(treasure.x, treasure.z),
			treasure.biome,
			treasure.id .. "'s biome"
		)
		TestKit.truthy(
			built.shape.reach(treasure.x, treasure.z) < built.shape.PLAY_RADIUS - 6,
			treasure.id .. " can be reached"
		)
	end
end

suite["the arena is walked into: no lip, no snag and full headroom, from the road to the sand"] = function()
	local built = BuiltWorld.get()
	local ramp = built.shape.ENTRY
	for _, offset in { -6.5, -3, 0, 3, 6.5 } do
		local last: number? = nil
		for z = ramp.from - 14, ramp.to + 7, 0.5 do
			local x = ramp.x + offset
			-- look from just above head height: whatever is met first is what a fighter would have to step on
			local start = (last or built.shape.height(x, z)) + 12
			local height, part = BuiltWorld.support(x, start, z)
			if last then
				TestKit.truthy(
					math.abs(height - last) < 0.5,
					string.format(
						"a step of %.2f at x %.1f, z %.1f (%s)",
						height - last,
						x,
						z,
						if part then part.Name else "ground"
					)
				)
			end
			last = height
		end
		TestKit.truthy(math.abs((last :: number) - ramp.foot) < 0.35, "it ends on the arena floor")
	end
end

suite["the cavern's tunnel is open, wide and level all the way to its heart"] = function()
	local built = BuiltWorld.get()
	local cave = built.shape.CAVE
	local carved = 0
	for _, fill in built.engine.terrain.fills do
		if fill.material == "Air" and fill.kind == "FillCylinder" then
			carved += 1
		end
	end
	TestKit.truthy(carved >= 8, "a chamber was carved")
	for along = 12, cave.mouth + 6, 2 do
		for _, side in { -5, 0, 5 } do
			local x = cave.x + (along + side) * 0.7071
			local z = cave.z + (along - side) * 0.7071
			local height, part = BuiltWorld.support(x, cave.floor + 9, z)
			TestKit.truthy(
				math.abs(height - cave.floor) < 1.2,
				string.format(
					"%s blocks the way in, %.0f studs from the heart",
					if part then part.Name else "ground",
					along
				)
			)
		end
	end
end

-- What of the masonry on the shrine's hill a line of sight meets first, or the hill itself; nil: it is clear.
local function between(from: any, to: any, solids: { any }): string?
	local built = BuiltWorld.get()
	local way = to - from
	local long = way.Magnitude
	for walked = 0, long, 0.8 do
		local at = from + way * (walked / long)
		if built.shape.height(at.X, at.Z) > at.Y then
			return "the ground"
		end
		for _, item in solids do
			if
				math.abs(at.X - item.at.X) < item.x
				and math.abs(at.Y - item.at.Y) < item.y
				and math.abs(at.Z - item.at.Z) < item.z
			then
				local own = item.part.CFrame:PointToObjectSpace(at)
				local half = item.part.Size / 2
				if
					math.abs(own.X) < half.X
					and math.abs(own.Y) < half.Y
					and math.abs(own.Z) < half.Z
				then
					return item.part.Name
				end
			end
		end
	end
	return nil
end

suite["the shrine is the high place: from its floor one looks out over the land, and from its edge down on the valley"] = function()
	local built = BuiltWorld.get()
	local shape = built.shape
	-- leaves count too: a wall of crowns hides as much as a wall
	local near = {}
	for _, part in built.parts do
		local at = part.CFrame.Position
		if part.Transparency < 0.5 and at.X ^ 2 + at.Z ^ 2 < 300 ^ 2 and at.Y < 100 then
			local x, y, z = BuiltWorld.reach(part)
			table.insert(near, { part = part, at = at, x = x, y = y, z = z })
		end
	end
	local out, down, looks = 0, 0, 0
	for degrees = 0, 357, 3 do
		local x, z = math.cos(math.rad(degrees)), math.sin(math.rad(degrees))
		looks += 1
		local ray = {}
		for _, item in near do
			-- only what lies on this bearing
			local along, across = item.at.X * x + item.at.Z * z, item.at.X * z - item.at.Z * x
			if along > 0 and math.abs(across) < item.x + item.z then
				table.insert(ray, item)
			end
		end
		-- level with the eyes of somebody in the middle of the floor, out to the foot of the hill. One sees past a post or
		-- a rope: only what is wider than a head and shoulders hides anything
		for side = -1.6, 1.6, 1.6 do
			local eye = Vector3.new(-z * side, 5, x * side)
			if not between(eye, eye + Vector3.new(x * 250, 0, z * 250), ray) then
				out += 1
				break
			end
		end
		-- and from the kerb of the last terrace to the valley floor beyond the hill
		local foot = Vector3.new(x * 285, 0, z * 285)
		local ground = shape.height(foot.X, foot.Z)
		local eye = Vector3.new(x * 116, -7 + 5, z * 116)
		if not between(eye, Vector3.new(foot.X, ground + 6, foot.Z), ray) then
			down += 1
		end
	end
	TestKit.truthy(out / looks > 0.8, "open bearings from the floor: " .. out .. " of " .. looks)
	for _, item in near do
		local long = math.sqrt(item.at.X ^ 2 + item.at.Z ^ 2)
		if long > 135 and long < 205 then
			TestKit.truthy(
				item.at.Y + item.y < 5,
				string.format("%s stands in the view, %.0f studs out", item.part.Name, long)
			)
		end
	end
	TestKit.truthy(down / looks > 0.7, "the valley seen from the edge: " .. down .. " of " .. looks)
	-- a hill, not a rise in the ground: the land round its foot lies far below, on every side
	local lowest, highest = math.huge, -math.huge
	for degrees = 0, 355, 5 do
		local x, z = math.cos(math.rad(degrees)), math.sin(math.rad(degrees))
		local ground = shape.height(x * 256, z * 256)
		lowest, highest = math.min(lowest, ground), math.max(highest, ground)
	end
	TestKit.truthy(highest < -40, "the foot of the hill is at " .. highest)
	TestKit.truthy(lowest > -64, "and in no pit: " .. lowest)
end

suite["one walks from the shrine's floor down to the valley and back up, on any of the four roads, without a jump"] = function()
	local built = BuiltWorld.get()
	for index = 1, 4 do
		local path = built.shape.PATHS[index]
		local first = path.points[1]
		local long = math.sqrt(first.x ^ 2 + first.z ^ 2)
		local x, z = first.x / long, first.z / long
		local steps: { [any]: boolean } = {}
		local flight = 0
		for _, side in { -4.5, 0, 4.5 } do
			local last: number?, landing: number? = nil, nil
			for r = 56, built.shape.HILL.foot, 0.5 do
				local px, pz = x * r - z * side, z * r + x * side
				local height, part = BuiltWorld.support(px, (last or 0) + 6, pz)
				if last then
					TestKit.truthy(
						math.abs(height - last) < 1.6,
						string.format(
							"%s: a step of %.2f at %.0f studs (%s)",
							path.name,
							height - last,
							r,
							if part then part.Name else "ground"
						)
					)
				end
				if r % 4 == 0 then
					TestKit.truthy(
						(landing or height) - height < 3.6,
						string.format("%s falls away at %.0f studs", path.name, r)
					)
					landing = height
				end
				last = height
				if part and part.Name == "HillStep" and not steps[part] then
					steps[part] = true
					flight += 1
				end
			end
			TestKit.truthy((last :: number) < -45, path.name .. " ends in the valley")
		end
		TestKit.truthy(flight >= 36, path.name .. " goes down on stone: " .. flight .. " steps")
	end
end

suite["the sky over the spawn is open"] = function()
	for _, item in BuiltWorld.get().parts do
		local x, y, z = BuiltWorld.reach(item)
		local at = item.CFrame.Position
		if at.Y + y > 14 and item.Transparency < 0.9 then
			local dx = math.max(0, math.abs(at.X) - x)
			local dz = math.max(0, math.abs(at.Z - 26) - z)
			TestKit.truthy(
				dx * dx + dz * dz > 24 * 24,
				item:GetFullName() .. " hangs over the spawn"
			)
		end
	end
end

-- Walls, ends, undersides and slopes as well as tops, whatever they are made of, at any size, and also when they are not
-- quite on one plane: from across the valley the depth buffer cannot tell five hundredths of a stud apart.
suite["no two faces anybody can see lie within 0.05 studs of one plane, whichever way they look"] = function()
	local built = BuiltWorld.get()
	local planes = built.engine.server("World/Builder/Planes")
	local separate = built.engine.server("World/Builder/Separate")
	local index = planes.index(built.parts)
	TestKit.truthy(#index.solids > 25000, "solids looked at: " .. #index.solids)
	local clashes = planes.clashes(index, 0.05, separate.ground(built.land))
	local shown = {}
	for i = 1, math.min(8, #clashes) do
		local clash = clashes[i]
		table.insert(
			shown,
			string.format(
				"%s / %s, %.3f apart at %.0f, %.0f, %.0f",
				clash.a.part.Name,
				clash.b.part.Name,
				clash.gap,
				clash.at[1],
				clash.at[2],
				clash.at[3]
			)
		)
	end
	TestKit.equal(#clashes, 0, "faces that shimmer: " .. table.concat(shown, "; "))
	TestKit.equal(built.stats.shimmer, 0, "the builder knows of none either")
	TestKit.truthy(built.stats.parted > 4000, "and it had work to do: " .. built.stats.parted)
	-- a foot must not find a ledge where the eye was to be pleased
	TestKit.truthy(built.stats.lip < 0.17, "what one stands on moved by " .. built.stats.lip)
end

suite["the finder sees walls, ends, rounds and slopes, and leaves alone what cannot shimmer"] = function()
	local engine = BuiltWorld.get().engine
	local planes = engine.server("World/Builder/Planes")
	local kit = engine.server("World/Builder/Kit")
	local folder = Engine.roblox.Instance.new("Folder")
	local skin = kit.SKIN.stone
	local function count(...: any): number
		return #planes.clashes(planes.index({ ... }), 0.05)
	end
	local function box(x: number, y: number, z: number, size: any, turn: number?): any
		return kit.part(
			folder,
			"Box",
			CFrame.new(x, y, z) * CFrame.Angles(0, turn or 0, 0),
			size,
			skin
		)
	end
	local cube = Vector3.new(4, 4, 4)
	TestKit.equal(count(box(0, 0, 0, cube), box(9, 0, 0, cube)), 0, "apart")
	-- overlapping by half along X: top, bottom, front and back are shared
	TestKit.equal(count(box(0, 0, 0, cube), box(2, 0, 0, cube)), 4, "side by side")
	TestKit.equal(count(box(0, 0, 0, cube), box(4, 0, 0, cube)), 0, "they only meet")
	TestKit.equal(count(box(0, 0, 0, cube), box(2, 0.06, 0.06, cube)), 0, "a step between them")
	TestKit.equal(count(box(0, 0, 0, cube), box(2, 0.04, 0.06, cube)), 2, "too small a step")
	TestKit.equal(count(box(0, 0, 0, cube), box(2, 0, 0, cube, 0.3)), 2, "turned: only the ends")
	-- a third part over all of it
	local lid = box(0, 0, 0, Vector3.new(12, 12, 12))
	TestKit.equal(count(box(0, 0, 0, cube), box(2, 0.01, 0, cube), lid), 0, "nobody sees it")
	TestKit.equal(
		count(box(0, 0, 0, cube), box(2, 0, 0, cube), lid),
		1,
		"but tops at exactly one height count: the cover may break"
	)
	local glass = box(0, 0, 0, Vector3.new(12, 12, 12))
	glass.Transparency = 0.5
	TestKit.equal(count(box(0, 0, 0, cube), box(2, 0, 0, cube), glass), 4, "seen through glass")
	local function drum(y: number, wide: number): any
		return kit.drum(folder, "Drum", CFrame.new(0, y, 0), 3, wide, skin)
	end
	TestKit.equal(count(drum(0, 4), drum(1, 4)), 1, "two rounds on one axis")
	TestKit.equal(count(drum(0, 4), drum(1, 4.2)), 0, "one wider")
	TestKit.equal(count(drum(0, 4), drum(0, 5)), 2, "both ends")
	local function wedge(x: number): any
		return kit.wedge(folder, "Wedge", CFrame.new(x, 0, 0), cube, skin)
	end
	TestKit.equal(count(wedge(0), wedge(2)), 3, "bottom, back and slope")
	folder:Destroy()
end

suite["no two level tops share a plane, so nothing shimmers"] = function()
	local cells: { [string]: { any } } = {}
	local shown: { [string]: number } = {}
	local clashes = 0
	for _, part in BuiltWorld.get().parts do
		if part.Transparency > 0.4 or not part:IsA("Part") or part.Shape.Name ~= "Block" then
			continue
		end
		if part.CFrame.UpVector.Y < 0.9999 then
			continue
		end
		local right, at = part.CFrame.RightVector, part.CFrame.Position
		local me = {
			part = part,
			x = at.X,
			z = at.Z,
			top = at.Y + part.Size.Y / 2,
			rx = right.X,
			rz = right.Z,
			hx = part.Size.X / 2,
			hz = part.Size.Z / 2,
		}
		local far = math.sqrt(me.hx ^ 2 + me.hz ^ 2)
		if far > 60 then
			continue
		end
		local seen: { [any]: boolean } = {}
		for cx = math.floor((at.X - far) / 12), math.floor((at.X + far) / 12) do
			for cz = math.floor((at.Z - far) / 12), math.floor((at.Z + far) / 12) do
				local key = cx .. "," .. cz
				local cell = cells[key] or {}
				cells[key] = cell
				for _, other in cell do
					if seen[other] or math.abs(other.top - me.top) > 0.004 then
						continue
					end
					seen[other] = true
					if other.part.Color == part.Color and other.part.Material == part.Material then
						continue
					end
					-- separating axes of two rectangles; a shallow touch does not count
					local ox, oz = other.x - me.x, other.z - me.z
					local apart = false
					for _, axis in
						{
							{ me.rx, me.rz },
							{ -me.rz, me.rx },
							{ other.rx, other.rz },
							{ -other.rz, other.rx },
						}
					do
						local function half(box: any): number
							return math.abs(box.rx * axis[1] + box.rz * axis[2]) * box.hx
								+ math.abs(-box.rz * axis[1] + box.rx * axis[2]) * box.hz
						end
						if
							math.abs(ox * axis[1] + oz * axis[2])
							> half(me) + half(other) - 0.15
						then
							apart = true
							break
						end
					end
					if not apart then
						clashes += 1
						local name = part.Name .. " / " .. other.part.Name
						shown[name] = (shown[name] or 0) + 1
					end
				end
				table.insert(cell, me)
			end
		end
	end
	local list = {}
	for name, amount in shown do
		table.insert(list, amount .. " " .. name)
	end
	table.sort(list)
	TestKit.equal(clashes, 0, "coplanar tops: " .. table.concat(list, "; "))
end

suite["an Awakening at a shrine, on a bridge, on stairs or by a wall: no camera is in the masonry or the ground"] = function()
	local built = BuiltWorld.get()
	local planes = built.engine.server("World/Builder/Planes")
	local cameras = built.engine.client("Vfx/UltCameras")
	local ground = built.engine.server("World/Builder/Separate").ground(built.land)
	local index = planes.index(built.parts)
	local function filled(at: any): boolean
		return planes.filled(index, { at.X, at.Y, at.Z }) or ground(at.X, at.Y, at.Z) > at.Y
	end
	local function reach(from: any, way: any): number
		local long = way.Magnitude
		local unit = way.Unit
		for walked = 0, long, 0.4 do
			if filled(from + unit * walked) then
				return math.max(0, walked - 0.8)
			end
		end
		return if filled(from + way) then math.max(0, long - 0.8) else long
	end
	local spots: { any } = {}
	for i, model in tagged("ValleyBeacon") do
		local place = model:GetAttribute("Place")
		table.insert(spots, (place * CFrame.new(0, 0, if i % 2 == 0 then -7 else 7)).Position)
	end
	for _, path in built.shape.PATHS do
		local middle = path.points[math.ceil(#path.points / 2)]
		table.insert(spots, Vector3.new(middle.x, built.shape.height(middle.x, middle.z), middle.z))
	end
	TestKit.truthy(#spots > 30, "places looked at: " .. #spots)
	local clock = { release = 3.4, holdUntil = 7.4 }
	for i, spot in spots do
		local feet = BuiltWorld.support(spot.X, spot.Y + 5, spot.Z)
		local base = Vector3.new(spot.X, feet, spot.Z)
		local eyes = base + Vector3.new(0, cameras.EYES, 0)
		if filled(eyes) then
			continue
		end
		local class = cameras.CLASSES[i % 4 + 1]
		local shot, guard = cameras.shot(class, clock), cameras.guard(reach)
		local turn = i * 1.7
		local forward = Vector3.new(math.sin(turn), 0, math.cos(turn))
		for t = 0, 7.4, 0.15 do
			local at = guard(eyes, shot(base, forward, t).Position, t)
			TestKit.falsy(
				filled(at),
				string.format(
					"%s at %.0f %.0f %.0f, %.2f s: the camera is inside",
					class,
					base.X,
					base.Y,
					base.Z,
					t
				)
			)
			TestKit.truthy(at.Y >= eyes.Y - 0.01, class .. " below his eyes")
		end
	end
end

suite["nobody walks out of the valley, and every biome lies inside the ring"] = function()
	local built = BuiltWorld.get()
	local ring = {}
	for _, item in built.solids do
		if item.part.Name == "Containment" then
			table.insert(ring, item.part)
		end
	end
	for degrees = 0, 359, 2 do
		local x, z = math.cos(math.rad(degrees)), math.sin(math.rad(degrees))
		local edge = built.shape.edge(math.rad(degrees))
		local stopped = false
		for distance = edge - 30, edge + 30, 1.5 do
			local at = Vector3.new(x * distance, 60, z * distance)
			for _, wall in ring do
				local own = wall.CFrame:PointToObjectSpace(at)
				local half = wall.Size / 2
				if math.abs(own.X) < half.X + 1 and math.abs(own.Z) < half.Z + 0.5 then
					stopped = true
					break
				end
			end
			if stopped then
				break
			end
		end
		TestKit.truthy(stopped, "a gap in the ring at " .. degrees .. " degrees")
	end
	for name, corner in built.shape.CORNERS do
		TestKit.truthy(
			built.shape.reach(corner.x, corner.z) < built.shape.PLAY_RADIUS - 100,
			name .. " is inside"
		)
	end
	for name, land in built.shape.OUTLANDS do
		TestKit.truthy(
			built.shape.reach(land.x, land.z) < built.shape.PLAY_RADIUS - 60,
			name .. " is inside"
		)
	end
end

suite["the place is downloaded whole: it does not stream, and nothing in it still asks to"] = function()
	local project: any = serde.decode("json", fs.readFile("default.project.json"))
	local properties = project.tree.Workspace["$properties"]
	TestKit.equal(properties.StreamingEnabled, false, "default.project.json turns streaming off")
	for name in properties do
		TestKit.truthy(
			name == "StreamingEnabled" or not string.find(name, "Stream", 1, true),
			name .. " tunes streaming that is off"
		)
	end
end

-- Live sync cannot write Workspace.StreamingEnabled, so a development place may still have it on: it must stay playable.
suite["left on by mistake, streaming still keeps the arenas and delivers tagged things whole"] = function()
	local built = BuiltWorld.get()
	for _, zone in { "ConfluenceShrine", "AshenColosseum" } do
		local structure = built.world[zone]:FindFirstChild("Structure")
		TestKit.truthy(structure, zone .. " has its structure")
		TestKit.equal(structure.ModelStreamingMode.Name, "Persistent", zone)
		for _, child in built.world[zone]:GetChildren() do
			TestKit.falsy(child:IsA("BasePart"), child:GetFullName() .. " could stream out alone")
		end
	end
	for _, tag in { "ReactiveProp", "ValleySway", "ValleyGate", "ValleyTreasure", "ValleyBeacon" } do
		for _, model in tagged(tag) do
			TestKit.truthy(
				model.ModelStreamingMode.Name ~= "Default",
				model:GetFullName() .. " could arrive in pieces"
			)
		end
	end
end

suite["every launch pad throws clear of the scenery and onto ground"] = function()
	local built = BuiltWorld.get()
	local launch = built.engine.shared("World/LaunchMath")
	for _, pad in tagged("ValleyLaunchPad") do
		local start = pad.CFrame.Position + Vector3.new(0, 3, 0)
		local aim = pad:GetAttribute("Target") + Vector3.new(0, 3, 0) - start
		local plan = launch.solve(aim.X, aim.Y, aim.Z, pad:GetAttribute("Arc"), 196.2)
		for i = 4, 46 do
			local x, y, z = launch.at(plan, plan.flight * i / 50, 196.2)
			local at = start + Vector3.new(x, y, z)
			TestKit.truthy(
				at.Y > built.shape.height(at.X, at.Z) + 1,
				string.format("the flight meets the land at %.0f %.0f %.0f", at.X, at.Y, at.Z)
			)
			for _, item in built.solids do
				if
					item.part.Transparency < 1
					and math.abs(at.X - item.at.X) < item.x
					and math.abs(at.Y - item.at.Y) < item.y
					and math.abs(at.Z - item.at.Z) < item.z
				then
					local own = item.part.CFrame:PointToObjectSpace(at)
					local half = item.part.Size / 2
					TestKit.falsy(
						math.abs(own.X) < half.X
							and math.abs(own.Y) < half.Y
							and math.abs(own.Z) < half.Z,
						"the flight meets " .. item.part:GetFullName()
					)
				end
			end
		end
		local target = pad:GetAttribute("Target")
		local under = BuiltWorld.support(target.X, target.Y + 6, target.Z)
		TestKit.truthy(
			math.abs(target.Y - under) < 1.6,
			string.format("%s lands %.1f studs off the ground", pad:GetFullName(), target.Y - under)
		)
	end
end

return suite
