--!strict
--[[
	Publishes "this player just cast an ult" as attributes on their character, so every client can play
	the beam, shake and level-scaling environment (src/client/Vfx/UltPresentation.luau). Attributes
	replicate to everyone, which is exactly the audience: every client inside the Domain radius.

	The ult runtime (charge, cooldown, validation) must call publish() AFTER it accepted the cast.
	Nothing here decides whether a cast is allowed. Until that runtime exists, the only caller is the
	Studio-only CombatDebug hook in Combat.luau.

	Attributes written: CasterLevel, ClassId, UltWeight, then UltCastSeq (last, so a client that wakes
	on the seq change already sees the other three).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)

local UltBroadcast = {}

-- weight: "Light" | "Heavy"; nil uses the player's class ult weight (default Inferno Brawler).
function UltBroadcast.publish(player: Player, weight: string?): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return false
	end
	local classAttr = player:GetAttribute("ClassId")
	local class = (if type(classAttr) == "string" then Classes[classAttr] else nil)
		or Classes.InfernoBrawler
	local resolved = if weight == "Light" or weight == "Heavy" then weight else class.ult.weight
	local level =
		PlayerLevel.fromValues(player:GetAttribute("PlayerLevel"), player:GetAttribute("Level"))

	character:SetAttribute("CasterLevel", level)
	character:SetAttribute("ClassId", class.id)
	character:SetAttribute("UltWeight", resolved)
	character:SetAttribute(
		"UltCastSeq",
		((character:GetAttribute("UltCastSeq") :: number?) or 0) + 1
	)
	return true
end

return UltBroadcast
