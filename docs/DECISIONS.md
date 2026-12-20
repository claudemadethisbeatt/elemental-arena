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
- Consequence: Developer 2's prefix is D-016. Branch protection is applied (D-017).
- Status: **Confirmed** (Phase 0 brief).

### D-006 Combat state model

- Context: the brief lists Idle, Moving, Attacking, Recovering, Blocking, Dodging, Dashing, Casting,
  Stunned, Airborne, Dead.
- Decision: nine mutually exclusive action states; `Moving` and `Airborne` are independent properties.
  A plain transition table (`src/shared/CombatState.luau`), no state-machine framework.
- Alternatives: one flat enum including Moving/Airborne (rejected: cannot express an airborne attack);
  hierarchical state machine library (rejected: unjustified complexity).
- Consequences: aerial actions are Attacking/Casting while airborne. Cancel rules are deferred to Phase 2.
- Status: **Recommended** (agent). Transition details **Provisional** until a human reviews them.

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
- Status: **Provisional** (Phase 0 brief). A private development experience exists with Max Players 12
  and R15 (developer-reported, 2026-12-18). No production experience exists; no IDs are recorded here.

### D-014 Toolchain

- Decision: Rokit-pinned Rojo 7.7.1, Lune 0.11.1, StyLua 2.6.0, Selene 0.32.0, luau-lsp 1.70.1; GitHub
  Actions with SHA-pinned actions; no Wally packages; no Node or Python dependencies.
- Rationale: these versions were already installed and working on Developer 1's machine.
- Status: **Recommended** (agent).

### D-015 Place files and art storage

- Decision: `.rbxl` files are never committed; the development place is backed up outside Git. Art
  sources go in `art/` once they exist; large binaries wait for a human decision on Git LFS.
- Status: **Recommended** (agent).

### D-016 Branch prefixes (Q-05)

- Decision: Developer 1 uses `go/<feature>`; Developer 2 uses `dev2/<feature>`.
- Status: **Confirmed by Developer 1** (2026-12-19). Developer 2 already uses `dev2/`
  (`dev2/steam-design`); an explicit acknowledgement from Developer 2 is not recorded.

### D-017 Protection of `main` (Q-07)

- Decision: protect `main` by requiring a pull request and a passing `check` status before merge.
  No required approving review, because this is a two-person team and nobody can approve their own PR.
- Applied by an agent on Developer 1's explicit instruction, 2026-12-19: required status check `check`
  (branches need not be up to date), pull request required with 0 approving reviews, force-push and
  deletion blocked, administrators included (the agent chose this so nobody pushes to `main` by accident;
  an admin can relax it in repository settings if CI ever blocks a needed merge).
- Status: **Confirmed by Developer 1** (2026-12-19) and **applied**.

### D-018 Early arena blockout (Q-08, WP-A only)

- Decision: Developer 2 may start WP-A (the arena blockout) on a separate `dev2/` branch before Phase 0
  sign-off, once the relevant design constraints are agreed.
- Proposed constraints (awaiting both developers): the WP-A spec in GEMINI_HANDOFF.md is the constraint
  list (flat area about 120 x 120 studs, 2-4 spawns at least 60 studs apart, no scripts or remotes in the
  map, original parts only); WP-A changes nothing in `src/`, `Config` or shared interfaces; place files
  are never committed, so the map lives in a Studio place and the PR carries only notes and a top-down
  screenshot.
- Open prerequisite: Developer 2 needs edit access to a place. The experience owner can invite them
  (Team Create) or they work in their own copy. That is a Roblox action for a human; it is not done.
- Not decided: an early start for WP-C and WP-D (still Q-08).
- Status: **Confirmed by Developer 1 in principle** (2026-12-19). The condition "constraints agreed" is
  not met yet.

### D-019 Fighter model and health authority (T1.1)

- Decision: the server's `Fighter` (Shared/Fighter) is the health of record, not `Humanoid.Health`.
  Clients read `CombatState`, `CombatHealth` and `CombatMaxHealth` attributes on their character.
  Respawn is Roblox's default, with a new `Fighter` per character. Max health is 100.
- Rationale: one authoritative value the server controls, testable without Roblox; the Humanoid is kept
  only for movement, animation and the death and respawn flow Roblox already provides.
- Status: **Recommended** (agent). The value 100 is **Temporary**: nothing in the design defines health.
  Respawn time, spawn protection and a custom respawn flow are not decided and stay Roblox defaults.

### D-020 Standard dashes stop at fighters

- Decision (Developer 1, 2026-12-19, confirmed): a standard directional dash stops at other fighters as it
  stops at walls. No collision groups and no pass-through for standard dashes. Pass-through movement is
  reserved for explicitly designed elemental abilities in later milestones, each decided on its own.
