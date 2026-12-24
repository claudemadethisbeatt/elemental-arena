--!strict
--[[
	The rich look and what pays for it: light that keeps the readability guide's bounds however far it goes, a horizon that
	is never soft in a fight, ground cover and leaves that stay where they belong and inside their number, and effects in
	layers that all come from pools and all end. What it looks like is for a person in Studio (STUDIO_TEST_PLAN S49).
]]
local fs = require("@lune/fs")
local serde = require("@lune/serde")

local Biomes = require("../src/shared/World/Biomes")
local Classes = require("../src/shared/Config/Classes")
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local QualityPresets = require("../src/shared/World/QualityPresets")
local TestKit = require("./TestKit")
local WeatherCycle = require("../src/shared/World/WeatherCycle")
local WorldShape = require("../src/shared/World/WorldShape")
local suite: TestKit.Suite = {}

local CFrame, Vector3 = Engine.roblox.CFrame, Engine.roblox.Vector3
local SHOWCASE = QualityPresets.SHOWCASE
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }

local function light(rgb: { number }): number
	return (rgb[1] + rgb[2] + rgb[3]) / 3
end

local function started(preset: string): (any, any)
	local g = Play.boot({ raw = true, studio = true })
	Play.start(g)
	g.engine.client("World/Graphics").setPreset(preset)
	g.engine.advance(0.3)
	return g.engine, g.player
end

suite["the rich mood of every biome, in every weather, stays inside the guide: no neon, no white, no black, no fog"] = function()
	local limits, rich, floor = Biomes.LIMITS, Biomes.LIMITS.rich, WeatherCycle.FLOOR
	for name, entry in Biomes.LIST do
		for _, kind in { "Golden", "Ember", "Drizzle", "Fog", "Squall", "Storm" } do
			local mood = WeatherCycle.apply(entry.rich, kind)
			local where = name .. " in " .. kind
			TestKit.truthy(mood.bloom <= limits.bloomMost, where .. " bloom")
			TestKit.truthy(mood.bloomThreshold >= limits.bloomThresholdLeast, where .. " threshold")
			TestKit.truthy(mood.exposure <= limits.exposureMost, where .. " exposure")
			TestKit.truthy(mood.density <= limits.densityMost, where .. " density")
			TestKit.truthy(mood.clock >= rich.clockLeast, where .. " clock " .. mood.clock)
			TestKit.truthy(mood.clock <= rich.clockMost, where .. " clock " .. mood.clock)
			TestKit.truthy(mood.brightness <= rich.brightnessMost, where .. " brightness")
			TestKit.truthy(mood.rays <= rich.raysMost, where .. " rays")
			TestKit.truthy(mood.contrast <= rich.contrastMost, where .. " contrast")
			TestKit.truthy(mood.saturation <= rich.saturationMost, where .. " saturation")
			if mood.cavernSound < 0.5 then
				TestKit.truthy(mood.brightness >= floor.brightness, where .. " is dark")
				TestKit.truthy(light(mood.outdoor) >= floor.outdoor, where .. " outdoors")
				TestKit.truthy(light(mood.ambient) >= floor.ambient, where .. " has black shadows")
			end
		end
		TestKit.truthy(
			light(entry.rich.ambient) < light(entry.mood.ambient),
			name .. "'s shade is deeper than before"
		)
	end
	-- four biomes, four characters
	local list = Biomes.LIST
	TestKit.truthy(list.Valley.rich.air[1] > list.Valley.rich.air[3] + 40, "the valley is golden")
	TestKit.truthy(list.Mere.rich.air[3] > list.Mere.rich.air[1] + 20, "the mere is turquoise")
	TestKit.truthy(list.Moor.rich.haze < list.Valley.rich.haze, "the moor is clear")
	TestKit.truthy(list.Caldera.rich.decay[1] > 1.6 * list.Caldera.rich.decay[3], "the ash glows")
end

