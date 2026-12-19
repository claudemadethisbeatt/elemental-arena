# Dash investigation (T1.11, S10 series)

Status: analysis written by the development agent (Claude Code) on 2026-12-19 for Developer 1. Nothing here is a
confirmed human decision. Every Studio number below was run by a human and read from Studio's own log; the agent
ran none of it. Where a statement is a model or a derivation, it says so.

Why this document exists: the S10 results so far were read as one question ("does the dash work?"). They are six
different questions with different evidence. Mixing them produced the "two dashes did not move" alarm and the
"distance is 11, not 14" alarm as if they were one defect. They are not, and the evidence for each is different.

Status vocabulary used for every hypothesis: **Supported** (evidence agrees and a rival is weakened),
**Contradicted** (evidence disagrees), **Untested** (no measurement bears on it), **Partly** (some evidence,
confounded or too small). One run is never called proof.

## 0. Closing summary (Parts A to E, 2026-12-19)

The exploratory physics investigation is **closed** on Developer 1's instruction of 2026-12-19. It reopens only if a
material gameplay defect reproduces. DC-1 below is decided (provisionally, by both developers); anything else marked Proposed is the agent's recommendation, not a decision.

**Confirmed** (observed repeatedly; client and server agree where both were recorded)
- An accepted dash moves the character: 15 of 15 real-key dashes (Part A 6, S10-8b 5, S10-8c 3, S10-8d 1), 10 of 10 through `CombatDebug` (E1 5, E2 5), and 12 of 12 in S10-1v.
- The delivered distance is below the nominal 14. The 22 client-owned dashes listed one by one (Part A, S10-8b, S10-8d, E1, E2): mean 11.6, range 10.0 to 12.6, three below 11 (10.0, 10.4, 10.9). The model's 12.3 at best fits the spawn-ground figure (12.1).
- The server sees client-owned movement late (0.03 to 0.93 s) and had seen 0 to 1.6 studs when the constraint ended; under server ownership (S10-8c) it saw movement within 0.05 s.
- The first real Q after a respawn works (S10-8d, one dash).
- S10-1 with its original window could not be a stable gate: its lower bound of 11 sat inside the spread. Each of its last three runs had a case under 11 (10.7, 10.4, 10.0). DC-1 changes the window, not the dash.

**Not established**
- The cause of the original zero movement (two of five dashes in one S10-1 run). 37 dashes since all moved (S10-1v 12, real Q 15, E1 and E2 10), so it is not a standing property of the current code, but the condition that produced it is unknown and nothing shows it is gone. Not fixed, not explained. What the client saw in those two dashes was never recorded.
- Part E gave no client-side data (no recorders): H1.2 and H1.6 are untested.
- The distance on the arena's real floor materials, under real latency, and how it feels: the joint playtest.
- Server ownership gives about 1.2 studs more and an immediate server view, but it adds an ownership lifecycle to every player's character and was measured in three dashes.

