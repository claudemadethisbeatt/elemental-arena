--!strict
--[[
	The valley knows who is in it: the ice that holds a Rime Warden and nobody else, the short introduction to a new land,
	what a land draws out of a class, the quiet places and what they give, and the people and dummies that look up. None of
	it is worth anything in a fight.
]]
local BuiltWorld = require("./support/BuiltWorld")
local CombatLock = require("../src/shared/CombatLock")
local Cosmetics = require("../src/shared/Cosmetics")
local Discoveries = require("../src/shared/Config/Discoveries")
local DiscoveryRules = require("../src/shared/DiscoveryRules")
local Engine = require("./support/Engine")
local FrostRules = require("../src/shared/World/FrostRules")
local Homelands = require("../src/shared/Config/Homelands")
local Play = require("./support/Play")
local SmallWorld = require("./support/SmallWorld")
local TestKit = require("./TestKit")
local WorldShape = require("../src/shared/World/WorldShape")

local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local CFrame = Engine.roblox.CFrame
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }
local SOLES = 3 -- the mock body's root over its feet
local MOOR = Vector3.new(40, 3, -582)
local WOODS = Vector3.new(150, 3, 150)
local function CONTEXT(class: string): any
	return { class = class, style = "Classic", tier = "High" }
end

local function facts(change: { [string]: any }?): CombatLock.Facts
	local out: any = { now = 100, alive = true, combatState = "Idle" }
	for key, value in change or {} do
		out[key] = value
	end
	return out
end

local function onLake(change: { [string]: any }?): FrostRules.Look
	local out: any = {
		classId = "RimeWarden",
		x = FrostRules.X,
		z = FrostRules.Z - 42,
		feet = FrostRules.TOP,
		on = false,
	}
	for key, value in change or {} do
		out[key] = value
	end
	return out
end

suite["the ice holds a Rime Warden at peace on Mirrormere, and nobody else, nowhere else, in no fight"] = function()
	TestKit.truthy(FrostRules.holds(onLake(), facts()), "a walk")
	for _, state in { "Attacking", "Dashing", "Sliding", "Blocking" } do
		TestKit.truthy(FrostRules.holds(onLake(), facts({ combatState = state })), state)
	end
	for _, class in { "InfernoBrawler", "VoltHerald", "DawnTemplar" } do
		TestKit.falsy(FrostRules.holds(onLake({ classId = class }), facts()), class)
	end
	TestKit.falsy(FrostRules.holds(onLake({ x = 0, z = 0 }), facts()), "the shrine's moat")
	TestKit.falsy(FrostRules.holds(onLake({ x = 375, z = -4 }), facts()), "another pool")
	-- nobody is thrown out of the water, and nobody hangs over it
	TestKit.falsy(FrostRules.holds(onLake({ feet = FrostRules.TOP - 1 }), facts()), "wading")
	TestKit.truthy(FrostRules.holds(onLake({ feet = FrostRules.TOP - 1, on = true }), facts()))
	TestKit.falsy(FrostRules.holds(onLake({ feet = FrostRules.TOP - 2, on = true }), facts()))
	for name, change in
		{
			["a duel"] = { duel = true },
			["a fight"] = { untilTime = 101 },
			["an Awakening"] = { awakeningUntil = 120 },
			["a domain"] = { domain = true },
			["a stun"] = { combatState = "Stunned" },
			["death"] = { alive = false },
			["a dive"] = { dropState = "Diving" },
		} :: { [string]: { [string]: any } }
	do
		TestKit.falsy(FrostRules.holds(onLake({ on = true }), facts(change)), name)
	end
	-- the shore meets it: all the way round there is ground at least as high within the margin, and it is there already
	for degrees = 0, 355, 5 do
		local angle = math.rad(degrees)
		local x = FrostRules.X + math.cos(angle) * FrostRules.RADIUS
		local z = FrostRules.Z + math.sin(angle) * FrostRules.RADIUS
		TestKit.truthy(WorldShape.height(x, z) > FrostRules.TOP - 0.1, "a hole in the shore")
		local shore = onLake({ x = x, z = z, feet = WorldShape.height(x, z) })
		TestKit.truthy(FrostRules.holds(shore, facts()))
	end
end

-- The whole game with the lake's bed for ground; a ray asked for a body on the ice meets the ice.
local function byTheLake(class: string): (any, any)
	local g = Play.watched({
		raw = true,
		studio = false,
		ground = function(x: number, z: number): number
			return if (x - FrostRules.X) ^ 2 + z * z < 90 * 90 then WorldShape.height(x, z) else 0
		end,
	})
	Play.start(g)
	local plain = g.engine.raycast
	g.engine.raycast = function(from: any, direction: any, params: any): any
		local top: number = FrostRules.TOP
		if
			params
			and params.CollisionGroup == "FrostWalker"
			and direction.Y < 0
			and from.Y >= top
			and from.Y + direction.Y <= top
			and FrostRules.overWater(from.X, from.Z)
		then
			local hit = plain(Vector3.new(from.X, top + 48, from.Z), Vector3.new(0, -80, 0), params)
			hit.Position = Vector3.new(from.X, top, from.Z)
			hit.Material = Engine.roblox.Enum.Material.Glass
			return hit
		end
		if params and params.IgnoreWater == false and FrostRules.overWater(from.X, from.Z) then
			local hit = plain(Vector3.new(from.X, top + 48, from.Z), Vector3.new(0, -80, 0), params)
			hit.Position = Vector3.new(from.X, top, from.Z)
			hit.Material = Engine.roblox.Enum.Material.Water
			return if from.Y > top and from.Y + direction.Y <= top then hit else nil
		end
		return plain(from, direction, params)
	end
	g.player:SetAttribute("ClassId", class)
	Play.go(g.engine, g.player, Vector3.new(FrostRules.X, FrostRules.TOP + SOLES, -42))
	g.engine.advance(0.3)
	return g.engine, g.player
