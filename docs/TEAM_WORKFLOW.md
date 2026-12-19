# Team workflow

How two developers (and their agents) work in one repository without blocking or overwriting each other.
[../AGENTS.md](../AGENTS.md) is the canonical agreement; this file adds the day-to-day procedure and does not
repeat its rules. Agents do not share memory: if something matters, write it in the repository.

## 1. Who owns what (PROVISIONAL until Developer 2 confirms, Q-06)

| | Owns and leads |
|---|---|
| **Developer 1** (Claude Code builds, Codex reviews) | combat architecture, server authority, networking, security, the fighter lifecycle, action execution, the elemental reaction engine, shared gameplay contracts, tests, CI, toolchain |
| **Developer 2** (Gemini) | the arena and environment, environmental assets, the HUD, visual presentation prototypes, playtest preparation |
| **Shared** | game design, ability design, animations, visual effects, balancing, multiplayer playtesting |

The split is a proposal by Developer 1. It becomes final when Developer 2 says so (for example by editing
Q-06 in [DECISIONS.md](DECISIONS.md) in a pull request). Until then nothing here is a wall: it says who
decides, not who may read or suggest.

A file's owner decides its design. Anyone may propose a change in a pull request. The rest of this file
says how.

## 2. Branches

- Developer 1: `go/<feature>`. Developer 2: `dev2/<feature>`. One package or task per branch.
- Never push to `main`. Never push to the other developer's branches. Never force-push, rewrite shared
  history, or delete a branch you did not create.
- Start from an up-to-date `main` (`git switch main && git pull`), unless your work stacks on another
  unmerged branch (section 4).
- Suggested names for Developer 2: `dev2/steam-design`, `dev2/arena-blockout`, `dev2/environment-assets`,
  `dev2/vfx-prototypes`, `dev2/combat-hud`, `dev2/animation-pipeline`, `dev2/playtest-preparation`.

## 3. Pull requests

- Target `main`. GitHub requires a pull request and a passing `check` CI job for every change to `main`
  (D-017); it does not require an approving review.
- The description follows the eight sections in AGENTS.md ("Pull requests"): objective and task ID,
  implementation summary, decisions involved, automated results (`lune run check`, `lune run build`, CI),
  independent review status, outstanding manual tests, known limitations, dependencies.
- Report only what happened. A Studio check you did not run goes under "outstanding", never under "passed".
- Every pull request gets an independent review before a human merges: the other developer or their agent.
  Only a human merges. An agent never merges, including its own pull request.
- Keep a pull request to one package. Small related fixes may share one.

## 4. Stacked branches (mostly Developer 1)

When a task needs code that is in an unmerged branch, the new branch starts from that branch, and its
pull request targets that branch. The description states the chain ("depends on PR #5"). When the parent
merges, retarget the child to `main`. Developer 2's work normally does not stack: documentation and
Studio-only work does not depend on unmerged code.

## 5. Changing a shared interface

Shared interfaces are: `src/shared/Net/Contract.luau`, `src/shared/CombatState.luau`, the `Config`
schemas in `src/shared/Config/`, the replicated attribute names, any presentation event, and
[INTEGRATION_CONTRACTS.md](INTEGRATION_CONTRACTS.md). They change only through a pull request that both
developers can see.

**To ask for a change** (anyone, including Developer 2), open a GitHub issue titled `Interface change: <what>`,
or put the same text in your pull request, with:

1. What you need and which package needs it.
2. The exact names and types you propose.
3. Why the existing interface does not do it.
4. What breaks if it changes (who reads it).
5. What you will do meanwhile (a mock or a placeholder).

The interface's owner replies in the issue, or replaces the proposal with an implementation pull request.
**Do not wait idle:** build against the proposed shape with a mock and keep the work in a branch, and say
in the pull request that it depends on the change. Do not edit the shared file yourself unless the owner
asked you to.

## 6. Reporting a blocker

A blocker is something you cannot resolve with your own files and the documentation. Write, in your pull
request, or as an issue titled `Blocked: <package>`:

- Which package, and which step.
- What you tried (commands and their output, shortened).
- What is missing and who can provide it (a decision, an access, a file, a fix).
- What you will do in the meantime.

Then mark the package BLOCKED in [DEVELOPER2_TASKS.md](DEVELOPER2_TASKS.md) (or in your pull request) and
**start another READY package**. A blocker on one package never stops the others.

## 7. What each developer may do without asking

| Developer 2, without asking | Developer 2, after the request step |
|---|---|
| Documents under `docs/` that are yours (see [DEVELOPER2_TASKS.md](DEVELOPER2_TASKS.md)) | `src/**`, `tests/**`, `.lune/**`, `.github/**`, `rokit.toml`, `default.project.json` |
| `art/` | shared interfaces (section 5) |
| Your Studio place: Workspace, Lighting, StarterGui | anything about the experience itself: privacy, permissions, publishing |
| Your `dev2/` branches | adding a tool or dependency (needs human approval) |

Developer 1 follows the mirror image: Developer 1 does not rewrite Developer 2's branches or documents
(`GAME_DESIGN.md` is shared and edited by pull request), and asks before building in the arena.

## 8. Studio and assets

Studio collaboration and the asset process are in
[DEVELOPER2_ONBOARDING.md](DEVELOPER2_ONBOARDING.md) sections 6 and 7. In short: the map is Studio-owned and
never in Git; no one publishes the experience or changes its permissions on their own; asset IDs appear in
the repository only after a human uploaded the asset and reported the ID.

## 9. Documentation

Keep documents short and current. When you change behavior, change the document that describes it in the
same pull request. Label every statement as Confirmed, Provisional, Temporary, Proposed or Implemented, as
[DECISIONS.md](DECISIONS.md) does. Developer 1 maintains `TASKS.md`, `DECISIONS.md` and `ARCHITECTURE.md`;
Developer 2 may propose edits to them in a pull request.
