--!strict
local AbilitiesConfig = require("../src/shared/Config/Abilities")
local AwakeningConfig = require("../src/shared/Config/Awakening")
local Imbuement = require("../src/shared/Imbuement")
local ImbuementConfig = require("../src/shared/Config/Imbuement")
local Presentation = require("../src/shared/Presentation")
local Styles = require("../src/shared/Styles")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function has(limbs: { string }, limb: string): boolean
	return table.find(limbs, limb) ~= nil
end

suite["the light combo glows in its finisher's element, and the fourth strike is the strongest"] = function()
	TestKit.equal(Styles.meleeElement(nil), "Fire", "the Inferno finisher sets Burning")
	local first = Imbuement.forEvent(Presentation.swing(1, 1), false) :: Imbuement.Plan
	local fourth = Imbuement.forEvent(Presentation.swing(1, 4), false) :: Imbuement.Plan
	TestKit.equal(first.phase, "Strike", "a swing is a strike")
	TestKit.equal(first.level, "Flare", "an ordinary strike flares")
	TestKit.equal(fourth.level, "Blaze", "the finisher blazes")
	TestKit.truthy(#fourth.limbs > #first.limbs, "the finisher lights more limbs")
	TestKit.truthy(fourth.seconds > first.seconds, "and lasts longer")
	TestKit.equal(first.element, "Fire", "melee is Fire")
end

suite["a Tidal Vanguard glows Water, and its third stroke is the finisher of a combo of three"] = function()
	local style = "tidal_vanguard"
	TestKit.equal(Styles.meleeElement(style), "Water", "the Vanguard's finisher sets Soaked")
	local first = Imbuement.forEvent(Presentation.swing(1, 1), false, style) :: Imbuement.Plan
	local third = Imbuement.forEvent(Presentation.swing(1, 3), false, style) :: Imbuement.Plan
	TestKit.equal(first.element, "Water", "its melee is Water")
	TestKit.equal(third.level, "Blaze", "the last stroke blazes, as the Brawler's fourth does")
	TestKit.equal(#third.limbs, #ImbuementConfig.swings[4].limbs, "on as many limbs")
	local fourth = Imbuement.forEvent(Presentation.swing(1, 4), false, style) :: Imbuement.Plan
	TestKit.equal(fourth.level, "Blaze", "a stroke past its combo is the finisher")
	TestKit.equal(Imbuement.resting(style).element, "Water", "it smoulders blue at rest")
	TestKit.equal(Imbuement.resting(nil).element, "Fire", "an unknown style is the default's")
	TestKit.equal(
		Imbuement.resting("no_such_style").element,
		"Fire",
		"so is one that does not exist"
	)
	local charge = Imbuement.forEvent(Presentation.chargeStart(1), false, style) :: Imbuement.Plan
	TestKit.equal(charge.element, "Water", "gathering energy is in its element")
	local brawler =
		Imbuement.forEvent(Presentation.swing(1, 3), false, "inferno_brawler") :: Imbuement.Plan
	TestKit.equal(brawler.level, "Flare", "the Brawler's third stroke is still ordinary")
end
suite["the Vanguard's abilities have a wind-up and a release in their own element"] = function()
	for _, id in { "TidalLance", "CurrentShift", "CrushingWave" } do
		local cast = Imbuement.forEvent(Presentation.cast(1, id), false) :: Imbuement.Plan
		TestKit.equal(cast.phase, "Charge", id .. " gathers")
		TestKit.equal(cast.element, "Water", id .. " is Water")
		TestKit.equal(cast.seconds, AbilitiesConfig.defs[id].castSeconds, id .. " lasts its cast")
		TestKit.truthy(ImbuementConfig.releases[id] ~= nil, id .. " has a release")
	end
end
suite["a swing stage out of range is clamped, never an error"] = function()
	local low = Imbuement.forEvent(Presentation.swing(1, 0), false) :: Imbuement.Plan
	local high = Imbuement.forEvent(Presentation.swing(1, 99), false) :: Imbuement.Plan
	TestKit.equal(low.level, ImbuementConfig.swings[1].level, "stage 0 is stage 1")
	TestKit.equal(high.level, "Blaze", "stage 99 is the finisher")
end

suite["Ignition Fist concentrates on the striking arm for its whole wind-up"] = function()
	local charge = Imbuement.forEvent(Presentation.cast(1, "IgnitionFist"), false) :: Imbuement.Plan
	TestKit.equal(charge.phase, "Charge", "a cast is a charge")
	TestKit.truthy(has(charge.limbs, "RightHand") and has(charge.limbs, "RightForearm"), "the arm")
	TestKit.falsy(has(charge.limbs, "LeftHand"), "not the other hand")
	TestKit.equal(
		charge.seconds,
		AbilitiesConfig.defs.IgnitionFist.castSeconds,
		"the cast's length"
	)
	TestKit.equal(charge.element, "Fire", "in the ability's element")
end

suite["an Awakened fighter's wind-up lasts the awakened form's cast and is one level stronger"] = function()
	local base = Imbuement.forEvent(Presentation.cast(1, "CrimsonRush"), false) :: Imbuement.Plan
	local awake = Imbuement.forEvent(Presentation.cast(1, "CrimsonRush"), true) :: Imbuement.Plan
	TestKit.equal(base.level, "Flare", "the Rush flares")
	TestKit.equal(awake.level, "Blaze", "Awakened, it blazes")
	local form = AbilitiesConfig.awakened.CrimsonRush or AbilitiesConfig.defs.CrimsonRush
	TestKit.equal(awake.seconds, form.castSeconds, "the awakened form's cast")
	local blaze = Imbuement.forEvent(Presentation.cast(1, "InfernalRoar"), true) :: Imbuement.Plan
	TestKit.equal(blaze.level, "Blaze", "never past Blaze")
end

suite["a release, a fizzle and the activation"] = function()
	local release = Imbuement.forEvent(
		Presentation.launch(1, "InfernalRoar", 0, 0, 0, 0, 1, 20),
		false
	) :: Imbuement.Plan
	TestKit.equal(release.phase, "Release", "the Roar leaves")
	TestKit.truthy(has(release.limbs, "Chest"), "from the chest")
	local fizzle =
		Imbuement.forEvent(Presentation.interrupted(1, "IgnitionFist"), true) :: Imbuement.Plan
	TestKit.equal(fizzle.phase, "Fizzle", "a cancelled cast fizzles")
	TestKit.equal(fizzle.level, "Ember", "a fizzle is never boosted")
	local activation =
		Imbuement.forEvent(Presentation.cast(1, AwakeningConfig.cast.id), false) :: Imbuement.Plan
	TestKit.equal(
		activation.seconds,
		AwakeningConfig.cast.castSeconds,
		"the activation cast's length"
	)
	local awakened = Imbuement.forEvent(Presentation.awakened(1), false) :: Imbuement.Plan
	TestKit.equal(awakened.phase, "Activate", "Awakened is the activation burst")
	TestKit.equal(Imbuement.sustained().level, "Ember", "Awakening keeps the hands lit low")
	TestKit.truthy(has(Imbuement.sustained().limbs, "LeftHand"), "both hands")
	TestKit.equal(Imbuement.expired().phase, "Fizzle", "Awakening running out flares, then goes")
end

suite["events that light nothing, unknown abilities and malformed tables give nothing"] = function()
	TestKit.equal(Imbuement.forEvent(Presentation.dash(1, 1, 0), false), nil, "a dash")
	TestKit.equal(Imbuement.forEvent(Presentation.cast(1, "NoSuchAbility"), false), nil, "unknown")
	TestKit.equal(Imbuement.forEvent(Presentation.cast(1, "TidalPulse"), false), nil, "no cue")
	TestKit.equal(Imbuement.forEvent({ kind = "Swing", who = 1 }, false), nil, "missing stage")
	TestKit.equal(Imbuement.forEvent("Swing", false), nil, "not a table")
	TestKit.equal(Imbuement.forEvent(nil, false), nil, "nil")
end

suite["every cue's limbs are known rig points and its timing is not negative"] = function()
	local known = {
		RightHand = true,
		LeftHand = true,
		RightForearm = true,
		LeftForearm = true,
		Chest = true,
		Root = true,
	}
	local function each(cue: ImbuementConfig.Cue, name: string)
		TestKit.truthy(#cue.limbs > 0, name .. " lights something")
		for _, limb in cue.limbs do
			TestKit.truthy(known[limb] == true, name .. ": " .. limb)
		end
		TestKit.truthy(cue.seconds >= 0, name .. " seconds")
	end
	for i, cue in ImbuementConfig.swings do
		each(cue, "swing " .. i)
	end
	for name, cue in ImbuementConfig.casts do
		each(cue, "cast " .. name)
		TestKit.truthy(
			AbilitiesConfig.defs[name] ~= nil or name == AwakeningConfig.cast.id,
			name .. " is an ability"
		)
	end
	for name, cue in ImbuementConfig.releases do
		each(cue, "release " .. name)
	end
	each(ImbuementConfig.sustained, "sustained")
	each(ImbuementConfig.fizzle, "fizzle")
	each(ImbuementConfig.expire, "expire")
end

suite["a charge gathers at the chest and hands, bursts when full, and gutters out otherwise"] = function()
	local start = Imbuement.forEvent(Presentation.chargeStart(1), false) :: Imbuement.Plan
	TestKit.equal(start.phase, "Charge", "a charge is a wind-up")
	TestKit.truthy(has(start.limbs, "Chest") and has(start.limbs, "RightHand"), "chest and hands")
	TestKit.equal(start.element, "Fire", "the style's element")
	local full = Imbuement.forEvent(Presentation.chargeEnd(1, "Full"), false) :: Imbuement.Plan
	TestKit.equal(full.phase, "Release", "a full bar bursts")
	TestKit.equal(full.level, "Blaze", "the strongest level")
	for _, reason in { "Released", "Interrupted" } do
		local out = Imbuement.forEvent(Presentation.chargeEnd(1, reason), false) :: Imbuement.Plan
		TestKit.equal(out.phase, "Fizzle", reason .. " gutters out")
	end
	local awake = Imbuement.forEvent(Presentation.chargeStart(1), true) :: Imbuement.Plan
	TestKit.equal(awake.level, "Blaze", "an Awakened charge is one level stronger")
end

suite["the resting hands are the faintest glow, Awakened is stronger on more limbs"] = function()
	local rest = Imbuement.resting()
	TestKit.equal(rest.phase, "Rest", "resting")
	TestKit.equal(rest.level, "Smolder", "the faintest level")
	TestKit.truthy(has(rest.limbs, "RightHand") and has(rest.limbs, "LeftHand"), "both hands")
	local awake = Imbuement.sustained()
	TestKit.equal(awake.level, "Ember", "Awakened burns brighter than resting")
	TestKit.truthy(#awake.limbs > #rest.limbs, "and on more limbs")
	for _, limb in rest.limbs do
		TestKit.truthy(has(awake.limbs, limb), "Awakened keeps " .. limb)
	end
end

return suite
