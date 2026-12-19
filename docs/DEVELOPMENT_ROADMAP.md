# Development roadmap

Phases run in order. A phase starts only when the previous phase's exit criteria are met and a human
signs it off. Adjust later phases to real dependencies and playtest results.

## Phase 0: Foundation (current)

Repository, toolchain, architecture, shared agent instructions, tests, CI, collaboration.

Exit criteria (tracked in [TASKS.md](TASKS.md), section Phase 0):

- Correct repository confirmed; foundation on a feature branch and reviewed in a pull request.
- Pinned, documented toolchain; `lune run check` and `lune run build` pass locally and in CI.
- Rojo mappings and Studio/Git ownership documented.
- `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`; architecture, design, tasks, decisions, art, test-plan and
  handoff docs exist.
- Phase 1 acceptance criteria documented (below).
- Manual Studio checks S0-S4 run by a human and reported (TASKS T0.3-T0.5). Adding S6 to this list
  is an agent proposal awaiting human approval; until approved, S6 is recommended, not required.
- Independent review completed and findings resolved.

## Phase 1: Playable vertical slice

A small multiplayer slice that answers: **is the core combat enjoyable enough to justify expansion?**

Acceptance criteria:

1. Two players join the same development arena (The Confluence blockout).
2. Both move reliably (walk, run, jump) with no launches or stuck states.
3. A light-attack combo works and hits only through server validation.
4. Directional dash works, stops at walls, never launches players.
5. Blocking works and reduces or prevents light-attack damage.
6. One Fire ability works.
7. One Water ability works.
8. Fire + Water produces Steam with its specified effect (Q-01).
9. A minimal HUD shows health, element, the ability's cooldown and incoming hits.
10. Health, damage and cooldowns are server-authoritative.
11. Death and respawn work; nothing from the previous life survives.
12. Temporary effects and per-player state are cleaned up on end, death and leave.
13. Two-client synchronization is reliable in a Studio local server test.

Implementation sequence: [TASKS.md](TASKS.md), section Phase 1.

## Phase 2: Combat refinement

Better combos, heavy attack, dodge, counter, movement responsiveness, animation timing, input
buffering, cancel rules, playtesting.

## Phase 3: Initial elemental kits

Complete Fire and Water kits (passive, four abilities, ultimate), distinct playstyles, first balance pass.

## Phase 4: Elemental interaction expansion

General reaction rules, environment reactions with designated props, ownership, cleanup, limits.

## Phase 5: Arena development

Arena art pass, interactive props, visual identity, readability.

## Phase 6: Presentation

Original animations, VFX, audio, camera effects, cinematic abilities and ultimates.

## Phase 7: Interface and onboarding

HUD refinement, element selection, settings (including reduced motion), training, onboarding.

## Phase 8: Multiplayer validation

Network and performance testing at 8-12 players, balance, device compatibility, bug fixing.

## Phase 9: Controlled expansion

Additional elements and arenas, fair progression, cosmetic customization.

## Phase 10: Private beta

Structured playtesting, feedback, stability, release preparation.
