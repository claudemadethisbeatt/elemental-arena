# AGENTS.md: shared development instructions

The single source of rules for every AI agent on this repository (Claude Code, Gemini, Codex) and a
summary for humans. `CLAUDE.md` and `GEMINI.md` only point here; Codex reads this file directly.
Change rules here, never in a tool-specific file. Agents do not share conversation history: if
something matters, it must be written in this repository.

## Project

**Elemental Arena** is an original multiplayer Roblox battlegrounds game. Four classes fight with
fire, lightning, ice and light, in a valley that answers them. (Fire + Water = Steam, the first plan, is retired: D-042.)

- Repository: <https://github.com/claudemadethisbeatt/elemental-arena> (public). Default branch: `main`.
- Current phase: **2, Combat identity, asset integration and gameplay refinement** (started by the project
  lead on 2026-12-20). Phase 1, Playable vertical slice, was authorized by Developer 1 on 2026-12-19. Phase 0 is
  closed with documented exceptions (TASKS, "Phase 0 closure"). See
  [docs/DEVELOPMENT_ROADMAP.md](docs/DEVELOPMENT_ROADMAP.md). Current tasks: [docs/TASKS.md](docs/TASKS.md).
- Do not start work from a later phase than the current one without human approval.
- Project Convergence (`anime-action-rpg`) is a separate, shelved project. Never modify its
  repository, files, experiences or assets, and never copy its IDs.

## Team and authority

| Who | Agents | Default focus (provisional) |
|---|---|---|
| Developer 1 | Claude Code (implementation), Codex (independent review) | Foundation, toolchain, networking, combat architecture, tests, CI |
| Developer 2 | Gemini (development assistance) | Arena, environment art, ability and VFX concepts, interface concepts, playtest prep |

ChatGPT is an external advisor and record keeper; it does not commit. **The two human developers have
final authority.** Agents propose; humans decide.

### Human approval required before

- Changing scope, the roadmap or a phase's acceptance criteria.
- Turning a PROVISIONAL design item (`docs/DECISIONS.md`) into a confirmed one.
- Adding a dependency, package manager or tool to `rokit.toml`.
- Anything touching external resources: publishing or configuring a Roblox experience, repository
  visibility, organization permissions, branch protection, secrets.
- Merging any pull request.
- Monetization of any kind.

Routine, reversible work inside an assigned task needs no approval.

## Commands (repo root)

| Purpose | Command |
|---|---|
| Install pinned tools | `rokit install` |
| Live-sync code into Studio | `rojo serve` |
| Format check, lint, type check, unit tests | `lune run check` |
| Auto-format, then check | `lune run check --fix` |
| Unit tests only | `lune run test` |
| Build a place file | `lune run build` |
| Rewrite the asset slot list and the audio audit after adding a sound | `lune run slots`, `lune run audio` |
| Regenerate the asset slot list | `lune run slots` |

**CI runs what `lune run check` and `lune run build` run, with the tests in two parts side by side (D-053). Run both
before you call a change done**, and report
the results truthfully. What cannot run outside Studio (multiplayer, physics, animation, UI) must be
listed for a human in the pull request, pointing at [docs/STUDIO_TEST_PLAN.md](docs/STUDIO_TEST_PLAN.md).

## Repository map

```
src/shared/  -> ReplicatedStorage.Shared          pure, used by both sides, testable in Lune
  Config/                                         data only: elements, abilities, tunables
  Net/                                            network contract, payload checks, rate limiter
  CombatState.luau, Fighter.luau...               pure gameplay rules
src/server/  -> ServerScriptService.Server        authoritative logic; never replicated to clients
src/client/  -> StarterPlayer.StarterPlayerScripts.Client   input, camera, UI, presentation
tests/       Lune unit tests (*.spec.luau) for src/shared
.lune/       Lune task scripts (check, test, build)
docs/        design, architecture, tasks, decisions, test plans, handoffs
```

Everything else in the place (Workspace, Lighting, StarterGui, ServerStorage, SoundService...) is
**Studio-owned**: Rojo never touches it, but for the few properties named in `default.project.json`. Details: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Architecture rules

