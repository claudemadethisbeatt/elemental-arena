--!strict
-- The valley's real server and client modules, driven by fighters who break, discover, claim, fly, fall and travel.
local Engine = require("./support/Engine")
local SmallWorld = require("./support/SmallWorld")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local CFrame = Engine.roblox.CFrame
local FAR = SmallWorld.FAR

local function middle(model: any): any
	return (model:GetBoundingBox()).Position
end

suite["a prop cracks, shatters, stops blocking, and returns only when nobody stands in it"] = function()
	local engine = SmallWorld.engine()
	local player = engine.join("A", FAR)
	SmallWorld.startServer(engine)
	local props = engine.server("World/PropService")
	local prop = SmallWorld.tagged(engine, "ReactiveProp")[1]
	local solid
	for _, part in prop:GetDescendants() do
		if part:IsA("BasePart") and part.CanCollide then
			solid = part
			break
		end
	end
	local health = prop:GetAttribute("MaxHealth")
	local function hit(amount: number)
		props.impact(middle(prop), 2, amount, 0, 0, engine.now())
	end
	hit(health * 0.5)
	TestKit.equal(prop:GetAttribute("Stage"), 1, "half its health gone")
	TestKit.truthy(solid.CanCollide, "a cracked prop still blocks")
	hit(health)
	TestKit.equal(prop:GetAttribute("Stage"), 2, "all its health gone")
	TestKit.falsy(solid.CanCollide, "a shattered prop does not block")
	TestKit.equal(solid.Transparency, 1, "a shattered prop is not drawn")
	player.place(middle(prop))
	engine.advance(30)
	TestKit.equal(prop:GetAttribute("Stage"), 2, "it waits for the fighter to leave")
	player.place(FAR)
	engine.advance(1)
	TestKit.equal(prop:GetAttribute("Stage"), 0, "it reforms")
	TestKit.truthy(solid.CanCollide and solid.Transparency < 1, "whole and solid again")
	hit(0 / 0)
	TestKit.equal(prop:GetAttribute("Stage"), 0, "a NaN breaks nothing")
end

suite["a seal opens with exactly its own switches, whoever works them and however often"] = function()
	local engine = SmallWorld.engine()
	local player = engine.join("A", FAR)
	SmallWorld.startServer(engine)
	local gate = SmallWorld.tagged(engine, "ValleyGate")[1]
	local words = gate:FindFirstChild("Words", true)
	local lit = 0
	for _, switch in SmallWorld.tagged(engine, "ValleySwitch") do
		TestKit.falsy(gate:GetAttribute("Open"), "still sealed")
		TestKit.truthy(string.find(words.Text, lit .. " / 2"), "the seal counts: " .. words.Text)
		lit += 1
		if switch:GetAttribute("SwitchKind") == "Pad" then
			player.place(switch:FindFirstChild("PadFace").CFrame.Position + Vector3.new(0, 3, 0))
			engine.advance(0.3)
		else
			local prompt = switch:FindFirstChildWhichIsA("ProximityPrompt", true)
			Engine.signalOf(prompt, "Triggered"):Fire(player)
			Engine.signalOf(prompt, "Triggered"):Fire(player)
		end
	end
	TestKit.equal(gate:GetAttribute("Lit"), 2, "each switch counts once")
	TestKit.equal(gate:GetAttribute("Open"), true, "it opens")
	for _, part in gate:GetDescendants() do
		if part:IsA("BasePart") then
			TestKit.falsy(part.CanCollide, "an open seal does not block")
		end
	end
	engine.advance(5)
end

