# Visual Effects Specification & Prototype Plan (`D2-04` / `WP-C`)

> **Status:** **Provisional** design and technical specification awaiting review by both human developers (`docs/DECISIONS.md`).
> **Package state:** **READY** (concepts, budgets, and isolated Studio `Workspace.Prototypes` gallery instructions complete); client runtime integration into `src/client/` is **BLOCKED** until server-to-client presentation contracts (`docs/INTEGRATION_CONTRACTS.md` §3) and `Q-06` client ownership are confirmed.
> **Zero asset IDs invented:** Every prototype uses native Roblox geometric primitives (`Part`, `Cylinder`, `WedgePart`, `Trail`, `Beam`, `Highlight`, and built-in `ParticleEmitter` defaults). Custom flipbook or decal IDs enter `src/shared/Config/` only after a human uploads original art and reports the ID (`AGENTS.md`).

Visual readability and shape-language concept sheet:
[`../art/concepts/vfx-readability-sheet.svg`](../art/concepts/vfx-readability-sheet.svg)

---

## 1. Core Principles (`docs/ART_DIRECTION.md` & `docs/ARCHITECTURE.md`)

1. **Readability beats spectacle:** A fighter's R15 silhouette and current `CombatState` (`Attacking`, `Blocking`, `Dashing`, `Casting`, `Stunned`) must remain readable through every effect. No effect may cover a character's upper torso/head in opaque particles unless vision denial is explicitly confirmed by both developers for `Q-01`.
2. **Colorblind-safe shape & motion contrast:** Every element and combat verb uses a distinct **geometric silhouette and motion curve** so all eight effects remain distinguishable in grayscale and on small mobile viewports:
   - **Neutral melee / movement:** Crisp geometric lines — tapered slash arcs, asymmetric contact starbursts, flat hexagonal block wards, forward ground chevrons.
   - **Fire (`#FF6A1A`, `#D7263D`, `#FFB627`):** Sharp, jagged upward triangular tongues; fast snap-in attack, rapid decay, staccato crackle.
   - **Water (`#1E6FD9`, `#22D3EE`, `#2EC4B6`):** Rounded, continuous ribbon spirals and smooth crescent arcs; fluid swell and ebb.
   - **Steam (`Fire + Water`):** Soft billowing white-grey (`#E2E8F0` / `#94A3B8`) perimeter volume framed by alternating warm (`#FF6A1A`) and cool (`#22D3EE`) boundary cues so both parent elements remain legible.
3. **Zero gameplay authority:** Visual effects are `100%` client-side presentation (`CanCollide = false`, `CanTouch = false`, `CanQuery = false`, `CastShadow = false`). An effect never deals damage, checks hits, or delays a server state transition.

---

## 2. Global 8–12 Player Performance Budget (`docs/ARCHITECTURE.md` §13)

All eight effects are budgeted so a full **12-player** arena fighting around the **8-Steam hard cap (`D-009`)** stays comfortably below the client ceilings:

| Resource | Architecture Ceiling (`§13`) | Specification Worst-Case Peak (12 Players + 8 Steam) | Headroom |
|---|---|---|---|
| **Alive `ParticleEmitter` instances per client** | **`≤ 60`** | `8` Steam (`2` ea = `16`) + `12` concurrent casts/impacts (`≤ 2` ea = `24`) = **`40`** | **`33%` spare (`20` emitters)** |
| **Cosmetic parts / debris per client** | **`≤ 100`** (`≤ 5 s` lifetime) | `8` Steam rings (`2` ea = `16`) + `12` player wards/telegraphs (`≤ 3` ea = `36`) = **`52`** | **`48%` spare (`48` parts)** |
| **Active ability effects per player** | **`≤ 4`** | Cast telegraph (`1`) + projectile/wave (`1`) + lingering patch (`1`) + target status (`1`) = **`4`** | Within cap; oldest cosmetic recycled |
| **Active Steam reactions per server** | **`≤ 8`** (`Reactions.Steam.maxActive`) | **`8`** | Enforced by server |

### Mandatory Client Pooling / Eviction Rule

