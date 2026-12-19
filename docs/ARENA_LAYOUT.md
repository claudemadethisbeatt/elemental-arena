# The Confluence — Arena Blockout Specification & Stress-Test Validation (`D2-02` / `WP-A` / `T1.9`)

> **Status:** **Provisional** design, coordinate specification, and stress-test analysis (Revision 2).
> **Package state:** **REVIEW (`layout only`)** — authored via the documented `D2-02` no-Studio fallback (`docs/DEVELOPER2_TASKS.md`). No Roblox Studio test (`S4`, `S5`, `S10`, or the Step 0 `WedgePart` check) has been run by an agent or claimed passed.
> **Constraint acceptance (`D-018`):** Developer 2 accepts the `D-018` and `WP-A` constraints (`Workspace.Arena` only, original plain-material anchored parts, zero scripts or remotes in the map, zero `.rbxl`/`.rbxm` files committed, and zero changes to `src/` or shared interfaces). Confirmation of `D-018` remains a joint human decision.

Top-down architectural diagram and elevation cross-section (`1 stud = 4 px`):
[`../art/concepts/the-confluence-topdown.svg`](../art/concepts/the-confluence-topdown.svg)

---

## 1. Revision 2 Fixes & Summary of Layout Architecture

Revision 2 resolves all 13 review findings on PR #12 (`docs/DEVELOPER2_REVIEWS.md`) and stress-tests **The Confluence** across **2, 8, and 12 players**:

1. **Full unobstructed `120 × 120` stud central combat square (`14,400` sq studs):** North and South elevated platforms (`Z ∈ [-80, -60]` and `Z ∈ [+60, +80]`) and West/East monuments (`X ∈ [-80, -68]` and `X ∈ [+68, +80]`) sit **outside** the `120 × 120` core (`X, Z ∈ [-60, +60]`) and back **flush against the `±80` boundary walls**, eliminating both the `2,304` sq stud core intrusion and the cramped `4`-stud / `8`-stud rear trap gaps.
2. **All 6 spawn-pair sightlines unobstructed:** Four `SpawnLocation`s at `(±48, -0.05, ±48)` sit `12` studs inside the open square (`96.00` st adjacent center-to-center / `84.69` st rotated pad edge-to-edge; `135.76` st diagonal center-to-center / `127.76` st pad edge-to-edge). Flanking `ReactiveProp` pillars sit off-axis at `(±28, 2.25, 0)` (`Top Y = +4.50` st) and the center `ReactiveAltar_Center` at `(0, 0.60, 0)` is a low `1.20`-stud shin conduit, leaving all 6 pairwise rays (`NW–NE`, `SW–SE`, `NW–SW`, `NE–SE`, `NW–SE`, `NE–SW`) 100% clear at both R15 torso (`Y = 3.00`) and eye (`Y = 4.75`) height.
3. **Canonical `WedgePart` orientation + mandatory Studio check:** In Roblox, an unrotated `WedgePart` has its vertical full-height back face on `+Z` (`Back`) and its thin sloped toe toward `-Z` (`Front` / `CFrame.LookVector`). The coordinate table and Command Bar builder orient every ramp via `CFrame.lookAt(pos, pos + toeDir)` so `-Z` points toward the ground toe (`X = ±40`) and `+Z` meets the platform wall (`X = ±24`), paired with a mandatory 1-part human Studio verification step (Section 7, Step 0).
4. **Strict non-coplanar `Top Y` staggering & honest contract boundaries:** Every decorative inlay has a distinct `Top Y` (`0.00`, `+0.01`, `+0.02`, `+0.03`, `+0.04`, `+0.05`, `+0.06`, `+0.08` studs — zero Z-fighting); `SpawnLocation.Duration` keeps Roblox's stock default per `D-019`; visible `0.60`-stud non-colliding perimeter curbs mark the `±80` walls; and `KillPlane` (`Y = -40`) is explicitly labeled an **inert spatial marker** pending Developer 1 server fall handling.

---

## 2. Workspace Hierarchy & Exact Part / Collider Audit

```text
Workspace
└── Arena (Folder)                 -- 53 anchored parts total | 24 collidable | 29 non-colliding | 0 scripts
    ├── Floor (Folder)             --  9 parts ( 1 collidable base slab, 8 non-colliding inlays)
    ├── Platforms (Folder)         -- 12 parts (12 collidable: 6 deck slabs, 2 center +4st steps, 4 WedgePart ramps)
    ├── WaterChannels (Folder)     --  8 parts ( 0 collidable: 4 stone channel beds + 4 translucent Glass surfaces)
    ├── Monuments (Folder)         --  8 parts ( 4 collidable orthogonal cores/plinths + 4 non-colliding accents)
    ├── Spawns (Folder)            --  4 parts ( 0 collidable: 4 flush Neutral SpawnLocations, default Duration)
    ├── ReactiveProps (Folder)     --  3 parts ( 3 collidable boxes tagged "ReactiveProp", 0 scripts)
    ├── Boundaries (Folder)        --  8 parts ( 4 collidable invisible 60st walls + 4 non-colliding 0.6st curbs)
    └── KillPlane (Part)           --  1 part  ( 0 collidable: inert marker at Y = -40 pending server fall code)
```

---

## 3. Master Dimensions Summary (Provisional)

