# Combat interaction matrix

What every combat request does to a fighter in every state, and what a hit does to a victim in every
state, for the Phase 1 features built so far (T1.1 combat core, T1.2 input, T1.3 light combo, T1.4 dash,
T1.5 block). **Status: describes the implementation on `go/blocking` and the branches under it; the numbers
are Temporary agent defaults (docs/DECISIONS.md), not confirmed design.**

The rows below are not hand-written: `tests/CombatMatrix.luau` holds them as data and
`tests/CombatMatrix.spec.luau` asserts each one against the real pure rules (`Shared/Fighter`,
`Shared/LightCombo`, `Shared/Dash`, `Shared/Block`). If a rule changes, a row fails; this file is regenerated
from the same data. The server adapter (`Server/Combat`: the wall sweep of a dash, a block's mitigation applied
at the instant a hit lands, timers, replication) is not in the matrix: Studio tests S7 to S11 cover it
([OVERNIGHT_STUDIO_CHECKLIST.md](OVERNIGHT_STUDIO_CHECKLIST.md)).

## Vocabulary

| Word | Meaning |
|---|---|
| allowed / started | The action began. The Fighter changed state and its cooldown (if any) started. |
| rejected / refused | Nothing changed. The reason is one of `dead`, `state` (the transition table forbids it), `cooldown`, `early`, `busy`, `held`. |
| buffered / held | A light attack requested in the last `bufferSeconds` (0.2 s) of a non-final swing is kept in one slot and starts the instant the swing ends. Nothing else is ever buffered: a dash or a block requested too early is refused, not queued. |
| interrupting | A stun (a stunning hit, or the debug command) ends the current action, cancels its pending hit, drops a held request, forgets the combo and eases a dash to a stop. Death does all of that at once. |
| deferred | Not built in Phase 1: see the end of this file. |

## States

Reachable in Phase 1: `Idle`, `Attacking`, `Recovering`, `Blocking`, `Dashing`, `Stunned`, `Dead`.
`Dodging` and `Casting` exist in the model (ARCHITECTURE section 4) and are reachable only through the Studio
debug command `act`; no request starts them yet. Legal transitions are the table in ARCHITECTURE section 4.
Two consequences worth stating: a fighter in `Recovering` may start `Attacking` (that is how a combo
continues, and also how a light attack follows a dash) but not `Dashing` or `Blocking`; and `Blocking` can
only end by release, by its longest hold, by a stun (guard break) or by death.

## Requests

**LightAttack**

| ID | Fighter is | Result |
|---|---|---|
| M01 | Idle | started, stage 1 |
| M02 | Attacking, early in the swing | refused (early) |
| M03 | Attacking, in the last 0.2 s of the swing | held |
| M04 | Attacking, a request already held | refused (held) |
| M05 | Attacking, the final stage | refused (busy) |
| M06 | Recovering from stage 1, inside the continue window | started, stage 2 |
| M07 | Recovering from the final stage (its cooldown runs) | refused (cooldown) |
| M08 | Idle, inside the final stage's cooldown | refused (cooldown) |
| M09 | Dashing | refused (state) |
| M10 | Recovering from a dash | started, stage 1 |
| M11 | Idle, dash on cooldown | started, stage 1 |
| M12 | Blocking | refused (state) |
| M13 | Idle, block just released | started, stage 1 |
| M14 | Stunned | refused (state) |
| M15 | Dead | refused (dead) |

**Dash**

| ID | Fighter is | Result |
|---|---|---|
| M16 | Idle | started |
| M17 | Attacking, in the buffer window | refused (state) |
| M18 | Recovering from an attack | refused (state) |
| M19 | Dashing | refused (state) |
| M20 | Recovering from a dash | refused (state) |
| M21 | Idle, dash on cooldown | refused (cooldown) |
| M22 | Idle, inside the final stage's cooldown | started |
| M23 | Blocking | refused (state) |
| M24 | Idle, block just released | started |
| M25 | Stunned | refused (state) |
| M26 | Dead | refused (dead) |

**BlockStart**

| ID | Fighter is | Result |
|---|---|---|
| M27 | Idle | started |
| M28 | Attacking, in the buffer window | refused (state) |
| M29 | Recovering from an attack | refused (state) |
| M30 | Dashing | refused (state) |
| M31 | Recovering from a dash | refused (state) |
| M32 | Idle, dash on cooldown | started |
| M33 | Blocking | refused (state) |
| M34 | Idle, block released 0.2 s after its press (cooldown 0.6 s) | refused (cooldown) |
| M35 | Stunned | refused (state) |
| M36 | Dead | refused (dead) |

**BlockEnd**

| ID | Fighter is | Result |
|---|---|---|
| M37 | Blocking | lowered |
| M38 | Idle | nothing |
| M39 | Attacking, in the buffer window | nothing |
| M40 | Dashing | nothing |
| M41 | Idle, block already released | nothing |
| M42 | Stunned (a guard break already ended the block) | nothing |
| M43 | Dead | nothing |

