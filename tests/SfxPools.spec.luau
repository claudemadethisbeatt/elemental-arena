--!strict
local fs = require("@lune/fs")

local AssetManifest = require("../src/client/Config/AssetManifest")
local AwakeningScore = require("../src/client/Audio/AwakeningScore")
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local SfxConfig = require("../src/client/Audio/SfxConfig")
local SfxEngine = require("../src/client/Audio/SfxEngine")
local Style = require("../src/shared/Config/Style")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["every pool belongs to a real cue, and every id in it is a valid, non-zero asset id"] = function()
	local count = 0
	for cue, pool in SfxConfig.POOLS do
		count += 1
		TestKit.truthy(SfxConfig.SOUNDS[cue] ~= nil, cue .. " is not a cue")
		TestKit.truthy(
			AssetManifest.isValidAssetId(pool.primary) and pool.primary ~= "",
			cue .. " primary"
		)
		for _, id in pool.alternates do
			TestKit.truthy(
				AssetManifest.isValidAssetId(id) and id ~= "",
				cue .. " alternate " .. id
			)
		end
		TestKit.truthy(pool.primaryChance >= 0 and pool.primaryChance <= 1, cue .. " chance")
		TestKit.truthy(table.isfrozen(pool) and table.isfrozen(pool.alternates), cue .. " frozen")
	end
	TestKit.truthy(count >= 10, "all the reported groups are wired")
end

