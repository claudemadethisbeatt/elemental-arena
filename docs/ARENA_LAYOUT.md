# The Confluence — Arena Blockout Specification (`D2-02` / `WP-A` / `T1.9`)

> **Status:** **Provisional** design and coordinate specification.
> **Package state:** **REVIEW (layout only)** — authored via the documented `D2-02` no-Studio fallback (`docs/DEVELOPER2_TASKS.md`) so the exact geometry can be reviewed and generated deterministically in Roblox Studio by a human developer. No Studio test (`S4`, `S5`) is claimed passed yet.
> **Constraint acceptance (`D-018`):** Developer 2 accepts the `D-018` and `WP-A` constraints: all map geometry lives exclusively in Studio under `Workspace.Arena`, uses original plain-material anchored parts only, contains zero scripts or remotes, never commits `.rbxl` / `.rbxm` binaries to Git, and modifies nothing in `src/`, `tests/`, or shared interfaces.

Top-down architectural diagram and elevation cross-section:
[`../art/concepts/the-confluence-topdown.svg`](../art/concepts/the-confluence-topdown.svg)

---

## 1. Design Goals & Player-Count Scaling (Provisional)

**The Confluence** is a neutral stone-and-metal meeting ground flanked by Fire and Water landmarks (`docs/ART_DIRECTION.md`). It is sized to solve two requirements at once:

1. **2-Player Vertical Slice (`Phase 1`):** An unmistakable **120 × 120 stud** open central combat square (`X ∈ [-60, +60]`, `Z ∈ [-60, +60]`) with an inlaid 32-stud-radius center ring keeps 1v1 duels fast, readable, and within ~1.5–2 seconds of closing distance.
2. **8–12 Player Target (`D-013`):** A **20-stud outer perimeter deck** expands the total walkable footprint to **160 × 160 studs** (`X ∈ [-80, +80]`, `Z ∈ [-80, +80]`), adding North/South elevated flanking platforms (`+8` studs high) and East/West perimeter lanes so 8–12 players can disengage, rotate, and contest high ground without feeling cramped or snagged on clutter.

### Core Readability & Physics Guarantees

- **Neutral floor contrast:** Medium-dark slate (`#2D3340`) central stone and darker basalt (`#232832`) outer trim ensure saturated Fire (`#FF6A1A`, `#FFB627`), Water (`#1E6FD9`, `#22D3EE`), and white-grey Steam telegraphs remain readable at a glance.
- **Dash wall-sweep safety (`ARCHITECTURE.md` §9):** Every collidable wall and platform face is orthogonal or a clean `26.6°` (`atan(8/16)`) ramp wedge. Decorative floor inlays and water planes sit flush (`CanCollide = false` over solid stone beds) so `Blockcast` sweeps never catch on micro-lips.
- **Low part count:** **39 anchored parts total** (0 unanchored parts, 0 meshes/textures required for blockout, 0 scripts).

---

## 2. Workspace Hierarchy

Everything lives inside `Workspace.Arena` so Rojo (`default.project.json` maps only `ReplicatedStorage.Shared`, `ServerScriptService.Server`, and `StarterPlayer.StarterPlayerScripts.Client`) never touches it:

```text
Workspace
└── Arena (Folder)
    ├── Floor (Folder)            -- 7 anchored parts: main slab, 120x120 combat inlay, center ring slabs
    ├── Platforms (Folder)        -- 8 anchored parts: North & South +8 stud decks, 4 WedgePart ramps, 2 back step ledges
    ├── WaterChannels (Folder)    -- 4 anchored parts: West & East solid stone beds + shallow cosmetic water surfaces
    ├── Monuments (Folder)        -- 8 anchored parts: West Fire Monument (4 parts) & East Water Monument (4 parts)
    ├── Spawns (Folder)           -- 4 anchored SpawnLocations: Spawn_NW, Spawn_NE, Spawn_SW, Spawn_SE
    ├── ReactiveProps (Folder)    -- 3 anchored parts tagged "ReactiveProp" via CollectionService (no scripts)
    ├── Boundaries (Folder)       -- 4 anchored invisible perimeter walls (CanCollide = true, Transparency = 1)
    └── KillPlane (Part)          -- 1 anchored safety plane below the arena at Y = -40
```

