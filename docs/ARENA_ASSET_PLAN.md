# Arena Environment Modular Asset Plan (`D2-03`)

> **Status:** **Provisional** proposal awaiting review by both human developers (`docs/DECISIONS.md`).
> **Scope rule:** Do not decorate **The Confluence** before the `D2-02` blockout layout is playtested and approved (`docs/DEVELOPER2_TASKS.md`). No asset ID is invented in this document, and no code or `Config` file is modified.

Visual modular grid and category reference sheet:
[`../art/concepts/arena-modular-kit.svg`](../art/concepts/arena-modular-kit.svg)

---

## 1. Unified Scale & Grid Rule (Provisional)

Every environmental piece in Elemental Arena shares **one stud grid** calibrated to an **R15 fighter** (`~5.5` studs tall, `~4.0` studs shoulder width, `16` studs/s base walk speed, `~7.2` studs standard jump height):

| Grid Tier | Unit | Rule |
|---|---|---|
| **Horizontal Macro Grid (`X`, `Z`)** | **4 studs** | Every structural footprint (`8`, `12`, `16`, `20`, `24`, `32`, `48` studs) is an integer multiple of `4` studs so pieces snap cleanly without gaps or Z-fighting. |
| **Vertical Elevation Grid (`Y`)** | **2 studs** | Walk-over curbs `≤ 0.2` studs (non-colliding inlay); jumpable mid-steps `4` studs; primary combat platforms `8` studs; cover walls `4` studs (waist) or `12` studs (full line-of-sight break); arch overhead clearance `≥ 10` studs high × `≥ 12` studs wide. |
| **Trim Sub-Grid** | **1 stud** (down to `0.2` stud inlays) | Bevels, metallic inlays, and stone borders snap to `1`-stud or `0.2`-stud flush offsets and are always non-colliding (`CanCollide = false`). |
| **Ramp Angle Standard** | **`26.6°` (`2:1` run-to-rise)** | `16` studs horizontal run per `8` studs vertical rise (`16 × 8 × 12` wedge) so R15 movement and server `Blockcast` dash sweeps transition smoothly without launching or stalling. |

---

## 2. Global Collision, Raycast & Performance Conventions

Lessons from controlled physics (`docs/ARCHITECTURE.md` §9 & §13) dictate strict separation between **collision geometry** and **visual detail**:

1. **Anchored by default:** `100%` of architectural and decorative environment instances have `Anchored = true`. Only future server-designated gameplay props may ever be unanchored (budget `≤ 20` total; `Phase 1` uses `0` unanchored parts).
2. **Smooth Box/Wedge Collision Hulls:**
   - Structural cores (`OuterBaseSlab`, platform decks, ramp wedges, pillar shafts, perimeter walls) use `CanCollide = true` with **flat orthogonal or `26.6°` faces**.
   - Decorative trims, ribs, cornices, floor rings, water surfaces, spawn pads, and vegetation (`≤ 1` stud protrusion) MUST set `CanCollide = false`, `CanTouch = false`, and `CanQuery = false` so they never snag R15 humanoids, shorten dash `Blockcast` sweeps, or catch camera occlusion raycasts.
3. **Mesh Collision Fidelity (Phase 2+ Blender exports):** If an original Blender mesh replaces a primitive blockout module later, set `CollisionFidelity = Enum.CollisionFidelity.Box` (or `CanCollide = false` paired with an invisible primitive box collider) — never `PreciseConvexDecomposition` on decorative trims.
4. **Zero Embedded Scripts:** Environmental models and folders never contain `Script`, `LocalScript`, `ModuleScript`, or `RemoteEvent` instances. Interactive hooks use `CollectionService` tags only (e.g. `ReactiveProp`), interpreted exclusively by `ServerScriptService.Server`.

---

## 3. Naming Scheme & Workspace Location

### 3.1 Naming Convention

Every reusable modular assembly (`Model` or standalone `Part`) follows:

```text
EA_<Category>_<Variant>_<WxHxL>
```

- `EA`: Elemental Arena environment prefix (prevents confusion with stock Roblox parts).
- `<Category>`: One of the 10 PascalCase category tokens (`Platform`, `Pillar`, `Wall`, `Bridge`, `Stone`, `Water`, `Monument`, `Veg`, `Boundary`, `Spawn`).
- `<Variant>`: Short descriptive role (`Deck`, `Ramp`, `Brazier`, `Channel`, `FireSpire`, `CornerPad`, etc.).
- `<WxHxL>`: Bounding dimensions in whole studs (`X` width × `Y` height × `Z` length; omit `xH` only for flat `0.2`-stud inlays where `Flat` is clearer, or write `02` for `0.2` studs).

