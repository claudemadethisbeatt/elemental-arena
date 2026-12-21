--!strict
--[[
	"Every player's character, now and later", once. Several effect modules need it, and each used to keep a
	CharacterAdded connection for every player who ever joined, so a long session collected them. Here a player's
	connection goes when the player leaves, and stop() ends everything.

	`added` runs for each character as it appears. Cleaning up after a character is the caller's: its own
	AncestryChanged or Destroying connection already does that in every module that uses this.
]]

local Players = game:GetService("Players")

local CharacterWatch = {}

function CharacterWatch.start(added: (player: Player, character: Model) -> ()): () -> ()
	local perPlayer: { [Player]: RBXScriptConnection } = {}
	local function hook(player: Player)
		if perPlayer[player] then
			return
		end
		perPlayer[player] = player.CharacterAdded:Connect(function(character)
			added(player, character)
		end)
		if player.Character then
			added(player, player.Character)
		end
	end
	local joined = Players.PlayerAdded:Connect(hook)
	local left = Players.PlayerRemoving:Connect(function(player)
		local connection = perPlayer[player]
		if connection then
			connection:Disconnect()
			perPlayer[player] = nil
		end
	end)
	for _, player in Players:GetPlayers() do
		hook(player)
	end
	return function()
		joined:Disconnect()
		left:Disconnect()
		for _, connection in perPlayer do
			connection:Disconnect()
		end
		table.clear(perPlayer)
	end
end

return CharacterWatch
