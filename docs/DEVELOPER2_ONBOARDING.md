# Developer 2 onboarding

Goal: from a fresh machine to your first pull request without anyone explaining the project to you.
Everything here is checked against the repository; where something cannot be known from the repository
(Roblox Studio menus, permissions), the text says so.

## 1. What you need

| Tool | Why | Required |
|---|---|---|
| Git | clone, branch, push | yes |
| [Rokit](https://github.com/rojo-rbx/rokit#installation) | installs the pinned tools below | yes |
| Roblox Studio | the map, effects, interface and every manual test | yes |
| A code editor (VS Code suggested; the repo has recommended extensions) | edit docs and Luau | yes |
| GitHub CLI (`gh`) | open pull requests from the terminal | optional |
| Blender | original animation and model workflow (D2-06) | optional; never assume it is installed |

`rokit install` installs, at pinned versions, Rojo 7.7.1 (syncs code into Studio), Lune 0.11.1 (runs the
checks and tests), StyLua (formatter), Selene (linter) and luau-lsp (type checker). Versions are in
`rokit.toml`; do not change them without Developer 1 (a new tool needs human approval).

## 2. Setup

```powershell
git clone https://github.com/claudemadethisbeatt/elemental-arena.git
cd elemental-arena
rokit install
lune run check
lune run build
```

`lune run check` must end with `format ok`, `lint ok`, `types ok`, `tests ok`. `lune run build` must end with
`Built project to place.rbxl`. The built place file is ignored by Git; never commit it. If either command
fails on a clean checkout of `main`, that is a blocker: report it (see [TEAM_WORKFLOW.md](TEAM_WORKFLOW.md),
"Reporting a blocker") instead of working around it.

Install the Rojo Studio plugin once: `rojo plugin install`.

## 3. First-day checklist

- [ ] The commands in section 2 pass on `main`. Note the output; Developer 1 asked for it once (T0.6, see
      [TASKS.md](TASKS.md)).
- [ ] Read [../AGENTS.md](../AGENTS.md) completely, then [GEMINI_HANDOFF.md](GEMINI_HANDOFF.md).
- [ ] Open [DEVELOPER2_TASKS.md](DEVELOPER2_TASKS.md) and pick a package marked READY.
- [ ] Decide how you will get a Studio place to work in (section 6). You can do documentation and design
      packages without one.
- [ ] Create your branch from an up-to-date `main`: `git switch main`, `git pull`, `git switch -c dev2/<feature>`.

## 4. The repository in one screen

```
src/shared/   code both sides use; pure rules and data (Config/)         Developer 1 owns, coordinate
src/server/   authoritative gameplay                                     Developer 1 owns, coordinate
src/client/   input, camera, interface, presentation                     see Q-06 in DECISIONS.md
tests/        Lune unit tests for src/shared                              Developer 1 owns
docs/         design, architecture, tasks, decisions, test plans          shared; see TEAM_WORKFLOW.md
art/          editable art sources and exports (created when needed)      yours
.lune/ .github/ rokit.toml default.project.json                           Developer 1 owns
```

Authority rules that matter to your work: the server owns health, damage, cooldowns, state and hits. Your
interface and effects only read what the server publishes, and never decide an outcome
([ARCHITECTURE.md](ARCHITECTURE.md) section 4).

## 5. Rojo: connecting Studio to the code

1. In the repository folder run `rojo serve`. It prints the project name and a port (default 34872).
   The name must be `elemental-arena`.
2. In Studio open your place, open the Rojo plugin, **Connect**, and look at the list of changes before
   accepting. It must list only `ReplicatedStorage.Shared`, `ServerScriptService.Server` and
   `StarterPlayer.StarterPlayerScripts.Client` contents. If it lists anything else (a different project's
   files, or Workspace), **do not accept**: you are connected to the wrong server. Disconnect.
3. If the port is busy because another Rojo server is running (another project on the same machine),
   start yours on another port: `rojo serve --port 34880`, and enter that port in the plugin.
4. Anything you change inside those three folders in Studio is overwritten by the next sync. Edit code in
   the repository, never in Studio.
5. Rojo never touches Workspace, Lighting, StarterGui or anything else. That is why the map is yours.

## 6. Roblox Studio: working without overwriting each other

**Ownership.** Developer 1 owns the private development experience. Each Studio session works on one
copy of the place. Two people saving the same place file overwrite each other, so never share a `.rbxl` by
copying it back and forth, and never commit one (AGENTS.md: place files are never committed).

You have two safe options. Use A until Developer 1 has done the owner steps for B.

**Option A: your own copy (works today, needs nothing from Developer 1).**

1. In Studio create a new place from the Baseplate template. Save it **outside the repository**, for
   example `C:\Users\<you>\Documents\Elemental-Arena-places\dev2.rbxl`. Keep local backups of it.
2. Connect Rojo to it (section 5) so the game code is present when you press Play.
3. Build in `Workspace.Arena` (D2-02) or in a separate `Workspace.Prototypes` folder (effects, interface).
4. To hand work over, give Developer 1 a short note and screenshots in your pull request, and, when the
   map is ready, export it: select `Workspace.Arena`, right-click, **Save to File**, which writes a small
   `.rbxm`. Do not commit it. Developer 1 decides how it enters the shared place (large binaries need a
   human decision; there is no Git LFS yet).

**Option B: Team Create in the shared development place (needs Developer 1 to act once).**
Owner steps, to be done by Developer 1 in Studio. The menu names may differ slightly between Studio
versions; if one does not match, use the nearest equivalent and tell Developer 2:

1. Open the development place. Home tab, **Game Settings**, **Permissions** (also called Collaborators):
   add Developer 2's Roblox username with **Edit** permission. Do not make the experience public.
2. Home tab, **Team Create**, turn it on, then use **Invite** if Developer 2 does not see the place.
3. Developer 2 then opens it from Studio: **File > Open from Roblox** (or **Team Create** list).

Rules for B:

- **Only the owner runs Rojo against the shared place.** Rojo writes scripts into the shared place, and two
  people syncing different branches would overwrite each other live. Developer 2 edits Workspace,
  Lighting and StarterGui only, and does not connect Rojo to the shared place.
- Everything in Team Create is saved to the cloud place, so Developer 1 also exports a local backup before
  and after a big session.
- **Nobody publishes.** Do not use **Publish to Roblox** or change the experience's privacy, name,
  monetization or permissions. Those decisions belong to the humans (AGENTS.md). Studio autosave in a Team
  Create session is not publishing.

## 7. Assets

- Every asset (mesh, texture, sound, animation, image) is **original**. No Toolbox models, no ripped or
  borrowed assets, no copied music or sound effects. Credit nothing you did not make.
- **Never invent an asset ID.** An ID enters `src/shared/Config` only after a human uploaded the asset and
  reported the ID. Process: you create the asset; the experience owner uploads it; the ID is reported in your
  pull request; Developer 1 adds it to Config in a pull request.
- Editable sources (`.blend`, project files) go under `art/` with exports next to them, after a human has
  agreed to the binary size. Concept images go under `art/concepts/`.
- Until an ID exists, use plain placeholders and document the integration point. Do not ship a placeholder
  as if it were a finished asset.

## 8. What you can and cannot check

| Check | Who |
|---|---|
| `lune run check`, `lune run build`, CI | you, any agent |
| Anything that needs Roblox Studio (Play, multiplayer, physics, animation, interface, effects) | a human, in Studio; the result is reported in the pull request |

Your agent cannot run Studio. Never write "tested in Studio" unless a human ran it and gave you the
result. State what was run, on which branch, and what happened. The procedures are in
[STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md). Developer 1 keeps a combined list of the pending Studio checks
for the combat branches (it arrives with pull request #11).

## 9. Stuck?

See [TEAM_WORKFLOW.md](TEAM_WORKFLOW.md), "Reporting a blocker". The short version: write down what you
tried and what is missing, mark the package BLOCKED in your pull request, and start another READY package.
