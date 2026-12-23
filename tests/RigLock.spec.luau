--!strict
-- Every spawn is the canonical body with all thirteen joints, whatever the engine or an avatar does.
local Engine = require("./support/Engine")
local RigRules = require("../src/shared/RigRules")
local TestKit = require("./TestKit")
local fs = require("@lune/fs")
local suite: TestKit.Suite = {}

suite["the thirteen joints are exactly the ones the procedural animator binds"] = function()
	local source = fs.readFile("src/client/Animation/ProceduralAnimator.luau")
	local block = string.match(source, "JOINT_ALIASES.-=%s*(%b{})")
	TestKit.truthy(block, "found the animator's list")
	local names: { [string]: boolean } = {}
	local count = 0
	for name in string.gmatch(block :: string, 'name = "(%w+)"') do
		names[name] = true
		count += 1
	end
	TestKit.equal(count, 13)
	TestKit.equal(#RigRules.JOINTS, 13)
	TestKit.equal(#RigRules.missing(names), 0, "the same thirteen")
	names.Waist = nil
	TestKit.equal(table.concat(RigRules.missing(names), ","), "Waist", "a lost joint is named")
end

suite["nobody spawns before the world is ready, and then everybody wears the template"] = function()
	local engine = Engine.new()
	engine.Players.CharacterAutoLoads = true
	local early = engine.join("Early") -- already in the server when it starts
	local open = false
	engine.server("RigLock").start(function()
		while not open do
			engine.task.wait(0.1)
		end
	end)
	TestKit.equal(engine.Players.CharacterAutoLoads, false, "held back")
	local waiting = engine.join("Waiting")
	engine.advance(1)
	TestKit.equal(waiting.Character, nil, "no body without a floor")
	open = true
	engine.advance(0.5)
	TestKit.equal(engine.Players.CharacterAutoLoads, false, "respawns stay with Server/Respawn")
	for _, player in { early, waiting } do
		TestKit.equal(player.Character:GetAttribute(RigRules.MARK), true, player.Name)
	end
	local late = engine.join("Late")
	TestKit.equal(late.Character:GetAttribute(RigRules.MARK), true, "and whoever joins later")
end

suite["clothes and accessories that reach a body are taken off"] = function()
	local engine = Engine.new()
	engine.server("RigLock").start(function() end)
	local player = engine.join("A")
	engine.advance(0.2)
	for _, class in { "Accessory", "Shirt", "Pants" } do
		local item = Engine.roblox.Instance.new(class)
		item.Name = "Worn" .. class
		item.Parent = player.Character
		Engine.signalOf(player.Character, "ChildAdded"):Fire(item)
	end
	engine.advance(0.2)
	for _, class in { "Accessory", "Shirt", "Pants" } do
		TestKit.equal(player.Character:FindFirstChild("Worn" .. class), nil, class)
	end
	TestKit.truthy(player.Character:FindFirstChild("Head"), "the body itself stays")
end

suite["a body that lost a joint is replaced once, not for ever"] = function()
	local engine = Engine.new()
	engine.server("RigLock").start(function() end)
	engine.advance(0.1)
	local template = engine.game:GetService("StarterPlayer"):FindFirstChild("StarterCharacter")
	template:FindFirstChild("LeftKnee", true):Destroy()
	local player = engine.join("A")
	engine.advance(10)
	TestKit.equal(player.loads, 2, "one spawn and one replacement")
end

return suite
