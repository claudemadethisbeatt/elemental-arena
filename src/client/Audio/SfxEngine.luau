--!strict
--[[
	Pure voice-allocation, priority-eviction, ducking, jitter-clamping, and same-frame dedupe
	engine backing SfxController.
	Zero Roblox APIs and clock-injected (`now`), so Lune unit-tests voice caps, lowest-priority
	+ oldest-FIFO eviction, ducking bounds, missing-ID silence, reported-pool picks, and dedupe directly.

	A full house never silences a louder sound for a quieter one: a cue whose priority is below every voice
	playing is the one that is skipped ("voice_cap"); an equal or higher one takes the lowest, oldest slot.
]]

local AssetManifest = require("../Config/AssetManifest")
local SfxConfig = require("./SfxConfig")

export type SkipReason = "unknown_key" | "missing_id" | "deduped" | "voice_cap"

export type VoiceRecord = {
	id: number,
	key: string,
	baseVolume: number,
	effectiveVolume: number,
	pitch: number,
	priority: number,
	startedAt: number,
}

export type AcquireResult = {
	accepted: boolean,
	reason: SkipReason?,
	voice: VoiceRecord?,
	soundId: string,
	maxDistance: number?,
	evictedVoiceId: number?,
	-- Fade the sound out after this long (a shortened stand-in). nil plays it to its end.
	trimMs: number?,
}

-- What one play changes about its cue: a footstep on wood, a distant crack. Multipliers; 1 changes nothing.
export type Shape = { pitch: number?, volume: number? }

export type Engine = {
	nextId: number,
	voices: { VoiceRecord },
	duckPriority: number,
	duckFactor: number,
	duckUntil: number,
	lastPlayedAt: { [string]: number },
	overrides: { [string]: string },
	at: number,
}

local MIN_DUCK_FACTOR = 0.10
local MIN_PITCH = 0.25
local MAX_PITCH = 4.00

local SfxEngine = {}

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- A usable multiplier, or 1.
local function scaleOf(value: unknown): number
	return if isFinite(value) then math.clamp(value :: number, 0, 4) else 1
end

function SfxEngine.new(): Engine
	return {
		nextId = 1,
		voices = {},
		duckPriority = 0,
		duckFactor = 1,
		duckUntil = 0,
		lastPlayedAt = {},
		overrides = {},
		at = 0,
	}
end

function SfxEngine.effectiveDuckFor(engine: Engine, priority: number, now: number): number
	if now < engine.duckUntil and priority < engine.duckPriority then
		return engine.duckFactor
	end
	return 1
end

local function refreshVolumes(engine: Engine)
	for _, v in engine.voices do
		v.effectiveVolume = v.baseVolume * SfxEngine.effectiveDuckFor(engine, v.priority, engine.at)
	end
end

-- The id `key` plays. A bound override wins, then the cue's own SoundId, then a pick from the cue's reported
-- pool (SfxConfig.POOLS): `unitRoll` chooses primary or alternate and `unitPick` which alternate, both in
-- [0, 1) and the primary when absent. The pick is returned, never stored, so a sound already playing keeps
-- the id it started with. "" is silence. The second result is the pool the id came from, whose shaping applies.
function SfxEngine.resolveSoundId(
	engine: Engine,
	key: string,
	unitRoll: number?,
	unitPick: number?
): (string, SfxConfig.Pool?)
	local override = engine.overrides[key]
	if override ~= nil then
		return override, nil
	end
	local entry = SfxConfig.SOUNDS[key]
	if not entry then
		return "", nil
	end
	if entry.soundId ~= "" then
		return entry.soundId, nil
	end
	local poolDef = SfxConfig.POOLS[key]
	if not poolDef then
		return "", nil
	end
	return SfxConfig.pickFromPool(
		poolDef,
		if isFinite(unitRoll) then unitRoll :: number else 0,
		if isFinite(unitPick) then unitPick :: number else 0
	),
		poolDef
end

