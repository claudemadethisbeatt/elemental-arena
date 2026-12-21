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

export type AwakeningLook = {
	-- False when there is nothing to draw: a style that cannot awaken, or none known yet.
	visible: boolean,
	state: "charging" | "ready" | "active",
	-- Where the bar is heading, 0 to 1: the meter while it fills, the time left (as a share of the whole state) while
	-- Awakened, so the same cells drain.
	fill: number,
	-- The number on the right: the meter ("60 / 100"), or the seconds left while Awakened ("14.2s").
	valueText: string,
	-- The state word on the left: AWAKENING, AWAKENING READY or AWAKENED.
	statusText: string,
	-- The last stretch of an Awakening: the HUD warns.
	urgent: boolean,
}
export type EnergyView = { value: number, fraction: number, charging: boolean }
export type EnergyTick = { cost: number, fraction: number }
export type EnergyLook = {
	-- False until the server has published an energy value: the bar is empty and the text is "--".
	known: boolean,
	value: number,
	fraction: number,
	text: string,
	charging: boolean,
	-- One mark per distinct ability cost of the style, cheapest first.
	ticks: { EnergyTick },
}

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

-- The last quarter of an Awakening reads as a warning. A look of the HUD, not a rule: the server alone ends it.
local URGENT_FRACTION = 0.25
-- How fast a bar eases toward its value, per second.
local APPROACH_RATE = 10
local HIDDEN_AWAKENING: AwakeningLook = table.freeze({
	visible = false,
	state = "charging" :: "charging",
	fill = 0,
	valueText = "",
	statusText = "",
	urgent = false,
})

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- A style id that is unknown, or none yet (the attribute has not replicated), is the default style.
local function styleOf(styleId: unknown): StylesConfig.StyleDef
	local def = if type(styleId) == "string" then StylesConfig.defs[styleId] else nil
	return def or StylesConfig.defs[StylesConfig.default]
end

-- Whether `styleId` names a style. Widgets that exist for some styles only (the Awakening meter) wait for the
-- attribute instead of guessing the default, so a Vanguard never sees a Brawler's meter flash up at spawn.
local function knownStyle(styleId: unknown): boolean
	return type(styleId) == "string" and StylesConfig.defs[styleId] ~= nil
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

-- The element a style's HUD is colored by: the one most of its abilities have (the first slot's on a tie), so a
-- Brawler is Fire, a Vanguard Water and the duo Fire. nil for a style with no abilities.
function HudFeed.element(styleId: unknown): string?
	local counts: { [string]: number } = {}
	local best: string? = nil
	for _, id in styleOf(styleId).loadout do
		local def = AbilitiesConfig.defs[id]
		local element = if def then def.element else nil
		if element then
			counts[element] = (counts[element] or 0) + 1
			if best == nil or counts[element] > (counts[best] or 0) then
				best = element
			end
		end
	end
	return best
end

-- The Awakening gauge has one cell per step the server publishes the meter in (10 today).
HudFeed.AWAKENING_CELLS =
	math.max(1, math.floor(AwakeningConfig.meterMax / AwakeningConfig.publicStep))

-- How much of cell `index` (1 up) of `count` a gauge filled to `fill` (0 to 1) lights, 0 to 1: the cells before the
-- fill's end are full, the one it ends in partly, the rest empty.
function HudFeed.cellShare(fill: number, index: number, count: number): number
	if fill ~= fill then
		return 0
	end
	return math.clamp(fill * count - (index - 1), 0, 1)
end