suite["the reported primaries are the ones the human named, and a pool has no duplicate ids"] = function()
	TestKit.equal(SfxConfig.POOLS.SkyDropImpact.primary, "rbxassetid://110601055482559")
	TestKit.equal(SfxConfig.POOLS.AwakeningActivate.primary, "rbxassetid://111534933257180")
	TestKit.equal(SfxConfig.POOLS.BlockParry.primary, "rbxassetid://109675024264804")
	TestKit.equal(#SfxConfig.POOLS.SkyDropImpact.alternates, 6)
	TestKit.equal(#SfxConfig.POOLS.BlockParry.alternates, 5)
	for cue, pool in SfxConfig.POOLS do
		local seen: { [string]: boolean } = { [pool.primary] = true }
		for _, id in pool.alternates do
			TestKit.falsy(seen[id], cue .. " lists " .. id .. " twice")
			seen[id] = true
		end
	end
end

suite["the cues themselves stay empty: the pools bind the ids at run time, and a cue's own id wins"] = function()
	for cue in SfxConfig.POOLS do
		TestKit.equal(SfxConfig.SOUNDS[cue].soundId, "", cue .. " keeps the empty default")
		TestKit.equal(AssetManifest.SOUNDS[cue] or "", "", cue .. " manifest stays empty")
	end
end

suite["pickFromPool plays the primary on a low roll and spreads over the alternates otherwise"] = function()
	local pool = SfxConfig.POOLS.SkyDropImpact
	TestKit.equal(SfxConfig.pickFromPool(pool, 0, 0.9), pool.primary)
	TestKit.equal(SfxConfig.pickFromPool(pool, pool.primaryChance - 0.01, 0.9), pool.primary)
	TestKit.equal(SfxConfig.pickFromPool(pool, pool.primaryChance, 0), pool.alternates[1])
	TestKit.equal(SfxConfig.pickFromPool(pool, 0.99, 0.999999), pool.alternates[#pool.alternates])
	TestKit.equal(SfxConfig.pickFromPool(pool, 0 / 0, 0.5), pool.primary, "NaN roll is the primary")
	local lone = { primary = "rbxassetid://5", alternates = {}, primaryChance = 0.5 }
	TestKit.equal(SfxConfig.pickFromPool(lone, 0.99, 0.5), lone.primary, "no alternates")
end

suite["the engine picks from the pool per play, returns it without storing it, and a bound id wins"] = function()
	local engine = SfxEngine.new()
	local pool = SfxConfig.POOLS.SkyDropImpact
	local primary = SfxEngine.acquire(engine, "SkyDropImpact", 1, 0, 0, 0, 0)
	TestKit.truthy(primary.accepted, "a pooled cue plays with no SoundId of its own")
	TestKit.equal(primary.soundId, pool.primary)
	local alternate = SfxEngine.acquire(engine, "SkyDropImpact", 2, 0, 0, 0.99, 0)
	TestKit.equal(alternate.soundId, pool.alternates[1], "a high roll plays an alternate")
	TestKit.equal(primary.soundId, pool.primary, "the first play keeps the id it started with")
	TestKit.equal(engine.overrides.SkyDropImpact, nil, "the pick is never stored as an override")
	local none = SfxEngine.acquire(engine, "SkyDropImpact", 3, 0, 0, 0 / 0, 0 / 0)
	TestKit.equal(none.soundId, pool.primary, "a roll that is not a number is the primary")

	SfxEngine.applyManifest(engine, { SkyDropImpact = "rbxassetid://424242" })
	local bound = SfxEngine.acquire(engine, "SkyDropImpact", 4, 0, 0, 0.99, 0.5)
	TestKit.equal(bound.soundId, "rbxassetid://424242", "a bound id beats the pool")
	-- a cue emptied on purpose stays silent, pool or not
	SfxEngine.applyManifest(engine, { MusicExplore = "" })
	TestKit.equal(SfxEngine.acquire(engine, "MusicExplore", 5, 0, 0, 0, 0).reason, "missing_id")
end

suite["a full house keeps louder sounds: a quieter cue is skipped, an equal or louder one takes the oldest slot"] = function()
	local engine = SfxEngine.new()
	-- no cue and no category fills the house alone, so it takes several of each
	local keys = {}
	for key, entry in SfxConfig.SOUNDS do
		if entry.priority >= 9 and entry.category ~= "UI" and SfxConfig.SCORES[key] == nil then
			table.insert(keys, key)
		end
	end
	table.sort(keys)
	local of: { [string]: number } = {}
	for i, key in keys do
		local category = SfxConfig.SOUNDS[key].category
		local family, limit = SfxConfig.familyOf(key)
		if family and limit then
			family = "family " .. family
			if (of[family] or 0) >= limit.most then
				continue
			end
			of[family] = (of[family] or 0) + 1
		end
		if
			#engine.voices < SfxConfig.MAX_ACTIVE_VOICES
			and (of[category] or 0) < SfxConfig.CATEGORY_MOST[category]
		then
			local played = SfxEngine.acquire(engine, key, i, 0, 0, 0, 0)
			TestKit.truthy(played.accepted and not played.evictedVoiceId, key)
			of[category] = (of[category] or 0) + 1
		end
	end
	TestKit.equal(#engine.voices, SfxConfig.MAX_ACTIVE_VOICES, "a full house")
	local quiet = SfxEngine.acquire(engine, "UiClick", 100, 0, 0)
	TestKit.falsy(quiet.accepted, "a click does not cut an impact off")
	TestKit.equal(quiet.reason, "voice_cap")
	TestKit.equal(quiet.evictedVoiceId, nil)
	TestKit.equal(#engine.voices, SfxConfig.MAX_ACTIVE_VOICES)
	-- a clash, louder than all of them: the least important, oldest blow goes
	local first: SfxEngine.VoiceRecord? = nil
	for _, voice in engine.voices do
		if
			voice.category == "Combat"
			and (
				first == nil
				or voice.priority < first.priority
				or (voice.priority == first.priority and voice.startedAt < first.startedAt)
			)
		then
			first = voice
		end
	end
	local loud = SfxEngine.acquire(engine, "KoImpact", 1001, 0, 0, 0, 0)
	TestKit.truthy(loud.accepted and first, "a louder cue takes a slot")
	TestKit.equal(loud.evictedVoiceId, (first :: SfxEngine.VoiceRecord).id)
	TestKit.equal(#engine.voices, SfxConfig.MAX_ACTIVE_VOICES)
end

suite["hard caps: no cue and no category ever sounds more often than it may, and the oldest makes way"] = function()
	local engine = SfxEngine.new()
	local ids = {}
	for i = 1, 8 do
		local played = SfxEngine.acquire(engine, "FireImpact", i, 0, 0, 0, 0)
		TestKit.truthy(played.accepted, "the newest is always heard")
		ids[i] = (played.voice :: SfxEngine.VoiceRecord).id
		TestKit.equal(
			played.evictedVoiceId,
			ids[i - SfxConfig.mostOf("FireImpact")],
			"oldest first"
		)
	end
	-- everything the game has, over and over, faster than any of it ends
	engine = SfxEngine.new()
	local at = 0
	for _ = 1, 4 do
		for key in SfxConfig.SOUNDS do
			at += 0.05
			SfxEngine.acquire(engine, key, at, 0, 0, 0, 0)
			local cues: { [string]: number }, kinds: { [string]: number } = {}, {}
			for _, voice in engine.voices do
				cues[voice.key] = (cues[voice.key] or 0) + 1
				kinds[voice.category] = (kinds[voice.category] or 0) + 1
				TestKit.truthy(cues[voice.key] <= SfxConfig.mostOf(voice.key), voice.key)
				TestKit.truthy(
					kinds[voice.category] <= SfxConfig.CATEGORY_MOST[voice.category],
					voice.category
				)
			end
			TestKit.truthy(#engine.voices <= SfxConfig.MAX_ACTIVE_VOICES, "in all")
		end
	end
	-- a voice that takes over from another ends that one and no other, however quiet it is
	engine = SfxEngine.new()
	local sprint = SfxEngine.acquire(engine, "SprintStep", 1, 0, 0, 0, 0)
	local walk = SfxEngine.acquire(
		engine,
		"Footstep",
		1.1,
		0,
		0,
		0,
		0,
		{ replaces = (sprint.voice :: SfxEngine.VoiceRecord).id }
	)
	TestKit.equal(walk.evictedVoiceId, (sprint.voice :: SfxEngine.VoiceRecord).id)
	TestKit.equal(#engine.voices, 1)
end

suite["a duck lifts by the clock: step() puts every voice back at its own volume"] = function()
	local engine = SfxEngine.new()
	SfxEngine.applyManifest(engine, { FireCast = "rbxassetid://1000003" })
	local quiet = SfxEngine.acquire(engine, "FireCast", 1, 0, 0)
	local impact = SfxEngine.acquire(engine, "SkyDropImpact", 1.05, 0, 0, 0, 0)
	TestKit.truthy(quiet.accepted and impact.accepted, "both play")
	local voice = quiet.voice :: SfxEngine.VoiceRecord
	local duck = SfxConfig.SOUNDS.SkyDropImpact.duckFactor :: number
	TestKit.truthy(duck >= 0.6, "an impact leaves most of the fight audible")
	TestKit.truthy(math.abs(voice.effectiveVolume - voice.baseVolume * duck) < 1e-6, "ducked")
	SfxEngine.step(engine, 1.05 + (SfxConfig.SOUNDS.SkyDropImpact.duckSeconds :: number) + 0.01)
	TestKit.equal(voice.effectiveVolume, voice.baseVolume)
end

local function cuesCalledByName(): { [string]: string }
	local found: { [string]: string } = {}
	local function walk(dir: string)
		for _, name in fs.readDir(dir) do
			local path = dir .. "/" .. name
			if fs.isDir(path) then
				walk(path)
			elseif string.sub(name, -5) == ".luau" then
				local source = fs.readFile(path)
				for _, call in { "play", "playAtPosition", "stopCue" } do
					for cue in string.gmatch(source, "SfxController%." .. call .. '%("(%w+)"') do
						found[cue] = path
					end
				end
			end
		end
	end
	walk("src/client")
	return found
end

suite["every style sound that names a cue names one that exists, and none carries an id nobody reported"] = function()
	local named = 0
	for key, def in Style.profile.sounds do
		TestKit.equal(def.id, nil, key .. " has an id nobody reported")
		if def.cue ~= nil then
			named += 1
			TestKit.truthy(
				SfxConfig.SOUNDS[def.cue] ~= nil,
				key .. " names an unknown cue " .. def.cue
			)
		end
	end
	TestKit.truthy(named > 0, "the style hands its sounds to the cues")
end

suite["every cue the client names in a call exists, so a typo cannot be a silent cue"] = function()
	local called = cuesCalledByName()
	TestKit.truthy(next(called) ~= nil, "found no SfxController calls to check")
	for cue, path in called do
		TestKit.truthy(SfxConfig.SOUNDS[cue] ~= nil, path .. " plays an unknown cue: " .. cue)
	end
end

suite["the four Awakenings: each its own recordings or its own pitch, colour, pace and length"] = function()
	local FAMILIES = SfxConfig.RECORDINGS
	local cues = {
		onset = { "AwakeningActivate", "VoltAwaken", "RimeAwaken", "DawnAwaken" },
		release = { "UltRumble", "VoltUlt", "RimeUlt", "DawnUlt" },
	}
	for moment, four in cues do
		for i, cue in four do
			local score = AwakeningScore.OF[cue]
			TestKit.truthy(score and SfxConfig.SOUNDS[cue], cue .. " has a score")
			local struck = false
			for _, layer in score.layers do
				TestKit.truthy(FAMILIES[layer.from][layer.take], cue .. ": a take that exists")
				TestKit.truthy(layer.pitch >= 0.25 and layer.pitch <= 4, cue .. " pitch")
				TestKit.truthy(layer.volume > 0 and layer.volume <= 1, cue .. " volume")
				TestKit.truthy((layer.buzz or 1) <= 20, cue .. ": the engine trembles no faster")
				struck = struck or (layer.waitMs == nil and layer.swellMs == nil)
			end
			TestKit.truthy(struck, cue .. " is heard in the frame it is asked for")
			for k = i + 1, 4 do
				local other = AwakeningScore.OF[four[k]]
				for _, one in score.layers do
					for _, two in other.layers do
						local ratio = one.pitch / two.pitch
						TestKit.truthy(
							one.from ~= two.from
								or one.take ~= two.take
								or ratio > 1.3
								or ratio < 1 / 1.3,
							string.format("%s: %s and %s share a sound", moment, cue, four[k])
						)
					end
				end
				TestKit.truthy(
					math.abs(score.low - other.low) + math.abs(score.high - other.high) >= 8
						or (score.room == nil) ~= (other.room == nil),
					cue .. " and " .. four[k] .. " have one colour"
				)
			end
		end
	end
	-- the characters they were given
	local of = AwakeningScore.OF
	TestKit.truthy(of.AwakeningActivate.low > 0 and of.VoltAwaken.low < 0, "deep, and not")
	TestKit.truthy(of.RimeAwaken.room and not of.DawnAwaken.room, "only ice stands in a room")
	local cracks = 0
	for _, layer in of.VoltAwaken.layers do
		cracks += if layer.from == "Clang" then 1 else 0
	end
	TestKit.equal(cracks, 3, "lightning stutters")
	TestKit.truthy(
		AwakeningScore.length(of.VoltAwaken) < AwakeningScore.length(of.DawnAwaken) / 2,
		"and is over while the chord still opens"
	)
end

suite["the Awakenings are full, not hollow: no copies, no slapback, no wash, no extremes, one voice in front"] = function()
	-- how loud a layer is `at` ms after the cue
	local function level(layer: AwakeningScore.Layer, at: number): number
		local own = at - (layer.waitMs or 0)
		local swell, hold = layer.swellMs or 0, layer.holdMs or 0
		if own < 0 or own >= swell + hold + layer.decayMs then
			return 0
		elseif own < swell then
			return layer.volume * own / swell
		elseif own <= swell + hold then
			return layer.volume
		end
		return layer.volume * (1 - (own - swell - hold) / layer.decayMs)
	end
	for cue, score in AwakeningScore.OF do
		TestKit.truthy(#score.layers <= 4, cue .. " is " .. #score.layers .. " recordings")
		local seen: { [string]: boolean } = {}
		local strikes: { number } = {}
		for _, layer in score.layers do
			local recording = layer.from .. layer.take
			TestKit.falsy(seen[recording], cue .. " plays " .. recording .. " against itself")
			seen[recording] = true
			TestKit.truthy(
				layer.pitch >= 0.6 and layer.pitch <= 2.5,
				cue .. " pitch " .. layer.pitch
			)
			TestKit.truthy((layer.to or 1) >= 0.6 and (layer.to or 1) <= 2.5, cue .. " to")
			if layer.swellMs == nil then
				table.insert(strikes, layer.waitMs or 0)
			end
		end
		table.sort(strikes)
		for i = 2, #strikes do
			local gap = strikes[i] - strikes[i - 1]
			TestKit.truthy(gap == 0 or gap >= 120, cue .. ": a blow and its echo, " .. gap .. " ms")
		end
		for _, gain in { score.low, score.mid, score.high } do
			TestKit.truthy(math.abs(gain) <= 8, cue .. " is bent by " .. gain .. " dB")
		end
		local room = score.room
		TestKit.truthy(room == nil or (room.seconds <= 2 and room.wet <= -10), cue .. " drowns")
		-- gain staging: never past what the bus carries, never a hole while it lasts, and at the start one leads
		local length = AwakeningScore.length(score)
		for at = 0, length - 400, 20 do
			local sum = 0
			for _, layer in score.layers do
				sum += level(layer, at)
			end
			TestKit.truthy(sum <= 2, string.format("%s: %.2f at %d ms", cue, sum, at))
			TestKit.truthy(sum >= 0.1, string.format("%s: a hole at %d ms", cue, at))
		end
		TestKit.truthy(level(score.layers[1], 0) >= 0.7, cue .. " opens at once")
	end
	-- the onset is over before the power lets go, and that before the way of moving begins with a loop of its own
	local rules = require("../src/shared/UltRules")
	for _, cue in { "AwakeningActivate", "VoltAwaken", "RimeAwaken", "DawnAwaken" } do
		TestKit.truthy(
			AwakeningScore.length(AwakeningScore.OF[cue]) < rules.CHARGE_SECONDS * 1000,
			cue
		)
	end
	for _, cue in { "UltRumble", "VoltUlt", "RimeUlt", "DawnUlt" } do
		TestKit.truthy(
			AwakeningScore.length(AwakeningScore.OF[cue])
				< (rules.CUTSCENE_SECONDS - rules.CHARGE_SECONDS) * 1000,
			cue
		)
	end
end

suite["every recording is loaded ahead, once, the Awakenings' first, and a bound id among them"] = function()
	local ids = SfxConfig.recordings({ UiClick = "rbxassetid://424242" })
	local place: { [string]: number } = {}
	for i, id in ids do
		TestKit.equal(place[id], nil, id .. " twice")
		place[id] = i
	end
	TestKit.truthy(place["rbxassetid://424242"], "what a cue was given")
	local last = 0
	for _, score in AwakeningScore.OF do
		for _, layer in score.layers do
			last = math.max(last, place[SfxConfig.RECORDINGS[layer.from][layer.take]])
		end
	end
	TestKit.truthy(last <= 20, "the Awakenings' are among the first: " .. last)
	for cue, pool in SfxConfig.POOLS do
		TestKit.truthy(place[pool.primary], cue)
		for _, id in pool.alternates do
			TestKit.truthy(place[id], cue .. " " .. id)
		end
	end
end

-- A fighter left in peace makes a small sound of its own at moments nobody can foretell. Where a test ends in silence, that
-- one is off: what is counted is then what the test itself has played.
local function noIdleVoice(engine: any)
	engine.client("Vfx/IdleFx").clearAll()
end

suite["a Sound that is loaded is used again, clean, and a fade of its last life does not follow it"] = function()
	local g = Play.watched()
	Play.start(g)
	noIdleVoice(g.engine)
	local engine = g.engine
	local pool = engine.client("Audio/VoicePool")
	local controller = engine.client("Audio/SfxController")
	TestKit.truthy(pool.state().done and pool.state().ready >= 35, "warm: " .. pool.state().ready)
	local service = engine.game:GetService("SoundService")
	local function sounds(): number
		local n = 0
		for _, item in service:GetDescendants() do
			n += if item:IsA("Sound") then 1 else 0
		end
		return n
	end
	engine.advance(8)
	local before = sounds()
	for _ = 1, 60 do
		controller.play("UiClick")
		controller.play("HitConfirm")
		engine.advance(0.3)
	end
	engine.advance(4)
	TestKit.truthy(sounds() <= before + 20, "sixty clicks later: " .. before .. " to " .. sounds())
	-- a score takes its layers from it and gives them back, with nothing left on them
	controller.play("VoltAwaken")
	engine.advance(0.1)
	TestKit.truthy(
		service:FindFirstChildWhichIsA("TremoloSoundEffect", true),
		"the buzz is on while it plays"
	)
	engine.advance(6)
	TestKit.equal(service:FindFirstChildWhichIsA("TremoloSoundEffect", true), nil)
	for _, item in service:GetDescendants() do
		if item:IsA("Sound") and item.Name == "Idle" then
			TestKit.falsy(item.IsPlaying or item.Looped, "idle, and still going")
			TestKit.equal(#item:GetChildren(), 0)
		end
	end
	TestKit.equal(controller.getActiveVoiceCount(), 0)
	TestKit.equal(pool.lent(), 0, "every Sound is back")
end

-- The Sounds of this name that play now, anywhere.
local function playing(engine: any, name: string): { any }
	local list = {}
	for _, root in { engine.workspace, engine.game:GetService("SoundService") } do
		for _, item in root:GetDescendants() do
			if item:IsA("Sound") and item.Name == name and item.IsPlaying and item.Volume > 0 then
				table.insert(list, item)
			end
		end
	end
	return list
end

suite["asked for again, a sound of a fighter's starts over: the old one goes, and a refused one ends nothing"] = function()
	local g = Play.watched()
	Play.start(g)
	noIdleVoice(g.engine)
	local engine, me = g.engine, g.player.Character
	local controller, pool = engine.client("Audio/SfxController"), engine.client("Audio/VoicePool")
	engine.advance(8)
	for i = 1, 12 do
		TestKit.truthy(controller.at(me, nil, "GuardBreak"), "heard " .. i)
		engine.advance(0.1)
		TestKit.truthy(#playing(engine, "GuardBreak") <= 1, "one of them")
	end
	-- the same cue in the same frame is dropped, and what sounds goes on sounding
	engine.advance(2)
	controller.at(me, nil, "GuardBreak", { channel = "guard" })
	TestKit.falsy(controller.at(me, nil, "GuardBreak", { channel = "guard" }))
	TestKit.equal(#playing(engine, "GuardBreak"), 1)
	TestKit.truthy(controller.holds("guard", me))
	-- what was put off for a voice that is gone does nothing to the next one in its slot
	engine.advance(2)
	controller.at(me, nil, "GuardBreak", { channel = "guard" }) -- its trim is due in 0.7 s
	engine.advance(0.6)
	controller.at(me, nil, "GuardBreak", { channel = "guard" })
	engine.advance(0.2)
	TestKit.truthy(controller.holds("guard", me), "the trim of the first does not cut the second")
	engine.advance(1)
	TestKit.falsy(controller.holds("guard", me), "its own does")
	-- two fighters are two slots
	local other = Play.join(engine, "Other", Engine.roblox.Vector3.new(6, 3, 6)).Character
	engine.advance(4)
	controller.at(me, nil, "GuardBreak")
	engine.advance(0.05)
	controller.at(other, nil, "GuardBreak")
	TestKit.equal(#playing(engine, "GuardBreak"), 2)
	-- a recording that runs on and on is ended all the same
	engine.advance(2)
	controller.at(me, nil, "SkyDropImpact")
	engine.advance(9)
	TestKit.equal(#playing(engine, "SkyDropImpact"), 0)
	TestKit.equal(controller.getActiveVoiceCount(), 0)
	TestKit.equal(pool.lent(), 0)
end

suite["what a fighter made goes with the body: what hangs on it, what it left behind, what it held"] = function()
	local g = Play.watched()
	Play.start(g)
	noIdleVoice(g.engine)
	local engine = g.engine
	local controller, pool = engine.client("Audio/SfxController"), engine.client("Audio/VoicePool")
	local guest = Play.join(engine, "Guest", Engine.roblox.Vector3.new(6, 3, 6))
	engine.advance(8)
	local body = guest.Character
	local at = body.HumanoidRootPart.Position
	local loops = controller.getLoopCount()
	controller.at(body, nil, "DashBurst")
	controller.playAtPosition("UltRumble", at, { owner = body, channel = "awakening" })
	local held = controller.loop(body, "Root", "UltFlight")
	TestKit.equal(controller.getLoopCount(), loops + 1)
	-- a second one on the same point takes the first one's place, and the first one's stop comes too late to matter
	local again = controller.loop(body, "Root", "UltFlight")
	TestKit.equal(controller.getLoopCount(), loops + 1)
	held.stop(0.1)
	engine.advance(0.2)
	TestKit.truthy(again.sound.IsPlaying, "the new one goes on")
	engine.leave(guest)
	engine.advance(0.3)
	TestKit.equal(#playing(engine, "UltRumble"), 0, "the rumble it left in the ground")
	TestKit.equal(controller.getLoopCount(), loops)
	TestKit.falsy(controller.holds("awakening", body))
	engine.advance(4)
	TestKit.equal(pool.lent(), 0)
	-- an effect that comes late, for somebody who has left, holds nothing
	local gone = Engine.roblox.Instance.new("Model")
	controller.playAtPosition("ImpactBass", at, { owner = gone, channel = "late" })
	TestKit.falsy(controller.holds("late", gone))
	engine.client("Audio/AwakeningVoice").release(gone, "UltRumble", at)
	TestKit.equal(#playing(engine, "UltRumble"), 0, "nobody is there to let go")
	-- and there is an end to how many are held
	local parts = {}
	for i = 1, SfxConfig.LOOPS_MOST + 6 do
		local part = Engine.roblox.Instance.new("Part")
		part.Parent = engine.workspace
		parts[i] = part
		controller.loopOn(part, "WayHum")
		TestKit.truthy(controller.getLoopCount() <= SfxConfig.LOOPS_MOST)
	end
	controller.stop()
	TestKit.equal(controller.getLoopCount(), 0, "stop is all of it")
	TestKit.equal(controller.getActiveVoiceCount(), 0)
end

suite["an Awakening is one voice to a fighter, and ends with it: broken, fallen, over"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine, me = g.engine, g.player.Character
	local voice = engine.client("Audio/AwakeningVoice")
	local presentation = require("../src/shared/Presentation")
	engine.advance(8)
	local ground = me.HumanoidRootPart.Position
	-- the release takes over from the onset
	voice.on(me)
	TestKit.truthy(#playing(engine, "AwakeningActivate") > 0)
	engine.advance(1)
	voice.release(me, "UltRumble", ground)
	engine.advance(0.3)
	TestKit.equal(#playing(engine, "AwakeningActivate"), 0, "no onset under the release")
	TestKit.truthy(#playing(engine, "UltRumble") > 0)
	-- the Awakening ends early
	me:SetAttribute(presentation.awakeningUntilAttribute(), engine.now() + 5)
	engine.advance(0.05)
	TestKit.truthy(voice.sounding(me), "it goes on while the Awakening does")
	me:SetAttribute(presentation.awakeningUntilAttribute(), nil)
	engine.advance(0.3)
	TestKit.equal(#playing(engine, "UltRumble"), 0)
	TestKit.falsy(voice.sounding(me))
	-- a cast that is broken before the server has said yes
	voice.press(me)
	TestKit.truthy(voice.sounding(me))
	me:SetAttribute("CombatState", "Stunned")
	engine.advance(0.02)
	TestKit.falsy(voice.sounding(me))
	engine.advance(0.1)
	-- pressed again soon: the answer the first one waited for must not end the second
	voice.press(me)
	voice.on(me)
	engine.advance(1.6)
	TestKit.truthy(voice.sounding(me), "confirmed, and still there")
	me:SetAttribute("CombatState", "Dead")
	engine.advance(0.02)
	TestKit.falsy(voice.sounding(me), "fallen")
end

suite["a Sound lent again plays its new voice to the end, whenever the old one would have been over"] = function()
	local g = Play.watched()
	Play.start(g)
	noIdleVoice(g.engine)
	local engine, me = g.engine, g.player.Character
	local controller = engine.client("Audio/SfxController")
	engine.advance(8)
	local breath = SfxConfig.RECORDINGS.Breath[1]
	controller.applyManifest({ RushCast = breath, RoarCast = breath })
	TestKit.truthy(controller.at(me, nil, "RushCast"))
	local lent = playing(engine, "RushCast")[1]
	engine.advance(1)
	controller.stopCue("RushCast", 0)
	TestKit.truthy(controller.at(me, nil, "RoarCast"))
	TestKit.equal(playing(engine, "RoarCast")[1], lent, "the same Sound, lent again")
	engine.advance(1) -- past the end of the voice that was stopped
	TestKit.equal(#playing(engine, "RoarCast"), 1, "the first voice's end is not the second's")
	engine.advance(1)
	TestKit.equal(#playing(engine, "RoarCast"), 0, "its own is")
end

suite["a cast that is broken takes its breath back"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine, me = g.engine, g.player.Character
	local controller = engine.client("Audio/SfxController")
	local sounds = engine.client("Feedback/Sounds")
	engine.advance(8)
	controller.at(me, nil, "RoarCast")
	engine.advance(0.1)
	TestKit.equal(#playing(engine, "RoarCast"), 1)
	sounds.onEvent(
		require("../src/shared/Presentation").interrupted(g.player.UserId, "InfernalRoar")
	)
	engine.advance(0.1)
	TestKit.equal(#playing(engine, "RoarCast"), 0)
end

suite["feet: one voice to a body, every other footfall, through starts, stops, sprints and landings"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine, player = g.engine, g.player
	local model = engine.client("Audio/FootstepModel")
	local animator = engine.client("Animation/ProceduralAnimator")
	local me = player.Character
	engine.advance(6)
	local Vector3 = Engine.roblox.Vector3
	local function go(speed: number, seconds: number): (number, number)
		local falls, heard = 0, 0
		local last = model.plant(animator.stride())
		me.Humanoid.MoveDirection = if speed > 0 then Vector3.new(0, 0, -1) else Vector3.zero
		for _ = 1, seconds * 60 do
			player.root.AssemblyLinearVelocity = Vector3.new(0, 0, -speed)
			engine.played = {}
			engine.advance(1 / 60)
			local now = model.plant(animator.stride())
			if now > last and speed > 0 then
				falls += 1
			end
			last = now
			local steps = 0
			for _, name in engine.played do
				steps += if name == "Footstep" or name == "SprintStep" then 1 else 0
			end
			TestKit.truthy(steps <= 1, "two at once")
			heard += steps
			TestKit.truthy(
				#playing(engine, "Footstep") + #playing(engine, "SprintStep") <= 1,
				"one pair of feet, one voice"
			)
		end
		return falls, heard
	end
	local all, sounded = 0, 0
	for _, leg in { { 20, 2 }, { 0, 0.3 }, { 20, 0.4 }, { 29, 2 }, { 0, 0.2 }, { 9, 2 } } do
		local falls, heard = go(leg[1], leg[2])
		all += falls
		sounded += heard
	end
	TestKit.truthy(all > 14, "it walked: " .. all)
	TestKit.truthy(math.abs(sounded - all / 2) <= 1, sounded .. " heard of " .. all)
end

suite["running the pointer over a menu, and pressing everything on it, is a few voices and then none"] = function()
	local g = Play.watched()
	Play.start(g)
	noIdleVoice(g.engine)
	local engine = g.engine
	local controller, pool = engine.client("Audio/SfxController"), engine.client("Audio/VoicePool")
	engine.advance(6)
	Play.tap(engine, "N")
	engine.advance(0.5)
	local sheet = Play.find(g.player.screen:FindFirstChild("ElementalMenus"), "Wardrobe")
	local buttons = {}
	for _, item in sheet:GetDescendants() do
		if item:IsA("TextButton") and item.Visible and item.Name ~= "Close" then
			table.insert(buttons, item)
		end
	end
	TestKit.truthy(#buttons > 20, "a menu full of buttons: " .. #buttons)
	local most = 0
	for i = 1, 240 do
		local button = buttons[i % #buttons + 1]
		Engine.signalOf(button, "MouseEnter"):Fire()
		if i % 3 == 0 then
			Play.click(button)
		end
		engine.advance(1 / 60)
		most = math.max(most, controller.getActiveVoiceCount())
	end
	TestKit.truthy(most <= SfxConfig.CATEGORY_MOST.UI + 2, "at once: " .. most)
	Play.tap(engine, "N")
	engine.advance(3)
	TestKit.equal(controller.getActiveVoiceCount(), 0, "quiet again")
	TestKit.equal(pool.lent(), 0)
end

suite["travelling away in the middle of a land's greeting ends it, and travelling on at once greets nobody twice"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine = g.engine
	local controller = engine.client("Audio/SfxController")
	local camera = engine.workspace.CurrentCamera
	local shape = engine.shared("World/WorldShape")
	local Vector3 = Engine.roblox.Vector3
	-- three places in lands with a voice
	local places, seen = {}, {}
	for x = -900, 900, 60 do
		for z = -900, 900, 60 do
			local realm = shape.realm(x, z)
			local cue = engine.client("Audio/ZoneStinger").CUES[realm]
			if cue and not seen[cue] and #places < 3 and math.abs(x) + math.abs(z) > 400 then
				seen[cue] = true
				table.insert(places, Vector3.new(x, shape.height(x, z) + 10, z))
			end
		end
	end
	TestKit.equal(#places, 3)
	engine.advance(10)
	local greeted = 0
	for _ = 1, 3 do
		for _, place in places do
			camera.CFrame = Engine.roblox.CFrame.new(place)
			for _ = 1, 30 do
				engine.advance(0.05)
				if controller.holds("land") then
					greeted += 1
					break
				end
			end
			camera.CFrame = Engine.roblox.CFrame.new(0, 12, 8) -- through the shrine, in a blink
			engine.advance(0.6)
			TestKit.falsy(controller.holds("land"), "it went on after its land was left")
			TestKit.truthy(controller.getLoopCount() <= SfxConfig.LOOPS_MOST)
		end
	end
	TestKit.truthy(greeted >= 1 and greeted <= 3, "greetings on three rounds: " .. greeted)
end

suite["a duel's next round ends the Awakening that was still to be heard, and the new body has none"] = function()
	local g = Play.watched({ raw = true, studio = true })
	Play.start(g)
	local engine, me = g.engine, g.player
	local Vector3 = Engine.roblox.Vector3
	local foe = Play.join(engine, "B", Vector3.new(0, 3, 4))
	local controller = engine.client("Audio/SfxController")
	local combat = engine.server("Combat")
	for _, player in { me, foe } do
		Play.go(engine, player, Vector3.new(-14, 3, 30))
	end
	engine.advance(6)
	TestKit.equal(#engine.client("Duel/DuelState").get().duels, 1, "a duel")
	combat.debugRefill(me)
	engine.advance(0.2)
	Play.tap(engine, "G")
	engine.advance(1.2)
	local old = me.Character
	TestKit.truthy(controller.holds("awakening", old), "it is heard")
	combat.areaHit(me, foe.UserId, me.root.Position, 500, 0)
	engine.advance(6)
	TestKit.truthy(me.Character ~= old, "the next round, on a new body")
	TestKit.falsy(controller.holds("awakening", old), "the old one's ended with it")
	TestKit.falsy(controller.holds("awakening", me.Character), "and the new one has none")
end

return suite
