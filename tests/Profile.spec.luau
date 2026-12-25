--!strict
-- Saves: old ones become new ones without a loss or an error, and the service never damages what it could not read.
local Engine = require("./support/Engine")
local LevelCurve = require("../src/shared/LevelCurve")
local Play = require("./support/Play")
local PlayerLevel = require("../src/shared/PlayerLevel")
local ProfileSchema = require("../src/shared/ProfileSchema")
local Ranks = require("../src/shared/Config/Ranks")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local STORE = "PlayerProfiles"
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }

suite["the level curve rises, reaches the cap, and turns back into the same level"] = function()
	local last = -1
	for level = 1, PlayerLevel.MAX do
		local total = LevelCurve.totalFor(level)
		TestKit.truthy(total > last, "level " .. level .. " costs more than the one before")
		TestKit.equal(LevelCurve.levelFor(total), level, "the level it starts")
		if level > 1 then
			TestKit.equal(LevelCurve.levelFor(total - 1), level - 1, "one XP short of it")
		end
		last = total
	end
	TestKit.equal(LevelCurve.levelFor(1e18), PlayerLevel.MAX, "far past the cap")
	TestKit.equal(LevelCurve.progress(LevelCurve.MAX_XP).needed, 0, "nothing left at the cap")
	for _, junk in { 0 / 0, -5, "9", {}, true } do
		TestKit.equal(LevelCurve.levelFor(junk), 1, "junk XP is level 1")
	end
end

suite["a save without a version keeps its level, whatever name the level had"] = function()
	for _, key in { "level", "Level", "PlayerLevel" } do
		for _, level in { 1, 17, 250 } do
			local profile = ProfileSchema.migrate({ [key] = level })
			TestKit.equal(
				LevelCurve.levelFor(ProfileSchema.slot(profile).xp),
				level,
				key .. " " .. level
			)
		end
	end
	local with =
		ProfileSchema.migrate({ level = 40, xp = 100, equippedBannerId = "ember_initiate" })
	TestKit.equal(
		ProfileSchema.slot(with).xp,
		LevelCurve.totalFor(40) + 100,
		"XP inside the level is kept"
	)
	TestKit.equal(with.extra.equippedBannerId, "ember_initiate", "an unknown field is carried")
	TestKit.equal(
		ProfileSchema.serialize(with).equippedBannerId,
		"ember_initiate",
		"and written back"
	)
	local huge = ProfileSchema.migrate({ level = 12, xp = 1e9 })
	TestKit.equal(
		LevelCurve.levelFor(ProfileSchema.slot(huge).xp),
		12,
		"old in-level XP never jumps a level"
	)
end

suite["no stored value makes migration error, and every result is complete"] = function()
	local nested: any = { version = 2, treasures = { a = true, [3] = "b", [4] = 9 }, shrines = 7 }
	for _, raw in
		{
			nil,
			5,
			"x",
			true,
			{},
			{ version = "2" },
			{ version = 2, xp = "lots", settings = 4, keybinds = false, layout = 1 },
			{ version = 2, xp = 0 / 0 },
			{ version = -1, level = {} },
			nested,
		} :: { any }
	do
		local profile = ProfileSchema.migrate(raw)
		TestKit.equal(type(ProfileSchema.slot(profile).xp), "number", "xp")
		TestKit.equal(type(profile.treasures), "table", "treasures")
		TestKit.equal(type(profile.shrines), "table", "shrines")
		TestKit.equal(profile.settings.hudScale, 100, "settings have their defaults")
		TestKit.equal(ProfileSchema.serialize(profile).version, ProfileSchema.VERSION, "version")
	end
	local kept = ProfileSchema.migrate(nested)
	TestKit.truthy(kept.treasures.a and kept.treasures.b, "both shapes of a claim set are read")
end

-- The curve that ended at level 500, as the saves of its time were counted on it.
local function firstTotal(level: number): number
	local sum = 0
	for at = 1, level - 1 do
		sum += math.floor(80 + 6 * at + 0.06 * at * at)
	end
	return sum
end

