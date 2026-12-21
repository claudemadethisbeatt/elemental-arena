--!strict
local Animations = require("../src/shared/Config/Animations")
local Awakening = require("../src/shared/Config/Awakening")
local LightCombo = require("../src/shared/Config/LightCombo")
local Presentation = require("../src/shared/Presentation")
local Style = require("../src/shared/Config/Style")
local StyleCues = require("../src/shared/StyleCues")
local Styles = require("../src/shared/Config/Styles")
local TestKit = require("./TestKit")
local Brawler = Styles.defs.inferno_brawler

local suite: TestKit.Suite = {}

local ME, THEM = 1, 2

-- The meshes art/vfx/generate_meshes.py makes (flame_arc, impact_ring, shockwave exist; charge_aura is being
-- added by the same generator). A literal list, not a file read: the generator is Python and the files may not
-- be in every checkout yet.
local MESHES = { "flame_arc", "impact_ring", "shockwave", "charge_aura", "flame_trail" }

local function key(event: unknown, awakened: boolean?): string?
	return StyleCues.key(event, awakened == true)
end

suite["each kind of event maps to its key"] = function()
	for stage = 1, #LightCombo.stages do
		TestKit.equal(key(Presentation.swing(ME, stage)), "Swing" .. stage)
	end
	for _, id in Brawler.loadout do
		TestKit.equal(key(Presentation.cast(ME, id)), "Cast" .. id)
		TestKit.equal(key(Presentation.launch(ME, id, 0, 0, 0, 1, 0, 10)), "Launch" .. id)
	end
	TestKit.equal(key(Presentation.cast(ME, Awakening.cast.id)), "CastAwaken")
	TestKit.equal(key(Presentation.dash(ME, 1, 0)), "Dash")
	TestKit.equal(key(Presentation.interrupted(ME, "IgnitionFist")), "Fizzle")
	TestKit.equal(key(Presentation.awakened(ME)), "Awaken")
	TestKit.equal(key(Presentation.chargeStart(ME)), "ChargeStart")
	TestKit.equal(key(Presentation.chargeEnd(ME, "Full")), "ChargeFull")
end

suite["a charge that did not fill has no key"] = function()
	TestKit.equal(key(Presentation.chargeEnd(ME, "Released")), nil)
	TestKit.equal(key(Presentation.chargeEnd(ME, "Interrupted")), nil)
end

suite["a hit is blocked, heavy or light, and only when someone caused damage"] = function()
	local big = Animations.heavyHitAmount
	TestKit.equal(key(Presentation.hit(ME, THEM, nil, big, false)), "HitHeavy")
	TestKit.equal(key(Presentation.hit(ME, THEM, nil, big - 1, false)), "HitLight")
	-- an ability with knockback is heavy whatever the damage
	TestKit.equal(key(Presentation.hit(ME, THEM, "InfernalRoar", 1, false)), "HitHeavy")
	TestKit.equal(key(Presentation.hit(ME, THEM, nil, big, true)), "HitBlocked")
	TestKit.equal(
		key(Presentation.hit(ME, nil, nil, big, false)),
		nil,
		"no attacker (Burning, a cloud)"
	)
	TestKit.equal(key(Presentation.hit(ME, THEM, nil, 0, false)), nil, "no damage")
end

suite["events with nothing to play, malformed events and unknown kinds have no key"] = function()
	TestKit.equal(key(Presentation.reaction("Steam", ME, THEM, 0, 0, 0)), nil)
	TestKit.equal(key(Presentation.cloudEnd(1)), nil)
	TestKit.equal(key({ kind = "Swing", who = ME }), nil, "missing stage")
	TestKit.equal(key({ kind = "Dash", who = ME, dx = 0 / 0, dz = 0 }), nil, "NaN")
	TestKit.equal(key({ kind = "Nope", who = ME }), nil, "unknown kind")
	TestKit.equal(key({ kind = "Awakened", who = ME, extra = 1 }), nil, "unknown field")
	TestKit.equal(key("Swing1"), nil)
	TestKit.equal(key(nil), nil)
	TestKit.equal(StyleCues.loop({ kind = "ChargeStart" }), nil, "loop of a malformed event")
end

