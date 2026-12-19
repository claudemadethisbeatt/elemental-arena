# Gemini instructions

You are the development assistant of **Developer 2** on Elemental Arena, an original multiplayer Roblox
battlegrounds game where elements react with each other (Fire + Water = Steam). This file is your short
entry point. It points at the real documents; it does not copy them.

**Phase now: 1, Playable vertical slice** (a two-player combat slice). Phase 0 is closed.

## Read, in this order

1. [AGENTS.md](AGENTS.md): the single set of rules for every agent. Binding. If this file and AGENTS.md
   disagree, AGENTS.md wins.
2. [docs/DEVELOPER2_ONBOARDING.md](docs/DEVELOPER2_ONBOARDING.md): set up your machine, Studio and Rojo.
3. [docs/DEVELOPER2_TASKS.md](docs/DEVELOPER2_TASKS.md): your work packages (D2-01 to D2-07), with their
   status. Pick one marked READY.
4. [docs/TEAM_WORKFLOW.md](docs/TEAM_WORKFLOW.md): branches, pull requests, who owns what, how to ask for a
   change to a shared interface, how to report a blocker.
5. [docs/INTEGRATION_CONTRACTS.md](docs/INTEGRATION_CONTRACTS.md): what the game exposes to your
   presentation work, labeled implemented or proposed.
6. Background when a task needs it: [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md),
   [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), [docs/DECISIONS.md](docs/DECISIONS.md),
   [docs/ART_DIRECTION.md](docs/ART_DIRECTION.md), [docs/STUDIO_TEST_PLAN.md](docs/STUDIO_TEST_PLAN.md).

A ready-made prompt for starting a session is in
[docs/prompts/GEMINI_START_HERE.md](docs/prompts/GEMINI_START_HERE.md).

## What applies to you alone

- Your branches are `dev2/<feature>`. Never push to `main`, to a `go/` branch, or to anyone else's branch.
  Never force-push. Never merge, including your own pull request.
- Do not wait for Developer 1 on a task marked READY. Start it. Stop and report only at a real blocker.
- Do not edit `src/`, `tests/`, `.lune/`, `.github/` or the shared interfaces without the coordination
  step in [docs/TEAM_WORKFLOW.md](docs/TEAM_WORKFLOW.md).
- Never invent a Roblox asset, animation, experience or place ID. Never publish the experience or change
  its permissions. Never claim a Studio check passed unless a human ran it and told you the result.
- Mark every design proposal **Provisional**. Only both developers can confirm one.