| Feature | Footprint (`X × Z` studs) | `Top Y` Elevation (studs) | Notes |
|---|---|---|---|
| **Central Open Combat Square** | `120 × 120` (`-60..+60`, `-60..+60`) | `+0.01` visual / `0.00` collider | `14,400` sq st completely free of platforms/ramps (`120` st clear N–S & E–W runs) |
| **Total Walkable Deck** | `160 × 160` (`-80..+80`, `-80..+80`) | `0.00` | `25,600` sq st total footprint inside `±80` walls |
| **North & South Platforms** | `48 × 20` each (`X: -24..+24`, `Z: ±60..±80`) | `+8.00` | Flush against `Z = ±80` walls (zero rear trap gap); `16 × 4` front-center notch holds `+4.00` st step |
| **Platform Side Ramps (×4)** | `16 × 12` world (`12 × 8 × 16` local `WedgePart`) | `0.00 → +8.00` | `X: ±24..±40`, `Z: ±62..±74` (`26.6°` slope); toe at `|X| = 40`, full-height back at `|X| = 24` |
| **Platform Center Steps (×2)** | `16 × 4` (`X: -8..+8`, `Z: ±60..±64`) | `+4.00` | Third jumpable entry/escape route (`R15` standard jump height `~7.2` st) |
| **Water Channels (×4 split)** | `8 × 46` water in `10 × 48` curb (`X: ±69..±79`, `Z: ±6..±54`) | `+0.06` curb / `+0.08` water | Purely cosmetic `0.08`-stud ankle sheen (`CanCollide = false`); zero swimming physics |
| **Fire & Water Monuments** | `12 × 12` plinths (`X: ±68..±80`, `Z: -6..+6`) | **`+18.00` (Fire)** / **`+16.00` (Water)** | Flush against `X = ±80` walls (zero `4`-stud rear gap); orthogonal colliders only |
| **SpawnLocations (×4)** | `8 × 8` rotated `45°` at `(±48, ±48)` | `+0.05` | `96.0` st center (`84.7` st pad edge) adjacent; `135.8` st center (`127.8` st pad edge) diagonal |
| **ReactiveProps (×3)** | `4 × 4` at `(-28, 0)`, `(0, 0)`, `(+28, 0)` | `+4.50` flanks / `+1.20` center | Tagged `ReactiveProp`; low `+1.20` st center conduit preserves diagonal sightlines |
| **Perimeter Curbs & Walls** | Curbs at `±79.5` (`1.0` st wide); walls inner face `±80` | `+0.60` curb / `+60.00` wall | Visible curb marks edge (`CanCollide = false`); invisible wall blocks exits (`CanCollide = true`) |
| **KillPlane (Inert Marker)** | `400 × 400` (`4` studs thick) | `-38.00` (center `-40.00`) | Inactive spatial marker; requires future server fall-detection code to trigger `Fighter.kill` |

---

## 4. Complete Part Coordinate Table (Provisional — All 53 Anchored Parts)

All parts set `Anchored = true`, `TopSurface = Smooth`, `BottomSurface = Smooth`. Non-colliding parts (`CanCollide = false`) also set `CanTouch = false` and `CanQuery = false` so server raycasts/sweeps and camera occlusion queries ignore decorative trim.

### 4.1 `Workspace.Arena.Floor` (9 Parts — 1 Collidable)

*(Note: Roblox `Cylinder` parts revolve around their local `X` axis, so `Orientation = (0, 0, 90)` places the cylinder thickness `Size.X` vertically along world `Y`.)*

| Name | Class / Shape | Size (`X, Y, Z`) | Position (`X, Y, Z`) | Orientation | `Top Y` | Material & Hex | Collide |
|---|---|---|---|---|---|---|---|
| `OuterBaseSlab` | `Part` (Block) | `160, 4, 160` | `0, -2.00, 0` | `0, 0, 0` | `0.00` | `Basalt #232832` | **`true`** |
| `CentralCombatFloor` | `Part` (Block) | `120, 0.20, 120` | `0, -0.09, 0` | `0, 0, 0` | `+0.01` | `Slate #2D3340` | `false` |
| `CenterRingPlate` | `Part` (Cylinder) | `0.20, 64, 64` | `0, -0.08, 0` | `0, 0, 90` | `+0.02` | `Metal #394150` | `false` |
| `CenterInnerDisc` | `Part` (Cylinder) | `0.20, 60, 60` | `0, -0.07, 0` | `0, 0, 90` | `+0.03` | `Slate #2D3340` | `false` |
| `EastWestAxisLine` | `Part` (Block) | `116, 0.20, 1` | `0, -0.06, 0` | `0, 0, 0` | `+0.04` | `Metal #3B4354` | `false` |
| `CoreBorder_North` | `Part` (Block) | `120, 0.20, 1` | `0, -0.06, -59.5` | `0, 0, 0` | `+0.04` | `Metal #475569` | `false` |
| `CoreBorder_South` | `Part` (Block) | `120, 0.20, 1` | `0, -0.06, 59.5` | `0, 0, 0` | `+0.04` | `Metal #475569` | `false` |
| `CoreBorder_West` | `Part` (Block) | `1, 0.20, 118` | `-59.5, -0.06, 0` | `0, 0, 0` | `+0.04` | `Metal #475569` | `false` |
| `CoreBorder_East` | `Part` (Block) | `1, 0.20, 118` | `59.5, -0.06, 0` | `0, 0, 0` | `+0.04` | `Metal #475569` | `false` |

### 4.2 `Workspace.Arena.Platforms` (12 Parts — 12 Collidable)

