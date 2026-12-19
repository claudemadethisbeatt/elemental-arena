# Visual Effects Specification & Standalone Prototype Gallery (`D2-04` / `WP-C`)

> **Status:** **Provisional** design and technical specification (Revision 2) awaiting review by both human developers (`docs/DECISIONS.md`).
> **Package state:** **READY** (concepts, worst-case budgets, deterministic cleanup rules, interface change proposal, and standalone `Workspace.Prototypes.D2_04_VFXGallery` Studio prototype builder complete).
> **Runtime integration gate (`BLOCKED`):** Client Luau integration under `src/client/` is **BLOCKED** until `T1.0` (`Q-01`), `T1.6`, `T1.7`, `Q-03` (element selection), `Q-06` (client presentation ownership), and an agreed server-to-client presentation contract from Developer 1 (`docs/INTEGRATION_CONTRACTS.md` §3) are in place.
> **Zero asset IDs invented:** Every geometry construction below uses native Roblox primitives (`Part`, `WedgePart`, `Cylinder`, `Trail`, `Highlight`, and built-in `ParticleEmitter` defaults).

Synchronized visual readability and shape-language sheet:
[`../art/concepts/vfx-readability-sheet.svg`](../art/concepts/vfx-readability-sheet.svg)

---

## 1. Readability, Accessibility & Photosensitivity Rules (`docs/ART_DIRECTION.md`)

1. **Opponent silhouette & combat state come first:** Every effect sets `CanCollide = false`, `CanTouch = false`, `CanQuery = false`, and `CastShadow = false`. No effect decidably alters gameplay.
2. **Constructible non-color shape language:** Because a single native Roblox `Part` cannot be a hollow ring, hexagon, sawtooth border, or crescent, all eight prototypes specify **exact multi-part primitive constructions** whose silhouettes read unambiguously in pure grayscale:
   - **Melee / Hit / Block / Dash:** Curved 3-slat arc / 3-bar asymmetric 6-ray starburst / 6-bar hollow hexagon ward / 2 forward-pointing chevrons (`4` angled bars aligned to **`+CombatDashDirection`**).
   - **Fire (`#FF6A1A`, `#D7263D`, `#FFB627`):** 4 sharp upward `WedgePart` flame tongues + 2-wedge diamond spearhead.
   - **Water (`#1E6FD9` primary, `#22D3EE` cyan crest accent, `#2EC4B6` turquoise secondary):** 3-segment curved crescent wave (`<= 2.6` st tall) + smooth concentric rings.
   - **Steam (`Fire + Water`):** 8-bar hollow octagon perimeter alternating **long `#FF6A1A` bars (`5.0` st)** and **short `#22D3EE` ticks (`2.6` st)** so the hazard border is identifiable by **long-short dash geometry alone** without relying on color.
3. **Multi-cloud overlap & photosensitivity protection:**
   - Single-cloud Steam particle opacity is capped at **`alpha <= 0.45` (`Transparency >= 0.55`)** and emission height at **`Y <= 3.5` studs** (waist height). *Honest limit:* viewing across `3+` adjacent clouds at a shallow camera angle still compounds alpha (`1 - 0.55³ ≈ 0.83`), which is why capping height at `3.5` studs keeps R15 upper torsos and heads (`3.5–5.5` st) above the mist even when `8` clouds sit adjacent.
   - **Zero strobing or blinking:** Expiry warnings use **smooth continuous linear fade/contraction** over the final `0.50 s` (never rapid on/off blinking). Target hit `Highlight` pulses are throttled to at most `1` per `0.25 s` per character (`FillTransparency >= 0.75`), and an explicit player **`ReducedMotion = true`** preference **always overrides** automatic quality tiers (disabling all flashes, camera shake/FOV requests, and secondary particles immediately).

---

## 2. Worst-Case Simultaneous 8–12 Player Budgets (Design Targets Pending Measurement)

All numbers below are **design targets** aligned with `docs/ARCHITECTURE.md` §13 (`<= 60` alive `ParticleEmitter`s per client, `<= 100` cosmetic parts `<= 5 s` lifetime) pending real Studio `P1–P3` measurement. They account for **simultaneous overlap, live particle lifetimes, and fading teardown tails**:

