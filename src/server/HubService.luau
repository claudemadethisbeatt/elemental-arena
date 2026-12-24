--!strict
--[[
	Life at the shrine: gestures everybody can see, the gong and the bell, the chalk rings, and the training floor with its
	dummy that repeats what it was shown. All of it is asked for with one request (HubRequest) and answered by attributes on
	the things themselves, so a client that arrives late sees it as it is.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Combat = require(script.Parent.Combat)
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local Discoveries = require(ReplicatedStorage.Shared.Config.Discoveries)
local DiscoveryService = require(script.Parent.World.DiscoveryService)
local DuelService = require(script.Parent.DuelService)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Network = require(script.Parent.Network)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local RimService = require(script.Parent.RimService)
local SparRules = require(ReplicatedStorage.Shared.SparRules)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Chime = { model: Instance, at: Vector3, kind: string, rungAt: number }
type Ring = { model: Instance, at: Vector3, radius: number, spar: SparRules.Spar }
type Dojo = {
	model: Instance,
	frame: CFrame,
	dummy: number?,
	mode: "Idle" | "Recording" | "Playing",
	owner: Player?,
	since: number,
	strikes: { number }, -- when each recorded swing began, seconds from the start
	thread: thread?,
}

local HubService = {}

local STEP_MS = 100
local EMOTES: { [string]: boolean } =
	{ bow = true, flex = true, ignite = true, roar = true, cheer = true, flare = true }
local GONG_REACH, BELL_REACH = 9, 8
local BOW_REACH = 9
local DOJO_REACH = 15
local RECORD_SECONDS = 3
local LOOP_GAP_SECONDS = 1.4

local chimes: { Chime } = {}
local rings: { Ring } = {}
local dojos: { Dojo } = {}
local emotedAt: { [Player]: number } = {}
local started = false

local function bodyOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then root else nil
end

--------------------------------------------------------------------------------
-- Gestures
--------------------------------------------------------------------------------

-- Whoever bows to a straw dummy is bowed to. It draws that itself, everywhere (client World/InteractFx), from BowSeq.
local function greet(player: Player, character: Model)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	for _, model in CollectionService:GetTagged(WorldConfig.TAGS.dummy) do
		local at = model:GetAttribute("Pivot")
		if typeof(at) == "Vector3" and model:IsDescendantOf(workspace) then
			local way = (at - root.Position) * Vector3.new(1, 0, 1)
			if
				way.Magnitude < BOW_REACH
				and math.abs(at.Y - root.Position.Y) < BOW_REACH
				and (way.Magnitude < 0.5 or root.CFrame.LookVector:Dot(way.Unit) > 0.4)
			then
				local toward = if way.Magnitude < 0.5 then root.CFrame.LookVector else way.Unit
				local seq = model:GetAttribute("BowSeq")
				model:SetAttribute("HitX", -toward.X)
				model:SetAttribute("HitZ", -toward.Z)
				model:SetAttribute("BowSeq", (if type(seq) == "number" then seq else 0) + 1)
				DiscoveryService.give(player, Discoveries.COURTESY)
				return
			end
		end
	end
end

local function emote(player: Player, id: string)
	local now = os.clock()
	local character = player.Character
	if
		not EMOTES[id]
		or not character
		or not bodyOf(player)
		or now - (emotedAt[player] or -math.huge) < Ms.seconds(Timings.emoteEveryMs)
	then
		return
	end
	-- before the bell of a duel, or out of any fight
	local match = DuelService.of(player)
	local early = match ~= nil and match.rules.phase == "Intro"
	local facts = CombatLock.read(character, true, workspace:GetServerTimeNow())
	facts.duel = false
	if not early and (match ~= nil or CombatLock.reason(facts) ~= nil) then
		return
	end
	emotedAt[player] = now
	local seq = character:GetAttribute("EmoteSeq")
	character:SetAttribute("Emote", id)
	character:SetAttribute("EmoteSeq", (if type(seq) == "number" then seq else 0) + 1)
	if id == "bow" then
		greet(player, character)
	end
end

--------------------------------------------------------------------------------
-- Gong and bell
--------------------------------------------------------------------------------

local function ring(chime: Chime, now: number)
	if now - chime.rungAt >= Ms.seconds(Timings.chimeEveryMs) then
		chime.rungAt = now
		chime.model:SetAttribute("RungAt", workspace:GetServerTimeNow())
	end
end

local function onEvent(event: Presentation.Event)
	local player = if event.who then Players:GetPlayerByUserId(event.who) else nil
	local root = if player then bodyOf(player) else nil
	if not root then
		return
	end
	local now = os.clock()
	if event.kind == "Swing" then
		for _, chime in chimes do
			local offset = chime.at - root.Position
			if
				chime.kind == "Gong"
				and offset.Magnitude < GONG_REACH
				and root.CFrame.LookVector:Dot(offset.Unit) > 0.2
			then
				ring(chime, now)
			end
		end
	elseif event.kind == "Dash" then
		for _, chime in chimes do
			if chime.kind == "Bell" and (chime.at - root.Position).Magnitude < BELL_REACH * 1.6 then
				ring(chime, now)
			end
		end
	end
	if event.kind == "Swing" then
		for _, dojo in dojos do
			if dojo.mode == "Recording" and dojo.owner == player and #dojo.strikes < 12 then
				table.insert(dojo.strikes, now - dojo.since)
			end
		end
	end
end

--------------------------------------------------------------------------------
-- The training floor
--------------------------------------------------------------------------------

local function showDojo(dojo: Dojo)
	dojo.model:SetAttribute("Mode", dojo.mode)
	dojo.model:SetAttribute("Strikes", #dojo.strikes)
	dojo.model:SetAttribute("Owner", if dojo.owner then dojo.owner.UserId else nil)
end

local function quiet(dojo: Dojo)
	local thread = dojo.thread
	dojo.thread = nil
	if thread and thread ~= coroutine.running() then
		task.cancel(thread)
	end
	dojo.mode = "Idle"
	dojo.owner = nil
	showDojo(dojo)
end

local function play(dojo: Dojo)
	dojo.mode = "Playing"
	showDojo(dojo)
	dojo.thread = task.spawn(function()
		while dojo.mode == "Playing" do
			local last = 0
			for _, at in dojo.strikes do
				task.wait(math.max(0, at - last))
				last = at
				if dojo.dummy then
					Combat.dummyStrike(dojo.dummy)
				end
			end
			task.wait(math.max(0, RECORD_SECONDS - last) + LOOP_GAP_SECONDS)
		end
	end)
end

local function dojoNear(player: Player): Dojo?
	local root = bodyOf(player)
	for _, dojo in dojos do
		if root and (dojo.frame.Position - root.Position).Magnitude < DOJO_REACH then
			return dojo
		end
	end
	return nil
end

local function train(player: Player, action: string)
	local dojo = dojoNear(player)
	if not dojo or (dojo.owner ~= nil and dojo.owner ~= player) then
		return
	end
	if action == "DojoStop" then
		quiet(dojo)
	elseif action == "DojoRecord" then
		quiet(dojo)
		dojo.owner = player
		dojo.mode = "Recording"
		dojo.since = os.clock()
		dojo.strikes = {}
		showDojo(dojo)
		dojo.thread = task.delay(RECORD_SECONDS, function()
			dojo.thread = nil
			if #dojo.strikes > 0 then
				play(dojo)
			else
				quiet(dojo)
			end
		end)
	elseif action == "DojoPlay" and #dojo.strikes > 0 and dojo.mode == "Idle" then
		dojo.owner = player
		play(dojo)
	end
end

--------------------------------------------------------------------------------

local function stepRings(now: number)
	for _, entry in rings do
		local inside: { number } = {}
		for _, player in Players:GetPlayers() do
			local root = bodyOf(player)
			if root and not DuelService.answersFor(player) then
				local offset = root.Position - entry.at
				if
					math.abs(offset.Y) < 14
					and offset.X * offset.X + offset.Z * offset.Z < entry.radius * entry.radius
				then
					table.insert(inside, player.UserId)
				end
			end
		end
		if SparRules.step(entry.spar, inside, now) then
			local spar = entry.spar
			entry.model:SetAttribute("Phase", spar.phase)
			entry.model:SetAttribute("A", spar.a)
			entry.model:SetAttribute("B", spar.b)
			entry.model:SetAttribute("Winner", spar.winner)
			entry.model:SetAttribute("Yes", 0)
		end
	end
end

local function spar(player: Player)
	for _, entry in rings do
		if SparRules.accept(entry.spar, player.UserId) then
			local yes = 0
			for _ in entry.spar.yes do
				yes += 1
			end
			entry.model:SetAttribute("Yes", yes)
		end
	end
end

-- Somebody who leaves the floor, or the server, gives the dummy back.
local function stepDojos()
	for _, dojo in dojos do
		local owner = dojo.owner
		if owner then
			local root = if owner.Parent then bodyOf(owner) else nil
			if not root or (root.Position - dojo.frame.Position).Magnitude > DOJO_REACH * 2 then
				quiet(dojo)
			end
		end
	end
end

local function onRequest(player: Player, payload: { action: string, id: string? })
	if payload.action == "Emote" and payload.id then
		emote(player, payload.id)
	elseif payload.action == "Rim" then
		RimService.join(player)
	elseif payload.action == "Home" then
		RimService.leave(player)
	elseif payload.action == "Spar" then
		spar(player)
	else
		train(player, payload.action)
	end
end

function HubService.start()
	assert(not started, "HubService.start was already called")
	started = true
	Network.handle("HubRequest", onRequest)
	Combat.observe(onEvent)
	Players.PlayerRemoving:Connect(function(player)
		emotedAt[player] = nil
		for _, dojo in dojos do
			if dojo.owner == player then
				quiet(dojo)
			end
		end
	end)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited >= Ms.seconds(STEP_MS) then
			waited = 0
			stepRings(os.clock())
			stepDojos()
		end
	end)
end

function HubService.adopt(world: Instance)
	local function each(tag: string, take: (model: Instance, at: Vector3) -> ())
		for _, model in CollectionService:GetTagged(tag) do
			local at = model:GetAttribute("Centre")
			if model:IsDescendantOf(world) and typeof(at) == "Vector3" then
				take(model, at)
			end
		end
	end
	each(WorldConfig.TAGS.chime, function(model, at)
		table.insert(chimes, {
			model = model,
			at = at,
			kind = tostring(model:GetAttribute("Kind")),
			rungAt = -math.huge,
		})
	end)
	each(WorldConfig.TAGS.sparRing, function(model, at)
		local radius = model:GetAttribute("Radius")
		table.insert(rings, {
			model = model,
			at = at,
			radius = if type(radius) == "number" then radius else 10,
			spar = SparRules.new(),
		})
	end)
	each(WorldConfig.TAGS.dojo, function(model)
		local frame = model:GetAttribute("Frame")
		if typeof(frame) ~= "CFrame" then
			return
		end
		local dojo: Dojo = {
			model = model,
			frame = frame,
			dummy = nil,
			mode = "Idle",
			owner = nil,
			since = 0,
			strikes = {},
			thread = nil,
		}
		table.insert(dojos, dojo)
		showDojo(dojo)
		task.spawn(function()
			-- on one side of the mat, facing the other
			local home = frame * CFrame.new(-4, 3.4, 0) * CFrame.Angles(0, -math.pi / 2, 0)
			dojo.dummy = Combat.addDummy(home)
		end)
	end)
end

return HubService