| Name | Class | Size (`X, Y, Z`) | Position (`X, Y, Z`) | Orientation (`LookVector` Toe) | `Top Y` | Material & Hex | Collide |
|---|---|---|---|---|---|---|---|
| `Platform_North_Back` | `Part` | `48, 8, 16` | `0, 4.00, -72` | `0, 0, 0` | `+8.00` | `Slate #3B4354` | **`true`** |
| `Platform_North_WingW` | `Part` | `16, 8, 4` | `-16, 4.00, -62` | `0, 0, 0` | `+8.00` | `Slate #3B4354` | **`true`** |
| `Platform_North_WingE` | `Part` | `16, 8, 4` | `16, 4.00, -62` | `0, 0, 0` | `+8.00` | `Slate #3B4354` | **`true`** |
| `Step_North_Center` | `Part` | `16, 4, 4` | `0, 2.00, -62` | `0, 0, 0` | `+4.00` | `Basalt #323948` | **`true`** |
| `Ramp_NorthWest` | `WedgePart` | `12, 8, 16` | `-32, 4.00, -68` | `0, 90, 0` (`Toe -> -X = -40`) | `0 → +8.00` | `Slate #475569` | **`true`** |
| `Ramp_NorthEast` | `WedgePart` | `12, 8, 16` | `32, 4.00, -68` | `0, -90, 0` (`Toe -> +X = +40`) | `0 → +8.00` | `Slate #475569` | **`true`** |
| `Platform_South_Back` | `Part` | `48, 8, 16` | `0, 4.00, 72` | `0, 0, 0` | `+8.00` | `Slate #3B4354` | **`true`** |
| `Platform_South_WingW` | `Part` | `16, 8, 4` | `-16, 4.00, 62` | `0, 0, 0` | `+8.00` | `Slate #3B4354` | **`true`** |
| `Platform_South_WingE` | `Part` | `16, 8, 4` | `16, 4.00, 62` | `0, 0, 0` | `+8.00` | `Slate #3B4354` | **`true`** |
| `Step_South_Center` | `Part` | `16, 4, 4` | `0, 2.00, 62` | `0, 0, 0` | `+4.00` | `Basalt #323948` | **`true`** |
| `Ramp_SouthWest` | `WedgePart` | `12, 8, 16` | `-32, 4.00, 68` | `0, 90, 0` (`Toe -> -X = -40`) | `0 → +8.00` | `Slate #475569` | **`true`** |
| `Ramp_SouthEast` | `WedgePart` | `12, 8, 16` | `32, 4.00, 68` | `0, -90, 0` (`Toe -> +X = +40`) | `0 → +8.00` | `Slate #475569` | **`true`** |

### 4.3 `Workspace.Arena.WaterChannels` (8 Parts — 0 Collidable)

| Name | Size (`X, Y, Z`) | Position (`X, Y, Z`) | `Top Y` | Material & Hex | Transparency | Collide |
|---|---|---|---|---|---|---|
| `ChannelCurb_NW` | `10, 0.10, 48` | `-74, 0.01, -30` | `+0.06` | `Basalt #1A2230` | `0.00` | `false` |
| `WaterSurface_NW` | `8, 0.10, 46` | `-74, 0.03, -30` | `+0.08` | `Glass #22D3EE` | `0.35` | `false` |
| `ChannelCurb_SW` | `10, 0.10, 48` | `-74, 0.01, 30` | `+0.06` | `Basalt #1A2230` | `0.00` | `false` |
| `WaterSurface_SW` | `8, 0.10, 46` | `-74, 0.03, 30` | `+0.08` | `Glass #22D3EE` | `0.35` | `false` |
| `ChannelCurb_NE` | `10, 0.10, 48` | `74, 0.01, -30` | `+0.06` | `Basalt #1A2230` | `0.00` | `false` |
| `WaterSurface_NE` | `8, 0.10, 46` | `74, 0.03, -30` | `+0.08` | `Glass #22D3EE` | `0.35` | `false` |
| `ChannelCurb_SE` | `10, 0.10, 48` | `74, 0.01, 30` | `+0.06` | `Basalt #1A2230` | `0.00` | `false` |
| `WaterSurface_SE` | `8, 0.10, 46` | `74, 0.03, 30` | `+0.08` | `Glass #22D3EE` | `0.35` | `false` |

### 4.4 `Workspace.Arena.Monuments` (8 Parts — 4 Orthogonal Colliders, 4 Non-Colliding Accents)

| Name | Class / Shape | Size (`X, Y, Z`) | Position (`X, Y, Z`) | Orientation | `Top Y` | Material & Hex | Collide |
|---|---|---|---|---|---|---|---|
| `FireMonument_Plinth` | `Part` | `12, 2, 12` | `-74, 1.00, 0` | `0, 0, 0` | `+2.00` | `Basalt #2A1C1B` | **`true`** |
| `FireMonument_Core` | `Part` | `8, 12, 8` | `-75, 8.00, 0` | `0, 0, 0` | `+14.00` | `Slate #D7263D` | **`true`** |
| `FireMonument_Crown` | `WedgePart` | `4, 4, 4` | `-75, 16.00, 0` | `0, 45, 0` | **`+18.00`** | `SmoothPlastic #FF6A1A` | `false` |
| `FireMonument_EmberCore` | `Part` | `2.5, 8, 2.5` | `-70.5, 7.00, 0` | `0, 45, 0` | `+11.00` | `Neon #FFB627` | `false` |
| `WaterMonument_Plinth` | `Part` | `12, 2, 12` | `74, 1.00, 0` | `0, 0, 0` | `+2.00` | `Basalt #162638` | **`true`** |
| `WaterMonument_Core` | `Part` | `8, 10, 8` | `75, 7.00, 0` | `0, 0, 0` | `+12.00` | `SmoothPlastic #1E6FD9` | **`true`** |
| `WaterMonument_Crest` | `Part` (Cylinder) | `3, 8, 8` | `75, 12.00, 0` | `0, 90, 0` | **`+16.00`** | `SmoothPlastic #2EC4B6` | `false` |
| `WaterMonument_PoolTrim` | `Part` | `2, 8, 6` | `70.5, 6.00, 0` | `0, 0, 0` | `+10.00` | `Glass #22D3EE` (`0.25`) | `false` |

