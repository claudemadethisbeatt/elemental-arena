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
- Status: Confirmed in the Phase 0 brief; **superseded by D-042** (a human developer, 2026-12-24).

### D-008 Initial elements and kit names

- Decision: Fire and Water first. Kit names (Ember Momentum, Ember Burst, ..., Ocean's Dominion) as in
  `src/shared/Config/Elements.luau`.
- Status: **Superseded by D-042**: the elements are Fire, Lightning, Ice and Light, one to a class.

### D-009 Reaction safety cap

- Decision: each reaction has a per-server `maxActive` (Steam: 8); no reaction can trigger another.
- Rationale: prevents unbounded effects and chains before any balance work.
- Status: **Superseded by D-042**: there are no reactions.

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
  or displaced beyond 3 studs (**Provisional**, agent default; 2 until a four-player run on 2026-12-20 measured a full-speed contact bumping B 2.0, so the first guess was too tight), and the dash's constraint and residual
  velocity are cleaned up.
- Status: **Confirmed** (human) for stopping at fighters. The 3-stud limit is **Provisional**.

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

- Status: direction stated by Developer 1 in chat on 2026-12-19 and revised the same day (this text). Every
  number is Provisional. Nothing here was confirmed by a playtest.
- Direction: elements stop being rigid character classes. A fighter is an **original fighting style**: a
  character archetype that anime inspired, never a copy of a real character, name, model, animation, effect or
  move. Names, models, animations, effects and ability identities in the game and in this public repository stay
  original. A power **attribute** says what the powers are; the **fighting style** says how they are used. Several
  styles can share an attribute and still differ in moveset, animation and combat identity.
- Classification (a long-term direction, not built; nothing in code names a category yet, and no framework is built
  for it before it is needed):
  - **Elemental:** Fire, Water, Lightning, Earth, Wind, Ice.
  - **Supernatural:** Shadow, Light, Gravity, Space.
  - **Arcane:** Magic, Anti-Magic, Curses.
  - **Physical:** Martial Arts, Enhanced Strength, Weapon Mastery.
  - **Specialized:** Summoning, Transformation, Energy Manipulation.
  (The first version of this decision listed four categories and put the Brawler under Physical; the list above
  replaces it.)
- First fighter: the **Inferno Brawler**, category Elemental, attribute Fire: fast, close-range, explosive
  aggression with flame-enhanced melee. Keys: left mouse the light combo (its fourth hit sets Burning), Q dash, F
  block, **1 Ignition Fist** (close-range combo extension), **2 Crimson Rush** (a 12-stud lunge, then a punch:
  closes distance and starts a fight; not a second dash), **3 Infernal Roar** (mid-range pressure, separation and a
  finisher; it knocks the target back), **G Inferno Awakening** (see below). Three abilities, not four; Rising Ember
  stays a possible fourth after playtests.
- Numbers: `Config/Abilities` (IgnitionFist, CrimsonRush, InfernalRoar), `knockbackSeconds`, and the finisher's
  `status` in `Config/LightCombo`. `MAX_SLOT` is 3 (a contract change). Until a style can be chosen, every player
  is an Inferno Brawler; Ember Burst and Tidal Pulse stay as data (`duoLoadout`) and the Studio self-test switches to
  them, because Steam needs a Water ability.
- Knockback (built): an ability with `knockbackStuds` pushes a fighter it hit, did not kill and did not have
  blocked, away from where the ability left, along the ground, over `knockbackSeconds`. Infernal Roar: 6 studs over
  0.3 s. It reuses the dash's server movement (`Server/Movement`, the same bounded constraint, wall sweep and end
  check) and changes no network ownership. Only a fighter the hit left stunned is pushed; one that
  was dashing or lunging is pushed instead of finishing that movement (the older run ends cleanly). Block stops the push (Proposed; the earlier steam draft
  left it open).
- Light attacks and abilities: the light combo keeps 6 / 6 / 7 / 10 (29), 0.10 s startup and 100 health;
  roughly 10 s of kill pressure is a target, not an acceptance criterion. Light attacks must stay useful once
  abilities exist; the design avoids ability-cooldown spam.
- Selective recovery cancel (built, Provisional, 2026-12-19): a light attack of stage 1, 2 or 3 that connects (damage
  applied to a target, not blocked) opens a one-shot window for the rest of that attack's recovery. In it, Ignition
  Fist (`cancelsRecovery` in `Config/Abilities`) starts at once and skips the rest of the recovery; every other cast
  rule holds (cooldown, stun, death, a new life). No window after a miss, a blocked hit or the stage 4 finisher (the
  balance simulation found that a cancel after the finisher makes an unavoidable link; after stages 1 to 3 it stays
  avoidable). Crimson Rush and Infernal Roar never cancel. The window is used once and closes on use, at the end of
  that recovery, and on a stun, death, respawn, block, dash or any other state change. The server decides it: the
  client request is unchanged and `Net/Contract` and the transition table are untouched. New shared surface, for
  Developer 2 to see in the pull request: the `cancelsRecovery` field of the ability schema, `LightCombo.connected` and
  `cancelRecovery`, `Fighter.startFromRecovery`. Studio check: S15-6. Nobody has felt it in play.
- Infernal Roar's cast is 0.25 s (it shipped at 0.40 s), Provisional: a balance simulation (an agent analysis, not a
  playtest) found no unavoidable follow-up. Its other numbers did not change.
- Recorded as Proposed, not built or decided:
  - **Crimson Rush distance:** `lungeStuds` stays 12. Three Studio runs delivered 9.1, 9.6 and 8.7 studs, so the 12 is not reached and the self-test window (S15-3) was set to 8 to 11 as a Provisional prototype calibration (2026-12-19). Force ramp-up and friction are a suspected, unconfirmed cause, as with the dash (planned 14, about 11 delivered). If it feels too short as a gap closer in real multiplayer play, raise `lungeStuds` to about 15 and re-measure.
  - **Crimson Rush:** the recovery stays 0.25 s until Developer 1 has played it. A longer recovery on a miss is
    open. No dash cancel yet.
  - **Inferno Awakening (G), a future empowered state:** a meter earned in combat; about 20 s; about 10% more
    damage; about 50% longer Burning; no cooldown reduction at first; a distinct flame aura and effects; empowered
    variants of the three abilities on the same slots. **Built 2026-12-20 on Developer 1's go-ahead, Provisional** (an
    agent implementation of the Proposed design in AWAKENING_AND_INTERACTIONS.md; every number is a placeholder and
    nobody has played it).
  - **Second fighting style: Tidal Vanguard** (Elemental, Water): Tidal Lance, Current Shift, Crushing Wave.
    Lightning and non-elemental styles can follow. Players will eventually pick a style, not an element (Q-03), and
    several styles can share an attribute. None of this is built.
