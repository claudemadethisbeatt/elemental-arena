# Developer 2 / Gemini handoff

A short orientation. The detail lives in the documents it links to, so read those for anything you act on.
You can start from [GEMINI.md](../GEMINI.md) and this file; you do not need any other agent's
conversation history.

## The game

Elemental Arena is an original multiplayer Roblox battlegrounds game. Players fight with elemental
abilities, and abilities of different elements react with each other. The first reaction is
Fire + Water = Steam. Vision and mechanics: [GAME_DESIGN.md](GAME_DESIGN.md). Visual direction:
[ART_DIRECTION.md](ART_DIRECTION.md).

- Repository: <https://github.com/claudemadethisbeatt/elemental-arena> (public). Default branch `main`.
- Current phase: **1, Playable vertical slice**. Criteria: [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md).
  Task list and status: [TASKS.md](TASKS.md).
- Rules for every agent: [../AGENTS.md](../AGENTS.md).

## How the code and the map are split

- Code lives in `src/` and reaches Studio through Rojo. The server decides everything about gameplay;
  clients only send intent and show results. See [ARCHITECTURE.md](ARCHITECTURE.md).
- **Git-owned (Rojo overwrites it in Studio):** `ReplicatedStorage.Shared`, `ServerScriptService.Server`,
  `StarterPlayer.StarterPlayerScripts.Client`.
- **Studio-owned (Rojo never touches it, and it is never in Git):** Workspace (the map), Lighting,
  StarterGui, SoundService and the rest of the place. Your map work lives there.

## Where to go next

| You want to | Read |
|---|---|
| Set up your machine, Studio and Rojo | [DEVELOPER2_ONBOARDING.md](DEVELOPER2_ONBOARDING.md) |
| Know what you can work on now | [DEVELOPER2_TASKS.md](DEVELOPER2_TASKS.md) |
| Branch, open a pull request, ask for an interface change, report a blocker | [TEAM_WORKFLOW.md](TEAM_WORKFLOW.md) |
| Know what the game exposes to your HUD or effects | [INTEGRATION_CONTRACTS.md](INTEGRATION_CONTRACTS.md) |
| Start a Gemini session | [prompts/GEMINI_START_HERE.md](prompts/GEMINI_START_HERE.md) |
| Run or read a Studio check | [STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md) |

## Old names

Earlier drafts called your packages WP-A to WP-D. They are now D2-01 to D2-07 in
[DEVELOPER2_TASKS.md](DEVELOPER2_TASKS.md): WP-A became D2-02, WP-B became D2-01, WP-C became D2-04 and
D2-05, WP-D became D2-07.

## Open questions that affect you

Q-01 Steam's effect (your D2-01 feeds it), Q-02 match structure, Q-03 element selection, Q-06 your
responsibilities (Developer 1 proposed a split; it is not final until you agree). See
[DECISIONS.md](DECISIONS.md), "Open questions".