end

suite["the server decides who stands on the lake: groups given and taken back, ground to every rule, no speed in it"] = function()
	local engine, player = byTheLake("RimeWarden")
	local character = player.Character
	local pace = player.humanoid.WalkSpeed
	TestKit.equal(character:GetAttribute("FrostStep"), true)
	TestKit.equal(player.root.CollisionGroup, "FrostWalker")
	local sheet = engine.workspace.Valley:FindFirstChild("FrostSheet")
	TestKit.truthy(sheet and sheet.Anchored and sheet.CanCollide, "one sheet")
	TestKit.equal(sheet.CollisionGroup, "FrostSheet")
	TestKit.equal(sheet.Transparency, 1)
	local top = sheet.CFrame.Position.Y + sheet.Size.X / 2
	TestKit.truthy(math.abs(top - FrostRules.TOP) < 1e-3, "its top is the water: " .. top)
	local seen = engine.shared("World/FighterSensor").sense(character)
	TestKit.truthy(seen and seen.grounded, "a second jump, a slide and a landing know the floor")
	TestKit.equal(player.humanoid.WalkSpeed, pace, "no faster")
	-- the first blow
	character:SetAttribute("InCombatUntil", engine.now() + 5)
	engine.advance(0.3)
	TestKit.equal(character:GetAttribute("FrostStep"), nil, "a fight")
	TestKit.equal(player.root.CollisionGroup, "Default", "and it holds no more")
	character:SetAttribute("InCombatUntil", engine.now() - 1)
	engine.advance(0.3)
	TestKit.equal(character:GetAttribute("FrostStep"), true, "peace again, soles still dry")
	character:SetAttribute("InDuel", true)
	engine.advance(0.3)
	TestKit.equal(player.root.CollisionGroup, "Default", "a duel")
	character:SetAttribute("InDuel", nil)
	engine.advance(0.3)
	player:SetAttribute("ClassId", "VoltHerald")
	engine.advance(0.3)
	TestKit.equal(player.root.CollisionGroup, "Default", "another class")
	local service = engine.server("World/FrostStepService")
	TestKit.equal(service.count(), 0)
	player:SetAttribute("ClassId", "RimeWarden")
	engine.advance(0.3)
	TestKit.equal(service.count(), 1)
	Play.go(engine, player, WOODS)
	TestKit.equal(service.count(), 0, "far away nothing is kept")
	-- somebody who falls apart on the ice keeps the group they fell in
	Play.go(engine, player, Vector3.new(FrostRules.X, FrostRules.TOP + SOLES, -42))
	engine.advance(0.3)
	player.root.CollisionGroup = "Fallen"
	character:SetAttribute("InCombatUntil", engine.now() + 5)
	engine.advance(0.3)
	TestKit.equal(player.root.CollisionGroup, "Fallen", "not this service's to take")
	-- and a body that goes while it stands there is forgotten
	character:SetAttribute("InCombatUntil", engine.now() - 1)
	engine.advance(0.3)
	TestKit.equal(service.count(), 1)
	player.signals.CharacterRemoving:Fire(character)
	player.Character = nil
	engine.destroyBody(character)
	engine.advance(0.3)
	TestKit.equal(service.count(), 0, "nothing is kept of the gone")
end

suite["the sheet meets no usual body and none that has fallen: only those who are let on"] = function()
	local engine = Engine.new()
	local apart: { [string]: boolean } = {}
	local physics = engine.environment.game:GetService("PhysicsService")
	physics.CollisionGroupSetCollidable = function(_, a, b, meets)
		apart[a .. "+" .. b] = not meets
	end
	local world = Engine.roblox.Instance.new("Folder")
	world.Parent = engine.workspace
	engine.server("World/FrostStepService").start(world, { "Fallen" })
	TestKit.truthy(apart["FrostSheet+Default"], "everybody else wades")
	TestKit.truthy(apart["FrostSheet+Fallen"], "a body that fell sinks")
	TestKit.falsy(apart["FrostSheet+FrostWalker"] or apart["FrostWalker+FrostSheet"])
end

