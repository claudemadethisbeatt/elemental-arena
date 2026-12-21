--!strict
--[[
	A critically cheap spring for interface motion, pure: a value that snaps toward a target with a little overshoot. The
	HUD's bars, plates and banners all move with it, so they share one feel. Stable at any frame time: a long frame is
	taken in small steps.
]]

export type Spring = { value: number, velocity: number }

local Spring = {}

local STEP = 1 / 120

function Spring.new(value: number): Spring
	return { value = value, velocity = 0 }
end

-- `speed` is how fast it goes (higher is snappier), `damping` 1 has no overshoot and 0.6 a visible one.
function Spring.step(
	spring: Spring,
	target: number,
	speed: number,
	damping: number,
	dt: number
): number
	if not (dt > 0) or target ~= target then
		return spring.value
	end
	local left = math.min(dt, 0.25)
	while left > 0 do
		local step = math.min(left, STEP)
		local pull = (target - spring.value) * speed * speed
		spring.velocity += (pull - 2 * damping * speed * spring.velocity) * step
		spring.value += spring.velocity * step
		left -= step
	end
	if math.abs(target - spring.value) < 1e-4 and math.abs(spring.velocity) < 1e-3 then
		spring.value, spring.velocity = target, 0
	end
	return spring.value
end

-- Knock it: it leaves its place and comes back.
function Spring.kick(spring: Spring, velocity: number)
	spring.velocity += velocity
end

return Spring
