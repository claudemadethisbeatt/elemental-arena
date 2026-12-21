--!strict
--[[
	Pure camera-feel model: damped springs for punch kicks plus trauma-based low-frequency shake.
	No Roblox APIs, so Lune can test that kicks return cleanly, shake decays and amplitudes stay bounded.

	Weight comes from two clean motions, never from jitter:
	  * punch  - an impulse into critically-ish damped springs (dip, twist, roll, lunge, FOV pinch) that
	             overshoots slightly and settles
	  * shake  - slow Perlin noise (about 4-6 Hz) scaled by trauma squared; heavy ults feel deep, not buzzy
	Units: studs for position, degrees for rotation and FOV.
]]

export type Channels = {
	x: number,
	y: number,
	z: number,
	pitch: number,
	yaw: number,
	roll: number,
	fov: number,
}

export type State = {
	pos: Channels,
	vel: Channels,
	trauma: number,
	decay: number, -- trauma lost per second
	time: number,
	seed: number,
	lowFrequency: boolean,
}

local STIFFNESS = 150
local DAMPING = 2 * math.sqrt(STIFFNESS) * 0.6 -- slightly underdamped: one soft overshoot, then rest

local MAX_POS = 0.9 -- studs
local MAX_ROT = 5 -- degrees
local MAX_FOV = 12 -- degrees

local CameraFxModel = {}

local function zero(): Channels
	return { x = 0, y = 0, z = 0, pitch = 0, yaw = 0, roll = 0, fov = 0 }
end

function CameraFxModel.new(seed: number?): State
	return {
		pos = zero(),
		vel = zero(),
		trauma = 0,
		decay = 1,
		time = 0,
		seed = seed or 0,
		lowFrequency = false,
	}
end

local CHANNELS = { "x", "y", "z", "pitch", "yaw", "roll", "fov" }

local function finite(v: number): number
	if v ~= v or v == math.huge or v == -math.huge then
		return 0
	end
	return v
end

-- Add an impulse (same units as the channel, per second). Non-finite values are ignored.
function CameraFxModel.punch(state: State, impulse: { [string]: number })
	for _, channel in CHANNELS do
		local amount = impulse[channel]
		if amount ~= nil then
			local vel: any = state.vel
			vel[channel] += finite(amount) * 10
		end
	end
end

-- Directional kick for a thrown punch: which arm throws it twists and rolls the view the opposite way,
-- harder combo stages dip and lunge more. `weight` scales everything (health tier, ult, etc).
function CameraFxModel.strikeImpulse(
	stage: number,
	arm: string,
	weight: number?
): { [string]: number }
	local s = math.clamp(math.floor(stage), 1, 4)
	local w = (weight or 1) * (0.7 + 0.3 * s)
	local side = if arm == "L" then 1 else -1
	return {
		pitch = -0.7 * w, -- dip
		yaw = -0.55 * side * w, -- twist away from the throwing arm
		roll = 0.65 * side * w,
		z = -0.05 * w, -- lunge forward (camera-space -Z)
		fov = -0.35 * w * (if s == 4 then 1.6 else 1),
	}
end

-- Finisher that connects (MeleeHit4): FOV pinch and a directional roll away from the throwing side.
function CameraFxModel.finisherImpulse(side: number): { [string]: number }
	local s = if side < 0 then -1 else 1
	return { fov = -1.1, roll = 0.55 * s, pitch = -0.45, yaw = -0.3 * s, z = -0.06 }
end

-- Heavy hit-confirm: bigger dip + FOV pinch and a short deep shake.
function CameraFxModel.impactImpulse(weight: number): { [string]: number }
	local w = math.clamp(weight, 0, 2)
	return { pitch = -1.2 * w, z = -0.08 * w, fov = -1.1 * w }
end

-- Add shake. `seconds` is the time to decay to zero; heavy shakes use deeper (slower) noise.
function CameraFxModel.shake(state: State, intensity: number, seconds: number)
	local amount = math.max(0, finite(intensity))
	if amount <= 0 then
		return
	end
	local duration = math.max(0.05, finite(seconds))
	state.trauma = math.min(1.5, state.trauma + amount)
	state.decay = math.max(state.decay, state.trauma / duration)
	state.lowFrequency = state.lowFrequency or amount >= 0.6
end

local function noise(state: State, channel: number, rate: number): number
	return math.noise(state.time * rate, state.seed + channel * 7.31, 0.5) * 2
end

-- Advance by dt seconds and return the offsets to apply this frame.
function CameraFxModel.step(state: State, dt: number): Channels
	local step = math.clamp(finite(dt), 0, 0.05)
	-- two substeps keep the spring stable at low frame rates
	local pos: any, vel: any = state.pos, state.vel
	for _ = 1, 2 do
		local h = step / 2
		for _, channel in CHANNELS do
			local v = vel[channel] + (-STIFFNESS * pos[channel] - DAMPING * vel[channel]) * h
			vel[channel] = v
			pos[channel] = pos[channel] + v * h
		end
	end

	state.time += step
	local out = zero()
	for _, channel in CHANNELS do
		(out :: any)[channel] = pos[channel]
	end

	if state.trauma > 0 then
		state.trauma = math.max(0, state.trauma - state.decay * step)
		local amp = state.trauma * state.trauma
		local rate = if state.lowFrequency then 4.2 else 6.0
		out.x += noise(state, 1, rate) * 0.22 * amp
		out.y += noise(state, 2, rate) * 0.22 * amp
		out.pitch += noise(state, 3, rate) * 1.1 * amp
		out.yaw += noise(state, 4, rate) * 1.2 * amp
		out.roll += noise(state, 5, rate) * 1.7 * amp
		out.fov += noise(state, 6, rate) * 0.9 * amp
		if state.trauma <= 0 then
			state.decay = 1
			state.lowFrequency = false
		end
	end

	out.x = math.clamp(out.x, -MAX_POS, MAX_POS)
	out.y = math.clamp(out.y, -MAX_POS, MAX_POS)
	out.z = math.clamp(out.z, -MAX_POS, MAX_POS)
	out.pitch = math.clamp(out.pitch, -MAX_ROT, MAX_ROT)
	out.yaw = math.clamp(out.yaw, -MAX_ROT, MAX_ROT)
	out.roll = math.clamp(out.roll, -MAX_ROT, MAX_ROT)
	out.fov = math.clamp(out.fov, -MAX_FOV, MAX_FOV)
	return out
end

-- True once everything has settled so the applier can stop touching the camera.
function CameraFxModel.isIdle(state: State): boolean
	if state.trauma > 0 then
		return false
	end
	for _, channel in CHANNELS do
		if
			math.abs((state.pos :: any)[channel]) > 1e-3
			or math.abs((state.vel :: any)[channel]) > 1e-2
		then
			return false
		end
	end
	return true
end

return CameraFxModel
