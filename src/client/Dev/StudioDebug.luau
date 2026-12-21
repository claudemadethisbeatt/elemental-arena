--!strict
--[[
	Studio-only debug commands and hotkeys for testing every ult tier in seconds.
	start() returns immediately unless RunService:IsStudio(), so on a live server this module creates no
	commands, connects no input and prints nothing. Parsing lives in StudioDebugModel (pure, tested).

	Chat:    /lvl N  /level N  /cd  /nocd  /ult  /domain  /class <name>  /clearance <0-1>
	         /servertier <Novice|Sky|Domain>  /emote <ignite|roar>  /xp N  /discover  /reclaim
	Hotkeys: hold Right Shift, then 1 = /lvl 1, 2 = /lvl 100, 3 = /lvl 250, 4 = /lvl 500, 5 = /ult,
	         6 = /domain, 7 = /cd, 8 = /emote ignite, 9 = /emote roar
	One "[StudioDebug]" line per command, nothing per frame.

	Each command changes your client (attributes, HUD) AND tells the server through StudioDebugRequest
	(handled only in Studio, see Server/StudioDebugService), so the server's copy of your level and class match and
	/ult and /domain are seen by the other clients.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local ServerTiers = require(ReplicatedStorage.Shared.Config.ServerTiers)

local HudLayoutController = require("../Hud/HudLayoutController")
local InfernoMoves = require("../Vfx/InfernoMoves")
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local Requests = require("../Requests")
local StudioDebugModel = require("./StudioDebugModel")

local StudioDebug = {}

local connections: { RBXScriptConnection } = {}
local instances: { Instance } = {}
local started = false

local function say(message: string)
	print("[StudioDebug] " .. message)
end

-- Studio only (the server registers no handler on live servers). Silent if the remote is missing.
local function tellServer(payload: { [string]: any })
	Requests.fire("StudioDebugRequest", payload)
end

local function setOnPlayerAndCharacter(name: string, value: any)
	local player = Players.LocalPlayer
	player:SetAttribute(name, value)
	local character = player.Character
	if character then
		character:SetAttribute(name, value)
	end
end

local function setLevel(requested: number): number
	local player = Players.LocalPlayer
	local level = PlayerLevel.set(player, requested)
	if player.Character then
		PlayerLevel.set(player.Character, requested)
	end
	return level
end

local function execute(command: StudioDebugModel.Command)
	if command.kind == "lvl" then
		local level = setLevel(command.level)
		HudLayoutController.debugRefresh()
		tellServer({ level = level })
		say(
			if level == command.level
				then ("level set to %d"):format(level)
				else ("level %d clamped to %d (max %d)"):format(
					command.level,
					level,
					PlayerLevel.MAX
				)
		)
	elseif command.kind == "cd" then
		local ok = HudLayoutController.debugResetCooldowns()
		tellServer({ level = PlayerLevel.get(Players.LocalPlayer) })
		say(if ok then "cooldowns zeroed, ult charge 100%" else "HUD is not running yet")
	elseif command.kind == "ult" then
		local ok = HudLayoutController.debugForceUlt()
		tellServer({ level = PlayerLevel.get(Players.LocalPlayer), fireUlt = true })
		say(
			if ok
				then ("ult fired at level %d (server told)"):format(
					PlayerLevel.get(Players.LocalPlayer)
				)
				else "ult not fired (no living character or HUD not running)"
		)
	elseif command.kind == "domain" then
		setLevel(PlayerLevel.MAX)
		HudLayoutController.debugResetCooldowns()
		HudLayoutController.debugRefresh()
		local ok = HudLayoutController.debugForceUlt()
		tellServer({ level = PlayerLevel.MAX, fireUlt = true })
		say(
			if ok
				then "level cap, cooldowns reset, ult fired (Heavy classes open the crimson Domain)"
				else "level cap set, but the ult did not fire"
		)
	elseif command.kind == "class" then
		setOnPlayerAndCharacter("ClassId", command.classId)
		ProceduralAnimator.setClass(command.classId)
		HudLayoutController.debugRefresh()
		tellServer({ classId = command.classId })
		local class = Classes[command.classId]
		say(
			("class %s (%s, %s ult): %s"):format(
				class.name,
				class.element,
				class.ult.weight,
				if class.style
					then "the server fights with this kit"
					else "a preview look over the default kit"
			)
		)
	elseif command.kind == "clearance" then
		local character = Players.LocalPlayer.Character
		if character then
			character:SetAttribute("AnimClearance", command.value)
		end
		ProceduralAnimator.setClearance(command.value)
		say(("accessory clearance %.2f"):format(command.value))
	elseif command.kind == "emote" then
		local character = Players.LocalPlayer.Character
		local clip = InfernoMoves.EMOTE_CLIPS[command.emoteId]
		if character and clip and ProceduralAnimator.play(clip) then
			InfernoMoves.emote(character, command.emoteId)
			say("emote " .. command.emoteId)
		else
			say("no character to emote with yet")
		end
	elseif command.kind == "xp" then
		tellServer({ xp = command.amount })
		say(("asked the server for %d XP"):format(command.amount))
	elseif command.kind == "discover" then
		tellServer({ discover = true })
		say("asked the server to discover every shrine")
	elseif command.kind == "reclaim" then
		tellServer({ reclaim = true })
		say("asked the server to forget your claimed treasures")
	elseif command.kind == "servertier" then
		tellServer({ serverTier = command.tierId })
		say(
			("asked the server to act as the %s tier (see its [ServerGate] line)"):format(
				command.tierId
			)
		)
	end
end

local function run(text: string)
	local result = StudioDebugModel.parse(text, RunService:IsStudio(), Classes, ServerTiers :: any)
	if not result.ok or result.command == nil then
		if result.error ~= "not a command" then
			say(result.error or "rejected")
		end
		return
	end
	execute(result.command)
end

StudioDebug.run = run

local COMMAND_ALIASES = {
	{ "lvl", "/lvl", "/level" },
	{ "cd", "/cd", "/nocd" },
	{ "ult", "/ult", "" },
	{ "domain", "/domain", "" },
	{ "class", "/class", "" },
	{ "clearance", "/clearance", "" },
	{ "servertier", "/servertier", "" },
	{ "emote", "/emote", "" },
	{ "xp", "/xp", "" },
	{ "discover", "/discover", "" },
	{ "reclaim", "/reclaim", "" },
}

function StudioDebug.start()
	if not RunService:IsStudio() or started then
		return
	end
	started = true

	if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
		for _, alias in COMMAND_ALIASES do
			local command = Instance.new("TextChatCommand")
			command.Name = "StudioDebug_" .. alias[1]
			command.PrimaryAlias = alias[2]
			command.SecondaryAlias = alias[3]
			command.Parent = TextChatService
			table.insert(instances, command)
			table.insert(
				connections,
				command.Triggered:Connect(function(_source, unfilteredText)
					run(unfilteredText)
				end)
			)
		end
	else
		table.insert(
			connections,
			Players.LocalPlayer.Chatted:Connect(function(message)
				run(message)
			end)
		)
	end

	local hotkeys: { [Enum.KeyCode]: string } = {
		[Enum.KeyCode.One] = StudioDebugModel.HOTKEYS.One,
		[Enum.KeyCode.Two] = StudioDebugModel.HOTKEYS.Two,
		[Enum.KeyCode.Three] = StudioDebugModel.HOTKEYS.Three,
		[Enum.KeyCode.Four] = StudioDebugModel.HOTKEYS.Four,
		[Enum.KeyCode.Five] = StudioDebugModel.HOTKEYS.Five,
		[Enum.KeyCode.Six] = StudioDebugModel.HOTKEYS.Six,
		[Enum.KeyCode.Seven] = StudioDebugModel.HOTKEYS.Seven,
		[Enum.KeyCode.Eight] = StudioDebugModel.HOTKEYS.Eight,
		[Enum.KeyCode.Nine] = StudioDebugModel.HOTKEYS.Nine,
	}
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed or not UserInputService:IsKeyDown(Enum.KeyCode.RightShift) then
				return
			end
			local text = hotkeys[input.KeyCode]
			if text then
				run(text)
			end
		end)
	)
	say(
		"ready: /lvl /class /xp /discover /reclaim /cd /ult /domain, or hold Right Shift + 1..7 (1=Lv1 2=Lv100 3=Lv250 4=Lv500 5=ult 6=domain 7=cd)"
	)
end

function StudioDebug.stop()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	for _, inst in instances do
		inst:Destroy()
	end
	table.clear(instances)
	started = false
end

return StudioDebug
