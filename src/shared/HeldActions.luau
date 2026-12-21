--!strict
--[[
	Which semantic actions are held, and by whom, for on-screen controls. Pure, so every way a hold can end is
	testable without Roblox (src/client/Input.luau feeds it).

	An action counts as held while at least one owner (a button, a finger) holds it. The first owner's press sends the
	press; the last owner's release sends the release; anything in between sends nothing. So two fingers on one
	button, a repeated press event, or a release nobody asked for can never send a second press or a stray release,
	and a control that disappears while held can be let go in one call. The server stays the authority: a duplicate
	would be refused there anyway, this only keeps the client from sending it.
]]

export type HeldActions = {
	-- action -> set of owners holding it
	holders: { [string]: { [any]: boolean } },
}

local HeldActions = {}

function HeldActions.new(): HeldActions
	return { holders = {} }
end

-- True when this press starts the action: no other owner was holding it.
function HeldActions.press(state: HeldActions, action: string, owner: any): boolean
	local owners = state.holders[action]
	if owners == nil then
		owners = {}
		state.holders[action] = owners
	end
	local first = next(owners :: any) == nil
	owners[owner] = true
	return first
end

-- True when this release ends the action: the owner held it and was the last to. False for an owner that did not
-- hold it (a release nobody pressed) or while another owner still does.
function HeldActions.release(state: HeldActions, action: string, owner: any): boolean
	local owners = state.holders[action]
	if owners == nil or not owners[owner] then
		return false
	end
	owners[owner] = nil
	if next(owners :: any) == nil then
		state.holders[action] = nil
		return true
	end
	return false
end

-- Lets go of everything one owner holds (its control was hidden, destroyed, or its finger lifted somewhere
-- unseen). Returns the actions that ended: those no other owner still holds.
function HeldActions.releaseOwner(state: HeldActions, owner: any): { string }
	local ended: { string } = {}
	for action, owners in state.holders do
		if owners[owner] then
			owners[owner] = nil
			if next(owners :: any) == nil then
				state.holders[action] = nil
				table.insert(ended, action)
			end
		end
	end
	table.sort(ended)
	return ended
end

-- Lets go of everything (focus lost, the HUD closed). Returns every action that was held, once each.
function HeldActions.releaseAll(state: HeldActions): { string }
	local ended: { string } = {}
	for action in state.holders do
		table.insert(ended, action)
	end
	table.clear(state.holders)
	table.sort(ended)
	return ended
end

function HeldActions.isHeld(state: HeldActions, action: string): boolean
	return state.holders[action] ~= nil
end

return table.freeze(HeldActions)