**DC-1: provisional calibration decision for the private playtest. Status: agreed by both developers and implemented (2026-12-19).** Developer 1 accepted it as provisional and told the agent to proceed once Developer 2 agreed; Developer 1 then reported in chat that Developer 2 explicitly approved it, including the S10-3 and S10-6 scope (no GitHub comment from Developer 2 existed at the time of writing). The points below are what was implemented. It is not a design decision about the dash's final distance, and the calibration is revisited after the joint arena playtest if the playtest says so.
1. Keep the mechanism and automatic network ownership. No evidence shows a defect in the implementation (option C), and S10-8c's gain does not reach 14.
2. Change no production dash constant. Two numbers stay in every document and neither replaces the other: the **configured, planned distance** is 14 studs (`Dash.distance`, used by the wall sweep and the plan speed); the **observed gameplay distance** is about 12 studs (mean 11.6, range 10.0 to 12.6, 22 client-owned dashes).
3. The Studio-only acceptance window for an unobstructed dash moves from 11 to 17 to 9 to 15 (12 plus or minus 3; the width stays 6, nothing is widened). This is a provisional design decision that records what the game does. It is **not** evidence that the original implementation met its 14-stud target: it did not (mean 11.6 is 83 percent of 14).
   - Passes the new window: the 25 listed dashes (22 client-owned, 3 server-owned), and the earlier S10-1 reruns' 12.3, 11.3, 11.4, 10.7, 12.2, 10.4 and 11.6.
   - Still fails it: zero movement (0.0 and 0.4 in the failed run), and an over-long dash such as the single unexplained 17.0 (S10-1 rerun, never repeated).
   - Where the 11 to 17 criterion lived, all changed together: `DashChecks.luau` (S10-1: `along > 11`, `along < 17`, the `TOO SHORT` and `TOO LONG` labels and the printed text; S10-3 `no_wall` and `wall_behind`: `least = 11`, `most = 17`; the S10-4d and S10-1v message texts), and in this repository's docs the S10-6 recorder script, S10-1, S10-3, S10-5 and S10-6 expected text, `OVERNIGHT_STUDIO_CHECKLIST.md` and PT-05a. The wall-shortened windows (5 to 9.5, 1.2 to 4.5) depend on the wall's distance, not on the planned distance, and do not change. DC-1 as first written named only S10-1; the extension to S10-3 and S10-6 was part of what Developer 2 agreed.
4. The original zero-movement result stays **unresolved and monitored**. The window does not hide it (0 is outside 9 to 15). The joint playtest watches for an accepted dash that does not move the character; the notes to take are in `TEAM_CREATE_PREPARATION.md`.
5. Calibration is revisited after the joint arena playtest if the playtest says so (arena floors, ramps, latency, feel). Option A (raise the plan speed toward 75.7 studs/s by the model in section 2.3) is the next step then; it changes production constants, so it needs S10-2 to S10-5, a new full harness run and a Codex review first.
6. Done 2026-12-19: the Studio-only change in `src/server/SelfTest/DashChecks.luau` (two constants, `UNOBSTRUCTED_LEAST` 9 and `UNOBSTRUCTED_MOST` 15, used by S10-1, the S10-3 `no_wall` and `wall_behind` cases and the S10-4d, S10-1 and S10-1v messages), the S10-6 recorder script and the expected text in `STUDIO_TEST_PLAN.md`, and `OVERNIGHT_STUDIO_CHECKLIST.md`. Nothing in `src/shared`, `Server/Movement`, `Server/Combat` or any config changed. The history in sections 1 to 5 keeps the old 11 to 17 wording because it describes what those runs were judged against. Remaining: a focused Codex review, `lune run check` and `lune run build`, CI on the exact final head, then the final regression in [PLAYTEST_AND_INTEGRATION.md](PLAYTEST_AND_INTEGRATION.md) section 1.

## 1. Evidence ledger (nothing removed, nothing reinterpreted)

