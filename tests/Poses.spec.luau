--!strict
--[[
	Nobody is ever left in a pose: whatever a fighter did, and however it ended, a body that stands still goes back into its
	class's own stance by itself. Through the real keys, server and animators, with no movement asked for at any time.
]]
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local CFrame = Engine.roblox.CFrame
local Vector3 = Engine.roblox.Vector3
local FIELD = Vector3.new(200, 3, 100)
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }

local function ready(studio: boolean?): (any, any, any)
	local g = Play.boot({ raw = true, studio = studio == true })
	Play.start(g)
	Play.go(g.engine, g.player, FIELD)
	g.engine.advance(1)
	return g.engine, g.player, g.engine.client("Animation/ProceduralAnimator")
end

local function atRest(engine: any, player: any, animator: any, after: string)
	TestKit.equal(player.Character:GetAttribute("CombatState"), "Idle", after .. ": the server")
	TestKit.falsy(animator.isPlaying(""), after .. ": still in its pose")
	TestKit.equal(engine.client("Animation/ActionAnimator").getActiveAction(), nil, after)
	TestKit.equal(player.humanoid.MoveDirection, Vector3.zero, after .. ": it never walked")
	TestKit.equal(player.root.AssemblyLinearVelocity, Vector3.zero, after .. ": nor was pushed")
end

suite["strike, dash, ability, guard, charge and stun: each ends in the stance, with no key pressed for it"] = function()
	local engine, player, animator = ready()
	for _, class in FOUR do
		player:SetAttribute("ClassId", class)
		engine.advance(0.5)
		for _, key in { "", "Q", "One", "Two", "Three", "E" } do
			Play.tap(engine, key, if key == "" then "MouseButton1" else nil)
			engine.advance(4)
			atRest(engine, player, animator, class .. " after " .. key)
		end
		for _, key in { "F", "R" } do
			local held = Play.press(engine, key)
			engine.advance(2)
			TestKit.truthy(animator.isPlaying(""), class .. " holds " .. key)
			Play.release(engine, held)
			engine.advance(0.5)
			atRest(engine, player, animator, class .. " lets go of " .. key)
		end
		local held = Play.press(engine, "F")
		engine.advance(0.5)
		engine.server("Combat").stun(player, 0.6)
		engine.advance(0.1)
		Play.release(engine, held)
		engine.advance(1.5)
		atRest(engine, player, animator, class .. " after a stun")
	end
end

suite["a guard or a charge comes down though the class changed while it was up"] = function()
	local engine, player, animator = ready()
	for _, key in { "F", "R" } do
		for i, class in FOUR do
			player:SetAttribute("ClassId", class)
			engine.advance(0.5)
			local held = Play.press(engine, key)
			engine.advance(0.5)
			TestKit.truthy(animator.isPlaying(""), class .. " holds " .. key)
			player:SetAttribute("ClassId", FOUR[i % 4 + 1])
			engine.advance(0.1)
			Play.release(engine, held)
			engine.advance(0.1) -- at once, and not only when the animator itself notices
			TestKit.falsy(animator.isPlaying(""), class .. " " .. key .. ": down")
		end
	end
end

suite["a charge that ends in something without a pose of its own ends its pose too, at once"] = function()
	local engine, player, animator = ready(true)
	engine.server("Combat").debugRefill(player)
	Play.tap(engine, "One") -- so that there is something to gather, with the meter full
	engine.advance(1.5)
	local held = Play.press(engine, "R")
	engine.advance(0.3)
	TestKit.truthy(animator.isPlaying("EnergyCharge"), "gathering")
	-- the key is heard; the Awakening's own pose begins only with the server's word, after its cast
	Play.tap(engine, "G")
	TestKit.falsy(animator.isPlaying("EnergyCharge"), "it does not go on gathering meanwhile")
	Play.release(engine, held)
end

suite["an Awakening, a knockout and a new body: the stance again, and joints that move"] = function()
	local engine, player, animator = ready(true)
	player:SetAttribute("ClassId", "RimeWarden")
	engine.server("Combat").debugRefill(player)
	engine.advance(0.2)
	Play.tap(engine, "G")
	engine.advance(1) -- the cast, and then the cutscene
	TestKit.truthy(animator.isPlaying(""), "it awakens")
	engine.advance(10) -- the whole of it
	TestKit.falsy(animator.isPlaying(""), "and stands again")
	engine.server("Combat").damage(player, 1000)
	engine.advance(0.5)
	TestKit.falsy(animator.play("MeleeHit1"), "a fallen body takes no pose")
	for _ = 1, 60 do
		engine.advance(0.25)
		if player.Character:GetAttribute("CombatState") == "Idle" then
			break
		end
	end
	Play.land(engine, player)
	engine.advance(3)
	atRest(engine, player, animator, "a new life")
	player:SetAttribute("ClassId", "InfernoBrawler") -- the Warden stands too still to tell
	engine.advance(0.5)
	local waist = player.Character:FindFirstChild("Waist", true)
	local before = waist.Transform
	engine.advance(0.7)
	TestKit.truthy(waist.Transform ~= before, "it breathes")
end

