--!strict
-- The wardrobe: over a hundred looks that differ, sit on real limbs and weigh nothing in a fight; what is worn is what was
-- earned, by class, whatever a client asks for.
local Classes = require("../src/shared/Config/Classes")
local Config = require("../src/shared/Config/Cosmetics")
local Cosmetics = require("../src/shared/Cosmetics")
local LevelCurve = require("../src/shared/LevelCurve")
local Play = require("./support/Play")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local LIMBS = {
	"Head",
	"UpperTorso",
	"LowerTorso",
	"LeftUpperArm",
	"RightUpperArm",
	"LeftLowerArm",
	"RightLowerArm",
	"LeftHand",
	"RightHand",
	"LeftUpperLeg",
	"RightUpperLeg",
	"LeftLowerLeg",
	"RightLowerLeg",
	"LeftFoot",
	"RightFoot",
}
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }

suite["over a hundred looks, no two alike, each on limbs that exist and small enough to draw"] = function()
	TestKit.truthy(#Config.LOOKS >= 100, #Config.LOOKS .. " looks")
	local ids, names = {}, {}
	for _, look in Config.LOOKS do
		TestKit.falsy(ids[look.id], look.id .. " twice")
		TestKit.falsy(names[look.classId .. look.name], look.name .. " twice")
		ids[look.id], names[look.classId .. look.name] = true, true
		TestKit.truthy(
			#look.set.blocks >= 4 and #look.set.blocks <= 44,
			look.id .. " has " .. #look.set.blocks
		)
		TestKit.truthy(#look.id <= 48, look.id .. " fits a save")
		for _, block in look.set.blocks do
			TestKit.truthy(table.find(LIMBS, block.limb), look.id .. " hangs on " .. block.limb)
			for _, side in block.size do
				TestKit.truthy(side >= 0.05 and side <= 3, look.id .. " block of " .. side)
			end
			TestKit.truthy(
				math.abs(block.at[1]) + math.abs(block.at[2]) + math.abs(block.at[3]) < 4,
				look.id .. " stays near the body"
			)
		end
		for key, value in look :: any do
			TestKit.falsy(
				type(value) == "number" and key ~= "level",
				look.id .. " carries a number called " .. tostring(key)
			)
		end
	end
end

suite["each class starts with two to four looks and has something to earn at 50, 100, 250 and 500"] = function()
	for _, class in FOUR do
		local starters, at = 0, {}
		for _, look in Config.LOOKS do
			if look.classId == class then
				starters += if look.level <= 1 then 1 else 0
				at[look.level] = true
			end
		end
		TestKit.truthy(starters >= 2 and starters <= 4, class .. " starts with " .. starters)
		for _, level in { 50, 100, 250, 500 } do
			TestKit.truthy(at[level], class .. " at " .. level)
			TestKit.truthy(
				#Cosmetics.opened(class, level - 1, level) >= 2,
				class .. " opens things at " .. level
			)
		end
	end
end

suite["what may be worn: by level, by class, by deed; anything else falls back"] = function()
	local look = Config.LOOKS[4] -- the Brawler's, at 50
	TestKit.equal(look.level, 50)
	TestKit.falsy(Cosmetics.owns("look", look.id, "InfernoBrawler", 49, {}))
	TestKit.truthy(Cosmetics.owns("look", look.id, "InfernoBrawler", 50, {}))
	TestKit.falsy(Cosmetics.owns("look", look.id, "VoltHerald", 500, {}), "another class's")
	TestKit.falsy(
		Cosmetics.owns("title", "IronWill", "VoltHerald", 500, {}),
		"a level never buys a deed"
	)
	TestKit.truthy(Cosmetics.owns("title", "IronWill", "VoltHerald", 1, { IronWill = true }))
	for _, kind in { "look", "aura", "fall", "burst", "title", "hat" } :: { any } do
		TestKit.falsy(Cosmetics.owns(kind, "nonsense", "VoltHerald", 500, {}), kind)
	end
	local worn = Cosmetics.worn({ look = look.id, fall = "Sovereign" }, "VoltHerald", 10, {})
	TestKit.equal(Config.BY_ID[worn.look].classId, "VoltHerald", "a look of its own")
	TestKit.equal(worn.fall, "Standard")
end

suite["choosing a class: once in the menu, later only out of combat, each on its own save"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine, player = g.engine, g.player
	local profile = engine.server("ProfileService")
	local function ask(classId: string)
		engine.request(player, "ClassRequest", { classId = classId })
		engine.advance(2) -- leaving, and arriving
	end
	profile.addXp(player, LevelCurve.totalFor(60), "test")
	ask("VoltHerald")
	TestKit.equal(player:GetAttribute("ClassId"), "VoltHerald")
	TestKit.equal(
		player.Character:GetAttribute("CombatStyle"),
		"volt_herald",
		"Combat runs its kit"
	)
	TestKit.equal(player:GetAttribute("PlayerLevel"), 1, "its own level")
	ask("RimeWarden")
	TestKit.equal(player:GetAttribute("ClassId"), "VoltHerald", "not again so soon")
	engine.advance(3.2)
	player.Character:SetAttribute("InCombatUntil", engine.now() + 5)
	ask("RimeWarden")
	TestKit.equal(player:GetAttribute("ClassId"), "VoltHerald", "not in combat")
	engine.advance(6)
	ask("StoneWarden")
	TestKit.equal(player:GetAttribute("ClassId"), "VoltHerald", "a preview is not a class")
	ask("InfernoBrawler")
	TestKit.equal(player:GetAttribute("ClassId"), "InfernoBrawler")
	TestKit.equal(player:GetAttribute("PlayerLevel"), 60, "and its level is where it was")
end

suite["wearing: the server lets on only what was earned, and everybody sees it as an attribute"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine, player = g.engine, g.player
	local profile = engine.server("ProfileService")
	engine.request(player, "ClassRequest", { classId = "InfernoBrawler" })
	engine.advance(0.2)
	local before = player:GetAttribute("Look")
	TestKit.truthy(Config.BY_ID[before], "a starter look from the first moment")
	local late = Config.LOOKS[4].id
	engine.request(player, "WearRequest", { kind = "look", id = late })
	engine.advance(0.2)
	TestKit.equal(player:GetAttribute("Look"), before, "not yet")
	profile.addXp(player, LevelCurve.totalFor(50), "test")
	engine.request(player, "WearRequest", { kind = "look", id = late })
	engine.request(player, "WearRequest", { kind = "burst", id = "Embers" })
	engine.advance(0.2)
	TestKit.equal(player:GetAttribute("Look"), late)
	TestKit.equal(player:GetAttribute("Burst"), "Embers")
	TestKit.truthy(profile.grantTitle(player, "IronWill"), "a deed")
	TestKit.falsy(profile.grantTitle(player, "IronWill"), "once")
	engine.request(player, "WearRequest", { kind = "title", id = "IronWill" })
	engine.advance(0.2)
	TestKit.equal(player:GetAttribute("Title"), "IronWill")
	TestKit.equal(player.humanoid.MaxHealth, 100, "and nothing about the fighter changed")
	TestKit.equal(player.Character:GetAttribute("CombatMaxHealth"), 100)
end

suite["the names people read are clean"] = function()
	for _, class in FOUR do
		TestKit.truthy(Classes[class], class)
	end
	for _, kind in { "aura", "fall", "burst", "title" } :: { any } do
		for _, item in Cosmetics.list(kind) do
			TestKit.truthy(item.level > 0 or item.hint, item.id .. " says how it is earned")
		end
	end
end

return suite
