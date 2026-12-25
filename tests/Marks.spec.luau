--!strict
-- What power leaves on the ground: a figure for each class that reaches just as far as it says, marks that are no discs and
-- no two alike, and never more of them than the preset allows, all gone in the end.
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local QualityPresets = require("../src/shared/World/QualityPresets")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }
local AT = Vector3.new(300, 0.2, 300)

local function start(): (any, any)
	local g = Play.watched()
	Play.start(g)
	g.engine.client("Vfx/IdleFx").clearAll()
	g.engine.advance(2)
	return g.engine, g.player
end

-- The corners of a piece on the ground, as offsets from a place.
local function corners(part: any, at: any): { any }
	local out = {}
	for _, x in { -0.5, 0.5 } do
		for _, y in { -0.5, 0.5 } do
			for _, z in { -0.5, 0.5 } do
				local size = part.Size
				local corner = part.CFrame * Vector3.new(size.X * x, size.Y * y, size.Z * z)
				table.insert(out, (corner - at) * Vector3.new(1, 0, 1))
			end
		end
	end
	return out
end

local function lit(engine: any): { any }
	local list = {}
	local folder = engine.workspace:FindFirstChild("ElementalFxParts")
	for _, part in if folder then folder:GetChildren() else {} do
		if part.Transparency < 1 then
			table.insert(list, part)
		end
	end
	return list
end

