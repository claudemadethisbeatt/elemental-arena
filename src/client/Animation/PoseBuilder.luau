--!strict
--[[
	Pose maths shared by every clip: easing curves, 3x3 rotation helpers and the Spec -> Pose compiler.
	See ProceduralAnimator.luau for the runtime and ClipLibrary.luau / ClipFamilies.luau for content.

	build() compiles a small numeric Spec (degrees / studs) into per-joint CFrame deltas:
	  - Foot planting: `drop` (studs the pelvis sinks) solves both knees so both feet stay on the ground
	    (accounting for leg splay and pelvis roll); ankles keep the feet flat.
	  - Aim: `lAimP/lAimY`, `rAimP/rAimY` solve the shoulder so a punch travels along an exact world
	    direction no matter how far the waist/root are coiled.
	  - Head lock: the neck counter-rotates against root + waist so the fighter keeps looking at the
	    target (`hp/hy` are pitch/yaw biases on top of that).

	Sign convention (R15, character faces -Z, CFrame.Angles = Rx * Ry * Rz, degrees in Specs):
	  rp/wp  pitch: negative leans FORWARD          ry/wy yaw: positive turns LEFT, negative turns RIGHT
	  rr/wr  roll: positive tips the head LEFT      hp    head pitch bias: positive looks UP
	  lax/rax arm swing: positive FORWARD           laz/raz arm abduction: right +out, left -out
	  le/re  elbow flex (positive)                  llx/rlx thigh angle from vertical: positive FORWARD
	  lk/rk  knee flex (positive)                   drop  pelvis sink in studs, solves knees (stance mode)
]]

local PoseBuilder = {}

export type JointKey = string

export type Pose = { [JointKey]: CFrame }

export type EaseKind = "windup" | "snap" | "hold" | "follow" | "settle" | "smooth"

export type Keyframe = {
	time: number,
	pose: Pose,
	ease: EaseKind?,
}

export type ClipPhases = {
	anticipation: number,
	snap: number,
	hold: number,
	follow: number,
	settle: number,
}

export type ClipDef = {
	duration: number,
	looped: boolean,
	loopStart: number,
	keyframes: { Keyframe },
	phases: ClipPhases?,
}

export type Spec = {
	drop: number?,
	air: boolean?,
	ox: number?,
	oy: number?,
	oz: number?,
	rp: number?,
	ry: number?,
	rr: number?,
	wp: number?,
	wy: number?,
	wr: number?,
	hp: number?,
	hy: number?,
	lax: number?,
	lay: number?,
	laz: number?,
	le: number?,
	lAimP: number?,
	lAimY: number?,
	rax: number?,
	ray: number?,
	raz: number?,
	re: number?,
	rAimP: number?,
	rAimY: number?,
	llx: number?,
	llz: number?,
	lk: number?,
	lan: number?,
	rlx: number?,
	rlz: number?,
	rk: number?,
	ran: number?,
}

local RAD = math.pi / 180
local DEG = 180 / math.pi
local SNAP_NORM = 1 / (1 - 2 ^ -12)

--------------------------------------------------------------------------------
-- Easing
--------------------------------------------------------------------------------

local function applyEase(rawAlpha: number, kind: EaseKind?): number
	local t = math.clamp(rawAlpha, 0, 1)
	if kind == "windup" then
		-- Slow tight coil: ease-in, softened so the end of the coil does not slam into the strike
		return 0.55 * t * t + 0.45 * t * t * (3 - 2 * t)
	elseif kind == "snap" then
		-- Exponential ease-out: violent near-instant launch, then glued to the peak
		return (1 - 2 ^ (-12 * t)) * SNAP_NORM
	elseif kind == "hold" then
		-- Held impact: creeps the last few percent so the frozen frame still feels alive
		local inv = 1 - t
		return 1 - inv * inv
	elseif kind == "follow" then
		-- easeOutBack: loose whip recovery that overshoots a touch
		local c1 = 1.45
		local c3 = c1 + 1
		local u = t - 1
		return 1 + c3 * u * u * u + c1 * u * u
	elseif kind == "settle" then
		-- Sine in/out: silky bleed into stance or the next move
		return 0.5 - 0.5 * math.cos(math.pi * t)
	end
	return t * t * (3 - 2 * t)
