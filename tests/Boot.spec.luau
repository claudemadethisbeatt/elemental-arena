--!strict
--[[
	The whole game, started: the real server entry point and the real client entry point in one mock engine, PLAY pressed
	and everything used. It finds script errors, broken wiring, leaks on respawn and requests nobody handles. How any of
	it looks, sounds or feels is for a human in Studio.
]]
local Engine = require("./support/Engine")
local SmallWorld = require("./support/SmallWorld")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Enum = Engine.roblox.Enum
local Vector3 = Engine.roblox.Vector3
local FAR = SmallWorld.FAR

type Game = { engine: any, player: any }

-- Start both halves; what the client sends arrives at the server, and the other way round.
local function boot(options: any?): Game
	local engine = SmallWorld.engine(options or { raw = true, studio = false })
	local player = engine.join("A", FAR)
	engine.startServer()
	engine.advance(0.5)
	engine.wire(player)
	engine.startClient()
	engine.advance(0.5)
	return { engine = engine, player = player }
end

local function press(engine: any, key: string, kind: string?)
	local input = {
		UserInputType = Enum.UserInputType[kind or "Keyboard"],
		KeyCode = if kind then nil else Enum.KeyCode[key],
		Position = Vector3.new(0, 0, 0),
	}
	engine.input.InputBegan:Fire(input, false)
	return input
end

local function release(engine: any, input: any)
	engine.input.InputEnded:Fire(input, false)
end

local function tap(engine: any, key: string, kind: string?)
	local input = press(engine, key, kind)
	engine.advance(0.05)
	release(engine, input)
end

local function find(root: any, name: string): any
	return root:FindFirstChild(name, true)
end

local function click(button: any)
	assert(button, "no such button")
	Engine.signalOf(button, "Activated"):Fire()
	Engine.signalOf(button, "MouseButton1Click"):Fire()
end

local function play(g: Game)
	click(find(g.player.screen, "PlayButton"))
	g.engine.advance(0.3)
	-- the first drop is a dive: let it land
	for _ = 1, 200 do
		if g.player.Character:GetAttribute("SpawnDropState") ~= "Diving" then
			break
		end
		local at = g.player.root.Position
		g.player.place(Vector3.new(at.X, math.max(3, at.Y - 6), at.Z), Vector3.new(0, -60, 0))
		g.engine.advance(0.05)
	end
	g.player.place(FAR)
	g.engine.advance(4)
end

suite["it boots, PLAY gives a HUD with bottom-left health, and nothing errors or warns"] = function()
	local g = boot()
	play(g)
	local hud = find(g.player.screen, "ElementalHud")
	TestKit.truthy(hud, "the HUD is there")
	TestKit.equal(find(hud, "Health").Text, "100", "and shows the server's health")
	local vitals = hud:FindFirstChild("HealthHeader")
	TestKit.truthy(
		vitals.AnchorPoint.X == 0 and vitals.AnchorPoint.Y == 1 and vitals.Position.Y.Scale > 0.9,
		"at the bottom left"
	)
	for _, line in g.engine.warnings do
		error("a warning: " .. line)
	end
	TestKit.falsy(find(g.player.screen, "ElementalStartMenu"), "the menu is gone")
end

-- What the server did with each remote's requests (Server/Network counts them as attributes).
local function outcomes(engine: any): { [string]: number }
	local totals: { [string]: number } = {}
	local remotes = engine.game:GetService("ReplicatedStorage").Remotes
	for _, remote in remotes:GetChildren() do
		for name, value in remote:GetAttributes() do
			if type(value) == "number" and name ~= "MockId" then
				totals[name] = (totals[name] or 0) + value
			end
		end
	end
	return totals
end

