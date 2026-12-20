--!strict
--[[
	The light attack combo: data only. Every number is Temporary (docs/DECISIONS.md D-019 style):
	nobody has playtested them, and balance is decided by playtests, not by this file.

	One stage is one swing. Times are seconds from the moment the stage starts:
	  startupSeconds    until the hit is evaluated (once per stage; see Shared/Hit)
	  activeSeconds     the swing's remaining Attacking time after that moment
	  recoverySeconds   Recovering time after the swing; a continuation skips it
	The next stage can start once the swing ends, and continues the combo for continueWindowSeconds after
	that. A request in the last bufferSeconds of a swing is held and starts when the swing ends. After
	the final stage, and its recovery, the fighter cannot start a new combo for finalCooldownSeconds.
	The hit volume is a wedge in front of the attacker: range studs, halfAngleDegrees to each side, and
	heightStuds up or down, measured root to root. At most maxTargets are hit, nearest first.
]]

export type Stage = {
	damage: number,
	startupSeconds: number,
	activeSeconds: number,
	recoverySeconds: number,
	-- The target is stunned for this long by the hit; 0 for none.
	stunSeconds: number,
	range: number,
	halfAngleDegrees: number,
	heightStuds: number,
	-- A key of Config/Statuses the hit applies, as an ability's would (a flame strike sets Burning); nil for none.
	status: string?,
}

export type LightComboConfig = {
	stages: { Stage },
	continueWindowSeconds: number,
	bufferSeconds: number,
	maxTargets: number,
	finalCooldownSeconds: number,
}

local function stage(values: Stage): Stage
	return table.freeze(values)
end

local LightComboConfig: LightComboConfig = {
	stages = table.freeze({
		stage({
			damage = 6,
			startupSeconds = 0.10,
			activeSeconds = 0.15,
			recoverySeconds = 0.30,
			stunSeconds = 0,
			range = 6.5,
			halfAngleDegrees = 55,
			heightStuds = 5,
		}),
		stage({
			damage = 6,
			startupSeconds = 0.10,
			activeSeconds = 0.15,
			recoverySeconds = 0.30,
			stunSeconds = 0,
			range = 6.5,
			halfAngleDegrees = 55,
			heightStuds = 5,
		}),
		stage({
			damage = 7,
			startupSeconds = 0.12,
			activeSeconds = 0.18,
			recoverySeconds = 0.35,
			stunSeconds = 0,
			range = 7,
			halfAngleDegrees = 60,
			heightStuds = 5,
		}),
		-- The final hit: heavier, a longer recovery, and it stuns.
		stage({
			damage = 10,
			startupSeconds = 0.16,
			activeSeconds = 0.24,
			recoverySeconds = 0.60,
			stunSeconds = 0.5,
			range = 7.5,
			halfAngleDegrees = 65,
			heightStuds = 5,
			status = "Burning", -- the Inferno Brawler's flame finisher (D-022)
		}),
	}),
	continueWindowSeconds = 0.5,
	bufferSeconds = 0.2,
	maxTargets = 3,
	finalCooldownSeconds = 0.4,
}

return table.freeze(LightComboConfig)
