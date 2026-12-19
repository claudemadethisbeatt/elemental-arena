# Elemental ability architecture: Fire, Water and Steam (preparation)

Status: **Proposed. A preparation document by Developer 1's agent. No mechanic is implemented, no module in this file
exists, and nothing here is a confirmed human decision.** Every elemental rule and number is Provisional until both
developers confirm `docs/T1_0_DECISION_SHEET.md` (PR #19, not on this branch) or change it. It builds on
[ABILITY_CONTRACT.md](ABILITY_CONTRACT.md) (how an ability plugs into the combat core), Developer 2's revision 2
specification (`docs/STEAM_AND_ABILITIES_SPEC.md` on `dev2/steam-design`, PR #2) and
[COMBAT_INTERACTION_MATRIX.md](COMBAT_INTERACTION_MATRIX.md). Per AGENTS.md, `T1.6` and `T1.7` stay `todo` until the
rows marked "needed first" in the decision sheet are confirmed.

## 1. What the combat core already gives an ability

| Need | Already there | Where |
|---|---|---|
| A cast is a timed action with a cooldown | `Casting` state, `Fighter.ActionSpec { state, activeSeconds, recoverySeconds, cooldownKey, cooldownSeconds }`, legal `Idle` to `Casting` | `Shared/Fighter`, `Shared/CombatState` |
| Start an action from the server | `Combat.startAction(player, spec)` | `Server/Combat` |
| One timer, no per-effect loops | `rearm` wakes for the soonest due moment | `Server/Combat` |
| A request path with limits and ordering | `ActionRequest`: allow-list, rate limit, sequence gate; `Ability` is already an allowed action, with no executor | `Shared/Net`, `Server/Network`, `Server/Actions` |
| Damage, death, stun, block mitigation | the local `hurt` and `resolveHit` in `Server/Combat` | `Server/Combat` |
| Which reaction two elements make | `ReactionRules.find(a, b)`, order-free, `Steam` with `maxActive = 8` | `Shared/ReactionRules`, `Shared/Config/Reactions` |
| Cleanup on death, stun, removal | the same removal and `die` paths a combo and a dash use | `Server/Combat` |

An ability therefore adds **data, one executor and two pure modules**. It must not add a second timer, a second
state machine or a client-decided result (ABILITY_CONTRACT section 6).

## 2. Proposed shape (interfaces only)

All names are proposals for the contract and implementation PRs.

| Piece | Kind | Interface | Notes |
|---|---|---|---|
| `Shared/Config/Abilities` | data and `check` | `{ id, element, castSeconds, recoverySeconds, cooldownSeconds, shape, rangeStuds, speedStudsPerSecond, damage, stunSeconds, status }` per ability; `Abilities.check` like `Dash.check` | Adding an ability or element changes data only. |
| `Shared/Config/Input` additions | data | semantic actions `Ability1`, `Ability2` | after PR #7 is on `main` |
| `Net/Contract` | contract | `ActionRequest` accepts `slot` (integer) for `Ability`, and the same `dx`, `dz` aim pair as `Dash`; both rejected on every other action | a PR both developers see |
| `Shared/Status` | pure | `apply(set, kind, now, seconds)`, `isActive(set, kind, now)`, `consume(set, kind)`, `nextEndAt(set)`; time is a parameter | `Burning`, `Soaked`; the slow is derived from a status, not stored twice |
| `Shared/SteamRules` | pure | `admit(zones, candidate, now, config) -> Decision`: ignore (dedupe), refresh, create, create-after-evicting-oldest-own, refuse (global cap) | the 4-step order of revision 2 section 3 note 4; every number from `Config/Reactions` |
| `Server/Abilities` | adapter | the executor behind the `Ability` action: slot to ability, `Combat.startAction`, schedule the effect, resolve it | no rules of its own |
| `Server/Steam` | adapter | the zones for the world, one tick for all of them, ownership, cleanup | uses `SteamRules.admit` and the shared timer |
| Presentation | read-only | attributes for element and slot cooldowns; one server-to-client events remote | clients show, never decide |

The pure modules are testable in Lune, which is where most of the risk lies (ordering, limits, expiry).

## 3. How a hit with an element resolves

Provisional, from revision 2 section 3 note 1 and decision sheet row 6.

1. The server resolves the effect at its computed time (projectile arrival or wave pass), not per frame.
2. The server snapshots the victim's elemental status first, before damage or any status change. Revision 2 does it
   in this order so that a lethal hit on a Soaked fighter still makes Steam where the fighter fell.
3. Damage through the same path as a light attack, so health, death, stun and block behave as everywhere else.
4. `ReactionRules.find(abilityElement, snapshottedStatusElement)`. On a match: the victim's opposite status is
   consumed, `SteamRules.admit` decides whether a cloud appears, and the hit's own status is **not** applied.
5. On no match, and if the victim survived: apply or refresh the ability's own status.

The order matters: checking before applying stops one hit from starting a chain, and stops `Soaked` from erasing
`Burning` before Steam can fire. One pure function with a unit test pins it.

Interactions with the existing core (what the matrix says, plus what this adds):

| Situation | Provisional rule | Open |
|---|---|---|
| Blocked front hit | the block's damage reduction applies; status is still applied (row 5) | sheet row 5, human |
| Dashing | no immunity; a dash dodges by leaving the hit volume | none |
| Stunned or dead during the cast | the cast is cancelled, the pending effect is dropped (like a combo's hit) | none |
| Owner dies or leaves | a cloud lasts its time after death, is removed at once on leaving (row 10) | sheet row 10, human |
| Cleanup | a fighter's statuses and pending effects are removed on death, respawn and `PlayerRemoving`; a zone belongs to a zone record and follows the owner rule above | tested in Lune (rules) and by a Studio lifecycle check |

## 4. The Steam priming problem and the candidates

**The problem.** Steam is made when a Fire hit meets a Soaked target or a Water hit meets a Burning one. If each
player has one element and there are two players, nobody can ever trigger it: the Fire player can only set the other
alight, the Water player can only soak, and neither has the second element. A 1v1 would show no Steam at all. With
three or more players it works (one player primes, another detonates), so the problem is the duel and the first
vertical slice, which is a duel.

Candidates, from Developer 2's section 11 and the decision sheet. **All are Provisional and none is chosen.** The letters A to D below name the priming candidates of revision 2 section 11; they are not the Q-01 mechanic letters (Veil, Scald, Pressure).

| Candidate | What it is | 1v1 | 8 to 12 players | Readability | Build size | Exploit resistance | Future elements | Contract fit |
|---|---|---|---|---|---|---|---|---|
| A. Both abilities on every player (development harness) | Fire on key 1, Water on key 2 for everyone | works | works | best: no extra object | smallest | best: pure status rules, per-slot cooldowns | **not a permanent design** (single-element kits are the game design); Developer 1 approved it in chat on 2026-12-19 as a development-only harness (Provisional, not Decided) | slot 1 and 2; see the slot conflict in DEV2_COMPATIBILITY |
| B. Mid-air clash | a Fire bolt meeting a Water wave in flight makes Steam where they meet | works only if both are fired into each other | works | good (one event, one place) | medium: a swept intersection of two movers, solved analytically at a computed time | good, but timing and aim can be forced by a spammer | generalizes to every pair | needs a list of live movers |
| C. Reactive props | three arena props hold a status and react | works | works | good, but the props are Studio-owned world content | medium plus a dependency on place content | good | generalizes (props, conduits) | the server must find props in `Workspace`; breaks if the place changes |
| D. Ground markers | an impact leaves a short marker; the opposite element on it makes Steam | works | clutters: up to 12 markers and 8 clouds | worst | medium plus a second zone system | adds a state to clean up | scales badly (21 ring types for 6 elements) | a second zone type |
| Original patches (Ember Patch, Wet Patch) | two ground zones that react | works | clutters | poor | largest | most state | scales badly | two extra zone systems |

**Recommended (Provisional, an agent proposal):**

1. Build **A** first, labelled everywhere as a development harness. It is the only candidate that can be built and
   tested without a design guess, it exercises the whole pipeline (status timers, reaction order, Steam limits, cleanup,
   death, respawn, leaving) in one player or two, and every rule in it is reused by every other candidate.
2. Keep **B** as the leading single-element mechanism for the decision that follows Q-03 (how an element is chosen),
   decided after a human has felt A in a playtest. Keep C and D on the shelf.
3. Do **not** treat A as the permanent answer. Preserved as unresolved: which single-element mechanism is the real
   game.

This is the same staging as Developer 2's section 11.4 and the decision sheet; the independent comparison above
reaches it through build size and testability, not preference.

## 5. Contract changes this needs (a PR both developers see)

1. `ActionRequest.slot` and, for aimed abilities, `dx` and `dz`, with the existing unit-range validation. Reject both
   on every other action. Test in `Net.spec` (malformed, extra keys, out of range, wrong action).
2. `Config/Input`: `Ability1`, `Ability2`.
3. `Config/Reactions`: the Steam fields of revision 2 (radius, duration, tick, damage, slow, refresh, dedupe,
   per-owner cap), all Provisional.
4. `Config/Abilities` and its `check`.
5. Presentation: an element attribute on the character (`CombatElement`), slot cooldown attributes (Developer 2 proposes
   `Ability<N>ReadyAt` and `Ability<N>Duration`) and one events remote. Recommended **before** adding any attribute:
   make `Combat.publish` write only changed values (COMBAT_AUDIT L1), and compute a cooldown's ready time once when the
   cooldown starts (DEV2_COMPATIBILITY, section 3).
6. `INTEGRATION_CONTRACTS.md` moves each entry from Proposed to Implemented when it lands.

## 6. Tests this needs

| Where | What |
|---|---|
| Lune, `Status.spec` | apply, refresh without stacking, expiry at the boundary, consume, `nextEndAt`, time injected |
| Lune, `SteamRules.spec` | the four admission steps in order, refresh at the cap, per-owner eviction, refusal at 8, dedupe window edges |
| Lune, `Abilities.spec` | every definition passes `check`; bad data fails |
| Lune, `Net.spec` | the new request fields |
| Lune, an ordering test | a hit that matches a reaction does not apply its own status; one that does not, does |
| Studio harness | a lifecycle check: cast then death, respawn, leaving; clouds cleaned; no leaked connections |
| Studio, human | projectile feel, cloud readability, slow feel (playtest, not decided here) |

## 7. Decision sheet (short)

| # | Decision | Recommended | Status |
|---|---|---|---|
| 1 | Steam mechanic for the first slice (Q-01 options: A Veil, B Scald, C Pressure) | B, Scald (a 5 s cloud with damage over time and a slow) | needs both developers |
| 2 | What triggers it | status only, no ground patches | needs both developers |
| 3 | Who has which element | both abilities on every player (Candidate A) for the slice | needs both developers; **not a permanent rule** |
| 4 | Ability request | `slot` plus an aim hint, validated like Dash | needs both developers, contract PR |
| 5 | Block versus abilities | blockable, status still applies | human |
| 6 | Order of effects | reaction first, then status | human |
| 7 to 11 | ownership, limits, knockback, round end, numbers | revision 2 defaults, no knockback in the first build | human |
| 12 | Single-element mechanism for the real game | undecided; B leads | **unresolved**, after Q-03 and a playtest |
| 13 | Slot meaning when both abilities exist | slot = index into the player's own ability list, one cooldown key per slot | needs both developers (DEV2_COMPATIBILITY, section 4) |

## 8. Not done

No module, config, test or contract change was written for abilities. No Steam behavior was chosen or implemented.
Nothing in this file was run in Studio.
