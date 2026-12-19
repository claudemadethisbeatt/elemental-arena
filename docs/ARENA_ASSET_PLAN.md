# Arena Environment Modular Asset Plan & Prototype Geometry Specification (`D2-03`)

> **Status:** **Provisional** proposal (Revision 2) awaiting review by both human developers (`docs/DECISIONS.md`).
> **Roadmap & Scope Alignment (`docs/DEVELOPMENT_ROADMAP.md`):** Phase 1 uses the plain-material blockout from `D2-02` (`PR #12`). Decorative dressing and custom mesh imports belong to **Phase 5 (Arena and Art Pass)** and must not be applied to `Workspace.Arena` until the `D2-02` layout is playtested and approved. No Roblox asset ID is invented in this file, and no file in `src/` or `Config` is modified.

Visual diagrams:
- Modular grid & category overview: [`../art/concepts/arena-modular-kit.svg`](../art/concepts/arena-modular-kit.svg)
- Prioritized prefab orthographics (pivots & collision proxies): [`../art/concepts/modular-prefab-orthographics.svg`](../art/concepts/modular-prefab-orthographics.svg)

---

## 1. Unified Scale, Canonical Local Axes & Pivot Rule (Provisional)

Every piece in the kit obeys one spatial convention calibrated to an **R15 fighter** (`~5.5` studs tall, `~4.0` studs shoulder width, `16` studs/s base walk speed, `~7.2` studs standard jump height):

1. **Grid tiers:**
   - **Horizontal macro grid (`X`, `Z`):** **`4` studs** (`4`, `8`, `12`, `16`, `20`, `24`, `48` studs).
   - **Vertical elevation grid (`Y`):** **`2` studs** (`4`-stud jumpable steps, `8`-stud combat platforms, `12`-stud cover walls, **`>= 12` studs wide × `12` studs high** clear arch openings).
   - **Trim sub-grid:** `1` stud down to `0.10`–`0.20` stud non-colliding inlays.
2. **Canonical local-axis naming (`<SizeX>x<SizeY>x<SizeZ>`):**
   - Every dimension in this document is given in the module's **unrotated local space (`Orientation = 0, 0, 0`)**: `Size.X` (local width), `Size.Y` (vertical height), `Size.Z` (local depth/length).
   - For `WedgePart` ramps and stair proxies (`12 × 8 × 16`), local `Size.X = 12` is ramp width, `Size.Y = 8` is vertical rise, and `Size.Z = 16` is horizontal run (`-Z` `Front` is the thin sloped toe; `+Z` `Back` is the full-height vertical face). World placements rotate `0°`, `+90°`, `-90°`, or `180°` around `Y`.
3. **Bottom-center pivot convention (`Model.WorldPivot` / `PivotOffset`):**
   - Every modular `Model` sets its `PrimaryPart` to its gameplay `CollisionProxy` (or base anchor part for non-colliding modules) with **`PivotOffset = CFrame.new(0, -PrimaryPart.Size.Y * 0.5, 0)`** so `model:PivotTo(CFrame.new(x, 0, z))` always snaps the module's bottom resting surface cleanly onto the `Y = 0.00` floor (or `Y = +8.00` platform deck).

---

## 2. Gameplay Collision Proxy vs Visual Geometry Separation

Per `docs/ARCHITECTURE.md` §9:

