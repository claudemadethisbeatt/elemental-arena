--!strict
--[[
	The figure in a window (class choice, wardrobe) is always a whole body in the class and look asked for last: when the
	body it is copied from comes late or in pieces, when somebody flicks through everything there is, and when a look
	cannot be put on. And nothing of it is left when the window closes.
]]
local Config = require("../src/shared/Config/Cosmetics")
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local CFrame = Engine.roblox.CFrame
local Instance = Engine.roblox.Instance

local LIMB_OF: { [string]: { string } } = {
	Root = { "HumanoidRootPart", "LowerTorso" },
	Waist = { "LowerTorso", "UpperTorso" },
	Neck = { "UpperTorso", "Head" },
	LeftShoulder = { "UpperTorso", "LeftUpperArm" },
	RightShoulder = { "UpperTorso", "RightUpperArm" },
}

local function booted(): (any, any, any, any)
	local g = Play.boot()
	Play.start(g)
	local starter = g.engine.game:GetService("StarterPlayer")
	local template = starter:FindFirstChild("StarterCharacter")
	TestKit.truthy(template, "the server made the body everybody has")
	return g.engine, starter, template, g.player
end

local function run(engine: any, figure: any, seconds: number)
	for _ = 1, math.ceil(seconds * 30) do
		engine.advance(1 / 30)
		figure.step(1 / 30)
	end
end

local function bodies(figure: any): number
	local n = 0
	for _, item in figure.frame:FindFirstChildOfClass("WorldModel"):GetChildren() do
		n += if item:IsA("Model") then 1 else 0
	end
	return n
end

local function dresses(figure: any): number
	local n = 0
	for _, item in figure.frame:GetDescendants() do
		n += if item.Name == "Look" then 1 else 0
	end
	return n
end

local function looksOf(classId: string): { string }
	local list = {}
	for id, look in Config.BY_ID do
		if look.classId == classId then
			table.insert(list, id)
		end
	end
	table.sort(list)
	return list
end

-- A look of the Brawler's with something on the chest.
local function armoured(): string
	for _, id in looksOf("InfernoBrawler") do
		for _, block in Config.BY_ID[id].set.blocks do
			if block.limb == "UpperTorso" then
				return id
			end
		end
	end
	error("no look has a chest piece")
end

suite["the body comes late, and then in pieces: the figure waits for the whole of it and then stands there"] = function()
	local engine, starter, template, player = booted()
	player.Character = nil -- and no fighter to copy either
	template.Parent = nil
	local holder = Instance.new("Frame")
	local figure = engine.client("Cosmetics/Mannequin").build(holder, "VoltHerald", nil)
	run(engine, figure, 1)
	TestKit.equal(bodies(figure), 0, "nothing to copy yet")
	TestKit.falsy(figure.showing(), "and it says so")
	local arm = template:FindFirstChild("LeftUpperArm")
	arm.Parent = nil
	template.Parent = starter
	run(engine, figure, 1)
	TestKit.equal(bodies(figure), 0, "half a body is not shown")
	arm.Parent = template
	run(engine, figure, 0.5)
	TestKit.equal(bodies(figure), 1, "whole: there it is")
	TestKit.truthy(figure.showing(), "as asked for")
	figure.destroy()
end

suite["a body that never comes whole is shown as it is after a while, rather than an empty window"] = function()
	local engine, _, template = booted()
	template:FindFirstChild("LeftHand").Parent = nil
	local holder = Instance.new("Frame")
	local figure = engine.client("Cosmetics/Mannequin").build(holder, "DawnTemplar", nil)
	run(engine, figure, 1)
	TestKit.equal(bodies(figure), 0)
	run(engine, figure, 4)
	TestKit.equal(bodies(figure), 1, "what there is of it")
	run(engine, figure, 10)
	TestKit.equal(bodies(figure), 1, "one, however often it was asked for")
	figure.destroy()
end

suite["a figure wears the sash of the level it is given, and another one when that changes"] = function()
	local engine = booted()
	local dresser = engine.client("Cosmetics/Dresser")
	local holder = Instance.new("Frame")
	local figure = engine.client("Cosmetics/Mannequin").build(holder, "RimeWarden", nil)
	local look = looksOf("RimeWarden")[1]
	local worn: number? = nil
	local real = dresser.dress
	dresser.dress = function(...)
		local made = real(...)
		worn = if made then made.parts else nil
		return made
	end
	for _, level in { 1, 300, 1000, 1 } do
		figure.wear(look, { level = level })
		run(engine, figure, 0.2)
		TestKit.equal(worn, dresser.count(look, true, { level = level }), "at level " .. level)
	end
	dresser.dress = real
	figure.destroy()
end

