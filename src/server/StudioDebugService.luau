--!strict
--[[
	Studio-only debug requests (client Dev/StudioDebug: /lvl, /class, /ult, /domain, /servertier). It changes the
	SERVER's copy of the player so the world matches what the debug tools showed on screen. On a live server
	start() registers nothing, so the request is dropped as Unhandled by Network.

	It only sets presentation inputs (level, class, the Awakening presentation, the Studio server tier). It
	never touches health, cooldowns, energy or the Awakening meter: those stay Combat's.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Features = require(ReplicatedStorage.Shared.Config.Features)
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)

local Network = require(script.Parent.Network)
local ServerGateService = require(script.Parent.ServerGateService)
local UltBroadcast = require(script.Parent.UltBroadcast)

local StudioDebugService = {}

local started = false

local function onRequest(player: Player, payload: any)
	local character = player.Character
	if payload.level then
		PlayerLevel.set(player, payload.level)
		if character then
			PlayerLevel.set(character, payload.level)
		end
	end
	if type(payload.classId) == "string" and Classes[payload.classId] then
		player:SetAttribute("ClassId", payload.classId)
		if character then
			character:SetAttribute("ClassId", payload.classId)
		end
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
