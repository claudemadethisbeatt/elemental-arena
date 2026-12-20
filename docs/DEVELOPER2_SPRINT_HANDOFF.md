# Developer 2 handoff: what the Inferno Brawler sprint added

Status: **Provisional**, written by Developer 1's agent. Everything below is built and unit tested but **has not been seen
in Studio**. Where this page and the code disagree, the code wins:
[Presentation](../src/shared/Presentation.luau), [Config/Abilities](../src/shared/Config/Abilities.luau).
Longer detail: [INFERNO_BRAWLER_HANDOFF.md](INFERNO_BRAWLER_HANDOFF.md),
[INTEGRATION_CONTRACTS.md](INTEGRATION_CONTRACTS.md), and the clip list in
[INFERNO_BRAWLER_ANIMATION_BRIEF.md](INFERNO_BRAWLER_ANIMATION_BRIEF.md).

## What you can read now (read-only; the server decides everything)

Character attributes. Times are server time (`workspace:GetServerTimeNow()`); a time in the past means ready or ended.

| Attribute | Meaning |
|---|---|
| `CombatState` | `Idle`, `Attacking`, `Recovering`, `Blocking`, `Dodging`, `Dashing`, `Casting`, `Stunned`, `Dead` |
| `CombatHealth`, `CombatMaxHealth` | health (already read by your health HUD) |
| `CombatAbility1ReadyAt`, `CombatAbility2ReadyAt`, `CombatAbility3ReadyAt` | when slot 1 (Ignition Fist), 2 (Crimson Rush), 3 (Infernal Roar) can be cast again; absent before the first cast of a life |
| `CombatDashReadyAt`, `CombatBlockReadyAt` | **new.** The same for the dash and the block. The block time is written when the block is *raised*, because its cooldown runs from the raise |
| `CombatStatusBurningUntil`, `CombatStatusSoakedUntil` | when the status ends; absent when none |
| `CombatDashDirection` | unit direction while dashing |

Events on `ReplicatedStorage.Remotes.CombatHappened` (server to every client; clients never send on it; use
`Presentation.check` before trusting a table). **New in this sprint: `Swing`, `Dash`, `Interrupted`.**

| `kind` | Fields | When |
|---|---|---|
| `Swing` | `who`, `stage` (1 to 4) | a light attack began. If a server frame was late and several began, only the latest is sent |
| `Dash` | `who`, `dx`, `dz` | a dash started; unit direction on the ground plane |
| `Interrupted` | `who`, `ability` | a cast ended before it launched (the caster was stunned or died) |
| `Cast` | `who`, `ability` | a cast began (the cooldown has started) |
| `Launch` | `who`, `ability`, `x`, `y`, `z`, `dx`, `dz`, `range` | the ability left; `range` is already cut short by a wall |
| `Hit` | `who`, `amount`, `blocked`, optional `by`, `ability` | `who` lost `amount` after any block; `by` is absent for Burning ticks; `ability` absent for light attacks |
| `Reaction`, `CloudStart`, `CloudRefresh`, `CloudEnd` | unchanged | Steam |
| `Awakened` | `who` | **new after this sprint (2026-12-20, Provisional).** Inferno Awakening started for `who`. Attributes `CombatAwakeningUntil` (server time it ends, while Awakened) and `CombatAwakeningMeter` (steps of 10) are on the character; your HUD can draw the meter. New action `Awaken` (G), a shared-interface change in `Net/Contract` |

There is no knockback event: a `Hit` with an ability that has `knockbackStuds` and `blocked == false` is the cue.
There is no `CombatElement` attribute (one style, no selection yet) and no `Ability<N>Duration` attribute: for a cooldown
fraction, read the duration from `Config/Abilities` (`cooldownSeconds`), `Config/Dash` and `Config/Block`, and use
`(readyAt - now) / cooldownSeconds`. This answers the duration part of the request in your HUD spec without a new
attribute; tell me if you disagree.

## For your Stage 1B HUD

Everything the three ability slots, the dash and block cooldowns and the status icons need is above. Do not draw the world
effects the client already draws (`src/client/Feedback/`, mine); keep to the 2D panel. The stock health bar handling in
`src/client/Hud/` is yours.

## Animation: what to keep in mind

Author each clip to fit inside the action's total time (startup plus active plus recovery); the server's timing never waits
for an animation. Key the clip off the event, then line it up by eye. Times are in the config (`LightCombo`, `Abilities`,
`Dash`, `Block`); the Roar cast is now **0.25 s** (it was 0.40 s). A keyframe naming convention (`Hit`, `End`) is a
proposal in the animation brief; tell me what you prefer. No asset ID exists anywhere in the repository: an ID enters
`Config` only after you or I upload the asset and report the ID.

## Shared surface that changed (visible to you in this pull request)

- `Config/Abilities`: new optional field `cancelsRecovery` on an ability definition (set on Ignition Fist only).
- `Fighter.startFromRecovery(fighter, spec, now)`: starts an ability from a light attack's recovery.
- `LightCombo.connected(...)` and `LightCombo.cancelRecovery(...)`, and a `cancelUntil` field in the combo memory.
- `Presentation`: the three events, `stage` field, `dashReadyAttribute()`, `blockReadyAttribute()`.
- **Not changed:** `Net/Contract.luau` (no new remote, no new request), `CombatState` transition table, anything in
  `src/client/Hud/`.

## Still open on your side

Three review findings on PR 18 were open when it was merged, all in your HUD code (a failed `stop()` restore followed by
`start()` can leave the stock Health bar disabled; the restore retry gives up after 20 attempts and never resumes; the
malformed-width cases in `tests/HudModel.spec.luau` do not actually run). They are recorded in a comment on PR 18 and need a
follow-up PR from your branch. I do not touch your branches.
