--!strict
--[[
	Pure loadout rules for the swappable, level-gated options in Config/Unlocks: one equipped option per
	slot, switchable any time once unlocked. PROVISIONAL: the server should own the real state.
]]

local Unlocks = require("./Config/Unlocks")

export type State = { [string]: string } -- slot -> unlock id

local Loadout = {}

function Loadout.find(id: unknown): Unlocks.Unlock?
	for _, unlock in Unlocks do
		if unlock.id == id then
			return unlock
		end
	end
	return nil
end

function Loadout.isUnlocked(id: unknown, level: unknown): boolean
	local unlock = Loadout.find(id)
	return unlock ~= nil and type(level) == "number" and level >= unlock.level
end

function Loadout.unlockedFor(slot: string, level: unknown): { Unlocks.Unlock }
	local out: { Unlocks.Unlock } = {}
	for _, unlock in Unlocks do
		if unlock.slot == slot and Loadout.isUnlocked(unlock.id, level) then
			table.insert(out, unlock)
		end
	end
	return out
end

-- The first option of every slot (level 1) is the default.
function Loadout.default(): State
	local state: State = {}
	for _, unlock in Unlocks do
		if state[unlock.slot] == nil and unlock.level <= 1 then
			state[unlock.slot] = unlock.id
		end
	end
	return state
end

-- Equip `id` into its slot if the level allows it. Never errors on bad input.
function Loadout.equip(state: State, id: unknown, level: unknown): boolean
	local unlock = Loadout.find(id)
	if unlock == nil or not Loadout.isUnlocked(id, level) then
		return false
	end
	state[unlock.slot] = unlock.id
	return true
end

-- Drop anything the level no longer allows back to the slot default (e.g. after a reset).
function Loadout.sanitize(state: State, level: unknown): State
	local out = Loadout.default()
	for slot, id in state do
		local unlock = Loadout.find(id)
		if unlock and unlock.slot == slot and Loadout.isUnlocked(id, level) then
			out[slot] = id
		end
	end
	return out
end

return Loadout
