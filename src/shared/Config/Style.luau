--!strict
--[[
	A fighting style's presentation profile, as data: how its fighters move, sound and look beyond what their
	abilities do. Presentation only: nothing here decides a hit, a time, a cooldown or a speed. The runtime
	controllers (Animation/AnimationController, Feedback/Imbue, Sounds, Effects) read these tables and know
	nothing about the Inferno Brawler; a second style is another profile with its own assets, not new code.
	Everything is Provisional (docs/DEVELOPER2_PHASE2_HANDOFF.md, docs/PHASE2_5_ASSET_INVENTORY.md).

	Where the rest of the style's presentation lives (kept where it already was, not copied here):
	  Config/Animations   every animation key: locomotion, combat moves, reactions (ids nil until uploaded)
	  Config/Imbuement    which limbs glow, how strongly and for how long (resting hands, swings, wind-ups,
	                      charging, Awakening)

	An id is nil until a human uploaded the asset and reported it; then, and only then, it becomes the
	"rbxassetid://<number>" string. A sound or mesh with no id plays and shows nothing.

	Event keys (Shared/StyleCues) name the moments that sounds and effects hang on:
	  Swing1..Swing4, CastIgnitionFist, CastCrimsonRush, CastInfernalRoar, CastAwaken, LaunchIgnitionFist,
	  LaunchCrimsonRush, LaunchInfernalRoar, Dash, HitLight, HitHeavy, HitBlocked, Fizzle, Awaken, AwakenExpire,
	  ChargeStart, ChargeFull. ChargeLoop is held from ChargeStart to the end of the charge.
	  A key plus "Awakened" (SwingAwakened is not a key; CastIgnitionFistAwakened is) is played instead of the
	  plain key while the fighter is Awakened and the profile has it.
]]

local DashConfig = require("./Dash")
local Elements = require("./Elements")

export type Limb = "RightHand" | "LeftHand" | "RightForearm" | "LeftForearm" | "Chest" | "Root"

export type LocomotionConfig = {
	-- Below this speed (studs per second) a fighter is standing still.
	moveAbove: number,
	-- At or above this speed it runs; between moveAbove and this, it walks.
	runAbove: number,
	-- The speed at which the walk and the run clips play at their authored speed.
	walkReference: number,
	runReference: number,
	-- The clips never play slower or faster than these multiples of their authored speed.
	rateMin: number,
	rateMax: number,
	-- A rate is only re-applied to a playing clip when it moved by at least this much.
	rateStep: number,
	-- After doing anything in combat (a strike, a cast, a hit taken) the fighter stands in its combat stance.
	combatIdleSeconds: number,
	-- A fall at least this long plays Land.
	landAfterFallSeconds: number,
}

export type SoundDef = {
	id: string?,
	-- The Audio/SfxConfig cue that is this moment's sound while `id` is nil (the style has no sound of its own),
	-- heard from the body point. nil: nothing exists for this moment yet.
	cue: string?,
	-- The local fighter's own HUD already played `cue` when the button was pressed, so only other fighters are
	-- heard here.
	predicted: boolean?,
	volume: number,
	-- Where it plays from: a Feedback/Rig point.
	limb: Limb,
}

export type EffectDef = {
	-- The Roblox mesh asset id, nil until the mesh is uploaded. `source` names the generated prototype in
	-- art/vfx/meshes the id is to be made from.
	id: string?,
	source: string,
	seconds: number,
	-- Scale of the mesh at the start and the end of `seconds` (a one-shot grows and fades). 1 is the mesh as
	-- authored (art/vfx/meshes, sizes in docs/ASSET_PIPELINE.md), so a re-sized mesh needs no number change
	-- here except to taste.
	startSize: number,
	endSize: number,
	-- Where it appears: on the fighter's limb, or under it, or ahead of it.
	place: "Chest" | "Root" | "Feet" | "Front",
	-- Held for as long as the charge lasts (ChargeLoop) instead of lasting `seconds`.
	loop: boolean?,
}

export type TrailDef = {
	-- How long the trail is drawn after the event.
	seconds: number,
	-- Ribbon width in studs and how long a point of it lives.
	width: number,
	lifetime: number,
}

export type StyleProfile = {
	id: string,
	element: Elements.ElementId,
	locomotion: LocomotionConfig,
	sounds: { [string]: SoundDef },
	effects: { [string]: EffectDef },
	trails: { [string]: TrailDef },
}

