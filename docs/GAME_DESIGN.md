# Game design

Elemental Arena is an original competitive supernatural action game for Roblox. Status labels follow
[DECISIONS.md](DECISIONS.md): **Confirmed** items were decided by the human developers; everything
marked **Provisional** is a proposal that can change.

## Vision (Confirmed, D-002, D-003)

Fast, readable, skill-based arena fights where each player wields one element, and the elements
*interact*. One hybrid combat system draws on three quality benchmarks:

| Benchmark | What we take from it |
|---|---|
| The Strongest Battlegrounds | Responsive close-range combat, satisfying combos, defensive timing, impactful animation, mechanical skill |
| Elemental Battlegrounds | Distinct element abilities, tactical positioning, element-specific playstyles, ability interactions, area control |
| Jump Force | Cinematic supernatural abilities, expressive movement, dynamic camera, dramatic ultimates, choreography |

These are benchmarks only. No assets, characters, animations or code are taken from them.

## Signature mechanic: elemental interaction (Confirmed concept)

Abilities leave elemental effects on players, other abilities and designated props. When two
different elements meet, the server can produce a **reaction** with its own gameplay effect. Reactions
are fictional game rules, not chemistry. The goal is strategy: setting up, baiting and denying
reactions, not decoration.

Provisional reaction list (only Steam is planned before Phase 4):

| Pair | Reaction |
|---|---|
| Fire + Water | **Steam** (Phase 1) |
| Water + Lightning | Conductive energy field |
| Water + Ice | Frozen terrain |
| Fire + Wind | Expanded flame |
| Earth + Fire | Temporary molten terrain |
| Earth + Water | Mud terrain |
| Light + Shadow | Resonance distortion |

**Steam's gameplay effect is not decided** (Open Q-01, TASKS T1.0). Candidate effects to choose from:
a short-lived cloud that blocks line of sight, slows those inside, or deals light damage over time.

## Core loop (Provisional)

1. Select an element. 2. Enter an arena. 3. Fight. 4. Use movement, defense and abilities.
5. Discover and exploit reactions. 6. Improve skill and understanding. 7. Earn rewards.
8. Customize presentation. 9. Play again.

Match structure (Q-02), element selection (Q-03) and progression (Q-04) are open human decisions.

## Initial elements (Provisional, D-008)

### Fire: offensive pressure

> Direction change (D-022): the playable Fire fighter is now the **Inferno Brawler** (Elemental category, Fire attribute: close-range flame martial arts: Ignition Fist, Crimson Rush, Infernal Roar with a knockback, and a planned ultimate, Inferno Awakening). The table below is the earlier element-first concept; Ember Burst remains only as test data.

Expressive movement, persistent effects, aggressive presentation.

| Slot | Concept |
|---|---|
| Passive | Ember Momentum |
| Ability 1 | Ember Burst |
| Ability 2 | Flame Rush |
| Ability 3 | Blazing Arc |
| Ability 4 | Inferno Field |
| Ultimate | Solar Cataclysm |

### Water: adaptive control

Fluid movement, area control, flexible offense and defense.

| Slot | Concept |
|---|---|
| Passive | Flow State |
| Ability 1 | Tidal Pulse |
| Ability 2 | Current Shift |
| Ability 3 | Whirlpool |
| Ability 4 | Rising Tide |
| Ultimate | Ocean's Dominion |

Names are concepts with no mechanics yet. Phase 1 implements **one** ability per element (which one is
part of T1.0). Future candidates: Earth, Lightning, Wind, Ice, Light, Shadow (not before Phase 9).

## Shared combat verbs (Provisional)

Light attack combo, heavy attack, directional dash, block, dodge, counter, element abilities, aerial
actions, ultimate. Phase 1 needs only: light combo, dash, block, one ability per element.

## Prototype arena: The Confluence (Provisional)

A compact arena for 2-player testing that scales to small groups.

- Open central fighting area, about 120 x 120 studs, flat.
- Two elevated platforms (6-10 studs high) reachable by ramps, for vertical play and dash tests.
- Decorative water channels on two edges (cosmetic; not deep water in Phase 1).
- Two or three designated reactive props (marked, anchored) for future environment reactions.
- Two elemental monuments (Fire, Water) as landmarks; non-interactive in Phase 1.
- Spawn points on opposite sides, at least 60 studs apart, with clear sightlines.
- Invisible boundary walls and a kill plane below the map.
- Plain materials and neutral colors so element effects stay readable.

