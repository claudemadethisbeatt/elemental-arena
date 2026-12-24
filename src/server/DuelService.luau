--!strict
--[[
	Duels: who waits, who meets whom, and everything Shared/DuelRules asks for. A player steps on a queue pad to wait and off
	it to stop, or asks for the next duel straight from the end of the last and then waits wherever they are; two who wait
	are taken to a free arena. For each round both get a fresh body on their mark, stand through
	the walk-in untouchable, and fight; a knockout or a step over the edge ends it. Afterwards the arena keeps them a moment
	for a rematch, and then they drop back into the valley.

	While a duel lasts its two respawns are ours (Respawn.hold), and its two cannot travel, change class or be pulled into
	anything else (the attribute InDuel, Shared/CombatLock). Everybody hears about every duel (DuelChanged): the board, the
	scoreboard and the spectators draw from that one message.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ClassService = require(script.Parent.ClassService)
local ClassSlot = require(ReplicatedStorage.Shared.ClassSlot)
local Combat = require(script.Parent.Combat)
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local DuelRules = require(ReplicatedStorage.Shared.DuelRules)
local Invulnerable = require(script.Parent.Invulnerable)
local KoService = require(script.Parent.KoService)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Network = require(script.Parent.Network)
local ProfileService = require(script.Parent.ProfileService)
local Respawn = require(script.Parent.Respawn)
local SpawnDropService = require(script.Parent.SpawnDropService)
local StatsService = require(script.Parent.StatsService)
local Teleport = require(script.Parent.Teleport)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)
local XpRules = require(ReplicatedStorage.Shared.XpRules)

type Arena = {
	name: string,
	centre: Vector3,
	radius: number,
	marks: { CFrame },
	duel: Match?,
}
type Match = {
	id: number,
	rules: DuelRules.Duel,
	arena: Arena,
	players: { [number]: Player },
	lowest: { [number]: number }, -- the least health each had this round
	asked: { [number]: boolean }, -- who asked for the rematch after losing
	wasLoser: number?, -- of the duel before, when this is a rematch
	burnAt: number,
	told: string,
	foughtAt: number, -- when the bell of this round rang
	fastest: { [number]: number }, -- each one's quickest knockout in this duel, in ms
	parries: { [number]: number },
}

local DuelService = {}

local TIMING: DuelRules.Timing = table.freeze({
	introMs = Timings.duelIntroMs,
	roundIntroMs = Timings.duelRoundIntroMs,
	roundEndMs = Timings.duelRoundEndMs,
	victoryMs = Timings.duelVictoryMs,
	decisionMs = Timings.duelDecisionMs,
	suddenMs = Timings.duelSuddenMs,
	shrinkMs = Timings.duelShrinkMs,
	tradeMs = Timings.duelTradeMs,
})
local STEP_MS = 100
local BURN_EVERY_MS, BURN = 500, 4
local PAD_RADIUS = 6
local EDGE_DROP = 9 -- studs below the floor that is over the edge

local arenas: { Arena } = {}
local pads: { { at: Vector3, model: Instance } } = {}
local waiting: { Player } = {}
local quick: { [Player]: boolean } = {} -- who waits without a pad, until matched or told not to
local inDuel: { [Player]: Match } = {}
local rivals: { [string]: { [number]: number } } = {} -- duels won against each other this session
local nextId = 1
local started = false

function DuelService.of(player: Player): any
	return inDuel[player]
end

-- The middle of every ring in which two are fighting now.
function DuelService.running(): { Vector3 }
	local list: { Vector3 } = {}
	for _, arena in arenas do
		if arena.duel then
			table.insert(list, arena.centre)
		end
	end
	return list
end

local function pairKey(a: number, b: number): string
	return math.min(a, b) .. ":" .. math.max(a, b)
end

local function card(player: Player): { [string]: any }
	return {
		id = player.UserId,
		name = player.DisplayName,
		classId = player:GetAttribute("ClassId"),
		title = player:GetAttribute("Title"),
		level = player:GetAttribute("PlayerLevel"),
		streak = player:GetAttribute("Streak") or 0,
	}
end

local function describe(match: Match): { [string]: any }
	local rules = match.rules
	local serverNow, now = workspace:GetServerTimeNow(), os.clock()
	local rivalry = rivals[pairKey(rules.a, rules.b)] or {}
	return {
		id = match.id,
		arena = match.arena.name,
		x = match.arena.centre.X,
		y = match.arena.centre.Y,
		z = match.arena.centre.Z,
		radius = match.arena.radius,
		a = card(match.players[rules.a]),
		b = card(match.players[rules.b]),
		winsA = rules.wins[rules.a],
		winsB = rules.wins[rules.b],
		rivalA = rivalry[rules.a] or 0,
		rivalB = rivalry[rules.b] or 0,
		phase = rules.phase,
		round = rules.round,
		winner = rules.winner,
		how = rules.how,
		readyA = rules.ready[rules.a] == true,
		readyB = rules.ready[rules.b] == true,
		-- server times, so every screen counts the same clock
		endsAt = if rules.endsAt < math.huge then serverNow + (rules.endsAt - now) else nil,
		suddenAt = if rules.phase == "Fight"
			then serverNow + (rules.since - now) + Ms.seconds(TIMING.suddenMs)
			else nil,
	}
end

-- Tell everybody how every duel stands. Sent when something changed, and to one player when they arrive.
local function tell(only: Player?)
	local list = {}
	for _, arena in arenas do
		if arena.duel then
			table.insert(list, describe(arena.duel))
		end
	end
	local payload = { duels = list, waiting = #waiting }
	if only then
		Network.send("DuelChanged", only, payload)
	else
		Network.broadcast("DuelChanged", payload)
	end
end

--------------------------------------------------------------------------------

local function mark(player: Player, on: boolean)
	player:SetAttribute("InDuel", if on then true else nil)
	local character = player.Character
	if character then
		character:SetAttribute("InDuel", if on then true else nil)
	end
end

-- A fresh body on its mark, untouchable and still until the bell.
local function place(match: Match, id: number, side: number)
	local player = match.players[id]
	if not player or player.Parent == nil or inDuel[player] ~= match then
		return
	end
	SpawnDropService.skipNext(player)
	Respawn.now(player)
	local character = player.Character
	if inDuel[player] ~= match or not character then
		return
	end
	mark(player, true)
	Teleport.to(player, Teleport.grounded(match.arena.marks[side], character))
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local left = match.rules.endsAt - os.clock()
	if humanoid and match.rules.phase == "Intro" and left > 0 then
		Invulnerable.set(character, left)
		Invulnerable.holdStill(humanoid, left)
	end
end

local function begin(match: Match)
	match.lowest = {}
	task.spawn(place, match, match.rules.a, 1)
	task.spawn(place, match, match.rules.b, 2)
end

local function leaveQueue(player: Player)
	quick[player] = nil
	player:SetAttribute("QuickQueue", nil)
	local index = table.find(waiting, player)
	if index then
		table.remove(waiting, index)
		player:SetAttribute("Queued", nil)
	end
end

local function open(a: Player, b: Player, arena: Arena)
	leaveQueue(a)
	leaveQueue(b)
	local match: Match = {
		id = nextId,
		rules = DuelRules.new(a.UserId, b.UserId, TIMING, os.clock()),
		arena = arena,
		players = { [a.UserId] = a, [b.UserId] = b },
		lowest = {},
		asked = {},
		wasLoser = nil,
		burnAt = 0,
		told = "",
		foughtAt = 0,
		fastest = {},
		parries = {},
	}
	nextId += 1
	arena.duel = match
	for _, player in { a, b } do
		inDuel[player] = match
		Respawn.hold(player)
		mark(player, true)
	end
	begin(match)
end

-- Back to the valley, with a drop like any other life.
local function close(match: Match)
	match.arena.duel = nil
	for _, player in match.players do
		if inDuel[player] == match then
			inDuel[player] = nil
			Respawn.release(player)
			if player.Parent then
				mark(player, false)
				task.spawn(Respawn.now, player)
			end
		end
	end
end

local function rewardRound(match: Match)
	local rules = match.rules
	local winner = if rules.winner then match.players[rules.winner] else nil
	if not winner then
		return
	end
	if rules.how == "ring" then
		ProfileService.grantTitle(winner, "RingOut")
	elseif rules.how == "ko" and match.foughtAt > 0 then
		match.fastest[winner.UserId] = ClassSlot.faster(
			match.fastest[winner.UserId],
			math.max(1, math.floor((os.clock() - match.foughtAt) * 1000))
		)
	end
	local least = match.lowest[winner.UserId]
	if least and least < 15 then
		ProfileService.grantTitle(winner, "IronWill")
	elseif least and least >= 100 then
		ProfileService.grantTitle(winner, "Untouched")
	end
end

-- Both of them get the duel on their profile, each as they saw it.
local function record(match: Match, winnerId: number)
	local rules = match.rules
	local at = os.time()
	for id, player in match.players do
		local foe = match.players[DuelRules.other(rules, id)]
		ProfileService.recordDuel(player, {
			at = at,
			foe = foe.DisplayName,
			foeClass = tostring(foe:GetAttribute("ClassId")),
			class = tostring(player:GetAttribute("ClassId")),
			won = id == winnerId,
			left = rules.how == "left",
			ring = rules.how == "ring",
			parries = match.parries[id] or 0,
			fastestKoMs = match.fastest[id] or 0,
		})
	end
	match.parries, match.fastest = {}, {} -- a rematch is a duel of its own
end

local function rewardDuel(match: Match)
	local rules = match.rules
	local winnerId = rules.winner :: number
	local loserId = DuelRules.other(rules, winnerId)
	local winner, loser = match.players[winnerId], match.players[loserId]
	local ms = math.floor((os.clock() - rules.startedAt) * 1000)
	record(match, winnerId)
	local key = pairKey(winnerId, loserId)
	rivals[key] = rivals[key] or {}
	rivals[key][winnerId] = (rivals[key][winnerId] or 0) + 1
	local streak = ((winner:GetAttribute("Streak") :: number?) or 0) + 1
	winner:SetAttribute("Streak", streak)
	StatsService.count(winner, "Wins")
	ProfileService.updateStats(winner, function(stats)
		stats.duelWins += 1
		stats.bestStreak = math.max(stats.bestStreak, streak)
		if rules.how ~= "left" then
			stats.fastestWinMs = ClassSlot.faster(stats.fastestWinMs, ms)
		end
	end)
	if loser.Parent then
		loser:SetAttribute("Streak", 0)
		ProfileService.updateStats(loser, function(stats)
			stats.duelLosses += 1
		end)
	end
	if rules.how ~= "left" then
		StatsService.reward(winner, loser, XpRules.DUEL_WIN, "duel")
		StatsService.reward(loser, winner, XpRules.DUEL_LOSS, "duel")
	end
	if match.wasLoser == winnerId and match.asked[winnerId] then
		ProfileService.grantTitle(winner, "RunItBack")
	end
	match.wasLoser = loserId
	match.asked = {}
end

local function handle(match: Match, event: DuelRules.Event)
	local rules = match.rules
	if event == "begin" or event == "rematch" then
		begin(match)
	elseif event == "fight" then
		match.foughtAt = os.clock()
	elseif event == "roundEnd" then
		rewardRound(match)
		-- whoever still stands is untouchable while the other falls
		for id, player in match.players do
			local character = player.Character
			if character and id == rules.winner then
				Invulnerable.set(character, Ms.seconds(TIMING.roundEndMs + TIMING.victoryMs))
			end
		end
	elseif event == "victory" then
		rewardDuel(match)
		local winner = match.players[rules.winner :: number]
		local character = winner and winner.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if character and humanoid and humanoid.Health > 0 then
			Invulnerable.set(character, Ms.seconds(TIMING.victoryMs))
			Invulnerable.holdStill(humanoid, Ms.seconds(TIMING.victoryMs))
			character:SetAttribute("VictoryAt", workspace:GetServerTimeNow())
		end
	elseif event == "over" then
		close(match)
	end
end

local function overTheEdge(arena: Arena, at: Vector3): boolean
	local flat = (at - arena.centre) * Vector3.new(1, 0, 1)
	return at.Y < arena.centre.Y - EDGE_DROP or flat.Magnitude > arena.radius * 1.5
end

local function watch(match: Match, now: number)
	local rules = match.rules
	if rules.phase ~= "Fight" then
		return
	end
	local ring = DuelRules.ring(rules, now, TIMING) * match.arena.radius
	local burns = DuelRules.isSudden(rules, now, TIMING) and now >= match.burnAt
	if burns then
		match.burnAt = now + Ms.seconds(BURN_EVERY_MS)
	end
	for id, player in match.players do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (character and root and root:IsA("BasePart")) then
			continue
		end
		local health = character:GetAttribute("CombatHealth")
		if type(health) == "number" then
			match.lowest[id] = math.min(match.lowest[id] or math.huge, health)
		end
		if overTheEdge(match.arena, root.Position) then
			if DuelRules.fell(rules, id, "ring", now) then
				-- out: nothing on the way down is a move any more, theirs or against them, and everybody sees the fall
				Combat.breakOff(id)
				Invulnerable.set(character, Ms.seconds(TIMING.roundEndMs + TIMING.victoryMs))
				character:SetAttribute("RingOut", workspace:GetServerTimeNow())
			end
		elseif burns then
			local flat = (root.Position - match.arena.centre) * Vector3.new(1, 0, 1)
			if flat.Magnitude > ring then
				Combat.damage(player, BURN)
			end
		end
	end
end

-- May this player begin a duel at all right now?
local function free(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return character ~= nil
		and humanoid ~= nil
		and inDuel[player] == nil
		-- somebody behind the start menu is sheltered (SpawnDropService): a duel does not fetch them from there
		and not Invulnerable.isOn(character)
		and CombatLock.reason(
				CombatLock.read(character, humanoid.Health > 0, workspace:GetServerTimeNow())
			)
			== nil
end

local function stepQueue(): boolean
	local changed = false
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local on = false
		if quick[player] then
			on = inDuel[player] == nil
		elseif root and root:IsA("BasePart") and inDuel[player] == nil then
			for _, pad in pads do
				local offset = root.Position - pad.at
				if
					math.abs(offset.Y) < 7
					and offset.X * offset.X + offset.Z * offset.Z < PAD_RADIUS * PAD_RADIUS
				then
					on = true
				end
			end
		end
		local queued = table.find(waiting, player) ~= nil
		if on and not queued and free(player) then
			table.insert(waiting, player)
			player:SetAttribute("Queued", true)
			changed = true
		elseif not on and queued then
			leaveQueue(player)
			changed = true
		end
	end
	if #waiting >= 2 then
		for _, arena in arenas do
			if arena.duel == nil and #waiting >= 2 then
				-- the first two who can come: one who waits from afar may be busy at the moment
				local able: { Player } = {}
				for _, player in waiting do
					if #able < 2 and free(player) then
						table.insert(able, player)
					end
				end
				if #able == 2 then
					open(able[1], able[2], arena)
					changed = true
				end
				break
			end
		end
	end
	if changed then
		for _, pad in pads do
			pad.model:SetAttribute("Waiting", #waiting)
		end
	end
	return changed
end

local function step()
	local now = os.clock()
	local changed = stepQueue()
	for _, arena in arenas do
		local match = arena.duel
		while match do
			watch(match, now)
			local event: DuelRules.Event? = DuelRules.step(match.rules, now, TIMING)
			if event == nil then
				break
			end
			changed = true
			handle(match, event)
			match = arena.duel
		end
	end
	if changed then
		tell()
	end
end

local function onRequest(player: Player, payload: { action: string })
	local match = inDuel[player]
	if payload.action == "Rematch" and match then
		if DuelRules.again(match.rules, player.UserId) then
			match.asked[player.UserId] = true
			tell()
		end
	elseif payload.action == "Unqueue" then
		if quick[player] then
			leaveQueue(player)
			tell()
		end
	elseif match and (payload.action == "Leave" or match.rules.phase == "Decision") then
		-- to go on to the next is to leave this one, and is no way out of a duel that is still being fought
		local event: DuelRules.Event? =
			DuelRules.left(match.rules, player.UserId, os.clock(), TIMING)
		if event then
			handle(match, event)
			if payload.action == "Requeue" then
				quick[player] = true
				player:SetAttribute("QuickQueue", true)
			end
			tell()
		end
	end
end

-- For the world: a duelist over the edge is this service's, not a rescue.
function DuelService.answersFor(player: Player): boolean
	return inDuel[player] ~= nil
end

-- Has this player gone over the edge of the ring they fight in? What they do on the way down is no part of the fight.
function DuelService.isOffFloor(player: Player, at: Vector3): boolean
	local match = inDuel[player]
	if match == nil then
		return false
	end
	local off = at - match.arena.centre
	return DuelRules.isOffFloor(off.X, off.Y, off.Z, match.arena.radius)
end

function DuelService.start()
	assert(not started, "DuelService.start was already called")
	started = true
	Network.handle("DuelRequest", onRequest)
	ClassService.blockWhen(function(player)
		return if inDuel[player] then "Not during a duel" else nil
	end)
	KoService.onKo(function(ko)
		local player = ko.victimPlayer
		local match = if player then inDuel[player] else nil
		if match then
			DuelRules.fell(match.rules, ko.victim, "ko", os.clock())
		end
	end)
	StatsService.onParry(function(player)
		local match = inDuel[player]
		if match and match.rules.phase == "Fight" then
			match.parries[player.UserId] = (match.parries[player.UserId] or 0) + 1
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		leaveQueue(player)
		local match = inDuel[player]
		if match then
			local event: DuelRules.Event? =
				DuelRules.left(match.rules, player.UserId, os.clock(), TIMING)
			if event then
				handle(match, event)
			end
			inDuel[player] = nil
			tell()
		end
	end)
	Players.PlayerAdded:Connect(function(player)
		tell(player)
	end)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited >= Ms.seconds(STEP_MS) then
			waited = 0
			step()
		end
	end)
end

-- The arenas and pads of a world that has been built (Server/World calls it when the ground stands).
function DuelService.adopt(world: Instance)
	for _, model in CollectionService:GetTagged(WorldConfig.TAGS.duelArena) do
		local centre, radius = model:GetAttribute("Centre"), model:GetAttribute("Radius")
		local one, two = model:GetAttribute("MarkA"), model:GetAttribute("MarkB")
		if
			model:IsDescendantOf(world)
			and typeof(centre) == "Vector3"
			and type(radius) == "number"
			and typeof(one) == "CFrame"
			and typeof(two) == "CFrame"
		then
			table.insert(arenas, {
				name = tostring(model:GetAttribute("Title")),
				centre = centre,
				radius = radius,
				marks = { one, two },
				duel = nil,
			})
		end
	end
	for _, model in CollectionService:GetTagged(WorldConfig.TAGS.queuePad) do
		local at = model:GetAttribute("Centre")
		if model:IsDescendantOf(world) and typeof(at) == "Vector3" then
			table.insert(pads, { at = at, model = model })
		end
	end
end

return DuelService