---

## 3. Master Dimensions Summary (Provisional)

| Zone / Feature | Footprint (`X × Z` studs) | Top Elevation (`Y` studs) | Notes |
|---|---|---|---|
| **Central Combat Square** | `120 × 120` (`-60..+60`, `-60..+60`) | `0.0` | Primary flat fighting floor; zero obstructions except 3 clean `ReactiveProp` pillars along `Z = 0` |
| **Total Walkable Deck** | `160 × 160` (`-80..+80`, `-80..+80`) | `0.0` | Outer 20-stud ring provides flanking space for 8–12 players |
| **North & South Platforms** | `48 × 20` each (`X: -24..+24`, `Z: ±44..±64`) | `+8.0` | Within 6–10 stud spec; reachable via 2 opposing side ramps + 1 rear `+4.0` stud jump step |
| **Platform Side Ramps (×4)** | `16 × 12` each (`X: ±24..±40`, `Z: ±48..±60`) | `0.0 → +8.0` | `26.6°` slope; smooth R15 walk-up and dash-up from both East and West approaches |
| **Platform Rear Steps (×2)** | `24 × 8` each (`X: -12..+12`, `Z: ±64..±72`) | `+4.0` | Third vertical route onto/off each platform via standard R15 jump (`~7.2` stud jump height) |
| **Water Channels (West & East)** | `8 × 112` each (`X: ±68..±76`, `Z: -56..+56`) | `-0.1` cosmetic / `0.0` collider | Shallow translucent cyan trim over solid floor collider; purely cosmetic (no Roblox Terrain swim state) |
| **Fire & Water Monuments** | `12 × 12` footprint (`X = -70` and `X = +70`, `Z = 0`) | `+18.0` (Fire) / `+16.0` (Water) | Bridges the middle of each water channel; clear directional orientation landmarks |
| **SpawnLocations (×4)** | `8 × 8` pads at `(±55, 0, ±55)` | `0.05` (flush) | `110` studs edge-to-edge, `155.6` studs diagonally (exceeds `≥ 60` stud requirement) |
| **Boundary Walls (×4)** | Inner faces at `X = ±80`, `Z = ±80` (`4` studs thick) | `0.0 → +60.0` | `Transparency = 1`, `CanCollide = true`, `CastShadow = false` |
| **KillPlane** | `400 × 400` (`4` studs thick) | `-38.0` (center `Y = -40.0`) | Catches any out-of-bounds physics edge case well beyond the boundary walls |

---

## 4. Complete Part Coordinate Table (Provisional)

Origin `(0, 0, 0)` is the exact center of the walkable combat floor surface (`Y = 0.0`). All parts have `Anchored = true`.

### 4.1 `Workspace.Arena.Floor` (7 Parts)

| Name | Class | Size (`X, Y, Z`) | Position (`X, Y, Z`) | Material | Hex Color | CanCollide | Notes |
|---|---|---|---|---|---|---|---|
| `OuterBaseSlab` | `Part` | `160, 4, 160` | `0, -2.0, 0` | `Basalt` | `#232832` | `true` | Primary collision floor (`Y = 0.0` top surface) |
| `CentralCombatFloor` | `Part` | `120, 0.2, 120` | `0, -0.08, 0` | `Slate` | `#2D3340` | `false` | Flush `+0.02` visual inlay marking the 120×120 arena (`CanCollide = false` avoids micro-seam hits) |
| `CenterRingPlate` | `Part` (Cylinder) | `0.2, 64, 64` | `0, -0.06, 0` (`Orient: 0, 0, 90`) | `Metal` | `#394150` | `false` | 32-stud-radius subtle metallic ring accent |
| `CenterInnerDisc` | `Part` (Cylinder) | `0.2, 60, 60` | `0, -0.05, 0` (`Orient: 0, 0, 90`) | `Slate` | `#2D3340` | `false` | Creates crisp 2-stud metallic ring outline |
| `BorderTrim_North` | `Part` | `122, 0.2, 1` | `0, -0.06, -60.5` | `Metal` | `#475569` | `false` | Marks northern 120×120 boundary visually |
| `BorderTrim_South` | `Part` | `122, 0.2, 1` | `0, -0.06, 60.5` | `Metal` | `#475569` | `false` | Marks southern 120×120 boundary visually |
| `EastWestAxisLine` | `Part` | `116, 0.2, 1` | `0, -0.05, 0` | `Metal` | `#3B4354` | `false` | Subtle Fire-to-Water centerline guide |

