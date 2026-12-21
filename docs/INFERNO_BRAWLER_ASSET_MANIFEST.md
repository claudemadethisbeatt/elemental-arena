# Inferno Brawler — Presentation Asset Manifest & Integration Spec

Status: **PROVISIONAL PRESENTATION SPEC** (no fake `rbxassetid://` IDs; all unassigned slots remain `""` / `[MISSING]`).  
Scope: Documentation & asset inventory only. Does **not** alter authoritative combat timings, damage, movement, cooldowns, or server contracts.

> **Important distinction:** Existing client playback/budget/hook code lives in `src/client/Config/AssetManifest.luau`, `src/client/Animation/AnimationConfig.luau`, `src/client/Audio/SfxConfig.luau`, and `src/client/Audio/SfxEngine.luau` (already wired as clean no-ops when IDs are `""`). **None of the assets below are uploaded or assigned yet.** Presentation features must not be reported as complete until real, owned/licensed asset IDs are assigned and verified in Studio.

> **Pending Dev 1 confirmation:** Confirm standard rig type (`R15` vs `R6`). Existing Dev 2 tooling (`AssetManifest.luau`, `docs/DEV2_ANIMATIONS.md`) currently assumes **R15**.

---

## 1. Animation Asset Inventory

### Criteria (All Slots)
- Rig compatibility: match Dev 1's confirmed standard rig (currently targeting **R15**).
- Contact aligned strictly to authoritative combat timing (no animation-driven hit timing).
- Smooth melee blending (`fadeIn` / `fadeOut` tuned to prevent pops).
- Looped tracks (`Block`, `HitReactStun`, `EnergyChargeLoop`) must terminate cleanly on exit.
- Interrupted attacks stop and blend out immediately on stun/hit-react/cancel.
- Death / respawn clears all active tracks with zero lingering references.

