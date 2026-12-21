# Phase 2 closure and the Phase 3 plan: Anime Combat and Power Identity

**Status: Proposed** (Developer 1's agent, 2026-12-20, from the project lead's "Final Phase 2 closure" brief; revises the
first version of this file, whose task numbers P3.1 to P3.11 are replaced). Only the Phase 3 scope is confirmed (tracks A and B, D-026, 2026-12-20); the rest is
proposed. The project lead now calls the next phase "Phase 3: Anime Combat and Power Identity"; the first version called it "Player
Experience and Production Assets", and [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md) still names Phase 3 "Initial
elemental kits". Naming and ordering phases is the project lead's change to make there. This plan keeps both bodies of
work, as tracks A and B in section 7, which is the confirmed scope.

The direction is not new: [DECISIONS.md](DECISIONS.md) D-022 (confirmed by Developer 1) already says fighters are original
fighting styles of an anime-inspired archetype, a power attribute says what the powers are, and several styles can share
an attribute. The design proposals for Phase 3 are in [PHASE3_COMBAT_IDENTITY.md](PHASE3_COMBAT_IDENTITY.md). The
instructions for Developer 2's smaller integration pull request are in
[DEVELOPER2_INTEGRATION_BRIEF.md](DEVELOPER2_INTEGRATION_BRIEF.md).

## 1. Branches and pull requests (heads read 2026-12-20)

```
main (ccedcee, PR #27)
 ├── #29 go/phase2-inferno-identity   e6f385c  Developer 1, draft   Phase 2, #33 (merged into it), consolidation fixes
 │    └── #30 go/phase2-5-style-polish  Developer 1, draft   Phase 2.5, stacked on #29 (contains all of #29), and this closure
 ├── #28 dev2/combat-feel-pass        4a16c86  Developer 2, draft   based on main at b059b45, 169 commits behind
 │    └── #31 feat/hud-autostart      d665482  Developer 2, draft   stacked on #28, 10 more commits
 └── #2, #12 to #16  Developer 2, documentation drafts
Closed: #32 (practice dummy, closed unmerged at the project lead's request; nothing of it lives elsewhere).
Merged: #33 (HUD design detail) into #29's branch.
```

Checks: `check` passes in CI on #28 and #31 (their own base, 111 tests), and on #29 and #30. Developer 1's tree passes
`lune run check` (format, lint, types, 419 tests) and `lune run build`. No branch of Developer 2 was changed.

### Recommended integration sequence

1. **#29 to main**, after Part A of the consolidated Studio session ([STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md) S22) passes.
   Part A passed 338 of 338 at `9ab91ab` (developer-reported, 2026-12-20). It carries Phase 2, the HUD design detail and
   the consolidation fixes.
2. **#30 to main** (retarget to `main` after step 1), after Part B of S22 (eight steps by hand, not run yet).
3. **Developer 2's integration pull request** on the main of step 2, touching the files in the brief only. It is new, not
   #28 or #31.
4. **#28 and #31 closed or reduced** by Developer 2 once their keepable parts are in step 3.

Nothing is merged without the project lead's explicit instruction. Do not merge #28 or #31 into a Developer 1 branch, and
do not merge them to main as they are: they add a second runtime (section 3).

### What actually happened (2026-12-20, evening)

#30 was merged into #29's branch, #34 into #30's and #35 into #34's, and #28 was merged into main; #29 was then closed
as redundant. Merging a stacked pull request into its base does not reach main, so none of Phase 2, 2.5 or 3 was on
main after that. The project lead chose (2026-12-20) to bring main into the Phase 2 and 2.5 branch and send that to
main as one pull request (`go/phase2-main-sync`), with Phase 3 parked on its branches. The one clash, resolved there:

- `Animation/AnimationController.luau` existed on both sides as two different modules. Developer 1's event-driven one
  stays the game's animation owner (D-024). Developer 2's action animator from #28 is kept unchanged as
  `Animation/ActionAnimator.luau`; nothing at runtime starts it, only `Dev/Dev2Playtest`'s soak uses it. Folding it
  into the owner or removing it is the developers' call (a `shortcut:` note marks it).
- `Dev/Dev2Playtest`'s showcase took the camera itself, which the one-camera-owner check forbids. It now asks the
  camera owner: `Feedback/CameraFeel.hold` gives the same fixed shot and puts the camera back as it was.

The section 3 findings about #28 (a second runtime) still stand for code that runs in the game; they are now on main
and are reviewed there, not in this branch.

