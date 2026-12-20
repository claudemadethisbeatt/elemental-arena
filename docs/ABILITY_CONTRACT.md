# Ability contract: how T1.6 should plug into the combat core

**Status: preparation, Recommended, not confirmed by the developers, no code.** T1.6 (one Fire and one Water
ability from data) depends on T1.0, the Steam and ability specification Developer 2 is drafting (`dev2/steam-design`,
not read or changed here). This file records how an ability must fit what T1.1 to T1.5 built, so T1.6 adds data
and one executor, not a second combat engine (ARCHITECTURE section 7: "one combat system runs every kit").
Names, numbers and effects of the abilities are T1.0's, not this file's.

## 1. Lifecycle: an ability is a Fighter action

- An ability is a `Casting` action: `Fighter.start(fighter, spec, now)` with `spec = { state = "Casting",
  activeSeconds = castSeconds, recoverySeconds = ..., cooldownKey = "Ability:<slot>", cooldownSeconds = ... }`
  built from its definition, the same way `Shared/Dash` and `Shared/Block` build theirs. That gives refusal
  by state and cooldown, recovery, stun interruption (`Casting` can be stunned), death cleanup and the
  one-new-life-resets-everything property for free.
- It is refused from `Attacking`, `Recovering`, `Blocking`, `Dashing`, `Stunned` and `Dead` by the existing
  transition table (`Idle` to `Casting` only). The one exception is Ignition Fist, out of the recovery of a light attack
  that connected (D-022, Provisional; ARCHITECTURE "Cancels"). A dash cancel stays a Phase 2 decision.
- Starting one ends the combo, like a dash and a block do (`LightCombo.interrupt`).

## 2. The request

`ActionRequest` already declares `Ability` (and the sequence gate and rate limit apply). It carries no slot or
aim yet. T1.6 adds, in `Net/Contract.luau` through a pull request both developers can see: `slot` (an integer
from 1 to 4, validated as the contract validates `dx` and `dz` today, and rejected on every other action) and,
if the ability aims, the same `dx`/`dz` pair a dash has. The server never trusts either: the slot only names
an ability the player's element has, and an aim is only a direction hint.

## 3. Resolution: the same path as a light attack's hit

- **When an effect lands.** The single server timer (`rearm`) already wakes for the soonest of every state end,
  hit moment and held request (`LightCombo.nextEventAt`). An ability's pending effect (its cast ending, a
  projectile arriving) becomes one more kind of due moment in the same function, so there is still one timer
  and no per-ability loops. Pending effects belong to the fighter and are dropped on stun, death and removal,
  as a combo's hit is.
- **Who it reaches.** `Shared/Hit` generalizes from the cone to a shape (cone, circle, line) chosen by data;
  the target list, the "alive" test and the id-ordered resolution stay.
- **What it does.** Through `Combat.hurt`, so health, death, stun and the block's mitigation behave exactly as
  for a light attack. Whether a block mitigates an ability, and how much, is a design decision (see 5).

## 4. Data

An ability definition is data in `src/shared/Config` (cost, cooldown, cast time, shape, damage, element) and a
test that every definition passes a `check` like `Dash.check` and `Block.check`. Adding an element or an
ability must not touch `Server/Combat`, which is the test of whether the contract is right.

## 5. Open decisions for the developers (Recommended answers, none confirmed)

| # | Question | Recommended |
|---|---|---|
| 1 | Does a block stop an ability's damage? | Yes for direct damage, with the same arc; no for areas that surround. Needs T1.0's numbers. |
| 2 | Can a hit interrupt a cast? | Only a stunning hit (the finisher), as for every other action. |
| 3 | Can an ability be started from `Recovering` or cancel a dash? | Not a dash. Out of `Recovering` only Ignition Fist, after a light attack that connected (D-022, Provisional). |
| 4 | Resource cost and cooldown display | T1.8 (HUD) reads `CombatCooldown` attributes published like `CombatState`; not built. |
| 5 | Steam (T1.7): where the reaction hook sits | Next to `Combat.resolveHit`: an ability hit on a target that carries the other element emits one reaction request to the reaction runtime, which owns caps and cleanup (ARCHITECTURE section 8). Not before T1.0 is confirmed. |

## 6. What not to do

No second timer system, no per-ability state machine, no ability code that reads `os.clock()` outside the
single reading per operation, no client-reported hit, no asset ID in code or data until a human uploaded it.