suite["four figures on the floor: each its own shape, none a disc, each as wide as the reach it stands for"] = function()
	local engine = start()
	local floor = engine.client("Vfx/FloorFx")
	local graphics = engine.client("World/Graphics")
	for _, preset in { "Low", "High" } do
		graphics.setPreset(preset)
		for _, class in FOUR do
			engine.advance(2)
			local parts = engine.client("Vfx/FxParts")
			TestKit.equal(select(2, parts.counts()), 0, "a clean floor")
			floor.of(class)(AT, 10, Engine.roblox.Color3.new(1, 0, 0), 600, 0.1)
			local widest, most = 0, 0
			for _ = 1, 40 do
				engine.advance(1 / 60)
				local shown = lit(engine)
				most = math.max(most, #shown)
				for _, part in shown do
					TestKit.falsy(part.Shape.Name == "Cylinder", class .. " draws a disc")
					for _, off in corners(part, AT) do
						widest = math.max(widest, off.Magnitude)
					end
				end
			end
			TestKit.truthy(
				widest > 8.6 and widest < 11.6,
				string.format("%s on %s says 10 and shows %.1f", class, preset, widest)
			)
			TestKit.truthy(most >= 5 and most <= 26, class .. " in pieces: " .. most)
		end
	end
	TestKit.equal(floor.of(nil), floor.flame, "a body without a class")
end

local DRAWN = 400 -- marks of a class

-- How far a mark's patch reaches in each of twelve directions.
local function outline(layout: any): { number }
	local reach = table.create(12, 0)
	for i = 1, 6 do
		local frame, size = layout.patch(i, 10)
		if frame then
			for _, off in corners({ CFrame = frame, Size = size }, Vector3.zero) do
				local angle = math.floor((math.atan2(off.Z, off.X) / (math.pi * 2) % 1) * 12) + 1
				reach[angle] = math.max(reach[angle], off.Magnitude)
			end
		end
	end
	return reach
end

suite["no patch is a disc and no two are alike, but Dawn's, which is drawn with a ruler"] = function()
	local engine = Engine.new()
	local layouts = engine.client("World/GroundScars").LAYOUTS
	for _, class in FOUR do
		local uneven, changed = 0, 0
		local before = outline(layouts[class])
		for _ = 1, DRAWN do
			local now = outline(layouts[class])
			local least, most = math.huge, 0
			for i, far in now do
				least, most = math.min(least, far), math.max(most, far)
				changed += if math.abs(far - before[i]) > 0.3 then 1 else 0
			end
			uneven += if most > least * 1.35 then 1 else 0
			TestKit.truthy(most < 15, class .. " stays near its place: " .. most)
			before = now
		end
		if class == "DawnTemplar" then
			TestKit.equal(changed, 0, "the same figure every time")
		else
			-- shares of a large sample: a dozen marks swing too far from one run to the next to be judged by
			TestKit.truthy(uneven > DRAWN * 0.83, class .. " is uneven: " .. uneven)
			TestKit.truthy(changed > DRAWN * 5, class .. " is never the same: " .. changed)
		end
	end
end

local function patches(engine: any): { any }
	local list = {}
	for _, item in engine.workspace:GetDescendants() do
		if item.Name == "ScarPatch" and item.Transparency < 0.99 then
			table.insert(list, item)
		end
	end
	return list
end

suite["fire chars what grew there, frost melts from its edge, lightning's mark is the first to go; and all go"] = function()
	local engine, player = start()
	local scars, react =
		engine.client("World/GroundScars"), engine.client("World/ReactiveEnvironmentClient")
	engine.advance(20)
	local gone: { [string]: number } = {}
	for _, class in FOUR do
		player:SetAttribute("ClassId", class)
		TestKit.equal(#patches(engine), 0, "clean ground before " .. class)
		local hit = scars.stamp(player.root.Position, 5, 1, {}, react.look(player.Character))
		TestKit.truthy(hit, class)
		local first = patches(engine)
		TestKit.truthy(#first >= 2, class .. " leaves a patch")
		local wide = 0
		for _, part in first do
			wide += part.Size.Y * part.Size.Z
			if class == "InfernoBrawler" then
				local color = part.Color
				TestKit.truthy(color.R + color.G + color.B < 1.1, "burnt dark")
			end
		end
		local seconds, last = 0, wide
		while #patches(engine) > 0 do
			engine.advance(0.25)
			seconds += 0.25
			local now = 0
			for _, part in patches(engine) do
				now += part.Size.Y * part.Size.Z
			end
			last = if now > 0 then now else last
			TestKit.truthy(seconds < 20, class .. " goes in the end")
		end
		gone[class] = seconds
		if class == "RimeWarden" then
			TestKit.truthy(last < wide * 0.5, "melted: " .. wide .. " to " .. last)
		end
	end
	TestKit.truthy(gone.VoltHerald < gone.InfernoBrawler * 0.35, "lightning is brief")
	TestKit.truthy(gone.RimeWarden < gone.InfernoBrawler, "frost before ash")
end

suite["an ability marks its way: a few places apart, by preset, and a storm of them stays within its bounds"] = function()
	local engine, player = start()
	local react, graphics =
		engine.client("World/ReactiveEnvironmentClient"), engine.client("World/Graphics")
	local way = Vector3.new(1, 0, 0)
	local counted: { [string]: number } = {}
	for _, preset in { "Low", "Ultra" } do
		graphics.setPreset(preset)
		engine.advance(20)
		react.sweep(player.Character, player.root.Position, way, 30)
		engine.advance(0.6)
		local at: { [string]: boolean } = {}
		for _, part in patches(engine) do
			at[tostring(math.floor(part.CFrame.Position.X / 5))] = true
		end
		counted[preset] = #patches(engine)
	end
	TestKit.truthy(counted.Low >= 2 and counted.Low <= 6, "one on Low: " .. counted.Low)
	TestKit.truthy(counted.Ultra > counted.Low * 1.8, "more on Ultra: " .. counted.Ultra)
	-- one fighter who throws without a pause marks no more than one who takes their time
	engine.advance(30)
	for _ = 1, 10 do
		react.sweep(player.Character, player.root.Position, way, 30)
		engine.advance(0.02)
	end
	engine.advance(0.5)
	TestKit.truthy(#patches(engine) <= counted.Ultra * 1.6, "one at a time: " .. #patches(engine))
	-- twelve fighters throwing without a pause
	for _ = 1, 60 do
		for i = 1, 12 do
			local body = Engine.roblox.Instance.new("Model")
			body.Name = "Fighter" .. i
			body.Parent = engine.workspace
			react.sweep(body, player.root.Position, way, 30)
			body:Destroy()
		end
		engine.advance(0.05)
	end
	engine.advance(0.6)
	local cap = QualityPresets.get("Ultra").maxScars
	TestKit.truthy(#patches(engine) <= cap * 6, "never more than the preset's")
	TestKit.truthy(#patches(engine) <= (4 * 12 + 6) * 6, "nor than so many a second")
	engine.advance(30)
	TestKit.equal(#patches(engine), 0, "clean again")
end

return suite
