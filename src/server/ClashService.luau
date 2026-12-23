--!strict
--[[
	Watches for two attacks that meet (Shared/ClashRules), holds both fighters where they are for Timings.clashMs (or
	clashHeavyMs), counts their answers, tells everybody how it stands, and throws the loser back. It is over at once, and
	both are let go, when either of them leaves, falls or loses their body: nobody can be left standing in one. Both are untouchable and still meanwhile, so nobody else decides it. The
	client only sends that it tapped; how many count is worked out here.

	A crowd likes it: `onClash` tells the duel service and the hype of an arena.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AbilitiesConfig = require(ReplicatedStorage.Shared.Config.Abilities)
local AwakeningConfig = require(ReplicatedStorage.Shared.Config.Awakening)
local ClashRules = require(ReplicatedStorage.Shared.ClashRules)
local Combat = require(script.Parent.Combat)
local Invulnerable = require(script.Parent.Invulnerable)
local Movement = require(script.Parent.Movement)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Network = require(script.Parent.Network)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local StylesConfig = require(ReplicatedStorage.Shared.Config.Styles)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local ClashService = {}

local THROW, HEAVY_THROW, APART = 9, 18, 5 -- studs
local LOSER_STUN, HEAVY_STUN = 0.7, 1
local GRACE = 0.05 -- the shelter outlasts the hold by this much, so it cannot lapse in between
-- The Awakened specials that go at somebody (Shared/Presentation, UltMove).
local HEAVY_MOVES: { [string]: boolean } = { Mark = true, Zip = true, Vesper = true }
local recent: { [number]: ClashRules.Move } = {}
local running: { [number]: ClashRules.Clash } = {} -- by both ids
local listeners: { (winner: number?, loser: number?) -> () } = {}
local started = false

function ClashService.onClash(listener: (winner: number?, loser: number?) -> ())
	table.insert(listeners, listener)
end

local function rootOf(id: number): BasePart?
	local model = Combat.modelOf(id)
	local root = model and model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function tell(clash: ClashRules.Clash, phase: string, winner: number?)
	local a, b = rootOf(clash.a), rootOf(clash.b)
	if not (a and b) then
		return
	end
	local middle = (a.Position + b.Position) / 2
	Network.broadcast("ClashHappened", {
		phase = phase,
		a = clash.a,
		b = clash.b,
		kind = clash.kind,
		winner = winner,
		lean = ClashRules.lean(clash),
		x = middle.X,
		y = middle.Y,
		z = middle.Z,
		endsAt = workspace:GetServerTimeNow() + math.max(0, clash.endsAt - os.clock()),
	})
end

local function lengthMs(clash: ClashRules.Clash): number
	return if clash.kind == "beam" then Timings.clashHeavyMs else Timings.clashMs
end

local function finish(clash: ClashRules.Clash)
	if running[clash.a] ~= clash then
		return -- ended before, another way
	end
	running[clash.a], running[clash.b] = nil, nil
	local a, b = rootOf(clash.a), rootOf(clash.b)
	local winner = ClashRules.winner(clash)
	for _, id in { clash.a, clash.b } do
		local model = Combat.modelOf(id)
		local humanoid = model and model:FindFirstChildOfClass("Humanoid")
		if model then
			Invulnerable.set(model, 0)
		end
		if humanoid then
			Invulnerable.letGo(humanoid)
		end
	end
	if not (a and b) then
		-- one of them is gone: nobody won, and whoever watches is told it is over
		Network.broadcast(
			"ClashHappened",
			{ phase = "off", a = clash.a, b = clash.b, kind = clash.kind }
		)
		return
	end
	tell(clash, "end", winner)
	if winner then
		local heavy = clash.kind == "beam"
		local loser = if winner == clash.a then clash.b else clash.a
		local from = if winner == clash.a then a.Position else b.Position
		local by = Players:GetPlayerByUserId(winner)
		if heavy and by then
			Combat.areaHit(by, loser, from, ClashRules.HURT, 0)
		end
		Combat.shove(
			loser,
			from,
			if heavy then HEAVY_THROW else THROW,
			if heavy then HEAVY_STUN else LOSER_STUN
		)
	else
		Combat.shove(clash.a, b.Position, APART, 0.3)
		Combat.shove(clash.b, a.Position, APART, 0.3)
	end
	for _, listener in listeners do
		listener(winner, if winner then (if winner == clash.a then clash.b else clash.a) else nil)
	end
end

local function begin(a: ClashRules.Move, b: ClashRules.Move)
	local ms = if a.kind == "beam" then Timings.clashHeavyMs else Timings.clashMs
	local clash = ClashRules.new(a.id, b.id, a.kind, os.clock(), ms)
	running[a.id], running[b.id] = clash, clash
	recent[a.id], recent[b.id] = nil, nil
	local seconds = Ms.seconds(ms)
	for _, id in { a.id, b.id } do
		local model = Combat.modelOf(id)
		local humanoid = model and model:FindFirstChildOfClass("Humanoid")
		if model and humanoid then
			Combat.breakOff(id)
			Movement.stop(model, true)
			Invulnerable.set(model, seconds + GRACE)
			Invulnerable.holdStill(humanoid, seconds)
		end
	end
	tell(clash, "begin", nil)
	-- one thread for the whole of it: how it stands, whether it is decided, whether both are still there
	task.spawn(function()
		local told = 0
		while running[clash.a] == clash and os.clock() < clash.endsAt do
			task.wait(Ms.seconds(Timings.clashTellMs))
			if
				not (rootOf(clash.a) and rootOf(clash.b))
				or ClashRules.decided(clash, os.clock(), ms, Timings.clashLeastMs)
			then
				break
			end
			local lean = ClashRules.lean(clash)
			if lean ~= told and running[clash.a] == clash then
				told = lean
				tell(clash, "tug", nil)
			end
		end
		finish(clash)
	end)
end

-- The heaviest ability of a kit is its third.
local function isHeavy(ability: string): boolean
	for _, style in StylesConfig.defs do
		if style.loadout[3] == ability then
			return AbilitiesConfig.defs[ability] ~= nil
		end
	end
	return false
end

local function onEvent(event: Presentation.Event)
	local id = event.who
	if event.kind == "Defeat" and id then
		recent[id] = nil
		local clash = running[id]
		if clash then
			finish(clash)
		end
		return
	end
	if id == nil or running[id] or not Players:GetPlayerByUserId(id) then
		return
	end
	local kind: "rush" | "beam"
	if event.kind == "Dash" then
		kind = "rush"
	elseif
		event.kind == "UltMove" and HEAVY_MOVES[event.move :: string]
		or event.kind == "Cast"
			and (event.ability == AwakeningConfig.cast.id or isHeavy(event.ability :: string))
	then
		kind = "beam"
	else
		return
	end
	local root = rootOf(id)
	if not root then
		return
	end
	local way = if event.kind == "Dash"
		then Vector3.new(event.dx :: number, 0, event.dz :: number)
		elseif event.kind == "UltMove" and event.tx then Vector3.new(
			if event.move == "Mark"
				then event.x :: number - root.Position.X
				else event.tx :: number - root.Position.X,
			0,
			if event.move == "Mark"
				then event.z :: number - root.Position.Z
				else event.tz :: number - root.Position.Z
		)
		else root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if way.Magnitude < 0.1 then
		return
	end
	way = way.Unit
	local move: ClashRules.Move = {
		id = id,
		kind = kind,
		at = os.clock(),
		x = root.Position.X,
		z = root.Position.Z,
		dx = way.X,
		dz = way.Z,
	}
	for other, theirs in recent do
		if
			other ~= id
			and not running[other]
			and ClashRules.meet(
				move,
				theirs,
				if kind == "beam" then Timings.clashHeavyWindowMs else Timings.clashWindowMs
			)
		then
			begin(move, theirs)
			return
		end
	end
	recent[id] = move
end

function ClashService.isClashing(id: number): boolean
	return running[id] ~= nil
end

function ClashService.start()
	assert(not started, "ClashService.start was already called")
	started = true
	Combat.observe(onEvent)
	Network.handle("ClashRequest", function(player)
		local clash = running[player.UserId]
		if clash then
			ClashRules.tap(clash, player.UserId, os.clock(), lengthMs(clash))
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		recent[player.UserId] = nil
		local clash = running[player.UserId]
		if clash then
			finish(clash)
		end
	end)
end

return ClashService
