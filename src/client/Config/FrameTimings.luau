--!strict
--[[
	Client presentation frame-timing reference (60 Hz) for animation, VFX, and SFX alignment.
	Pure module: no Roblox APIs, safe to require under Lune.

	Status: PROVISIONAL. Confirm exact windows against Developer 1's server combat configs once
	T1.3 (light combo), T1.4 (directional dash), and T1.5 (blocking) merge into main.
	Authoritative hit detection and cooldowns always live on the server; never gate damage on
	these client presentation windows.
]]

export type CancelWindow = {
	startsAtFrame: number, -- inclusive frame offset within the phase where cancel begins
	phase: "recovery" | "active" | "none",
	targets: { string },
}

export type TimingSpec = {
	windupFrames: number,
	activeFrames: number, -- nil when duration is held or server-driven (e.g. Block, Stun)
	recoveryFrames: number,
	windupSeconds: number,
	activeSeconds: number,
	recoverySeconds: number,
	activeNote: string?,
	cancel: CancelWindow,
	provisional: boolean,
	reference: string, -- T1.3 / T1.4 / T1.5 / D2-01 reference note
}

local FPS = 60

local function toSeconds(frames: number): number
	return math.floor((frames / FPS) * 1000 + 0.5) / 1000
end

local function makeTiming(
	windup: number,
	active: number,
	recovery: number,
	cancel: CancelWindow,
	reference: string,
	activeNote: string?
): TimingSpec
	table.freeze(cancel.targets)
	table.freeze(cancel)
	return table.freeze({
		windupFrames = windup,
		activeFrames = active,
		recoveryFrames = recovery,
		windupSeconds = toSeconds(windup),
		activeSeconds = toSeconds(active),
		recoverySeconds = toSeconds(recovery),
		activeNote = activeNote,
		cancel = cancel,
		provisional = true,
		reference = reference,
	})
end

local FrameTimings = {}

FrameTimings.FPS = FPS

FrameTimings.ACTIONS = table.freeze({
	-- 4-hit melee combo (provisional pending T1.3 Studio S9 timing confirmation)
	MeleeHit1 = makeTiming(
		6,
		5,
		12,
		{ startsAtFrame = 6, phase = "recovery", targets = { "MeleeHit2", "Dash" } },
		"Provisional — confirm against T1.3 (light combo)"
	),
	MeleeHit2 = makeTiming(
		6,
		5,
		12,
		{ startsAtFrame = 6, phase = "recovery", targets = { "MeleeHit3", "Dash" } },
		"Provisional — confirm against T1.3 (light combo)"
	),
	MeleeHit3 = makeTiming(
		8,
		6,
		14,
		{ startsAtFrame = 8, phase = "recovery", targets = { "MeleeHit4", "Dash" } },
		"Provisional — confirm against T1.3 (light combo)"
	),
	MeleeHit4 = makeTiming(
		12,
		7,
		22,
		{ startsAtFrame = 18, phase = "recovery", targets = { "Dash" } },
		"Provisional — finisher, no combo cancel; confirm against T1.3"
	),

	-- Block (provisional pending T1.5 Studio S11 timing confirmation)
	Block = makeTiming(
		3,
		0,
		8,
		{ startsAtFrame = 0, phase = "active", targets = { "Idle", "Dash" } },
		"Provisional — confirm against T1.5 (blocking)",
		"Held until release or guard break"
	),

	-- Directional dash, 14 studs (provisional pending T1.4 Studio S10 timing confirmation)
	DirectionalDash = makeTiming(
		2,
		15,
		9,
		{ startsAtFrame = 6, phase = "recovery", targets = { "MeleeHit1", "Ability" } },
		"Provisional — 14 st dash; confirm against T1.4 (directional dash)"
	),

	-- The slide (Shared/Config/Slide): left at any moment, and ended by the server's state
	Slide = makeTiming(3, 40, 0, {
		startsAtFrame = 0,
		phase = "none",
		targets = {},
	}, "Provisional — Config/Slide", "Held while the server says Sliding"),

	-- A hard landing turned into a blow (Shared/Config/Landing): it strikes at once and is paid for afterwards
	LandingStrike = makeTiming(
		0,
		8,
		22,
		{ startsAtFrame = 0, phase = "none", targets = {} },
		"Provisional — Config/Landing"
	),

	-- Fire / Inferno Brawler abilities (provisional pending T1.0 / T1.6 sign-off)
	Fire1EmberBurst = makeTiming(
		15,
		30,
		12,
		{ startsAtFrame = 0, phase = "none", targets = {} },
		"Provisional — D2-01 / T1.0; no cancel until Idle",
		"Projectile flight up to 0.50 s max (40 st @ 80 st/s)"
	),
	Fire2BrawlerRush = makeTiming(
		12,
		14,
		16,
		{ startsAtFrame = 12, phase = "recovery", targets = { "MeleeHit1" } },
		"Provisional — Inferno Brawler concept; confirm with Dev 1"
	),
	Fire3FlameUpper = makeTiming(
		14,
		8,
		18,
		{ startsAtFrame = 0, phase = "none", targets = {} },
		"Provisional — Inferno Brawler concept; confirm with Dev 1"
	),

	-- Hit reactions (no player cancel until state clears)
	HitReactLight = makeTiming(
		0,
		12,
		0,
		{ startsAtFrame = 0, phase = "none", targets = {} },
		"Provisional — confirm against T1.3 hitstun"
	),
	HitReactHeavy = makeTiming(
		0,
		20,
		0,
		{ startsAtFrame = 0, phase = "none", targets = {} },
		"Provisional — confirm against T1.3/T1.6 heavy hitstun"
	),
	HitReactStun = makeTiming(
		0,
		0,
		0,
		{ startsAtFrame = 0, phase = "none", targets = {} },
		"Provisional — duration is server-driven (CombatState.Stunned)",
		"Server-driven duration"
	),
})

return table.freeze(FrameTimings)
