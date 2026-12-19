# Playtest session, merge readiness and shared-environment integration

Status: **Recommended** (agent proposal, 2026-12-19). Nothing here is a human decision until a developer
says so. Nothing in this document has been merged, published or done in Roblox.

Contents: 1. The final combat regression and two-player session. 2. Combat stack merge readiness. 3. Shared development
environment (Team Create). 4. HUD and hit feedback coordination with Developer 2.

---

## 1. Final combat regression and two-player session (about 45 minutes)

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
| 6 | Client-input observations (replace S8-R, below) | one client window | 5 min | each line below |
| 7 | Feel notes | any | 3 min | none (findings, T1.10) |

Steps 2 to 4 are the scripts of `docs/STUDIO_TEST_PLAN.md` S10-5, S10-6 and S11-5, unchanged; follow them exactly
and report what they ask for. Step 5:

1. With 2 players running, in client 1 dash in four directions and throw a light combo at the other character
   (stand 3 studs from it, click four times, 0.5 s apart).
2. Look at **client 2's window only**. Report: does the dash look like a smooth burst or does the character
   teleport or stutter; does the end of the dash snap back; does the combo's fourth hit visibly stun the
   character (state changes only; there is no animation or sound yet).
3. Swap the roles (drive client 2, look at client 1) once.

**Step 6, client-input observations** (one client window, Play; the counters are the attributes of
`ReplicatedStorage.Remotes.ActionRequest`, read in the Server context before and after each line):
a. Click the Command Bar and the Explorer panel and type `q` and `f`: no dash, no block, `Executed` unchanged.
b. Click 8 times in about 3 s: report `Executed`, `Refused`, `Throttled`; the sum is the clicks that reached the game.
c. In the Server context run `game.Players:GetPlayers()[1].Character.Humanoid.Health = 0`, then click and press Q at once (the respawn takes a few seconds): nothing executes while dead.
d. Hold F, Alt+Tab away, release, return, wait 2 s: the block has ended (`CombatState` not `Blocking`).
e. Hold the left mouse button, Alt+Tab away, release, return, wait 2 s, click once: one attack, nothing stuck.

**S8 evidence reused, with the reason (Recommended; Developer 1 decides).** The S8 pass on `c8ddbb8` is
developer-reported (conditional pass). Source changed since then, in `src/client` and the request path only here:
`Requests.send` sends an optional aim for a Dash; `Actions` hands the validated payload to the executor; the contract
accepts `dx` and `dz` for a Dash only; `Config/Input` adds the bindings Q (Dash) and F (Block); `init.client` computes the
aim. `Input.luau`, `InputMap.luau` and `Network.luau` are unchanged. The light-attack timing was replaced by the combo (T1.3).

| S8 check | Reused? | Why |
|---|---|---|
| S8-2 sequence rules, S8-3 lockout, S8-4 counters, S8-M two players | **Reused** | sequence and rate-limit code is unchanged, a payload without `dx` and `dz` validates exactly as before, and real client presses of Q (15 dashes in S10-8 parts A to D) went through the same pipeline and were accepted; the request counters of S10-8c and S10-8d read `Executed`, with no further requests |
| S8-1 click timing and the 0.70 s cooldown | **Not reused** | the light attack is now the combo; S9 (harness) replaces it |
| S8-1b respawn | **Reused** | `Input.luau` unchanged; the server side is covered again by S7-1 and S11-4f in the harness |
| S8-R1 to R5 | **Not reused as evidence**: reported complete without Output, so nothing from them is recorded as observed | step 6 replaces them with five lines that fit the current bindings (Q and F are now bound, so "an unbound key" needs another key; the click count now includes combo timing). If Developer 1 prefers, run S8-R1 to R5 unchanged instead |

**Not repeated, with the reason.** S9 and S10-2 to S10-4e and S11-1 to S11-4 manual scripts (step 1 runs them), the
whole S10-8 series (closed), S8-1 and S8-R as separate scripts (above), S7-2 (passed on `go/combat-core`).

**Report back as:** the whole `[selftest]` output of step 1, then for steps 2 to 6 the pass or failure line of each
numbered step, then the feel notes. Anything unexpected: report it exactly, do not interpret it.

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
1. The dash investigation is closed (S10-8 Parts A to E, 2026-12-19): no defect in the movement was shown, and the one zero-movement result is unexplained and watched in the playtest. The dash calibration is DC-1 in [DASH_INVESTIGATION.md](DASH_INVESTIGATION.md) section 0: Developer 1 accepted it as provisional for the private playtest on 2026-12-19, subject to Developer 2's agreement. It keeps 14 as the planned distance, records about 12 as the observed one and re-centers the unobstructed-dash window to 9 to 15; the alternative is to raise the plan speed (option A).
2. S10-5, S10-6 and S11-5 reported (section 1).
3. S8-R1 to R5 reported, or explicitly waived by a developer with the reason written in TASKS.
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