### 2.1 Hard Client Pool & Eviction Architecture

1. **Fixed 8-Slot Steam Pool (`16` Emitters, `64` Perimeter Bars Max):** Because `Reactions.Steam.maxActive = 8` (`D-009`), the client pre-allocates (or caps at) **8 reusable Steam containers** (`2` emitters + `8` octagon boundary bars each). When a Steam zone ends and a new one starts immediately, the recycled slot moves to the new coordinates (`:Clear()` on recycled emitters if needed), guaranteeing **Steam never exceeds `16` emitters and `64` boundary bars even during back-to-back expirations and respawns**.
2. **Hard Emitter Ceiling (`MAX_CLIENT_EMITTERS = 56`, below `60` target):**
   - At `>= 44` active emitters (including one-shot emitters waiting out their `0.18–0.60 s` particle fade tail), **Degradation Tier 1** activates: new melee/hit/block/dash/cast effects spawn **`0` new emitters** (using their geometric part silhouettes only) while **preserving `100%` of Steam hazard boundaries**.
   - At `56` emitters, the oldest non-hazard fading burst container is recycled immediately.
3. **Hard Cosmetic Part Ceiling (`MAX_CLIENT_PARTS = 96`, below `100` target):**
   - Every transient cosmetic flash, ward, chevron, or guard-break shard has a strict lifetime **`<= 0.70 s`** (well under the `5.0 s` debris target).
   - Server-owned `5.0 s` Steam octagon bars (`8` bars × `8` zones = `64` parts max) shrink smoothly during the final `0.50 s` of their `5.0 s` server lifetime and release their pool slot immediately at `5.0 s`, leaving `32` transient part slots (`96 - 64`) for simultaneous 12-player combat flashes (`>= 44` transient requests evict the oldest hit/chevron flash first, never a Steam hazard ring).

### 2.2 Worst-Case Simultaneous Peak Calculation (12 Players + 8 Active Steam Zones)

| Concurrent Source | Emitters Alive (Incl. Fade Tails) | Peak Live Particles (`Rate × MaxLife` or `:Emit`) | Cosmetic `BasePart`s Alive |
|---|---|---|---|
| **8 Active Steam Zones (8-slot pool)** | `8 × 2 = 16` (fixed pool; `0` extra fade-tail emitters) | Cloud: `8/s × 1.25 s = 10` + Rim: `4/s × 1.0 s = 4` -> `14 × 8 =` **`112`** | `8 × 8 =` **`64`** octagon perimeter bars |
| **12 Players Simultaneously Acting** (`4` casting/projectiles + `4` dashing + `4` hitting/blocking) | `4 × 1` (cast/flight) + `4 × 1` (dash dust) + `4 × 1` (hit/block burst) = **`12`** | `4 × 9` + `4 × 4` + `4 × 8` = **`84`** | `4 × 3` (wave/bolt) + `4 × 4` (chevrons) + `2 × 3` (hit stars) + `2 × 7` (hex wards) -> capped/pooled to **`<= 32`** |
| **Lingering 0.5 s Burst Fade Tails** (from actions 0.2–0.5 s earlier across 12 players) | Up to **`24`** (`:Emit` containers awaiting `0.20–0.50 s` particle expiry) | `~72` decaying sparks | **`0`** (parts destroy/pool at `0.20–0.35 s` before emitter tail finishes) |
| **Simultaneous Worst-Case Total** | **`16 + 12 + 24 = 52`** (`<= 56` hard cap, `< 60` target) | **`~268`** short-lived billboards | **`64 + 32 = 96`** (`<= 96` hard cap, `< 100` target) |

---

## 3. Specification of the Eight Initial Effects (Provisional)