suite["the showcase's light: written with every property in its range, back to High's without a trace"] = function()
	local engine, player = started("High")
	local lighting = engine.game:GetService("Lighting")
	local terrain = engine.workspace.Terrain
	player.place(Vector3.new(0, 3, 8))
	local function reading(): { [string]: any }
		local focus = lighting:FindFirstChild("ValleyDepthOfFieldEffect")
		local rays = lighting:FindFirstChildOfClass("SunRaysEffect")
		local bloom = lighting:FindFirstChildOfClass("BloomEffect")
		return {
			clock = lighting.ClockTime,
			brightness = lighting.Brightness,
			soft = lighting.ShadowSoftness,
			ambient = tostring(lighting.Ambient),
			water = tostring(terrain.WaterColor),
			clear = terrain.WaterTransparency,
			shine = terrain.WaterReflectance,
			wave = terrain.WaterWaveSize,
			rays = rays.Intensity,
			spread = rays.Spread,
			bloom = bloom.Intensity,
			threshold = bloom.Threshold,
			far = focus.FarIntensity,
			near = focus.NearIntensity,
			sharpTo = focus.FocusDistance + focus.InFocusRadius,
			sharpFrom = focus.FocusDistance - focus.InFocusRadius,
		}
	end
	engine.advance(3)
	local before = reading()
	engine.client("World/Graphics").setPreset(SHOWCASE)
	engine.advance(3)
	local rich = reading()
	TestKit.truthy(rich.clock > before.clock + 0.8, "the sun stands lower")
	TestKit.truthy(rich.rays > before.rays and rich.rays <= 0.2, "shafts: " .. rich.rays)
	TestKit.truthy(rich.bloom < 0.3001 and rich.threshold >= 1.25, "and no more bloom")
	TestKit.truthy(rich.clear < before.clear + 0.05 and rich.shine <= 1, "deep water")
	TestKit.truthy(rich.wave <= 1 and rich.clear >= 0.3)
	TestKit.truthy(
		rich.far > 0 and rich.far <= 0.2 and rich.near == 0,
		"a soft horizon, only there"
	)
	TestKit.truthy(rich.sharpFrom <= 0 and rich.sharpTo >= 300, "every fight is in focus")
	-- a cloud takes a little of the sun and gives it back
	local least, most = math.huge, 0
	for _ = 1, 120 do
		engine.advance(0.5)
		least, most = math.min(least, lighting.Brightness), math.max(most, lighting.Brightness)
	end
	TestKit.truthy(least < most * 0.985, "clouds pass")
	TestKit.truthy(least > most * 0.86, "and it is never dark: " .. least / most)
	engine.client("World/Graphics").setPreset("High")
	engine.advance(3)
	for name, value in reading() do
		TestKit.equal(value, before[name], name .. " is as it was")
	end
end

suite["nobody fights a blurred horizon: a blow, a dash, an Awakening or a cutscene sharpens it at once"] = function()
	local engine, player = started(SHOWCASE)
	engine.advance(12)
	local focus = engine.game:GetService("Lighting"):FindFirstChild("ValleyDepthOfFieldEffect")
	local character, camera = player.Character, engine.workspace.CurrentCamera
	local function settles(message: string)
		TestKit.truthy(focus.FarIntensity > 0.1, message .. ": soft " .. focus.FarIntensity)
	end
	settles("at peace")
	local CAUSES: { [string]: (on: boolean) -> () } = {
		dash = function(on)
			character:SetAttribute("CombatState", if on then "Dashing" else "Idle")
		end,
		blow = function(on)
			local now = engine.workspace:GetServerTimeNow()
			character:SetAttribute("InCombatUntil", if on then now + 60 else now - 1)
		end,
		awakening = function(on)
			local now = engine.workspace:GetServerTimeNow()
			character:SetAttribute("CombatAwakeningUntil", if on then now + 60 else now - 1)
		end,
		cutscene = function(on)
			camera.CameraType = Engine.roblox.Enum.CameraType[if on then "Scriptable" else "Custom"]
		end,
	}
	for name, set in CAUSES do
		set(true)
		engine.advance(0.5)
		TestKit.equal(focus.FarIntensity, 0, name)
		set(false)
		engine.advance(if name == "awakening" then 11 else 3) -- its cutscene holds the camera to its end
		settles("after the " .. name)
	end
end