| Run | Where | Trigger | Dashes | What was measured | Result |
|---|---|---|---|---|---|
| S10-1, first reruns | fixture floor after a long move | server `CombatDebug dash` | 5 | server view only | `-Z` 17.0, `(0.3, 0.4)` 12.3, small aim 11.3, no aim 11.4 passed; `+X` 10.7 failed the 11 minimum. The 17.0 was never explained and never repeated. |
| S10-1 at `f59cdb9` | fixture floor after a long move | server `CombatDebug dash` | 5 | server view only | `-Z` 0.0 studs (accepted, Dashing 0.16 s from the request, movement never seen by the server), `+X` 0.4 (accepted, 0.27 s, never seen), `(0.3, 0.4)` 12.2, small aim 10.4 (failed the 11 minimum), no aim 11.6. All starts grounded, still, Running. |
| S10-1v | fixture floor | server `CombatDebug dash` | 12 valid | server view, per-dash constraint life, target, onset, owner | along 10.5 to 11.8, mean 11.4, sd 0.3. Constraint life 0.250 to 0.267 s, target peak 67, owner client, server first saw movement 0.03 to 0.36 s after the request and had seen only 0.5 to 1.2 studs when the dash ended. |
| S10-8 part A | spawn ground | real Q key | 6 clean | client and server side by side | along 12.3, 11.9, 12.3, 12.2, 12.2, 11.7 (mean 12.1), client = server. The constraint reached the client 31 to 33 ms after the server made it; the client moved 1 ms later; the server first saw movement 0.414 to 0.932 s after the constraint was made. At the end of the constraint the server had seen 0 to 1.6 studs. |
| S10-8 part B, first attempt | fixture floor | real Q key | settled only | client and server | Valid for settled ground, inconclusive for the first dash after a teleport (the first dash came 19.3 s after the last teleport; the teleport script had run twice). |
| S10-8b | fixture floor, 0.58 to 20.6 s after a teleport | real Q key | 5 accepted | client and server, scheduled teleport | The character moved in all five. Server distances 11.3, 10.4, 11.1, 11.3, 10.9 (mean 11.0). Client movement began 1 to 2 ms after the constraint arrived; the server saw movement 133 to 399 ms after the constraint was made. Floor present on the client, Plastic, Running, unanchored every time; the server reported Player1 as owner every time. |
| S10-8c | fixture floor, server-owned (`SetNetworkOwner(nil)`, restored afterwards) | real Q key | 3 accepted (4 presses) | client and server | The character moved in all three. Server distances 12.9, 13.0, 12.6 (mean 12.83); the server saw movement 0.001 to 0.048 s after the constraint; the client saw it 0.32 to 0.38 s after arrival (ReceiveAge 0.11 to 0.14). Owner `server` at creation every time; ownership restored (`Player1`, automatic). The press at cue 1 found the client's CombatState `Attacking` (a re-focus click, inferred from window-activation times) and made no constraint; excluded. |
| S10-8d | spawn ground, first dash after a respawn | real Q key | 1 accepted | client and server, request log | Moved. Server distance 11.4; server saw movement 0.334 s after the constraint (0.5 studs when the constraint ended); client movement 0.002 s after arrival, ReceiveAge 0.00; request `Executed`, 0 further requests; owner `Player1`. |
| S10-8e E1 | fixture floor named `S10-8 floor`, 0.7 to 0.8 s after a `PivotTo` | `CombatDebug dash`, S10-1's five aims | 5 | server view only (no recorders, one window) | All returned true and moved: 11.4, 12.5, 12.4, 11.4, 11.4 (mean 11.8). |
| S10-8e E2 | harness floor, E1's floor still present | harness S10-1 (`only = { "S10-1" }`) | 5 | server view only | -Z 10.0 `TOO SHORT`; +X 11.1; non-unit 12.6; small aim 11.3; no aim 11.6; 6 of 7 checks, `SELFTEST FAIL: 9 passed, 1 failed`. S10-1v did not run (the filter does not select it). |

Four further Q presses in S10-8b made no constraint (0.951 s Recovering, 1.920 s and 2.052 s Dashing, 2.184 s
Recovering, as the client saw the state). The server's reason was not recorded.

Per-dash lines kept in the S10-1v log are only the first three (constraint life 0.250, 0.251, 0.267 s; along 11.2,
11.5, 11.6). Three points cannot support a correlation between constraint life and distance; the record does not
allow that analysis. A 0.017 s difference in life is worth about 1.1 studs at 66.7 studs/s, so it is not negligible
and is worth recording per dash next time.

## 2. The six dimensions

### 2.1 Actual movement reliability: does an accepted dash move the character?

