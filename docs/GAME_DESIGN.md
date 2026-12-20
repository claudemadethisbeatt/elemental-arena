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
