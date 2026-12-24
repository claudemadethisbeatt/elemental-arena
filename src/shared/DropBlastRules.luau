--!strict
--[[
	Pure rules for the drop-in blast: during the sky-drop dive, or for a moment after landing, a click or tap
	makes the dropper release a shockwave that damages and shoves everything near them. The client only asks;
	the server decides with these rules from ITS OWN view of the drop (never from the request). PROVISIONAL tuning.

	canFire   is the drop in its blast window, has this drop already blasted, is the cooldown up
	RADIUS, DAMAGE   the same at every level: a level never makes a blow bigger or harder, only its looks
	pick      who stands inside the radius, nearest first, with the direction away from the blast
]]

local PlayerLevel = require("./PlayerLevel")

export type Candidate = { id: any, x: number, y: number, z: number }

export type Hit = {
	id: any,
	distance: number,
	dirX: number, -- unit horizontal direction away from the blast
	dirZ: number,
	strength: number, -- 0.5..1, weaker at the edge
}

export type ImpactProfile = {
	level: number,
	rings: number, -- shock rings (1-3)
	ringScale: number, -- outermost ring diameter, in blast radii
	scorchScale: number, -- scorch / crater disc diameter, in blast radii
	crackScale: number, -- main ground crack scale
	branches: number, -- extra branching cracks
	chunks: number, -- floor chunks thrown (the FX caps live chunks at 36)
	sparks: number, -- spark particles
	flash: number, -- light flash brightness
	fovKick: number, -- CameraFx.impact weight (the camera model clamps it to 2)
	shakeIntensity: number, -- 0..1.5 camera trauma per pulse at the landing spot
	shakeSeconds: number, -- how long the rolling shake lasts
	shakeRadius: number, -- studs: nobody further away feels anything
	pillarHeight: number, -- studs: the energy / ember column rising from the landing point
	pillarWidth: number, -- studs: its base diameter
	pillarSeconds: number, -- how long it takes to collapse and fade
	debrisReach: number, -- multiplier on how far and how fast the floor chunks are thrown
	aftershock: number, -- 0 = none, 1 = full rolling aftershock pulse
	aftershockDelay: number, -- seconds after landing
}

local DropBlastRules = {}

DropBlastRules.WINDOW_SECONDS = 2.2 -- after touchdown the blast stays available this long
DropBlastRules.COOLDOWN_SECONDS = 3
DropBlastRules.RADIUS = 16
DropBlastRules.DAMAGE = 10
DropBlastRules.MAX_TARGETS = 8

DropBlastRules.AFTERSHOCK_DELAY_SECONDS = 0.16 -- a real earthquake's second jolt, not a delayed afterthought
DropBlastRules.ROLL_PULSE_SECONDS = 0.22 -- one rumble every 0.22 s while the shake lasts

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- True while the drop is "active": diving, or inside the short window after touchdown. The blast is allowed
-- here and a stray M1 punch is not.
function DropBlastRules.inWindow(state: unknown, landedAt: unknown, now: unknown): boolean
	if state == "Diving" then
		return true
	end
	if state ~= "Landed" or not isFinite(landedAt) or not isFinite(now) then
		return false
	end
	local since = (now :: number) - (landedAt :: number)
	return since >= 0 and since <= DropBlastRules.WINDOW_SECONDS
end

-- state/seq/landedAt: the character's SpawnDropState / SpawnDropSeq / SpawnDropLandedAt as the SERVER sees them;
-- now: server time; lastToken/lastAt: this player's previous blast (nil if none).
function DropBlastRules.canFire(
	state: unknown,
	seq: unknown,
	landedAt: unknown,
	now: number,
	lastToken: number?,
	lastAt: number?
): (boolean, string)
	if not isFinite(seq) or not isFinite(now) then
		return false, "no drop"
	end
	if not DropBlastRules.inWindow(state, landedAt, now) then
		return false, "not in the drop window"
	end
	if lastToken == seq then
		return false, "already blasted"
	end
	if lastAt ~= nil and now - lastAt < DropBlastRules.COOLDOWN_SECONDS then
		return false, "cooldown"
	end
	return true, "ok"
end

local DOMAIN_LEVEL = 250
local CROWN = 1.15 -- how much bigger the look is at CROWN_LEVEL than at Lv 250
-- It is finished there. The levels beyond show in what is worn and done, not in how much of the screen a landing fills.
local CROWN_LEVEL = 500

