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

Every PR below is open, `MERGEABLE`, `CLEAN`, and its `check` job passed at the head named here (#20: run
50538812763 on 694b53b; read 2026-12-19). None has a review decision. A dry run of a merge of `main` (0159458) into each
stack branch (`git merge-tree`, nothing written, repeated 2026-12-19) reports no conflicts.

| PR | Branch (head) | Base | Content | Implemented | Automated | Independently reviewed | Studio verified | Human playtested | Open |
|---|---|---|---|---|---|---|---|---|---|
| #7 | `go/input-system` (067108d) | `main` | T1.2: input layers, request numbering, sequence gate | yes | yes | Codex gate passed | S8 conditional pass (developer-reported) | no | S8-R1 to R5 client input checks |
| #8 | `go/light-combo` (d47da2c) | #7 | T1.3: four-stage light combo, server hit validation | yes | yes | Codex gate passed | S9-1 to S9-4f passed (harness, developer-reported) | no | S9-5 is not observable in Studio (code review only) |
| #9 | `go/directional-dash` (00cfcd2) | #8 | T1.4: directional dash, force bound, wall sweep | yes | yes | Codex gate passed | S10-2 to S10-4e passed; S10-1 judged against the old 11 to 17 window did not pass; DC-1 (agreed) moves the Studio window to 9 to 15 | no | final regression with the new window; one zero-movement observation, unexplained and not seen again in 37 dashes; S10-5, S10-6 not run |
| #10 | `go/blocking` (483458f) | #9 | T1.5: held directional block | yes | yes | Codex gate passed | S11-1 to S11-4f passed (harness) | no | S11-5 manual, not run |
| #11 | `go/overnight-docs` (a303fd6) | #10 | combat matrix test, Studio checklist, risks, presentation notes | yes | yes | docs and one spec | none needed | none needed | none |
| #20 | `go/selftest` (694b53b) | #11 | T1.11 Studio harness and the one production dash fix | yes | yes | Codex rounds 1 to 9 on the harness; later Studio scripts reviewed in further rounds, the last one approving | S10-8 to S10-8e run and reported (developer-reported); the full `selftest` on `7c19570`: INCOMPLETE, 185 passed, 0 failed, 2 inconclusive (S9-4f); the S9-4f rerun PASSED separately; S10-1 7 of 7 and S10-1v 4 of 4 under DC-1's 9 to 15 window (developer-reported 2026-12-19) | no | S11-5 (the recommended gate); the rest in the joint playtest |

How to read the S10 column: the dash moved the character in every run since the one zero-movement result: 15 of 15
real-key dashes, 10 of 10 through `CombatDebug`, 12 of 12 in S10-1v. The 22 client-owned dashes listed one by one delivered 10.0 to 12.6 studs (mean 11.6), not
the nominal 14, so the harness's lower bound of 11 sits inside the spread. Both are documented in
[DASH_INVESTIGATION.md](DASH_INVESTIGATION.md) (closed 2026-12-19; section 0 holds DC-1, provisional, agreed by both developers and implemented as a Studio-only change). They are
open questions, not a known gameplay defect, and the decision needs both developers.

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
| #18 | Developer 2 | `src/client/Hud/` (health and state HUD, `HudModel` with tests) | draft at `c6a8517`, clean, check passed; the four earlier review findings resolved; independent re-review: changes requested (1 medium, 1 low, not yet posted); Studio regression and mobile result developer-reported | wiring line needs #7 | not mine to change; Developer 2 answers the re-review before a human merges |
| #16, #15, #14, #13, #12, #2 | Developer 2 | playtest protocol, HUD spec, VFX spec, environment plan, arena layout, Steam design | all docs and art, clean | none | review each before merging; none changes `src/` |

The one-line wiring of the HUD into `src/client/init.client.luau` can only be written after #7 is on `main`.

## 3. Recommended order and mechanics (not executed)

**Merge hold (Developer 1, 2026-12-19).** No PR merges yet. #7 to #11 and #20 stay open until all of these are true, in
this order: (1) Developer 2 agrees to DC-1 (done, reported by Developer 1); (2) the approved Studio-only change is made (done) and reviewed by Codex, with
`lune run check`, `lune run build` and CI green on the exact final head; (3) the final regression
([PLAYTEST_AND_INTEGRATION.md](PLAYTEST_AND_INTEGRATION.md), section 1, including S8-R1 to R5 with their documented R1 and R2
adaptations; they are not waived) is completed and evaluated. Then the agent returns a concise pass/fail report and the
exact list of PRs ready to merge, and **waits for Developer 1's explicit authorization naming each PR**.
PR #18 stays unmerged until the failed-restart health-bar defect is fixed, its tests are strengthened, and the revised HUD
passes review (automated regression, the targeted Studio checks, and a focused Codex re-review). It does not depend
on the stack. The one comment-only nit is decided before the batch, and nothing found in the playtest may be a defect.

Exact sequence. Run it only after a developer has authorized each named PR in chat. For each PR `N` in the order 7, 8,
9, 10, 11, 20 (PowerShell, repository root):

```powershell
gh pr view N --json baseRefName,headRefOid,mergeable,mergeStateStatus
gh pr edit N --base main
gh pr checks N --watch
gh pr merge N --merge
gh pr view N --json state,mergeCommit
```

