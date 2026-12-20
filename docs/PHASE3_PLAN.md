# Phase 2 consolidation and the Phase 3 plan

**Status: Proposed** (Developer 1's agent, 2026-12-20, from the project lead's "Phase 2 consolidation and Phase 3
preparation" brief). Nothing here is a confirmed decision. The project lead calls the next phase "Phase 3, Player
Experience and Production Assets"; [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md) still names Phase 3 "Initial
elemental kits". Renaming or reordering phases is the project lead's change to make there; this plan does not.

## 1. Branches and pull requests (2026-12-20)

```
main (ccedcee, PR #27)
 ├── #29 go/phase2-inferno-identity  Developer 1, draft   Phase 2 + #33 (merged into it) + consolidation fixes
 │    └── #30 go/phase2-5-style-polish  Developer 1, draft   Phase 2.5, stacked on #29 (contains all of #29)
 ├── #28 dev2/combat-feel-pass  Developer 2, draft   based on an old main (about 169 commits behind)
 │    └── #31 feat/hud-autostart  Developer 2, draft   stacked on #28, 8 more commits
 └── #2, #12 to #16  Developer 2, documentation drafts
Closed: #32 (practice dummy, closed unmerged by the project lead's request; nothing of it lives elsewhere).
Merged: #33 (HUD design detail) into #29's branch.
```

### Recommended integration sequence

1. **#29 to main**, after Part A of the consolidated Studio session ([STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md)
   S22) passes. It carries Phase 2, the HUD design detail and the consolidation fixes.
2. **#30 to main** (retarget to `main` after step 1), after Part B of S22.
3. **Developer 2's HUD work, rebased on main after step 2,** as a new, smaller pull request (section 3), not #28 or
   #31 as they stand.
4. **#28 and #31 closed or reduced** by Developer 2 once their keepable parts are in step 3.

Do not merge #28 or #31 into a Developer 1 branch, and do not merge them to main as they are: they add a second
runtime (section 2).

## 2. Developer 2's #28 and #31: findings

Read-only review of both branches (no file changed, nothing posted on them). Guesses are marked.

**Conflicts with D-024 (one presentation runtime, Developer 1):** a second animation controller at the same path as
Developer 1's (`src/client/Animation/AnimationController.luau`, add/add conflict, different API), a procedural
animator writing `Motor6D.Transform`, a second SFX router, a second VFX builder, a second camera owner (start menu),
and an edit of the old `init.client.luau`.

