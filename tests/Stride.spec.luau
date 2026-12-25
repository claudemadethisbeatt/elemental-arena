--!strict
-- The legs: a foot that is down stays where it is, whichever way and however fast one goes; nothing jumps between standing,
-- walking, running, turning and landing; and everybody is seen to move as they do on their own screen.
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local CFrame = Engine.roblox.CFrame
local Random = Engine.new().environment.Random
local Vector3 = Engine.roblox.Vector3
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }
-- a square R15 leg, joint to joint
local THIGH, SHIN = 0.822, 0.926

type Legs = { stride: any, families: any, foot: any, library: any }
local function legs(): Legs
	local engine = Engine.new()
	return {
		stride = engine.client("Animation/Stride"),
		families = engine.client("Animation/ClipFamilies"),
		foot = engine.client("Audio/FootstepModel"),
		library = engine.client("Animation/ClipLibrary"),
	}
end

-- A body that has been going this way at this pace for a while.
local function going(l: Legs, speed: number, ahead: number, aside: number, turning: number?): any
	local state = l.stride.new()
	for _ = 1, 90 do
		l.stride.step(state, aside * speed, -ahead * speed, turning or 0, 1 / 60)
	end
	return state
end

local function poseOf(l: Legs, class: string, state: any): any
	return l.stride.pose(
		state.phase,
		0.55 + 0.45 * state.weight,
		l.families.getGait(class),
		l.families.getWalk(class),
		state.haste,
		state
	)
end

-- Where an ankle is, from the middle of the hips.
local function ankle(pose: any, side: string): any
	local hip = pose.Root * CFrame.new(if side == "Left" then -0.5 else 0.5, 0, 0)
	local knee = hip * pose[side .. "Leg"] * CFrame.new(0, -THIGH, 0) * pose[side .. "Knee"]
	return knee * CFrame.new(0, -SHIN, 0)
end

suite["a foot that is down stays where it is, for every class, at every pace, forward, backward and to the side"] = function()
	local l = legs()
	local across = math.sqrt(0.5)
	local ways =
		{ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { across, across }, { -across, across } }
	local all, count = 0, 0
	for _, class in FOUR do
		for _, speed in { 8, 14, 20, 24, 29 } do
			for index, way in ways do
				local state = going(l, speed, way[1], way[2])
				local steps = 240
				local dt = 2 * math.pi / l.foot.turning(speed) / steps
				local track, low = {}, math.huge
				for i = 0, steps do
					state.phase = i / steps * 2 * math.pi
					track[i] = ankle(poseOf(l, class, state), "Left").Position
					low = math.min(low, track[i].Y)
				end
				TestKit.truthy(low > -(THIGH + SHIN) - 0.03, class .. " treads into the ground")
				TestKit.truthy(low < -(THIGH + SHIN) + 0.12, class .. " never comes down: " .. low)
				local slides, down = 0, 0
				for i = 0, steps - 1 do
					if track[i].Y < low + 0.05 then
						local moved = (track[i + 1] - track[i]) / dt
						-- the ground goes the other way under the body
						local x = moved.X + way[2] * speed
						local z = moved.Z - way[1] * speed
						slides += math.sqrt(x * x + z * z)
						down += 1
					end
				end
				TestKit.truthy(down >= steps * 0.08, class .. " hovers at " .. speed)
				local share = slides / down / speed
				all += share
				count += 1
				TestKit.truthy(
					share < (if index <= 2 then 0.26 else 0.4),
					string.format(
						"%s at %d, way %d: a foot on the ground slides %.0f %%",
						class,
						speed,
						index,
						share * 100
					)
				)
			end
		end
	end
	TestKit.truthy(all / count < 0.14, "on the whole: " .. all / count)
end

-- How far apart two poses are: the most any joint turns, in degrees, and the most it moves.
local function apart(a: any, b: any): (number, number)
	local turn, move = 0, 0
	for key, at in a do
		local off = at:Inverse() * b[key]
		local _, angle = off:ToAxisAngle()
		turn = math.max(turn, math.deg(math.abs(angle)))
		move = math.max(move, off.Position.Magnitude)
	end
	return turn, move
end

