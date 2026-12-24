--!strict
--[[
	What OTHER fighters' moves look like: the swing, the wind-up and release of an ability, the dash trail, the Awakening
	burst and the charge (Vfx/ChargeFx), drawn from the server's CombatHappened events (Feedback/FeedbackController is the one
	router). A class with shapes and a voice of its own (Vfx/ClassFx) uses those; the rest use the library's. The local
	fighter's own moves are drawn the moment the button is pressed (CombatActions), so this skips it; a landed hit is
	Vfx/HitFeedback.

	Before the Phase 2 merge a second server runtime published AbilitySeq / AbilitySlot attributes for this; the
	events carry the same moments now, so every move a fighter makes reaches every client the same way.
	Presentation only: it never sends anything and never changes an outcome.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DashConfig = require(ReplicatedStorage.Shared.Config.Dash)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Styles = require(ReplicatedStorage.Shared.Config.Styles)

local Afterimage = require("./Afterimage")
local ChargeFx = require("./ChargeFx")
local ClassFx = require("./ClassFx")
local FxTint = require("./FxTint")
local InfernoMoves = require("./InfernoMoves")
local InfernoVfx = require("./InfernoVfx")
local Layers = require("./Layers")
local SlideFx = require("./SlideFx")
local TrailFx = require("./TrailFx")

local MoveFeedback = {}

local function rootOf(character: Model): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- `characterOf` finds a fighter's character from the UserId (or a dummy's id) an event carries.
function MoveFeedback.onEvent(event: Presentation.Event, characterOf: (id: number) -> Model?)
	local who = event.who
	local kind = event.kind
	if
		who == nil
		or not (
			kind == "Swing"
			or kind == "Cast"
			or kind == "Dash"
			or kind == "Slide"
			or kind == "Awakened"
			or kind == "ChargeStart"
			or kind == "ChargeEnd"
		)
	then
		return
	end
	local character = characterOf(who)
	if character and kind == "ChargeEnd" then
		ChargeFx.finish(character, event.reason == "Full") -- our own too: only the server knows it is full
		return
	end
	if character == nil or character == Players.LocalPlayer.Character then
		return
	end
	local root = rootOf(character)
	if root == nil then
		return
	end

	if kind == "Swing" then
		local stage = event.stage :: number
		local tint = FxTint.forPlayer(Players:GetPlayerFromCharacter(character))
		if stage == 4 then
			Afterimage.snap(character, tint.glow, 0.3)
		end
		if not ClassFx.swing(character, stage) then
			InfernoVfx.playMeleeHit(root.CFrame * CFrame.new(0, 0, -3.5), stage, character)
			InfernoMoves.swing(character, stage)
		end
	elseif kind == "Cast" then
		local untilTime = character:GetAttribute(Presentation.awakeningUntilAttribute())
		local awake = type(untilTime) == "number" and untilTime > workspace:GetServerTimeNow()
		for _, style in Styles.defs do
			local slot = table.find(style.loadout, event.ability :: string)
			if slot then
				if not ClassFx.ability(character, slot, awake) then
					InfernoMoves.play(character, slot)
				end
				Layers.cast(character, slot, awake)
				break
			end
		end
	elseif kind == "Dash" then
		local direction = Vector3.new(event.dx :: number, 0, event.dz :: number)
		Afterimage.trail(
			character,
			FxTint.forPlayer(Players:GetPlayerFromCharacter(character)).glow,
			0.35,
			0.06
		)
		TrailFx.run(character, DashConfig.durationSeconds)
		if not ClassFx.dash(character, direction) then
			InfernoVfx.playDashBurst(root.CFrame, direction, character)
			InfernoMoves.dash(character, direction)
		end
	elseif kind == "Slide" then
		SlideFx.begin(character, Vector3.new(event.dx :: number, 0, event.dz :: number))
	elseif kind == "Awakened" then
		if not ClassFx.awaken(character) then
			InfernoVfx.playAwakeningBurst(root.CFrame * CFrame.new(0, -2.5, 0), character)
		end
	else
		ChargeFx.begin(character)
	end
end

return MoveFeedback