suite["a pose that loops lets go by itself when nothing holds it, and never while something does"] = function()
	local engine, player, animator = ready()
	for _, pose in { "Block", "EnergyCharge", "SkyDive", "FallMeteor" } do
		TestKit.truthy(animator.play(pose), pose)
		engine.advance(0.4)
		TestKit.truthy(animator.isPlaying(""), pose .. ": the server may still be answering")
		engine.advance(0.6)
		TestKit.falsy(animator.isPlaying(""), pose .. ": nobody holds it")
	end
	-- the server's word alone holds it: no key is down here that would raise it again
	for pose, state in { Block = "Blocking", EnergyCharge = "Charging" } do
		player.Character:SetAttribute("CombatState", state)
		animator.play(pose)
		for _ = 1, 30 do
			engine.advance(0.1)
			TestKit.truthy(animator.isPlaying(""), pose .. " is held by the server")
		end
		player.Character:SetAttribute("CombatState", "Idle")
		animator.stopClip(pose)
	end
	local held = Play.press(engine, "F")
	engine.advance(12)
	TestKit.truthy(animator.isPlaying(""), "a guard that is held stays up")
	-- something drawn over it gives the guard back, for as long as the key is down
	animator.play("Land")
	engine.advance(1.5)
	TestKit.truthy(
		animator.isPlaying("Block") or animator.isPlaying("InfernoBrawler.Block"),
		"the guard again"
	)
	Play.release(engine, held)
end

suite["a stun longer than its blow keeps the body reeling, and is over the moment the stun is"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine, me = g.engine, g.player
	local animator = engine.client("Animation/ProceduralAnimator")
	engine.advance(2)
	TestKit.truthy(engine.server("Combat").stun(me, 1.1))
	engine.advance(0.3)
	TestKit.truthy(animator.isPlaying("Stagger"), "reeling")
	engine.advance(0.7)
	TestKit.truthy(animator.isPlaying("Stagger"), "to the end")
	engine.advance(0.2)
	TestKit.falsy(animator.isPlaying("Stagger"), "and no longer")
end

suite["held still in mid-air it stands; falling, it falls"] = function()
	local engine, player = ready()
	local shoulder = player.Character:FindFirstChild("LeftShoulder", true)
	local standing = shoulder.Transform
	local states = Engine.roblox.Enum.HumanoidStateType
	local changed = Engine.signalOf(player.humanoid, "StateChanged")
	local function apart(): number
		return (shoulder.Transform.UpVector - standing.UpVector).Magnitude
	end
	player.root.AssemblyLinearVelocity = Vector3.new(0, -40, 0)
	changed:Fire(states.Running, states.Freefall)
	engine.advance(1.5)
	local falling = apart()
	player.root.AssemblyLinearVelocity = Vector3.zero -- anchored by the server, say: no landing is ever told
	engine.advance(1.5)
	TestKit.truthy(falling > 0.3, "arms out while it falls: " .. falling)
	TestKit.truthy(apart() < falling * 0.5, "and down when it hangs still: " .. apart())
end

suite["a body that arrives in pieces is animated all the same: late Humanoid, late Animate script"] = function()
	local engine, player, animator = ready()
	local body = player.Character
	local humanoid = player.humanoid
	humanoid.Parent = nil
	animator.bindCharacter(body)
	humanoid.Parent = body
	Engine.signalOf(body, "DescendantAdded"):Fire(humanoid)
	local states = Engine.roblox.Enum.HumanoidStateType
	Engine.signalOf(humanoid, "StateChanged"):Fire(states.Freefall, states.Landed)
	TestKit.truthy(animator.isPlaying("Land"), "it hears the landing")
	local script = Engine.roblox.Instance.new("LocalScript")
	script.Name = "Animate"
	script.Enabled = true
	script.Parent = body
	Engine.signalOf(body, "DescendantAdded"):Fire(script)
	engine.advance(0.1)
	TestKit.equal(script.Enabled, false, "Roblox's own script does not write over the pose")
	animator.unbind()
	TestKit.equal(script.Enabled, true, "and is given back")
end

suite["a posed dummy is given back as it was, and one pose takes over from another without a jump"] = function()
	local engine = ready()
	local poser = engine.client("Animation/RemotePoser")
	local body = engine.body(Vector3.new(180, 3, 100))
	body.Parent = engine.workspace
	local shoulder = body:FindFirstChild("RightShoulder", true)
	local rest = CFrame.Angles(0.2, 0, 0)
	shoulder.Transform = rest
	local last, most = rest, 0
	local function frames(count: number)
		for _ = 1, count do
			engine.advance(1 / 60)
			most =
				math.max(most, (shoulder.Transform.LookVector - (last :: any).LookVector).Magnitude)
			last = shoulder.Transform
		end
	end
	poser.play(body, "Block", 5)
	frames(60)
	TestKit.truthy((shoulder.Transform.LookVector - rest.LookVector).Magnitude > 0.3, "it guards")
	most = 0
	poser.play(body, "BlockHit", 0.4)
	frames(5)
	TestKit.truthy(most < 0.4, "no jump between two poses: " .. most)
	frames(90)
	TestKit.falsy(poser.isPlaying(body), "over")
	TestKit.truthy((shoulder.Transform.Position - rest.Position).Magnitude < 1e-3, "back")
	TestKit.truthy((shoulder.Transform.LookVector - rest.LookVector).Magnitude < 1e-3, "as it was")
	-- and when every pose is let go of at once, in the middle of one
	poser.play(body, "Block", 5)
	frames(30)
	poser.clearAll()
	TestKit.truthy((shoulder.Transform.LookVector - rest.LookVector).Magnitude < 1e-3, "at once")
end

return suite
