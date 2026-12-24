--!strict
--[[
	A thousand levels of being somebody: what they open and how evenly, the gestures and how fast they are dropped, the crest
	beside a fighter that is never there in a fight, trails, cards and the wardrobe that puts them on. And that none of it is
	worth anything when the bell goes.
]]
local Challenges = require("../src/shared/Challenges")
local Config = require("../src/shared/Config/Cosmetics")
local Contract = require("../src/shared/Net/Contract")
local Cosmetics = require("../src/shared/Cosmetics")
local Engine = require("./support/Engine")
local Expression = require("../src/shared/Config/Expression")
local Hairs = require("../src/shared/Config/Hairs")
local LevelCurve = require("../src/shared/LevelCurve")
local Personas = require("../src/shared/Config/Personas")
local Play = require("./support/Play")
local PlayerLevel = require("../src/shared/PlayerLevel")
local TestKit = require("./TestKit")
local XpRules = require("../src/shared/XpRules")

local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local CFrame = Engine.roblox.CFrame
local Color3 = Engine.roblox.Color3
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }
local WOODS = Vector3.new(150, 3, 150)
local PAD = Vector3.new(-14, 3, 30)

local function started(level: number?): (any, any)
	local g = Play.boot()
	Play.start(g)
	g.engine.request(g.player, "ClassRequest", { classId = "InfernoBrawler" })
	if level then
		g.engine.server("ProfileService").previewLevel(g.player, level)
	end
	Play.go(g.engine, g.player, WOODS)
	return g.engine, g.player
end

local function wear(engine: any, player: any, kind: string, id: string)
	engine.request(player, "WearRequest", { kind = kind, id = id })
	engine.advance(0.3) -- the requests of one player are counted
end

--------------------------------------------------------------------------------
-- What there is, and the way to it
--------------------------------------------------------------------------------

suite["a thousand levels at an even pace: no step is cheaper than the one before, none a wall, no save past the end"] = function()
	TestKit.equal(PlayerLevel.MAX, 1000)
	for level = 1, PlayerLevel.MAX - 1 do
		local step, onward = LevelCurve.stepAt(level), LevelCurve.stepAt(level + 1)
		TestKit.truthy(onward >= step and onward <= step + 20, "from " .. level .. " to " .. onward)
	end
	-- at the very end ten won duels still make a level
	TestKit.truthy(XpRules.DUEL_WIN * 10 > LevelCurve.stepAt(PlayerLevel.MAX))
	TestKit.equal(LevelCurve.levelFor(math.huge), PlayerLevel.MAX)
end

