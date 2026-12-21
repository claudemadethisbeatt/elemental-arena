# Fighting styles

Status: **Proposed.** An agent proposal for Developer 1, written from the code on `go/inferno-sprint`. No part of
it is a human decision, nothing here has been played in Studio, and every future style below is an idea, not a
commitment. The only decision text is [DECISIONS.md](DECISIONS.md) D-022 (fighting styles by power attribute). Numbers
live in `src/shared/Config/`; this file quotes only what an argument needs.

## 0. Terms

- An **attribute** says what a fighter's powers are (Fire, Water, Lightning, Anti-Magic). A **fighting style** says how
  those powers are used: range, rhythm, movement, defence. Several styles can share an attribute (section 5).
- The five categories of D-022 (Elemental, Supernatural, Arcane, Physical, Specialized) organize the roster. They are
  not rules, and nothing in code reads one.
- There is no universal power framework. A style states its own rules. A Physical style needs no element, status or
  resource, and an Arcane style does not have to react with Fire. Code grows only by what two real styles prove they
  share.

## 1. Readiness checklist

A style is ready for a private playtest when every line has a written answer, and ready to keep when playtests back the
answers. "None" is a valid answer to 12 and 13.

1. **Attribute and category.** One of each.
2. **Archetype.** One sentence: the fantasy and the role in a fight.
3. **Mechanical identity.** What this style does that no other does, visible in rules and numbers. Test: remove every
   particle and sound; can a player still tell the style apart by how it plays?
4. **Strengths.** Two or three, each tied to a mechanic.
5. **Weaknesses.** Two or three an opponent can actually exploit: a range gap, a punishable recovery, a missing tool.
   "A little less damage" is not a weakness.
6. **Primary engagement strategy.** How the style starts, keeps and ends a fight.
7. **Defensive opportunities.** What it does under pressure besides the shared block and dash.
8. **Ability roles.** Each ability has its own job, and the light combo stays useful beside them (D-022).
9. **Presentation identity.** Silhouette, colour and timing language readable at a distance, including startup, active
   and recovery cues. Placeholders are fine for a playtest. No asset ID enters Config before a human uploaded the asset.
10. **Skill floor.** What a new player does with the light combo and one ability.
11. **Skill ceiling.** What a practised player does that a new one cannot, from timing, spacing and defence, not from
    harder inputs.
12. **Potential Awakening identity.** One sentence, not built. It should change how the style plays, not only raise
    numbers.
13. **Attribute interactions.** Statuses and reactions it takes part in, and who can trigger them when.
14. **Counterplay.** Every major offensive ability (anything that damages, stuns, pushes, or carries its caster into
    range) has at least one counter the defender can name, with the cue that tells them to use it. Counters come from:
    positioning, timing, blocking, movement, avoiding the engagement, exploiting recovery, recognising startup. Check
    that the numbers allow it: the cue is visible long enough to answer, or the counter does not depend on seeing it.
    A counter that works against everything is a gap in the design, not counterplay.

Not required of any style: a passive, a resource, an Awakening, an elemental interaction.

## 2. Inferno Brawler against the checklist

Read from the code and D-022. "Met" means on paper; nobody has played it.

