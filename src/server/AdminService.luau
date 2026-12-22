--!strict
--[[
	The operator commands. A client sends the words (AdminRequest); this decides by the UserId the engine itself gives for
	the sender, never by anything in the message, and asks AdminConfig every time. Somebody who is not on the list gets
	nothing: no answer, no effect, one line in the server's log.

	The Player attribute Operator only tells a client whether to register the chat command. It opens nothing.
]]

local Players = game:GetService("Players")

local AdminConfig = require(script.Parent.AdminConfig)
local Network = require(script.Parent.Network)
local TornadoService = require(script.Parent.World.TornadoService)

local AdminService = {}

local refused: { [number]: boolean } = {}

local function onRequest(player: Player, payload: any)
	if not AdminConfig.isOperator(player.UserId) then
		if not refused[player.UserId] then
			refused[player.UserId] = true
			print("[Admin] refused a command from user " .. player.UserId)
		end
		return
	end
	if payload.option == "stop" then
		TornadoService.stop()
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		TornadoService.call(root.Position + root.CFrame.LookVector * 50, payload.option == "duels")
	end
end

local function greet(player: Player)
	if AdminConfig.isOperator(player.UserId) then
		player:SetAttribute("Operator", true)
	end
end

function AdminService.start()
	Network.handle("AdminRequest", onRequest)
	Players.PlayerAdded:Connect(greet)
	for _, player in Players:GetPlayers() do
		greet(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		refused[player.UserId] = nil
	end)
end

return AdminService
