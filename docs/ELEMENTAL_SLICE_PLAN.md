# Elemental slice plan: Fire, Water, Steam, presentation and arena

Status: **Proposed** (agent proposal for Developer 1, 2026-12-19). M1 to M7 were accepted by Developer 1 on 2026-12-19 as
**Provisional**; Developer 2 has not confirmed them (PR #19). W0 to W4 are on `main` (PRs #21 and #22), W5 (presentation interface, branch `go/elemental-presentation`) is written; all are checked by Lune and Codex and
the Studio harness groups `S12`, `S13` and `S14` are written but **no human has run them**. W6 onward is not started. Every ability number is Provisional (Developer 2's revision 2 on `dev2/steam-design`, commit `ea2f343`, and
`docs/T1_0_DECISION_SHEET.md` on PR #19 (not on this branch)) and lives in `Config`, so a number is one edit. The shapes and
the order of effects come from [ABILITY_ARCHITECTURE.md](ABILITY_ARCHITECTURE.md); this file adds the order of work, the
tests that make it safe, and the minimum decisions. It is the plan for Phase 1 criteria 6 to 9 and 11 to 13.

## 1. Working rules for the slice

1. Every rule lives in a pure module with Lune tests; the Studio harness (`selftest`) gets a group per package for the
   lifecycle (cast, death, respawn, leaving). A new manual script is written only for what neither can see (feel, what a
   second client sees).
2. One consolidated joint playtest per milestone, with a written script. No stand-alone manual check per package.
3. Server authoritative, one timer (`rearm`), no per-frame loops, no per-effect timers, cleanup owned by the fighter or the
   zone record (AGENTS.md). Unchanged.
4. Until the combat stack is merged, slice branches are cut from the head of `go/selftest` (PR #20) and stacked on each
   other with merge commits, never rebased. After the merge they are cut from `main`.
5. The contract PR (`ActionRequest`, `Input`, `Reactions`, `Abilities`) is the one both developers see before the
   server work builds on it.

## 2. Minimum decisions to begin (Developer 1 decides; Developer 2 confirms on PR #19)

Developer 1 can accept these as Provisional so work starts, the way DC-1 was handled; the sheet then closes when
Developer 2 confirms.

| # | Decision | Recommended | Needed for |
|---|---|---|---|
| M1 | What triggers Steam | status only: a Fire hit on a Soaked target or a Water hit on a Burning one; no ground patches (sheet row 2) | W2 |
| M2 | Who has which element in the slice | both abilities on every player, Fire on slot 1 and Water on slot 2, labelled a development harness, not the permanent rule (row 3; Developer 1 approved it in chat on 2026-12-19 as Provisional) | W1, W3 |
| M3 | The ability request | `slot` (1 or 2) plus the same unit-length `dx`, `dz` aim hint as `Dash`; keys One and Two (row 4); slot means the index into the player's own ability list (row 13) | W1 |
| M4 | Order of effects | the reaction is checked before the hit's status is applied (row 6) | W2 |
| M5 | The two abilities as data | Fire **Ember Burst** (12 damage, 6 Burning over 3 s, 40 studs at 80 studs/s, 6 s cooldown) and Water **Tidal Pulse** (10 damage, Soaked 4 s, 30 studs wide lane, 7 s cooldown), all Provisional | W1, W3 |
| M6 | Steam's effect (Q-01) | **Scald**: a 5 s cloud, 8 studs radius (16 across), 2 damage per 0.5 s, 20% slow (row 1). Needed before W4 only | W4 |
| M7 | Presentation in the slice | a minimal presentation (element badge, cooldown, hit callouts, placeholder VFX) belongs to the slice; original animations do not block it. The roadmap places animation and VFX in Phase 6, so this is a scope change that needs Developer 1's yes | W5 to W8 |

Adopt the revision 2 defaults unless someone objects (block still applies status, steam hurts its creator, the limits of
row 8, no knockback in the first build, 100 health and the 6, 6, 7, 10 combo as Temporary: rows 5, 7 to 11).
**Not needed to begin:** Q-02 (match structure), the real element selection of Q-03, knockback, ground patches, the
single-element mechanism (row 12, stays **unresolved**, Candidate B leads), any other element.

## 3. Work packages

| ID | Package | Branch | Owner | Depends on | Automated verification | Human-only |
|---|---|---|---|---|---|---|
| W0 | Publish only changed attributes and compute a cooldown's ready time once (COMBAT_AUDIT L1; [COMBAT_PUBLISH_PROPOSAL.md](COMBAT_PUBLISH_PROPOSAL.md)). Production change in `Server/Combat`, needed before any new attribute | `go/elemental-prep` | D1 | the stack | existing tests plus new ones for changed-only writes; the harness groups S7, S9 to S11 unchanged; Codex review | none |
| W1 | Contract: `ActionRequest.slot` and aim, `Config/Input` One and Two, `Config/Abilities` with `check`, the Steam fields of `Config/Reactions` | `go/elemental-contract` | D1 (D2 sees the PR) | M2, M3, M5 | `Net.spec` (malformed, extra keys, wrong action), `Abilities.spec` | none |
| W2 | Pure rules: `Status` (apply, refresh, expire, consume, next end), `SteamRules.admit` (dedupe, refresh, create, evict own oldest, global cap), the reaction-before-status function | `go/elemental-rules` | D1 | M1, M4 (parallel with W1) | `Status.spec`, `SteamRules.spec`, an ordering test; every number from `Config` | none |
| W3 | Server abilities: the `Ability` executor, Ember Burst (launch raycast clamps the distance, one scheduled hit check, no per-frame stepping), Tidal Pulse (one scheduled wave check), Burning on the shared timer, the existing damage, block and stun paths | `go/elemental-abilities` | D1 | W0, W1, W2 | a harness group `S12` (cast and cooldown, refusal while stunned or dead, cast then death, respawn and leaving, wall clamp, block, dash dodge by leaving the volume, status expiry and cleanup) | none |
| W4 | Steam zone runtime: zone records from `admit`, one tick for all zones, damage and slow, ownership, cleanup on leave and death | `go/elemental-steam` | D1 | W3, M6 | harness group `S13` (reaction both orders, lethal hit still makes Steam, caps, owner leaves, respawn clears) | none |
| W5 | Presentation interface: per-slot ready-at attributes, status until-times, one server-to-client events remote (`CombatHappened`: cast, launch, hit, reaction, cloud), added to the contract. No `CombatElement`: the slice has no element choice (Q-03), so it waits for the selection design | `go/elemental-presentation` | D1 | W3, M7 | `Net.spec`; the harness checks the attributes | none |
| W6 | HUD: element badge, ability cooldown, incoming hits, status icons, readable without colour, on top of `src/client/Hud/` | Developer 2's branch | D2 | PR #18 remediated and merged, #7 on `main`, W5 | Lune tests of the pure model | what it looks like |
| W7 | VFX: client-only, driven by the events remote, pooled, within [PERFORMANCE_RISKS.md](PERFORMANCE_RISKS.md), reduced motion respected | Developer 2's branch | D2 | W5, PR #14 spec | pure budget and pooling tests where the logic is pure | what it looks like, the frame cost |
| W8 | Animations: slots for cast, hit, block, dash and the combo; the client driver only after original animations exist | later | D2 and a human | uploaded assets | Lune tests of the pure driver | the assets and their IDs: **an ID enters `Config` only after a human uploaded the asset and reported it; the agent never invents one** |
| W9 | Arena integration: import `Confluence_Arena_v1.rbxm` (outside Git) into the dev place, spawns, kill plane, ability ranges against the 160 by 160 baseline | human steps ([TEAM_CREATE_PREPARATION.md](TEAM_CREATE_PREPARATION.md) section 7) | D2 and humans | arena evidence (developer-reported) | none automated | traversal, camera, multiplayer |
| W10 | Joint private playtest: one scripted session covering the consolidated checks of [PLAYTEST_AND_INTEGRATION.md](PLAYTEST_AND_INTEGRATION.md) section 1a, the abilities, Steam and the HUD | none | both | W3 to W9 | none | everything it judges |

Order: W0 and W1 first; W2 beside W1 (pure code needs only M1 and M4); W3 after both; W4 after W3; W5 beside W3 and W4.
W6, W7 and W9 run in parallel on Developer 2's side from W5. The merge of the combat stack is independent of all of this
and should come first so W3 onward are cut from `main`.

## 4. What the automated side covers and what it cannot

Covered in Lune: status timing (boundaries, refresh without stacking), the Steam admission order and caps, the
reaction-before-status order, the request validators, the ability data. Covered by the harness: lifecycle (cast then
death, respawn, leaving), cleanup of statuses, zones and pending effects, block and dash interaction, attribute
changes. **Not covered, human only:** projectile feel, cloud readability, slow feel, hit callouts, VFX and animation
quality, the arena. They are judged once, in W10, not per package.

## 5. Risks

- Dash planned 14, delivered about 12 (DC-1): ability ranges (40 and 30 studs) are calibrated to the 160 by 160 arena, not to the dash.
- The zero-movement observation is unexplained; a dash-dodge test in the harness can flake on it and must be reported, not rerun until it passes.
- H1 and M1 (client-owned geometry in hit and dash validation) are accepted for a private playtest only; ability hits resolved on the server by raycast do not remove them.
- An ability slows a character through a server property while the client simulates its own character: whether the slow replicates cleanly is a W4 question the harness cannot answer; W10 judges it.
- Adding attributes before W0 would republish every fighter on every change (L1).

## 6. Not done

No module, config, test or contract change exists for abilities. Nothing here was run in Studio. M1 to M7 are not decided.
