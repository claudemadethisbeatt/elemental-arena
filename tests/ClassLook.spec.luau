--!strict
-- Every class moves, sounds and strikes like itself: its own clips on all thirteen joints, far enough apart to tell in
-- silhouette, its own voice, and other players' fighters are posed too.
local ClassVoice = require("../src/client/Audio/ClassVoice")
local Classes = require("../src/shared/Config/Classes")
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local SfxConfig = require("../src/client/Audio/SfxConfig")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }
local OWN = {
	"MeleeHit1",
	"MeleeHit2",
	"MeleeHit3",
	"MeleeHit4",
	"DirectionalDash",
	"DashBack",
	"DashLeft",
	"DashRight",
	"Jump",
	"Land",
	"EnergyCharge",
	"Block",
	"Slide",
	"LandingStrike",
	"HitLight",
	"HitHeavy",
	"Fire1EmberBurst",
	"Fire2BrawlerRush",
	"Fire3FlameUpper",
	"AwakeningSlam",
	"SuperheroLanding",
	"Victory",
}

suite["each of the four resolves every move to its own clip, on all thirteen joints, from stance to stance"] = function()
	local engine = Engine.new()
	local families = engine.client("Animation/ClipFamilies")
	local seen: { [string]: string } = {}
	for _, class in FOUR do
		for _, name in OWN do
			local clip, resolved =
				families.resolve(name, { class = class, tier = "High", style = "Classic" })
			TestKit.truthy(clip, class .. " " .. name)
			TestKit.equal(
				seen[resolved],
				nil,
				resolved .. " is shared with " .. tostring(seen[resolved])
			)
			seen[resolved] = class
			for i, key in clip.keyframes do
				local joints = 0
				for _, frame in key.pose do
					joints += 1
					local at = frame.Position
					TestKit.truthy(
						at.X == at.X and at.Y == at.Y and at.Magnitude < 4,
						resolved .. " frame " .. i
					)
				end
				TestKit.equal(joints, 13, resolved .. " frame " .. i)
				TestKit.truthy(
					i == 1 or key.time > clip.keyframes[i - 1].time,
					resolved .. " runs forward"
				)
			end
			if clip.phases then
				for phase, share in clip.phases do
					TestKit.truthy(share >= 0, resolved .. " " .. phase .. " " .. tostring(share))
				end
			end
		end
		for _, tier in { "Mid", "Low" } do
			local _, hurt =
				families.resolve("MeleeHit2", { class = class, tier = tier, style = "Classic" })
			local _, well =
				families.resolve("MeleeHit2", { class = class, tier = "High", style = "Classic" })
			TestKit.truthy(hurt ~= well, class .. " swings differently when hurt")
		end
		TestKit.truthy(families.getGait(class), class .. " has its own run")
	end
	local _, brawler = families.resolve(
		"MeleeHit1",
		{ class = "InfernoBrawler", tier = "High", style = "Classic" }
	)
	TestKit.equal(brawler, "MeleeHit1", "the Brawler's clips are the library's own")
end

