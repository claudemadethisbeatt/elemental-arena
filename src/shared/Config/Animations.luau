--!strict
--[[
	Combat animations, as data: presentation only. They never decide a hit, a time or a cooldown; the server
	does, and the client plays these when its events and attributes say a move happened (Shared/AnimationCues,
	client Animation/AnimationController). Everything here is Provisional (docs/ANIMATION_INTEGRATION.md).

	id is nil until a human uploads the animation and reports its id; then, and only then, it becomes the
	"rbxassetid://<number>" string. A move with no id plays nothing. Wiring an uploaded animation is filling
	its id here and nothing else.

	How long each plays:
	  fitTo "cast"    stretched to the ability's castSeconds + recoverySeconds (Config/Abilities, or
	                  Config/Awakening `cast` for Awaken); the strike lands at castSeconds
	  fitTo "swing"   stretched to the stage's startupSeconds + activeSeconds + recoverySeconds
	                  (Config/LightCombo); the hit lands at startupSeconds
	  fitTo "dash"    stretched to durationSeconds + recoverySeconds (Config/Dash)
	  speed           played at this fixed speed (1 is as authored)
	A fitted move follows the configs when they are tuned, so an animation never needs re-timing for a number
	change. The current numbers per key are in docs/ANIMATION_INTEGRATION.md, not repeated here.

	fallback: the key played instead while this one has no id (an Awakened form plays its base move,
	stretched to the Awakened timing).
]]

export type Priority = "Core" | "Idle" | "Movement" | "Action" | "Action2" | "Action3" | "Action4"

export type Animation = {
	id: string?,
	priority: Priority,
	fadeIn: number,
	fadeOut: number,
	looped: boolean,
	fitTo: ("cast" | "swing" | "dash")?, -- exactly one of fitTo and speed
	speed: number?,
	fallback: string?,
}

export type AnimationsConfig = {
	moves: { [string]: Animation },
	-- The key an ability id plays while its caster is Awakened (Config/Abilities `awakened` keeps the base id).
	awakened: { [string]: string },
	-- A hit that removes at least this much health, or comes from an ability with knockback, is HitHeavy.
	heavyHitAmount: number,
}

local function move(values: Animation): Animation
	return table.freeze(values)
end

local moves: { [string]: Animation } = {
	-- Light combo: one fighter plays one move at a time, so the next stage cuts the last one's recovery.
	Light1 = move({
		priority = "Action",
		fadeIn = 0.05,
		fadeOut = 0.1,
		looped = false,
		fitTo = "swing",
	}),
	Light2 = move({
		priority = "Action",
		fadeIn = 0.05,
		fadeOut = 0.1,
		looped = false,
		fitTo = "swing",
	}),
	Light3 = move({
		priority = "Action",
		fadeIn = 0.05,
		fadeOut = 0.1,
		looped = false,
		fitTo = "swing",
	}),
	Light4 = move({
		priority = "Action",
		fadeIn = 0.05,
		fadeOut = 0.15,
		looped = false,
		fitTo = "swing",
	}),
	Dash = move({
		priority = "Action2",
		fadeIn = 0.03,
		fadeOut = 0.08,
		looped = false,
		fitTo = "dash",
	}),
	-- Held for as long as CombatState is Blocking.
	Block = move({ priority = "Action", fadeIn = 0.08, fadeOut = 0.1, looped = true, speed = 1 }),
	-- Held for as long as CombatState is Charging (R, Elemental Energy). Its first 0.35 s is the startup
	-- (Config/Energy chargeStartupSeconds), when no energy comes in yet.
	Charge = move({ priority = "Action", fadeIn = 0.1, fadeOut = 0.12, looped = true, speed = 1 }),
	IgnitionFist = move({
		priority = "Action2",
		fadeIn = 0.04,
		fadeOut = 0.12,
		looped = false,
		fitTo = "cast",
	}),
	CrimsonRush = move({
		priority = "Action2",
		fadeIn = 0.04,
		fadeOut = 0.12,
		looped = false,
		fitTo = "cast",
	}),
	InfernalRoar = move({
		priority = "Action2",
		fadeIn = 0.05,
		fadeOut = 0.15,
		looped = false,
		fitTo = "cast",
	}),
	Awaken = move({
		priority = "Action2",
		fadeIn = 0.05,
		fadeOut = 0.2,
		looped = false,
		fitTo = "cast",
	}),
	BreakerFist = move({
		priority = "Action2",
		fadeIn = 0.04,
		fadeOut = 0.12,
		looped = false,
		fitTo = "cast",
		fallback = "IgnitionFist",
	}),
	ReboundRush = move({
		priority = "Action2",
		fadeIn = 0.04,
		fadeOut = 0.12,
		looped = false,
		fitTo = "cast",
		fallback = "CrimsonRush",
	}),
	HookRoar = move({
		priority = "Action2",
		fadeIn = 0.05,
		fadeOut = 0.15,
		looped = false,
		fitTo = "cast",
		fallback = "InfernalRoar",
	}),
	-- Reactions sit above moves: a hit that stuns cuts the move anyway (CombatState Stunned).
	HitLight = move({
		priority = "Action3",
		fadeIn = 0.03,
		fadeOut = 0.1,
		looped = false,
		speed = 1,
	}),
	HitHeavy = move({
		priority = "Action3",
		fadeIn = 0.03,
		fadeOut = 0.15,
		looped = false,
		speed = 1,
	}),
	Defeat = move({ priority = "Action4", fadeIn = 0.1, fadeOut = 0.2, looped = false, speed = 1 }),
}

return table.freeze({
	moves = table.freeze(moves),
	awakened = table.freeze({
		IgnitionFist = "BreakerFist",
		CrimsonRush = "ReboundRush",
		InfernalRoar = "HookRoar",
	}),
	heavyHitAmount = 10, -- the light finisher's damage: it and anything harder reads as heavy
} :: AnimationsConfig)