| Category | Animation Slot / Beat | Manifest Key | Asset Status | Timing / Loop / Blend | Integration State |
| --- | --- | --- | --- | --- | --- |
| Melee | M1 Strike 1 (fast opening punch) | `ANIMATIONS.MeleeHit1` | `[MISSING]` (`""`) | Non-loop, Action2, 23f @ 60 Hz, fade 0.04/0.08 | Hook wired in `AnimationConfig` |
| Melee | M1 Strike 2 (complementary opposite strike) | `ANIMATIONS.MeleeHit2` | `[MISSING]` (`""`) | Non-loop, Action2, 23f @ 60 Hz, fade 0.04/0.08 | Hook wired in `AnimationConfig` |
| Melee | M1 Strike 3 (stronger rotational attack) | `ANIMATIONS.MeleeHit3` | `[MISSING]` (`""`) | Non-loop, Action2, 28f @ 60 Hz, fade 0.05/0.08 | Hook wired in `AnimationConfig` |
| Melee | M1 Strike 4 (distinct explosive finisher) | `ANIMATIONS.MeleeHit4` | `[MISSING]` (`""`) | Non-loop, Action3, 41f @ 60 Hz, fade 0.05/0.12 | Hook wired in `AnimationConfig` |
| Defense | Block entry (quick guard transition) | *Needs slot* (`BlockEnter`) | `[MISSING]` (`""`) | Non-loop, Action2, fast fade-in into loop | Documented only (not yet wired) |
| Defense | Block loop (stable stance) | `ANIMATIONS.Block` | `[MISSING]` (`""`) | Loop, Action2, fade 0.06/0.08 | Hook wired in `AnimationConfig` |
| Defense | Block reaction (brief impact response) | *Needs slot* (`BlockReact`) | `[MISSING]` (`""`) | Non-loop, Action3, brief recoil overlay | Documented only (not yet wired) |
| Defense | Block exit (smooth return to neutral) | *Needs slot* (`BlockExit`) | `[MISSING]` (`""`) | Non-loop, Action2, clean blend to idle | Documented only (not yet wired) |
| Movement | Forward dash (forward lean) | `DASH_DIRECTIONAL.Forward` / `ANIMATIONS.DirectionalDash` | `[MISSING]` (`""`) | Non-loop, Action3, 26f @ 60 Hz, fade 0.03/0.07 | Fallback slot wired (`DirectionalDash`) |
| Movement | Backward dash (defensive retreat) | `DASH_DIRECTIONAL.Backward` | `[MISSING]` (`""`) | Non-loop, Action3, 26f @ 60 Hz | Slot exists, direction wiring pending |
| Movement | Left dash (directional evasive) | `DASH_DIRECTIONAL.Left` | `[MISSING]` (`""`) | Non-loop, Action3, 26f @ 60 Hz | Slot exists, direction wiring pending |
| Movement | Right dash (directional evasive) | `DASH_DIRECTIONAL.Right` | `[MISSING]` (`""`) | Non-loop, Action3, 26f @ 60 Hz | Slot exists, direction wiring pending |
| Base Ability | Ignition Fist (concentrated flame punch) | `ANIMATIONS.Fire1EmberBurst` | `[MISSING]` (`""`) | Non-loop, Action3, 57f @ 60 Hz, fade 0.05/0.10 | Hook wired (rename alignment optional) |
| Base Ability | Crimson Rush (forward burst + strike) | `ANIMATIONS.Fire2BrawlerRush` | `[MISSING]` (`""`) | Non-loop, Action3, 42f @ 60 Hz, fade 0.05/0.10 | Hook wired (rename alignment optional) |
| Base Ability | Infernal Roar (energy prep + release) | `ANIMATIONS.Fire3FlameUpper` | `[MISSING]` (`""`) | Non-loop, Action4, 40f @ 60 Hz, fade 0.06/0.12 | Hook wired (pose review for Roar vs Upper) |
| Awakening | Awakening activation (transformation) | *Needs slot* (`AwakeningActivate`) | `[MISSING]` (`""`) | Non-loop, Action4, clear activation silhouette | Documented only (pending Dev 1 G ult contract) |
| Empowered | Breaker Fist (empowered punch) | *Needs slot* (`BreakerFist`) | `[MISSING]` (`""`) | Non-loop, Action3/4, heavier coil + impact | Documented only |
| Empowered | Rebound Rush (empowered rush) | *Needs slot* (`ReboundRush`) | `[MISSING]` (`""`) | Non-loop, Action3/4, high-momentum follow-through | Documented only |
| Empowered | Hook Roar (pulling energy attack) | *Needs slot* (`HookRoar`) | `[MISSING]` (`""`) | Non-loop, Action4, distinct pull silhouette | Documented only |
| Reaction | Hit reaction (light / heavy stagger) | `ANIMATIONS.HitReactLight`, `HitReactHeavy`, `HitReactStun` | `[MISSING]` (`""`) | Light 12f / Heavy 20f non-loop; Stun loop (Action4) | Hooks wired in `AnimationConfig` |
| Charging | Energy charge startup | *Needs slot* (`EnergyChargeStart`) | `[MISSING]` (`""`) | Non-loop, Action2, transitions into loop | Documented only (ready for Dev 1 energy system) |
| Charging | Energy charge loop | *Needs slot* (`EnergyChargeLoop`) | `[MISSING]` (`""`) | Loop, Action2, stops cleanly on release/cancel | Documented only (ready for Dev 1 energy system) |
| Charging | Energy charge release | *Needs slot* (`EnergyChargeRelease`) | `[MISSING]` (`""`) | Non-loop, Action3, brief dissipation | Documented only (ready for Dev 1 energy system) |

---

## 2. Sound Asset Inventory

### Criteria (All Slots)
- Zero duplicate playback per event (protected by `SfxConfig.DEDUPE_WINDOW_SECONDS = 0.04`).
- No infinite lingering loops (every loop cue stops on exit, cancel, death, or respawn).
- Voice & volume budgeting for multi-fighter overlap (`SfxConfig.MAX_ACTIVE_VOICES = 16`, priority ducking).
- Spatial 3D attenuation for world sounds (`RollOffMaxDistance` per cue; 2D for local UI cues).
- Original or properly licensed assets owned by the experience/group only.