| Hypothesis | Status | Evidence |
|---|---|---|
| H1.1 A dash started by a real Q press moves the character. | Supported for 15 of 15 | Part A 6/6, S10-8b 5/5 and S10-8d 1/1 (client-owned), S10-8c 3/3 (server-owned); client and server agree. Four runs, one machine, one player: not a proof. |
| H1.2 The two S10-1 zero-movement dashes did not move on the client either. | Untested | S10-1 had no client recorder. The server saw nothing within its 1.6 s window; that cannot tell "did not move" from "moved and was not seen". |
| H1.3 The server saw the movement too late for S10-1's 1.6 s window. | Weakened, not excluded | The server's observed delay was 0.41 to 0.93 s in part A (real Q, spawn ground) and 0.13 to 0.40 s in S10-8b (real Q 0.58 s after a server `PivotTo`); with the 0.25 s of dash both are inside 1.6 s. For a dash started by `CombatDebug`, as S10-1 does, S10-1v saw the movement 0.03 to 0.36 s after the request; the E1 and E2 figures were not recorded. |
| H1.4 A teleport shortly before the dash causes the zero movement (streaming pause). | Not reproduced | The first dash after a long move moved in S10-8b (real Q, 0.58 s after the `PivotTo`) and in E1 (`CombatDebug`, 0.82 s after it); E2's first case is the same sequence. Neither confirmed nor disproved. |
| H1.5 The server-invoked path (`CombatDebug`) behaves differently from a real Q press. | Not supported (10 dashes) | E1 5 of 5 and E2 5 of 5 moved through `CombatDebug`, as the server saw it. No client recorder ran, so the client's view of those dashes is unknown. |
| H1.6 S10-1's standing gate passed on server-side state that was stale after the server `PivotTo` of a client-owned character. | Untested | The gate reads the server's replicated view of the Humanoid, which the client owns. Part E ran without the client recorder; the gate passed 0.72 to 0.82 s after each `PivotTo` and every dash moved, which says nothing about whether the gate's state was stale. |
| H1.7 The first dash after a respawn differs from later ones. | Not supported (1 sample) | S10-8d: the first Q on a fresh character was accepted and moved 11.4 studs; client and server agree. One dash. |

Cause of the S10-1 zero-movement failure: **undetermined**. It is not reproduced by any run since: 37 dashes moved
(S10-1v 12, real Q 15, E1 and E2 10). That makes it condition-dependent, not a standing property of the code, but the
condition is unknown. Do not call it fixed.

### 2.2 Replication and observation delay

| Hypothesis | Status | Evidence |
|---|---|---|
| H2.1 The constraint reaches the owner within about 32 ms of its creation. | Supported for part A | 6 of 6 (31 to 33 ms, server creation to client arrival). Not recorded the same way for S10-8b. |
| H2.2 Client movement starts within about 2 ms of arrival. | Supported for part A | 6 of 6. |
| H2.3 The server sees client-owned movement late (0.03 to 0.93 s). | Supported | S10-1v 0.03 to 0.36 s, S10-8b 0.13 to 0.40 s, part A 0.41 to 0.93 s. The spread itself is unexplained. |
| H2.4 The lateness is a client-ownership effect and disappears under server-owned physics. | Supported (3 samples) | S10-8c: the server saw movement 0.001 to 0.048 s after the constraint under server ownership (0.13 to 0.93 s under client ownership); the delay moved to the client (0.32 to 0.38 s after arrival, ReceiveAge 0.11 to 0.14). It says nothing yet about the S10-1 zero movement. |
| H2.5 The server's end-of-dash check runs before the movement is visible to it. | Supported | S10-1v: 0.5 to 1.2 studs seen at the end; part A: 0 to 1.6 studs seen against 11.7 to 12.3 final. The documented shortcut "one check at the end, the owner may still be simulating" (ARCHITECTURE) is now measured: for client-owned characters in Studio the overshoot correction sees an early position. |

### 2.3 Distance calibration (nominal 14 studs)

