--!strict
--[[
	The valley answering: a land that greets whoever walks in, things beside a resting fighter, lanterns one runs into,
	what running feet leave, an Awakening seen from the other side of the hills, and the faces of the training dummies.
	Each is light, bounded, gone when it should be, and changes nothing about a fight.
]]
local Engine = require("./support/Engine")
local MoodModel = require("../src/client/World/MoodModel")
local Play = require("./support/Play")
local SfxConfig = require("../src/client/Audio/SfxConfig")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local CFrame = Engine.roblox.CFrame
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }

local function started(): (any, any)
	local g = Play.watched()
	Play.start(g)
	return g.engine, g.player
end

local function watch(engine: any, at: any)
	engine.workspace.CurrentCamera.CFrame = CFrame.lookAt(at + Vector3.new(0, 8, 14), at)
	engine.workspace.CurrentCamera.CFrame = CFrame.lookAt(at + Vector3.new(0, 8, 14), at)
end

suite["a land greets once one has stayed a moment; walking up and down its border says nothing more"] = function()
	local engine = Engine.new()
	local stinger = engine.client("Audio/ZoneStinger")
	local shape = engine.shared("World/Biomes")
	for name in stinger.CUES do
		TestKit.truthy(shape.get(name).title ~= nil, name .. " is a land")
		TestKit.truthy(SfxConfig.SCORES[stinger.CUES[name]], name .. " has a sound")
	end
	local lengths = {}
	for _, cue in stinger.CUES do
		local ends = engine.client("Audio/AwakeningScore").length(SfxConfig.SCORES[cue]) / 1000
		TestKit.truthy(ends > 1.4 and ends < 2.6, cue .. " lasts " .. ends)
		TestKit.truthy(SfxConfig.SOUNDS[cue].volume <= 0.45, cue .. " is quiet")
		lengths[cue] = true
	end
	local kinds = 0
	for _ in lengths do
		kinds += 1
	end
	TestKit.truthy(kinds >= 6, kinds .. " different ones")

	local memory = stinger.new("Valley")
	local heard = {}
	local function stay(name: string, from: number, seconds: number)
		for i = 0, math.floor(seconds / 0.1) do
			local cue = stinger.look(memory, name, from + i * 0.1)
			if cue then
				table.insert(heard, cue)
			end
		end
	end
	stay("Valley", 0, 3)
	TestKit.equal(#heard, 0, "not where one already is")
	stay("Caldera", 3, 2)
	TestKit.equal(table.concat(heard, " "), "ZoneEmber")
	-- back and forth over the line, twice a second, for a minute
	for i = 0, 119 do
		stay(if i % 2 == 0 then "Valley" else "Caldera", 6 + i * 0.5, 0.4)
	end
	TestKit.equal(#heard, 1, "the border is quiet")
	stay("Caldera", 70, 3)
	TestKit.equal(#heard, 1, "nor so soon again")
	stay("Frost", 74, 2)
	TestKit.equal(heard[2], "ZoneFrost", "another land is another matter")
	stay("Mere", 76.5, 2)
	TestKit.equal(#heard, 2, "but not right on top of it")
	stay("Valley", 90, 1)
	stay("Caldera", 160, 2)
	TestKit.equal(heard[#heard], "ZoneEmber", "a good while later it greets again")
end

suite["the stinger is played when the camera comes into a land, and never in a duel"] = function()
	local engine, player = started()
	local camera = engine.workspace.CurrentCamera
	engine.advance(3)
	engine.played = {}
	camera.CFrame = CFrame.new(-300, 40, 0) -- the Caldera
	engine.advance(1.5)
	TestKit.truthy(table.find(engine.played, "ZoneEmber"), table.concat(engine.played, " "))
	player.Character:SetAttribute("InDuel", true)
	engine.played = {}
	camera.CFrame = CFrame.new(0, 40, -300)
	engine.advance(9)
	for _, name in engine.played do
		TestKit.falsy(string.sub(name, 1, 4) == "Zone", "a duel has the ears: " .. name)
	end
end

suite["a greeting ends with its land, and at the first blow; the next land has the slot to itself"] = function()
	local engine, player = started()
	local camera = engine.workspace.CurrentCamera
	local controller = engine.client("Audio/SfxController")
	local stinger = engine.client("Audio/ZoneStinger")
	engine.advance(3)
	camera.CFrame = CFrame.new(-300, 40, 0) -- the Caldera
	for _ = 1, 30 do
		if controller.holds("land") then
			break
		end
		engine.advance(0.05)
	end
	TestKit.truthy(controller.holds("land"), "it greets")
	camera.CFrame = CFrame.new(0, 40, -300)
	engine.advance(0.5)
	TestKit.falsy(controller.holds("land"), "and stops as one walks out")
	-- another one, cut by a blow
	engine.advance(8)
	camera.CFrame = CFrame.new(300, 40, 0)
	for _ = 1, 30 do
		if controller.holds("land") then
			break
		end
		engine.advance(0.05)
	end
	TestKit.truthy(controller.holds("land"), "the next land greets")
	player.Character:SetAttribute("InCombatUntil", engine.now() + 5)
	engine.advance(0.1)
	TestKit.falsy(controller.holds("land"), "a fight has the ears")
	stinger.stop()
end

suite["beside a lantern or a pond each class's own small thing happens, and stops with the first step"] = function()
	for _, class in FOUR do
		local engine, player = started()
		player:SetAttribute("ClassId", class)
		local props = engine.client("Vfx/IdleProps")
		local idle = engine.client("Vfx/IdleFx")
		local parts = engine.client("Vfx/FxParts")
		-- the lit stone lantern of the small world
		local by = Vector3.new(-30, 3, 28)
		watch(engine, by)
		Play.go(engine, player, by)
		local prop = props.near(by)
		TestKit.truthy(prop and not prop.water, "it finds the lantern")
		engine.advance(16)
		-- now and then it makes a gesture of its own there (World/Affinities), at no fixed moment, and settles again
		for _ = 1, 60 do
			if idle.answering() == 0 then
				engine.advance(0.1)
			end
		end
		TestKit.equal(idle.answering(), 1, class .. " has settled by it")
		local seen = 0
		for _ = 1, 40 do
			engine.advance(0.1)
			local folder = engine.workspace:FindFirstChild("ElementalFxParts")
			for _, part in folder:GetChildren() do
				if part.Transparency < 1 and (part.CFrame.Position - prop.at).Magnitude < 2.4 then
					seen += 1
				end
			end
		end
		TestKit.truthy(seen > 0, class .. ": something stirs at the lantern")
		local made, busy = parts.counts()
		TestKit.truthy(made <= parts.MOST and busy < 40, class .. " in the shared ring: " .. busy)
		-- the first step
		player.root.AssemblyLinearVelocity = Vector3.new(16, 0, 0)
		engine.advance(0.4)
		TestKit.equal(idle.answering(), 0, class .. ": over with the first step")
		player.root.AssemblyLinearVelocity = Vector3.zero
		engine.client("World/Graphics").setPreset("Low")
		engine.advance(16)
		TestKit.equal(idle.answering(), 0, class .. ": nothing of it on Low")
	end
	-- the moat round the shrine
	local engine = started()
	local props = engine.client("Vfx/IdleProps")
	local shape = engine.shared("World/WorldShape")
	local moat = shape.MOAT
	local bank = moat.outer + 1
	local pond = props.near(Vector3.new(bank, moat.level + 3, 0))
	TestKit.truthy(pond and pond.water, "a pond is something to settle beside")
	TestKit.equal(props.near(Vector3.new(0, 640, 250)), nil, "not the open sky")
end

suite["a lantern swings when somebody runs into it: clinks once, settles again, and only so many at a time"] = function()
	local engine, player = started()
	local sway = engine.client("World/FoliageSway")
	local lamp = nil
	for _, model in engine.workspace.Valley:GetDescendants() do
		if
			model:IsA("Model")
			and model:GetAttribute("Kind") == "Lantern"
			and model:GetAttribute("Amount") == 1
		then
			lamp = model
		end
	end
	TestKit.truthy(lamp, "one hangs there")
	local core = lamp:FindFirstChildWhichIsA("BasePart")
	local middle = Vector3.new(-45, 5, 20)
	watch(engine, middle)
	engine.advance(1)
	local solid = core.CanCollide
	local function lean(seconds: number): number
		local most = 0
		local rest = core.CFrame.Position
		for _ = 1, math.floor(seconds * 30) do
			engine.advance(1 / 30)
			most = math.max(most, (core.CFrame.Position - rest).Magnitude)
		end
		return most
	end
	local breeze = lean(3)
	engine.played = {}
	TestKit.equal(sway.boop(middle, Vector3.new(14, 0, 0)), 0, "a walk past does nothing")
	TestKit.equal(sway.boop(middle + Vector3.new(12, 0, 0), Vector3.new(70, 0, 0)), 0, "too far")
	TestKit.equal(sway.boop(middle + Vector3.new(1, -1, 0), Vector3.new(70, 0, 0)), 1, "a dash")
	TestKit.equal(sway.boop(middle, Vector3.new(70, 0, 0)), 0, "not twice in one go")
	local clangs = 0
	for _, name in engine.played do
		clangs += if name == "LanternClang" then 1 else 0
	end
	TestKit.equal(clangs, 1, "one clink")
	TestKit.truthy(lean(1) > breeze * 2 + 0.1, "it swings out")
	engine.advance(8)
	TestKit.truthy(lean(3) < breeze * 2 + 0.05, "and comes to rest")
	TestKit.equal(core.CanCollide, solid, "nothing about it became solid")
	TestKit.equal(sway.booped(), 0)
	-- through the running game: a dash past it, seen by whoever is there
	Play.go(engine, player, middle - Vector3.new(0, 2, 0))
	engine.played = {}
	player.root.AssemblyLinearVelocity = Vector3.new(60, 0, 0)
	engine.advance(0.1)
	player.root.AssemblyLinearVelocity = Vector3.zero
	TestKit.truthy(table.find(engine.played, "LanternClang"), "the runner sets it going")
end

suite["running feet leave a trace of the class for a second, from the shared pools, and none on Low"] = function()
	for _, class in FOUR do
		local engine = started()
		local synergy = engine.client("World/Synergy")
		local parts = engine.client("Vfx/FxParts")
		engine.advance(14) -- what the drop left has faded
		local at, along = Vector3.new(0, 0, 0), Vector3.new(29, 0, 0)
		TestKit.equal(synergy.count(), 0)
		local _, idle = parts.counts()
		for i = 1, 200 do
			synergy.trail(class, at + Vector3.new(i * 0.1, 0, 0), along, "Stone")
		end
		local made, busy = parts.counts()
		TestKit.truthy(synergy.count() + busy > idle, class .. " leaves something")
		TestKit.truthy(
			synergy.count() <= 64 and made <= parts.MOST,
			class .. " and no more than the pools"
		)
		for _, item in engine.workspace:GetDescendants() do
			if item.Name == "GroundMark" and item.Transparency < 1 then
				TestKit.falsy(item.CanCollide or item.CanQuery or item.CanTouch, class)
				TestKit.truthy(
					item.Size.Magnitude < 0.8,
					class .. ": small: " .. item.Size.Magnitude
				)
			end
		end
		engine.advance(synergy.TRAIL_LIFE + 0.3)
		_, busy = parts.counts()
		TestKit.equal(synergy.count(), 0, class .. ": gone")
		TestKit.truthy(busy <= idle + 6, class .. ": gone: " .. busy)
		engine.client("World/Graphics").setPreset("Low")
		engine.advance(0.1)
		synergy.trail(class, at, along, "Stone")
		_, busy = parts.counts()
		TestKit.equal(synergy.count(), 0, class .. ": none on Low")
	end
end

suite["an Awakening far away stands over the hills in its class's colour, and goes with it, or with whoever had it"] = function()
	local engine, player = started()
	local horizon = engine.client("World/HorizonFx")
	local lighting = engine.game:GetService("Lighting")
	local far = Play.join(engine, "B", Vector3.new(420, 3, 0))
	far:SetAttribute("ClassId", "RimeWarden")
	far.Character:SetAttribute("ClassId", "RimeWarden")
	engine.advance(1)
	TestKit.equal(horizon.count(), 0)
	watch(engine, player.root.Position)
	local before = #lighting:GetChildren()
	far.Character:SetAttribute("CombatAwakeningUntil", engine.now() + 12)
	engine.advance(1.5)
	TestKit.equal(horizon.count(), 1, "seen from here")
	TestKit.equal(#lighting:GetChildren(), before, "and the light here is as it was")
	local accent = engine.client("Hud/Palette").accent("RimeWarden")
	local core
	for _, part in engine.workspace:GetDescendants() do
		if part.Name == "HorizonCore" or part.Name == "HorizonHalo" then
			TestKit.falsy(
				part.CanCollide or part.CanQuery or part.CanTouch or part.CastShadow,
				part.Name
			)
			TestKit.truthy(part.Transparency >= 0.35, "one looks through it")
			core = if part.Name == "HorizonCore" then part else core
		end
	end
	TestKit.equal(core.Color:ToHex(), accent.core:ToHex(), "in its colour")
	TestKit.truthy(core.Size.X > 300, "over the hills")
	TestKit.truthy(math.abs(core.CFrame.Position.X - 420) < 1, "where they are")
	engine.advance(13)
	TestKit.equal(horizon.count(), 0, "over with the Awakening")
	-- near by one sees the thing itself
	Play.go(engine, far, player.root.Position + Vector3.new(60, 0, 0))
	far.Character:SetAttribute("CombatAwakeningUntil", engine.now() + 12)
	engine.advance(1)
	TestKit.equal(horizon.count(), 0, "not for somebody near")
	Play.go(engine, far, Vector3.new(420, 3, 0))
	engine.advance(1)
	TestKit.equal(horizon.count(), 1)
	engine.leave(far)
	engine.advance(1.5)
	TestKit.equal(horizon.count(), 0, "nor for somebody who has left")
	-- many at once: never more columns than there are
	for i = 1, 7 do
		local other = engine.join("C" .. i, Vector3.new(400 + i * 5, 3, 50))
		engine.advance(0.5)
		if other.Character then
			other.Character:SetAttribute("CombatAwakeningUntil", engine.now() + 60)
		end
	end
	engine.advance(1.5)
	local shown, made = horizon.count()
	TestKit.truthy(shown <= horizon.MOST and made <= horizon.MOST * 2, shown .. " columns")
end

suite["how a dummy takes it: cross after a string, dizzy after a combo or a burst, calm again in seconds"] = function()
	local function after(blows: { number }, awakened: boolean?): any
		local state = MoodModel.new()
		for i, amount in blows do
			MoodModel.hit(state, amount, awakened == true, i * 0.3)
		end
		return state
	end
	TestKit.equal(after({}).mood, "Calm")
	TestKit.equal(after({ 6 }).mood, "Calm", "one tap is nothing")
	TestKit.equal(after({ 6, 6, 6 }).mood, "Annoyed", "a string")
	TestKit.equal(after({ 14 }).mood, "Annoyed", "one heavy blow")
	TestKit.equal(after({ 6, 6, 7, 10 }).mood, "Dizzy", "a full combo")
	TestKit.equal(after({ 30 }).mood, "Dizzy", "a burst")
	TestKit.equal(after({ 6 }, true).mood, "Dizzy", "anything of an Awakening")
	for _, junk in { 0, -5, 0 / 0, math.huge } do
		TestKit.equal(after({ junk }).strain, 0, "not a blow: " .. junk)
	end
	local hour = MoodModel.new()
	for i = 1, 5000 do
		MoodModel.hit(hour, 20, true, i * 0.1)
	end
	TestKit.equal(hour.strain, MoodModel.MOST, "there is a ceiling")
	-- left alone: through cross, to calm, once each
	local moods = { hour.mood }
	local seconds = 0
	while hour.mood ~= "Calm" and seconds < 30 do
		seconds += 1 / 30
		MoodModel.step(hour, 1 / 30, 500 + seconds)
		if hour.mood ~= moods[#moods] then
			table.insert(moods, hour.mood)
		end
	end
	TestKit.equal(table.concat(moods, " "), "Dizzy Annoyed Calm")
	TestKit.truthy(seconds > 2 and seconds < 7, "in a few seconds: " .. seconds)
	MoodModel.step(hour, 5, 600)
	TestKit.equal(hour.strain, 0, "and nothing is left of it")
end

suite["every dummy has a face of its own, drawn in lines; a new body starts calm, and a gone one takes its board along"] = function()
	local engine, player = started()
	local faces = engine.client("World/DummyFaces")
	local straw = nil
	for _, model in engine.workspace.Valley:GetDescendants() do
		if model:HasTag("TrainingTarget") then
			straw = model
		end
	end
	TestKit.truthy(straw, "a straw figure")
	TestKit.equal(faces.moodOf(straw), "Calm")
	local combat = engine.server("Combat")
	local id = combat.addDummy(CFrame.new(-36, 3, -20))
	engine.advance(1)
	local fighters = engine.workspace.TrainingDummies:GetChildren()
	local fighter
	for _, model in fighters do
		if model:GetAttribute("CombatFighterId") == id then
			fighter = model
		end
	end
	-- the mock does not say so by itself
	Engine.signalOf(engine.workspace.TrainingDummies, "ChildAdded"):Fire(fighter)
	TestKit.equal(faces.moodOf(fighter), "Calm", "and one that fights")
	watch(engine, Vector3.new(-33, 5, -20))
	engine.advance(0.2)
	local boards = {}
	for _, item in engine.workspace:GetDescendants() do
		if item.Name == "MoodBoard" then
			table.insert(boards, item)
			TestKit.falsy(item.CanCollide or item.CanQuery or item.CanTouch, "a picture only")
			for _, inside in item:GetDescendants() do
				TestKit.falsy(
					inside:IsA("ImageLabel") or inside:IsA("Decal") or inside:IsA("Texture"),
					"no image"
				)
			end
			local shown = {}
			for _, drawing in item.Mood.Sheet:GetChildren() do
				if drawing:IsA("GuiObject") and drawing.Visible then
					table.insert(shown, drawing.Name)
				end
			end
			TestKit.equal(#shown, 1, "one face at a time")
		end
	end
	TestKit.truthy(#boards >= 2, "boards near the camera: " .. #boards)
	-- the straw one: struck three times in quick succession, and shaken
	for i = 1, 3 do
		straw:SetAttribute("HitX", 1)
		straw:SetAttribute("HitSeq", i)
		engine.advance(0.2)
	end
	TestKit.equal(faces.moodOf(straw), "Annoyed")
	TestKit.equal(faces.moodOf(fighter), "Calm", "moods are their own")
	-- the fighter: a whole combo by the server's word
	local present = engine.shared("Presentation")
	local network = engine.server("Network")
	for _, amount in { 6, 6, 7, 10 } do
		network.broadcast("CombatHappened", present.hit(id, player.UserId, nil, amount, false))
		engine.advance(0.25)
	end
	TestKit.equal(faces.moodOf(fighter), "Dizzy")
	engine.advance(7)
	TestKit.equal(faces.moodOf(fighter), "Calm", "a few seconds of peace")
	TestKit.equal(faces.moodOf(straw), "Calm")
	-- away: the boards are put away; the body goes: the face goes
	watch(engine, Vector3.new(600, 5, 0))
	engine.advance(0.2)
	local left = 0
	for _, item in engine.workspace:GetDescendants() do
		left += if item.Name == "MoodBoard" then 1 else 0
	end
	TestKit.equal(left, 0, "none is drawn for nobody")
	local before = faces.count()
	fighter:Destroy()
	engine.advance(0.2)
	TestKit.equal(faces.count(), before - 1, "gone with its body")
	TestKit.equal(faces.moodOf(fighter), nil)
end

return suite
