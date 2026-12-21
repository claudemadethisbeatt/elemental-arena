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

### D-029 HUD design system and redesign (Proposed, an agent proposal)
- From the project lead's creative direction of 2026-12-21 (HUD redesign only). Recorded for approval; **not** a decision.
- One design system for the whole HUD: tokens in `Hud/HudStyle` (charcoal `#111214` and `#292B30`, off-white text
  `#F3F2EB`, muted `#8C9097`, one accent per element: Fire `#FF7737` / `#E3462D` / `#FFC16A`, Water `#37C8ED` /
  `#1975D1` / `#B2F0FF`), slanted bars as the signature shape, heavy italic numbers, sharp corners, no gradients or glow.
  A style's color comes from its abilities' element (`HudFeed.element`), so a new style needs no HUD change.
- Icons are original primitive shapes in `Hud/HudIcons` (no uploaded images, no asset ids). A human may replace one
  with an uploaded image later.
- Layout: health at the top left; on desktop the abilities are a hotbar row at the bottom center, on touch a 2 x 2
  block or a column; the Awakening meter and the energy bar side by side at the bottom center; the status chips are
  part of the health header (the `StatusPills` widget is gone).
- Terms: the mechanic is "Awakening", the key "AWAKEN", a full meter "AWAKENING READY", the active state "AWAKENED",
  Inferno's transformation "Inferno Awakening". Internal identifiers keep their names.
- Questions for the project lead: the hotbar on desktop (instead of the right-hand column), the off-white health fill,
  the 10-cell Awakening gauge, the docked editor panel, and whether to add widget locking (not built).
- Life pass (the project lead's follow-up of 2026-12-21, still Proposed): the "no gradients or glow" rule is relaxed
  for motion that answers an event or shows a resource (health colors mint `#3DF2A6`, amber `#FFD34D`, red `#FF3B4E`;
  energy flow; Awakening flames). Idle motion stays faint and slow; the strongest effects mark important events. A
  hit counter (confirmed hits only, no gameplay effect) and small damage numbers are added. Every decorative motion
  scales with `HudStyle.MOTION.INTENSITY`. Questions: the colorful health fill, whether damage numbers stay on by
  default, and whether casting without enough energy should give feedback (that needs a server "refused" event, a
  network contract change; not built).
- Premium restyle, "colorful minimalism" (the project lead's art direction of 2026-12-21, approved as a static
  mockup with "Build it"; the look itself is still Proposed). It replaces the charcoal look above:
  - No black panels. Text with nothing behind it has a thin ink outline (`HudKit.outline`). The only surfaces are the
    ability strip's translucent wine band, bar tracks and small solid chips.
  - Warm palette: ink `#1B0912`, wine `#2A0F1F`, text `#FFF7EC`. Each element has a four-part color identity used as
    filled gradients: Fire red `#FF2E4D`, orange `#FF7A1A`, gold `#FFC93C`, hot `#FFF1C9`; Water `#3878FF`,
    `#2FC6F0`, `#9CF3FF`, `#EAFBFF`. Energy is spark yellow (`#FFB01A` to `#FFE14D`); health keeps the mint fill.
  - Type: Oswald (upright) for every number, Titillium Web bold italic for events and titles, bold for labels.
  - Desktop and Minimalist use a dock: the ability strip hangs under one line (80 % of the screen's height), the
    energy rail and the Awakening gauge stand on it, and the AWAKEN control is a diamond gem at the strip's right end,
    as tall as the strip. The line is high enough that the dock holds together on every screen size the layout tests
    check; a lower dock would need pixel offsets in the layout model.
  - Questions: the Water colors (only Fire was mocked), the gem duplicating the gauge's percent, letter tracking
    (Roblox has none; some labels use spaced letters), and the layout of touch tiles (not mocked).
- Second pass (the project lead's review of the restyle, 2026-12-21, still Proposed):
  - The desktop dock moves to the bottom margin. A widget can be `docked`, so the meters stand on the
    strip at every screen size. This replaces the 80 % dock line above.
  - Larger boxes and type: a 700 x 72 strip with 17 px ability names, 350 x 48 meters, a 200 x 84 hit counter.
  - Health number and bar are one object. The energy meter has a large label, the value with `/100` and a charging cue.
  - The Awakening percent and seconds are shown only by the gauge; the gem shows a flame emblem. Flames grow with the
    meter from the first points, and a one-time banner announces a full meter.
  - Activation feedback on a cast, animated gradients, a bigger hit counter.
  - Original illustrations for Ignition Fist, Crimson Rush and Infernal Roar are in `art/icons/`. They show in game
    only after a human uploads them (`Config/HudImages`); until then the shape icons stay.
  - Questions: the banner, and whether the other icons should be illustrated too.
- Art-direction correction (the project lead, 2026-12-21: the second pass read as over-styled and artificial; "less
  decoration, more personality, better composition"; still Proposed). It replaces the two bullets above wherever they
  disagree:
  - Flat and upright: no slant, stripes, sheen, sweeps, sparks or decorative gradients. Plates are one neutral dark
    (`#15141C`) with 8 px corners; bars are one solid color with 3 px corners.
  - Two families: Oswald for every value, Builder Sans for every word. A soft, thin text outline.
  - Color is chosen, not spread: health mint, amber or red; energy yellow; the style's accent on icons, the tile's
    bottom line, the Awakening bar and the pips.
  - One ability tile on every device, AWAKEN included (it fills with the accent when ready). The diamond gem and the
    wine band are gone.
  - Both dock meters are the same face: name, value, bar. Small flames still grow behind the Awakening text, and the
    ready banner is plain.
  - New shape icons for Ignition Fist, Crimson Rush, Infernal Roar and Awaken, visible without any upload. The
    illustrations in `art/icons/` were drawn for the previous look; do not upload them before they are redrawn.
  - Desktop health sits at the bottom left, level with the hotbar, and steps above the dock on a window too narrow for
    both. It replaces the top-left default. Touch, tablet and the other presets keep their places.
  - The HUD measures its own ScreenGui as the screen, so Roblox's safe area is taken as it is.