- Why it changed the requirement: the first Studio run (`e06b9f8`) of S10-4d failed its old criterion "the
  dash is not shortened by the other player" (A moved 4.9 of 11 to 17 studs with B 6.0 studs ahead; B was not
  launched and did not move). The engine's collision stopped A, as ARCHITECTURE already said. The old
  criterion came from the first plan text, before the decision; that evidence stays recorded in TASKS T1.11
  and the STUDIO_TEST_PLAN (SA, S10-4). The new criterion: A stops short of B, and B is not launched, dragged
  or displaced beyond 2 studs (**Provisional**, agent default), and the dash's constraint and residual
  velocity are cleaned up.
- Status: **Confirmed** (human) for stopping at fighters. The 2-stud limit is **Provisional**.

---

## Open questions (need a human decision)

| ID | Question | Blocks |
|---|---|---|
| Q-01 | What does Steam do in gameplay (vision block, damage, slow, duration, area)? | T1.0, Steam runtime |
| Q-02 | Match structure (free-for-all, 1v1 rounds, teams)? | Phase 1 arena flow |
| Q-03 | Element selection rules (lobby pick, swap on respawn, one per match)? | Phase 1 spawn flow |
| Q-04 | Progression and rewards model | Phase 9 |
| Q-05 | Developer 2's branch prefix. **Decided: D-016.** | none |
| Q-06 | Developer 2's preferred responsibilities. **Proposed 2026-12-19 by Developer 1, not final until Developer 2 agrees:** Developer 1 leads combat architecture, networking, security and elemental reaction systems; Developer 2 leads arena development, environmental design and HUD development; ability design, animations, VFX, balancing and playtesting are shared. If confirmed, the TASKS ownership table must give Developer 2 the HUD code paths under `src/client` (T1.8), which Developer 1 owns today. | Work package split |
| Q-07 | Protect `main`? **Decided: D-017, not applied.** | Repository settings |
| Q-08 | May WP-A, WP-C and WP-D start before Phase 0 sign-off? **WP-A decided on conditions: D-018.** WP-C and WP-D are still open. | WP-C, WP-D start |

### D-021 A light attack may cut a dash's or an ability's recovery

- Decision (Developer 1, 2026-12-19, confirmed): a light attack may start while the fighter is `Recovering` from
  a dash or an ability cast, with no combo running. This keeps the fast dash-into-attack and ability-into-attack
  feel and skips the recovery (0.15 s after a dash, 0.2 to 0.35 s after an ability with the shipped numbers).
- Found by the combat audit (PR 24), where it looked like a defect; it is the rule in `CombatState`'s transition
  table and is tested (`Dash.spec`, `CombatMatrix` M10).
- Revisit if playtests show ability recovery is meaningless. Block, dash and a second ability stay refused
  during recovery.

### D-022 Fighting styles by power attribute; the Inferno Brawler is the first fighter

- Status: direction stated by Developer 1; every number Provisional, nothing confirmed by a playtest.
- Direction (Developer 1, 2026-12-19, stated in chat; the numbers below are Provisional): elements stop being
  rigid character classes. A fighter is an **original fighting style** (a character archetype inspired by
  anime, never a copy of a real character, name or move) grouped by a **power attribute**, the source or
  nature of its powers: **Arcane** (magic and its counters), **Physical** (martial arts and raw strength),
  **Specialized** (summoning, items, unusual rules) and **Supernatural** (shadow, light, gravity, space).
  The attribute says where the power comes from; the style says how it is used in combat. Elements stay as
  the reaction vocabulary (Steam, and what comes next). The attribute list, and how a player picks a style,
  are open (Q-03); nothing in code names an attribute yet.
- First fighter: the **Inferno Brawler**, a close-range flame martial artist (Physical attribute, Fire
  element). Keys: left mouse the flame-enhanced strike (the light combo; its finisher sets Burning), Q dash,
  F block, **1 Ignition Fist** (short, fast, wide; meant as a combo extension, but an ability starts only from Idle, so it cannot yet cut a light attack's recovery: open), **2 Crimson Rush** (a 12-stud lunge
  then a punch: closes distance and starts a fight), **3 Infernal Roar** (a long, wide, heavy wave: mid-range
  pressure and a finisher). **G Inferno Awakening** is the ultimate, an empowered state: planned, not built.
- Numbers: `Config/Abilities` (IgnitionFist, CrimsonRush, InfernalRoar) and the finisher's `status` in
  `Config/LightCombo`. All Provisional; a playtest sets them. `MAX_SLOT` is now 3 (a contract change).
- Until a style can be chosen, every player is an Inferno Brawler. Ember Burst and Tidal Pulse stay as data
  (`duoLoadout`) and the Studio self-test switches to them, because Steam needs a Water ability.
- Not built: knockback, the ultimate, a second style, selection.
