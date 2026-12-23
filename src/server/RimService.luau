--!strict
--[[
	The galleries over the duelling rings, for people who came to watch. Whoever is free may ask to be taken to one while
	somebody fights there ("Rim"), and home again ("Home"); they are taken home by themselves when the duel is over.

	A watcher is only a watcher. They are untouchable, and an untouchable fighter can do nothing (Server/Combat): no
	blow, cast, dash or charge leaves a gallery, and nothing cast in the ring can be stopped or taken by one of them. They
	stand behind the stands, across a gap, in a cage of clear walls (Builder/Zones/Arenas); and since a client moves its own
	body, the server looks too, and puts back whoever is not where the gallery is. What is left to them is to look and to
	make a gesture.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local DuelService = require(script.Parent.DuelService)
local Invulnerable = require(script.Parent.Invulnerable)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Teleport = require(script.Parent.Teleport)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Rim = { frame: CFrame, width: number }
type Watcher = { character: Model, rim: Rim, spot: CFrame, home: CFrame, quietSince: number? }

local RimService = {}

RimService.ATTRIBUTE = "OnRim" -- on the character: the server time it came
local ABOVE, BELOW, DEEP = 14, 6, 9 -- studs from the middle of a gallery that are still the gallery
local SHELTER = 3 -- seconds of protection at a time, renewed at every look

local rims: { Rim } = {}
local watchers: { [Player]: Watcher } = {}

function RimService.isWatching(player: Player): boolean
	return watchers[player] ~= nil
end

local function nearest(centre: Vector3): { Rim }
	local list = table.clone(rims)
	table.sort(list, function(a, b)
		return (a.frame.Position - centre).Magnitude < (b.frame.Position - centre).Magnitude
	end)
	return { list[1], list[2] }
end

-- A free place along the parapet: people stand side by side, not in each other.
local function place(rim: Rim): CFrame
	local taken = 0
	for _, watcher in watchers do
		if watcher.rim == rim then
			taken += 1
		end
	end
	local places = math.max(1, math.floor(rim.width / 3.2))
	local slot = taken % places
	-- from the middle outwards, left and right in turn
	local offset = math.ceil(slot / 2) * (if slot % 2 == 1 then 1 else -1) * 3.2
	return rim.frame * CFrame.new(offset, 0, 0)
end

function RimService.leave(player: Player)
	local watcher = watchers[player]
	if not watcher then
		return
	end
	watchers[player] = nil
	local character = watcher.character
	if player.Character == character and character.Parent then
		character:SetAttribute(RimService.ATTRIBUTE, nil)
		Teleport.to(player, watcher.home)
		Invulnerable.set(character, 0)
	end
end

-- Take a player to a gallery over somebody's duel. Returns whether they went.
function RimService.join(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local duels = DuelService.running()
	if
		watchers[player]
		or #duels == 0
		or #rims == 0
		or DuelService.of(player) ~= nil
		or not (character and humanoid and root and root:IsA("BasePart"))
		or Invulnerable.isOn(character)
		or CombatLock.reason(
				CombatLock.read(character, humanoid.Health > 0, workspace:GetServerTimeNow())
			)
			~= nil
	then
		return false
	end
	local sides = nearest(duels[1])
	-- the emptier side
	local count = { 0, 0 }
	for _, watcher in watchers do
		for i, rim in sides do
			count[i] += if watcher.rim == rim then 1 else 0
		end
	end
	local rim = if sides[2] and count[2] < count[1] then sides[2] else sides[1]
	local spot = place(rim)
	watchers[player] = {
		character = character,
		rim = rim,
		spot = spot,
		home = root.CFrame,
		quietSince = nil,
	}
	Invulnerable.set(character, SHELTER)
	character:SetAttribute(RimService.ATTRIBUTE, workspace:GetServerTimeNow())
	if not Teleport.to(player, spot) then
		RimService.leave(player)
		return false
	end
	return true
end

local function look()
	local duels = DuelService.running()
	for player, watcher in watchers do
		local character = watcher.character
		local root = character:FindFirstChild("HumanoidRootPart")
		if player.Character ~= character or not (root and root:IsA("BasePart")) then
			watchers[player] = nil
			continue
		end
		Invulnerable.set(character, SHELTER)
		local at = watcher.rim.frame:PointToObjectSpace(root.Position)
		if
			math.abs(at.X) > watcher.rim.width / 2 + 5
			or math.abs(at.Z) > DEEP
			or at.Y > ABOVE
			or at.Y < -BELOW
		then
			Teleport.to(player, watcher.spot)
		end
		-- the duel here is over when none is near any more
		local on = false
		for _, centre in duels do
			on = on or (centre - watcher.rim.frame.Position).Magnitude < 100
		end
		if on then
			watcher.quietSince = nil
		else
			local since = watcher.quietSince or os.clock()
			watcher.quietSince = since
			if os.clock() - since > Ms.seconds(Timings.rimStayMs) then
				task.spawn(RimService.leave, player)
			end
		end
	end
end

function RimService.start()
	Players.PlayerRemoving:Connect(function(player)
		watchers[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(Ms.seconds(Timings.rimLookMs))
			look()
		end
	end)
end

-- The galleries of a world that has been built.
function RimService.adopt(world: Instance)
	for _, model in CollectionService:GetTagged(WorldConfig.TAGS.rim) do
		local frame, width = model:GetAttribute("Frame"), model:GetAttribute("Width")
		if
			model:IsDescendantOf(world)
			and typeof(frame) == "CFrame"
			and type(width) == "number"
		then
			table.insert(rims, { frame = frame, width = width })
		end
	end
end

return RimService
