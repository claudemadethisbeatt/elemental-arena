# Tasks

Status: `todo`, `doing`, `blocked`, `review`, `done`. Review: `none`, `requested`, `passed`,
`changes`. "Done" needs evidence (a command result, a PR, or a human's Studio report).
Owners: **D1** = Developer 1 (Claude Code + Codex review), **D2** = Developer 2 (Gemini), **H** = any
human developer. Assignments are provisional until both developers confirm them (Q-06).

## Ownership (who edits what)

| Area | Owner now | Others |
|---|---|---|
| `src/`, `tests/`, `.lune/`, `.github/`, toolchain files | D1 | Change through a PR after coordinating |
| Shared interfaces: `Net/Contract`, `CombatState`, `Config` schemas | D1 | Both developers review changes |
| Studio development place: Workspace map, Lighting | D2 | D1 only adds test fixtures after asking |
| `docs/GAME_DESIGN.md`, `docs/ART_DIRECTION.md` | Shared | Either, via PR |
| `docs/ARCHITECTURE.md`, `docs/TASKS.md`, `docs/DECISIONS.md` | D1 maintains | Either, via PR |
| `art/` (when created) | D2 | — |

## Phase 0: Foundation

| ID | Task | Owner | Depends on | Acceptance | Status | Review |
|---|---|---|---|---|---|---|
| T0.1 | Repository foundation: toolchain pins, Rojo project, check/test/build scripts, CI, tests, agent files, docs | D1 | — | `lune run check` and `lune run build` pass locally and in CI; PR open | done 2026-12-19 (PR #1 merged, merge commit `0dccc4d`) | passed (Codex, T0.2); CI passed |
| T0.2 | Independent review of T0.1 | Codex / H | T0.1 | Review completed; legitimate findings fixed or answered in the PR | done (2026-12-18: 4 Codex rounds; 14 + 3 findings fixed, Selene std drift accepted as a documented limit; final disposition approve) | passed |
| T0.3 | Create the Elemental Arena **development** experience and place (STUDIO_TEST_PLAN S0) | H | — | Experience exists in the agreed group or account; R15; max players set; IDs recorded in the PR or a private note, not invented | done 2026-12-18 (developer-reported: private, Max Players 12, R15). IDs are not in the repo; keep them in a private note | — |
| T0.4 | Connect Rojo to Studio and run S1-S3 (S6 recommended) | H | T0.1, T0.3 | S1-S3 results reported by a human; S6 too if run | done 2026-12-18 (developer-reported): S1-S3 and S6 passed; S1 was reported in aggregate, see Studio verification log | — |
| T0.5 | Two-player local server test S4 | H | T0.4 | S4 result reported | done 2026-12-18 (developer-reported, see Studio verification log) | — |
| T0.6 | Developer 2 setup: `rokit install`, `lune run check` passes on their machine | D2 | T0.1 | Developer 2 reports the result | todo. Not verified on Developer 2's machine. Their branch `dev2/steam-design` passes `lune run check` (30 tests) and `lune run build` in an isolated copy on Developer 1's machine (2026-12-19); that says nothing about their own toolchain, and no CI ran on it (no PR) | — |
| T0.7 | Confirm Developer 2's branch prefix and preferred responsibilities (Q-05, Q-06) | H | — | Prefix recorded in AGENTS.md; ownership table updated | doing: Q-05 decided (D-016); Q-06 proposed by Developer 1, awaiting Developer 2 (DECISIONS Q-06); ownership table not updated yet | — |
| T0.8 | Decide whether to enable branch protection on `main` (Q-07) | H | — | Decision recorded in DECISIONS.md | done 2026-12-19 (D-017 applied: PR and passing `check` required, 0 reviewers, admins included) | — |
| T0.9 | Human sign-off of Phase 0 | H | T0.1-T0.6 | Recorded here with date | done 2026-12-19 on Developer 1's instruction at merge, with exceptions listed in Phase 0 closure | — |

## Studio verification log

Every entry from S0 to S6 is what the developer reported from Roblox Studio on 2026-12-18 (Studio
0.751.0.7511598, Rojo plugin and server 7.7.1). The S7 entry is what the developer reported on 2026-12-19
(Studio and plugin versions not reported). Agents cannot run Studio; "reported" means a human saw it. Nothing not listed
here has been run. Studio's own local log was read as corroboration where noted.

| Check | Result | Reported evidence | Not reported |
|---|---|---|---|
| S0 create dev experience | Passed | Place saved as `dev.rbxl` in a backup folder outside the repo and opened in Studio. Developer reported configuring the experience **private** and **Max Players 12**; R15 confirmed by the `Humanoid.RigType` check below | Exact experience name; experience and place IDs (kept privately by design, none are in the repo) |
| S1 connect Rojo | Passed (aggregate report) | Sync list matched Phase 0 files (`CombatState`, `Config/Elements`, `Config/Reactions`, `Net/Check`, `Net/Contract`, `Net/RateLimiter`, `ReactionRules`, `Server/Network`, `Client`); Baseplate and SpawnLocation intact | Item-by-item Explorer tree; Workspace change-list wording |
| S2 server boots | Passed | `[Server] ready`; Command Bar `workspace:GetAttribute("ServerReady")` printed `true`; `ReplicatedStorage.Remotes.ActionRequest` is a `RemoteEvent`. Studio log also shows `[Server] ready` in two Play sessions | — |
| S3 client boots | Passed | `[Client] ready`; `Players.LocalPlayer:GetAttribute("ClientReady")` printed `true`; no red script errors seen. Studio log shows `[Client] ready` in two Play sessions | — |
| R15 (part of S4 step 3) | Passed | `Humanoid.RigType` printed `Enum.HumanoidRigType.R15` in a single-player Play session (player count 1, as expected) | — |
| S4 two-player test | Passed | Studio Clients and Servers, 2 players: server initialized; both clients printed `[Client] ready`; both clients printed `2 Enum.HumanoidRigType.R15`; walking and jumping replicated between clients; closing one client produced no server errors | — |
| S6 network pipeline | Passed | Command Bar script from STUDIO_TEST_PLAN S6 in one Play session. Printed `start Accepted=0 Invalid=0 Throttled=0 Unhandled=0`; `after part 1 Accepted=0 Invalid=3 Throttled=0 Unhandled=2`; `after part 2 Accepted=0 Invalid=3 Throttled=40 Unhandled=12`. All 55 requests accounted for (3 malformed rejected; 2 valid unhandled; the burst of 10 passed and 40 of 50 rapid requests throttled); no red script errors | Not testable in Phase 0: `Accepted` (needs a Phase 1 handler) and rate-limiter bucket cleanup on player leave (code review only until Phase 1 adds inspectable per-player state) |
| S7 combat core (T1.1) | Passed (developer-reported 2026-12-19, on `go/combat-core` at `3621461`) | **S7-1** (one Play session): start `Idle 100 100`; damage 30 left 70 health; lethal damage gave `Dead 0 100`; damage to a dead player was 0; respawn `Idle 100 100`; overlapping actions `true false`; `Attacking` at +0.0 s, `Recovering` at +2.1 s, `Idle` at +4.0 s; action during cooldown refused (`false`); action after the cooldown `true`; cooldown not carried into a new life (`true`); two external death and respawn cycles passed; the client saw the attribute changes; no script errors. **S7-2** (2 players): `G starting a 40 s action for Player2 true`; Player2's window was closed about 6 s in; `G after leave no such player`; `G finished` printed at 42 s; no server script errors. **S7-3**: `start Accepted=0 Invalid=0 Throttled=0 Unhandled=0`, `after part 1 Accepted=0 Invalid=3 Throttled=0 Unhandled=2`, `after part 2 Accepted=0 Invalid=3 Throttled=40 Unhandled=12`; sync boundaries passed; two-player regression passed | The report summarizes S7-1 and does not quote every Output line. Not testable in Studio: the cancellation of a leaving player's timer (a leaked timer is silent by design, so S7-2 shows only that leaving mid-action raises no error; the cancellation itself is checked by code review). `Accepted` and rate-limiter bucket cleanup on leave are still not observable until T1.2 registers a handler. S7-3 item 1 holds only before T1.2 (from `go/input-system` on, use S8-4). The stock Roblox health bar does not follow `CombatHealth` (D-019). Respawn time and spawn protection are not decided |
| S8 input and sequencing (T1.2) | **Conditional pass** (agent assessment of developer-reported results, 2026-12-19, `go/input-system` at `c8ddbb8`; the PR #7 head has identical source and differs by documentation only) | Original S8-1 watcher; supplemental and regression scripts as issued, with some formatting and print labels changed by the tester without intended behavior change. **S8-0:** reported as previously confirmed (the report quotes no change list): the seven expected modules synchronized, Workspace unchanged. **S8-1** (one Play): seven attack cycles; `Recovering` 0.30 to 0.32 s after each `Attacking`, `Idle` 0.38 to 0.47 s after `Recovering`; gaps between `Attacking` lines 1.38, 1.07, 0.85, 0.82, 32.02 and 0.77 s (shortest 0.77 s, the minimum is 0.65 s); `Attacking` never twice without `Recovering`. **S8-1b:** the server killed the character; the client saw `Dead` 0.03 s later and the server `Dead 0`; `respawned Idle 100` came 3.48 s after the kill; two attack cycles followed after the respawn on the new character, which the watcher still reported (`Recovering` +0.32 and +0.30 s, `Idle` +0.38 and +0.40 s; the physical click count was not recorded); no `Attacking` between death and respawn. **S8-2** (two fresh runs): `Executed=0 Refused=0 Stale=0 NoExecutor=0`, then `1/0/0/0`, `1/0/2/1`, `2/1/2/1`, exactly as expected. **S8-3:** the first attempt missed the 20 s window (inconclusive); repeated in a fresh session after S8-2 (baseline 11:03:48.074): first click about T+5 s, reading at T+10.4 s `Executed=2 Refused=1 Stale=3 NoExecutor=1`; second click about T+35 s, reading at T+38.3 s `Executed=3 Refused=1 Stale=3 NoExecutor=1`. **S8-4:** after the five requests `Accepted 2 Invalid 3 NoExecutor 2` and every other counter 0; after the 50-request loop (counters are cumulative) `Accepted 12 Invalid 3 Throttled 40 NoExecutor 12` and every other counter 0. **S8-M** (supplemental two-player check, issued as "S8-5" in the session instructions; the plan's S8-5 is the unobservable cleanup; server Output): six attack cycles, three per player, each with its own `Attacking`, `Recovering` (0.30 to 0.32 s later) and `Idle` (0.39 to 0.40 s after that); the cycles overlapped in time (the closest pair started about 0.43 s apart, reported as 0.433 s) without changing each other's state; counters `Executed 6 Refused 1 Stale 0 NoExecutor 0`. **S7-2 regression:** action `true`; the disconnect was logged 11.3 s after the close prompt; `G after leave no such player`; `G finished` 42.0 s after the prompt; no new red errors. **S7-1 regression:** `client start Idle 100 100`; server lines A to F all as expected (damage 30 left 70, lethal `Dead 0 100`, dead takes 0, respawn `Idle 100 100`, `true false`, `Attacking +0.0` `Recovering +2.0` `Idle +4.0`, cooldown `false` then `true` after 6 s, new-life action `true`, two external deaths and respawns); the client saw the matching attribute changes; no new red errors | Later report (2026-12-19): the developer stated that S8-R1 to R5 and S4 were completed, without supplying any Output, so no step result, count or discrepancy from them is recorded and none is claimed; the items below stay unconfirmed in this record until Output is supplied. Not confirmed (do not read as passed): the exact physical click count in S8-1 (so refusal of rapid clicks during the cooldown is shown only by the `Refused` counts of S8-2 and S8-M); clicks and typing on the Command Bar and other panels; unbound keys and buttons (Q, E, F, 1 to 4, Shift, right and middle mouse); the focus-loss check; whether clicks were attempted while the character was dead (no `Attacking` was seen); ordinary clicks after the S8-3 recovery; multiplayer movement replication. Deviations: the S8-M attacks overlapped about 0.43 s apart, not the intended 0.3 s; its single `Refused` is possibly an extra click during a cycle (the tester's note; `Refused` alone shows neither the cause nor which player); five ordinary attack cycles ran before S7-1 started (the instruction was no input), and section A still began at `Idle 100 100`. Procedure errors: two S8-1b attempts failed with `CommandBar:26: attempt to index nil with 'Character'` because the client watcher was pasted together with the server script and run in Server context, where `LocalPlayer` is nil (a tester error, no implementation change); the standalone server script then ran. The known harmless `rbxassetid://203785492` warning recurred. Not observable in Studio: timer cancellation and sequence-state removal on leave (code review only). The client-side checks are scripted in STUDIO_TEST_PLAN S8-R |
| S9 light combo (T1.3) | **Not run yet** | — | Everything: S9-1 to S9-4 in STUDIO_TEST_PLAN |
| S10 directional dash (T1.4) | **Not run yet** | — | Everything: S10-1 to S10-6 (and S10-3b) in STUDIO_TEST_PLAN |
| S11 blocking (T1.5) | **Not run yet** | — | Everything: S11-1 to S11-5 in STUDIO_TEST_PLAN |

Incidents, with the fix:

- **Wrong Rojo server (not a code defect).** A Project Convergence `rojo serve` on the default port 34872
  first answered Studio, and its sync list showed Convergence files. The developer did not accept it,
  stopped that server and reconnected to a server for this repository. A second `rojo serve` for
  another project on the same port will clash again. Starting this repo with
  `rojo serve --port 34880` and entering that port in the plugin avoids it (STUDIO_TEST_PLAN S1).
- **Known harmless warning.** On Studio start and on Play: `ContentId: rbxassetid://203785492 failed
  due to: Asset type does not match requested type`. The ID is not in this repository, and Studio's log
  shows it 18 s after Studio starts, before any sync. Likely a default of the Baseplate template (cause
  not confirmed). Ignore it unless it appears with a script error.

## Phase 0 closure

PR #1 was merged on 2026-12-19 (merge commit `0dccc4d`) after Developer 1 approved it. Developer 1 asked
for Phase 0 completion to be recorded at that point. Evidence: the Studio verification log above, CI
passing on every commit of the PR, the Codex review (4 rounds, approve), and the audit of 2026-12-19
(no open review findings, no conflicts, no secrets or place files tracked).

**Closed with these exceptions, carried into Phase 1** (nothing here blocks T1.1 to T1.5):
- **T0.6 not verified.** Developer 2 has not reported running `rokit install` and `lune run check` on their machine.
- **T0.7 half done.** Q-05 is decided (D-016). Q-06 is a proposal until Developer 2 agrees; then update the ownership table.
- Studio check S1 was reported in aggregate, not item by item. S5 waits for the arena blockout.
- Keep a private note of the experience and place IDs; do not put them in the repo until code needs them.

## T1.0 review notes (Developer 1's agent, 2026-12-19, on branch `dev2/steam-design` commit `8f3e6fe`)

A review of Developer 2's Provisional WP-B draft. This is a review, not a decision. The draft labels
everything Provisional, changes no code, config or contract, and merges cleanly. Mechanic B (Scald) is a
reasonable first choice. These gaps must be closed before T1.0 can be marked Confirmed:

1. **Order of effects.** Tidal Pulse says Soaked removes Burning, and the reaction table says a Water hit on a Burning target makes Steam and consumes Burning. If Soaked is applied first, the reaction never fires. State that the reaction is checked before statuses are applied, and whether the triggering hit then still applies its own status (otherwise Soaked and Burning can chain Steam every hit).
2. **Contract gap.** `ActionRequest` carries only `action` and `seq`. An ability needs a slot and an aim direction. Phase 1 must extend `Net/Contract.luau` (a shared interface: both developers see that PR). The server derives the origin from its own character; the client sends intent only, validated for finite values and length.
3. **Steam ownership.** Who owns a Steam made by a reaction? The limit of 2 per player, cleanup on leave or death, and kill credit all depend on it. Suggested: the player whose hit triggered it.
4. **Check order at limits.** Define: dedupe within 1 s, then refresh within 6 studs, then the per-player limit, then the global limit of 8. A refresh must not be refused at the global limit.
5. **Patches.** Ember Patch and Wet Patch only carry an element tag. Say what they do, and whether overlap is checked once at creation or continuously. Suggested for the first slice: drop the patch-overlap reaction and keep the status-based reaction plus the Steam zone, which removes a third zone type.
6. **Scope.** The draft needs systems that do not exist yet: statuses (Burning, Soaked, slow), server-ticked zones, projectile and wave hit detection, and knockback. Knockback on a player-owned character needs a Studio check. These follow the combat core (T1.1).
7. **Numbers.** Health and melee damage are not defined, so every damage figure is relative. No Studio check of feel, readability or pacing has run.
8. **Dependencies.** The draft assumes one element per player (Q-03) and the 120 x 120 arena of WP-A.

## Phase 1: Vertical slice (implementation sequence, not started)

Do not start before T0.9, except T1.0 and WP-B (design documents) and WP-A under D-018 once its
conditions are met. Starting WP-C and WP-D (also documents only) before T0.9 is an agent proposal
awaiting human approval (Q-08).

| ID | Task | Owner | Depends on | Acceptance (summary) | Status |
|---|---|---|---|---|---|
| T1.0 | Specify Steam's gameplay effect; pick the one Fire and one Water ability for Phase 1, with numbers (damage, cooldown, range, duration) | H (D2 drafts) | — | Spec in GAME_DESIGN.md, marked Confirmed by both developers | doing: Developer 2 pushed a Provisional WP-B draft on `dev2/steam-design` (commit `8f3e6fe`, no PR yet). Developer 1's agent reviewed it: see T1.0 review notes; not yet reviewed by Developer 1 or confirmed |
| T1.1 | Server `Combat` core: per-player CombatState, death/respawn reset, cleanup on leave | D1 | T0.9 | Lune tests for rules; Studio S4 still passes | done on merge of PR #5 (`go/combat-core`): Codex review passed after 3 rounds; Studio S7 passed (developer-reported 2026-12-19, on `3621461`; see the Studio verification log) |
| T1.2 | Client input map and `ActionRequest` sending with `seq`; server `seq` replay check | D1 | T1.1 | Lune tests for seq rule; malformed requests dropped | implemented on `go/input-system` (PR #7, based on `main` now that T1.1 is merged and Studio-verified); Studio S8: conditional pass, developer-reported 2026-12-19 on `c8ddbb8` (S8-R1 to R5 and S4 reported completed without Output; see the verification log); Codex round 1 (`4649ff8`) approve with changes, 7 findings; round 2 (targeted, `9a5b336`) found 5 fixed, 2 partly fixed and 3 new minor or nit items; all of them fixed in documentation only (S8-1 start guard, clock at the first `Attacking`, focus-loss step, failure wording, this row); round 3 (targeted, `c93a832`) approve with changes: A to E fixed, 2 wording nits fixed, no remaining reason not to merge apart from the Studio result S8; no further round needed for documentation wording; round 4 (targeted, the S8 record, `5a02e72`) approve with changes: 7 findings (1 high, 4 medium, 2 low), 6 fixed in the record; the 7th, the stale header comment of `src/server/Combat.luau`, is fixed afterwards as a comment-only change (same line count; the compiled bytecode is identical to the tested revision) |
| T1.3 | Light-attack combo with server hit validation | D1 | T1.2 | Phase 1 criterion 3; Studio test written | implemented on `go/light-combo` (stacked on `go/input-system`); depends on T1.2 runtime behavior, not Studio-verified (T1.1 passed S7); Studio S9 not run; Codex (read-only, ran unit tests only): round 1 request changes (12 findings), round 2 request changes (6), round 3 approve with changes (2 minor); all fixed, no round 4 (the last two were a restored test assertion and a doc script line) |
| T1.4 | Directional dash with bounded force and wall sweep (ARCHITECTURE §9) | D1 | T1.2 | Criterion 4; Studio test written | implemented on `go/directional-dash` (stacked on `go/light-combo`); engine behavior (constraint, sweep, collisions, exit momentum) not verified: Studio S10 not run; Codex (read-only, ran unit tests only): round 1 request changes (5 major, 6 minor, 1 nit), all addressed; round 2 request changes (2 major, 3 minor, 1 nit): the jump test redesigned, minor items fixed, the shallow-angle overlap kept as a documented limit measured in S10-3b; round 3 request changes (2 major and 3 minor, all in the Studio procedures S10-3b and S10-6, which are rewritten; 2 nits, comments corrected; Codex accepted the documented shallow-angle limit for Phase 1 if S10-3b is sound); round 4 request changes (1 major and 2 minor in the S10-3b and S10-6 procedures: the overlap is now recomputed from the settled character, unexercised or cut-short trials are INCONCLUSIVE; rest fixed or confirmed); round 5 request changes (1 major, 1 minor, 1 nit, all in the S10-3b and S10-6 wording and measurement baseline: displacement is measured from where the dash really starts, a short stop by the wall is ok and a refusal is inconclusive); fixed; round 6 (63f61b4) approve with changes (1 nit: this sentence), so T1.4 has passed Codex review once that nit is merged |
| T1.5 | Block | D1 | T1.3 | Criterion 5 | implemented on `go/blocking` (stacked on `go/directional-dash`); depends on T1.2 to T1.4 runtime behavior, not Studio-verified (T1.1 passed S7): Studio S11 not run; Codex round 1 request changes (2 major in the Studio procedure, 6 minor, 1 nit), all addressed (S11-3 to S11-5 rewritten, `Fighter` refuses a block with recovery, 5 surviving mutations and the hit-time cases covered by tests, docs corrected); round 2 approve with changes (7 minor or nit: the block rules the server runs are now `Block.raise` and `Block.resolve` and the tests run those, S11-3 part 3 has a matched control, S11-4 proves the cooldown precondition, S11-5 reports the hold time and the defender's name, docs wording); round 3 approve with changes (3 minor or nit in the Studio procedures and one test: the combo-reset trial is bounded by the first attack's time, the hold time is measured from the last moment the block was seen down, the defender's window is named consistently, the same-instant test uses a fixed slot order); all fixed. Targeted follow-up on that fix (0ddb24f, 2026-12-19): the test and the slot order are fixed; approve with changes (3 minor in S11-3 and S11-5, all in the Studio scripts: requests are stamped before they are sent, the blocked combo trial swings once more to tell a one-stage reset from a full one, ambiguous hold times are INCONCLUSIVE), fixed afterwards without a further round |
| T1.6 | One Fire and one Water ability from data | D1 | T1.0, T1.1 | Criteria 6-7 | todo |
| T1.7 | Steam reaction runtime with cap, ownership, cleanup | D1 | T1.0, T1.6 | Criterion 8 and 12 | todo |
| T1.8 | Minimal HUD from replicated state | D1 or D2 | T1.1 | Criterion 9; readable without color | todo |
| T1.9 | Arena blockout imported into the dev place (WP-A) | D2 | T0.3, T0.9 (or Q-08) | Spec in GEMINI_HANDOFF WP-A | todo |
| T1.10 | Two-player playtest and findings | H | T1.3-T1.9 | Notes recorded; go/no-go for Phase 2 | todo |
| T1.11 | Studio self-test harness: the server-side checks of S7-1, S9, S10 and S11 in one Studio command, reported by id | D1 | T1.5 | Studio-only, manual trigger, isolated and cleaned-up tests, destructive tests last; passed, failed, skipped and inconclusive reported separately (never counted as passes); manual scripts kept as the fallback; Codex review of the harness | on `go/selftest` (stacked on `go/overnight-docs`); Codex round 1 (`12c0329`) request changes (10 high, 9 medium: false passes, connections outside the cleanup, an unbounded respawn, errors that could miss the verdict, unrelated players not isolated, loose options); round 2 (`e687807`) request changes again (6 high, 5 medium, 2 low: remaining false passes in S9-1, S9-2, S10-1 and S10-4d, isolation of respawning bystanders, cleanup that could be skipped, a respawn worker that could outlive the run, sparse `only` lists, a RESTORE with nothing to restore); round 3 (`266b663`) request changes (3 high, 3 medium, 1 low: bystander isolation not invalidating the checks, a bystander character that was still loading, respawn calls that could overlap a later run, a NaN direction sample); round 4 (`a7d8450`) request changes (1 high: tests continuing after a hung respawn; 1 medium: a slow-loading bystander left unparked); every finding was fixed, and round 5 (`6a6fd3f`) approved after confirming the last two fixes, so the review gate is passed (static review: Codex ran the unit tests only); the pure part has Lune tests; **not run in Studio yet** |

### Phase 1 planning (proposal for Developer 1 to approve, 2026-12-19)

Developer 1 authorized Phase 1 on 2026-12-19; `AGENTS.md` and `README.md` now say so. Developer 1 also
decided that T1.1 to T1.5 do not wait for the Steam design: unresolved design decisions stay isolated
in `Config` data and are not built into those systems.

**Start gate**
1. Done: Developer 1 said Phase 1 may start (2026-12-19).
2. Q-01 is decided and T1.0 is Confirmed by both developers. It blocks T1.6 and T1.7 only, not T1.1 to T1.5 (see the T1.0 review notes).
3. Q-02 (match structure) and Q-03 (element selection) are decided before T1.6, T1.8 and T1.10. They do not block T1.1 to T1.5.

**Suggested order for Developer 1** (one branch and PR per task, `go/<feature>`)
1. T1.1 Combat core (`go/combat-core`). First PR; Lune tests for the rules; Studio S4 must still pass.
2. T1.2 Input and `seq` check. T1.3 light combo, T1.4 dash, T1.5 block, one after another because they share the same files.
3. Extend `Net/Contract.luau` with an ability slot and an aim direction in its own PR that both developers see, before T1.6.
4. T1.6 Fire and Water abilities from data, then T1.7 Steam, once T1.0 is Confirmed.

**For Developer 2, in parallel** (no `src/` changes): T1.0 revisions after the review notes, WP-A arena blockout (T1.9) once D-018 is met, and T1.8 HUD if Q-06 is confirmed.

**Before T1.10:** run the Studio checks a task adds (each task writes its own in `STUDIO_TEST_PLAN.md`), and have a human run S5 once the blockout exists.
