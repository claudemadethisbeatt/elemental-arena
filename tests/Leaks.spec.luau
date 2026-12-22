--!strict
-- A long evening in a few seconds: people come and go, fight, duel, dive, call storms. Afterwards nothing may be left over:
-- no connection, no part, no table entry held for somebody who is gone.
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3

-- Rings fill up to their number over an evening; past it they may not go.
local CAPS: { [string]: number } = {
	["Part Chunk"] = 48, -- World/DebrisPool on High
	["Part DamageNumber"] = 24, -- Vfx/DamageNumbers, and the look each one carries
	["BillboardGui BillboardGui"] = 24,
	["TextLabel TextLabel"] = 24,
	["UIGradient UIGradient"] = 24,
	["UIScale UIScale"] = 24,
	["UIStroke UIStroke"] = 24,
	["Part Fx"] = 220, -- Vfx/FxParts
	["Part GroundMark"] = 64, -- World/Synergy
	["Part Crack"] = 112, -- Vfx/GroundFx
	["Part Scorch"] = 8,
	["Part RingArc"] = 180, -- World/FxPool, ten rings
	["Part Fracture"] = 60, -- World/InteractFx: twelve lines on each cracked prop, until it heals
}

local function census(engine: any): { [string]: number }
	local out = {}
	for _, item in engine.workspace:GetDescendants() do
		local key = item.ClassName .. " " .. item.Name
		out[key] = (out[key] or 0) + 1
	end
	return out
end

local function grown(
	before: { [string]: number },
	after: { [string]: number },
	spare: number
): string
	local list = {}
	for key, count in after do
		local most = CAPS[key] or (before[key] or 0) + spare
		if count > most then
			table.insert(list, string.format("%s: %d, then %d", key, before[key] or 0, count))
		end
	end
	table.sort(list)
	return table.concat(list, "\n      ")
end

suite["an evening of guests, blows, duels and storms leaves nothing behind"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine, me = g.engine, g.player
	local combat = engine.server("Combat")
	local round = 0
	local function evening()
		round += 1
		local guests = {}
		for i = 1, 3 do
			guests[i] = engine.join("Guest" .. round .. i, Vector3.new(i * 4, 3, 8))
		end
		engine.advance(8)
		for i, guest in guests do
			engine.request(guest, "ActionRequest", { action = "LightAttack", seq = i })
			engine.request(
				guest,
				"ActionRequest",
				{ action = "Dash", seq = i + 10, dx = 1, dz = 0 }
			)
			engine.request(guest, "ActionRequest", { action = "Ability", seq = i + 20, slot = 1 })
			engine.request(guest, "HubRequest", { action = "Emote", id = "bow" })
		end
		engine.advance(1)
		for _, key in { "One", "Two", "Three", "Q" } do
			Play.tap(engine, key)
			engine.advance(1.2)
		end
		-- two of them duel, and one gives up
		guests[1].place(Vector3.new(-14, 3, 30))
		guests[2].place(Vector3.new(-14, 3, 30))
		engine.advance(6)
		combat.areaHit(guests[1], guests[2].UserId, guests[1].root.Position, 500, 0)
		engine.advance(4)
		engine.request(guests[2], "DuelRequest", { action = "Leave" })
		engine.server("World/TornadoService").call(Vector3.new(40, 0, 40), false)
		engine.workspace:SetAttribute("Weather", "Drizzle")
		engine.advance(3)
		combat.areaHit(guests[3], me.UserId, me.root.Position, 500, 0)
		engine.advance(3)
		engine.server("World/TornadoService").stop()
		for _, guest in guests do
			engine.leave(guest)
		end
		engine.advance(12)
		for _ = 1, 40 do -- whoever dived again comes down
			local at = me.root.Position
			me.place(Vector3.new(0, math.max(3, at.Y - 10), 8), Vector3.new(0, -60, 0))
			engine.advance(0.05)
		end
		me.place(Vector3.new(0, 3, 8))
		engine.advance(18)
	end
	evening()
	evening()
	-- every kind of burst has been used once: which ones an evening draws is chance
	local bursts = engine.client("World/FxPool")
	for _, kind in bursts.KINDS do
		for _ = 1, 4 do
			bursts.burst(kind, me.root.Position, 1)
		end
	end
	local connections, things = Engine.connectionSources(), census(engine)
	evening()
	evening()
	evening()
	TestKit.equal(grown(connections, Engine.connectionSources(), 1), "", "connections")
	TestKit.equal(grown(things, census(engine), 2), "", "instances")
end

return suite
