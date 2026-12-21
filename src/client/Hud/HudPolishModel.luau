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

export type DockPlacement = {
	anchorY: number,
	scaleY: number,
	offsetY: number,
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
HudPolishModel.DRAIN_RATE_PER_SECOND = DRAIN_RATE_PER_SECOND
HudPolishModel.GLINT_SECONDS = GLINT_SECONDS

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function clamp01(value: unknown, fallback: number): number
	if not isFinite(value) then
		return fallback
	end
	return math.clamp(value :: number, 0, 1)
end

function HudPolishModel.newDrain(initialFraction: number): DrainState
	local clamped = clamp01(initialFraction, 0)
	return {
		shownFraction = clamped,
		holdRemaining = 0,
		lastFraction = clamped,
	}
end

-- Advance the trailing damage-drain bar toward targetFraction over dt seconds.
-- Handles 0 HP, overheal (>1), rapid multi-hit combos, and NaN/inf inputs safely.
function HudPolishModel.stepDrain(state: DrainState, targetFraction: number, dt: number): DrainState
	local target = clamp01(targetFraction, state.lastFraction)
	local deltaTime = if isFinite(dt) then math.max(0, dt) else 0
	local shown = clamp01(state.shownFraction, target)
	local hold = if isFinite(state.holdRemaining) then math.max(0, state.holdRemaining) else 0

	if target < state.lastFraction then
		-- Damage landed (including rapid multi-hit): hold trailing bar at highest shown/prior width.
		shown = math.max(shown, clamp01(state.lastFraction, target))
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

-- Short cooldowns keep a decimal; long (heavy ult) cooldowns read as whole seconds, then M:SS, so
-- the label always fits the small cooldown ring.
function HudPolishModel.cooldownLabel(remainingSeconds: number): string
	local r = if isFinite(remainingSeconds) then math.max(0, remainingSeconds) else 0
	if r < 10 then
		return string.format("%.1fs", r)
	elseif r < 60 then
		return string.format("%ds", math.ceil(r))
	end
	local whole = math.ceil(r)
	return string.format("%d:%02d", whole // 60, whole % 60)
end

-- Compute cooldown sweep fraction (0..1), label text, and readiness glint state.
function HudPolishModel.cooldownView(
	remainingSeconds: number,
	totalSeconds: number,
	justReadyElapsed: number?
): CooldownView
	local remaining = if isFinite(remainingSeconds) then math.max(0, remainingSeconds) else 0
	local total = if isFinite(totalSeconds) then math.max(0.001, totalSeconds) else 1
	if remaining <= 0 then
		local glint = justReadyElapsed ~= nil
			and isFinite(justReadyElapsed)
			and (justReadyElapsed :: number) >= 0
			and (justReadyElapsed :: number) <= GLINT_SECONDS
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
		label = HudPolishModel.cooldownLabel(remaining),
		glint = false,
	}
end

-- Returns a subtle 0..1 pulse value for low-HP border feedback.
function HudPolishModel.lowHealthPulse(elapsedSeconds: number, isLow: boolean): number
	if not isLow or not isFinite(elapsedSeconds) then
		return 0
	end
	return math.clamp(0.5 + 0.5 * math.sin(elapsedSeconds * math.pi * 3.0), 0, 1)
end

-- Desktop bottom-center (clusterAnchorY >= 0.5) places dock above Cluster (Y = -6).
-- Mobile touch top-left (clusterAnchorY < 0.5) flips dock below Cluster (Y = 1, +6) so 300px/320px
-- portrait viewports never clip the slots off the top edge of the screen.
function HudPolishModel.dockPlacement(clusterAnchorY: unknown): DockPlacement
	local ay = if isFinite(clusterAnchorY) then clusterAnchorY :: number else 1
	if ay < 0.5 then
		return { anchorY = 0, scaleY = 1, offsetY = 6 }
	end
	return { anchorY = 1, scaleY = 0, offsetY = -6 }
end

function HudPolishModel.statusBadge(statusKey: string): StatusBadge?
	if type(statusKey) ~= "string" then
		return nil
	end
	return STATUS_BADGES[statusKey]
end

return table.freeze(HudPolishModel)