### 4.2 `Workspace.Arena.Platforms` (8 Parts)

Note on `WedgePart` orientation in Roblox: a `WedgePart` of `Size = (W, H, L)` slopes upward toward its local `-Z` back face (`+Z` is the thin toe, `-Z` is the full-height vertical back). Rotating around `Y` by `+90°` places the full-height vertical back on `-X` (sloping up East-to-West); rotating by `-90°` places the full-height vertical back on `+X` (sloping up West-to-East). Thus `Size = (12, 8, 16)` rotated `±90°` yields a `16`-stud run along `X`, `8`-stud rise along `Y`, and `12`-stud width along `Z`.

| Name | Class | Size (`X, Y, Z`) | Position (`X, Y, Z`) | Orientation (`X, Y, Z`) | Material | Hex Color | CanCollide |
|---|---|---|---|---|---|---|---|
| `Platform_North` | `Part` | `48, 8, 20` | `0, 4.0, -54` | `0, 0, 0` | `Slate` | `#3B4354` | `true` |
| `Ramp_NorthWest` | `WedgePart` | `12, 8, 16` | `-32, 4.0, -54` | `0, -90, 0` | `Slate` | `#475569` | `true` |
| `Ramp_NorthEast` | `WedgePart` | `12, 8, 16` | `32, 4.0, -54` | `0, 90, 0` | `Slate` | `#475569` | `true` |
| `Step_NorthBack` | `Part` | `24, 4, 8` | `0, 2.0, -68` | `0, 0, 0` | `Basalt` | `#323948` | `true` |
| `Platform_South` | `Part` | `48, 8, 20` | `0, 4.0, 54` | `0, 0, 0` | `Slate` | `#3B4354` | `true` |
| `Ramp_SouthWest` | `WedgePart` | `12, 8, 16` | `-32, 4.0, 54` | `0, -90, 0` | `Slate` | `#475569` | `true` |
| `Ramp_SouthEast` | `WedgePart` | `12, 8, 16` | `32, 4.0, 54` | `0, 90, 0` | `Slate` | `#475569` | `true` |
| `Step_SouthBack` | `Part` | `24, 4, 8` | `0, 2.0, 68` | `0, 0, 0` | `Basalt` | `#323948` | `true` |

### 4.3 `Workspace.Arena.WaterChannels` (4 Parts — Cosmetic Only)

| Name | Class | Size (`X, Y, Z`) | Position (`X, Y, Z`) | Material | Hex Color | Transparency | CanCollide |
|---|---|---|---|---|---|---|---|
| `ChannelCurb_West` | `Part` | `10, 0.3, 114` | `-72, 0.05, 0` | `Basalt` | `#1A2230` | `0.0` | `false` |
| `WaterSurface_West` | `Part` | `8, 0.35, 112` | `-72, 0.10, 0` | `Glass` | `#22D3EE` | `0.35` | `false` |
| `ChannelCurb_East` | `Part` | `10, 0.3, 114` | `72, 0.05, 0` | `Basalt` | `#1A2230` | `0.0` | `false` |
| `WaterSurface_East` | `Part` | `8, 0.35, 112` | `72, 0.10, 0` | `Glass` | `#22D3EE` | `0.35` | `false` |

### 4.4 `Workspace.Arena.Monuments` (8 Parts — Non-Interactive Landmarks)

