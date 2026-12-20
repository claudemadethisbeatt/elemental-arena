# Phase 3 design proposals: styles, interactions, clashes, forms, movement, identity

**Status: Proposed** (Developer 1's agent, 2026-12-20, from the project lead's "Final Phase 2 closure" brief). Nothing here is
built or confirmed. It builds on, and does not repeat, [DECISIONS.md](DECISIONS.md) D-022 (styles by power attribute,
confirmed), [FIGHTING_STYLES.md](FIGHTING_STYLES.md) (style definition, what is hard-coded to the Brawler, the minimum work
for a second style, the candidate styles), [AWAKENING_AND_INTERACTIONS.md](AWAKENING_AND_INTERACTIONS.md) (interaction rules,
architecture, the smallest first interaction) and [ABILITY_ARCHITECTURE.md](ABILITY_ARCHITECTURE.md) (Steam candidates).
Task breakdown and sequencing: [PHASE3_PLAN.md](PHASE3_PLAN.md) section 7. Only the Inferno Brawler exists in code today.

The direction, in one paragraph: fighters are original styles of an anime-inspired archetype. A **power attribute** (Fire,
Water, later Lightning, non-elemental ones) says what the powers are. A **style** says how a fighter uses them: a combo,
three abilities, a way of moving, a transformation and a look. Several styles can share one attribute. Everything a style
adds is data in `Config` read by the one combat system and the one presentation runtime; nothing here asks for a second
system.

## 1. Vocabulary and data model

| Term | Meaning | Lives in | Exists today |
|---|---|---|---|
| Attribute | What the powers are (Fire, Water). Owns elements, statuses and reactions. | `Config/Elements`, `Config/Statuses`, `Config/Reactions` | Fire and Water elements and the Steam reaction |
| Style | How a fighter fights: combo, loadout, movement tuning, form, presentation. Names exactly one attribute. | proposed `Config/Styles` | one: the Inferno Brawler, hard-coded in places (FIGHTING_STYLES 3.2) |
| Form | A temporary state a fighter enters (Awakening is the first). Changes numbers and move variants, never the authority path. | `Config/Awakening` today; generalised only when a second form exists (section 5) | Inferno Awakening |
| Loadout | The ability ids in slots 1 to 3. Belongs to the style. | `Config/Styles` | one module-level list |
| Presentation set | Animations, sounds, effects, trails, imbuement for a style. | `Config/Style` (profiles, keyed by style id) and `Config/Animations` (not yet keyed per style) | one profile |

Shape of one style, as a sketch to review, not a schema to copy (field names follow the existing files). **Built in A1:** only `loadout` and `combo` (in `src/shared/Config/Styles.luau`, with the self-test's `duo` style and `default`); the other fields join when something reads them:

```lua
Styles.inferno_brawler = {
	id = "inferno_brawler",
	name = "Inferno Brawler",
	attribute = "Fire",
	combo = "inferno_brawler",     -- a key of Config/LightCombo: one combo per style
	loadout = { "IgnitionFist", "CrimsonRush", "InfernalRoar" },
	movement = { dash = "standard" },   -- a key of the movement table in section 6; nothing new for Tier 0
	form = "awakening",            -- nil for a style with no form yet
	presentation = "inferno_brawler", -- a key of Style.profiles and of Animations sets
}
```

What this needs in code is the list in FIGHTING_STYLES 3.3 (per-fighter combo in `Config/LightCombo`, a style per
`Fighters` entry, `Abilities.check` per style, the loadout out of module level). It is the first task (A1) and changes no
Brawler number: every S7 to S19 check must still pass unchanged.

## 2. Distinct styles that share an attribute

Reactions read **elements and statuses, never a style**. That is the rule that makes this work: a Flame Sovereign
([FIGHTING_STYLES.md](FIGHTING_STYLES.md) section 5, a second Fire style) and an Inferno Brawler both light Burning and
both make Steam with Water, because Burning and Steam belong to Fire and Water. What differs is data a style owns:

| Part of a fighter | Inferno Brawler (built) | Flame Sovereign (candidate, not designed beyond FIGHTING_STYLES) |
|---|---|---|
| Combo | four close strikes | its own timing and range |
| Slots | Ignition Fist, Crimson Rush, Infernal Roar | its own three |
| Movement | standard dash, lunge | its own dash numbers (section 6) |
| Form | Awakening: sustained flames for 20 s | its own, or none |
| Presentation | `Style.profiles.inferno_brawler` | its own profile, animations, sounds |

Two checks keep it honest: a unit test that every style's loadout validates against `Abilities.check` for its own
attribute, and a test that no module under `src/server` or `src/shared` compares a style id outside `Config/Styles` and
its adapter (the style analogue of `SharedPurity`). A style must never be able to make an element's rules differ.

## 3. Tidal Vanguard, the candidate second style

Why it is the recommended second ([FIGHTING_STYLES.md](FIGHTING_STYLES.md) section 9): a Water style next to the Fire
Brawler is the one pair that already has a reaction (Steam), a different feel (reach and flow against close pressure), and
a clean difference in presentation. It is **Proposed**, not chosen.

**Kit**, from D-022: Tidal Lance (a reach attack), Current Shift (a movement ability), Crushing Wave (an area attack). Each
is built from a shape that already exists in `Config/Abilities` and `Server/Elemental` (a projectile, a lunge, a burst);
`Config/Abilities` already holds a Water test ability (`TidalPulse`) used by the reaction tests, and whether it becomes the
base of Tidal Lance or stays a test ability is a question for A2. Numbers (cast, recovery, cooldown, cost, damage) are not
proposed here: they are set in A2 against [COMBAT_BALANCE.md](COMBAT_BALANCE.md) and the Brawler's, and are Provisional.

**Smallest interaction that makes Fire against Water playable:** the Vanguard's Current Shift also applies Soaked to its
caster once (`onSelf`), exactly as [AWAKENING_AND_INTERACTIONS.md](AWAKENING_AND_INTERACTIONS.md) 2.6 specifies, so that
Steam is reachable in a duel by the Vanguard's choice and no third player is needed. That section has the rule, its
tests, and the payoff the Vanguard's kit must pay for being wet.

**Presentation:** a second profile (blue-white imbuement, water trail, wave and splash mesh recipes, wet-body cue for
Soaked) and its own animation set (section 8). Without ids it plays what the Brawler plays only if a key falls back; the
rule in section 8 says it must not.

**Not in v0:** the Vanguard's form (section 5), style selection (A6), balance beyond a Studio duel.

## 4. Fire and Water, and ability clashes

### 4.1 What Fire against Water does today, and the one gap

Fire plus Water makes Steam through `ReactionRules.applyHit` (one reaction per hit, no chains, either side can be
scalded: AWAKENING_AND_INTERACTIONS 2.1). The gap is not a rule but reachability: a duel needs a Water source on a
Burning target, and the Brawler has no Water. Section 3's `onSelf` closes it with no new reaction.

### 4.2 Clash: what it is

A **clash** is two opposing moving effects, each launched by a fighter, that meet. It is the missing "my attack against
yours" moment of the genre, and the one place an elemental pair can resolve visibly (Fire and Water meeting in the air is
a Steam burst at the point of contact). Today two effects pass through each other.

