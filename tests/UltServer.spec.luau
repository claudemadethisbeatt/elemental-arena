--!strict
local Contract = require("../src/shared/Net/Contract")
local DomainRegistry = require("../src/shared/DomainRegistry")
local PlayerLevel = require("../src/shared/PlayerLevel")
local ShockWave = require("../src/shared/ShockWave")
local TestKit = require("./TestKit")
local UltRules = require("../src/shared/UltRules")
local UltState = require("../src/shared/UltState")

local suite: TestKit.Suite = {}

local function holder(attrs: { [string]: any })
	return {
		GetAttribute = function(_self: any, name: string): any
			return attrs[name]
		end,
	}
end

-- UltState: the server's validation -----------------------------------------------------------

suite["a full meter and no cooldown may cast; dead, cooling down and low charge may not"] = function()
	local state = UltState.new()
	TestKit.truthy((UltState.check(state, true, 10)))
	local ok, reason = UltState.check(state, false, 10)
	TestKit.falsy(ok)
	TestKit.equal(reason, "dead")

	state.meter = 74
	ok, reason = UltState.check(state, true, 10)
	TestKit.falsy(ok)
	TestKit.equal(reason, "charge")
	state.meter = UltRules.READY_METER
	TestKit.truthy((UltState.check(state, true, 10)), "75 is ready")

	state.readyAt = 50
	ok, reason = UltState.check(state, true, 49.9)
	TestKit.falsy(ok)
	TestKit.equal(reason, "cooldown")
	TestKit.truthy((UltState.check(state, true, 50)))
end

suite["the class decides the weight on the server; a client can't ask for Light or Heavy"] = function()
	TestKit.equal(UltState.weightFor("TidalDuelist"), "Light")
	TestKit.equal(UltState.weightFor("StoneWarden"), "Heavy")
	TestKit.equal(UltState.weightFor("EclipseSovereign"), "Heavy")
	TestKit.equal(UltState.weightFor("InfernoBrawler"), "Heavy")
	for _, bad in { nil, "Hacker", 5, false } do
		TestKit.equal(UltState.weightFor(bad), "Heavy", "unknown class defaults to Inferno Brawler")
	end
end

suite["commit spends the charge and starts the level-scaled cooldown from the PlayerLevel attribute"] = function()
	for _, case in
		{
			{ holder({ PlayerLevel = 1 }), "Heavy", 110 },
			{ holder({ Level = 100 }), "Heavy", 137.5 },
			{ holder({ PlayerLevel = 250 }), "Heavy", 176 },
			{ holder({ Level = 250 }), "Light", 26.4 },
			{ holder({}), "Light", 24 },
		}
	do
		local state = UltState.new()
		local level = PlayerLevel.get(case[1])
		UltState.commit(state, case[2] :: any, level, 1000)
		TestKit.equal(state.meter, 0)
		TestKit.truthy(
			math.abs(state.readyAt - 1000 - case[3]) < 1e-6,
			tostring(case[3]) .. " got " .. tostring(state.readyAt - 1000)
		)
		TestKit.falsy((UltState.check(state, true, 1001)), "locked right after a cast")
	end
end

suite["charge grows slower at high level and reset refills it"] = function()
	local low, high = UltState.new(0), UltState.new(0)
	UltState.grant(low, 10, "Heavy", 1)
	UltState.grant(high, 10, "Heavy", 250)
	TestKit.equal(low.meter, 10)
	TestKit.equal(high.meter, 2.5)
	UltState.grant(low, -5, "Heavy", 1)
	UltState.grant(low, 0 / 0, "Heavy", 1)
	TestKit.equal(low.meter, 10, "bad points are ignored")
	UltState.grant(low, 1000, "Heavy", 1)
	TestKit.equal(low.meter, 100, "capped")
	low.readyAt = 99
	UltState.reset(low)
	TestKit.equal(low.readyAt, 0)
	TestKit.equal(low.meter, 100)
end

-- Contract: the new remotes' payload checks -----------------------------------------------------