suite["a save from before level 1,000 keeps every level it had, on every class, once"] = function()
	for level = 1, 500 do
		for _, into in { 0, 0.5 } do
			local step = math.floor(80 + 6 * level + 0.06 * level * level)
			local old = firstTotal(level) + (if level < 500 then math.floor(step * into) else 0)
			local profile = ProfileSchema.migrate({
				version = 3,
				active = "VoltHerald",
				slots = { VoltHerald = { xp = old } },
			})
			local now = LevelCurve.progress(ProfileSchema.slot(profile).xp)
			TestKit.equal(now.level, level, "level " .. level)
			if level < 500 then
				TestKit.truthy(
					math.abs(now.into / now.needed - into) < 0.01,
					"as far into level " .. level
				)
			end
			if level <= 100 then
				TestKit.equal(ProfileSchema.slot(profile).xp, old, "nothing changed below 100")
			end
		end
	end
	-- a save of version 2, a class this game does not offer, and XP nobody could have had
	local older = ProfileSchema.migrate({ version = 2, xp = firstTotal(300) })
	TestKit.equal(LevelCurve.levelFor(ProfileSchema.slot(older).xp), 300)
	local other = ProfileSchema.migrate({
		version = 3,
		slots = { Unknown = { xp = firstTotal(400) }, RimeWarden = { xp = 1e12 } },
	})
	TestKit.equal(LevelCurve.levelFor(other.slots.Unknown.xp), 400)
	TestKit.equal(LevelCurve.levelFor(other.slots.RimeWarden.xp), 500, "the old cap, not the new")
	-- written back it is of today, and is not brought over a second time
	local stored = ProfileSchema.serialize(other)
	TestKit.equal(stored.version, 4)
	local again = ProfileSchema.migrate(stored)
	TestKit.equal(again.slots.RimeWarden.xp, other.slots.RimeWarden.xp)
	TestKit.falsy(again.future)
	-- and a level past 500 survives the round trip, which a server on the first curve would cut off
	local far = ProfileSchema.new()
	ProfileSchema.slot(far, "DawnTemplar").xp = LevelCurve.totalFor(1000)
	local back = ProfileSchema.migrate(ProfileSchema.serialize(far))
	TestKit.equal(LevelCurve.levelFor(back.slots.DawnTemplar.xp), 1000)
end

suite["what is chosen of a kind this version does not know is kept, and practice is never lost in a merge"] = function()
	local a = ProfileSchema.migrate({
		version = 4,
		slots = {
			VoltHerald = {
				xp = 5,
				worn = { look = "x", hat = "Tall", emote3 = "wave", [7] = "no", aura = 9 },
				practice = { Wall = true, Chain = "yes" },
			},
		},
	})
	local slot = a.slots.VoltHerald
	TestKit.equal(slot.worn.hat, "Tall")
	TestKit.equal(slot.worn.emote3, "wave")
	TestKit.equal((slot.worn :: any)[7], nil)
	TestKit.equal(slot.worn.aura, nil)
	TestKit.truthy(slot.practice.Wall and not slot.practice.Chain)
	local b = ProfileSchema.migrate({
		version = 4,
		slots = { VoltHerald = { practice = { Answer = true } } },
	})
	local merged = ProfileSchema.merge(a, b).slots.VoltHerald
	TestKit.truthy(merged.practice.Wall and merged.practice.Answer)
end

suite["merging two copies keeps every claim and the higher XP"] = function()
	local a, b = ProfileSchema.new(), ProfileSchema.new()
	ProfileSchema.slot(a).xp, ProfileSchema.slot(b).xp = 900, 400
	a.treasures.one, b.treasures.two = true, true
	a.shrines.north = true
	b.settings.hudScale = 120
	local merged = ProfileSchema.merge(a, b)
	TestKit.equal(ProfileSchema.slot(merged).xp, 900)
	TestKit.truthy(merged.treasures.one and merged.treasures.two, "both treasures")
	TestKit.truthy(merged.shrines.north, "the shrine")
	TestKit.equal(merged.settings.hudScale, 120, "the session's settings are the newer ones")
