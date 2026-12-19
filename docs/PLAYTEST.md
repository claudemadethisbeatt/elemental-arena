# Multiplayer Playtest Protocol (`D2-07` / `WP-D` / `T1.10`)

> **Status:** **Provisional** playtest script awaiting review by both human developers (`docs/DECISIONS.md`).
> **Purpose:** Provide a repeatable 2-player (and 4–12 player scaling) playtest procedure so findings are directly comparable across builds and directly answer the Phase 1 exit question (`docs/GAME_DESIGN.md`): *"Is the core combat enjoyable enough to justify expansion?"*
> **Honesty rule (`AGENTS.md`):** Agents never execute Roblox Studio playtests. Every scenario below must be run by human testers, recorded using [`PLAYTEST_REPORT_TEMPLATE.md`](PLAYTEST_REPORT_TEMPLATE.md), and skipped explicitly whenever its prerequisite feature is not yet merged or loaded on the active test branch.

---

## 1. Pre-Session Checklist (5 Minutes)

1. **Record the exact build:** Note the Git branch name and commit SHA (`git rev-parse --short HEAD`), date, player count (`2` minimum; `4–12` when available), and test environment (`Studio Local Server` vs `Private Dev Cloud Server`).
2. **Verify Rojo sync safety (`STUDIO_TEST_PLAN.md` `S1`, `S5`):**
   - Start `rojo serve --port 34880` from this repository.
   - Confirm the Rojo Studio plugin displays project name `elemental-arena` and touches **only** `ReplicatedStorage.Shared`, `ServerScriptService.Server`, and `StarterPlayer.StarterPlayerScripts.Client` (never `Workspace`).
3. **Check prerequisite matrix before starting:** Review the **Prerequisite Feature** column in Section 2. Mark any scenario whose prerequisite is not present on the tested branch as **`SKIPPED (Prerequisite Missing)`** in the report — never improvise or score missing systems.
4. **Never publish or expose the experience:** Keep `Elemental Arena (Dev)` strictly **private** (`AGENTS.md`).

---

## 2. Repeatable Playtest Scenarios (`PT-01` to `PT-12`)

Run scenarios `PT-01` through `PT-10` as structured 2-minute drills first, then run a **5-minute unrestricted free duel** while observing `PT-10`, `PT-11`, and `PT-12`.

