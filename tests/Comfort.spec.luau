--!strict
--[[
	What makes a fight easier to read and the valley easier to look at, and changes nothing in either: the sounds one can
	try, the press that waits, the plates that step back, where a blow came from, that one's own has landed, how long until
	a class may be changed, and the way home.
]]
local ClassVoice = require("../src/client/Audio/ClassVoice")
local Engine = require("./support/Engine")
local PeaceModel = require("../src/client/Hud/PeaceModel")
local Play = require("./support/Play")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local CFrame = Engine.roblox.CFrame

local function started(): (any, any)
	local g = Play.watched()
	Play.start(g)
	return g.engine, g.player
end

local function setting(engine: any, key: string, value: any)
	engine.client("Settings/SettingsStore").set(key, value)
	engine.advance(0.05)
end

-- What Combat sends when a blow lands, as this client hears it.
local function blow(engine: any, who: number, by: number, amount: number, extra: any?)
	local event = engine.shared("Presentation").hit(who, by, nil, amount, false)
	for key, value in extra or {} do
		event[key] = value
	end
	engine.server("Network").broadcast("CombatHappened", event)
end

suite["the sound page plays this class's own hit, dash and Awakening, one at a time, and not in a fight"] = function()
	for _, class in { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" } do
		local engine, player = started()
		player:SetAttribute("ClassId", class)
		Play.tap(engine, "O")
		engine.advance(0.4)
		local page = Play.find(Play.find(player.screen, "ElementalMenus"), "Audio")
		TestKit.equal(Play.find(page, "Try it").Hint.Text, "Audio ready", "every sound is loaded")
		for name, cue in { HIT = "HitConfirm", DASH = "DashBurst", ULT = "AwakeningActivate" } do
			engine.played = {}
			Play.click(Play.find(page, "Test" .. name))
			TestKit.truthy(
				table.find(engine.played, ClassVoice.of(class, cue)),
				class .. " " .. name .. ": " .. table.concat(engine.played, " ")
			)
			engine.advance(0.3)
		end
		-- pressed again and again it is still one
		for _ = 1, 5 do
			Play.click(Play.find(page, "TestULT"))
			engine.advance(0.2)
		end
		engine.advance(0.2)
		local buses = 0
		for _, item in engine.game:GetService("SoundService"):GetDescendants() do
			if
				item:IsA("SoundGroup")
				and item.Name == ClassVoice.of(class, "AwakeningActivate")
			then
				buses += 1
			end
		end
		TestKit.equal(buses, 1, class .. ": one Awakening at a time")
		player.Character:SetAttribute("InCombatUntil", engine.now() + 5)
		engine.played = {}
		Play.click(Play.find(page, "TestHIT"))
		TestKit.equal(table.concat(engine.played, " "), "UiDenied", "not in a fight")
	end
end

suite["a press that has to wait blinks on its plate, if asked for, and goes out when the fighter is free"] = function()
	local engine, player = started()
	local character = player.Character
	local plate = Play.find(player.screen, "AbilityStack"):FindFirstChild("Dash", true)
	local mark = plate.Queued
	local told = {}
	engine.client("CombatActions").onQueued(function(action, what)
		table.insert(told, action .. " " .. what)
	end)
	character:SetAttribute("CombatState", "Stunned")
	engine.requests = {}
	Play.tap(engine, "Q")
	TestKit.equal(#engine.requests, 0, "stunned: nothing is asked for")
	TestKit.equal(mark.BackgroundTransparency, 1, "the indicator is off as shipped")
	engine.advance(0.3)
	TestKit.equal(table.concat(told, ", "), "Dash held, Dash dropped", "too early to be kept")
	setting(engine, "inputQueue", true)
	table.clear(told)
	Play.press(engine, "Q")
	engine.advance(0.02)
	TestKit.truthy(mark.BackgroundTransparency < 0.4, "it blinks")
	character:SetAttribute("CombatState", "Idle")
	engine.advance(0.05)
	TestKit.equal(engine.requests[#engine.requests].payload.action, "Dash", "free: out it goes")
	TestKit.equal(table.concat(told, ", "), "Dash held, Dash fired")
	engine.advance(0.5)
	TestKit.equal(mark.BackgroundTransparency, 1, "and the line is gone")
end

suite["quiet HUD: calm for a while and the plates step back; any sign of a fight and they are there at once"] = function()
	local calm = {
		on = true,
		peaceful = true,
		idle = true,
		engaged = false,
		holding = false,
		speed = 12,
		sinceActed = 9,
		hurt = false,
	}
	TestKit.truthy(PeaceModel.calm(calm))
	for key, value in
		{
			on = false,
			peaceful = false,
			idle = false,
			engaged = true,
			holding = true,
			speed = 29,
			sinceActed = 1,
			hurt = true,
		} :: { [string]: any }
	do
		local other: any = table.clone(calm)
		other[key] = value
		TestKit.falsy(PeaceModel.calm(other), key .. " brings them back")
	end
	TestKit.truthy(PeaceModel.WAKE_SECONDS <= 0.1, "in a few frames")
	TestKit.equal(PeaceModel.opacity("AbilityStack", 0), 1)
	TestKit.equal(PeaceModel.opacity("LightAttack", 1), 1, "a button for a finger stays")

	local engine, player = started()
	local stack = Play.find(player.screen, "AbilityStack")
	engine.advance(8)
	TestKit.equal(stack.GroupTransparency, 0, "off as shipped")
	setting(engine, "quietHud", true)
	engine.advance(6)
	TestKit.truthy(stack.GroupTransparency > 0.7, "stepped back: " .. stack.GroupTransparency)
	-- a key: the request is out in the same moment, the plates a few frames later
	engine.requests = {}
	local held = Play.press(engine, "Q")
	TestKit.equal(engine.requests[1].payload.action, "Dash", "the press does not wait for them")
	engine.advance(0.12)
	TestKit.equal(stack.GroupTransparency, 0, "all there")
	Play.release(engine, held)
	engine.advance(8)
	TestKit.truthy(stack.GroupTransparency > 0.7, "and away again")
	player.Character:SetAttribute("InCombatUntil", engine.now() + 6)
	engine.advance(0.12)
	TestKit.equal(stack.GroupTransparency, 0, "a blow brings them back")
	engine.advance(12)
	player.Character:SetAttribute("InDuel", true)
	engine.advance(0.12)
	TestKit.equal(stack.GroupTransparency, 0, "a duel keeps them")
	player.Character:SetAttribute("InDuel", nil)
	setting(engine, "quietHud", false)
	engine.advance(0.2)
	TestKit.equal(stack.GroupTransparency, 0)
end

suite["where a blow came from: the arc points at its sender for as long as it lasts, and there are only a few"] = function()
	local engine, player = started()
	local arcs = engine.client("Hud/Widgets/DamageArc")
	local ahead, eye = Vector3.new(0, 0, -1), Vector3.new(0, 5, 0)
	for _, case in
		{
			{ Vector3.new(0, 0, -9), 0, "ahead" },
			{ Vector3.new(9, 40, 0), 90, "right, however high" },
			{ Vector3.new(-9, 0, 0), -90, "left" },
			{ Vector3.new(6, 0, -6), 45, "ahead and right" },
		} :: { any }
	do
		TestKit.truthy(math.abs(arcs.bearing(ahead, eye, case[1]) - case[2]) < 1e-3, case[3])
	end
	TestKit.truthy(math.abs(arcs.bearing(ahead, eye, Vector3.new(0, 0, 9))) > 179, "behind")

	local camera = engine.workspace.CurrentCamera
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 8, 12), Vector3.new(0, 3, 0))
	local foe = Play.join(engine, "B", Vector3.new(30, 3, 12))
	local ring = Play.find(player.screen, "DamageArcs")
	local function lit(): { any }
		local out = {}
		for _, arc in ring:GetChildren() do
			if arc.Visible then
				table.insert(out, arc)
			end
		end
		return out
	end
	blow(engine, player.UserId, foe.UserId, 6)
	engine.advance(0.05)
	TestKit.equal(#lit(), 1)
	TestKit.truthy(math.abs(lit()[1].Rotation - 90) < 8, "at the right: " .. lit()[1].Rotation)
	for _, piece in lit()[1]:GetChildren() do
		local x, y = piece.Position.X.Offset, piece.Position.Y.Offset
		TestKit.truthy(math.sqrt(x * x + y * y) > 80, "the middle of the screen stays free")
	end
	-- the camera turns: the arc goes round
	camera.CFrame = CFrame.lookAt(Vector3.new(0, 8, 12), Vector3.new(30, 8, 12))
	engine.advance(0.05)
	TestKit.truthy(math.abs(lit()[1].Rotation) < 8, "ahead now: " .. lit()[1].Rotation)
	for _ = 1, 12 do
		blow(engine, player.UserId, foe.UserId, 3)
		engine.advance(0.03)
	end
	TestKit.equal(#lit(), 1, "the same sender, the same arc")
	engine.advance(0.9)
	TestKit.equal(#lit(), 0, "gone in under a second")
	blow(engine, foe.UserId, player.UserId, 6)
	blow(engine, player.UserId, nil :: any, 2)
	engine.advance(0.05)
	TestKit.equal(#lit(), 0, "not for a blow one lands, nor for a burn")
end

suite["a blow that lands is ticked at once by what this screen sees, and lit by the server's word"] = function()
	local engine, player = started()
	local foe = Play.join(engine, "B", Vector3.new(0, 3, 4))
	engine.advance(2)
	Play.go(engine, player, Vector3.new(0, 3, 10))
	player.root.CFrame = CFrame.lookAt(Vector3.new(0, 3, 10), Vector3.new(0, 3, 4))
	foe.Character:SetAttribute("Invulnerable", nil)
	local tick = Play.find(player.screen, "HitTick")
	local stroke = tick:FindFirstChild("Stroke")
	local clear = engine.client("Hud/HitTick").CLEAR
	local health = foe.Character:GetAttribute("CombatHealth")
	engine.server("Network") -- the server hears nothing here: the wire is cut
	local wired = engine.wired
	engine.wired = nil
	Play.tap(engine, "", "MouseButton1")
	engine.advance(0.08)
	TestKit.truthy(tick.Visible, "before any answer")
	TestKit.truthy(stroke.BackgroundTransparency > 0.4, "and faintly: it is only a guess")
	TestKit.equal(foe.Character:GetAttribute("CombatHealth"), health, "it hurt nobody")
	engine.wired = wired
	engine.advance(1)
	TestKit.falsy(tick.Visible, "gone")
	blow(engine, foe.UserId, player.UserId, 6)
	engine.advance(0.02)
	TestKit.truthy(stroke.BackgroundTransparency < 0.2, "the server's word lights it")
	for _, bar in tick:GetChildren() do
		local out = math.sqrt(bar.Position.X.Offset ^ 2 + bar.Position.Y.Offset ^ 2)
		TestKit.truthy(out - bar.Size.X.Offset / 2 >= clear - 0.01, "the very middle is free")
	end
	engine.advance(0.4)
	TestKit.falsy(tick.Visible)
	-- nobody in reach: a swing at the air shows nothing
	Play.go(engine, player, Vector3.new(0, 3, 60))
	Play.tap(engine, "", "MouseButton1")
	engine.advance(0.15)
	TestKit.falsy(tick.Visible, "nobody there")
end

suite["the rail says how long until another class may be chosen, without opening anything"] = function()
	local engine, player = started()
	local button = Play.find(player.screen, "Rail"):FindFirstChild("Fighters")
	engine.advance(8)
	local function round(): number
		local sum = 0
		for i = 1, 4 do
			local side = button:FindFirstChild("Wait" .. i)
			if side and side.Visible then
				sum += math.max(side.Size.X.Scale, side.Size.Y.Scale)
			end
		end
		return sum / 4
	end
	TestKit.equal(round(), 0, "free")
	player.Character:SetAttribute("InCombatUntil", engine.now() + 6)
	engine.advance(0.05)
	TestKit.truthy(round() > 0.95, "all the way round")
	TestKit.equal(button.WaitTime.Text, "6")
	engine.advance(3)
	TestKit.truthy(math.abs(round() - 0.5) < 0.05, "half of it: " .. round())
	TestKit.equal(button.WaitTime.Text, "3")
	engine.advance(3.2)
	TestKit.equal(round(), 0, "free again")
	TestKit.falsy(button.WaitTime.Visible)
	player.Character:SetAttribute("InDuel", true)
	engine.advance(0.05)
	TestKit.equal(round(), 1, "a duel has no end one could count to")
	TestKit.falsy(button.WaitTime.Visible)
end

suite["the way home: one press, for everybody, by the same rules as any journey"] = function()
	local engine, player = started()
	local shrines = engine.shared("Config/Shrines")
	local arrival = engine.server("World/ShrineService").arrival(shrines.HOME)
	TestKit.truthy(arrival, "it stands")
	TestKit.falsy(engine.client("Profile").hasShrine(shrines.HOME), "not found yet")
	local home = Play.find(player.screen, "Rail"):FindFirstChild("Return to hub")
	local before = player.root.Position
	player.Character:SetAttribute("InCombatUntil", engine.now() + 4)
	Play.click(home)
	engine.advance(1)
	TestKit.truthy((player.root.Position - before).Magnitude < 1, "not out of a fight")
	TestKit.truthy(
		string.find(
			Play.find(player.screen, "BannerPlace"):FindFirstChild("Line", true).Text,
			"In combat"
		),
		"and it says for how long"
	)
	engine.advance(5)
	Play.click(home)
	engine.advance(1.2)
	TestKit.truthy((player.root.Position - arrival.Position).Magnitude < 8, "home")
end

return suite
