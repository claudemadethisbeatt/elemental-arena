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

local ACTION_REQUEST_KEYS: { [string]: boolean } =
	table.freeze({ action = true, seq = true, slot = true })

-- seq lets the server drop duplicated or reordered requests. 2^31 - 1 keeps it a safe integer.
local MAX_SEQ = 2147483647

local function validateActionRequest(payload: unknown): boolean
	if not Check.hasOnlyKeys(payload, ACTION_REQUEST_KEYS) then
		return false
	end
	local request = payload :: { [string]: unknown }
	if
		not (Check.isOneOf(request.action, ACTIONS) and Check.isInteger(request.seq, 0, MAX_SEQ))
	then
		return false
	end
	-- `slot` (1-3) says which ability an "Ability" request means, and appears on nothing else
	if request.slot ~= nil then
		return request.action == "Ability" and Check.isInteger(request.slot, 1, 3)
	end
	return true
end

-- RequestUltCast: intent only. The server derives level, class, weight, charge and cooldown itself.
local ULT_REQUEST_KEYS: { [string]: boolean } = table.freeze({ seq = true })

local function validateUltRequest(payload: unknown): boolean
	if not Check.hasOnlyKeys(payload, ULT_REQUEST_KEYS) then
		return false
	end
	return Check.isInteger((payload :: { [string]: unknown }).seq, 0, MAX_SEQ)
end

-- StudioDebugRequest: Studio-only tools (the server registers no handler on live servers, so a live
-- server drops it as Unhandled). All keys optional, at least one required.
local DEBUG_KEYS: { [string]: boolean } = table.freeze({
	level = true,
	classId = true,
	resetUlt = true,
	fireUlt = true,
	serverTier = true,
})
local MAX_DEBUG_STRING = 32

local function validateDebugRequest(payload: unknown): boolean
	if not Check.hasOnlyKeys(payload, DEBUG_KEYS) then
		return false
	end
	local request = payload :: { [string]: unknown }
	if next(request) == nil then
		return false
	end
	if request.level ~= nil and not Check.isInteger(request.level, 1, 250) then
		return false
	end
	for _, key in { "classId", "serverTier" } do
		local value = request[key]
		if
			value ~= nil
			and not (type(value) == "string" and #value >= 1 and #value <= MAX_DEBUG_STRING)
		then
			return false
		end
	end
	for _, key in { "resetUlt", "fireUlt" } do
		local value = request[key]
		if value ~= nil and type(value) ~= "boolean" then
			return false
		end
	end
	return true
end

-- SpawnDummy fires with no payload (or an empty table)
local function validateEmpty(payload: unknown): boolean
	return payload == nil or Check.hasOnlyKeys(payload, {})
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
	RequestUltCast = {
		name = "RequestUltCast",
		direction = "ClientToServer",
		perSecond = 2,
		burst = 2,
		validate = validateUltRequest,
	},
	StudioDebugRequest = {
		name = "StudioDebugRequest",
		direction = "ClientToServer",
		perSecond = 10,
		burst = 10,
		validate = validateDebugRequest,
	},
	-- The start menu's PLAY button: begin the first sky-drop (later respawns drop automatically)
	RequestSkyDrop = {
		name = "RequestSkyDrop",
		direction = "ClientToServer",
		perSecond = 1,
		burst = 2,
		validate = validateEmpty,
	},
	-- A click or tap during the sky-drop dive or just after landing: blast everything nearby. The request
	-- carries nothing; the server reads the drop state itself (DropBlastRules.canFire)
	DropBlast = {
		name = "DropBlast",
		direction = "ClientToServer",
		perSecond = 2,
		burst = 2,
		validate = validateEmpty,
	},
	SpawnDummy = {
		name = "SpawnDummy",
		direction = "ClientToServer",
		perSecond = 1,
		burst = 2,
		validate = validateEmpty,
	},
	-- Server to everyone: a melee or ability hit landed. Payload table (ability = 1-3 when an ability hit):
	--   { stage = 1-4, ability = 1-3 or nil, attacker = Model, target = Model, damage = number, vx, vz, killed }
	-- Every client plays the impact VFX and damage number; the attacker adds hit-stop and camera punch, and the
	-- victim's own client flinches and applies the (clamped) push.
	HitConfirm = {
		name = "HitConfirm",
		direction = "ServerToClient",
	},
	-- Server to ONE client (the victim of an ult shockwave). Payload table:
	--   { kind = "Slide"|"Brace"|"Resist"|"WalkThrough", seconds = number, vx = number, vy = number, vz = number }
	-- The client re-clamps the velocity (ShockWave.clampVelocity) before applying it.
	ShockHit = {
		name = "ShockHit",
		direction = "ServerToClient",
	},
}
for _, remote in remotes do
	table.freeze(remote)
end
Contract.remotes = table.freeze(remotes)

return table.freeze(Contract)
