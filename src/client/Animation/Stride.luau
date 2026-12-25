--!strict
--[[
	How a body goes on its feet, pure: the walk, the run, and everything between a standstill and either. Both animators use
	it, the local fighter's and everybody else's, so a fighter moves the same on every screen.

	It begins at the feet, not at the thighs. A foot that is down stays where it is: it goes back under the body exactly as fast
	as the body goes forward. How long it stays down follows from that and from how far this class steps. Then it rolls off
	its toes, comes through bent, and is already on its way back when it lands. The legs are worked out from where the feet are;
	hips, shoulders, arms and head are laid over them, each a little after the one that moves it.

	The way the body goes counts, not the way it faces: backwards the feet land behind it, sideways the hips turn into it.

	`State` is what has to be remembered from frame to frame; `step` moves it on, `pose` draws it.
]]

local FootstepModel = require("../Audio/FootstepModel")
local PoseBuilder = require("./PoseBuilder")

-- A class's own way of going (ClassClips.GAITS and WALKS).
export type Gait = {
	lean: number, -- degrees of forward lean at full pace
	pump: number, -- arm swing
	twist: number, -- of the torso against the stride
	stride: number, -- how far it steps: degrees of thigh, for the longest legs' worth
	bounce: number, -- studs the hips rise and fall
	elbow: number, -- how bent the arms are carried
	arm: number, -- how far forward, and how far from the body
	wide: number,
	sway: number, -- degrees the hips go over the foot that stands
}

export type State = {
	phase: number, -- of the stride, in radians; Audio/FootstepModel says when a foot lands
	weight: number, -- 0 standing, 1 going
	haste: number, -- 0 a walk, 1 a run
	speed: number, -- the pace the legs go at, a moment behind the body's
	ahead: number, -- the way it goes, in its own space: 1 forward, -1 backward
	aside: number, -- 1 to the right
	bank: number, -- degrees it leans into a turn
	dip: number, -- studs the legs still give after a landing
	sinking: number, -- and how fast
}

local Stride = {}

local STANDING = 1.5 -- studs a second below which nobody walks
local FULL = 14 -- and this much more is the whole of a stride
local START, STOP = 0.16, 0.17 -- seconds from standing to going, and back
local HASTE_RATE = 8
local PACE = 18 -- how quickly the legs take up another pace, a second
local TURN_INTO = 8 -- how quickly the feet take up another direction

local STROLL, RUN = 21, 27 -- studs a second: up to one a fighter walks, from the other it runs

-- A square R15 leg from joint to joint, as it really is: hip to knee, knee to ankle.
local THIGH, SHIN = 0.822, 0.926
local LEG = THIGH + SHIN
local HIP = 0.5 -- from the middle to a hip
local TRACK = 0.86 -- the feet land a little nearer to the line one goes along than the hips are
local EASY, STRETCHED = LEG * 0.87, LEG * 0.992 -- past the first a leg gives less and less, and it is never quite straight
local LONGEST = 2.1 -- studs from where a foot lands to where it leaves, for a stride of 46 degrees
local MOST_DOWN, LEAST_DOWN = 0.62, 0.145 -- the share of a stride a foot is on the ground
local BEFORE = 0.43 -- the share of the step that lies before the hips

local TAU = math.pi * 2