Blockout specification and acceptance: [GEMINI_HANDOFF.md](GEMINI_HANDOFF.md), work package WP-A.

## Phase 1 prototype scope

See [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md), Phase 1. The prototype answers one question:
**is the core combat enjoyable enough to justify expansion?**

## WP-B: Steam and first-ability design draft (Provisional, proposal for T1.0 / Q-01)

> **Status: every item in this section is Provisional.** Nothing here is a decision until both
> developers confirm it (AGENTS.md; D-007 only confirms that Steam is the first reaction). No code,
> config or networking is changed by this proposal. All numbers are starting points for the first
> Studio playtest. Health is not yet defined in the repo, so damage is given as a percentage of an
> assumed **100 max health** and must be rescaled once T1.x defines health.

### Three candidate Steam mechanics

| | **A. Veil** (vision cloud) | **B. Scald** (damage-over-time zone) | **C. Pressure** (build-up, then burst) |
|---|---|---|---|
| Core idea | Cloud hides players and blocks lock-on/targeting across it | Cloud deals light damage per second and a mild slow | Time inside builds Pressure stacks; at 3 stacks the player is knocked back and briefly staggered |
| Strategic depth | Medium. Ambush, escape, bait, flanking | Low-medium. Mostly "do not stand there" | High. Fire/Water players choose to herd, bait or avoid stacking |
| Counterplay | Leave the cloud, wait it out, area attacks still hit, listen for cues | Walk out, dash through, block does not help | Leave before 3 stacks (stacks decay), dash resets 1 stack, block halves gain |
| Readability | Risky: fog can hide the very thing the player needs to read. Needs strong silhouettes and cue sounds | Best: a visible hazard with a clear damage number | Good if stacks show on the HUD and the character; needs a stack indicator |
| Balance risk | Medium. Can become a camping tool or frustrate the hidden player | Low. Easy to tune with one number, but it favors whoever has more control | Medium-high. Stack rate, decay and knockback interact |
| Implementation complexity | Medium. Mostly client presentation, plus server rule for lock-on. No new damage path | Low. Reuses damage and a slow status; needs a zone with a server tick | High. New per-player stack state, decay, knockback and stagger states in combat |
| Touches shared code? | Possibly (targeting rule) | Possibly (slow status) | Yes (new combat states). Needs Developer 1 |

### Recommendation for the first playable prototype

**Mechanic B, Scald, with one Veil-style cue.** It is the cheapest to build, the easiest to read and to
test, and it gives Steam a clear identity (area denial) without new combat states. Pure fog (A) is the
worst for a game that needs readable combat, and C is the most interesting but the biggest build, so C
is a good Phase 2 candidate once the combat state model is settled. Add a light visual haze (purely
cosmetic, no gameplay effect) so the hazard reads as steam rather than fire. **This is a
recommendation only; the developers decide.**

### Provisional Steam effect (mechanic B)

| Property | Value |
|---|---|
| Creation | A Fire effect and a Water effect overlap (see "Reaction behavior" below) |
| Radius | 8 studs (cloud, centered on the reaction point) |
| Duration | 5 seconds |
| Effect on players inside | 4% max health per second (applied every 0.5 s as 2%), and 20% move speed reduction while inside. Applies to every player including the creator |
| Limits | Global max active: 8 (D-009, Temporary). Per player max: 2 owned clouds (the oldest is removed first) |
| Refresh vs stack | Refresh, never stack. A new Steam within 6 studs of an existing one resets that cloud's remaining time to 5 s and does not enlarge it. Damage from overlapping clouds does not add up: highest tick only |
| Arena | Plain ground only. No effect on props in Phase 1 |
| Cleanup | Removed when its owner leaves, on death of the owner (provisional), and at round end |

### Initial abilities

Both are Ability 1 from the concept kits (D-008), chosen because they are single, simple, ranged
actions that are easy to build from data.

#### Fire: Ember Burst (Provisional)

