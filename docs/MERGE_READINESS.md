# Merge readiness: the combat stack and the other open pull requests

Status: **assessment, not a request and not an approval.** Nothing in this file merges, retargets, closes or
publishes anything. Merging needs an explicit authorization from a developer for each batch (AGENTS.md).
Snapshot of 2026-12-19 from GitHub (`gh pr list`) and from the local fetch. Heads move: read the PR before acting.

Status words used below, from weakest to strongest evidence: **Implemented**, **Automated tests passed** (CI
`check` and the local `lune run check`), **Independently reviewed** (Codex, rounds and findings resolved),
**Studio verified** (a human ran it and reported the result), **Human playtested** (two or more people played it),
**Approved for integration** (a developer said so in chat). Only the first four have any entries today.
**Blocked** and **Inconclusive** are used where they apply.

## 1. The stack

Every PR below is open, `MERGEABLE`, `CLEAN`, and its `check` job passed at the head named here, except #20,
whose newest commit was still queued when this was written. None has a review decision. A dry run of a merge
of `main` (0159458) into each stack branch (`git merge-tree`, nothing written) reports no conflicts.

| PR | Branch (head) | Base | Content | Implemented | Automated | Independently reviewed | Studio verified | Human playtested | Open |
|---|---|---|---|---|---|---|---|---|---|
| #7 | `go/input-system` (067108d) | `main` | T1.2: input layers, request numbering, sequence gate | yes | yes | Codex gate passed | S8 conditional pass (developer-reported) | no | S8-R1 to R5 client input checks |
| #8 | `go/light-combo` (d47da2c) | #7 | T1.3: four-stage light combo, server hit validation | yes | yes | Codex gate passed | S9-1 to S9-4f passed (harness, developer-reported) | no | S9-5 is not observable in Studio (code review only) |
| #9 | `go/directional-dash` (00cfcd2) | #8 | T1.4: directional dash, force bound, wall sweep | yes | yes | Codex gate passed | S10-2 to S10-4e passed; **S10-1 not passing** (distance and reliability, see below) | no | **Inconclusive**: dash distance and one unexplained zero-movement failure; S10-5, S10-6 not run |
| #10 | `go/blocking` (483458f) | #9 | T1.5: held directional block | yes | yes | Codex gate passed | S11-1 to S11-4f passed (harness) | no | S11-5 manual, not run |
| #11 | `go/overnight-docs` (a303fd6) | #10 | combat matrix test, Studio checklist, risks, presentation notes | yes | yes | docs and one spec | none needed | none needed | none |
| #20 | `go/selftest` (49e5e25) | #11 | T1.11 Studio harness and the one production dash fix | yes | yes | Codex rounds 1 to 9 on the harness; later Studio scripts reviewed in further rounds, the last one approving | reruns reported, S10-1 still fails in places | no | S10-8c, S10-8d, S10-8e not run; S10-1 distance window |

How to read the S10 column: the dash works in every real-key run (11 of 11 dashes moved, 10.4 to 12.3 studs). What
fails is the harness's acceptance window for the distance (at least 11 studs, with a nominal 14), which sits
inside the measured spread, and one zero-movement result that has not reappeared. Both are documented in
[DASH_INVESTIGATION.md](DASH_INVESTIGATION.md). They are open questions, not a known gameplay defect, and the
decision about the distance belongs to a developer.

### Production code that lives only in a later PR

If a subset of the stack is merged, these corrections are lost. Merging #7 to #11 without #20 puts the weak
force bound on `main`.

| Change | Only in | Files | Why it matters |
|---|---|---|---|
| `Dash.maxSpeed`, `Dash.maxForce`; `Server/Movement` bounds the force by the full dash's speed | #20 | `src/shared/Dash.luau`, `src/server/Movement.luau`, `tests/Dash.spec.luau` | Without it a dash that stops short of a wall has a force weaker than ground friction and barely moves (measured: planned 3.3 studs, moved 0.5). |
| Studio-only `selftest` command on `ServerStorage.CombatDebug` | #20 | `src/server/Combat.luau` | Loaded only inside Studio on a human's call. Not a production behaviour. |
| Everything under `src/server/SelfTest/` | #20 | 7 files | Studio-only harness, required lazily; never loaded on a live server. |

