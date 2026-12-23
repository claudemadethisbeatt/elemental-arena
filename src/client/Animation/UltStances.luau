--!strict
--[[
	How a body rides its Awakened way of moving (Config/UltModes), pure: positions of the limbs from where it is going and
	how fast, not from a clip, so it banks into every turn it really makes.

	  Flight  on the wind: laid out along the way he goes, arms swept back, legs trailing; hanging upright when still
	  Skate   low, one long push after the other, a hand behind the back, leaning into the bend
	  Vigil   upright on nothing, shield arm forward, feet together, hardly moving at all
	Signal has no stance of its own: Volt runs, faster.
]]

local PoseBuilder = require("./PoseBuilder")

type Pose = PoseBuilder.Pose

local UltStances = {}

UltStances.HAS =
	table.freeze({ Flight = true, Skate = true, Vigil = true }) :: { [string]: boolean }

-- `forward`, `side`: where the body goes in its own space, -1 to 1 of its full speed. `climb`: up or down, the same.
-- `turn`: how hard it is turning, -1 (right) to 1 (left).
function UltStances.pose(
	mode: string,
	t: number,
	forward: number,
	side: number,
	climb: number,
	turn: number
): Pose?
	if mode == "Flight" then
		local out = math.clamp(math.max(math.abs(forward), math.abs(side) * 0.8), 0, 1)
		local bob = math.sin(t * 2.6) * (1 - out)
		local kick = math.sin(t * 9) * 3 * out
		return PoseBuilder.build({
			air = true,
			oy = 0.1 * bob,
			rp = -66 * out * math.max(0, forward) + 14 * math.max(0, -forward) + 16 * climb * out,
			rr = -26 * side - 20 * turn * out,
			wp = -6 + 10 * out,
			hp = 40 * out * math.max(0, forward) + 10 * climb,
			lax = 16 - 40 * out + 5 * bob,
			laz = -34 + 16 * out - 12 * climb * (1 - out),
			le = 24 - 14 * out,
			rax = 12 - 40 * out - 5 * bob,
			raz = 34 - 16 * out + 12 * climb * (1 - out),
			re = 24 - 14 * out,
			-- a thigh's angle is the world's, not the body's (PoseBuilder): laid out, the legs trail behind him
			llx = 14
				+ 6 * bob
				- (82 * math.max(0, forward) - 40 * math.max(0, -forward) - 6 * climb) * out,
			lk = 34 - 26 * out + kick,
			rlx = -6
				- 6 * bob
				- (70 * math.max(0, forward) - 34 * math.max(0, -forward) - 6 * climb) * out,
			rk = 46 - 30 * out - kick,
			lan = -34 * out,
			ran = -34 * out,
		})
	elseif mode == "Skate" then
		local fast = math.clamp(math.abs(forward) + math.abs(side) * 0.6, 0, 1)
		-- one push lasts most of a second: down on one edge, the other leg let out long behind
		local push = math.sin(t * 4.1)
		local left, right = math.max(0, push), math.max(0, -push)
		return PoseBuilder.build({
			drop = 0.2 + 0.36 * fast,
			ox = 0.16 * push * fast,
			rr = 7 * push * fast + 24 * turn * fast,
			ry = -8 * push * fast,
			rp = -4 * fast,
			wp = -6 - 26 * fast,
			wy = 12 * push * fast,
			hp = 4,
			lax = -30 + 18 * push,
			laz = -10 - 16 * fast,
			le = 40,
			rax = -20 - 14 * push,
			raz = -24,
			re = 84, -- the one at the small of the back
			llx = 22 - 66 * right * fast,
			llz = -4 - 24 * right * fast,
			rlx = 22 - 66 * left * fast,
			rlz = 4 + 24 * left * fast,
		})
	elseif mode == "Vigil" then
		local breath = math.sin(t * 1.35)
		local on = math.clamp(math.abs(forward) + math.abs(side), 0, 1)
		return PoseBuilder.build({
			air = true,
			oy = 0.12 * breath,
			rp = -9 * on * forward,
			rr = -8 * side,
			ry = -10,
			wp = -3 + 2 * breath,
			lax = 78 + 3 * breath,
			laz = 6,
			le = 52,
			rax = 8 + 3 * breath,
			raz = 26,
			re = 22,
			llx = 6 - 14 * on * math.max(0, forward),
			lk = 16,
			rlx = 2 - 14 * on * math.max(0, forward),
			rk = 26,
			lan = -22,
			ran = -26,
		})
	end
	return nil
end

return table.freeze(UltStances)
