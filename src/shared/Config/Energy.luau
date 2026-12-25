--!strict
--[[
	Elemental Energy, as data (Shared/Energy holds the rules). A resource next to the cooldowns, not instead of
	them: abilities cost it, melee hits that land and holding R (charging) give it back, and melee, dashing,
	blocking and the Awakening activation are free so a fighter is never left without a defence.

	Every number is **Provisional**: the project lead's initial values (2026-12-20), never played.
]]

export type EnergyConfig = {
	max: number,
	-- Each new life starts here.
	spawn: number,
	-- Passive regeneration, per second, whenever the fighter is not charging.
	passivePerSecond: number,
	-- Charging gives this per second once its startup is over; passive regeneration stops while charging.
	chargePerSecond: number,
	-- And this much Awakening meter (Shared/Awakening), once the startup is over: the way to an ult without a blow.
	chargeMeterPerSecond: number,
	-- Both come this many times as fast in a land the class is at home in (Config/Homelands).
	homeChargeFactor: number,
	-- From pressing R to the first energy, and from letting go to being able to act.
	chargeStartupSeconds: number,
	chargeRecoverySeconds: number,
	-- The longest a charge is held before it ends by itself (a release that never arrives must not lock a
	-- fighter); longer than filling the bar and the meter from empty takes.
	chargeMaxSeconds: number,
	-- What a light combo hit that lands and does damage gives, by stage (1 up).
	meleeRewards: { number },
	-- Ability costs by ability id. An Awakened form has its base's id, so it costs the same. An ability that is
	-- not listed costs nothing.
	costs: { [string]: number },
}

local EnergyConfig: EnergyConfig = {
	max = 100,
	spawn = 100,
	passivePerSecond = 2,
	chargePerSecond = 15,
	chargeMeterPerSecond = 4,
	homeChargeFactor = 1.5,
	chargeStartupSeconds = 0.35,
	chargeRecoverySeconds = 0.2,
	chargeMaxSeconds = 30, -- an empty Awakening meter takes 25
	meleeRewards = table.freeze({ 2, 2, 2, 4 }),
	costs = table.freeze({
		IgnitionFist = 15,
		CrimsonRush = 20,
		InfernalRoar = 30,
		-- slot for slot the Brawler's prices
		ArcLash = 15,
		SkyboltStep = 20,
		ThunderBell = 30,
		FrostFang = 15,
		GlacialLance = 20,
		ShatterNova = 30,
		DawnCleave = 15,
		SunCharge = 20,
		DaybreakPillar = 30,
	}),
}

return table.freeze(EnergyConfig)
