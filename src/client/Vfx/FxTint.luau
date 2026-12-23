--!strict
--[[
	Who is this fighter, visually: class palette colours and level tier for any player or character.
	Class comes from the player's ClassId attribute (default Inferno Brawler); the tier from PlayerLevel
	(Shared.PlayerLevel): 1-99 Burst/Wisps, 100-249 Vortex/Embers, 250+ Boss/Pressure.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local SpawnDropRules = require(ReplicatedStorage.Shared.SpawnDropRules)

export type Tint = {
	core: Color3,
	glow: Color3,
	accent: Color3,
	level: number,
	tier: SpawnDropRules.AuraTier,
}

local FxTint = {}

function FxTint.forPlayer(player: Player?): Tint
	return FxTint.forClass(if player then player:GetAttribute("ClassId") else nil, player)
end

-- The colours of a class, whatever the player is at this moment.
function FxTint.forClass(classId: unknown, player: Player?): Tint
	local class = (if type(classId) == "string" then Classes[classId] else nil)
		or Classes.InfernoBrawler
	local level = PlayerLevel.get(player)
	local tier: SpawnDropRules.AuraTier = SpawnDropRules.auraTier(level)
	return {
		core = Color3.fromHex(class.palette.core),
		glow = Color3.fromHex(class.palette.glow),
		accent = Color3.fromHex(class.palette.accent),
		level = level,
		tier = tier,
	}
end

-- The same, in the drop colour the player wears (Config/Cosmetics `AURAS`): the dive and its landing only.
function FxTint.forDrop(player: Player?): Tint
	local tint = FxTint.forPlayer(player)
	local id = if player then player:GetAttribute("Aura") else nil
	local aura = if type(id) == "string" then Cosmetics.item("aura", id) else nil
	if aura and aura.hex then
		local color = Color3.fromHex(aura.hex)
		tint.glow = color
		tint.core = color:Lerp(Color3.new(1, 1, 1), 0.6)
		tint.accent = color:Lerp(Color3.new(0, 0, 0), 0.35)
	end
	return tint
end

function FxTint.forCharacter(character: Model): Tint
	return FxTint.forPlayer(Players:GetPlayerFromCharacter(character))
end

return FxTint
