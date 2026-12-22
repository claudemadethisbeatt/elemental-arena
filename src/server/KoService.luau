--!strict
--[[
	A knockout, once, decided here. Combat says who fell (its Defeat event, sent once per life); this service then, in the
	same step:
	  - lets the body fall (Ragdoll) with its physics on the server, and raises RagdollSeq on it. Every client, the victim's
	    too, starts its own collapse from that one attribute (client Feedback/KoFx), so nobody sees a different moment
	  - ends what the body was still showing (a dive, a landing), so nothing of it can go off later
	  - tells the two fighters what the last exchange was (KoHappened), and sets the respawn going

	Others join in with `onKo` (duels, stats, the crowd) and may keep the respawn to themselves (Respawn.hold).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Combat = require(script.Parent.Combat)
local KoLedger = require(ReplicatedStorage.Shared.KoLedger)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Network = require(script.Parent.Network)
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Ragdoll = require(script.Parent.Ragdoll)
local Respawn = require(script.Parent.Respawn)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

export type Ko = {
	victim: number,
	killer: number?,
	victimPlayer: Player?,
	killerPlayer: Player?,
	move: string,
	victimSide: KoLedger.Side,
	killerSide: KoLedger.Side,
}

local KoService = {}

local PUSH, LIFT = 26, 16 -- studs a second the last blow throws the body
local ledger = KoLedger.new()
local listeners: { (Ko) -> () } = {}
local readyAt: { [Player]: number } = {} -- when the button of the death screen starts to work
local started = false

function KoService.onKo(listener: (Ko) -> ())
	table.insert(listeners, listener)
end

local function card(player: Player?): { [string]: any }?
	if not player then
		return nil
	end
	return {
		name = player.DisplayName,
		id = player.UserId,
		classId = player:GetAttribute("ClassId"),
		level = PlayerLevel.get(player),
		title = player:GetAttribute("Title"),
	}
end

local function away(from: Model?, to: Model): Vector3
	if from then
		local flat = (to:GetPivot().Position - from:GetPivot().Position) * Vector3.new(1, 0, 1)
		if flat.Magnitude > 0.1 then
			return flat.Unit
		end
	end
	return -to:GetPivot().LookVector
end

local function onDefeat(event: Presentation.Event)
	local victim, killer = event.who :: number, event.by
	local model = Combat.modelOf(victim)
	if not model then
		return
	end
	if killer == victim then
		killer = nil
	end
	local now = os.clock()
	local window = Ms.seconds(Timings.koWindowMs)
	local seq = model:GetAttribute("RagdollSeq")
	model:SetAttribute("SpawnDropState", nil)
	Ragdoll.collapse(
		model,
		away(if killer then Combat.modelOf(killer) else nil, model) * PUSH + Vector3.new(0, LIFT, 0)
	)
	model:SetAttribute("RagdollAt", workspace:GetServerTimeNow())
	model:SetAttribute("RagdollBy", killer)
	model:SetAttribute("RagdollSeq", (if type(seq) == "number" then seq else 0) + 1)

	local victimPlayer = Players:GetPlayerByUserId(victim)
	local killerPlayer = if killer then Players:GetPlayerByUserId(killer) else nil
	local ko: Ko = {
		victim = victim,
		killer = killer,
		victimPlayer = victimPlayer,
		killerPlayer = killerPlayer,
		move = if killer then KoLedger.moveName(event.ability) else "The fall",
		victimSide = KoLedger.side(ledger, victim, killer, now, window),
		killerSide = if killer
			then KoLedger.side(ledger, killer, victim, now, window)
			else { parries = 0, biggest = 0, biggestMove = nil },
	}
	KoLedger.forget(ledger, victim)
	if victimPlayer then
		readyAt[victimPlayer] = now + Ms.seconds(Timings.respawnEarliestMs)
		Respawn.after(victimPlayer, Timings.respawnMs)
	end
	for _, listener in listeners do
		listener(ko)
	end
	local serverNow = workspace:GetServerTimeNow()
	local respawns = victimPlayer ~= nil and Respawn.isWaiting(victimPlayer)
	if victimPlayer then
		Network.send("KoHappened", victimPlayer, {
			role = "victim",
			foe = card(killerPlayer),
			move = ko.move,
			mine = ko.victimSide,
			theirs = ko.killerSide,
			earliestAt = if respawns
				then serverNow + Ms.seconds(Timings.respawnEarliestMs)
				else nil,
			respawnAt = if respawns then serverNow + Ms.seconds(Timings.respawnMs) else nil,
		})
	end
	if killerPlayer then
		Network.send("KoHappened", killerPlayer, {
			role = "killer",
			foe = card(victimPlayer),
			move = ko.move,
			mine = ko.killerSide,
			theirs = ko.victimSide,
		})
	end
end

local function onEvent(event: Presentation.Event)
	if event.kind == "Hit" then
		KoLedger.record(ledger, {
			at = os.clock(),
			who = event.who :: number,
			by = event.by,
			ability = event.ability,
			amount = event.amount :: number,
			parried = event.guard == "Parry",
		}, Ms.seconds(Timings.koWindowMs))
	elseif event.kind == "Defeat" then
		onDefeat(event)
	end
end

function KoService.start()
	assert(not started, "KoService.start was already called")
	started = true
	Ragdoll.start()
	Combat.observe(onEvent)
	Network.handle("RespawnRequest", function(player)
		if Respawn.isWaiting(player) and os.clock() >= (readyAt[player] or math.huge) then
			readyAt[player] = nil
			Respawn.now(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		readyAt[player] = nil
		KoLedger.forget(ledger, player.UserId)
	end)
end

return KoService
