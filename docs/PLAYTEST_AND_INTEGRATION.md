# Playtest session, merge readiness and shared-environment integration

Status: **Recommended** (agent proposal, 2026-12-19). Nothing here is a human decision until a developer
says so. Nothing in this document has been merged, published or done in Roblox.

Contents: 1. The final combat regression and two-player session. 2. Combat stack merge readiness. 3. Shared development
environment (Team Create). 4. HUD and hit feedback coordination with Developer 2.

---

## 1. Final combat regression and two-player session (about 50 minutes)

Status: **Recommended** consolidated procedure (2026-12-19). It replaces the earlier session list and is the only
Studio regression to run before a merge authorization. Run it **once, on the exact head to be merged**; if any
production constant changes afterwards, steps 1 to 3 run again.

Goal: the checks only a human can do (real input, how it feels, what a second client sees), after the automated
harness. The harness result goes in `docs/TASKS.md` T1.11. The S10-8 dash investigation is closed and is not part of
this session.

**One keyboard, two windows.** Switching windows takes focus away from one client, which then releases
everything it holds (including a block). So at any moment one human drives one client; the other client
is either a script (as in S11-5) or an observer. Do not plan a simultaneous duel between two humans on one
machine; a real duel needs two machines (section 3).

**Preconditions (agent, before the human starts).** The head's SHA is named; `lune run check` and `lune run build`
pass on it and CI `check` is green on that same SHA (read, not assumed); the Studio place was saved as a copy first
([TEAM_CREATE_PREPARATION.md](TEAM_CREATE_PREPARATION.md)); the checkout is on that head with one Rojo server; the DC-1
threshold change is in the head if Developer 2 agreed (otherwise S10-1 may fail the old 11 to 17 window; see
[DASH_INVESTIGATION.md](DASH_INVESTIGATION.md) section 0). A flat place with 20 studs free around the spawn; keep the
Studio window and the client windows in the foreground (Studio throttles an unfocused window).

| Order | What | Where | Time | Pass criterion |
|---|---|---|---|---|
| 1 | Full harness: `game.ServerStorage.CombatDebug:Invoke("selftest", "", { destructive = true, verbose = true })` (SA; S10-1v runs inside it as numbers only) | Test > Clients and Servers, **3 Players**, Server context | 10 min | verdict `PASS`, or every non-`ok` line explained (`.log_other` lines need a human classification). Covers the server side of S7-1, S9, S10, S11 |
| 2 | S10-5 real dash input, steps 1 to 8 | Play, one client window | 8 min | none of the failure conditions of S10-5; with DC-1 the expected distance is "about 12 (planned 14)" |
| 3 | S10-6 a dash in the air (recorder, then keys) | Play, one client window | 3 min | every dash line `ok` |
| 4 | S11-5 real block input against a scripted attacker | Test > Clients and Servers: 2 Players | 8 min | the lines S11-5 states |
| 5 | Replication look: what the second client sees | 2 Players, both windows visible | 5 min | the questions below |
| 6 | S8-R1 to R5, retained with the adaptations below | Play, one client window (R5 in a fresh Play) | 12 min | the "Expected" lines of S8-R, as adapted |
| 7 | Feel notes | any | 3 min | none (findings, T1.10) |

