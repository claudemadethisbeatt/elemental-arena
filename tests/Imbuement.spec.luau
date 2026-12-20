--!strict
local AbilitiesConfig = require("../src/shared/Config/Abilities")
local AwakeningConfig = require("../src/shared/Config/Awakening")
local Imbuement = require("../src/shared/Imbuement")
local ImbuementConfig = require("../src/shared/Config/Imbuement")
local Presentation = require("../src/shared/Presentation")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function has(limbs: { string }, limb: string): boolean
	return table.find(limbs, limb) ~= nil
end

suite["the light combo glows in its finisher's element, and the fourth strike is the strongest"] = function()
	TestKit.equal(Imbuement.meleeElement(), "Fire", "the Inferno finisher sets Burning")
	local first = Imbuement.forEvent(Presentation.swing(1, 1), false) :: Imbuement.Plan
	local fourth = Imbuement.forEvent(Presentation.swing(1, 4), false) :: Imbuement.Plan
	TestKit.equal(first.phase, "Strike", "a swing is a strike")
	TestKit.equal(first.level, "Flare", "an ordinary strike flares")
	TestKit.equal(fourth.level, "Blaze", "the finisher blazes")
	TestKit.truthy(#fourth.limbs > #first.limbs, "the finisher lights more limbs")
	TestKit.truthy(fourth.seconds > first.seconds, "and lasts longer")
	TestKit.equal(first.element, "Fire", "melee is Fire")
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

return suite