| Name | Class | Size (`X, Y, Z`) | Position (`X, Y, Z`) | Orientation (`X, Y, Z`) | Material | Hex Color | CanCollide |
|---|---|---|---|---|---|---|---|
| `FireMonument_Plinth` | `Part` | `12, 2, 12` | `-70, 1.0, 0` | `0, 0, 0` | `Basalt` | `#2A1C1B` | `true` |
| `FireMonument_Spire` | `Part` | `5, 12, 5` | `-70, 8.0, 0` | `0, 45, 0` | `Slate` | `#D7263D` | `true` |
| `FireMonument_Crown` | `WedgePart` | `4, 4, 4` | `-70, 16.0, 0` | `0, 45, 0` | `SmoothPlastic` | `#FF6A1A` | `true` |
| `FireMonument_EmberCore` | `Part` | `2.5, 6, 2.5` | `-67, 7.0, 0` | `0, 45, 0` | `Neon` | `#FFB627` | `false` |
| `WaterMonument_Plinth` | `Part` | `12, 2, 12` | `70, 1.0, 0` | `0, 0, 0` | `Basalt` | `#162638` | `true` |
| `WaterMonument_ColumnL` | `Part` | `3, 11, 3` | `70, 7.5, -3.5` | `0, 0, 0` | `SmoothPlastic` | `#1E6FD9` | `true` |
| `WaterMonument_ColumnR` | `Part` | `3, 11, 3` | `70, 7.5, 3.5` | `0, 0, 0` | `SmoothPlastic` | `#1E6FD9` | `true` |
| `WaterMonument_Crest` | `Part` (Cylinder) | `3, 10, 10` | `70, 13.0, 0` | `0, 90, 0` | `SmoothPlastic` | `#2EC4B6` | `true` |

### 4.5 `Workspace.Arena.Spawns` (4 `SpawnLocation` Instances)

All spawns use `Anchored = true`, `Neutral = true`, `Duration = 0` (no stock Roblox `ForceField` unless server combat lifecycle explicitly manages invulnerability), `CanCollide = false` (flush pad so fighters never trip on a 1-stud spawn brick), and hide the default decal.

| Name | Size (`X, Y, Z`) | Position (`X, Y, Z`) | Facing (`Orientation.Y`) | Material | Hex Color |
|---|---|---|---|---|---|
| `Spawn_NW` | `8, 0.2, 8` | `-55, -0.04, -55` | `-135°` (faces `(0, 0, 0)`) | `SmoothPlastic` | `#334155` |
| `Spawn_NE` | `8, 0.2, 8` | `55, -0.04, -55` | `135°` (faces `(0, 0, 0)`) | `SmoothPlastic` | `#334155` |
| `Spawn_SW` | `8, 0.2, 8` | `-55, -0.04, 55` | `-45°` (faces `(0, 0, 0)`) | `SmoothPlastic` | `#334155` |
| `Spawn_SE` | `8, 0.2, 8` | `55, -0.04, 55` | `45°` (faces `(0, 0, 0)`) | `SmoothPlastic` | `#334155` |

### 4.6 `Workspace.Arena.ReactiveProps` (3 Parts — Tagged `ReactiveProp`, Zero Scripts)

Each part has the `CollectionService` tag `ReactiveProp`, `Anchored = true`, `CanCollide = true`, simple rectangular box collision, and **zero child scripts**.

| Name | Size (`X, Y, Z`) | Position (`X, Y, Z`) | Material | Hex Color | Gameplay Purpose (Phase 2+ Ready, Phase 1 Cover) |
|---|---|---|---|---|---|
| `ReactiveBrazier_West` | `4, 5, 4` | `-32, 2.5, 0` | `Metal` | `#52525B` | Waist-to-chest stone/metal brazier pillar on West mid-axis |
| `ReactiveConduit_Center` | `4, 4, 4` | `0, 2.0, 0` | `Slate` | `#64748B` | Low central altar stone; breaks straight projectile spam without hiding R15 upper torsos |
| `ReactiveBasin_East` | `4, 5, 4` | `32, 2.5, 0` | `Metal` | `#52525B` | Symmetric waist-to-chest stone/metal basin pillar on East mid-axis |