**Gameplay on the client (#31, `src/client/Hud/HudLayoutController.luau`):** every keybind and touch button runs
`triggerCombatAction`, which keeps its own cooldowns (`ProgressionModel.BASE_COOLDOWNS`, cut by a level-based
cooldown reduction, values unlike `Config/Abilities`), and plays its own animations and effects **without sending an
ActionRequest**, alongside Developer 1's input path. Its dash puts a `LinearVelocity` (58 studs/s for 0.22 s) on the
local root part; the client owns its character's physics, so this moves the player outside the server's rules (a
second, unvalidated dash on top of the server's). It also forces jumps (`ChangeState(Jumping)`), keeps Awakening and
levels locally, and reads attributes no server publishes (`AwakeningMeter`, `PlayerLevel`...). Levels (Lv 250),
cooldown reduction and banners are progression: out of scope for Phase 2 and gameplay that must be server-side.

**The DUMMY button ("NO SRV"):** it looks for a `SpawnDummy`-like remote that does not exist (no Contract entry);
the training dummy is spawned only through `ServerStorage.CombatDebug`, which a client cannot reach. It therefore
always shows "NO SRV". Not a defect of Developer 1's code; the button should be removed or replaced by a Studio-only
server path declared in the Contract.

**No problem found:** no Contract or server change, no invented asset id in Config (only `""` slots; one example
id in a doc comment), no secrets or binaries. A first name appears in comments (public repository: worth removing).

**Worth keeping or porting:**

| Item (Developer 2) | Where it should live | Owner |
|---|---|---|
| HUD layout presets (Desktop, Tablet, claw grips, left-handed, minimalist), layout editor, serialization, `HudLayoutModel` and its tests | `src/client/Hud/`, with the combat code removed and touch buttons sending intent through `Requests` | Developer 2 |
| CoreGui health suppress/restore fix and `HudController.spec` | `src/client/Hud/` | Developer 2 |
| Cooldown view, Awakening meter widget, damage-drain bar (`HudPolishModel`), ability-name swap | `src/client/Hud/`, reading the server's attributes ([HUD_DESIGN_DETAIL.md](HUD_DESIGN_DETAIL.md)) instead of local timers | Developer 2 |
| `SfxEngine` voice cap, ducking, de-duplication; `VfxBudget` caps | ported as policy into `Feedback/Sounds` and `Feedback/Effects` | Developer 1, with Developer 2's numbers |
| SFX and VFX cue tables, asset manifest validator, frame timings | merged into `Config/Style` and `Config/Animations` by a shared pull request | both |
| InfernoVfx silhouettes (recipes) | ported into `Feedback/Effects` | Developer 1 |
| Second animation controller, procedural animator, input buffer, client dash impulse, forced jump, local cooldowns, progression | dropped (D-024; server authority; out of scope) | — |
| Start menu, nametags | deferred to the Phase 3 player-experience work (needs the camera owner's agreement) | Developer 2 |

## 3. Developer 2 coordination requirements

1. Agree that #28 and #31 are not merged as they stand, and that the HUD comes back as one pull request on the
   current main (after #29 and #30), touching `src/client/Hud/` only, plus one line in `init.client.luau` that
   Developer 1 adds.
2. Remove `triggerCombatAction`, the client dash impulse, forced jumps and local cooldowns; touch buttons call the
   same semantic actions as the keyboard (`Config/Input`, `Requests`).
3. Read only server-published data: `CombatHealth`, `CombatMaxHealth`, `CombatState`, `CombatAbility<n>ReadyAt`,
   `CombatDashReadyAt`, `CombatBlockReadyAt`, `CombatStatusBurningUntil`, `CombatAwakeningMeter`,
   `CombatAwakeningUntil`, `CombatEnergy`/`CombatEnergyAt`/`CombatChargeGainAt` with `Energy.predict`.
4. Sounds, effects and animations go through Developer 1's runtime: fill ids in `Config/Animations` and
   `Config/Style` ([PHASE2_5_ASSET_INVENTORY.md](PHASE2_5_ASSET_INVENTORY.md)).
5. Progression (levels, cooldown reduction, banners) is a scope question for the project lead, not part of the HUD.

## 4. Phase 3 task breakdown (Proposed)

Reuses the existing systems: `Hud/` (Developer 2), the presentation runtime (`Feedback/`, `Animation/`,
`Config/Style`, `Config/Animations`), the energy and Awakening data already published, the mesh generator.

| ID | Task | Owner | Depends on | Done when |
|---|---|---|---|---|
| P3.1 | Approve the HUD: the project lead picks the mockup's answers (HUD_DESIGN_DETAIL section 7) | Lead | — | answers recorded in DECISIONS |
| P3.2 | Compact HUD, desktop, tablet, phone: health, Energy and Awakening meters, ability slots with cooldown rings and the too-little-energy state, status and state chips | Developer 2 | #29, #30 merged; P3.1 | S-test on three device emulations; HudModel tests for every slot state |
| P3.3 | Charging controls: desktop `R` hint, touch hold button, charging shimmer | Developer 2 (look), Developer 1 (input path) | P3.2 | the release-resend works from touch (S22 step 4 on a phone emulator) |
| P3.4 | Customisable layouts and claw-grip presets on the pure layout model (PHASE2_TECHNICAL_NOTES section 5), saving deferred | Developer 2 (UI), Developer 1 (model validation) | P3.2 | Lune tests for the model; presets in data |
| P3.5 | Original R15 animations: Idle, CombatIdle, Walk, Run, Jump, Fall, Land, four dashes, Block, Charge, the combat set | Developer 2 | Blender or Studio Animation Editor (section 5) | ids in `Config/Animations`; locomotion takes over (the whole five); S21 |
| P3.6 | Inferno movement presentation: Awakened stances, run lean, dash trails tuned | Developer 2 (clips), Developer 1 (tuning) | P3.5 | side-by-side look check by the lead |
| P3.7 | Original flame meshes and effects: view, refine and import the seven generated prototypes, or replace them | Developer 2 | Blender installed | ids in `Config/Style` effects; S21 step 2 |
| P3.8 | Final combat sounds for every `Config/Style` sound key | Developer 2 | original or licensed-for-use sources | ids filled; one pass for loudness |
| P3.9 | Port SfxEngine policy (voice cap, ducking) and VfxBudget into the runtime | Developer 1 | #28 numbers agreed | unit tests for the policy |
| P3.10 | Confluence arena visual polish (lighting snippet in #28, D2-02/D2-03 plans) | Developer 2 | the arena layout spec (#12) | Studio-owned; screenshots for the lead |
| P3.11 | Performance pass with assets in: P1-P3 measurements, mobile | both | P3.5 to P3.8 | numbers recorded |

Not in Phase 3 unless the project lead adds it: a second fighting style, progression, monetization.

## 5. Asset production

**Tooling found on this machine (2026-12-20):** Roblox Studio is installed; Rojo 7.7.1, Lune, StyLua, Selene and
luau-lsp are pinned in `rokit.toml`; Python 3 is available. **Blender is not installed**, so the Blender import script
(`art/vfx/blender_import.py`) has never run and no generated mesh has been viewed.

**Workflows** (details in [ASSET_PIPELINE.md](ASSET_PIPELINE.md)):

- **Animations:** Roblox Studio's Animation Editor on an R15 rig (no install needed), or Blender with an R15 rig
  exported as FBX. Publish from Studio by a human, report the id, fill `Config/Animations`. Durations: the table in
  [ANIMATION_INTEGRATION.md](ANIMATION_INTEGRATION.md) (fitted clips are stretched to the move).
- **Meshes:** `python art/vfx/generate_meshes.py` regenerates the seven OBJ prototypes; open them in Blender (import
  script) or import straight into Studio (Import 3D), check scale and orientation, upload by a human, fill the id in
  `Config/Style` `effects`. Effect sizes are scales of the mesh as authored.
- **Sounds:** original recordings or sources whose licence allows use; upload by a human; fill `Config/Style`
  `sounds`. Keys and moments: [PHASE2_5_ASSET_INVENTORY.md](PHASE2_5_ASSET_INVENTORY.md) section 2.

**Status of every asset class:**

| Class | Runtime (code that plays it) | Prototype | Production |
|---|---|---|---|
| Animations | implemented: combat, locomotion, directional dashes | none | none (no id) |
| Sounds | implemented: every `Config/Style` key | none | none (no id) |
| Mesh effects | implemented: seven effect keys | seven generated OBJ meshes, script-validated, never viewed, not imported | none (no id) |
| Imbuement flames | implemented | procedural particles (`EA_Imbue_TEMP`) | none |
| Trails | implemented | procedural trail (`EA_Trail_TEMP`) | none |
| HUD | Developer 1's minimal health and state HUD; Developer 2's full HUD on #28/#31 | the mockup | none approved |

No asset id has been invented; none has been uploaded by this work.

## 6. Remaining blockers

1. No Phase 2 or 2.5 change has run in Studio: S22 (Parts A and B) is needed before #29 and #30 can merge.
2. #28 and #31 need Developer 2's agreement on section 3 before any HUD work can land.
3. P3.1: the project lead's answers on the HUD questions.
4. Blender is not installed here: the mesh prototypes stay unviewed until a human with Blender or Studio imports them.
5. Every production asset needs a human upload and a reported id.
