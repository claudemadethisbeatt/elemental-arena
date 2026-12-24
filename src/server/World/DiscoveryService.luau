--!strict
--[[
	Gives what the quiet places of the valley give (Config/Discoveries): a title and a little XP, once, to the class that
	found it, and a drop colour to whoever found enough of them. The server watches where a body really stands; a client asks for nothing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local Discoveries = require(ReplicatedStorage.Shared.Config.Discoveries)
local DiscoveryRules = require(ReplicatedStorage.Shared.DiscoveryRules)
local ProfileService = require(script.Parent.Parent.ProfileService)

local DiscoveryService = {}

local origin = Vector3.zero
local memories: { [Player]: DiscoveryRules.Memory } = {}

local FOUND: { [string]: boolean } = { [Discoveries.COURTESY] = true }
for _, place in Discoveries.PLACES do
	FOUND[place.id] = true
end

-- Something was found. Returns whether it was new.
function DiscoveryService.give(player: Player, id: string): boolean
	if not FOUND[id] or not ProfileService.grantTitle(player, id, Discoveries.XP) then
		return false
	end
	local found = 0
	for _, title in ProfileService.titlesOf(player) do
		found += if FOUND[title] then 1 else 0
	end
	if found >= Discoveries.MOST_OF then
		ProfileService.grantAura(player, Discoveries.AURA)
	end
	return true
end

function DiscoveryService.step(
	player: Player,
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	now: number
)
	local memory = memories[player]
	if memory == nil then
		memory = DiscoveryRules.new()
		memories[player] = memory
	end
	local own = root.Position - origin
	local class = player:GetAttribute("ClassId")
	local facts = CombatLock.read(character, humanoid.Health > 0, workspace:GetServerTimeNow())
	local place = DiscoveryRules.step(memory, {
		x = own.X,
		z = own.Z,
		feet = own.Y - humanoid.HipHeight - root.Size.Y / 2,
		classId = if type(class) == "string" then class else nil,
		peaceful = CombatLock.reason(facts) == nil,
	}, now)
	if place then
		DiscoveryService.give(player, place.id)
	end
end

function DiscoveryService.forget(player: Player)
	memories[player] = nil
end

function DiscoveryService.start(world: Instance)
	local at = world:GetAttribute("Origin")
	origin = if typeof(at) == "Vector3" then at else Vector3.zero
end

return DiscoveryService