| Category | Sound Cue | Manifest / SfxConfig Key | Asset Status | Loop / Spatial / Budget | Integration State |
| --- | --- | --- | --- | --- | --- |
| Melee | Light attack swing (hits 1–3) | `SOUNDS.MeleeWhoosh1..3` | `[MISSING]` (`""`) | One-shot, 3D (55–60 studs), prio 10–12 | Configured in `SfxConfig` |
| Melee | Light attack impact | `SOUNDS.HitConfirm` | `[MISSING]` (`""`) | One-shot, 3D (65 studs), prio 22 | Configured in `SfxConfig` |
| Melee | Combo finisher (heavier + flame burst) | `SOUNDS.MeleeWhoosh4` + `SOUNDS.HitConfirmHeavy` | `[MISSING]` (`""`) | One-shot, 3D (75–80 studs), prio 16 / 26 | Configured in `SfxConfig` |
| Defense | Block impact | `SOUNDS.BlockClang` | `[MISSING]` (`""`) | One-shot, 3D (65 studs), prio 20 | Configured in `SfxConfig` |
| Movement | Dash whoosh | `SOUNDS.DashBurst` | `[MISSING]` (`""`) | One-shot, 3D (55 studs), prio 14 | Configured in `SfxConfig` |
| Ability | Ignition Fist (ignition + impact) | `SOUNDS.FireCast` + `SOUNDS.FireImpact` | `[MISSING]` (`""`) | One-shot, 3D (90–100 studs), prio 28 / 32 | Configured in `SfxConfig` |
| Ability | Crimson Rush (accelerating flame movement) | *Needs slot* (`CrimsonRushMove`) | `[MISSING]` (`""`) | Short one-shot/envelope, 3D (85 studs) | Documented only |
| Ability | Infernal Roar (buildup + release) | *Needs slot* (`InfernalRoarCharge`, `InfernalRoarRelease`) | `[MISSING]` (`""`) | Paired one-shots, 3D (100 studs) | Documented only |
| Status | Burning (subtle sustained crackle) | *Needs slot* (`BurningLoop`) | `[MISSING]` (`""`) | Loop, 3D (40 studs), low vol, strict stop | Documented only |
| Awakening | Awakening activation | *Needs slot* (`AwakeningActivate`) | `[MISSING]` (`""`) | One-shot, 3D (110 studs), high priority | Documented only |
| Awakening | Awakened attacks (stronger variations) | *Needs slot* (`AwakenedCast`, `AwakenedImpact`) | `[MISSING]` (`""`) | One-shot, 3D (100–110 studs) | Documented only |
| Awakening | Awakening expiration (dissipation cue) | *Needs slot* (`AwakeningExpire`) | `[MISSING]` (`""`) | One-shot, 3D (75 studs) | Documented only |
| Charging | Energy charging startup | *Needs slot* (`EnergyChargeStart`) | `[MISSING]` (`""`) | One-shot, 3D (50 studs) | Documented only |
| Charging | Energy charging loop | *Needs slot* (`EnergyChargeLoop`) | `[MISSING]` (`""`) | Loop, 3D (50 studs), strict stop | Documented only |
| Charging | Energy charging termination | *Needs slot* (`EnergyChargeEnd`) | `[MISSING]` (`""`) | One-shot, 3D (50 studs) | Documented only |
| Cancel | Interrupted ability (brief cancel cue) | *Needs slot* (`AbilityInterrupt`) | `[MISSING]` (`""`) | One-shot, 3D (60 studs) | Documented only |
| Existing Extra | Hit-react stagger / Steam / UI | `StaggerLight`, `StaggerHeavy`, `SteamHiss`, `LowHealthCue`, `UiClick` | `[MISSING]` (`""`) | Configured (3D for world, 2D for UI) | Configured in `SfxConfig` |