local function sound(volume: number, limb: Limb, cue: string?, predicted: boolean?): SoundDef
	return table.freeze({
		id = nil,
		cue = cue,
		predicted = predicted,
		volume = volume,
		limb = limb,
	})
end

local function effect(
	source: string,
	seconds: number,
	startSize: number,
	endSize: number,
	place: "Chest" | "Root" | "Feet" | "Front",
	loop: boolean?
): EffectDef
	return table.freeze({
		id = nil,
		source = source,
		seconds = seconds,
		startSize = startSize,
		endSize = endSize,
		place = place,
		loop = loop,
	})
end

local inferno: StyleProfile = {
	id = "InfernoBrawler",
	element = "Fire",
	-- Normal WalkSpeed is 16, so a fighter at full speed runs; walking is a slowed fighter (Steam) or a
	-- gamepad thumbstick held part way.
	locomotion = table.freeze({
		moveAbove = 0.5,
		runAbove = 11,
		walkReference = 8,
		runReference = 16,
		rateMin = 0.6,
		rateMax = 1.5,
		rateStep = 0.05,
		combatIdleSeconds = 4,
		landAfterFallSeconds = 0.3,
	}),
	sounds = table.freeze({
		-- The swing, the dash and the Awakening are heard through the effects Vfx/MoveFeedback draws for other
		-- fighters (their cues are in Vfx/VfxConfig), so they name no cue here: it would play twice.
		Swing1 = sound(0.5, "RightHand"),
		Swing2 = sound(0.5, "LeftHand"),
		Swing3 = sound(0.55, "RightHand"),
		Swing4 = sound(0.7, "RightHand"),
		-- Developer 2's clips play FireCast for every ability's wind-up (Animation/AnimationConfig)
		CastIgnitionFist = sound(0.6, "RightHand", "FireCast", true),
		CastCrimsonRush = sound(0.6, "Root", "FireCast", true),
		CastInfernalRoar = sound(0.7, "Chest", "FireCast", true),
		CastAwaken = sound(0.8, "Chest"),
		LaunchIgnitionFist = sound(0.8, "RightHand"),
		LaunchCrimsonRush = sound(0.8, "Root"),
		LaunchInfernalRoar = sound(0.9, "Chest"),
		Dash = sound(0.5, "Root"),
		-- a landed hit is heard through Vfx/HitFeedback (the impact cue of the hit effect), for everyone
		HitLight = sound(0.5, "Chest"),
		HitHeavy = sound(0.7, "Chest"),
		HitBlocked = sound(0.5, "Chest", "BlockClang"),
		Fizzle = sound(0.4, "Chest"),
		Awaken = sound(0.9, "Chest"),
		AwakenExpire = sound(0.6, "Chest", "AwakeningExpire", true),
		ChargeStart = sound(0.5, "Chest"),
		ChargeLoop = sound(0.5, "Chest"),
		ChargeFull = sound(0.7, "Chest"),
	}),
	effects = table.freeze({
		-- The flame arc of a punch, the shockwave of the Roar, the ring when the Awakening lights, and the
		-- aura that gathers around a charging fighter.
		LaunchIgnitionFist = effect("flame_arc.obj", 0.3, 0.6, 1.2, "Front"),
		LaunchInfernalRoar = effect("shockwave.obj", 0.45, 0.25, 1.3, "Front"),
		HitHeavy = effect("impact_ring.obj", 0.3, 0.25, 0.8, "Chest"),
		Awaken = effect("impact_ring.obj", 0.6, 0.3, 2.3, "Feet"),
		AwakenExpire = effect("impact_ring.obj", 0.4, 1, 0.3, "Feet"),
		ChargeLoop = effect("charge_aura.obj", 0, 1, 1, "Feet", true),
		ChargeFull = effect("impact_ring.obj", 0.4, 0.3, 1.5, "Feet"),
	}),
	trails = table.freeze({
		-- The dash and the Rush leave a ribbon of flame behind the body, along the way it went.
		Dash = table.freeze({
			seconds = DashConfig.durationSeconds + 0.1,
			width = 2.2,
			lifetime = 0.35,
		}),
		LaunchCrimsonRush = table.freeze({ seconds = 0.4, width = 2.6, lifetime = 0.4 }),
	}),
}

table.freeze(inferno)

-- `profile` is the style every fighter has until a second one exists and fighters say which they use.
return table.freeze({
	profile = inferno,
	profiles = table.freeze({ [inferno.id] = inferno }),
})