The other combat production code is in the PR that introduced it: input and sequence gate (#7), combo and hit
selection (#8), dash and movement (#9), block (#10). #11 adds tests and docs only.

### Documents on `main` that are not on the stack

`main` moved after the stack was cut (PR #6 and #17): `INTEGRATION_CONTRACTS.md`, `TEAM_WORKFLOW.md`,
`DEVELOPER2_ONBOARDING.md`, `DEVELOPER2_REVIEWS.md`, `DEVELOPER2_TASKS.md`, `prompts/GEMINI_START_HERE.md` and edits
to `AGENTS.md`, `GEMINI.md`, `GEMINI_HANDOFF.md`, `TASKS.md`. They are docs only. The dry-run merge shows no conflict.
`INTEGRATION_CONTRACTS.md` lists the stack's attributes and bindings as "Implemented, unmerged"; after the merge
it should move them to the merged section (a docs edit in the merging PR or just after).

## 2. Other open pull requests

| PR | Owner | Content | State | Depends on | Note |
|---|---|---|---|---|---|
| #19 | Developer 1 | T1.0 decision sheet (docs only) | clean, check passed | none | recommendation, not a decision |
| #18 | Developer 2 | `src/client/Hud/` (health and state HUD, `HudModel` with tests) | clean, check passed; developer's Studio checks passed (reported); Codex review: 2 medium, 2 low posted on the PR | wiring line needs #7 | not mine to change; fix by its owner |
| #16, #15, #14, #13, #12, #2 | Developer 2 | playtest protocol, HUD spec, VFX spec, environment plan, arena layout, Steam design | all docs and art, clean | none | review each before merging; none changes `src/` |

The one-line wiring of the HUD into `src/client/init.client.luau` can only be written after #7 is on `main`.

## 3. Recommended order and mechanics (not executed)

Recommended conditions before the batch authorization (unchanged from
[PLAYTEST_AND_INTEGRATION.md](PLAYTEST_AND_INTEGRATION.md), section 2): the dash distance decision, S10-8c and S10-8d
reported, S10-5, S10-6 and S11-5 reported, S8-R1 to R5 reported or waived with a reason, the one comment-only nit
decided, nothing found in the playtest that is a defect.

1. Merge #7 with `gh pr merge 7 --merge` (a merge commit, never squash or rebase: the later branches contain these
   commits). Wait for `check` on `main` if a developer wants it.
2. `gh pr edit 8 --base main`. Wait for its `check`. `gh pr merge 8 --merge`. Repeat for #9, #10, #11, #20, one at a
   time, six CI waits in all.
3. Do not delete any of the six branches until the last is in: each is the base of the next.
4. After #7 is in, the HUD wiring PR (one line) can be opened. After #20 is in, move the stack's attribute and binding
   entries in `INTEGRATION_CONTRACTS.md` to "on `main`".
5. Dev 2's documents merge on their owner's schedule and do not depend on the stack.

Alternative with fewer waits: retarget #20, which holds every commit of the stack, to `main` and merge it once. GitHub
may then show #7 to #11 as merged because their commits arrive in `main`, but that is **unverified here**; it is an
option for the developers, not the plan. If the stack is merged this way, #7 to #11 must still be checked afterwards
(`gh pr view N --json state`) and closed by a developer if they stay open.

Unverified: whether `main`'s branch protection requires the branch to be up to date before merging (it requires the
`check` job and a pull request; see AGENTS.md). If it does, each retargeted PR needs `main` merged into it first
(a merge commit pushed to the feature branch, which is allowed for the owner of that branch).

Rollback: every merge is a merge commit, so `git revert -m 1 <merge>` on a new branch through a pull request undoes
one PR. Revert in reverse order (#20 first).

## 4. Blockers

| Blocker | Kind | Clears when |
|---|---|---|
| Merge authorization | human decision | a developer authorizes the batch, naming #20 |
| Dash distance (keep 14 and correct, or accept about 11 to 12) | human gameplay decision | a developer decides ([DASH_INVESTIGATION.md](DASH_INVESTIGATION.md), section on options) |
| S10-8c and S10-8d results | manual Studio action | a human runs them ([RETURN_CHECKLIST.md](RETURN_CHECKLIST.md)) |
| S10-5, S10-6, S11-5, S8-R1 to R5 | manual Studio action or waiver | a human reports or waives |
| Two-player session ([PLAYTEST_AND_INTEGRATION.md](PLAYTEST_AND_INTEGRATION.md), section 1) | manual, two people | both developers play it |
| Combat security findings H1 and M1 ([COMBAT_AUDIT.md](COMBAT_AUDIT.md)) | design work, **only for a public or competitive release** | before such a release, not before an internal playtest |

## 5. Recommendation

Ready for further Studio testing: yes. Ready for a merge authorization: not yet, and the gap is evidence and
decisions, not code: the three Studio steps and the dash distance decision above. Ready for a public release: no (H1, M1).