### 4.5 `Workspace.Arena.Spawns` (4 `SpawnLocation`s — 0 Collidable, Stock `Duration` Preserved)

| Name | Size (`X, Y, Z`) | Position (`X, Y, Z`) | Orientation (`Faces (0,0,0)`) | `Top Y` | Material & Hex | Properties |
|---|---|---|---|---|---|---|
| `Spawn_NW` | `8, 0.20, 8` | `-48, -0.05, -48` | `0, -135, 0` | `+0.05` | `SmoothPlastic #334155` | `Neutral = true`, stock `Duration`, `CanCollide = false` |
| `Spawn_NE` | `8, 0.20, 8` | `48, -0.05, -48` | `0, 135, 0` | `+0.05` | `SmoothPlastic #334155` | `Neutral = true`, stock `Duration`, `CanCollide = false` |
| `Spawn_SW` | `8, 0.20, 8` | `-48, -0.05, 48` | `0, -45, 0` | `+0.05` | `SmoothPlastic #334155` | `Neutral = true`, stock `Duration`, `CanCollide = false` |
| `Spawn_SE` | `8, 0.20, 8` | `48, -0.05, 48` | `0, 45, 0` | `+0.05` | `SmoothPlastic #334155` | `Neutral = true`, stock `Duration`, `CanCollide = false` |

### 4.6 `Workspace.Arena.ReactiveProps` (3 Collidable Parts — Tagged `ReactiveProp`, Zero Scripts)

| Name | Size (`X, Y, Z`) | Position (`X, Y, Z`) | `Top Y` | Material & Hex | Collide | Sightline & Cover Role |
|---|---|---|---|---|---|---|
| `ReactiveBrazier_West` | `4, 4.50, 4` | `-28, 2.25, 0` | `+4.50` | `Metal #52525B` | **`true`** | Chest-high cover on West axis (`18` st clear of `X = -48` spawn line) |
| `ReactiveAltar_Center` | `4, 1.20, 4` | `0, 0.60, 0` | `+1.20` | `Slate #64748B` | **`true`** | Low central stone conduit (`3.55` st below R15 eye height `4.75`) |
| `ReactiveBasin_East` | `4, 4.50, 4` | `28, 2.25, 0` | `+4.50` | `Metal #52525B` | **`true`** | Symmetric chest-high cover on East axis (`18` st clear of `X = +48` spawn line) |

### 4.7 `Workspace.Arena.Boundaries` (8 Parts — 4 Collidable) & `Workspace.Arena.KillPlane` (1 Inert Marker)

| Name | Parent | Size (`X, Y, Z`) | Position (`X, Y, Z`) | `Top Y` | Material & Hex | Transp | Collide |
|---|---|---|---|---|---|---|---|
| `Boundary_North` | `Boundaries` | `168, 60, 4` | `0, 30.00, -82` | `+60.00` | `SmoothPlastic #FFFFFF` | `1.00` | **`true`** |
| `Boundary_South` | `Boundaries` | `168, 60, 4` | `0, 30.00, 82` | `+60.00` | `SmoothPlastic #FFFFFF` | `1.00` | **`true`** |
| `Boundary_West` | `Boundaries` | `4, 60, 160` | `-82, 30.00, 0` | `+60.00` | `SmoothPlastic #FFFFFF` | `1.00` | **`true`** |
| `Boundary_East` | `Boundaries` | `4, 60, 160` | `82, 30.00, 0` | `+60.00` | `SmoothPlastic #FFFFFF` | `1.00` | **`true`** |
| `PerimeterCurb_North` | `Boundaries` | `160, 0.60, 1` | `0, 0.30, -79.5` | `+0.60` | `Metal #475569` | `0.00` | `false` |
| `PerimeterCurb_South` | `Boundaries` | `160, 0.60, 1` | `0, 0.30, 79.5` | `+0.60` | `Metal #475569` | `0.00` | `false` |
| `PerimeterCurb_West` | `Boundaries` | `1, 0.60, 158` | `-79.5, 0.30, 0` | `+0.60` | `Metal #475569` | `0.00` | `false` |
| `PerimeterCurb_East` | `Boundaries` | `1, 0.60, 158` | `79.5, 0.30, 0` | `+0.60` | `Metal #475569` | `0.00` | `false` |
| `KillPlane` | `Arena` | `400, 4, 400` | `0, -40.00, 0` | `-38.00` | `SmoothPlastic #FF0000` | `1.00` | `false` |

---

## 5. Multi-Player & Systems Stress-Test Analysis (2, 8, and 12 Players)