- **Gameplay `CollisionProxy` (`CanCollide = true`):** Simple orthogonal `Block` or `26.6°` `WedgePart` primitives only. In dressed `Model` prefabs, `CollisionProxy` has `Transparency = 1`, `CastShadow = false`, and acts as `Model.PrimaryPart`.
- **Visual geometry (`CanCollide = false`, `CanTouch = false`, `CanQuery = false`):** All bevels, stair risers, column capitals, floor rings, water sheets, perimeter curbs, monument crowns, and vegetation disable collision, touch events, **and** `CanQuery` so server `Blockcast` dash sweeps and camera raycasts pass straight through visual trim.
- **Dash traversal note (`T1.4`, PR #9 unmerged):** Flat orthogonal proxies are a **design target** to prevent snagging on decorative ribs; they do **not** guarantee that `T1.4`'s horizontal `Blockcast` climbs ramps or slides around pillars (a hit shortens a dash, never bends it). Studio checks on `go/directional-dash` must test ramp toes, pillar corners, and confirm decorative parts (`CanQuery = false`) are excluded from sweep queries.
- **Zero map scripts:** Prefabs never contain scripts or remotes. `ReactiveProp` placeholders carry only the `CollectionService` tag `"ReactiveProp"`.

---

## 3. Exact Reconciliation With `D2-02` Revision 2 Blockout (`53` Parts / `24` Colliders)

| `Workspace.Arena` Subfolder | `D2-02` Rev 2 Total Parts | `D2-02` Rev 2 Colliders (`CanCollide = true`) | How Modular Kit Pieces Map to `D2-02` Baseline |
|---|---|---|---|
| `Floor` | `9` | **`1`** (`OuterBaseSlab`) | `OuterBaseSlab` (`160×4×160`) stays 1 unified floor collider; `8` staggered inlays (`+0.01` to `+0.04` st) map to `EA_Floor_Tile_16x02x16` / trim strips (`0` extra colliders). |
| `Platforms` | `12` | **`12`** (`6` deck slabs, `2` `+4`st steps, `4` `12×8×16` wedges) | Each platform maps to three `16×8×16` back modules (`48×8×16`), two `16×8×4` wings, one `16×4×4` step, and two `12×8×16` `WedgePart` ramps (`±90°` `Y` rotation). |
| `WaterChannels` | `8` | **`0`** | Each `48`-stud quadrant channel (`NW`, `SW`, `NE`, `SE`) equals three `16`-stud `EA_Water_ChannelSeg_10x01x16` visual modules over `OuterBaseSlab` (`Top Y = +0.08` st). |
| `Monuments` | `8` | **`4`** (`2` plinths + `2` orthogonal cores) | Fire (`12×18×12`) and Water (`12×16×12`) each keep `2` orthogonal box colliders (`12×2×12` plinth + `8×12×8` / `8×10×8` core) while crowns/crests are non-colliding. |
| `Spawns` | `4` | **`0`** | Four `8×0.2×8` `SpawnLocation`s (`Top Y = +0.05` st, rotated `45°`, stock `Duration` preserved per `D-019` pending joint decision). |
| `ReactiveProps` | `3` | **`3`** | Two `4×4.5×4` flank braziers/basins + one `4×1.2×4` low center conduit altar, each `1` box collider tagged `ReactiveProp`. |
| `Boundaries` | `8` | **`4`** (`4` invisible `60`st walls) | `168×60×4` (N/S) and `4×60×160` (W/E) invisible wall colliders + four `0.60`-stud visible non-colliding `PerimeterCurb` strips (`16`-stud modular curb segments). |
| `KillPlane` | `1` | **`0`** | `400×4×400` **inert spatial marker** at `Y = -40` (requires future Developer 1 server fall handling). |
| **Total (`D2-02` Baseline)** | **`53` parts** | **`24` colliders** | `29` non-colliding parts, `0` unanchored parts, `0` scripts. |

---

## 4. Ten Modular Asset Categories (Canonical Local Dimensions)

*(All expressions avoid vertical pipe characters; `abs(X)` and `abs(Z)` denote distance from arena center `(0, 0, 0)`.)*

| # | Category | Canonical Local Sizes (`SizeX × SizeY × SizeZ` studs) | Collision Convention | Naming Scheme | `Workspace.Arena` Parent | Part Budget (Per Module) |
|---|---|---|---|---|---|---|
| **1** | **Platforms (Decks, Ramps, Stairs, Steps)** | Decks: `16×8×16`, `48×8×16`, `16×8×4`<br>Ramps & Stairs: `12×8×16` (`26.6°`, rotated `±90°` in world)<br>Steps: `16×4×4`, `8×4×8` | **Collides:** `1` box per deck/step; `1` `WedgePart` (`12×8×16`) for both smooth ramps **and** stairs.<br>**Non-colliding:** Stair step risers (`8` visual treads) and edge trims (`CanCollide=false`, `CanQuery=false`). | `EA_Platform_<Variant>_<XxYxZ>` | `Platforms` | `1` (blockout)<br>`<= 6` (Phase 5 dressed) |
| **2** | **Pillars & Reactive Props** | Columns: `4×12×4`, `4×16×4`<br>Reactive props: `4×4.5×4`, `4×1.2×4` | **Collides:** `1` orthogonal box shaft matching core footprint.<br>**Non-colliding:** `5×1×5` base plinths, capitals, and brazier rims. | `EA_Pillar_<Variant>_<XxYxZ>` or `EA_Prop_<Variant>_<XxYxZ>` | `Structures` or `ReactiveProps` | `1` (blockout)<br>`<= 4` (Phase 5 dressed) |
| **3** | **Walls** | Low cover: `16×4×4`<br>Retaining: `16×12×4`, `32×12×4`<br>Invisible perimeter: `40×60×4`, `168×60×4`, `4×60×160` | **Collides:** `1` flat-faced box collider.<br>**Non-colliding:** Recessed relief panels (`<= 0.5` st). | `EA_Wall_<Variant>_<XxYxZ>` | `Structures` or `Boundaries` | `1` (blockout)<br>`<= 4` (Phase 5 dressed) |
| **4** | **Bridges & Floor Tiles** | Floor tiles: `16×1×16`, `16×0.2×16`<br>Channel bridges: `12×2×16`, `16×2×24` | **Collides:** Unified `OuterBaseSlab` (or flush `Top Y = 0.00` bridge deck).<br>**Non-colliding:** Surface stone tiles and `0.2`-stud metallic inlays. | `EA_Floor_<Variant>_<XxYxZ>` or `EA_Bridge_<Variant>_<XxYxZ>` | `Floor` or `Bridges` | `1` (blockout)<br>`<= 5` (Phase 5 dressed) |
| **5** | **Stone Structures** | Perimeter arch: **`20×16×4`** (`4`-st piers at `±8`, **`12`w × `12`h clear opening**)<br>Alcove frame: `24×16×8` | **Collides:** `2` vertical `4×12×4` pier boxes placed at `abs(X) >= 68` or `abs(Z) >= 68`.<br>**Non-colliding:** Overhead `20×4×4` lintel (`Y = 12..16`) and keystone trim. | `EA_Stone_<Variant>_<XxYxZ>` | `Structures` | `3` (blockout)<br>`<= 6` (Phase 5 dressed) |
| **6** | **Water Features** | Modular segment: `10×0.1×16` curb + `8×0.1×16` water<br>Blockout span: `10×0.1×48` | **Collides:** Underlying `OuterBaseSlab` at `Y = 0.00` only.<br>**Non-colliding:** Basalt bed (`Top Y = +0.06`) + translucent `Glass` sheet (`Top Y = +0.08`, `Transparency = 0.35`). | `EA_Water_<Variant>_<XxYxZ>` | `WaterChannels` | `2` (blockout)<br>`<= 3` (Phase 5 dressed) |
| **7** | **Elemental Monuments** | Fire West: `12×18×12` (`Top Y = +18.0` st)<br>Water East: `12×16×12` (`Top Y = +16.0` st) | **Collides:** `2` orthogonal boxes per monument (`12×2×12` plinth + `8×12×8` or `8×10×8` core) backed flush to `abs(X) = 80`.<br>**Non-colliding:** Angular `#FF6A1A`/`#FFB627` crown & curved `#2EC4B6`/`#22D3EE` crest. | `EA_Monument_Fire_12x18x12` / `EA_Monument_Water_12x16x12` | `Monuments` | `4` (blockout)<br>`<= 10` (Phase 5 dressed) |
| **8** | **Decorative Vegetation** | Moss/fern clumps: `4×2×4`, `8×3×4`<br>Channel reeds: `4×3×2` | **Never collides:** `CanCollide=false`, `CanTouch=false`, `CanQuery=false`, `CastShadow=false`. Restricted to `abs(X) >= 64` or `abs(Z) >= 64` (never inside `120×120` combat core). | `EA_Veg_<Variant>_<XxYxZ>` | `Vegetation` | `0` (blockout)<br>`<= 3` (Phase 5 dressed) |
| **9** | **Boundary Markers** | Modular curb: `16×0.6×1`<br>Blockout span: `160×0.6×1`, `1×0.6×158` | **Collides:** Backed by the invisible `60`-stud boundary wall (`abs(X) = 80` or `abs(Z) = 80`).<br>**Non-colliding:** Visible `0.60`-stud metal/stone curb (`CanCollide=false`). | `EA_Boundary_<Variant>_<XxYxZ>` | `Boundaries` | `2` (wall+curb)<br>`<= 3` (Phase 5 dressed) |
| **10** | **Spawn Landmarks** | Pad: `8×0.2×8` (`Top Y = +0.05` st) | **Never collides above floor:** `CanCollide=false`, `Neutral=true`, stock Roblox `Duration` (`D-019`). | `EA_Spawn_Pad_8x02x8` | `Spawns` | `1` (blockout)<br>`<= 3` (Phase 5 dressed) |

---

## 5. Total Arena Instance & Performance Budget (Design Targets, Unmeasured)

| Metric | Phase 1 Blockout (`D2-02` Rev 2) | Phase 5 Dressed Target | Phase 5 Hard Ceiling | Notes |
|---|---|---|---|---|
| **Static `BasePart`s (Visual + Proxies)** | **`53`** | **`<= 320`** | **`350`** | When an invisible `CollisionProxy` replaces a blockout collider, the visual sub-parts replace rather than stack colliders |
| **Collidable Hulls (`CanCollide = true`)** | **`24`** | **`<= 32`** | **`45`** | Simple `Block` and `WedgePart` hulls only (`CollisionFidelity.Box` if a mesh collider is ever used) |
| **Folders & Prefab `Model` Containers** | `8` folders, `0` models | `~11` folders, `~45` models | `70` containers | Static organization only |
| **Runtime Overhead Added by Static Kit** | **`0`** | **`0`** | **`0`** | `0` unanchored decorative parts, `0` per-player assemblies, `0` `ParticleEmitter`s, `0` UI instances, `0` remotes, `0` runtime cleanup tasks |

*(12-player frame time and memory remain **unmeasured design targets** until human testers run `P1–P3` in `docs/STUDIO_TEST_PLAN.md`.)*

---

## 6. Reproducible Procedural Prototype Generators & Toolchain Investigation

### 6.1 Local Toolchain Findings (Observed)

Checked on Developer 2's machine on 2026-12-19:
- **Blender (`blender.exe`):** **Not installed** (`where.exe blender` and `C:\Program Files\Blender Foundation` returned no installation).
- **Python (`python.exe`):** **Not installed** (only the Windows Store execution alias stub exists).
- **Consequence:** No `.blend` or `.fbx` binary was fabricated or run locally. Instead, Section 6.2 provides an immediately runnable **Roblox Studio Luau Prefab Kit Generator** for all 10 prioritized prototypes (isolated safely inside `Workspace.Prototypes.D2_03_ModularKit`), and Section 6.3 provides a deterministic **Headless Blender Python (`bpy`) Script** ready for Phase 5 whenever a human installs Blender.

### 6.2 Studio Command Bar Generator for the 10 Prioritized Prototype Prefabs

Paste into Studio **View > Command Bar** (Edit mode, in your local `Option A` place outside Git). It touches **only** `Workspace.Prototypes.D2_03_ModularKit` (creating `Workspace.Prototypes` if absent without deleting sibling prototype folders) and constructs all 10 prioritized prefabs with bottom-center pivots and separated `CollisionProxy` vs `Visual` parts:

```lua
local CollectionService = game:GetService("CollectionService")

local prototypes = workspace:FindFirstChild("Prototypes")
if not prototypes then
	prototypes = Instance.new("Folder")
	prototypes.Name = "Prototypes"
	prototypes.Parent = workspace
end

local existing = prototypes:FindFirstChild("D2_03_ModularKit")
if existing then
	existing:Destroy()
end

local kitRoot = Instance.new("Folder")
kitRoot.Name = "D2_03_ModularKit"
kitRoot.Parent = prototypes

local function makePart(parent, className, name, size, cframe, mat, hex, isCollider, transp, shape)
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
	p.CanCollide = isCollider
	if not isCollider then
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

local function newPrefab(name, proxyClass, proxySize, basePos, mat, hex, proxyVisible)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = kitRoot
	local centerPos = basePos + Vector3.new(0, proxySize.Y * 0.5, 0)
	local proxy = makePart(
		m,
		proxyClass,
		"CollisionProxy",
		proxySize,
		CFrame.new(centerPos),
		mat,
		hex,
		true,
		if proxyVisible then 0 else 1
	)
	proxy.PivotOffset = CFrame.new(0, -proxySize.Y * 0.5, 0)
	m.PrimaryPart = proxy
	local vis = Instance.new("Folder")
	vis.Name = "Visual"
	vis.Parent = m
	return m, proxy, vis
end

local originZ = -140

-- 1. Floor Tile (16x1x16)
do
	local _, _, vis = newPrefab("EA_Floor_Tile_16x1x16", "Part", Vector3.new(16, 1, 16), Vector3.new(-90, 0, originZ), Enum.Material.Basalt, "#232832", true)
	makePart(vis, "Part", "SlateInlay", Vector3.new(15, 0.2, 15), CFrame.new(-90, 0.92, originZ), Enum.Material.Slate, "#2D3340", false)
end

-- 2. Platform Piece (16x8x16)
do
	local _, _, vis = newPrefab("EA_Platform_Deck_16x8x16", "Part", Vector3.new(16, 8, 16), Vector3.new(-68, 0, originZ), Enum.Material.Slate, "#3B4354", true)
	makePart(vis, "Part", "TopTrim", Vector3.new(16.4, 0.6, 16.4), CFrame.new(-68, 7.7, originZ), Enum.Material.Metal, "#475569", false)
end

-- 3. Smooth Ramp (12x8x16, Toe toward -Z)
do
	local _, _, vis = newPrefab("EA_Platform_Ramp_12x8x16", "WedgePart", Vector3.new(12, 8, 16), Vector3.new(-48, 0, originZ), Enum.Material.Slate, "#475569", true)
	makePart(vis, "Part", "SideStringerL", Vector3.new(0.4, 0.6, 16), CFrame.new(-54.1, 0.3, originZ), Enum.Material.Metal, "#64748B", false)
	makePart(vis, "Part", "SideStringerR", Vector3.new(0.4, 0.6, 16), CFrame.new(-41.9, 0.3, originZ), Enum.Material.Metal, "#64748B", false)
end

-- 4. Stairs (12x8x16: Invisible smooth WedgePart CollisionProxy + 8 non-colliding 1-stud risers)
do
	local _, _, vis = newPrefab("EA_Platform_Stair_12x8x16", "WedgePart", Vector3.new(12, 8, 16), Vector3.new(-28, 0, originZ), Enum.Material.Slate, "#475569", false)
	for step = 1, 8 do
		local h = step
		local z = (originZ - 8) + (step - 0.5) * 2
		makePart(vis, "Part", "Riser_" .. step, Vector3.new(12, h, 2), CFrame.new(-28, h * 0.5, z), Enum.Material.Slate, "#3B4354", false)
	end
end

-- 5. Pillar (4x12x4)
do
	local _, _, vis = newPrefab("EA_Pillar_Column_4x12x4", "Part", Vector3.new(4, 12, 4), Vector3.new(-10, 0, originZ), Enum.Material.Slate, "#475569", true)
	makePart(vis, "Part", "BaseCap", Vector3.new(5, 1, 5), CFrame.new(-10, 0.5, originZ), Enum.Material.Basalt, "#323948", false)
	makePart(vis, "Part", "TopCap", Vector3.new(5, 1, 5), CFrame.new(-10, 11.5, originZ), Enum.Material.Basalt, "#323948", false)
end

-- 6. Fire Monument (12x18x12)
do
	local m, _, vis = newPrefab("EA_Monument_Fire_12x18x12", "Part", Vector3.new(12, 2, 12), Vector3.new(8, 0, originZ), Enum.Material.Basalt, "#2A1C1B", true)
	makePart(m, "Part", "CoreCollider", Vector3.new(8, 12, 8), CFrame.new(8, 8, originZ), Enum.Material.Slate, "#D7263D", true)
	makePart(vis, "WedgePart", "Crown", Vector3.new(4, 4, 4), CFrame.new(8, 16, originZ) * CFrame.Angles(0, math.rad(45), 0), Enum.Material.SmoothPlastic, "#FF6A1A", false)
	makePart(vis, "Part", "EmberCore", Vector3.new(2.5, 8, 2.5), CFrame.new(8, 7, originZ - 3.5), Enum.Material.Neon, "#FFB627", false)
end

-- 7. Water Monument (12x16x12)
do
	local m, _, vis = newPrefab("EA_Monument_Water_12x16x12", "Part", Vector3.new(12, 2, 12), Vector3.new(28, 0, originZ), Enum.Material.Basalt, "#162638", true)
	makePart(m, "Part", "CoreCollider", Vector3.new(8, 10, 8), CFrame.new(28, 7, originZ), Enum.Material.SmoothPlastic, "#1E6FD9", true)
	makePart(vis, "Part", "Crest", Vector3.new(3, 8, 8), CFrame.new(28, 12, originZ) * CFrame.Angles(0, math.rad(90), 0), Enum.Material.SmoothPlastic, "#2EC4B6", false, 0, Enum.PartType.Cylinder)
end

-- 8. Arena Boundary Segment (16x60x4 wall + 0.6st curb)
do
	local _, _, vis = newPrefab("EA_Boundary_Seg_16x60x4", "Part", Vector3.new(16, 60, 4), Vector3.new(48, 0, originZ), Enum.Material.SmoothPlastic, "#FFFFFF", false)
	makePart(vis, "Part", "VisibleCurb", Vector3.new(16, 0.6, 1), CFrame.new(48, 0.3, originZ - 2.5), Enum.Material.Metal, "#475569", false)
end

-- 9. Decorative Water Channel Segment (10x0.1x16 visual over solid base)
do
	local _, _, vis = newPrefab("EA_Water_ChannelSeg_10x01x16", "Part", Vector3.new(10, 1, 16), Vector3.new(68, -1, originZ), Enum.Material.Basalt, "#232832", true)
	makePart(vis, "Part", "CurbBed", Vector3.new(10, 0.1, 16), CFrame.new(68, 0.01, originZ), Enum.Material.Basalt, "#1A2230", false)
	makePart(vis, "Part", "GlassWater", Vector3.new(8, 0.1, 16), CFrame.new(68, 0.03, originZ), Enum.Material.Glass, "#22D3EE", false, 0.35)
end

-- 10. Reactive Prop Placeholder (4x4.5x4 tagged ReactiveProp, 0 scripts)
do
	local _, proxy, vis = newPrefab("EA_Prop_ReactiveBrazier_4x45x4", "Part", Vector3.new(4, 4.5, 4), Vector3.new(86, 0, originZ), Enum.Material.Metal, "#52525B", true)
	CollectionService:AddTag(proxy, "ReactiveProp")
	makePart(vis, "Part", "RimCap", Vector3.new(4.4, 0.5, 4.4), CFrame.new(86, 4.25, originZ), Enum.Material.Slate, "#64748B", false)
end

print("[D2-03 Modular Kit] Generated 10 prototype prefabs in Workspace.Prototypes.D2_03_ModularKit")
```

### 6.3 Reproducible Headless Blender Python (`bpy`) Generator (For Phase 5 Art Pass — Unexecuted Locally)

When Blender 3.6+/4.x is available in **Phase 5**, run `blender --background --python generate_kit.py` (outside `src/`, storing approved `.blend`/`.fbx` sources under `art/environment/` only after human Git LFS approval `D-015`). Scale mapping: **`1.0` Blender meter = `1.0` Roblox stud** (`apply_unit_scale = True`, `global_scale = 0.01` for Roblox Studio FBX importer's centimeter convention, origin at `(0, 0, 0)` bottom-center):

```python
# Status: Reference procedural generator for Phase 5 (NOT executed on D2's machine; Blender not installed).
import os
import bpy

OUT_DIR = os.path.abspath("./build/modular_fbx")
os.makedirs(OUT_DIR, exist_ok=True)

MODULES = [
    ("EA_Floor_Tile_16x1x16", (16.0, 16.0, 1.0)),       # Blender (X, Y_depth, Z_up) -> Roblox (X, Z, Y)
    ("EA_Platform_Deck_16x8x16", (16.0, 16.0, 8.0)),
    ("EA_Pillar_Column_4x12x4", (4.0, 4.0, 12.0)),
    ("EA_Prop_ReactiveBrazier_4x45x4", (4.0, 4.0, 4.5)),
]

for name, (sx, sy, sz) in MODULES:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.0, sz * 0.5))
    obj = bpy.context.active_object
    obj.name = name + "_Visual"
    obj.scale = (sx, sy, sz)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # Origin stays at (0, 0, 0) bottom-center; apply subtle 0.15-stud stylized bevel
    bevel = obj.modifiers.new(name="StylizedBevel", type="BEVEL")
    bevel.width = 0.15
    bevel.segments = 1
    bpy.ops.object.modifier_apply(modifier="StylizedBevel")
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(OUT_DIR, f"{name}.fbx"),
        use_selection=False,
        global_scale=0.01,
        apply_unit_scale=True,
        axis_forward="-Z",
        axis_up="Y",
        mesh_smooth_type="FACE",
    )
```

---

## 7. Asset Import, Material Assignment & Ownership Procedure (`AGENTS.md`)

1. **Authoring (`Developer 2`):** Build and test modular prefabs with native Studio primitives today; in Phase 5, import approved `.fbx` visual meshes (`Import 3D` > `Scale Unit: Studs`, `Insert Using Scene Position` off, `Anchored = true`, `CanCollide = false`, `CanQuery = false`, `CanTouch = false`) and parent each visual `MeshPart` under a primitive `CollisionProxy` (`CanCollide = true`, `Transparency = 1`).
2. **Material assignments (`ART_DIRECTION.md`):** Floors/walls use `Slate` (`#2D3340`, `#3B4354`) and `Basalt` (`#232832`, `#323948`); structural trims/braziers use `Metal` (`#475569`, `#52525B`); water sheets use `Glass` (`#22D3EE`, `0.35` transparency); Fire accents use `#FF6A1A`/`#D7263D`/`#FFB627`; Water accents use `#1E6FD9`/`#22D3EE`/`#2EC4B6`.
3. **Upload & `Config` registration (`DEVELOPER2_ONBOARDING.md` §7):**
   - **Never** publish the experience or invent an asset ID.
   - When an original mesh or texture is ready in Phase 5, the **experience owner** uploads it to the agreed group/account, reports the real `rbxassetid://` ID in the pull request, and **Developer 1** registers any code-referenced ID in `src/shared/Config/`.