### 4.7 `Workspace.Arena.Boundaries` & `Workspace.Arena.KillPlane` (5 Parts)

| Name | Parent | Size (`X, Y, Z`) | Position (`X, Y, Z`) | CanCollide | Transparency | CastShadow |
|---|---|---|---|---|---|---|
| `Boundary_North` | `Boundaries` | `168, 60, 4` | `0, 30.0, -82` | `true` | `1.0` | `false` |
| `Boundary_South` | `Boundaries` | `168, 60, 4` | `0, 30.0, 82` | `true` | `1.0` | `false` |
| `Boundary_West` | `Boundaries` | `4, 60, 160` | `-82, 30.0, 0` | `true` | `1.0` | `false` |
| `Boundary_East` | `Boundaries` | `4, 60, 160` | `82, 30.0, 0` | `true` | `1.0` | `false` |
| `KillPlane` | `Arena` | `400, 4, 400` | `0, -40.0, 0` | `false` | `1.0` | `false` |

---

## 5. Spawn Fairness & Sightline Justification

1. **Exact geometric symmetry:** The four spawns sit at `(±55, 0, ±55)` — exact 90° and 180° rotational/mirror symmetry across both `X` and `Z` axes:
   - **Adjacent edge spacing:** `110.0` studs (`≥ 60` stud requirement).
   - **Opposite diagonal spacing:** `√(110² + 110²) = 155.56` studs (`≥ 60` stud requirement).
2. **Equal distance to tactical objectives:**
   - Distance from any spawn `(±55, ±55)` to the nearest platform ramp toe `(±40, ±54)` is **15.03 studs** (~0.94 s at 16 studs/s walk speed) for all four corners.
   - Distance from any spawn to center `(0, 0)` is **77.78 studs**.
   - Distance from West spawns (`NW`, `SW`) to `ReactiveBrazier_West (-32, 0)` equals distance from East spawns (`NE`, `SE`) to `ReactiveBasin_East (+32, 0)` (**59.61 studs**).
3. **Unobstructed sightlines:** Every spawn faces `(0, 0, 0)`. Because the `+8` stud platforms sit along North/South centers (`X ∈ [-24, +24]`) and the monuments sit outside the combat square (`X = ±70`), all four corner spawns have direct line-of-sight across the central combat floor and to all three other spawns on round start.
4. **Lighting fairness (`ART_DIRECTION.md`):** Soft high-angle daylight (`ClockTime = 13.5`, `GeographicLatitude = 35`, `Brightness = 2.0`, `Atmosphere.Density = 0.22`, no heavy bloom) avoids blinding glare toward either West or East fighters.

---

## 6. Studio Generation & Verification Instructions (For Human Execution)

Because agents do not operate Roblox Studio directly (`AGENTS.md`, `docs/DEVELOPER2_ONBOARDING.md` §8), follow these steps in Roblox Studio to build and verify `Workspace.Arena` in under two minutes:

### Step 1 — Open a Local Place Copy (`Option A`, Outside Git)

1. Open Roblox Studio and select **File > New > Baseplate**.
2. Remove the default `Workspace.Baseplate` and default `Workspace.SpawnLocation` (the Command Bar script below can also clean them if you prefer, or keep your place clean first).
3. Save the place **outside this repository**, e.g. `C:\Users\<you>\Documents\Elemental-Arena-places\dev2-confluence.rbxl` (**never** inside `elemental-arena/` and **never** use *Publish to Roblox*).

### Step 2 — Generate `Workspace.Arena` Deterministically via Studio Command Bar

Paste and run the following snippet in Studio's **View > Command Bar** (Edit mode, not Play mode). It creates the exact 39-part `Workspace.Arena` hierarchy from Section 4 with zero scripts and tags the three `ReactiveProp` parts:

