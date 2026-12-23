--!strict
--[[
	When a fighter is "in combat", pure. Fast travel and photo mode are refused then: neither may ever be a way out of a
	fight. The server decides from this for travel; the client uses the same rule to grey its buttons.

	`untilTime` is the character attribute InCombatUntil (server time), which the combat runtime moves forward by
	Timings.outOfCombatMs at every blow given or taken. An Awakening, a domain, a dive and any combat state but Idle
	lock as well, however long ago the last blow was.
]]

export type Facts = {
	now: number, -- server time
	untilTime: number?,
	awakeningUntil: number?,
	domain: boolean?,
	combatState: string?,
	dropState: string?,
	alive: boolean,
	duel: boolean?,
}

local CombatLock = {}

CombatLock.ATTRIBUTE = "InCombatUntil"

-- Why this fighter may not leave now, in words for the player, or nil when it may.
function CombatLock.reason(facts: Facts): string?
	if not facts.alive then
		return "You are down"
	end
	if facts.duel then
		return "Not during a duel"
	end
	if facts.dropState == "Diving" then
		return "Still falling"
	end
	if facts.domain or (facts.awakeningUntil ~= nil and facts.awakeningUntil > facts.now) then
		return "Not while Awakened"
	end
	if facts.untilTime ~= nil and facts.untilTime > facts.now then
		return string.format("In combat: %.0f s", math.ceil(facts.untilTime - facts.now))
	end
	if facts.combatState ~= nil and facts.combatState ~= "Idle" then
		return "Finish your move first"
	end
	return nil
end

-- Milliseconds of combat lock left, for a countdown.
function CombatLock.leftMs(facts: Facts): number
	local untilTime = facts.untilTime
	return if untilTime then math.max(0, (untilTime - facts.now) * 1000) else 0
end

-- Has nobody given or taken a blow here lately? For what is only for show: a fighter left in peace.
function CombatLock.isPeaceful(character: Instance, now: number): boolean
	local untilTime = character:GetAttribute(CombatLock.ATTRIBUTE)
	return not (type(untilTime) == "number" and untilTime > now)
end

-- The facts, read from a character's published attributes.
function CombatLock.read(character: Instance, alive: boolean, now: number): Facts
	local function number(name: string): number?
		local value = character:GetAttribute(name)
		return if type(value) == "number" then value else nil
	end
	local function text(name: string): string?
		local value = character:GetAttribute(name)
		return if type(value) == "string" then value else nil
	end
	return {
		now = now,
		untilTime = number(CombatLock.ATTRIBUTE),
		awakeningUntil = number("CombatAwakeningUntil"),
		domain = character:GetAttribute("UltDomainActive") == true,
		combatState = text("CombatState"),
		dropState = text("SpawnDropState"),
		alive = alive,
		duel = character:GetAttribute("InDuel") == true,
	}
end

return table.freeze(CombatLock)
