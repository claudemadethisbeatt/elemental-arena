# Decisions

Each entry: context, decision, alternatives, rationale, consequences, status.

**Status values**

- **Confirmed**: decided by the human developers (source given).
- **Recommended**: proposed by an agent; stands until a human confirms or changes it.
- **Provisional**: a design proposal from the humans' brief, explicitly not final.
- **Temporary**: an implementation choice expected to change.
- **Open**: unresolved; listed under "Open questions".

Changing a Confirmed or Provisional entry needs a human. Agents add Recommended entries in their PR.

---

### D-001 Canonical repository

- Context: the project moved from `Claudemadethisbeat/elemental` (README only, no development).
- Decision: `claudemadethisbeatt/elemental-arena`, default branch `main`, is the only development
  repository. Project Convergence is separate and shelved.
- Status: **Confirmed** (Phase 0 brief, 2026-12-18).

### D-002 Combat direction

- Decision: one hybrid combat system: responsive close-range combos and defensive timing; distinct
  element abilities and positioning; cinematic, expressive movement and ultimates. Inspiration and
  quality bar only; all content is original.
- Alternatives: separate modes per inspiration (rejected: three engines to maintain).
- Status: **Confirmed** (Phase 0 brief).

### D-003 Signature mechanic: elemental interaction

- Decision: abilities of different elements react (gameplay rules, not simulation). Reactions must
  become central to strategy.
- Status: **Confirmed** (Phase 0 brief). Individual reactions are Provisional.

### D-004 Scope discipline

- Decision: not an open-world RPG. Phase 0 excludes open worlds, story, NPCs, raids, skill trees,
  trading, ranked, monetization, large inventories, full rosters, eight kits, elaborate cinematics,
  production persistence.
- Status: **Confirmed** (Phase 0 brief).

### D-005 Git workflow

- Decision: `main` is reviewed code only; feature branches (`go/<feature>` for Developer 1); pull
  requests merged by a human; no force-push or history rewrite.
- Consequence: Developer 2's prefix is still Open (TASKS T0.7). Branch protection is not configured;
  enabling it needs a human.
- Status: **Confirmed** (Phase 0 brief), except Developer 2's prefix.

### D-006 Combat state model

- Context: the brief lists Idle, Moving, Attacking, Recovering, Blocking, Dodging, Dashing, Casting,
  Stunned, Airborne, Dead.
- Decision: nine mutually exclusive action states; `Moving` and `Airborne` are independent properties.
  A plain transition table (`src/shared/CombatState.luau`), no state-machine framework.
- Alternatives: one flat enum including Moving/Airborne (rejected: cannot express an airborne attack);
  hierarchical state machine library (rejected: unjustified complexity).
- Consequences: aerial actions are Attacking/Casting while airborne. Cancel rules are deferred to Phase 2.
- Status: **Recommended** (agent), including the transition table. (An earlier draft in the same
  unmerged pull request labeled the table Provisional; no human had approved either label. It was
  corrected because the table is the agent's own proposal, not part of the brief.)

### D-007 First reaction: Steam only

- Decision: Phase 1 contains exactly one reaction, Fire + Water = Steam. No general reaction engine
  before it is validated.
- Status: **Confirmed** (Phase 0 brief). Steam's gameplay effect is **Open** (TASKS T1.0).

### D-008 Initial elements and kit names

- Decision: Fire and Water first. Kit names (Ember Momentum, Ember Burst, ..., Ocean's Dominion) as in
  `src/shared/Config/Elements.luau`.
- Status: **Provisional** (Phase 0 brief).

### D-009 Reaction safety cap

- Decision: each reaction has a per-server `maxActive` (Steam: 8); no reaction can trigger another.
- Rationale: prevents unbounded effects and chains before any balance work.
- Status: **Recommended** (agent). The value 8 is **Temporary**.

### D-010 Server authority and intent-only remotes

- Decision: the server owns all gameplay outcomes; clients send intent through `<Thing>Request`
  RemoteEvents; no RemoteFunctions; dropped requests get no reply.
- Alternatives: client hit detection with server checks (rejected for now: easier to exploit; revisit
  only with measured latency problems).
- Status: **Recommended** (agent), consistent with the brief's authority list (Confirmed).

### D-011 No framework; pure shared rules

- Decision: plain ModuleScripts; shared modules must be pure and Lune-testable (enforced by
  `tests/SharedPurity.spec.luau`); no networking or lifecycle library.
- Alternatives: Knit or similar (rejected: dependency and indirection with no current need).
- Status: **Recommended** (agent).

### D-012 Remotes declared in one contract, created at runtime

- Decision: `src/shared/Net/Contract.luau` lists every remote (client-to-server ones with a validator
  and a rate limit); `Server/Network` alone creates them in `ReplicatedStorage.Remotes` at startup.
- Alternatives: remotes as instances in `default.project.json` (rejected: a second list to keep in sync
  and no place for validators).
- Status: **Recommended** (agent).

### D-013 Roblox experience settings

- Decision: R15 rigs; a small development arena; 8-12 player target; separate development and
  production experiences. Max players is set when the experience is created (T0.3).
- Status: **Provisional** (Phase 0 brief). No experience exists yet; no IDs are recorded.

### D-014 Toolchain

- Decision: Rokit-pinned Rojo 7.7.1, Lune 0.11.1, StyLua 2.6.0, Selene 0.32.0, luau-lsp 1.70.1; GitHub
  Actions with SHA-pinned actions; no Wally packages; no Node or Python dependencies.
- Rationale: these versions were already installed and working on Developer 1's machine.
- Status: **Recommended** (agent).

### D-015 Place files and art storage

- Decision: `.rbxl` files are never committed; the development place is backed up outside Git. Art
  sources go in `art/` once they exist; large binaries wait for a human decision on Git LFS.
- Status: **Recommended** (agent).

---

## Open questions (need a human decision)

| ID | Question | Blocks |
|---|---|---|
| Q-01 | What does Steam do in gameplay (vision block, damage, slow, duration, area)? | T1.0, Steam runtime |
| Q-02 | Match structure (free-for-all, 1v1 rounds, teams)? | Phase 1 arena flow |
| Q-03 | Element selection rules (lobby pick, swap on respawn, one per match)? | Phase 1 spawn flow |
| Q-04 | Progression and rewards model | Phase 9 |
| Q-05 | Developer 2's branch prefix | T0.7 |
| Q-06 | Developer 2's preferred responsibilities | Work package split |
| Q-07 | Enable branch protection on `main`? | Repository settings |
| Q-08 | May WP-A (Studio blockout), WP-C and WP-D start before Phase 0 sign-off? | Developer 2 start |