suite["StudioDebugRequest validates every field and needs at least one"] = function()
	local validate =
		assert(Contract.remotes.StudioDebugRequest.validate, "StudioDebugRequest has no validator")
	TestKit.truthy(validate({ level = 250 }))
	TestKit.truthy(validate({ level = 250, fireUlt = true }))
	TestKit.truthy(validate({ classId = "StoneWarden" }))
	TestKit.truthy(validate({ serverTier = "Sky" }))
	for _, bad in
		{
			{},
			{ level = 0 },
			{ level = 251 },
			{ level = 2.5 },
			{ level = "250" },
			{ classId = "" },
			{ classId = string.rep("x", 33) },
			{ classId = 5 },
			{ fireUlt = "yes" },
			{ resetUlt = true }, -- the Awakening meter is Combat's, never a debug request's
			{ cheat = true },
			{ level = 5, extra = 1 },
			"level",
		}
	do
		TestKit.falsy(validate(bad), "should reject")
	end
end

suite["the sky-drop requests carry nothing, and the old parallel combat remotes are gone"] = function()
	for _, name in { "SkyDropRequest", "DropBlastRequest" } do
		local remote = Contract.remotes[name]
		TestKit.equal(remote.direction, "ClientToServer", name)
		local validate = assert(remote.validate, name .. " has no validator")
		TestKit.truthy(validate(nil), name .. " accepts no payload")
		TestKit.truthy(validate({}), name .. " accepts an empty table")
		TestKit.falsy(validate({ x = 1 }), name .. " rejects a key")
		TestKit.falsy(validate({ damage = 99 }), name .. " rejects a client-chosen number")
		TestKit.falsy(validate(5), name .. " rejects a number")
	end
	for _, gone in
		{ "RequestUltCast", "SpawnDummy", "HitConfirm", "ShockHit", "RequestSkyDrop", "DropBlast" }
	do
		TestKit.equal(Contract.remotes[gone], nil, gone .. " belongs to the quarantined runtime")
	end
	TestKit.equal(Contract.remotes.StudioDebugRequest.direction, "ClientToServer")
end

-- DomainRegistry: cleanup ------------------------------------------------------------------------

