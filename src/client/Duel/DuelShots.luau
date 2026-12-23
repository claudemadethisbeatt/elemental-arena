--!strict
--[[
	The camera of a duel, through Feedback/CameraFeel: the sweep past both fighters before the first bell, the turn round the
	winner at the end, and the view of somebody who watches from the valley. Each gives way at once when its moment is
	over, when the player asks (any fighting key), or when something with a better claim takes the camera; with reduced
	motion there is no sweep.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CameraFeel = require("../Feedback/CameraFeel")
local ConserveMotion = require("../Settings/ConserveMotion")
local DuelState = require("./DuelState")
local FirstPerson = require("../Feedback/FirstPerson")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local DuelShots = {}

local release: (() -> ())? = nil
local watching: number? = nil -- the duel being spectated
local watchers: { (duel: DuelState.Duel?) -> () } = {}

local function rootOf(id: number): BasePart?
	local player = Players:GetPlayerByUserId(id)
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function ease(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

local function stop()
	local current = release
	release = nil
	if current then
		current()
	end
end

function DuelShots.skip()
	if watching == nil then
		stop()
	end
end

-- Past one fighter's shoulder, across the ring, to behind the player.
function DuelShots.intro(duel: DuelState.Duel, seconds: number)
	local me = Players.LocalPlayer.UserId
	if ConserveMotion.isOn() or (duel.a.id ~= me and duel.b.id ~= me) then
		return
	end
	stop()
	local foeId = if duel.a.id == me then duel.b.id else duel.a.id
	local centre = Vector3.new(duel.x, duel.y + 3, duel.z)
	FirstPerson.suspend("Intro", true)
	release = CameraFeel.play({
		blendSeconds = 0.35,
		onEnd = function()
			FirstPerson.suspend("Intro", false)
		end,
		frame = function(elapsed)
			local own, foe = rootOf(me), rootOf(foeId)
			if elapsed > seconds or not (own and foe) then
				return nil
			end
			local t = elapsed / seconds
			if t < 0.42 then
				-- low and close to the opponent, sliding across
				local side = foe.CFrame.RightVector * (6 - 9 * ease(t / 0.42))
				local at = foe.Position + foe.CFrame.LookVector * 9 + side - Vector3.new(0, 1, 0)
				return CFrame.lookAt(at, foe.Position + Vector3.new(0, 1, 0)), 48
			end
			local u = ease((t - 0.42) / 0.58)
			local from = centre + Vector3.new(0, 12, 0) + own.CFrame.RightVector * 26
			local to = own.Position - own.CFrame.LookVector * 11 + Vector3.new(0, 5, 0)
			return CFrame.lookAt(from:Lerp(to, u), centre:Lerp(foe.Position, u)), 62 + 8 * u
		end,
	}, true)
end

-- Slowly round the winner, a little from below.
function DuelShots.victory(winner: number)
	local root = rootOf(winner)
	if not root or watching then
		return
	end
	stop()
	local seconds = Ms.seconds(Timings.duelVictoryMs) - 0.6
	local still = ConserveMotion.isOn()
	local ahead = root.CFrame.LookVector
	FirstPerson.suspend("Victory", true)
	release = CameraFeel.play({
		blendSeconds = 0.4,
		onEnd = function()
			FirstPerson.suspend("Victory", false)
		end,
		frame = function(elapsed)
			if elapsed > seconds or not root.Parent then
				return nil
			end
			local angle = if still then 0 else -0.5 + ease(elapsed / seconds)
			local way = CFrame.Angles(0, angle, 0):VectorToWorldSpace(ahead)
			local at = root.Position
				+ way * (10 - 2 * ease(elapsed / seconds))
				+ Vector3.new(0, 0.4, 0)
			return CFrame.lookAt(at, root.Position + Vector3.new(0, 1.1, 0)), 46
		end,
	}, true)
end

function DuelShots.isWatching(): boolean
	return watching ~= nil
end

function DuelShots.onWatch(listener: (duel: DuelState.Duel?) -> ())
	table.insert(watchers, listener)
end

local function tellWatchers(duel: DuelState.Duel?)
	for _, listener in watchers do
		listener(duel)
	end
end

function DuelShots.leave()
	if watching then
		watching = nil
		stop()
		tellWatchers(nil)
	end
end

-- Watch a duel from beside the ring, until it is over or the watcher has enough.
function DuelShots.watch(id: number)
	local duel = DuelState.byId(id)
	if not duel or DuelState.mine() then
		return
	end
	DuelShots.leave()
	stop()
	watching = id
	FirstPerson.suspend("Watch", true)
	local eye: Vector3? = nil
	release = CameraFeel.play({
		blendSeconds = 0,
		onEnd = function()
			FirstPerson.suspend("Watch", false)
			if watching == id then
				watching = nil
				tellWatchers(nil)
			end
		end,
		frame = function(_, dt)
			local now = DuelState.byId(id)
			if watching ~= id or not now then
				return nil
			end
			local a, b = rootOf(now.a.id), rootOf(now.b.id)
			local centre = Vector3.new(now.x, now.y + 3, now.z)
			local middle = if a and b then (a.Position + b.Position) / 2 else centre
			if (middle - centre).Magnitude > now.radius * 2 then
				middle = centre -- one of them is on the way in or out
			end
			local apart = if a and b
				then math.clamp((a.Position - b.Position).Magnitude, 8, 60)
				else 24
			local line = if a and b
				then (a.Position - b.Position) * Vector3.new(1, 0, 1)
				else Vector3.zAxis
			local side = if line.Magnitude > 1
				then line.Unit:Cross(Vector3.yAxis)
				else Vector3.xAxis
			-- stay on the side of the line the camera is already on
			if eye and (eye - middle):Dot(side) < 0 then
				side = -side
			end
			local wanted = middle + side * (14 + apart * 0.7) + Vector3.new(0, 7 + apart * 0.18, 0)
			eye = if eye then eye:Lerp(wanted, 1 - math.exp(-2.4 * dt)) else wanted
			return CFrame.lookAt(eye :: Vector3, middle), 60
		end,
	}, true)
	if release then
		tellWatchers(duel)
	else
		watching = nil
		FirstPerson.suspend("Watch", false)
	end
end

-- The next duel after the one being watched, or the first.
function DuelShots.next()
	local duels = DuelState.get().duels
	if #duels == 0 then
		return
	end
	local index = 0
	for i, duel in duels do
		if duel.id == watching then
			index = i
		end
	end
	DuelShots.watch(duels[index % #duels + 1].id)
end

return DuelShots
