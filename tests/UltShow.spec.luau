--!strict
--[[
	Four ults, not one in four colours. Each playable class has its own show, camera, nine seconds of movement, awakened body
	and voice, all on one clock (Shared/UltRules); every one of them leaves the fight visible and nothing behind.
]]
local AbilitiesConfig = require("../src/shared/Config/Abilities")
local ClassVoice = require("../src/client/Audio/ClassVoice")
local Classes = require("../src/shared/Config/Classes")
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local SfxConfig = require("../src/client/Audio/SfxConfig")
local Styles = require("../src/shared/Config/Styles")
local TestKit = require("./TestKit")
local UltRules = require("../src/shared/UltRules")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }

local function game(): (any, any)
	local g = Play.watched({ raw = true, studio = true })
	Play.start(g)
	return g.engine, g.player
end

local function wearClass(engine: any, player: any, class: string)
	player:SetAttribute("ClassId", class)
	engine.server("Combat").useStyle(Classes[class].style, player)
	engine.advance(0.3)
end

suite["the clock is one: nine seconds for every class, let go at 3.4, camera back from 7.4"] = function()
	local engine = Engine.new()
	local moves = engine.client("Animation/ClassMoves")
	local families = engine.client("Animation/ClipFamilies")
	local cutscene = engine.client("Vfx/AwakeningCutscene")
	TestKit.equal(moves.TOTAL, UltRules.CUTSCENE_SECONDS)
	TestKit.equal(moves.RELEASE, UltRules.CHARGE_SECONDS)
	TestKit.truthy(math.abs(moves.HOLD_UNTIL - cutscene.HOLD_UNTIL) < 1e-9, "the camera's own")
	for _, class in FOUR do
		local clip, name = families.resolve(
			"AwakeningSlamLong",
			{ class = class, tier = "High", style = "Classic" }
		)
		TestKit.truthy(clip, class .. " has nine seconds of its own")
		TestKit.equal(
			name,
			if class == "InfernoBrawler" then "AwakeningSlamLong" else class .. ".AwakeningSlamLong"
		)
		TestKit.equal(clip.duration, UltRules.CUTSCENE_SECONDS)
		local release, back = false, false
		for i, key in clip.keyframes do
			TestKit.truthy(i == 1 or key.time > clip.keyframes[i - 1].time, name .. " runs forward")
			release = release or math.abs(key.time - moves.RELEASE) < 1e-6
			back = back or math.abs(key.time - moves.HOLD_UNTIL) < 1e-6
			local joints = 0
			for _ in key.pose do
				joints += 1
			end
			TestKit.equal(joints, 13, name)
		end
		TestKit.truthy(release and back, name .. " strikes on the clock")
	end
end

suite["four cameras: each goes its own way, never through the ground, never past a sane lens"] = function()
	local engine = Engine.new()
	local cutscene = engine.client("Vfx/AwakeningCutscene")
	local ground, forward = Vector3.new(10, 5, -20), Vector3.new(0, 0, -1)
	local paths: { [string]: { any } } = {}
	for _, class in FOUR do
		local path = {}
		local last: any = nil
		local cuts = 0
		for step = 0, 148 do
			local t = step * 0.05
			local frame, fov = cutscene.cameraAt(class, ground, forward, t)
			local at = frame.Position
			TestKit.truthy(at.X == at.X and at.Y == at.Y and at.Z == at.Z, class .. " at " .. t)
			TestKit.truthy(at.Y > ground.Y + 0.3, class .. " is under the floor at " .. t)
			TestKit.truthy((at - ground).Magnitude < 40, class .. " loses the fighter at " .. t)
			TestKit.truthy(fov >= 25 and fov <= 95, class .. " lens " .. fov)
			if last and (at - last).Magnitude > 3 then
				cuts += 1
			end
			last = at
			table.insert(path, at)
		end
		TestKit.truthy(
			cuts <= (if class == "VoltHerald" then 6 elseif class == "InfernoBrawler" then 0 else 1),
			class .. " jumps " .. cuts .. " times"
		)
		paths[class] = path
	end
	TestKit.truthy(cutscene, "played")
	for i = 1, 4 do
		for j = i + 1, 4 do
			local sum = 0
			for step, at in paths[FOUR[i]] do
				sum += (at - paths[FOUR[j]][step]).Magnitude
			end
			local gap = sum / #paths[FOUR[i]]
			TestKit.truthy(
				gap > 5,
				string.format("%s and %s: %.1f studs apart", FOUR[i], FOUR[j], gap)
			)
		end
	end
