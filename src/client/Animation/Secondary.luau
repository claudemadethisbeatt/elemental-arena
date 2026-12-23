--!strict
--[[
	What a body does about its own weight, pure: a torso that leans into a start and rocks out of a stop, a head that is
	last to turn, arms that swing on after the shoulders have stopped. One small spring for each axis, driven by how the
	body really moves (never by a clip), laid over whatever pose is playing.

	Each class carries its weight its own way: Volt is wire, Inferno is muscle that overshoots, Rime does not overshoot at
	all, Dawn takes armour along.
]]

local Secondary = {}

type Weight = { rate: number, damping: number, gain: number }
type Axis = { at: number, speed: number, trail: number }
export type State = {
	pitch: Axis,
	roll: Axis,
	yaw: Axis,
	behindX: number, -- the body's velocity as the shoulders have it so far: a moment late
	behindZ: number,
	heading: number?,
}

local WEIGHTS: { [string]: Weight } = {
	InfernoBrawler = { rate = 15, damping = 0.42, gain = 1 },
	VoltHerald = { rate = 24, damping = 0.38, gain = 0.8 },
	RimeWarden = { rate = 11, damping = 1, gain = 0.5 },
	DawnTemplar = { rate = 9, damping = 0.72, gain = 0.95 },
}
Secondary.WEIGHTS = WEIGHTS

Secondary.MOST = 11 -- degrees of torso, whatever happens to the body
local LATE = 0.13 -- seconds the shoulders are late by
local MOST_PUSH = 60 -- studs/s of difference: a dash; anything harder reads the same
local LEAN = 0.2 -- degrees for each stud/s
local QUIET = 0.05

local function axis(): Axis
	return { at = 0, speed = 0, trail = 0 }
end

function Secondary.new(): State
	return {
		pitch = axis(),
		roll = axis(),
		yaw = axis(),
		behindX = 0,
		behindZ = 0,
		heading = nil,
	}
end

local function spring(a: Axis, target: number, weight: Weight, dt: number)
	-- implicit in the speed, so no frame rate can blow it up
	local k = weight.rate * weight.rate
	local d = 2 * weight.damping * weight.rate
	a.speed = (a.speed + (target - a.at) * k * dt) / (1 + d * dt + k * dt * dt)
	a.at = math.clamp(a.at + a.speed * dt, -Secondary.MOST, Secondary.MOST)
	a.trail += (a.at - a.trail) * math.min(1, dt * weight.rate * 0.45)
end

-- A blow struck or taken, a landing: the torso is given this much speed, in degrees a second.
function Secondary.kick(state: State, pitch: number, yaw: number, roll: number)
	state.pitch.speed += pitch
	state.yaw.speed += yaw
	state.roll.speed += roll
end

-- One step. `x`, `z` are the body's velocity in its own space (forward is -z), `heading` the way it faces in radians.
function Secondary.step(
	state: State,
	class: string,
	x: number,
	z: number,
	heading: number,
	dt: number
)
	if dt <= 0 then
		return
	end
	local weight = WEIGHTS[class] or WEIGHTS.InfernoBrawler
	local catch = 1 - math.exp(-dt / LATE)
	state.behindX += (x - state.behindX) * catch
	state.behindZ += (z - state.behindZ) * catch
	local pushX = math.clamp(x - state.behindX, -MOST_PUSH, MOST_PUSH)
	local pushZ = math.clamp(z - state.behindZ, -MOST_PUSH, MOST_PUSH)
	local turned = 0
	local before = state.heading
	if before then
		turned = (heading - before + math.pi) % (2 * math.pi) - math.pi
	end
	state.heading = heading
	-- pushed forward the shoulders are left behind for an instant, and the spring then carries them through
	spring(state.pitch, pushZ * LEAN * weight.gain, weight, dt)
	spring(state.roll, -pushX * LEAN * weight.gain, weight, dt)
	spring(state.yaw, math.clamp(-math.deg(turned) / dt * 0.018, -8, 8) * weight.gain, weight, dt)
end

-- The turn each joint gets on top of its pose, or nil while the body is quiet.
function Secondary.offsets(state: State): { [string]: CFrame }?
	local p, r, y = state.pitch, state.roll, state.yaw
	if
		math.abs(p.at) < QUIET
		and math.abs(r.at) < QUIET
		and math.abs(y.at) < QUIET
		and math.abs(p.trail) < QUIET
		and math.abs(r.trail) < QUIET
	then
		return nil
	end
	local rad = math.rad
	-- the arms still have what the torso has already given up
	local swing, spread = (p.at - p.trail) * 1.5, (r.at - r.trail) * 1.2
	return {
		Waist = CFrame.Angles(rad(p.at), rad(y.at), rad(r.at)),
		Neck = CFrame.Angles(rad(-p.at * 0.7), rad(-y.at * 0.8), rad(-r.at * 0.6)),
		LeftArm = CFrame.Angles(rad(-swing), 0, rad(spread)),
		RightArm = CFrame.Angles(rad(-swing), 0, rad(spread)),
	}
end

return Secondary
