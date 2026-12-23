--!strict
--[[
	Two things worth a flourish, read from the same events as everything else. A perfect dodge is a dash begun in the last
	moments before the blow of somebody close by would have landed: everything holds still for three frames, the edges of the
	view close and open, and a pale copy of the body stays where the blow went. A run of five parries or more may, once in a
	while, raise a swirl of gold; which run does follows from the fighter and the count, so everybody sees the same one.

	Looks only. A dodge is not judged here: the server decided long before whether the blow landed.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AbilitiesConfig = require(ReplicatedStorage.Shared.Config.Abilities)
local Afterimage = require("../Vfx/Afterimage")
local Cinema = require("../Vfx/Cinema")
local Clarity = require("../Settings/Clarity")
local ConserveMotion = require("../Settings/ConserveMotion")
local FxParts = require("../Vfx/FxParts")
local FxTint = require("../Vfx/FxTint")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("../Hud/Palette")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local SfxController = require("../Audio/SfxController")
local StyleRules = require(ReplicatedStorage.Shared.Styles)

local FlourishFx = {}

FlourishFx.EARLY_MS = 190 -- a dash this long before the blow lands is a perfect dodge, and no earlier one is
FlourishFx.LATE_MS = 90 -- the blow is out: this long after it still counts, for lag
FlourishFx.DODGE_REACH = 11
FlourishFx.SWIRL_FROM = 5
FlourishFx.SWIRL_ODDS = 14 -- in a hundred

local FREEZE_MS = 48 -- three frames
local PULSE_MS = 240
local GHOST_MS = 620
local GHOST_GAP_MS = 55

local landsAt: { [number]: number } = {} -- when each fighter's blow under way would land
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
	-- the one that stays: pale, and exactly where the blow went
	Afterimage.snap(character, color:Lerp(Color3.new(1, 1, 1), 0.6), Ms.seconds(GHOST_MS))
	for i = 1, 2 do
		task.delay(Ms.seconds(GHOST_GAP_MS * i), function()
			if character.Parent then
				Afterimage.snap(character, color, 0.3)
			end
		end)
	end
	SfxController.at(character, "Chest", "PerfectDodge")
	if character == Players.LocalPlayer.Character then
		if Clarity.hitstop then
			ProceduralAnimator.hitStop(Ms.seconds(FREEZE_MS))
		end
		Cinema.edge(0.7, Ms.seconds(PULSE_MS))
		Cinema.zoom(0.5)
	end
end

-- When the blow this event begins will land, by the class's own timings (Config/Styles, Config/Abilities).
local function blowLandsAt(event: Presentation.Event, character: Model?): number
	local now = os.clock()
	if event.kind == "Cast" then
		local def = AbilitiesConfig.defs[event.ability :: string]
		return now + (if def then def.castSeconds else 0)
	end
	local style = if character then character:GetAttribute(Presentation.styleAttribute()) else nil
	local stages = StyleRules.comboOf(style).stages
	local stage = stages[math.clamp(event.stage :: number, 1, #stages)]
	return now + stage.startupSeconds
end

function FlourishFx.isPerfect(dashAt: number, lands: number): boolean
	local early = (lands - dashAt) * 1000
	return early <= FlourishFx.EARLY_MS and early >= -FlourishFx.LATE_MS
end

-- Was the blow of somebody within reach of `who` about to land?
local function threatened(who: number, at: Vector3, characterOf: (number) -> Model?): boolean
	local now = os.clock()
	for other, lands in landsAt do
		if other ~= who and FlourishFx.isPerfect(now, lands) then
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
		landsAt[who] = blowLandsAt(event, characterOf(who))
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
		parries[who], landsAt[who] = nil, nil
	end
end

function FlourishFx.start()
	Players.PlayerRemoving:Connect(function(player)
		parries[player.UserId], landsAt[player.UserId] = nil, nil
	end)
end

return FlourishFx