end

--------------------------------------------------------------------------------
-- Rotation maths (3x3 row-major, R = Rx * Ry * Rz, matches CFrame.Angles)
--------------------------------------------------------------------------------

type Mat = { number }

local function matAngles(rx: number, ry: number, rz: number): Mat
	local cx, sx = math.cos(rx * RAD), math.sin(rx * RAD)
	local cy, sy = math.cos(ry * RAD), math.sin(ry * RAD)
	local cz, sz = math.cos(rz * RAD), math.sin(rz * RAD)
	return {
		cy * cz,
		-cy * sz,
		sy,
		sx * sy * cz + cx * sz,
		-sx * sy * sz + cx * cz,
		-sx * cy,
		-cx * sy * cz + sx * sz,
		cx * sy * sz + sx * cz,
		cx * cy,
	}
end

local function matMul(a: Mat, b: Mat): Mat
	local out: Mat = table.create(9, 0)
	for row = 0, 2 do
		for col = 0, 2 do
			out[row * 3 + col + 1] = a[row * 3 + 1] * b[col + 1]
				+ a[row * 3 + 2] * b[col + 4]
				+ a[row * 3 + 3] * b[col + 7]
		end
	end
	return out
end

local function matTranspose(m: Mat): Mat
	return { m[1], m[4], m[7], m[2], m[5], m[8], m[3], m[6], m[9] }
end

-- m^T * v : brings a world-space direction into the frame m describes
local function toLocal(m: Mat, x: number, y: number, z: number): (number, number, number)
	return m[1] * x + m[4] * y + m[7] * z,
		m[2] * x + m[5] * y + m[8] * z,
		m[3] * x + m[6] * y + m[9] * z
end

local function eulerXYZ(m: Mat): (number, number, number)
	local ry = math.asin(math.clamp(m[3], -1, 1))
	local rx = math.atan2(-m[6], m[9])
	local rz = math.atan2(-m[2], m[1])
	return rx * DEG, ry * DEG, rz * DEG
end

-- Unit vector for "pitch degrees up, yaw degrees left of the target direction (-Z)"
local function worldDir(pitch: number, yaw: number): (number, number, number)
	local p, w = pitch * RAD, yaw * RAD
	return -math.cos(p) * math.sin(w), math.sin(p), -math.cos(p) * math.cos(w)
end

--------------------------------------------------------------------------------
-- Pose builder
--------------------------------------------------------------------------------

local THIGH = 1.0
local SHIN = 1.0
local FULL_LEG = THIGH + SHIN

local function num(v: number?): number
	return v or 0
end

local function angles(rx: number, ry: number, rz: number): CFrame
	return CFrame.Angles(rx * RAD, ry * RAD, rz * RAD)
end

-- Vertical reach of a leg posed as Rx(thigh) * Rz(splay) with the knee flexed `kneeDeg`:
--   thigh = cos z cos h,  shin = cos k cos z cos h + sin k sin h
local function legReach(thighDeg: number, kneeDeg: number, zDeg: number): number
	local ch, sh = math.cos(thighDeg * RAD), math.sin(thighDeg * RAD)
	local ck, sk = math.cos(kneeDeg * RAD), math.sin(kneeDeg * RAD)
	local cz = math.cos(zDeg * RAD)
	return THIGH * cz * ch + SHIN * (ck * cz * ch + sk * sh)
end

-- Longest vertical reach this thigh pose can span (knee flexed to the best angle)
local function legMaxReach(thighDeg: number, zDeg: number): number
	local a = math.cos(zDeg * RAD) * math.cos(thighDeg * RAD)
	local b = math.sin(thighDeg * RAD)
	return THIGH * a + SHIN * math.sqrt(a * a + b * b)
end