Model (a derivation from the code, not a measurement): the plan holds `distance / (duration - exit/2)` =
14 / 0.21 = 66.7 studs/s for 0.17 s, then eases to zero over 0.08 s, which covers 11.33 + 2.67 = 14.0 studs if the
character is at full speed from the first instant. The force bound is `mass * 66.7 / forceRampSeconds` (0.05 s), so
from rest the character needs about 0.05 s to reach full speed even with nothing opposing the force, which loses
about 1/2 x 66.7 x 0.05 = 1.7 studs: **about 12.3 studs at best** for a dash along one axis (the force limit is set per axis, so a diagonal dash can accelerate faster and the figure is not a universal bound). Part A's 11.7 to 12.3 (mean 12.1) fits that model
almost exactly. Friction and the Humanoid's own braking push the real figure lower.

| Run | Floor | mean | range | Gap to the 12.3 model |
|---|---|---|---|---|
| Part A | spawn | 12.1 | 11.7 to 12.3 | 0.2 |
| S10-1v | fixture, Plastic | 11.4 | 10.5 to 11.8 | 0.9 |
| S10-8b | fixture, Plastic | 11.0 | 10.4 to 11.3 | 1.3 |
| S10-8c (server-owned) | fixture, Plastic | 12.8 | 12.6 to 13.0 | 0.5 above the model |
| S10-8e E1 (`CombatDebug`) | fixture, Plastic | 11.8 | 11.4 to 12.5 | 0.5 |
| S10-8e E2 (harness S10-1) | harness floor, Plastic | 11.3 | 10.0 to 12.6 | 1.0 |

| Hypothesis | Status | Notes |
|---|---|---|
| H3.1 The force ramp explains most of the shortfall on the spawn ground. | Supported (model fit) | 12.1 observed against 12.3 modelled. The ramp itself was not measured. |
| H3.2 The fixture floor loses a further 0.7 to 1.3 studs (friction, material, ground controller). | Partly | The fixture-floor runs (S10-8b, S10-1v, E1, E2) are lower than the spawn run on average, but they also differ in timing (and S10-1v in trigger: `CombatDebug`, not a real Q). Isolating it needs the same trigger and timing on both floors. S10-8c (server-owned, same fixture floor) gave 12.6 to 13.0, which weakens a floor-material explanation for the lower client-owned fixture figures; three samples. |
| H3.3 The Humanoid's ground controller brakes the character against the constraint. | Untested | Not measured. |
| H3.4 Server-owned physics changes the distance. | Partly (3 samples) | S10-8c: 12.6 to 13.0 (mean 12.83) on the fixture floor, against 10.0 to 12.6 client-owned on the same floor (S10-8b, S10-1v, S10-8d, E1, E2). Above the 12.3 model figure; the aim was not recorded. Three dashes in one session: a direction, not a measurement. |
| H3.5 The spread (10.4 to 12.3) follows the constraint's life (0.250 to 0.267 s). | Untested | Too few per-dash records; see section 1. |
| H3.6 The earlier 17.0 came from residual velocity or a character not yet settled. | Untested | One sample, never repeated in the more than 20 dashes recorded since. |

### 2.4 Input acceptance and rejection

| Hypothesis | Status | Evidence |
|---|---|---|
| H4.1 A press while Dashing or Recovering is refused by `Fighter.canStart`. | Supported by unit tests, consistent with S10-8b | The four extra presses were in those states as the client saw them. The server's counters (`Refused`) were not read in that run. |
| H4.2 A press 0.55 s after a teleport is accepted. | One observation | S10-8b. |
| H4.3 The first press after a respawn is accepted. | One observation | S10-8d: request `Executed`, CombatState `Dashing`, constraint made. |
| H4.4 A press while the fighter is Attacking makes no dash. | One observation, consistent | S10-8c cue 1: client CombatState `Attacking` at the press, no constraint. The server's decision was not recorded (the request log was not running). |

The request log (STUDIO_TEST_PLAN S10-8d step 3) is new evidence: it prints each `Executed`, `Refused`, `Stale`,
`Throttled`, `Invalid`, `Unhandled` and `NoExecutor` outcome with the combat state, so a press that reached the server
and made no dash can be placed at a pipeline stage. It cannot say why a `Refused` was refused (state, cooldown or no
room), and a client press with no line on the log never reached the server.