| Stress Dimension | Quantitative Analysis on Revision 2 Layout (`160×160` Deck / `120×120` Core) | Risk / Pending Studio Verification |
|---|---|---|
| **1. Two-Player Combat (`Phase 1` Slice)** | `7,200` sq st/player in `120×120` core (`12,800` total). At `16` studs/s base walk speed, spawn `(±48, ±48)` to `(0, 0)` (`67.88` st) takes `4.24 s` solo, or **`2.12 s` mutual closing time** (`~1.4 s` if each uses one `14`-stud dash). `40`-stud `Ember Burst` covers `33%` of core width; `30`-stud `Tidal Pulse` covers `25%`. | Low-HP kiting around the `160×160` outer perimeter can prolong stalemates if neither player has ranged cooldowns up (see Section 6 smaller-arena evaluation). |
| **2. Eight-Player Combat** | `3,200` sq st/player total (`1,800` in core). Up to `8` active `8`-stud Steam zones (`8 × π × 8² = 1,608` sq st) cover **`11.2%`** of the `120×120` core (`6.3%` of total deck), creating meaningful choke points on platform ramps without carpeting the floor. | At 8 players on 4 neutral spawns, simultaneous respawns frequently share pads until server spawn selection exists. |
| **3. Twelve-Player Combat (`D-013` Max)** | `2,133` sq st/player total (`1,200` in core). `8` Steam zones still cap floor hazard coverage at **`11.2%`** of the core (`D-009` `maxActive = 8` prevents hazard saturation). North & South `+8` st platforms (`960` sq st × 2 = `1,920` sq st elevated) absorb `2–4` players off the central floor. | High third-party pressure near `(0, 0)`; Studio test needed for HUD/VFX readability under 12-player overlap. |
| **4. Spawn Fairness (Pad Geometry vs Assignment)** | **Pad geometry is 100% symmetric:** All 4 pads are `67.88` st from `(0,0)`, `26.83` st (`1.68 s` @ `16` st/s) from their nearest ramp toe `(±40, ±68)`, and all **6 pairwise sightlines** pass cleanly (`12` st clear of `±60` platforms, `18` st clear of `(±28,0)` pillars, `3.55` st eye clearance above `+1.20` st center altar).<br>**Assignment limit:** Roblox picks randomly among `Neutral = true` spawns (`25%` chance 2 simultaneous joiners share a pad; guaranteed sharing at `5–12` players, and no anti-spawn-camp check). | Custom server spawn selection (furthest pad from living enemies) is Developer 1 server logic (`Q-02`), not map scripts. Spawn protection stays Roblox stock default (`D-019`) pending joint decision. |
| **5. Engagement Distances** | Adjacent spawns: `96.0` st (`6.00 s` one-way walk, `3.00 s` mutual close). Diagonal spawns: `135.8` st (`4.24 s` mutual close). Ramp-to-ramp across core (`Z = -60` to `+60`): `120.0` st (`3.75 s` mutual close). | Test whether `30–40` st ability ranges feel responsive across `96` st opening distances (`T1.10`). |
| **6. Dash Movement (`T1.4`, PR #9 Unmerged)** | Temporary dash is `14` studs horizontal in `0.25 s` using a body-sized `Blockcast` that shortens on impact and never bends vertically. On flat ground (`120×120` core + East/West lanes), zero non-colliding inlays have `CanQuery = true`, so flat dashes will not snag. **However, dashing uphill into a `26.6°` `WedgePart` or into the `+1.20` st center altar / `+4.00` st step will likely stop short at the face rather than climb.** | **Not asserted compatible:** must be tested in Studio (`S10` + Section 7 Step 3 ramp/pillar/step/wall matrix) once PR #9 is tested. |
| **7. Camera Obstruction** | Platforms (`+8` st) and monuments (`+16` / `+18` st) back flush against `±80` walls, eliminating rear gaps where a `14–22` stud camera boom could get wedged behind geometry. Invisible `±80` walls have `CanCollide = true`, so Roblox's default `Poppercam` zooms in cleanly when a fighter backs against a perimeter wall. | Verify `Poppercam` zoom feel when backed against `FireMonument_Core` (`X = -71`) and `Step_North_Center` alcove in Studio. |
| **8. Elevated Combat** | `+8.00` st platform height exceeds standard R15 jump (`~7.2` st), forcing deliberate use of the 2 side ramps or the `+4.00` st center step. Under `D2-01` Revision 2's cylindrical `[-2, +6]` st Steam height band, ground-floor Steam (`Y = 0`) does not clip fighters on `+8.00` st decks. | Verify projectile/wave behavior fired from `+8.00` st decks down toward `Y = 0` once `T1.6` exists. |
| **9. Escape Routes** | Zero dead-end pockets: every platform has **3 exits** (West ramp, East ramp, front-center `+4` st drop/vault plus dropping off any front edge), and East/West `20`-stud outer lanes (`|X| ∈ [60, 70]`) wrap continuously around the `120×120` core. | Verify in 2-player and 8-player kiting drills that cornering an opponent near `(±79, ±79)` feels fair (`90°` corner with two wide orthogonal escape lanes). |
| **10. Environmental Collision** | Only `24` simple orthogonal boxes/wedges collide (`CanCollide = true`). All `29` decorative trims, water planes, monument crowns, spawn pads, and perimeter curbs set `CanCollide = false`, `CanQuery = false`, `CanTouch = false`. | Verify zero seam catches at platform-to-ramp joints (`X = ±24, Y = +8.00`) in Studio. |
| **11. Mobile & Small-Screen Visibility** | High value contrast between `#2D3340` core slate, `#232832` outer basalt, `#475569` visible perimeter curbs, `#FF6A1A` West Fire landmark, and `#22D3EE` East Water channels/landmark gives instant compass orientation on `5.5–6.5"` phone screens without fine detail noise. | Verify floor contrast in Studio Mobile Emulator (`iPhone` / `720p` viewport). |

---

## 6. Evaluation: Should Phase 1 Use a Smaller Arena Configuration?

Because Phase 1's vertical slice initially tests **2-player combat (`T1.10`)** while architecture targets **8–12 players (`D-013`)**, we compare three footprint options:

| Configuration | Walkable Footprint | Max Spawn Separation (`≥ 60` st Rule) | 2-Player Pacing (`1v1`) | 8–12 Player Viability | Recommendation |
|---|---|---|---|---|---|
| **Option A — Full Confluence (`160 × 160` deck, `120 × 120` core)** | `25,600` sq st (`14,400` core) | `96.0` st edge / `135.8` st diag (**Passes**) | Good (`2.12 s` mutual close), though outer `20`-stud perimeter allows wide kiting | **Ideal** (`2,133–3,200` sq st/player; fits ramps & water channels cleanly) | **Recommended baseline** (matches `WP-A` `120×120` core spec) |
| **Option B — Compact Duel Collar (`108 × 108` temporary inner walls inside the same map)** | `11,664` sq st (spawns at `(±38, ±38)`) | `76.0` st edge / `107.5` st diag (**Passes `≥ 60` st**) | **Tighter 1v1 pressure** (`1.68 s` mutual close; less perimeter kiting) | Crowded at `12` players (`972` sq st/player); cuts off outer water channels & platforms | **Optional 4-part Studio toggle** only if `T1.10` 2-player tests feel too spacious |
| **Option C — Micro Duel Ring (`80 × 80`)** | `6,400` sq st (spawns at `(±28, ±28)`) | `56.0` st edge (**Fails `≥ 60` st edge rule**) | Immediate brawl, zero ranged neutral | Unusable for 8–12 players (`533` sq st/player; 8 Steam clouds cover `25%` of map) | **Rejected** |

**Provisional Recommendation:** Keep **Option A (`160 × 160` deck with the unobstructed `120 × 120` central combat square)** as the canonical `D2-02` blockout because it honors every `WP-A` requirement (`120 × 120` core, platforms, water channels, monuments, `≥ 60` st spawns) in just `53` anchored parts while scaling straight to 8–12 players without rebuilding the map. If two-player `T1.10` testing reveals excessive perimeter kiting, both developers can decide (`D-018` / `Q-02`) whether to enable temporary inner duel barriers (`Option B`) for 1v1 rounds.

---

## 7. Studio Generation & Manual Verification Procedure (Human Execution Required)

> **Honesty notice:** Nothing below has been run by an agent. Report observed results (`PASS`, `FAIL`, notes, and screenshots) in PR #12.

### Step 0 — Mandatory 1-Part `WedgePart` Engine Orientation Check (Review #1)

Before running the full builder, open a blank Studio place (`File > New > Baseplate`, saved **outside** this repository, never published) and run this 4-line check in **View > Command Bar** (Edit mode):

```lua
local w = Instance.new("WedgePart")
w.Anchored, w.Size, w.CFrame, w.Parent = true, Vector3.new(12, 8, 16), CFrame.new(0, 4, 0), workspace
print("LookVector (-Z):", w.CFrame.LookVector)
```

- Inspect `workspace.WedgePart` visually in the viewport: confirm the **thin sloped toe faces `-Z` (`LookVector`)** and the **8-stud vertical back face sits on `+Z`**. Delete the test `WedgePart`, `Workspace.Baseplate`, and the template `Workspace.SpawnLocation` before Step 1. *(If your Studio build ever showed the opposite, negate `toeDir` in `addRamp` below and report it in PR #12.)*

### Step 1 — Safe Deterministic `Workspace.Arena` Command Bar Builder

The builder **aborts safely** rather than deleting existing work if `Workspace.Arena`, `Workspace.Baseplate`, or any stray `SpawnLocation` is still in `Workspace`:

```lua
local CollectionService = game:GetService("CollectionService")

assert(workspace:FindFirstChild("Arena") == nil, "Abort: Workspace.Arena already exists. Rename or remove it manually first.")
assert(workspace:FindFirstChild("Baseplate") == nil, "Abort: Remove default Workspace.Baseplate manually before building.")
for _, inst in workspace:GetDescendants() do
	assert(not inst:IsA("SpawnLocation"), "Abort: Remove stray SpawnLocation (" .. inst:GetFullName() .. ") so spawn tests stay valid.")
end

local arena = Instance.new("Folder")
arena.Name = "Arena"
arena.Parent = workspace

local function makeFolder(name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = arena
	return f
end

local floorF = makeFolder("Floor")
local platF = makeFolder("Platforms")
local waterF = makeFolder("WaterChannels")
local monF = makeFolder("Monuments")
local spawnF = makeFolder("Spawns")
local propF = makeFolder("ReactiveProps")
local boundF = makeFolder("Boundaries")

local function addPart(parent, className, name, size, cframe, mat, hex, collide, transp, shape)
	local p = Instance.new(className)
	p.Name = name
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape and p:IsA("Part") then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cframe
	p.Material = mat
	p.Color = Color3.fromHex(hex)
	p.CanCollide = collide
	if not collide then
		p.CanTouch = false
		p.CanQuery = false
	end
	p.Transparency = transp or 0
	if (transp or 0) >= 1 then
		p.CastShadow = false
	end
	p.Parent = parent
	return p
end

local function cf(x, y, z, rx, ry, rz)
	return CFrame.new(x, y, z) * CFrame.Angles(math.rad(rx or 0), math.rad(ry or 0), math.rad(rz or 0))
end

-- 4.1 Floor (9 parts: 1 collidable, 8 non-colliding staggered Top Y)
addPart(floorF, "Part", "OuterBaseSlab", Vector3.new(160, 4, 160), cf(0, -2.00, 0), Enum.Material.Basalt, "#232832", true)
addPart(floorF, "Part", "CentralCombatFloor", Vector3.new(120, 0.20, 120), cf(0, -0.09, 0), Enum.Material.Slate, "#2D3340", false)
addPart(floorF, "Part", "CenterRingPlate", Vector3.new(0.20, 64, 64), cf(0, -0.08, 0, 0, 0, 90), Enum.Material.Metal, "#394150", false, 0, Enum.PartType.Cylinder)
addPart(floorF, "Part", "CenterInnerDisc", Vector3.new(0.20, 60, 60), cf(0, -0.07, 0, 0, 0, 90), Enum.Material.Slate, "#2D3340", false, 0, Enum.PartType.Cylinder)
addPart(floorF, "Part", "EastWestAxisLine", Vector3.new(116, 0.20, 1), cf(0, -0.06, 0), Enum.Material.Metal, "#3B4354", false)
addPart(floorF, "Part", "CoreBorder_North", Vector3.new(120, 0.20, 1), cf(0, -0.06, -59.5), Enum.Material.Metal, "#475569", false)
addPart(floorF, "Part", "CoreBorder_South", Vector3.new(120, 0.20, 1), cf(0, -0.06, 59.5), Enum.Material.Metal, "#475569", false)
addPart(floorF, "Part", "CoreBorder_West", Vector3.new(1, 0.20, 118), cf(-59.5, -0.06, 0), Enum.Material.Metal, "#475569", false)
addPart(floorF, "Part", "CoreBorder_East", Vector3.new(1, 0.20, 118), cf(59.5, -0.06, 0), Enum.Material.Metal, "#475569", false)

-- 4.2 Platforms & Ramps (12 collidable parts, outside 120x120 core, flush to Z = +-80)
local function addRamp(name, pos, toeDir)
	return addPart(platF, "WedgePart", name, Vector3.new(12, 8, 16), CFrame.lookAt(pos, pos + toeDir), Enum.Material.Slate, "#475569", true)
end
for _, side in { { "North", -1 }, { "South", 1 } } do
	local tag, s = side[1], side[2]
	addPart(platF, "Part", "Platform_" .. tag .. "_Back", Vector3.new(48, 8, 16), cf(0, 4.00, 72 * s), Enum.Material.Slate, "#3B4354", true)
	addPart(platF, "Part", "Platform_" .. tag .. "_WingW", Vector3.new(16, 8, 4), cf(-16, 4.00, 62 * s), Enum.Material.Slate, "#3B4354", true)
	addPart(platF, "Part", "Platform_" .. tag .. "_WingE", Vector3.new(16, 8, 4), cf(16, 4.00, 62 * s), Enum.Material.Slate, "#3B4354", true)
	addPart(platF, "Part", "Step_" .. tag .. "_Center", Vector3.new(16, 4, 4), cf(0, 2.00, 62 * s), Enum.Material.Basalt, "#323948", true)
	addRamp("Ramp_" .. tag .. "West", Vector3.new(-32, 4.00, 68 * s), Vector3.new(-1, 0, 0))
	addRamp("Ramp_" .. tag .. "East", Vector3.new(32, 4.00, 68 * s), Vector3.new(1, 0, 0))
end

-- 4.3 Water Channels (8 non-colliding parts, Top Y = +0.06 curb / +0.08 water)
for _, q in { { "NW", -74, -30 }, { "SW", -74, 30 }, { "NE", 74, -30 }, { "SE", 74, 30 } } do
	addPart(waterF, "Part", "ChannelCurb_" .. q[1], Vector3.new(10, 0.10, 48), cf(q[2], 0.01, q[3]), Enum.Material.Basalt, "#1A2230", false)
	addPart(waterF, "Part", "WaterSurface_" .. q[1], Vector3.new(8, 0.10, 46), cf(q[2], 0.03, q[3]), Enum.Material.Glass, "#22D3EE", false, 0.35)
end

-- 4.4 Monuments (8 parts: 4 orthogonal colliders, 4 non-colliding accents; flush to X = +-80)
addPart(monF, "Part", "FireMonument_Plinth", Vector3.new(12, 2, 12), cf(-74, 1.00, 0), Enum.Material.Basalt, "#2A1C1B", true)
addPart(monF, "Part", "FireMonument_Core", Vector3.new(8, 12, 8), cf(-75, 8.00, 0), Enum.Material.Slate, "#D7263D", true)
addPart(monF, "WedgePart", "FireMonument_Crown", Vector3.new(4, 4, 4), cf(-75, 16.00, 0, 0, 45, 0), Enum.Material.SmoothPlastic, "#FF6A1A", false)
addPart(monF, "Part", "FireMonument_EmberCore", Vector3.new(2.5, 8, 2.5), cf(-70.5, 7.00, 0, 0, 45, 0), Enum.Material.Neon, "#FFB627", false)
addPart(monF, "Part", "WaterMonument_Plinth", Vector3.new(12, 2, 12), cf(74, 1.00, 0), Enum.Material.Basalt, "#162638", true)
addPart(monF, "Part", "WaterMonument_Core", Vector3.new(8, 10, 8), cf(75, 7.00, 0), Enum.Material.SmoothPlastic, "#1E6FD9", true)
addPart(monF, "Part", "WaterMonument_Crest", Vector3.new(3, 8, 8), cf(75, 12.00, 0, 0, 90, 0), Enum.Material.SmoothPlastic, "#2EC4B6", false, 0, Enum.PartType.Cylinder)
addPart(monF, "Part", "WaterMonument_PoolTrim", Vector3.new(2, 8, 6), cf(70.5, 6.00, 0), Enum.Material.Glass, "#22D3EE", false, 0.25)

-- 4.5 Spawns (4 Neutral SpawnLocations, stock Duration preserved per D-019)
for _, sd in { { "Spawn_NW", -48, -48 }, { "Spawn_NE", 48, -48 }, { "Spawn_SW", -48, 48 }, { "Spawn_SE", 48, 48 } } do
	local pos = Vector3.new(sd[2], -0.05, sd[3])
	local look = CFrame.lookAt(pos, Vector3.new(0, -0.05, 0))
	local sp = addPart(spawnF, "SpawnLocation", sd[1], Vector3.new(8, 0.20, 8), look, Enum.Material.SmoothPlastic, "#334155", false)
	sp.Neutral = true
	for _, child in sp:GetChildren() do
		if child:IsA("Decal") then
			child:Destroy()
		end
	end
end

-- 4.6 ReactiveProps (3 collidable parts tagged ReactiveProp, zero scripts)
local rp1 = addPart(propF, "Part", "ReactiveBrazier_West", Vector3.new(4, 4.50, 4), cf(-28, 2.25, 0), Enum.Material.Metal, "#52525B", true)
local rp2 = addPart(propF, "Part", "ReactiveAltar_Center", Vector3.new(4, 1.20, 4), cf(0, 0.60, 0), Enum.Material.Slate, "#64748B", true)
local rp3 = addPart(propF, "Part", "ReactiveBasin_East", Vector3.new(4, 4.50, 4), cf(28, 2.25, 0), Enum.Material.Metal, "#52525B", true)
for _, prop in { rp1, rp2, rp3 } do
	CollectionService:AddTag(prop, "ReactiveProp")
end

-- 4.7 Boundaries (4 collidable walls + 4 visible non-colliding curbs) & inert KillPlane marker
addPart(boundF, "Part", "Boundary_North", Vector3.new(168, 60, 4), cf(0, 30, -82), Enum.Material.SmoothPlastic, "#FFFFFF", true, 1)
addPart(boundF, "Part", "Boundary_South", Vector3.new(168, 60, 4), cf(0, 30, 82), Enum.Material.SmoothPlastic, "#FFFFFF", true, 1)
addPart(boundF, "Part", "Boundary_West", Vector3.new(4, 60, 160), cf(-82, 30, 0), Enum.Material.SmoothPlastic, "#FFFFFF", true, 1)
addPart(boundF, "Part", "Boundary_East", Vector3.new(4, 60, 160), cf(82, 30, 0), Enum.Material.SmoothPlastic, "#FFFFFF", true, 1)
addPart(boundF, "Part", "PerimeterCurb_North", Vector3.new(160, 0.60, 1), cf(0, 0.30, -79.5), Enum.Material.Metal, "#475569", false)
addPart(boundF, "Part", "PerimeterCurb_South", Vector3.new(160, 0.60, 1), cf(0, 0.30, 79.5), Enum.Material.Metal, "#475569", false)
addPart(boundF, "Part", "PerimeterCurb_West", Vector3.new(1, 0.60, 158), cf(-79.5, 0.30, 0), Enum.Material.Metal, "#475569", false)
addPart(boundF, "Part", "PerimeterCurb_East", Vector3.new(1, 0.60, 158), cf(79.5, 0.30, 0), Enum.Material.Metal, "#475569", false)
addPart(arena, "Part", "KillPlane", Vector3.new(400, 4, 400), cf(0, -40, 0), Enum.Material.SmoothPlastic, "#FF0000", false, 1)

local parts, colliders = 0, 0
for _, d in arena:GetDescendants() do
	if d:IsA("BasePart") then
		parts += 1
		if d.CanCollide then
			colliders += 1
		end
	end
end
print(string.format("[Arena Builder Rev 2] Parts=%d (expected 53), Colliders=%d (expected 24)", parts, colliders))
```

### Step 2 — Required Manual Studio Checks (`S4`, `S5`, Sightline, Spawn & Dash Matrix)

1. **`S5` Rojo ownership safety:** Run `rojo serve --port 34880`, connect Studio Rojo plugin, confirm `Workspace` is absent from the change list, sync a temporary comment edit, and confirm all `53` parts of `Workspace.Arena` remain intact.
2. **`S4` Two-player local server & traversal:** Launch **Test > Clients and Servers (2 Players)**:
   - Confirm every ramp toe meets `Y = 0.00` at `|X| = 40` and every ramp crest meets `Y = +8.00` at `|X| = 24`.
   - Walk and jump up all 4 ramps and both `+4.00` st center steps; walk across all 4 water channels (`0` swimming physics); verify `0` Z-fighting flicker on the center ring and axis line; back against monuments, platforms, and `±80` walls to verify camera behavior.
   - Stand on each spawn pad and visually confirm unobstructed eye-level sightlines to all 3 other pads.
   - Test simultaneous 2-player join and `6+` respawns (`ServerStorage.CombatDebug` on `main`) to observe how often stock random neutral spawning shares a pad.
3. **Pending `S10` Dash geometry check (run on `go/directional-dash` or once PR #9 merges):** Dash uphill, downhill, and diagonally across ramp toes, against the `+1.20` st center altar and `+4.00` st step, past `(±28, 0)` pillars, past monument faces, and straight into `±80` walls/corners.
4. **Pending Out-of-Bounds / `KillPlane` check (once server fall handling exists):** Teleport a test character outside `±84` above `KillPlane` (`Y = -30`) and verify server fall/death recovery.
5. **Mobile viewport check & screenshot handoff:** Preview floor/landmark readability in Studio Device Emulator (`Phone` landscape), capture a top-down screenshot from `(0, 210, 0)`, and export `Workspace.Arena` (`Save to File...`) **outside Git** for handoff.