### 4.3 Proposed rules

1. **Only effects clash**, in v0: an ability's moving volume (a projectile or a travelling burst) against another's.
   Melee against melee already trades hits; a melee clash is a separate decision (question 5), off by default.
2. **Data, not code:** an ability that can clash carries `clash = { weight = <number> }` in `Config/Abilities`
   (validated by `Abilities.check`); no field means it passes through as today. Weights are Provisional.
3. **Pure resolution** in `src/shared/Clash.luau`, no `game`, tested in Lune: `resolve(a, b)` returns which side
   continues. The heavier effect continues and the lighter ends; equal weights end both; a pair whose elements
   react (Fire and Water) ends both and hands one reaction event to the existing Steam path at the meeting point. No chain:
   at most one clash per effect, and one reaction per clash (D-009).
4. **No per-frame loop.** The server already schedules a hit at a computed time. When an effect launches, it asks the
   open opposing effects when and where the two paths meet (straight lines at known speeds: closed-form), and schedules one
   wake-up at the earliest meeting time inside both lifetimes. Either effect ending first cancels it. A fighter removed
   mid-flight cancels it with the effect (the existing owner-cleanup rule).
5. **Server authority:** only the server decides a clash; the client plays a `Clash` presentation event with the point and
   the pair. Adding the event kind to `CombatHappened` is a `Contract` change, so it goes through a pull request both
   developers can see.
6. **Limits:** no clash with the environment or dummies in v0; a per-pair cooldown so two spammed effects cannot loop;
   energy spent on a clashed ability is not refunded.

**Tests (Lune, pure):** heavier wins; equal ends both; a reacting pair ends both and asks for one reaction; the meeting
point and time are right for crossing and for head-on paths; paths that never meet, or whose lifetimes do not overlap, never
clash; a second clash on a consumed effect is refused; the per-pair cooldown.
**Studio (one duel, after A2):** Fire against Water meets in the air and makes one Steam zone that scalds the nearest
fighter by the existing rules; two equal Fire effects cancel; spamming does not loop.

**Cost:** about one small module, one field per clashing ability, one scheduled call at launch, one event kind. It is
the largest new rule in this document and the first candidate to cut if the lead wants less (question 3).

## 5. Transformations (forms)

The Brawler's Awakening is the built example: a meter filled by hits, a button, 20 s of sustained flames, empowered
variants of the three abilities (`Config/Awakening`, the `awakened` animation map, the Style imbuement). The proposal:

- A **form** is data: when it can start (the meter rule), how long it lasts, which numbers change (damage, cooldown, speed),
  which ability variants it swaps, and which presentation it uses.
- **One form at a time**, ended by time, death or respawn through the existing cleanup; it changes numbers and move
  variants, never who decides (the server).
