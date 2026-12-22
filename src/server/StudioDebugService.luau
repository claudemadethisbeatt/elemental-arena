--!strict
--[[
	Studio-only debug requests (client Dev/StudioDebug: /lvl, /xp, /class, /ult, /domain, /discover...). It changes the
	SERVER's copy of the player so the world matches what the debug tools showed on screen. On a live server
	start() registers nothing, so the request is dropped as Unhandled by Network.

	It sets presentation inputs (level, class, the Awakening presentation, the Studio server tier), progression, and
	the fighting style of a class that has one. Cooldowns, energy, stamina and the Awakening meter are Combat's: /cd asks
	it to refill them.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Features = require(ReplicatedStorage.Shared.Config.Features)
local ProfileSchema = require(ReplicatedStorage.Shared.ProfileSchema)
local StylesConfig = require(ReplicatedStorage.Shared.Config.Styles)

local Combat = require(script.Parent.Combat)
local Network = require(script.Parent.Network)
local ProfileService = require(script.Parent.ProfileService)
local ServerGateService = require(script.Parent.ServerGateService)
local UltBroadcast = require(script.Parent.UltBroadcast)

local StudioDebugService = {}

local started = false

local function onRequest(player: Player, payload: any)
	local character = player.Character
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
	if type(payload.classId) == "string" and Classes[payload.classId] then
		if ProfileSchema.isClass(payload.classId) then
			-- a class a player can choose: really choose it, with its own save
			ProfileService.setClass(player, payload.classId)
			return
		end
		player:SetAttribute("ClassId", payload.classId)
		if character then
			character:SetAttribute("ClassId", payload.classId)
		end
		-- An element with a real kit fights with it; a preview element keeps the default one underneath.
		Combat.useStyle(Classes[payload.classId].style or StylesConfig.default, player)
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
				if UltBroadcast.publish(player, nil) then "published" else "not fired"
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