## 2. The first version's findings, checked against the latest code

Method: the diff of `d665482` over `4a16c86` and over `main`, `git grep` at `d665482` for each claim, and `lune run
check` on a throwaway worktree of `d665482`. Developer 2's files were read, not changed, and nothing was posted on their
pull requests.

| Claim | Result at `d665482` |
|---|---|
| Client dash: a `LinearVelocity` on the local root | Holds: `HudLayoutController` creates `DashLinearVelocity` (line 367). |
| Forced jump | Holds: `humanoid:ChangeState(Jumping)` (line 513). |
| Local cooldowns | Holds: every ability, the light attack and the dash use `effectiveCd(ProgressionModel.BASE_COOLDOWNS.*)`. |
| Local Awakening | Holds: reads an attribute named `AwakeningMeter`, which no server publishes (the server publishes `CombatAwakeningMeter`). |
| No `ActionRequest` from the HUD | Holds: the HUD never calls `Requests.send`; the only `FireServer` and `InvokeServer` are the DUMMY button looking for remotes that do not exist (lines 1556 to 1567). |
| Second animation controller at the same path | Holds: `src/client/Animation/AnimationController.luau` on both sides (add/add conflict). |
| Second camera owner | Holds, and one more found: `Menu/StartMenuController` sets `CameraType` and `CameraSubject`, and `Dev/Dev2Playtest` sets `CameraType`. |
| Progression | Holds, and wider: `ProgressionModel` (Lv 250) is also read by `NametagController`. |
| Second sound and effect controllers | Holds: `SfxController` and `InfernoVfx` (with `SfxEngine` and `VfxBudget` behind them) are called from the HUD controller, not from server events. |
| First name in comments | Holds (public repository): `HudLayoutController`, `HudLayoutModel`, `Dev2Playtest` and `docs/DEV2_PLAYTEST.md`. |
| No Contract or server change, no invented asset id | Holds. |
| "#31 adds +2 lines" | Wrong: 17 files, +5383 -268 over #28. |

These rules are now enforced by CI on Developer 1's tree: `tests/ClientBoundaries.spec.luau` fails on a client module
that moves or heals a fighter, sends to the server outside `Requests`, takes the camera outside `Feedback/CameraFeel`,
writes joints or touches the Animate script outside `Animation/`, or requires progression. Run on the files of `d665482`
it fails on exactly the items above (checked once, not committed), so Developer 2's pull request can be checked by the
same test.

## 3. The procedural animator (`src/client/Animation/ProceduralAnimator.luau`, #31 commit `86d6878`)

The first version of this file dropped it. The project lead asked for it to be evaluated before it is discarded. What was
read, and what was not:

**Read (code, 1646 lines, and its 545-line spec; its invariants pass in `lune run check`):** poses are small numeric
specs (degrees and studs) compiled by `build()` into one `CFrame` per R15 joint, with foot planting (a pelvis `drop`
solves both knees), shoulder aim along an exact world direction, and a head that keeps looking at the target. Strike clips
come from one generator with anime hit-stop timing: anticipation, a 45 ms snap, a held impact frame with a small
overshoot, follow-through, settle. There are eleven clips (`MeleeHit1` to `MeleeHit4`, `DirectionalDash`, `Block`, `Jump`,
`Fire1EmberBurst`, `Fire2BrawlerRush`, `Fire3FlameUpper`, `Awakening`) and a living `CombatIdle` to run blend that
crossfades from a snapshot of the live pose, so there are no pops. It writes on `PreSimulation`, needs no uploaded id, and
restores on unbind and death.

**Not evaluated: visual quality.** Nothing here was run in Studio and no frame was seen. Whether the poses read as good
animation is the project lead's and Developer 2's judgement, from a Studio session (section 3.4).

### 3.1 What is worth keeping

The authoring layer: the spec vocabulary and its sign conventions, `build()`, the strike generator, the easing set, and
the tests. It is a fast, readable, data-first way to author and tune an anime strike without Blender or an upload, which
is what the project is short of. It needs no network, no server and no asset id.

### 3.2 What cannot be kept as written (verified in the code)

1. **Other players do not see it.** It writes `Transform` on the local character's joints. The Animator replicates
   animation tracks; a client's own `Transform` writes do not replicate (Roblox behaviour: to be confirmed with two
   clients in S23, section 3.4). The opponent in a duel would see Roblox's default pose or nothing. For a multiplayer
   fighting game this alone rules it out as the production path.
