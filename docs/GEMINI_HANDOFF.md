# Developer 2 / Gemini handoff

You can start from this file alone; you do not need any other agent's conversation history.

## Project

Elemental Arena: an original multiplayer Roblox battlegrounds game where elements react with each
other (Fire + Water = Steam). Vision: [GAME_DESIGN.md](GAME_DESIGN.md). Rules for every agent:
[../AGENTS.md](../AGENTS.md) (read it first).

- Repository: <https://github.com/claudemadethisbeatt/elemental-arena> (public)
- Current milestone: **Phase 0, Foundation** (finishing). Next: **Phase 1, vertical slice**
  ([DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md)).

## Setup

1. Install Git, [Rokit](https://github.com/rojo-rbx/rokit#installation) and Roblox Studio.
2. `git clone https://github.com/claudemadethisbeatt/elemental-arena.git && cd elemental-arena`
3. `rokit install` (Rojo, Lune, StyLua, Selene, luau-lsp at pinned versions)
4. `lune run check` then `lune run build`: both must end without errors. Report the result (T0.6).
5. Studio connection: [STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md) S1.

## Current architecture (short)

- Code lives in `src/` and syncs into Studio with Rojo. Server decides everything about gameplay;
  clients send intent. [ARCHITECTURE.md](ARCHITECTURE.md).
- **Studio-owned**: Workspace (the map), Lighting, StarterGui, and everything outside the three code
  folders. Your map work happens there and is never in Git.
- **Git-owned**: `ReplicatedStorage.Shared`, `ServerScriptService.Server`,
  `StarterPlayer.StarterPlayerScripts.Client`. Anything you change there in Studio is overwritten.

## Files owned by another developer (do not edit without coordinating in a PR or task)

`src/**`, `tests/**`, `.lune/**`, `.github/**`, `rokit.toml`, `default.project.json`, `selene.toml`,
`stylua.toml`, and especially the shared interfaces `src/shared/Net/Contract.luau`,
`src/shared/CombatState.luau` and `src/shared/Config/*`. These belong to Developer 1 for now. This is
coordination, not a wall: propose changes in a PR.

## Your work packages (provisional until you confirm, Q-06)

None of these overlap with Developer 1's implementation tasks.

### WP-A: The Confluence blockout (T1.9)

Starts after Phase 0 sign-off (T0.9). Developer 1 approved an early start on conditions (D-018): you
accept this spec as the constraint list, you work on a `dev2/` branch, and you have edit access to a
place (ask Developer 1). WP-B can start now; WP-C and WP-D can start now only if Q-08 approves it.

Build in the **development place** (Workspace), not in Git.

- Folder `Workspace.Arena` containing everything; anchored parts only; plain materials.
- Central flat area about 120 x 120 studs; two elevated platforms 6-10 studs high with ramps; two
  decorative water channels on opposite edges (shallow, cosmetic); two monuments (Fire, Water) as
  landmarks.
- `Workspace.Arena.Spawns`: 2-4 `SpawnLocation`s, opposite sides, at least 60 studs apart, Neutral on.
- `Workspace.Arena.ReactiveProps`: 2-3 anchored parts tagged `ReactiveProp` (CollectionService tag),
  no scripts.
- Invisible boundary walls (CanCollide on, Transparency 1) and a kill plane (part below the map) named
  `KillPlane`.
- No free Toolbox models. Original parts only.
- Acceptance: S4 passes with the map; S5 passes (Rojo never lists Workspace); two players can walk
  every route without getting stuck; a top-down screenshot and a short note are added to the PR or task.

### WP-B: Steam and first-ability design draft (feeds T1.0)

A pull request that edits `docs/GAME_DESIGN.md` only:

- Steam's gameplay effect with concrete numbers: radius, duration, what it does to players inside,
  how it interacts with the arena, and what limits it (max active, refresh vs stack).
- Which Fire ability and which Water ability go first, each with: input, cast time, cooldown, range,
  damage, what it leaves behind that can react.
- Mark everything **Provisional** until both developers confirm.

### WP-C: Visual and interface concepts

`docs/` sketches or written specs (images under `art/concepts/` once agreed): Fire and Water ability
VFX concepts following [ART_DIRECTION.md](ART_DIRECTION.md); minimal HUD layout (health, element,
ability cooldown, hit feedback) for desktop and mobile, readable without color.

### WP-D: Playtest preparation

A short playtest script and feedback form for T1.10 (what to try, what to ask) in
`docs/PLAYTEST.md`.

## Branches and pull requests

- Your branch prefix is `dev2/<feature>` (D-016, confirmed by Developer 1; say so if you want another).
- Never push to `main`, never force-push, never merge your own PR.
- One work package per branch. PR description: task ID, what and why, the results of
  `lune run check` and `lune run build` (always, even for docs-only PRs), the Studio checks you ran
  with their results, and the Studio checks still outstanding.

## Testing requirements

- Docs-only PRs: CI still runs; it must pass.
- Studio work: say exactly which STUDIO_TEST_PLAN checks you ran and what happened. Never report a
  check you did not run.

## Unresolved questions

Q-01 Steam effect, Q-02 match structure, Q-03 element selection,
Q-06 your preferred responsibilities, with Developer 1's proposed split awaiting your confirmation ([DECISIONS.md](DECISIONS.md), "Open questions").

## Prompt to paste into Gemini

```text
You are a development assistant for Elemental Arena, an original multiplayer Roblox battlegrounds
game. Repository: https://github.com/claudemadethisbeatt/elemental-arena (public).

Before doing anything, read these files from the repository in this order: AGENTS.md (the rules
every agent must follow), docs/GEMINI_HANDOFF.md (my work packages and what I own),
docs/GAME_DESIGN.md, docs/ARCHITECTURE.md, docs/TASKS.md and docs/DECISIONS.md.

I am Developer 2. My work packages are WP-A to WP-D in docs/GEMINI_HANDOFF.md. Help me with one
work package at a time. Rules: do not edit files owned by Developer 1 (listed in the handoff) without
telling me to coordinate first; never invent Roblox asset or experience IDs; never claim a Studio
test passed unless I ran it and told you the result; mark design proposals as Provisional; work on a
branch named dev2/<feature> and prepare a pull request for review; never push to main or merge.

Start by summarizing the project, my work packages and the open questions, then ask which work
package I want to begin.
```
