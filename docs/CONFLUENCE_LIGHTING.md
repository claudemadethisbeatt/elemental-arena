# Confluence Lighting Readability Preset (Reversible Studio Snippet)

> **Studio-owned only.** `Lighting` is not managed by Rojo. These snippets make **zero** arena geometry changes and snapshot your existing `Lighting`, `Atmosphere`, `BloomEffect`, and `ColorCorrectionEffect` properties into `_G.ConfluenceLightingSnapshot` before applying tweaks. Any newly created post-effect is tracked by direct instance reference so rollback never destroys unrelated effects.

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
		createdAtmosphere = nil,
		bloom = bloom and {
			instance = bloom,
			Enabled = bloom.Enabled,
			Intensity = bloom.Intensity,
			Threshold = bloom.Threshold,
		} or nil,
		createdBloom = nil,
		cc = cc and {
			instance = cc,
			Enabled = cc.Enabled,
			Contrast = cc.Contrast,
			Saturation = cc.Saturation,
		} or nil,
		createdCC = nil,
	}
end

local snap = _G.ConfluenceLightingSnapshot

-- 1) Base sunlit cool-neutral balance (separates warm Fire & cyan Water VFX from Slate/Basalt)
Lighting.ClockTime = 15.0
Lighting.Brightness = 2.25
Lighting.ExposureCompensation = 0.05
Lighting.Ambient = Color3.fromHex("#586375")
Lighting.OutdoorAmbient = Color3.fromHex("#7A8699")

-- 2) Atmosphere depth beyond +/-80 walls without fogging 120x120 core
local atmo = (snap.atmosphere and snap.atmosphere.instance.Parent and snap.atmosphere.instance)
	or snap.createdAtmosphere
if not (atmo and atmo.Parent) then
	atmo = Instance.new("Atmosphere")
	atmo.Name = "ConfluenceAtmosphere"
	atmo.Parent = Lighting
	snap.createdAtmosphere = atmo
end
atmo.Density = 0.18
atmo.Haze = 0.75

-- 3) Controlled warm ember bloom (keeps white-hot cores sharp without whiteout)
local bloom = (snap.bloom and snap.bloom.instance.Parent and snap.bloom.instance)
	or snap.createdBloom
if not (bloom and bloom.Parent) then
	bloom = Instance.new("BloomEffect")
	bloom.Name = "ConfluenceBloom"
	bloom.Parent = Lighting
	snap.createdBloom = bloom
end
bloom.Enabled = true
bloom.Intensity = 0.30
bloom.Threshold = 1.35

-- 4) Subtle contrast/saturation pop for martial silhouette reading
local cc = (snap.cc and snap.cc.instance.Parent and snap.cc.instance)
	or snap.createdCC
if not (cc and cc.Parent) then
	cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "ConfluenceColorCorrection"
	cc.Parent = Lighting
	snap.createdCC = cc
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

if snap.createdAtmosphere and snap.createdAtmosphere.Parent then
	snap.createdAtmosphere:Destroy()
elseif snap.atmosphere and snap.atmosphere.instance.Parent then
	snap.atmosphere.instance.Density = snap.atmosphere.Density
	snap.atmosphere.instance.Haze = snap.atmosphere.Haze
end

if snap.createdBloom and snap.createdBloom.Parent then
	snap.createdBloom:Destroy()
elseif snap.bloom and snap.bloom.instance.Parent then
	snap.bloom.instance.Enabled = snap.bloom.Enabled
	snap.bloom.instance.Intensity = snap.bloom.Intensity
	snap.bloom.instance.Threshold = snap.bloom.Threshold
end

if snap.createdCC and snap.createdCC.Parent then
	snap.createdCC:Destroy()
elseif snap.cc and snap.cc.instance.Parent then
	snap.cc.instance.Enabled = snap.cc.Enabled
	snap.cc.instance.Contrast = snap.cc.Contrast
	snap.cc.instance.Saturation = snap.cc.Saturation
end

_G.ConfluenceLightingSnapshot = nil
print("[Confluence Lighting] Rolled back to original snapshot.")
```

## The rich moods (`100% computer`, and a third of the way on Ultra; D-035)

The preset above stays the base of every biome on Low, Medium and High. `Biomes.LIST[name].rich` is the same place an hour later in
the day, inside bounds of its own (`Biomes.LIMITS.rich`, checked for every biome in every weather by `tests/Fidelity.spec`):

| | Plain | Rich |
|---|---|---|
| Clock | 14.5 to 15.5 | 15.9 to 16.4 (long shadows; still half an hour from one biome to the next) |
| Bloom | 0.30 at most, threshold 1.25 or more | the same, size 16 instead of 22 |
| Contrast; saturation | 0.10; 0.10 at most | 0.16; 0.14 at most |
| Sun shafts | 0.07 at most | 0.12 at most, before the preset's factor of 1.6 |
| Density | 0.36 at most | the same |
| Shade | ambient as written | a fifth darker and bluer, never under the floor of `WeatherCycle.FLOOR` |
| Focus | sharp to 420 studs | the same; the blur beyond is twice as strong and gone in 0.2 s when a fight begins |

A ColorCorrectionEffect tints lights and shadows alike, so the warm light and cool shade are made by `ColorShift_Top` against `Ambient`
and `OutdoorAmbient`, not by the grade.

## Inferno Brawler VFX Contrast Verification (Checklist)

When testing `InfernoVfx` (`playEmberBurst`, `playBrawlerRush`, `playFlameUpper`) against the applied preset:

- **Warm-vs-cool separation:** Orange `#FF6A1A` / gold `#FFB627` / crimson `#D7263D` silhouettes should pop clearly against Slate `#2D3340`, Basalt `#232832`, and cool-neutral ambient `#586375` / `#7A8699`.
- **Bloom whiteout check:** At `BloomEffect.Intensity = 0.30` and `Threshold = 1.35`, `FlameUpper`'s `#FFF4D6` core should read sharp without blowing out nearby characters or washing out the floor ring.
- **No geometry edits:** If a shadow feels too harsh, adjust `Lighting.ClockTime` (`14.5`–`15.5`) or `Lighting.OutdoorAmbient` rather than modifying arena parts.
- **Rollback safety:** Re-running the Rollback snippet above restores every original `Lighting` property and destroys only the exact `Confluence*` post-processing instances created by Apply.