1. **Server authoritative.** The server decides health, damage, combat state, ability availability,
   cooldowns, resources, hits, match outcomes, rewards and progression. Clients send
   *intent* only. Never trust a client-reported hit, damage, position claim or cooldown.
2. **Every remote is declared in `src/shared/Net/Contract.luau`** (client-to-server ones with a
   validator and a rate limit) and **created only by `src/server/Network.luau`**. No other code
   creates RemoteEvents or RemoteFunctions.
3. **Pure rules, thin adapters.** Gameplay rules are pure Luau in `src/shared` (no `game`,
   `workspace` or `Instance` at require time; `tests/SharedPurity.spec.luau` enforces it). Roblox-facing
   code in `src/server` and `src/client` wraps them.
4. **Data over code.** Elements, classes and abilities are data in `src/shared/Config`. Adding an
   element must not require rewriting the combat system.
5. **One owner per concern.** One combat system, one camera owner, one HUD. No competing systems.
6. **No frameworks.** Plain ModuleScripts and `require`. Add structure only when two real uses need it.
7. **No speculative code.** No empty modules, no unused options, nothing "for later". What nobody uses is deleted
   (`tests/DeadCode.spec.luau` finds most of it); git keeps the history.

## Coding standards

- `--!strict` at the top of every Luau file. Types on public functions. `export type` for shared shapes.
- Files and modules: `PascalCase.luau`, one module per file, the module table named like the file.
  Entry points are `init.server.luau` / `init.client.luau`.
- Requires: inside `src/shared`, use relative string requires (`require("./Config/Elements")`) so the
  module also loads in Lune. From server/client, require shared code by instance path
  (`require(ReplicatedStorage.Shared.Net.Contract)`). No circular requires.
- Config tables are frozen with `table.freeze`.
- Errors: `assert(condition, message)` for programmer errors (always with a message). Untrusted
  input never errors: validators return `false` and the request is dropped.
- Cleanup: every connection, instance, thread and table entry tied to a player or effect has an
  owner that removes it on end, death or `PlayerRemoving`. Prefer events over per-frame loops.
- Comments explain *why*, not what. Mark known limits as `-- shortcut: <limit>, <when to upgrade>`.
- StyLua formats (tabs, 100 columns). Selene lints. Fix both rather than suppressing.

## Testing

- Pure modules in `src/shared` get Lune tests in `tests/<Module>.spec.luau`. A spec returns
  `{ [testName]: () -> () }` and uses `tests/TestKit.luau`.
- Test real behavior: valid and invalid inputs, edge cases, malformed payloads, illegal transitions.
  No tests for code that does not exist; no assertions that cannot fail.
- Roblox engine behavior (replication, physics, animation, UI) is verified manually in Studio with
  [docs/STUDIO_TEST_PLAN.md](docs/STUDIO_TEST_PLAN.md). Never claim a Studio test passed unless a human
  ran it and reported the result.

## Multiplayer and security

- Multiplayer first: design every feature for 2-12 players from the start (target 8-12,
  provisional, unmeasured).
- Validate every client payload for type, range, unknown keys, NaN and infinity; then validate it
  against the player's server state (alive, current combat state, cooldown, distance).
- Expect repeated, reordered, malformed and spammed requests, and players leaving mid-action.
- This repository is **public**. Never commit credentials, API keys, tokens, cookies, `.env` files,
  place files or personal machine details. Never ask a developer for credentials.

## Assets

- Original assets only. Never copy assets, animations, characters or code from other games, and never
  insert untrusted Toolbox models.
- **Never invent Roblox asset, animation, experience, universe or place IDs.** An ID enters `Config`
  only after a human uploaded the asset and reported the ID.
- Editable sources (`.blend`, project files) go under `art/` when they exist, with exports next to
  them. Large binaries need a human decision first (Git LFS is not set up).
- Place files (`*.rbxl`) are never committed. Maps live in the Studio development place.

## Git workflow

- `main` holds reviewed code only. **Never push to `main`, never force-push, never rewrite shared
  history, never merge your own pull request.**
