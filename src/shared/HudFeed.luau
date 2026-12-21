--!strict
--[[
	What the HUD shows, computed from what the server publishes (Shared/Presentation), pure. The HUD reads attributes
	and events and hands the raw values here; this returns small view tables, so the wiring is tested without Roblox.

	Presentation only. Every number a view holds comes from a published attribute or a Config file, never from a
	literal here, and a missing, malformed or out-of-date value shows the quiet state (ready, empty, none), never an
	error and never a made-up number. The server decides outcomes; a view that is a moment late changes nothing.

	Time is server time (workspace:GetServerTimeNow()) wherever a published value is compared with it.
]]

local AbilitiesConfig = require("./Config/Abilities")
local AwakeningConfig = require("./Config/Awakening")
local ElementsConfig = require("./Config/Elements")
local Energy = require("./Energy")
local EnergyConfig = require("./Config/Energy")
local InputConfig = require("./Config/Input")
local StatusesConfig = require("./Config/Statuses")
local StylesConfig = require("./Config/Styles")

export type Card = {
	slot: number,
	id: string,
	name: string,
	-- The ability's name while Awakened, when Awakening changes it.
	awakenedName: string?,
	cost: number,
}

export type AwakeningView = {
	-- False for a style with nothing to awaken: show no meter.
	available: boolean,
	state: "charging" | "ready" | "active",
	-- The meter as a fraction of its maximum, 0 to 1.
	meterFraction: number,
	secondsLeft: number,
	-- The time left as a fraction of the whole Awakening, 0 to 1.
	fractionLeft: number,
}

export type EnergyView = { value: number, fraction: number, charging: boolean }

export type StatusView = {
	kind: string,
	-- The primary color (hex) of the element that causes it (Config/Statuses, Config/Elements).
	color: string,
	secondsLeft: number,
	-- Time left as a fraction of one application's length, 0 to 1.
	fraction: number,
}

export type ComboView = { total: number, lit: number }

local HudFeed = {}

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- A style id that is unknown, or none yet (the attribute has not replicated), is the default style.
local function styleOf(styleId: unknown): StylesConfig.StyleDef
	local def = if type(styleId) == "string" then StylesConfig.defs[styleId] else nil
	return def or StylesConfig.defs[StylesConfig.default]
end

-- Seconds until a published server time, 0 when it is absent, malformed or past.
function HudFeed.secondsLeft(untilAt: unknown, serverNow: number): number
	if not finite(untilAt) or not finite(serverNow) then
		return 0
	end
	return math.max(0, (untilAt :: number) - serverNow)
end

-- The wipe on a cooldown: `total` is how long it was when it began (the caller notes it the moment the attribute
-- changes); with no usable total the wipe is full until it ends.
function HudFeed.cooldown(
	readyAt: unknown,
	serverNow: number,
	total: unknown
): { ready: boolean, remaining: number, fraction: number }
	local remaining = HudFeed.secondsLeft(readyAt, serverNow)
	if remaining <= 0 then
		return { ready = true, remaining = 0, fraction = 0 }
	end
	local fraction = if finite(total) and (total :: number) > 0
		then math.clamp(remaining / (total :: number), 0, 1)
		else 1
	return { ready = false, remaining = remaining, fraction = fraction }
end

-- The ability cards of a style, in slot order.
function HudFeed.cards(styleId: unknown): { Card }
	local cards: { Card } = {}
	for slot, id in styleOf(styleId).loadout do
		local def = AbilitiesConfig.defs[id]
		local awakened = AbilitiesConfig.awakened[id]
		table.insert(cards, {
			slot = slot,
			id = id,
			name = if def then def.displayName else id,
			awakenedName = if awakened then awakened.displayName else nil,
			cost = Energy.costOf(EnergyConfig, id),
		})
	end
	return cards
end

-- Whether the style can Awaken: the same rule the server uses (Server/Combat canAwaken), kept here only to decide
-- whether to draw the meter. The server refuses an Awaken that is not allowed whatever this says.
function HudFeed.canAwaken(styleId: unknown): boolean
	for _, id in styleOf(styleId).loadout do
		if AbilitiesConfig.awakened[id] ~= nil then
			return true
		end
	end
	return false
end

