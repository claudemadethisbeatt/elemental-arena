# Asset pipeline

**Status: Provisional.** An agent proposal, not a confirmed human decision. Nothing in this file has
been tried in Studio or Blender yet. `art/` is Developer 2's area (TASKS "Ownership"); both
developers agree changes to these conventions in a pull request.

Fixed rules this file does not change (AGENTS.md "Assets"): original assets only, no untrusted
Toolbox models, never invent an asset ID, place files are never committed, and large binaries wait
for a human decision (Git LFS is not set up).

## 1. Organization

### Repository (editable sources and exports)

Pattern: `art/<kind>/<Style>/`, with the editable source and its export side by side. `<Style>` is
the fighting style in PascalCase (`Inferno` for Inferno Brawler); `Common` holds style-agnostic assets.

| Kind | Folder | Source | Export |
|---|---|---|---|
| Animations | `art/animations/<Style>/` | `.blend` | `.fbx` |
| VFX meshes | `art/vfx/<Style>/` (generated common meshes: `art/vfx/meshes/`) | `.blend` or a generator script | `.obj` / `.fbx` |
| Particle and flipbook textures | `art/textures/<Style>/` | layered source file | `.png` |
| Sound effects | `art/sounds/<Style>/` | project file | `.ogg` |
| Ability models | `art/models/<Style>/` | `.blend` | `.fbx` |
| Concepts (not shipped) | `art/concepts/` | any | `.png` / `.svg` |

Attachments are not files: the runtime creates them on the character (section 4).

Binary sources and exports (`.blend`, `.fbx`, `.png`, `.ogg`) are committed only after a human agrees
to their size. Small text exports (the generated `.obj` files, each under 200 KB) are committed.

### Studio place (uploaded assets)

Rojo owns only `ReplicatedStorage.Shared`, `ServerScriptService.Server` and
`StarterPlayer.StarterPlayerScripts.Client` (ARCHITECTURE section 2). Anything put inside those
folders in Studio is deleted on the next sync. Uploaded assets therefore live in a **Studio-owned**
folder next to `Shared`, which Rojo leaves alone (`$ignoreUnknownInstances`):

```
ReplicatedStorage
  Shared          Git (Rojo): code and Config, including asset IDs
  Assets          Studio-owned: prepared templates, never edited by Rojo
    Common
      Vfx         MeshParts, ParticleEmitters, Beams, Trails
    Inferno
      Vfx
      Sounds
      Models
```

Animations need no template: their IDs go in Config. Code clones a template
(`Assets.Inferno.Vfx.Inferno_FlameArc_v1:Clone()`); it does not build meshes at runtime. The `Assets`
folder is backed up with the development place (STUDIO_TEST_PLAN S0), not in Git.

### Naming

`<Style>_<AssetName>_v<N>`, PascalCase, for example `Inferno_FlameArc_v1` or `Common_ImpactRing_v1`.
The Studio instance, the uploaded asset and the Blender object use the same name. A changed asset is
uploaded again as `_v<N+1>`: a new upload gets a new ID, so never overwrite in place. Repository
files may use the snake_case stem (`flame_arc.obj` becomes `Common_FlameArc_v1`).

### Asset IDs

An asset ID enters `src/shared/Config` **only after a human uploaded the asset and reported the ID**,
and it was checked in Studio. Agents never invent, guess or copy IDs.

HUD ability illustrations: the sources and 512 x 512 exports in `art/icons/` were drawn for an earlier HUD look and
should be redrawn before any upload. Upload each PNG as an Image, then add
its `rbxassetid://` id under the ability's id in `src/shared/Config/HudImages.luau`.

## 2. Blender to Roblox workflow (original stylized combat assets)

1. **Scale.** Model with 1 Blender unit = 1 stud. Unverified: whether Studio's 3D Importer converts
   units. On the first import, compare the size Studio reports with the expected size (section 3) and
   correct it in the importer's settings, not in the mesh.
2. **Axes and pivot.** Roblox is +Y up, -Z forward (a part's LookVector). The origin is the point
   the effect attaches to (an attachment in section 4, or the ground under the caster). Trails start
   at the origin and extend behind (+Z). Blender is Z up; its FBX exporter's default (Forward `-Z`,
   Up `Y`) converts to Roblox axes.
3. **Triangle budget.** At most 2,000 triangles per VFX mesh (Provisional); aim for 300 to 900.
   With 8 to 12 players casting at once, many copies are on screen. Apply modifiers before export.
4. **Geometry.** Consistent winding, no degenerate triangles, closed where the shape is closed.
   Ribbons and shells are single-sided: set `DoubleSided` on the MeshPart if both sides show.
