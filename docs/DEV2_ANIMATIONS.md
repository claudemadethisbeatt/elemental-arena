# Developer 2 — R15 Martial Animation Blueprint, Keyframe Generator & 30-Second Asset Binder

> **Style Rule:** Grounded, athletic **Inferno Brawler** martial arts — clear hip-to-shoulder weight transfer, crisp contact holds (`hitStopSeconds`), and unmistakable grayscale silhouettes. **Zero** floaty hovers, zero cyberpunk/neon-grid poses, and **zero** fake AssetIds.

---

## 1. Non-Negotiable R15 Rigging & Export Rules

1. **Never animate `HumanoidRootPart`**, and keep `LowerTorso` horizontal `X`/`Z` translation within **`±0.6` studs** (use `LowerTorso` only for vertical `Y` crouch/hop and hip yaw/pitch/roll). Server/client dash and knockback forces move `HumanoidRootPart` — large horizontal `LowerTorso` offsets desync the visible body from the authoritative server hitbox.
2. **Author at `60 FPS`** (`FrameTimings.FPS == 60`) on a standard R15 blocky/thro rig (`15` joints).
3. **Export Priorities (`AnimationConfig.luau`):**
   - `MeleeHit1`, `MeleeHit2`, `MeleeHit3`, `Block` (Looped): **`Action2`**
   - `MeleeHit4`, `DirectionalDash`, `Fire1EmberBurst`, `Fire2BrawlerRush`: **`Action3`**
   - `Fire3FlameUpper`, `HitReactLight`, `HitReactHeavy`, `HitReactStun` (Looped): **`Action4`**
4. **Naming Convention on Upload:** `Elemental_<ActionKey>` (e.g. `Elemental_MeleeHit1`, `Elemental_Fire3FlameUpper`).

---

## 2. Exact 60 Hz Keyframe & Joint-Angle Blueprint (`Pitch X, Yaw Y, Roll Z` in Degrees)

*(Angles are relative to neutral R15 bind pose; `+Pitch` leans backward/raises arm forward-up depending on Motor6D axis; use the §3 Studio `KeyframeSequence` generator below to materialize starter keyframes directly onto an R15 rig.)*

### 2.1 Four-Hit Melee Combo (Distinct Arcs + Heavy Finisher Weight)

| Action (`Total`) | Windup Apex (`Frame`) | Active Contact (`Frame`) | Recovery / Cancel (`Frame`) | Key Joint Pose & Silhouette Cue |
| :--- | :--- | :--- | :--- | :--- |
| **`MeleeHit1`** (`23f` / `0.383 s`) | `f6` (`0.10 s`) | `f7–f11` (`5f`, hit-stop `45 ms`) | `f12–f23` (`12f`; cancel `f17` -> `Hit2`/`Dash`) | **Lead Left Jab:** `LowerTorso` `(0, -18°, 0)`, `UpperTorso` `(-8°, +32°, 0)` snap; `LeftUpperArm` `(+88°, +10°, 0)` straight punch, `LeftLowerArm` `85° -> 8°` extension; `RightUpperArm` tucked `(+35°, -15°, 0)` at jaw. |
| **`MeleeHit2`** (`23f` / `0.383 s`) | `f6` (`0.10 s`) | `f7–f11` (`5f`, hit-stop `45 ms`) | `f12–f23` (`12f`; cancel `f17` -> `Hit3`/`Dash`) | **Rear Right Cross:** Hips reverse `LowerTorso` `(-4°, +24°, 0)`, `UpperTorso` `(-12°, -40°, 0)` shoulder drive; `RightUpperArm` `(+92°, -8°, 0)`, `RightLowerArm` `90° -> 6°`; rear right heel pivots `+25°`. |
| **`MeleeHit3`** (`28f` / `0.467 s`) | `f8` (`0.133 s`) | `f9–f14` (`6f`, hit-stop `55 ms`) | `f15–f28` (`14f`; cancel `f22` -> `Hit4`/`Dash`) | **Wide Left Martial Hook:** Coil `UpperTorso` `(-6°, -46°, -6°)` -> whip `(-10°, +52°, +6°)`; `LeftUpperArm` abducted `(+78°, 0°, -68°)` horizontal arc, `LeftLowerArm` locked at `+75°` hook angle. |
| **`MeleeHit4`** (`41f` / `0.683 s`) | `f12` (`0.20 s`) | `f13–f19` (`7f`, hit-stop `85 ms`) | `f20–f41` (`22f`; Dash-only cancel `f37`) | **Heavy Lunging Straight Finisher:** Deep coil `LowerTorso` `Y -0.45 st` `(0, -35°, 0)` -> explosive forward drive `LowerTorso` `Z -0.45 st`, `UpperTorso` `(-20°, -48°, 0)`, `RightUpperArm` `(+96°, 0°, 0)` full shoulder extension, `LeftUpperArm` chambered `(-45°, 0°, -15°)` at ribs; deliberate `22f` stance settle. |

