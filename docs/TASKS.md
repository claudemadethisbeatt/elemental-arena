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
| T0.3 | Create the Elemental Arena **development** experience and place (STUDIO_TEST_PLAN S0) | H | — | Experience exists in the agreed group or account; R15; max players set; IDs recorded in the PR or a private note, not invented | todo | — |
| T0.4 | Connect Rojo to Studio and run S1-S3 (S6 recommended) | H | T0.1, T0.3 | S1-S3 results reported by a human; S6 too if run | todo | — |
| T0.5 | Two-player local server test S4 | H | T0.4 | S4 result reported | todo | — |
| T0.6 | Developer 2 setup: `rokit install`, `lune run check` passes on their machine | D2 | T0.1 | Developer 2 reports the result | todo | — |
| T0.7 | Confirm Developer 2's branch prefix and preferred responsibilities (Q-05, Q-06) | H | — | Prefix recorded in AGENTS.md; ownership table updated | todo | — |
| T0.8 | Decide whether to enable branch protection on `main` (Q-07) | H | — | Decision recorded in DECISIONS.md | todo | — |
| T0.9 | Human sign-off of Phase 0 | H | T0.1-T0.6 | Recorded here with date | todo | — |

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