local function whole(pose: any, message: string)
	for key, at in pose do
		for _, number in { at:GetComponents() } do
			TestKit.truthy(number == number and math.abs(number) < 10, message .. ": " .. key)
		end
		TestKit.truthy(math.abs(at.UpVector.Magnitude - 1) < 1e-3, message .. " bends " .. key)
	end
end

suite["nothing jumps: up through every pace and down again, in turns, and from one way straight into the other"] = function()
	local l = legs()
	local rides: { { name: string, at: (t: number) -> (number, number, number) } } = {
		{
			name = "a ramp",
			at = function(t)
				return 0, -29 * math.sin(math.min(1, t / 4) * math.pi), 0
			end,
		},
		{
			name = "stop and go",
			at = function(t)
				return 0, if t % 0.8 < 0.4 then -20 else 0, 0
			end,
		},
		{
			name = "sprint and walk",
			at = function(t)
				return 0, if t % 0.7 < 0.35 then -29 else -8, 0
			end,
		},
		{
			name = "about face",
			at = function(t)
				return 0, if t % 1.2 < 0.6 then -20 else 20, 0
			end,
		},
		{
			name = "side to side",
			at = function(t)
				return if t % 1 < 0.5 then 20 else -20, 0, 0
			end,
		},
		{
			name = "a circle",
			at = function(t)
				return math.cos(t * 3) * 24, math.sin(t * 3) * 24, 5 * math.sin(t * 2)
			end,
		},
	}
	for _, class in FOUR do
		local gait, walk = l.families.getGait(class), l.families.getWalk(class)
		for _, ride in rides do
			for _, fps in { 60, 144 } do
				local state, last = l.stride.new(), nil :: any
				for i = 1, 4 * fps do
					local x, z, turning = ride.at(i / fps)
					l.stride.step(state, x, z, turning, 1 / fps)
					local idle = l.library.computeCombatIdlePose(
						i / fps,
						0,
						l.families.getStancePatch(class),
						class,
						0
					)
					local pose = l.stride.over(idle, state, gait, walk)
					whole(pose, class .. " in " .. ride.name)
					if last then
						local turn, move = apart(last, pose)
						local message = string.format("%s in %s, %.2f s", class, ride.name, i / fps)
						TestKit.truthy(turn < 42 * 60 / fps, message .. ": " .. turn .. " degrees")
						TestKit.truthy(move < 0.2 * 60 / fps, message .. ": " .. move .. " studs")
					end
					last = pose
				end
			end
		end
	end
end

suite["whatever the frame rate does, and whatever it is told, it stays a body"] = function()
	local l = legs()
	local gait, walk = l.families.getGait("VoltHerald"), l.families.getWalk("VoltHerald")
	local state = l.stride.new()
	local roll = Random.new(5)
	for i = 1, 900 do
		local x, z = roll:NextNumber(-150, 150), roll:NextNumber(-150, 150)
		local dt = ({ 0, 1 / 240, 1 / 60, 1 / 15, 0.1 })[i % 5 + 1]
		l.stride.step(state, x, z, roll:NextNumber(-40, 40), dt)
		if i % 40 == 0 then
			l.stride.land(state, 400)
		end
		whole(l.stride.over(l.library.GUARD, state, gait, walk), "frame " .. i)
		TestKit.truthy(state.dip >= 0 and state.dip <= 0.6, "the knees give " .. state.dip)
	end
	-- the knee only bends one way
	for degrees = 0, 350, 10 do
		state = going(l, 29, 1, 0)
		state.phase = math.rad(degrees)
		local pose = poseOf(l, "VoltHerald", state)
		for _, side in { "Left", "Right" } do
			local x = pose[side .. "Knee"]:ToEulerAnglesXYZ()
			TestKit.truthy(x <= 1e-4, side .. " knee the wrong way at " .. degrees)
		end
	end
end

