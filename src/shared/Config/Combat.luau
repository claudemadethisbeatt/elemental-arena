--!strict
--[[
	Combat tunables shared by server and client: data only.
	maxHealth is Temporary (docs/DECISIONS.md D-019). No design document defines health yet; 100 is
	the value Developer 2's Steam draft also assumes. Change it here, nowhere else.
]]

export type CombatConfig = {
	maxHealth: number,
}

local CombatConfig: CombatConfig = {
	maxHealth = 100,
}

return table.freeze(CombatConfig)