- **Do not build a form framework first.** Keep Awakening as it is until the second style needs a form, then generalise
  `Config/Awakening` into `Config/Forms` in the same pull request that adds the Vanguard's. Two real uses first (AGENTS rule
  6 and 7).
- **Each style's form fits its style**, as FIGHTING_STYLES section 4 sketches for the Vanguard ("flow": a state about
  movement and reach, not just stronger numbers). Names, meters and numbers are for the lead and Developer 2 to design.

## 6. Anime-inspired movement

Three tiers, from what the code can do now to what needs new server rules:

| Tier | What | Cost | When |
|---|---|---|---|
| 0 | Dash, lunge, knockback and the directional dash already built and server-authoritative | none | done (S7 to S19) |
| 1 | **Per-style tuning as data**: dash distance, speed, cooldown, a walk and run speed, a lunge scale, in `Config/Styles`, read by `Server/Movement`. **Client-only feel** around it: afterimage trails (the Effects trail path), a run-lean animation key, a brief local hit-stop (a short animation speed dip on the local view, never a pause of the server) | small: one table read in Movement, presentation recipes | A7, after A1 |
| 2 | New verbs: an air dash, a wall bounce, a launcher with a follow-up, a teleport-step | large: new combat states, new `ActionRequest` actions and validators (`Contract` change), anti-exploit tests, reconciliation | Phase 4 or later, if the lead wants it |

Recommendation: Tier 1 in Phase 3. Tier 2 is where the genre's movement lives, and also where a server-authoritative game
pays: each new verb has to be validated, rate-limited and reasoned about for 2 to 12 players. It is not proposed for the
first second-style.

## 7. What the client may and may not do in all of this

Movement, damage, cooldowns, energy, clashes and forms are server decisions; the client sends the semantic actions of
`Config/Input` and plays what the server's events and attributes say (D-024, [ANIMATION_INTEGRATION.md](ANIMATION_INTEGRATION.md)).
`tests/ClientBoundaries.spec.luau` fails any client module that moves a fighter, sends outside `Requests`, takes the
camera, writes joints outside `Animation/` or requires progression, so Developer 2's work cannot reintroduce the conflicts
of [PHASE3_PLAN.md](PHASE3_PLAN.md) section 4.

## 8. Style-specific animations and visual identity

What a second style needs on the presentation side, and what is missing:

- `Style.profiles` is already keyed by style id; `Style.profile` (single) is the shortcut the Effects and Sounds read, with
  the note `shortcut: one style for every fighter`. A fighter's style must be known to the client for its look: a replicated
  `CombatStyle` attribute (a string id), set by the server from the fighter's entry, and read by Effects, Sounds and the
  animation controller to pick that fighter's profile. This replaces the shortcut.
- `Config/Animations.moves` is **one global table** keyed by move (Light1, IgnitionFist, ...). A second style needs a set
  per style: `Animations.sets[styleId].moves` (and its own `awakened` map or form variants). A key with no id in the
  fighter's own set plays nothing and notes once, **never the other style's clip**.
- The animation owner is chosen per style by `animationDriver` (PHASE3_PLAN section 3.3): uploaded tracks in production,
  Developer 2's procedural clips as the authoring preview and fallback.
- A style's identity checklist, so two styles never look alike: silhouette and colour (ART_DIRECTION), resting imbuement
  and its charge and awakened states, trail, three effect recipes, the hit and defeat reactions, locomotion set (idle, walk,
  run, jump, fall, land), four dashes, and sounds for every `Config/Style` key. The asset list per style:
  [PHASE2_5_ASSET_INVENTORY.md](PHASE2_5_ASSET_INVENTORY.md).

## 9. Suggested order, and what is not proposed

A1 style data layer, then A2 Vanguard v0 and A3 its `onSelf` interaction, then A4 the clash, A5 the second form, A6 style
choice, A7 movement tuning (PHASE3_PLAN section 7). Track B (the HUD pull request, the animation seam, production assets)
runs beside it and is not blocked by track A except for the per-style animation sets.

Not proposed: a third style, non-elemental attributes, Tier 2 movement, progression or levels, ultimates, environment
interactions ([AWAKENING_AND_INTERACTIONS.md](AWAKENING_AND_INTERACTIONS.md) Part 3), and monetization.

## 10. Questions for the project lead

1. ~~Phase 3 name and scope~~ confirmed 2026-12-20: tracks A and B (D-026). The roadmap wording is still open.
2. **Second style:** the Tidal Vanguard, as recommended, or another candidate (Storm Striker, Flame Sovereign, Anti-Magic)?
3. **Clash:** in Phase 3 (A4), later, or not at all? If yes: effects only (recommended) or melee too?
4. **Forms:** does the second style get a form in Phase 3 (A5), or only Awakening for now?
5. **Movement:** Tier 1 only (recommended), or plan one Tier 2 verb for the second style?
6. **Style choice** (Q-03, element selection rules, extended to styles): a screen, a pick at spawn, or a fixed assignment
   per playtest server.
7. **Who designs the second style's feel** (names, timings, look): the lead with Developer 2, with Developer 1 turning it
   into data?
