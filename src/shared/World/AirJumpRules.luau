--!strict
--[[
	The double jump's rules, pure: one leap in the air per landing, what velocity it gives, and when a press is a new press.
	The client uses them to decide whether to ask; the server uses them to decide whether to allow it and how hard to
	push (Server/AirJumpService). No Roblox types.
]]

local AirJumpRules = {}

AirJumpRules.MIN_AIRBORNE_MS = 120 -- after leaving the ground, so one press never gives both jumps
AirJumpRules.REPEAT_GAP_MS = 90 -- JumpRequest repeats while the key is held; closer together than this is one press
AirJumpRules.PUSH_MS = 90 -- how long the server's push lasts
AirJumpRules.CARRY_MS = 900 -- how long its sideways speed counts as the server's doing
AirJumpRules.JUMP_SCALE = 1.05 -- of the character's own jump speed
AirJumpRules.STEER_SCALE = 1.3 -- of WalkSpeed, toward the held direction
AirJumpRules.CARRY = 0.9 -- share of the existing ground speed that survives a redirect
AirJumpRules.MAX_FLAT_SPEED = 62
AirJumpRules.LEAST_JUMP_SPEED = 5 -- a fighter held still by the server (jump height 0) cannot leap either

-- Combat states in which nobody leaves the ground by their own will.
AirJumpRules.BLOCKED = table.freeze({
	Stunned = true,
	Dead = true,
	Casting = true,
	Charging = true,
	Dashing = true,
	Dodging = true,
	Blocking = true,
} :: { [string]: boolean })

-- The upward speed of the character's own jump.
function AirJumpRules.jumpSpeed(
	useJumpPower: boolean,
	jumpPower: number,
	jumpHeight: number,
	gravity: number
): number
	return if useJumpPower then jumpPower else math.sqrt(math.max(0, 2 * gravity * jumpHeight))
end

-- The velocity after an air jump. Falling is cancelled outright; a rise faster than the jump (a wind current)
-- is kept. Held direction redirects all ground speed, so a mid-air turn is sharp and never slower than a run.
function AirJumpRules.velocity(
	vx: number,
	vy: number,
	vz: number,
	moveX: number,
	moveZ: number,
	walkSpeed: number,
	jumpSpeed: number
): (number, number, number)
	local up = math.max(vy, jumpSpeed * AirJumpRules.JUMP_SCALE)
	local held = math.sqrt(moveX * moveX + moveZ * moveZ)
	local flat =
		math.min(math.sqrt(vx * vx + vz * vz) * AirJumpRules.CARRY, AirJumpRules.MAX_FLAT_SPEED)
	if held < 0.1 then
		local before = math.sqrt(vx * vx + vz * vz)
		if before < 0.01 then
			return 0, up, 0
		end
		return vx / before * flat, up, vz / before * flat
	end
	local speed =
		math.min(math.max(flat, walkSpeed * AirJumpRules.STEER_SCALE), AirJumpRules.MAX_FLAT_SPEED)
	return moveX / held * speed, up, moveZ / held * speed
end

return table.freeze(AirJumpRules)
