# Elemental Arena

An original multiplayer Roblox battlegrounds game built with Luau and Rojo. Four classes fight with
fire, lightning, ice and light in a valley that answers them.

**Current phase: 1, Playable vertical slice** (a two-player combat slice). Phase 0 is closed with
documented exceptions. See [docs/DEVELOPMENT_ROADMAP.md](docs/DEVELOPMENT_ROADMAP.md) and
[docs/TASKS.md](docs/TASKS.md).

## Setup

1. Install Git, Roblox Studio and [Rokit](https://github.com/rojo-rbx/rokit#installation).
2. Clone and install the pinned tools:
   ```sh
   git clone https://github.com/claudemadethisbeatt/elemental-arena.git
   cd elemental-arena
   rokit install
   ```
3. Verify: `lune run check` (every line of the summary says `ok`) and `lune run build`.
4. Editor: VS Code with the recommended extensions it suggests (Luau LSP, StyLua, Selene, Rojo).
5. Studio: create the development place and connect Rojo with
   [docs/STUDIO_TEST_PLAN.md](docs/STUDIO_TEST_PLAN.md) S0-S1.

## Commands

| Task | Command |
|---|---|
| Live-sync code to Studio | `rojo serve` |
| Format check, lint, type check, unit tests | `lune run check` |
| Auto-format, then check | `lune run check --fix` |
| Unit tests only | `lune run test` |
| Build a place file with the valley baked in (`build/place.rbxl`) | `lune run build` |

CI runs the same checks and the build on every pull request and on pushes to `main`, with the unit tests in two parts side
by side. The job `check` passes only when all of them did.

## Structure

```
src/shared/   ReplicatedStorage.Shared                     pure rules, config, network contract
src/server/   ServerScriptService.Server                   authoritative server code
src/client/   StarterPlayer.StarterPlayerScripts.Client    input, camera, UI, presentation
tests/        Lune unit tests for src/shared
.lune/        check, test and build scripts
docs/         design, architecture, tasks, decisions, test plans, handoff
```

Rojo owns only those three folders. The map and everything else in the place stay in Studio and are
never overwritten by sync ([docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)).

## Collaboration

- Rules for humans and AI agents: [AGENTS.md](AGENTS.md) (`CLAUDE.md` and `GEMINI.md` point to it).
- Work on a feature branch (`go/<feature>` for Developer 1), open a pull request, get a review, and
  let a human merge. Never push to `main` directly.
- Tasks and owners: [docs/TASKS.md](docs/TASKS.md). Decisions: [docs/DECISIONS.md](docs/DECISIONS.md).
- Developer 2 starts at [docs/GEMINI_HANDOFF.md](docs/GEMINI_HANDOFF.md).

This repository is public: never commit credentials, tokens or place files.
