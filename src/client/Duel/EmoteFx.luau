--!strict
--[[
	Gestures: a bow, a flex, the fist alight, the roar. The server raises EmoteSeq on the body (Server/HubService); every
	client then plays the clip on it and draws what goes with it. A gesture is cut short by the first thing its fighter does,
	and always by the bell of a duel, so nobody is ever caught in one.
]]

local Players = game:GetService("Players")

local CharacterWatch = require("../Vfx/CharacterWatch")
local ClassFx = require("../Vfx/ClassFx")
local FxParts = require("../Vfx/FxParts")
local FxTint = require("../Vfx/FxTint")
local InfernoMoves = require("../Vfx/InfernoMoves")
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local RemoteAnimator = require("../Animation/RemoteAnimator")
local RemotePoser = require("../Animation/RemotePoser")
local Requests = require("../Requests")
local Rig = require("../Feedback/Rig")
local SfxController = require("../Audio/SfxController")

local EmoteFx = {}

EmoteFx.LIST = table.freeze({
	{ id = "bow", name = "Bow" },
	{ id = "flex", name = "Flex" },
	{ id = "ignite", name = "Ignite" },
	{ id = "roar", name = "Roar" },
	{ id = "cheer", name = "Cheer" },
	{ id = "flare", name = "Flare" },
})
local CLIPS: { [string]: string } = {
	bow = "EmoteBow",
	flex = "EmoteFlex",
	ignite = "EmoteIgnite",
	roar = "EmoteRoar",
	cheer = "EmoteCheer",
	flare = "EmoteFlare",
}

local listeners: { (character: Model, id: string) -> () } = {}

function EmoteFx.onEmote(listener: (character: Model, id: string) -> ())
	table.insert(listeners, listener)
end

function EmoteFx.ask(id: string)
	Requests.fire("HubRequest", { action = "Emote", id = id })
end

-- A light held up in the class's own colour: one small star over the hand, which goes up, opens, and is gone.
local function flare(character: Model)
	local hand = Rig.point(character, "RightHand")
	if not hand then
		return
	end
	local tint = FxTint.forCharacter(character)
	local from = hand.WorldPosition + Vector3.new(0, 1.4, 0)
	local top = from + Vector3.new(0, 9, 0)
	FxParts.show({
		shape = "Ball",
		color = tint.core,
		from = CFrame.new(from),
		to = CFrame.new(top),
		size = Vector3.one * 0.5,
		grow = Vector3.one * 0.35,
		ms = 700,
		waitMs = 260,
	})
	for i = 1, 9 do
		local angle = i / 9 * math.pi * 2
		FxParts.show({
			shape = "Block",
			color = if i % 2 == 0 then tint.core else tint.glow,
			from = CFrame.new(top),
			to = CFrame.new(
				top + Vector3.new(math.cos(angle) * 3, -1 + i % 3, math.sin(angle) * 3)
			),
			size = Vector3.one * 0.26,
			grow = Vector3.one * 0.04,
			ms = 900,
			waitMs = 940,
		})
	end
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
	if id == "flare" then
		flare(character)
	elseif id == "cheer" then
		SfxController.at(character, "Chest", "CrowdCheer", { volume = 0.35 })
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
