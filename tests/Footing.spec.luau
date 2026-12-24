--!strict
--[[
	Nobody arrives in a wall, over a hole or nose to a pillar, and nobody of the shrine's people walks where there is
	nothing to walk on: the rule itself (Shared/World/Footing), and the server and the client asking it.
	tests/WorldBuild.spec asks it about the built valley.
]]
local Engine = require("./support/Engine")
local Footing = require("../src/shared/World/Footing")
local SmallWorld = require("./support/SmallWorld")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local CFrame = Engine.roblox.CFrame
local Vector3 = Engine.roblox.Vector3

type Wall = { x: number, z: number, r: number }

-- Level ground at `height(x, z)` with round walls on it.
local function land(height: (number, number) -> number?, walls: { Wall }): Footing.Probe
	local function hits(x: number, z: number, room: number): boolean
		for _, wall in walls do
			if (wall.x - x) ^ 2 + (wall.z - z) ^ 2 < (wall.r + room) ^ 2 then
				return true
			end
		end
		return false
	end
	return {
		ground = function(x, y, z)
			local at = height(x, z)
			return if at and math.abs(at - y) < 6 then at else nil
		end,
		free = function(x, _, z)
			return not hits(x, z, 1)
		end,
		open = function(x, _, z, dx, dz, far)
			for d = 0, far, 0.25 do
				if hits(x + dx * d, z + dz * d, 0) then
					return d
				end
			end
			return far
		end,
	}
end

local function level(): number?
	return 5
end

local ROUND = {
	{ x = 0, y = 5, z = 0 },
	{ x = 40, y = 5, z = 0 },
	{ x = 40, y = 5, z = 40 },
	{ x = 0, y = 5, z = 40 },
}

suite["an open place is taken as it is; a body meant for a wall stands beside it, as near as there is room"] = function()
	local at = { x = 10, y = 5, z = 20 }
	local free = Footing.arrival(at, 0, -3, land(level, {}))
	assert(free, "there is room everywhere")
	TestKit.truthy(free.x == 10 and free.z == 20 and free.y == 5, "exactly there")
	TestKit.truthy(free.dx == 0 and free.dz == -1, "looking the way it was meant to")
	local probe = land(level, { { x = 10, z = 20, r = 2 } })
	local beside = Footing.arrival(at, 0, -1, probe)
	assert(beside, "there is room beside it")
	local far = math.sqrt((beside.x - 10) ^ 2 + (beside.z - 20) ^ 2)
	TestKit.truthy(far >= 3 and far <= 5, "clear of it, and no further than it has to be: " .. far)
	TestKit.truthy(
		probe.open(beside.x, 5, beside.z, beside.dx, beside.dz, 12) >= Footing.OPEN,
		"looking into the open"
	)
end

suite["it turns only as far as it must, and to the widest view where nothing is open"] = function()
	local at = { x = 0, y = 5, z = 0 }
	local turned = Footing.arrival(at, 0, -1, land(level, { { x = 0, z = -5, r = 1 } }))
	assert(turned, "there is room")
	TestKit.truthy(-turned.dz > 0.8, "a little aside: " .. turned.dz)
	local ring: { Wall } = {}
	for i = 0, 35 do -- a round room, whose far wall is behind
		local angle = i / 36 * math.pi * 2
		table.insert(ring, { x = math.sin(angle) * 8, z = 3 + math.cos(angle) * 8, r = 0.9 })
	end
	local inside = Footing.arrival(at, 0, -1, land(level, ring))
	assert(inside, "there is room")
	TestKit.truthy(inside.dz > 0.9, "the long way of a small room")
end

