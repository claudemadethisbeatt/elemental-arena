# Developer 2 â€” Automated Soak & Studio Playtest Guide

## 1. Automated CLI Verification (No Studio Click Required)

Run from the repository root (`C:\Users\Mister Queef\Documents\ai project\elemental-arena`):

```powershell
lune run check
lune run build
```

- `lune run check` runs **StyLua**, **Selene**, **Rojo sourcemap**, **luau-lsp `--platform=roblox`**, and all pure unit/contract/invariant suites (`tests/*.spec.luau`, including `HudModel.spec.luau` and `Dev2Feel.spec.luau`).
- `lune run build` compiles `build/place.rbxl` verifying the entire Rojo project tree (`src/client/Animation`, `Audio`, `Config`, `Dev`, `Hud`, `Vfx`).
- **CLI Limitation Note:** `RobloxStudioBeta.exe` on Windows requires an authenticated interactive GUI window for 3D Play Solo viewport rendering (`TweenService`, `Animator:LoadAnimation`, `Lighting` post-processing, and `PlayerGui` layout). Headless Lune verifies all state machines, caps, scale math, and `.rbxl` structure; use the 1-line Play Solo command below for live visual & instance-leak verification in Studio.

---

## 2. One-Line Studio Play Solo Visual Soak & Zero-Leak Harness

1. Start Rojo (`run-rojo.ps1` -> `localhost:34872`) and connect the Studio Rojo plugin (**Sync In**).
2. Press **Play** (Play Solo), confirm the **Test** tab toggle is on **Client** (green border), and paste this single line into **View > Command Bar**:

```lua
require(game.Players.LocalPlayer.PlayerScripts.Client.Dev.Dev2Playtest).runSoak()
```

### What `runSoak()` Executes & Reverts Automatically (~2.5 seconds)

1. **Hierarchy & HUD Readiness:** Mounts `HudController` (if not already running) + `HudPolish`, verifying `CombatHud.Cluster`, `DamageDrainFill`, `InfernoPolishDock`, `FireSlot_1..3`, and `StatusBadge`.
2. **Confluence Lighting Apply -> Verify:** Snapshots current `Lighting`, applies the warm-vs-cool readability preset (`ClockTime = 15.0`, `Brightness = 2.25`, cool-neutral `#586375`/`#7A8699`, `Atmosphere 0.18`, `Bloom 0.30/1.35`, `ColorCorrection 0.06/0.06`), and holds it during the VFX showcase.
3. **12-Action Animation & Feel Cycle:** Spawns a temporary `Dev2SoakDummy` R15 rig, tests `MeleeHit1 -> MeleeHit2` windup gating vs recovery cancel window, tests `triggerHitStop(5.0)` clamping (`0.25 s`), and force-cycles all `12` action hooks + `stopAction()`.
4. **Inferno Brawler VFX Showcase + Cap Stress:** Spawns `EmberBurst` (left lance), `BrawlerRush` (center sweeping arc), and `FlameUpper` (right ground buildup -> vertical column) in front of your camera, then stress-spawns `16` rapid effects across two owners to verify `effects <= 12`, `lights <= 4`, `clearOwner`, and `clearAll`.
5. **HUD Polish Soak:** Exercises `"/!\\ BURNING"` badge, `EMBER` cooldown wipe -> `[1] EMBER READY` gold glint, and `300px`/`320px` + `720p`/`1080p`/`1440p` scale & touch-dock placement assertions.
6. **Full Rollback & Leak Delta Audit:** Tears down `HudPolish`, `AnimationController`, `InfernoVfx`, `SfxController`, rolls back `Lighting` to the original snapshot, destroys `Dev2SoakDummy`, restores `CoreGui.Health` (if the harness mounted `HudController`), and asserts **`0` leaked folders, `0` leaked Terrain SFX attachments, `0` extra `Lighting` instances, and `0` leftover UI nodes**.

---

## 3. 3/4-Angle Combat & Inferno VFX Showcase Reel (For Developer 1's Video Clip)

Run in **Play Solo** (**Client** Command Bar) to stage an elevated 3/4-angle showcase (~9.2 s) across all 8 VFX silhouettes (`MeleeHit 1â€“4` + `HitReact` light/heavy -> `BlockClang` + `DashBurst` -> `EmberBurst` + `BrawlerRush` + `FlameUpper` -> `SteamBurst`), with `pcall`-guaranteed camera, Lighting, VFX, SFX, and stage cleanup (`0` orphan instances, `0` `Debris` queue leaks):

```lua
-- With overhead beat banner:
require(game.Players.LocalPlayer.PlayerScripts.Client.Dev.Dev2Playtest).runVfxShowcase()

-- Clean raw clip capture (no beat banner):
require(game.Players.LocalPlayer.PlayerScripts.Client.Dev.Dev2Playtest).runVfxShowcase({ showBeatBanner = false })

-- Manual early stop & instant restoration anytime:
require(game.Players.LocalPlayer.PlayerScripts.Client.Dev.Dev2Playtest).stopShowcase()
```
