--!strict
-- Every class moves, sounds and strikes like itself: its own clips on all thirteen joints, its own voice, and other
-- players' fighters are posed too.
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
	"Block",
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

suite["every class voice exists, and no two classes answer a cue alike"] = function()
	local cues = ClassVoice.all()
	TestKit.equal(#cues, 21)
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
	TestKit.equal(busy, 0, "all at rest")
	for _, line in engine.warnings do
		if not string.find(line, "StudioPreview", 1, true) then
			error("a warning: " .. line)
		end
	end
end

suite["another player's fighter is posed: standing, running, striking, and let go when it falls"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine = g.engine
	local foe = engine.join("B", Vector3.new(0, 3, 4))
	engine.advance(8)
	foe.place(Vector3.new(0, 3, 4))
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
