# Confluence Lighting Readability Preset (Reversible Studio Snippet)

> **Studio-owned only.** `Lighting` is not managed by Rojo. These snippets make **zero** arena geometry changes and snapshot your existing `Lighting`, `Atmosphere`, `BloomEffect`, and `ColorCorrectionEffect` properties into `_G.ConfluenceLightingSnapshot` before applying tweaks so rollback is exact.

## Apply Preset (Run in Studio **Edit Mode** Command Bar)

```lua
local Lighting = game:GetService("Lighting")

-- Snapshot current state once so repeated applies never overwrite the original backup.
if not _G.ConfluenceLightingSnapshot then
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	_G.ConfluenceLightingSnapshot = {
		lighting = {
			ClockTime = Lighting.ClockTime,
			Brightness = Lighting.Brightness,
			ExposureCompensation = Lighting.ExposureCompensation,
			Ambient = Lighting.Ambient,
			OutdoorAmbient = Lighting.OutdoorAmbient,
		},
		atmosphere = atmo and {
			instance = atmo,
			Density = atmo.Density,
			Haze = atmo.Haze,
		} or nil,
		createdAtmosphere = false,
		bloom = bloom and {
			instance = bloom,
			Enabled = bloom.Enabled,
			Intensity = bloom.Intensity,
			Threshold = bloom.Threshold,
		} or nil,
		createdBloom = false,
		cc = cc and {
			instance = cc,
			Enabled = cc.Enabled,
			Contrast = cc.Contrast,
			Saturation = cc.Saturation,
		} or nil,
		createdCC = false,
	}
end

local snap = _G.ConfluenceLightingSnapshot

-- 1) Base sunlit cool-neutral balance (separates orange Fire & cyan Water VFX from Slate/Basalt)
Lighting.ClockTime = 15.0
Lighting.Brightness = 2.25
Lighting.ExposureCompensation = 0.05
Lighting.Ambient = Color3.fromHex("#586375")
Lighting.OutdoorAmbient = Color3.fromHex("#7A8699")

-- 2) Atmosphere depth beyond +/-80 walls without fogging 120x120 core
local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
if not atmo then
	atmo = Instance.new("Atmosphere")
	atmo.Parent = Lighting
	snap.createdAtmosphere = true
end
atmo.Density = 0.18
atmo.Haze = 0.75

-- 3) Controlled Neon bloom
local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
if not bloom then
	bloom = Instance.new("BloomEffect")
	bloom.Parent = Lighting
	snap.createdBloom = true
end
bloom.Enabled = true
bloom.Intensity = 0.30
bloom.Threshold = 1.35

-- 4) Subtle contrast/saturation pop for silhouette reading
local cc = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
if not cc then
	cc = Instance.new("ColorCorrectionEffect")
	cc.Parent = Lighting
	snap.createdCC = true
end
cc.Enabled = true
cc.Contrast = 0.06
cc.Saturation = 0.06

print("[Confluence Lighting] Applied readability preset (snapshot saved in _G.ConfluenceLightingSnapshot).")
```

## Rollback to Original Snapshot (Run in Studio **Edit Mode** Command Bar)

```lua
local Lighting = game:GetService("Lighting")
local snap = _G.ConfluenceLightingSnapshot
assert(snap, "No _G.ConfluenceLightingSnapshot found — nothing to roll back.")

for prop, val in snap.lighting do
	Lighting[prop] = val
end

if snap.createdAtmosphere then
	local a = Lighting:FindFirstChildOfClass("Atmosphere")
	if a then a:Destroy() end
elseif snap.atmosphere and snap.atmosphere.instance.Parent then
	snap.atmosphere.instance.Density = snap.atmosphere.Density
	snap.atmosphere.instance.Haze = snap.atmosphere.Haze
end

if snap.createdBloom then
	local b = Lighting:FindFirstChildOfClass("BloomEffect")
	if b then b:Destroy() end
elseif snap.bloom and snap.bloom.instance.Parent then
	snap.bloom.instance.Enabled = snap.bloom.Enabled
	snap.bloom.instance.Intensity = snap.bloom.Intensity
	snap.bloom.instance.Threshold = snap.bloom.Threshold
end

if snap.createdCC then
	local c = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
	if c then c:Destroy() end
elseif snap.cc and snap.cc.instance.Parent then
	snap.cc.instance.Enabled = snap.cc.Enabled
	snap.cc.instance.Contrast = snap.cc.Contrast
	snap.cc.instance.Saturation = snap.cc.Saturation
end

_G.ConfluenceLightingSnapshot = nil
print("[Confluence Lighting] Rolled back to original snapshot.")
```

## Inferno Brawler VFX Contrast Verification (Checklist)

When testing `InfernoVfx` (`playEmberBurst`, `playBrawlerRush`, `playFlameUpper`) against the applied preset:

- **Warm-vs-cool separation:** Orange `#FF6A1A` / gold `#FFB627` / crimson `#D7263D` silhouettes should pop clearly against Slate `#2D3340`, Basalt `#232832`, and cool-neutral ambient `#586375` / `#7A8699`.
- **Bloom whiteout check:** At `BloomEffect.Intensity = 0.30` and `Threshold = 1.35`, `FlameUpper`'s `#FFF4D6` core should read sharp without blowing out nearby characters or washing out the floor ring.
- **No geometry edits:** If a shadow feels too harsh, adjust `Lighting.ClockTime` (`14.5`–`15.5`) or `Lighting.OutdoorAmbient` rather than modifying arena parts.
- **Rollback safety:** Re-running the Rollback snippet above restores every original `Lighting` property and removes only post-processing instances that the Apply snippet created.
