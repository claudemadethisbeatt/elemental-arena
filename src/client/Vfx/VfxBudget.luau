--!strict
--[[
	Pure effect-cap, light-cap, part-budget, and owner-teardown tracker backing InfernoVfx.
	Zero Roblox APIs, so Lune unit-tests MAX_ACTIVE_EFFECTS FIFO eviction, MAX_ACTIVE_LIGHTS
	release accounting, per-effect part caps, owner cleanup, and parameter clamping directly.
]]

local AssetManifest = require("../Config/AssetManifest")
local VfxConfig = require("./VfxConfig")

export type EffectSlot = {
	id: number,
	silhouette: string,
	ownerKey: unknown,
	hasLight: boolean,
	partCount: number,
	partLimit: number,
}

export type AcquireSlotResult = {
	slot: EffectSlot,
	evictedId: number?,
}

export type Tracker = {
	nextId: number,
	active: { EffectSlot },
	activeLights: number,
	assetOverrides: { [string]: string },
}

local VfxBudget = {}

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function VfxBudget.new(): Tracker
	return {
		nextId = 1,
		active = {},
		activeLights = 0,
		assetOverrides = {},
	}
end

local function removeAt(tracker: Tracker, index: number): EffectSlot
	local removed = table.remove(tracker.active, index) :: EffectSlot
	if removed.hasLight then
		tracker.activeLights = math.max(0, tracker.activeLights - 1)
		removed.hasLight = false
	end
	return removed
end

function VfxBudget.acquire(
	tracker: Tracker,
	silhouette: string,
	ownerKey: unknown,
	wantsLight: boolean,
	specMaxParts: number?
): AcquireSlotResult
	local evictedId: number? = nil
	if #tracker.active >= VfxConfig.MAX_ACTIVE_EFFECTS then
		local evicted = removeAt(tracker, 1)
		evictedId = evicted.id
	end

	local allowLight = wantsLight and tracker.activeLights < VfxConfig.MAX_ACTIVE_LIGHTS
	if allowLight then
		tracker.activeLights += 1
	end

	local rawLimit = specMaxParts or VfxConfig.MAX_PARTS_PER_EFFECT
	local partLimit = math.clamp(rawLimit, 1, VfxConfig.MAX_PARTS_PER_EFFECT)

	local id = tracker.nextId
	tracker.nextId += 1
	local slot: EffectSlot = {
		id = id,
		silhouette = silhouette,
		ownerKey = ownerKey,
		hasLight = allowLight,
		partCount = 0,
		partLimit = partLimit,
	}
	table.insert(tracker.active, slot)
	return {
		slot = slot,
		evictedId = evictedId,
	}
end

-- Claims one BasePart from the effect's part budget. Returns false if the cap is reached.
function VfxBudget.tryClaimPart(slot: EffectSlot): boolean
	if slot.partCount >= slot.partLimit then
		return false
	end
	slot.partCount += 1
	return true
end

function VfxBudget.release(tracker: Tracker, id: number): boolean
	for i, slot in tracker.active do
		if slot.id == id then
			removeAt(tracker, i)
			return true
		end
	end
	return false
end

-- Removes all slots belonging to ownerKey (nil ownerKey removes nothing) and returns evicted IDs.
function VfxBudget.clearOwner(tracker: Tracker, ownerKey: unknown): { number }
	local removedIds: { number } = {}
	if ownerKey == nil then
		return removedIds
	end
	for i = #tracker.active, 1, -1 do
		if tracker.active[i].ownerKey == ownerKey then
			local slot = removeAt(tracker, i)
			table.insert(removedIds, slot.id)
		end
	end
	return removedIds
end

function VfxBudget.clearAll(tracker: Tracker): { number }
	local removedIds: { number } = {}
	while #tracker.active > 0 do
		local slot = removeAt(tracker, #tracker.active)
		table.insert(removedIds, slot.id)
	end
	tracker.activeLights = 0
	return removedIds
end

function VfxBudget.counts(tracker: Tracker): (number, number)
	return #tracker.active, tracker.activeLights
end

function VfxBudget.clampRange(range: unknown, defaultStuds: number): number
	if not isFinite(range) then
		return defaultStuds
	end
	return math.clamp(range :: number, 4, 120)
end

function VfxBudget.clampRadius(radius: unknown, defaultStuds: number): number
	if not isFinite(radius) then
		return defaultStuds
	end
	return math.clamp(radius :: number, 2, 30)
end

-- Clamps melee combo stage to an integer in [1, 4], defaulting to 1 on nil/NaN/non-number.
function VfxBudget.clampComboStage(stage: unknown): number
	if not isFinite(stage) then
		return 1
	end
	return math.clamp(math.floor((stage :: number) + 0.5), 1, 4)
end

function VfxBudget.resolveAsset(tracker: Tracker, key: string): string
	local override = tracker.assetOverrides[key]
	if override ~= nil then
		return override
	end
	local defaultVal = VfxConfig.ASSETS[key]
	return defaultVal or ""
end

function VfxBudget.applyManifest(
	tracker: Tracker,
	manifest: { [string]: unknown }
): (number, { string })
	local applied = 0
	local rejected: { string } = {}
	for key, rawId in manifest do
		if VfxConfig.ASSETS[key] ~= nil and AssetManifest.isValidAssetId(rawId) then
			tracker.assetOverrides[key] = rawId :: string
			applied += 1
		else
			table.insert(rejected, tostring(key))
		end
	end
	table.sort(rejected)
	return applied, rejected
end

return table.freeze(VfxBudget)