-- Request a voice slot. `unitVolJitter` and `unitPitchJitter` are normalized in [-1, 1].
function SfxEngine.acquire(
	engine: Engine,
	key: string,
	now: number,
	unitVolJitter: number?,
	unitPitchJitter: number?,
	unitPoolRoll: number?,
	unitPoolPick: number?,
	shape: Shape?
): AcquireResult
	if isFinite(now) and now > engine.at then
		engine.at = now
	end

	local entry = SfxConfig.SOUNDS[key]
	if not entry then
		return {
			accepted = false,
			reason = "unknown_key",
			voice = nil,
			soundId = "",
			maxDistance = nil,
			evictedVoiceId = nil,
		}
	end

	local soundId, pool = SfxEngine.resolveSoundId(engine, key, unitPoolRoll, unitPoolPick)
	if type(soundId) ~= "string" or soundId == "" then
		return {
			accepted = false,
			reason = "missing_id",
			voice = nil,
			soundId = "",
			maxDistance = nil,
			evictedVoiceId = nil,
		}
	end

	local lastAt = engine.lastPlayedAt[key]
	local dedupeWindow = entry.dedupeWindow or SfxConfig.DEDUPE_WINDOW_SECONDS
	if lastAt ~= nil and (engine.at - lastAt) < dedupeWindow then
		return {
			accepted = false,
			reason = "deduped",
			voice = nil,
			soundId = soundId,
			maxDistance = entry.maxDistance,
			evictedVoiceId = nil,
		}
	end

	local evictedId: number? = nil
	if #engine.voices >= SfxConfig.MAX_ACTIVE_VOICES then
		local lowestIndex = 1
		local lowest = engine.voices[1]
		for i = 2, #engine.voices do
			local candidate = engine.voices[i]
			if
				candidate.priority < lowest.priority
				or (
					candidate.priority == lowest.priority
					and candidate.startedAt < lowest.startedAt
				)
			then
				lowestIndex = i
				lowest = candidate
			end
		end
		if entry.priority < lowest.priority then
			return {
				accepted = false,
				reason = "voice_cap",
				voice = nil,
				soundId = soundId,
				maxDistance = entry.maxDistance,
				evictedVoiceId = nil,
			}
		end
		evictedId = lowest.id
		table.remove(engine.voices, lowestIndex)
	end

	local uVol = if isFinite(unitVolJitter) then math.clamp(unitVolJitter :: number, -1, 1) else 0
	local uPitch = if isFinite(unitPitchJitter)
		then math.clamp(unitPitchJitter :: number, -1, 1)
		else 0

	local shapedVolume = (if pool then pool.volumeScale else 1) * scaleOf(shape and shape.volume)
	local shapedPitch = (if pool then pool.pitchScale else 1) * scaleOf(shape and shape.pitch)
	local ceiling = if entry.voiceGroup == "UI" then SfxConfig.UI_MAX_PITCH else MAX_PITCH
	local baseVolume = math.clamp((entry.volume + entry.volumeJitter * uVol) * shapedVolume, 0, 1)
	local pitch =
		math.clamp((entry.pitch + entry.pitchJitter * uPitch) * shapedPitch, MIN_PITCH, ceiling)

	if entry.duckFactor ~= nil then
		local duration = entry.duckSeconds or SfxConfig.DEFAULT_DUCK_SECONDS
		if duration > 0 and entry.duckFactor < 1 then
			if engine.at >= engine.duckUntil or entry.priority >= engine.duckPriority then
				engine.duckPriority = entry.priority
				engine.duckFactor = math.clamp(entry.duckFactor, MIN_DUCK_FACTOR, 1)
				engine.duckUntil = engine.at + duration
			end
		end
	end

	local id = engine.nextId
	engine.nextId += 1
	engine.lastPlayedAt[key] = engine.at

	local record: VoiceRecord = {
		id = id,
		key = key,
		baseVolume = baseVolume,
		effectiveVolume = baseVolume
			* SfxEngine.effectiveDuckFor(engine, entry.priority, engine.at),
		pitch = pitch,
		priority = entry.priority,
		startedAt = engine.at,
	}
	table.insert(engine.voices, record)
	refreshVolumes(engine)

	return {
		accepted = true,
		reason = nil,
		voice = record,
		soundId = soundId,
		maxDistance = entry.maxDistance,
		evictedVoiceId = evictedId,
		trimMs = if pool then pool.trimMs else nil,
	}
end

function SfxEngine.release(engine: Engine, voiceId: number): boolean
	for i, v in engine.voices do
		if v.id == voiceId then
			table.remove(engine.voices, i)
			return true
		end
	end
	return false
end

function SfxEngine.step(engine: Engine, now: number)
	if isFinite(now) and now > engine.at then
		engine.at = now
	end
	refreshVolumes(engine)
end

function SfxEngine.reset(engine: Engine)
	table.clear(engine.voices)
	table.clear(engine.lastPlayedAt)
	engine.duckPriority = 0
	engine.duckFactor = 1
	engine.duckUntil = 0
end

-- Bulk-binds { [sfxKey]: "rbxassetid://..." | "" } overrides. Rejects unknown keys or fake IDs.
function SfxEngine.applyManifest(
	engine: Engine,
	manifest: { [string]: unknown }
): (number, { string })
	local applied = 0
	local rejected: { string } = {}
	for key, rawId in manifest do
		if SfxConfig.SOUNDS[key] ~= nil and AssetManifest.isValidAssetId(rawId) then
			engine.overrides[key] = rawId :: string
			applied += 1
		else
			table.insert(rejected, tostring(key))
		end
	end
	table.sort(rejected)
	return applied, rejected
end

return table.freeze(SfxEngine)