local function mix(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function smooth(from: number, to: number, value: number): number
	local t = math.clamp((value - from) / (to - from), 0, 1)
	return t * t * (3 - 2 * t)
end

function Stride.new(): State
	return {
		phase = 0,
		weight = 0,
		haste = 0,
		speed = 0,
		ahead = 1,
		aside = 0,
		bank = 0,
		dip = 0,
		sinking = 0,
	}
end

-- How much of a run a speed is: 0 a walk, 1 a run.
function Stride.haste(speed: number): number
	return math.clamp((speed - STROLL) / (RUN - STROLL), 0, 1)
end

-- A landing: the legs take `fall` studs a second.
function Stride.land(state: State, fall: number)
	state.sinking = math.max(state.sinking, math.min(fall, 90) * 0.13)
end

-- One step. `x`, `z`: the body's velocity in its own space (forward is -z). `turning`: how fast it turns, in radians a second,
-- to the left positive.
function Stride.step(state: State, x: number, z: number, turning: number, dt: number)
	if dt <= 0 then
		return
	end
	local speed = math.sqrt(x * x + z * z)
	local wanted = 0
	state.haste += math.clamp(Stride.haste(speed) - state.haste, -HASTE_RATE * dt, HASTE_RATE * dt)
	if speed > STANDING then
		wanted = math.clamp((speed - STANDING) / FULL, 0, 1)
		state.phase += dt * FootstepModel.turning(speed)
		-- the first step out of a standstill is taken the way it goes; after that the feet change over
		local starts = state.weight < 0.02
		local catch = if starts then 1 else 1 - math.exp(-dt * TURN_INTO)
		-- the pace the legs are drawn for; who stops dead comes to rest out of the step they were in
		state.speed += (speed - state.speed) * (if starts then 1 else 1 - math.exp(-dt * PACE))
		state.ahead += (-z / speed - state.ahead) * catch
		state.aside += (x / speed - state.aside) * catch
	end
	if wanted > state.weight then
		state.weight = math.min(wanted, state.weight + dt / START)
	else
		state.weight = math.max(wanted, state.weight - dt / STOP)
	end
	local lean = math.clamp(turning * speed * 0.075, -9, 9)
	state.bank += (lean - state.bank) * (1 - math.exp(-dt * 7))
	-- the give of the knees: a spring that is stopped before it swings back
	state.sinking += (-state.dip * 190 - state.sinking * 24) * dt
	state.dip = math.clamp(state.dip + state.sinking * dt, 0, 0.6)
	if state.dip <= 0 then
		state.sinking = math.max(0, state.sinking)
	end
end

-- Where a foot is at `at` of its own cycle (0: it lands; `down`: it leaves), as shares of the step: how far before the hips
-- (1 - BEFORE behind them at the end), how high (0 to 1), and how its sole is turned, in degrees, toes up positive.
local function footAt(at: number, down: number): (number, number, number)
	if at < down then
		local t = at / down
		-- heel first, flat, and off the toes
		local sole = mix(13, 0, smooth(0, 0.2, t)) - 38 * smooth(0.62, 1, t)
		return BEFORE - t, 0, sole
	end
	local t = (at - down) / (1 - down)
	-- it leaves and lands going back with the ground, as far as a leg can follow: no jerk at either end
	local pace = math.max(-2.6, -(1 - down) / down)
	local t2, t3 = t * t, t * t * t
	local from, to = BEFORE - 1, BEFORE
	local forward = (2 * t3 - 3 * t2 + 1) * from
		+ (t3 - 2 * t2 + t) * pace
		+ (3 * t2 - 2 * t3) * to
		+ (t3 - t2) * pace
	-- higher in the first half, when the heel comes up behind
	local lift = math.sin(math.pi * t) ^ 2 * (1 + 0.45 * math.cos(math.pi * t))
	return forward, lift, mix(-38, 13, smooth(0.1, 0.85, t))
end

-- A whole body in the middle of its stride. `amp`, 0 to 1, is how much of it is drawn. Without a state it goes straight ahead.
function Stride.pose(
	phase: number,
	amp: number,
	gait: Gait,
	walk: Gait,
	haste: number,
	state: State?
): PoseBuilder.Pose
	local h = haste
	local function of(name: string): number
		return mix((walk :: any)[name], (gait :: any)[name], h)
	end
	local ahead, aside = 1, 0
	local bank, dip, speed = 0, 0, mix(20, 29, h)
	if state then
		ahead, aside, bank, dip = state.ahead, state.aside, state.bank, state.dip
		speed = math.max(STANDING, state.speed)
	end
	-- to the side the hips turn into it, as far as they go; backwards they turn the other way
	local hips = -30 * aside * math.clamp(ahead * 3 + 1, -1, 1) -- degrees, to the left positive

	-- the step: as long as this class steps, and then as long on the ground as the ground's pace asks
	local around = speed * TAU / FootstepModel.turning(speed) -- studs in a whole stride
	local longest = LONGEST * math.clamp(of("stride") / 46, 0.88, 1.06)
	local down = math.clamp(longest / around, LEAST_DOWN, MOST_DOWN)
	local long = math.min(longest, down * around)
	local cycle = (phase - math.pi / 2) / TAU
	local bounce = of("bounce")
	-- walking the hips are lowest as a foot lands; running, when that foot carries the whole body
	local lowest = phase - math.pi / 2 - TAU * down * 0.5 * mix(0.35, 1, h)
	local sink = 0.14 + bounce * (0.5 + 0.5 * math.cos(2 * lowest)) + dip
	local lift = mix(0.36, 0.56, h) * math.clamp(of("stride") / 42, 0.75, 1.2)

	local s, c = math.sin(phase), math.cos(phase)
	local onLeft = math.cos(phase - math.pi / 2 - TAU * down * 0.5) -- 1 with the left foot under the body, -1 the right
	local spec: { [string]: any } = { air = true }
	spec.ox = -onLeft * 0.05 * mix(1.4, 0.6, h) * amp
	spec.oy = -sink * amp - (1 - amp) * 0.06
	spec.rp = -8 * (0.35 + 0.65 * h) * amp * ahead
	spec.ry = (-s * mix(7, 9, h) + hips) * amp
	spec.rr = (-onLeft * (of("sway") + 1.6) + bank * 0.4 - aside * 3) * amp

	-- the legs, each from where its hip really is to where its foot is
	local yaw, roll = math.rad(spec.ry), math.rad(spec.rr)
	for _, leg in
		{ { key = "l", at = cycle % 1, out = -1 }, { key = "r", at = (cycle + 0.5) % 1, out = 1 } }
	do
		local forward, up, sole = footAt(leg.at, down)
		sole *= amp * math.max(0, ahead)
		-- off the toes the ankle rises, though the foot is still down
		local rolled = 0.34 * math.sin(math.rad(math.max(0, -sole)))
		local ankle = up * lift * amp + rolled * (1 - math.min(1, up))
		local reach = forward * long
		local hip = leg.out * HIP
		local toSide = reach * aside - spec.ox + hip * (TRACK - math.cos(yaw))
		local toFront = reach * ahead - hip * math.sin(yaw)
		local below = LEG + spec.oy - ankle + hip * math.sin(roll)
		-- as the turned hips see it
		local front = toFront * math.cos(yaw) - toSide * math.sin(yaw)
		local across = toSide * math.cos(yaw) + toFront * math.sin(yaw)
		local far = math.sqrt(front * front + across * across + below * below)
		if far > EASY then
			-- a knee that is stopped dead just before it is straight snaps; this one comes to rest there
			far = STRETCHED - (STRETCHED - EASY) * math.exp((EASY - far) / (STRETCHED - EASY))
		end
		local knee = math.acos(
			math.clamp((far * far - THIGH * THIGH - SHIN * SHIN) / (2 * THIGH * SHIN), -1, 1)
		)
		local straight = THIGH + SHIN * math.cos(knee)
		local splay = math.asin(math.clamp(across / straight, -0.6, 0.6))
		spec[leg.key .. "lz"] = math.deg(splay)
		spec[leg.key .. "k"] = math.deg(knee)
		spec[leg.key .. "sole"] = sole
		local bend = math.atan2(SHIN * math.sin(knee), straight * math.cos(splay))
		spec[leg.key .. "lx"] = math.deg(math.atan2(front, below) + bend)
	end

	-- everything above the legs follows them, each part a little later than the one below it
	local late, later = math.sin(phase - 0.24), math.sin(phase - 0.55)
	local lean, twist = of("lean"), of("twist")
	spec.wp = (-lean * math.max(-0.35, ahead) - 1.6 * math.cos(2 * lowest)) * amp
	spec.wy = (late * twist - hips * 0.85) * amp
	spec.wr = (onLeft * (of("sway") * 0.8 + 1.2) + bank * 0.6 - aside * 4) * amp
	spec.hp = 1.2 * math.cos(2 * lowest - 0.5) * amp
	-- an arm goes further back than forward, and its elbow closes as it comes up
	local pump, elbow, arm, wide = of("pump"), of("elbow"), of("arm"), of("wide")
	local swing = pump * amp * math.max(0.45, math.abs(ahead))
	local flex = mix(13, 19, h) * amp
	spec.lax = arm - late * swing - 0.12 * swing * c * c
	spec.rax = arm + late * swing - 0.12 * swing * c * c
	spec.lay, spec.ray = late * 6 * amp, late * 6 * amp
	spec.laz, spec.raz = wide, -wide
	spec.le = math.max(4, elbow - later * flex)
	spec.re = math.max(4, elbow + later * flex)
	return PoseBuilder.build(spec :: any)
end

-- Is it on its way, or still coming to a stop?
function Stride.isGoing(state: State): boolean
	return state.weight > 0.005
end

-- The stride over the pose of somebody who stands, as far as they are going.
function Stride.over(
	standing: PoseBuilder.Pose,
	state: State,
	gait: Gait,
	walk: Gait
): PoseBuilder.Pose
	if not Stride.isGoing(state) then
		return standing
	end
	local weight = state.weight * state.weight * (3 - 2 * state.weight)
	local going =
		Stride.pose(state.phase, 0.55 + 0.45 * state.weight, gait, walk, state.haste, state)
	local out: PoseBuilder.Pose = {}
	for key, at in going do
		out[key] = (standing[key] or CFrame.identity):Lerp(at, weight)
	end
	return out
end

return Stride
