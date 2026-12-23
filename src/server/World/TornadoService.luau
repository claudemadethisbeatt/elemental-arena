--!strict
--[[
	A tornado that an operator called (Server/AdminService). The server alone moves bodies: it pulls with the same
	constraint the wind uses, throws from the core, tells the movement watch about both, and breaks the cover it passes.
	Whoever is thrown out of the world is brought back like anybody else who falls out of it.

	It passes over a duel: nobody who is in one is touched, unless it was called with "duels". It hurts nobody, and it ends
	by itself after Timings.tornadoMs. Clients draw it from the Workspace attributes TornadoPath, TornadoFrom, TornadoSeed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MotionGuard = require(script.Parent.Parent.MotionGuard)
local Ms = require(ReplicatedStorage.Shared.Ms)
local PropService = require(script.Parent.PropService)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local TornadoRules = require(ReplicatedStorage.Shared.World.TornadoRules)
local WeatherService = require(script.Parent.WeatherService)
local WindService = require(script.Parent.WindService)

local TornadoService = {}

local path: TornadoRules.Path? = nil
local floorY = 0
local duelsToo = false
local calls = 0
local thrownAt: { [BasePart]: number } = {}
local brokeAt = 0
local GRACE_MS = 1200

function TornadoService.isUp(): boolean
	return path ~= nil
end

function TornadoService.stop()
	if path == nil then
		return
	end
	path = nil
	calls += 1
	for root in thrownAt do
		WindService.drag(root, nil)
	end
	table.clear(thrownAt)
	workspace:SetAttribute("TornadoPath", nil)
	WeatherService.hold(nil)
end

-- Begin one at `at`. One at a time: a second call moves it.
function TornadoService.call(at: Vector3, evenDuels: boolean)
	TornadoService.stop()
	calls += 1
	local mine = calls
	duelsToo = evenDuels
	floorY = if evenDuels then at.Y - 3 else 0
	local seed = math.random(1, 100000)
	path = { x = at.X, z = at.Z, seed = seed, startedAt = workspace:GetServerTimeNow() }
	brokeAt = 0
	workspace:SetAttribute("TornadoSeed", seed)
	workspace:SetAttribute("TornadoFrom", (path :: TornadoRules.Path).startedAt)
	workspace:SetAttribute("TornadoPath", Vector3.new(at.X, floorY, at.Z))
	WeatherService.hold("Storm")
	task.delay(Ms.seconds(Timings.tornadoMs), function()
		if calls == mine then
			TornadoService.stop()
		end
	end)
end

-- One pass over one body, from the world's loop. `free` is false for a body something else is moving.
function TornadoService.step(player: Player, root: BasePart, humanoid: Humanoid, free: boolean)
	local current = path
	if current == nil then
		return
	end
	local touched = free and (duelsToo or player:GetAttribute("InDuel") ~= true)
	local now = workspace:GetServerTimeNow()
	local fx, fz = TornadoRules.at(current, now)
	local body = root.Position
	local effect = if touched
		then TornadoRules.effect(body.X, body.Y, body.Z, fx, floorY, fz)
		else nil
	if effect == nil or effect.kind == "none" then
		if thrownAt[root] then
			thrownAt[root] = nil
			WindService.drag(root, nil)
		end
		return
	end
	local character = root.Parent :: Model
	local before = thrownAt[root]
	thrownAt[root] = before or 0
	if now < (before or 0) + Ms.seconds(Timings.tornadoThrowMs) then
		return -- still flying
	end
	MotionGuard.grant(character, Ms.seconds(GRACE_MS))
	if effect.kind == "throw" then
		thrownAt[root] = now
		WindService.drag(root, nil)
		WindService.toss(root, Vector3.new(effect.vx, effect.vy, effect.vz))
	else
		-- their own steps still count: one can walk out of its reach, slowly
		local own = humanoid.MoveDirection * humanoid.WalkSpeed * 0.85
		WindService.drag(root, Vector2.new(own.X + effect.vx, own.Z + effect.vz))
	end
end

-- Once per pass: the cover under it.
function TornadoService.sweep(now: number)
	local current = path
	if current == nil or now - brokeAt < Ms.seconds(Timings.tornadoSweepMs) then
		return
	end
	brokeAt = now
	local x, z = TornadoRules.at(current, workspace:GetServerTimeNow())
	PropService.impact(Vector3.new(x, floorY + 3, z), TornadoRules.CORE + 6, 40, 0, 0, now)
end

function TornadoService.forget(root: BasePart)
	thrownAt[root] = nil
end

return TornadoService