- One-shot bursts use `emitter.Rate = 0` and `emitter:Emit(count)` rather than continuous `Rate > 0` loops, then self-destroy after `emitter.Lifetime.Max`.
- If the local client's active emitter counter ever reaches `54` (`90%` of the `60` cap), new effects automatically spawn their **Reduced-Effect Variant** (1 part/ring, 0 secondary emitters) until active counts drop.

---

## 3. Specification of the Eight Initial Effects (Provisional)

### 3.1 Light Attack Trail

| Property | Provisional Specification |
|---|---|
| **Trigger (future contract)** | Character `CombatState == "Attacking"` (per swing stage once `CombatStage` or `CombatFeedback` exists; `INTEGRATION_CONTRACTS.md` §2–3) |
| **Palette** | Core `#F8FAFC` (warm white) fading to `#94A3B8` (cool steel); optional `15%` tint toward active element primary (`#FF6A1A` or `#22D3EE`) on combo finisher |
| **Shape & Motion** | Two `Attachment`s on the active striking hand/forearm (`1.4` studs apart) driving a tapered `Trail` (`WidthScale: 1.0 → 0.0`), curving cleanly along the swing arc |
| **Lifetime** | Active emission during swing window (`~0.12–0.16 s`); `Trail.Lifetime = 0.14 s` |
| **Visibility Rule** | `Transparency` curve `0.25 → 1.0`; `LightEmission = 0.3` (no bloom washout); never occludes target's torso or block ward |
| **Per-Effect Budget** | `1 Trail`, `2 Attachments`, `0 ParticleEmitters`, `0 extra Parts` (`12` players attacking = `0` emitters, `0` parts) |
| **Cleanup Behavior** | `Trail.Enabled = false` immediately when `CombatState` leaves `"Attacking"`, on `Stunned`, on `Dead`, or `CharacterRemoving` |
| **Reduced-Effect Variant** | `Trail.Lifetime = 0.08 s`, `WidthScale` halved (`0.5 → 0.0`), `LightEmission = 0` |

### 3.2 Hit Confirmation

| Property | Provisional Specification |
|---|---|
| **Trigger (future contract)** | Server-to-client hit confirmation event at validated contact point (`INTEGRATION_CONTRACTS.md` §3) |
| **Palette** | Core flash `#FFFFFF` with high-contrast amber-gold rim `#FBBF24` (elemental ability hits swap rim to `#FF6A1A` for Fire or `#22D3EE` for Water) |
| **Shape & Motion** | Asymmetric sharp 6-point starburst ring (`1.0 → 2.2` studs expansion) + directional tangential sparks flying away from impact normal |
| **Lifetime** | `0.20 s` total (`0.05 s` crisp contact pop + `0.15 s` rapid dissipation) |
| **Visibility Rule** | Capped at `2.2` studs radius at contact point; brief `0.08 s` subtle target `Highlight` (`FillTransparency = 0.75`, `OutlineTransparency = 0.2`) reinforces hit registration without hiding the victim's stun/recovery pose |
| **Per-Effect Budget** | `1` transient expanding ring `Part` + `1 ParticleEmitter` (`Rate = 0`, `:Emit(8)` directional sparks) |
| **Cleanup Behavior** | Spawned attachment/part scheduled for destruction at `0.25 s` via deterministic timer and cancelled immediately if EffectContainer clears |
| **Reduced-Effect Variant** | Single `0.15 s` crisp outline ring + `4` sparks; `Highlight` flash disabled; zero camera shake request |

### 3.3 Block Confirmation