Examples:
- `EA_Platform_Deck_48x8x20`
- `EA_Platform_Ramp_12x8x16`
- `EA_Pillar_ReactiveBrazier_4x5x4`
- `EA_Water_ChannelSeg_8x1x32`

### 3.2 Workspace Hierarchy

All assets remain strictly inside `Workspace.Arena` (Studio-owned; ignored by Rojo):

```text
Workspace.Arena
├── Floor             -- Base slab, 120x120 combat inlay, stone floor tiles
├── Platforms         -- Elevated decks, ramps, jump steps
├── Bridges           -- Crossings over shallow water channels
├── Structures        -- Pillars, low walls, perimeter stone arches
├── WaterChannels     -- Stone curbs and shallow translucent water planes
├── Monuments         -- Fire Monument (West) and Water Monument (East)
├── Vegetation        -- Non-colliding outer-edge moss/reed accents (outside 120x120 core)
├── Boundaries        -- Visible perimeter curb markers + invisible 60-stud boundary walls
├── Spawns            -- SpawnLocation instances + flush visual spawn rings
├── ReactiveProps     -- Anchored props tagged "ReactiveProp" (no scripts)
└── KillPlane         -- Safety catch plane at Y = -40
```

---

## 4. The Ten Modular Asset Categories (Provisional)

| # | Category | Modular Grid Sizes (`W × H × L` studs) | Collision Convention | Naming Pattern | Workspace Parent | Part Budget (Per Piece) |
|---|---|---|---|---|---|---|
| **1** | **Platforms** | Decks: `16×8×16`, `24×8×20`, `48×8×20`<br>Ramps: `12×8×16` (`26.6°`)<br>Steps: `12×4×8`, `24×4×8` | **Collides:** 1 solid box deck + 1 `WedgePart` per ramp + 1 box step.<br>**Non-colliding:** Edge metal bevel strips (`CanCollide=false`, `CanQuery=false`). | `EA_Platform_<Variant>_<WxHxL>` | `Workspace.Arena.Platforms` | `1–2` (blockout)<br>`≤ 6` (dressed) |
| **2** | **Pillars** | Cover/Reactive: `4×5×4`, `4×4×4`<br>Perimeter tall: `4×12×4`, `4×16×4` | **Collides:** Single `4×H×4` central box shaft (`CanCollide=true`) so dashes slide cleanly past.<br>**Non-colliding:** Base plinth cap & capital crown (`CanCollide=false`). | `EA_Pillar_<Variant>_<WxHxL>` | `ReactiveProps` (if tagged) or `Structures` | `1` (blockout)<br>`≤ 4` (dressed) |
| **3** | **Walls** | Low cover: `16×4×4`<br>Perimeter retaining: `16×12×4`, `32×12×4` | **Collides:** 1 flat-faced rectangular core (`CanCollide=true`). No protruding buttress colliders inside play space.<br>**Non-colliding:** Recessed relief panels (`CanCollide=false`). | `EA_Wall_<Variant>_<WxHxL>` | `Workspace.Arena.Structures` | `1` (blockout)<br>`≤ 4` (dressed) |
| **4** | **Bridges** | Channel spans: `12×2×16`, `16×2×24` | **Collides:** Flush flat walking deck (`Y = 0.0` top surface, `CanCollide=true`) so crossing over water channels has zero vertical bump.<br>**Non-colliding:** Side curb rails ≤ `0.5` st or submerged piers (`CanCollide=false`). | `EA_Bridge_<Variant>_<WxHxL>` | `Workspace.Arena.Bridges` | `1` (blockout)<br>`≤ 5` (dressed) |
| **5** | **Stone Structures** | Perimeter arches: `16×16×4`<br>Alcove frames: `24×16×8` | **Collides:** Two `4×16×4` vertical piers (`CanCollide=true`) placed outside the `120×120` core (`|X|` or `|Z| ≥ 68`). Minimum opening `12w × 10h`.<br>**Non-colliding:** Overhead lintel details (`CanCollide=false` if above `Y = 12`). | `EA_Stone_<Variant>_<WxHxL>` | `Workspace.Arena.Structures` | `3` (blockout)<br>`≤ 6` (dressed) |
| **6** | **Water Features** | Channel segments: `8×1×16`, `8×1×32`<br>Basin pools: `12×1×12` | **Collides:** Underlying solid stone floor slab at `Y = 0.0` (`CanCollide=true`).<br>**Non-colliding:** Translucent `Glass` water sheet (`0.35` st thick, `CanCollide=false`, `CanTouch=false`, `CanQuery=false`) — strictly cosmetic, zero Roblox swim state. | `EA_Water_<Variant>_<WxHxL>` | `Workspace.Arena.WaterChannels` | `2` (blockout)<br>`≤ 3` (dressed) |
| **7** | **Elemental Monuments** | Plinth + landmark: `12×18×12` (Fire West), `12×16×12` (Water East) | **Collides:** One clean `12×12×12` or `8×16×8` simplified proxy blocker (`CanCollide=true`) so fighters cannot clip inside.<br>**Non-colliding:** Angular Fire blades (`#FF6A1A`/`#FFB627`) and curved Water rings (`#1E6FD9`/`#22D3EE`). | `EA_Monument_<Fire\|Water>_<WxHxL>` | `Workspace.Arena.Monuments` | `4` (blockout)<br>`≤ 10` (dressed) |
| **8** | **Decorative Vegetation** | Low moss/fern clumps: `4×2×4`, `8×3×4`<br>Water-edge reeds: `4×3×2` | **Never collides:** `CanCollide=false`, `CanTouch=false`, `CanQuery=false`, `CastShadow=false`. Restricted to outer perimeter (`|X|` or `|Z| ≥ 64`), **never** inside the `120×120` central combat floor so ground telegraphs stay 100% unobstructed. | `EA_Veg_<Variant>_<WxHxL>` | `Workspace.Arena.Vegetation` | `0` (blockout)<br>`≤ 3` (dressed) |
| **9** | **Boundary Markers** | Perimeter stone curbs: `16×3×2`, `32×3×2`<br>Invisible walls: `168×60×4` | **Collides:** Invisible `60`-stud-tall perimeter walls (`Transparency=1`, `CanCollide=true`, `CastShadow=false`) at `±80` inner face.<br>**Non-colliding:** Visible `3`-stud stone parapet along the wall base (`CanCollide=false`, backed flush against the invisible wall) so players clearly see the arena edge without snagging corners. | `EA_Boundary_<Variant>_<WxHxL>` | `Workspace.Arena.Boundaries` | `1` (blockout)<br>`≤ 3` (dressed) |
| **10** | **Spawn Landmarks** | Corner pads: `8×0.2×8` | **Never collides above floor:** `SpawnLocation` + inlaid compass ring sit flush at `Y = 0.0` (`CanCollide=false`, `Neutral=true`, `Duration=0`) over the solid `OuterBaseSlab` so fighters never trip on spawn bricks during dashes. | `EA_Spawn_<Location>_8x02x8` | `Workspace.Arena.Spawns` | `1` (blockout)<br>`≤ 3` (dressed) |

