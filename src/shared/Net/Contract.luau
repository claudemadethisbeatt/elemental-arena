--!strict
--[[
	The network contract: every remote the game uses, declared once. Pure data plus validators.
	The server creates one RemoteEvent per entry in ReplicatedStorage.Remotes at startup, so this
	file is the only list of remotes. Conventions: docs/ARCHITECTURE.md, "Network contract".

	ActionRequest is the one remote the client uses for combat: an action name, a sequence number and,
	for a Dash, a Slide or an Ability, the direction the player is aiming (dx, dz); an Ability also names its
	slot. It is intent, never a result.
]]

local Check = require("./Check")
local PlayerLevel = require("../PlayerLevel")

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
	-- A slide along the ground toward (dx, dz) if given; the direction held bends it while it lasts.
	Slide = true,
	-- The strike of a hard landing (Shared/LandingRules). It names nothing: the server saw the fall itself.
	LandingStrike = true,
	Ability = true,
	-- Inferno Awakening: no slot and no aim, like a block.
	Awaken = true,
	-- Elemental Energy: hold to charge (R), let go to stop. No slot and no aim, like a block.
	ChargeStart = true,
	ChargeEnd = true,
	-- Hold to sprint. The server owns the speed and the stamina it costs.
	SprintStart = true,
	SprintEnd = true,
	-- A second jump in the air, toward (dx, dz) if given. The server gives the lift.
	AirJump = true,
	-- Awakened (Config/UltModes): the class's special toward (dx, dz), and holding the way up and the way down in flight.
	Special = true,
	RiseStart = true,
	RiseEnd = true,
	SinkStart = true,
	SinkEnd = true,
})

-- The actions that may carry a direction.
local AIMED: { [string]: boolean } =
	table.freeze({ Dash = true, Slide = true, Ability = true, AirJump = true, Special = true })

-- What a validated ActionRequest holds. dx and dz travel together, and only with an AIMED action:
-- the direction the player is moving or aiming in the world, each from -1 to 1 (the server normalizes
-- it). `slot` is the ability's place in the player's own list, 1 to MAX_SLOT: required on an Ability
-- and rejected on every other action. Provisional (T1.0 decision sheet rows 4 and 13).
export type ActionPayload = { action: string, seq: number, dx: number?, dz: number?, slot: number? }

local ACTION_REQUEST_KEYS: { [string]: boolean } =
	table.freeze({ action = true, seq = true, dx = true, dz = true, slot = true })

