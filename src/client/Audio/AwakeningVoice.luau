--!strict
--[[
	The first sound of an Awakening, for everybody, once. The player's own begins on the key press: the server's word is a
	round trip away and the ear notices. Should the server refuse, it is taken back. Another fighter's begins with their
	show (Vfx/UltPresentation).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassVoice = require("./ClassVoice")
local Ms = require(ReplicatedStorage.Shared.Ms)
local SfxController = require("./SfxController")

local AwakeningVoice = {}

local ONCE_MS = 4000 -- one Awakening sounds once within this long
local ANSWER_MS = 1500 -- how long the server may take to say yes: its cast (Config/Awakening) and the way there and back

local CHANNEL = "awakening"

local begunAt: { [Model]: number } = {}
local confirmed: { [Model]: boolean } = {}

local function cueOf(character: Model): string
	local player = Players:GetPlayerFromCharacter(character)
	local classId = if player
		then player:GetAttribute("ClassId")
		else character:GetAttribute("ClassId")
	return ClassVoice.of(if type(classId) == "string" then classId else nil, "AwakeningActivate")
end

-- `own`: on a channel, so that it can be taken back.
local function begin(character: Model, own: boolean): boolean
	local now = os.clock()
	if now - (begunAt[character] or -math.huge) < Ms.seconds(ONCE_MS) then
		return false
	end
	if begunAt[character] == nil then
		character.Destroying:Once(function()
			begunAt[character], confirmed[character] = nil, nil
		end)
	end
	begunAt[character] = now
	return SfxController.at(
		character,
		"Chest",
		cueOf(character),
		if own then { channel = CHANNEL } else nil
	)
end

-- The key was pressed and nothing here speaks against it.
function AwakeningVoice.press(character: Model)
	confirmed[character] = nil
	if begin(character, true) then
		local mine = begunAt[character]
		task.delay(Ms.seconds(ANSWER_MS), function()
			if begunAt[character] == mine and not confirmed[character] then
				begunAt[character] = nil
				SfxController.stopChannel(CHANNEL)
			end
		end)
	end
end

-- The Awakening is on.
function AwakeningVoice.on(character: Model)
	confirmed[character] = true
	begin(character, false)
end

return AwakeningVoice
