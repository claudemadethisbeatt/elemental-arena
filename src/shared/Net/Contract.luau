--!strict
--[[
	The network contract: every remote the game uses, declared once. Pure data plus validators.
	The server creates one RemoteEvent per entry in ReplicatedStorage.Remotes at startup, so this
	file is the only list of remotes. Conventions: docs/ARCHITECTURE.md, "Network contract".

	Phase 0 declares one remote, ActionRequest, so the validation and rate-limit pipeline exists
	and is tested before combat uses it. No server handler is registered yet: requests are
	validated, rate limited and then dropped.
]]

local Check = require("./Check")

export type Direction = "ClientToServer" | "ServerToClient"

export type Remote = {
	name: string,
	direction: Direction,
	-- Client-to-server only: requests allowed per second and burst size, per player.
	perSecond: number?,
	burst: number?,
	-- Client-to-server only: true when the payload is acceptable. Never errors.
	validate: ((payload: unknown) -> boolean)?,
}

-- Action names: agent Recommendation matching the Phase 1 acceptance criteria (docs/DEVELOPMENT_ROADMAP.md).
local ACTIONS: { [string]: boolean } = table.freeze({
	LightAttack = true,
	BlockStart = true,
	BlockEnd = true,
	Dash = true,
	Ability = true,
})

local ACTION_REQUEST_KEYS: { [string]: boolean } = table.freeze({ action = true, seq = true })

-- seq lets the server drop duplicated or reordered requests. 2^31 - 1 keeps it a safe integer.
local MAX_SEQ = 2147483647

local function validateActionRequest(payload: unknown): boolean
	if not Check.hasOnlyKeys(payload, ACTION_REQUEST_KEYS) then
		return false
	end
	local request = payload :: { [string]: unknown }
	return Check.isOneOf(request.action, ACTIONS) and Check.isInteger(request.seq, 0, MAX_SEQ)
end

local Contract = {}

Contract.ACTIONS = ACTIONS

local remotes: { [string]: Remote } = {
	ActionRequest = {
		name = "ActionRequest",
		direction = "ClientToServer",
		perSecond = 20,
		burst = 10,
		validate = validateActionRequest,
	},
}
for _, remote in remotes do
	table.freeze(remote)
end
Contract.remotes = table.freeze(remotes)

return table.freeze(Contract)
