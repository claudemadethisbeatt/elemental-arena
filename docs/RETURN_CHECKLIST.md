# Return checklist: the shortest ordered path from here to the combat merge and the joint playtest

Status: **Recommended order, not a decision.** Updated 2026-12-19 after the dash investigation closed. Everything below
that needs Roblox Studio, a second player or a human choice is marked. Nothing here has been run in Studio by an
agent, and no result is recorded until a human reports it.

Studio scripts are not copied into this file, so there is one copy of each. Every step names the section of
[STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md) whose script is to be pasted exactly as it is there.

## Part 1. The dash investigation is closed

S10-8 Parts A to E are done and recorded (developer-reported, cross-read against Studio's log): see
[DASH_INVESTIGATION.md](DASH_INVESTIGATION.md), section 0. Nothing is left to run for it. The cause of the one earlier
zero-movement result stays undetermined and is watched in the joint playtest. The calibration decision DC-1 is agreed
by both developers (provisional) and implemented as a Studio-only change; the regression of Part 2 is next.

## Part 2. Final combat regression (the shortest defensible set, Recommended)

The procedure is [PLAYTEST_AND_INTEGRATION.md](PLAYTEST_AND_INTEGRATION.md), section 1: about 50 minutes, run once on the
exact head to be merged (check, build and CI on that SHA first; then the full 3-player `selftest`, S10-5, S10-6, S11-5,
the replication look, S8-R1 to R5 and the feel notes). It also states which S8 evidence is reused and
why, and what is not repeated. If a production constant changes (dash option A or C), steps 1 to 3 run again; with DC-1
nothing in production changes. The two-player duel is the joint playtest, not part of this regression
([TEAM_CREATE_PREPARATION.md](TEAM_CREATE_PREPARATION.md), section 6).

## Part 3. Decisions only a human can make

| # | Decision | Needed for | Material |
|---|---|---|---|
| 1 | **Done 2026-12-19:** DC-1, agreed by both developers as provisional (keep the mechanism and automatic ownership, no constant change, the unobstructed-dash window 9 to 15 in S10-1, S10-3 and the S10-6 script), implemented in `DashChecks.luau`; revisit after the joint arena playtest | merge authorization, Developer 2's PT-05a criterion | [DASH_INVESTIGATION.md](DASH_INVESTIGATION.md), section 0 |
| 2 | Merge authorization for the batch, naming #20 | merge | [MERGE_READINESS.md](MERGE_READINESS.md) |
| 3 | Run S8-R1 to R5 (they stay in the regression, with the R1 and R2 adaptations and reasons in PLAYTEST_AND_INTEGRATION section 1, step 6) | merge | PLAYTEST_AND_INTEGRATION section 1 |
| 4 | Confirm or change the T1.0 rows | the elemental slice | [ABILITY_ARCHITECTURE.md](ABILITY_ARCHITECTURE.md), section 7 |
| 5 | Which items of [COMBAT_AUDIT.md](COMBAT_AUDIT.md) become tasks (M2, L1, L2 are cheap; H1 and M1 only matter for a public release) | before any public release | the same |

## Part 4. The ordered path to each goal

1. **Combat reliability verified.** Decision 1, the threshold change with its focused Codex review and CI on the final head, then the regression of Part 2. The goal is met when no manual check is open
   and every failed result has a known cause or an accepted explanation.
2. **Authorize the combat merge.** After 1, a developer authorizes the batch (#7,
   #8, #9, #10, #11, #20, in that order). The mechanics are in MERGE_READINESS section 3.
3. **Joint playtest in Team Create.** After the merge (or on one branch both agree on): the preconditions and the
   session plan in [TEAM_CREATE_PREPARATION.md](TEAM_CREATE_PREPARATION.md), done by humans, never an agent. The
   two-player part of that plan is its main exercise.
4. **Integrate Developer 2's work.** The HUD wiring line (one line, after #7 is in); PR #18's re-review findings (changes requested at `c6a8517`) answered by its owner; Developer 2's documents merged on their schedule.
5. **Start the Fire, Water and Steam slice.** After decisions 4 and 5 and the contract PR described in
   ABILITY_ARCHITECTURE section 5 (changed-only publishing first). Nothing elemental is built before then.

## Part 5. Manual follow-up for the audit (only if the developers choose)

M2 (a directly destroyed character leaves a stale combat entry) and L1 (every action republishes every fighter) need
a Studio check once fixed: a respawn loop with a count of `DashVelocity` and `DashAttachment` instances and of
`SetAttribute` writes. The profiling list is in COMBAT_AUDIT section 6. No agent made these changes.
