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
| T0.1 | Repository foundation: toolchain pins, Rojo project, check/test/build scripts, CI, tests, agent files, docs | D1 | — | `lune run check` and `lune run build` pass locally and in CI; PR open | review | passed (Codex, T0.2); CI pending |
| T0.2 | Independent review of T0.1 | Codex / H | T0.1 | Review completed; legitimate findings fixed or answered in the PR | done (2026-12-18: 4 Codex rounds; 14 + 3 findings fixed, Selene std drift accepted as a documented limit; final disposition approve) | passed |
| T0.3 | Create the Elemental Arena **development** experience and place (STUDIO_TEST_PLAN S0) | H | — | Experience exists in the agreed group or account; R15; max players set; IDs recorded in the PR or a private note, not invented | doing: created and R15 confirmed (see Studio verification log); max players and private status not reported | — |
| T0.4 | Connect Rojo to Studio and run S1-S3 (S6 recommended) | H | T0.1, T0.3 | S1-S3 results reported by a human; S6 too if run | done 2026-12-18 (developer-reported): S1-S3 and S6 passed; S1 was reported in aggregate, see Studio verification log | — |
| T0.5 | Two-player local server test S4 | H | T0.4 | S4 result reported | done 2026-12-18 (developer-reported, see Studio verification log) | — |
| T0.6 | Developer 2 setup: `rokit install`, `lune run check` passes on their machine | D2 | T0.1 | Developer 2 reports the result | todo | — |
| T0.7 | Confirm Developer 2's branch prefix and preferred responsibilities (Q-05, Q-06) | H | — | Prefix recorded in AGENTS.md; ownership table updated | todo | — |
| T0.8 | Decide whether to enable branch protection on `main` (Q-07) | H | — | Decision recorded in DECISIONS.md | todo | — |
| T0.9 | Human sign-off of Phase 0 | H | T0.1-T0.6 | Recorded here with date | todo | — |

## Studio verification log

Every entry is what the developer reported from Roblox Studio on 2026-12-18 (Studio 0.751.0.7511598, Rojo
plugin and server 7.7.1). Agents cannot run Studio; "reported" means a human saw it. Nothing not listed
here has been run. Studio's own local log was read as corroboration where noted.

| Check | Result | Reported evidence | Not reported |
|---|---|---|---|
| S0 create dev experience | Reported done | Place saved as `dev.rbxl` in a backup folder outside the repo; Studio opened it. R15 confirmed by S4 pre-check below | Max Players value, that the experience is private, exact experience name |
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

## Phase 1: Vertical slice (implementation sequence, not started)

Do not start before T0.9, except T1.0 and WP-B (design documents). Starting WP-C and WP-D (also
documents only) before T0.9 is an agent proposal awaiting human approval. WP-A (T1.9) builds in
Studio, so it waits for T0.9 unless both humans approve an early start. All three: Q-08.

| ID | Task | Owner | Depends on | Acceptance (summary) | Status |
|---|---|---|---|---|---|
| T1.0 | Specify Steam's gameplay effect; pick the one Fire and one Water ability for Phase 1, with numbers (damage, cooldown, range, duration) | H (D2 drafts) | — | Spec in GAME_DESIGN.md, marked Confirmed by both developers | todo |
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