2. **It is driven by the client's own input, not by the server.** `HudLayoutController` calls `ProceduralAnimator.play`
   at the press. A server refusal (cooldown, energy, stun) still plays the clip.
3. **Its clips do not match the server's timing.** Impact is `anticipation x duration + 45 ms`:

   | Action | Server cast ends, effect leaves at | Server action (cast + recovery) | Clip impact at | Clip length |
   |---|---|---|---|---|
   | Light 1 | 0.10 s | 0.55 s | 0.133 s | 0.42 s |
   | Ignition Fist | 0.25 s | 0.45 s | 0.282 s | 0.95 s |
   | Crimson Rush | 0.22 s | 0.47 s | 0.221 s | 0.80 s |
   | Infernal Roar | 0.25 s | 0.60 s | 0.265 s | 1.00 s |

   The Fist's clip would land 32 ms after the server's hit and outlast its action by 0.5 s. The fix is a playback rate
   that puts the clip's impact on the server's moment (section 3.3), the same idea as `fitSeconds` in
   `Shared/AnimationCues`.
4. **It fights the existing locomotion owner.** It disables the Animate script and stops its tracks, as
   `Animation/LocomotionPlayer` does. When the other owner has already disabled the script, it records `animateWasEnabled` as false, so on
   unbind it restores "disabled" and Roblox's default animation never comes back. And it writes every joint every frame,
   so it hides any uploaded track playing on the same character.
5. **One character only** (module-level state): not the training dummies, not other fighters. Acceptable for a local
   fallback, not for the presentation runtime.
6. **Gaps in the set:** no walk, fall, land, charge, hit reaction, stun, defeat, block-release or awakened variants
   (`BreakerFist`, `ReboundRush`, `HookRoar`); one non-directional dash; `Jump` is a fixed 0.5 s.

### 3.3 How it is incorporated (Proposed, decision D-027)

One animation owner per character, chosen per style by data: `Config/Style` gets one field, `animationDriver`, either
`"tracks"` (today: `Config/Animations` ids through `AnimationController` and `LocomotionPlayer`) or `"procedural"`.
The two never run on one character, so nothing fights over a joint and nothing restores the wrong Animate state.

- **Where it lives:** `src/client/Animation/`, which the boundary test already reserves for joint writers. Developer 2
  writes the player and reviews against D-024; Developer 1 wires it (the brief, section "Animation seam").
- **What drives it:** `Shared/AnimationCues` only: the cue for a `CombatHappened` event or a `CombatState` change names a key
  of `Config/Animations`; when the style's driver is procedural, `AnimationController` calls the procedural player for that
  key instead of loading a track. The player takes the server's impact moment and scales the clip to it (3.2 item 3).
  Local input never plays a clip.
- **Per rig, not per module:** `attach(character)` returns a handle held in the same `Rig` record as the tracks, so
  respawn, `detach` and the dummies use the existing lifecycle. Developer 2's module-level state goes.
- **The production path is baked tracks.** The clips are data (joint transforms over time). A Studio-only script (by
  Developer 2, under `art/`, not run by the game) turns each clip into a `KeyframeSequence` on an R15 rig; a human
  publishes it from the Animation Editor and reports the id; the id goes into `Config/Animations` and the style flips to
  `"tracks"`. Then every player, the dummies and the opponent see it, with no per-frame Lua. The procedural player stays
  as the authoring preview and the fallback for a style that has no uploaded set yet.
- **Not now:** a second joint-writing path for remote players (no replication story), walk or fall clips (author them as
  clips first), and any change to server timing to suit a clip (the clip fits the server, never the reverse).

### 3.4 What the project lead decides, and what a human must run

Decisions are in section 8. Studio (Proposed S23, written when the integration pull request exists): two clients; the
local fighter's strike, dash, block and awaken play from server events; the opponent sees the same (or does not, which
confirms 3.2 item 1 and makes baking mandatory); a refused request plays nothing; respawn mid-clip; a style flipped to
`"tracks"` returns Roblox's default animation when unbound; side-by-side look check by the lead.

## 4. The six conflicts and their resolution