suite["behind the menu nobody can be hit, and PLAY drops over the spawn however far they wandered"] = function()
	local g = boot()
	local engine, player = g.engine, g.player
	local combat = engine.server("Combat")
	TestKit.equal(player.Character:GetAttribute("Invulnerable"), true, "sheltered at once")
	for step = 1, 10 do
		player.place(FAR + Vector3.new(step * 3, 0, 0))
		engine.advance(0.3)
	end
	TestKit.equal(player.Character:GetAttribute("Invulnerable"), true, "for as long as it takes")
	TestKit.equal(#combat.fightersExcept(nil), 0, "and no target")
	TestKit.equal(player.Character:GetAttribute("TeleportedAt"), nil)
	click(find(player.screen, "PlayButton"))
	engine.advance(0.3)
	local at = player.root.Position
	TestKit.truthy(
		math.abs(at.X - FAR.X) < 1 and math.abs(at.Z - FAR.Z) < 1,
		"over the spawn, not " .. tostring(at)
	)
	TestKit.truthy(
		player.Character:GetAttribute("TeleportedAt"),
		"the movement watch knows the server did it"
	)
end

suite["every key does its thing, through one path, and the server handles every request"] = function()
	local g = boot()
	play(g)
	local engine, player = g.engine, g.player
	local character = player.Character
	local states: { [string]: boolean } = {}
	character:GetAttributeChangedSignal("CombatState"):Connect(function()
		states[character:GetAttribute("CombatState")] = true
	end)
	engine.requests = {}
	tap(engine, "", "MouseButton1")
	engine.advance(1)
	tap(engine, "Q")
	engine.advance(1)
	for _, key in { "One", "Two", "Three" } do
		tap(engine, key)
		engine.advance(1.5)
	end
	local held = press(engine, "F")
	engine.advance(0.3)
	TestKit.equal(character:GetAttribute("CombatState"), "Blocking", "F holds a guard")
	release(engine, held)
	engine.advance(0.3)
	TestKit.equal(character:GetAttribute("CombatState"), "Idle", "and lets it down")
	player.humanoid.MoveDirection = Vector3.new(0, 0, -1)
	held = press(engine, "LeftShift")
	engine.advance(0.6)
	local movement = engine.shared("Config/Movement")
	TestKit.equal(player.humanoid.WalkSpeed, movement.sprint, "Shift sprints while moving")
	player.humanoid.MoveDirection = Vector3.zero
	engine.advance(0.6)
	TestKit.equal(player.humanoid.WalkSpeed, movement.walk, "and stops with the feet")
	release(engine, held)
	held = press(engine, "R")
	engine.advance(0.5)
	release(engine, held)
	engine.advance(0.5)
	for _, state in { "Attacking", "Dashing", "Casting", "Blocking" } do
		TestKit.truthy(states[state], "the fighter was " .. state)
	end
	local seen: { [string]: number } = {}
	for _, request in engine.requests do
		if request.remote == "ActionRequest" then
			seen[request.payload.action] = (seen[request.payload.action] or 0) + 1
		end
	end
	TestKit.equal(seen.LightAttack, 1, "one click, one request")
	TestKit.equal(seen.Dash, 1, "one dash")
	TestKit.equal(seen.Ability, 3, "three abilities")
	TestKit.equal(seen.BlockStart, 1, "one guard")
	local totals = outcomes(engine)
	for _, bad in { "Unhandled", "Invalid", "Errored" } do
		TestKit.equal(totals[bad] or 0, 0, bad .. " requests")
	end
end

suite["five respawns leave nothing behind"] = function()
	local g = boot()
	play(g)
	local function respawn()
		g.player.LoadCharacterAsync()
		g.engine.advance(1)
		for _ = 1, 60 do
			local at = g.player.root.Position
			g.player.place(Vector3.new(at.X, math.max(3, at.Y - 8), at.Z), Vector3.new(0, -60, 0))
			g.engine.advance(0.05)
		end
		g.player.place(FAR)
		g.engine.advance(3)
	end
	respawn()
	respawn()
	local before = Engine.connectionSources()
	local hud = find(g.player.screen, "ElementalHud")
	local instances = #hud:GetDescendants()
	for _ = 1, 5 do
		respawn()
	end
	TestKit.equal(#hud:GetDescendants(), instances, "the HUD did not grow")
	local grown = {}
	for source, count in Engine.connectionSources() do
		if count > (before[source] or 0) + 1 then
			table.insert(
				grown,
				string.format("%s: %d, then %d", source, before[source] or 0, count)
			)
		end
	end
	TestKit.equal(#grown, 0, "connections that pile up:\n      " .. table.concat(grown, "\n      "))
end

suite["settings: they act at once, save themselves, come back with the player, and reset"] = function()
	local g = boot()
	play(g)
	local engine = g.engine
	local store = engine.client("Settings/SettingsStore")
	local sound = engine.game:GetService("SoundService")
	store.set("master", 40)
	TestKit.truthy(math.abs(sound.Master.Volume - 0.16) < 1e-6, "the master bus moved")
	store.set("graphics", "Low")
	TestKit.equal(engine.client("World/Graphics").status().active, "Low", "the preset too")
	store.set("telemetry", true)
	local line = find(g.player.screen, "Telemetry")
	TestKit.truthy(line.Visible, "the telemetry line shows")
	engine.advance(2)
	TestKit.truthy(string.find(find(line, "Text").Text, "Low"), "and names the preset")
	TestKit.truthy(store.bind("Dash", "Keyboard:C"), "a new key for the dash")
	engine.requests = {}
	tap(engine, "Q")
	engine.advance(0.3)
	TestKit.equal(#engine.requests, 0, "Q does nothing now")
	tap(engine, "C")
	engine.advance(0.3)
	TestKit.equal(engine.requests[1].payload.action, "Dash", "C dashes")
	engine.advance(2)
	engine.leave(g.player)
	engine.advance(1)
	local saved = engine.stores.PlayerProfiles[next(engine.stores.PlayerProfiles) :: string]
	TestKit.equal(saved.settings.master, 40, "saved")
	TestKit.equal(saved.keybinds.Dash, "Keyboard:C", "with the key")
	store.reset()
	TestKit.equal(store.get("master"), 80, "back to the default")
	TestKit.truthy(math.abs(sound.Master.Volume - 0.64) < 1e-6, "heard at once")
end

suite["the menus: settings and shrines open one at a time, and travel goes where it says"] = function()
	local g = boot()
	play(g)
	local engine, player = g.engine, g.player
	local menus = find(player.screen, "ElementalMenus")
	tap(engine, "O")
	engine.advance(0.4)
	TestKit.truthy(menus.Settings.Visible, "O opens the settings")
	tap(engine, "M")
	engine.advance(0.4)
	TestKit.truthy(menus.Travel.Visible and not menus.Settings.Visible, "M swaps to the shrines")
	engine.server("ProfileService").debugDiscoverAll(player)
	engine.advance(0.3)
	player.place(FAR)
	local go = menus.Travel:FindFirstChild("Moon", true):FindFirstChild("Go")
	TestKit.truthy(go.Visible, "a found shrine can be travelled to")
	click(go)
	engine.advance(1.5)
	TestKit.truthy((player.root.Position - Vector3.new(-60, 3, -47)).Magnitude < 5, "there")
	engine.advance(6)
	player.Character:SetAttribute("InCombatUntil", engine.now() + 30)
	tap(engine, "M")
	engine.advance(0.5)
	click(go)
	engine.advance(1)
	TestKit.truthy(
		string.find(menus.Travel:FindFirstChild("Foot", true).Text, "In combat"),
		"in combat it says why not"
	)
end

suite["photo mode: the HUD steps aside, the fighter stands still, and a blow ends it"] = function()
	local g = boot()
	play(g)
	local engine, player = g.engine, g.player
	local hud = find(player.screen, "ElementalHud")
	tap(engine, "P")
	engine.advance(0.3)
	TestKit.equal(hud.Enabled, false, "no HUD in the picture")
	TestKit.truthy(engine.modules["action PhotoModeSink"], "keys are swallowed")
	engine.requests = {}
	tap(engine, "", "MouseButton1")
	tap(engine, "One")
	TestKit.equal(#engine.requests, 0, "and nothing strikes")
	player.Character:SetAttribute("InCombatUntil", engine.now() + 6)
	engine.advance(1)
	TestKit.equal(hud.Enabled, true, "a blow brings it back")
	TestKit.falsy(engine.modules["action PhotoModeSink"], "and the keys")
	tap(engine, "P")
	engine.advance(0.3)
	TestKit.equal(hud.Enabled, true, "and it stays shut while in combat")
end

suite["a find is announced once, and a claimed chest pays once on screen too"] = function()
	local g = boot()
	play(g)
	local engine, player = g.engine, g.player
	local title = find(find(player.screen, "ElementalHud"), "BannerPlace").Banner.Title
	engine.advance(5)
	local said: { string } = {}
	title:GetAttributeChangedSignal("x")
	local last = title.Text
	local function listen(seconds: number)
		engine.advance(seconds, function()
			if title.Text ~= last then
				last = title.Text
				table.insert(said, last)
			end
		end)
	end
	player.place(Vector3.new(30, 3, -42))
	listen(6)
	player.place(FAR)
	listen(1)
	player.place(Vector3.new(30, 3, -42))
	listen(5)
	local treasures = engine.shared("Config/Treasures")
	local times = 0
	for _, text in said do
		if text == treasures.BY_ID.HubTerrace.title then
			times += 1
		end
	end
	TestKit.equal(times, 1, "said once: " .. table.concat(said, ", "))
end

suite["touch: the menu's Mobile choice gives buttons that press the same actions"] = function()
	local g = boot()
	local engine, player = g.engine, g.player
	local picks = {}
	for _, item in find(player.screen, "ElementalStartMenu"):GetDescendants() do
		if item.Name == "PickButton" then
			table.insert(picks, item)
		end
	end
	TestKit.equal(#picks, 2, "two choices")
	for _, choice in picks do
		if choice.Parent.Position.X.Offset > 0 then
			click(choice) -- the right-hand plate is Mobile
		end
	end
	TestKit.equal(player.GetAttribute(player, "InputMode"), "Mobile", "taken")
	play(g)
	local hud = find(player.screen, "ElementalHud")
	local strike = hud:FindFirstChild("LightAttack")
	if player.GetAttribute(player, "InputMode") ~= "Mobile" then
		error("the menu did not take the Mobile choice")
	end
	TestKit.truthy(strike and strike.Visible, "a strike button")
	local button = strike:FindFirstChild("Button", true)
	engine.requests = {}
	local touch = { UserInputType = Enum.UserInputType.Touch, Position = Vector3.zero }
	Engine.signalOf(button, "InputBegan"):Fire(touch)
	Engine.signalOf(button, "InputEnded"):Fire(touch)
	engine.advance(0.2)
	TestKit.equal(engine.requests[1].payload.action, "LightAttack", "which strikes")
	for action, wanted in { Ability1 = "Ability", Dash = "Dash" } do
		engine.advance(2)
		engine.requests = {}
		local plate = find(hud, "AbilityStack"):FindFirstChild(action, true)
		Engine.signalOf(plate:FindFirstChild("Tap"), "InputBegan"):Fire(touch)
		Engine.signalOf(plate:FindFirstChild("Tap"), "InputEnded"):Fire(touch)
		engine.advance(0.2)
		TestKit.equal(engine.requests[1].payload.action, wanted, "a tap on the plate casts it")
	end
	TestKit.truthy(find(hud, "SettingsOpen") and find(hud, "TravelOpen"), "and the menus' buttons")
end

suite["Studio's tools: levels, refills and the debug ult work and touch no combat number"] = function()
	local g = boot({ raw = true, studio = true })
	play(g)
	local engine, player = g.engine, g.player
	local debug_ = engine.client("Dev/StudioDebug")
	local character = player.Character
	debug_.run("/lvl 500")
	engine.advance(0.3)
	TestKit.equal(player.GetAttribute(player, "Level"), 500, "level 500 on the server's word")
	TestKit.equal(character:GetAttribute("CombatMaxHealth"), 100, "the same health as level 1")
	tap(engine, "Three")
	engine.advance(1.5)
	TestKit.truthy(character:GetAttribute("CombatAbility3ReadyAt"), "on cooldown")
	debug_.run("/cd")
	engine.advance(0.3)
	TestKit.equal(character:GetAttribute("CombatAbility3ReadyAt"), nil, "refilled")
	TestKit.equal(character:GetAttribute("CombatAwakeningMeter"), 100, "the meter too")
	debug_.run("/class rimewarden")
	engine.advance(0.3)
	TestKit.equal(player.GetAttribute(player, "ClassId"), "RimeWarden", "a preview element")
	tap(engine, "One")
	engine.advance(1)
	tap(engine, "G")
	engine.advance(12)
	TestKit.truthy(character:GetAttribute("CombatAwakeningUntil"), "G awakens")
end

return suite