suite["frost underfoot: a plate for each step, uneven, inside its number on every preset, and all of it melts"] = function()
	local engine, player = byTheLake("RimeWarden")
	local pads = engine.client("World/FrostPads")
	engine.workspace.CurrentCamera.CFrame =
		CFrame.new(FrostRules.X, FrostRules.TOP + 9, FrostRules.Z - 30)
	local graphics = engine.client("World/Graphics")
	for _, preset in { "Low", "High", "Ultra", "100% computer" } do
		graphics.setPreset(preset)
		local most = pads.MOST[engine.client("World/Quality").preset.layers]
		player.root.AssemblyLinearVelocity = Vector3.new(27, 0, 0)
		local peak = 0
		for i = 1, 90 do
			local x = FrostRules.X - 20 + (i % 45) * 0.9
			player.place(Vector3.new(x, FrostRules.TOP + SOLES, -42), Vector3.new(27, 0, 0))
			engine.advance(1 / 30)
			peak = math.max(peak, (pads.count()))
		end
		TestKit.truthy(peak >= math.min(12, most) and peak <= most, preset .. ": " .. peak)
	end
	local sizes: { [string]: boolean } = {}
	for _, part in engine.workspace.Valley.ClientEffects:GetChildren() do
		if part.Name == "FrostPad" and part.CFrame.Position.Y > -900 then
			TestKit.falsy(part.CanCollide or part.CanQuery or part.CanTouch, "holds nobody")
			sizes[string.format("%.2f", part.Size.Z)] = true
			local y = part.CFrame.Position.Y - FrostRules.TOP
			TestKit.truthy(y > 0 and y < 0.2, "on the water: " .. y)
		end
	end
	local kinds = 0
	for _ in sizes do
		kinds += 1
	end
	TestKit.truthy(kinds > 8, "no two alike: " .. kinds)
	-- dropping onto it: no splash for who is held, and one for who is not
	local function drops(): boolean
		Play.go(engine, player, Vector3.new(FrostRules.X, FrostRules.TOP + SOLES + 9, -42))
		engine.played = {}
		for i = 0, 5 do
			local y = FrostRules.TOP + SOLES + 9 - i * 1.8
			player.place(Vector3.new(FrostRules.X, y, -42), Vector3.new(0, -60, 0))
			engine.advance(1 / 30)
		end
		player.place(Vector3.new(FrostRules.X, FrostRules.TOP + SOLES, -42))
		return table.find(engine.played, "WorldBigSplash") ~= nil
	end
	TestKit.falsy(drops(), "dry feet")
	player.Character:SetAttribute("InCombatUntil", engine.now() + 3)
	engine.advance(0.3)
	TestKit.truthy(drops(), "and wet ones in a fight")
	Play.go(engine, player, WOODS)
	engine.advance(4)
	TestKit.equal((pads.count()), 0, "melted")
end

--------------------------------------------------------------------------------

suite["the way of the camera: round to the face in time, never low, never through the hill, never too near"] = function()
	local engine = Engine.new()
	local arrivals = engine.client("World/Arrivals")
	local function open(_: any, way: any): number
		return way.Magnitude
	end
	for class, framing in arrivals.FRAMINGS do
		TestKit.truthy(table.find(FOUR, class), class)
		local whole = framing.seconds + arrivals.BLEND
		TestKit.truthy(whole >= 2 and whole <= 3.5, class .. " takes " .. whole)
		for degrees = 0, 330, 30 do
			for _, place in { { 40, -582 }, { -386, 0 }, { 120, -426 }, { -84, -566 } } do
				local x, z = place[1], place[2]
				local ground = Vector3.new(x, WorldShape.height(x, z), z)
				local angle = math.rad(degrees)
				local from = ground + Vector3.new(math.sin(angle) * 12, 7, math.cos(angle) * 12)
				local path = arrivals.path(framing, ground, Vector3.new(0, 0, -1), from, open)
				local last = nil
				for t = 0, framing.seconds, 1 / 30 do
					local at = path(t)
					local land = math.max(WorldShape.height(at.X, at.Z), ground.Y)
					TestKit.truthy(at.Y - land >= 4.8 - 1e-4, class .. " is low: " .. at.Y - land)
					if last and (at - last).Magnitude > 1.6 then
						error(class .. " jumps " .. (at - last).Magnitude)
					end
					last = at
				end
			end
		end
	end
	-- with a wall at two studs all round there is no picture, and the camera is not asked for
	local framing = arrivals.FRAMINGS.DawnTemplar
	local ground = Vector3.new(MOOR.X, WorldShape.height(MOOR.X, MOOR.Z), MOOR.Z)
	local function tight(_: any, way: any): number
		return math.min(2, way.Magnitude)
	end
	local from, forward = ground + Vector3.new(0, 7, 12), Vector3.new(0, 0, -1)
	TestKit.falsy(
		arrivals.fits(arrivals.path(framing, ground, forward, from, tight), framing.seconds, ground)
	)
	TestKit.truthy(
		arrivals.fits(arrivals.path(framing, ground, forward, from, open), framing.seconds, ground)
	)
end

local function scripted(engine: any): boolean
	return engine.workspace.CurrentCamera.CameraType.Name == "Scriptable"
end

-- In the woods, their own camera behind them, about to go somewhere.
local function traveller(): (any, any, any, any)
	local g = Play.watched({
		raw = true,
		studio = false,
		ground = function(x: number, z: number): number
			return if z < -490 then WorldShape.height(x, z) else 0
		end,
	})
	Play.start(g)
	Play.go(g.engine, g.player, WOODS)
	g.engine.advance(2)
	return g.engine,
		g.player,
		g.engine.client("World/Arrivals"),
		g.engine.client("Animation/ProceduralAnimator")
end

local function arrive(engine: any, player: any, x: number?, running: any?)
	local z = MOOR.Z
	local at = Vector3.new(x or MOOR.X, WorldShape.height(x or MOOR.X, z) + SOLES, z)
	engine.workspace.CurrentCamera.CFrame =
		CFrame.lookAt(at + Vector3.new(0, 5, 12), at + Vector3.new(0, 1, 0))
	player.Character:SetAttribute("TeleportedAt", engine.now())
	player.place(at, running)
	engine.advance(0.1)
end

