--!strict
-- What the valley is dressed with beyond what was baked: ground that is not sown evenly, small finds and scenes where the
-- land lets them stand, never on a path, and mountains all the way round that take the colour of the air.
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local QualityPresets = require("../src/shared/World/QualityPresets")
local TestKit = require("./TestKit")
local WorldShape = require("../src/shared/World/WorldShape")

local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local CFrame = Engine.roblox.CFrame

local function loaded(name: string): any
	return Engine.new().client(name)
end

suite["the ground is not sown evenly: meadows, hollows, and more kinds than before, each where it belongs"] = function()
	local cover = loaded("World/GroundCover")
	local meadow, hollow, plain = 0, 0, 0
	for x = -400, 400, 10 do
		for z = -400, 400, 10 do
			local mood = cover.clump(x, z)
			TestKit.truthy(mood >= -1 and mood <= 1)
			-- neighbours are alike: it is a land, not a noise
			TestKit.truthy(math.abs(mood - cover.clump(x + 2, z)) < 0.5, "a step at " .. x)
			if mood > 0.24 then
				meadow += 1
			elseif mood < -0.3 then
				hollow += 1
			else
				plain += 1
			end
		end
	end
	local all = meadow + hollow + plain
	for name, share in { meadow = meadow / all, hollow = hollow / all, plain = plain / all } do
		TestKit.truthy(share > 0.1 and share < 0.75, name .. " " .. share)
	end
	local function kinds(realm: string, material: string, mood: number): { [string]: number }
		local out: { [string]: number } = {}
		for i = 0, 199 do
			local name = cover.pick(realm, material, i / 200, mood) or "none"
			out[name] = (out[name] or 0) + 1
		end
		return out
	end
	TestKit.truthy(kinds("Valley", "LeafyGrass", 0.5).bloom > 50, "flowers in a meadow")
	TestKit.truthy(kinds("Valley", "LeafyGrass", -0.6).mushroom, "mushrooms in a hollow")
	TestKit.equal(kinds("Valley", "LeafyGrass", 0).mushroom, nil, "and nowhere else")
	TestKit.equal(kinds("Valley", "Snow", 0.6).bloom, nil, "nothing blooms in snow")
	TestKit.equal(kinds("Caldera", "Basalt", 0.6).bloom, nil, "nor on hot stone")
end

suite["small finds: a few to a land, always the same, off every path and on level ground"] = function()
	local cover = loaded("World/GroundCover")
	local found, looked = 0, 0
	for x = -45, 45 do
		for z = -45, 45 do
			looked += 1
			if cover.hasFind(x, z) then
				found += 1
				local wx, wz = (x + 0.5) * 10, (z + 0.5) * 10
				TestKit.truthy(
					WorldShape.pathDistance(wx, wz) >= 7,
					"in the way at " .. wx .. " " .. wz
				)
				TestKit.truthy(WorldShape.slope(wx, wz) < 0.25)
				TestKit.truthy(cover.hasFind(x, z), "and there again")
			end
		end
	end
	TestKit.truthy(found >= 12 and found <= looked * 0.026, found .. " in all")
end

