# Developer 2 work packages

Status of every package, with the evidence for it. Rules for moving a package between sections:

- **READY**: you can start now. Everything it needs exists. Do not wait for Developer 1.
- **IN PROGRESS**: you have a branch and commits. Name the branch.
- **BLOCKED**: it cannot proceed, and exactly what is missing is written down. Start another package.
- **REVIEW**: a pull request is open. Name it.
- **COMPLETE**: merged by a human, **and** the acceptance criteria are met with evidence (a link, a result).
  Nothing is complete without evidence.

All numbers and designs you write are **Provisional** until both developers confirm them
([DECISIONS.md](DECISIONS.md)). The responsibility split behind these packages is **Provisional** too: it
becomes final when you confirm it (Q-06). Say so in a pull request or an issue if you disagree.

Terms used below. *Coordination files* are files you may change only after the request step in
[TEAM_WORKFLOW.md](TEAM_WORKFLOW.md). *Studio-only* work lives in a Studio place and is never in Git
(see [DEVELOPER2_ONBOARDING.md](DEVELOPER2_ONBOARDING.md) section 6).

## Board

| ID | Package | Status | Evidence or what is missing |
|---|---|---|---|
| D2-01 | Steam and ability design | **REVIEW** | Pull request #2 (`dev2/steam-design`, commit `8f3e6fe`). Developer 1's agent reviewed it: [TASKS.md](TASKS.md), "T1.0 review notes". Its base branch is stale; see the package. Not yet reviewed by Developer 1. |
| D2-02 | The Confluence arena blockout | **SPEC SUBMITTED** (pull request #12, under review) | The Studio blockout itself is not started. It needs you to accept the constraints in D-018, and a Studio place (own copy, or Team Create after Developer 1's owner steps). A no-Studio fallback exists. |
| D2-03 | Arena environment asset plan | **SUBMITTED** (pull request #13, under review) | Documentation only. Depends on nothing. |
| D2-04 | Visual effects | **SPEC SUBMITTED** (pull request #14, under review); integration **BLOCKED** | Presentation events do not exist yet (see [INTEGRATION_CONTRACTS.md](INTEGRATION_CONTRACTS.md)). |
| D2-05 | Combat HUD | **SPEC SUBMITTED** (pull request #15, under review); integration of health and state waits for Q-06 | The health and state attributes (T1.1) are on `main` and passed Studio S7 (developer-reported 2026-12-19). Wiring a HUD in `src/client/` still needs the Q-06 decision. |
| D2-06 | Original animations | **BLOCKED** | Needs real combat timings (T1.3, T1.4 on unmerged branches) and a human to upload. Requirements and naming can be written now. |
| D2-07 | Playtest preparation | **SUBMITTED** (pull request #16, under review) | Documentation only. |

COMPLETE: none yet.
IN PROGRESS: none recorded. Add your branch here when you start.

Old names: WP-A is D2-02, WP-B is D2-01, WP-C is D2-04 and D2-05, WP-D is D2-07.

---

## D2-01 Steam and ability design

- **Objective.** Turn the Provisional draft into a specification the developers can confirm: Steam's
  gameplay, the first Fire ability, the first Water ability. Feeds task T1.0 and decision Q-01.
- **Priority.** High. It gates the ability and Steam implementation (T1.6, T1.7). It does not gate
  combat core, input, light combo, dash or block, which are built without it.
- **Dependencies.** None. Read the review notes first ([TASKS.md](TASKS.md), "T1.0 review notes").
- **Allowed files.** `docs/GAME_DESIGN.md` (add; see below), a new `docs/STEAM_AND_ABILITIES_SPEC.md`,
  `art/concepts/`.
- **Coordination files.** Anything in `src/`. This package changes no code.
- **Requirements.** Keep your existing proposal exactly as written; **do not overwrite it**. Write the
  refinement as a new section "WP-B revision 2" below it, or as the new spec file that links to it.
  Required content:
  1. Steam gameplay specification (what it does, how long, how big, what limits it).
  2. First Fire ability specification and first Water ability specification.
  3. Counterplay analysis for each, and for Steam.
  4. Provisional balance values with the reason for each.
  5. Reaction interaction rules, including the order of effects, who owns a reaction-made Steam, and
     what happens at each limit (the review notes list the gaps).
  6. Visual readability requirements (what a player must be able to see during Steam).
  7. Open design questions, each with your recommendation.
  8. Proposed playtest scenarios.
- **Acceptance.** Every item above is present; each number is marked Provisional; every gap in the review
  notes has an answer or an explicit open question.
- **Testing.** `lune run check` and `lune run build` pass; CI is green. No Studio check applies.
- **Deliverables.** A design pull request.
- **Branch.** Keep `dev2/steam-design`; add commits to it. A new branch `dev2/steam-spec-2` is also fine.
- **Integration.** Pull request #2's base is `go/phase-0-foundation`, which is already merged. Retarget the
  pull request to `main` (GitHub: edit the pull request, change the base). Its diff stays the same.
  Confirmation of the design is a human step; do not mark anything Confirmed.

## D2-02 The Confluence arena

- **Objective.** A functional blockout of the first combat arena. Not final art, not a big map.
- **Priority.** High. Phase 1 criterion 1 needs it (T1.9).
- **Dependencies.** Studio access (see Integration), and your acceptance of the constraint list in D-018.
- **Allowed files.** The Studio place only (`Workspace.Arena`); notes and screenshots under `docs/` and
  `art/concepts/`; a layout document `docs/ARENA_LAYOUT.md`.
- **Coordination files.** Anything in `src/`; the Rojo mapping. The arena needs no code.
- **Requirements.** Supports 8 to 12 players and stays useful for two. Folder `Workspace.Arena`; anchored,
  plain-material parts; a readable central area of about 120 x 120 studs; multiple approach routes; two
  elevated platforms 6 to 10 studs high with ramps; balanced spawns in `Workspace.Arena.Spawns` (2 to 4
  `SpawnLocation`s on opposite sides, at least 60 studs apart, clear sightlines); shallow decorative water
  (cosmetic, no gameplay); landmarks (a Fire and a Water monument); 2 to 3 anchored parts tagged
  `ReactiveProp` with no scripts; invisible boundary walls and a `KillPlane` part below the map;
  predictable collision; a low part count; an elemental visual identity from
  [ART_DIRECTION.md](ART_DIRECTION.md). Original parts only.
- **Acceptance.** Two players can walk every route without getting stuck; spawns are fair (neither side has
  a clear advantage, which you justify in the note); S4 passes with the map; S5 passes (Rojo never lists
  Workspace); a top-down screenshot and a short note with measured dimensions are in the pull request.
- **Testing.** A human runs S4 and S5 ([STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md)) with the map. Report which
  ran and what happened.
- **Deliverables.** The arena in a Studio place; `docs/ARENA_LAYOUT.md` with dimensions and coordinates;
  screenshots; a pull request with the note (and the exported `.rbxm` kept outside Git until Developer 1
  decides).
- **Branch.** `dev2/arena-blockout`.
- **Integration.** Studio access: use Option A (your own copy) today, or Option B (Team Create) after
  Developer 1's owner steps ([DEVELOPER2_ONBOARDING.md](DEVELOPER2_ONBOARDING.md) section 6). Never publish.
  **Fallback if you have no Studio at all:** write `docs/ARENA_LAYOUT.md` as a complete top-down
  specification (a dimensions table, a coordinate table for every part, spawn positions, a diagram under
  `art/concepts/`) so anyone can build the blockout from it. Mark the status REVIEW with "layout only".

## D2-03 Arena environment asset plan

- **Objective.** A modular asset plan so the arena grows without rework.
- **Priority.** Medium. Do it after the layout exists; do not decorate before the layout is approved.
- **Dependencies.** None to write; the layout from D2-02 sharpens it.
- **Allowed files.** A new `docs/ARENA_ASSET_PLAN.md`, `art/concepts/`.
- **Coordination files.** `src/shared/Config/*` (asset IDs go there, later, by Developer 1).
- **Requirements.** Categories: platforms, pillars, walls, bridges, stone structures, water features,
  elemental monuments, decorative vegetation, boundary markers, spawn landmarks. For each: a modular
  unit size on a stud grid, a collision convention (what collides, what does not, and why), a naming
  scheme, where it lives in Workspace, a rough part-count budget, and a note on original sourcing.
  One scale rule for the whole set. Reusable geometry over unique pieces.
- **Acceptance.** A new contributor could build a piece from the plan; the plan states a part-count
  budget; nothing in it needs a copied asset.
- **Testing.** `lune run check`, `lune run build`, CI. No Studio check.
- **Deliverables.** The document and a pull request.
- **Branch.** `dev2/environment-assets`.
- **Integration.** Asset IDs follow the process in [DEVELOPER2_ONBOARDING.md](DEVELOPER2_ONBOARDING.md)
  section 7.

## D2-04 Visual effects

- **Objective.** Reusable effect concepts and isolated prototypes, readable first and spectacular second.
- **Priority.** Medium.
- **Dependencies.** None for concepts and demo scenes. Wiring effects to the game depends on presentation
  events that do not exist yet (see [INTEGRATION_CONTRACTS.md](INTEGRATION_CONTRACTS.md), "Proposed").
- **Allowed files.** A new `docs/VFX_SPEC.md`, `art/concepts/`, demo scenes in your Studio place under
  `Workspace.Prototypes`.
- **Coordination files.** Any new code under `src/client/` (needs Q-06 confirmed and the request step).
- **Requirements.** Initial effects: light attack trail, hit confirmation, block confirmation, dash trail,
  Fire casting, Water casting, Steam reaction, element selection feedback. For each: color palette (from
  [ART_DIRECTION.md](ART_DIRECTION.md)), lifetime, a visibility rule (it must never hide an opponent or
  the state of a fight), a performance budget (a particle or part count per effect and a limit for 8 to
  12 players), cleanup behavior (every effect destroys itself), and a **reduced-effect alternative** for
  players who want less motion. An effect never decides damage or any outcome.
- **Acceptance.** The spec is complete for the eight effects; each has a budget and a reduced variant.
- **Testing.** A human looks at the demo scene in Studio and reports readability. Measured performance
  numbers are recorded only from real measurement, with date and device.
- **Deliverables.** `docs/VFX_SPEC.md`, concept images, a pull request.
- **Branch.** `dev2/vfx-prototypes`.
- **Integration.** Stay in demo scenes until a presentation contract is implemented; then request the
  integration step.

## D2-05 Combat HUD

- **Objective.** A readable combat HUD that only displays state the server publishes.
- **Priority.** Medium (T1.8).
- **Dependencies.** For design: none. For wiring: the T1.1 attributes, which are on `main` (pull request #5)
  and passed Studio S7 (developer-reported 2026-12-19). Wiring also needs the Q-06 decision.
- **Allowed files.** A new `docs/HUD_SPEC.md`; a mock-up in your Studio place (`StarterGui` is
  Studio-owned); concept images under `art/concepts/`.
- **Coordination files.** Any new file under `src/client/` (proposed home `src/client/Hud/`; needs Q-06
  confirmed). The attribute names and presentation events (they are Developer 1's contract; ask for a change
  through [TEAM_WORKFLOW.md](TEAM_WORKFLOW.md)).
- **Requirements.** Components: health bar with current and maximum health, current element, ability slots
  with cooldown indicators, action feedback, a placeholder for a future ultimate indicator. Readable while
  moving and fighting, and **readable without color alone**. Layouts for desktop now and a note for mobile
  later. The HUD reads documented data and keeps no authoritative state of its own. No progression, shop,
  inventory or menu.
- **Acceptance.** The spec lists, for each component, the exact data source from
  [INTEGRATION_CONTRACTS.md](INTEGRATION_CONTRACTS.md) and marks every source implemented or proposed.
- **Testing.** A human checks the mock-up in Studio at a typical desktop size.
- **Deliverables.** `docs/HUD_SPEC.md`, the mock-up described by screenshots, a pull request.
- **Branch.** `dev2/combat-hud`.
- **Integration.** Do not invent data sources. For data you need that is not listed, write a change request.

## D2-06 Original animations

- **Objective.** A plan and pipeline for original R15 animations, ready for when combat timing exists.
- **Priority.** Low until combat timings are agreed.
- **Dependencies.** Combat timings (the light combo and dash values are provisional and live on unmerged
  branches; see [INTEGRATION_CONTRACTS.md](INTEGRATION_CONTRACTS.md)), a human to upload each animation.
- **Allowed files.** A new `docs/ANIMATION_SPEC.md`, `art/` for sources once agreed.
- **Coordination files.** `src/shared/Config/*` (animation IDs, by Developer 1 after a human uploaded).
- **Requirements.** R15 compatibility. Required animations: idle, movement, light attack stages, forward,
  backward, left and right dash, block, hit reactions, stun, elemental casting. Naming convention
  (for example `Elemental_<Action>_<Stage>`), export requirements, a timing metadata sheet per animation
  (startup, active, recovery in seconds, to match the server's timings), attack-stage identification,
  asset registration steps, and a Studio validation step. An automated Blender workflow only if your
  environment has Blender; do not assume it. **Authoritative damage never waits for an animation.**
- **Acceptance.** The spec covers every listed animation with a timing row; the registration steps match
  the asset process in the onboarding document.
- **Testing.** A human previews each animation on an R15 rig in Studio. None run yet.
- **Deliverables.** The spec and a pull request.
- **Branch.** `dev2/animation-pipeline`.
- **Integration.** Animation IDs enter Config only after a human uploaded and reported them.

## D2-07 Playtest preparation

- **Objective.** A repeatable multiplayer playtest, so findings are comparable between sessions.
- **Priority.** Medium. Needed for T1.10.
- **Dependencies.** None to write.
- **Allowed files.** A new `docs/PLAYTEST.md` and `docs/PLAYTEST_REPORT_TEMPLATE.md`.
- **Coordination files.** None.
- **Requirements.** Scenarios for: basic movement, light combos, dash interactions, blocking, death and
  respawn, Fire versus Water, Steam, network latency observations, spawn fairness, arena navigation, HUD
  readability, effect readability. Mark each scenario with the feature it needs, so no one tests something
  that does not exist yet. The report template separates **observed defects** (what happened, how to
  reproduce it, how often) from **subjective feedback** (what felt good or bad).
- **Acceptance.** Every scenario names its prerequisite feature; the template has both sections.
- **Testing.** `lune run check`, `lune run build`, CI.
- **Deliverables.** The two documents and a pull request.
- **Branch.** `dev2/playtest-preparation`.
- **Integration.** Developer 1 adds scenarios for new features as they are merged.
