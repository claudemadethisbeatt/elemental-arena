--!strict
--[[
	A quiet place shows that it has noticed (Config/Discoveries): while this player stands still in one, a few lights of their
	class gather round them, more the longer they stay, and open into its figure when the place has answered. It says nothing
	in words, and it gives nothing: that is the server's (Server/World/DiscoveryService), by the same rules.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local DiscoveryRules = require(ReplicatedStorage.Shared.DiscoveryRules)
local FighterSensor = require(ReplicatedStorage.Shared.World.FighterSensor)
local FloorFx = require("../Vfx/FloorFx")
local FxParts = require("../Vfx/FxParts")
local FxTint = require("../Vfx/FxTint")
local OwnerLook = require("../Vfx/OwnerLook")
local SfxController = require("../Audio/SfxController")

local Glimpses = {}

local LOOK_EVERY = 0.1
local FROM = 0.2 -- of the time it asks for: nobody who only walks by sees it
local REACH = 6

local origin = Vector3.zero
local memory = DiscoveryRules.new()
local waited, moteAt, turn = 0, 0, 0

function Glimpses.start(world: Instance)
	local at = world:GetAttribute("Origin")
	origin = if typeof(at) == "Vector3" then at else Vector3.zero
end

function Glimpses.step(dt: number)
	waited += dt
	if waited < LOOK_EVERY then
		return
	end
	waited = 0
	local character = Players.LocalPlayer.Character
	if not character then
		return
	end
	local humanoid, root = FighterSensor.parts(character)
	if not (humanoid and root) then
		return
	end
	local now = os.clock()
	local own = root.Position - origin
	local feet = own.Y - humanoid.HipHeight - root.Size.Y / 2
	local class = OwnerLook.classOf(character)
	local facts = CombatLock.read(character, humanoid.Health > 0, workspace:GetServerTimeNow())
	local place = DiscoveryRules.step(memory, {
		x = own.X,
		z = own.Z,
		feet = feet,
		classId = class,
		peaceful = CombatLock.reason(facts) == nil,
	}, now)
	local ground = origin + Vector3.new(own.X, feet + 0.1, own.Z)
	local tint = FxTint.forCharacter(character)
	if place then
		FloorFx.of(class)(ground, REACH, tint.glow, 1500, 0.3)
		SfxController.playAtPosition("WorldShrine", ground, { volume = 0.5 })
		return
	end
	local share = DiscoveryRules.share(memory, now)
	if share < FROM or share >= 1 or now < moteAt then
		return
	end
	moteAt = now + 0.5 - 0.35 * share
	turn += 2.4
	local out = Vector3.new(math.cos(turn), 0, math.sin(turn)) * REACH * (1.1 - 0.5 * share)
	FxParts.show({
		shape = "Block",
		color = if math.random() < 0.5 then tint.core else tint.glow,
		from = CFrame.new(ground + out),
		to = CFrame.new(ground + out * 0.35 + Vector3.new(0, 4.5, 0)) * CFrame.Angles(2, 3, 0),
		size = Vector3.one * 0.18,
		grow = Vector3.one * 0.05,
		alpha = 0.15,
		ms = 1500,
	})
end

return Glimpses
