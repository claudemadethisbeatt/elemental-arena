# Return checklist: the shortest ordered path from here to the combat merge and the joint playtest

Status: **Recommended order, not a decision.** Updated 2026-12-19 after the dash investigation closed. Everything below
that needs Roblox Studio, a second player or a human choice is marked. Nothing here has been run in Studio by an
agent, and no result is recorded until a human reports it.

Studio scripts are not copied into this file, so there is one copy of each. Every step names the section of
[STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md) whose script is to be pasted exactly as it is there.

## Part 1. The dash investigation is closed

S10-8 Parts A to E are done and recorded (developer-reported, cross-read against Studio's log): see
[DASH_INVESTIGATION.md](DASH_INVESTIGATION.md), section 0. Nothing is left to run for it. The cause of the one earlier
zero-movement result stays undetermined and is watched in the joint playtest. The one open item is the calibration
decision (Part 3, number 1).

## Part 2. Final combat regression (the shortest defensible set, Recommended)

Run it on the head that is to be merged. If a production constant changes (dash option A or C), steps 2 and 3 run again
after the change; with DC-1 as proposed nothing in production changes.

| Step | What | Who and where | Time | Why it stays |
|---|---|---|---|---|
| 1 | `lune run check` and `lune run build`; CI `check` green on that exact commit | agent | 2 min | AGENTS.md; the last run was 217 tests at `694b53b` |
| 2 | One full `selftest` (STUDIO_TEST_PLAN, SA): Test > Clients and Servers, **3 Players**, `game.ServerStorage.CombatDebug:Invoke("selftest", "", { destructive = true, verbose = true })` | human, Studio | 10 min | covers the server-side checks of S7-1, S9, S10 and S11 in one run, so their manual scripts are not repeated. The last full run was before the fixes of `f40dd99` and later. Expect every check `ok`; S10-1 only after DC-1 is decided (10.0 failed the old window) |
| 3 | S10-5 real dash input (8 min) and S10-6 a dash in the air (3 min) | human, 1 player | 11 min | the harness cannot press keys: camera-relative direction, spam refusal, the stop before a wall, the air |
| 4 | S11-5 real block input against the scripted attacker | human, 2 client windows | 8 min | real input for block |
| 5 | S8-R1 to R5 (client input details) | human, 1 player | 10 min, or a waiver | reported done on 2026-12-19 without Output; re-run them or waive with a written reason |
| 6 | The two-player duel (PLAYTEST_AND_INTEGRATION, section 1), which is also the joint playtest | both developers | 30 min | T1.10; real latency and feel, which no script measures |

About 30 minutes of Studio checks plus the duel (40 if S8-R is re-run). Not repeated, with the reason: S9, S10-2 to
S10-4e and S11-1 to S11-4 manual scripts (step 2), the whole S10-8 series (closed). S10-1v still runs inside step 2, as a diagnostic, not a gate.

## Part 3. Decisions only a human can make

| # | Decision | Needed for | Material |
|---|---|---|---|
| 1 | Dash calibration: approve, change or reject the Proposed DC-1 (keep the mechanism and ownership, no constant change, S10-1 window 9 to 15) | merge authorization, Developer 2's PT-05a criterion | [DASH_INVESTIGATION.md](DASH_INVESTIGATION.md), section 0 |
| 2 | Merge authorization for the batch, naming #20 | merge | [MERGE_READINESS.md](MERGE_READINESS.md) |
| 3 | Waive or run S8-R1 to R5 | merge | step 5 above |
| 4 | Confirm or change the T1.0 rows | the elemental slice | [ABILITY_ARCHITECTURE.md](ABILITY_ARCHITECTURE.md), section 7 |
| 5 | Which items of [COMBAT_AUDIT.md](COMBAT_AUDIT.md) become tasks (M2, L1, L2 are cheap; H1 and M1 only matter for a public release) | before any public release | the same |

## Part 4. The ordered path to each goal

1. **Combat reliability verified.** Decision 1, then Part 2 steps 1 to 5. The goal is met when no manual check is open
   and every failed result has a known cause or an accepted explanation.
2. **Authorize the combat merge.** After 1 (or an explicit waiver for any item), a developer authorizes the batch (#7,
   #8, #9, #10, #11, #20, in that order). The mechanics are in MERGE_READINESS section 3.
3. **Joint playtest in Team Create.** After the merge (or on one branch both agree on): the preconditions and the
   session plan in [TEAM_CREATE_PREPARATION.md](TEAM_CREATE_PREPARATION.md), done by humans, never an agent. Part 2
   step 6 is its main exercise.
4. **Integrate Developer 2's work.** The HUD wiring line (one line, after #7 is in); PR #18 (findings reported fixed at `c6a8517`) re-reviewed; Developer 2's documents merged on their schedule.
5. **Start the Fire, Water and Steam slice.** After decisions 4 and 5 and the contract PR described in
   ABILITY_ARCHITECTURE section 5 (changed-only publishing first). Nothing elemental is built before then.

## Part 5. Manual follow-up for the audit (only if the developers choose)

M2 (a directly destroyed character leaves a stale combat entry) and L1 (every action republishes every fighter) need
a Studio check once fixed: a respawn loop with a count of `DashVelocity` and `DashAttachment` instances and of
`SetAttribute` writes. The profiling list is in COMBAT_AUDIT section 6. No agent made these changes.
