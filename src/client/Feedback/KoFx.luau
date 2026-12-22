--!strict
--[[
	The collapse, on every screen at the same moment. The server raises RagdollSeq on a body that was defeated
	(Server/KoService); this is the only thing that starts a collapse here, for the local fighter exactly as for anyone
	else. Each number is played once, so a late Died, a replayed attribute or a respawn cannot fire it again.

	It ends every pose still held on the body (the server has already let the joints go), then draws the fall: a flash of
	the winner-facing colour, dust, a crack in the ground and the winner's knockout burst.
]]

local Players = game:GetService("Players")

local CameraFx = require("../Vfx/CameraFx")
local ClassFx = require("../Vfx/ClassFx")
local ConserveMotion = require("../Settings/ConserveMotion")
local Fighters = require("./Fighters")
local FxTint = require("../Vfx/FxTint")
local GroundFx = require("../Vfx/GroundFx")
local InfernoVfx = require("../Vfx/InfernoVfx")
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local RemotePoser = require("../Animation/RemotePoser")
local SfxController = require("../Audio/SfxController")

local ATTRIBUTE = "RagdollSeq"

local KoFx = {}

local played: { [Model]: number } = {}
local listeners: { (character: Model, own: boolean) -> () } = {}

-- Called once per collapse, after the pose was let go. `own`: the local fighter's.
function KoFx.onCollapse(listener: (character: Model, own: boolean) -> ())
	table.insert(listeners, listener)
end

local function rootOf(character: Model): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function collapse(character: Model)
	local own = character == Players.LocalPlayer.Character
	RemotePoser.stop(character)
	if own then
		ProceduralAnimator.collapse()
	end
	local root = rootOf(character)
	if root then
		local tint = FxTint.forPlayer(Players:GetPlayerFromCharacter(character))
		InfernoVfx.playHitReact(root.CFrame, true, character)
		GroundFx.crack(root.Position, 0.8, tint.glow)
		SfxController.play("KoImpact", root)
		-- the winner's burst, in the winner's colours
		local by = character:GetAttribute("RagdollBy")
		local winner = if type(by) == "number" then Players:GetPlayerByUserId(by) else nil
		local burst = if winner then winner:GetAttribute("Burst") else nil
		if type(burst) == "string" then
			ClassFx.knockout(root.Position - Vector3.new(0, 2.5, 0), burst, winner)
		end
		if own then
			CameraFx.shake(ConserveMotion.scale(0.5), 0.35)
		end
	end
	for _, listener in listeners do
		listener(character, own)
	end
end

-- Follow one body. Feedback/FeedbackController calls it for every fighter, dummies included.
function KoFx.watch(character: Model)
	local function look(first: boolean)
		local seq = character:GetAttribute(ATTRIBUTE)
		if type(seq) ~= "number" or played[character] == seq then
			return
		end
		played[character] = seq
		if not first then
			collapse(character)
		end
	end
	look(true) -- a body that was already down when we arrived is old news
	character:GetAttributeChangedSignal(ATTRIBUTE):Connect(function()
		look(false)
	end)
	character.Destroying:Once(function()
		played[character] = nil
	end)
end

function KoFx.isDown(character: Model): boolean
	return character:GetAttribute(ATTRIBUTE) ~= nil
end

function KoFx.clearAll()
	table.clear(played)
	for _, character in Fighters.all() do
		RemotePoser.stop(character)
	end
end

return KoFx
