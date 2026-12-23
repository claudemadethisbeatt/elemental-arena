--!strict
local fs = require("@lune/fs")

local AssetManifest = require("../src/client/Config/AssetManifest")
local AwakeningScore = require("../src/client/Audio/AwakeningScore")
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
	TestKit.equal(SfxConfig.PARRY_MEME_ENABLED, false, "the meme clang is off by default")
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
	SfxEngine.applyManifest(engine, {
		FireImpact = "rbxassetid://1000004", -- priority 32
		UiClick = "rbxassetid://1000001", -- priority 5
	})
	local first: number? = nil
	for i = 1, SfxConfig.MAX_ACTIVE_VOICES do
		local played = SfxEngine.acquire(engine, "FireImpact", i, 0, 0)
		TestKit.truthy(played.accepted, "voice " .. i)
		first = first or (played.voice :: SfxEngine.VoiceRecord).id
	end
	local quiet = SfxEngine.acquire(engine, "UiClick", 100, 0, 0)
	TestKit.falsy(quiet.accepted, "a click does not cut an impact off")
	TestKit.equal(quiet.reason, "voice_cap")
	TestKit.equal(quiet.evictedVoiceId, nil)
	TestKit.equal(#engine.voices, SfxConfig.MAX_ACTIVE_VOICES)
	local equal = SfxEngine.acquire(engine, "FireImpact", 101, 0, 0)
	TestKit.truthy(equal.accepted, "an equal-priority cue takes a slot")
	TestKit.equal(equal.evictedVoiceId, first, "the oldest of the lowest priority goes")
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
	TestKit.truthy(of.AwakeningActivate.low > 0 and of.VoltAwaken.low < -15, "deep, and not")
	TestKit.truthy(of.RimeAwaken.room and of.DawnAwaken.room, "ice and sun stand in a large room")
	TestKit.truthy(#of.VoltAwaken.layers >= 6, "lightning stutters")
	TestKit.truthy(
		AwakeningScore.length(of.VoltAwaken) < AwakeningScore.length(of.DawnAwaken) / 2,
		"and is over while the chord still opens"
	)
	local chord = {}
	for _, layer in of.DawnUlt.layers do
		if layer.from == "Hum" then
			table.insert(chord, string.format("%.0f", layer.pitch / 0.15))
		end
	end
	TestKit.equal(table.concat(chord, " "), "4 5 6 8", "a major chord")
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

suite["a Sound that is loaded is used again, clean, and a fade of its last life does not follow it"] = function()
	local g = Play.boot()
	Play.start(g)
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
end

return suite