end

local function shots(engine: any, class: string): any
	local cutscene = engine.client("Vfx/AwakeningCutscene")
	return engine.client("Vfx/UltCameras").shot(class, {
		release = cutscene.RELEASE,
		holdUntil = cutscene.HOLD_UNTIL,
	})
end

suite["no camera is lower than the fighter's eyes, and none looks up at him, at any moment of the nine seconds"] = function()
	local engine = Engine.new()
	local cameras = engine.client("Vfx/UltCameras")
	local hold = engine.client("Vfx/AwakeningCutscene").HOLD_UNTIL
	TestKit.truthy(cameras.LEAST >= 4.5, "eye height of a fighter 5.2 studs tall")
	for _, class in FOUR do
		local shot = shots(engine, class)
		local lowest = math.huge
		for _, forward in { Vector3.new(0, 0, -1), Vector3.new(0.6, 0, 0.8) } do
			local ground = Vector3.new(3, 40, 8)
			for step = 0, math.floor(hold / 0.01) do
				local t = step * 0.01
				local frame, _, at = shot(ground, forward, t)
				local over = frame.Position.Y - ground.Y
				lowest = math.min(lowest, over)
				local where = string.format("%s at %.2f s", class, t)
				TestKit.truthy(over >= cameras.LEAST, where .. " is " .. over .. " studs up")
				TestKit.truthy(frame.LookVector.Y <= 1e-3, where .. " looks up")
				TestKit.truthy(at.Y <= frame.Position.Y, where .. " aims above itself")
			end
		end
		TestKit.truthy(lowest < 9, class .. " still comes down to him: " .. lowest)
	end
end

-- The free way through a few boxes ({ low corner, high corner }), found by walking along it with room round the lens.
local function through(boxes: { { any } }, room: number): any
	local function stopped(at: any): boolean
		for _, box in boxes do
			local low, high = box[1], box[2]
			if
				at.X > low.X - room
				and at.X < high.X + room
				and at.Y > low.Y - room
				and at.Y < high.Y + room
				and at.Z > low.Z - room
				and at.Z < high.Z + room
			then
				return true
			end
		end
		return false
	end
	return function(from: any, way: any): number
		local long = way.Magnitude
		local unit = way.Unit
		for walked = 0, long, 0.1 do
			if stopped(from + unit * walked) then
				return math.max(0, walked - 0.1)
			end
		end
		return if stopped(from + way) then math.max(0, long - 0.2) else long
	end,
		stopped
end