-- A look that is `atOne` at Lv 1, `atHundred` at Lv 100, `atDomain` at Lv 250 and a little more at Lv 500, straight
-- lines between, so every impact effect grows smoothly and never shrinks as the player levels.
local function anchored(level: number, atOne: number, atHundred: number, atDomain: number): number
	if level <= 100 then
		return atOne + (atHundred - atOne) * (level - 1) / 99
	elseif level <= DOMAIN_LEVEL then
		return atHundred + (atDomain - atHundred) * (level - 100) / (DOMAIN_LEVEL - 100)
	end
	local beyond = math.min(1, (level - DOMAIN_LEVEL) / (CROWN_LEVEL - DOMAIN_LEVEL))
	return atDomain * (1 + (CROWN - 1) * beyond)
end

local function whole(value: number): number
	return math.floor(value + 0.5)
end

-- Everything the landing impact needs to look and feel right for a level, from a subtle tremor at Lv 1 through a
-- heavy slam at Lv 100 to a full earthquake from Lv 250 on. Levels are clamped to 1..MAX; junk is Lv 1. Looks only.
function DropBlastRules.impactProfile(level: unknown): ImpactProfile
	local lv = PlayerLevel.clamp(level)
	return {
		level = lv,
		rings = whole(anchored(lv, 1, 2, 3)),
		ringScale = anchored(lv, 1.4, 2.2, 3.4),
		scorchScale = anchored(lv, 0.6, 1.5, 3.2),
		crackScale = anchored(lv, 0.35, 0.9, 1.8),
		branches = whole(anchored(lv, 0, 1, 4)),
		chunks = whole(anchored(lv, 3, 8, 14)),
		sparks = whole(anchored(lv, 14, 45, 90)),
		flash = anchored(lv, 2, 6, 14),
		fovKick = anchored(lv, 0.5, 1.3, 2.0),
		shakeIntensity = anchored(lv, 0.2, 0.55, 1.25),
		shakeSeconds = anchored(lv, 0.35, 0.8, 3.0),
		shakeRadius = anchored(lv, 25, 60, 125),
		pillarHeight = anchored(lv, 14, 45, 120),
		pillarWidth = anchored(lv, 2.5, 6, 12),
		pillarSeconds = math.min(1, anchored(lv, 0.3, 0.6, 1.0)),
		debrisReach = anchored(lv, 0.8, 1.0, 1.5),
		aftershock = math.min(1, anchored(lv, 0, 0, 1)),
		aftershockDelay = DropBlastRules.AFTERSHOCK_DELAY_SECONDS,
	}
end

-- Camera shake someone `distance` studs from the landing feels: full at the spot, fading smoothly to nothing
-- at the profile's shake radius, nothing for junk distances.
function DropBlastRules.shakeStrength(profile: ImpactProfile, distance: number): number
	if not isFinite(distance) or distance < 0 or distance >= profile.shakeRadius then
		return 0
	end
	return profile.shakeIntensity * (1 - distance / profile.shakeRadius) ^ 1.5
end

function DropBlastRules.pick(
	origin: { x: number, y: number, z: number },
	radius: number,
	candidates: { Candidate }
): { Hit }
	local hits: { Hit } = {}
	if not isFinite(radius) or radius <= 0 then
		return hits
	end
	for _, c in candidates do
		if isFinite(c.x) and isFinite(c.y) and isFinite(c.z) then
			local dx, dz = c.x - origin.x, c.z - origin.z
			local flat = math.sqrt(dx * dx + dz * dz)
			local distance = math.sqrt(flat * flat + (c.y - origin.y) ^ 2)
			if distance <= radius then
				local dirX, dirZ = 0, 1 -- standing exactly on the blast: shove along +Z
				if flat > 1e-3 then
					dirX, dirZ = dx / flat, dz / flat
				end
				table.insert(hits, {
					id = c.id,
					distance = distance,
					dirX = dirX,
					dirZ = dirZ,
					strength = 1 - 0.5 * distance / radius,
				})
			end
		end
	end
	table.sort(hits, function(a, b)
		return a.distance < b.distance
	end)
	while #hits > DropBlastRules.MAX_TARGETS do
		table.remove(hits)
	end
	return hits
end

return DropBlastRules
