--!strict
--[[
	What OTHER fighters' moves look like: the swing's burning fists, the wind-up and release of an ability, the
	dash trail, the Awakening burst and the charge wisp, drawn from the server's CombatHappened events (Feedback/
	FeedbackController is the one router). The local fighter's own moves are drawn the moment the button
	is pressed (CombatActions), so this skips it; a landed hit is Vfx/HitFeedback.

	Before the Phase 2 merge a second server runtime published AbilitySeq / AbilitySlot attributes for this; the
	events carry the same moments now, so every move a fighter makes reaches every client the same way.
	Presentation only: it never sends anything and never changes an outcome.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Styles = require(ReplicatedStorage.Shared.Config.Styles)

local Afterimage = require("./Afterimage")
local ClassFx = require("./ClassFx")
local FxTint = require("./FxTint")
local InfernoMoves = require("./InfernoMoves")
local InfernoVfx = require("./InfernoVfx")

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
			or kind == "Awakened"
			or kind == "ChargeStart"
		)
	then
		return
	end
	local character = characterOf(who)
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
		InfernoVfx.playMeleeHit(root.CFrame * CFrame.new(0, 0, -3.5), stage, character)
		if stage == 4 then
			Afterimage.snap(character, tint.glow, 0.3)
		end
		if not ClassFx.swing(character, stage) then
			InfernoMoves.swing(character, stage)
		end
	elseif kind == "Cast" then
		-- one set of shapes for every kit, in the caster's own colours (Vfx/OwnerLook)
		for _, style in Styles.defs do
			local slot = table.find(style.loadout, event.ability :: string)
			if slot then
				if not ClassFx.ability(character, slot) then
					InfernoMoves.play(character, slot)
				end
				break
			end
		end
	elseif kind == "Dash" then
		local direction = Vector3.new(event.dx :: number, 0, event.dz :: number)
		InfernoVfx.playDashBurst(root.CFrame, direction, character)
		Afterimage.trail(
			character,
			FxTint.forPlayer(Players:GetPlayerFromCharacter(character)).glow,
			0.35,
			0.06
		)
		if not ClassFx.dash(character, direction) then
			InfernoMoves.dash(character)
		end
	elseif kind == "Awakened" then
		InfernoVfx.playAwakeningBurst(root.CFrame * CFrame.new(0, -2.5, 0), character)
		ClassFx.awaken(character)
	else
		InfernoVfx.playChargeWisp(root.CFrame, character)
	end
end

return MoveFeedback
