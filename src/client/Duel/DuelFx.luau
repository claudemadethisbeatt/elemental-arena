--!strict
--[[
	What a duel's turns set off beside the scoreboard: the shots, how each fighter steps into the ring, the slow last blow,
	the winner's pose, the crowd, and the end of every gesture at the bell. One place, so the order of a round's end is
	written once.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cinema = require("../Vfx/Cinema")
local CrowdFx = require("../World/CrowdFx")
local DuelShots = require("./DuelShots")
local DuelState = require("./DuelState")
local EdgeFx = require("./EdgeFx")
local EmoteFx = require("./EmoteFx")
local Fighters = require("../Feedback/Fighters")
local Ms = require(ReplicatedStorage.Shared.Ms)
local RankCrest = require("../Vfx/RankCrest")
local RingFx = require("./RingFx")
local SfxController = require("../Audio/SfxController")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local DuelFx = {}

local NEAR = 170
local ARRIVE_MS, HANDOVER_MS = 350, 450 -- the shot begins once they stand there, and ends before the bell

local function inView(duel: DuelState.Duel): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil
		and (camera.CFrame.Position - Vector3.new(duel.x, duel.y, duel.z)).Magnitude < NEAR
end

local function onPhase(duel: DuelState.Duel, _before: string?)
	local me = Players.LocalPlayer.UserId
	local mine = duel.a.id == me or duel.b.id == me
	if mine and DuelShots.isWatching() then
		DuelShots.leave()
	end
	if duel.phase == "Intro" and duel.round == 1 then
		-- the bodies arrive a moment after the word does
		task.wait(Ms.seconds(ARRIVE_MS))
		if inView(duel) or mine then
			for _, card in { duel.a, duel.b } do
				local character = Fighters.characterOf(card.id)
				local clip = if character then EmoteFx.chosen(character, "entrance") else nil
				if character and clip then
					EmoteFx.perform(character, clip, true)
				end
			end
		end
		if mine then
			DuelShots.intro(duel, Ms.seconds(Timings.duelIntroMs - ARRIVE_MS - HANDOVER_MS))
		end
	elseif duel.phase == "Fight" then
		EmoteFx.cancelAll()
		if mine then
			DuelShots.skip()
		end
	elseif duel.phase == "RoundEnd" and inView(duel) then
		Cinema.finish(function()
			SfxController.play("CrowdRoar")
		end)
	elseif duel.phase == "Victory" and duel.winner and inView(duel) then
		local character = Fighters.characterOf(duel.winner)
		if character then
			EmoteFx.perform(character, EmoteFx.chosen(character, "victory") or "Victory", true)
			RankCrest.flourish(character)
		end
		if mine then
			DuelShots.victory(duel.winner)
		end
	end
end

function DuelFx.start()
	RingFx.start()
	EdgeFx.start()
	DuelState.onPhase(onPhase)
end

function DuelFx.clash(phase: string)
	if phase == "begin" then
		CrowdFx.clash()
	end
end

return DuelFx