suite["the Awakened form is played instead of the plain key while Awakened and defined"] = function()
	local profile: Style.StyleProfile = table.clone(Style.profile)
	profile.sounds = table.freeze({
		CastIgnitionFist = { id = nil, volume = 0.1, limb = "Chest" },
		CastIgnitionFistAwakened = { id = nil, volume = 0.9, limb = "Chest" },
		Swing1 = { id = nil, volume = 0.5, limb = "RightHand" },
	})
	local cast = Presentation.cast(ME, "IgnitionFist")
	local name, def = StyleCues.sound(profile, cast, true)
	TestKit.equal(name, "CastIgnitionFistAwakened")
	TestKit.equal((def :: Style.SoundDef).volume, 0.9)
	name, def = StyleCues.sound(profile, cast, false)
	TestKit.equal(name, "CastIgnitionFist")
	TestKit.equal((def :: Style.SoundDef).volume, 0.1)
	-- Awakened with no Awakened form defined: the plain key
	name = StyleCues.sound(profile, Presentation.swing(ME, 1), true)
	TestKit.equal(name, "Swing1")
end

suite["a key the profile does not define finds nothing"] = function()
	local name, def = StyleCues.sound(Style.profile, Presentation.swing(ME, 99), false)
	TestKit.equal(name, nil)
	TestKit.equal(def, nil)
	name, def = StyleCues.effect(Style.profile, Presentation.dash(ME, 1, 0), false)
	TestKit.equal(name, nil, "Dash has a trail, not an effect")
	TestKit.equal(def, nil)
	name, def = StyleCues.trail(Style.profile, Presentation.chargeStart(ME), false)
	TestKit.equal(name, nil)
	TestKit.equal(def, nil)
end

suite["the profile's definitions are found by event"] = function()
	local name, effect = StyleCues.effect(Style.profile, Presentation.awakened(ME), false)
	TestKit.equal(name, "Awaken")
	TestKit.equal((effect :: Style.EffectDef).source, "impact_ring.obj")
	local trailName, trail = StyleCues.trail(
		Style.profile,
		Presentation.launch(ME, "CrimsonRush", 0, 0, 0, 1, 0, 9),
		false
	)
	TestKit.equal(trailName, "LaunchCrimsonRush")
	TestKit.truthy(trail ~= nil, "the Rush has a trail")
	local soundName = StyleCues.sound(Style.profile, Presentation.dash(ME, 1, 0), false)
	TestKit.equal(soundName, "Dash")
end

suite["the charge loop starts and stops on the charge events only"] = function()
	TestKit.equal(StyleCues.loop(Presentation.chargeStart(ME)), "start")
	for _, reason in { "Full", "Released", "Interrupted" } do
		TestKit.equal(StyleCues.loop(Presentation.chargeEnd(ME, reason)), "stop", reason)
	end
	TestKit.equal(StyleCues.loop(Presentation.dash(ME, 1, 0)), nil)
	TestKit.equal(StyleCues.loop(nil), nil)
end

suite["every key in the profile is one that something plays, and every mesh source exists"] = function()
	local produced: { [string]: boolean } = {
		AwakenExpire = true, -- Feedback/Imbue plays it directly
		ChargeLoop = true, -- the loop, started and stopped by StyleCues.loop
	}
	local function add(event: unknown)
		local name = key(event)
		assert(name, "an event the test builds has no key")
		produced[name] = true
	end
	for stage = 1, #LightCombo.stages do
		add(Presentation.swing(ME, stage))
	end
	local casts = table.clone(Brawler.loadout)
	table.insert(casts, Awakening.cast.id)
	for _, id in casts do
		add(Presentation.cast(ME, id))
	end
	for _, id in Brawler.loadout do
		add(Presentation.launch(ME, id, 0, 0, 0, 1, 0, 10))
	end
	add(Presentation.dash(ME, 1, 0))
	add(Presentation.hit(ME, THEM, nil, Animations.heavyHitAmount, false))
	add(Presentation.hit(ME, THEM, nil, 1, false))
	add(Presentation.hit(ME, THEM, nil, 1, true))
	add(Presentation.interrupted(ME, "IgnitionFist"))
	add(Presentation.awakened(ME))
	add(Presentation.chargeStart(ME))
	add(Presentation.chargeEnd(ME, "Full"))

	local groups = {
		sounds = Style.profile.sounds :: { [string]: unknown },
		effects = Style.profile.effects :: { [string]: unknown },
		trails = Style.profile.trails :: { [string]: unknown },
	}
	for group, entries in groups do
		for name in entries do
			local base = if string.sub(name, -8) == "Awakened"
				then string.sub(name, 1, -9)
				else name
			TestKit.truthy(produced[name] or produced[base], `{group}.{name} is never played`)
		end
	end
	for name, def in Style.profile.effects do
		TestKit.truthy(
			table.find(MESHES, (string.gsub(def.source, "%.obj$", ""))) ~= nil,
			name .. " uses a mesh the generator does not make: " .. def.source
		)
		TestKit.equal(def.id, nil, name .. " has an id nobody reported")
	end
	for name, def in Style.profile.sounds do
		TestKit.equal(def.id, nil, name .. " has an id nobody reported")
	end
end

return suite