suite["arms against legs, the hips over the foot that stands and down twice in a stride, and a lean that grows with the pace"] = function()
	local l = legs()
	for _, class in FOUR do
		local state = going(l, 20, 1, 0)
		local function at(turn: number): any
			state.phase = turn * 2 * math.pi
			return poseOf(l, class, state)
		end
		-- left foot forward (a quarter turn): the right arm is before the left one
		local pose = at(0.25)
		TestKit.truthy(
			ankle(pose, "Left").Position.Z < ankle(pose, "Right").Position.Z - 0.6,
			class .. ": the left foot leads"
		)
		local left = pose.LeftArm:VectorToWorldSpace(Vector3.new(0, -1, 0)).Z
		local right = pose.RightArm:VectorToWorldSpace(Vector3.new(0, -1, 0)).Z
		TestKit.truthy(right < left, class .. ": and the right arm")
		-- down and up twice
		local lows, before, falling = 0, at(0).Root.Position.Y, false
		for i = 1, 121 do
			local now = at(i / 120).Root.Position.Y
			if now < before - 1e-5 then
				falling = true
			elseif now > before + 1e-5 and falling then
				lows += 1
				falling = false
			end
			before = now
		end
		TestKit.equal(lows, 2, class .. ": the hips sink once for each foot")
		-- a walk is more upright than a run
		local function lean(speed: number): number
			state = going(l, speed, 1, 0)
			local most = 0
			for i = 0, 11 do
				local body = at(i / 12)
				most += (body.Root * body.Waist).UpVector.Z / 12
			end
			return -most
		end
		TestKit.truthy(lean(29) > lean(20) + 0.02, class .. " leans into a run")
	end
	-- backward one does not lean forward, and in a turn one leans into it
	local back = poseOf(l, "InfernoBrawler", going(l, 20, -1, 0))
	local on = poseOf(l, "InfernoBrawler", going(l, 20, 1, 0))
	TestKit.truthy((back.Root * back.Waist).UpVector.Z > (on.Root * on.Waist).UpVector.Z + 0.05)
	local turning = going(l, 26, 1, 0, 3)
	TestKit.truthy(turning.bank > 3, "into a turn to the left: " .. turning.bank)
end

suite["a landing is taken in the knees and is over within half a second; harder falls are taken deeper"] = function()
	local l = legs()
	local deepest = {}
	for i, fall in { 20, 50, 90 } do
		local state = going(l, 20, 1, 0)
		l.stride.land(state, fall)
		local most, over = 0, math.huge
		for frame = 1, 60 do
			l.stride.step(state, 0, -20, 0, 1 / 60)
			most = math.max(most, state.dip)
			if state.dip < 0.02 and over == math.huge and frame > 4 then
				over = frame / 60
			end
		end
		deepest[i] = most
		TestKit.truthy(over < 0.5, "a fall of " .. fall .. " is over after " .. over)
		TestKit.equal(state.dip < 0.02, true, "and stays over")
	end
	TestKit.truthy(deepest[1] > 0.03 and deepest[2] > deepest[1] and deepest[3] > deepest[2])
	TestKit.truthy(deepest[3] < 0.45, "nobody sits down: " .. deepest[3])
end

--------------------------------------------------------------------------------
-- In the game
--------------------------------------------------------------------------------