| ID | Scenario Area | Prerequisite Feature (Must Exist on Tested Branch / Place) | Drill Procedure | Objective Pass / Defect Check |
|---|---|---|---|---|
| **PT-01** | **Basic Movement** | **Phase 0 Foundation (`main`, Studio `S4`)** — R15 rig + default character replication | Two players walk, jump, strafe, and circle each other at close (`6` st) and mid (`40` st) range; one player disconnects and rejoins (or stops client in Studio). | Both rigs spawn as `R15` (`Humanoid.RigType == R15`), movement replicates smoothly with zero red server/client Output errors on join or leave. |
| **PT-02** | **Arena Navigation** | **`D2-02` / `T1.9` (`Workspace.Arena` blockout in Studio place)** | Both players traverse the `120×120` central floor, walk and jump up all `4` platform ramps (`26.6°`), hop the `2` rear `+4`-stud steps, cross both shallow water channels, circle all `3` `ReactiveProp` pillars, and push into all `4` invisible boundary walls (`±80` st). | Zero snagging lips, zero stuck corners, zero swimming state on shallow water channels, and boundary walls contain all jumps cleanly. |
| **PT-03** | **Spawn Fairness** | **`D2-02` / `T1.9` (`Workspace.Arena.Spawns` in Studio place)** | Trigger `6–8` respawns across `2+` players; measure sightlines on spawn, distance to opponent, and time to reach the nearest `+8`-stud platform deck. | Every spawn sits `≥ 60` studs apart (`110` st edge / `155.6` st diagonal in spec), faces inward with clear sightlines, has no `ForceField` stall unless designed, and gives equal (~`1 s`) access to high ground. |
| **PT-04** | **Light Combos** | **`T1.3` Light-Attack Combo (`PR #8` `go/light-combo` or merged `main`)** | Player A performs full 4-stage light combo on stationary Player B, then at maximum melee edge, while airborne, and while both players trade swings simultaneously. | Server validates range/angle accurately; combo advances through stages `1 → 4`, applies configured stun/recovery, and rejects out-of-range swings without ghost hits. |
| **PT-05** | **Dash Interactions** | **`T1.4` Directional Dash (`PR #9` `go/directional-dash` or merged `main`)** | Dash forward, backward, left, and right on flat ground, up/off `+8`-stud platform ramps, head-on into boundary walls/pillars, and directly into another player's rig. | Bounded dash covers consistent distance, stops cleanly short of walls (`Blockcast` sweep) without flinging or clipping, never launches off player rigs, and exits smoothly to walk speed (`ARCHITECTURE.md` §9). |
| **PT-06** | **Blocking** | **`T1.5` Directional Block (`PR #10` `go/blocking` or merged `main`)** | Defender holds Block (`F`) against frontal light combo (`≤ ~80°`), against flank/back attacks (`≥ 90°`), across combo finisher / guard break, and past the `5 s` maximum hold cap. | Frontal hits deal reduced chip damage without stun; rear/flank attacks bypass block for full damage + stun; block drops cleanly on key release, focus loss, max-hold timeout, or guard break. |
| **PT-07** | **Death and Respawn** | **`T1.1` Combat Core (`PR #5` `go/combat-core` or merged `main`)** + `KillPlane` (`D2-02`) | Defeat Player B via combat damage (`CombatHealth -> 0`), test falling onto `KillPlane` (`Y = -40`), and test dying mid-dash, mid-block, or mid-cast. | Character transitions cleanly to `Dead`, cancels active actions/constraints/cooldowns, and respawns in `Idle` at full `CombatMaxHealth` with zero leftover forces or leaked connections. |
| **PT-08** | **Fire versus Water** | **`T1.0` Confirmed + `T1.6` Elemental Abilities Implemented** (`Ember Burst` vs `Tidal Pulse`) | Player A (Fire) and Player B (Water) duel at `20–45` studs using Slot 1 abilities combined with dash dodges, platform elevation changes, and `ReactiveProp` cover. | Cast startup (`0.25 s` vs `0.35 s`), cooldowns, projectile/wave hitboxes, and statuses (`Burning` / `Soaked` if confirmed) enforce server-side without client desync or uncounterable spam. |
| **PT-09** | **Steam Reaction** | **`T1.0` Confirmed + `T1.7` Steam Reaction Runtime Implemented** | Trigger `Fire + Water` reactions repeatedly in one spot (testing `1 s` dedupe & `6`-stud refresh), across the arena up to the per-player and global `maxActive = 8` (`D-009`) limits, and have the reaction owner die or leave mid-Steam. | Steam triggers reliably, refreshes rather than stacking damage, enforces `maxActive = 8` without server errors, cannot chain-trigger another reaction, and cleans up immediately when its owner leaves. |
| **PT-10** | **Network Latency & Rate Limits** | **`T1.2` Input & Sequence Gate (`PR #7` `go/input-system` or merged `main`)** (best on Private Dev Cloud Server or Studio incoming replication lag `0.08–0.12 s`) | Duel for `3` minutes under real internet ping (or Studio Network Simulator), including rapid button mashing (`> 20` inputs/s burst) during stun and recovery buffers. | Sequence gate and `RateLimiter` drop excess/stale requests silently without script errors, rubber-banding snaps stay rare/minimal, and buffered recovery inputs feel responsive. |
| **PT-11** | **HUD Readability** | **`T1.8` / `D2-05` Combat HUD Wired (`src/client/Hud/`)** | Fight a fast 2-minute match at `1920×1080` (and `1366×768` laptop viewport); take one screenshot and view it in **grayscale** (0% saturation). | Testers can read exact HP (`CombatHealth / CombatMaxHealth`), low-HP warning (`≤ 25%`), element identity (`FIRE` vs `WATER`), ability cooldown timer, and `BLOCKING`/`STUNNED` status at a glance without color. |
| **PT-12** | **Effect Readability** | **`D2-04` Combat & Elemental VFX Wired (`src/client/`)** | Trigger overlapping melee slashes, blocks, Fire casts, Water casts, and multiple Steam zones around characters; repeat with `ReducedMotion` enabled once implemented. | Fighter R15 silhouettes and animations remain clearly visible inside/behind Steam and block wards; Fire (jagged) vs Water (curved) telegraphs are unmistakable; Explorer instance counts return to baseline after `2` minutes (`STUDIO_TEST_PLAN.md` `P3`). |

---

## 3. Optional 8–12 Player Stress Addendum (When Group Testers Are Available)

Once 2-player Phase 1 scenarios pass, run one 10-minute session with **6–12 players** in `Elemental Arena (Dev)` and capture real measurements (`STUDIO_TEST_PLAN.md` `P1–P3`):

1. **P1 Frame Time:** Press `Ctrl+F6` (MicroProfiler) during peak multi-player combat with up to `8` active Steam zones; record average frame time (ms) and any spike > `16.6 ms`.
2. **P2 Network Bandwidth:** Press `F9` (Developer Console > Network) and record incoming/outgoing KB/s and remote events/s.
3. **P3 Instance Cleanup:** Compare client VFX / server reaction part counts before combat and `10` seconds after everyone stops attacking — counts must return completely to baseline.
