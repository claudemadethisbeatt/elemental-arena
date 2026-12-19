# Return checklist: the shortest ordered path from here to the combat merge and the elemental slice

Status: **Recommended order, not a decision.** Written at the end of the autonomous session of 2026-12-19. Everything
below that needs Roblox Studio, a second player or a human choice is marked. Nothing here has been run in Studio by an
agent, and no result is recorded until a human reports it.

Studio scripts are not copied into this file, so there is one copy of each. Every step names the section of
[STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md) whose script is to be pasted exactly as it is there.

## Part 1. Studio steps for the dash (one sitting, about 25 minutes, one player)

Session setup, once: Test > Clients and Servers: **1 Player**, Rojo connected on `go/selftest` (head `49e5e25` or
later: `git pull`, then `rojo serve`). Keep the Studio window and the client window in the foreground: Studio
slows an unfocused window and that delays what the server sees. Send the **Output of both windows** after each step,
or say "done" and the agent reads Studio's log.

| Step | What | Window and where the script is | Keys and timing | Expected Output | Pass, fail, inconclusive | Cleanup |
|---|---|---|---|---|---|---|
| 1 | S10-8b setup: floor and recorders (skip if S10-8b already ran this session and the recorders still print `running`) | Server window: S10-8b steps 1 and 3; Client window: step 2 | none until the countdown ends | `[S10-8 server] recorder v2 running for 900 s`, `[S10-8 client] recorder v2 running for 900 s`, `teleported ..., floors named S10-8 floor: 1` | A missing line is a setup problem: say which, do not continue | the S10-8b cleanup script in the Server window |
| 2 | **S10-8c**: temporary server-owned physics (question: does the dash distance, or the late server view, depend on the client owning the character) | Server window, S10-8c step 1; then Client window | click the 3D view once in the first 6 s, then hands off; **Q once** at each of four cues, 4 s apart, first cue 8 s after the owner switch; no W, A, S, D | server: `before: owner Player1, ownership automatic true`, `after SetNetworkOwner(nil): owner server, ownership automatic false`, four `cue n of 4` lines, `after SetNetworkOwnershipAuto: owner Player1, ownership automatic true`. Recorders show `owner server` at each constraint. | Nothing is judged for the dash. **Inconclusive** if the owner never showed `server` at creation or ownership is not back at the end. Ownership **not restored** is a fixture failure: run the stuck-ownership line in S10-8c. | none; stops itself. To stop early: `workspace:SetAttribute("S10_8cRun", nil)` |
| 3 | **S10-8d**: the first real Q after a respawn (question: accepted or refused, moved or not) | Server window: recorder v2, request log, then the Part D script (S10-8d steps 1, 2, 3, 4); Client window: client recorder v2 | click the 3D view **once** during the 8 s countdown, hands off; when the label says **PRESS Q ONCE NOW**, press **Q once**, nothing else; do not press again if nothing happens | `[S10-8d] ...`, `[S10-8 request] ... Executed` (or the stage that stopped it), `[S10-8 server] ...`, client Q line and constraint-arrival line | read with the table in S10-8d. `INCONCLUSIVE` lines (an early key or click, or a second press) mean run it again. Not a pass/fail for reliability. | none (no floor, no ownership change). To stop: guarded stop line in S10-8d |
| 4 | **S10-8e (optional)**: S10-1's own sequence replayed under the recorders (no key presses). Skip if step 3 already showed movement and you are short of time. | Server window: server recorder, then S10-8e; Client window: client recorder (the recorders are S10-8d steps 1 and 2, pasted fresh) | none, hands off | `[S10-8e]` lines for five aims, each with a `returned true/false` and the recorders' lines | `INCONCLUSIVE (fixture)` (a failed standing gate; it makes no dash and prints no `returned` line) says nothing about the dash. `returned true` with no client movement is the defect to chase. | S10-8b cleanup script in the Server window. Early stop: guarded line in S10-8e |

What these steps can and cannot show is in [DASH_INVESTIGATION.md](DASH_INVESTIGATION.md), section 3. The cause of the earlier zero-movement failure stays undetermined if all of them show movement.

## Part 2. The other manual combat checks (reported or waived with a reason)

| Check | Where | Time | Needs |
|---|---|---|---|
| S8-R1 to R5 (client-side input behaviour) | STUDIO_TEST_PLAN, S8-R | about 10 min | 1 player |
| S10-5 real dash input | STUDIO_TEST_PLAN, S10-5 | 8 min | 1 player |
| S10-6 a dash in the air | STUDIO_TEST_PLAN, S10-6 | 4 min | 1 player |
| S11-5 real block input against a scripted attacker | STUDIO_TEST_PLAN, S11-5 | 8 min | 2 players (two client windows) |
| Replication look, feel notes, the two-player session | [PLAYTEST_AND_INTEGRATION.md](PLAYTEST_AND_INTEGRATION.md), section 1 | about 30 min | 2 players |

## Part 3. Decisions only a human can make

| # | Decision | Needed for | Material |
|---|---|---|---|
| 1 | Dash distance: keep 14 and correct the shortfall (option A), shorten the intended distance (B), or change the movement implementation (C) | merge authorization, Developer 2's PT-05a criterion | [DASH_INVESTIGATION.md](DASH_INVESTIGATION.md), section 4 |
| 2 | Whether S10-1's window (11 to 17 studs) changes with decision 1 | harness acceptance | the same |
| 3 | Merge authorization for the batch, naming #20 | merge | [MERGE_READINESS.md](MERGE_READINESS.md) |
| 4 | Confirm or change the T1.0 rows | the elemental slice | [ABILITY_ARCHITECTURE.md](ABILITY_ARCHITECTURE.md), section 7 |
| 5 | Which items of [COMBAT_AUDIT.md](COMBAT_AUDIT.md) become tasks (M2, L1, L2 are cheap; H1 and M1 only matter for a public release) | before any public release | the same |

## Part 4. The ordered path to each goal

1. **Combat reliability verified.** Part 1 steps 1 to 3 (step 4 optional); read the result with the agent; decision 1;
   then S10-5, S10-6, S11-5 and S8-R1 to R5 in Part 2. The goal is met when the dash has a known cause or an accepted
   explanation for every failed result and no manual check is open.
2. **Human multiplayer playtest.** The two-player session of PLAYTEST_AND_INTEGRATION section 1, in one sitting; a
   real duel needs two machines. Findings are recorded as T1.10 notes, not decided here.
3. **Authorize the combat merge.** After 1 and 2 (or an explicit waiver for any item), a developer authorizes the batch
   (#7, #8, #9, #10, #11, #20, in that order). The mechanics and the unverified points are in MERGE_READINESS section 3.
4. **Integrate Developer 2's work.** After the combat merge: the HUD wiring line (one line, after #7 is in); PR #18's
   findings fixed by its owner; Developer 2's documents merged on their schedule; then the Team Create procedure
   ([TEAM_CREATE_PREPARATION.md](TEAM_CREATE_PREPARATION.md)), done by humans, never an agent.
5. **Start the Fire, Water and Steam slice.** After decisions 4 and 5 and the contract PR described in
   ABILITY_ARCHITECTURE section 5 (changed-only publishing first). Nothing elemental is built before then.

## Part 5. Manual follow-up for the audit (only if the developers choose)

M2 (a directly destroyed character leaves a stale combat entry) and L1 (every action republishes every fighter) need
a Studio check once fixed: a respawn loop with a count of `DashVelocity` and `DashAttachment` instances and of
`SetAttribute` writes. The profiling list is in COMBAT_AUDIT section 6. No agent made these changes.