-- Knee flex that makes the leg span exactly `reach` studs vertically (A cos k + B sin k = C)
local function kneeFor(thighDeg: number, reach: number, zDeg: number): number
	local a = math.cos(zDeg * RAD) * math.cos(thighDeg * RAD)
	local b = math.sin(thighDeg * RAD)
	local r = math.sqrt(a * a + b * b)
	local c = (reach - THIGH * a) / SHIN
	local k = math.atan2(b, a) + math.acos(math.clamp(c / math.max(r, 1e-6), -1, 1))
	return math.max(0, k * DEG)
end

local function solveArm(parent: Mat, aimP: number, aimY: number): (number, number)
	local wx, wy, wz = worldDir(aimP, aimY)
	local dx, dy, dz = toLocal(parent, wx, wy, wz)
	local theta = math.asin(math.clamp(dx, -1, 1))
	local phi = math.atan2(-dz, -dy)
	return phi * DEG, theta * DEG
end

local function clampDeg(v: number, limit: number): number
	return math.clamp(v, -limit, limit)
end

local function build(s: Spec): Pose
	local rp, ry, rr = num(s.rp), num(s.ry), num(s.rr)
	local wp, wy, wr = num(s.wp), num(s.wy), num(s.wr)
	local rootM = matAngles(rp, ry, rr)
	local parentM = matMul(rootM, matAngles(wp, wy, wr))
	local rootT = matTranspose(rootM)
	local yawM = matAngles(0, ry, 0)

	local lh, rh = num(s.llx), num(s.rlx)
	local lk, rk = num(s.lk), num(s.rk)
	local rootY = num(s.oy)
	local drop = s.drop
	if s.air then
		-- airborne: keep authored knees and root height, no foot planting
		rootY = num(s.oy)
	elseif drop ~= nil then
		local lz, rz = num(s.llz), num(s.rlz)
		-- pelvis roll lifts one hip (hips sit +-0.5 studs out); that leg must span that much more
		local rollLift = 0.5 * math.sin(rr * RAD)
		local reach = math.min(
			FULL_LEG - drop,
			legMaxReach(lh, lz) + rollLift,
			legMaxReach(rh, rz) - rollLift
		)
		lk = kneeFor(lh, reach - rollLift, lz)
		rk = kneeFor(rh, reach + rollLift, rz)
		rootY -= FULL_LEG - reach
	else
		local lReach, rReach = legReach(lh, lk, num(s.llz)), legReach(rh, rk, num(s.rlz))
		rootY -= math.max(0, FULL_LEG - math.max(lReach, rReach))
	end

	local pose: Pose = {}
	pose.Root = CFrame.new(num(s.ox), rootY, num(s.oz)) * angles(rp, ry, rr)
	pose.Waist = angles(wp, wy, wr)

	-- Head lock: aim the neck at the target direction regardless of how far the torso is coiled
	local hx, hy, hz = worldDir(num(s.hp), num(s.hy))
	local nx, ny, nz = toLocal(parentM, hx, hy, hz)
	pose.Neck = angles(
		clampDeg(math.atan2(ny, -nz) * DEG, 55),
		clampDeg(math.asin(math.clamp(-nx, -1, 1)) * DEG, 75),
		0
	)

	local lArmX, lArmZ = num(s.lax), num(s.laz)
	if s.lAimP ~= nil then
		lArmX, lArmZ = solveArm(parentM, s.lAimP, num(s.lAimY))
	end
	local rArmX, rArmZ = num(s.rax), num(s.raz)
	if s.rAimP ~= nil then
		rArmX, rArmZ = solveArm(parentM, s.rAimP, num(s.rAimY))
	end
	pose.LeftArm = angles(lArmX, num(s.lay), lArmZ)
	pose.LeftElbow = angles(num(s.le), 0, 0)
	pose.RightArm = angles(rArmX, num(s.ray), rArmZ)
	pose.RightElbow = angles(num(s.re), 0, 0)

	-- Legs keep their authored thigh angle in the yawed pelvis frame, so pelvis pitch/roll never
	-- swings the feet; ankles then level the feet again.
	local function leg(prefix: string, h: number, z: number, k: number, ankle: number?)
		local desired = matMul(yawM, matAngles(h, 0, z))
		local hipX, hipY, hipZ = eulerXYZ(matMul(rootT, desired))
		local shin = matMul(desired, matAngles(-k, 0, 0))
		local footM = if ankle ~= nil
			then matAngles(ankle, 0, 0)
			else matMul(matTranspose(shin), yawM)
		local ax, ay, az = eulerXYZ(footM)
		pose[prefix .. "Leg"] = angles(hipX, hipY, hipZ)
		pose[prefix .. "Knee"] = angles(-k, 0, 0)
		pose[prefix .. "Ankle"] = angles(clampDeg(ax, 45), clampDeg(ay, 30), clampDeg(az, 30))
	end
	leg("Left", lh, num(s.llz), lk, s.lan)
	leg("Right", rh, num(s.rlz), rk, s.ran)
	return pose
