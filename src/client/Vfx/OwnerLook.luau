--!strict
--[[
	How one fighter's effects look on this screen: their element's colours in place of fire's, and how solid other
	people's effects are drawn (the "Enemy effect opacity" setting). The kit's effects are authored once, in fire; every
	other class wears the same shapes in its own palette until it has shapes of its own.

	A colour is moved by its role, not swapped by name: the hottest tones become the class's core, the oranges and golds
	its glow, the deep reds its accent, and smoke stays smoke. The Inferno Brawler is left exactly as authored.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Clarity = require("../Settings/Clarity")
local ClassVoice = require("../Audio/ClassVoice")
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local ElementTint = require("./ElementTint")

export type Look = {
	tint: (Color3) -> Color3,
	opacity: number, -- 1 as authored
	cue: (string) -> string, -- the sound the owner's class makes for a general one (Audio/ClassVoice)
}

local OwnerLook = {}

local function same(color: Color3): Color3
	return color
end
local function asked(cue: string): string
	return cue
end

OwnerLook.PLAIN = table.freeze({ tint = same, opacity = 1, cue = asked }) :: Look

local tinters: { [string]: (Color3) -> Color3 } = {}

local function tinterOf(classId: string): (Color3) -> Color3
	local known = tinters[classId]
	if known then
		return known
	end
	local class = Classes[classId]
	if class == nil or class.id == Classes.InfernoBrawler.id then
		tinters[classId] = same
		return same
	end
	local palette = {
		core = Color3.fromHex(class.palette.core),
		glow = Color3.fromHex(class.palette.glow),
		accent = Color3.fromHex(class.palette.accent),
	}
	local function tint(color: Color3): Color3
		local role, keep = ElementTint.role(color.R, color.G, color.B)
		if role == nil then
			return color
		end
		return (palette :: any)[role]:Lerp(color, keep)
	end
	tinters[classId] = tint
	return tint
end

-- The class of a character or a player, by the attribute the server writes; nil for a dummy.
function OwnerLook.classOf(owner: Instance?): string?
	local player = if owner == nil
		then nil
		elseif owner:IsA("Player") then owner
		else Players:GetPlayerFromCharacter(owner :: Model)
	local id = if player then player:GetAttribute("ClassId") else nil
	return if type(id) == "string" then id else nil
end

-- The way this fighter settles (Config/Expression IDLES), nil for a dummy.
function OwnerLook.idleOf(character: Model): string?
	local player = Players:GetPlayerFromCharacter(character)
	local id = if player then player:GetAttribute("Idle") else nil
	return if type(id) == "string" then id else nil
end

-- The look of whatever `owner` made: a character, a player, or anything inside a character. A training dummy and nil
-- have the plain one.
function OwnerLook.of(owner: Instance?): Look
	if owner == nil then
		return OwnerLook.PLAIN
	end
	local model = if owner:IsA("Model") then owner else owner:FindFirstAncestorOfClass("Model")
	local player = if model then Players:GetPlayerFromCharacter(model) else nil
	local mine = player == Players.LocalPlayer
	local classId = if player then player:GetAttribute("ClassId") else nil
	local tint = if type(classId) == "string" then tinterOf(classId) else same
	local opacity = if mine then 1 else Clarity.enemyVfx
	if tint == same and opacity == 1 then
		return OwnerLook.PLAIN
	end
	local class = if type(classId) == "string" then classId else nil
	return {
		tint = tint,
		opacity = opacity,
		cue = if class and ClassVoice.PREFIX[class]
			then function(cue: string)
				return ClassVoice.of(class, cue)
			end
			else asked,
	}
end

-- The sound a class makes where a general one is asked for, by its id alone.
function OwnerLook.voiceOf(classId: string?): (string) -> string
	return function(cue: string)
		return ClassVoice.of(classId, cue)
	end
end

-- A transparency, thinned by the look's opacity.
function OwnerLook.fade(look: Look, transparency: number): number
	return 1 - (1 - transparency) * look.opacity
end

return OwnerLook
