# Inferno Awakening and interaction direction

Status: **Proposed.** A design document by Developer 1's agent, written from the code on this branch and the Steam
material of Developer 2 (`origin/dev2/steam-design`, PR #2, read only). **Part 1 is now built** (2026-12-20, on
Developer 1's go-ahead to build it after the self-test passed; see "1.6 As built"): the build is Provisional, an
agent implementation of this Proposed design, and nobody has played it. The rest is not implemented, approved or
played. Every number is Provisional and a placeholder for a balance simulation. Names of variants are working
names. Shared interfaces mentioned (`Net/Contract`, `Presentation`, `Config` schemas, `CombatState`) would change only
through a pull request both developers see (AGENTS.md). Developer 2 owns the arena, so Part 3 is only a proposal for
them.

Two facts shape everything below.

1. In the shipped loadout every player is an Inferno Brawler. Nobody has a Water ability, so Soaked is never applied
   and **no reaction can happen in normal play**. Steam is built and tested, but only Studio reaches it: the self-test's duo
   style (`Combat.useStyle("duo")`, `Config/Styles`), or the `style` command making one player a Vanguard. The signature mechanic is dormant until a second style exists.
2. Burning is a status on the victim with no owner: `Status.Set` is `kind -> end moment`. There is no kill credit or
   score anywhere in `src`.

---

## Part 1. Inferno Awakening (built, Provisional; the design below is Proposed)

D-022 said not before the standard kit is enjoyable. Developer 1 asked for it on 2026-12-20 ("we can build inferno
awakening now") after the Studio self-test passed, so it is built behind the recommended design, with every number
Provisional. If playing shows the base kit is the problem, the state can be turned off by making the meter unreachable
(`Config/Awakening.windowCap = 0`) without touching combat code.

### 1.1 Recommended design

| Question | Recommendation (Provisional) | Why |
|---|---|---|
| What fills the meter | Direct hits only, both directions. 0.5 per health you remove from an enemy (after block), 0.5 per health an enemy removes from you, a flat 3 for each hit you block. Burning and Steam ticks give nothing. No gain while Awakened. At most 35 per rolling 10 s. Meter 0 to 100. | Offence and defence charge at the same rate, so in a duel the loser charges as fast as the winner and the meter measures how hard the fight was, not who is winning. Blocking is rewarded so defence is not a dead end. Ticks are excluded because they cost no skill and have no cause (`strike` gets `cause == nil` for them). |
| Persist through defeat | Keep it, but cap at 50: `meter = min(meter, 50)`. An active Awakening ends on defeat. | Reset to 0 gives the winner a full meter and the loser nothing: a snowball. Keeping everything lets someone die with a full meter and respawn Awakened, which rewards hoarding. A cap keeps a loser's partial progress and denies the hoard. |
| How opponents recognise it | A one-shot `Awakened` event for a big activation ring visible across the arena. A persistent aura with a different **shape** (rising embers, a pulsing outline), not only a different colour. A server-time attribute `CombatAwakeningUntil`, written once, in the pattern of `CombatStatus<Kind>Until`, so the HUD can show it over an opponent. The aura flickers for the last 3 s, computed on the client from the end time. A coarse public meter (steps of 10) so a nearly ready Brawler is readable too. | A 12-player fight needs the state visible at distance and without relying on colour. The end warning is the opponent's window. Public coarse meter: at most ten attribute writes per fill. |
| How it ends | After about 20 s, or on defeat. No extension on a kill. The meter is spent at activation and does not drain. | A kill-extension is the classic snowball. The end is lazy (`isActive(now)`), so it needs no timer of its own. |
| Immediate effect on activation | None beyond the activation itself: a 0.5 s Casting-state telegraph (starts only from Idle, no invulnerability), then the burst is **visual only**. A stun during the cast cancels it and the meter stays full. No push, no heal, no cooldown change. | An activation that shoves or protects becomes an escape button, and the escape decides the fight. A committed cast can be punished and read. The intended moment is the gap after an Infernal Roar knockback. |
| Snowball control | No gain while Awakened; spent at activation; 50 cap on defeat; symmetric gain; 35 per 10 s cap; no extension on kills; no cooldown reduction; no health restore. **Not** recommended first: a comeback bonus below 30% health (adds a hidden rule and rewards low-health play). Measure first. | Each rule is one condition in one pure module. |

Feeling check with the numbers above: a fight that removes 100 health from the opponent and 60 from you charges
about 80, plus 3 per block, so the meter fills about once every one to two kills. That is arithmetic to test in the
balance simulation, not a result.

### 1.2 What the stat bonuses are worth

About 10% more damage turns the 29-damage combo into about 32, and 50% longer Burning turns 6 damage over 3 s into 9
over 4.5 s. A whole Awakened exchange is worth about 6 health out of 100. The player will not feel that. Do not raise
the numbers to make Awakening feel strong: the strength has to come from the variants. Longer Burning does have one
real, behavioural effect: Burning is the fuel of Steam (a Water hit on a Burning victim), so a longer burn is a longer
window in which a Water style can detonate it. Awakening reaches the interaction system through that one existing
number and nothing else.

### 1.3 Empowered variants (same three slots, no new input)

The slot resolves to a different ability definition while Awakened. Each variant changes a decision, costs the
Brawler something visible (a longer cast), and has an answer.

| Slot | Base | Awakened (working name) | What changes in play | Price and tell | Counterplay | Footprint |
|---|---|---|---|---|---|---|
| 1 | Ignition Fist: a short, fast combo extender | **Breaker Fist** | A block no longer cancels the stun: a blocked Fist still does its reduced damage and stuns for its full stun time. Holding F stops being the answer to the cheapest button. | A cast about 0.07 s longer than the base, with a bright wind-up. | Dash or sidestep out of the wave; punish the longer cast; stand outside its reach. Blocking the *light* combo is unchanged. | A def flag (`ignoresBlockStun`) and three lines in `Server/Combat.strike` where `BlockRules.resolve` gives back the stun. |
| 2 | Crimson Rush: a lunge, then a punch | **Rebound Rush** | A second press of slot 2 within about 1 s starts a shorter second lunge with a fresh aim and a lighter punch. A sidestep of the first lunge no longer escapes, and there is a skill ceiling in re-aiming mid-chase. One cooldown for both. | The second stage has its own cast and recovery: a chain that whiffs leaves the Brawler open longer. | Block either punch; dash out in the gap between stages; back off beyond the lunge. | The largest: a follow-up window on the caster's state, and the second stage as a separate def that shares the slot's cooldown key. Cheap fallback with the same intent: a wider, longer final punch (data only). |
| 3 | Infernal Roar: a long wave that pushes | **Hook Roar** | Hit fighters are pulled toward the caster (the Roar's full push turned around, stopped by the caster's body) instead of pushed away. The Roar changes from a separator to an engager, and kiting at the Roar's range is no longer safe. | A cast about 0.1 s longer than the base. | Block (a blocked hit already does not move the target); break line of sight (the sweep already needs no wall between); dash out of the lane; stay beyond the Roar's range. | A flag (`knockbackToward`) flips the direction in `world.push`, and the caster's body as the stop. Shorter or slower pulls were tried first and failed in Studio (S17-7, three runs): 2 or 4 studs over 0.3 s never moved the victim, and 2 studs over 0.1 s moved it once in two runs. Open risk: a victim closer than 6 studs runs into the caster and may shove them. |

Open risk in Hook Roar: the pull uses `knockbackSeconds` of the Roar's stun, so a light attack's start-up may still
fit in the stun that is left, which would make one light hit nearly guaranteed. Tune the stun, not the pull, if that is
too much.

Two traps found in the code that any implementation must handle.

- `Abilities.spec` sets `cooldownKey = def.id`. Empowered defs with their own ids would each have a fresh cooldown, so
  activating Awakening would be a free cast of all three abilities, which breaks "no initial cooldown reduction".
  Give the three variants the base ability's cooldown key (or key cooldowns by slot, which `ABILITY_ARCHITECTURE`
  section 7, row 13, already proposes).
- **Do not model Awakening as an entry in `Config/Statuses`.** `ReactionRules.applyHit` loops over every status kind
  and uses the element of any active one to look for a reaction. A Fire-element Awakening status would be consumed by
  the first Water hit and would end the state. Awakening is a flag, not a status.

### 1.4 Alternatives

**A. Spend as you go (charges, no timed mode).** The meter becomes three charges; one charge empowers the next cast of a
slot the player chooses (G arms it, then the slot key). Better: more skill expression, no 20 s window to snowball,
readable per cast. Worse: loses the transformation fantasy and the distinct aura that Developer 1 asked for, an input
that is a modifier rather than a button, and one more state ("armed") to display. Footprint: smaller meter, same variant
defs.

**B. Last Stand (no meter).** Awakening becomes available once per life below about 30% health. Better: the simplest
build (no gain rules, no meter, no attributes except the one `Until`), and a natural comeback. Worse: no skill expression
in earning it, it rewards low-health stalling, it is useless to the winner so it does not matter in a crowd, and the
state is predetermined by damage taken. Also the form most likely to feel like a pity button.

The recommended design costs more than B and has more tuning than A. It is the one that matches the stated direction
(a meter earned in combat, a distinct state, the same three slots). If the lead wants the cheapest honest first
version, B is it; if the lead wants the most skill expression, A.

### 1.5 Minimal code footprint (as designed; 1.6 says what was built and where it differs)

- **Config:** `Config/Awakening.luau` (meter size, gain rates, block gain, window and window cap, defeat cap, duration,
  damage multiplier, Burning multiplier, activation cast), and in `Config/Abilities` an `awakenedLoadout` of three defs
  next to `loadout` (plus a `cooldownKey` field, see 1.3). `Abilities.check` already validates a loadout; it gets a
  third.
- **Pure rules:** `Shared/Awakening.luau`: `gain`, `canActivate`, `activate`, `isActive`, `onDefeat`, time as a
  parameter, like `Status`. Spec: `tests/Awakening.spec.luau`.
- **State:** the meter lives in a per-player table in `Server/Combat`, outside the per-life `Entry`, because it must
  survive a life; it is dropped in `onPlayerRemoving`. The active flag (`awakeningUntil`) lives in `Elemental.State`, which
  is per life, so death and respawn clear it by the existing path (`Elemental.onDeath`) with nothing new to clean up.
- **Hooks:** gain at the one choke point, `Server/Combat.strike`, which already knows the victim, `cause.by`, the health
  removed and whether the hit was blocked. The damage multiplier is applied to `damage` at the two places that know the
  attacker (`Elemental.advanceEffect`, `resolveHit`). Longer Burning needs an optional `seconds` for the status through
  `Elemental.Source` into `ReactionRules.applyHit` (today the duration is only `Statuses.<kind>.seconds`).
  `Combat.ability` picks `loadout` or `awakenedLoadout` once, at cast start, so a cast already begun keeps its def.
- **Contract:** one new `ActionRequest` action `Awaken` (no slot, no aim), `G` in `Config/Input`, a rate limit, a
  validator test in `Net.spec`. Presentation: the `CombatAwakeningUntil` and coarse meter attributes, and one `Awakened`
  event kind (`Presentation.spec`). Developer 2 sees both in the PR, and their HUD draws the meter.
- **Timer:** none of its own. Expiry is lazy; only the end of the activation cast needs one more entry in
  `Elemental.nextEventAt`, so the existing single timer wakes for it.
- **Tests that matter:** gain caps and the window, no gain while active, activation needs a full meter and Idle, end at the
  boundary, defeat cap, a stun cancelling the activation cast without spending the meter, cleanup on leaving (harness),
  every awakened def valid and slot-aligned with the base kit.

### 1.6 As built (2026-12-20, Provisional)

| Part | Where |
|---|---|
| Numbers | `Config/Awakening.luau` (meter 100, 0.5 per health, 3 per block, 35 per 10 s, defeat cap 50, 20 s, x1.1 damage, x1.5 Burning, steps of 10, Hook Roar does not pull a fighter within 2 studs, the 0.5 s cast) |
| Rules, pure | `Shared/Awakening.luau`, `tests/Awakening.spec.luau` |
| Variants | `Config/Abilities.awakened`, by the id they replace, with the **same id** so they share the cooldown. Flags `ignoresBlockStun`, `knockbackToward`, `awakens` on `AbilityDef` |
| State | `Server/Combat`: a per-`UserId` table outside the per-life `Entry` (the meter survives a life), made on first use, dropped in `onPlayerRemoving`. Defeat calls `Awakening.onDefeat` (`defeated`, idempotent) |
| Gain, damage | `Combat.strike`: the attacker's damage is scaled before the block; gain is half the applied health to attacker and victim (a lethal hit gives the victim nothing: defeat just capped them) and 3 more to a blocker; `cause == nil` (Burning, Steam) gives nothing |
| Activation | Action `Awaken` (`G`) -> `Combat.awaken`: a 0.5 s cast from Idle, `Fighter.start` with the cast def. The meter is spent and the state starts **when the cast ends** (`world.awakened`), so a stun that cancels the cast keeps the meter |
| Variants in play | `Combat.ability` picks `awakened[def.id]` at cast start while Awakened |
| Burning | `world.burnScale`: after the reaction applies Burning, `Elemental` re-applies it for `seconds * 1.5` (ticks stay 1 per 0.5 s, so 9 instead of 6) |
| Replication | `CombatAwakeningUntil` (server time, while Awakened), `CombatAwakeningMeter` (steps of 10), event `Awakened` |
| Client | `FeedbackController` (Developer 1): a big ring on `Awakened`, a rising-ember aura while the attribute lasts. The HUD meter is Developer 2's |
| Self-test | S17-1 to S17-8 |

Differences from 1.5: the active flag is in `Combat`'s table, not `Elemental.State`, so defeat clears it explicitly;
Rebound Rush is the **data-only fallback** (the final punch has more range and width, 6 and 7 instead of 4.5 and 5; no
second lunge); the Awaken request needs no new rate limit (it shares `ActionRequest`'s). Not built: the last-3-seconds
flicker beyond what the client can compute from `CombatAwakeningUntil`, any HUD meter, sound, animation.

---

## Part 2. Passives and attribute interactions (Proposed)

### 2.1 Rules for an interaction

Interactions between power systems should be what makes the game recognisable, so they have to be decisions, not a chart.

1. A reaction is an event or a state change (a hazard, a status used up, a short root). It is never "A does 1.3x to B".
2. Either side can be hurt by it, including its creator. Steam's symmetric scald is the model.
3. It has a visible cause (a status glow or icon) and can be answered in about a second.
4. A style with no good partner is not weaker. Reactions are extra decisions on top of a complete kit.
5. One reaction per hit, no chains (D-009), a server-wide cap per reaction and one total cap before a second zone type.
6. A status that pairs with several elements hands its element control over every matchup. Soaked is the likely hub
   (Fire, Lightning, Ice all read it). Keep one status per reaction until a playtest says otherwise.
7. A reaction must be reachable in a duel. One that needs a third player is a crowd feature, which is Steam's problem today.

### 2.2 Steam and its unresolved questions

| Question | Where it is recorded | Status and view |
|---|---|---|
| Steam cannot happen in normal play | D-022, `Config/Styles` (`duo`) | A second style is required. See 2.6. |
| 1v1 priming: with one element each and victim-only priming, nobody can ever trigger Steam | `ABILITY_ARCHITECTURE` sections 4 and 7 (row 12), Developer 2 spec section 11 | **Unresolved.** The leading candidate is B, a mid-air clash. For a close-range Brawler it is a weak fit: its waves reach 8, 4 and 24 studs, so they would rarely meet a Water bolt. Duel reachability should not depend on projectiles meeting. |
| What Steam does (Q-01): 5 s, 8-stud radius, 2 per 0.5 s, 20% slow | `Config/Reactions`, M6 | Accepted by Developer 1 as Provisional; Developer 2 has not confirmed (PR #19 open). Nobody has seen it in play. |
| The creator is scalded too (row 7) | `Combat.tickCloud` hurts everyone inside | Provisional. It matters more for a melee fighter: a Brawler is inside the radius by definition. |
| A blocked hit still applies its status and can still react (row 5) | `Elemental.landed` runs on blocked hits | Provisional. Block never stops priming. Revisit after a playtest with melee vs block in mind. |
| Kill credit for a lethal tick; nearest-cloud rule | Developer 2 spec section 9.3 | Not implemented; ticks have no cause and no credit exists. Needed when match structure (Q-02) is decided. |
| Does the slow replicate cleanly (server writes `WalkSpeed`, the client simulates its character)? | `ELEMENTAL_SLICE_PLAN` section 5 | Not verified; Studio only. |
| Cap 8, owner cap 2, dedupe and refresh limits, owner death vs leaving (rows 8, 10) | D-009, `Config/Reactions` | Temporary. Unmeasured at 12 players. |

### 2.3 Proposals compared

| Proposal | Gameplay value | Counterplay | Matchup fairness | Complexity here |
|---|---|---|---|---|
| **Fire + Water -> Steam** (built) | High: one shared hazard that hurts both, readable, works in crowds. | Leave the cloud (about 0.6 s), dash is not slowed, avoid being wet or burning at the wrong moment. | Symmetric by design; neither element owns it. In a duel today it is unreachable, so it favours nobody and does nothing. | Built. The open questions are above. |
| **Water + Lightning** (conduction) | High for Lightning (a payoff for Soaked) and gives crowds a rule: do not clump while wet. | Shed Soaked (4 s or used up), spread out, dash out. | Soaked becomes the hub status for two reactions, which gives Water outsized control. Same victim-only priming problem in a duel. | Low to medium as a status-only **one-shot arc** to other Soaked fighters within a few studs (no zone). High as the "field" in `GAME_DESIGN` (a second zone system). Prefer the arc. |
| **Ice + Fire statuses** (Chilled against Burning) | Medium: mutual cancelling statuses give a real answer to the Brawler's burn and a price for Ice. No cloud, no zone. | Re-apply; the last hit wins. | Moderate risk: if Chilled slows, Ice counters the Brawler's gap closing, and an Ice hit that clears Burning removes the Brawler's finisher. Keep Chilled short, not a root, and the cancel equal both ways. | Low to medium: needs a reaction kind with no zone (`Config/Reactions.Reaction` is Steam-shaped) and a second slow source (`updateSlow` is the only owner of `WalkSpeed` and knows only Steam). A melt that applies Soaked is a chain across hits; defer it. |
| **Wind and environmental effects** | High in crowds: displaces fighters, disperses a Steam cloud, spreads a burn. The first interaction that acts on the world. | Block stops a push, dash out of the gust, and dispersal removes a hazard. | Low risk: pushes do no damage. Moving a cloud onto its owner changes who is hurt, but credit stays with the owner. | Medium to high: a Wind hit meeting a zone needs a new pure check, shifting a zone is a new `SteamField` operation, plus a client event. "A Wind hit inside a cloud ends it" alone is small and reuses `CloudEnd`. |
| **Anti-Magic against supernatural abilities** | Highest identity value of the list: a style whose answer to abilities is timing, not distance. | Only ability hits, only inside a short window, a recovery on a miss. Melee, ticks already running and Steam are untouched. Staggered casts beat it, and it has no ranged tools. | High risk as a passive resistance: any flat resistance decides matches against ability styles before they start. Acceptable **only** as a timed window. Reject immunity and "cannot be hit by abilities" states. | Medium: one victim-side check in the ability hit path ("is a null window open at `at`?") before status, reaction and damage. Pure window rules, testable in Lune. No zone, no engine change. |

### 2.4 How future interactions fit the real architecture

**What already generalises.** `Config/Statuses` (kind, causing element, duration, optional tick), the pair lookup in
`Config/Reactions` with `ReactionRules.find`, and `ReactionRules.applyHit` (snapshot, react, otherwise apply, deterministic
order, a lethal hit still reacts) are not Fire/Water specific: a new status is one row, and `ReactionHit.spec` already
injects its own definitions. `Status` is pure with time as a parameter. `Presentation` writes a `CombatStatus<Kind>Until`
attribute for every status kind automatically. `SteamRules` and `SteamField` hold generic zone logic (dedupe, refresh,
eviction, caps, tick clock, owner removal) driven by `Config`; only the names are Steam's.

**What is Fire/Water specific.** `ElementId = "Fire" | "Water"`; the Burning clock in `Elemental` (`burnNextAt`,
`tickBurning`); in `Server/Combat`, the `if reaction.id == STEAM.id` branch, the singleton `steam` field, `tickCloud` and
`updateSlow`; the `Reaction` type, all of whose fields are Steam-cloud fields; the `CloudStart/Refresh/End` events; the
client colours.

| Concern | Today | What a new interaction needs |
|---|---|---|
| Status application | One path, `Elemental.applyHit`, generic over `Config/Statuses`. | Nothing for a marker or a damage-over-time status. A different effect (cancel, arc, root) needs a reaction kind in `Config/Reactions` next to the Steam zone shape. |
| Expiry | Lazy: `Status.isActive(now)`. The one timer wakes only for casts, effect slices and the Burning tick. | A status with an effect at its end, or any tick other than Burning's, needs a wake-up. Generalise the Burning clock when the second damage-over-time status exists, not before. |
| Eligibility | A hit reacts if the victim holds an active status whose element pairs with the hit's. Victim only. An ability may apply only a status of its own element (`Abilities.check`). | A way to apply a status to the caster or from the attacker (2.6). A rule for two matching statuses (today alphabetical by kind: deterministic, arbitrary). |
| Ownership | A status has none. A zone has the UserId of the hit's owner, outlives the owner's death and goes when the owner leaves. | If an interaction needs "who applied this" (credit, conduction owner) the status record must carry a source: a change to `Status` and its specs. |
| Duration | Global per status, refreshed never stacked; zone numbers in `Config/Reactions`. | A per-source override (Awakening's longer burn) as an optional argument. |
| Replication | Status attributes are automatic. Reactions and clouds are events. | Every new kind must be known to the HUD and VFX that Developer 2 builds: one contract PR per interaction. Cloud events need a kind field once there are two zone types. |
| Environmental effects | None. `world.targets()` lists fighters only. Props would need their own status set and ids, and they are Studio-owned content that the server cannot assume exists. | See Part 3. |
| Many players, performance | One timer, no per-frame loop. Each operation is O(fighters). A Steam tick is zones times fighters, at most 8 zones. | Caps are per reaction. Two zone reactions double the worst case: add one total zone cap before the second, and a speed-modifier combiner before a second slow. |
| Cleanup | Fighter statuses die with the life (the `Entry` is dropped). Zones go with `PlayerRemoving`. | Anything stored per player has one of those two owners and a harness check that proves it (S-group), as for Steam. |

Do not design the general reaction engine now (AGENTS.md rule 7): add each row above when the second thing that needs it
arrives.

### 2.5 Passives

Passives should depend on the fighter's own status or state (for example, Water's concept "Flow State" paying out while
Soaked), not be flat bonuses, and they should be designed together with the style's interaction exposure. A flat passive
(+5% anything) is the damage-multiplier chart by another route. The Inferno Brawler has no passive in D-022 and needs
none yet. Recommendation: no passive before the second style exists, because a passive is only meaningful against
something. The first one belongs with 2.6.

### 2.6 Smallest first interaction, after the second style exists

Assumption: the second style is the **Tidal Vanguard** (D-022). If it is the Anti-Magic duelist (name to be chosen), the
smallest interaction is the null window of 2.3, with the same shape of tests (window open and closed boundaries, melee
unaffected, a running tick unaffected, no status, no reaction and no damage on a nullified hit, a stun ends the window).

It is not a new reaction. It is making the existing one reachable in a Brawler against Vanguard duel.

**Rule.** The Vanguard's movement ability (Current Shift, as D-022 names it) also hits its own
caster once when it leaves. That hit goes through `ReactionRules.applyHit`, the same path as every hit, as an element
Water hit that carries Soaked, with no damage and no stun. If the caster is Burning, the Burning is used up and Steam
appears at their feet, owned by the caster and subject to Steam's dedupe, refresh and caps. Otherwise the caster is Soaked
for the status duration, and the next Fire hit on them, from anyone, makes Steam instead of applying Burning (the order
rule that already exists). In a duel the Brawler cannot make Steam alone, and no third player is needed: the Vanguard
decides. The Vanguard chooses between cleansing a burn at the price of a shared scald and wearing the wet state for
whatever the Vanguard's own kit pays for it. Without such a payoff nobody will choose to be wet, so that payoff is part of
the Vanguard's design, not of this rule.

**Why it is the smallest.** No new reaction, status, zone, event, `Config` schema or contract field. One optional field on
the ability definition (`onSelf: boolean?`), validated by `Abilities.check`, and about ten lines where the ability leaves
(`Elemental.launch`) to run the existing `landed` on the caster. Everything else is existing, tested code. It also avoids
Candidate B's weakness (needing two projectiles to meet), because it uses the Brawler's own Burning, which any fight puts
on the Vanguard. The price is that Steam in a duel is the Vanguard's choice. That fits rule 4 of 2.1: a reaction is an
option, not an obligation.

**Tests.**

- `ReactionHit.spec`: a Water self-hit with Soaked on a Burning set reacts, consumes Burning and does **not** apply Soaked
  (reaction before status); on a clean set it applies Soaked and does not react; a Fire hit on a self-applied Soaked set
  reacts and does **not** apply Burning; a self-applied and a hit-applied Soaked refresh, never stack.
- `Abilities.spec`: `check` rejects `onSelf` without a status (there would be nothing to carry), and the self-hit applies
  no damage and no stun whatever the ability's own numbers are.
- `Status.spec`: expiry of a self-applied status at the exact end moment.
- `SteamRules.spec` and `SteamField.spec` already cover the dedupe, owner cap and global cap that a Vanguard spamming the
  ability would meet; add one case for two clouds from the same owner at one position.
- Harness (Studio, not Lune): a cast stunned before it leaves applies nothing and makes no Steam; death during the cast;
  Soaked ends with the life; the owner cap holds.

---

## Part 3. Environment interactions (Proposed, for Developer 2 to consider)

| Idea | Gameplay value | Complexity | Performance cost | Recommendation |
|---|---|---|---|---|
| Destructible decorative props | Low to medium: impact and readability of power. | Low if cosmetic: the client breaks a prop when it sees a `Launch` or `Hit` event; no authority. High if it changes cover or line of sight, because the server's wall checks (`world.launch`, `world.reachable`) would have to know. | A few parts and a debris pool per prop; must respawn and clean up. | Cosmetic only, with a respawn timer. Anything that changes cover waits. |
| Temporary elemental zones | High in crowds (area control), but it is Steam's whole design. | High: each new zone type needs admission rules, caps, cleanup and events. | Parts and emitters (Developer 2's budget in `PERFORMANCE_RISKS` and the VFX spec); worst case grows with zone types. | No new zone type before a second reaction has been played. Reuse Steam's. |
| Reactive surfaces (the three tagged props, water channels) | Medium to high: gives a duel something to react with (Candidate C). | Medium: the server finds tagged Studio props and keeps a status set per prop. It must still work if a test place omits them. A channel that changes a status (a Burning fighter in water) makes the map decide matchups against Fire. | Very low (three props). | After the first style against style interaction ships, try one prop that holds one status. A surface rule must be about statuses, never about an element's identity. |
| Environmental visual reactions | High for feel, none for rules: scorch on a Fire hit, ripples near water, steam wisps. | Low: client only, driven by existing `Launch`, `Hit`, `Reaction` and `Cloud*` events, no contract change. | Pooled decals and emitters inside the existing budget; honour reduced motion. | **Do first.** Best value for the least risk, and it makes the world feel responsive before any rule exists. |
| Attribute-dependent interactions (Fire melts ice, Water douses braziers) | Medium. | High: every pair is its own rule, and a server rule needs the props above. | Depends on the rule. | Defer. When one is built, tie it to the existing status and reaction code, not a new system. |

---

## Decisions for the project lead

1. **Awakening model.** Recommended (symmetric meter, cap 50 on defeat, 20 s, committed activation, three variants)
   against A (charges) and B (Last Stand). Needed only when the base kit has been played; no work before then.
2. **First interaction.** Is it acceptable that Steam in a duel is the Vanguard's choice (a self-cast, 2.6), instead of a
   clash or a prop? It needs the Vanguard's movement ability to be a self-cast with a payoff for being wet. That is a
   joint design item with Developer 2, who owns the Water concept.
3. **Shared interface changes** that the above implies, each a PR both developers see: the `Awaken` action and the
   Awakening attribute and event, a `cooldownKey` per slot, and (only if an interaction needs credit) a source on a
   status record.
