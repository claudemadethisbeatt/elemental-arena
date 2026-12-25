--!strict
--[[
	The valley answering: whose power a scar was, what a place does about a blow, the weather a fighter brings, the way to a
	shrine, the thing in the mere, small things that break and come back, and the people who only came to watch. Each of
	them has a cap, goes away by itself, and never covers the view.
]]
local fs = require("@lune/fs")

local BuiltWorld = require("./support/BuiltWorld")
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local TestKit = require("./TestKit")
local Timings = require("../src/shared/Config/Timings")

local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }

local function start(): (any, any)
	local g = Play.watched({ raw = true, studio = true })
	Play.start(g)
	return g.engine, g.player
end

suite["each class leaves its own mark: other shapes, not other colours, on the same few parts"] = function()
	local engine = start()
	local scars = engine.client("World/GroundScars")
	local shapes: { [string]: { number } } = {}
	for _, class in FOUR do
		local layout = scars.LAYOUTS[class]
		TestKit.truthy(layout, class)
		local sum, edge = 0, 0
		for i = 1, 9 do
			local frame, long, wide = layout.arm(i, 10)
			TestKit.truthy(long > 1 and long < 14 and wide > 0.1, class .. " arm " .. i)
			TestKit.truthy(frame.Position.Magnitude < 14, class .. " stays in its circle")
			-- how much a piece runs along the circle and not out from it
			local out = frame.Position * Vector3.new(1, 0, 1)
			if out.Magnitude > 0.1 then
				edge += math.abs(frame.LookVector:Dot(out.Unit))
			end
			sum += long
		end
		shapes[class] = { edge / 9, sum }
	end
	TestKit.truthy(shapes.DawnTemplar[1] < 0.05, "Dawn's is a ring")
	TestKit.truthy(shapes.InfernoBrawler[1] > 0.9, "Inferno's bursts outwards")
	TestKit.truthy(
		shapes.RimeWarden[1] > 0.5 and shapes.RimeWarden[1] < 0.9,
		"Rime's is both, in six"
	)
	local volt = scars.LAYOUTS.VoltHerald
	local lengths = {}
	for i = 1, 9 do
		local _, long = volt.arm(i, 10)
		lengths[i] = long
	end
	TestKit.truthy(lengths[1] > 1.4 * lengths[2] and lengths[4] > 1.4 * lengths[5], "Volt's forks")
	TestKit.equal(Timings.scarMs, 15000, "and all are gone in fifteen seconds")
end

suite["each outland answers a blow in its own way, once, and nowhere else does"] = function()
	local engine, player = start()
	local zones = engine.client("World/ZoneReactions")
	local parts = engine.client("Vfx/FxParts")
	local camera = engine.workspace.CurrentCamera
	for realm, at in
		{
			Vale = Vector3.new(20, -46, 566),
			Flats = Vector3.new(-582, -54, 10),
			Mere = Vector3.new(536, -50, 0),
			Moor = Vector3.new(0, -31, -566),
		}
	do
		camera.CFrame = Engine.roblox.CFrame.new(at + Vector3.new(0, 10, 20))
		engine.advance(1)
		TestKit.equal(zones.answer(at, "VoltHerald", 1), realm)
		TestKit.equal(zones.answer(at, "VoltHerald", 1), nil, realm .. " answers once")
	end
	local _, busy = parts.counts()
	TestKit.truthy(busy > 0 and busy < parts.MOST, "in the shared ring of parts: " .. busy)
	TestKit.equal(zones.answer(Vector3.new(0, 640, 250), nil, 1), nil, "not the rings in the sky")
	camera.CFrame = Engine.roblox.CFrame.new(player.root.Position)
	TestKit.equal(zones.answer(player.root.Position, nil, 1), nil, "nor the shrine")
end

suite["an Awakened fighter brings weather, a little way round; it lifts after them, and the light is left alone"] = function()
	local engine, player = start()
	local weather = engine.client("World/MicroWeather")
	TestKit.equal(weather.count(), 0, "a clear day")
	for _, class in FOUR do
		player:SetAttribute("ClassId", class)
		player.Character:SetAttribute("CombatAwakeningUntil", engine.now() + 4)
		engine.advance(3)
		local cells, strong = weather.count()
		TestKit.equal(cells, 1, class)
		TestKit.truthy(strong > 0.95, class .. " at full strength: " .. strong)
		player.Character:SetAttribute("CombatAwakeningUntil", nil)
		engine.advance(5)
		TestKit.equal(weather.count(), 0, class .. " takes it along")
	end
end