-- Three ability slots (keys One, Two and Three: the Inferno Brawler's kit, D-022). Raise it with the kit, not before.
local MAX_SLOT = 3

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
	if (request.action == "Ability") ~= (request.slot ~= nil) then
		return false -- an Ability names its slot, and nothing else has one
	end
	if request.slot ~= nil and not Check.isInteger(request.slot, 1, MAX_SLOT) then
		return false
	end
	if request.dx == nil and request.dz == nil then
		return true
	end
	return AIMED[request.action :: string] == true
		and Check.isNumber(request.dx, -1, 1)
		and Check.isNumber(request.dz, -1, 1)
end

-- StudioDebugRequest: Studio-only tools (the server registers no handler on live servers, so a live
-- server drops it as Unhandled). All keys optional, at least one required.
local DEBUG_KEYS: { [string]: boolean } = table.freeze({
	level = true,
	classId = true,
	fireUlt = true,
	serverTier = true,
	xp = true,
	discover = true,
	reclaim = true,
	refill = true,
})
local MAX_DEBUG_STRING = 32
local MAX_DEBUG_XP = 1000000

local function validateDebugRequest(payload: unknown): boolean
	if not Check.hasOnlyKeys(payload, DEBUG_KEYS) then
		return false
	end
	local request = payload :: { [string]: unknown }
	if next(request) == nil then
		return false
	end
	if request.level ~= nil and not Check.isInteger(request.level, 1, PlayerLevel.MAX) then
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
	for _, key in { "fireUlt", "discover", "reclaim", "refill" } do
		if request[key] ~= nil and type(request[key]) ~= "boolean" then
			return false
		end
	end
	return request.xp == nil or Check.isInteger(request.xp, 1, MAX_DEBUG_XP)
end

-- SettingsRequest: the whole of what the player chose, to be saved. The server cleans every value again
-- (Shared/SettingsRules); this only bounds the shape and the size.
local SETTINGS_KEYS: { [string]: boolean } =
	table.freeze({ settings = true, keybinds = true, layout = true })
local MAX_SETTINGS_ENTRIES = 160

local function validateSettings(payload: unknown): boolean
	if not Check.hasOnlyKeys(payload, SETTINGS_KEYS) then
		return false
	end
	local request = payload :: { [string]: unknown }
	if next(request) == nil then
		return false
	end
	for _, part in request do
		if type(part) ~= "table" then
			return false
		end
	end
	return Check.isPlainData(payload, MAX_SETTINGS_ENTRIES, 4)
end

-- FastTravelRequest names a shrine; the server decides whether the player has found it and may leave now.
local TRAVEL_KEYS: { [string]: boolean } = table.freeze({ shrine = true })

local function validateTravel(payload: unknown): boolean
	if not Check.hasOnlyKeys(payload, TRAVEL_KEYS) then
		return false
	end
	local shrine = (payload :: { [string]: unknown }).shrine
	return type(shrine) == "string" and #shrine >= 1 and #shrine <= 32
end

-- ClassRequest names a class; WearRequest names a kind of thing and the thing. Whether they may is the server's to say.
local function shortText(value: unknown): boolean
	return type(value) == "string" and #value >= 1 and #value <= 48
end
local CLASS_KEYS: { [string]: boolean } = table.freeze({ classId = true })
local WEAR_KEYS: { [string]: boolean } = table.freeze({ kind = true, id = true })
local WEAR_KINDS: { [string]: boolean } =
	table.freeze({ look = true, aura = true, fall = true, burst = true, title = true })

local function validateClass(payload: unknown): boolean
	return Check.hasOnlyKeys(payload, CLASS_KEYS)
		and shortText((payload :: { [string]: unknown }).classId)
end

local function validateWear(payload: unknown): boolean
	if not Check.hasOnlyKeys(payload, WEAR_KEYS) then
		return false
	end
	local request = payload :: { [string]: unknown }
	return Check.isOneOf(request.kind, WEAR_KINDS) and shortText(request.id)
end

local DUEL_KEYS: { [string]: boolean } = table.freeze({ action = true })
local DUEL_ACTIONS: { [string]: boolean } = table.freeze({
	Rematch = true,
	Leave = true,
	-- after a duel: on to the next opponent, from wherever one stands; and no longer
	Requeue = true,
	Unqueue = true,
})

local function validateDuel(payload: unknown): boolean
	return Check.hasOnlyKeys(payload, DUEL_KEYS)
		and Check.isOneOf((payload :: { [string]: unknown }).action, DUEL_ACTIONS)
end

local ADMIN_OPTIONS: { [string]: boolean } =
	table.freeze({ start = true, stop = true, duels = true })
local ADMIN_KEYS: { [string]: boolean } = table.freeze({ command = true, option = true })

local function validateAdmin(payload: unknown): boolean
	if not Check.hasOnlyKeys(payload, ADMIN_KEYS) then
		return false
	end
	local request = payload :: { [string]: unknown }
	return request.command == "tornado" and Check.isOneOf(request.option, ADMIN_OPTIONS)
end

local HUB_KEYS: { [string]: boolean } = table.freeze({ action = true, id = true })
local HUB_ACTIONS: { [string]: boolean } = table.freeze({
	Emote = true,
	Spar = true,
	DojoRecord = true,
	DojoPlay = true,
	DojoStop = true,
	-- to a gallery over somebody's duel, and home from it (Server/RimService)
	Rim = true,
	Home = true,
})

local function validateHub(payload: unknown): boolean
	if not Check.hasOnlyKeys(payload, HUB_KEYS) then
		return false
	end
	local request = payload :: { [string]: unknown }
	return Check.isOneOf(request.action, HUB_ACTIONS)
		and (request.action == "Emote") == (request.id ~= nil)
		and (request.id == nil or shortText(request.id))
end

-- SkyDropRequest and DropBlastRequest carry nothing (or an empty table): the server reads everything itself
local function validateEmpty(payload: unknown): boolean
	return payload == nil or Check.hasOnlyKeys(payload, {})
end

local Contract = {}

Contract.ACTIONS = ACTIONS
Contract.MAX_SLOT = MAX_SLOT

local remotes: { [string]: Remote } = {
	ActionRequest = {
		name = "ActionRequest",
		direction = "ClientToServer",
		perSecond = 20,
		burst = 10,
		validate = validateActionRequest,
	},
	-- Server to every client: something to show once (Shared/Presentation). Clients never reply and the
	-- payload never changes an outcome. Provisional.
	CombatHappened = {
		name = "CombatHappened",
		direction = "ServerToClient",
	},
	StudioDebugRequest = {
		name = "StudioDebugRequest",
		direction = "ClientToServer",
		perSecond = 10,
		burst = 10,
		validate = validateDebugRequest,
	},
	-- The start menu's PLAY button: begin the first sky-drop (later respawns drop automatically)
	SkyDropRequest = {
		name = "SkyDropRequest",
		direction = "ClientToServer",
		perSecond = 1,
		burst = 2,
		validate = validateEmpty,
	},
	-- A click or tap during the sky-drop dive or just after landing: blast everything nearby. The request
	-- carries nothing; the server reads the drop state itself (DropBlastRules.canFire)
	DropBlastRequest = {
		name = "DropBlastRequest",
		direction = "ClientToServer",
		perSecond = 2,
		burst = 2,
		validate = validateEmpty,
	},
	-- The death screen's button: stand up now rather than at the end of the wait.
	RespawnRequest = {
		name = "RespawnRequest",
		direction = "ClientToServer",
		perSecond = 1,
		burst = 2,
		validate = validateEmpty,
	},
	-- Server to the two fighters of a knockout: what the last exchange was (Server/KoService).
	KoHappened = {
		name = "KoHappened",
		direction = "ServerToClient",
	},
	SettingsRequest = {
		name = "SettingsRequest",
		direction = "ClientToServer",
		perSecond = 1,
		burst = 4,
		validate = validateSettings,
	},
	FastTravelRequest = {
		name = "FastTravelRequest",
		direction = "ClientToServer",
		perSecond = 1,
		burst = 2,
		validate = validateTravel,
	},
	-- In a duel: ask for a rematch, give up, or go straight on to wait for the next one. Otherwise waiting is done by
	-- standing on a pad.
	DuelRequest = {
		name = "DuelRequest",
		direction = "ClientToServer",
		perSecond = 2,
		burst = 4,
		validate = validateDuel,
	},
	-- An operator's command. Anybody may send it; the server refuses everyone who is not on its list (AdminService).
	AdminRequest = {
		name = "AdminRequest",
		direction = "ClientToServer",
		perSecond = 1,
		burst = 3,
		validate = validateAdmin,
	},
	-- At the shrine: a gesture, a yes to a friendly bout, the recorder of the training floor (Server/HubService).
	HubRequest = {
		name = "HubRequest",
		direction = "ClientToServer",
		perSecond = 3,
		burst = 5,
		validate = validateHub,
	},
	-- One answer to the prompt of a clash. How many count is the server's to say (Shared/ClashRules).
	ClashRequest = {
		name = "ClashRequest",
		direction = "ClientToServer",
		perSecond = 14,
		burst = 6,
		validate = validateEmpty,
	},
	-- Server to every client: how every duel stands (Server/DuelService).
	DuelChanged = {
		name = "DuelChanged",
		direction = "ServerToClient",
	},
	-- Server to every client: two attacks locked, or came apart (Server/ClashService).
	ClashHappened = {
		name = "ClashHappened",
		direction = "ServerToClient",
	},
	ClassRequest = {
		name = "ClassRequest",
		direction = "ClientToServer",
		perSecond = 1,
		burst = 3,
		validate = validateClass,
	},
	-- Server to one client: a change of class was refused, and why, in words for the player.
	ClassRefusalHappened = {
		name = "ClassRefusalHappened",
		direction = "ServerToClient",
	},
	WearRequest = {
		name = "WearRequest",
		direction = "ClientToServer",
		perSecond = 4,
		burst = 6,
		validate = validateWear,
	},
	-- Server to ONE client: that player's saved settings and progression, on arrival and after every change.
	ProfileChanged = {
		name = "ProfileChanged",
		direction = "ServerToClient",
	},
}
for _, remote in remotes do
	table.freeze(remote)
end
Contract.remotes = table.freeze(remotes)

return table.freeze(Contract)