| Conflict (#31) | Resolution (Proposed) | Enforced by |
|---|---|---|
| Duplicate client dash movement (`LinearVelocity`, 58 studs/s, 0.22 s) | Removed. The HUD button is the semantic `Dash` action (`Config/Input`) and sends `Requests.send("Dash", aim)`. The server's `Server/Movement` moves the character; the client plays the clip and trail on the `Dash` event. | `ClientBoundaries` (no motion), review |
| Independent client cooldowns (`BASE_COOLDOWNS`, level-based reduction) | Removed. Rings read `CombatAbility<n>ReadyAt`, `CombatDashReadyAt`, `CombatBlockReadyAt` in server time (`Workspace:GetServerTimeNow()`), and `CombatEnergy` with `Energy.predict` and `Energy.costOf` for the too-little-energy state ([HUD_DESIGN_DETAIL.md](HUD_DESIGN_DETAIL.md)). | `ClientBoundaries` (no progression), `HudModel` tests, review |
| Local Awakening calculations (own meter, local lock, local timer) | Removed. The meter widget reads `CombatAwakeningMeter` and `CombatAwakeningUntil`. The button is the `Awaken` action; the server refuses it when the meter is not full. | review, S22 step 6 |
| HUD actions that do not use `ActionRequest` (`triggerCombatAction`, forced jump, the DUMMY button) | Every button maps to a semantic action of `Config/Input` and goes through `Input` and `Requests`. The jump is Roblox's own (touch jump button), never forced. The DUMMY button is removed (the dummy is Studio-only, `ServerStorage.CombatDebug`). | `ClientBoundaries` (one remote user, no `ChangeState`) |
| Duplicate animation, sound and VFX controllers | One runtime (D-024). Animation: section 3.3. Sound: `SfxEngine`'s voice cap, ducking and de-duplication are ported into `Feedback/Sounds` as policy with their numbers. VFX: `VfxBudget`'s caps into `Feedback/Effects`; `InfernoVfx` silhouettes become effect recipes in `Config/Style` and `Feedback/Effects`. The second controllers are not merged. | file conflicts, review, `ClientBoundaries` (one animation owner) |
| Competing camera ownership (start menu, playtest tool) | `Feedback/CameraFeel` is the only camera owner. The start menu is deferred to the player-experience track and then asks CameraFeel (the API is added with it); the playtest tool stays out of the shipped client. | `ClientBoundaries` (one camera owner) |

Progression (levels, cooldown reduction, banners, nametag levels) stays isolated: out of Phase 3 until the project lead
approves it, and then server-side.

## 5. Developer 2's work: keep, port, drop

| Item | Where it should live | Owner |
|---|---|---|
| HUD layout presets (Desktop, Tablet, claw grips, left-handed, minimalist), layout editor, serialisation, `HudLayoutModel` and tests | `src/client/Hud/`, combat code removed, buttons send intent through `Requests` | Developer 2 |
| CoreGui health suppress/restore fix, `HudController.spec` | `src/client/Hud/` | Developer 2 |
| Cooldown view, Awakening widget, damage-drain bar (`HudPolishModel`), ability-name swap | `src/client/Hud/`, reading server attributes | Developer 2 |
| Procedural pose and clip authoring (`build`, strike generator, specs, tests) | `src/client/Animation/`, behind the seam of 3.3; also the source for baked tracks | Developer 2 writes, Developer 1 reviews |
| `SfxEngine` voice cap, ducking, de-duplication; `VfxBudget` caps | ported as policy into `Feedback/Sounds` and `Feedback/Effects` | Developer 1, with Developer 2's numbers |
| SFX and VFX cue tables, asset manifest validator, frame timings | merged into `Config/Style` and `Config/Animations` by a pull request both see | both |
| `InfernoVfx` silhouettes | effect recipes in `Feedback/Effects` and `Config/Style` | Developer 1 |
| Second `AnimationController`, input buffer, client dash impulse, forced jump, local cooldowns, local Awakening, progression | dropped (D-024, server authority, scope) | n/a |
| Start menu, nametags | player-experience track, after the camera question | Developer 2 |
| `Dev2Playtest` | stays out of the shipped client (a Studio-only tool, in `art/` or a plugin) | Developer 2 |

## 6. Developer 2 coordination requirements

1. Agree that #28 and #31 are not merged as they stand, and that the work returns as the smaller pull request in the brief
   on the main of section 1 step 2.
2. Run `lune run check` on that pull request: `tests/ClientBoundaries.spec.luau` is the objective part of review.
3. Read only server-published data, and use only semantic actions ([DEVELOPER2_INTEGRATION_BRIEF.md](DEVELOPER2_INTEGRATION_BRIEF.md)).
4. Remove the first name from comments and docs of a public repository.
5. Progression is a scope question for the project lead, not part of the HUD.

Developer 1 has posted nothing on #28 or #31. A note for Developer 2 can be drafted from the brief when the project lead
says so.

## 7. Phase 3 task breakdown (Proposed)

Reuses the existing systems: `Config/Abilities`, `Config/LightCombo`, `Config/Statuses`, `Config/Reactions`,
`Config/Awakening`, `Config/Style`, `Config/Animations`, `Hud/`, the presentation runtime, the mesh generator.
Design detail, schema sketches and the questions: [PHASE3_COMBAT_IDENTITY.md](PHASE3_COMBAT_IDENTITY.md).

**Track A: combat identity (Developer 1; design review by Developer 2)**

| ID | Task | Depends on | Done when |
|---|---|---|---|
| A1 | Style data layer: `Config/Styles`, per-fighter combo and loadout, `Entry.style`; delete the module-level loadout and the `brawler` flag ([FIGHTING_STYLES.md](FIGHTING_STYLES.md) 3.3 items 2 to 4, 6, 7) | D-026 (confirmed) | **Built on `go/phase3-style-data`, draft PR stacked on #30.** The Brawler's numbers unchanged; Studio command `style`; `tests/Styles.spec.luau`. S22 Part A (the self-test) re-run on it: 338 of 338 passed (developer-reported 2026-12-20, same count as before A1) |
| A2 | Tidal Vanguard v0: three abilities in existing shapes, a Soaked body cue, a second `Config/Style` profile keyed by fighter | A1 | Studio duel Brawler against Vanguard; self-test checks for the three abilities. **Part 1 built** (draft PR stacked on #34): the three abilities, combo, `tidal_vanguard` style, energy costs, no Awakening for it, per-player Studio `style`, self-test S23. **Part 2 partly built** (`go/phase3-style-look`, draft, never seen in Studio): the `CombatStyle` attribute, the client reading each fighter's own combo, element and imbuement cues, the Soaked drops; **not built:** a per-style `Config/Style` profile (sounds, effects, trails, animations) |
| A3 | First interaction: the Vanguard's self-hit, so a Fire and Water duel can reach Steam ([AWAKENING_AND_INTERACTIONS.md](AWAKENING_AND_INTERACTIONS.md) 2.6) | A2 | the tests listed there |
| A4 | Ability clash v0: effect against effect, melee only if the lead asks ([PHASE3_COMBAT_IDENTITY.md](PHASE3_COMBAT_IDENTITY.md) section 4) | A2, the lead's yes (question 3 there) | clash rules in pure code with Lune tests; one Studio duel |
| A5 | Second form: the Vanguard's flow form beside Inferno Awakening; generalise `Config/Awakening` into forms only now | A2 | both forms through one meter-and-state path; S17 checks unchanged |
| A6 | Style choice: a `SelectStyle` request, validated, and a selection screen (Contract change, both developers see it) | A2, the lead's answer on how a style is chosen (Q-03) | the Contract spec and a Studio test of spam, repeat and death |
| A7 | Movement tier 1: per-style dash and walk numbers as data ([PHASE3_COMBAT_IDENTITY.md](PHASE3_COMBAT_IDENTITY.md) section 5) | A1 | numbers in `Config/Styles`; dash checks unchanged for the Brawler |

**Track B: player experience and production assets (Developer 2 unless noted)**

| ID | Task | Depends on | Done when |
|---|---|---|---|
| B1 | The lead approves the HUD ([HUD_DESIGN_DETAIL.md](HUD_DESIGN_DETAIL.md) section 7) | n/a | answers recorded in DECISIONS |
| B2 | The integration pull request of the brief: HUD on three devices, server-fed rings and meters, charging controls, layouts and claw-grip presets as data | #29, #30 merged; B1 | the brief's checklist; `ClientBoundaries` green; S-test on three device emulations |
| B3 | The animation seam and the bake script (3.3) | B2 not required; #30 merged | S23 on two clients; one clip baked, published by a human, id in `Config/Animations`, style flipped to tracks |
| B4 | Original R15 animations: Idle, CombatIdle, Walk, Run, Jump, Fall, Land, four dashes, Block, Charge, the combat set, per style | B3 | ids in `Config/Animations`; locomotion takes over (the whole five); S21 |
| B5 | Original flame meshes and effects; Tidal effects when A2 exists | Blender or Studio import | ids in `Config/Style`; S21 step 2 |
| B6 | Final combat sounds for every `Config/Style` key | original or licensed sources | ids filled; one loudness pass |
| B7 | Port SfxEngine policy and VfxBudget into the runtime | numbers agreed (Developer 1 does it) | unit tests for the policy |
| B8 | Confluence arena polish | the arena layout spec (#12) | Studio-owned; screenshots for the lead |
| B9 | Performance pass with assets in, mobile included (Developer 1 and Developer 2) | A2, B4 to B6 | numbers recorded |

Not in Phase 3 unless the project lead adds it: progression, monetization, a third style, non-elemental attributes.

## 8. Decisions that need the project lead

These are proposals; each becomes confirmed only when the project lead says so. D-026 and D-027 in
[DECISIONS.md](DECISIONS.md) carry the first two.

1. **D-026, Phase 3 scope: confirmed 2026-12-20, tracks A and B.** Roadmap name and the AGENTS.md phase line are not
   edited yet (the lead's, or on instruction).
2. **D-027, the animator's role:** procedural clips are the authoring source and a local fallback behind
   `animationDriver`, production is baked tracks (section 3.3). The alternative is to drop it as the first version said.
3. **Whether a second style is next** (Tidal Vanguard, as FIGHTING_STYLES section 9 recommends) before or after the HUD
   pull request lands.
4. **How a style is chosen** (Q-03): a screen, a pick at spawn, or a fixed assignment for playtests.
5. **Jumping while charging** (S22 step 4): the consolidation made a charging fighter unable to walk or jump (D-023,
   Provisional). The lead keeps or reverts it.
6. **HUD questions** (HUD_DESIGN_DETAIL section 7), and **progression**: out of scope until approved.

## 9. Asset production

**Tooling found on this machine (2026-12-20):** Roblox Studio is installed; Rojo 7.7.1, Lune, StyLua, Selene and luau-lsp
are pinned in `rokit.toml`; Python 3 is available. **Blender is not installed**, so the Blender import script
(`art/vfx/blender_import.py`) has never run and no generated mesh has been viewed.

**Workflows** (details in [ASSET_PIPELINE.md](ASSET_PIPELINE.md)):

- **Animations:** Roblox Studio's Animation Editor on an R15 rig (no install needed), the bake of 3.3, or Blender with an
  R15 rig exported as FBX. Publish from Studio by a human, report the id, fill `Config/Animations`. Durations: the table in
  [ANIMATION_INTEGRATION.md](ANIMATION_INTEGRATION.md) (fitted clips are stretched to the move).
- **Meshes:** `python art/vfx/generate_meshes.py` regenerates the seven OBJ prototypes; open them in Blender (import
  script) or import straight into Studio (Import 3D), check scale and orientation, upload by a human, fill the id in
  `Config/Style` `effects`. Effect sizes are scales of the mesh as authored.
- **Sounds:** original recordings or sources whose licence allows use; upload by a human; fill `Config/Style` `sounds`.
  Keys and moments: [PHASE2_5_ASSET_INVENTORY.md](PHASE2_5_ASSET_INVENTORY.md) section 2.

**Status of every asset class** (implemented runtime, prototype asset and production asset are different things):

| Class | Runtime (code that plays it) | Prototype | Production |
|---|---|---|---|
| Animations | implemented in Developer 1's runtime: combat, locomotion, directional dashes (from ids) | Developer 2's procedural clips on #31, not in the runtime, never seen by this work | none (no id) |
| Sounds | implemented: every `Config/Style` key | none | none (no id) |
| Mesh effects | implemented: seven effect keys | seven generated OBJ meshes, script-validated, never viewed, not imported | none (no id) |
| Imbuement flames | implemented | layered procedural particles and a light (`EA_Imbue_TEMP_*`, `Config/ImbuementLook`), engine sprites only | none |
| Trails | implemented | procedural trail (`EA_Trail_TEMP`) | none |
| HUD | Developer 1's minimal health and state HUD | Developer 2's full HUD on #28 and #31; the mockup | none approved |

No asset id has been invented; none has been uploaded by this work.

## 10. State of Phase 2 and remaining blockers

1. S22 Part A passed (338 of 338, developer-reported). **Part B is not run**, so #29 and #30 cannot merge. Developer 1 is
   holding until Developer 2's animation work is ready to be looked at together.
2. Known limits left as they are, not reopened: the `Fighters` removal callback relies on the model's `Destroying`; the
   energy reward rewrites the energy timestamp on each hit (replication churn only); the Feedback delay threads are not
   cancelled on `stop()`. Each is presentation or bookkeeping, none changes a combat result.
3. The integration pull request needs Developer 2's agreement (section 6) and the lead's answers (section 8).
4. Blender is not installed here; the mesh prototypes stay unviewed until a human imports them.
5. Every production asset needs a human upload and a reported id.
