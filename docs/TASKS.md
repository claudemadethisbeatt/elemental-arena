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
| T0.1 | Repository foundation: toolchain pins, Rojo project, check/test/build scripts, CI, tests, agent files, docs | D1 | — | `lune run check` and `lune run build` pass locally and in CI; PR open | review (waiting for human review and merge) | passed (Codex, T0.2); CI passed |
| T0.2 | Independent review of T0.1 | Codex / H | T0.1 | Review completed; legitimate findings fixed or answered in the PR | done (2026-12-18: 4 Codex rounds; 14 + 3 findings fixed, Selene std drift accepted as a documented limit; final disposition approve) | passed |
| T0.3 | Create the Elemental Arena **development** experience and place (STUDIO_TEST_PLAN S0) | H | — | Experience exists in the agreed group or account; R15; max players set; IDs recorded in the PR or a private note, not invented | done 2026-12-18 (developer-reported: private, Max Players 12, R15). IDs are not in the repo; keep them in a private note | — |
| T0.4 | Connect Rojo to Studio and run S1-S3 (S6 recommended) | H | T0.1, T0.3 | S1-S3 results reported by a human; S6 too if run | done 2026-12-18 (developer-reported): S1-S3 and S6 passed; S1 was reported in aggregate, see Studio verification log | — |
| T0.5 | Two-player local server test S4 | H | T0.4 | S4 result reported | done 2026-12-18 (developer-reported, see Studio verification log) | — |
| T0.6 | Developer 2 setup: `rokit install`, `lune run check` passes on their machine | D2 | T0.1 | Developer 2 reports the result | todo. Not verified on Developer 2's machine. Their branch `dev2/steam-design` passes `lune run check` (30 tests) and `lune run build` in an isolated copy on Developer 1's machine (2026-12-19); that says nothing about their own toolchain, and no CI ran on it (no PR) | — |
| T0.7 | Confirm Developer 2's branch prefix and preferred responsibilities (Q-05, Q-06) | H | — | Prefix recorded in AGENTS.md; ownership table updated | doing: Q-05 decided (D-016); Q-06 proposed by Developer 1, awaiting Developer 2 (DECISIONS Q-06); ownership table not updated yet | — |
| T0.8 | Decide whether to enable branch protection on `main` (Q-07) | H | — | Decision recorded in DECISIONS.md | decided 2026-12-19 (D-017); not applied, a human must enable it or tell an agent to | — |
| T0.9 | Human sign-off of Phase 0 | H | T0.1-T0.6 | Recorded here with date | todo | — |

## Studio verification log

Every entry is what the developer reported from Roblox Studio on 2026-12-18 (Studio 0.751.0.7511598, Rojo
plugin and server 7.7.1). Agents cannot run Studio; "reported" means a human saw it. Nothing not listed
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

## Phase 0 sign-off checklist

State on 2026-12-18. T0.9 (human sign-off) is the last step; agents do not merge or sign off.

**Done, with evidence** (details in the Studio verification log above)
- [x] T0.1 foundation committed on `go/phase-0-foundation`; `lune run check` and `lune run build` pass locally and CI passes on every pushed commit so far.
- [x] T0.2 independent Codex review: 4 rounds, final disposition approve.
- [x] T0.3 dev experience (private, Max Players 12, R15).
- [x] T0.4 S1-S3 and S6. [x] T0.5 S4.
- [x] No place files, secrets or credentials tracked in Git.

**Audit on 2026-12-19:** CI passed on every commit pushed to the PR branch; no review comments or
requested changes on PR #1; Codex's four rounds are resolved; the PR is mergeable with no conflicts;
no place files, binaries or secrets are tracked; `main` has no protection yet (D-017).

**Remaining, all human decisions or actions**
- [ ] **Review PR #1** (a human reads the diff and CI; nothing is merged by an agent).
- [ ] **T0.6** Developer 2 runs `rokit install` and `lune run check` on their machine and reports the result. Not verified yet.
- [ ] **T0.7** Developer 2 confirms the Q-06 split (Q-05 is decided); then update the ownership table.
- [ ] **T0.8** Apply branch protection on `main` as in D-017 (decided, not applied).
- [ ] **Merge PR #1** (human), then **T0.9** record the sign-off date here. Developer 2's branch is based on this PR's branch: merge with a merge commit and nothing changes for them; with a squash they must rebase onto the new `main`.
- [ ] After the merge, an agent updates "Current phase" in `AGENTS.md` and `README.md` to Phase 1 only when a human says Phase 1 may start.

**Not required for Phase 0, but decided before or during Phase 1**
- Q-01 Steam's effect (see T1.0 review notes), Q-02 match structure, Q-03 element selection, Q-08 the early start for WP-C and WP-D.
- Developer 2 needs edit access to a place before WP-A can start (D-018). Keep a private note of the experience and place IDs; do not put them in the repo until code needs them.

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
| T1.1 | Server `Combat` core: per-player CombatState, death/respawn reset, cleanup on leave | D1 | T0.9 | Lune tests for rules; Studio S4 still passes | todo |
| T1.2 | Client input map and `ActionRequest` sending with `seq`; server `seq` replay check | D1 | T1.1 | Lune tests for seq rule; malformed requests dropped | todo |
| T1.3 | Light-attack combo with server hit validation | D1 | T1.2 | Phase 1 criterion 3; Studio test written | todo |
| T1.4 | Directional dash with bounded force and wall sweep (ARCHITECTURE §9) | D1 | T1.2 | Criterion 4; Studio test written | todo |
| T1.5 | Block | D1 | T1.3 | Criterion 5 | todo |
| T1.6 | One Fire and one Water ability from data | D1 | T1.0, T1.1 | Criteria 6-7 | todo |
| T1.7 | Steam reaction runtime with cap, ownership, cleanup | D1 | T1.0, T1.6 | Criterion 8 and 12 | todo |
| T1.8 | Minimal HUD from replicated state | D1 or D2 | T1.1 | Criterion 9; readable without color | todo |
| T1.9 | Arena blockout imported into the dev place (WP-A) | D2 | T0.3, T0.9 (or Q-08) | Spec in GEMINI_HANDOFF WP-A | todo |
| T1.10 | Two-player playtest and findings | H | T1.3-T1.9 | Notes recorded; go/no-go for Phase 2 | todo |
