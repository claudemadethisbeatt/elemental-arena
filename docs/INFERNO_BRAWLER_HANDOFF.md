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
| G | Inferno Awakening (full meter, 0.5 s cast, 20 s; Provisional, never played) | `Awaken` (no slot, no aim) |

`Contract.MAX_SLOT` is now **3** (it was 2). Bindings are data in `src/shared/Config/Input.luau`: read them, never
name a key.

## Attributes on the character Model (server sets, clients only read)

| Attribute | Meaning |
|---|---|
| `CombatState` | `Idle`, `Attacking`, `Recovering`, `Blocking`, `Dodging`, `Dashing`, `Casting`, `Stunned`, `Dead` |
| `CombatHealth`, `CombatMaxHealth` | health of record (not `Humanoid.Health`); max is 100 |
| `CombatDashDirection` | unit `Vector3` on the ground while `Dashing`, else absent |
| `CombatAbility1ReadyAt`, `CombatAbility2ReadyAt`, `CombatAbility3ReadyAt` | server time (`workspace:GetServerTimeNow()`) the slot can be cast again; absent before its first cast this life; a past time means ready |
| `CombatDashReadyAt`, `CombatBlockReadyAt` | same meaning as the ability ones, for the dash and the block; absent before first use this life. Written once when the cooldown starts. A block's cooldown starts when it is **raised** (not released), so its time can already be past while the block is still held. Provisional |
| `CombatStatusBurningUntil`, `CombatStatusSoakedUntil` | server time the status ends; absent when none or used up |
| `CombatAwakeningUntil`, `CombatAwakeningMeter` | **new, Provisional.** Server time Inferno Awakening ends (absent when not Awakened; it can linger a moment past its end until the next write, so compare it with the server time); the meter in steps of 10 (0 to 100) for a HUD bar. Helpers `Presentation.awakeningUntilAttribute()`, `awakeningMeterAttribute()`. Your HUD draws the meter; the aura is `src/client/Feedback/` |

A new life is a new character: rebind on `Player.CharacterAdded`. Helper names: `Presentation.readyAttribute(slot)`,
`dashReadyAttribute()`, `blockReadyAttribute()`, `statusAttribute(kind)`.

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
| `Interrupted` | `who`, `ability` | a cast was cancelled before it left, by a stun or a death (Provisional). Serves: stop the cast animation and its wind-up effect, play a flinch. Not sent for a cast that launched |
| `Swing` | `who`, `stage` (1 to 4) | a light combo stage began, whether requested or held and started when the previous swing ended (Provisional). Serves: start the matching swing animation at the right moment; the hit lands later (see `startupSeconds` in `Config/LightCombo`). If a late frame began several stages, only the latest is sent. Not sent if the swing was cancelled before the event went out |
| `Dash` | `who`, `dx`, `dz` | a dash started, along the unit direction (`dx`, `dz`) on the ground plane (Provisional). Serves: start the dash animation and its burst. The same direction is the `CombatDashDirection` attribute while `Dashing` |
| `Launch` | `who`, `ability`, `x`, `y`, `z`, `dx`, `dz`, `range` | the ability left; speed and width are in Config |
| `Hit` | `who`, `amount`, `blocked`, optional `by`, `ability` | `who` lost `amount` health. No `by` for burn ticks; no `ability` for melee |
| `Reaction` | `reaction`, `who`, `by`, `x`, `y`, `z` | Fire + Water made `Steam` |
| `CloudStart`, `CloudRefresh`, `CloudEnd` | `id`, ... | the Steam cloud's life |
| `Awakened` | `who` | **new, Provisional.** `who` became Awakened (the end of the 0.5 s `Cast` of ability id `Awaken`). Serves: the activation ring, a sound. The `Cast` event with `ability == "Awaken"` is not in `Config/Abilities.defs`: look it up in `Config/Awakening.cast` |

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

Exist: cast start, cast cancelled, swing start with its stage, dash start with its direction, launch (origin,
direction, range), hit with blocked flag, reaction, cloud life, cooldown ready times for abilities, the dash and the
block, status end times, dash direction. The swing, dash and cancelled-cast events and the dash and block ready times
are new and **Provisional**: they are additive (nothing existing changed), sent by the server only, and need no new
remote. A blocked hit, a death and a stun already show in `Hit.blocked` and the `CombatState` attribute (`Stunned`,
`Dead`); there is no separate event for them.

Drawn today by `src/client/Feedback/FeedbackController.luau` (Developer 1, Provisional, never seen in play): a
wind-up glow while casting (stopped at once on `Interrupted`, with a small grey puff), a thin streak at the attacker
on each `Swing` (the 4th clearly longer, wider and with sparks), a small burst and streak behind a dasher, a flying
wave of the element's color, a flash and sparks on the fighter hit (smaller and pale blue when blocked), a heavier
burst when Infernal Roar shoves, a flame on a Burning fighter, a steam burst and cloud. Parts and emitters only. HUD
code should not draw these world effects again; it keeps to the 2D panel. Sound and animation are not built (no
uploaded assets).

`src/client/Feedback/CameraFeel.luau` nudges only the local player's `Humanoid.CameraOffset` when that player is hit
(more when open, much less when blocked) and by a very small amount when their own hit lands. Bounded: at most about
0.35 studs, gone within 0.15 s of the last bump, restored on respawn. It does nothing while the local player's
`ReducedMotion` attribute is `true` (a settings screen would set it with `LocalPlayer:SetAttribute`). There is no
camera owner yet, so it never sets the camera's CFrame. Numbers are in `Shared/FeedbackLook`.

Missing (Proposed, each needs a contract pull request both developers see): a refusal signal (pressed but refused),
and any animation, sound or effect identifier. An identifier enters `Config` only after you uploaded the asset and
reported the ID; none is invented.

## Known minor defects (deferred)

An elemental stun starts about one frame late; a hit due the instant a fighter is removed can be lost; a melee hit
and a Crimson Rush punch due in the same late frame can cancel the punch.