suite["something new is never far: at most fifty levels away for every class, and the great levels open the most"] = function()
	for _, class in FOUR do
		local level, count = 1, 0
		while true do
			local at, names = Cosmetics.nextUnlock(class, level)
			if at == nil then
				break
			end
			TestKit.truthy(at > level and at - level <= 50, class .. " waits from " .. level)
			TestKit.truthy(#names > 0, class .. " at " .. at)
			TestKit.equal(#names, #Cosmetics.opened(class, level, at), "and nothing between")
			level, count = at, count + #names
		end
		TestKit.equal(level, PlayerLevel.MAX, class .. ": the last level opens something")
		TestKit.truthy(count > 120, class .. " has " .. count)
		for _, great in { 100, 250, 500, 750, 1000 } do
			local opens = #Cosmetics.opened(class, great - 1, great)
			TestKit.truthy(opens >= 4, class .. " at " .. great .. ": " .. opens)
		end
	end
end

suite["every list is whole: ids and names once, the first for everybody, clips, hair, trails and cards that exist"] = function()
	local engine = Engine.new()
	local families = engine.client("Animation/ClipFamilies")
	local trails = engine.client("Vfx/TrailFx").STYLES
	local art = engine.client("Hud/CardArt").NAMES
	local idle = engine.client("Animation/ClassIdle")
	local bursts = engine.client("Vfx/ClassFx").BURSTS
	local seen: { [string]: boolean } = {}
	for _, kind in Cosmetics.KINDS do
		if kind == "look" or string.match(kind, "^emote[2-6]$") then
			continue
		end
		local ids: { [string]: boolean }, names: { [string]: boolean } = {}, {}
		for i, item in Cosmetics.list(kind) do
			local where = kind .. " " .. item.id
			TestKit.falsy(ids[item.id] or names[item.name], where .. " twice")
			ids[item.id], names[item.name] = true, true
			TestKit.truthy(#item.id <= 48 and item.level <= PlayerLevel.MAX, where)
			TestKit.equal(item.level == 1, i == 1 or kind == "emote1" and i <= 6, where)
			for key, value in item :: any do
				TestKit.falsy(type(value) == "number" and key ~= "level", where .. " " .. key)
			end
			if item.clip then
				for _, class in FOUR do
					local context = { class = class, style = "Classic", tier = "High" }
					TestKit.truthy(families.resolve(item.clip, context), where .. " has no clip")
				end
				seen[item.clip] = true
			end
			if i > 1 then
				TestKit.equal(kind == "hair", Hairs[item.id] ~= nil and kind == "hair", where)
				TestKit.falsy(kind == "trail" and not trails[item.id], where .. " draws nothing")
				TestKit.falsy(kind == "idle" and not idle.hasStyle(item.id), where)
				TestKit.falsy(kind == "burst" and not bursts[item.id], where)
			end
			TestKit.falsy(kind == "card" and not art[item.id], where .. " has no drawing")
		end
	end
	-- and nothing was made that nobody can earn
	for _, name in families.getClipNames() do
		local family = families.getInfo(name).family
		if family == "Emote" or family == "Entrance" or family == "Victory" then
			TestKit.truthy(seen[name], name .. " belongs to nothing")
		end
	end
	TestKit.truthy(#Expression.EMOTES >= 30, #Expression.EMOTES .. " emotes")
end

suite["who may wear what: by level and by class; six gestures of six kinds from the start, and none twice"] = function()
	TestKit.falsy(Cosmetics.owns("emote", "wave", "VoltHerald", 4, {}))
	TestKit.truthy(Cosmetics.owns("emote", "wave", "VoltHerald", 5, {}))
	TestKit.truthy(Cosmetics.owns("emote4", "wave", "VoltHerald", 5, {}), "in any place")
	TestKit.falsy(Cosmetics.owns("emote", "stoke", "VoltHerald", 1000, {}), "another class's")
	TestKit.truthy(Cosmetics.owns("emote", "stoke", "InfernoBrawler", 150, {}))
	local worn = Cosmetics.worn({ emote2 = "wave", hair = "Mane", hat = "x" }, "VoltHerald", 60, {})
	TestKit.equal(worn.emote2, "wave")
	TestKit.equal(worn.hair, "Own", "not yet")
	local first: { [string]: boolean } = {}
	for i = 1, Cosmetics.EMOTE_PLACES do
		first[Cosmetics.default("emote" .. i, "VoltHerald")] = true
	end
	local count = 0
	for _ in first do
		count += 1
	end
	TestKit.equal(count, 6)
	-- a gesture that is in the row already changes places
	local change = Cosmetics.put(worn, "emote5", "wave")
	TestKit.equal(change.emote5, "wave")
	TestKit.equal(change.emote2, worn.emote5)
	local plain = Cosmetics.put(worn, "hair", "Swept")
	TestKit.equal(plain.hair, "Swept")
	plain.hair = nil
	TestKit.equal(next(plain), nil, "and nothing else moves")
	-- what the remote lets through
	local valid = Contract.remotes.WearRequest.validate :: any
	for _, kind in Cosmetics.KINDS do
		TestKit.truthy(valid({ kind = kind, id = "x" }), kind)
	end
	for _, kind in { "emote", "emote0", "emote7", "hat", 3, {} } :: { any } do
		TestKit.falsy(valid({ kind = kind, id = "x" }), tostring(kind))
	end
end

suite["hair and extras hang on the head and the body, stay near them, and leave the eyes free"] = function()
	local function check(where: string, block: any)
		for _, side in block.size do
			TestKit.truthy(side >= 0.04 and side <= 2.2, where .. ": a side of " .. side)
		end
		local at = block.at
		local far = math.abs(at[1]) + math.abs(at[2]) + math.abs(at[3])
		TestKit.truthy(far < 4, where .. " is far off")
		if block.limb ~= "Head" or at[3] - block.size[3] / 2 > -0.65 then
			return
		end
		-- in front of the face: over neither eye (its middle, and as much as the pupil needs)
		local turn = math.rad(math.abs(at[6]))
		local wide = block.size[1] * math.cos(turn) + block.size[2] * math.sin(turn)
		local tall = block.size[2] * math.cos(turn) + block.size[1] * math.sin(turn)
		for _, eye in { 0.25, -0.25 } do
			TestKit.truthy(
				math.abs(at[1] - eye) > wide / 2 + 0.05 or math.abs(at[2] - 0.02) > tall / 2 + 0.05,
				where .. " covers an eye"
			)
		end
	end
	for id, blocks in Personas.STYLES do
		TestKit.truthy(#blocks >= 4 and #blocks <= 16, id .. ": " .. #blocks)
		for _, block in blocks do
			TestKit.equal(block.limb, "Head", id)
			TestKit.truthy(block.hair, id)
			for _, class in FOUR do
				TestKit.truthy(Personas.BY_CLASS[class].palette[block.paint], id .. " on " .. class)
			end
			check(id, block)
		end
	end
	for _, extra in Config.EXTRAS do
		TestKit.truthy(#extra.blocks <= 8, extra.id .. " stays small")
		for _, block in extra.blocks do
			check(extra.id, block)
		end
	end
	-- another style takes the whole of the class's own away, and nothing of the face
	for _, class in FOUR do
		local who = Personas.BY_CLASS[class]
		local own, other = Personas.shown(who, {}, true), Personas.shown(who, {}, true, "Cropped")
		local function count(blocks: { any }, wanted: (any) -> boolean): number
			local n = 0
			for _, block in blocks do
				n += if wanted(block) then 1 else 0
			end
			return n
		end
		local function isHair(block: any): boolean
			return block.hair
		end
		local function isFace(block: any): boolean
			return block.part ~= nil and block.part ~= "tail"
		end
		TestKit.truthy(count(own, isHair) >= 4, class)
		TestKit.equal(count(other, isHair), #Personas.STYLES.Cropped, class)
		TestKit.equal(count(other, isFace), count(own, isFace), class .. " keeps its face")
		TestKit.equal(#Personas.shown(who, {}, true, "NoSuchStyle"), #own, "an unknown one is none")
	end
end

suite["every card is pale enough for every word written on it"] = function()
	local palette = Engine.new().client("Hud/Palette").PAPER
	local function light(color: any): number
		local function channel(value: number): number
			return if value <= 0.03928 then value / 12.92 else ((value + 0.055) / 1.055) ^ 2.4
		end
		return 0.2126 * channel(color.R) + 0.7152 * channel(color.G) + 0.0722 * channel(color.B)
	end
	for _, card in Expression.CARDS do
		local tint, low = Color3.fromHex(card.hex), palette.SHEET_LOW
		local ground = light(Color3.new(tint.R * low.R, tint.G * low.G, tint.B * low.B))
		for _, name in { "TEXT", "MUTED", "EMBER", "CRIMSON" } do
			local ratio = (ground + 0.05) / (light(palette[name]) + 0.05)
			TestKit.truthy(ratio >= 4.5, string.format("%s on %s: %.1f", name, card.id, ratio))
		end
	end
end

--------------------------------------------------------------------------------
-- The gestures
--------------------------------------------------------------------------------

local SIZES: { [string]: { number } } = {
	LowerTorso = { 2, 0.4, 1 },
	UpperTorso = { 2, 1.6, 1 },
	Head = { 1.2, 1.2, 1.2 },
}
local JOINTS: { { any } } = {
	{ "Root", "HumanoidRootPart", "LowerTorso", { 0, -1, 0 }, { 0, -0.2, 0 } },
	{ "Waist", "LowerTorso", "UpperTorso", { 0, 0.2, 0 }, { 0, -0.8, 0 } },
	{ "Neck", "UpperTorso", "Head", { 0, 0.8, 0 }, { 0, -0.6, 0 } },
}
for side, k in { Right = 1, Left = -1 } do
	SIZES[side .. "UpperArm"], SIZES[side .. "LowerArm"] = { 1, 1.17, 1 }, { 1, 1.05, 1 }
	SIZES[side .. "UpperLeg"], SIZES[side .. "LowerLeg"] = { 1, 1.22, 1 }, { 1, 1.19, 1 }
	SIZES[side .. "Foot"] = { 1, 0.3, 1 }
	for _, joint in
		{
			{ "Arm", "UpperTorso", "UpperArm", { k, 0.563, 0 }, { -0.5 * k, 0.394, 0 } },
			{ "Elbow", "UpperArm", "LowerArm", { 0, -0.334, 0 }, { 0, 0.259, 0 } },
			{ "Leg", "LowerTorso", "UpperLeg", { 0.5 * k, -0.2, 0 }, { 0, 0.421, 0 } },
			{ "Knee", "UpperLeg", "LowerLeg", { 0, -0.401, 0 }, { 0, 0.379, 0 } },
			{ "Ankle", "LowerLeg", "Foot", { 0, -0.547, 0 }, { 0, 0.1, 0 } },
		} :: { { any } }
	do
		local from = if string.find(joint[2], "Torso") then joint[2] else side .. joint[2]
		table.insert(JOINTS, { side .. joint[1], from, side .. joint[3], joint[4], joint[5] })
	end
end

-- How low the lowest limb of a pose reaches, the ground being at 0.
local function lowest(pose: any): number
	local at: { [string]: any } = { HumanoidRootPart = CFrame.new(0, 3, 0) }
	local least = math.huge
	for _, joint in JOINTS do
		local a, b, size = joint[4], joint[5], SIZES[joint[3]]
		local frame = at[joint[2]]
			* CFrame.new(a[1], a[2], a[3])
			* (pose[joint[1]] or CFrame.identity)
			* CFrame.new(b[1], b[2], b[3]):Inverse()
		at[joint[3]] = frame
		local reach = math.abs(frame.RightVector.Y) * size[1]
			+ math.abs(frame.UpVector.Y) * size[2]
			+ math.abs(frame.LookVector.Y) * size[3]
		least = math.min(least, frame.Position.Y - reach / 2)
	end
	return least
end

suite["every gesture ends by itself, begins and ends in the guard, and none goes through the floor"] = function()
	local engine = Engine.new()
	local families = engine.client("Animation/ClipFamilies")
	local builder = engine.client("Animation/PoseBuilder")
	local guard = engine.client("Animation/ClipLibrary").GUARD
	local count = 0
	for _, name in families.getClipNames() do
		local family = families.getInfo(name).family
		if family ~= "Emote" and family ~= "Entrance" and family ~= "Victory" then
			continue
		end
		count += 1
		local clip = families.CLIPS[name]
		TestKit.falsy(clip.looped, name .. " goes on for ever")
		-- Animation/RemotePoser holds a pose for twelve seconds at most
		TestKit.truthy(clip.duration > 1 and clip.duration < 12, name .. ": " .. clip.duration)
		TestKit.equal(clip.keyframes[1].pose, guard, name)
		TestKit.equal(clip.keyframes[#clip.keyframes].pose, guard, name)
		local last = -1
		for _, key in clip.keyframes do
			TestKit.truthy(key.time > last, name .. " runs backward at " .. key.time)
			last = key.time
			local low = lowest(key.pose)
			TestKit.truthy(low > -0.5, string.format("%s at %.2f: %.2f under", name, key.time, low))
		end
		local mid = lowest(builder.samplePose(clip, clip.duration / 2))
		TestKit.truthy(mid > -0.6 and mid < 6, name)
	end
	TestKit.truthy(count >= 45, count .. " gestures")
end

suite["the ways to stand: each its own, the same whatever the class, smooth, and none in the ground"] = function()
	local engine = Engine.new()
	local library = engine.client("Animation/ClipLibrary")
	local families = engine.client("Animation/ClipFamilies")
	local function pose(class: string, t: number, calm: number, style: string): any
		local stance = families.getStancePatch(class)
		return library.computeCombatIdlePose(t, 0, stance, class, calm, style)
	end
	local function apart(a: any, b: any): number
		local sum, n = 0, 0
		for joint in a do
			sum += math.deg(math.acos(math.clamp(a[joint].UpVector:Dot(b[joint].UpVector), -1, 1)))
			n += 1
		end
		return sum / n
	end
	for i = 2, #Expression.IDLES do
		local id = Expression.IDLES[i].id
		for j = 2, i - 1 do
			local other = Expression.IDLES[j].id
			TestKit.truthy(
				apart(pose("VoltHerald", 5, 1, id), pose("VoltHerald", 5, 1, other)) > 3,
				id .. " and " .. other
			)
		end
		local last = pose("DawnTemplar", 0, 1, id)
		for step = 1, 30 * 12 do
			local now = pose("DawnTemplar", step / 30, 1, id)
			TestKit.truthy(apart(last, now) < 3, id .. " jerks")
			last = now
		end
		TestKit.truthy(lowest(last) > -0.5, id .. " " .. lowest(last))
		-- in a fight nothing of it is left
		TestKit.truthy(
			apart(pose("RimeWarden", 3, 0, id), pose("RimeWarden", 3, 0, "Own")) < 0.05,
			id .. " shows in a fight"
		)
	end
end

suite["what goes with a gesture: cues that exist, quiet, in order, and over before it is"] = function()
	local engine = Engine.new()
	local acts = engine.client("Duel/EmoteActs")
	local sounds = engine.client("Audio/SfxConfig").SOUNDS
	local families = engine.client("Animation/ClipFamilies")
	for clip, act in acts do
		TestKit.truthy(families.hasClip(clip), clip)
		local duration = families.CLIPS[clip].duration
		for _, list in { act.sounds, act.drawings } do
			local last = -1
			for _, item in list do
				TestKit.truthy(item.at >= last and item.at < duration, clip .. " at " .. item.at)
				last = item.at
			end
		end
		for _, sound in act.sounds do
			TestKit.truthy(sounds[sound.cue], clip .. " plays " .. sound.cue)
			TestKit.truthy(sound.volume > 0 and sound.volume <= 0.8, clip .. " is not loud")
		end
	end
	-- each of the new emotes is heard
	for _, item in Expression.EMOTES do
		if item.level > 1 then
			TestKit.truthy(acts[item.clip] and #acts[item.clip].sounds > 0, item.id .. " is silent")
		end
	end
end

suite["a gesture is asked for, allowed by level, seen by all, and dropped in the frame its fighter moves"] = function()
	local engine, player = started()
	local fx = engine.client("Duel/EmoteFx")
	local animator = engine.client("Animation/ProceduralAnimator")
	local body = player.Character
	engine.request(player, "HubRequest", { action = "Emote", id = "stretch" })
	engine.advance(0.1)
	TestKit.equal(body:GetAttribute("EmoteSeq"), nil, "level 1 has not earned it")
	engine.server("ProfileService").previewLevel(player, 100)
	engine.request(player, "HubRequest", { action = "Emote", id = "conduct" })
	engine.advance(1)
	TestKit.equal(body:GetAttribute("EmoteSeq"), nil, "nor may it have another class's")
	local function begin(id: string)
		player.humanoid.MoveDirection = Vector3.zero
		player.root.AssemblyLinearVelocity = Vector3.zero
		engine.advance(1.2)
		engine.request(player, "HubRequest", { action = "Emote", id = id })
		engine.advance(0.2)
		TestKit.truthy(fx.isOn(body), id .. " began")
		TestKit.truthy(animator.isPlaying("Emote"), id)
	end
	begin("clap")
	engine.played = {}
	player.humanoid.MoveDirection = Vector3.new(0, 0, -1)
	engine.advance(0.05)
	TestKit.falsy(fx.isOn(body), "a step, before the body has moved")
	TestKit.falsy(animator.isPlaying("Emote"))
	engine.advance(2)
	TestKit.falsy(table.find(engine.played, "WorldKnock"), "no clap comes after")
	begin("stretch")
	player.root.AssemblyLinearVelocity = Vector3.new(0, 30, 0)
	engine.advance(0.05)
	TestKit.falsy(fx.isOn(body), "a jump")
	begin("stretch")
	Play.tap(engine, "", "MouseButton1")
	TestKit.falsy(fx.isOn(body), "a strike")
	TestKit.equal(string.sub(animator.requested() or "", 1, 5), "Melee", "it is out at once")
	engine.advance(6)
	begin("stretch")
	body:SetAttribute("CombatState", "Stunned")
	engine.advance(0.05)
	TestKit.falsy(fx.isOn(body), "a blow")
	body:SetAttribute("CombatState", "Idle")
	engine.advance(0.5)
	begin("stretch")
	engine.advance(4)
	TestKit.falsy(fx.isOn(body), "and it ends by itself")
	TestKit.equal(animator.requested(), nil)
end

suite["somebody else's gesture: played on their body, gone when they run, and never in a duel"] = function()
	local engine, player = started()
	local foe = Play.join(engine, "B", Vector3.new(0, 3, 4))
	Play.go(engine, foe, WOODS + Vector3.new(8, 0, 0))
	local fx = engine.client("Duel/EmoteFx")
	local poser = engine.client("Animation/RemotePoser")
	local function begin()
		foe.root.AssemblyLinearVelocity = Vector3.zero
		engine.advance(1)
		engine.request(foe, "HubRequest", { action = "Emote", id = "cheer" })
		engine.advance(0.2)
		TestKit.truthy(fx.isOn(foe.Character) and poser.isPlaying(foe.Character), "seen")
	end
	begin()
	foe.root.AssemblyLinearVelocity = Vector3.new(14, 0, 0)
	engine.advance(0.05)
	TestKit.falsy(fx.isOn(foe.Character), "they run")
	TestKit.falsy(poser.isPlaying(foe.Character), "and their body is their own")
	begin()
	foe.Character:SetAttribute("CombatState", "Blocking")
	engine.advance(0.05)
	TestKit.falsy(fx.isOn(foe.Character), "they guard")
	foe.Character:SetAttribute("CombatState", "Idle")
	-- a strike out of it: the strike is seen whole, whichever word of it arrives first
	begin()
	local remote = engine.client("Animation/RemoteAnimator")
	remote.play(foe.Character, "MeleeHit1")
	local strike = poser.current(foe.Character)
	foe.Character:SetAttribute("CombatState", "Attacking")
	engine.advance(0.1)
	TestKit.falsy(fx.isOn(foe.Character), "they strike")
	TestKit.truthy(strike and poser.current(foe.Character) == strike, "and nothing cuts it short")
	foe.Character:SetAttribute("CombatState", "Idle")
	begin()
	fx.cancelAll()
	TestKit.falsy(fx.isOn(foe.Character))
	-- a body that goes away takes nothing along
	begin()
	foe.signals.CharacterRemoving:Fire(foe.Character)
	local gone = foe.Character
	foe.Character = nil
	engine.destroyBody(gone)
	engine.advance(0.2)
	TestKit.truthy(player.Character, "nothing breaks")
end

suite["a duel: each steps in their own way before the bell, the bell ends it, and the winner stands as they chose"] = function()
	local engine, player = started(1000)
	local foe = Play.join(engine, "B", Vector3.new(0, 3, 4))
	engine.server("ProfileService").previewLevel(foe, 1000)
	wear(engine, player, "entrance", "Kindle")
	wear(engine, player, "victory", "Eternal")
	wear(engine, foe, "entrance", "Rise")
	TestKit.equal(player:GetAttribute("Entrance"), "Kindle")
	local fx = engine.client("Duel/EmoteFx")
	local animator = engine.client("Animation/ProceduralAnimator")
	local crest = engine.client("Vfx/RankCrest")
	engine.workspace.CurrentCamera.CFrame = CFrame.new(PAD + Vector3.new(0, 6, 12))
	Play.go(engine, player, PAD)
	Play.go(engine, foe, PAD)
	-- a key held down while the server holds the body is not a step
	player.humanoid.MoveDirection = Vector3.new(0, 0, -1)
	local entered, both = false, false
	for _ = 1, 60 do
		engine.advance(0.05)
		entered = entered or animator.requested() == "EnterKindle"
		both = both or (fx.isOn(player.Character) and fx.isOn(foe.Character))
		if player.Character:GetAttribute("InDuel") and entered and both then
			break
		end
	end
	TestKit.truthy(entered, "the player's own entrance")
	engine.advance(0.3)
	TestKit.truthy(fx.isOn(player.Character), "and it goes on")
	player.humanoid.MoveDirection = Vector3.zero
	TestKit.truthy(both, "and the other's")
	engine.advance(1.2)
	engine.request(player, "HubRequest", { action = "Emote", id = "nap" })
	engine.advance(0.2)
	TestKit.equal(animator.requested(), "EmoteNap", "a long nap, before the bell")
	engine.advance(2.6)
	TestKit.falsy(fx.isOn(player.Character) or fx.isOn(foe.Character), "the bell has gone")
	TestKit.equal(crest.count(), 0, "no crest in a duel")
	local combat = engine.server("Combat")
	combat.areaHit(player, foe.UserId, player.root.Position, 500, 0)
	engine.advance(5.5)
	combat.areaHit(player, foe.UserId, player.root.Position, 500, 0)
	local stood = false
	for _ = 1, 80 do
		engine.advance(0.05)
		if animator.requested() == "VictoryEternal" then
			stood = true
			break
		end
	end
	TestKit.truthy(stood, "unshaken")
	engine.advance(0.8)
	local gui = Play.find(player.Character, "RankCrest")
	TestKit.truthy(gui and gui.Size.X.Scale > 1.6, "the winner's crest stands out")
end

--------------------------------------------------------------------------------
-- Rank, trail and card
--------------------------------------------------------------------------------

suite["the crest: beside a fighter at peace, gone before the second blow, and no ring round anybody any more"] = function()
	local engine, player = started(1000)
	local crest = engine.client("Vfx/RankCrest")
	local camera = engine.workspace.CurrentCamera
	camera.CFrame = CFrame.new(WOODS + Vector3.new(0, 4, 14))
	engine.client("Vfx/IdleAura").start()
	engine.advance(1.5)
	local body = player.Character
	local gui = Play.find(body, "RankCrest")
	TestKit.truthy(gui, "it floats there")
	TestKit.truthy(gui.StudsOffset.X >= 2, "clear of the body: " .. gui.StudsOffset.X)
	TestKit.truthy(gui.Size.X.Scale < 1.5, "small")
	TestKit.falsy(gui.AlwaysOnTop, "and behind a wall when it is")
	TestKit.truthy(Play.find(gui, "Star1"), "with all a legend has")
	for _, item in body:GetDescendants() do
		TestKit.falsy(string.find(item.Name, "AuraRing"), "a ring")
		TestKit.falsy(item:IsA("Highlight") and item.Name == "PressureShimmer", "an outline")
	end
	local before = Play.find(gui, "Crest").GroupTransparency
	TestKit.truthy(before < 0.2)
	body:SetAttribute("InCombatUntil", engine.now() + 3)
	engine.advance(0.3)
	TestKit.equal(Play.find(body, "RankCrest"), nil, "a blow, and it has gone")
	engine.advance(4)
	TestKit.truthy(Play.find(body, "RankCrest"), "peace")
	for _, state in { "Attacking", "Blocking", "Dashing" } do
		body:SetAttribute("CombatState", state)
		engine.advance(0.3)
		TestKit.equal(crest.count(), 0, state)
		body:SetAttribute("CombatState", "Idle")
		engine.advance(1)
	end
	crest.setHidden(true)
	engine.advance(0.4)
	TestKit.equal(crest.count(), 0, "with the names over heads")
	crest.setHidden(false)
	engine.advance(1)
	TestKit.equal(crest.count(), 1)
	Play.tap(engine, "V")
	engine.advance(0.4)
	TestKit.equal(crest.count(), 0, "nor before one's own eyes")
	Play.tap(engine, "V")
	engine.advance(0.3)
	camera.CFrame = CFrame.new(WOODS + Vector3.new(0, 4, crest.REACH + 10))
	engine.advance(1)
	TestKit.equal(crest.count(), 0, "nobody far off")
	camera.CFrame = CFrame.new(WOODS + Vector3.new(0, 4, 14))
	engine.advance(1)
	TestKit.equal(crest.count(), 1)
	-- another rank is another drawing, the same rank is not drawn again
	local drawn = Play.find(body, "RankMark")
	engine.server("ProfileService").previewLevel(player, 990)
	engine.advance(0.2)
	TestKit.falsy(Play.find(body, "RankMark") == drawn, "XIII")
	drawn = Play.find(body, "RankMark")
	engine.server("ProfileService").previewLevel(player, 995)
	engine.advance(0.2)
	TestKit.equal(Play.find(body, "RankMark"), drawn)
	crest.clearAll()
	TestKit.equal(Play.find(body, "RankCrest"), nil)
end

suite["no more crests than there may be, however many stand together"] = function()
	local engine, player = started()
	local crest = engine.client("Vfx/RankCrest")
	engine.workspace.CurrentCamera.CFrame = CFrame.new(WOODS + Vector3.new(0, 4, 20))
	for i = 1, crest.MOST + 3 do
		local other = engine.join("P" .. i, WOODS + Vector3.new(i % 5 * 3, 0, i // 5 * 3))
		for _ = 1, 20 do
			if other.Character then
				break
			end
			engine.advance(0.1)
		end
		other.Character:SetAttribute("CombatState", "Idle")
	end
	engine.advance(1.5)
	TestKit.truthy(player.Character)
	TestKit.truthy(crest.count() > 1 and crest.count() <= crest.MOST, crest.count() .. " crests")
end

suite["a trail that was earned follows a dash low and behind, thins with strain, and ends; without one there is none"] = function()
	local engine, player = started(1000)
	local trail = engine.client("Vfx/TrailFx")
	local parts = engine.client("Vfx/FxParts")
	local quality = engine.client("World/Quality")
	local body = player.Character
	trail.run(body, 0.4)
	TestKit.equal(trail.count(), 0, "nothing was chosen")
	for id in trail.STYLES do
		wear(engine, player, "trail", id)
		TestKit.equal(player:GetAttribute("Trail"), id)
		engine.advance(1.5)
		local drawn: { any } = {}
		local show = parts.show
		local x = WOODS.X
		parts.show = function(spec: any)
			table.insert(drawn, { spec = spec, x = x })
			show(spec)
		end
		trail.run(body, 0.4)
		engine.advance(0.36, function(dt: number)
			x += 60 * dt
			player.place(Vector3.new(x, WOODS.Y, WOODS.Z))
		end)
		parts.show = show
		TestKit.truthy(#drawn > 0, id .. " draws nothing")
		TestKit.truthy(#drawn <= 16, id .. " draws " .. #drawn)
		for _, item in drawn do
			local at = item.spec.from.Position
			TestKit.truthy(at.X < item.x - 0.6, id .. " is behind the body")
			TestKit.truthy(at.Y < WOODS.Y + 0.5, id .. " stays below the shoulders")
			TestKit.truthy(item.spec.ms <= 1300, id .. " is soon gone")
		end
		engine.advance(0.3)
		TestKit.equal(trail.count(), 0, id .. " has ended")
		Play.go(engine, player, WOODS)
	end
	quality.relief = 1
	trail.run(body, 0.4)
	TestKit.equal(trail.count(), 0, "the first thing to go")
	quality.relief = 0
end

suite["the name over a head: on the paper its player chose, in their rank's own words"] = function()
	local engine = started()
	local foe = Play.join(engine, "B", Vector3.new(0, 3, 4))
	engine.server("ProfileService").setClass(foe, "RimeWarden")
	engine.server("ProfileService").previewLevel(foe, 260)
	engine.advance(3.5) -- a body without a head is given three seconds to grow one
	local gui = Play.find(foe.Character, "ElementalNametag")
	TestKit.truthy(string.find(Play.find(gui, "BannerMeta").Text, "WINTER SOVEREIGN"), "a Warden's")
	local card = Play.find(gui, "Card")
	TestKit.truthy(card.BackgroundColor3.G > 0.9, "white")
	wear(engine, foe, "card", "Storm")
	TestKit.equal(foe:GetAttribute("Card"), "Storm")
	TestKit.truthy(#Play.find(card, "Art"):GetChildren() > 3, "and its drawing")
end

--------------------------------------------------------------------------------
-- Earning and choosing
--------------------------------------------------------------------------------

suite["practice pays once to each class, by the server's own eyes"] = function()
	local engine, player = started()
	local foe = Play.join(engine, "B", Vector3.new(0, 3, 4))
	local presentation = engine.shared("Presentation")
	local combat = engine.server("Combat")
	local function parry(times: number)
		for _ = 1, times do
			for _, observer in combat.observers() do
				observer(presentation.hit(player.UserId, foe.UserId, nil, 0, true, "Parry"))
			end
		end
	end
	local function state(): any
		engine.advance(0.1)
		return engine.client("Profile").get()
	end
	local before = state().xp
	parry(3)
	TestKit.equal(state().xp, before + Challenges.XP)
	TestKit.truthy(table.find(state().practice, "Wall"), "and it is kept")
	parry(6)
	TestKit.equal(state().xp, before + Challenges.XP, "once")
	local profiles = engine.server("ProfileService")
	profiles.setClass(player, "VoltHerald")
	TestKit.equal(#state().practice, 0, "another class has it to learn")
	parry(3)
	TestKit.equal(state().xp, Challenges.XP)
	profiles.setClass(player, "InfernoBrawler")
	parry(3)
	TestKit.equal(state().xp, before + Challenges.XP, "and the first is not paid again")
	local ids: { [string]: boolean } = {}
	for _, challenge in Challenges.LIST do
		TestKit.falsy(ids[challenge.id], challenge.id)
		ids[challenge.id] = true
	end
end

suite["a level gained: the bar is seen to fill up and begin again, and the notice says what came and what comes"] = function()
	local engine, player = started()
	local profiles = engine.server("ProfileService")
	local toast = engine.client("Hud/LevelToast")
	profiles.addXp(player, LevelCurve.stepAt(1) - 10, "test")
	engine.advance(1.5)
	local sheet = Play.find(player.screen, "LevelSheet")
	local fill = Play.find(sheet, "Fill")
	TestKit.truthy(fill.Size.X.Scale > 0.8)
	profiles.addXp(player, 20, "test")
	local most, least = 0, 1
	for _ = 1, 40 do
		engine.advance(0.02)
		most, least = math.max(most, fill.Size.X.Scale), math.min(least, fill.Size.X.Scale)
	end
	TestKit.truthy(most > 0.97, "up to the end: " .. most)
	TestKit.truthy(least < 0.2, "and from the beginning: " .. least)
	local notice = Play.find(player.screen, "LevelToast")
	TestKit.equal(Play.find(notice, "Heading").Text, "LEVEL 2")
	TestKit.equal(Play.find(notice, "Onward").Text, "Next at 5   Emote: Wave")
	TestKit.equal(#Play.find(notice, "Badge"):GetChildren(), 0, "the same rank")
	profiles.addXp(player, LevelCurve.totalFor(100), "test")
	engine.advance(0.5)
	TestKit.equal(#Play.find(notice, "Badge"):GetChildren(), 1, "a new one")
	TestKit.truthy(string.find(Play.find(notice, "Opened").Text, "Rank: Blazing Champion"), "named")
	TestKit.equal(toast.milestone(99, 101), 100)
	TestKit.equal(toast.milestone(400, 1000), 1000)
	TestKit.equal(toast.milestone(100, 249), nil)
	TestKit.equal(toast.upcoming("VoltHerald", 1000), "Everything is open")
end

suite["the wardrobe: a gesture goes to the place that was picked, two change places, and the row has them"] = function()
	local engine, player = started(200)
	Play.tap(engine, "N")
	engine.advance(0.6)
	local sheet = Play.find(Play.find(player.screen, "ElementalMenus"), "Wardrobe")
	Play.click(Play.find(sheet, "CategoryMoves"))
	engine.advance(0.1)
	TestKit.truthy(Play.find(sheet, "ShelfEmotes").Visible, "its shelves")
	TestKit.falsy(Play.find(sheet, "ShelfLooks").Visible, "and only those")
	TestKit.truthy(Play.find(sheet, "Place2").Visible, "the six places")
	Play.click(Play.find(sheet, "Place2"))
	local list = Play.find(sheet, "List")
	TestKit.falsy(Play.find(list, "conduct"), "another class's own is not on the shelf")
	Play.click(Play.find(list, "wave").Wear)
	engine.advance(0.3)
	TestKit.truthy(Play.find(list, "wave").Worn.Visible, "there")
	TestKit.equal(Play.find(sheet, "Place2").Text, "Wave")
	-- the first place's gesture into the second
	Play.click(Play.find(list, "bow").Wear)
	engine.advance(0.3)
	TestKit.equal(Play.find(sheet, "Place2").Text, "Bow")
	TestKit.equal(Play.find(sheet, "Place1").Text, "Wave", "they changed places")
	local row = Play.find(player.screen, "Emotes")
	TestKit.equal(row:FindFirstChild("Wave").Text, "WAVE", "and the row says so")
	TestKit.truthy(string.find(Play.find(sheet, "Next").Text, "Level 210 opens"), "what comes next")
	-- the card, as others will read it
	Play.click(Play.find(sheet, "CategoryName"))
	engine.advance(0.1)
	local card = Play.find(Play.find(sheet, "Window"), "Card")
	TestKit.truthy(card.Visible, "a card to try")
	TestKit.equal(#Play.find(card, "Art"):GetChildren(), 0, "plain")
	Play.click(Play.find(sheet, "ShelfCards"))
	engine.advance(0.1)
	Engine.signalOf(Play.find(list, "Waves"), "MouseEnter"):Fire()
	TestKit.truthy(#Play.find(card, "Art"):GetChildren() > 3, "the one under the pointer")
	Engine.signalOf(Play.find(list, "Waves"), "MouseLeave"):Fire()
	TestKit.equal(#Play.find(card, "Art"):GetChildren(), 0)
	Play.click(Play.find(sheet, "CategoryStyle"))
	engine.advance(0.1)
	TestKit.falsy(card.Visible)
	TestKit.falsy(Play.find(sheet, "Place2").Visible)
end

suite["hair and an extra are put on the body, the extra finds room, and both come off again"] = function()
	local engine, player = started(1000)
	local dresser = engine.client("Cosmetics/Dresser")
	local body = player.Character
	engine.advance(0.7)
	local look = player:GetAttribute("Look")
	local function worn(): number
		return #body:FindFirstChild("Look"):GetChildren()
	end
	TestKit.equal(worn(), dresser.count(look))
	wear(engine, player, "hair", "Braid")
	TestKit.equal(player:GetAttribute("Hair"), "Braid")
	TestKit.equal(worn(), dresser.count(look, true, { hair = "Braid" }))
	TestKit.falsy(worn() == dresser.count(look), "another number of pieces")
	wear(engine, player, "extra", "Headphones")
	local both = dresser.count(look, true, { hair = "Braid", extra = "Headphones" })
	TestKit.equal(worn(), both)
	for _, part in body.Look:GetChildren() do
		TestKit.falsy(part.CanCollide or part.CanQuery or part.CanTouch, "nothing to hit")
	end
	-- this look has a band round the head, and headphones take its place
	TestKit.truthy(both < dresser.count(look, true, { hair = "Braid" }) + 7, "the band made room")
	wear(engine, player, "hair", "Own")
	wear(engine, player, "extra", "None")
	TestKit.equal(worn(), dresser.count(look))
	TestKit.equal(player.humanoid.MaxHealth, 100, "and the fighter is the same fighter")
end

suite["the figure goes from one pose to the next without a jump, plays a gesture through, and wears what it is given"] = function()
	local engine = started()
	local template = engine.game:GetService("StarterPlayer"):FindFirstChild("StarterCharacter")
	for name, ends in
		{
			Root = { "HumanoidRootPart", "LowerTorso" },
			Waist = { "LowerTorso", "UpperTorso" },
			Neck = { "UpperTorso", "Head" },
		}
	do
		local joint = template:FindFirstChild(name, true)
		joint.Part0, joint.Part1 =
			template:FindFirstChild(ends[1]), template:FindFirstChild(ends[2])
		joint.C0, joint.C1 = CFrame.new(0, 0.5, 0), CFrame.new(0, -0.5, 0)
	end
	local holder = Engine.roblox.Instance.new("Frame")
	local figure = engine.client("Cosmetics/Mannequin").build(holder, "VoltHerald", nil)
	local hand = figure.frame:FindFirstChild("UpperTorso", true)
	local function run(seconds: number): number
		local worst, last = 0, hand.CFrame
		for _ = 1, math.floor(seconds * 60) do
			engine.advance(1 / 60)
			figure.step(1 / 60)
			local along = math.clamp(hand.CFrame.UpVector:Dot(last.UpVector), -1, 1)
			local turned = math.deg(math.acos(along))
			worst, last = math.max(worst, turned), hand.CFrame
		end
		return worst
	end
	run(0.5)
	figure.pose("EmoteBow")
	TestKit.truthy(run(0.3) < 12, "into the bow")
	run(0.6)
	TestKit.truthy(hand.CFrame.UpVector.Y < 0.8, "bent over")
	run(1.4)
	TestKit.truthy(hand.CFrame.UpVector.Y > 0.9, "upright between two")
	run(1.1)
	TestKit.truthy(hand.CFrame.UpVector.Y < 0.8, "and again")
	figure.pose(nil)
	TestKit.truthy(run(0.4) < 12, "out of it from the middle")
	figure.idle("Prowl")
	TestKit.truthy(run(0.4) < 12)
	figure.stance("DawnTemplar")
	TestKit.truthy(run(0.4) < 12)
	local at = figure.angle()
	figure.flourish()
	run(0.4)
	TestKit.truthy(figure.angle() - at > 0.8, "a turn on the heel")
	run(3)
	local slow = figure.angle()
	run(1)
	TestKit.truthy(figure.angle() - slow < 0.6, "and back to its own pace")
	figure.destroy()
end

return suite