suite["walls, stairs, a ledge and a low roof: every camera stays out of them, sees him, and moves without a jolt"] = function()
	local engine = Engine.new()
	local cameras = engine.client("Vfx/UltCameras")
	local hold = engine.client("Vfx/AwakeningCutscene").HOLD_UNTIL
	local V = Vector3.new
	local stairs = {}
	for i = 1, 14 do
		table.insert(stairs, { V(-20, -5, -2 - i * 2), V(20, i, -i * 2) })
	end
	local places: { [string]: { { any } } } = {
		["in the open"] = { { V(-200, -5, -200), V(200, 0, 200) } },
		["a wall behind him"] = {
			{ V(-200, -5, -200), V(200, 0, 200) },
			{ V(-60, 0, 3), V(60, 30, 6) },
		},
		["a corner"] = {
			{ V(-200, -5, -200), V(200, 0, 200) },
			{ V(-60, 0, -5), V(60, 12, -3) },
			{ V(3, 0, -60), V(5, 12, 60) },
		},
		["at the foot of stairs"] = stairs,
		["between two walls"] = {
			{ V(-200, -5, -200), V(200, 0, 200) },
			{ V(-7, 0, -60), V(-4, 14, 60) },
			{ V(4, 0, -60), V(7, 14, 60) },
		},
		["under a roof"] = {
			{ V(-200, -5, -200), V(200, 0, 200) },
			{ V(-30, 11, -30), V(30, 13, 30) },
		},
	}
	table.insert(places["at the foot of stairs"], { V(-200, -5, -200), V(200, 0, 200) })
	for where, boxes in places do
		local reach, stopped = through(boxes, 0.5)
		for _, class in FOUR do
			local shot = shots(engine, class)
			local guard = cameras.guard(reach)
			local eyes = V(0, cameras.EYES, 0)
			local last: any, lastWanted: any = nil, nil
			local jolts = 0
			for step = 0, math.floor(hold * 60) do
				local t = step / 60
				local wanted = shot(V(0, 0, 0), V(0, 0, -1), t).Position
				local at = guard(eyes, wanted, t)
				local when = string.format("%s, %s at %.2f s", where, class, t)
				TestKit.falsy(stopped(at), when .. ": the lens is in it")
				TestKit.truthy(at.Y >= cameras.EYES - 0.01, when .. ": " .. at.Y .. " up")
				TestKit.truthy(
					reach(eyes, at - eyes) >= (at - eyes).Magnitude - 0.25,
					when .. ": he is hidden"
				)
				if where == "in the open" then
					TestKit.truthy((at - wanted).Magnitude < 0.01, when .. ": nothing to avoid")
				elseif last and (wanted - lastWanted).Magnitude < 3 then
					jolts += if (at - last).Magnitude > 5 then 1 else 0
				end
				last, lastWanted = at, wanted
			end
			TestKit.truthy(jolts <= 4, where .. ", " .. class .. " jolts " .. jolts .. " times")
		end
	end
end

suite["four shows at every level: their own shapes, nothing solid, nothing over a fighter's head, all gone after"] = function()
	local seen: { [string]: string } = {}
	for _, class in FOUR do
		for _, level in { 1, 100, 250, 500 } do
			local engine, player = game()
			wearClass(engine, player, class)
			local ult = engine.client("Vfx/UltPresentation")
			player:SetAttribute("PlayerLevel", level)
			local before = #engine.workspace:GetDescendants()
			ult.castLocal(player.Character, class, level)
			local names: { [string]: boolean } = {}
			local most = 0
			local where = class .. " at " .. level
			for _ = 1, 21 do
				engine.advance(0.5)
				local folder = engine.workspace:FindFirstChild("ElementalUltFx")
				local count = 0
				for _, part in if folder then folder:GetDescendants() else {} do
					if part:IsA("BasePart") then
						count += 1
						names[part.Name] = true
						TestKit.falsy(part.CanCollide, where .. " " .. part.Name .. " is solid")
						TestKit.falsy(part.CanQuery, where .. " " .. part.Name .. " stops a ray")
						TestKit.falsy(part.CastShadow, where .. " " .. part.Name .. " darkens")
					end
				end
				most = math.max(most, count)
			end
			TestKit.truthy(most >= 3, where .. " shows " .. most)
			TestKit.truthy(most <= 70, where .. " is " .. most .. " parts at once")
			-- within 24 seconds, and nothing comes after it
			local lighting, sky =
				engine.game:GetService("Lighting"), "ElementalDomainColorCorrection"
			local function left(): number
				local folder = engine.workspace:FindFirstChild("ElementalUltFx")
				return #(if folder then folder:GetChildren() else {})
			end
			for _ = 1, 22 do
				engine.advance(1)
				if left() == 0 and not lighting:FindFirstChild(sky) then
					break
				end
			end
			engine.advance(2)
			TestKit.equal(left(), 0, where .. " is over")
			TestKit.falsy(lighting:FindFirstChild(sky), where .. " gave the sky back")
			TestKit.truthy(
				#engine.workspace:GetDescendants() < before + 420,
				where .. " left more than its pools"
			)
			if level == 500 then
				local list = {}
				for name in names do
					table.insert(list, name)
				end
				table.sort(list)
				local shape = table.concat(list, " ")
				TestKit.equal(seen[shape], nil, class .. " shows what " .. tostring(seen[shape]))
				seen[shape] = class
			end
		end
	end