### 2.2 Block Stance & Impact Recoil

| Action | Keyframes | Joint Pose & Silhouette Cue |
| :--- | :--- | :--- |
| **`Block`** (`Looped`, `3f` entry, `8f` release) | `f0 -> f3` guard lock; `f3–f39` subtle breath loop | **Cross-Forearm High Guard:** `LowerTorso` `Y -0.25 st` `(0, +18°, 0)`; `UpperTorso` tucked `(-12°, +14°, 0)`, `Head` `(-8°, -26°, 0)` peering over forearms; `LeftUpperArm` `(+68°, +28°, +18°)` & `LeftLowerArm` `(+105°, 0, 0)`; `RightUpperArm` `(+72°, -26°, -18°)` & `RightLowerArm` `(+110°, 0, 0)`; knees flexed `22°`. *(On block impact: `4f` `UpperTorso` `-18°` compression recoil.)* |

### 2.3 Four-Way Directional Dash Leans (`26f` = `2f` Windup, `15f` Active, `9f` Recovery; Cancel `f23`)

| Variant | Torso & Hip Attitude | Limb Silhouette |
| :--- | :--- | :--- |
| **`Forward` (`DirectionalDash`)** | `LowerTorso` `Y -0.35 st`, `UpperTorso` pitch **`-28°`** forward sprint lean | Lead knee driven `+55°`, rear leg extended `-40°`, both arms swept back `(-35°, 0, ±12°)` for clean forward chevron silhouette. |
| **`Backward`** | `LowerTorso` `Y -0.25 st`, `UpperTorso` pitch **`+16°`** push-off lean | Front foot planted forward (`+38°` hip) braking momentum; hands held in mid-chest guard `(+45°)` facing opponent. |
| **`Left`** | `LowerTorso` roll **`+22°`**, `UpperTorso` counter-roll **`-8°`** | Left knee leads laterally, right leg pushes off; right forearm guards across chest. |
| **`Right`** | `LowerTorso` roll **`-22°`**, `UpperTorso` counter-roll **`+8°`** | Right knee leads laterally, left leg pushes off; left forearm guards across chest. |

### 2.4 Three Inferno Brawler Ability Silhouettes (1-to-1 Match With `InfernoVfx`)

