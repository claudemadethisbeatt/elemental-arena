--!strict
-- What a hit leaves behind (Server/Elemental): a mark that hurts over time, on a stand-in for the world Combat gives it.
local Engine = require("./support/Engine")
local Statuses = require("../src/shared/Config/Statuses")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local STRUCK = { applied = 9, survives = true, blocked = false }

-- One victim with 100 health; `scale` is how much longer the striker's marks last.
local function victim(scale: number)
	local Elemental = Engine.new().server("Elemental")
	local state = Elemental.new()
	local self = { health = 100, ticks = {} :: { number } }
	local world: any = {
		targets = function()
			return {}
		end,
		burnScale = function()
			return scale
		end,
		strike = function(_, _, damage: number, _, at: number)
			self.health = math.max(0, self.health - damage)
			table.insert(self.ticks, at)
			return { applied = damage, survives = self.health > 0, blocked = false }
		end,
	}
	function self.hit(status: string?, at: number, struck: any?)
		Elemental.settle(state, 1, world, at)
		Elemental.landed(state, 2, { status = status }, struck or STRUCK, world, at)
	end
	-- Let time pass as Combat does: from one moment something is due to the next.
	function self.wait(until_: number)
		while true do
			local due = Elemental.nextEventAt(state)
			if due == nil or due > until_ then
				return
			end
			Elemental.advance(state, 1, world, due)
		end
	end
	return self
end

suite["every mark ticks for as long as it lasts, takes what its data says, and stops"] = function()
	for kind, def in Statuses do
		local it = victim(1)
		it.hit(kind, 10)
		it.wait(10 + def.seconds + 5)
		local count = math.floor(def.seconds / def.tickSeconds + 1e-6)
		TestKit.equal(#it.ticks, count, kind .. " ticks")
		TestKit.equal(it.health, 100 - count * def.tickDamage, kind .. " health")
		TestKit.truthy(math.abs(it.ticks[1] - 10 - def.tickSeconds) < 1e-6, kind .. " first tick")
	end
end

suite["a second hit makes a burn last from then on; it neither stacks nor skips a beat"] = function()
	local it = victim(1)
	it.hit("Burning", 0)
	it.wait(1.2)
	TestKit.equal(#it.ticks, 2)
	it.hit("Burning", 1.2)
	it.wait(20)
	TestKit.equal(#it.ticks, 8, "every half second until 4.2")
	for i, at in it.ticks do
		TestKit.truthy(math.abs(at - i * 0.5) < 1e-6, "tick " .. i .. " at " .. at)
	end
end

suite["a burn that is over does not time the next one"] = function()
	local it = victim(1)
	it.hit("Burning", 0)
	it.wait(10)
	it.hit("Burning", 10.3)
	it.wait(10.9)
	TestKit.truthy(math.abs(it.ticks[#it.ticks] - 10.8) < 1e-6, "half a second after the hit")
end

suite["an Awakened hit burns half as long again; a hit without a mark, or a lethal one, leaves nothing"] = function()
	local it = victim(1.5)
	it.hit("Burning", 0)
	it.wait(20)
	TestKit.equal(#it.ticks, 9, "4.5 seconds")
	it = victim(1)
	it.hit(nil, 0)
	it.hit("Burning", 0, { applied = 9, survives = false, blocked = false })
	it.wait(20)
	TestKit.equal(#it.ticks, 0)
end

suite["two marks at once run side by side, and a tick that kills is the last"] = function()
	local it = victim(1)
	it.hit("Burning", 0)
	it.hit("Chilled", 0)
	it.wait(20)
	TestKit.equal(#it.ticks, 6 + 3)
	it = victim(1)
	it.health = 2
	it.hit("Burning", 0)
	it.wait(20)
	TestKit.equal(#it.ticks, 2, "nobody burns on after death")
end

return suite