end

-- Is this place inside the part?
local function within(part: any, at: any): boolean
	local own = part.CFrame:PointToObjectSpace(at)
	local half = part.Size / 2
	if part.Shape.Name == "Ball" then
		return own.Magnitude < half.X
	end
	return math.abs(own.X) < half.X and math.abs(own.Y) < half.Y and math.abs(own.Z) < half.Z
end

suite["no wall of light: nothing large glows solid, no giant ball hangs there, and who one faces is always seen"] = function()
	for _, class in FOUR do
		for _, level in { 1, 1000 } do
			local engine, player = game()
			wearClass(engine, player, class)
			player:SetAttribute("PlayerLevel", level)
			engine.advance(3) -- the ring of a level gained is over
			local where = class .. " at " .. level
			local ult = engine.client("Vfx/UltPresentation")
			ult.castLocal(player.Character, class, level)
			local root = player.root
			local ahead = root.CFrame.LookVector
			-- the ordinary camera behind the fighter, and an opponent sixteen studs in front
			local eye = root.Position - ahead * 14 + Vector3.new(0, 6, 0)
			local foe = root.Position + ahead * 16
			local hidden, frames = 0, 0
			for _ = 1, 260 do
				engine.advance(0.1)
				frames += 1
				local covered = false
				for _, name in { "ElementalUltFx", "ElementalFxParts" } do
					local folder = engine.workspace:FindFirstChild(name)
					for _, part in if folder then folder:GetDescendants() else {} do
						if not part:IsA("BasePart") or part.Transparency > 0.95 then
							continue
						end
						local size = { part.Size.X, part.Size.Y, part.Size.Z }
						table.sort(size)
						if part.Transparency < 0.6 then
							local ball = part.Shape.Name == "Ball"
							TestKit.falsy(
								size[2] > 16 and (part.Material.Name == "Neon" or ball),
								string.format(
									"%s: %s is %.0f across, %.2f clear",
									where,
									part.Name,
									size[2],
									part.Transparency
								)
							)
							for k = 1, 30 do
								covered = covered or within(part, eye:Lerp(foe, k / 31))
							end
						end
					end
				end
				hidden += if covered then 1 else 0
			end
			TestKit.truthy(
				hidden <= frames * 0.08,
				string.format("%s: the other is covered %d of %d", where, hidden, frames)
			)
		end
	end
end

suite["somebody else's Awakening: seen where they stand, from the first moment to the last, and one's own camera stays one's own"] = function()
	local engine, player = game()
	local foe = Play.join(engine, "B", Vector3.new(0, 3, 4))
	for _, class in FOUR do
		engine.server("ProfileService").setClass(foe, class)
		Play.go(engine, foe, player.root.Position + Vector3.new(20, 0, 0))
		engine.advance(1)
		engine.server("Combat").debugRefill(foe)
		TestKit.truthy(engine.server("Combat").awaken(foe), class .. " awakens")
		engine.advance(1.2)
		local cutscene = engine.client("Vfx/AwakeningCutscene")
		TestKit.falsy(cutscene.isPlaying(), class .. ": not our cutscene")
		engine.advance(3.3)
		local folder = engine.workspace:FindFirstChild("ElementalUltFx")
		local near = 0
		for _, part in folder:GetDescendants() do
			if part:IsA("BasePart") and part.Transparency < 0.95 then
				local off = (part.Position - foe.root.Position) * Vector3.new(1, 0, 1)
				near += if off.Magnitude < 70 then 1 else 0
			end
		end
		TestKit.truthy(near >= 3, class .. " shows " .. near)
		TestKit.truthy(foe.Character:FindFirstChild("InfernoAscension"), class .. " is changed")
		TestKit.falsy(player.Character:FindFirstChild("InfernoAscension"), "and we are not")
		engine.advance(32)
		TestKit.falsy(foe.Character:FindFirstChild("InfernoAscension"), class .. " is over")
	end