suite["a domain ends on its timer, on caster death or leave, and is replaced by a new cast"] = function()
	local reg = DomainRegistry.new()
	local origin = { x = 0, y = 0, z = 0 }
	local a = DomainRegistry.add(reg, 1, origin, 300, "Domain", 100)
	DomainRegistry.add(reg, 2, origin, 220, "Sky", 50)
	TestKit.equal(DomainRegistry.count(reg), 2)

	-- timer: only the Sky domain is over at t=60
	local ended = DomainRegistry.expire(reg, 60)
	TestKit.equal(#ended, 1)
	TestKit.equal(ended[1].casterId, 2)
	TestKit.equal(DomainRegistry.count(reg), 1)
	TestKit.equal(#DomainRegistry.expire(reg, 60), 0, "expiring twice returns nothing new")

	-- caster dies or leaves
	local removed = DomainRegistry.removeCaster(reg, 1)
	TestKit.equal(removed, a)
	TestKit.equal(DomainRegistry.count(reg), 0)
	TestKit.equal(DomainRegistry.removeCaster(reg, 1), nil, "removing twice is harmless")
	TestKit.equal(DomainRegistry.get(reg, 1), nil)

	-- a second cast replaces the first and reports it
	DomainRegistry.add(reg, 3, origin, 100, "Sky", 10)
	local _, replaced = DomainRegistry.add(reg, 3, origin, 300, "Domain", 99)
	TestKit.truthy(replaced ~= nil and replaced.tier == "Sky")
	TestKit.equal(DomainRegistry.count(reg), 1)
	TestKit.equal((DomainRegistry.get(reg, 3) :: any).tier, "Domain")
end

suite["domain radius is a sphere around the origin"] = function()
	local reg = DomainRegistry.new()
	local entry = DomainRegistry.add(reg, 1, { x = 10, y = 0, z = 10 }, 300, "Domain", 100)
	TestKit.truthy(DomainRegistry.contains(entry, { x = 10, y = 0, z = 309 }))
	TestKit.falsy(DomainRegistry.contains(entry, { x = 10, y = 0, z = 311 }))
	TestKit.truthy(DomainRegistry.contains(entry, { x = 10, y = 0, z = 10 }))
end

-- ShockWave: server shockwave resolution ---------------------------------------------------------

local function candidate(id: number, x: number, level: number, y: number?, z: number?)
	return { id = id, x = x, y = y or 0, z = z or 0, level = level }
end

suite["the shockwave hits only living players in range, never the caster, and picks reactions by level"] = function()
	local radius = UltRules.shockRadius("Heavy", 250)
	TestKit.equal(radius, 140)
	local hits = ShockWave.resolve({ x = 0, y = 0, z = 0 }, 1, 250, "Heavy", {
		candidate(1, 5, 1), -- the caster: excluded
		candidate(2, 30, 1), -- level 1: slides
		candidate(3, 60, 180), -- mid: brace
		candidate(4, 90, 250), -- top: resists or walks through
		candidate(5, radius + 5, 1), -- out of range
		candidate(6, -40, 1, 0, 0),
	})
	local byId: { [number]: ShockWave.Hit } = {}
	for _, hit in hits do
		byId[hit.id] = hit
	end
	TestKit.equal(#hits, 4)
	TestKit.equal(byId[1], nil, "caster is never hit")
	TestKit.equal(byId[5], nil, "out of range")
	TestKit.equal(byId[2].reaction.kind, "Slide")
	TestKit.equal(byId[3].reaction.kind, "Brace")
	TestKit.truthy(byId[4].reaction.kind == "Resist" or byId[4].reaction.kind == "WalkThrough")
	TestKit.equal(byId[2].dirX, 1, "pushed away from the caster along +X")
	TestKit.equal(byId[6].dirX, -1, "and -X on the other side")
end

suite["push velocity is away from the caster, weaker at the edge, and always clamped"] = function()
	local near =
		ShockWave.resolve({ x = 0, y = 0, z = 0 }, 1, 250, "Heavy", { candidate(2, 10, 1) })[1]
	local far =
		ShockWave.resolve({ x = 0, y = 0, z = 0 }, 1, 250, "Heavy", { candidate(2, 130, 1) })[1]
	local nx, ny, nz = ShockWave.velocity(near)
	local fx = ShockWave.velocity(far)
	TestKit.truthy(nx > fx and fx > 0, "weaker toward the edge")
	TestKit.truthy(ny > 0 and ny <= ShockWave.MAX_UPWARD_SPEED, "a little lift, never a launch")
	TestKit.equal(nz, 0)
	TestKit.truthy(nx <= ShockWave.MAX_HORIZONTAL_SPEED + 1e-9, "horizontal speed limit")

	local resist =
		ShockWave.resolve({ x = 0, y = 0, z = 0 }, 1, 250, "Heavy", { candidate(2, 20, 250) })[1]
	local rx, ry, rz = ShockWave.velocity(resist)
	TestKit.truthy(rx == 0 and ry == 0 and rz == 0, "high levels are not pushed")

	local x, y, z = ShockWave.clampVelocity(1e9, 1e9, 1e9)
	TestKit.truthy(math.sqrt(x * x + z * z) <= ShockWave.MAX_HORIZONTAL_SPEED + 1e-9)
	TestKit.equal(y, ShockWave.MAX_UPWARD_SPEED)
	x, y, z = ShockWave.clampVelocity(0 / 0, -50, math.huge)
	TestKit.equal(x, 0)
	TestKit.equal(y, 0, "never driven downward through the floor")
	TestKit.equal(z, 0)
end

suite["standing on the caster still gives a finite push direction"] = function()
	local hit =
		ShockWave.resolve({ x = 3, y = 0, z = 3 }, 1, 1, "Heavy", { candidate(2, 3, 1, 0, 3) })[1]
	TestKit.truthy(hit ~= nil)
	TestKit.equal(hit.dirX * hit.dirX + hit.dirZ * hit.dirZ, 1)
end

suite["light ults shove a smaller circle than heavy ults"] = function()
	TestKit.truthy(UltRules.shockRadius("Light", 250) < UltRules.shockRadius("Heavy", 250))
	TestKit.truthy(UltRules.shockRadius("Heavy", 1) < UltRules.shockRadius("Heavy", 250))
	TestKit.truthy(UltRules.shockRadius("Heavy", 250) <= 140)
end

return suite