---

## 5. Total Arena Part-Count & Performance Budget (Provisional)

Designed for **8–12 simultaneous players** alongside active combat effects (`docs/ARCHITECTURE.md` §13):

| Stage | Static Anchored Parts | Collidable Hulls (`CanCollide = true`) | Unanchored Parts | Texture / Mesh IDs | Notes |
|---|---|---|---|---|---|
| **Phase 1 Blockout (`D2-02`)** | **39** (cap `≤ 60`) | **21** | **0** | **0** | Built exclusively from Roblox primitives (`Part`, `WedgePart`, `SpawnLocation`) and engine materials |
| **Phase 2+ Dressed Arena** | **`≤ 320`** (hard cap `350`) | **`≤ 45`** | **0** (excluding server-owned `≤ 20` physical props if added later) | **`≤ 12`** original reusable trim meshes/textures | Reuse 10–14 modular prefabs via rotation/mirroring rather than unique hero meshes |

---

## 6. Original Sourcing & Asset Registration Workflow

Per `AGENTS.md` ("Assets") and `docs/DEVELOPER2_ONBOARDING.md` §7:

1. **100% Original Authoring:**
   - **Phase 1:** Authored directly from native Roblox Studio geometric primitives (`Block`, `Wedge`, `Cylinder`) using desaturated neutral materials (`Slate`, `Basalt`, `Metal`, `SmoothPlastic`, `Glass`) and hex colors from `docs/ART_DIRECTION.md`.
   - **Phase 2+ Mesh Pass (Optional):** Authored from scratch in Blender as low-poly stylized stone/metal modules (`≤ 800` triangles per module, vertex colors or one shared original trim texture).
   - **Strictly forbidden:** Roblox Toolbox models, third-party asset packs, AI-scraped textures, or any geometry/IDs from Project Convergence or benchmark games.
2. **Repository Storage (`art/`):**
   - Concept diagrams and modular sheets live in `art/concepts/` (lightweight vector `.svg` files).
   - Editable `.blend` source files and `.fbx` / `.png` exports are added under `art/environment/` **only after** both human developers agree on binary file size / Git LFS (`D-015`).
3. **Asset ID Registration:**
   - Never invent a `rbxassetid://` string.
   - If a custom mesh or surface texture is approved in a later phase, the experience owner uploads the verified export, records the real ID in the pull request, and Developer 1 registers any code-referenced ID in `src/shared/Config/` via reviewed PR.