| # | Verdict | Evidence and gap |
|---|---|---|
| 1 | Met | Elemental, Fire (D-022). In code only the attribute exists: `element = "Fire"` on its abilities and the Burning status. Category and style name exist nowhere in code. |
| 2 | Met | Fast, close-range flame martial arts. "Fast" is only partly in the data (0.10 s light startup, a lunge, the shared dash); no other style exists to be fast compared to. |
| 3 | Partly | Burning on the fourth hit and on every ability, and three distinct roles. But Burning is small (6 damage over 3 s, against 100 health, refreshed and never stacked), so an identity resting on it may not be felt. Unknown until played. |
| 4 | Met | Closing (Crimson Rush), extending (Ignition Fist, whose stun is meant to let a light attack land), separating (Infernal Roar's knockback). |
| 5 | **Not met** | Nothing in the data makes the Brawler fragile: same health, block and dash as any future style. The real gaps are structural (cooldowns of 4, 8 and 11 s, nothing past 24 studs, recovery after a whiff) and only matter against a ranged opponent, who does not exist yet. |
| 6 | Met | Rush in, light combo, Ignition Fist to extend, Roar to separate or finish. |
| 7 | **Not met** | No style-specific defence. Roar separates only when it hits an unblocked target. A glass cannon may be the right trade, but it is untested and probably the first thing a playtest judges. |
| 8 | Met, with a caveat | Three clear jobs. Roar is a Wave; Fist and Rush are Strikes. All three share one status, so the roles differ by range, cast time, lunge and knockback, not by mechanic. Acceptable for the first style; a second style that differs only this way would be shallow. |
| 9 | **Not met** | Placeholder parts and emitters in `Client/Feedback/FeedbackController`; no animation, sound or uploaded asset. |
| 10 | Met | One button gives a four-hit combo that ends in Burning. |
| 11 | Open | Candidates: Ignition Fist timing, the recovery cut of D-021, spending the 8 s Rush well, reading Roar's cast. Selective recovery canceling is only Proposed in D-022. |
| 12 | Recorded | D-022's Inferno Awakening is a damage and Burning boost plus empowered variants: a stronger Brawler, not a different one. Revisit when it is built. |
| 13 | Partly | Steam needs a victim who already carries the other element's status. Against a Water fighter in a duel neither does, so no Steam ([ABILITY_ARCHITECTURE.md](ABILITY_ARCHITECTURE.md) section 4); it works with three or more players. Blocking does not stop Burning (the status still applies to a blocking victim). |
| 14 | Met on paper | See below. |

Counterplay by the numbers:

| Ability | Counters | Note |
|---|---|---|
| Light hits 1 to 3 | spacing, block, dash away | Startup (0.10 to 0.12 s) is too short to react to by sight; the counter is spacing or holding block. |
| Finisher | spacing, dash, punish its 0.60 s recovery | Block cuts the damage but not Burning, so block alone is a partial answer. |
| Ignition Fist | spacing (6 studs), block | Short cast, short reach. |
| Crimson Rush | spacing beyond the lunge, block, punish 0.25 s recovery and the 8 s cooldown | The lunge is the cast, so the defender must act on the wind-up cue, not on seeing the lunge. |
| Infernal Roar | sidestep or dash across the lane, block (stops the push), punish 0.35 s recovery | Readable 0.40 s cast, 9 studs wide. |

Every row has a counter; whether the cues read and the windows are long enough is a Studio question. **Verdict:** the
Brawler meets the checklist on identity, roles and floor, is thin on weaknesses, defence, presentation, ceiling and
interactions, and has never been played. It is the first style to measure the checklist with, not yet proof that the
checklist is met. Nothing should be added to it before it is played; items 5 and 7 are the likely first changes.

## 3. Expansion path

### 3.1 What a style definition contains, and what exists today

| Part | Today | Note |
|---|---|---|
| Id, display name | none | Ability ids are global keys of `Config/Abilities.defs` and the client looks abilities up by id, so they must stay unique across styles. `Elements.displayName` names an attribute only. |
| Attribute | `Config/Elements` (`ElementId` is `"Fire" \| "Water"`; palette, identity), `element` on every ability and every status | Only elemental attributes can be expressed (3.3). |
| Category, archetype | none | Docs only. Add nothing to code until something reads it. |
| Abilities | `Config/Abilities.defs`, data | Three shapes: Projectile, Wave and Strike (a blow that lands at once, Phase 2.6), all a flat line along the aim. Optional `lungeStuds` and `knockbackStuds`. No self effect, ground zone, pull, teleport, summon, parry or buff. |
| Loadout | `Config/Styles` `loadout` per style (the Brawler's three; `duo` for the Studio self-test), built in A1 | Per fighter: `Entry.style`. `Abilities.inSlot(slot, loadout)` takes the style's list. |
| Combat config | `Config/LightCombo`, `Config/Dash`, `Config/Block`, `Config/Combat` (max health) | All data, all global. One combo config serves every fighter. |
| Movement | `Config/Dash`, global; a lunge reuses the dash numbers; walk speed is not configured anywhere | A style cannot yet move differently except through its abilities. |
| Presentation | colour from `Elements.palette` by the ability's element; the Burning flame is hard-coded | No animation, sound or effect IDs. Soaked is published as an attribute but nothing in the client draws it. |
| Passive | none | `Elements.kit.passive` is a stale name read by nothing. |
| Resource | none | A fighter has health only. |
| Awakening | Inferno Awakening on G (meter, 20 s state, three variants) | Built 2026-12-20, Provisional, never played: AWAKENING_AND_INTERACTIONS.md 1.6. |

**Stale `kit`.** `Element.kit` (a passive, exactly four ability names, an ultimate: Ember Burst, Flame Rush, Blazing Arc,
Inferno Field, and so on) is read by no runtime code. Only `tests/Config.spec.luau` reads it, and asserts four abilities,
a passive and an ultimate per element. Adding Lightning would force inventing a four-ability kit to pass that test. The
kit belongs to a style, not an attribute: remove the field and its assertions in the PR that adds the first new
attribute, and say so in that PR.

### 3.2 Hard-coded to the Brawler today
> **Update (PHASE3_PLAN A1, built; S22 Part A re-run on it: 338 of 338, developer-reported):** items 2, 3, 4 and 6 of 3.3 are done: `Config/Styles` holds each style's `loadout` and `combo` (the Brawler's, and the self-test's `duo`); `Entry.style` is set at adoption; the module-level `loadout`, the `brawler` flag and the melee gate are gone; `LightCombo.advanceAll` takes each slot's combo; `Styles.check` validates every style. The Studio command is `CombatDebug:Invoke("style", "", id)`. The text of 3.2 is the state before A1.

- `Server/Combat.luau`: module-level `loadout` and the `brawler` flag; `Combat.ability` reads that one loadout;
  `resolveHit`, `sync`, `lightAttack` and `Combat.start` use the one `LightComboConfig`; the melee gate
  `if brawler then stage.status` exists only so the duo self-test keeps its old numbers; dash, lunge, knockback and
  block read the global configs; `adopt` reads the global max health.
- `Shared/LightCombo.advanceAll(slots, config, now, resolve)` takes one config for all fighters. `request` and `advance`
  already take it per call.
- `Config/Input` binds keys 1 to 3 to slots 1 to 3 for everyone, and `Contract.MAX_SLOT` is 3. Both are fine for any
  style with three abilities or fewer.
- `Client/init.client.luau` aims abilities along the camera's flat look direction and dashes along the move direction.
  Every ability fires toward where the camera points.
- `FeedbackController` colours by `Elements[def.element].palette[1]` and only has a Burning body cue.

### 3.3 Minimum work to add a second style (Tidal Vanguard as the example)

Data, no interface change:

1. `src/shared/Config/Abilities.luau`: add the three abilities, all in existing shapes. Water, Soaked and Steam already
   exist, so `Elements`, `Statuses` and `Reactions` do not change.
2. New `src/shared/Config/Styles.luau`, a frozen table with one entry per style. The smallest useful shape:
   `{ id, displayName, attribute, loadout, combo }`, where `combo` is a table of the existing `LightCombo.Config` type.
   The Brawler's entry points at today's `Config/LightCombo` table; `loadout` leaves `Config/Abilities`; the duo pair
   stays as a test style so the self-test still reaches Steam. Category and archetype stay in this document.

Small interface change, as a pull request both developers see (shared schemas):

3. `Shared/LightCombo`: the config becomes per fighter (`Slot` carries its `config`, or `advanceAll` takes a lookup).
   `tests/LightCombo.spec.luau` and `tests/Block.spec.luau` call `advanceAll` nine times between them; those change
   mechanically.
4. `Shared/Abilities.check`: validate every style's loadout and combo instead of two fixed lists; `tests/Abilities.spec`
   follows.
5. Only if the HUD wants per-style labels or icons: a `CombatStyle` character attribute (INTEGRATION_CONTRACTS section 3
   already lists a per-element attribute as Proposed, waiting on Q-03). Skip until Developer 2 asks.

Server and client, Developer 1:

6. `Server/Combat.luau`: `Entry` gets a `style`; `adopt` sets it (default Inferno Brawler); `ability`, `resolveHit`,
   `lightAttack` and `sync` read the style's loadout and combo; delete the module-level `loadout`, the `brawler` flag and
   the melee gate; `Combat.start` checks every style. Dash, block and health stay global. For a private playtest the
   style comes from a Studio-only command (`Combat.useStyle`, built in A1); a selection request and screen wait for Q-03 and a Contract
   PR.
7. `Server/SelfTest` (`init.luau`, `InfernoChecks.luau`): the `loadout` command becomes a style command; add checks for
   the new abilities. Studio only.
8. `Client/Feedback/FeedbackController`: a Soaked body cue beside the Burning flame.
9. Only if Current Shift is meant to be lateral: an `aim` field on the ability (`look` or `move`) and a client that knows
   its style, because abilities always go where the camera looks today (section 4).

Untouched: `Net/Contract` (no new remote; three slots are enough), `Config/Input`, `Fighter`, `CombatState`, `Hit`,
`AbilitySweep`, `Status`, `ReactionRules`, `SteamRules`, `SteamField`, `Presentation`, `Server/Movement`, `Server/Network`,
`Config/Dash`, `Config/Block`, the HUD (`src/client/Hud`, Developer 2's) and every Brawler number.

A second **attribute** adds an `ElementId` member and an `Elements` entry (palette, identity), and a status only if the
style needs one. A **non-elemental** attribute (Anti-Magic, Martial Arts) cannot be expressed today: `AbilityDef.element`
is required, `Abilities.check` asserts the element exists, a status must come from the ability's own element, and the
client takes its colour from the element palette. Decide at the first non-elemental style whether `Elements` is renamed
to attributes or `element` becomes optional. Not before.

### 3.4 What not to build yet

- No style inheritance, base style or style class. A frozen table is the registry.
- No category or archetype fields in code until something reads them.
- No per-style dash, block, health or walk speed. When a playtest shows a style needs a different number, add that one
  field then.
- No shared passive, resource or Awakening system. One style's meter is that style's code.
- No new ability shapes (zone, pull, parry, teleport, summon) until a style's design needs one and the data-only version
  has been tried and found thin.
- No style selection screen or remote before Q-03.
- No status framework. Statuses stay data in `Config/Statuses`.
- No rename of `Elements`.

## 4. Tidal Vanguard (Elemental, Water)
> **Update (PHASE3_PLAN A2, built, S23 not run):** the data and server rules exist: `Config/Abilities` (`TidalLance`,
> `CurrentShift`, `CrushingWave`), a three-stroke combo and the `tidal_vanguard` entry in `Config/Styles`, energy costs
> 12, 20 and 30, no Awakening (a style with no awakened ability cannot Awaken), and a per-player Studio `style`
> command. Presentation (a per-style profile, a style attribute, the Soaked body cue) is built in A2 part 2. Not built:
> style choice (A6), the Vanguard's own form (A5), lateral Shift (3.3 item 9). The numbers below this note are
> directions; the file numbers are the first guess.

**Archetype.** A disciplined lancer-duelist who controls distance and angles and wins by the cleaner exchange, not the
longer chain. Precision, mobility, battlefield control.

**Contrast with Fire.** The point of the style is to play differently, not to look different.

| | Inferno Brawler | Tidal Vanguard |
|---|---|---|
| Fights at | inside about 6 studs | roughly 10 to 25 studs: outside the Brawler's reach, inside its own |
| Wins by | committing and chaining: lunge, combo, extend, finish | winning exchanges: poke, reposition, punish recoveries |
| Tempo | burst, then separate | steady; each ability is one clean hit, not a chain |
| Status role | Burning: persistence after the hit | Soaked: a mark that sets up reactions, little damage of its own |
| Defence | shared tools only | spacing and angle: its movement and its shove are its defence |
| Weak when | kept at range, or its approach is read | pressured at close range, or its long casts are interrupted |

**Light combo (direction, not numbers).** Fewer hits than the Brawler's four, longer reach, lower total damage; the
finisher shoves or Soaks instead of burning. The style should still be recognisable with Steam removed.

**Abilities (working names; all fit existing shapes).**

1. *Tidal Lance:* a narrow, fast, long Projectile that stops at the first fighter. Poke and Soaked applicator; low damage,
   short cooldown. Counter: sidestep (narrow), block, cover, closing under it.
2. *Current Shift:* a short lunge that ends in a small hit and Soaks. Repositions to a new angle, which matters because a
   block guards only the front 160 degrees, and works as an escape. It must not be a second dash: it ends in an attack,
   has a longer cooldown, and a fighter in its path stops it. **It cannot be lateral today:** abilities aim along the
   camera, so a Shift always goes where the camera looks (usually toward the enemy). Lateral movement needs the aim-source
   change in 3.3 item 9. Counter: punish the recovery; the lunge stops at fighters, so it cannot pass through.
3. *Crushing Wave:* a wide Wave with a long, readable cast, little damage and a big shove. A reset that buys space on the
   Vanguard's terms. The shove only works on a victim the hit left stunned, so it needs a stun above zero, and its
   duration is the shared knockback time (so a longer shove is a faster one). It must not be Infernal Roar in blue: Roar is
   a quick follow-up with damage and a heavy stun; if play shows the two feel alike, redesign the Wave instead of tuning
   it. Counter: sidestep the lane, block (stops the push), interrupt the cast (a stun cancels it).

**Strengths.** Reach past the Brawler's, angle control, safe pokes, a reset button. **Weaknesses.** Low burst. Lance is
narrow, so once read it is easy to dodge. The Wave's long cast loses to anything fast. Inside 7 studs the Brawler's 0.10 s
startup outranks most of its kit, and no escape works while stunned. **Rhythm:** Lance, shift, Lance; the Wave when
pressured; commit only when the opponent's recovery is visible.

**Movement identity.** Lateral and diagonal arrival from an angle. Keep the shared dash until play says otherwise.

**Status interactions.** Soaked lasts 4 s and does no damage. Steam appears when a Fire hit lands on a Soaked fighter or a
Water hit lands on a Burning one: a cloud at the victim that hurts and slows everyone inside (`Config/Reactions`). In a
duel with the Brawler neither carries the other's status, so there is no Steam and Soaked is inert. With three or more
players it matters in both directions: soaking a target beside a Brawler hands the Brawler a trigger; hitting a burning
target snuffs the Burning (it is used up) and makes a cloud. So do not build the Vanguard's identity on Steam. If play
shows Soaked is meaningless in duels, the options are: accept it as a multiplayer reaction; give Soaked a small effect of
its own (for example a Soaked victim is shoved farther, which makes Lance into Wave a real sequence); or the mid-air
clash of ABILITY_ARCHITECTURE section 4, candidate B. None is recommended yet.

**Against the Brawler (no claim about who wins).** Each has a symmetrical answer to the other's defence: Burning ignores a
block, and a flank avoids the 160-degree block arc. Fairness checks for a playtest: the Brawler's gap-closers (8 s Rush,
1.2 s dash) against the Vanguard's poke window; Lance and Wave must not keep the Brawler out indefinitely (cooldowns
longer than the chain); a shove must not leave the Brawler out of reach of its whole kit.

**Skill.** Floor: Lance from range. Ceiling: angle control, tracking the Brawler's Rush cooldown, baiting recoveries.
**Awakening (Proposed):** a window of flow, not a damage bonus: Current Shift gains a second use and Lance passes through
its first target (a Wave-shaped Lance, data only).

## 5. Flame Sovereign (second Fire style)

**Purpose.** Show that two styles can share an attribute. Fire supplies the vocabulary (Burning, Fire's reactions); the
style supplies delivery.

**Archetype.** A patient ranged flame-caster that makes lanes dangerous. Fights from roughly 12 to 30 studs, poor up close.
Pressure comes from repeated threat at range, not from a chain at melee: the Brawler pressures by staying on you, the
Sovereign by making approach expensive.

**Differences from the Brawler.** No gap-closer: closing is the opponent's problem, and its movement is the shared dash
used to keep range. A short, slow light combo that is an emergency tool, not a plan. A defensive tool the Brawler lacks.
Different vulnerabilities: inside 7 studs, long casts interrupted, no way to chase.

**Abilities (working names; existing shapes).**
1. *Cinder Bolt:* a long Projectile, low damage, sets Burning. The poke.
2. *Scorch Lane:* a long, thin, slow Wave with a visible wind-up; denies a corridor and hits everyone in it. Punishable
   by a dash across it.
3. *Flare Guard:* a short burst with a strong shove and a long cooldown; the anti-rush answer, which makes closing in costly.

**Burning bounds this style.** Burning refreshes and never stacks, so spamming bolts adds no damage: the Sovereign's
damage must come from direct hits and timing. Blocking does not stop Burning, so blocking helps less against a ranged Fire
style; watch this in play.

**Honest risk.** With only a flat-line Projectile and Wave, a ranged Fire style risks being the Brawler with longer numbers.
The version that is truly different (persistent ground fire, arcing shots) needs a zone mechanic like the Steam cloud, which
is a new system. Build it only if the data-only version is felt to be thin, and only after the Brawler and Vanguard have
been played. **Awakening (Proposed):** its lanes linger, so one shot covers ground instead of a point (needs a zone).

## 6. Storm Striker (Elemental, Lightning)

**Archetype.** A hit-and-fade striker: wins the first second of an exchange, then leaves.

**Identity and guardrails.** Speed is expressed as repositioning, not attack speed. Proposed rules so speed never makes
defence impossible:
- No startup below the light combo's 0.10 s. Speed lives in movement and projectile speed. Any gap-closer has a visible
  wind-up and a long recovery on a miss.
- An ability's stun must be shorter than the time any other ability in the kit needs to follow it; follow-ups are light
  attacks (the same intent as D-022's note on Roar).
- Every ability has a cue before it hits: a crackle or ground line during the wind-up, a flash and a sound at the end,
  in a colour and rhythm that does not look like fire. No palette is defined yet.

**Abilities (working names; existing shapes).** *Arc Dart:* a very fast, narrow Projectile, low damage, precision.
*Flash Step:* a short, quick lunge that ends in a hit, the style's repositioning. *Stormbreak:* a long, readable
wind-up and a high-damage lane; a timing check that is easily dodged if read.

**Strengths.** Initiative, precision, short bursts of damage. **Real weaknesses.** No lasting pressure (Lightning has no
status in the first version); every approach commits and a miss is punished by a long recovery; a patient blocker beats
it; once committed it cannot leave. It has the same health as everyone else, so its fragility is in recovery windows, not
in a number.

**Attribute work.** Add `Lightning` to `ElementId` and an `Elements` entry with a palette; no status or reaction is
needed to start. Water plus Lightning stays a concept in GAME_DESIGN, unbuilt. The stale `kit` (section 3.1) must go
first.

**Awakening (Proposed):** a storm state in which Flash Step chains once more and its windows last longer, without longer
stun chains. **Risk:** readability. This cannot be judged on paper; build it after the Brawler shows what reads in this
build.

## 7. Anti-Magic duelist (Arcane; name to be chosen)

**Archetype.** A precise melee duelist whose attribute undoes other powers on contact. Not immunity, and not an aura.

**Eligibility (Proposed).** Decide by data, not by feel: an ability or status is eligible when its attribute belongs to
the Elemental, Supernatural or Arcane categories. Physical and Specialized attributes are not. Against a Physical style the
duelist is simply a duelist, so it is a soft counter and not a universal one. The duelist's own effects are not eligible
(no mirror lock). Arena effects and clouds already placed (Steam) are not touched.

**Interactions, cheapest first.**
1. *Unravel:* its hit removes one status from the victim. This is `Status.consume`, which already exists and is pure.
   Small and cheap.
2. *Counter window:* a short, timed stance that absorbs one eligible ability hit; held without a hit it ends with a long
   recovery, so a whiff costs. This needs a new mechanic in `Server/Combat` and `Server/Elemental`, and a startup cue the
   opponent can read.
3. *Suppression:* briefly stops a victim from casting. The most dangerous to fairness, needs a new fighter flag; build it
   last, if at all.

**Limits.** Contact or a timed window is required. Each effect has a cooldown. It never reduces light attacks, dash or
block, and its own damage is modest, so its edge is against ability reliance, not blanket. A caster who baits the window,
feints wind-ups or plays the light combo must have a real chance.

**Skill expression.** Reading cast cues and cooldowns, timing the window; the opponent can feint, because a whiffed window is
punished. **Fairness test for playtests:** no matchup where one side has no decision to make.

**Presentation.** Absence: pale, desaturated, sounds dropping out. Original in every part.

**Awakening (Proposed):** the counter window becomes active movement (a short advance), turning a reactive style into an
aggressive one. **Build order:** last. It needs the most new mechanics, carries the highest fairness risk, and forces the
non-elemental attribute question in 3.3.

## 8. Passive mechanics

- **Required of future styles?** No. A passive is an optional tool for a style whose identity is not already carried by its
  abilities and combo. A passive is worth having only if it changes a decision in a fight, is visible to the opponent (no
  hidden state), and is one sentence to learn. A style that has no natural status, such as a first-version Lightning style,
  is where one might fit; decide that per style at checklist items 3 and 13. No passive framework: a passive is a field on the
  style, when a style has one.
- **Does Burning give the Brawler enough identity?** It is a status, not a passive, and it already does real work: it
  persists past a block, it hooks into Steam, and a flame shows on the victim. Whether that is felt is a playtest question.
  **Recommendation: no extra passive for the Brawler.** The stale "Ember Momentum" is a name, not a plan. Revisit only if
  testers cannot tell the Brawler from a generic fast melee fighter, or opponents ignore Burning's 6 damage.

## 9. Which style second

| Candidate | New mechanics | New attribute data | Contrast with the Brawler | Main risk |
|---|---|---|---|---|
| Tidal Vanguard | none for the data-only kit; aim source if Shift is lateral | none (Water exists) | strongest | Soaked inert in duels |
| Storm Striker | none for the first kit | Lightning entry | strong | readability of speed |
| Flame Sovereign | a zone, if the distinct version is wanted | none | weakest: shares attribute and status | becomes the Brawler with longer numbers |
| Anti-Magic duelist | counter window, maybe suppression | a non-elemental attribute | strong | fairness, most new code |

**Recommendation (Proposed): build Tidal Vanguard second, then Storm Striker, then Flame Sovereign, then the Anti-Magic
duelist.** The Vanguard needs the fewest new mechanics (Water, Soaked and Steam exist and its abilities fit the two shapes),
contrasts most with the Brawler, and forces exactly the plumbing every later style needs: a per-fighter loadout and combo.

What has to be true first:

1. Developer 1 has played the Brawler in Studio and has resolved or consciously accepted checklist items 5 and 7, the Crimson
   Rush distance and the Roar cast time (D-022). Building a contrast style before the first style is felt would mean
   guessing what to contrast with.
2. Style selection is a Studio-only assignment for the private playtest; Q-03 stays open and the real selection screen is
   later.
3. A decision on duel Steam: accept that Steam is a three-player interaction, or pick a mechanism (below).
4. A decision on the aim source for a movement ability, if Current Shift is to be lateral.
5. A Soaked body cue exists, so players can see the status.

## Open decisions (Proposed answers)

| Question | Options | Recommendation |
|---|---|---|
| Which style second? | Tidal Vanguard, Storm Striker, other | Tidal Vanguard (section 9) |
| How does a Fire and Water duel reach Steam? | accept it as a three-player reaction; a small Soaked effect; mid-air clash | accept it for now; decide after both styles have been played |
| Aim source for a movement ability | camera for all; `aim` field per ability | camera for all, unless Current Shift must be lateral |
| Per-style dash, block, health | share the global numbers; add per-style fields | share, until a playtest shows a need |
| Remove the stale `Element.kit` | remove with its test assertions; keep and invent kits | remove, in the PR that adds the first new attribute |
