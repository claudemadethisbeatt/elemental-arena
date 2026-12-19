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

## 1. Evidence ledger (nothing removed, nothing reinterpreted)

| Run | Where | Trigger | Dashes | What was measured | Result |
|---|---|---|---|---|---|
| S10-1, first reruns | fixture floor after a long move | server `CombatDebug dash` | 5 | server view only | `-Z` 17.0, `(0.3, 0.4)` 12.3, small aim 11.3, no aim 11.4 passed; `+X` 10.7 failed the 11 minimum. The 17.0 was never explained and never repeated. |
| S10-1 at `f59cdb9` | fixture floor after a long move | server `CombatDebug dash` | 5 | server view only | `-Z` 0.0 studs (accepted, Dashing 0.16 s from the request, movement never seen by the server), `+X` 0.4 (accepted, 0.27 s, never seen), `(0.3, 0.4)` 12.2, small aim 10.4 (failed the 11 minimum), no aim 11.6. All starts grounded, still, Running. |
| S10-1v | fixture floor | server `CombatDebug dash` | 12 valid | server view, per-dash constraint life, target, onset, owner | along 10.5 to 11.8, mean 11.4, sd 0.3. Constraint life 0.250 to 0.267 s, target peak 67, owner client, server first saw movement 0.03 to 0.36 s after the request and had seen only 0.5 to 1.2 studs when the dash ended. |
| S10-8 part A | spawn ground | real Q key | 6 clean | client and server side by side | along 12.3, 11.9, 12.3, 12.2, 12.2, 11.7 (mean 12.1), client = server. The constraint reached the client 31 to 33 ms after the server made it; the client moved 1 ms later; the server first saw movement 0.414 to 0.932 s after the constraint was made. At the end of the constraint the server had seen 0 to 1.6 studs. |
| S10-8 part B, first attempt | fixture floor | real Q key | settled only | client and server | Valid for settled ground, inconclusive for the first dash after a teleport (the first dash came 19.3 s after the last teleport; the teleport script had run twice). |
| S10-8b | fixture floor, 0.58 to 20.6 s after a teleport | real Q key | 5 accepted | client and server, scheduled teleport | The character moved in all five. Server distances 11.3, 10.4, 11.1, 11.3, 10.9 (mean 11.0). Client movement began 1 to 2 ms after the constraint arrived; the server saw movement 133 to 399 ms after the constraint was made. Floor present on the client, Plastic, Running, unanchored every time; the server reported Player1 as owner every time. |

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
| H1.1 A dash started by a real Q press moves the character. | Supported for 11 of 11 | Part A 6/6, S10-8b 5/5, client and server agree. Two runs, one machine, one player: not a proof. |
| H1.2 The two S10-1 zero-movement dashes did not move on the client either. | Untested | S10-1 had no client recorder. The server saw nothing within its 1.6 s window; that cannot tell "did not move" from "moved and was not seen". |
| H1.3 The server saw the movement too late for S10-1's 1.6 s window. | Weakened, not excluded | The server's observed delay was 0.41 to 0.93 s in part A (real Q, spawn ground) and 0.13 to 0.40 s in S10-8b (real Q 0.58 s after a server `PivotTo`); with the 0.25 s of dash both are inside 1.6 s. What was not measured is the delay for a dash started by `CombatDebug`, as S10-1 does. |
| H1.4 A teleport shortly before the dash causes the zero movement (streaming pause). | Not reproduced | S10-8b: first dash 0.58 s after a long move moved. One run, other trigger path. Neither confirmed nor disproved. |
| H1.5 The server-invoked path (`CombatDebug`) behaves differently from a real Q press. | Untested | S10-8e replays exactly that path under the client recorder. |
| H1.6 S10-1's standing gate passed on server-side state that was stale after the server `PivotTo` of a client-owned character. | Untested | The gate reads the server's replicated view of the Humanoid, which the client owns. S10-8e's client recorder reports the client's humanoid state and floor at the moment the constraint arrives. |
| H1.7 The first dash after a respawn differs from later ones. | Untested | S10-8d. |

