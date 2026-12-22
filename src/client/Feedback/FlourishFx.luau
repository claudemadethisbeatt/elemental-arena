--!strict
--[[
	Two things worth a flourish, read from the same events as everything else. A perfect dodge is a dash begun just as
	somebody close by swings: the body leaves three fading copies of itself. A run of five parries or more may, once in a
	while, raise a swirl of gold; which run does follows from the fighter and the count, so everybody sees the same one.

	Looks only. A dodge is not judged here: the server decided long before whether the blow landed.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Afterimage = require("../Vfx/Afterimage")
local Cinema = require("../Vfx/Cinema")
local ConserveMotion = require("../Settings/ConserveMotion")
local FxParts = require("../Vfx/FxParts")
local FxTint = require("../Vfx/FxTint")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("../Hud/Palette")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local SfxController = require("../Audio/SfxController")

local FlourishFx = {}

FlourishFx.DODGE_MS = 340
FlourishFx.DODGE_REACH = 11
FlourishFx.SWIRL_FROM = 5
FlourishFx.SWIRL_ODDS = 14 -- in a hundred

local GHOST_GAP_MS = 55

local swungAt: { [number]: number } = {}
local parries: { [number]: number } = {}

function FlourishFx.swirls(who: number, run: number): boolean
	return run >= FlourishFx.SWIRL_FROM
		and (math.abs(who) * 31 + run * 47) % 100 < FlourishFx.SWIRL_ODDS
end

local function swirl(at: Vector3)
	for i = 1, 26 do
		local angle = i * 0.62
		local far, high = 3.4 - i * 0.07, i * 0.3
		FxParts.show({
			shape = "Block",
			color = Palette.GOLD,
			from = CFrame.new(
				at + Vector3.new(math.cos(angle) * far, high - 2.6, math.sin(angle) * far)
			),
			to = CFrame.new(
				at
					+ Vector3.new(
						math.cos(angle + 1.6) * far * 0.6,
						high,
						math.sin(angle + 1.6) * far * 0.6
					)
			) * CFrame.Angles(1, 2, 1),
			size = Vector3.new(0.24, 0.24, 0.24),
			grow = Vector3.new(0.04, 0.04, 0.04),
			ms = 900,
			waitMs = i * 26,
		})
	end
	SfxController.playAtPosition("WorldTreasure", at)
end

local function dodge(character: Model)
	local color = FxTint.forPlayer(Players:GetPlayerFromCharacter(character)).glow
	for i = 0, 2 do
		task.delay(Ms.seconds(GHOST_GAP_MS * i), function()
			if character.Parent then
				Afterimage.snap(character, color, 0.4 + i * 0.08)
			end
		end)
	end
	if character == Players.LocalPlayer.Character then
		Cinema.zoom(0.5)
		SfxController.play("PerfectDodge")
	end
end

-- Was somebody within reach of `who` in the middle of a swing?
local function threatened(who: number, at: Vector3, characterOf: (number) -> Model?): boolean
	local now = os.clock()
	for other, when in swungAt do
		if other ~= who and now - when < Ms.seconds(FlourishFx.DODGE_MS) then
			local character = characterOf(other)
			if
				character
				and (character:GetPivot().Position - at).Magnitude < FlourishFx.DODGE_REACH
			then
				return true
			end
		end
	end
	return false
end

function FlourishFx.onEvent(event: Presentation.Event, characterOf: (id: number) -> Model?)
	local who = event.who
	if who == nil then
		return
	end
	if event.kind == "Swing" or event.kind == "Cast" then
		swungAt[who] = os.clock()
	elseif event.kind == "Dash" then
		local character = characterOf(who)
		if
			character
			and not ConserveMotion.isOn()
			and threatened(who, character:GetPivot().Position, characterOf)
		then
			dodge(character)
		end
	elseif event.kind == "Hit" then
		if event.guard == "Parry" then
			local run = (parries[who] or 0) + 1
			parries[who] = run
			local character = characterOf(who)
			if character and FlourishFx.swirls(who, run) then
				swirl(character:GetPivot().Position)
			end
		elseif (event.amount or 0) > 0 and event.blocked ~= true then
			parries[who] = nil
		end
	elseif event.kind == "Defeat" then
		parries[who], swungAt[who] = nil, nil
	end
end

function FlourishFx.start()
	Players.PlayerRemoving:Connect(function(player)
		parries[player.UserId], swungAt[player.UserId] = nil, nil
	end)
end

return FlourishFx
