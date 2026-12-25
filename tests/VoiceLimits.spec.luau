--!strict
-- How much may sound at once. Four classes make the same sounds with cues of their own, so what counts is the kind of sound
-- and whose it is; and it is counted here by the Sounds that really play, whoever made them, while everybody does
-- everything at once.
local ClassVoice = require("../src/client/Audio/ClassVoice")
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local SfxConfig = require("../src/client/Audio/SfxConfig")
local SfxEngine = require("../src/client/Audio/SfxEngine")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local CFrame = Engine.roblox.CFrame
local Random = Engine.new().environment.Random
local Vector3 = Engine.roblox.Vector3
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }

--------------------------------------------------------------------------------
-- The rules on their own
--------------------------------------------------------------------------------

type Shape = SfxEngine.Shape
local function acquire(
	engine: SfxEngine.Engine,
	key: string,
	at: number,
	body: unknown,
	whose: SfxConfig.Whose?,
	replaces: number?
): SfxEngine.AcquireResult
	local shape: Shape = { body = body, whose = whose, replaces = replaces }
	return SfxEngine.acquire(engine, key, at, 0, 0, 0, 0, shape)
end

suite["the same kind of sound is one family, whichever class makes it, and every part of a voice is in one"] = function()
	for cue in ClassVoice.PARTS do
		local family, limit = SfxConfig.familyOf(cue)
		TestKit.truthy(family and limit, cue .. " is of no family")
		for _, class in FOUR do
			local own = ClassVoice.of(class, cue)
			TestKit.equal(SfxConfig.familyOf(own), family, class .. " " .. cue)
		end
	end
	for _, cue in ClassVoice.all() do
		TestKit.truthy(select(2, SfxConfig.familyOf(cue)), cue)
	end
	TestKit.equal(SfxConfig.familyOf("MeleeWhoosh4"), SfxConfig.familyOf("VoltSwing"), "a swing")
	TestKit.equal(SfxConfig.familyOf("UltRumble"), SfxConfig.familyOf("DawnAwaken"), "an ult")
	for _, cue in { "UiClick", "Footstep", "VoltNothing", "AwakeningExpire", "Nonsense" } do
		TestKit.equal(SfxConfig.familyOf(cue), nil, cue)
	end
end

