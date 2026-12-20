--!strict
--[[
	Pure display math for the optional Inferno Brawler HUD polish overlay (HudPolish).
	Pure module: no Roblox APIs, safe to require under Lune.
	Keeps PR #18's HudModel.luau and HudController.luau contracts completely untouched.
]]

export type DrainState = {
	shownFraction: number, -- trailing yellow/gold bar width (0..1)
	holdRemaining: number, -- pause before trailing bar begins draining
	lastFraction: number, -- last observed health fraction
}

export type CooldownView = {
	fraction: number, -- 0 = ready, 1 = just triggered
	remainingSeconds: number,
	label: string, -- "READY" or "3.4s"
	glint: boolean, -- true briefly right after reaching ready
}

export type StatusBadge = {
	key: string,
	icon: string,
	label: string,
}

local DRAIN_HOLD_SECONDS = 0.28
local DRAIN_RATE_PER_SECOND = 0.65
local GLINT_SECONDS = 0.35

local STATUS_BADGES: { [string]: StatusBadge } = {
	Burning = table.freeze({ key = "Burning", icon = "/!\\", label = "BURNING" }),
	Soaked = table.freeze({ key = "Soaked", icon = "~~~", label = "SOAKED" }),
	Steam = table.freeze({ key = "Steam", icon = "(~)", label = "STEAM" }),
	Stunned = table.freeze({ key = "Stunned", icon = "[!]", label = "STUNNED" }),
	GuardBroken = table.freeze({ key = "GuardBroken", icon = "[X]", label = "BROKEN" }),
}
table.freeze(STATUS_BADGES)

local HudPolishModel = {}

HudPolishModel.DRAIN_HOLD_SECONDS = DRAIN_HOLD_SECONDS
HudPolishModel.GLINT_SECONDS = GLINT_SECONDS

function HudPolishModel.newDrain(initialFraction: number): DrainState
	local clamped = math.clamp(initialFraction, 0, 1)
	return {
		shownFraction = clamped,
		holdRemaining = 0,
		lastFraction = clamped,
	}
end

-- Advance the trailing damage-drain bar toward targetFraction over dt seconds.
function HudPolishModel.stepDrain(state: DrainState, targetFraction: number, dt: number): DrainState
	local target = math.clamp(targetFraction, 0, 1)
	local deltaTime = math.max(0, dt)
	local shown = state.shownFraction
	local hold = state.holdRemaining

	if target < state.lastFraction then
		-- Damage landed: hold trailing bar at previous width briefly before draining.
		shown = math.max(shown, state.lastFraction)
		hold = DRAIN_HOLD_SECONDS
	elseif target > shown then
		-- Healed or respawned: snap trailing bar up immediately so it never lags behind.
		shown = target
		hold = 0
	end

	if target < shown then
		if hold > 0 then
			hold = math.max(0, hold - deltaTime)
		else
			shown = math.max(target, shown - DRAIN_RATE_PER_SECOND * deltaTime)
		end
	end

	return {
		shownFraction = shown,
		holdRemaining = hold,
		lastFraction = target,
	}
end

-- Compute cooldown sweep fraction (0..1), label text, and readiness glint state.
function HudPolishModel.cooldownView(
	remainingSeconds: number,
	totalSeconds: number,
	justReadyElapsed: number?
): CooldownView
	local remaining = math.max(0, remainingSeconds)
	local total = math.max(0.001, totalSeconds)
	if remaining <= 0 then
		local glint = justReadyElapsed ~= nil
			and justReadyElapsed >= 0
			and justReadyElapsed <= GLINT_SECONDS
		return {
			fraction = 0,
			remainingSeconds = 0,
			label = "READY",
			glint = glint,
		}
	end
	return {
		fraction = math.clamp(remaining / total, 0, 1),
		remainingSeconds = remaining,
		label = string.format("%.1fs", remaining),
		glint = false,
	}
end

-- Returns a subtle 0..1 pulse value for low-HP border feedback.
function HudPolishModel.lowHealthPulse(elapsedSeconds: number, isLow: boolean): number
	if not isLow then
		return 0
	end
	return 0.5 + 0.5 * math.sin(elapsedSeconds * math.pi * 3.0)
end

function HudPolishModel.statusBadge(statusKey: string): StatusBadge?
	return STATUS_BADGES[statusKey]
end

return table.freeze(HudPolishModel)
