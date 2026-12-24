--!strict
--[[
	The landing strike, decided here (Shared/LandingRules). The server watches every body come down with its own eyes; a
	request says only "now". It is honoured when that body did land hard within the last moment, or does so within the
	next (a press can be heard before the landing it belongs to). Anything else is the light attack the player pressed, so
	no press is ever lost.

	A fighter over the edge of a duel strikes nothing, wherever they come down (`barWhen`, Server/DuelService).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Combat = require(script.Parent.Combat)
local FighterSensor = require(ReplicatedStorage.Shared.World.FighterSensor)
local LandingConfig = require(ReplicatedStorage.Shared.Config.Landing)
local LandingRules = require(ReplicatedStorage.Shared.LandingRules)
local Ms = require(ReplicatedStorage.Shared.Ms)
local UltModeRules = require(ReplicatedStorage.Shared.UltModeRules)

type Body = {
	character: Model,
	watch: LandingRules.Watch,
	teleportedAt: unknown,
	waitUntil: number?, -- a press that came before its landing
}

local LandingStrikeService = {}

local CALM = 8 -- studs a second up or down: a body that stood and still does needs no look at the ground

local bodies: { [Player]: Body } = {}
local bars: { (player: Player, at: Vector3) -> boolean } = {}
local started = false

-- Another service may say that a fall does not count: `asked` is given the player and where the body is.
function LandingStrikeService.barWhen(asked: (player: Player, at: Vector3) -> boolean)
	table.insert(bars, asked)
end

local function isBarred(player: Player, body: Body, root: BasePart): boolean
	local character = body.character
	local lostUntil = character:GetAttribute("RingOutUntil")
	local teleportedAt = character:GetAttribute("TeleportedAt")
	if teleportedAt ~= body.teleportedAt then
		body.teleportedAt = teleportedAt
		return true
	end
	if
		root.Anchored
		or character:GetAttribute("SpawnDropState") == "Diving"
		or (type(lostUntil) == "number" and lostUntil > workspace:GetServerTimeNow())
		or character:GetAttribute(UltModeRules.ALOFT) == true
	then
		return true
	end
	for _, asked in bars do
		if asked(player, root.Position) then
			return true
		end
	end
	return false
end

local function strike(player: Player, body: Body, root: BasePart): boolean
	body.waitUntil = nil -- its cooldown, longer than any window, is what makes one landing one strike
	return Combat.landingStrike(player, root.Position)
end

local function step()
	local now = os.clock()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root: BasePart? = nil
		if character then
			local _, found = FighterSensor.parts(character)
			root = found
		end
		if not (character and root) then
			bodies[player] = nil
			continue
		end
		local known: Body? = bodies[player]
		local mine: Body = if known and known.character == character
			then known
			else {
				character = character,
				watch = LandingRules.new(LandingConfig.staleSpeed),
				teleportedAt = character:GetAttribute("TeleportedAt"),
				waitUntil = nil,
			}
		bodies[player] = mine
		local barred = isBarred(player, mine, root)
		if
			mine.watch.peak == nil
			and not mine.watch.barred
			and not barred
			and math.abs(root.AssemblyLinearVelocity.Y) < CALM
		then
			mine.waitUntil = nil
			continue
		end
		local seen = FighterSensor.sense(character)
		if seen == nil then
			bodies[player] = nil
			continue
		end
		local hard = LandingRules.observe(mine.watch, LandingConfig, {
			y = seen.y,
			vy = seen.vy,
			grounded = seen.grounded,
			barred = barred,
		}, now)
		local waitUntil = mine.waitUntil
		if waitUntil and hard then
			strike(player, mine, root)
		elseif waitUntil and (now > waitUntil or not LandingRules.isFalling(mine.watch)) then
			mine.waitUntil = nil
			if not mine.watch.barred then
				Combat.lightAttack(player)
			end
		end
	end
end

-- The LandingStrike action. Returns whether something came of it.
function LandingStrikeService.request(player: Player): boolean
	local body = bodies[player]
	local root = if body then body.character:FindFirstChild("HumanoidRootPart") else nil
	if not (body and root and root:IsA("BasePart")) or player.Character ~= body.character then
		return false
	end
	if body.watch.barred or isBarred(player, body, root) then
		return false -- going over the edge: there is nothing to strike
	end
	local now = os.clock()
	if LandingRules.isOpen(body.watch, LandingConfig, now, LandingConfig.latencyMs) then
		return strike(player, body, root) or Combat.lightAttack(player)
	elseif LandingRules.isFalling(body.watch) then
		body.waitUntil = now + Ms.seconds(LandingConfig.waitMs)
		return true
	end
	return Combat.lightAttack(player)
end

function LandingStrikeService.start()
	assert(not started, "LandingStrikeService.start was already called")
	started = true
	Players.PlayerRemoving:Connect(function(player)
		bodies[player] = nil
	end)
	RunService.Heartbeat:Connect(step)
end

return LandingStrikeService