| Ability (`Total`) | Windup Telegraph | Active Release | Recovery | Pose & VFX Coupling |
| :--- | :--- | :--- | :--- | :--- |
| **`Fire1EmberBurst`** (`57f`: `15f` / `30f` / `12f`) | `f0–f15`: Rear-hip chamber (`LowerTorso Y -0.30 st`, `UpperTorso` yaw `-45°`, `RightUpperArm -52°` coiled at hip, left palm extended `+85°` aim line) | `f15–f24` thrust + `f24–f45` braced follow-through (`UpperTorso` yaw `+36°`, `RightUpperArm +90°` straight spear-knuckle lance) | `f45–f57` return to stance | Aligns right fist along `-Z` forward axis at `f15` where `InfernoVfx.playEmberBurst` launches the narrow directional fire lance. |
| **`Fire2BrawlerRush`** (`42f`: `12f` / `14f` / `16f`; cancel `f38` -> `Hit1`) | `f0–f12`: Low coiled twist (`LowerTorso Y -0.32 st`, `UpperTorso` yaw `-65°`, `RightUpperArm` folded across chest) | `f12–f26`: Wide `180°` horizontal martial backfist/lariat sweep (`UpperTorso` yaw `-65° -> +85°`, `RightUpperArm` `(+85°, 0, +80°)` sweeping horizontally at chest/rib height) | `f26–f42` wide stance brake | Matches `InfernoVfx.playBrawlerRush` `6`-segment horizontal sweeping arc boundary at `7.5` st radius. |
| **`Fire3FlameUpper`** (`40f`: `14f` / `8f` / `18f`) | `f0–f14` (`0.23 s`): Deep grounded two-knee crouch (`LowerTorso Y -0.85 st`, `UpperTorso` pitch `-32°`, right fist hovering `0.4` st off floor while `BuildupRing` expands!) | `f14–f22` (`0.13 s`): Explosive vertical uppercut (`LowerTorso Y +0.45 st`, `UpperTorso` pitch `+14°` yaw `-38°`, `RightUpperArm` **`+158°`** straight skyward) | `f22–f40` grounded landing (`Y -> 0`) | `f0–f12` crouch coincides with `InfernoVfx.playFlameUpper`'s `0.20 s` ground telegraph ring; `f14` punch drives straight up the `16`-stud eruption column. |

### 2.5 Hit Reactions

- **`HitReactLight` (`12f` / `0.20 s`):** Instant `f1` chest/chin snap (`UpperTorso` pitch `+18°`, yaw `-12°`, `Head +14°`, arms flare `±20°`) -> `f12` crisp recovery.
- **`HitReactHeavy` (`20f` / `0.333 s`):** `f1–f4` gut-fold (`LowerTorso Y -0.30 st`, `UpperTorso` pitch `-22°`) -> `f5–f12` staggered backward recoil (`UpperTorso` pitch `+26°`, wide arms `±45°`) -> `f20` stance recovery.
- **`HitReactStun` (`Looped`, `72f` / `1.20 s` cycle):** Off-balance dazed sway (`LowerTorso Y -0.20 st`, `UpperTorso` roll `+10° <-> -10°`, `Head` pitch `-18°`, arms hanging low at `+25°`).

---

## 3. Studio Starter `KeyframeSequence` Generator (Edit Mode Command Bar)

Paste in **Edit Mode** Command Bar to generate ready-to-open starter `KeyframeSequence` assets inside `ServerStorage.Dev2StarterAnimations` (select an R15 rig in Studio **Animation Editor** -> **Import > From Roblox / Explorer** or drag into `AnimSaves` on your R15 Dummy, refine curves, and click **Publish to Roblox**):