suite["no ground, water, a ledge far below or no room at all: no arrival, rather than a bad one"] = function()
	local at = { x = 0, y = 5, z = 0 }
	local hole = land(function()
		return nil
	end, {})
	local below = land(function()
		return 0.5
	end, {})
	TestKit.equal(Footing.arrival(at, 0, -1, hole), nil)
	TestKit.equal(Footing.arrival(at, 0, -1, below), nil, "that far down is another place")
	TestKit.equal(#Footing.walks(ROUND, hole), 0, "nowhere to walk: nobody walks")
	TestKit.equal(Footing.arrival(at, 0, -1, land(level, { { x = 0, z = 0, r = 30 } })), nil)
	local edge = Footing.arrival(
		at,
		0,
		-1,
		land(function(x)
			return if x > 1.5 then 5 else nil
		end, {})
	)
	TestKit.truthy(edge and edge.x > 1.5, "a hole here and ground beside it")
	TestKit.truthy(Footing.arrival(at, 0, 0, land(level, {})), "no way to look given")
end

suite["a round is cut where a post, a hole or a ledge is, joined over its own start, and scraps are left out"] = function()
	local whole = Footing.walks(ROUND, land(level, {}))
	TestKit.equal(#whole, 1)
	TestKit.equal(#whole[1], 160, "a spot for every stud")
	local cut = Footing.walks(ROUND, land(level, { { x = 20, z = 0, r = 0.5 } }))
	TestKit.equal(#cut, 1, "one post: one walk, over the round's own start")
	TestKit.truthy(#cut[1] > 150, "all the rest of it")
	local probe = land(function(x, z)
		if z > 35 then
			return if x < 20 then nil else 5 -- a hole
		end
		return if x > 35 and z > 20 then 7 else 5 -- a ledge
	end, { { x = 8, z = 0, r = 0.5 }, { x = 20, z = 0, r = 0.5 } })
	for _, walk in Footing.walks(ROUND, probe) do
		TestKit.truthy(#walk >= 14, "worth walking")
		for i, spot in walk do
			TestKit.equal(probe.ground(spot.x, spot.y, spot.z), spot.y, "on the ground")
			TestKit.truthy(probe.free(spot.x, spot.y, spot.z), "clear of everything")
			local last = walk[i - 1]
			if last then
				local gap = math.sqrt((last.x - spot.x) ^ 2 + (last.z - spot.z) ^ 2)
				TestKit.truthy(gap <= 1.5 and math.abs(last.y - spot.y) <= 0.55, "a step at a time")
			end
		end
	end
end

local function put(parent: any, at: any, size: any): any
	local part = Engine.roblox.Instance.new("Part")
	part.Anchored, part.CanCollide = true, true
	part.Size = size
	part.CFrame = CFrame.new(at)
	part.Position = at
	part.Parent = parent
	return part
end

suite["travelling to a shrine somebody built against: beside the pillar, feet on the floor, looking out"] = function()
	local engine = SmallWorld.engine()
	local player = engine.join("A", SmallWorld.FAR)
	local world = SmallWorld.startServer(engine)
	engine.advance(1)
	engine.server("ProfileService").debugDiscoverAll(player)
	local pillar = Vector3.new(-60, 5, -47) -- where a traveller to the Moon stone is put down
	put(world, pillar, Vector3.new(3, 10, 3))
	engine.request(player, "FastTravelRequest", { shrine = "Moon" })
	engine.advance(1.2)
	local gap = (player.root.Position - pillar) * Vector3.new(1, 0, 1)
	local clear = math.max(math.abs(gap.X), math.abs(gap.Z))
	TestKit.truthy(clear >= 2.5, "not in it: " .. clear)
	TestKit.truthy(gap.Magnitude < 8, "beside it")
	local feet = player.humanoid.HipHeight + player.root.Size.Y / 2
	TestKit.truthy(math.abs(player.root.Position.Y - feet) < 0.01, "neither sunk nor dropped")
	-- somebody already stands there
	engine.advance(8)
	local other = engine.join("B", SmallWorld.FAR)
	engine.advance(1)
	engine.server("ProfileService").debugDiscoverAll(other)
	engine.request(other, "FastTravelRequest", { shrine = "Moon" })
	engine.advance(1.2)
	local apart = (other.root.Position - player.root.Position).Magnitude
	TestKit.truthy(apart > 1.9 and apart < 14, "beside them, not in them: " .. apart)
end

suite["the spawn's top is the floor it lies on"] = function()
	local function ground(): number
		return 2.25
	end
	local engine = SmallWorld.engine({ ground = ground })
	SmallWorld.startServer(engine)
	local spawn = engine.workspace:FindFirstChild("ValleySpawn", true)
	TestKit.equal(spawn.CFrame.Position.Y + spawn.Size.Y / 2, 2.25)
end

suite["the shrine's people keep to clear ground, stop at its end and turn back, and never through a post"] = function()
	local engine = SmallWorld.engine()
	engine.join("A", SmallWorld.FAR)
	local world = SmallWorld.startServer(engine)
	local tag = engine.shared("World/WorldConfig").TAGS.path
	for i, spot in ROUND do
		local mark = put(world, Vector3.new(spot.x, 0, spot.z), Vector3.one)
		mark.CanCollide = false
		mark:SetAttribute("Index", i)
		mark:AddTag(tag)
	end
	local posts = {}
	for _, at in { Vector3.new(18, 3, 0), Vector3.new(40, 3, 22), Vector3.new(4, 3, 40) } do
		table.insert(posts, put(world, at, Vector3.new(2, 6, 2)))
	end
	engine.workspace.CurrentCamera.CFrame = CFrame.new(20, 10, 20)
	local crowd = engine.client("World/CrowdFx")
	crowd.start(world)
	local stood, moved = 0, 0
	local before: { any } = {}
	for _ = 1, 60 * 30 do -- a minute; they are moved in every second frame
		engine.advance(1 / 30)
		crowd.step(1 / 60)
		crowd.step(1 / 60)
		local now = crowd.strollers()
		for i, at in now do
			for _, post in posts do
				local gap = at - post.Position
				TestKit.truthy(
					math.max(math.abs(gap.X), math.abs(gap.Z)) >= 1.9,
					"through a post at " .. tostring(at)
				)
			end
			TestKit.equal(at.Y, 0, "on the ground")
			local last = before[i]
			if last then
				local step = (at - last).Magnitude
				TestKit.truthy(step < 0.2, "never a jump: " .. step)
				if step < 1e-4 then
					stood += 1
				else
					moved += 1
				end
			end
		end
		before = now
	end
	TestKit.truthy(moved > stood and stood > 600, "they walk, and now and then stand: " .. stood)
	crowd.clearAll()
	TestKit.equal(#crowd.strollers(), 0)
end

return suite
