--!strict
--[[
	Fast travel between shrines a player has found. The client only names a shrine; the server checks that it is found,
	that the player is out of combat (Shared/CombatLock) and off cooldown, both when asked and again when the screen has
	gone dark, so a blow landed during the fade keeps the traveller where they are. The hub's own shrine (Shrines.HOME) is
	open to everybody from the start; every other rule holds for it too.

	The attribute WarpUntil on the character (server time) runs from the start to the end of the journey: the client
	fades by it, and a second request during it is ignored.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Network = require(script.Parent.Parent.Network)
local ProfileService = require(script.Parent.Parent.ProfileService)
local ShrineService = require(script.Parent.ShrineService)
local Shrines = require(ReplicatedStorage.Shared.Config.Shrines)
local Teleport = require(script.Parent.Parent.Teleport)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local TravelService = {}

local readyAt: { [Player]: number } = {}

-- The travelling body, or nil while its player may not leave.
local function free(player: Player): Model?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and humanoid and character:IsDescendantOf(workspace)) then
		return nil
	end
	local facts = CombatLock.read(character, humanoid.Health > 0, workspace:GetServerTimeNow())
	return if CombatLock.reason(facts) == nil then character else nil
end

function TravelService.request(player: Player, payload: { shrine: string })
	local now = os.clock()
	local arrival = ShrineService.arrival(payload.shrine)
	if
		arrival == nil
		or now < (readyAt[player] or 0)
		or not (payload.shrine == Shrines.HOME or ProfileService.hasShrine(player, payload.shrine))
	then
		return
	end
	local character = free(player)
	if not character then
		return
	end
	readyAt[player] = now + Ms.seconds(Timings.warpCooldownMs)
	character:SetAttribute(
		"WarpUntil",
		workspace:GetServerTimeNow() + Ms.seconds(Timings.warpFadeMs + Timings.warpHoldMs)
	)
	task.wait(Ms.seconds(Timings.warpFadeMs))
	if free(player) == character then
		local at = Teleport.standing(arrival.Position, character)
		Teleport.to(player, arrival.Rotation + at + Vector3.new(0, 3.2, 0))
	end
end

function TravelService.start()
	Network.handle("FastTravelRequest", TravelService.request)
	Players.PlayerRemoving:Connect(function(player)
		readyAt[player] = nil
	end)
end

return TravelService