suite["in the game: landing on the run the legs go on, standing it is a squat; a blow takes over from a stride and gives it back"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine, me = g.engine, g.player
	local animator = engine.client("Animation/ProceduralAnimator")
	engine.advance(4)
	local States = Engine.roblox.Enum.HumanoidStateType
	local changed = Engine.signalOf(me.humanoid, "StateChanged")
	local function fly(speed: number): string?
		me.humanoid.MoveDirection = if speed > 0 then Vector3.new(0, 0, -1) else Vector3.zero
		me.root.AssemblyLinearVelocity = Vector3.new(0, 0, -speed)
		engine.advance(0.6)
		changed:Fire(States.Running, States.Freefall)
		me.root.AssemblyLinearVelocity = Vector3.new(0, -60, -speed)
		engine.advance(0.3)
		me.root.AssemblyLinearVelocity = Vector3.new(0, 0, -speed)
		changed:Fire(States.Freefall, States.Landed)
		engine.advance(1 / 60)
		local playing = animator.requested()
		changed:Fire(States.Landed, States.Running)
		engine.advance(1)
		return playing
	end
	TestKit.equal(fly(0), "Land", "standing")
	TestKit.equal(fly(20), nil, "on the run nothing stops the legs")
	-- a strike out of a run, and back into it: no joint jumps
	local joints = {}
	for _, joint in me.root:GetChildren() do
		if joint:IsA("Motor6D") then
			joints[joint.Name] = joint
		end
	end
	local last: { [string]: any } = {}
	local worst, where = 0, ""
	animator.play("MeleeHit1")
	for i = 1, 90 do
		me.root.AssemblyLinearVelocity = Vector3.new(0, 0, -20)
		engine.advance(1 / 60)
		for name, joint in joints do
			local now = joint.Transform
			if last[name] and i > 12 then -- the blow itself is as quick as it likes
				local _, angle = (last[name]:Inverse() * now):ToAxisAngle()
				if math.deg(math.abs(angle)) > worst then
					worst, where = math.deg(math.abs(angle)), name .. " at frame " .. i
				end
			end
			last[name] = now
		end
	end
	TestKit.truthy(worst < 45, where .. ": " .. worst .. " degrees in a frame")
	TestKit.equal(animator.requested(), nil, "and it runs on")
end

suite["on another screen the same legs: another fighter's stride is as long and as quick as on their own"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine, me = g.engine, g.player
	local other = Play.join(engine, "Other", Vector3.new(6, 3, 8))
	engine.advance(1)
	local mine, theirs =
		engine.client("Animation/ProceduralAnimator"), engine.client("Animation/RemoteAnimator")
	local a, b = mine.stride(), theirs.stride(other.Character)
	for _ = 1, 120 do
		me.root.AssemblyLinearVelocity = Vector3.new(0, 0, -20)
		other.root.AssemblyLinearVelocity = Vector3.new(0, 0, -20)
		engine.advance(1 / 60)
	end
	local far, near = mine.stride() - a, theirs.stride(other.Character) - b
	TestKit.truthy(far > 20, "it ran: " .. far)
	TestKit.truthy(math.abs(far - near) < 0.6, far .. " and " .. near)
end

suite["what hangs from the hips answers a turn and a stop, is never blown through the body, and comes to rest"] = function()
	local engine = Engine.new()
	local model = Engine.roblox.Instance.new("Model")
	for _, name in
		{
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
	do
		local limb = Engine.roblox.Instance.new("Part")
		limb.Name = name
		limb.Parent = model
	end
	model.Parent = engine.workspace
	local dress = engine
		.client("Cosmetics/Dresser")
		.dress(model, "InfernoBrawler.1.Ash", false, true, { level = 1000 })
	-- the longest thing before the hips: an end of the sash
	local sash, long = nil :: any, 0
	for _, part in model.Look:GetChildren() do
		local joint = part:FindFirstChildOfClass("Motor6D")
		if joint and part:GetAttribute("Limb") == "LowerTorso" and joint.C0.Position.Z < -0.9 then
			if part.Size.Y > long then
				sash, long = joint, part.Size.Y
			end
		end
	end
	TestKit.truthy(sash, "an end of a sash")
	local function tip(): any
		return ((sash.C0 * sash.Transform) * CFrame.new(0, -long / 2, 0)).Position
	end
	local now = 10
	local function run(seconds: number, speed: number, turning: number)
		for _ = 1, seconds * 60 do
			now += 1 / 60
			dress.live(now, "calm", speed, turning)
		end
	end
	run(2, 0, 0)
	local rest = tip()
	run(0.4, 20, 4)
	TestKit.truthy(tip().X > rest.X + 0.05, "it lags in a turn to the left")
	run(0.8, 20, -4)
	TestKit.truthy(tip().X < rest.X - 0.05, "and in one to the right")
	run(1, 28, 0)
	local running = tip()
	run(0.12, 0, 0)
	TestKit.truthy(tip().Z < running.Z - 0.08, "it swings on when the legs stop")
	for i = 1, 400 do
		run(1 / 60, i * 7 % 30, math.sin(i) * 30)
		TestKit.truthy(tip().Z < -0.55, "it never goes through the body: " .. tip().Z)
	end
	run(3, 0, 0)
	TestKit.truthy((tip() - rest).Magnitude < 0.08, "and hangs still again")
end

return suite
