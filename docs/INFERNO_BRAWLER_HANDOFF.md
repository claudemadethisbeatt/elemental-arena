# Inferno Brawler: handoff for Developer 2

Status: **Provisional.** Written by Developer 1's agent from the code on this branch. Nothing here is a human
decision, and nobody has played the fighter in Studio yet. Details live in [DECISIONS.md](DECISIONS.md) D-022 and
[INTEGRATION_CONTRACTS.md](INTEGRATION_CONTRACTS.md) section 2 (presentation interface).

## What the fighter is

The first playable fighter: category Elemental, attribute Fire, fast and close-range. Public-facing names, art,
animation, sound and effects stay original. Every player is an Inferno Brawler until a style can be chosen (Q-03).

| Input | Action | Slot / request |
|---|---|---|
| Left mouse | Light combo, 4 hits (the 4th sets Burning) | `LightAttack` |
| Q | Directional dash | `Dash` |
| F | Block (held) | `BlockStart`, `BlockEnd` |
| 1, 2, 3 | Ignition Fist, Crimson Rush, Infernal Roar | `Ability`, slot 1 to 3 |
| G | Inferno Awakening | not built |

`Contract.MAX_SLOT` is now **3** (it was 2). Bindings are data in `src/shared/Config/Input.luau`: read them, never
name a key.

## Attributes on the character Model (server sets, clients only read)

| Attribute | Meaning |
|---|---|
| `CombatState` | `Idle`, `Attacking`, `Recovering`, `Blocking`, `Dodging`, `Dashing`, `Casting`, `Stunned`, `Dead` |
| `CombatHealth`, `CombatMaxHealth` | health of record (not `Humanoid.Health`); max is 100 |
| `CombatDashDirection` | unit `Vector3` on the ground while `Dashing`, else absent |
| `CombatAbility1ReadyAt`, `CombatAbility2ReadyAt`, `CombatAbility3ReadyAt` | server time (`workspace:GetServerTimeNow()`) the slot can be cast again; absent before its first cast this life; a past time means ready |
| `CombatStatusBurningUntil`, `CombatStatusSoakedUntil` | server time the status ends; absent when none or used up |

A new life is a new character: rebind on `Player.CharacterAdded`. There is **no ready time for the dash or block yet**.

## Cooldown lengths

Read them from `src/shared/Config/Abilities.luau` (`cooldownSeconds`; Ignition Fist 4, Crimson Rush 8, Infernal
Roar 11 today, all Provisional). A cooldown bar is `ReadyAt - now` over that length; the cooldown starts when the
cast starts.

## Events: `ReplicatedStorage.Remotes.CombatHappened`

`RemoteEvent`, server to every client, one flat table per event with a `kind` (server-only senders; clients never
fire it). `Shared/Presentation.check(event)` tells whether a table is well formed.

| `kind` | Fields | When |
|---|---|---|
| `Cast` | `who`, `ability` | the cast began |
| `Launch` | `who`, `ability`, `x`, `y`, `z`, `dx`, `dz`, `range` | the ability left; speed and width are in Config |
| `Hit` | `who`, `amount`, `blocked`, optional `by`, `ability` | `who` lost `amount` health. No `by` for burn ticks; no `ability` for melee |
| `Reaction` | `reaction`, `who`, `by`, `x`, `y`, `z` | Fire + Water made `Steam` |
| `CloudStart`, `CloudRefresh`, `CloudEnd` | `id`, ... | the Steam cloud's life |

**Knockback has no event of its own.** A hit by `InfernalRoar` with `blocked == false` is the cue; the victim's own
movement replicates. A blocked Roar hit does not push.

## Ignition Fist can cut a light attack's recovery (Provisional)

After a stage 1, 2 or 3 light attack that connects (not blocked), pressing 1 during that attack's recovery casts
Ignition Fist at once instead of being refused; a miss, a block and the 4th hit give no such window. Nothing new is
sent: `CombatState` goes from `Recovering` straight to `Casting` (no `Idle` between) and the usual `Cast` event
follows. Animation and HUD can treat it like any cast. Details: DECISIONS D-022.

## HUD initialization (PR 18, Developer 2's)

PR 18 reads `CombatHealth`, `CombatMaxHealth` and `CombatState` as they are on `main`, so it connects without a
change. **Nothing calls `HudController.start()` yet**: add that one line to `src/client/init.client.luau` after PR 18
merges. Your spec's older names (`Ability<N>ReadyAt`, `Ability<N>Duration`, `CombatFeedback`) do not exist; use
`CombatAbility<N>ReadyAt`, `CombatStatus<Kind>Until` and `CombatHappened`.

## Presentation hooks that exist, and what is still missing

Exist: cast start, launch (origin, direction, range), hit with blocked flag, reaction, cloud life, cooldown and
status end times, dash direction.

Drawn today by `src/client/Feedback/FeedbackController.luau` (Developer 1, Provisional, never seen in play): a
wind-up glow while casting, a flying wave of the element's color, a flash and sparks on the fighter hit (smaller and
pale blue when blocked), a heavier burst when Infernal Roar shoves, a flame on a Burning fighter, a steam burst and
cloud. Parts and emitters only. HUD code should not draw these world effects again; it keeps to the 2D panel.
Sound and animation are not built (no uploaded assets).

Missing (Proposed, each needs a contract pull request both developers see): a swing-start event with the combo
stage 1 to 4 (animation sync), a dash-started and a block-ready time, a cast-cancelled event, a refusal signal
(pressed but refused), and any animation, sound or effect identifier. An identifier enters `Config` only after you
uploaded the asset and reported the ID; none is invented.

## Known minor defects (deferred)

An elemental stun starts about one frame late; a hit due the instant a fighter is removed can be lost; a melee hit
and a Crimson Rush punch due in the same late frame can cancel the punch; a cancelled cast sends no event.
