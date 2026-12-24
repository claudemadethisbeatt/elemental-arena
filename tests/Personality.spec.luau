--!strict
--[[
	Four people, not four colours: each class stands, settles and carries its own weight in its own way, smoothly, and
	drops all of it the moment there is something to do.
]]
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local FOUR = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }

local engine = Engine.new()
local Families = engine.client("Animation/ClipFamilies")
local Library = engine.client("Animation/ClipLibrary")
local Secondary = engine.client("Animation/Secondary")

local function pose(class: string, t: number, calm: number): any
	return Library.computeCombatIdlePose(t, 0, Families.getStancePatch(class), class, calm)
end

local function turn(a: any, b: any): number
	local function between(p: any, q: any): number
		return math.deg(math.acos(math.clamp(p:Dot(q), -1, 1)))
	end
	return math.max(between(a.LookVector, b.LookVector), between(a.UpVector, b.UpVector))
end

local function apart(a: any, b: any): number
	local sum, count = 0, 0
	for joint in a do
		sum += turn(a[joint], b[joint])
		count += 1
	end
	return sum / count
end

suite["settled, no two classes stand alike, and none stands as it does in a fight"] = function()
	for i, class in FOUR do
		TestKit.truthy(apart(pose(class, 5, 1), pose(class, 5, 0)) > 4, class .. " settles")
		for j = i + 1, #FOUR do
			local gap = apart(pose(class, 5, 1), pose(FOUR[j], 5, 1))
			TestKit.truthy(gap > 10, string.format("%s and %s: %.0f degrees", class, FOUR[j], gap))
		end
	end
end

suite["every idle is smooth, in peace and in a fight, and each has its own amount of life"] = function()
	local moved: { [string]: number } = {}
	local still: { [string]: number } = {} -- the share of the time in which nothing visibly moves
	for _, class in FOUR do
		for _, calm in { 0, 1 } do
			local last = pose(class, 0, calm)
			local worst, sum, quiet = 0, 0, 0
			for step = 1, 30 * 24 do
				local now = pose(class, step / 30, calm)
				for joint, at in now do
					TestKit.truthy(at.Position.Magnitude < 2, class .. " " .. joint)
					worst = math.max(worst, turn(last[joint], at) * 30)
				end
				local step_ = apart(last, now)
				sum += step_
				quiet += if step_ < 0.03 then 1 else 0
				last = now
			end
			TestKit.truthy(worst < 260, string.format("%s: %.0f degrees a second", class, worst))
			if calm == 1 then
				moved[class] = sum
				still[class] = quiet / (30 * 24)
			end
		end
	end
	for _, class in { "InfernoBrawler", "VoltHerald", "DawnTemplar" } do
		TestKit.truthy(
			still.RimeWarden > 0.45 and still[class] < still.RimeWarden,
			string.format(
				"Rime is still %.2f of the time, %s %.2f",
				still.RimeWarden,
				class,
				still[class]
			)
		)
	end
	TestKit.truthy(moved.InfernoBrawler > 2 * moved.DawnTemplar, "Inferno cannot stand still")
	TestKit.truthy(moved.VoltHerald > 1.5 * moved.RimeWarden, "nor, quite, can Volt")
end

suite["the body's weight: quiet at rest, bounded, the same at any frame rate, and it always comes back"] = function()
	for _, class in FOUR do
		TestKit.equal(Secondary.offsets(Secondary.new()), nil, "quiet")
		local peaks: { number } = {}
		for _, rate in { 20, 60, 240 } do
			local state = Secondary.new()
			local peak = 0
			for i = 1, rate * 4 do
				local t = i / rate
				-- a dash forward, a stop, and a turn on the spot
				local z = if t > 0.5 and t < 0.8 then -80 else 0
				local heading = if t > 1.5 then 3 else 0
				Secondary.step(state, class, 0, z, heading, 1 / rate)
				peak = math.max(peak, math.abs(state.pitch.at))
				for _, axis in { state.pitch, state.roll, state.yaw } do
					TestKit.truthy(math.abs(axis.at) <= Secondary.MOST, class .. " stays bounded")
				end
			end
			TestKit.equal(Secondary.offsets(state), nil, class .. " comes to rest at " .. rate)
			table.insert(peaks, peak)
		end
		TestKit.truthy(peaks[2] > 1, class .. " feels a dash: " .. peaks[2])
		TestKit.truthy(
			math.abs(peaks[2] - peaks[3]) < 2.5,
			string.format("%s: %.1f at 60, %.1f at 240", class, peaks[2], peaks[3])
		)
	end
	-- a kick swings back past the middle for Inferno, and never for Rime
	local function lowest(class: string): number
		local state = Secondary.new()
		Secondary.kick(state, 120, 0, 0)
		local least = 0
		for _ = 1, 240 do
			Secondary.step(state, class, 0, 0, 0, 1 / 120)
			least = math.min(least, state.pitch.at)
		end
		return least
	end
	TestKit.truthy(lowest("InfernoBrawler") < -0.3, "Inferno overshoots")
	TestKit.truthy(lowest("RimeWarden") > -0.1, "Rime does not")
end

suite["left in peace a fighter settles, with its signs; a step, a blow or R and it is gone at once"] = function()
	local g = Play.boot()
	Play.start(g)
	local game_, player = g.engine, g.player
	local animator = game_.client("Animation/ProceduralAnimator")
	local fx = game_.client("Vfx/IdleFx")
	Play.go(game_, player, Vector3.new(150, 3, 150))
	for _, class in FOUR do
		player:SetAttribute("ClassId", class)
		game_.advance(8)
		TestKit.truthy(animator.getCalm() > 0.99, class .. " settled")
		local signs, lights = fx.count()
		TestKit.equal(signs, 1, class .. " shows it")
		TestKit.equal(lights, if class == "DawnTemplar" then 1 else 0, class .. ": a light")
		player.root.AssemblyLinearVelocity = Vector3.new(0, 0, -20)
		game_.advance(0.15)
		TestKit.equal(animator.getCalm(), 0, class .. " walks off")
		TestKit.equal(fx.count(), 0, "and nothing stays behind")
		player.root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
		game_.advance(4)
		TestKit.truthy(animator.getCalm() > 0.99, class .. " settled again")
		Play.tap(game_, "", "MouseButton1")
		TestKit.equal(animator.getCalm(), 0, class .. " strikes from where it stands")
		TestKit.equal(
			player.Character:GetAttribute("CombatState"),
			"Attacking",
			"with no wait for the pose"
		)
		game_.advance(1)
	end
end

return suite
