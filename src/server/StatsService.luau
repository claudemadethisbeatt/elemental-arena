--!strict
--[[
	What a player has done, counted from Combat's own events: knockouts, the longest run of parries, and the titles those
	earn. Knocking another player out gives a little XP, less each time the same one falls again soon, so nobody can feed
	anybody; a training dummy counts for nothing. Duels report themselves (Server/DuelService).

	The Player attributes Kos and Wins are this session's, for the board everybody sees.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = require(script.Parent.Combat)
local KoService = require(script.Parent.KoService)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local ProfileService = require(script.Parent.ProfileService)
local XpRules = require(ReplicatedStorage.Shared.XpRules)

local StatsService = {}

local parries: { [Player]: number } = {}
-- one ledger per reason: the knockouts inside a duel must not eat the duel's own reward
local ledgers: { [Player]: { [string]: XpRules.Ledger } } = {}
local listeners: { (player: Player, run: number) -> () } = {}
local started = false

-- Hear every parry with the run it belongs to.
function StatsService.onParry(listener: (player: Player, run: number) -> ())
	table.insert(listeners, listener)
end

local function onEvent(event: Presentation.Event)
	if event.kind ~= "Hit" or event.by == nil then
		return
	end
	local player = Players:GetPlayerByUserId(event.who :: number)
	if not player then
		return
	end
	if event.guard == "Parry" then
		local run = (parries[player] or 0) + 1
		parries[player] = run
		if run >= 5 then
			ProfileService.grantTitle(player, "ParryWall")
		end
		if run > 1 then
			ProfileService.updateStats(player, function(stats)
				stats.bestParries = math.max(stats.bestParries, run)
			end)
		end
		for _, listener in listeners do
			listener(player, run)
		end
	elseif (event.amount :: number) > 0 and event.blocked ~= true then
		parries[player] = 0
	end
end

-- XP for beating `foe`, by how often that happened lately. `base` 0 gives nothing.
function StatsService.reward(player: Player, foe: Player, base: number, reason: string)
	local own = ledgers[player] or {}
	ledgers[player] = own
	local ledger = own[reason] or XpRules.new()
	own[reason] = ledger
	local amount = XpRules.reward(ledger, foe.UserId, base, os.clock())
	if amount > 0 then
		ProfileService.addXp(player, amount, reason)
	end
end

function StatsService.count(player: Player, attribute: "Kos" | "Wins")
	local before = player:GetAttribute(attribute)
	player:SetAttribute(attribute, (if type(before) == "number" then before else 0) + 1)
end

function StatsService.start()
	assert(not started, "StatsService.start was already called")
	started = true
	Combat.observe(onEvent)
	KoService.onKo(function(ko)
		local victim, killer = ko.victimPlayer, ko.killerPlayer
		if victim then
			parries[victim] = 0
		end
		if killer and victim then
			StatsService.count(killer, "Kos")
			ProfileService.updateStats(killer, function(stats)
				stats.kos += 1
			end)
			StatsService.reward(killer, victim, XpRules.KO, "knockout")
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		parries[player] = nil
		ledgers[player] = nil
	end)
end

return StatsService
