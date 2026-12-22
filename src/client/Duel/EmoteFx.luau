--!strict
--[[
	Gestures: a bow, a flex, the fist alight, the roar. The server raises EmoteSeq on the body (Server/HubService); every
	client then plays the clip on it and draws what goes with it. A gesture is cut short by the first thing its fighter does,
	and always by the bell of a duel, so nobody is ever caught in one.
]]

local Players = game:GetService("Players")

local CharacterWatch = require("../Vfx/CharacterWatch")
local ClassFx = require("../Vfx/ClassFx")
local InfernoMoves = require("../Vfx/InfernoMoves")
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local RemoteAnimator = require("../Animation/RemoteAnimator")
local RemotePoser = require("../Animation/RemotePoser")
local Requests = require("../Requests")

local EmoteFx = {}

EmoteFx.LIST = table.freeze({
	{ id = "bow", name = "Bow" },
	{ id = "flex", name = "Flex" },
	{ id = "ignite", name = "Ignite" },
	{ id = "roar", name = "Roar" },
})
local CLIPS: { [string]: string } =
	{ bow = "EmoteBow", flex = "EmoteFlex", ignite = "EmoteIgnite", roar = "EmoteRoar" }

local listeners: { (character: Model, id: string) -> () } = {}

function EmoteFx.onEmote(listener: (character: Model, id: string) -> ())
	table.insert(listeners, listener)
end

function EmoteFx.ask(id: string)
	Requests.fire("HubRequest", { action = "Emote", id = id })
end

local function play(character: Model)
	local id = character:GetAttribute("Emote")
	local clip = if type(id) == "string" then CLIPS[id] else nil
	if not clip then
		return
	end
	if character == Players.LocalPlayer.Character then
		ProceduralAnimator.play(clip)
	else
		RemoteAnimator.play(character, clip)
	end
	if id == "ignite" or id == "roar" then
		if not ClassFx.has(character) then
			InfernoMoves.emote(character, id :: string)
		else
			ClassFx.swing(character, if id == "roar" then 4 else 1)
		end
	end
	for _, listener in listeners do
		listener(character, id :: string)
	end
end

-- End any gesture now, everywhere on this screen.
function EmoteFx.cancelAll()
	for _, clip in CLIPS do
		ProceduralAnimator.stopClip(clip)
	end
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if
			character
			and character ~= Players.LocalPlayer.Character
			and character:GetAttribute("EmoteSeq")
		then
			RemotePoser.stop(character)
		end
	end
end

function EmoteFx.start()
	CharacterWatch.start(function(_, character)
		character:GetAttributeChangedSignal("EmoteSeq"):Connect(function()
			play(character)
		end)
	end)
end

return EmoteFx