end

suite["G awakens every class: its cutscene plays, its camera comes back, its own body stands there"] = function()
	local bodies: { [string]: string } = {}
	for _, class in FOUR do
		local engine, player = game()
		wearClass(engine, player, class)
		engine.server("Combat").debugRefill(player)
		engine.advance(0.2)
		engine.played = {}
		Play.tap(engine, "G")
		engine.advance(1.2)
		local cutscene = engine.client("Vfx/AwakeningCutscene")
		TestKit.truthy(cutscene.isPlaying(), class .. " has a cutscene")
		TestKit.falsy(
			player.Character:FindFirstChild("InfernoAscension"),
			class .. " is changed before the power lets go"
		)
		engine.advance(4)
		local camera = engine.workspace.CurrentCamera
		TestKit.equal(camera.CameraType.Name, "Scriptable", class)
		local worn = player.Character:FindFirstChild("InfernoAscension")
		TestKit.truthy(worn, class .. " is changed")
		local names: { [string]: boolean } = {}
		local head = player.Character:FindFirstChild("Head")
		for _, part in worn:GetChildren() do
			names[part.Name] = true
			TestKit.falsy(part.CanCollide or part.CanQuery or part.CanTouch, part.Name)
			-- nothing larger than an eye in front of the face
			local at = head.CFrame:PointToObjectSpace(part.Position)
			local over = math.abs(at.X) < 0.5
				and math.abs(at.Y) < 0.5
				and at.Z < -0.45
				and at.Z > -3
			TestKit.falsy(
				over and part.Size.Magnitude > 0.5,
				class .. " hides its face: " .. part.Name
			)
		end
		local list = {}
		for name in names do
			table.insert(list, name)
		end
		table.sort(list)
		local shape = table.concat(list, " ")
		TestKit.equal(bodies[shape], nil, class .. " looks like " .. tostring(bodies[shape]))
		bodies[shape] = class
		TestKit.equal(
			string.find(shape, "DFWing", 1, true) ~= nil,
			class == "InfernoBrawler",
			shape
		)
		-- the ult is heard in its own voice, once
		local voice, times = ClassVoice.of(class, "UltRumble"), 0
		for _, name in engine.played do
			if name == voice then
				times += 1
			end
		end
		TestKit.truthy(times >= 1, class .. " was silent: " .. table.concat(engine.played, " "))
		engine.advance(5)
		TestKit.falsy(cutscene.isPlaying(), class .. "'s camera is back")
		TestKit.truthy(camera.CameraType.Name ~= "Scriptable", class)
		engine.advance(22)
		TestKit.falsy(
			player.Character:FindFirstChild("InfernoAscension"),
			class .. " is itself again"
		)
		for _, line in engine.warnings do
			TestKit.truthy(string.find(line, "StudioPreview", 1, true), line)
		end
	end
end

suite["G is heard in the frame it is pressed, before the server has answered, and taken back if it says no"] = function()
	for _, class in FOUR do
		local engine, player = game()
		wearClass(engine, player, class)
		engine.server("Combat").debugRefill(player)
		engine.advance(0.2)
		engine.played = {}
		local voice = ClassVoice.of(class, "AwakeningActivate")
		Play.press(engine, "G")
		TestKit.truthy(table.find(engine.played, voice), class .. ": no frame passes")
		engine.advance(3)
		local times = 0
		for _, name in engine.played do
			times += if name == voice then 1 else 0
		end
		TestKit.truthy(
			times <= #engine.client("Audio/AwakeningScore").OF[voice].layers,
			class .. ": once, not again when the server confirms: " .. times
		)
	end
	-- a server that never answers
	local engine, player = game()
	wearClass(engine, player, "InfernoBrawler")
	engine.server("Combat").debugRefill(player)
	engine.advance(0.2)
	engine.server("Combat").breakOff(player.UserId)
	local voiceOf = engine.client("Audio/AwakeningVoice")
	voiceOf.press(player.Character)
	TestKit.equal(engine.client("Audio/SfxController").getActiveVoiceCount() > 0, true, "heard")
	engine.advance(1.7)
	for _, item in player.Character:GetDescendants() do
		TestKit.falsy(
			item:IsA("Sound") and item.Name == "AwakeningActivate" and item.IsPlaying,
			"and taken back"
		)
	end
