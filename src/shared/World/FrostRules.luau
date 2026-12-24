--!strict
--[[
	Who may walk on Mirrormere, pure. A Rime Warden's step freezes the open water under it: for the look of it and the way
	across, never for a fight. It is no faster than the shore, it ends with the first blow, in a duel and with an Awakening,
	and it is found nowhere but on this one lake.

	Places here are the valley's own studs. `feet` is the height of the soles.
]]

local CombatLock = require("../CombatLock")
local WorldShape = require("./WorldShape")

export type Look = { classId: string?, x: number, z: number, feet: number, on: boolean }

local FrostRules = {}

FrostRules.CLASS = "RimeWarden"
FrostRules.ATTRIBUTE = "FrostStep" -- on the body of one who may, written by the server

local lake: WorldShape.Pool? = nil
for _, pool in WorldShape.POOLS do
	if pool.name == "Mere" then
		lake = pool
	end
end
assert(lake, "Mirrormere has no water")
FrostRules.X, FrostRules.Z, FrostRules.RADIUS = lake.x, lake.z, lake.radius
FrostRules.TOP = lake.level + 0.04 -- where the soles stand

local MARGIN = 14 -- studs of shore on which it is already there, so that the first step holds
local BELOW = 0.35 -- soles this far under the water are in it: nobody is lifted out
local SINKING = 1.1 -- and one who stood on it has gone through by now

-- Does the ice hold this fighter? `facts` are Shared/CombatLock's; what they do with their hands is no matter, only
-- whether they fight.
function FrostRules.holds(look: Look, facts: CombatLock.Facts): boolean
	if look.classId ~= FrostRules.CLASS then
		return false
	end
	local dx, dz = look.x - FrostRules.X, look.z - FrostRules.Z
	if dx * dx + dz * dz > (FrostRules.RADIUS + MARGIN) ^ 2 then
		return false
	end
	if look.feet < FrostRules.TOP - (if look.on then SINKING else BELOW) then
		return false
	end
	local peaceful = table.clone(facts)
	peaceful.combatState = nil
	return facts.combatState ~= "Stunned" and CombatLock.reason(peaceful) == nil
end

-- Is there open water under this place, for the frost to show on?
function FrostRules.overWater(x: number, z: number): boolean
	local dx, dz = x - FrostRules.X, z - FrostRules.Z
	return dx * dx + dz * dz < FrostRules.RADIUS ^ 2
		and WorldShape.height(x, z) < FrostRules.TOP - 0.3
end

return table.freeze(FrostRules)