suite["shrines and chests: once per player, saved, server-side, and never through a wall of distance"] = function()
	local engine = SmallWorld.engine()
	local first, second = engine.join("A", FAR), engine.join("B", FAR)
	SmallWorld.startServer(engine)
	engine.advance(1)
	engine.take("ProfileChanged")
	local profiles = engine.server("ProfileService")
	local shrines = engine.shared("Config/Shrines")
	local treasures = engine.shared("Config/Treasures")
	local shrine = engine.workspace.Valley:FindFirstChild("Beacon_Confluence")
	for _ = 1, 2 do
		first.place(middle(shrine) + Vector3.new(3, 0, 0))
		engine.advance(0.3)
		first.place(FAR)
		engine.advance(0.3)
	end
	local sent = engine.take("ProfileChanged", first)
	TestKit.equal(#sent, 1, "one discovery, one message")
	TestKit.equal(sent[1].event.kind, "shrine", "which says what it was")
	TestKit.equal(sent[1].xp, shrines.XP, "and what it gave")
	TestKit.falsy(profiles.hasShrine(second, "Confluence"), "the other player found nothing")

	local chest = SmallWorld.tagged(engine, "ValleyTreasure")[1]
	first.place(middle(chest) + Vector3.new(treasures.RADIUS + 3, 0, 0))
	engine.advance(0.3)
	TestKit.falsy(profiles.hasTreasure(first, "HubTerrace"), "too far away")
	for _ = 1, 3 do
		first.place(middle(chest) + Vector3.new(2, 1, 0))
		engine.advance(0.3)
		first.place(FAR)
		engine.advance(0.1)
	end
	sent = engine.take("ProfileChanged", first)
	TestKit.equal(#sent, 1, "one claim, one message")
	TestKit.equal(sent[1].xp, shrines.XP + treasures.BY_ID.HubTerrace.xp, "the XP, once")
	TestKit.falsy(profiles.hasTreasure(second, "HubTerrace"), "still there for the other")
end

suite["a diver flying past collects nothing"] = function()
	local engine = SmallWorld.engine()
	local player = engine.join("A", FAR)
	SmallWorld.startServer(engine)
	player.Character:SetAttribute("SpawnDropState", "Diving")
	player.place(middle(SmallWorld.tagged(engine, "ValleyTreasure")[1]))
	engine.advance(0.5)
	TestKit.falsy(engine.server("ProfileService").hasTreasure(player, "HubTerrace"), "not yet")
end

suite["wind and launch constraints live only as long as their ride"] = function()
	local engine = SmallWorld.engine()
	local player = engine.join("A", FAR)
	SmallWorld.startServer(engine)
	local before = #player.root:GetChildren()
	player.place(SmallWorld.tagged(engine, "ValleyUpdraft")[1].CFrame.Position)
	engine.advance(0.2)
	TestKit.truthy(player.root:FindFirstChild("ValleyUpdraft"), "the wind carries")
	player.Character:SetAttribute("SpawnDropState", "Diving")
	engine.advance(0.2)
	TestKit.falsy(player.root:FindFirstChild("ValleyUpdraft"), "a diving fighter is left alone")
	player.Character:SetAttribute("SpawnDropState", nil)
	local pad = SmallWorld.tagged(engine, "ValleyLaunchPad")[1]
	player.place(pad.CFrame.Position + Vector3.new(0, 3, 0))
	engine.advance(0.1)
	TestKit.truthy(player.root:FindFirstChild("ValleyLaunch"), "the pad throws")
	player.place(FAR)
	engine.advance(6)
	TestKit.equal(#player.root:GetChildren(), before, "nothing is left on the fighter")
end

suite["out of the world, below or over the side, means back to the nearest shrine that is no secret"] = function()
	local engine = SmallWorld.engine()
	local player = engine.join("A", FAR)
	SmallWorld.startServer(engine)
	player.place(Vector3.new(-90, -160, -60), Vector3.new(0, -200, 0))
	engine.advance(0.7) -- the wipe first, then the move
	TestKit.truthy(
		(player.root.Position - Vector3.new(-60, 3, -47)).Magnitude < 4,
		"beside the nearest shrine: " .. tostring(player.root.Position)
	)
	TestKit.equal(player.root.AssemblyLinearVelocity.Magnitude, 0, "and not still falling")
	TestKit.truthy(player.Character:GetAttribute("TeleportedAt"), "marked as the server's own move")
	engine.advance(2)
	player.place(Vector3.new(1000, 40, 0))
	engine.advance(0.7)
	TestKit.truthy(player.root.Position.X < 60, "over the side, past a hidden shrine")
end

suite["fast travel: only to a found shrine, never out of a fight, and not twice in a row"] = function()
	local engine = SmallWorld.engine()
	local player = engine.join("A", FAR)
	SmallWorld.startServer(engine)
	engine.advance(1)
	local function ask(shrine: string): boolean
		player.place(FAR)
		engine.request(player, "FastTravelRequest", { shrine = shrine })
		engine.advance(1.2)
		return (player.root.Position - FAR).Magnitude > 5
	end
	TestKit.falsy(ask("Moon"), "not found yet")
	engine.server("ProfileService").debugDiscoverAll(player)
	local character = player.Character
	for name, value in
		{
			InCombatUntil = engine.workspace:GetServerTimeNow() + 60,
			CombatAwakeningUntil = engine.workspace:GetServerTimeNow() + 60,
			CombatState = "Attacking",
			SpawnDropState = "Diving",
		} :: { [string]: any }
	do
		character:SetAttribute(name, value)
		TestKit.falsy(ask("Moon"), "refused by " .. name)
		character:SetAttribute(name, nil)
	end
	TestKit.falsy(ask("NoSuchShrine"), "an unknown name")
	-- a blow during the fade keeps the traveller here
	player.place(FAR)
	engine.request(player, "FastTravelRequest", { shrine = "Moon" })
	engine.advance(0.1)
	character:SetAttribute("InCombatUntil", engine.workspace:GetServerTimeNow() + 1)
	engine.advance(1)
	TestKit.truthy((player.root.Position - FAR).Magnitude < 1, "hit while fading")
	engine.advance(5)
	TestKit.truthy(ask("Moon"), "free, found and rested")
	TestKit.truthy(
		(player.root.Position - Vector3.new(-60, 3, -47)).Magnitude < 4,
		"in front of it"
	)
	TestKit.falsy(ask("Confluence"), "on cooldown")
	engine.advance(5)
	TestKit.truthy(ask("Confluence"), "and off it again")
end

suite["the leap: in the air, once until landing, and never while a combat state forbids it"] = function()
	local engine = SmallWorld.engine()
	local player = engine.join("A", Vector3.new(0, 30, 8))
	SmallWorld.startServer(engine)
	local service = engine.server("AirJumpService")
	local ask = { action = "AirJump", seq = 1, dx = 0, dz = -1 }
	player.place(Vector3.new(0, 30, 8), Vector3.new(20, -40, 0))
	TestKit.truthy(service.request(player, ask), "in the air")
	local force = player.root:FindFirstChild("AirJump")
	TestKit.truthy(force and force.VectorVelocity.Y > 50, "pushed up")
	TestKit.truthy(math.abs(force.VectorVelocity.X) < 0.01, "and turned to the held way")
	TestKit.equal(player.Character:GetAttribute("AirJumpSeq"), 1, "everyone is told")
	engine.advance(0.2)
	TestKit.falsy(player.root:FindFirstChild("AirJump"), "the push is short")
	TestKit.falsy(service.request(player, ask), "once until landing")
	player.place(FAR)
	engine.advance(0.3)
	TestKit.falsy(service.request(player, ask), "not from the ground")
	for _, state in { "Stunned", "Casting", "Dashing", "Blocking", "Dead" } do
		player.place(Vector3.new(0, 30, 8))
		player.Character:SetAttribute("CombatState", state)
		TestKit.falsy(service.request(player, ask), "refused while " .. state)
	end
	player.Character:SetAttribute("CombatState", "Idle")
	player.humanoid.JumpHeight = 0
	TestKit.falsy(service.request(player, ask), "refused while held still")
	player.humanoid.JumpHeight = 7.2
	TestKit.truthy(service.request(player, ask), "and given back after the landing")
end

suite["a world that cannot be built still lets fighters in"] = function()
	local engine = SmallWorld.engine()
	local arena = Engine.roblox.Instance.new("Part")
	arena.Name = "OldArena"
	arena.Parent = engine.workspace
	engine.replace("src/server/World/Builder/Main", {
		build = function()
			error("planted")
		end,
	})
	engine.server("ProfileService").start()
	local world = engine.server("World")
	world.start()
	world.whenReady()
	TestKit.equal(engine.workspace:GetAttribute("WorldReady"), false, "it says so")
	TestKit.equal(arena.Parent, engine.workspace, "what stood there is put back")
end

suite["a baked world is adopted, and one from another version is replaced"] = function()
	local engine = SmallWorld.engine()
	local old = Engine.roblox.Instance.new("Folder")
	old.Name = "Valley"
	old:SetAttribute("Version", -1)
	old.Parent = engine.workspace
	SmallWorld.startServer(engine)
	local built = engine.workspace:FindFirstChild("Valley")
	TestKit.truthy(built ~= old, "an old bake is rebuilt")

	local again = SmallWorld.engine()
	local baked = Engine.roblox.Instance.new("Folder")
	baked.Name = "Valley"
	baked:SetAttribute("Version", again.shared("World/WorldConfig").VERSION)
	baked.Parent = again.workspace
	SmallWorld.startServer(again)
	TestKit.equal(again.workspace:FindFirstChild("Valley"), baked, "a current one is kept")
end

suite["a place that carries its land lays it once; one whose land is damaged builds the world anew"] = function()
	for _, whole in { true, false } do
		local engine = SmallWorld.engine()
		local config = engine.shared("World/WorldConfig")
		local laid, built = 0, 0
		engine.replace("src/server/World/Builder/Main", {
			lay = function(_, _, packed)
				TestKit.equal(packed.Name, config.LAND_NAME, "the pack")
				laid += 1
				return whole
			end,
			build = function()
				built += 1
				local made = Engine.roblox.Instance.new("Folder")
				made.Name = config.WORLD_NAME
				return made, { parts = 0, trim = 0, props = 0, voxels = 0, seconds = 0 }
			end,
		})
		local baked = Engine.roblox.Instance.new("Folder")
		baked.Name = config.WORLD_NAME
		baked:SetAttribute("Version", config.VERSION)
		baked:SetAttribute("Packed", true)
		baked.Parent = engine.workspace
		local land = Engine.roblox.Instance.new("Folder")
		land.Name = config.LAND_NAME
		land.Parent = engine.game:GetService("ServerStorage")
		local world = SmallWorld.startServer(engine)
		TestKit.equal(laid, 1, "the land is read once")
		TestKit.equal(built, if whole then 0 else 1, "built only when it has to be")
		TestKit.equal(world == baked, whole, "the baked parts are used as they are")
		TestKit.equal(
			engine.game:GetService("ServerStorage"):FindFirstChild(config.LAND_NAME),
			nil,
			"nothing keeps the pack in memory"
		)
		TestKit.equal(engine.workspace:GetAttribute("WorldReady"), true, "and it is ready")
	end
end

suite["the client's half waits until the whole valley has been downloaded"] = function()
	local engine = SmallWorld.engine()
	engine.join("A", FAR)
	engine.arrived = false
	local world = SmallWorld.startServer(engine)
	TestKit.equal(engine.workspace:GetAttribute("WorldReady"), true, "the server is done")
	SmallWorld.startClient(engine)
	engine.advance(1)
	TestKit.falsy(world:FindFirstChild("ClientEffects"), "but not everything is here yet")
	engine.arrive()
	engine.advance(0.1)
	TestKit.truthy(world:FindFirstChild("ClientEffects"), "now it is")
end

suite["small trim far away is taken out a little at a time, and put back when somebody comes"] = function()
	local engine = SmallWorld.engine()
	engine.join("A", FAR)
	local culling = engine.client("World/AmbientCulling")
	local tag = engine.shared("World/WorldConfig").TAGS.detail
	local holder = Engine.roblox.Instance.new("Folder")
	holder.Parent = engine.workspace
	local cells = {}
	for i = 1, 40 do
		local cell = Engine.roblox.Instance.new("Folder")
		cell:SetAttribute("Centre", Vector3.new(3000, 0, i))
		cell:SetAttribute("Reach", 68)
		cell.Parent = holder
		cell:AddTag(tag)
		cells[i] = cell
	end
	local function shown(): number
		return #holder:GetChildren()
	end
	culling.start()
	local before = shown()
	for _ = 1, 60 do
		culling.step(1 / 60)
		TestKit.truthy(before - shown() <= 2, "never more than two in a frame")
		before = shown()
	end
	TestKit.equal(shown(), 0, "all of it is out of the way")
	engine.workspace.CurrentCamera.CFrame = CFrame.new(3000, 5, 20)
	for _ = 1, 60 do
		culling.step(1 / 60)
	end
	TestKit.equal(shown(), 40, "and back")
	TestKit.equal(cells[1].Parent, holder, "where it was")
end

suite["minutes of fighting on the client: no script error, and every pool stays inside its cap"] = function()
	local engine = SmallWorld.engine()
	local one, two = engine.join("A", FAR), engine.join("B", Vector3.new(20, 3, 10))
	local world = SmallWorld.startServer(engine)
	SmallWorld.startClient(engine)
	engine.advance(0.5)
	local lighting = engine.game:GetService("Lighting")
	local effects = world:FindFirstChild("ClientEffects")
	TestKit.truthy(effects, "the client half is running")
	local places = { FAR, Vector3.new(-30, 3, 4), Vector3.new(-30, 3, 24), Vector3.new(12, 3, 8) }
	local states = { "Attacking", "Dashing", "Casting", "Dodging", "Idle", "Stunned", "Blocking" }
	local seq = 0
	local most = 0
	local function round(turns: number)
		for turn = 1, turns do
			local at = places[turn % #places + 1]
			for i, player in { one, two } do
				player.place(at + Vector3.new(i * 5, 0, 0), Vector3.new(24, 0, 10))
				player.Character:SetAttribute("CombatState", states[(turn + i) % #states + 1])
			end
			engine.workspace.CurrentCamera.CFrame = CFrame.new(at + Vector3.new(0, 10, 24))
			engine.advance(0.3)
			-- a slam: high, fast, then ground
			one.place(at + Vector3.new(0, 30, 0), Vector3.new(0, -100, 0))
			engine.advance(0.1)
			one.place(at, Vector3.zero)
			engine.advance(0.2)
			two.Character:SetAttribute(
				"AirJumpSeq",
				((two.Character:GetAttribute("AirJumpSeq") :: any) or 0) + 1
			)
			if turn % 4 == 0 then
				seq += 1
				two.Character:SetAttribute("UltCastSeq", seq)
				two.Character:SetAttribute(
					"CombatAwakeningUntil",
					engine.workspace:GetServerTimeNow() + 3
				)
			end
			engine.advance(0.2)
			most = math.max(most, #effects:GetDescendants())
		end
	end
	round(20)
	TestKit.truthy(lighting:FindFirstChild("ValleyResonance"), "an Awakening colours the world")
	engine.advance(12)
	TestKit.falsy(lighting:FindFirstChild("ValleyResonance"), "and leaves no colour behind")
	local warm, connections = most, Engine.connectionCount()
	most = 0
	round(20)
	TestKit.truthy(
		most <= warm * 1.15 + 30,
		string.format("effects stop growing: %d, then %d", warm, most)
	)
	TestKit.truthy(Engine.connectionCount() <= connections + 40, "and so do connections")
	local amounts: { [string]: number } = {}
	for _, item in effects:GetDescendants() do
		amounts[item.Name] = (amounts[item.Name] or 0) + 1
	end
	local preset = engine.shared("World/QualityPresets").get("High")
	for name, cap in { Chunk = preset.maxDebris, ScarPatch = preset.maxScars * 6, RingArc = 180 } do
		local amount = amounts[name] or 0
		TestKit.truthy(
			amount > 0 and amount <= cap,
			string.format("%s: %d, cap %d", name, amount, cap)
		)
	end
	local broken = 0
	for _, prop in SmallWorld.tagged(engine, "ReactiveProp") do
		if (prop:GetAttribute("HitSeq") or 0) > 0 then
			broken += 1
		end
	end
	TestKit.truthy(broken >= 2, "fighting damages the scenery")
end

suite["biome light: written while it changes, and left alone while a domain holds the sky"] = function()
	local engine = SmallWorld.engine()
	engine.join("A", FAR)
	SmallWorld.startServer(engine)
	SmallWorld.startClient(engine)
	engine.advance(1)
	local lighting = engine.game:GetService("Lighting")
	local biomes = engine.shared("World/Biomes")
	local camera = engine.workspace.CurrentCamera
	local function reads(name: string, message: string)
		local wanted = biomes.LIST[name].mood.brightness
		TestKit.truthy(math.abs(lighting.Brightness - wanted) < 1e-4, message)
	end
	reads("Shrine", "the shrine's light")
	camera.CFrame = CFrame.new(330, 30, -330)
	engine.advance(1)
	local between = lighting.Brightness
	TestKit.truthy(
		between < biomes.LIST.Shrine.mood.brightness and between > biomes.LIST.Frost.mood.brightness,
		"on its way: " .. between
	)
	engine.advance(2)
	reads("Frost", "arrived in the snow")
	local domain = Engine.roblox.Instance.new("ColorCorrectionEffect")
	domain.Name = "ElementalDomainColorCorrection"
	domain.Parent = lighting
	lighting.Brightness = 9
	camera.CFrame = CFrame.new(-330, 30, 330)
	engine.advance(3)
	TestKit.equal(lighting.Brightness, 9, "Lighting belongs to the domain while it runs")
	domain:Destroy()
	engine.advance(0.5)
	reads("Dunes", "and comes back after")
end

suite["a chest already claimed is open from the start; a fresh one swings open; a return closes it"] = function()
	local engine = SmallWorld.engine()
	engine.join("A", FAR)
	SmallWorld.startServer(engine)
	local client = engine.client("World")
	client.setProfile({}, nil)
	SmallWorld.startClient(engine)
	local chest = SmallWorld.tagged(engine, "ValleyTreasure")[1]
	local lid, gold = chest:FindFirstChild("Lid"), chest:FindFirstChild("Gold")
	local closed = lid.CFrame.Position
	engine.advance(0.2)
	client.setProfile({ "HubTerrace" }, { kind = "treasure", id = "HubTerrace" })
	TestKit.truthy(gold.LocalTransparencyModifier ~= 1, "the gold shows while the lid swings")
	engine.advance(1)
	TestKit.truthy((lid.CFrame.Position - closed).Magnitude > 0.5, "the lid is up")
	TestKit.equal(gold.LocalTransparencyModifier, 1, "and the gold taken")
	client.setProfile({}, nil)
	TestKit.truthy((lid.CFrame.Position - closed).Magnitude < 1e-3, "closed again")
end

return suite