-- What the Awakening meter draws, for the style and the two published attributes. The value reads the published
-- meter, in the steps the server publishes it; while Awakened it is the time left. The key is not here: the AWAKEN
-- tile shows it.
function HudFeed.awakeningLook(
	styleId: unknown,
	meter: unknown,
	untilAt: unknown,
	serverNow: number
): AwakeningLook
	local view = HudFeed.awakening(styleId, meter, untilAt, serverNow)
	if not (knownStyle(styleId) and view.available) then
		return HIDDEN_AWAKENING
	end
	local max = AwakeningConfig.meterMax
	local active = view.state == "active"
	local statusText = if active
		then "AWAKENED"
		elseif view.state == "ready" then "AWAKENING READY"
		else "AWAKENING"
	local valueText: string
	if active then
		valueText = string.format("%.1fs", view.secondsLeft)
	elseif finite(meter) then
		valueText = string.format("%d / %d", math.floor(math.clamp(meter :: number, 0, max)), max)
	else
		valueText = string.format("-- / %d", max)
	end
	return {
		visible = true,
		state = view.state,
		fill = if active then view.fractionLeft else view.meterFraction,
		valueText = valueText,
		statusText = statusText,
		urgent = active and view.fractionLeft <= URGENT_FRACTION,
	}
end

-- One frame of a bar easing toward `target` (0 to 1), by the same amount of the way at any frame rate. A bad
-- value shown starts at the target; a bad time step leaves the bar where it is.
function HudFeed.approach(shown: number, target: number, dt: number): number
	if not finite(target) then
		return 0
	end
	if not finite(shown) then
		return target
	end
	local step = if finite(dt) then math.max(0, dt) else 0
	local nextShown = shown + (target - shown) * (1 - math.exp(-APPROACH_RATE * step))
	return if math.abs(target - nextShown) < 0.0005 then target else nextShown
end

-- The energy to show: the published value plus the regeneration the server does not publish (Shared/Energy.predict).
function HudFeed.energy(value: unknown, at: unknown, gainAt: unknown, serverNow: number): EnergyView
	local shown = Energy.predict(EnergyConfig, value, at, gainAt, serverNow)
	return { value = shown, fraction = shown / EnergyConfig.max, charging = finite(gainAt) }
end

-- The marks on the energy bar for these ability costs: each distinct cost the bar can pay, cheapest first. A free
-- ability (cost 0) or a cost past the bar has no mark.
function HudFeed.costTicks(costs: { number }): { EnergyTick }
	local max = EnergyConfig.max
	local seen: { [number]: boolean } = {}
	local ticks: { EnergyTick } = {}
	for _, cost in costs do
		if finite(cost) and cost > 0 and cost <= max and not seen[cost] then
			seen[cost] = true
			table.insert(ticks, { cost = cost, fraction = cost / max })
		end
	end
	table.sort(ticks, function(a, b)
		return a.cost < b.cost
	end)
	return ticks
end

-- What the energy bar draws: the energy as `energy` has it, a readout in whole points (never above what the fighter
-- has, so a number that reads as an ability's cost always pays for it), and a mark per cost of the style's loadout.
-- Nothing published yet is an empty bar and "--".
-- A style's cost marks never change (the config is frozen), so they are worked out once per style, not every frame.
local ticksByStyle: { [string]: { EnergyTick } } = {}

local function ticksOf(styleId: unknown): { EnergyTick }
	local key = if knownStyle(styleId) then styleId :: string else ""
	local cached = ticksByStyle[key]
	if cached then
		return cached
	end
	local costs: { number } = {}
	if key ~= "" then
		for _, card in HudFeed.cards(key) do
			table.insert(costs, card.cost)
		end
	end
	local ticks = HudFeed.costTicks(costs)
	for _, tick in ticks do
		table.freeze(tick)
	end
	ticksByStyle[key] = table.freeze(ticks)
	return ticks
end

function HudFeed.energyLook(
	styleId: unknown,
	value: unknown,
	at: unknown,
	gainAt: unknown,
	serverNow: number
): EnergyLook
	local ticks = ticksOf(styleId)
	if not (finite(value) and finite(at) and finite(serverNow)) then
		return {
			known = false,
			value = 0,
			fraction = 0,
			text = "--",
			charging = false,
			ticks = ticks,
		}
	end
	local view = HudFeed.energy(value, at, gainAt, serverNow)
	return {
		known = true,
		value = view.value,
		fraction = math.clamp(view.fraction, 0, 1),
		text = string.format("%d / %d", math.floor(view.value), EnergyConfig.max),
		charging = view.charging,
		ticks = ticks,
	}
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