-- The mean angle between two clips, over all joints and the whole of both, each on its own time.
local function apart(a: any, b: any): number
	local function at(clip: any, share: number): (any, any, number)
		local time = share * clip.duration
		local keys = clip.keyframes
		for i = 1, #keys - 1 do
			if time <= keys[i + 1].time then
				local span = math.max(1e-6, keys[i + 1].time - keys[i].time)
				return keys[i].pose, keys[i + 1].pose, (time - keys[i].time) / span
			end
		end
		return keys[#keys].pose, keys[#keys].pose, 0
	end
	local function turn(p: any, q: any): number
		return math.deg(math.acos(math.clamp(p:Dot(q), -1, 1)))
	end
	local sum, count = 0, 0
	for step = 0, 20 do
		local a1, a2, u = at(a, step / 20)
		local b1, b2, v = at(b, step / 20)
		for joint in a1 do
			local p, q = a1[joint]:Lerp(a2[joint], u), b1[joint]:Lerp(b2[joint], v)
			sum += math.max(turn(p.LookVector, q.LookVector), turn(p.UpVector, q.UpVector))
			count += 1
		end
	end
	return sum / count
end

suite["no class is another in a different colour: every move is a different movement"] = function()
	local families = Engine.new().client("Animation/ClipFamilies")
	for _, name in OWN do
		-- a landing on two feet and a jolt can only differ so much; everything else is told apart at a glance
		local least = if name == "Land" or name == "HitLight" then 10 else 13
		for i = 1, #FOUR do
			for j = i + 1, #FOUR do
				local one =
					families.resolve(name, { class = FOUR[i], tier = "High", style = "Classic" })
				local other =
					families.resolve(name, { class = FOUR[j], tier = "High", style = "Classic" })
				local gap = apart(one, other)
				TestKit.truthy(
					gap >= least,
					string.format(
						"%s: %s and %s are %.0f degrees apart",
						name,
						FOUR[i],
						FOUR[j],
						gap
					)
				)
			end
		end
	end
end

suite["nobody walks as they run, nor as anybody else does; and a guard gives way in its own shape"] = function()
	local engine = Engine.new()
	local families, library =
		engine.client("Animation/ClipFamilies"), engine.client("Animation/ClipLibrary")
	TestKit.equal(families.haste(20), 0, "an ordinary pace is a walk")
	TestKit.equal(families.haste(29), 1, "a sprint is a run")
	local function stride(class: string, haste: number): any
		local keys = {}
		for i = 0, 7 do
			local pose = library.computeRunPose(
				i / 8 * math.pi * 2,
				1,
				families.getGait(class),
				families.getWalk(class),
				haste
			)
			table.insert(keys, { time = i / 8, pose = pose, ease = "smooth" })
		end
		table.insert(keys, { time = 1, pose = keys[1].pose, ease = "smooth" })
		return { duration = 1, looped = true, loopStart = 0, keyframes = keys }
	end
	for i, class in FOUR do
		local gap = apart(stride(class, 0), stride(class, 1))
		TestKit.truthy(gap >= 9, class .. " walks and runs " .. gap .. " degrees apart")
		for j = i + 1, #FOUR do
			for _, haste in { 0, 1 } do
				gap = apart(stride(class, haste), stride(FOUR[j], haste))
				TestKit.truthy(
					gap >= 7,
					string.format("%s and %s at %d: %.1f", class, FOUR[j], haste, gap)
				)
			end
		end
	end
	for _, class in FOUR do
		local ctx = { class = class, tier = "High", style = "Classic" }
		local guard, struck = families.resolve("Block", ctx), families.resolve("BlockHit", ctx)
		local held = guard.keyframes[#guard.keyframes].pose
		local first = struck.keyframes[2].pose
		for key, frame in held do
			local _, angle = (frame:Inverse() * first[key]):ToAxisAngle()
			TestKit.truthy(
				math.deg(math.abs(angle)) < 26,
				class .. ": from the guard it holds, " .. key
			)
		end
	end
end

suite["every class voice exists, and no two classes answer a cue alike"] = function()
	local cues = ClassVoice.all()
	TestKit.equal(#cues, 36, "twelve sounds for each of the three")
	for _, cue in cues do
		TestKit.truthy(SfxConfig.SOUNDS[cue], cue .. " is a cue")
		TestKit.truthy(SfxConfig.POOLS[cue], cue .. " is heard")
	end
	for general in ClassVoice.PARTS do
		local heard: { [string]: boolean } = {}
		for _, class in FOUR do
			local answer = ClassVoice.of(class, general)
			TestKit.falsy(heard[answer], class .. " " .. general)
			heard[answer] = true
		end
	end
	TestKit.equal(
		ClassVoice.of("InfernoBrawler", "MeleeWhoosh1"),
		"MeleeWhoosh1",
		"the Brawler is as it was"
	)
	TestKit.equal(ClassVoice.of(nil, "FireCast"), "FireCast")
end

suite["a class fights with its own kit and shapes, seen and heard"] = function()
	local g = Play.boot({ raw = true, studio = true })
	Play.start(g)
	local engine, player = g.engine, g.player
	Play.go(engine, player, Engine.roblox.Vector3.new(150, 3, 150)) -- in the woods, which are nothing to any class
	local combat = engine.server("Combat")
	for _, class in { "VoltHerald", "RimeWarden", "DawnTemplar" } do
		player:SetAttribute("ClassId", class)
		combat.useStyle(Classes[class].style, player)
		engine.advance(0.3)
		combat.debugRefill(player)
		engine.sent, engine.played = {}, {}
		for _, key in { "One", "Two", "Three" } do
			Play.tap(engine, key)
			engine.advance(1.4)
		end
		Play.tap(engine, "", "MouseButton1")
		engine.advance(0.6)
		Play.tap(engine, "Q")
		engine.advance(0.6)
		local cast = {}
		for _, item in engine.sent do
			if item.remote == "CombatHappened" and item.payload.kind == "Cast" then
				table.insert(cast, item.payload.ability)
			end
		end
		TestKit.equal(#cast, 3, class .. " cast all three")
		local voice = 0
		for _, name in engine.played do
			if string.sub(name, 1, #ClassVoice.PREFIX[class]) == ClassVoice.PREFIX[class] then
				voice += 1
			end
		end
		TestKit.truthy(voice >= 4, class .. " was heard " .. voice .. " times")
		engine.advance(3)
	end
	local made, busy = engine.client("Vfx/FxParts").counts()
	TestKit.truthy(
		made > 0 and made <= engine.client("Vfx/FxParts").MOST,
		"a bounded ring of parts: " .. made
	)
	TestKit.truthy(busy <= 3, "at rest but for the sparks of a full meter: " .. busy)
	for _, line in engine.warnings do
		if not string.find(line, "StudioPreview", 1, true) then
			error("a warning: " .. line)
		end
	end
end

suite["another player's guard stays up for as long as they hold it, through blows and past any clip"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine = g.engine
	local foe = Play.join(engine, "B", Vector3.new(0, 3, 4))
	engine.workspace.CurrentCamera.CFrame = Engine.roblox.CFrame.new(0, 8, 20)
	local poser = engine.client("Animation/RemotePoser")
	local animator = engine.client("Animation/RemoteAnimator")
	local function frames(count: number)
		for _ = 1, count do
			engine.advance(0.1)
			engine.services.RunService.PreSimulation:Fire(0.1)
		end
	end
	frames(2)
	foe.Character:SetAttribute("CombatState", "Blocking")
	for round = 1, 3 do
		frames(60)
		TestKit.truthy(poser.isPlaying(foe.Character), "still up, round " .. round)
		animator.play(foe.Character, "BlockHit")
	end
	frames(10)
	TestKit.truthy(poser.isPlaying(foe.Character), "up again after a blow it took")
	foe.Character:SetAttribute("CombatState", "Idle")
	frames(1)
	TestKit.falsy(poser.isPlaying(foe.Character), "down the moment it is lowered")
end

suite["another player's fighter is posed: standing, running, striking, and let go when it falls"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine = g.engine
	local foe = Play.join(engine, "B", Vector3.new(0, 3, 4))
	engine.workspace.CurrentCamera.CFrame = Engine.roblox.CFrame.new(0, 8, 20)
	engine.services.RunService.PreSimulation:Fire(1 / 60)
	local waist = foe.Character:FindFirstChild("Waist", true)
	local function look(): any
		return waist.Transform
	end
	local standing = look()
	TestKit.truthy(standing ~= Engine.roblox.CFrame.new(), "the stance reaches its joints")
	engine.server("Combat").lightAttack(foe)
	for _ = 1, 8 do
		engine.advance(1 / 60)
		engine.services.RunService.PreSimulation:Fire(1 / 60)
	end
	TestKit.truthy(look() ~= standing, "a swing moves them")
	engine.server("Combat").areaHit(g.player, foe.UserId, foe.root.Position, 500, 0)
	engine.advance(0.2)
	engine.services.RunService.PreSimulation:Fire(1 / 60)
	local fallen = look()
	engine.advance(0.2)
	engine.services.RunService.PreSimulation:Fire(1 / 60)
	TestKit.equal(look(), fallen, "nothing poses a body that was let fall")
end

return suite