### 2.5 Fixture validity

Invalid or contaminated observations already found and handled (kept so they are not counted as results):
S10-1 inconclusive in all five cases on a 1 stud pad (ground spread 1.00); 0.53 s of Dashing from a server hitch
(frame-delta accumulation, replaced by event timing); a label mistake in the `(0.3, 0.4)` aim; two floors from a
teleport script that ran twice; a first dash 19.3 s after the last teleport; recorders that expired at 300 s and
overlapping recorder copies; dash 1's client window overlapping dash 2's constraint in S10-8b (a 3.2 stud difference
between the client's "1 s later" 14.5 and the server's 11.3 is consistent with about 3.3 studs of the next dash, which
the client window had already started to include).

Open fixture questions: the standing gate reads the server's view (H1.6); the client may not yet have the floor
streamed in when the server decides the character is standing (the v2 client recorder reports floor presence; the
server gate does not); the dash `Dashing` duration in S10-1 is measured from after the call returns, so it can read
short by the call's own time (inside the 0.15 to 0.4 window, not a false-failure source).

### 2.6 Subjective responsiveness

Derived, not measured. The dash is started only when the **server** makes the constraint, so the client character
moves one round trip after the key press (request to the server, constraint back) plus the 1 to 2 ms the client
needs to start. The only measured part is the constraint's trip from the server to the client, about 32 ms in
part A on one machine; the request's trip to the server was not measured. On a real connection with a 100 ms round trip it would be
about 100 ms of input delay on every dash. Nothing here measures how that feels, and no human has played it at a
realistic latency. This is a gameplay-feel question for a human playtest (docs/PLAYTEST_AND_INTEGRATION.md), and
the movement code is not the place to hide it.

## 3. What the remaining experiments can and cannot establish

| Experiment | Can establish | Cannot establish |
|---|---|---|
| S10-8c, server-owned physics (scripted; run 2026-12-19, section 1) | Whether the late server view and the distance depend on client ownership; whether the dash works at all with the server as owner. | The cause of the S10-1 zero movement; anything about client streaming; real latency. Server-owned physics changes who simulates, so a distance difference is information, not a recommendation. |
| S10-8d, first dash after a respawn (run 2026-12-19, section 1) | Whether the first Q on a fresh character is accepted, refused (and by which stage) or accepted without movement. | A statistical rate: it is one dash per run. |
| S10-8e, S10-1's sequence (run 2026-12-19 without the recorders, section 0 and STUDIO_TEST_PLAN) | Whether the server-invoked path reproduces the zero movement: it did not (10 of 10 moved, server view). | What the client saw; the real input path; the cause of the original failure. |

S10-8e did not reproduce the failure and ran without the client recorder, so it cannot say what the client saw. Two
replays in which every dash moved do not disprove the single earlier observation; the failure stays an unexplained observation to watch
for in the joint playtest.

## 4. Calibration options (not selected; the choice is the developers')