Notes on the rows:

- M03 and M04: the held request starts when the swing ends, if the fighter was not stunned or killed first, and
  is checked again when it fires. A second request while one is held is refused (`held`).
- M06: a request in `Recovering` after a non-final stage starts the next stage if the swing ended less than
  `continueWindowSeconds` (0.5 s) ago, cutting the recovery short; otherwise stage 1.
- M07 and M08: the final stage sets a cooldown that outlasts its swing and recovery by `finalCooldownSeconds`
  (0.4 s). A dash and a block are not held by it (M22, M24): the cooldown keys are separate.
- M10, M13, M24: a dash or a block that has just ended does not hold up a light attack, and starting either
  one (M16, M27) ends the combo, so the attack that follows is stage 1.
- M16: in the server, a dash is also refused when the wall sweep leaves less than `minDistanceStuds`, or the
  character cannot be driven (anchored assembly): nothing is spent in that case. That check is the adapter's.
- M34: the block's cooldown runs from the press (0.6 s), so tapping it does not allow a faster repeat.
- M37 to M43: `BlockEnd` lowers a block and does nothing otherwise. The server counts the ones that did
  nothing as `Refused`, which is harmless.
- `Ability` has no executor in Phase 1: the request is valid but counted `NoExecutor` (T1.6 adds it).

## Hits received

A hit lands when a light attack's hit moment arrives (all fighters are advanced to that instant first, hits of
one instant are resolved in player-id order). The victim's state at that instant decides what the hit does:
the table applies the block's rules (a block mitigates if the attacker is inside its arc), then damage, then a
stun if the hit stuns and did not kill. Victim at the origin facing -z; "front" is an attacker 4 studs ahead,
"behind" 4 studs back. Damage and stun are one stage-1 hit (6, no stun) and the finisher (10, 0.5 s stun).

| ID | Victim is | Hit | Victim afterwards |
|---|---|---|---|
| H01 | Idle | a hit from the front, 6 damage, 0s stun | Idle, health 94 |
| H02 | Idle, a stunning hit (the finisher) | a hit from the front, 10 damage, 0.5s stun | Stunned, health 90 |
| H03 | Attacking, a non-stunning hit (a trade) | a hit from the front, 6 damage, 0s stun | Attacking, health 94 |
| H04 | Attacking, a stunning hit | a hit from the front, 10 damage, 0.5s stun | Stunned, health 90 |
| H05 | Recovering from an attack, a stunning hit | a hit from the front, 10 damage, 0.5s stun | Stunned, health 90 |
| H06 | Dashing, a stunning hit | a hit from the front, 10 damage, 0.5s stun | Stunned, health 90 |
| H07 | Blocking, hit from the front | a hit from the front, 6 damage, 0s stun | Blocking, health 98.5 |
| H08 | Blocking, the finisher from the front (stun ignored) | a hit from the front, 10 damage, 0.5s stun | Blocking, health 97.5 |
| H09 | Blocking, hit from behind | a hit from the behind, 6 damage, 0s stun | Blocking, health 94 |
| H10 | Blocking, the finisher from behind (guard break) | a hit from the behind, 10 damage, 0.5s stun | Stunned, health 90 |
| H11 | Stunned, a non-stunning hit | a hit from the front, 6 damage, 0s stun | Stunned, health 94 |
| H12 | Stunned, a stunning hit (refreshed, never shortened) | a hit from the front, 10 damage, 0.5s stun | Stunned, health 90 |
| H13 | Dead | a hit from the front, 6 damage, 0s stun | Dead, health 0 |

Notes on the rows:

- H03: stages 1 to 3 do not stun, so two fighters hitting each other in the same instant trade blows; neither
  swing is cancelled.
- H07 and H08: a block in front stops 75 % of the damage and the stun. H09 and H10: a block does nothing from
  behind, and a stunning hit from there breaks it (the table's `Blocking` to `Stunned`).
- H12: a stun on a stunned fighter refreshes it and never shortens it.
- A hit on a fighter whose Humanoid is already at 0 health, or whose Fighter is dead, never lands (H13): the
  server marks it not alive when it picks targets. A hit that was evaluated at the same instant as the blow
  that killed its attacker still lands (a trade); a hit cancelled earlier never reaches the server's resolver.
- A character that dies, leaves or respawns loses everything: a new life is a new Fighter and a new combo, and
  the dash movement, timers and listeners are removed with the old one.

## Deferred (not built in Phase 1)

Heavy attack, dodge, counters, parry, perfect block, guard meter, guard break by damage, aerial actions,
dash-cancels and any other cancel out of `Recovering` (a Phase 2 decision, ARCHITECTURE section 4; the one
exception is Ignition Fist after a light attack that connected, D-022), abilities
and casting (T1.6), reactions (T1.7), ultimate. Each would be a new row here and a new rule in `src/shared`.