*(Triggers are stated as abstract server-to-client information requirements; no unbuilt remote or attribute names are assumed to exist. Note: under `D2-01` Revision 2's status-only recommendation, Phase 1 drops `Ember Patch` and `Wet Patch` floor zones.)*

| # | Effect | Required Server Signal (Abstract) | Palette (`ART_DIRECTION.md`) | Constructible Geometry & Motion | Lifetime & Particle Life | Per-Instance Cost & Live Particles | Reduced-Effect Variant (`ReducedMotion`) |
|---|---|---|---|---|---|---|---|
| **1** | **Light Attack Trail** | Client learns a character entered/advanced an attack swing (`CombatState == "Attacking"` on `main`; stage index requires future contract) | `#F8FAFC` -> `#94A3B8` (optional `15%` `#FF6A1A` Fire or `#1E6FD9` Water finisher tint) | `1` tapered `Trail` bridging `2` persistent `Attachment`s (`1.4` st apart) on active R15 hand (`Transparency 0.25 -> 1.0`) | Active during swing; `Trail.Lifetime = 0.14 s` | `1 Trail`, `0 Emitters`, `0 extra Parts`, `0` particles | `Trail.Lifetime = 0.08 s`, `50%` width, `LightEmission = 0` |
| **2** | **Hit Confirmation** | Client learns from server that an unblocked hit landed, target character, and world hit position | `#FFFFFF` core + `#FBBF24` rim (`#FF6A1A` Fire / `#1E6FD9` Water on ability hits) | `3` intersecting thin rotated `Part` bars (`6`-ray asymmetric starburst, `<= 2.2` st radius) + `:Emit(8)` sparks + `1` pooled `0.08 s` target `Highlight` (`>= 0.25 s` throttle) | Bars `0.20 s` smooth scale-down; spark `Lifetime = 0.14..0.18 s` | `3 Parts`, `1 Emitter` (`Rate=0`, `:Emit(8)` = **`8` live particles**), `1` pooled `Highlight` | `3`-bar starburst (`0.15 s`) only; `0` emitters, `0` `Highlight`, `0` camera shake |
| **3** | **Block Confirmation** | Stance: `CombatState == "Blocking"` (on `main`). Impact/break: client learns from server that a hit was blocked or broke guard | `#E2E8F0` frame + `#38BDF8` inner facet (guard break: `#D7263D` / `#FFB627`) | **6-bar hollow hexagon frame** (`6` `Part`s at `60°`) + `1` translucent inner plate (`Transparency >= 0.30` flash, `0.78` stance); guard break slides `4` frame bars outward | Stance: while `Blocking`; impact flash `0.24 s`; sparks `0.15..0.20 s`; break `0.35 s` | `7 Parts` (reused while blocking) + `1 Emitter` (`:Emit(6)` = **`6` live particles**) | `6`-bar hex outline (`0.18 s`, `0.50` transp) only; `0` emitters, `0` flying shards |
| **4** | **Dash Trail** | Client learns character is `Dashing` (`main`) and server ground movement unit vector (`CombatDashDirection` on PR #9 `go/directional-dash`) | `#CBD5E1` -> `#64748B` (subtle `#FF6A1A` or `#1E6FD9` core thread once element is published) | `2` hip `Trail`s (`Y <= 3.0` st) + **`2` ground chevrons (`4` angled bar `Part`s) pointing forward along `+CombatDashDirection`** | **`0.25 s`** Temporary dash + `0.15 s` fade (`0.40 s` total; cuts off immediately on wall stop/exit); dust `0.25 s` | `2` reused `Trail`s, `4 Parts`, `1 Emitter` (`:Emit(4)` = **`4` live particles**) | `1` centerline `Trail` (`0.20 s`), `0` chevron parts, `0` emitters, **`0` FOV punch** |
| **5** | **Fire Casting (`Ember Burst`)** | Client learns Fire cast started (`0.25 s`), bolt launched (origin, dir, wall-clamped range), impact/cancel, and `Burning` (`3.0 s`) status | `#FF6A1A` primary, `#D7263D` edge, `#FFB627` core | **Cast:** `4` sharp upward `WedgePart` tongues at palm (`0.25 s`). **Bolt:** `2`-wedge angular spearhead (`0.50 s` max). **`Burning` cue:** `3` tiny `<= 1.0` st ankle ember wedges orbiting smoothly | Cast `0.25 s`; bolt `<= 0.50 s`; ember particle `Lifetime = 0.35..0.50 s`; `Burning` `3.0 s` | Cast `4 Parts` (`:Emit(6)`); Bolt `2 Parts` + `1 Trail` + `1 Emitter` (`Rate=18`, `0.5s` life = **`<= 9` live particles**); Burning `3 Parts` | `2`-wedge bolt + `3`-wedge non-flickering ankle ring; **`0` emitters** |
| **6** | **Water Casting (`Tidal Pulse`)** | Client learns Water cast started (`0.35 s`), wave launched, sweep end/cancel, and `Soaked` (`4.0 s`) status | **`#1E6FD9` primary**, `#22D3EE` crest accent, `#2EC4B6` secondary | **Cast:** `4`-bar diamond/circle palm ribbon (`0.35 s`). **Wave:** **`3`-part curved crescent arc** (`6` st wide, `<= 2.6` st tall). **`Soaked` cue:** `4`-segment low ankle ripple ring | Cast `0.35 s`; wave `<= 0.50 s`; mist particle `Lifetime = 0.35..0.50 s`; `Soaked` `4.0 s` | Cast `4 Parts` (`:Emit(6)`); Wave `3 Parts` + `1 Emitter` (`Rate=14`, `0.5s` life = **`<= 7` live particles**); Soaked `4 Parts` | `3`-part smooth crescent + static `4`-bar ankle ring; **`0` emitters** |
| **7** | **Steam Reaction (`Fire + Water`)** | Client learns from server that a Steam zone started, refreshed (`5.0 s`), or ended at `(position, radius)` | `#E2E8F0` -> `#94A3B8` mist + `#FF6A1A` warm & `#22D3EE` cool border bars | **8-bar hollow octagon floor border** (`4` long `5.0`-st `#FF6A1A` bars + `4` short `2.6`-st `#22D3EE` ticks at `R = 8.0` st) + waist-high (`Y <= 3.5` st) perimeter cloud (`alpha <= 0.45`) | **`5.0 s`** active; final **`0.50 s`** smooth continuous bar contraction (no blinking). Cloud particle `1.0..1.25 s`; Rim `0.8..1.0 s` | **`8 Parts`** + **`2 Emitters`** from 8-slot pool (Cloud `Rate=8` -> `10` live + Rim `Rate=4` -> `4` live = **`14` live particles/zone**, **`112` across 8 zones**) | `8`-bar long/short octagon border + **`1` emitter @ `Rate = 3/s`** (`1.0 s` life = **`~3` live puffs**), `0` creation pop |
| **8** | **Element Selection Feedback** | Client learns player's active element changed / spawned (`Q-03`) | Fire `#FF6A1A`/`#FFB627` vs Water `#1E6FD9`/`#22D3EE` | **Fire:** `2` crossed `45°` flat square plates (`8`-point star). **Water:** `4` curved perimeter bars + `1` center cylinder disc (`5` parts) | **`0.65 s`** smooth expand & alpha fade (`0` blinking); particle `0.40..0.55 s` | Fire **`2 Parts`** / Water **`5 Parts`** + `1 Emitter` (`:Emit(6)` = **`6` live particles**) | Flat **`2`-part (Fire) or `5`-part (Water) floor crest smooth fade only (`0` emitters)** |

---

## 4. Deterministic Ownership & Cleanup Matrix (Every Component Accounted For)

| Component | Runtime Owner | Normal Disposal / Reuse | Interrupt / `Dead` / `CharacterRemoving` / Watchdog Cleanup |
|---|---|---|---|
| **Hand & Hip `Trail`s + `Attachment`s** (`3.1`, `3.4`) | Per-character `CharacterVfxBinder` | Created once on `CharacterAdded`; toggled via `Trail.Enabled = false` on state exit (zero per-swing allocations) | Binder disconnects all `GetAttributeChangedSignal` connections and destroys self on `Character.AncestryChanged` / `PlayerRemoving` |
| **Target Hit `Highlight` & Block Hex Ward** (`3.2`, `3.3`) | Per-character `CharacterVfxBinder` (`1` slot each) | Reused across hits/blocks on the same character (`Enabled = false` after `0.08 s` / on leaving `Blocking`) | Destroyed with character Model or immediately when binder tears down |
| **One-Shot Bursts, Chevrons & Guard-Break Shards** (`3.2`–`3.4`, `3.8`) | Client `TransientVfxRingBuffer` (`<= 32` part cap) | Geometric parts recycle/destroy at `0.20–0.65 s`; emitter attachments set `Enabled = false` and recycle after `maxLifetime` (`<= 0.55 s`) | Evicted immediately if ring buffer hits cap or round resets |
| **Cast Telegraphs, Projectiles, Waves & Status Rings** (`3.5`, `3.6`) | `ActiveAbilityVfxMap[effectId / character]` | Destroyed immediately on server impact/cancel signal or status expiry (`3.0 s` / `4.0 s`) | Cancelled immediately on caster `Stunned`/`Dead` (for cast wind-up), target `Dead`/`CharacterRemoving` (for status rings), **plus a hard watchdog timer (`expectedDuration + 0.50 s`)** if an end packet never arrives |
| **Steam Zones** (`3.7`) | `SteamVfxPool[1..8]` (`8` pre-allocated slots) | On server Steam end, `Enabled = false` on both emitters and perimeter bars park invisible; if slot is needed immediately for a new zone, `:Clear()` resets particles and re-positions in `O(1)` | Immediately released when server announces owner `PlayerRemoving` cleanup or hard `5.50 s` client watchdog elapses without refresh |

---

## 5. Formal Presentation Interface Proposal for Developer 1 (`docs/TEAM_WORKFLOW.md` §5)

No shared file in `src/shared/Net/` is modified on this branch. To unblock future `D2-04` runtime wiring once `T1.6` and `T1.7` are built, Developer 2 proposes (for Developer 1 to review alongside `D2-05`):

1. **Need:** Client VFX needs authoritative notifications for swing stages, landed/blocked hits, ability cast/launch/impact, elemental statuses (`Burning`, `Soaked`), and Steam zone lifecycle (`start`, `refresh`, `end`).
2. **Proposed minimal contract (awaiting Developer 1):**
   - Character attributes: `CombatElement: "Fire" | "Water"` (`nil` until selected), `CombatStatus: "Burning" | "Soaked"` (`nil` when clear, paired with `CombatStatusEndsAt: number` server time).
   - One unreliable/reliable server-to-client `RemoteEvent` declared in `src/shared/Net/Contract.luau` and created solely by `src/server/Network.luau` delivering bounded event payloads (`swing`, `hit`, `blocked`, `guardBreak`, `abilityLaunch`, `abilityEnd`, `steamStart`, `steamRefresh`, `steamEnd`) with explicit `sourceUserId` / `targetUserId` / `zoneId` and `Vector3` positions.
3. **Interim fallback:** All `D2-04` work remains isolated in `Workspace.Prototypes.D2_04_VFXGallery` (Section 6).

---

## 6. Standalone Studio Prototype Gallery (`Workspace.Prototypes.D2_04_VFXGallery`)

Paste into Studio **View > Command Bar** (Edit mode, in your local `Option A` place outside Git).
- **Non-destructive:** Creates `Workspace.Prototypes` if absent and replaces **only** `Workspace.Prototypes.D2_04_VFXGallery` (leaving `D2_03_ModularKit` or any other prototype untouched).
- **Grayscale-testable geometry:** Builds **distinct multi-part native silhouettes** on each pedestal (3-slat slash arc, 3-bar 6-ray hit star, 6-bar hollow hexagon ward, 2 forward `+Z` chevrons, 4 jagged Fire wedges, 3-arc smooth Water crescent, 8-bar long/short hollow Steam octagon with waist-high `<= 3.5` st mist, and 8-point Fire star vs 5-part Water wave ring):

```lua
local prototypes = workspace:FindFirstChild("Prototypes")
if not prototypes then
	prototypes = Instance.new("Folder")
	prototypes.Name = "Prototypes"
	prototypes.Parent = workspace
end

local old = prototypes:FindFirstChild("D2_04_VFXGallery")
if old then
	old:Destroy()
end

local gallery = Instance.new("Folder")
gallery.Name = "D2_04_VFXGallery"
gallery.Parent = prototypes

local function part(parent, className, name, size, cframe, hex, transp, mat, shape)
	local p = Instance.new(className)
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	if shape and p:IsA("Part") then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cframe
	p.Material = mat or Enum.Material.Neon
	p.Color = Color3.fromHex(hex)
	p.Transparency = transp or 0.15
	p.Parent = parent
	return p
end

local labels = {
	"01_LightAttackArc",
	"02_HitStarburst",
	"03_BlockHexWard",
	"04_DashChevrons",
	"05_FireJaggedCast",
	"06_WaterSmoothWave",
	"07_SteamOctagonZone",
	"08_ElementSelectSigils",
}

for i, title in labels do
	local x = -77 + (i - 1) * 22
	local z = -112
	local cell = Instance.new("Model")
	cell.Name = title
	cell.Parent = gallery

	local ped = part(cell, "Part", "Pedestal", Vector3.new(18, 1, 18), CFrame.new(x, 0.5, z), "#2D3340", 0, Enum.Material.Slate)
	ped.CanCollide = true
	part(cell, "Part", "R15SilhouetteRef", Vector3.new(2.2, 5.5, 1.2), CFrame.new(x, 3.75, z), "#64748B", 0, Enum.Material.SmoothPlastic)

	if i == 1 then
		for s = -1, 1 do
			part(cell, "Part", "ArcSlat_" .. (s + 2), Vector3.new(0.25, 0.15 + (1 - math.abs(s) * 0.3), 1.8), CFrame.new(x + 1.6, 4.0, z + 1.4 + s * 1.1) * CFrame.Angles(0, math.rad(s * 28), 0), "#F8FAFC", 0.25)
		end
	elseif i == 2 then
		for idx, ang in { 0, 55, 125 } do
			part(cell, "Part", "StarRay_" .. idx, Vector3.new(3.6, 0.25, 0.25), CFrame.new(x, 4.1, z + 1.5) * CFrame.Angles(0, 0, math.rad(ang)), if idx == 2 then "#FBBF24" else "#FFFFFF", 0.1)
		end
	elseif i == 3 then
		part(cell, "Part", "HexFill", Vector3.new(3.2, 3.6, 0.08), CFrame.new(x, 3.8, z + 1.8), "#38BDF8", 0.72)
		for side = 0, 5 do
			local a = math.rad(side * 60)
			part(cell, "Part", "HexBar_" .. side, Vector3.new(1.9, 0.22, 0.15), CFrame.new(x + math.cos(a) * 1.65, 3.8 + math.sin(a) * 1.65, z + 1.8) * CFrame.Angles(0, 0, a + math.rad(90)), "#E2E8F0", 0.15)
		end
	elseif i == 4 then
		-- Two forward chevrons pointing along +Z (forward travel direction)
		for c = 1, 2 do
			local cz = z - 2.5 + c * 2.2
			part(cell, "Part", "ChevL_" .. c, Vector3.new(0.25, 0.15, 2.0), CFrame.new(x - 0.65, 1.15, cz) * CFrame.Angles(0, math.rad(35), 0), "#CBD5E1", 0.2)
			part(cell, "Part", "ChevR_" .. c, Vector3.new(0.25, 0.15, 2.0), CFrame.new(x + 0.65, 1.15, cz) * CFrame.Angles(0, math.rad(-35), 0), "#CBD5E1", 0.2)
		end
	elseif i == 5 then
		for w = 0, 3 do
			local a = math.rad(w * 90)
			part(cell, "WedgePart", "FlameTongue_" .. w, Vector3.new(0.8, 2.2, 1.1), CFrame.new(x + math.cos(a) * 1.5, 2.1, z + math.sin(a) * 1.5) * CFrame.Angles(0, a, 0), if w % 2 == 0 then "#FF6A1A" else "#FFB627", 0.1)
		end
		part(cell, "WedgePart", "BoltHead", Vector3.new(0.9, 0.9, 1.8), CFrame.new(x, 4.0, z + 2.6), "#FF6A1A", 0.05)
		part(cell, "WedgePart", "BoltTail", Vector3.new(0.9, 0.9, 1.4), CFrame.new(x, 4.0, z + 1.2) * CFrame.Angles(0, math.rad(180), 0), "#D7263D", 0.15)
	elseif i == 6 then
		for seg = -1, 1 do
			part(cell, "Part", "WaveArc_" .. (seg + 2), Vector3.new(2.2, 2.4, 0.7), CFrame.new(x + seg * 1.85, 2.2, z + 2.4 - math.abs(seg) * 0.55) * CFrame.Angles(math.rad(-18), math.rad(-seg * 22), 0), if seg == 0 then "#22D3EE" else "#1E6FD9", 0.28, Enum.Material.Glass)
		end
	elseif i == 7 then
		-- 8-bar hollow octagon alternating long warm (#FF6A1A) and short cool (#22D3EE) bars
		for side = 0, 7 do
			local a = math.rad(side * 45)
			local isWarm = (side % 2 == 0)
			local barLen = if isWarm then 4.6 else 2.4
			local bar = part(cell, "Part", "SteamEdge_" .. side, Vector3.new(barLen, 0.2, 0.35), CFrame.new(x + math.cos(a) * 7.5, 1.12, z + math.sin(a) * 7.5) * CFrame.Angles(0, -a + math.rad(90), 0), if isWarm then "#FF6A1A" else "#22D3EE", 0.2)
			if side == 0 or side == 4 then
				local em = Instance.new("ParticleEmitter")
				em.Color = ColorSequence.new(Color3.fromHex("#E2E8F0"), Color3.fromHex("#94A3B8"))
				em.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.65),
					NumberSequenceKeypoint.new(0.4, 0.55),
					NumberSequenceKeypoint.new(1, 1.0),
				})
				em.Size = NumberSequence.new(2.2, 3.4)
				em.Lifetime = NumberRange.new(1.0, 1.25)
				em.Rate = 8
				em.Speed = NumberRange.new(1.5, 2.8)
				em.Parent = bar
			end
		end
	elseif i == 8 then
		part(cell, "Part", "FireSigilA", Vector3.new(3.2, 0.12, 3.2), CFrame.new(x - 3.6, 1.08, z + 2.0), "#FF6A1A", 0.2)
		part(cell, "Part", "FireSigilB", Vector3.new(3.2, 0.12, 3.2), CFrame.new(x - 3.6, 1.10, z + 2.0) * CFrame.Angles(0, math.rad(45), 0), "#FFB627", 0.25)
		part(cell, "Part", "WaterDisc", Vector3.new(0.14, 1.6, 1.6), CFrame.new(x + 3.6, 1.10, z + 2.0) * CFrame.Angles(0, 0, math.rad(90)), "#2EC4B6", 0.15, Enum.Material.Neon, Enum.PartType.Cylinder)
		for seg = 0, 3 do
			local a = math.rad(seg * 90)
			part(cell, "Part", "WaterRing_" .. seg, Vector3.new(2.1, 0.14, 0.3), CFrame.new(x + 3.6 + math.cos(a) * 1.9, 1.10, z + 2.0 + math.sin(a) * 1.9) * CFrame.Angles(0, -a + math.rad(90), 0), "#1E6FD9", 0.2)
		end
	end
end

print("[D2-04 VFX Gallery] Built 8 distinct multi-part prototypes in Workspace.Prototypes.D2_04_VFXGallery")
```

### Required Human Studio Verification Matrix (Not Yet Run)

1. **Grayscale shape test:** Capture a screenshot of `Workspace.Prototypes.D2_04_VFXGallery` from `18` studs away (`~20°` pitch), desaturate to `0%` saturation, and verify all 8 silhouettes (arc, 6-ray star, hollow hex, forward chevrons, jagged wedges, curved wave, long/short octagon border, 8-point star vs segmented circle) distinguish cleanly without color.
2. **Multi-cloud overlap check:** Clone `07_SteamOctagonZone` into an `8`-zone cluster (`2 × 4` adjacent rings) and confirm the `5.5`-stud `R15SilhouetteRef` upper torso and head (`3.5–5.5` st) remain visible across overlapping mist.
3. **Floor-contrast & mobile viewport check:** View telegraphs over both `Slate #2D3340` and `Basalt #232832` and in Studio's `Phone` Device Emulator.