end

suite["duels: a save from before them loads, junk in them is dropped, the newest five stay, and merging doubles none"] = function()
	local old = ProfileSchema.migrate({
		version = 3,
		active = "VoltHerald",
		slots = { VoltHerald = { xp = 900 } },
		shrines = { Moon = true },
	})
	TestKit.equal(#old.duels, 0, "none yet")
	TestKit.equal(ProfileSchema.slot(old).xp, 900, "and nothing else changed")
	TestKit.falsy(old.future)
	local function duel(at: number, foe: string): any
		return {
			at = at,
			foe = foe,
			foeClass = "RimeWarden",
			class = "VoltHerald",
			won = at % 2 == 0,
			left = false,
			parries = 3,
			fastestKoMs = 12400,
		}
	end
	local list: { [any]: any } = {
		duel(100, "One"),
		5,
		"x",
		{ at = 200 },
		{ at = 0 / 0, foeClass = "RimeWarden" },
		{ at = 300, foeClass = "NoSuchClass" },
		{ at = 400, foe = 9, foeClass = "DawnTemplar", parries = -4, fastestKoMs = "soon" },
		{ at = 500, foe = string.rep("é", 60), foeClass = "DawnTemplar", won = "yes" },
		{ at = 600, foe = "<b>  \n", foeClass = "DawnTemplar" },
	}
	list.key = duel(700, "Nobody")
	local junk = ProfileSchema.migrate({ version = 3, duels = list })
	TestKit.equal(#junk.duels, 4)
	TestKit.equal(junk.duels[1].foe, "b  ", "no markup and no line breaks")
	TestKit.equal(utf8.len(junk.duels[2].foe), 24, "cut between letters")
	TestKit.falsy(junk.duels[2].won, "only true is true")
	TestKit.equal(junk.duels[3].foe, "Somebody")
	TestKit.equal(junk.duels[3].parries, 0)
	TestKit.equal(junk.duels[3].fastestKoMs, 0)
	local a, b = ProfileSchema.new(), ProfileSchema.new()
	a.duels = { duel(4, "D"), duel(3, "C"), duel(2, "B"), duel(1, "A") }
	b.duels = { duel(6, "F"), duel(4, "D"), duel(5, "E") }
	local names = {}
	for _, item in ProfileSchema.merge(a, b).duels do
		table.insert(names, item.foe)
	end
	TestKit.equal(table.concat(names, " "), "F E D C B")
	local again = ProfileSchema.migrate(ProfileSchema.serialize(junk))
	TestKit.equal(#again.duels, 4, "there and back")
	TestKit.equal(ProfileSchema.serialize(junk).version, ProfileSchema.VERSION)
end

local function running(options: any?): any
	local engine = Engine.new(options)
	engine.server("Network").start()
	return engine
end

suite["the service loads an old save, saves on leaving, and hands a treasure out once"] = function()
	local engine = running()
	engine.stores[STORE] = { player_1 = { level = 30, note = "kept" } }
	local service = engine.server("ProfileService")
	service.start()
	local player = engine.join("A", Engine.roblox.Vector3.new(0, 3, 0))
	engine.advance(0.1)
	TestKit.equal(PlayerLevel.get(player), 30, "the old level")
	local state = engine.take("ProfileChanged", player)
	TestKit.equal(#state, 1, "told once on arrival")
	TestKit.equal(state[1].saved, true)
	TestKit.truthy(service.claimTreasure(player, "hollow-1", "A test", 500), "new treasure")
	TestKit.falsy(service.claimTreasure(player, "hollow-1", "A test", 500), "not twice")
	TestKit.truthy(service.discoverShrine(player, "Moon", "Moon", 50))
	TestKit.falsy(service.discoverShrine(player, "Moon", "Moon", 50))
	engine.leave(player)
	engine.advance(0.1)
	local stored = engine.stores[STORE].player_1
	TestKit.equal(stored.version, ProfileSchema.VERSION)
	TestKit.equal(stored.slots.InfernoBrawler.xp, LevelCurve.totalFor(30) + 550)
	TestKit.truthy(stored.treasures["hollow-1"], "the claim is stored")
	TestKit.equal(stored.note, "kept", "a field nobody knows survives")
end

suite["a claim made while an autosave is running is still written when the player leaves"] = function()
	local engine = running()
	local service = engine.server("ProfileService")
	service.start()
	local player = engine.join("A", Engine.roblox.Vector3.new(0, 3, 0))
	engine.advance(0.1)
	service.claimTreasure(player, "first", "First", 10)
	engine.storeFails = 1 -- the autosave's first try fails, so it is still running when the player leaves
	engine.advance(120.2)
	service.claimTreasure(player, "second", "Second", 10)
	engine.leave(player)
	engine.advance(5)
	local stored = engine.stores[STORE].player_1
	TestKit.truthy(stored.treasures.first and stored.treasures.second, "both claims are stored")
end

suite["a save that cannot be read is never overwritten"] = function()
	local engine = running()
	local original = { version = 2, xp = 5000, treasures = { gem = true } }
	engine.stores[STORE] = { player_1 = original }
	engine.storeFails = 99
	local service = engine.server("ProfileService")
	service.start()
	local player = engine.join("A", Engine.roblox.Vector3.new(0, 3, 0))
	engine.advance(30)
	engine.storeFails = 0
	local state = engine.take("ProfileChanged", player)
	TestKit.equal(state[#state].saved, false, "the client is told")
	service.addXp(player, 10, "test")
	engine.leave(player)
	engine.advance(1)
	TestKit.equal(engine.stores[STORE].player_1.xp, 5000, "the stored copy is untouched")
	TestKit.truthy(engine.stores[STORE].player_1.treasures.gem)
end

suite["a save from a newer game is read but never written"] = function()
	local engine = running()
	engine.stores[STORE] = { player_1 = { version = 9, xp = 5000, spells = { 1, 2 } } }
	local service = engine.server("ProfileService")
	service.start()
	local player = engine.join("A", Engine.roblox.Vector3.new(0, 3, 0))
	engine.advance(0.1)
	service.addXp(player, 100, "test")
	engine.leave(player)
	engine.advance(1)
	TestKit.equal(engine.stores[STORE].player_1.version, 9)
	TestKit.equal(engine.stores[STORE].player_1.xp, 5000)
end

suite["a closing server saves everyone, and a preview level is never saved"] = function()
	local engine = running()
	local service = engine.server("ProfileService")
	service.start()
	local a = engine.join("A", Engine.roblox.Vector3.new(0, 3, 0))
	local b = engine.join("B", Engine.roblox.Vector3.new(5, 3, 0))
	engine.advance(0.1)
	service.addXp(a, 200, "test")
	service.addXp(b, 300, "test")
	service.previewLevel(a, 500)
	TestKit.equal(PlayerLevel.get(a), 500, "shown")
	engine.task.spawn(engine.onClose)
	engine.advance(0.2)
	TestKit.equal(engine.stores[STORE].player_1.slots.InfernoBrawler.xp, 200, "the real XP")
	TestKit.equal(engine.stores[STORE].player_2.slots.InfernoBrawler.xp, 300)
end

suite["settings from a client are cleaned before they are stored"] = function()
	local engine = running()
	local service = engine.server("ProfileService")
	service.start()
	local player = engine.join("A", Engine.roblox.Vector3.new(0, 3, 0))
	engine.advance(0.1)
	engine.request(player, "SettingsRequest", {
		settings = { hudScale = 9000, sfx = 33, graphics = "Nuclear", hitstop = false, hack = 1 },
		keybinds = { Dash = "Keyboard:E", Block = "Keyboard:E", Nope = "Keyboard:Z" },
	})
	engine.leave(player)
	engine.advance(1)
	local stored = engine.stores[STORE].player_1
	TestKit.equal(stored.settings.hudScale, 120, "clamped")
	TestKit.equal(stored.settings.sfx, 35, "snapped to a step")
	TestKit.equal(stored.settings.graphics, "High", "an unknown choice is the default")
	TestKit.equal(stored.settings.hitstop, false)
	TestKit.equal(stored.settings.hack, nil)
	local bound = 0
	for _ in stored.keybinds do
		bound += 1
	end
	TestKit.equal(bound, 1, "one of two actions on one key, and no unknown action")
end

suite["every class has its own save: level, looks, stats and layout, and merging keeps the best of each"] = function()
	local old = ProfileSchema.migrate({
		version = 2,
		xp = LevelCurve.totalFor(60),
		layout = { preset = "Desktop" },
	})
	TestKit.equal(old.active, "InfernoBrawler", "an old player is not asked to choose again")
	TestKit.truthy(ProfileSchema.slot(old).layout, "their layout came along")
	TestKit.equal(
		ProfileSchema.slot(old, "VoltHerald").xp,
		0,
		"a new class starts at the beginning"
	)
	TestKit.equal(ProfileSchema.migrate({}).active, nil, "a new player has chosen nothing")
	TestKit.equal(
		ProfileSchema.migrate({ version = 3, active = "StoneWarden" }).active,
		nil,
		"a preview is no choice"
	)
	local a = ProfileSchema.migrate(ProfileSchema.serialize(old))
	local b = ProfileSchema.migrate(ProfileSchema.serialize(old))
	ProfileSchema.slot(a, "RimeWarden").xp = 700
	ProfileSchema.slot(a).stats.fastestWinMs = 41000
	ProfileSchema.slot(b).stats.fastestWinMs = 38000
	ProfileSchema.slot(b).stats.kos = 9
	ProfileSchema.slot(a).titles.IronWill = true
	b.active = "RimeWarden"
	local merged = ProfileSchema.merge(a, b)
	TestKit.equal(ProfileSchema.slot(merged, "RimeWarden").xp, 700, "a slot only one copy has")
	TestKit.equal(
		ProfileSchema.slot(merged, "InfernoBrawler").stats.fastestWinMs,
		38000,
		"the faster win"
	)
	TestKit.equal(ProfileSchema.slot(merged, "InfernoBrawler").stats.kos, 9)
	TestKit.truthy(
		ProfileSchema.slot(merged, "InfernoBrawler").titles.IronWill,
		"earned titles stay earned"
	)
	TestKit.equal(merged.active, "RimeWarden", "the newer choice")
	for _, junk in
		{
			5,
			"x",
			{ VoltHerald = 9 },
			{ VoltHerald = { xp = {}, worn = 1, stats = "no", runs = { a = -5 } } },
		} :: { any }
	do
		local safe = ProfileSchema.migrate({ version = 3, slots = junk })
		TestKit.equal(ProfileSchema.slot(safe, "VoltHerald").xp, 0)
	end
end

--------------------------------------------------------------------------------
-- Every class its own level
--------------------------------------------------------------------------------

-- A server with one player, who has this save; `last` is the newest profile they were told.
local function playing(stored: any?): (any, any, any, () -> any)
	local engine = running()
	engine.stores[STORE] = { player_1 = stored }
	local service = engine.server("ProfileService")
	service.start()
	local player = engine.join("A", Engine.roblox.Vector3.new(0, 3, 0))
	engine.advance(0.1)
	local told: any = nil
	return engine,
		service,
		player,
		function()
			for _, state in engine.take("ProfileChanged", player) do
				told = state
			end
			return told
		end
end

suite["XP goes to the class being played and to no other, and each is where it was when it is played again"] = function()
	local _, service, player, last = playing()
	-- what each class should have, kept beside the service
	local own = {}
	for _, class in FOUR do
		own[class] = 0
	end
	for i = 1, 160 do
		local class = FOUR[(i * 13 // 5) % 4 + 1] -- every class after every other, and some twice running
		service.setClass(player, class)
		local state = last()
		TestKit.equal(state.classId, class)
		TestKit.equal(state.xp, own[class], class .. " as it was left")
		TestKit.equal(state.level, LevelCurve.levelFor(own[class]))
		TestKit.equal(PlayerLevel.get(player), state.level, "what everybody sees")
		TestKit.equal(player:GetAttribute("ClassId"), class)
		TestKit.equal(state.into, LevelCurve.progress(own[class]).into, "the bar")
		local amount = i * 37 % 900 + 1
		own[class] += amount
		service.addXp(player, amount, "test")
		state = last()
		for id, slot in state.slots do
			TestKit.equal(slot.xp, own[id], id .. " after " .. class .. " earned " .. amount)
			TestKit.equal(slot.level, LevelCurve.levelFor(own[id]))
		end
	end
end

suite["a class never played stands at level 1 with nothing, whatever the others have"] = function()
	local _, service, player, last = playing()
	service.setClass(player, "InfernoBrawler")
	service.addXp(player, LevelCurve.totalFor(800), "test")
	TestKit.equal(PlayerLevel.get(player), 800)
	for _, class in { "VoltHerald", "RimeWarden", "DawnTemplar" } do
		service.setClass(player, class)
		local state = last()
		TestKit.equal(PlayerLevel.get(player), 1, class)
		TestKit.equal(state.level, 1)
		TestKit.equal(state.xp, 0)
		TestKit.equal(state.into, 0)
		TestKit.equal(state.needed, LevelCurve.stepAt(1))
		TestKit.equal(state.slots.InfernoBrawler.level, 800, "and the first keeps its own")
		TestKit.falsy(service.wear(player, "aura", "Eclipse"), "nothing the other's level opened")
	end
end

suite["four levels are saved, and are the same four after coming back"] = function()
	local engine, service, player = playing()
	local levels = { InfernoBrawler = 12, VoltHerald = 260, RimeWarden = 1, DawnTemplar = 77 }
	for class, level in levels do
		service.setClass(player, class)
		service.addXp(player, LevelCurve.totalFor(level), "test") -- nothing at all for level 1
	end
	service.setClass(player, "VoltHerald")
	engine.leave(player)
	engine.advance(1)
	local stored = engine.stores[STORE].player_1
	for class, level in levels do
		TestKit.equal(stored.slots[class].xp, LevelCurve.totalFor(level), class .. " in the store")
	end
	local _, again, back, last = playing(stored)
	TestKit.equal(last().classId, "VoltHerald", "the class they left as")
	TestKit.equal(PlayerLevel.get(back), 260)
	for class, level in levels do
		again.setClass(back, class)
		TestKit.equal(PlayerLevel.get(back), level, class .. " after coming back")
		TestKit.equal(last().xp, LevelCurve.totalFor(level))
	end
end

suite["an old save with one level gives it to the one class there was, and to no other"] = function()
	local saves: { [string]: any } = {
		["level"] = { level = 42 },
		["Level"] = { Level = 42, xp = 0 },
		["PlayerLevel"] = { PlayerLevel = 42 },
		["version 1"] = { version = 1, xp = LevelCurve.totalFor(42) },
		["version 2"] = { version = 2, xp = LevelCurve.totalFor(42), treasures = { a = true } },
	}
	for name, save in saves do
		local profile = ProfileSchema.migrate(save)
		local count = 0
		for _ in profile.slots do
			count += 1
		end
		TestKit.equal(count, 1, name .. ": one class has a save")
		-- through the game: switch to each other class, leave, and come back
		local engine, service, player, last = playing(save)
		TestKit.equal(PlayerLevel.get(player), 42, name)
		for _, class in { "VoltHerald", "RimeWarden", "DawnTemplar" } do
			service.setClass(player, class)
			TestKit.equal(PlayerLevel.get(player), 1, name .. ", as " .. class)
			TestKit.equal(last().xp, 0)
		end
		engine.leave(player)
		engine.advance(1)
		local slots = engine.stores[STORE].player_1.slots
		TestKit.equal(LevelCurve.levelFor(slots.InfernoBrawler.xp), 42, name .. ", stored")
		for _, class in { "VoltHerald", "RimeWarden", "DawnTemplar" } do
			TestKit.equal(slots[class].xp, 0, name .. ", stored as " .. class)
		end
	end
	-- a save that has classes keeps to them, whatever else lies beside
	local mixed = ProfileSchema.migrate({
		version = 4,
		level = 900,
		xp = 1e6,
		active = "RimeWarden",
		slots = { VoltHerald = { xp = 50 } },
	})
	TestKit.equal(mixed.slots.VoltHerald.xp, 50)
	TestKit.equal(mixed.slots.InfernoBrawler, nil)
	TestKit.equal(ProfileSchema.slot(mixed).xp, 0, "the Warden was never played")
end

suite["what is earned while the save is read goes to the class it turns out to be, on top of what that has"] = function()
	local engine = running()
	engine.stores[STORE] = {
		player_1 = { version = 4, active = "VoltHerald", slots = { VoltHerald = { xp = 500 } } },
	}
	engine.storeFails = 1 -- the first try fails: it takes a while
	local service = engine.server("ProfileService")
	service.start()
	local player = engine.join("A", Engine.roblox.Vector3.new(0, 3, 0))
	TestKit.falsy(service.isLoaded(player))
	service.addXp(player, 75, "knockout")
	service.addXp(player, 25, "knockout")
	engine.advance(20)
	local states = engine.take("ProfileChanged", player)
	local state = states[#states]
	TestKit.equal(state.xp, 600)
	TestKit.equal(state.slots.InfernoBrawler, nil, "nobody played that class")
	engine.leave(player)
	engine.advance(1)
	local slots = engine.stores[STORE].player_1.slots
	TestKit.equal(slots.VoltHerald.xp, 600)
	TestKit.equal(slots.InfernoBrawler, nil)
end

suite["a rank is read from a class's own level: every step of every class, and two classes of one player"] = function()
	for _, class in FOUR do
		local ladder = Ranks.LADDERS[class]
		for i, entry in ladder do
			TestKit.equal(Ranks.forLevel(entry.minLevel, class), entry.rank, class .. " " .. i)
			if i > 1 then
				local below = Ranks.forLevel(entry.minLevel - 1, class)
				TestKit.equal(below, ladder[i - 1].rank, class .. " just below " .. i)
			end
			for _, other in FOUR do
				if other ~= class then
					local theirs = Ranks.forLevel(entry.minLevel, other)
					TestKit.truthy(theirs.title ~= entry.rank.title, "titles of its own")
					TestKit.equal(theirs.tag, entry.rank.tag, "at the same steps")
				end
			end
		end
	end
	local _, service, player = playing()
	local function rank(): string
		return Ranks.forLevel(PlayerLevel.get(player), player:GetAttribute("ClassId")).title
	end
	service.setClass(player, "VoltHerald")
	service.addXp(player, LevelCurve.totalFor(100), "test")
	TestKit.equal(rank(), "Thunder Champion")
	service.setClass(player, "RimeWarden")
	TestKit.equal(rank(), "First Frost")
	service.setClass(player, "VoltHerald")
	TestKit.equal(rank(), "Thunder Champion")
end

suite["a previewed level is of the class it was asked for, opens nothing for another, and is not saved"] = function()
	local engine, service, player, last = playing()
	service.setClass(player, "VoltHerald")
	service.previewLevel(player, 900)
	TestKit.equal(PlayerLevel.get(player), 900)
	service.setClass(player, "RimeWarden")
	TestKit.equal(PlayerLevel.get(player), 1, "the Warden's own")
	local state = last()
	TestKit.equal(state.slots.VoltHerald.level, 900, "the picker shows what playing it would")
	TestKit.equal(state.slots.RimeWarden.level, 1)
	TestKit.falsy(service.wear(player, "aura", "Eclipse"))
	service.setClass(player, "VoltHerald")
	TestKit.equal(PlayerLevel.get(player), 900, "still previewed")
	service.previewLevel(player, nil)
	TestKit.equal(PlayerLevel.get(player), 1, "and over")
	engine.leave(player)
	engine.advance(1)
	TestKit.equal(engine.stores[STORE].player_1.slots.VoltHerald.xp, 0)
end

suite["on the screen: the sheet, the picker and the light of a level follow the class, in Studio too"] = function()
	for _, studio in { false, true } do
		local g = Play.boot({ raw = true, studio = studio })
		Play.start(g)
		local engine, player = g.engine, g.player
		local service = engine.server("ProfileService")
		local sheet = Play.find(player.screen, "LevelSheet")
		TestKit.equal(PlayerLevel.get(player), 1, "PLAY gives nobody a level")
		-- The light of a level gained: its pillars, taller than a house, where the fighter stands. Not everything that is drawn:
		-- a fighter at rest has sparks of its own now and then, in the same pool.
		local function pillars(): number
			local folder = engine.workspace:FindFirstChild("ElementalFxParts")
			local count = 0
			for _, part in if folder then folder:GetChildren() else {} do
				local off = part.CFrame.Position - player.root.Position
				local beside = (off * Engine.roblox.Vector3.new(1, 0, 1)).Magnitude < 1
				count += if part.Transparency < 1 and part.Size.X > 20 and beside then 1 else 0
			end
			return count
		end
		-- none in the seconds after something, at whatever moment one looks
		local function dark(seconds: number, why: string)
			for _ = 1, seconds * 10 do
				engine.advance(0.1)
				TestKit.equal(pillars(), 0, why)
			end
		end
		local function shown(level: string, share: string, class: string)
			TestKit.equal(Play.find(sheet, "Level").Text, level, class)
			TestKit.equal(Play.find(sheet, "Onward").Text, share, class)
		end
		service.setClass(player, "VoltHerald")
		engine.advance(1)
		service.addXp(player, LevelCurve.totalFor(60) + LevelCurve.stepAt(60) // 2, "test")
		engine.advance(0.1)
		TestKit.equal(pillars(), 2, "60 levels gained are seen")
		engine.advance(12)
		shown("60", "50%", "Volt")
		service.setClass(player, "RimeWarden")
		engine.advance(0.1)
		shown("1", "0%", "Rime")
		dark(3, "a switch to a lower level")
		service.setClass(player, "VoltHerald")
		engine.advance(0.1)
		shown("60", "50%", "Volt again")
		TestKit.equal(pillars(), 0, "a switch is no level gained")
		dark(3, "nor is it one a little later")
		service.addXp(player, LevelCurve.stepAt(60), "test")
		engine.advance(0.1)
		TestKit.equal(pillars(), 2, "a level gained is seen")
		-- two classes at one level: the next step of either is still a step
		service.setClass(player, "DawnTemplar")
		service.addXp(player, LevelCurve.totalFor(61), "test")
		engine.advance(12)
		service.setClass(player, "VoltHerald")
		dark(3, "a switch between equals")
		service.addXp(player, LevelCurve.stepAt(61), "test")
		engine.advance(0.1)
		TestKit.equal(pillars(), 2, "after a switch between equals")
	end
end

suite["the picker says a level for all four: one never played is at 1"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine, player = g.engine, g.player
	engine.server("ProfileService").setClass(player, "VoltHerald")
	engine.server("ProfileService").addXp(player, LevelCurve.totalFor(33), "test")
	engine.advance(12)
	Play.tap(engine, "J")
	engine.advance(0.5)
	local levels = {}
	for _, item in player.screen:GetDescendants() do
		if item.Name == "Level" and item:IsA("TextLabel") and string.match(item.Text, "^LV %d") then
			table.insert(levels, item.Text)
		end
	end
	table.sort(levels)
	TestKit.equal(table.concat(levels, ", "), "LV 1, LV 1, LV 1, LV 33")
end

suite["a run belongs to the class that made it: parries, and duels won in a row"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine, player = g.engine, g.player
	local service = engine.server("ProfileService")
	service.setClass(player, "VoltHerald")
	player:SetAttribute("Streak", 4)
	service.addXp(player, 10, "test")
	TestKit.equal(player:GetAttribute("Streak"), 4, "the same class goes on")
	service.setClass(player, "RimeWarden")
	TestKit.equal(player:GetAttribute("Streak"), 0)
end

return suite
