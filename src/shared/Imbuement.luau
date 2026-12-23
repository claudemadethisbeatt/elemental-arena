--!strict
--[[
	Elemental imbuement, pure: which limbs of a fighter carry its element, how strongly and for how long, given
	something the server said happened (Shared/Presentation events). Config/Imbuement holds the cues; the client's
	Feedback/Imbue draws them. Presentation only: nothing here decides an outcome.

	The element comes from what was done, not from a fixed Fire: an ability glows in its own element, and the light
	combo in the element of the status its finisher sets (Fire for the Inferno Brawler, Water for the Tidal
	Vanguard), so the fighter's `style` (Shared/Styles) decides how many strokes its combo has and what it glows
	at rest. A style with other abilities gets its own colors with no change here.
]]

local AbilitiesConfig = require("./Config/Abilities")
local AwakeningConfig = require("./Config/Awakening")
local Elements = require("./Config/Elements")
local ImbuementConfig = require("./Config/Imbuement")
local Presentation = require("./Presentation")
local Styles = require("./Styles")

export type Phase = "Strike" | "Charge" | "Release" | "Fizzle" | "Activate" | "Rest"

export type Plan = {
	phase: Phase,
	limbs: { ImbuementConfig.Limb },
	level: ImbuementConfig.Level,
	seconds: number,
	-- nil: no element (a plain melee hit), drawn neutral.
	element: Elements.ElementId?,
}

local STRONGER: { [ImbuementConfig.Level]: ImbuementConfig.Level } = {
	Smolder = "Ember",
	Ember = "Flare",
	Flare = "Blaze",
	Blaze = "Blaze",
}

local Imbuement = {}

-- The cue of stroke `stage` of a combo of `stages`: the last stroke is the finisher whatever the length, and
-- the others take the cues before it (a combo longer than the table repeats the last ordinary one).
function Imbuement.swingCue(stage: number, stages: number): ImbuementConfig.Cue
	local cues = ImbuementConfig.swings
	local index = if stage >= stages then #cues else math.min(stage, #cues - 1)
	return cues[math.clamp(index, 1, #cues)]
end

-- The definition the server casts: the activation cast is not in `defs`, and an Awakened fighter casts the
-- awakened form (a longer wind-up).
local function defOf(ability: string, awakened: boolean): AbilitiesConfig.AbilityDef?
	if ability == AwakeningConfig.cast.id then
		return AwakeningConfig.cast -- its element is whoever's awakens: see castElement
	end
	local base = AbilitiesConfig.defs[ability]
	if base and awakened then
		return AbilitiesConfig.awakened[ability] or base
	end
	return base
end

-- An ability glows in its own element, an Awakening in the element of the one who awakens.
local function castElement(def: AbilitiesConfig.AbilityDef, style: string?): Elements.ElementId
	return if def.id == AwakeningConfig.cast.id then Styles.element(style) else def.element
end

local function plan(
	phase: Phase,
	cue: ImbuementConfig.Cue,
	seconds: number,
	element: Elements.ElementId?,
	awakened: boolean
): Plan
	return {
		phase = phase,
		limbs = cue.limbs,
		level = if awakened then STRONGER[cue.level] else cue.level,
		seconds = seconds,
		element = element,
	}
end

-- What `event` lights up on the fighter it names (`event.who`). `awakened`: that fighter is Awakened now.
-- `style`: its style id (Presentation.styleAttribute), nil if not known yet. nil for an event that lights
-- nothing, or one that is not a well-formed event.
function Imbuement.forEvent(event: unknown, awakened: boolean, style: string?): Plan?
	if not Presentation.check(event) then
		return nil
	end
	local e = event :: Presentation.Event
	if e.kind == "Swing" then
		local stages = #Styles.comboOf(style).stages
		local stage = math.clamp(math.floor(e.stage :: number), 1, stages)
		local cue = Imbuement.swingCue(stage, stages)
		return plan("Strike", cue, cue.seconds, Styles.meleeElement(style), awakened)
	elseif e.kind == "Cast" then
		local ability = e.ability :: string
		local cue = ImbuementConfig.casts[ability]
		local def = defOf(ability, awakened)
		if cue == nil or def == nil then
			return nil
		end
		-- The glow lasts the whole wind-up of the form the server casts.
		return plan("Charge", cue, def.castSeconds, castElement(def, style), awakened)
	elseif e.kind == "Launch" then
		local ability = e.ability :: string
		local cue = ImbuementConfig.releases[ability]
		local def = defOf(ability, awakened)
		if cue == nil or def == nil then
			return nil
		end
		return plan("Release", cue, cue.seconds, castElement(def, style), awakened)
	elseif e.kind == "Interrupted" then
		local def = defOf(e.ability :: string, awakened)
		local cue = ImbuementConfig.fizzle
		return plan("Fizzle", cue, cue.seconds, if def then castElement(def, style) else nil, false)
	elseif e.kind == "Awakened" then
		local cue = ImbuementConfig.casts[AwakeningConfig.cast.id]
		return plan("Activate", cue, 0.5, Styles.element(style), false)
	end
	-- Energy charging (R): the chest and hands gather for as long as the charge lasts. Its end cuts that
	-- glow: a full bar bursts, anything else gutters out like a cancelled cast.
	if e.kind == "ChargeStart" then
		local cue = ImbuementConfig.charging
		return plan("Charge", cue, cue.seconds, Styles.element(style), awakened)
	elseif e.kind == "ChargeEnd" then
		if e.reason == "Full" then
			local cue = ImbuementConfig.chargeFull
			return plan("Release", cue, cue.seconds, Styles.element(style), awakened)
		end
		local cue = ImbuementConfig.fizzle
		return plan("Fizzle", cue, cue.seconds, Styles.element(style), false)
	end
	return nil
end

-- What a living fighter carries when nothing else is lit.
function Imbuement.resting(style: string?): Plan
	local cue = ImbuementConfig.resting
	return plan("Rest", cue, cue.seconds, Styles.element(style), false)
end

-- What an Awakened fighter carries for as long as it lasts, and the flare when it runs out.
function Imbuement.sustained(style: string?): Plan
	local cue = ImbuementConfig.sustained
	return plan("Activate", cue, cue.seconds, Styles.element(style), false)
end

function Imbuement.expired(style: string?): Plan
	local cue = ImbuementConfig.expire
	return plan("Fizzle", cue, cue.seconds, Styles.element(style), false)
end

return table.freeze(Imbuement)