suite["the first step into a land shows it, also to who runs: at once, whole, and the camera comes back by itself"] = function()
	local engine, player, arrivals, animator = traveller()
	TestKit.falsy(arrivals.isPlaying(), "the woods between the lands are no land")
	local moves = {}
	player.Move = function(_, way: any, relative: boolean)
		TestKit.equal(relative, false, "not by where the camera looks")
		table.insert(moves, way.Magnitude)
	end
	player.humanoid.MoveDirection = Vector3.new(0, 0, -1)
	arrive(engine, player, nil, Vector3.new(0, 0, -29))
	engine.advance(0.2)
	TestKit.truthy(arrivals.isPlaying() and scripted(engine), "in the middle of a run")
	TestKit.falsy(animator.isPlaying("Arrive"), "the face comes last")
	engine.advance(1)
	TestKit.truthy(moves[1] > 0.7 and moves[1] < 1.6, "it takes over the run: " .. moves[1])
	for i = 2, #moves do
		TestKit.truthy(moves[i] <= moves[i - 1] + 1e-6, "and slows")
	end
	TestKit.equal(moves[#moves], 0, "to rest")
	player.root.AssemblyLinearVelocity = Vector3.zero
	-- the key of the run is still down, and that is no answer
	engine.advance(6)
	TestKit.truthy(arrivals.isPlaying(), "a tour, and not a glance")
	local farthest, camera = 0, engine.workspace.CurrentCamera
	local last, gestured = camera.CFrame, false
	for _ = 1, 60 * 9 do
		engine.advance(1 / 60)
		local now = camera.CFrame
		if scripted(engine) then
			TestKit.truthy((now.Position - last.Position).Magnitude < 3, "no cut")
			farthest = math.max(farthest, (now.Position - player.root.Position).Magnitude)
		end
		gestured = gestured or animator.isPlaying("")
		last = now
	end
	TestKit.truthy(farthest > 40, "away from them: " .. farthest)
	TestKit.truthy(gestured, "and at the end they do something")
	TestKit.falsy(arrivals.isPlaying() or scripted(engine), "over by itself")
	TestKit.falsy(engine.client("Feedback/CameraFeel").isPlaying(), "nothing holds the camera")
	local count = #moves
	engine.advance(1)
	TestKit.equal(#moves, count, "nor the body")
end

suite["once for each land; another class of theirs is greeted there with the last part of it only"] = function()
	local engine, player, arrivals = traveller()
	arrive(engine, player)
	engine.advance(15)
	TestKit.falsy(arrivals.isPlaying())
	Play.go(engine, player, WOODS)
	engine.advance(1)
	arrive(engine, player)
	engine.advance(3)
	TestKit.falsy(arrivals.isPlaying(), "once")
	player:SetAttribute("ClassId", "RimeWarden")
	engine.advance(0.4)
	TestKit.truthy(arrivals.isPlaying(), "once for each class")
	engine.advance(arrivals.FRAMINGS.RimeWarden.seconds + 1)
	TestKit.falsy(arrivals.isPlaying() or scripted(engine), "and that is short")
	Play.go(engine, player, WOODS)
	engine.advance(1)
	arrive(engine, player)
	engine.advance(3)
	TestKit.falsy(arrivals.isPlaying(), "once again")
end

suite["the landing shows the shrine and the valley round it, once, and what one flies over is not entered"] = function()
	local g = Play.watched()
	Play.enter(g)
	Play.land(g.engine, g.player)
	local arrivals = g.engine.client("World/Arrivals")
	TestKit.truthy(arrivals.isPlaying() and scripted(g.engine), "it begins with the landing")
	local entered = 0
	g.engine.client("World/BiomeController").onEnter(function()
		entered += 1
	end)
	local far = 0
	for _ = 1, 120 do
		g.engine.advance(1 / 20)
		local eye = g.engine.workspace.CurrentCamera.CFrame.Position
		far = (eye - g.player.root.Position).Magnitude
		if far > 130 then
			break
		end
	end
	TestKit.truthy(far > 130, "outside, over the valley: " .. far)
	-- ended from there, the way back is no visit to the valley either
	arrivals.skip()
	while g.engine.client("Feedback/CameraFeel").isPlaying() do
		g.engine.advance(1 / 60)
	end
	TestKit.equal(entered, 0, "light and music stay with the body")
	g.engine.workspace.CurrentCamera.CFrame = CFrame.new(-300, 40, 0)
	g.engine.advance(0.5)
	TestKit.equal(entered, 1, "and go by the camera again")
	TestKit.falsy(arrivals.isPlaying() or scripted(g.engine))
	-- a new life is no new arrival
	Play.go(g.engine, g.player, SmallWorld.FAR)
	g.engine.advance(2)
	TestKit.falsy(arrivals.isPlaying())
end

suite["whatever the player does ends it on the spot: any key, a stick, a blow, a duel, a menu, a death"] = function()
	local UserInput = nil :: any
	local function stick(way: number)
		UserInput.InputChanged:Fire({
			KeyCode = Engine.roblox.Enum.KeyCode.Thumbstick1,
			Position = Vector3.new(0, way, 0),
		}, false)
	end
	local ends: { [string]: (engine: any, player: any) -> () } = {
		["a step"] = function(engine)
			Play.press(engine, "W")
		end,
		["a key that is nothing"] = function(engine)
			Play.press(engine, "Y")
		end,
		["a stick"] = function()
			stick(0.9) -- held since before
			stick(0.1)
			stick(0.9)
		end,
		["a strike"] = function(engine)
			Play.tap(engine, "", "MouseButton1")
		end,
		["a blow"] = function(engine, player)
			player.Character:SetAttribute("InCombatUntil", engine.now() + 5)
		end,
		["a duel"] = function(_, player)
			player.Character:SetAttribute("InDuel", true)
		end,
		["a menu"] = function(engine)
			Play.tap(engine, "B")
		end,
		["a death"] = function(engine, player)
			engine.server("Combat").damage(player, 1000)
		end,
	}
	for name, act in ends do
		-- early, on the way out and with the camera far away
		for _, after in { 0.3, 6 } do
			local engine, player, arrivals = traveller()
			UserInput = engine.environment.game:GetService("UserInputService")
			player.humanoid.MoveDirection = Vector3.new(0, 0, -1)
			arrive(engine, player)
			engine.advance(after)
			local message = name .. " after " .. after
			TestKit.truthy(arrivals.isPlaying() and scripted(engine), message .. ": it had begun")
			if name == "a stick" then
				stick(0.9)
				engine.advance(0.1)
				TestKit.truthy(arrivals.isPlaying(), "the run that brought them here")
			end
			local moved = 0
			act(engine, player)
			engine.advance(0.1)
			player.Move = function()
				moved += 1
			end
			TestKit.falsy(arrivals.isPlaying(), message .. " ends it")
			TestKit.falsy(scripted(engine), message .. ": the camera is the player's")
			if name == "a strike" then
				TestKit.equal(
					player.Character:GetAttribute("CombatState"),
					"Attacking",
					"with no wait"
				)
			end
			engine.advance(1.5)
			TestKit.equal(moved, 0, message .. ": and the body")
			TestKit.falsy(
				engine.client("Feedback/CameraFeel").isPlaying(),
				message .. ": nothing is left"
			)
			TestKit.equal(
				engine.workspace.CurrentCamera.CameraType.Name,
				"Custom",
				message .. ": no camera is stuck"
			)
		end
	end
end

suite["the photo key ends the scene and opens on the spot: a camera on its way home is in nobody's way"] = function()
	local engine, player, arrivals = traveller()
	arrive(engine, player)
	engine.advance(5)
	TestKit.truthy(arrivals.isPlaying())
	Play.tap(engine, "P")
	engine.advance(0.1)
	TestKit.falsy(arrivals.isPlaying())
	TestKit.falsy(Play.find(player.screen, "ElementalHud").Enabled, "photo mode")
	TestKit.truthy(scripted(engine), "with a camera of its own")
	engine.advance(2)
	TestKit.truthy(scripted(engine), "that nobody takes away again")
end

suite["it never begins in a fight, in a duel, beside one, or for one who wants no motion; and then as soon as it may"] = function()
	local bars: { [string]: (engine: any, player: any, on: boolean) -> () } = {
		["a fight"] = function(engine, player, on)
			player.Character:SetAttribute("InCombatUntil", if on then engine.now() + 60 else nil)
		end,
		["a duel"] = function(_, player, on)
			player.Character:SetAttribute("InDuel", if on then true else nil)
		end,
		["an Awakening"] = function(engine, player, on)
			player.Character:SetAttribute(
				"CombatAwakeningUntil",
				if on then engine.now() + 60 else nil
			)
		end,
	}
	for name, bar in bars do
		local engine, player, arrivals = traveller()
		bar(engine, player, true)
		arrive(engine, player)
		engine.advance(3)
		TestKit.falsy(arrivals.isPlaying(), name) -- an Awakening has a picture of its own
		bar(engine, player, false)
		-- (an Awakening's own picture comes to its end first)
		for _ = 1, 120 do
			engine.advance(0.1)
			if arrivals.isPlaying() then
				break
			end
		end
		TestKit.truthy(arrivals.isPlaying(), name .. " is over")
	end
	local engine, player, arrivals = traveller()
	local z = MOOR.Z
	local other = Play.join(engine, "B", Vector3.new(22, WorldShape.height(22, z) + SOLES, z))
	other.Character:SetAttribute("InCombatUntil", engine.now() + 60)
	arrive(engine, player)
	engine.advance(2)
	TestKit.falsy(arrivals.isPlaying(), "somebody fights close by")
	other.Character:SetAttribute("InCombatUntil", nil)
	engine.advance(0.3)
	TestKit.truthy(arrivals.isPlaying(), "who only walks along is no reason")
	other.Character:SetAttribute("InCombatUntil", engine.now() + 60)
	engine.advance(0.1)
	TestKit.falsy(arrivals.isPlaying() or scripted(engine), "a fight that comes near ends it")
	-- reduced motion: the gesture, and the view left alone
	local still, quiet, there = traveller()
	quiet:SetAttribute("ReducedMotion", true)
	still.client("Settings/Clarity").reducedMotion = true
	arrive(still, quiet)
	still.advance(1.2)
	TestKit.truthy(there.isPlaying())
	TestKit.falsy(scripted(still), "no moving picture")
end

--------------------------------------------------------------------------------

suite["what a land is to a class: real lands, a gesture for each, and four that differ"] = function()
	local engine = Engine.new()
	local affinities = engine.client("World/Affinities")
	local families = engine.client("Animation/ClipFamilies")
	local realms: { [string]: boolean } = { Cavern = true }
	for x = -900, 900, 30 do
		for z = -900, 900, 30 do
			realms[WorldShape.realm(x, z)] = true
		end
	end
	local all: { [string]: boolean } = {}
	for _, class in FOUR do
		local home, odds, said = 0, 0, ""
		for realm in realms do
			local feeling = Homelands.feeling(class, realm)
			home += if feeling == "Home" then 1 else 0
			odds += if feeling == "Odds" then 1 else 0
			if feeling then
				said ..= realm .. feeling
				local clip = affinities.gesture(class, realm)
				TestKit.truthy(clip and families.resolve(clip, CONTEXT(class)), class .. realm)
			end
		end
		TestKit.truthy(home >= 2 and odds >= 2, class .. ": " .. said)
		TestKit.falsy(all[said], class .. " is like another")
		all[said] = true
	end
	TestKit.equal(Homelands.feeling("InfernoBrawler", "Caldera"), "Home")
	TestKit.equal(Homelands.feeling("RimeWarden", "Caldera"), "Odds")
	TestKit.equal(Homelands.feeling("Nobody", "Caldera"), nil)
end

suite["signs of a class are for peace: a fight has none, a Templar's glow goes out, and no body changes pace"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine, player = g.engine, g.player
	local affinities = engine.client("World/Affinities")
	player:SetAttribute("ClassId", "DawnTemplar")
	local dark = Vector3.new(-366, 3, -306)
	TestKit.equal(WorldShape.realm(dark.X, dark.Z), "Hollow")
	engine.workspace.CurrentCamera.CFrame = CFrame.new(dark + Vector3.new(0, 5, 12))
	local pace = player.humanoid.WalkSpeed
	Play.go(engine, player, dark)
	Play.arrived(engine, player)
	engine.advance(5)
	local light = player.root:FindFirstChild("DawnGlow")
	TestKit.truthy(light and light.Brightness > 0.8, "a light in the dark")
	TestKit.falsy(light.Shadows)
	TestKit.equal(player.humanoid.WalkSpeed, pace)
	player.Character:SetAttribute("InCombatUntil", engine.now() + 5)
	engine.advance(1.5)
	TestKit.equal(player.root:FindFirstChild("DawnGlow"), nil, "not in a fight")
	local _, lit = affinities.count()
	TestKit.equal(lit, 0)
	-- fire in the snow, frost by the embers: both show something, and only out of a fight
	for class, at in
		{
			InfernoBrawler = Vector3.new(344, 3, -416),
			RimeWarden = Vector3.new(-386, 3, 20),
		}
	do
		player:SetAttribute("ClassId", class)
		engine.workspace.CurrentCamera.CFrame = CFrame.new(at + Vector3.new(0, 5, 12))
		local bursts = 0
		local function watch(seconds: number): number
			local busiest = 0
			for _ = 1, seconds * 20 do
				engine.advance(0.05)
				local _, busy = engine.client("Vfx/FxParts").counts()
				busiest = math.max(busiest, busy)
			end
			return busiest
		end
		player.Character:SetAttribute("InCombatUntil", engine.now() + 6)
		Play.go(engine, player, at)
		watch(2)
		bursts = watch(3)
		TestKit.equal(bursts, 0, class .. " in a fight")
		if class == "InfernoBrawler" then
			engine.advance(2)
			TestKit.truthy(watch(6) >= 4, "small flames")
		end
	end
end

suite["no sign is drawn into a move: a slide by the water has the ground to itself, and they come back after it"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine, player = g.engine, g.player
	player:SetAttribute("ClassId", "DawnTemplar")
	engine.advance(0.3)
	Play.arrived(engine, player)
	engine.client("Vfx/IdleFx").clearAll()
	local parts = engine.client("Vfx/FxParts")
	local function watch(seconds: number): number
		local busiest = 0
		for _ = 1, seconds * 20 do
			engine.advance(0.05)
			busiest = math.max(busiest, (select(2, parts.counts())))
		end
		return busiest
	end
	TestKit.truthy(watch(4) > 0, "the light finds the water")
	for _, state in { "Sliding", "Dashing", "Attacking" } do
		player.Character:SetAttribute("CombatState", state)
		watch(2) -- what was in the air already goes out
		TestKit.equal(watch(3), 0, state)
	end
	player.Character:SetAttribute("CombatState", "Idle")
	TestKit.truthy(watch(3) > 0, "and it finds it again")
end

--------------------------------------------------------------------------------

local function seenAt(place: Discoveries.Place, change: { [string]: any }?): DiscoveryRules.Seen
	local out: any = {
		x = place.x,
		z = place.z,
		feet = place.y,
		classId = place.classId or "VoltHerald",
		peaceful = true,
	}
	for key, value in change or {} do
		out[key] = value
	end
	return out
end

suite["quiet places: each answers once to whoever stands still in it, and to nobody who walks, fights or is not asked"] = function()
	local ids: { [string]: boolean } = {}
	for _, place in Discoveries.PLACES do
		TestKit.falsy(ids[place.id], "twice: " .. place.id)
		ids[place.id] = true
		local title = Cosmetics.item("title", place.id)
		TestKit.truthy(title and title.level == 0 and title.place and title.hint, place.id)
		TestKit.truthy(place.seconds >= 3 and place.seconds <= 10, "nobody is made to wait")
		local memory = DiscoveryRules.new()
		local answers = 0
		for i = 0, 300 do
			answers += if DiscoveryRules.step(memory, seenAt(place), i * 0.1) then 1 else 0
			if i * 0.1 < place.seconds - 0.05 then
				TestKit.equal(answers, 0, place.id .. " too early")
			end
		end
		TestKit.equal(answers, 1, place.id)
		for name, change in
			{
				fighting = { peaceful = false },
				above = { feet = place.y + 40 },
				away = { x = place.x + place.radius + 1 },
			} :: { [string]: { [string]: any } }
		do
			local other = DiscoveryRules.new()
			for i = 0, 200 do
				local seen = seenAt(place, change)
				TestKit.equal(DiscoveryRules.step(other, seen, i * 0.1), nil, place.id .. name)
			end
		end
		local walking = DiscoveryRules.new()
		for i = 0, 200 do
			local seen = seenAt(place, { x = place.x + math.sin(i * 0.4) * 2 })
			TestKit.equal(DiscoveryRules.step(walking, seen, i * 0.1), nil, place.id .. " pacing")
		end
		if place.classId then
			TestKit.equal(DiscoveryRules.at(seenAt(place, { classId = "Nobody" })), nil, place.id)
		end
	end
	TestKit.truthy(ids.StoneListener, "there are some")
	-- each class can find enough for the colour
	for _, class in FOUR do
		local able = 1 -- the courtesy
		for _, place in Discoveries.PLACES do
			able += if place.classId == nil or place.classId == class then 1 else 0
		end
		TestKit.truthy(able > Discoveries.MOST_OF, class)
	end
	TestKit.truthy(Cosmetics.item("aura", Discoveries.AURA))
	TestKit.falsy(Cosmetics.owns("aura", Discoveries.AURA, "VoltHerald", 500, {}), "by no level")
	TestKit.truthy(
		Cosmetics.owns("aura", Discoveries.AURA, "VoltHerald", 1, { [Discoveries.AURA] = true })
	)
end

suite["a quiet place can be stood in: floor under it at the height it names, in the valley as it is built"] = function()
	for _, place in Discoveries.PLACES do
		if place.id == "MirrorWalker" then
			TestKit.truthy(FrostRules.overWater(place.x, place.z), "on the water")
			TestKit.equal(place.y, FrostRules.TOP)
			continue
		end
		local stood = 0
		for i = 0, 40 do
			local angle, out = i * 2.4, place.radius * 0.85 * math.sqrt(i / 40)
			local x, z = place.x + math.cos(angle) * out, place.z + math.sin(angle) * out
			local floor = BuiltWorld.support(x, place.y + 4, z)
			if
				math.abs(floor - place.y) < place.height
				and BuiltWorld.meets(x, floor + 0.6, floor + 5, z, 0.9) == nil
			then
				stood += 1
			end
		end
		TestKit.truthy(stood >= 8, place.id .. ": room for " .. stood)
	end
end

suite["the server gives what was found: a title and a little XP once, the colour after enough of them, and nothing that counts in a fight"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine, player = g.engine, g.player
	local profiles = engine.server("ProfileService")
	player:SetAttribute("ClassId", "InfernoBrawler")
	local function titles(): { string }
		return profiles.titlesOf(player)
	end
	local xp = engine.client("Profile").get().xp
	local place = Discoveries.PLACES[1]
	local at = Vector3.new(place.x, place.y + SOLES, place.z)
	Play.go(engine, player, at)
	engine.advance(2)
	TestKit.falsy(table.find(titles(), place.id), "not at once")
	engine.advance(5)
	TestKit.truthy(table.find(titles(), place.id), "found")
	TestKit.equal(engine.client("Profile").get().xp, xp + Discoveries.XP)
	local service = engine.server("World/DiscoveryService")
	TestKit.falsy(service.give(player, place.id), "once")
	TestKit.equal(
		engine.client("Profile").get().xp,
		xp + Discoveries.XP,
		"and never again: there is nothing to grind"
	)
	TestKit.falsy(service.give(player, "Sovereign"), "and no other title comes this way")
	local given = 1
	for _, other in Discoveries.PLACES do
		if given < Discoveries.MOST_OF and other.id ~= place.id then
			TestKit.falsy(table.find(titles(), Discoveries.AURA), "not yet")
			service.give(player, other.id)
			given += 1
		end
	end
	TestKit.truthy(table.find(titles(), Discoveries.AURA), "enough of them")
	TestKit.truthy(profiles.wear(player, "aura", Discoveries.AURA), "and it may be worn")
end

suite["a bow to a straw dummy is returned: seen by everybody, and remembered"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine, player = g.engine, g.player
	local straw = engine.workspace.Valley:FindFirstChild("TrainingFigure", true)
	local at = straw:GetAttribute("Pivot")
	local faces = engine.client("World/DummyFaces")
	local function bow(from: any, toward: any)
		Play.go(engine, player, from)
		player.root.CFrame = CFrame.lookAt(from, toward)
		engine.advance(3)
		engine.request(player, "HubRequest", { action = "Emote", id = "bow" })
		engine.advance(0.4)
	end
	local near = Vector3.new(at.X + 5, 3, at.Z)
	bow(near, near + Vector3.new(9, 0, 0))
	TestKit.equal(straw:GetAttribute("BowSeq"), nil, "one's back to it is no bow")
	bow(near, Vector3.new(at.X, 3, at.Z))
	TestKit.equal(straw:GetAttribute("BowSeq"), 1)
	TestKit.equal(faces.lookOf(straw), "Glad")
	TestKit.truthy(table.find(engine.server("ProfileService").titlesOf(player), "GoodManners"))
	local head = straw:FindFirstChild("DummyHead")
	engine.advance(0.4)
	TestKit.truthy(head.CFrame.Position.X > at.X + 0.8, "it leans toward them")
	local rest = head.CFrame.Position.Y
	engine.advance(5)
	TestKit.truthy(head.CFrame.Position.Y > rest, "and stands up again")
	TestKit.equal(faces.lookOf(straw), "Calm")
end

--------------------------------------------------------------------------------

suite["a dummy tells a tap from a blow, a wave and an Awakening: four faces, and one in thirty-seven it liked"] = function()
	local moods = Engine.new().client("World/MoodModel")
	local looks: { [string]: boolean } = {}
	for _, row in
		{
			{ 6, false, false, "Wince" },
			{ 14, false, false, "Shock" },
			{ 6, false, true, "Blown" },
			{ 6, true, false, "Awe" },
			{ 14, true, true, "Awe" },
		}
	do
		local state = moods.new()
		moods.react(state, moods.kindOf(row[1], row[2], row[3]), 10)
		TestKit.equal(moods.look(state, 10.1), row[4])
		TestKit.equal(moods.look(state, 13), "Calm", "for a moment only")
		looks[row[4] :: string] = true
	end
	local state = moods.new()
	moods.react(state, "Awakened", 10)
	moods.react(state, "Light", 10.2)
	TestKit.equal(moods.look(state, 10.3), "Awe", "a tap does not wipe that off")
	local glad, fresh = 0, moods.new()
	for i = 1, moods.RARE * 3 do
		moods.react(fresh, "Light", i * 5)
		glad += if moods.look(fresh, i * 5 + 0.1) == "Glad" then 1 else 0
	end
	TestKit.equal(glad, 3)
	-- the straw ones hear from the server what it was
	local g = Play.watched()
	Play.start(g)
	local engine = g.engine
	local straw = engine.workspace.Valley:FindFirstChild("TrainingFigure", true)
	local faces = engine.client("World/DummyFaces")
	local at = straw:GetAttribute("Pivot") + Vector3.new(0, 3, 0)
	local props = engine.server("World/PropService")
	local head = straw:FindFirstChild("DummyHead")
	local swayed: { [string]: number } = {}
	for kind, look in { Strike = "Wince", Cast = "Shock", SkyLanding = "Blown", Awaken = "Awe" } do
		engine.advance(12)
		local still = head.CFrame.Position
		props.impact(at, 5, 20, 1, 0, engine.now(), kind)
		engine.advance(0.05)
		TestKit.equal(faces.lookOf(straw), look, kind)
		local most = 0
		for _ = 1, 20 do
			engine.advance(1 / 30)
			most = math.max(most, (head.CFrame.Position - still).Magnitude)
		end
		swayed[kind] = most
	end
	TestKit.truthy(swayed.Strike < swayed.Cast, "a tap and a blow")
	TestKit.truthy(swayed.Cast < swayed.SkyLanding, "a blow and a wave")
end

suite["people who stroll look up: at a cast near by, away from one at their feet, and to an Awakening across the valley"] = function()
	local engine = SmallWorld.engine()
	local me = engine.join("A", SmallWorld.FAR)
	local world = SmallWorld.startServer(engine)
	local tag = engine.shared("World/WorldConfig").TAGS.path
	for i, spot in { { 20, 0 }, { 40, 20 }, { 20, 40 }, { 0, 20 } } do
		local mark = Engine.roblox.Instance.new("Part")
		mark.CanCollide, mark.Size = false, Vector3.one
		mark.CFrame = CFrame.new(spot[1], 0, spot[2])
		mark.Position = mark.CFrame.Position
		mark:SetAttribute("Index", i)
		mark.Parent = world
		mark:AddTag(tag)
	end
	engine.workspace.CurrentCamera.CFrame = CFrame.new(20, 10, 20)
	local crowd = engine.client("World/CrowdFx")
	crowd.start(world)
	local function wait(seconds: number)
		for _ = 1, seconds * 30 do
			engine.advance(1 / 30)
			crowd.step(1 / 30)
		end
	end
	local function count(kind: string): number
		local n = 0
		for _, one in crowd.reactions() do
			n += if one == kind then 1 else 0
		end
		return n
	end
	local function happens(kind: string, at: any)
		me.Character:PivotTo(CFrame.new(at))
		me.root.CFrame = CFrame.new(at)
		crowd.onEvent({ kind = kind, who = me.UserId, ability = "x" } :: any, function()
			return me.Character
		end)
	end
	wait(1)
	local _, many = crowd.counts()
	TestKit.truthy(many >= 2 and count("") == many, "minding their own business: " .. many)
	happens("Swing", Vector3.new(20, 3, 20))
	TestKit.equal(count(""), many, "a swing is nothing to them")
	happens("Cast", Vector3.new(20, 3, 60))
	TestKit.equal(count("watch") + count("flinch"), many, "a cast is")
	TestKit.truthy(count("watch") >= 1)
	wait(4)
	TestKit.equal(count(""), many, "and then they go on")
	happens("Cast", Vector3.new(500, 3, 500))
	TestKit.equal(count(""), many, "not one far away")
	happens("Awakened", Vector3.new(500, 3, 500))
	TestKit.equal(count("point"), many, "but an Awakening is seen from everywhere")
	happens("Cast", Vector3.new(20, 3, 60))
	TestKit.equal(count("point"), many, "and nothing less takes their eyes off it")
	happens("Shockwave", crowd.strollers()[1])
	TestKit.truthy(count("flinch") >= 1, "but a wave at their feet")
	crowd.clearAll()
end

suite["the shrine's people: four trades, two legs, eyes; they are not the crowd's, and nothing of them is solid"] = function()
	local engine = Engine.new()
	local figures = engine.client("World/Figures")
	local trades: { [number]: boolean } = {}
	local kept = {}
	for _ = 1, 4 do
		local figure = figures.take(true)
		trades[figure.trade] = true
		table.insert(kept, figure)
		TestKit.truthy(#figure.pieces >= 15 and #figure.pieces <= 20, "parts: " .. #figure.pieces)
		for _, piece in figure.pieces do
			TestKit.falsy(piece.part.CanCollide or piece.part.CanQuery or piece.part.CastShadow)
		end
	end
	TestKit.equal(#trades, 4, "each another")
	local plain = figures.take()
	TestKit.equal(#plain.pieces, 6, "a face in the crowd is six parts")
	figures.give(kept[1])
	TestKit.truthy(figures.take() ~= kept[1], "a seat takes no townsman")
	TestKit.equal(figures.take(true), kept[1])
	-- a step: one leg forward, one back
	figures.pose(kept[2], CFrame.new(0, 0, 0), 0, 0, 0, { swing = 0.5 })
	figures.flush()
	local legs = {}
	for _, piece in kept[2].pieces do
		if piece.limb == "leftLeg" or piece.limb == "rightLeg" then
			legs[piece.limb] = piece.part.CFrame.Position.Z
		end
	end
	TestKit.truthy(legs.leftLeg * legs.rightLeg < 0, "they walk")
end

return suite