- Branches: `go/<feature>` for Developer 1, `dev2/<feature>` for Developer 2 (DECISIONS D-016).
- GitHub enforces on `main`: changes arrive by pull request and the `check` CI job must pass, for
  administrators too (DECISIONS D-017). No reviewer approval is required by GitHub; the review rules
  below still apply.
- One task per branch. Small commits with clear messages saying why.
- Before editing a file another developer owns (TASKS "Ownership"), coordinate in the task or PR.
  Shared interfaces (`src/shared/Net/Contract.luau`, `src/shared/CombatState.luau`, `Config` schemas)
  change only through a pull request both developers can see.

### Routine GitHub operations (authorized)

The development agent working for a human developer may do these without asking each time. They are
routine and reversible:

- Create feature branches (own prefix only) and inspect repository, branch and PR status.
- Make coherent commits and push the developer's own feature branches.
- Open pull requests and update their descriptions.
- Monitor CI, read failure logs, and fix the root cause with the smallest correct change. Then run
  `lune run check` and `lune run build` locally, commit, push, and watch the new run.
- Address review findings and check for merge conflicts.
- Report whether a pull request is ready for a human to merge.

Rules for these operations:

- **Never make CI pass by weakening it.** No disabling or skipping checks or tests, no loosening lint
  or type rules, no `continue-on-error`. If a real fix is not possible, stop and report the blocker.
- If a CI fix materially changes reviewed code, request a new independent review.
- Before pushing, `git fetch` and check the branch. Never overwrite another developer's commits. Never
  push to, rebase or reset another developer's branch, and never delete it.
- Before starting work that touches files on another developer's open branch or PR, read that PR
  and coordinate there.

**Not authorized without explicit human approval:** merging any pull request; pushing to `main`;
force-pushing or rewriting shared history; deleting another developer's branches; changing repository
visibility, organization permissions, branch protection or other security settings; managing secrets;
publishing or configuring Roblox experiences.

### Pull requests

One PR per substantial milestone or task, kept focused and reviewable. Do not open a PR for every
trivial file change; bundle small related fixes. Every PR description contains:

1. **Objective** and task ID.
2. **Implementation summary.**
3. **Architectural decisions** involved (DECISIONS.md IDs and status).
4. **Automated verification:** `lune run check` and `lune run build` results, and CI status.
5. **Independent review status** (who, rounds, findings, disposition), where applicable.
6. **Outstanding manual tests** (STUDIO_TEST_PLAN IDs a human must run).
7. **Known limitations.**
8. **Dependencies** on other pull requests, or "None".

CI must pass before a human merges.

## Review

- Every pull request gets an independent review before a human merges it: Codex for Developer 1's
  work; the other developer (or their agent) where practical.
- A review is "passed" only if it completed and its findings were resolved. Say so if it was
  interrupted, unavailable or partial.

## Documentation

Keep it short and current. When you change behavior, update the doc that describes it in the same PR:

