--!strict
--[[
	Click / tap to blast during the drop-in. After PLAY hands over, a Left Mouse Button click (desktop) or a
	touch tap (mobile) on the game world asks the server for the drop-in blast. Intent only: the request
	carries nothing, the server checks the drop itself (DropBlastService).
	  ignored  anything the UI consumed (HUD buttons, the layout editor), anything before PLAY (the controller
	           is only started by the menu's handoff), anything outside the drop window
	  debounce the same DropBlastRules.canFire the server runs, from the character's replicated drop
	           attributes: one blast per drop and a cooldown, so spam-clicking sends a single request
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local DropBlastRules = require(ReplicatedStorage.Shared.DropBlastRules)

local DropBlastFx = require("../Vfx/DropBlastFx")
local Players = game:GetService("Players")

local DropBlastController = {}

local connection: RBXScriptConnection? = nil
local lastToken: number? = nil
local lastAt: number? = nil

local function onInput(input: InputObject, processed: boolean)
	if processed then
		return
	end
	if
		input.UserInputType ~= Enum.UserInputType.MouseButton1
		and input.UserInputType ~= Enum.UserInputType.Touch
	then
		return
	end
	local character = Players.LocalPlayer.Character
	if not character then
		return
	end
	local now = workspace:GetServerTimeNow()
	local seq = character:GetAttribute("SpawnDropSeq")
	local ok = DropBlastRules.canFire(
		character:GetAttribute("SpawnDropState"),
		seq,
		character:GetAttribute("SpawnDropLandedAt"),
		now,
		lastToken,
		lastAt
	)
	if not ok then
		return
	end
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local event = remotes and remotes:FindFirstChild("DropBlast")
	if not (event and event:IsA("RemoteEvent")) then
		return
	end
	lastToken, lastAt = seq :: number, now
	DropBlastFx.predictLocal() -- the shockwave starts at the click, not after the round trip
	event:FireServer({})
end

function DropBlastController.start()
	DropBlastController.stop()
	connection = UserInputService.InputBegan:Connect(onInput)
end

function DropBlastController.stop()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	lastToken, lastAt = nil, nil
end

return DropBlastController