suite["every scene has a place: open, level, dry, off the paths, near where it was wished for, no two on one spot"] = function()
	local nooks = loaded("World/Nooks")
	local places: { any } = {}
	local kinds: { [string]: boolean } = {}
	for _, wish in nooks.wishes() do
		local x, z = nooks.seek(wish[2], wish[3])
		TestKit.truthy(x, wish[1] .. " finds nowhere to stand")
		TestKit.truthy(math.sqrt((x - wish[2]) ^ 2 + (z - wish[3]) ^ 2) < 90, "near its wish")
		TestKit.truthy(WorldShape.pathDistance(x, z) >= 9, wish[1] .. " in the way")
		TestKit.truthy(WorldShape.reach(x, z) < WorldShape.PLAY_RADIUS, "where one can go")
		local level = WorldShape.waterLevel(x, z)
		TestKit.truthy(level == nil or WorldShape.height(x, z) > level, "dry")
		for _, other in places do
			TestKit.truthy((other - Vector3.new(x, 0, z)).Magnitude > 40, "apart")
		end
		table.insert(places, Vector3.new(x, 0, z))
		kinds[wish[1]] = true
	end
	TestKit.truthy(#places >= 10)
	-- wished for in the middle of a path, it stands beside it
	local tried = 0
	for i = 0, 400 do
		local angle, out = i * 0.61, 170 + i % 23 * 10
		local x, z = math.cos(angle) * out, math.sin(angle) * out
		if tried < 8 and WorldShape.pathDistance(x, z) < 2 then
			local there, across = nooks.seek(x, z)
			if there then
				tried += 1
				TestKit.truthy(WorldShape.pathDistance(there, across) >= 9, "on a path")
			end
		end
	end
	TestKit.truthy(tried >= 2, "no path was tried")
	for kind in nooks.SCENES do
		TestKit.truthy(kinds[kind], kind .. " is nowhere")
	end
end

suite["a scene is there as one comes near, in nobody's way, and is given up when one leaves; none on Low"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine = g.engine
	local nooks = engine.client("World/Nooks")
	local wish = nooks.wishes()[1]
	local x, z = nooks.seek(wish[2], wish[3])
	local ground = WorldShape.height(x, z)
	engine.raycast = function(from: any)
		return {
			Position = Vector3.new(from.X, WorldShape.height(from.X, from.Z), from.Z),
			Normal = Vector3.new(0, 1, 0),
			Material = Engine.roblox.Enum.Material.LeafyGrass,
			Instance = engine.workspace.Terrain,
		}
	end
	-- only the eye goes there: a body would be fetched back
	local function stand(at: any)
		engine.workspace.CurrentCamera.CFrame = CFrame.new(at)
		engine.advance(8)
	end
	local near = Vector3.new(x + 20, ground + 8, z)
	stand(near)
	local n, parts = nooks.count()
	TestKit.truthy(n >= 1 and parts >= 8, n .. " of " .. parts)
	local folder = engine.workspace.Valley.ClientEffects.Nooks
	for _, part in folder:GetChildren() do
		TestKit.falsy(part.CanCollide or part.CanQuery or part.CanTouch, "nobody runs into it")
		TestKit.truthy(part.Transparency < 0.5, "it is there")
	end
	for _ = 1, 6 do
		stand(Vector3.new(-2000, 20, -2000))
		TestKit.equal((nooks.count()), 0, "given up")
		TestKit.equal(#folder:GetChildren(), 0, "and out of the world")
		stand(near)
	end
	TestKit.equal(select(2, nooks.count()), parts, "the same again, and no more")
	engine.client("World/Graphics").setPreset("Low")
	engine.advance(3)
	TestKit.equal((nooks.count()), 0)
end

suite["mountains all the way round, each range higher and paler than the one before, and in the colour of the air"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine = g.engine
	local ridges, graphics = engine.client("World/Ridges"), engine.client("World/Graphics")
	local counts: { [string]: number } = {}
	for _, name in { "Low", "Medium", "High" } do
		graphics.setPreset(name)
		engine.advance(1)
		counts[name] = ridges.count()
	end
	TestKit.truthy(counts.Low > 20 and counts.Low < counts.Medium and counts.Medium < counts.High)
	TestKit.truthy(counts.High <= 190, "few enough: " .. counts.High)
	local folder = engine.workspace.Valley.ClientEffects.Ridges
	TestKit.equal(#folder:GetChildren(), counts.High, "nothing of the others is left")
	local covered = table.create(24, false)
	local air = engine.client("World/BiomeController").current.air
	local near, far = { n = 0, off = 0, high = 0 }, { n = 0, off = 0, high = 0 }
	for _, part in folder:GetChildren() do
		local at = part.CFrame.Position
		local flat = math.sqrt(at.X ^ 2 + at.Z ^ 2)
		TestKit.truthy(
			flat > WorldShape.edge(math.atan2(at.Z, at.X)) + 250,
			"beyond where anybody goes: " .. flat
		)
		TestKit.truthy(at.Y - part.Size.Y / 2 < 0, "it rises from below the valley's floor")
		TestKit.falsy(part.CanCollide or part.CanQuery or part.CastShadow)
		-- the bearings it stands before
		local half = math.atan(part.Size.Z / 2 / flat) * 0.6 -- not out to where a slope runs into the ground
		for step = -4, 4 do
			local bearing = (math.atan2(at.Z, at.X) + half * step / 4) / (math.pi * 2) % 1
			covered[math.floor(bearing * 24) + 1] = true
		end
		local off = math.abs(part.Color.R * 255 - air[1])
			+ math.abs(part.Color.G * 255 - air[2])
			+ math.abs(part.Color.B * 255 - air[3])
		local range = if flat < 1450 then near elseif flat > 2000 then far else nil
		if range then
			range.n += 1
			range.off += off
			range.high += part.Size.Y
		end
	end
	for bearing, there in covered do
		TestKit.truthy(there, "a gap at bearing " .. bearing)
	end
	TestKit.truthy(near.n > 10 and far.n > 10)
	TestKit.truthy(far.off / far.n < near.off / near.n * 0.6, "the far ones are nearly air")
	TestKit.truthy(far.high / far.n > near.high / near.n * 1.5, "and higher")
	TestKit.truthy(QualityPresets.get("High").coverParts >= 720, "a fifth more on the ground")
end

return suite