end

suite["a fighter's hands glow in his own element while he is Awakened, not in the Brawler's"] = function()
	local imbuement = require("../src/shared/Imbuement")
	local presentation = require("../src/shared/Presentation")
	for class, element in
		{
			InfernoBrawler = "Fire",
			VoltHerald = "Lightning",
			RimeWarden = "Ice",
			DawnTemplar = "Light",
		}
	do
		local style = Classes[class].style
		TestKit.equal(imbuement.sustained(style).element, element, class)
		TestKit.equal(imbuement.expired(style).element, element, class)
		local plan = imbuement.forEvent(presentation.awakened(1), false, style)
		TestKit.equal(plan and plan.element, element, class)
		plan = imbuement.forEvent(presentation.cast(1, "Awaken"), false, style)
		TestKit.equal(plan and plan.element, element, class)
	end
end

suite["no two classes sound alike: another recording, or the same one clearly higher or lower"] = function()
	for general in ClassVoice.PARTS do
		if SfxConfig.POOLS[general] == nil then
			continue -- ClassLanding: only the three have one
		end
		for i = 1, 4 do
			for j = i + 1, 4 do
				local one = SfxConfig.POOLS[ClassVoice.of(FOUR[i], general)]
				local two = SfxConfig.POOLS[ClassVoice.of(FOUR[j], general)]
				local ratio = one.pitchScale / two.pitchScale
				TestKit.truthy(
					one.primary ~= two.primary or ratio > 1.15 or ratio < 1 / 1.15,
					general .. ": " .. FOUR[i] .. " and " .. FOUR[j]
				)
			end
		end
	end
	for _, class in { "VoltHerald", "RimeWarden", "DawnTemplar" } do
		local heard: { [string]: boolean } = {}
		for _, cue in ClassVoice.CASTS do
			local answer = ClassVoice.of(class, cue)
			TestKit.falsy(heard[answer], class .. " says the same for two abilities")
			heard[answer] = true
		end
	end
end

suite["Awakening makes a different trade of every kit: which slot breaks a guard, pulls, or throws"] = function()
	local seen: { [string]: string } = {}
	for _, class in FOUR do
		local trades = {}
		for slot, id in Styles.defs[Classes[class].style :: string].loadout do
			local base, form = AbilitiesConfig.defs[id], AbilitiesConfig.awakened[id]
			TestKit.equal(form.damage, base.damage, id .. " hits no harder by itself")
			TestKit.equal(form.cooldownSeconds, base.cooldownSeconds, id)
			TestKit.truthy(form.stunSeconds <= base.stunSeconds, id .. " holds no longer")
			local marks = tostring(slot) .. form.shape
			for name, value in
				{
					breaks = form.ignoresBlockStun,
					pulls = form.knockbackToward,
					throws = form.knockbackStuds ~= nil and not form.knockbackToward,
					leaps = (form.lungeStuds or 0) > (base.lungeStuds or 0),
				} :: { [string]: any }
			do
				if value then
					marks ..= " " .. name
				end
			end
			table.insert(trades, marks)
		end
		local kit = table.concat(trades, ", ")
		TestKit.equal(seen[kit], nil, class .. " trades like " .. tostring(seen[kit]))
		seen[kit] = class
	end
end

return suite