Cause of the S10-1 zero-movement failure: **undetermined**. It is not reproduced by any run since. Do not call it
fixed.

### 2.2 Replication and observation delay

| Hypothesis | Status | Evidence |
|---|---|---|
| H2.1 The constraint reaches the owner within about 32 ms of its creation. | Supported for part A | 6 of 6 (31 to 33 ms, server creation to client arrival). Not recorded the same way for S10-8b. |
| H2.2 Client movement starts within about 2 ms of arrival. | Supported for part A | 6 of 6. |
| H2.3 The server sees client-owned movement late (0.03 to 0.93 s). | Supported | S10-1v 0.03 to 0.36 s, S10-8b 0.13 to 0.40 s, part A 0.41 to 0.93 s. The spread itself is unexplained. |
| H2.4 The lateness is a client-ownership effect and disappears under server-owned physics. | Untested | S10-8c. |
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

| Hypothesis | Status | Notes |
|---|---|---|
| H3.1 The force ramp explains most of the shortfall on the spawn ground. | Supported (model fit) | 12.1 observed against 12.3 modelled. The ramp itself was not measured. |
| H3.2 The fixture floor loses a further 0.7 to 1.3 studs (friction, material, ground controller). | Partly | Both fixture-floor runs are lower than the spawn run, but they also differ in timing (and S10-1v in trigger: `CombatDebug`, not a real Q). Isolating it needs the same trigger and timing on both floors. |
| H3.3 The Humanoid's ground controller brakes the character against the constraint. | Untested | Not measured. |
| H3.4 Server-owned physics changes the distance. | Untested | S10-8c measures it on four dashes. |
| H3.5 The spread (10.4 to 12.3) follows the constraint's life (0.250 to 0.267 s). | Untested | Too few per-dash records; see section 1. |
| H3.6 The earlier 17.0 came from residual velocity or a character not yet settled. | Untested | One sample, never repeated in the more than 20 dashes recorded since. |

### 2.4 Input acceptance and rejection

| Hypothesis | Status | Evidence |
|---|---|---|
| H4.1 A press while Dashing or Recovering is refused by `Fighter.canStart`. | Supported by unit tests, consistent with S10-8b | The four extra presses were in those states as the client saw them. The server's counters (`Refused`) were not read in that run. |
| H4.2 A press 0.55 s after a teleport is accepted. | One observation | S10-8b. |
| H4.3 The first press after a respawn is accepted. | Untested | S10-8d, with the request log naming the server's decision. |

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
| S10-8c, server-owned physics (scripted) | Whether the late server view and the distance depend on client ownership; whether the dash works at all with the server as owner. | The cause of the S10-1 zero movement; anything about client streaming; real latency. Server-owned physics changes who simulates, so a distance difference is information, not a recommendation. |
| S10-8d, first dash after a respawn | Whether the first Q on a fresh character is accepted, refused (and by which stage) or accepted without movement. | A statistical rate: it is one dash per run. |
| S10-8e, S10-1's sequence under the client recorder | Whether the server-invoked path reproduces the zero movement, and if it does, what the client saw (constraint arrival, humanoid state, floor presence, anchored). | Anything about the real input path (that is S10-8b and S10-8d). |

If S10-8e reproduces the failure, the client recorder says which of "no constraint-arrival line (absence is not proof
that it never arrived)", "arrived on a character in a non-ground state", "arrived while the floor was not yet present", or "moved on the client and was not
seen by the server" it is. If it does not, the failure stays an unexplained single observation; two clean replays
should not be read as disproving it.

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

1. Dash distance: keep 14 and calibrate (A) or accept about 12 (B)? Needs the surface profile of the floors the arena
   will use.
2. Whether S10-8e is worth running, or whether the zero-movement observation should stay open and be watched in the
   joint playtest.
3. Whether any combat merge waits for the zero-movement question. The evidence so far does not require it for a
   restricted internal playtest; the independent audit (docs/COMBAT_AUDIT.md) lists the security conditions for
   anything public.