| Property | Value |
|---|---|
| Input | Key 1 (mobile: button 1) |
| Cast time | 0.25 s |
| Cooldown | 6 s |
| Range | 40 studs, projectile speed about 80 studs/s |
| Damage | 12 on direct hit |
| Duration | Leaves an **Ember Patch** (radius 4 studs) for 4 s at the impact point |
| Status | Direct hit applies **Burning**: 2 damage per second for 3 s (does not stack, refreshes) |
| Reaction behavior | Ember Patch and Burning targets count as **Fire** for Steam |

#### Water: Tidal Pulse (Provisional)

| Property | Value |
|---|---|
| Input | Key 1 (mobile: button 1) |
| Cast time | 0.35 s |
| Cooldown | 7 s |
| Range | 30 studs, wave speed about 60 studs/s, width 6 studs |
| Damage | 8 on hit, with 6 studs of knockback |
| Duration | Applies **Soaked** for 4 s. The wave leaves a **Wet Patch** (radius 4) for 3 s at its end point |
| Status | Soaked removes Burning on the target |
| Reaction behavior | Wet Patch and Soaked targets count as **Water** for Steam |

### Reaction behavior (Provisional)

| Trigger | Result |
|---|---|
| Fire hit on a Soaked target | Steam at the target. The Soaked status is consumed |
| Water hit on a Burning target | Steam at the target. Burning is consumed |
| Ember Patch overlaps a Wet Patch | Steam at the overlap center. Both patches are consumed |
| Same pair, same location, within 1 s | Only one Steam is made |
| Steam limits reached | The new Steam is refused, nothing else changes |

The reaction itself is already server-side (`ReactionRules`); this proposal only fills in numbers and
effects. Direct damage from a reaction trigger is not added, so the reaction is a bonus, not a
damage multiplier.

### Open questions for both developers

1. Do you accept B for the prototype, or do you prefer A or C? (Q-01)
2. Should Steam hurt its creator? Proposed: yes, to keep it a decision rather than free damage.
3. What max health and base melee damage should these numbers be scaled to?
4. Is the 40 and 30 stud ranges sensible for a 120 x 120 stud arena? They are untested.
5. Studio checks still needed: projectile feel, Steam cloud readability, slow feel, cooldown pacing.
   See [STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md). None of these were run.

### WP-B revision 2 (Provisional, responses to T1.0 review notes and combat-core integration)

The original WP-B proposal above is preserved verbatim (`commit 8f3e6fe`). Revision 2 refines the
provisional specification against the merged `Fighter` combat core (`T1.1`, `D-019` `maxHealth = 100`
Temporary) and closes all eight `T1.0` review gaps and all eleven review questions in
[DEVELOPER2_REVIEWS.md](DEVELOPER2_REVIEWS.md) without modifying any `src/` code:

- **Full Revision 2 specification:** [STEAM_AND_ABILITIES_SPEC.md](STEAM_AND_ABILITIES_SPEC.md)
- **Trigger & limit pipeline diagram:** [../art/concepts/steam-reaction-flow.svg](../art/concepts/steam-reaction-flow.svg)
- **Key Revision 2 refinements (all Provisional until both developers confirm `T1.0` / `Q-01`):**
  1. **Status-triggered Steam only in Phase 1:** Drops `Ember Patch` and `Wet Patch` ground zones for
     the first playable slice so `Steam` is the single ground hazard zone.
  2. **Deterministic effect order:** On hit, snapshot target status and check `ReactionRules.find`
     *before* status application; on a `Steam` match, consume the opposite status and do *not* apply
     the incoming hit's status (preventing single-hit alternating Steam chains).
  3. **Ownership & 4-step limits:** Triggering attacker owns the cloud; evaluated as `1.0 s` dedupe
     (`<= 4` st) -> `<= 6` st refresh (allowed even at the global `maxActive = 8` cap) -> `2` per-owner
     cap (evicts owner's oldest) -> `8` global safety cap (`D-009`, refuses new cloud).
  4. **Combat & lifecycle integration:** Direct hits respect frontal `Blocking` mitigation while
     omnidirectional `Burning`/`Steam` ticks do not; `14`-stud `Dash` ignores `WalkSpeed` slow;
     `Tidal Pulse` knockback is deferred until `T1.4` passes Studio `S10`; Steam uses a cylindrical
     `[-2, +6]` stud height band, persists through owner death (`5.0 s`), and destroys immediately on
     `PlayerRemoving`.