suite["flicking through every look and class: the last one stands there, once, and nothing of the others"] = function()
	local engine = booted()
	local dresser = engine.client("Cosmetics/Dresser")
	local holder = Instance.new("Frame")
	local figure = engine.client("Cosmetics/Mannequin").build(holder, "InfernoBrawler", nil)
	local built = 0
	local real = dresser.dress
	dresser.dress = function(...)
		built += 1
		return real(...)
	end
	local last, class = "", ""
	for _ = 1, 3 do
		for _, id in { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" } do
			class = id
			figure.stance(id)
			for _, look in looksOf(id) do
				last = look
				figure.wear(look)
			end
		end
	end
	TestKit.equal(built, 0, "nothing is built for what is gone within the frame")
	run(engine, figure, 0.1)
	TestKit.equal(built, 1, "and one for the last wish")
	local whole, inClass, inLook = figure.showing()
	TestKit.truthy(whole and inClass == class and inLook == last, "the last wish: " .. inLook)
	TestKit.equal(bodies(figure), 1)
	TestKit.equal(dresses(figure), 1)
	-- one wish a frame, as a wheel over the list would make them
	for _, look in looksOf(class) do
		figure.wear(look)
		run(engine, figure, 1 / 30)
		TestKit.equal(dresses(figure), 1, look)
	end
	dresser.dress = real
	local spare = dresser.spareParts()
	figure.destroy()
	TestKit.truthy(dresser.spareParts() > spare, "its pieces can be worn again")
	TestKit.equal(#holder:GetChildren(), 0, "and the window is empty")
	figure.step(1 / 30) -- a frame that was already on its way
	TestKit.equal(#holder:GetChildren(), 0)
end

suite["a look that cannot be put on gives way to the plain one, and that to the bare body"] = function()
	local engine = booted()
	local dresser = engine.client("Cosmetics/Dresser")
	local real = dresser.dress
	local holder = Instance.new("Frame")
	local bad = looksOf("RimeWarden")[5]
	local all = false
	dresser.dress = function(body: any, id: string, still: boolean?)
		assert(not all and id ~= bad, "a piece did not load")
		return real(body, id, still)
	end
	local figure = engine.client("Cosmetics/Mannequin").build(holder, "RimeWarden", bad)
	run(engine, figure, 0.2)
	TestKit.equal(dresses(figure), 1, "the class's own plain look")
	all = true
	figure.wear(looksOf("RimeWarden")[6])
	run(engine, figure, 0.2)
	TestKit.equal(dresses(figure), 0)
	TestKit.equal(bodies(figure), 1, "a bare body, not an empty window")
	dresser.dress = real
	figure.wear(looksOf("RimeWarden")[7])
	run(engine, figure, 0.2)
	TestKit.equal(dresses(figure), 1, "the next one is fine again")
	figure.destroy()
end

suite["it lives from the first moment, its armour moves with it, and under reduced motion it holds still"] = function()
	local engine, _, template = booted()
	for name, ends in LIMB_OF do
		local joint = template:FindFirstChild(name, true)
		joint.Part0, joint.Part1 =
			template:FindFirstChild(ends[1]), template:FindFirstChild(ends[2])
		joint.C0, joint.C1 = CFrame.new(0, 0.5, 0), CFrame.new(0, -0.5, 0)
	end
	local holder = Instance.new("Frame")
	local figure = engine.client("Cosmetics/Mannequin").build(holder, "InfernoBrawler", armoured())
	local chest = figure.frame:FindFirstChild("UpperTorso", true)
	local piece: any
	for _, item in figure.frame:GetDescendants() do
		if item.Name == "Worn" and item:GetAttribute("Limb") == "UpperTorso" then
			piece = item
		end
	end
	TestKit.truthy(piece, "it wears something on the chest")
	local at, gap = chest.CFrame, (piece.CFrame.Position - chest.CFrame.Position).Magnitude
	run(engine, figure, 0.4)
	TestKit.truthy(chest.CFrame ~= at, "it breathes at once")
	TestKit.truthy(
		math.abs((piece.CFrame.Position - chest.CFrame.Position).Magnitude - gap) < 1e-3,
		"and takes its armour along"
	)
	figure.pose("FallMeteor")
	run(engine, figure, 0.1)
	at = chest.CFrame
	run(engine, figure, 0.2)
	TestKit.truthy(chest.CFrame ~= at, "a fall is shown falling")
	figure.pose(nil)
	engine.client("Settings/Clarity").reducedMotion = true
	run(engine, figure, 0.1)
	at = chest.CFrame
	run(engine, figure, 0.5)
	TestKit.equal(chest.CFrame, at, "still, for those who asked for that")
	engine.client("Settings/Clarity").reducedMotion = false
	figure.destroy()
end

return suite