- Not built: the ultimate, a second style, style selection, any cancel other than Ignition Fist's.
- Known minor defects, documented and deferred: an elemental stun starts about one frame late; a hit due the
  instant a fighter is removed can be lost; a melee hit and a Crimson Rush punch due in the same late frame can
  cancel the punch; the code lets a dead caster's in-flight ability land while two older docs say it is dropped;
  a cancelled cast sends no event; the hand-run S6 and S8 scripts in the Studio test plan are stale.

### D-023 Elemental Energy (Phase 2)

- Decision (the project lead, 2026-12-20, confirmed concept): a server-authoritative Elemental Energy resource next
  to the cooldowns, not instead of them. Abilities cost energy; melee, dashing, blocking and the Awakening activation
  are free; light hits that land earn it; holding R charges it. No separate stamina system.
- Numbers: **Provisional**, the project lead's initial values (Config/Energy): max 100, spawn 100, passive 2/s,
  charging 15/s after a 0.35 s startup, 0.2 s recovery, melee 2/2/2/4 by stage, Fist 15, Rush 20, Roar 30
  (Awakened forms the same).
- Agent choices inside it (**Provisional**, for the project lead to confirm or change): `Charging` is a combat
  state (Idle to Charging; Charging to Recovering, Stunned or Dead); a charge refuses at full, ends itself at full
  and after 10 s; damage over time (Burning, Steam) does not end a charge, a damaging hit does; a light attack may not
  cut the charge's recovery; a charging fighter's WalkSpeed is 0 and, since the 2026-12-20 Phase 2 consolidation review, its jump too (a charge is a planted stance; both restored when it ends or the body goes; self-test S19-2 "planted"); melee rewards are once
  per swing, not per target. Balance analysis: [PHASE2_TECHNICAL_NOTES.md](PHASE2_TECHNICAL_NOTES.md) section 7.

### D-025 Fighting-style presentation profile (Phase 2.5, Provisional, an agent proposal)
- `src/shared/Config/Style.luau` holds, per style, the data the runtime needs beyond animations and imbuement:
  locomotion thresholds, sound slots, mesh effects, trails. The controllers read it and know nothing about the
  Inferno Brawler; a second style is another profile and other assets, not new code. Locomotion animations are
  keys in `Config/Animations.luau`; the custom set replaces Roblox's Animate only when Idle, Walk, Run, Jump and
  Fall all have an id. Presentation only: no speed, timing or damage changes. No second style is built.
  Asset list: [PHASE2_5_ASSET_INVENTORY.md](PHASE2_5_ASSET_INVENTORY.md).

D-024 One presentation runtime layer owned by Developer 1 (Phase 2)

- Decision (the project lead, 2026-12-20, confirmed): Developer 1 owns one runtime integration layer (attachment
  rig, imbuement, the animation controller, the single event router); Developer 2's animations, VFX and sounds plug
  into it. The unwired controllers on Developer 2's draft PR #28 are to be retired in favour of it, their content
  ported. Handoff: [DEVELOPER2_PHASE2_HANDOFF.md](DEVELOPER2_PHASE2_HANDOFF.md).
### D-026 Phase 3: Anime Combat and Power Identity (scope confirmed by the project lead 2026-12-20; tasks Proposed)
- **Decision (the project lead, 2026-12-20, confirmed):** Phase 3 covers both tracks below, A and B. Confirmed is the scope
  only. Not yet done: the edit of [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md), which still names Phase 3 "Initial
  elemental kits" (the lead's edit, or an instruction to make it); the "Current phase" line of AGENTS.md; the task
  breakdown, order and numbers, which stay Proposed until each task is started.
- The project lead's 2026-12-20 brief names Phase 3 "Anime Combat and Power Identity": distinct fighting styles and power
  attributes, transformations, ability interactions and clashes, anime-inspired movement, and style-specific animation and
  visual identity (D-022 already confirms the direction). The roadmap still names Phase 3 "Initial elemental kits"
  ([DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md)); renaming or re-scoping a phase is the project lead's edit, so it is
  not made here.
- Proposal: two tracks, A combat identity (Developer 1) and B player experience and production assets (Developer 2). Tasks,
  order and the questions: [PHASE3_PLAN.md](PHASE3_PLAN.md) sections 7 and 8, design in
  [PHASE3_COMBAT_IDENTITY.md](PHASE3_COMBAT_IDENTITY.md). Progression, levels and cooldown reduction stay out of scope.
### D-027 The procedural animator: authoring source and fallback behind one animation owner (Proposed, an agent proposal)
- Developer 2's procedural animator (PR #31) is not discarded and not merged as it stands. Its pose and clip authoring is
  kept; it becomes (a) a fallback animation driver chosen per style by data (`animationDriver`), never running on a
  character beside the track-based runtime, driven by the server's cues and fitted to the server's timing, and (b) the
  source for tracks baked to `KeyframeSequence`s and uploaded by a human, which is how other players see an animation.
  Reasons and the exact gaps: [PHASE3_PLAN.md](PHASE3_PLAN.md) section 3. Complements D-024.
### D-028 Next plan: device-aware HUD, Developer 2 sync, reanimation, flames, feel, then arenas (Proposed, an agent proposal)
- Developer 1's stated direction of 2026-12-21, written down for approval; **not** a decision. Order, gates, tasks N1 to N12
  and the questions Q-N1 to Q-N6: [NEXT_PLAN.md](NEXT_PLAN.md). Stage 4 (arenas) belongs to roadmap Phase 5 and needs its
  own approval. The roadmap and the AGENTS.md phase line are not edited here.
- Q-N1 answered by Developer 1 on 2026-12-21: Developer 2's HUD survives, adapted to the server's attributes and events
  (N3). Everything else stays Proposed until a human developer approves it, in whole or by task.

### D-029 World, feel, HUD and audio overhaul (2026-12-21)

Requested in writing by the human developer who runs this branch (`dev2/world-feel-overhaul`). The direction below was asked
for; every number is **Provisional** and nothing has been played. Both developers should confirm it before a merge.