| Property | Provisional Specification |
|---|---|
| **Trigger (future contract)** | Server-to-client blocked-hit event (and continuous subtle stance cue while `CombatState == "Blocking"`) |
| **Palette** | Cool silver-white `#E2E8F0` outer frame with crisp sky-cyan `#38BDF8` facet fill (guard break swaps to fractured crimson-amber `#D7263D` / `#FFB627`) |
| **Shape & Motion** | Flat **hexagonal** ward plane (`3.8 × 4.2` studs) offset `1.8` studs in front of defender's `HumanoidRootPart` facing the incoming hit, plus `6` flat sideways deflection ticks (visually unmistakable against the radial hit starburst even in monochrome) |
| **Lifetime** | Stance outline: subtle `0.78` transparency while `Blocking`; Blocked impact flash: `0.24 s` (`Transparency: 0.30 → 1.0`). Guard break: `4` outward-sliding hex shards over `0.35 s` |
| **Visibility Rule** | Minimum `Transparency = 0.30` at peak flash (`0.78` idle hold) so both the defender's R15 rig behind the shield and the attacker in front remain completely legible |
| **Per-Effect Budget** | `1` flat translucent ward `Part` + `1 ParticleEmitter` (`:Emit(6)` on blocked hit; `4` temporary shard parts on guard break only) |
| **Cleanup Behavior** | Stance ward destroyed immediately when `CombatState ~= "Blocking"`, on `Dead`, or `CharacterRemoving`; impact emitter self-destroys at `0.30 s` |
| **Reduced-Effect Variant** | Static `0.5` transparency hex frame for `0.18 s` on block; zero sparks, zero guard-break flying shards (uses clean Split-Hex icon flash instead) |

### 3.4 Dash Trail

