--!strict
local CameraFxModel = require("../src/client/Vfx/CameraFxModel")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function run(state: CameraFxModel.State, seconds: number): CameraFxModel.Channels
	local out = CameraFxModel.step(state, 0)
	for _ = 1, math.floor(seconds * 60) do
		out = CameraFxModel.step(state, 1 / 60)
	end
	return out
end

suite["a punch kick moves the view then settles cleanly"] = function()
	local state = CameraFxModel.new(1)
	CameraFxModel.punch(state, CameraFxModel.strikeImpulse(3, "L"))
	local peakPitch = 0
	for _ = 1, 30 do
		local o = CameraFxModel.step(state, 1 / 60)
		peakPitch = math.max(peakPitch, math.abs(o.pitch))
	end
	TestKit.truthy(peakPitch > 0.15, "the dip is visible (" .. tostring(peakPitch) .. ")")
	local settled = run(state, 2.0)
	TestKit.truthy(
		math.abs(settled.pitch) < 0.01 and math.abs(settled.yaw) < 0.01,
		"returns to rest"
	)
	TestKit.truthy(CameraFxModel.isIdle(state), "reports idle after settling")
end

suite["which arm throws the punch decides the twist direction; later stages hit harder"] = function()
	local l = CameraFxModel.strikeImpulse(2, "L")
	local r = CameraFxModel.strikeImpulse(2, "R")
	TestKit.truthy(l.yaw * r.yaw < 0 and l.roll * r.roll < 0, "left and right twist opposite ways")
	TestKit.equal(l.pitch, r.pitch, "dip is the same for both arms")
	local previous = 0
	for stage = 1, 4 do
		local mag = math.abs(CameraFxModel.strikeImpulse(stage, "R").pitch)
		TestKit.truthy(mag > previous, "stage " .. stage .. " dips more")
		previous = mag
	end
	TestKit.truthy(
		math.abs(CameraFxModel.strikeImpulse(4, "R").fov)
			> math.abs(CameraFxModel.strikeImpulse(3, "R").fov) * 1.5,
		"the finisher pinches the FOV hardest"
	)
end

suite["shake decays to zero in the requested time and heavy shakes are deeper"] = function()
	local light = CameraFxModel.new(2)
	local heavy = CameraFxModel.new(2)
	CameraFxModel.shake(light, 0.3, 1.0)
	CameraFxModel.shake(heavy, 1.0, 2.5)
	local lightPeak, heavyPeak = 0, 0
	for _ = 1, 120 do
		local a = CameraFxModel.step(light, 1 / 60)
		local b = CameraFxModel.step(heavy, 1 / 60)
		lightPeak = math.max(lightPeak, math.abs(a.roll) + math.abs(a.yaw))
		heavyPeak = math.max(heavyPeak, math.abs(b.roll) + math.abs(b.yaw))
	end
	TestKit.truthy(heavyPeak > lightPeak * 2, "heavy shake is clearly stronger")
	run(light, 1.2)
	run(heavy, 2.8)
	TestKit.equal(light.trauma, 0)
	TestKit.equal(heavy.trauma, 0)
	TestKit.truthy(CameraFxModel.isIdle(light) and CameraFxModel.isIdle(heavy), "both settle")
end

suite["offsets stay inside hard limits and shake is low frequency, not jitter"] = function()
	local state = CameraFxModel.new(3)
	for _ = 1, 10 do
		CameraFxModel.punch(state, { pitch = 100, yaw = -100, roll = 100, z = 50, fov = -100 })
		CameraFxModel.shake(state, 5, 3)
	end
	local flips, last, lastSign = 0, 0, 0
	for _ = 1, 240 do
		local o = CameraFxModel.step(state, 1 / 60)
		TestKit.truthy(
			math.abs(o.pitch) <= 5 and math.abs(o.yaw) <= 5 and math.abs(o.roll) <= 5,
			"rotation bounded"
		)
		TestKit.truthy(math.abs(o.z) <= 0.9 and math.abs(o.fov) <= 12, "position and fov bounded")
		local d = o.roll - last
		last = o.roll
		if math.abs(d) > 1e-4 then
			local sign = if d > 0 then 1 else -1
			if lastSign ~= 0 and sign ~= lastSign then
				flips += 1
			end
			lastSign = sign
		end
	end
	TestKit.truthy(flips <= 80, "roll reverses " .. flips .. " times in 4 s (a buzz would be 200+)")
end

suite["bad numbers never corrupt the state"] = function()
	local state = CameraFxModel.new(4)
	CameraFxModel.punch(state, { pitch = 0 / 0, yaw = math.huge })
	CameraFxModel.shake(state, 0 / 0, 1)
	CameraFxModel.shake(state, -3, 1)
	local o = CameraFxModel.step(state, 0 / 0)
	for _, v in { o.x, o.y, o.z, o.pitch, o.yaw, o.roll, o.fov } do
		TestKit.truthy(v == v and math.abs(v) < 100, "finite output")
	end
	TestKit.equal(state.trauma, 0)
end

return suite
