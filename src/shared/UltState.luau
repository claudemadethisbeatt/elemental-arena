--!strict
--[[
	Pure per-player ult state the SERVER owns: the charge meter (0-100) and the cooldown. check() is the
	whole validation of an ult request; the weight comes from the player's class on the server, never
	from the client.

	shortcut: nothing grants charge yet (no server combat events), so every life starts with
	UltState.STARTING_METER and the cooldown is the live limiter. Once combat calls grant(), set
	STARTING_METER to 0.
]]

local Classes = require("./Config/Classes")
local PlayerLevel = require("./PlayerLevel")
local UltRules = require("./UltRules")

export type State = { meter: number, readyAt: number }

local UltState = {}

UltState.STARTING_METER = 100

function UltState.new(startingMeter: number?): State
	return { meter = math.clamp(startingMeter or UltState.STARTING_METER, 0, 100), readyAt = 0 }
end

-- The class decides Light or Heavy. Unknown or missing class is the default Inferno Brawler.
function UltState.classFor(classId: unknown): Classes.ClassDef
	return (if type(classId) == "string" then Classes[classId] else nil) or Classes.InfernoBrawler
end

-- Meter points earned by an action, scaled DOWN as the level rises (harder to earn).
function UltState.grant(state: State, points: number, weight: UltRules.Weight, level: unknown)
	if type(points) ~= "number" or points ~= points or points <= 0 then
		return
	end
	state.meter =
		math.min(100, state.meter + points * UltRules.gainScale(weight, PlayerLevel.clamp(level)))
end

-- Light or Heavy comes from the server's class, never from the client
function UltState.weightFor(classId: unknown): UltRules.Weight
	return UltState.classFor(classId).ult.weight
end

-- (allowed, reason). Reasons: "dead", "cooldown", "charge".
function UltState.check(state: State, alive: boolean, now: number): (boolean, string)
	if not alive then
		return false, "dead"
	elseif now < state.readyAt then
		return false, "cooldown"
	elseif state.meter < UltRules.READY_METER then
		return false, "charge"
	end
	return true, "ok"
end

-- Spend the charge and start the cooldown (also used by forced Studio casts).
function UltState.commit(state: State, weight: UltRules.Weight, level: unknown, now: number)
	state.meter = 0
	state.readyAt = now + UltRules.cooldownSeconds(weight, PlayerLevel.clamp(level))
end

-- Studio /cd
function UltState.reset(state: State)
	state.meter = 100
	state.readyAt = 0
end

return UltState
