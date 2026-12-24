--!strict
--[[
	Studio-only debug requests (client Dev/StudioDebug: /lvl, /xp, /class, /ult, /domain, /discover...). It changes the
	SERVER's copy of the player so the world matches what the debug tools showed on screen. On a live server
	start() registers nothing, so the request is dropped as Unhandled by Network.

	It sets the level, the class, the Awakening presentation, the Studio server tier and progression. Cooldowns, energy, stamina and the Awakening meter are Combat's: /cd asks
	it to refill them.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Features = require(ReplicatedStorage.Shared.Config.Features)
local ProfileSchema = require(ReplicatedStorage.Shared.ProfileSchema)

local Combat = require(script.Parent.Combat)
local Network = require(script.Parent.Network)
local ProfileService = require(script.Parent.ProfileService)
local ServerGateService = require(script.Parent.ServerGateService)
local UltBroadcast = require(script.Parent.UltBroadcast)

local StudioDebugService = {}

local started = false

local function onRequest(player: Player, payload: any)
	if payload.level then
		ProfileService.previewLevel(player, payload.level)
	end
	if payload.xp then
		ProfileService.addXp(player, payload.xp, "debug")
	end
	if payload.discover == true then
		ProfileService.debugDiscoverAll(player)
	end
	if payload.refill == true then
		Combat.debugRefill(player)
	end
	if payload.reclaim == true then
		ProfileService.debugReclaim(player)
	end
	if type(payload.classId) == "string" and ProfileSchema.isClass(payload.classId) then
		ProfileService.setClass(player, payload.classId) -- really chosen, with its own save
	end
	if Features.serverGate then
		if type(payload.serverTier) == "string" then
			ServerGateService.setStudioTier(payload.serverTier)
		end
		if payload.level then
			ServerGateService.recheck(player)
		end
	end
	if payload.fireUlt then
		print(
			("[StudioDebug] ult presentation for %s: %s"):format(
				player.Name,
				if UltBroadcast.publish(player) then "published" else "not fired"
			)
		)
	end
end

function StudioDebugService.start()
	assert(not started, "StudioDebugService.start was already called")
	started = true
	if RunService:IsStudio() then
		Network.handle("StudioDebugRequest", onRequest)
	end
end

return StudioDebugService