```lua
local CollectionService = game:GetService("CollectionService")

local existing = workspace:FindFirstChild("Arena")
if existing then
	existing:Destroy()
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

local floorFolder = makeFolder("Floor")
local platformsFolder = makeFolder("Platforms")
local waterFolder = makeFolder("WaterChannels")
local monumentsFolder = makeFolder("Monuments")
local spawnsFolder = makeFolder("Spawns")
local propsFolder = makeFolder("ReactiveProps")
local boundsFolder = makeFolder("Boundaries")

local function addPart(parent, className, name, size, pos, orient, mat, hex, collide, transp, shape)
	local p = Instance.new(className)
	p.Name = name
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape and p:IsA("Part") then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = CFrame.new(pos) * CFrame.Angles(
		math.rad(orient.X),
		math.rad(orient.Y),
		math.rad(orient.Z)
	)
	p.Material = mat
	p.Color = Color3.fromHex(hex)
	p.CanCollide = collide
	p.Transparency = transp or 0
	if (transp or 0) >= 1 then
		p.CastShadow = false
	end
	p.Parent = parent
	return p
end

-- 4.1 Floor (7)
addPart(floorFolder, "Part", "OuterBaseSlab", Vector3.new(160, 4, 160), Vector3.new(0, -2, 0), Vector3.zero, Enum.Material.Basalt, "#232832", true)
addPart(floorFolder, "Part", "CentralCombatFloor", Vector3.new(120, 0.2, 120), Vector3.new(0, -0.08, 0), Vector3.zero, Enum.Material.Slate, "#2D3340", false)
addPart(floorFolder, "Part", "CenterRingPlate", Vector3.new(0.2, 64, 64), Vector3.new(0, -0.06, 0), Vector3.new(0, 0, 90), Enum.Material.Metal, "#394150", false, 0, Enum.PartType.Cylinder)
addPart(floorFolder, "Part", "CenterInnerDisc", Vector3.new(0.2, 60, 60), Vector3.new(0, -0.05, 0), Vector3.new(0, 0, 90), Enum.Material.Slate, "#2D3340", false, 0, Enum.PartType.Cylinder)
addPart(floorFolder, "Part", "BorderTrim_North", Vector3.new(122, 0.2, 1), Vector3.new(0, -0.06, -60.5), Vector3.zero, Enum.Material.Metal, "#475569", false)
addPart(floorFolder, "Part", "BorderTrim_South", Vector3.new(122, 0.2, 1), Vector3.new(0, -0.06, 60.5), Vector3.zero, Enum.Material.Metal, "#475569", false)
addPart(floorFolder, "Part", "EastWestAxisLine", Vector3.new(116, 0.2, 1), Vector3.new(0, -0.05, 0), Vector3.zero, Enum.Material.Metal, "#3B4354", false)

-- 4.2 Platforms & Ramps (8)
addPart(platformsFolder, "Part", "Platform_North", Vector3.new(48, 8, 20), Vector3.new(0, 4, -54), Vector3.zero, Enum.Material.Slate, "#3B4354", true)
addPart(platformsFolder, "WedgePart", "Ramp_NorthWest", Vector3.new(12, 8, 16), Vector3.new(-32, 4, -54), Vector3.new(0, -90, 0), Enum.Material.Slate, "#475569", true)
addPart(platformsFolder, "WedgePart", "Ramp_NorthEast", Vector3.new(12, 8, 16), Vector3.new(32, 4, -54), Vector3.new(0, 90, 0), Enum.Material.Slate, "#475569", true)
addPart(platformsFolder, "Part", "Step_NorthBack", Vector3.new(24, 4, 8), Vector3.new(0, 2, -68), Vector3.zero, Enum.Material.Basalt, "#323948", true)
addPart(platformsFolder, "Part", "Platform_South", Vector3.new(48, 8, 20), Vector3.new(0, 4, 54), Vector3.zero, Enum.Material.Slate, "#3B4354", true)
addPart(platformsFolder, "WedgePart", "Ramp_SouthWest", Vector3.new(12, 8, 16), Vector3.new(-32, 4, 54), Vector3.new(0, -90, 0), Enum.Material.Slate, "#475569", true)
addPart(platformsFolder, "WedgePart", "Ramp_SouthEast", Vector3.new(12, 8, 16), Vector3.new(32, 4, 54), Vector3.new(0, 90, 0), Enum.Material.Slate, "#475569", true)
addPart(platformsFolder, "Part", "Step_SouthBack", Vector3.new(24, 4, 8), Vector3.new(0, 2, 68), Vector3.zero, Enum.Material.Basalt, "#323948", true)

-- 4.3 Water Channels (4)
addPart(waterFolder, "Part", "ChannelCurb_West", Vector3.new(10, 0.3, 114), Vector3.new(-72, 0.05, 0), Vector3.zero, Enum.Material.Basalt, "#1A2230", false)
addPart(waterFolder, "Part", "WaterSurface_West", Vector3.new(8, 0.35, 112), Vector3.new(-72, 0.10, 0), Vector3.zero, Enum.Material.Glass, "#22D3EE", false, 0.35)
addPart(waterFolder, "Part", "ChannelCurb_East", Vector3.new(10, 0.3, 114), Vector3.new(72, 0.05, 0), Vector3.zero, Enum.Material.Basalt, "#1A2230", false)
addPart(waterFolder, "Part", "WaterSurface_East", Vector3.new(8, 0.35, 112), Vector3.new(72, 0.10, 0), Vector3.zero, Enum.Material.Glass, "#22D3EE", false, 0.35)

-- 4.4 Monuments (8)
addPart(monumentsFolder, "Part", "FireMonument_Plinth", Vector3.new(12, 2, 12), Vector3.new(-70, 1, 0), Vector3.zero, Enum.Material.Basalt, "#2A1C1B", true)
addPart(monumentsFolder, "Part", "FireMonument_Spire", Vector3.new(5, 12, 5), Vector3.new(-70, 8, 0), Vector3.new(0, 45, 0), Enum.Material.Slate, "#D7263D", true)
addPart(monumentsFolder, "WedgePart", "FireMonument_Crown", Vector3.new(4, 4, 4), Vector3.new(-70, 16, 0), Vector3.new(0, 45, 0), Enum.Material.SmoothPlastic, "#FF6A1A", true)
addPart(monumentsFolder, "Part", "FireMonument_EmberCore", Vector3.new(2.5, 6, 2.5), Vector3.new(-67, 7, 0), Vector3.new(0, 45, 0), Enum.Material.Neon, "#FFB627", false)
addPart(monumentsFolder, "Part", "WaterMonument_Plinth", Vector3.new(12, 2, 12), Vector3.new(70, 1, 0), Vector3.zero, Enum.Material.Basalt, "#162638", true)
addPart(monumentsFolder, "Part", "WaterMonument_ColumnL", Vector3.new(3, 11, 3), Vector3.new(70, 7.5, -3.5), Vector3.zero, Enum.Material.SmoothPlastic, "#1E6FD9", true)
addPart(monumentsFolder, "Part", "WaterMonument_ColumnR", Vector3.new(3, 11, 3), Vector3.new(70, 7.5, 3.5), Vector3.zero, Enum.Material.SmoothPlastic, "#1E6FD9", true)
addPart(monumentsFolder, "Part", "WaterMonument_Crest", Vector3.new(3, 10, 10), Vector3.new(70, 13, 0), Vector3.new(0, 90, 0), Enum.Material.SmoothPlastic, "#2EC4B6", true, 0, Enum.PartType.Cylinder)

-- 4.5 Spawns (4)
local spawnDefs = {
	{ "Spawn_NW", Vector3.new(-55, -0.04, -55), -135 },
	{ "Spawn_NE", Vector3.new(55, -0.04, -55), 135 },
	{ "Spawn_SW", Vector3.new(-55, -0.04, 55), -45 },
	{ "Spawn_SE", Vector3.new(55, -0.04, 55), 45 },
}
for _, def in spawnDefs do
	local s = addPart(spawnsFolder, "SpawnLocation", def[1], Vector3.new(8, 0.2, 8), def[2], Vector3.new(0, def[3], 0), Enum.Material.SmoothPlastic, "#334155", false)
	s.Neutral = true
	s.Duration = 0
	for _, child in s:GetChildren() do
		if child:IsA("Decal") then
			child:Destroy()
		end
	end
end

-- 4.6 ReactiveProps (3)
local p1 = addPart(propsFolder, "Part", "ReactiveBrazier_West", Vector3.new(4, 5, 4), Vector3.new(-32, 2.5, 0), Vector3.zero, Enum.Material.Metal, "#52525B", true)
local p2 = addPart(propsFolder, "Part", "ReactiveConduit_Center", Vector3.new(4, 4, 4), Vector3.new(0, 2.0, 0), Vector3.zero, Enum.Material.Slate, "#64748B", true)
local p3 = addPart(propsFolder, "Part", "ReactiveBasin_East", Vector3.new(4, 5, 4), Vector3.new(32, 2.5, 0), Vector3.zero, Enum.Material.Metal, "#52525B", true)
for _, prop in { p1, p2, p3 } do
	CollectionService:AddTag(prop, "ReactiveProp")
end

-- 4.7 Boundaries & KillPlane (5)
addPart(boundsFolder, "Part", "Boundary_North", Vector3.new(168, 60, 4), Vector3.new(0, 30, -82), Vector3.zero, Enum.Material.SmoothPlastic, "#FFFFFF", true, 1)
addPart(boundsFolder, "Part", "Boundary_South", Vector3.new(168, 60, 4), Vector3.new(0, 30, 82), Vector3.zero, Enum.Material.SmoothPlastic, "#FFFFFF", true, 1)
addPart(boundsFolder, "Part", "Boundary_West", Vector3.new(4, 60, 160), Vector3.new(-82, 30, 0), Vector3.zero, Enum.Material.SmoothPlastic, "#FFFFFF", true, 1)
addPart(boundsFolder, "Part", "Boundary_East", Vector3.new(4, 60, 160), Vector3.new(82, 30, 0), Vector3.zero, Enum.Material.SmoothPlastic, "#FFFFFF", true, 1)
addPart(arena, "Part", "KillPlane", Vector3.new(400, 4, 400), Vector3.new(0, -40, 0), Vector3.zero, Enum.Material.SmoothPlastic, "#FF0000", false, 1)

print("[Arena Builder] Created Workspace.Arena with", #arena:GetDescendants(), "instances.")
```

