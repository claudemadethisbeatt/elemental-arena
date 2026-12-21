--!strict
--[[
	Which character an event's fighter id names, and every fighter character as it appears, for the presentation
	controllers. A player's id is its UserId. A Studio training dummy (Server/TrainingDummy) lives under
	Workspace.TrainingDummies with its id in the CombatFighterId attribute.

	One owner for the connections: per player, its CharacterAdded watcher goes when the player leaves (before,
	every player who ever joined left one behind for the whole session).
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local DUMMIES = "TrainingDummies"
local ID_ATTRIBUTE = "CombatFighterId"

local Fighters = {}

local connections: { RBXScriptConnection } = {}
local perPlayer: { [Player]: RBXScriptConnection } = {}

function Fighters.characterOf(id: number): Model?
	-- A player first: Studio's test players have negative UserIds too.
	local player = Players:GetPlayerByUserId(id)
	if player then
		return player.Character
	end
	local folder = Workspace:FindFirstChild(DUMMIES)
	if folder then
		for _, child in folder:GetChildren() do
			if child:IsA("Model") and child:GetAttribute(ID_ATTRIBUTE) == id then
				return child
			end
		end
	end
	return nil
end

-- Call `onCharacter` for every fighter character there is and every one that appears, until stop().
function Fighters.watch(onCharacter: (Model) -> ())
	assert(#connections == 0, "Fighters is already watching")
	local function watchPlayer(player: Player)
		perPlayer[player] = player.CharacterAdded:Connect(onCharacter)
		if player.Character then
			onCharacter(player.Character)
		end
	end
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	table.insert(connections, Players.PlayerAdded:Connect(watchPlayer))
	table.insert(
		connections,
		Players.PlayerRemoving:Connect(function(player)
			local held = perPlayer[player]
			if held then
				held:Disconnect()
				perPlayer[player] = nil
			end
		end)
	)
	local function watchDummy(child: Instance)
		if child:IsA("Model") then
			onCharacter(child)
		end
	end
	-- One folder watch at a time: the folder is replaced whenever every dummy is cleared and one is made again.
	local folderWatch: RBXScriptConnection? = nil
	local function watchFolder(folder: Instance)
		if folder.Name ~= DUMMIES or not folder:IsA("Folder") then
			return
		end
		if folderWatch then
			folderWatch:Disconnect()
		end
		local watch = folder.ChildAdded:Connect(watchDummy)
		folderWatch = watch
		table.insert(connections, watch)
		for _, child in folder:GetChildren() do
			watchDummy(child)
		end
	end
	table.insert(connections, Workspace.ChildAdded:Connect(watchFolder))
	local folder = Workspace:FindFirstChild(DUMMIES)
	if folder then
		watchFolder(folder)
	end
end

-- Every fighter character there is now.
function Fighters.all(): { Model }
	local found: { Model } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(found, player.Character)
		end
	end
	local folder = Workspace:FindFirstChild(DUMMIES)
	if folder then
		for _, child in folder:GetChildren() do
			if child:IsA("Model") then
				table.insert(found, child)
			end
		end
	end
	return found
end

function Fighters.stop()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for _, connection in perPlayer do
		connection:Disconnect()
	end
	table.clear(perPlayer)
end

return table.freeze(Fighters)