| Topic | File |
|---|---|
| Vision, mechanics, prototype scope | [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md) |
| Code structure, authority, network, Rojo | [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) |
| Tasks, owners, acceptance, status | [docs/TASKS.md](docs/TASKS.md) |
| Decisions and their status | [docs/DECISIONS.md](docs/DECISIONS.md) |
| Visual direction | [docs/ART_DIRECTION.md](docs/ART_DIRECTION.md) |
| Phases and exit criteria | [docs/DEVELOPMENT_ROADMAP.md](docs/DEVELOPMENT_ROADMAP.md) |
| Manual Studio checks | [docs/STUDIO_TEST_PLAN.md](docs/STUDIO_TEST_PLAN.md) |
| Generated lists: asset slots, every sound and where it plays | [docs/ASSET_SLOTS.md](docs/ASSET_SLOTS.md), [docs/AUDIO_AUDIT.md](docs/AUDIO_AUDIT.md) |
| Developer 2 entry point and orientation | [GEMINI.md](GEMINI.md), [docs/GEMINI_HANDOFF.md](docs/GEMINI_HANDOFF.md) |
| Developer 2 setup, work packages, workflow, contracts | [docs/DEVELOPER2_ONBOARDING.md](docs/DEVELOPER2_ONBOARDING.md), [docs/DEVELOPER2_TASKS.md](docs/DEVELOPER2_TASKS.md), [docs/TEAM_WORKFLOW.md](docs/TEAM_WORKFLOW.md), [docs/INTEGRATION_CONTRACTS.md](docs/INTEGRATION_CONTRACTS.md) |
| HUD mockup read element by element: data sources, gaps, questions (Proposed) | [docs/HUD_DESIGN_DETAIL.md](docs/HUD_DESIGN_DETAIL.md) |
| Phase 2 closure: PR map and integration order, animator evaluation, Phase 3 plan and asset status (Proposed) | [docs/PHASE3_PLAN.md](docs/PHASE3_PLAN.md) |
| Phase 3 design proposals (styles, clashes, forms, movement, identity) and the Developer 2 integration brief (Proposed) | [docs/PHASE3_COMBAT_IDENTITY.md](docs/PHASE3_COMBAT_IDENTITY.md), [docs/DEVELOPER2_INTEGRATION_BRIEF.md](docs/DEVELOPER2_INTEGRATION_BRIEF.md) |
| Paste-ready Gemini session prompt | [docs/prompts/GEMINI_START_HERE.md](docs/prompts/GEMINI_START_HERE.md) |
| Combat numbers (lookup) and the combat design review | [docs/COMBAT_BALANCE.md](docs/COMBAT_BALANCE.md), [docs/COMBAT_DESIGN_REVIEW.md](docs/COMBAT_DESIGN_REVIEW.md) |
| Inferno Brawler handoff, sprint handoff and animation brief for Developer 2 | [docs/INFERNO_BRAWLER_HANDOFF.md](docs/INFERNO_BRAWLER_HANDOFF.md), [docs/DEVELOPER2_SPRINT_HANDOFF.md](docs/DEVELOPER2_SPRINT_HANDOFF.md), [docs/INFERNO_BRAWLER_ANIMATION_BRIEF.md](docs/INFERNO_BRAWLER_ANIMATION_BRIEF.md) |
| Future styles, Awakening, interactions, game direction (all Proposed) | [docs/FIGHTING_STYLES.md](docs/FIGHTING_STYLES.md), [docs/AWAKENING_AND_INTERACTIONS.md](docs/AWAKENING_AND_INTERACTIONS.md), [docs/GAME_DIRECTION.md](docs/GAME_DIRECTION.md) |
| Next plan: device-aware HUD, Developer 2 sync, reanimation, flames, combat feel, arenas (Proposed, D-028) | [docs/NEXT_PLAN.md](docs/NEXT_PLAN.md) |
| Phase 2: Developer 2 handoff, technical notes, animation and asset integration | [docs/DEVELOPER2_PHASE2_HANDOFF.md](docs/DEVELOPER2_PHASE2_HANDOFF.md), [docs/PHASE2_TECHNICAL_NOTES.md](docs/PHASE2_TECHNICAL_NOTES.md), [docs/ANIMATION_INTEGRATION.md](docs/ANIMATION_INTEGRATION.md), [docs/ASSET_PIPELINE.md](docs/ASSET_PIPELINE.md) |
| Phase 2.6: Inferno Brawler redesign (Strike shape, Awakened forms, Developer 2 timings) (Proposed) | [docs/PHASE2_6_INFERNO_REDESIGN.md](docs/PHASE2_6_INFERNO_REDESIGN.md) |
| Animation, sound and effect slots that wait for an uploaded asset (generated) | [docs/ASSET_SLOTS.md](docs/ASSET_SLOTS.md) |
| Phase 2.5: style profile and the Developer 2 asset inventory (animations, sounds, meshes, stand-ins) | [docs/PHASE2_5_ASSET_INVENTORY.md](docs/PHASE2_5_ASSET_INVENTORY.md) |

Never present an agent proposal as a confirmed human decision. Label status explicitly.