**Exact commands.** Agent side, in the repository root on the head to be merged (the head's SHA is named in the report):

```powershell
git fetch origin; git rev-parse HEAD origin/go/selftest
lune run check
lune run build
gh run list --branch go/selftest --limit 1 --json headSha,status,conclusion
```

The last line must show the same `headSha` as the first and `"conclusion":"success"`. Human side, in Studio with Rojo
connected: the harness line of step 1 (Server context, 3 Players, `destructive = true`), then the scripts named in
steps 2 to 4 and 6. The unobstructed-dash window in steps 1 to 3 is 9 to 15 (DC-1, agreed). A dash outside it, or one that does not move
at all, is reported exactly and not rerun until it passes.

Steps 2 to 4 are the scripts of `docs/STUDIO_TEST_PLAN.md` S10-5, S10-6 and S11-5, unchanged; follow them exactly
and report what they ask for. Step 5:

1. With 2 players running, in client 1 dash in four directions and throw a light combo at the other character
   (stand 3 studs from it, click four times, 0.5 s apart).
2. Look at **client 2's window only**. Report: does the dash look like a smooth burst or does the character
   teleport or stutter; does the end of the dash snap back; does the combo's fourth hit visibly stun the
   character (state changes only; there is no animation or sound yet).
3. Swap the roles (drive client 2, look at client 1) once.

**Step 6, S8-R1 to R5 (retained).** A replacement list would drop acceptance criteria (the click counts, the dead-click
counters, the focus-loss counters, the lockout end state), so the five original checks in `docs/STUDIO_TEST_PLAN.md`
S8-R stay, and only what the current code makes impossible changes. Report each step's printed lines, the number of
clicks, and any red text, as S8-R asks. The adaptations, each with its reason:

| Check | Adaptation | Reason | Criteria kept |
|---|---|---|---|
| R1 | Do not press Q or F in the 3D view; keep E, 1, 2, 3, 4, Shift, right-click and middle-click there. Also type `q` and `f` in the Command Bar and the Explorer. | Q is Dash and F is Block now (`Config/Input`), so a press in the 3D view legitimately sends a request. Q and F in the 3D view are exercised by S10-5 and S11-5 | no `state` line, no `click` line with `gameProcessed=false`, every counter 0 |
| R2 | The "fewer `Attacking` lines than clicks, at least 0.65 s apart, `Executed` equals the `Attacking` lines" criterion is not applied | The 0.70 s cooldown it measured is gone (T1.3 combo: stages, a 0.5 s continue window, a 0.4 s final cooldown). Its timing is checked by S9 in the harness, not by counting state lines | `Accepted` equals the number of unprocessed clicks; `Executed + Refused` equals it; `Stale` 0; `Throttled` 0 (8 clicks are inside the burst of 10) |
| R3 | none | | no `Attacking` line between `Dead` and the respawn; `Executed` unchanged; `Refused` and `Accepted` each 3 higher |
| R4 | none | The click 2 s after returning starts a fresh combo (the continue window is 0.5 s), so it still executes | `Executed` and `Accepted` each 2 higher, `Refused` unchanged |
| R5 | none, but run it as written and compare the end state | `Ability` still has no executor, so `NoExecutor` is still 1; the combo does not refuse clicks 1 s apart | `Executed 5`, `Refused 1`, `Stale 2`, `NoExecutor 1` |

Any other number is a failure to report, not to round. The adapted expectations of R2, R4 and R5 were derived by reading
the current configuration, not observed; a different number is a finding about the adaptation as well as about the
code, and is reported as such.

**S8 evidence reused, with the reason (Recommended; Developer 1 decides).** The S8 pass on `c8ddbb8` is
developer-reported (conditional pass). Source changed since then, in `src/client` and the request path only here:
`Requests.send` sends an optional aim for a Dash; `Actions` hands the validated payload to the executor; the contract
accepts `dx` and `dz` for a Dash only; `Config/Input` adds the bindings Q (Dash) and F (Block); `init.client` computes the
aim. `Input.luau`, `InputMap.luau` and `Network.luau` are unchanged. The light-attack timing was replaced by the combo (T1.3).

| S8 check | Reused? | Why |
|---|---|---|
| S8-2 sequence rules, S8-3 lockout, S8-4 counters, S8-M two players | **Reused** (the `Stale` and `NoExecutor` columns; `Executed` and `Refused` depend on combat timing and are observed again in R5) | sequence and rate-limit code is unchanged, a payload without `dx` and `dz` validates exactly as before, and real client presses of Q (15 dashes in S10-8 parts A to D) went through the same pipeline and were accepted; the request counters of S10-8c and S10-8d read `Executed`, with no further requests |
| S8-1 click timing and the 0.70 s cooldown | **Not reused** | the light attack is now the combo; S9 (harness) replaces it |
| S8-1b respawn | **Reused** | `Input.luau` unchanged; the server side is covered again by S7-1 and S11-4f in the harness |
| S8-R1 to R5 | **Not reused as evidence**: reported complete without Output, so nothing from them is recorded as observed | step 6 runs them again as originally written, with the adaptations in its table |

**Not repeated, with the reason.** S9 and S10-2 to S10-4e and S11-1 to S11-4 manual scripts (step 1 runs them), the
whole S10-8 series (closed), S8-1 (above), S7-2 (passed on `go/combat-core`).

**Report back as:** the whole `[selftest]` output of step 1, then for steps 2 to 6 the pass or failure line of each
numbered step, then the feel notes. Anything unexpected: report it exactly, do not interpret it. The agent then returns a
concise pass or fail table and the exact list of PRs ready to merge; nothing merges until Developer 1 authorizes each PR
by number.

**Results so far (developer-reported 2026-12-19, head `7c19570`; Output was summarized in chat, the agent ran no Studio check).**

| Step | Result | Detail |
|---|---|---|
| 1 full harness, 3 players, `destructive = true`, `verbose = true` | **INCOMPLETE** (not a pass) | `185 passed, 0 failed, 0 skipped, 2 inconclusive (187 checks in 21 tests)`. Both inconclusive checks are S9-4f's (`leaves_before_hit`, `hit_follows_removal_order`): the attacker was removed 0.018 s before the hit moment, inside the 0.05 s band where the order cannot be told; target health stayed 100; removal and both log checks passed. DC-1 window active: S10-1 7 of 7 (distances 10.1, 11.2, 12.2, 11.4, 11.3); S10-1v 4 of 4, 12 samples, min 11.3, mean 11.4, max 11.6, standard deviation 0.1; S10-3 and the other dash groups passed; no zero-movement dash seen; RESTORE 3 of 3 |
| 1 supplement: `only = { "S9-4f" }`, fresh 2-player server | **PASS** (separate run) | `SELFTEST PASS: 8 passed, 0 failed, 0 skipped, 0 inconclusive (8 checks in 2 tests) [only: S9-4f]`; S9-4f 5 of 5, attacker removed 0.071 s before the hit moment, health 100, no errors, RESTORE 3 of 3. It is supplementary evidence for the two inconclusive checks; it does not turn the full run into a PASS, and no timing tolerance or criterion was changed |
| 2 S10-5 | **started, no result** | The counters read as missing (`Executed`, `Refused`, `Throttled` nil, an empty attribute list) before any request had been counted. The source shows why a counter is absent until its first increment (`Network.count`); the instruction did not say so. Nothing from S10-5 is recorded as observed. |
| 3 to 7 | not run | |

### 1a. Record of 2026-12-19 and the integration gate (Recommended; Developer 1 decides)

Priorities changed on 2026-12-19: Developer 1 wants the playable slice, automated verification and one consolidated
joint playtest, not repeated manual regression. This section records what is true and sorts the remaining checks. Every
Studio result is developer-reported; the agent ran no Studio check.

**Completed.**

| What | Result | Who |
|---|---|---|
| `lune run check` (217 tests), `lune run build`, CI `check` on `7c19570` and on `da24285` | pass | agent, read from the tool and from `gh` |
| Codex focused review of DC-1 | one low finding (a header comment), fixed; production dash files unchanged | Codex, read-only |
| S10-8 Parts A to E | closed; see [DASH_INVESTIGATION.md](DASH_INVESTIGATION.md) | developer-reported |
| Full three-player destructive self-test on `7c19570` | INCOMPLETE: 185 passed, 0 failed, 2 inconclusive (both S9-4f) | developer-reported |
| S9-4f targeted rerun, fresh 2-player server | PASS, recorded separately (8 passed) | developer-reported |

**Observations.** The dash delivered 10.1, 11.2, 12.2, 11.4 and 11.3 studs in S10-1 and 11.3 to 11.6 (mean 11.4, standard
deviation 0.1, 12 samples) in S10-1v, against a planned 14; DC-1 judges 9 to 15 and does not claim the plan is met. No
zero-movement dash was seen in this run, which does not explain or fix the earlier one. S9-4f's first margin was 0.018 s
(too close to call) and its rerun's 0.071 s (removal first, health 100).

**Unresolved.** S10-5 (no result), S10-6, S11-5, the replication look, S8-R1 to R5 (reported done earlier without Output,
so nothing from them is recorded), the cause of the one zero-movement observation, arena traversal and multiplayer,
the dash's planned 14 against the delivered 11 to 12 (DC-1 is provisional), PR #18's remediation (Developer 2).

**Procedural deviations, stated plainly.**
1. The S10-5 instructions sent the developer to counters that do not exist until they first fire, without saying so. The
   plan text was corrected (STUDIO_TEST_PLAN S10-5, S11-5 step 4); no result was lost, none was recorded.
2. Developer 2's DC-1 approval reached the record through Developer 1 in chat; Developer 2 left no GitHub comment.
3. The full run stays INCOMPLETE. The S9-4f rerun is supplementary evidence for the two checks it covers, not a second
   full harness run, and no tolerance, criterion or production code was changed to reach it.
4. The regression ran on `7c19570`; later commits are docs only (`git diff 7c19570 HEAD -- src tests` is empty).
5. Developer 2's arena export check (`Parts=54`, 53 layout parts plus `Origin`) is developer-reported; the file was not opened.
6. A Windows crash interrupted the agent session earlier in the day; the repository was verified intact afterwards.

**Which remaining checks block integration (Recommended).** A check blocks only if it exercises a path nothing else
exercises and a failure there would break the work built on top. Nothing is dropped: a consolidated check keeps its script
and its criteria, and is recorded as **not verified at merge** until a human reports it.

| Check | Recommendation | Reason |
|---|---|---|
| Automated tests, build, CI, Codex gates, full harness plus the S9-4f supplement | done | the server rules the stack adds |
| S11-5 steps 1 to 3 (a real held `F`, release, release on focus loss; 2 players, one script) | **gate before merge authorization** (about 8 min) | the only real-key path with no real-key evidence: the harness calls `blockStart` through `CombatDebug`, so a broken `F` binding or a lost release would not show. Real `Q` and real clicks already went through the same client pipeline in S8 and 15 real-key dashes in S10-8 |
| S10-5 (real `Q` steps, counters), S10-6 (dash in the air), replication look, feel notes | consolidate into the joint private playtest | each is covered by the harness (S10-2 to S10-4e) or by S10-8's real-key dashes for the rule, and what is left is feel and what a second client sees, which only the playtest judges |
| S8-R1 to R5 (panels and keys send nothing, exact click counts, dead clicks, focus loss, clicks after the lockout) | consolidate into the joint playtest, **if Developer 1 confirms** | Developer 1 decided on 2026-12-19 to keep them in the regression with the R1 and R2 adaptations; moving them is a change to that decision and needs a yes. Until then they stay where they are |
| The zero-movement observation | watched in the playtest | still unexplained; DC-1 does not resolve it |

A playtest that finds a failure in a consolidated check reverts to its own fix; merging with unverified checks is
reversible (`git revert -m 1`, MERGE_READINESS section 3) and `main` is not public. If Developer 1 prefers no gate at all,
S11-5 moves to the playtest too, with the stated risk.

---

## 2. Combat stack batch-merge readiness (assessment, not a request)

Nothing is merged. Merging PRs 7 to 11 and 20 needs explicit authorization from a developer for each batch.

The fuller matrix (evidence per PR, production code that exists only in a later PR, mechanics, blockers) is
[MERGE_READINESS.md](MERGE_READINESS.md); the ordered path back to Studio and on to the merge is
[RETURN_CHECKLIST.md](RETURN_CHECKLIST.md).

State on 2026-12-19: every PR below is open, mergeable, and has a passing `check` CI job at its head. Heads:
`#7 067108d, #8 d47da2c, #9 00cfcd2, #10 483458f, #11 a303fd6, #20` (see the PR for its current head).

| PR | Content | Automated evidence | Human evidence | Open |
|---|---|---|---|---|
| #7 | T1.2 input system (base `main`) | unit tests, Codex review gate passed | S8: conditional pass | S8-R1 to R5 (client-side input checks), movement replication |
| #8 | T1.3 light combo | unit tests, Codex gate passed; harness S9-1 to S9-4f passed in Studio | developer-reported harness runs | S9-5 is not observable in Studio (code review only) |
| #9 | T1.4 directional dash | unit tests, Codex gate passed | harness S10-2, S10-3, S10-3b, S10-4, S10-4d, S10-4w, S10-4e passed; S10-1v: 12 dashes on a flat floor, 10.5 to 11.8 studs (mean 11.4, sd 0.3), constraint life 0.250 to 0.267 s, all client-owned | **Two open dash issues.** Reliability: in S10-1, two accepted dashes right after the long move onto the floor moved 0.0 and 0.4 studs (seen twice now in the first cases after that move). Calibration: a working dash goes about 11.4 studs, not the nominal 14, so S10-1's minimum of 11 sits inside the spread. S10-8 part A passed (six clean dashes move at once on the client; the server sees them 0.4 to 0.9 s late), part B's first attempt was settled-ground only (mean 11.2), the scheduled retry S10-8b (first dash 0.58 s after a long move, real Q key) moved the character in all five accepted dashes, so the zero-movement failure was not reproduced in that run (one run, not a proof), and two of its dashes were under 11 studs; S10-8c (temporary server-owned physics, 2026-12-19, developer-reported) moved the character in 3 of 3 accepted dashes, 12.6 to 13.0 studs, with the server seeing the movement 0.001 to 0.048 s after the constraint; S10-8d (first dash after a respawn, 2026-12-19, developer-reported) moved 11.4 studs; S10-8e (2026-12-19, developer-reported, server view only) moved 10 of 10 dashes, so the investigation is closed with the cause of the original zero movement still undetermined (DASH_INVESTIGATION.md, section 0); **S10-5 and S10-6 manual, not run** |
| #10 | T1.5 blocking | unit tests, Codex gate passed; harness S11-1 to S11-4f passed | developer-reported harness runs | **S11-5 manual, not run** |
| #11 | overnight docs, checklists | docs only | none needed | none |
| #20 | T1.11 harness **and the dash force-bound fix** (`Dash.maxForce` in `Server/Movement`, found by the harness) | unit tests, Codex review (rounds 1 to 9) | Studio runs, see TASKS T1.11 | DC-1 (the S10-1 window), a full `selftest` on the final head |

**Important:** the production dash fix is only in #20. Merging #7 to #11 without #20 would put the
version with the weak force bound (wall-shortened dashes barely move) on `main`. Treat #20 as part of the
batch, not as optional test tooling.

**Not part of this batch:** Developer 2's PRs (#2, #12 to #16, #18), which are theirs and need their own
review and approval, and #19 (the T1.0 decision sheet, docs only). PR #18 (HUD, draft at `c6a8517`): Codex's earlier 2 medium and 2 low findings are resolved; the independent re-review asks for changes (1 medium, 1 low, not yet posted); Developer 2's Studio regression and mobile relocation are developer-reported only ([DEV2_COMPATIBILITY.md](DEV2_COMPATIBILITY.md), sections 2 and 7). It is independent of the stack and does not block it.

**Recommended conditions before asking for the merge authorization:**
1. The dash investigation is closed (S10-8 Parts A to E, 2026-12-19): no defect in the movement was shown, and the one zero-movement result is unexplained and watched in the playtest. The dash calibration is DC-1 in [DASH_INVESTIGATION.md](DASH_INVESTIGATION.md) section 0: Developer 1 accepted it as provisional for the private playtest on 2026-12-19 and reported that Developer 2 agreed; it is implemented as a Studio-only change. It keeps 14 as the planned distance, records about 12 as the observed one and re-centers the unobstructed-dash window to 9 to 15; the alternative is to raise the plan speed (option A).
2. S10-5, S10-6 and S11-5 reported (section 1).
3. S8-R1 to R5 reported (they stay in the regression, with the adaptations of section 1, step 6).
4. One decision on the open nit: the stale header comment in `src/server/Combat.luau` (comment only).
5. Nothing found in steps 5 and 6 of the session that is a defect rather than a feel note.

**Recommended merge mechanics (after authorization).** `gh pr merge N --merge`, in order #7, #8, #9, #10, #11,
#20. Each PR's base is the previous branch, so after each merge: change the next PR's base to `main`
(`gh pr edit N --base main`), wait for its `check` job, merge. Six CI waits. Do not delete the branches
until all six are in. Alternative with fewer waits: retarget #20 (it contains all the others) to `main` and
merge it once; GitHub may then show #7 to #11 as merged because their commits are in `main`, but that
behavior is unverified here, so treat it as an option to decide, not as the plan.

---

## 3. Shared development environment (Team Create) integration procedure

Status: **Recommended / Provisional**. Every step in Roblox is a human action; the agents do not touch
Roblox experiences, place settings or invitations. No experience, universe or place ID is written in the
repository: they stay with the developers (AGENTS.md, Assets).

**What is shared and what is not.**
- Code lives in git and reaches Studio through Rojo: `ReplicatedStorage.Shared`,
  `ServerScriptService.Server`, `StarterPlayer.StarterPlayerScripts.Client`. These are never edited in Studio.
- Everything else (Workspace, Lighting, StarterGui, ServerStorage, SoundService) is Studio-owned: it lives in
  the development place, not in git (ARCHITECTURE section on Rojo). Developer 2's arena and art work is here.

**Risk to avoid.** Two people each running Rojo against the same Team Create place would both write the
script folders into the one shared place. Rule: **in a Team Create session only one developer runs Rojo,
and only for the code they are testing**; the other works in Studio-owned content only, and nobody edits
Rojo-managed scripts in Studio. This follows from how Team Create replicates edits and should be
confirmed in the first joint session (step 6).

**Procedure (human steps).**
1. Developer 1 makes a backup copy of the development place file (outside the repository, never committed;
   `*.rbxl` is ignored).
2. Developer 1 opens the development place in Studio and turns on Team Create (Home tab > Team Create). The
   place must be private to the developers.
3. Developer 1 invites Developer 2 by their Roblox username, in Studio's Team Create invite dialog, with
   edit permission only. Nothing is published and the experience stays unpublished or private.
4. Developer 2 opens the place from their own Studio (File > Open from Roblox), not by running anything
   from the repository.
5. Developer 2 clones the repository and installs the pinned tools (`rokit install`). Developer 2 does not
   run `rojo serve` while Developer 1 is connected to the same place.
6. First joint check, 10 minutes: Developer 2 moves a Part in Workspace; Developer 1 sees it appear. Developer 1
   runs `rojo serve` and connects; Developer 2 confirms the script folders appeared once (not twice) and the
   Workspace edit is still there. Developer 1 disconnects; confirm nothing else changed.
7. Developer 2's arena blockout (T1.9, Gemini handoff WP-A) is imported into the Studio-owned part of the
   place by Developer 2 inside the session. Developer 2's PRs #2 and #12 to #16 hold only documents and
   concept art (checked at their current heads); none of them changes `src/`.
8. Record the result (what worked, what did not) in `docs/TASKS.md` under T1.9. If step 6 shows Rojo and
   Team Create clash, the fallback is: Developer 2 works in Team Create for the art and Developer 1 tests
   code in their own copy of the place; the two meet by Developer 1 copying finished map content in.

**Not done by any agent, by design:** publishing, changing experience settings, inviting anyone, sharing
place files, touching Project Convergence.

---

## 4. HUD and hit feedback: coordination with Developer 2

Agreed on PR #18 (Developer 2, 2026-12-19) and recorded here:

| Piece | Owner | State |
|---|---|---|
| `src/client/Hud/` (2D health and state HUD, later cooldowns, element badge, target numbers) | Developer 2 | PR #18, draft at `c6a8517`: earlier findings resolved; re-review asks for changes (1 medium, 1 low); Studio regression and mobile result developer-reported |
| `src/client/Feedback/` (3D character hit flash from `CombatHealth` drops; no 2D elements, no remotes, no Config, no contract change) | Developer 1 | **Not started**: proposed as a small task after the batch merge, as presentation only |
| Wiring `HudController.start()` into `src/client/init.client.luau` | Developer 1, one line | after PR #7 is merged (it takes no arguments, does not yield, is safe to call once) |
| `docs/HUD_SPEC.md` (D2-05) | Developer 2 | PR #15 (head `9d80dac`, docs only since the last read), changes requested earlier, not yet reviewed again |

Order of work, none of it before the batch is authorized:
1. PR #18 at `c6a8517`: earlier findings resolved; the re-review's findings (DEV2_COMPATIBILITY section 2) go to Developer 2. After they answer and the narrow-width and cold-start checks are done, it is ready for a human to merge.
2. After #7 is merged: the `init.client.luau` wiring line (Developer 1), in its own small PR.
3. `src/client/Feedback/` (Developer 1): read `CombatHealth` on every character, flash for a bounded time,
   clean up every connection and instance when the character goes away. Unit-testable parts in `src/shared`
   only if there are any; the rest is verified in Studio with the two-player session of section 1.
4. Cooldown display and later HUD pieces stay with Developer 2, after the ability contracts exist.

Questions that stay open and need Developer 2 or a human: none blocks the playable prototype.