function HudFeed.awakening(
	styleId: unknown,
	meter: unknown,
	untilAt: unknown,
	serverNow: number
): AwakeningView
	local secondsLeft = HudFeed.secondsLeft(untilAt, serverNow)
	local max = AwakeningConfig.meterMax
	local fraction = if finite(meter) then math.clamp((meter :: number) / max, 0, 1) else 0
	local state: "charging" | "ready" | "active" = if secondsLeft > 0
		then "active"
		elseif fraction >= 1 then "ready"
		else "charging"
	return {
		available = HudFeed.canAwaken(styleId),
		state = state,
		meterFraction = fraction,
		secondsLeft = secondsLeft,
		fractionLeft = if secondsLeft > 0
			then math.clamp(secondsLeft / AwakeningConfig.durationSeconds, 0, 1)
			else 0,
	}
end

-- The energy to show: the published value plus the regeneration the server does not publish (Shared/Energy.predict).
function HudFeed.energy(value: unknown, at: unknown, gainAt: unknown, serverNow: number): EnergyView
	local shown = Energy.predict(EnergyConfig, value, at, gainAt, serverNow)
	return { value = shown, fraction = shown / EnergyConfig.max, charging = finite(gainAt) }
end

-- Whether the energy shown pays for an ability, to dim a card. The server decides; this only dims.
function HudFeed.affordable(energyValue: number, cost: number): boolean
	return energyValue >= cost
end

-- The statuses that are on, longest first then by name. `untilOf(kind)` reads `Presentation.statusAttribute(kind)`
-- (a status that ran out keeps its past time until it is applied again, so a past time is off).
function HudFeed.statuses(untilOf: (kind: string) -> unknown, serverNow: number): { StatusView }
	local on: { StatusView } = {}
	for kind in StatusesConfig do
		local left = HudFeed.secondsLeft(untilOf(kind), serverNow)
		if left > 0 then
			local def = StatusesConfig[kind]
			local view: StatusView = {
				kind = kind,
				color = ElementsConfig[def.element].palette[1],
				secondsLeft = left,
				fraction = math.clamp(left / def.seconds, 0, 1),
			}
			table.insert(on, view)
		end
	end
	table.sort(on, function(a, b)
		if a.secondsLeft ~= b.secondsLeft then
			return a.secondsLeft > b.secondsLeft
		end
		return a.kind < b.kind
	end)
	return on
end

-- The combo pips: how many stages the style's combo has and how many are lit. `stage` is the last Swing's stage and
-- `swungAt` the server time it was seen. The combo counts as alive until the swing ends and the continue window with
-- it runs out; the finisher stays lit through its own recovery. There is no event for a combo cut short by a stun, so
-- the pips can stay lit for the rest of that window.
function HudFeed.combo(
	styleId: unknown,
	stage: unknown,
	swungAt: unknown,
	serverNow: number
): ComboView
	local combo = styleOf(styleId).combo
	local total = #combo.stages
	if not (finite(stage) and finite(swungAt) and finite(serverNow)) then
		return { total = total, lit = 0 }
	end
	-- A stage is a whole number: Presentation.check lets a fraction through, and it names no stage.
	local index = stage :: number
	local def = if index == math.floor(index) then combo.stages[index] else nil
	if def == nil then
		return { total = total, lit = 0 }
	end
	local swingEnds = (swungAt :: number) + def.startupSeconds + def.activeSeconds
	local aliveUntil = if index == total
		then swingEnds + def.recoverySeconds
		else swingEnds + combo.continueWindowSeconds
	return { total = total, lit = if serverNow <= aliveUntil then index else 0 }
end

-- A short label for what triggers an action, from its first binding in Config/Input: "1", "Q", "M1". nil when the
-- action has no binding.
local MOUSE_LABELS: { [string]: string } = table.freeze({
	MouseButton1 = "M1",
	MouseButton2 = "M2",
	MouseButton3 = "M3",
})
local KEY_LABELS: { [string]: string } = table.freeze({ One = "1", Two = "2", Three = "3" })

function HudFeed.bindingLabel(action: string): string?
	local bindings = InputConfig.bindings[action]
	local first = if bindings then bindings[1] else nil
	if first == nil then
		return nil
	end
	if first.device == "Mouse" then
		return MOUSE_LABELS[first.code] or first.code
	end
	return KEY_LABELS[first.code] or string.upper(first.code)
end

return table.freeze(HudFeed)