| | A. Keep 14, improve calibration | B. Choose a shorter intended distance | C. Revise the movement implementation |
|---|---|---|---|
| What changes | Raise the plan's target speed (or shorten the ramp) so the delivered distance is about 14. For example 14 / (0.25 - 0.04 - 0.025) = 75.7 studs/s compensates the ramp on ideal ground. | `distanceStuds` (and the S10-1 window) becomes what the movement reliably delivers, about 11 to 12. | A different mechanism: server-owned physics during the dash, a different constraint setup, or an impulse (the spec rules an impulse out). |
| Gameplay | The dash feels as designed (14). | Dash about 15 to 20 percent shorter than the design says. | Depends on the mechanism; server ownership changes how a dash looks to its own player (hitch on ownership flips). |
| Technical complexity | Low in code, high in evidence: one constant fits one floor. Observed means differ by floor (12.1 against 11.0). A constant tuned on one floor misses on another. | Lowest. Data and the Studio window only. | High. New lifecycle (ownership restore on every exit path), new tests. |
| Risks | The "blind constant tuning" the developers ruled out, unless done against a measured surface profile. Force bound grows with the speed, within `MAX_FORCE_PER_MASS`. | Changes the spacing assumptions of combat (dash against the light attack's reach) and Dev 2's arena sizing. | Network-ownership changes on a player's character are the most fragile area on Roblox; Codex H1 already marks it as a security boundary. |
| Multiplayer | Unchanged behaviour. | Unchanged. | Needs two-player verification and latency tests. |
| Walls and fighters | The wall sweep uses the planned distance, so a longer plan sweeps farther: re-verify S10-2 to S10-4. D-020 (fighters stop dashes by collision) unchanged. | Shorter sweep, same behaviour. | Re-verify everything. |
| Regression tests | `Dash.spec` for the plan and force; Studio S10-1, S10-1v on each floor. | `Dash.spec` for the new config; the S10-1 window. | New Studio checks and pure tests for the new lifecycle. |
| Human measurements needed | Yes: dash distances on every floor material used, with the real input path. | One run to confirm the new window. | Yes: all S10 checks. |

Nothing established so far shows a defect in the movement implementation (the model explains the spawn-ground
distance), so C has no evidence behind it. Between A and B the missing information is the measured surface profile
(H3.2 and H3.3) and the human's view on whether 14 or about 12 is the intended feel.

## 5. Test infrastructure audit (S10-1, S10-1v, S10-8)

What each test can tell apart. "Yes" means the output states it, "Server only" means from the server's view.

| Question | S10-1 (before) | S10-1 (now) | S10-1v | S10-8 and S10-8b | S10-8d, S10-8e |
|---|---|---|---|---|---|
| Rejected action | in the text (`started=false`), unlabelled | **labelled `REFUSED`** | counted apart from valid samples | client state only | **request log** (real input), debug return value (E) |
| Accepted, no constraint | no | the label `ACCEPTED, NO CONSTRAINT SEEN` can appear only if the server's watch missed a constraint that an accepted dash must have made, so it flags a fixture problem rather than a game outcome | no | client sees constraint arrival (absence is not proof) | yes |
| Constraint, no movement | not separable from late observation | Server only | Server only | **yes** (client side) | **yes** |
| Local movement, delayed server view | no (no client) | no | owner and onset delay only, no client side | **yes** | **yes** |
| Distance out of tolerance | yes | yes, **labelled short/long** | numbers only | numbers | numbers |
| Invalid or inconclusive fixture | yes (ground, still, ready) | yes | yes | recorder gates; manual | gate, early requests, replaced character, respawn bound |

Changes made, none of which moves a pass or a fail: S10-1 prints a class label and whether a dash constraint ever
appeared (`src/server/SelfTest/DashChecks.luau`); the pass condition `ok` and the inconclusive gating are unchanged.
History is kept: earlier S10-1 results stay as recorded above and are not re-read under the new labels.

Candidate improvements, not done (they change the fixture, not the production code):
- Ask the engine to stream the fixture floor to the player (`Player:RequestStreamAroundAsync`) before the server
  `PivotTo`, then wait until the client reports the floor present. Would remove "floor not yet streamed" as a cause
  and would say whether H1.4 and H1.6 matter. Untested; the method's behaviour with `PauseOutsideLoadedArea` has to be
  checked in Studio.
- Keep every per-dash line of S10-1v in the log: the harness records constraint life and distance for all twelve, but only the first three lines reach Studio's log today (a logging limit, not a recording gap).

## 6. Decisions a human has to make

1. Developer 2 agrees to, changes or rejects DC-1 (section 0); Developer 1 accepted it as provisional on 2026-12-19.
2. Whether the unexplained zero-movement observation is only watched in the joint playtest (recommended; nothing here
   reopens it).
3. Whether any combat merge waits for the zero-movement question. The evidence does not require it for a restricted
   internal playtest; the independent audit (docs/COMBAT_AUDIT.md) lists the security conditions for anything public.