suite["the built valley says the way, and keeps one thing to itself"] = function()
	local built = BuiltWorld.get()
	local tagged: { [string]: { any } } = {}
	for _, item in built.world:GetDescendants() do
		for _, tag in item:GetTags() do
			tagged[tag] = tagged[tag] or {}
			table.insert(tagged[tag], item)
		end
	end
	TestKit.truthy(#(tagged.ValleyWay or {}) >= 8, "towers: " .. #(tagged.ValleyWay or {}))
	for _, tower in tagged.ValleyWay do
		local at, toward = tower:GetAttribute("Centre"), tower:GetAttribute("Toward")
		local gap = ((at - toward) * Vector3.new(1, 0, 1)).Magnitude
		TestKit.truthy(gap > 8 and gap < 60, "by its shrine: " .. gap)
	end
	TestKit.equal(#(tagged.ValleyTide or {}), 1, "one drowned shrine")
	local tide = tagged.ValleyTide[1]
	local at = tide:GetAttribute("Centre")
	TestKit.equal(built.shape.realm(at.X, at.Z), "Mere")
	TestKit.truthy(built.shape.height(at.X, at.Z) < at.Y - 1, "under water")
	for _, item in tide:GetDescendants() do
		TestKit.falsy(
			item:IsA("ProximityPrompt") or item:IsA("ClickDetector"),
			"not for playing with"
		)
	end
	TestKit.equal(#(tagged.ValleyRim or {}), 8, "two galleries to a ring")
	local lanterns: { [string]: string } = {}
	local minor = 0
	for _, prop in tagged.ReactiveProp do
		if prop:GetAttribute("RegenMs") == Timings.minorRegenMs then
			minor += 1
			TestKit.truthy(
				prop:GetAttribute("MaxHealth") <= 35,
				"a dash is enough for " .. prop.Name
			)
			if string.find(prop.Name, "Lantern") then
				local home = (prop:GetBoundingBox()).Position
				-- a lantern of a cluster on the border may stand a step over it
				local realm = built.shape.realm(home.X, home.Z)
				for i = 0, 7 do
					local angle = i / 8 * math.pi * 2
					local next_ = built.shape.realm(
						home.X + math.cos(angle) * 9,
						home.Z + math.sin(angle) * 9
					)
					realm = if realm == "Valley" then next_ else realm
				end
				lanterns[prop.Name] = realm
			end
		end
	end
	TestKit.truthy(minor >= 40, "small things to break: " .. minor)
	for name, realm in
		{
			GaleLantern = "Moor",
			ReedLantern = "Mere",
			GourdLantern = "Vale",
			PrismLantern = "Flats",
		}
	do
		TestKit.equal(lanterns[name], realm, name .. " is found only there")
	end
end

suite["only the scene's own light may grade the picture, and nothing whitens it"] = function()
	local MAY: { [string]: boolean } = {
		["Duel/RingFx.luau"] = true, -- a little contrast in sudden death
		["Hud/KoScreen.luau"] = true, -- the grey of one's own defeat
		["Vfx/DomainEnvironment.luau"] = true, -- held to DomainModel.LIMITS
		["World/LightingRig.luau"] = true,
		["World/Resonance.luau"] = true,
		["World/TornadoFx.luau"] = true,
	}
	local kinds = start().client("World/FxPool").KINDS
	local function walk(dir: string)
		for _, name in fs.readDir(dir) do
			local path = dir .. "/" .. name
			if fs.isDir(path) then
				walk(path)
				continue
			end
			local text = fs.readFile(path)
			local own = string.sub(path, #"src/client/" + 1)
			if string.find(text, 'Instance.new("ColorCorrectionEffect")', 1, true) then
				TestKit.truthy(MAY[own], own .. " grades the picture")
			end
			for most in string.gmatch(text, "%.Brightness = (0%.%d+)") do
				if string.find(text, "ColorCorrectionEffect", 1, true) then
					TestKit.truthy(
						tonumber(most) :: number <= 0.03,
						own .. " whitens it by " .. most
					)
				end
			end
			for kind in string.gmatch(text, 'FxPool%.burst%(%s*"(%w+)"') do
				TestKit.truthy(kinds[kind] or table.find(kinds, kind), own .. " throws " .. kind)
			end
		end
	end
	walk("src/client")
end

suite["a small thing broken stays broken for a minute, and is whole again"] = function()
	local engine = start()
	local props = engine.server("World/PropService")
	local world = engine.workspace
	local crate = Engine.roblox.Instance.new("Model")
	crate:SetAttribute("MaxHealth", 12)
	crate:SetAttribute("RegenMs", Timings.minorRegenMs)
	local box = Engine.roblox.Instance.new("Part")
	box.Size = Vector3.new(2, 2, 2)
	box.CFrame = Engine.roblox.CFrame.new(300, 5, 300)
	box.Parent = crate
	crate.Parent = world
	crate:AddTag("ReactiveProp")
	props.start(world)
	props.impact(Vector3.new(300, 5, 297), 7, 35, 0, 1, 1000)
	TestKit.equal(crate:GetAttribute("Stage"), 2, "one dash")
	TestKit.falsy(box.CanCollide, "and out of the way")
	props.step(1030, {})
	TestKit.equal(crate:GetAttribute("Stage"), 2, "half a minute on")
	props.step(1061, { Vector3.new(300, 5, 300) })
	TestKit.equal(crate:GetAttribute("Stage"), 2, "not round somebody")
	props.step(1061, {})
	TestKit.equal(crate:GetAttribute("Stage"), 0, "whole")
end

return suite