```lua
-- Generates starter 60 Hz KeyframeSequences in ServerStorage.Dev2StarterAnimations (zero asset IDs invented)
local ServerStorage = game:GetService("ServerStorage")
local old = ServerStorage:FindFirstChild("Dev2StarterAnimations")
if old then old:Destroy() end
local folder = Instance.new("Folder")
folder.Name = "Dev2StarterAnimations"
folder.Parent = ServerStorage

local function pose(name, cf, children)
	local p = Instance.new("Pose")
	p.Name = name
	p.CFrame = cf or CFrame.identity
	for _, ch in (children or {}) do ch.Parent = p end
	return p
end

local function deg(rx, ry, rz, yOff)
	return CFrame.new(0, yOff or 0, 0) * CFrame.Angles(math.rad(rx), math.rad(ry), math.rad(rz))
end

local function makeSeq(name, priority, looped, frames)
	local ks = Instance.new("KeyframeSequence")
	ks.Name = name
	ks.Priority = priority
	ks.Loop = looped
	for _, kfSpec in frames do
		local kf = Instance.new("Keyframe")
		kf.Name = string.format("f%02d", kfSpec.f)
		kf.Time = kfSpec.f / 60
		local root = pose("HumanoidRootPart", CFrame.identity, { kfSpec.lowerTorso })
		root.Parent = kf
		kf.Parent = ks
	end
	ks.Parent = folder
end

local neutralLT = function()
	return pose("LowerTorso", CFrame.identity, {
		pose("UpperTorso", CFrame.identity, {
			pose("Head"),
			pose("LeftUpperArm", CFrame.identity, { pose("LeftLowerArm") }),
			pose("RightUpperArm", CFrame.identity, { pose("RightLowerArm") }),
		}),
	})
end

makeSeq("Elemental_MeleeHit1", Enum.AnimationPriority.Action2, false, {
	{ f = 0, lowerTorso = neutralLT() },
	{ f = 6, lowerTorso = pose("LowerTorso", deg(0, -18, 0), {
		pose("UpperTorso", deg(-6, -24, 0), {
			pose("LeftUpperArm", deg(35, 10, -15), { pose("LeftLowerArm", deg(85, 0, 0)) }),
			pose("RightUpperArm", deg(35, -15, 0), { pose("RightLowerArm", deg(95, 0, 0)) }),
		}),
	}) },
	{ f = 9, lowerTorso = pose("LowerTorso", deg(0, 14, 0), {
		pose("UpperTorso", deg(-8, 32, 0), {
			pose("LeftUpperArm", deg(88, 10, 0), { pose("LeftLowerArm", deg(8, 0, 0)) }),
			pose("RightUpperArm", deg(35, -15, 0), { pose("RightLowerArm", deg(95, 0, 0)) }),
		}),
	}) },
	{ f = 23, lowerTorso = neutralLT() },
})

makeSeq("Elemental_Fire3FlameUpper", Enum.AnimationPriority.Action4, false, {
	{ f = 0, lowerTorso = neutralLT() },
	{ f = 12, lowerTorso = pose("LowerTorso", deg(0, 28, 0, -0.85), {
		pose("UpperTorso", deg(-32, 24, 0), {
			pose("RightUpperArm", deg(-25, 0, 12), { pose("RightLowerArm", deg(80, 0, 0)) }),
			pose("LeftUpperArm", deg(40, 0, -25), { pose("LeftLowerArm", deg(70, 0, 0)) }),
		}),
	}) },
	{ f = 18, lowerTorso = pose("LowerTorso", deg(0, -22, 0, 0.45), {
		pose("UpperTorso", deg(14, -38, 0), {
			pose("RightUpperArm", deg(158, 0, 6), { pose("RightLowerArm", deg(12, 0, 0)) }),
			pose("LeftUpperArm", deg(-30, 0, -20), { pose("LeftLowerArm", deg(85, 0, 0)) }),
		}),
	}) },
	{ f = 40, lowerTorso = neutralLT() },
})

print("[Dev2 Animations] Created starter KeyframeSequences in ServerStorage.Dev2StarterAnimations.")
```

---

## 4. 30-Second Bulk AssetId Binding Workflow

Once you upload your R15 animations, combat sounds, or optional VFX textures in Studio:

1. **Permanent Git Binding (1 file):** Open `src/client/Config/AssetManifest.luau` and paste the real `"rbxassetid://<digits>"` strings into `AssetManifest.ANIMATIONS`, `AssetManifest.SOUNDS`, and `AssetManifest.VFX` (leave any unuploaded slot as `""`). Every controller reads `AssetManifest` automatically!
2. **Instant Live Play-Solo Hot-Swap (Without Restarting Rojo):** Paste this into the Play Solo **Client** Command Bar to test newly uploaded IDs immediately:

```lua
local Client = game.Players.LocalPlayer.PlayerScripts.Client
require(Client.Animation.AnimationController).applyManifest({
	MeleeHit1 = "", -- paste "rbxassetid://..." here to hot-test
	Fire3FlameUpper = "",
})
require(Client.Audio.SfxController).applyManifest({
	FireCast = "",
	FireImpact = "",
})
require(Client.Vfx.InfernoVfx).applyManifest({
	sparkTextureId = "",
})
```
