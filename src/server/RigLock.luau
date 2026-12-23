--!strict
--[[
	Every player spawns as the canonical body (Server/CanonicalRig), never as their own avatar: no packages, layered
	clothing, accessories or body scales. Combat poses, hit volumes and the arena's doorways are made for that body.

	How. The body is built once and becomes StarterPlayer.StarterCharacter, which Roblox then clones for every spawn
	without loading the player's avatar at all. Nobody spawns before it is ready (CharacterAutoLoads is off until
	then), nor before `ready` says the world has a floor to stand on.

	Belt and braces: anything personal that still arrives on a body is removed as it appears, and a body that lacks one
	of the thirteen joints is replaced once. If the engine cannot build the template (offline, a service error), players
	spawn normally and the same plain description is applied to them, so the game stays playable.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local CanonicalRig = require(script.Parent.CanonicalRig)
local Ms = require(ReplicatedStorage.Shared.Ms)
local RigRules = require(ReplicatedStorage.Shared.RigRules)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local STARTER_NAME = "StarterCharacter"
local BUILD_TRIES = 4

local RigLock = {}

local started = false
local replaced: { [Player]: boolean } = {} -- given one new body already, so a broken template cannot loop
local watchers: { [Player]: { RBXScriptConnection } } = {}

local function spawnPlayer(player: Player)
	local ok, reason = pcall(function()
		player:LoadCharacterAsync()
	end)
	if not ok and player.Parent then
		warn("[Rig] a player could not be spawned: " .. tostring(reason))
	end
end

local function installTemplate(): boolean
	for try = 1, BUILD_TRIES do
		local ok, result = pcall(function(): any
			return (CanonicalRig.build(STARTER_NAME))
		end)
		if ok then
			local old = StarterPlayer:FindFirstChild(STARTER_NAME)
			if old then
				old:Destroy()
			end
			result.Parent = StarterPlayer
			return true
		end
		if try == BUILD_TRIES then
			warn(
				"[Rig] the canonical body could not be built, using a description: "
					.. tostring(result)
			)
		else
			task.wait(Ms.seconds(Timings.rigBuildRetryMs * try))
		end
	end
	return false
end

local function strip(item: Instance)
	if RigRules.isPersonal(item.ClassName) then
		task.defer(function()
			item:Destroy()
		end)
	end
end

local function onCharacter(player: Player, character: Model)
	local canonical = character:GetAttribute(RigRules.MARK) == true
	if not canonical then
		-- not the template: make the avatar plain in place
		local humanoid = character:WaitForChild("Humanoid", 5)
		if humanoid and humanoid:IsA("Humanoid") then
			pcall(function()
				humanoid:ApplyDescriptionResetAsync(CanonicalRig.description())
			end)
			character:SetAttribute(RigRules.MARK, true)
		end
	end
	for _, item in character:GetChildren() do
		-- the body's own colours came with the template
		if item.ClassName ~= "BodyColors" then
			strip(item)
		end
	end
	local list = watchers[player]
	if list then
		if list[2] then
			list[2]:Disconnect()
		end
		list[2] = character.ChildAdded:Connect(strip)
	end
	task.wait(Ms.seconds(Timings.rigCheckMs))
	if player.Character ~= character or not character.Parent then
		return
	end
	local missing = RigRules.missing(CanonicalRig.joints(character))
	if #missing == 0 then
		replaced[player] = nil
		return
	end
	warn("[Rig] a body lacks these joints: " .. table.concat(missing, ", "))
	if not replaced[player] then
		replaced[player] = true
		spawnPlayer(player)
	end
end

local function watch(player: Player)
	if watchers[player] then
		return
	end
	watchers[player] = {
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end),
	}
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
end

-- Call before anything can spawn. `ready` yields until the world can hold a fighter.
function RigLock.start(ready: () -> ())
	assert(not started, "RigLock.start was already called")
	started = true
	Players.CharacterAutoLoads = false
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		local list = watchers[player]
		if list then
			for _, connection in list do
				connection:Disconnect()
			end
		end
		watchers[player] = nil
		replaced[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	task.spawn(function()
		installTemplate()
		ready()
		Players.CharacterAutoLoads = true
		for _, player in Players:GetPlayers() do
			local character = player.Character
			if character == nil or character:GetAttribute(RigRules.MARK) ~= true then
				task.spawn(spawnPlayer, player)
			end
		end
	end)
end

return RigLock