end

local function withSpec(base: Spec, over: Spec): Spec
	local out: Spec = table.clone(base)
	for key, value in over :: any do
		(out :: any)[key] = value
	end
	return out
end

-- a + (b - a) * k for every numeric field present in both; fields only in b are kept from b.
-- k > 1 extrapolates, which is how the held impact frame gets its micro-overshoot.
local function lerpSpec(a: Spec, b: Spec, k: number): Spec
	local out: Spec = table.clone(b)
	local bAny = b :: any
	for key, av in a :: any do
		local bv = bAny[key]
		if type(av) == "number" and type(bv) == "number" then
			(out :: any)[key] = av + (bv - av) * k
		end
	end
	return out
end

-- Per-character accessory clearance: bulky head/neck/ear accessories (big hats, wings, headphones)
-- poke through the guard hands. `amount` 0..1 swings both shoulders a little further out and lowers
-- the arms; it is added on top of every pose. Shoulder-only on purpose: a shoulder offset cannot
-- hyperextend an elbow or knee, and the hard caps keep it from ever inverting a joint.
local CLEARANCE_OUT_DEG = 11 -- extra outward abduction at amount 1
local CLEARANCE_LOWER_DEG = 6 -- arm lowered (less forward pitch) at amount 1

local function clearanceOffsets(amount: number): { [JointKey]: CFrame }
	local a = if amount ~= amount then 0 else math.clamp(amount, 0, 1)
	local out, down = CLEARANCE_OUT_DEG * a, -CLEARANCE_LOWER_DEG * a
	return {
		LeftArm = angles(down, 0, -out), -- left arm: Z negative = out
		RightArm = angles(down, 0, out),
	}
end

PoseBuilder.clearanceOffsets = clearanceOffsets
PoseBuilder.CLEARANCE_OUT_DEG = CLEARANCE_OUT_DEG
PoseBuilder.CLEARANCE_LOWER_DEG = CLEARANCE_LOWER_DEG
-- Pose of a clip at time t (clamped to its ends), eased between keyframes. Pure: shared by the local
-- animator and by RemotePoser, which poses OTHER players' rigs.
local function samplePose(clip: ClipDef, t: number): Pose
	local frames = clip.keyframes
	local first, last = frames[1], frames[#frames]
	if t <= first.time then
		return first.pose
	end
	if t >= last.time then
		return last.pose
	end
	local a, b = first, last
	for i = 1, #frames - 1 do
		if t >= frames[i].time and t <= frames[i + 1].time then
			a, b = frames[i], frames[i + 1]
			break
		end
	end
	local alpha = applyEase((t - a.time) / math.max(1e-4, b.time - a.time), b.ease)
	local out: Pose = {}
	for key, pa in a.pose do
		out[key] = pa:Lerp(b.pose[key] or CFrame.identity, alpha)
	end
	return out
end

PoseBuilder.samplePose = samplePose
PoseBuilder.applyEase = applyEase
PoseBuilder.build = build
PoseBuilder.withSpec = withSpec
PoseBuilder.lerpSpec = lerpSpec
PoseBuilder.num = num
PoseBuilder.RAD = RAD
PoseBuilder.DEG = DEG

return PoseBuilder