| Property | Provisional Specification |
|---|---|
| **Trigger (future contract)** | `CombatState == "Dashing"` paired with `CombatDashDirection` (`Vector3` attribute on PR #9 `go/directional-dash`, `INTEGRATION_CONTRACTS.md` §2) |
| **Palette** | Neutral wind-silver `#CBD5E1` fading to `#64748B`, accented with a thin `#FF6A1A` (Fire) or `#22D3EE` (Water) inner thread once current element is published |
| **Shape & Motion** | Twin hip-level horizontal slipstream `Trail`s + `3` flat ground-hugging forward **chevron** decals/plates (`> > >`) oriented along `-CombatDashDirection` |
| **Lifetime** | Active during dash (`~0.25–0.30 s`) + `0.15 s` trail fade (`0.45 s` max total) |
| **Visibility Rule** | Confined to `Y ∈ [0.1, 3.0]` studs above the floor (hip height and below); upper torso and arms stay `100%` clear so startup into post-dash attack or block is readable |
| **Per-Effect Budget** | `2 Trails` (reused on character hip attachments), `1` burst `ParticleEmitter` at dash origin (`:Emit(4)` dust wisps), `2` flat chevron parts |
| **Cleanup Behavior** | Trails disabled the frame `CombatState` exits `"Dashing"`; origin chevrons and dust auto-destroy after `0.40 s` |
| **Reduced-Effect Variant** | Single ground centerline ribbon (`0.20 s`), zero dust puffs, **zero camera FOV punch** (`ARCHITECTURE.md` §10) |

### 3.5 Fire Casting (`Ember Burst` — Provisional `WP-B` / `D2-01`)

| Property | Provisional Specification |
|---|---|
| **Trigger (future contract)** | `CombatState == "Casting"` for Fire Slot 1 (`0.25 s` cast), projectile flight (`40` st @ `80` st/s = `0.50 s`), impact + `4.0 s` Ember Patch & `3.0 s` Burning cue |
| **Palette** | Primary `#FF6A1A` (orange), core `#FFB627` (amber), shadow/edge `#D7263D` (crimson) (`docs/ART_DIRECTION.md`) |
| **Shape & Motion** | **Cast (`0.25 s`):** Sharp upward triangular flame tongues snapping tightly around casting palm.<br>**Projectile (`≤ 0.50 s`):** Angular diamond spearhead (`1.5 × 1.5 × 3.5` st) with jagged ember wake.<br>**Ember Patch (`4.0 s`):** `4`-stud-radius jagged sawtooth floor ring (`≤ 1.0` st height) with sparse rising embers; blinks twice during final `0.5 s` before expiry. |
| **Lifetime** | Cast `0.25 s`; Projectile `≤ 0.50 s`; Impact pop `0.25 s`; Ember Patch `4.0 s` (hard-cut fade at `4.0 s`) |
| **Visibility Rule** | No thick black smoke! Projectile diameter `≤ 1.8` studs; Ember Patch height `≤ 1.0` stud off the floor so feet, dashes, and ground boundaries stay unmistakable |
| **Per-Effect Budget** | Cast: `1 Emitter` (`:Emit(6)`). Projectile: `1 Part` + `1 Trail` + `1 Emitter` (`Rate = 18` during `0.5 s` flight = `9` particles). Patch: `2` flat ring parts + `1 Emitter` (`Rate = 6`, low upward sparks) |
| **Cleanup Behavior** | Cast cancelled immediately if interrupted into `Stunned` or `Dead`; Patch destroyed immediately on Steam consumption, `4.0 s` expiry, or `PlayerRemoving` |
| **Reduced-Effect Variant** | Solid non-flickering `#FF6A1A` / `#FFB627` angular spearhead + crisp jagged 4-stud ground ring (`Rate = 2` embers, zero flash) |

### 3.6 Water Casting (`Tidal Pulse` — Provisional `WP-B` / `D2-01`)

| Property | Provisional Specification |
|---|---|
| **Trigger (future contract)** | `CombatState == "Casting"` for Water Slot 1 (`0.35 s` cast), wave sweep (`30` st @ `60` st/s = `0.50 s`, `6` st width), impact + `3.0 s` Wet Patch & `4.0 s` Soaked cue |
| **Palette** | Primary `#1E6FD9` (deep blue), crest highlight `#22D3EE` (cyan), secondary `#2EC4B6` (turquoise) (`docs/ART_DIRECTION.md`) |
| **Shape & Motion** | **Cast (`0.35 s`):** Smooth orbiting circular water ribbon spiraling into the hands.<br>**Wave (`≤ 0.50 s`):** Low `6`-stud-wide, `2.6`-stud-tall curved **crescent** wave crest gliding smoothly along the ground.<br>**Wet Patch (`3.0 s`):** `4`-stud-radius smooth concentric double ripple ring (`≤ 0.2` st flat on floor); contracts cleanly during final `0.4 s`. |
| **Lifetime** | Cast `0.35 s`; Wave `≤ 0.50 s`; Impact splash `0.28 s`; Wet Patch `3.0 s` |
| **Visibility Rule** | Wave height capped at `2.6` studs (`Transparency = 0.28`) so R15 waist/chest/head stay above the crest; smooth curves contrast sharply against Fire's jagged triangles |
| **Per-Effect Budget** | Cast: `1 Beam/Ring` + `1 Emitter` (`:Emit(6)` droplets). Wave: `2` curved `Part`s + `1 Emitter` (`Rate = 14` mist droplets = `7` particles). Patch: `2` flat cylinder rings (`0` continuous emitters needed; `1` ripple tween) |
| **Cleanup Behavior** | Cast cancelled immediately on `Stunned`/`Dead`; Wet Patch destroyed on Steam consumption, `3.0 s` expiry, or `PlayerRemoving` |
| **Reduced-Effect Variant** | Clean translucent crescent mesh/part + static double concentric cyan floor ring; zero droplet spray |

### 3.7 Steam Reaction (`Fire + Water = Steam` — Confirmed Pair `D-007`, Provisional Scald Zone)

| Property | Provisional Specification |
|---|---|
| **Trigger (future contract)** | Server-authoritative reaction start/refresh/end event (`ARCHITECTURE.md` §8; `Reactions.Steam.maxActive = 8`) |
| **Palette** | Billowing cloud body `#E2E8F0` → `#94A3B8` (white-grey), inner-base warm rim `#FF6A1A`, outer-rim cool condensation `#22D3EE` (`docs/ART_DIRECTION.md`) |
| **Shape & Motion** | **Creation pop (`0.30 s`):** Expanding radial pressure ring (`0 → 8` studs) flashing warm orange + cool cyan.<br>**Active Zone (`5.0 s`):** Crisp `8`-stud-radius segmented dual-tone ground ring (alternating `#FF6A1A` wedges and `#22D3EE` arcs so exact hazard boundary is unambiguous) + soft rising waist-high billowing cloud puffs concentrated around the perimeter (`5–8` st radius) with a thinner center |
| **Lifetime** | `5.0 s` default (resets cleanly with a `0.20 s` rim pulse on server refresh; rings pulse and puffs thin out over the final `0.5 s` before end) |
| **Visibility Rule** | **Strict silhouette protection (`ART_DIRECTION.md`):** Cloud particle `Transparency` never drops below `0.48` (`alpha ≤ 0.52`), and dense puffs stay `≤ 4.2` studs high so R15 shoulders, heads, and attack/block telegraphs remain clearly readable inside and across the zone. *(Note: if developers choose Mechanic A "Veil" instead of Mechanic B "Scald" for `Q-01`, only center cloud alpha increases while the 8-stud floor ring stays crisp.)* |
| **Per-Effect Budget** | `2` flat ground boundary ring `Part`s + `2 ParticleEmitters` per zone (`1` perimeter billowing cloud @ `Rate = 8`, `1.2 s` particle life ≈ `10` live particles; `1` warm/cool rim wisp @ `Rate = 4` ≈ `4` live particles). At `maxActive = 8`: **`16` emitters, `16` parts, `~112` soft particles total across the whole arena** |
| **Cleanup Behavior** | Controlled exclusively by server reaction lifecycle: on end/owner-leave/round-end, `Enabled = false` on both emitters, ring fades in `0.25 s`, and container destroys at `1.25 s` |
| **Reduced-Effect Variant** | Crisp `8`-stud dual-tone ground boundary ring + `1` low-rate perimeter mist emitter (`Rate = 3`, `Transparency = 0.68`), zero creation flash |

### 3.8 Element Selection Feedback

| Property | Provisional Specification |
|---|---|
| **Trigger (future contract)** | Element confirmation / spawn with assigned element (`Q-03`, `INTEGRATION_CONTRACTS.md` §3) |
| **Palette** | Fire: `#FF6A1A` / `#FFB627`; Water: `#1E6FD9` / `#22D3EE` |
| **Shape & Motion** | **Fire:** Flat `5`-stud 8-point angular sunburst floor crest + quick upward ember sweep (`0 → 5.5` studs).<br>**Water:** Flat `5`-stud concentric wave-spiral floor crest + smooth rising cyan ribbon (`0 → 5.5` studs) |
| **Lifetime** | `0.65 s` one-shot (`0.15 s` expand, `0.30 s` hold, `0.20 s` dissolve) |
| **Visibility Rule** | Plays only at selection/spawn; ground-anchored with brief `0.35 s` character rim `Highlight` (`FillTransparency = 1`, `OutlineTransparency = 0.35`) so nearby fights are never distracted |
| **Per-Effect Budget** | `2` flat floor crest `Part`s + `1 ParticleEmitter` (`:Emit(6)`) + `1` temporary `Highlight` |
| **Cleanup Behavior** | Self-destroys deterministically at `0.70 s` (or immediately on `CharacterRemoving`) |
| **Reduced-Effect Variant** | `0.50 s` flat floor crest fade + outline `Highlight` only (`0` particles) |

---

## 4. Isolated Studio Prototype Scene (`Workspace.Prototypes`)

Per `docs/DEVELOPER2_TASKS.md` (`D2-04`) and `docs/DEVELOPER2_ONBOARDING.md` §6, keep all visual prototypes inside `Workspace.Prototypes` in your local Studio place (`Option A`, outside Git) until server presentation events are merged.

### Studio Command Bar Prototype Gallery Generator (No Asset IDs, Zero Game Scripts)

Open your local Studio copy (`dev2-confluence.rbxl`), ensure you are in **Edit** mode, and run this snippet in **View > Command Bar** to place an 8-pedestal static/particle readability line-up in `Workspace.Prototypes` (positioned at `Z = -110`, safely outside `Workspace.Arena`):

```lua
local existing = workspace:FindFirstChild("Prototypes")
if existing then
	existing:Destroy()
end

local root = Instance.new("Folder")
root.Name = "Prototypes"
root.Parent = workspace

local specs = {
	{ "01_LightAttackTrail", "#F8FAFC", "#94A3B8", "Arc" },
	{ "02_HitConfirmation", "#FFFFFF", "#FBBF24", "Star" },
	{ "03_BlockConfirmation", "#E2E8F0", "#38BDF8", "Hex" },
	{ "04_DashTrail", "#CBD5E1", "#64748B", "Chevron" },
	{ "05_FireCasting", "#FF6A1A", "#FFB627", "Flame" },
	{ "06_WaterCasting", "#1E6FD9", "#22D3EE", "Wave" },
	{ "07_SteamReaction", "#E2E8F0", "#22D3EE", "Steam" },
	{ "08_ElementSelect", "#FF6A1A", "#1E6FD9", "Sigil" },
}

for i, item in specs do
	local x = -70 + (i - 1) * 20
	local base = Instance.new("Part")
	base.Name = item[1] .. "_Pedestal"
	base.Anchored = true
	base.Size = Vector3.new(14, 1, 14)
	base.Position = Vector3.new(x, 0.5, -110)
	base.Material = Enum.Material.Slate
	base.Color = Color3.fromHex("#2D3340")
	base.Parent = root

	-- R15 height reference dummy block (5.5 studs tall) to verify silhouette visibility
	local rigRef = Instance.new("Part")
	rigRef.Name = item[1] .. "_R15SilhouetteRef"
	rigRef.Anchored = true
	rigRef.Size = Vector3.new(2.2, 5.5, 1.2)
	rigRef.Position = Vector3.new(x, 3.75, -110)
	rigRef.Material = Enum.Material.SmoothPlastic
	rigRef.Color = Color3.fromHex("#64748B")
	rigRef.Parent = root

	-- Primary visual proxy (non-colliding, non-queryable)
	local vfx = Instance.new("Part")
	vfx.Name = item[1] .. "_Proxy"
	vfx.Anchored = true
	vfx.CanCollide = false
	vfx.CanTouch = false
	vfx.CanQuery = false
	vfx.CastShadow = false
	vfx.Material = Enum.Material.Neon
	vfx.Color = Color3.fromHex(item[2])

	if item[4] == "Steam" then
		vfx.Shape = Enum.PartType.Cylinder
		vfx.Size = Vector3.new(0.25, 16, 16)
		vfx.CFrame = CFrame.new(x, 1.15, -110) * CFrame.Angles(0, 0, math.rad(90))
		vfx.Transparency = 0.45
		local emitter = Instance.new("ParticleEmitter")
		emitter.Color = ColorSequence.new(Color3.fromHex("#E2E8F0"), Color3.fromHex("#94A3B8"))
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.65),
			NumberSequenceKeypoint.new(0.4, 0.50),
			NumberSequenceKeypoint.new(1, 1.0),
		})
		emitter.Size = NumberSequence.new(2.5, 4.0)
		emitter.Lifetime = NumberRange.new(1.0, 1.3)
		emitter.Rate = 8
		emitter.Speed = NumberRange.new(2, 3.5)
		emitter.Parent = vfx
	elseif item[4] == "Hex" then
		vfx.Size = Vector3.new(3.8, 4.2, 0.2)
		vfx.Position = Vector3.new(x, 3.8, -108.2)
		vfx.Transparency = 0.4
	else
		vfx.Size = Vector3.new(3.2, 0.3, 3.2)
		vfx.Position = Vector3.new(x, 1.2, -108.5)
		vfx.Transparency = 0.25
	end
	vfx.Parent = root
end

print("[VFX Prototypes] Created 8 readability pedestals in Workspace.Prototypes (remove before exporting Workspace.Arena).")
```

### Required Human Studio Checks (Not Yet Run)

1. View `Workspace.Prototypes` from default combat camera distance (`14–22` studs, `~20°` pitch) and confirm the grey `5.5`-stud `R15SilhouetteRef` block remains clearly legible behind/inside every proxy, especially `07_SteamReaction` and `03_BlockConfirmation`.
2. Toggle grayscale / colorblind preview (or desaturate a screenshot) and verify Fire (`jagged angular`) vs Water (`smooth curved`) vs Block (`flat rectangular/hex plane`) vs Steam (`dual-dashed perimeter ring`) remain distinguishable by shape alone.
3. Delete `Workspace.Prototypes` (or keep it separate from `Workspace.Arena`) before exporting `Workspace.Arena` as `.rbxm`.