suite["whoever plays what, and however fast: no family, no body, no category ever has more than its number"] = function()
	local roll = Random.new(11)
	local cues = ClassVoice.all()
	for cue in ClassVoice.PARTS do
		table.insert(cues, cue)
	end
	for _, cue in { "Footstep", "SprintStep", "BlockClang", "KoImpact", "UiClick", "WorldGround" } do
		table.insert(cues, cue)
	end
	table.sort(cues)
	local engine = SfxEngine.new()
	local near: { SfxConfig.Whose } = { "mine", "theirs", "theirs", "distant", "distant" }
	local at, heard = 0, 0
	for _ = 1, 4000 do
		at += roll:NextNumber(0.001, 0.05)
		local body = roll:NextInteger(1, 5)
		local result =
			acquire(engine, cues[roll:NextInteger(1, #cues)], at, "body" .. body, near[body])
		heard += if result.accepted then 1 else 0
		local families: { [string]: number }, own: { [string]: number } = {}, {}
		for _, voice in engine.voices do
			local family, limit = SfxConfig.familyOf(voice.key)
			if family and limit then
				local whom = family .. tostring(voice.body)
				families[family] = (families[family] or 0) + 1
				own[whom] = (own[whom] or 0) + 1
				TestKit.truthy(families[family] <= limit.most, family .. " in all")
				TestKit.truthy(own[whom] <= limit.ofBody, family .. " of one body")
			end
		end
		TestKit.truthy(#engine.voices <= SfxConfig.MAX_ACTIVE_VOICES)
		-- some of them end
		if roll:NextNumber() < 0.3 and #engine.voices > 0 then
			SfxEngine.release(engine, engine.voices[roll:NextInteger(1, #engine.voices)].id)
		end
	end
	TestKit.truthy(heard > 1500, "and there is a lot to hear: " .. heard)
end

suite["one's own sounds never make way for somebody's far off; a nearer one takes the farthest, oldest place"] = function()
	local engine = SfxEngine.new()
	local own = acquire(engine, "AwakeningActivate", 1, "me", "mine")
	local mine = own.voice :: SfxEngine.VoiceRecord
	local first = acquire(engine, "VoltAwaken", 2, "far 1", "distant")
	TestKit.truthy(first.accepted, "there is room for two")
	local second = acquire(engine, "RimeAwaken", 3, "far 2", "distant")
	TestKit.equal(
		second.evictedVoiceId,
		(first.voice :: SfxEngine.VoiceRecord).id,
		"far for far, and the oldest"
	)
	local close = acquire(engine, "DawnAwaken", 4, "foe", "theirs")
	TestKit.equal(
		close.evictedVoiceId,
		(second.voice :: SfxEngine.VoiceRecord).id,
		"the nearer one is heard"
	)
	local late = acquire(engine, "VoltAwaken", 5, "far 1", "distant")
	TestKit.falsy(late.accepted, "and now nobody far off is")
	TestKit.equal(late.reason, "voice_cap")
	TestKit.equal(late.evictedVoiceId, nil, "a refused one ends nothing")
	TestKit.equal(#engine.voices, 2)
	local still = false
	for _, voice in engine.voices do
		still = still or voice.id == mine.id
	end
	TestKit.truthy(still, "mine from the first to the last")
end

suite["a body's next blow takes over from its last; the same cue does not start over at once, another body's does"] = function()
	local engine = SfxEngine.new()
	local first = acquire(engine, "MeleeWhoosh1", 1, "me", "mine").voice :: SfxEngine.VoiceRecord
	local second = acquire(engine, "MeleeWhoosh2", 1.05, "me", "mine")
	TestKit.equal(second.evictedVoiceId, first.id, "one arm, one swing")
	TestKit.equal(acquire(engine, "VoltSwing", 1.06, "foe", "theirs").evictedVoiceId, nil)
	for category, ms in SfxConfig.RETRIGGER_MS do
		local cue: string? = nil
		for key, entry in SfxConfig.SOUNDS do
			if
				entry.category == category
				and SfxConfig.SCORES[key] == nil
				and SfxConfig.mostOf(key) > 0
				and SfxEngine.resolveSoundId(engine, key) ~= ""
				and (entry.dedupeWindow or 0.04) <= 0.04
			then
				cue = if cue == nil or key < cue then key else cue
			end
		end
		if cue == nil then
			continue
		end
		local own = SfxEngine.new()
		local began = acquire(own, cue, 10, "me", "mine").voice :: SfxEngine.VoiceRecord
		local soon = acquire(own, cue, 10 + ms / 1000 - 0.005, "me", "mine", began.id)
		TestKit.falsy(soon.accepted, category .. ": " .. cue .. " rattles")
		TestKit.equal(soon.reason, "retrigger")
		TestKit.equal(#own.voices, 1, "what sounds goes on")
		local later = acquire(own, cue, 10 + ms / 1000 + 0.005, "me", "mine", began.id)
		TestKit.equal(later.evictedVoiceId, began.id, category .. " starts over in time")
	end
end

--------------------------------------------------------------------------------
-- Everybody at once
--------------------------------------------------------------------------------

type Heard = { all: { any }, loops: { [string]: number }, oneShots: number, awakenings: number }

local BEDS = { "AmbienceWind", "AmbienceRain", "AmbienceTornado", "AmbienceCavern" }
for _, cue in { "MusicExplore", "MusicCombat", "MusicSudden" } do
	table.insert(BEDS, cue)
end

-- What plays now, whoever made it. The recordings of one score are one voice, on a bus of their own.
local function listen(engine: any): Heard
	local service = engine.environment.game:GetService("SoundService")
	local out: Heard = { all = {}, loops = {}, oneShots = 0, awakenings = 0 }
	local scores: { [any]: boolean } = {}
	for _, root in { engine.workspace, service } do
		for _, sound in root:GetDescendants() do
			if not (sound:IsA("Sound") and sound.IsPlaying) then
				continue
			end
			table.insert(out.all, sound)
			local bus = sound.SoundGroup
			if bus and SfxConfig.SCORES[bus.Name] then
				if not scores[bus] then
					scores[bus] = true
					out.oneShots += 1
					if SfxConfig.familyOf(bus.Name) == "Awakening" and bus.Volume > 0 then
						out.awakenings += 1
					end
				end
			elseif sound.Looped then
				out.loops[sound.Name] = (out.loops[sound.Name] or 0) + 1
			else
				out.oneShots += 1
			end
		end
	end
	return out
end

local function within(heard: Heard, message: string)
	TestKit.truthy(
		heard.oneShots <= SfxConfig.MAX_ACTIVE_VOICES + SfxConfig.FADING_MOST,
		message .. ": " .. heard.oneShots .. " at once"
	)
	-- two that sound, and the ones that pass into them
	TestKit.truthy(heard.awakenings <= 4, message .. ": " .. heard.awakenings .. " Awakenings")
	local held = 0
	for name, count in heard.loops do
		if table.find(BEDS, name) then
			TestKit.equal(count, 1, message .. ": a bed on itself, " .. name)
		else
			held += count
			TestKit.truthy(
				count <= SfxConfig.LOOPS_OF_CUE * 2,
				message .. ": " .. count .. " of " .. name
			)
		end
	end
	TestKit.truthy(held <= SfxConfig.LOOPS_MOST + SfxConfig.LOOPS_OF_CUE, message .. ": loops")
end

type Party = { engine: any, me: any, foes: { any }, combat: any, controller: any }
local function party(foes: number): Party
	local g = Play.boot({ raw = true, studio = true })
	Play.start(g)
	g.engine.client("Vfx/IdleFx").clearAll() -- nobody hums to themselves meanwhile
	local out: Party = {
		engine = g.engine,
		me = g.player,
		foes = {},
		combat = g.engine.server("Combat"),
		controller = g.engine.client("Audio/SfxController"),
	}
	for i = 1, foes do
		local foe = Play.join(g.engine, "Foe" .. i, Vector3.new(6 * i, 3, 4))
		g.engine.server("ProfileService").setClass(foe, FOUR[i % 4 + 1])
		table.insert(out.foes, foe)
	end
	g.engine.advance(1)
	return out
end

local function quiet(p: Party, message: string)
	for name in listen(p.engine).loops do
		TestKit.truthy(table.find(BEDS, name), message .. ": " .. name .. " is left")
	end
	TestKit.equal(p.controller.getActiveVoiceCount(), 0, message .. ": voices")
	TestKit.equal(p.engine.client("Audio/VoicePool").lent(), 0, message .. ": still lent")
end

suite["six fighters do everything at once, faster than any of it can end: it stays inside its numbers, and then it is quiet"] = function()
	local p = party(5)
	local engine, combat = p.engine, p.combat
	local roll = Random.new(4)
	local function during(name: string, seconds: number, act: (t: number) -> ())
		for frame = 0, math.round(seconds * 60) - 1 do
			act(frame / 60)
			engine.advance(1 / 60)
			within(listen(engine), name)
		end
	end
	local everybody = { p.me, table.unpack(p.foes) }
	during("strikes, dashes and slides", 2.5, function()
		for _, player in everybody do
			local what = roll:NextInteger(1, 12)
			if what <= 3 then
				combat.lightAttack(player)
			elseif what == 4 then
				combat.dash(player, { action = "Dash", seq = 0, dx = 1, dz = 0 })
			elseif what == 5 then
				combat.slide(player, { action = "Slide", seq = 0, dx = 0, dz = 1 })
			end
		end
	end)
	during("charges begun and broken", 2, function()
		for _, player in everybody do
			if roll:NextNumber() < 0.4 then
				combat.chargeStart(player)
			elseif roll:NextNumber() < 0.4 then
				combat.chargeEnd(player)
			end
		end
	end)
	for _, player in everybody do
		combat.chargeEnd(player)
		combat.debugRefill(player)
	end
	engine.advance(0.4)
	during("six Awakenings and the blows of a fight", 7, function(t)
		if t == 0 then
			for _, foe in p.foes do
				combat.awaken(foe)
			end
			Play.tap(engine, "G")
		end
		for _, player in everybody do
			if roll:NextNumber() < 0.1 then
				combat.lightAttack(player)
			end
		end
	end)
	during("everybody falls", 1, function(t)
		if t == 0 then
			for _, player in everybody do
				combat.damage(player, 1000)
			end
		end
	end)
	engine.advance(20)
	quiet(p, "afterwards")
end

suite["land after land and key after key: a greeting at a time, one click at a time, no bed on itself"] = function()
	local p = party(0)
	local engine = p.engine
	local lands = {
		Vector3.new(-300, 3, 0),
		Vector3.new(300, 3, 0),
		Vector3.new(0, 3, -300),
		Vector3.new(354, 3, -354),
		Vector3.new(0, 3, 300),
	}
	for hop = 1, 14 do
		local at = lands[hop % #lands + 1]
		p.me.Character:SetAttribute("TeleportedAt", engine.now())
		p.me.place(at)
		engine.workspace.CurrentCamera.CFrame = CFrame.new(at + Vector3.new(0, 8, 12))
		for frame = 1, 50 do
			if frame % 4 == 0 then
				p.controller.play("UiClick")
				p.controller.play("UiHover")
			end
			engine.advance(1 / 60)
			local heard = listen(engine)
			within(heard, "hop " .. hop)
			local clicks, greetings = 0, {}
			for _, sound in heard.all do
				clicks += if sound.Name == "UiClick" and sound.Volume > 0 then 1 else 0
				local bus = sound.SoundGroup
				if bus and string.sub(bus.Name, 1, 4) == "Zone" and bus.Volume > 0 then
					greetings[bus] = true
				end
			end
			TestKit.truthy(clicks <= 2, clicks .. " clicks")
			local count = 0
			for _ in greetings do
				count += 1
			end
			TestKit.truthy(count <= 2, "one greets, and at most one goes: " .. count)
		end
	end
	Play.arrived(engine, p.me)
	engine.advance(12)
	quiet(p, "at rest")
end

suite["six charges are three hums, mine among them; let go, struck, fallen or another class, each is gone at once"] = function()
	local p = party(5)
	local engine, combat = p.engine, p.combat
	local function hums(): (number, boolean)
		local count, mine = 0, false
		for _, sound in listen(engine).all do
			if sound.Name == "ChargeHum" and sound.Volume > 0 then
				count += 1
				mine = mine or sound:IsDescendantOf(p.me.Character)
			end
		end
		return count, mine
	end
	for _, player in { p.me, table.unpack(p.foes) } do
		TestKit.truthy(combat.chargeStart(player), "charges")
	end
	engine.advance(0.6)
	local count, mine = hums()
	TestKit.equal(count, SfxConfig.LOOPS_OF_CUE, "as many as one can tell apart")
	TestKit.truthy(mine, "and one's own")
	-- it climbs with the charge
	local own: any = nil
	for _, sound in listen(engine).all do
		if sound.Name == "ChargeHum" and sound:IsDescendantOf(p.me.Character) then
			own = sound
		end
	end
	local low, soft = own.PlaybackSpeed, own.Volume
	engine.advance(3)
	TestKit.truthy(own.PlaybackSpeed > low * 1.1 and own.Volume > soft * 1.1, "it climbs")
	combat.chargeEnd(p.me)
	engine.advance(0.15)
	TestKit.falsy(select(2, hums()), "let go")
	for _, foe in p.foes do
		combat.damage(foe, 5)
		combat.stun(foe, 0.4)
	end
	engine.advance(0.2)
	TestKit.equal(hums(), 0, "struck")
	engine.advance(1)
	for _, how in { "fallen", "another class" } do
		TestKit.truthy(combat.chargeStart(p.me), how)
		engine.advance(0.6)
		TestKit.truthy(select(2, hums()))
		if how == "fallen" then
			combat.damage(p.me, 1000)
		else
			engine.server("ProfileService").setClass(p.me, "RimeWarden")
			p.me.Character:SetAttribute("SwapFrom", "InfernoBrawler")
			p.me.Character:SetAttribute("SwapPhase", "Exit")
		end
		engine.advance(0.2)
		TestKit.equal(hums(), 0, how)
		if how == "fallen" then
			engine.advance(8)
			Play.land(engine, p.me)
			engine.advance(1)
		end
	end
end

suite["whoever leaves a class takes its sounds along: what the body was making fades, and the new one is heard"] = function()
	local p = party(0)
	local engine, me = p.engine, p.me
	engine.advance(8)
	local body = me.Character
	-- one breath to a body, whatever the cast is called and from whichever part of it
	p.controller.at(body, "Chest", "RushCast")
	engine.advance(0.1)
	p.controller.at(body, "Head", "FireCast")
	engine.advance(0.1)
	local breaths = {}
	for _, sound in listen(engine).all do
		if SfxConfig.familyOf(sound.Name) == "Cast" then
			table.insert(breaths, sound.Name)
		end
	end
	TestKit.equal(table.concat(breaths, " "), "FireCast", "the next takes over from the last")
	p.controller.at(body, nil, "GuardBreak")
	p.controller.loop(body, "Chest", "HaloHum")
	engine.advance(0.1)
	body:SetAttribute("SwapFrom", "InfernoBrawler")
	body:SetAttribute("SwapTo", "VoltHerald")
	body:SetAttribute("SwapPhase", "Exit")
	engine.advance(0.2)
	for _, sound in listen(engine).all do
		TestKit.falsy(
			table.find({ "FireCast", "GuardBreak", "HaloHum" }, sound.Name),
			sound.Name .. " stayed"
		)
	end
	body:SetAttribute("SwapPhase", "Enter")
	engine.advance(0.1)
	TestKit.truthy(p.controller.getActiveVoiceCount() > 0, "somebody arrives")
	body:SetAttribute("SwapPhase", nil)
end

suite["while a land greets, wind and music step back, and come up again after it"] = function()
	local p = party(0)
	local engine = p.engine
	engine.advance(9)
	local mixer = engine.client("Audio/Mixer")
	local ambient, music = mixer.group("WorldAmbient"), mixer.group("Music")
	local open, loud = ambient.Volume, music.Volume
	engine.workspace.CurrentCamera.CFrame = CFrame.new(-300, 40, 0)
	local lowest, heard = open, false
	for _ = 1, 150 do
		engine.advance(1 / 60)
		heard = heard or p.controller.holds("land")
		lowest = math.min(lowest, ambient.Volume)
	end
	TestKit.truthy(heard, "it greets")
	TestKit.truthy(lowest < open * 0.75, "the wind gives way: " .. lowest .. " of " .. open)
	engine.advance(6)
	TestKit.truthy(math.abs(ambient.Volume - open) < 0.01, "and comes back")
	TestKit.truthy(math.abs(music.Volume - loud) < 0.01)
end

suite["the voice of an arrival comes with the face, not over the greeting, and ends with the scene"] = function()
	local p = party(0)
	local engine = p.engine
	local arrivals = engine.client("World/Arrivals")
	local function land(at: any)
		p.me.Character:SetAttribute("TeleportedAt", engine.now())
		p.me.place(at)
		engine.workspace.CurrentCamera.CFrame =
			CFrame.lookAt(at + Vector3.new(0, 5, 12), at + Vector3.new(0, 1, 0))
	end
	local body = p.me.Character
	engine.advance(8)
	land(Vector3.new(-300, 3, 0))
	engine.advance(3)
	TestKit.truthy(arrivals.isPlaying(), "a tour")
	TestKit.falsy(p.controller.holds("arrival", body), "not yet")
	for _ = 1, 60 * 12 do
		if p.controller.holds("arrival", body) then
			break
		end
		engine.advance(1 / 60)
	end
	TestKit.truthy(p.controller.holds("arrival", body), "with the face")
	Play.press(engine, "Y")
	engine.advance(0.05)
	TestKit.falsy(p.controller.holds("arrival", body), "ended with it")
	engine.advance(0.4)
	for _, sound in listen(engine).all do
		TestKit.falsy(sound.Name == "IdleVoice", "and not heard to its end")
	end
end

suite["voices on their way out are counted too: a hundred handovers in a second leave a handful"] = function()
	local p = party(0)
	local engine = p.engine
	engine.advance(8)
	local cues = { "FireCast", "GuardBreak", "KoImpact", "WorldFlare", "StaggerHeavy", "RushCast" }
	for i = 1, 100 do
		p.controller.playAtPosition(cues[i % #cues + 1], Vector3.new(i, 0, 0))
		if i % 3 == 0 then
			p.controller.stopCue(cues[(i + 1) % #cues + 1], 2)
		end
		engine.advance(1 / 60)
		local heard = listen(engine)
		TestKit.truthy(
			heard.oneShots <= p.controller.getActiveVoiceCount() + SfxConfig.FADING_MOST,
			heard.oneShots .. " at " .. i
		)
	end
	engine.advance(10)
	quiet(p, "all gone")
end

return suite