- **Requested.** A streaming world with a walk-in arena, reactive props and XP treasures; graphics presets; saved
  progression to Level 500 that changes no combat number; dash stamina; a tuned block with timing in ms; a HUD with
  health at the bottom left; a mixer with material footsteps; settings, compass, fast travel and photo mode.
- **Replaces part of D-023.** D-023 said "no separate stamina system". There is one now (`Config/Stamina`), apart from
  Elemental Energy: sprinting, dashing and guarding use it, abilities do not.
- **Agent choices, to confirm or change:**
  - A guard raised at most 180 ms before a blow is a parry. A guard that runs out of stamina breaks.
  - The double jump is the server's decision and push, so a client never writes its own motion.
  - Only shrines and treasures give XP. Fighting gives none, so XP cannot be farmed from another player.
  - Defeat, reset and travel never cost XP.
  - The valley is generated by code and is not stored in the repository as a place file.
  - Workspace streaming properties are owned by `default.project.json`.
  - Volt Herald, Rime Warden and Dawn Templar are looks only, reached with `/class` in Studio.
- This work covers ground that the roadmap puts in later phases (arenas, progression). The roadmap is not edited here.



### D-030 Classes, duels, weather and a living shrine (2026-12-21)

Requested in writing by the human developer who runs this branch (`dev2/classes-duels-polish`, on top of D-029's). Every
number is **Provisional** and nothing has been played. Both developers should confirm it before a merge.

- **Requested.** Four classes, balanced at every level, each with its own save, clips, sounds, landing and wardrobe; a
  knockout everybody sees at once; duels, clashes, crowds; weather; an operator's tornado; music that follows the fight;
  first person; an audit of every sound; bounded pools. No level, look or title changes a combat number.
- **Replaces part of D-029.** "Only shrines and treasures give XP" no longer holds: a knockout of another player gives 40, a
  duel won 240, one lost 90, each halved for every repeat against the same person within 15 minutes (`Shared/XpRules`).
  Volt Herald, Rime Warden and Dawn Templar are real kits now, no longer looks.
- **Agent choices, to confirm or change:**
  - `Server/Respawn` alone brings a player back; `CharacterAutoLoads` stays false. The body that falls stays until then.
  - A profile holds one save per class (schema 3). Everything saved before belongs to the Inferno Brawler.
  - A clash (two rushes, or two heavy abilities, meeting within 240 ms) hurts nobody: whoever answers better pushes.
  - Duels are best of three in one of four sky arenas; a round longer than 60 s closes in. A crash or a leave is a loss.
  - Weather never moves the sun's clock, so "moonlit" is a colour (`docs/CONFLUENCE_LIGHTING.md` holds).
  - `/tornado` is for the UserIds in `Server/AdminConfig` and nobody else, Studio included. It ships with none.
  - A tornado passes over people in a duel unless it is called with `/tornado duels`. It does no damage.
  - Music has no tracks yet: its layers are pads made of sounds already reported, with a drum the game strikes.
- This covers ground of later roadmap phases (arenas, progression, more kits). The roadmap is not edited here.

### D-031 A world that is stored, not streamed; four outlands; an ult for each class (2026-12-23)

Requested in writing by the human developer who runs `dev2/classes-duels-polish`. Every number is **Provisional** and nothing
has been played. Both developers should confirm it before a merge.

- **Requested.** The two-player damage fix; lighting that never hides a fighter; a distinct ult, kit and voice for each class;
  white result and profile panels; a larger map, stored in the place and downloaded whole.
- **Replaces part of D-029.** The world no longer streams (`StreamingEnabled` is false in `default.project.json`), and
  `lune run build` puts the valley into the place file. "Not stored in the repository as a place file" still holds: `build/` is
  ignored by Git.
- **Agent choices, to confirm or change:**
  - The ground is packed beside the parts and written at server start, because Terrain's saved form is not documented.
    `World/Bake`, run once in Studio, removes that step too.
  - The land inside the ring grew by 64 %, the parts by 22 %; the budget in `tests/WorldBuild.spec` went from 26,000 to 29,000,
    with a second bound on parts per square stud.
  - The ground outside the four realms and the corners is woodland on purpose, with four chests no road leads to.
  - Awakened forms of the three newer classes changed reach, push and guard breaks, never damage (COMBAT_BALANCE).

### D-032 Identity, awakened movement and a valley that answers (2026-12-23)

Requested in writing by the human developer who runs `dev2/classes-duels-polish`. Every number is **Provisional** and nothing
has been played. Both developers should confirm it before a merge.

- **Requested.** White menus; ground cut from under paving; footsteps that never overlap; a charge that is seen to work; a
  longer dash; four personalities; four awakened ways of moving; class-change scenes; clashes with a loser who is hurt; a
  sharper perfect dodge; sounds from the body that makes them; dressing, scars, reactions, weather, wayfinding, spectators and
  a hint of a fifth element.
- **Replaces part of D-030.** "A clash hurts nobody" now holds for two dashes only. **Replaces part of D-023.** A full energy
  bar no longer refuses a charge while the Awakening meter has room, and a charge may be left without recovery by acting.
- **Agent choices, to confirm or change:**
  - The awakened ways of moving begin after the nine-second scene and end with the Awakening, so they last eleven seconds.
  - Only flight is moved by a constraint of the server's; the other three are a pace and a hip height, so they answer the
    player's own controls with no delay (`Server/UltModes`).
  - The Volt Herald's hold on the arena (failing lanterns, the beat) is for show. It changes no number of anybody else's.
  - Two frames of black and white on a knockout, and the white flash of a landing, are gone: `Vfx/Cinema` now works only at
    the edges of the view, and `tests/LivingWorld.spec` keeps colour grading to the scene's own light.
  - A spectator in a gallery is untouchable, and the untouchable cannot act; the server also looks where they stand.
  - The drowned shrine in Mirrormere says nothing about itself. No Tidal kit is on the roster.
  - The part budget in `tests/WorldBuild.spec` went from 29,000 to 32,000, for the dressing and the galleries.
- **Not built, on purpose:** faces. Clips and states already announce themselves (`ProceduralAnimator.isPlaying`, the
  CombatState, UltMode and SwapPhase attributes) for whoever builds them.

### D-033 After the first playtest: fixes, comfort and a livelier valley (2026-12-23)

Requested in writing by a human developer after a solo Studio playtest, on `feat/neon-polish-and-qol`. Every number is
**Provisional**; nothing in it has been played since. Both developers should confirm it before a merge.

- **Requested.** No shimmer left in the valley; a Wardrobe that works, with previews; four Awakenings that sound different and
  at once; a footstep for every footfall; Awakening cameras that never look up from below or stand in a wall; eight comforts
  on the interface; six small signs of life in the world.
- **Agent choices, to confirm or change:**
  - Faces that share a plane are parted by one pass at the end of the build (`Builder/Separate`), not by hand in each zone.
    A server that has no baked valley takes some seconds longer to build it.
  - A press in the last 140 ms of a stun is now kept and goes out when the stun ends, as presses in a cooldown always were.
    Without that the input buffer indicator would show something untrue. It is the one change here a fight can feel.
  - The hit tick is shown faintly before the server answers, by asking the server's own reach rule about what this screen
    sees. It can be wrong for a moment under latency; it decides nothing.
  - The hub's shrine may be travelled to without having been found. Combat, duel and cooldown rules hold for it as for any.
  - The last five duels are kept on the profile without a new save version: a higher number would lock servers of the older
    version out of a player's save. The opponent's display name at the time is stored with them.
  - The input buffer indicator and the quiet HUD ship switched off.
  - `HaloHum` is the Dawn Templar's alone now; it used to lie under every class's Awakening.
- **Left for later, as asked:** a further graphics preset, and the trees' geometry (both now D-035).

### D-034 Sounds that end, every other step, fuller Awakenings (2026-12-23)

Requested in writing by a human developer after a Studio playtest of D-033, on `fix/audio-lifecycle`. Every number is
**Provisional**, and nobody has heard the result yet. It replaces D-033's "a footstep for every footfall".

- **Requested.** Sounds that stop when what makes them stops, and never pile up; a footstep at every other footfall, counted
  and not timed, with one voice to a fighter; four Awakenings that are full and not hollow, still distinct, from the recordings
  the repository already has.
- **What was wrong.** Only 24 voices in all were a limit, so one cue could sound two dozen times at once; a cue asked for again
  on the same fighter lay over itself; recordings without a cut played to their end, whatever that is; an Awakening's sounds,
  a land's greeting and held loops outlived what they belonged to. The Awakenings played copies of one recording against each
  other: the brace three times within half a second under every class, the Templar's chord out of a single hum, and the
  halo's hum twice, at speeds 5% apart.
- **Agent choices, to confirm or change:**
  - The caps themselves (`SfxConfig.CUE_MOST`, `CATEGORY_MOST`, `LOOPS_MOST`, `LONGEST_MS`).
  - A surface no longer adds a second quiet sound to a step: that was a second voice. Wood, metal, water and glass keep their
    own pitch and loudness.
  - Wading is heard as footsteps; the splash of `WaterFx` is a swimmer's stroke.
  - The slot `UltVigil` is gone: it borrowed the recording of `HaloHum` and sounded together with it. `HaloHum` is now the
    loop of the Templar's Awakened form, heard by everybody near.
  - The Brawler's extra thump at the release is gone; his score begins with one.
  - What is left on the ground at every step (prints, dust, the trail) still follows every step.

### D-035 "100% computer": a showcase preset, crafted trees and layered effects (2026-12-23)

Requested in writing by a human developer, on `feat/fidelity-100-percent-computer`. Pictures only: no rule, hitbox, timing, map, class
or save format changes. Every number is **Provisional**; nobody has seen it in Studio. (D-034 is the audio lifecycle, in its own
pull request.)

- **Requested.** A fifth graphics preset that is only ever chosen on purpose, through four presses with fixed words; the richest
  light, air, water, trees, ground and effects the engine can draw on it; the lower presets as light as they are.
- **Agent choices, to confirm or change:**
  - The lighting technology (Future) is set for the whole place in `default.project.json`, because no script may change it. Every
    preset is drawn with it; the engine falls back by itself where a device cannot. This is the one change players on Low also get.
  - The guard never lowers the showcase. After six seconds under 24 fps the game offers the way back, at most every two minutes.
    It goes back by itself in one case: under 6 fps on average over the first 15 seconds with the window in front.
  - On a phone or a tablet the button is not there, and a saved choice is drawn as High and kept for the desktop.
  - The trees changed for everybody, since the baked valley is one: 31,871 parts instead of 30,864, 8,465 shadow casters instead of 8,497.
    Everything that is not a tree is where it was. `WorldConfig.VERSION` is 6: a baked place must be baked again.
  - Small amounts of ground cover and of the light that blows throw are on Medium and High as well (220 and 600 parts; 2 and 4 lights).
    Low has none.
  - Ultra goes a third of the way to the rich moods.
- **What the engine does not offer.** Real volumetric light, reflections of the scene in water, and different grading for lights and shadows
  do not exist for a game's scripts. Shafts, haze, sky reflection, water colour and coloured ambient stand in for them.

### D-036 Wave 3A: a stable base before anything new (2026-12-24)

Requested in writing by a human developer (the "FIX" specification, first of six waves), on `fix/wave-3a-stability`. No rule of the
fight, hitbox, timing, class, map or save format changes. Every number is **Provisional**; nobody has seen it in Studio.

- **Requested.** Nobody left standing in a pose; character previews that always load; a blocking shield that is there as long as the
  guard is; arrivals on solid ground and clear of things; people who walk only where there is ground; the white sheet behind level and
  XP; no sound left over in a few named cases; a calmer game in the background without the frame-rate guard judging it; ground
  detail that comes and goes softly.
- **What was wrong.**
  - *Poses.* A guard, a charge or a dive was taken down by a name looked up again: after a change of class that name meant another
    clip, and the old one went on for good. A charge that ended in an Awakening left its pose behind. A `Humanoid` or `Animate`
    script that arrived late was never heard. A dummy's joints kept the last pose, because nobody else writes them.
  - *Previews.* The figure was made once, from a body the server might not have sent yet, or only half of; and it never moved.
  - *Shield.* There was none: raising a guard drew one ring for 220 ms, on the defender's own screen only.
  - *Arrivals.* Travellers to the Ashen Arena were put into a column, those to the Amber Oasis into rubble, and several faced a wall.
  - *People.* Their round at the shrine went through the balustrades of all four avenues.
  - *Guard.* The ordinary frame-rate guard went on judging a window in the background, so alt-tab could lower any preset.
- **Agent choices, to confirm or change:**
  - A looping pose may wait 0.6 s for the server's word; a body in the air that does not move at all for 0.4 s stands.
  - The shield has a shape for each class already. The rest of the guard's look is wave 3B's.
  - Somebody who arrives may be put up to 9 studs aside and turned to the open. No shrine was moved.
  - Fewer strollers: 2, 3, 4, 6 and 8 by preset (2, 4, 7, 9 and 12 before). Birds, watchers and the training dummies stay.
  - The level toast is a white sheet too.
  - The game in the background moves its scenery 25 times a second. **Its frame rate is the engine's own:** Roblox gives a script no way to set
    it. For 3 s after coming back no frame counts against a preset.
  - Ground cover reaches further, and thins out over the outer 40 % of the way: 50, 72, 104 and 152 studs (42, 60, 84, 128 before), with the same
    number of parts.

### D-037 Wave 3B: a slide, a landing strike, a guard with weight, and a duel that goes on (2026-12-24)

Requested in writing by a human developer (the "FIX" specification, second of six waves), on `fix/wave-3b-combat-movement`. Every number is
**Provisional**; nobody has played it or seen it in Studio. No level, rank or class changes a number.

- **Requested.** A slide that is no second dash, with clean ways out of it; the orange movement trail better made, still orange; more to see in a
  guard; a strike on a hard landing that no ordinary jump sets off and no fall from a ring; ring edges that read at a glance; a fall of its own over
  the edge, as a defeat that is recorded; a rematch, the next opponent or home from one sheet; a lighter valley while a duel lasts.
- **Agent choices, to confirm or change:**
  - *C* slides. It costs 12 stamina and has its own cooldown. It may also be left for a dash or an ability, which the request did not list: a
    press that did nothing would have felt broken. A charge has to wait until it is over.
  - It never pays to slide instead of running: the cooldown sees to that.
  - The landing strike needs a second jump on flat ground (or a drop of 10.5 studs), and the server allows for seeing the body a little late.
    A parry of it stuns the one who struck, as with any blow of the body.
  - Whoever goes over the edge is out from that moment: sheltered, and able to do nothing, until the next round.
  - **The rings were not raised.** They already stand 640 studs over the valley, apart from it, and the world has 129 parts left. Their edges are lit
    by the client while a duel is on, the broken places too, so nothing was built and nothing has to be baked.
  - *Next opponent* waits without a pad, from anywhere, and can be stopped. *Return to hub* is what *Leave* was.
  - While a duel lasts, what dresses the valley is drawn to 55 % of its distance, never nearer than 95 studs, over a second and a half.
  - The white rings and flashes of the Brawler's dash gave way to the trail and are smaller.
- **Left open.** The slide has no button on a touch screen: the on-screen controls are the open touch pull request's.

### D-038 Wave 3C: persons under the armour, marks that are no discs, a fuller valley (2026-12-24)

Requested in writing by a human developer (the "FIX" specification, third of six waves), on `fix/wave-3c-visual-fidelity`. Every number is
**Provisional**; nobody has seen it in Studio. Nothing here changes a hit, a reach, a speed or a cost.

- **Requested.** Expressive anime-inspired characters; four languages of effects; organic marks instead of round ones; 20 to 30 % more to see
  between duels, without a new bake; crowns that are no balls; mountains and a horizon; richer light and moving water.
- **Agent choices, to confirm or change:**
  - Each class is one person: hair, eyes, brows, mouth and clothes of its own, under every look. Nobody chooses between them, and Roblox's own
    face and hair are hidden while one is worn. All of it is built from plain parts: no uploaded asset, no facial rig.
  - The Dawn Templar's emblem is a sun. No religious sign is used.
  - Walking is a movement of its own below a run, and each class takes a light and a heavy blow differently.
  - A figure on the floor ends exactly where the ability reaches, so it can still be read as a warning.
  - Fire chars what grew there, frost melts from its edge, lightning is gone after some three seconds, Dawn leaves a drawn sun.
  - Ground cover has about a quarter more parts: 280, 760, 1,900 and 6,500 from *Medium* up; *Low* still has none. *High* now has sprigs on its
    crowns (420 parts).
  - Twelve scenes stand off the paths (benches with a view, standing stones, lanterns, blades, a boat, bones). They do nothing and are not
    counted or rewarded; discoveries belong to the next wave.
  - Contrast, shade and shafts of light were moved a little for the shrine, the valley, the Caldera, the moor and Hollowroot, inside the limits
    that were there. The remaining lands keep the light they had.
- **Left open.** Whether the eyes sit well on every head Roblox gives a player, how far the mountains show through the haze, and what it costs
  on a weak computer can only be answered in Studio (STUDIO_TEST_PLAN S52).

### D-039 Wave 3D: introductions, the ice on Mirrormere, and a valley that answers (2026-12-24)

Requested in writing by a human developer (the "FIX" specification, fourth of six waves), on `fix/wave-3d-world-immersion`. Every number is
**Provisional**; nobody has seen it in Studio. No level, speed, blow or cost changes, and nothing gives XP.

- **Requested.** A short introduction, easily skipped, the first time a class enters a land; class interactions with the land; a Rime Warden who
  walks on Mirrormere outside combat; people and dummies that react; optional discoveries that give only things to wear.
- **Agent choices, to confirm or change:**
  - The introduction comes when the player **first stands still** in a land, not at its border, so that nobody who runs is stopped. It does not
    come while another fighter is within 60 studs. The shrine has none, because the drop opens on it, nor have the woods and the outer rim.
  - It lasts 2.75 to 3.25 seconds with the way back. With reduced motion only the gesture is played.
  - The lake holds a Rime Warden in the server's physics, through collision groups, and nobody else. The first blow, a duel or an Awakening drops
    them into 2.5 studs of water. They may still strike or dash there, and lose the ice when a blow lands.
  - What a land is to a class (`World/Affinities`): fire is at ease in the Caldera, the dunes and the glass and cold in the snow, at the lake and the
    falls; frost the other way round; lightning at ease on the heights and uneasy in the wet; light at ease in the sun and drawn to the dark.
  - Nine titles are found, not won: eight places and one courtesy. The courtesy and four places are open to every class; each class has
    one more of its own. Four of them with one class open the drop colour *Wanderlight*. They belong to the class that found them, like every title.
  - The wardrobe's hints are all that is said about them. The profile counts them and does not say how many there are.
- **Left open.** Whether an introduction is welcome or in the way is a question for players. There is no switch for it but reduced motion.

### D-040 Wave 3E: a thousand levels of looks, gestures and rank (2026-12-24)

Requested in writing by a human developer (the "FIX" specification, fifth of six waves), on `fix/wave-3e-progression-expression`. Every number is
**Provisional**; nobody has seen it in Studio. No level changes health, damage, speed, reach or a cost (tests/LevelParity.spec).

- **Requested.** Levels to 1,000 with saves kept; cosmetic milestones all the way; many more signature emotes that never hold anybody in a
  fight; a small crest in place of the rings round high-ranked fighters; a better wardrobe and level-up notice.
- **Agent choices, to confirm or change:**
  - **The curve was bent.** Continued as it was, the second 500 levels would have asked some 9 million XP. From level 100 the steps now grow
    slowly: about 57,000 XP to level 100, 665,000 to 500, 1,694,000 to 1,000. At some 200 XP for a duel of three minutes that is about 14, 166 and
    424 hours, for each class. Every save keeps the level it had and how far into it it was, so a level 500 stays a level 500.
  - The save has a new version number (4). While a new server and an old one run side by side, what somebody earns on the old one after they
    have been on the new one is not kept. The other choice would have let the old server cut levels off.
  - XP for practice and quiet places: 150 for each of the five things on the training floor's list, 200 for each quiet place, once to each
    class. D-039 had said the quiet places give no XP; the specification for this wave asks for it.
  - 32 new outfits (144 in all, nine sets a class), ten hairstyles, ten accessories, 26 new emotes (18 for everybody, two for each class), six idles, seven
    victories, seven entrances, eight trails and ten cards, besides more titles, falls and drop colours. No two unlocks are more than 50 levels apart.
  - Six gestures are in the row at a time. The six there were are free from the start.
  - Every class has rank names of its own. The insignia gains a part at 100, 250, 500, 750 and 1,000.
  - The crest is hidden in combat, in a duel, in a dive, during an Awakening and in first person, and goes with the "Name tags" setting. The outline
    round high-ranked fighters went with the rings.
  - The name over a head is a white card now, like every other sheet, and shows the card its player chose.
  - A landing's effect stops growing at level 500, where it was finished before.
- **Left open.** Whether the pace is right can only be told by people who play. Trails show on a slide and a dash, not on a run.


### D-041 Wave 3F: lessons, Awakenings one can see through, and a last sweep (2026-12-24)

Requested in writing by a human developer (the "FIX" specification, last of six waves), on `fix/wave-3f-tutorial-polish`. Every number is
**Provisional**; nobody has seen it in Studio. No blow, cost, level or speed changes, and the baked valley is as it was.

- **Requested.** An optional tutorial of ten steps, learned by doing, never forced on anybody and always there again; an audit of the four
  Awakenings for what they hide; a last sweep of the interface, the presets, memory and play between several people.
- **Agent choices, to confirm or change:**
  - Only somebody who chose their first class a moment ago is asked, once, when they have landed. The start menu has a second button, *PLAY WITH
    LESSONS*, and the settings a page, *Learn*, with all ten and each alone.
  - A lesson blocks no key, locks nothing and gives nothing: no XP, no title. The sheet goes away for a duel and comes back.
  - Guard, parry and the press kept through a stun are practised against the training dummy, which plays back what the player recorded on it.
  - Whether somebody has done the lessons is not saved.
  - **Awakenings.** The shock wave was a filled disc of light up to 159 studs across: it is a running rim now. The sun behind a Dawn Templar was
    a disc of up to 44 studs: it is drawn in lines, with the sky between them. A Volt Herald's clouds were balls of 25 studs: each is a bank of
    three smaller ones. The white heart of the Inferno Brawler's column rises over his head after half a second, where it had hidden him, and
    whoever he faces, for six.
  - Announcements and the strip with the keys are white sheets, like everything else.
- **Found and repaired.** Each Awakening left a listener on the fighter until that body was gone.
- **Left open.** Whether the lessons are clear to somebody who has never played, and how the four Awakenings look with real light
  (STUDIO_TEST_PLAN S55).


### D-042 Overhaul, wave 1: only what players can reach stays (2026-12-24)

Requested in writing by a human developer (the "Comprehensive quality, visual and architecture overhaul", first of eleven waves), on
`overhaul/wave-01-dead-code-purge`. Nothing players can see or do changes.

- **Decided by that developer, asked before it was done:** the Water kit, the Fire + Water = Steam reaction and the four classes nobody could
  choose (Tidal Duelist, Tempest Dancer, Stone Warden, Eclipse Sovereign) are removed. They came only from a Studio command. This supersedes D-007,
  D-008 and D-009 and the second style of PHASE3_PLAN A2. The tag `backup-pre-overhaul-2c77c69` holds the code.
- **Removed with them,** because nothing else used it: a class without a style, a style that cannot awaken, a status without damage, the Light ult.
- **Also removed,** each with nobody to call it: combo styles no attribute ever chose, 61 clips (48 of them class or combo-style variants), four Inferno
  effects, five sounds of an "evolved" kit, accessory clearance, clip aliases, twelve asset slots, fields, attributes and functions.
- **Kept on purpose:** the slots for uploaded animations and sounds, `FrameTimings` and the animation player behind them (the pipeline of
  ASSET_PIPELINE); the server gate, off until a human turns it on; the Studio self-test, which now runs with the Brawler's kit.
- **From now on** `tests/DeadCode.spec` fails on a module nobody loads, a function nobody calls, an attribute nobody reads and a clip nobody plays.
- **Left open.** Many documents under `docs/` are dated reports and hand-offs of both developers. They stay until the developers decide which to keep.


### D-043 Overhaul, wave 2: every class its own level (2026-12-24)

Requested in writing by a human developer (second of eleven waves), on `overhaul/wave-02-per-character-levels`. No combat number changes and the save keeps
its version (4): saves already held XP for each class, and an old save with one level already gave it to the Inferno Brawler alone.

- **What did cross over, and no longer does:**
  - **The Studio preview.** PLAY in Studio put every class at level 1,000, and `/lvl` moved all four. A preview belongs to one class now.
  - **XP earned while the save was still being read** went to the Inferno Brawler, whatever class was being played, and was lost where that one had more
    already. It waits, and is paid to the class the save names.
  - **A change of class could look like a level gained** to others, because the new level was published before the new class; and after a change
    between two classes of one level, the next real gain was not shown.
  - **Runs:** parries and duels won in a row, begun as one class, counted for the title and the record of another.
- **Agent choices, to confirm or change:**
  - PLAY in Studio enters at the real level. The cap is one command away, or an attribute of Workspace.
  - Treasures and shrines stay found for the whole player, once. Their XP goes to the class that found them.
  - Beating the same player again soon is worth less whichever class one does it with, so that changing class is no way round it.


### D-044 Overhaul, wave 3: the shrine on its hill, and a larger valley (2026-12-24)

Requested in writing by a human developer (third of eleven waves), on `overhaul/wave-03-elevated-spawn-and-scale`. No combat number changes. The world is
version 7: **a place baked before must be baked again.**

- **Why it felt sunken and small:** the floor everybody lands on was y = 0 and the valley around it lay at 13; three terraces rose round it to 10 with walls
  above that, so no bearing from the floor was open. The realms began 40 studs behind the last terrace.
- **What stands there now:** the same floor at the same height, with its terraces stepping *down* and outward, on a hill of three benches. The valley floor lies
  about 50 studs below. A road of stone stairs goes down each side: three flights and two landings, no step higher than one walks.
- **How the land grew:** every realm kept its own shape and moved outward as a block (96 studs on the axes, 107 on the diagonals). The ring stands 672 studs out
  instead of 576: 2.08 million square studs inside it instead of 1.59. Between the realms there is open valley with terraced downs, the
  mountains are higher, and the far ridges rise with them.
- **Same budget:** 31,921 parts (31,871 before). The stairs cost 180, paid for by three trees at the kerb, twenty shrubs and fewer foundations.
- **Agent choices, to confirm or change:**
  - The Sunken Confluence is now called *The High Confluence* (shrine and biome). Its saved id did not change.
  - No tree is sown within 205 studs of the shrine, so that the view stays open; six stand on the first bench, below eye level.
  - The river ends in a small pool at the foot of the hill. It used to run up to the shrine.
  - Runs to the realms are about 100 studs longer. The best times of *Run to the Source* were set on a shorter course and are kept as they are.


### D-045 Overhaul, wave 4: landmarks in layers, light as an accent (2026-12-24)

Requested in writing by a human developer (fourth of eleven waves), on `overhaul/wave-04-world-visual-overhaul`. Nothing moves and no rule changes. The world
is version 8: **bake again.**

- **How it was judged:** every landmark was drawn from the built parts, near and far, before and after. What looked crude: long blank walls round the
  shrine; watchers made of stacked boxes; an altar one runs past; roofs that hung in the air over their brackets, with a bare gable; halls and
  a pagoda base without foot or cornice; windows and a lava floor that were sheets of pure light (one of 7,700 square studs); moss like green plates.
- **Changed:** the shrine's walls have a foot course, piers and framed fields; its stairs have copings and newels. The watcher is a robed figure under a wide hat.
  The 29 discovery shrines have a turned foot, a banded stem and three bronze arms round the crystal. Roofs have rafters, gable boards and a plate that
  meets the posts. Halls, the pagoda, the colonnade in the dunes, the arena's entrance and the duelling rings have feet, cornices, piers or kerbs.
- **Marks that read as crosses are gone:** the light on the shrine's pillars, the runes in its floor and the spine of the seal. A test looks for them.
- **Light:** no glowing face is larger than 30 square studs. Lava is molten rock with a lamp over it. Foam is no longer plastic.
- **Paid for with parts nobody missed:** lantern caps of two turned squares instead of four horns (232 fewer), a third of the roadside grass (the client's
  own ground cover grows there), far pines of three triangles instead of four, moss pads. 31,829 parts; fewer than 8,500 cast a shadow, as before.
- **Agent choices, to confirm or change:** the watcher's hat, the lozenge over a bar as the shrine's mark, the green shoulder of the hill.


### D-046 Overhaul, wave 5: clothes that fit (2026-12-24)

Requested in writing by a human developer (fifth of eleven waves), on `overhaul/wave-05-character-models-and-clothing`. Only the client changes: no combat number, no
save, no new bake.

- **Why clothes overlapped:** a square body has arms exactly as wide as the room beside the chest, and every piece's size was typed by hand. Measured over
  every set with every hairstyle and extra: 14,805 pairs of faces on one plane. Now none.
- **Why they trembled:** what hangs and turns was moved by rewriting the offset of its weld every frame, and each time the physics put the whole body together
  again. It moves by the transform of a motor now.
- **Changed:** arms and legs are drawn a fifth slimmer on screen and weigh the same. Sizes come from one table of layers. The four outfits are new:
  a fighter's open vest, bandaged fists and gathered trousers; a rider's jacket closed off centre with a split collar and points behind; a winter robe with a crossed collar,
  fur and skirts to the shin; a templar's coat under gorget, breastplate and lames, with tabard and cape. All 22 pieces of armour that touch them were refitted.
- **Materials:** gilded ceramic is marble instead of smooth plastic. Cloth, leather, metal and light are told apart in every outfit.
- **The waist is empty in front,** for the sign of rank of wave 6.
- **Agent choices, to confirm or change:** the slimmer limbs; up to 84 small blocks for a person near by (56 before), 101 at most with armour (80 before), and
  fewer from afar; the great fan and the war banners take the place of the sun crest, which stood in the same spot.


### D-047 Overhaul, wave 6: the rank is worn (2026-12-24)

Requested in writing by a human developer (sixth of eleven waves), on `overhaul/wave-06-worn-rank-progression`. Looks only; no save and no bake changes.

- **Gone:** `Vfx/RankCrest`, the insignia that floated beside the shoulder, with its flourish after a duel and its part of the *Name tags* setting. The
  insignia is still drawn on the profile and the duel's ribbon.
- **In its place a sash,** part of the clothes and one make for each of the fourteen ranks: raw linen in one knot below level 100, with a woven bar for each rank;
  from 100 the class's own colour with a line and two loops; from 250 a braided cord with ferrule and tassel; from 500 a second layer and seams of metal thread; from
  750 a clasp and a second cord; at 1,000 one lit thread, the class's sign lit in the clasp, and a third end.
- **Whose rank:** the level the server publishes for the class being played. The picker shows each class in the sash of its own level.
- **Agent choices, to confirm or change:** belts and sashes that belonged to a set of armour give way to it, so that a waist has one thing round it; the sash is seen
  in a fight, where the crest was hidden, because it lies inside the silhouette.


### D-048 Overhaul, wave 7: a walk that stands on the ground (2026-12-24)

Requested in writing by a human developer (seventh of eleven waves), on `overhaul/wave-07-locomotion-animations`. Looks only: no speed, no rule, no save.

- **Why it looked stiff and skated:** each leg was a pendulum on a sine, and arms and torso swung exactly in step with it. A foot on the ground slid by 17 to 83 % of the
  ground's speed, depending on the class; now by 4 to 23 %, and by 13 % at most at an ordinary pace. Backwards and sideways a fighter played the forward run. A landing on the
  run froze the legs in a squat while the body went on. The fighters of others were moved by a second copy of the same code.
- **Now** the feet are led and the legs follow from them; a heel lands, a foot rolls off its toes; hips sink over the leg that carries and lean over it; shoulders
  come a moment after the hips and elbows after the shoulders. One goes backwards and sideways on legs that do so, and leans into a turn.
- **The four ways of going stay** (swagger, balls of the feet, glide, march): the numbers of `GAITS` and `WALKS` did not change.
- **Slower paces take shorter steps instead of slower ones** (3.2 a second at 9 studs a second, before 1.8), because a leg of 1.75 studs cannot be down for longer. Every
  other step is still the one that is heard.
- **Agent choices, to confirm or change:** the cadence at low pace; no squat on landing while running; how far cloth swings.


### D-049 Overhaul, wave 8: a slide keeps the speed one comes in with (2026-12-24)

Requested in writing by a human developer (eighth of eleven waves), on `overhaul/wave-08-slide-momentum`. Every number is **Provisional**.

- **Why it felt like a cap:** every slide began at 24 studs a second and was pushed to 50, whoever came in and however. A sprinter (29) was braked first; a dash could not
  go over into a slide at all; the ground did not count, and running up a hill at that speed was taken for a jump, which ended the slide.
- **Now** it begins at the speed the body has, the push comes on top, and the floor wears it down on one curve. Down a hill it runs on, up a hill it dies.
- **A slide may cut a dash short.** Nothing else may. It costs what it always cost and has its own cooldown.
- **Unchanged:** the length (720 ms), the cooldown, the cost, what it may be left for, and the slide of a sprinter on level ground (23 studs, as before). Slide after slide is
  still no faster than running.
- **Agent choices, to confirm or change:** a slide from a stand is a little shorter than before (20 studs, before 22); a dash counts in full until it is over, also in
  its last 70 ms, which are a brake; dash and slide together go 52 studs for 26 stamina.


### D-050 Overhaul, wave 9: a charge gathers faster on home ground (2026-12-24)

Requested in writing by a human developer (ninth of eleven waves), on `overhaul/wave-09-home-biome-charge`. The number is **Provisional**.

- **What:** *R* gives energy and Awakening meter 1.5 times as fast in a land the class is at home in: 22.5 energy and 6 meter a second, before 15 and 4. The startup, the recovery and
  what a charge can be punished for are the same.
- **Where:** the lands that already greeted a class as home (the place gestures): the Brawler in the Caldera, the Dunes and the Glass Flats; the Herald on Skybreak, the Moor
  and the Flats; the Warden in Frostveil, on the Mere and at the Cascades; the Templar at the shrine, in Lantern Vale and in the Dunes. Three each.
- **Never in a duel.** The rings hang over the valley, so by the map one of them would be somebody's home.
- **Found on the way:** the Awakening bar did not show a charge at all until it was over; a bar jumped back a little when a charge ended; pulses and hum went by three clocks
  of their own. They all read one now.
- **Agent choices, to confirm or change:** 1.5; three homes and not one; that the shrine, where everybody arrives, is the Templar's; the words HOME GROUND under the energy bar.


### D-051 Overhaul, wave 10: a land is shown when one sets foot in it (2026-12-25)

Requested in writing by a human developer (tenth of eleven waves), on `overhaul/wave-10-cutscenes-overhaul`. Looks only: nothing on the server changed.

- **Why it hardly ever came:** the introduction of a land waited until somebody had been in it for 0.8 s and then stood still for 0.45 s with nobody within 60 studs, and was 2.5
  seconds of their own face. The land was not in it.
- **Now** it begins with the first step, also in the middle of a run, and is a tour of 10 to 15 seconds: up like a crane, out to what the land is known for and round it, back to
  the fighter's face and home, in one curve. The shrine has one too, after the first landing: its hill from outside, with the valley round it.
- **The body comes to rest by itself.** A key already held is no answer; any key after that ends it at once.
- **Once for each land and session.** Another class of the same player gets the old short greeting there.
- **Agent choices, to confirm or change:** that the body stops, because "forward" means something else to a camera that is elsewhere; that somebody close by no longer keeps it from
  beginning, only a fight does; that whoever is hit during it has their camera back in 0.18 s.


### D-052 Overhaul, wave 11: no more than one can hear (2026-12-25)

Requested in writing by a human developer (last of eleven waves), on `overhaul/wave-11-audio-overlap-purge`. No sound was added, removed or replaced.

- **What still piled up, and why.** Every limit was on a cue, but each class has cues of its own: four classes could Awaken, swing and cast on top of one another without any
  limit noticing. The hum of a charge was made outside the one owner: six fighters, six hums. A voice that was fading counted for nothing. A repeating key made its sound start
  over twenty times a second. And one's own sound made way for a stranger's across the valley if that was newer.
- **Now** the kind of sound counts, and whose it is. A body has one swing, one breath, one Awakening at a time, and its next takes over from its last. At most two Awakenings are
  heard, and one's own always is.
- **Agent choices, to confirm or change:** the numbers of each family; that of more than three charges only the nearest hum; that wind and music step back for a greeting.
- **Left open:** all of it is counted, none of it was heard. How it sounds only a person can say, and most cues still borrow a recording.


### D-053 CI runs the tests in two parts side by side (2026-12-25)

Requested by a human developer, on `go/ci-split-tests`. Nothing about the game changed.

- **Why:** one job did everything one after the other and has a limit of 15 minutes. On a slow machine the tests alone took over 14, and runs without a single failure were cut off.
- **Now** `static` (format, lint, types, build) and the two parts of `tests` run at the same time, each with the same limit of 15 minutes. `lune run test --part=1/2` deals the specs
  out, longest first, so every spec is in exactly one part. `lune run check` on one's own machine still runs everything.
- **The required job is still called `check`** (D-017). It runs last and always, and passes only when both others succeeded: failed, cancelled or skipped is a failure.
- **For more room later:** add a number to the list `part` in `.github/workflows/ci.yml`. The number of parts follows from it.