5. **UVs for scrolling textures.** U runs along the length (or around), V across, both in 0..1, so a
   flame texture can scroll along one axis. Unverified: MeshParts have no built-in UV scrolling. How
   we animate them (swapping textures, moving or fading the mesh, or using Beams and Trails with
   `TextureSpeed` along the same path) is open and needs a Studio test.
6. **Export.** FBX for animated or rigged assets, OBJ or FBX for static meshes. Export the selection
   only, mesh objects only, transforms applied.
7. **Import.** Studio's 3D Importer (File, Import 3D). Keep the default MeshPart output.
8. **MeshPart, not SpecialMesh.** A MeshPart has real bounds, `DoubleSided`, `RenderFidelity` and
   `CollisionFidelity`. SpecialMesh is legacy; do not use it for new assets.
9. **VFX part settings.** `CanCollide`, `CanQuery`, `CanTouch` and `CastShadow` false,
   `CollisionFidelity` Box, `Massless` true. Either `Anchored` (world effects) or welded to the
   character with a WeldConstraint and unanchored (attached effects). VFX never decides hits: the
   server does (AGENTS.md "Architecture rules").
10. **Upload (human step).** A human uploads with their own Studio account (3D Importer upload or the
    Asset Manager). Never share credentials with an agent.
11. **Record.** The human reports the ID; it goes into Config in a pull request, and the template goes
    into `ReplicatedStorage.Assets.<Style>` in the place.

## 3. What exists

Generated by `art/vfx/generate_meshes.py` (standard-library Python). Regenerate with
`python art/vfx/generate_meshes.py`; validate with `python art/vfx/generate_meshes.py --check`
(triangle budget, indices, degenerate triangles, UV range, unit normals, winding, facing). Sizes in
studs (X x Y x Z, approximate). Vertex counts include duplicated seam and tip vertices.

| Mesh | Purpose | Tris | Verts | Size | File |
|---|---|---|---|---|---|
| `flame_arc` | Swing trail: 120 degree crescent ribbon, widest mid-swing, faces up | 384 | 245 | 7.0 x 0.1 x 2.8, arc radius 4 in front of the origin | `art/vfx/meshes/flame_arc.obj` |
| `energy_trail` | Dash or rush trail: tube open at the fighter, tapering to a point behind | 756 | 428 | 1.6 x 1.2 x 8.1 | `art/vfx/meshes/energy_trail.obj` |
| `impact_ring` | Hit shock ring: flat annulus with a raised inner lip | 384 | 245 | 6.0 x 0.25 x 6.0 | `art/vfx/meshes/impact_ring.obj` |
| `shockwave` | Roar release: open, shallow dome shell | 864 | 490 | 12.0 x 1.5 x 12.0 | `art/vfx/meshes/shockwave.obj` |
| `flame_tongue` | Hand imbuement: closed, twisted, three-lobed flame spike | 864 | 511 | 0.8 x 2.0 x 0.8 | `art/vfx/meshes/flame_tongue.obj` |
| `flame_trail` | Flame trail behind a dashing or rushing fighter: thin closed blade (head end open), 1.2 wide at the head, tapering to a point 6 studs toward +Z (behind a fighter), S-curve, flickering edge notches | 536 | 314 | 1.5 x 0.6 x 6.3 (head at the origin, tip at z = +6) | `art/vfx/meshes/flame_trail.obj` |
| `charge_aura` | Aura around a charging fighter: open flame cylinder (no caps), 2 studs radius at the base narrowing to 1.1 at the top, 5 tall, quarter-turn twist, 9 flame-tongue notches in the top rim, faces out | 576 | 333 | 4.3 x 5.0 x 4.3 (base at the origin, centered on the Y axis) | `art/vfx/meshes/charge_aura.obj` |

`flame_trail` runs toward +Z from its head, like `energy_trail`: behind a fighter who faces -Z.

Status of every mesh: **generated and validated by script; never imported into Studio; never
viewed.** `art/vfx/blender_import.py` (imports the OBJs, names them `Common_<Name>_v1`, exports FBX)
is **untested**: no Blender was available when it was written. No mesh has been uploaded and no ID
exists.

## 4. Character attachment names

The runtime will create these attachments on each character. Author attached effects to them, with
the effect's origin at the attachment:

| Attachment | Suggested use (Provisional) |
|---|---|
| `EA_RightHand` | Right hand: imbuement, punches |
| `EA_LeftHand` | Left hand |
| `EA_RightForearm` | Right forearm: arm-length flames, swing trail roots |
| `EA_LeftForearm` | Left forearm |
| `EA_Chest` | Chest: Roar, auras |
| `EA_Root` | Root (at the HumanoidRootPart): dashes, ground rings, shockwaves |