suite["ground cover: inside its number, under the shin, on bare ground only, the same every time, none on Low"] = function()
	local engine, player = started(SHOWCASE)
	local cover = engine.client("World/GroundCover")
	local params = QualityPresets.get(SHOWCASE)
	local effects = engine.workspace.Valley.ClientEffects
	local camera = engine.workspace.CurrentCamera
	-- a flat land of leafy grass at the height the shape gives, with a paved square and a pond
	local grass, water = Engine.roblox.Enum.Material.LeafyGrass, Engine.roblox.Enum.Material.Water
	local paving = Engine.roblox.Instance.new("Part")
	engine.raycast = function(from: any)
		local at = Vector3.new(from.X, WorldShape.height(from.X, from.Z), from.Z)
		local paved, wet = from.X > 210, from.Z > 210
		return {
			Position = at,
			Normal = Vector3.new(
				WorldShape.height(from.X - 1, from.Z) - WorldShape.height(from.X + 1, from.Z),
				2,
				WorldShape.height(from.X, from.Z - 1) - WorldShape.height(from.X, from.Z + 1)
			).Unit,
			Material = if wet then water else grass,
			Instance = if paved then paving else engine.workspace.Terrain,
		}
	end
	local function stand(x: number, z: number, seconds: number)
		local at = Vector3.new(x, WorldShape.height(x, z) + 8, z)
		player.place(at)
		camera.CFrame = CFrame.new(at)
		engine.advance(seconds)
	end
	local function lying(x: number, z: number): { string }
		local out = {}
		for _, part in effects:GetChildren() do
			if part.Name ~= "Cover" then
				continue
			end
			local at = part.CFrame.Position
			if at.Y > -900 then
				TestKit.falsy(part.CanCollide or part.CanQuery or part.CanTouch, "in the way")
				TestKit.falsy(part.CastShadow)
				TestKit.truthy(at.X <= 212 and at.Z <= 212, "on paving or in water")
				local over = at.Y - WorldShape.height(at.X, at.Z)
				TestKit.truthy(over < cover.HIGHEST and over > -1, "it stands " .. over)
				if math.abs(at.X - x) < 12 and math.abs(at.Z - z) < 12 then
					local flat = part.CFrame.UpVector
					if math.abs(flat.Y) < 0.02 then -- what the wind does not move
						table.insert(out, string.format("%.2f %.2f", at.X, at.Z))
					end
				end
			end
		end
		table.sort(out)
		return out
	end
	stand(170, 170, 4)
	local first = lying(170, 170)
	local _, made = cover.count()
	TestKit.truthy(#first > 30, "dense at one's feet: " .. #first)
	TestKit.truthy(made <= params.coverParts, "parts: " .. made)
	-- a long walk and back
	for i = 1, 8 do
		stand(170 - i * 45, 170, 1)
		_, made = cover.count()
		TestKit.truthy(made <= params.coverParts, "parts on the way: " .. made)
	end
	TestKit.equal(#lying(170, 170), 0, "what is far behind is taken up")
	stand(170, 170, 4)
	TestKit.equal(table.concat(lying(170, 170), "\n"), table.concat(first, "\n"), "the same again")
	local last = made
	for _, name in { "Ultra", "High", "Medium" } do
		engine.client("World/Graphics").setPreset(name)
		engine.advance(1)
		stand(168, 168, 3)
		_, made = cover.count()
		TestKit.truthy(made > 0 and made <= QualityPresets.get(name).coverParts, name .. made)
		TestKit.truthy(made < last, "a lower preset gives parts back")
		last = made
	end
	engine.client("World/Graphics").setPreset("Low")
	engine.advance(1)
	local cells, left = cover.count()
	TestKit.equal(cells + left, 0, "Low has none at all")
end

local function loadFading(): any
	return Engine.new().client("World/Fading")
end

suite["the edge of what is drawn: it only ever thins with distance, whole near by and nothing at the reach"] = function()
	local fading = loadFading()
	for _, reach in { 50, 72, 104, 152 } do
		local last = 1
		TestKit.equal(fading.band(0, reach), 1)
		TestKit.equal(fading.band(reach * 0.59, reach), 1, "whole where one looks")
		for far = 0, reach + 20, 0.5 do
			local now = fading.band(far, reach)
			TestKit.truthy(now <= last and now >= 0, "it never grows with distance")
			TestKit.truthy(last - now < 0.06, "and has no step: " .. last - now .. " at " .. far)
			last = now
		end
		TestKit.equal(fading.band(reach, reach), 0, "nothing at the edge")
	end
	TestKit.equal(fading.band(10, 0), 0, "a preset that draws none")
end

suite["walking, turning and changing the preset: no piece of ground cover appears or goes at a stroke, and none is lost"] = function()
	local engine, player = started(SHOWCASE)
	local cover = engine.client("World/GroundCover")
	local graphics = engine.client("World/Graphics")
	local effects = engine.workspace.Valley.ClientEffects
	local camera = engine.workspace.CurrentCamera
	engine.raycast = function(from: any)
		return {
			Position = Vector3.new(from.X, WorldShape.height(from.X, from.Z), from.Z),
			Normal = Vector3.yAxis,
			Material = Engine.roblox.Enum.Material.LeafyGrass,
			Instance = engine.workspace.Terrain,
		}
	end
	local before: { [any]: { any } } = {}
	local worst, looks = 0, 0
	local function look()
		local now: { [any]: { any } } = {}
		for _, part in effects:GetChildren() do
			if part.Name == "Cover" then
				local at = part.CFrame.Position
				local shown = if at.Y > -900 then 1 - part.Transparency else 0
				now[part] = { shown, at }
				local was = before[part]
				local then_ = if was then was[1] else 0
				if was and (was[2] - at).Magnitude > 2 then
					-- taken up and put down elsewhere within the frame: it has to have gone and to come
					worst = math.max(worst, shown, then_)
				else
					worst = math.max(worst, math.abs(shown - then_))
				end
				looks += 1
			end
		end
		for part, was in before do
			if now[part] == nil then
				worst = math.max(worst, was[1])
			end
		end
		before = now
	end
	local x = 170
	local function go(speed: number, seconds: number)
		for _ = 1, seconds * 60 do
			x -= speed / 60
			local at = Vector3.new(x, WorldShape.height(x, 170) + 8, 170)
			player.place(at)
			camera.CFrame = CFrame.new(at)
			engine.advance(1 / 60)
			look()
		end
	end
	go(0, 1)
	worst = 0 -- what lay there before the first look is no change
	go(30, 3) -- a sprint, and back
	go(-30, 1.5)
	graphics.setPreset("High")
	go(20, 2)
	TestKit.truthy(looks > 100000, "pieces looked at: " .. looks)
	TestKit.truthy(worst < 0.25, "the largest change in one frame: " .. worst)
	local _, made = cover.count()
	local most = QualityPresets.get("High").coverParts
	TestKit.truthy(made <= most, "back inside its number: " .. made)
	local there = 0
	for _, part in effects:GetChildren() do
		there += if part.Name == "Cover" then 1 else 0
	end
	TestKit.equal(there, made, "every part is known")
	graphics.setPreset("Low")
	go(0, 1.5)
	TestKit.equal(select(2, cover.count()), 0, "Low has none")
	TestKit.equal(cover.changing(), 0, "and none on its way")
	for _, part in effects:GetChildren() do
		TestKit.truthy(part.Name ~= "Cover", "one was left behind")
	end
end

suite["single leaves: they lie on their crown and go with it, never more than there may be, and none is left"] = function()
	local engine, player = started(SHOWCASE)
	local leaves = engine.client("World/LeafDressing")
	local sway = engine.client("World/FoliageSway")
	local kit, flora = engine.server("World/Builder/Kit"), engine.server("World/Builder/Flora")
	local world = engine.workspace.Valley
	-- the sway module learns of trees when it starts
	kit.begin(Vector3.zero)
	for i = 0, 5 do
		flora.tree(world, 150 + i * 9, 150, { height = 26, spread = 13, tone = flora.MAPLE })
	end
	sway.start()
	local at = Vector3.new(170, WorldShape.height(170, 150) + 8, 150)
	player.place(at)
	engine.workspace.CurrentCamera.CFrame = CFrame.new(at)
	engine.advance(3)
	local crowns, made = leaves.count()
	local most = QualityPresets.get(SHOWCASE).leafParts
	TestKit.truthy(crowns >= 3 and made > 600, crowns .. " crowns, " .. made .. " leaves")
	TestKit.truthy(made <= most, "leaves: " .. made)
	local masses = {}
	for _, item in world:GetDescendants() do
		if item.Name == "Leaves" and item:IsA("BasePart") then
			table.insert(masses, item)
		end
	end
	local looked = 0
	for i, leaf in world.ClientEffects:GetChildren() do
		if leaf.Name == "Leaf" and leaf.CFrame.Position.Y > -900 and i % 7 == 0 then
			looked += 1
			TestKit.falsy(leaf.CanCollide or leaf.CanQuery or leaf.CanTouch or leaf.CastShadow)
			local near = math.huge
			for _, mass in masses do
				near = math.min(
					near,
					(mass.CFrame.Position - leaf.CFrame.Position).Magnitude - mass.Size.X / 2
				)
			end
			TestKit.truthy(near < 1, "a leaf hangs in the air, " .. near .. " from its crown")
		end
	end
	TestKit.truthy(looked > 60)
	engine.client("World/Graphics").setPreset("High")
	engine.advance(4)
	crowns, made = leaves.count()
	TestKit.truthy(made <= QualityPresets.get("High").leafParts, "the parts go: " .. made)
	TestKit.truthy(crowns >= 1 and crowns <= 6, "a few trees keep their sprigs: " .. crowns)
	local sprigs = 0
	for _, leaf in world.ClientEffects:GetChildren() do
		if leaf.Name == "Leaf" and leaf.CFrame.Position.Y > -900 then
			sprigs += 1
			TestKit.equal(leaf.Shape.Name, "Wedge", "and nothing but those")
		end
	end
	TestKit.truthy(sprigs > 60, "sprigs: " .. sprigs)
	engine.client("World/Graphics").setPreset("Medium")
	engine.advance(4)
	crowns, made = leaves.count()
	TestKit.equal(crowns + made, 0, "none on Medium")
end

suite["shores: foam finds the edge of the water, stays few, and nothing floats where there is none"] = function()
	local engine, player = started(SHOWCASE)
	local water = engine.client("World/WaterLife")
	-- the mere has a beach, the moat has walls
	for name, ring in { mere = { 486, 57 }, moat = { 0, 75 } } do
		local wet, found = 0, 0
		for i = 0, 47 do
			local angle = i / 48 * math.pi * 2
			local x, z = ring[1] + math.cos(angle) * ring[2], math.sin(angle) * ring[2]
			local level = WorldShape.waterLevel(x, z)
			if level == nil or level <= WorldShape.height(x, z) then
				continue
			end
			wet += 1
			local edge = water.shore(x, z)
			if edge then
				found += 1
				local deep = level - WorldShape.height(edge.X, edge.Z)
				TestKit.truthy(deep > 0, name .. ": it is still water there")
			end
		end
		TestKit.truthy(
			wet > 20 and found > wet * 0.4,
			string.format("%s: shore found from %d of %d places", name, found, wet)
		)
	end
	TestKit.equal(water.shore(0, 300), nil, "dry land has none")
	local at = Vector3.new(486, 24, 40)
	player.place(at)
	engine.workspace.CurrentCamera.CFrame = CFrame.new(at)
	local most = 0
	for _ = 1, 30 do
		engine.advance(0.5)
		local now, made = water.count()
		most = math.max(most, now)
		TestKit.truthy(made <= QualityPresets.get(SHOWCASE).shoreRings)
	end
	TestKit.truthy(most >= 8, "lines at once: " .. most)
	engine.client("World/Graphics").setPreset("Low")
	engine.advance(5)
	TestKit.equal((water.count()), 0)
end

suite["layers: every class has its own, on every blow, from pools that hold, and all of it ends"] = function()
	local engine, player = started(SHOWCASE)
	local layers, lamps = engine.client("Vfx/Layers"), engine.client("Vfx/FxLights")
	local beams, parts = engine.client("Vfx/BeamFx"), engine.client("Vfx/FxParts")
	local ult = engine.client("Vfx/UltPresentation")
	local preset = QualityPresets.get(SHOWCASE)
	local shapes: { [string]: string } = {}
	for _, class in FOUR do
		player:SetAttribute("ClassId", class)
		engine.server("Combat").useStyle(Classes[class].style, player)
		engine.advance(0.2)
		local craft = layers.CRAFT[class]
		local look = craft.spark .. craft.linger
		TestKit.equal(
			shapes[look],
			nil,
			class .. " is made of what " .. tostring(shapes[look]) .. " is"
		)
		shapes[look] = class
		local lit, ribbons = 0, 0
		for i = 1, 24 do
			layers.cast(player.Character, i % 3 + 1, i % 2 == 0)
			layers.hit(player.Character, player.root.Position + Vector3.new(0, 0, -5), i % 2 == 0)
			layers.residue(class, player.root.Position, 5)
			engine.advance(0.08)
			local nowLit, madeLamps = lamps.counts()
			local nowBeams, madeBeams = beams.counts()
			lit, ribbons = math.max(lit, nowLit), math.max(ribbons, nowBeams)
			TestKit.truthy(madeLamps <= preset.combatLights, "lamps " .. madeLamps)
			TestKit.truthy(madeBeams <= preset.effectBeams, "beams " .. madeBeams)
			TestKit.truthy((parts.counts()) <= preset.effectParts, "parts")
			TestKit.truthy(layers.marks() <= 16, "marks " .. layers.marks())
		end
		TestKit.truthy(lit >= 3, class .. " lights the place")
		TestKit.truthy(ribbons >= 3, class .. " has ribbons")
		ult.castLocal(player.Character, "Heavy", class, nil, 100)
		engine.advance(26)
		TestKit.equal((lamps.counts()), 0, class .. ": no lamp is left on")
		TestKit.equal((beams.counts()), 0, class .. ": no ribbon is left")
		-- (a fighter left in peace shows a small sign of life now and then, from the same parts)
		TestKit.truthy(select(2, parts.counts()) <= 6, class .. ": no part is left")
		TestKit.equal(layers.marks(), 0, class .. ": no mark smokes for ever")
	end
	for _, folder in { "ElementalFxLights", "ElementalBeams", "ElementalFxParts" } do
		for _, item in engine.workspace:FindFirstChild(folder):GetDescendants() do
			if item:IsA("BasePart") then
				TestKit.falsy(item.CanCollide or item.CanQuery or item.CanTouch, folder)
			elseif item:IsA("PointLight") or item:IsA("Beam") then
				TestKit.falsy(item.Enabled, folder .. " is dark")
			end
		end
	end
	for _, line in engine.warnings do
		TestKit.truthy(string.find(line, "StudioPreview", 1, true), line)
	end
	-- a lower preset gives back what it has no use for
	engine.client("World/Graphics").setPreset("Low")
	layers.cast(player.Character, 1, false)
	layers.hit(player.Character, player.root.Position, true)
	TestKit.equal((lamps.counts()) + (beams.counts()), 0, "Low has no layers")
	engine.advance(8) -- whatever was still shown has had its time
	parts.show({
		shape = "Block",
		color = Engine.roblox.Color3.new(1, 1, 1),
		from = CFrame.new(),
		size = Vector3.one,
		ms = 100,
	})
	engine.advance(0.4)
	TestKit.truthy((parts.counts()) <= QualityPresets.get("Low").effectParts, "and few parts")
end

suite["light thrown by a blow: never white, never through a setting, half as strong with reduced motion"] = function()
	local engine, player = started(SHOWCASE)
	local lamps, clarity = engine.client("Vfx/FxLights"), engine.client("Settings/Clarity")
	local function brightest(brightness: number, opacity: number?): number
		lamps.clearAll()
		lamps.flash({
			at = player.root.Position,
			color = Engine.roblox.Color3.new(1, 1, 1),
			range = 500,
			brightness = brightness,
			ms = 300,
			opacity = opacity,
		})
		local best = 0
		for _ = 1, 20 do
			engine.advance(1 / 60)
			local light_ =
				engine.workspace.ElementalFxLights:FindFirstChildWhichIsA("PointLight", true)
			best = math.max(best, if light_.Enabled then light_.Brightness else 0)
			TestKit.truthy(light_.Range <= 60, "range")
		end
		return best
	end
	engine.workspace.CurrentCamera.CFrame = CFrame.new(player.root.Position)
	local full = brightest(100)
	TestKit.truthy(full > 4 and full <= lamps.BRIGHTEST, "at most " .. full)
	TestKit.truthy(math.abs(brightest(100, 0.2) - full * 0.2) < 0.2, "another's, seen at a fifth")
	clarity.reducedMotion = true
	TestKit.truthy(brightest(100) <= full * 0.51)
end

suite["the place is made for it: Future lighting in the project file, and streaming still off"] = function()
	local project: any = serde.decode("json", fs.readFile("default.project.json"))
	local lighting = project.tree.Lighting
	TestKit.equal(lighting["$properties"].Technology, "Future")
	TestKit.equal(lighting["$properties"].LightingStyle, "Realistic")
	TestKit.equal(lighting["$ignoreUnknownInstances"], true, "what Studio put there stays")
	TestKit.equal(project.tree.Workspace["$properties"].StreamingEnabled, false)
end

return suite