- Before the first merge, compare #20's `headRefOid` with the head the regression ran on (the heads of #7 to #11 are its
  ancestors); a different SHA is acceptable only if `git diff <regression head> <#20 head> -- src tests` is empty (a docs-only difference); any code difference means the regression is stale and runs again. The regression head is `7c19570`. `gh pr edit N --base main` is skipped for #7 (its base is already `main`); for the others it runs
  only after the previous PR shows `"state":"MERGED"`.
- `gh pr checks N --watch` must end with `check` passing. After it, the merge uses a merge commit, never squash or
  rebase: the later branches contain these commits.
- Stop at the first red check or `mergeable` other than `MERGEABLE` and report; do not continue down the stack.
- Do not delete any of the six branches until the last is in: each is the base of the next.
- After #7 is in, the HUD wiring PR (one line) can be opened. After #20 is in, move the stack's attribute and binding
  entries in `INTEGRATION_CONTRACTS.md` to "on `main`".
- Dev 2's documents merge on their owner's schedule and do not depend on the stack.

Alternative with fewer waits: retarget #20, which holds every commit of the stack, to `main` and merge it once. GitHub
may then show #7 to #11 as merged because their commits arrive in `main`, but that is **unverified here**; it is an
option for the developers, not the plan. If the stack is merged this way, #7 to #11 must still be checked afterwards
(`gh pr view N --json state`) and closed by a developer if they stay open.

Verified 2026-12-19 (`gh api`, read only): `main` requires a pull request and the `check` job; `strict` is false, so a
branch need not be up to date; 0 approving reviews; enforced for administrators; no linear-history rule, so merge
commits are allowed. A retargeted PR therefore needs no `main` merged into it first. Still unverified: how GitHub
labels #7 to #11 if #20 is merged alone.

Rollback: every merge is a merge commit, so `git revert -m 1 <merge>` on a new branch through a pull request undoes
one PR. Revert in reverse order (#20 first).

## 4. Blockers

No code blocker is known. Every gate left is a human decision or a manual check.

| Blocker | Kind | Clears when |
|---|---|---|
| Merge authorization naming #20 | human decision | a developer authorizes the batch |
| DC-1 ([DASH_INVESTIGATION.md](DASH_INVESTIGATION.md), section 0): agreed by both developers, provisional | the Studio-only threshold change is made; its Codex review, `check`, `build` and CI on the final head | the agent |
| A full `selftest` run on the head to be merged (about 10 min; the last full run was before the fixes) | manual Studio action | a human reports it |
| S10-5, S10-6, S11-5 (about 20 min; S11-5 needs two windows) and S8-R1 to R5 (reported done without Output) | manual Studio action (S8-R1 to R5 stay in the regression) | a human reports the Output |
| The two-player session ([PLAYTEST_AND_INTEGRATION.md](PLAYTEST_AND_INTEGRATION.md), section 1) | manual, two people | both developers play it; it is also the joint playtest |

### Private development playtest versus public release

| Item | Private playtest (the two developers, Studio or Team Create) | Public release or strangers |
|---|---|---|
| The combat stack | merged, or one branch both agree on | merged |
| H1: client-owned geometry in hit and dash validation ([COMBAT_AUDIT.md](COMBAT_AUDIT.md)) | accepted: trusted players | **required**: a tracked security remediation milestone |
| M1: the dash end check runs before the server sees the movement (measured, H2.5) | accepted | required, together with H1 (same cause: the client simulates its own character) |
| M2: a directly destroyed character leaves a stale combat entry | accepted; do not `Destroy()` characters | required |
| L1, L2: republishing every fighter, repeated death handling | accepted; L1 first, before cooldown attributes are added | required, with a measurement at 8 to 12 players |
| The zero-movement observation | watched in the playtest | needs an explanation or a long clean record |
| Input delay of one round trip (derived, not measured) | judged by feel on the real connection | measured under real latency |
| Publishing, monetization, any Roblox experience action | none | human decisions only |

## 5. Recommendation (updated 2026-12-19, after the full run)

**The stack, #7 to #11 and #20.** Automated: green (217 tests, build, CI `check` on the head). Independently reviewed: yes
(Codex gates, DC-1 focused review). Studio: the full harness on `7c19570` was INCOMPLETE with 0 failures and its two
inconclusive checks passed in a separate rerun (developer-reported); no zero-movement dash was reproduced and none is
explained. Human playtested: no. Known open items stay open and are listed in
[PLAYTEST_AND_INTEGRATION.md](PLAYTEST_AND_INTEGRATION.md) section 1a.

- **Ready for a merge authorization once S11-5 steps 1 to 3 pass** (the one real-key path with no real-key evidence), or
  now if Developer 1 accepts that risk and moves S11-5 into the joint playtest. The other manual checks are consolidated
  into the playtest (Recommended; the S8-R move needs Developer 1's yes).
- Merge order and commands: section 3. Nothing is merged; each PR needs a named authorization.
- Merging puts on `main`: the combo, the dash with its bounded force, the block, the input pipeline and a Studio-only
  harness. It does not put the 14-stud dash on `main` as a fact: the plan is 14 and about 12 is delivered (DC-1).
- **Not ready:** #18 (Developer 2's remediation, Studio checks and a focused re-review are outstanding), #19 (a decision sheet,
  docs only, ready when both developers have read it), a public release (H1, M1, M2 remain).