### Step 3 — Run Required Manual Studio Checks (`docs/STUDIO_TEST_PLAN.md`)

1. **Rojo sync & `S5` Ownership Safety:**
   - Run `rojo serve --port 34880` in the repository root and connect the Studio Rojo plugin on port `34880`.
   - Confirm the project name reads `elemental-arena` and the sync change list **never lists `Workspace`**.
   - Make a trivial comment edit in a local copy (revert before committing) to verify live sync updates the script while `Workspace.Arena` stays completely intact (`S5`).
2. **Two-Player Local Server (`S4` + Traversal Audit):**
   - Run **Test > Clients and Servers** (2 players, Start).
   - Confirm `[Server] ready`, `[Client] ready` on both clients, and `Humanoid.RigType == R15`.
   - Walk and jump across all 4 ramps, both rear `+4` stud steps, both water channels (confirming solid footing and zero swimming physics), around all 3 `ReactiveProp` pillars, and against all 4 invisible boundary walls without getting snagged.
3. **Top-Down Screenshot & `.rbxm` Handoff:**
   - Position the Studio camera at `(0, 210, 0)` looking straight down (`-Y`) to capture a top-down screenshot and attach it to the PR comment.
   - Right-click `Workspace.Arena` > **Save to File...** > save `TheConfluence_Blockout.rbxm` **outside the repository** for handoff to Developer 1's shared development place (or copy directly once Team Create `Option B` is enabled).
