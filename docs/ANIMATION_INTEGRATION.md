# Animation integration

**Status: Provisional** (agent proposal, 2026-12-20). Nobody has seen these animations in Studio. Keys,
priorities, fades and the heavy-hit rule can all change once a human plays with them.

## How it works

Animations are presentation only. The server decides hits, damage, timing and cooldowns. The client plays
an animation when the server reports a move:

- `src/shared/Config/Animations.luau` is the data: one entry per key, with `id`, `priority`, `fadeIn`,
  `fadeOut`, `looped`, and how long the clip plays (`fitTo` or `speed`).
- `src/shared/AnimationCues.luau` is pure. It turns a `CombatHappened` event (`Cast`, `Interrupted`,
  `Swing`, `Dash`, `Hit`) or a `CombatState` change into a cue: the key to play, how long the move lasts,
  and the keys to fade out. `tests/AnimationCues.spec.luau` covers it.
- `src/client/Animation/AnimationController.luau` plays cues. It animates only the local player's own
  character, whose Animator replicates the tracks to everyone. It also animates training dummies
  (`Workspace.TrainingDummies`, Models with `CombatFighterId`), which only this client sees. Tracks load
  the first time they play. A key with no `id` plays nothing.

A fitted clip (`fitTo`) is stretched so that its whole length matches the move's time in the configs. When
a number is tuned, the animation follows and needs no re-timing. Author each clip so the strike sits at the
same fraction of the clip as below.

## The animations Developer 2 makes

All are R15, original, uploaded by a human. Times are the current Provisional configs (2026-12-20). The
source of truth is the config named in each row, not this table.

| Key | What it is | Priority | Looped | Plays for (now) | Strike at (now) | Source | Cut by |
|---|---|---|---|---|---|---|---|
| `Light1` | Light combo stage 1 | Action | no | 0.55 s | 0.10 s | LightCombo stage 1 | next move, Stunned, Dead |
| `Light2` | Stage 2 | Action | no | 0.55 s | 0.10 s | LightCombo stage 2 | next move, Stunned, Dead |
| `Light3` | Stage 3 | Action | no | 0.65 s | 0.12 s | LightCombo stage 3 | next move, Stunned, Dead |
| `Light4` | Finisher (heavier, stuns) | Action | no | 1.00 s | 0.16 s | LightCombo stage 4 | next move, Stunned, Dead |
| `Dash` | Directional dash | Action2 | no | 0.40 s | moves for 0.25 s | Dash duration + recovery | next move, Stunned, Dead |
| `Block` | Guard held | Action | yes | while Blocking | none | CombatState | leaving Blocking, Stunned, Dead |
| `IgnitionFist` | Full-body flame blow, contact at the cast end (Phase 2.6) | Action2 | no | 0.45 s | 0.25 s | Abilities IgnitionFist | next move, Interrupted, Stunned, Dead |
| `CrimsonRush` | Shoulder-first lunge 12 studs, impact at the end | Action2 | no | 0.47 s | 0.22 s (lunge before) | Abilities CrimsonRush | next move, Interrupted, Stunned, Dead |
| `InfernalRoar` | Wide roar wave | Action2 | no | 0.60 s | 0.25 s | Abilities InfernalRoar | next move, Interrupted, Stunned, Dead |
| `Awaken` | Inferno Awakening activation | Action2 | no | 0.70 s | 0.50 s (state starts) | Awakening `cast` | next move, Interrupted, Stunned, Dead |
| `BreakerFist` | Awakened Ignition Fist | Action2 | no | 0.52 s | 0.32 s | Abilities `awakened` | as IgnitionFist |
| `ReboundRush` | Awakened Crimson Rush | Action2 | no | 0.47 s | 0.22 s | Abilities `awakened` | as CrimsonRush |
| `HookRoar` | Awakened Roar (pulls) | Action2 | no | 0.70 s | 0.35 s | Abilities `awakened` | as InfernalRoar |
| `HitLight` | Flinch | Action3 | no | as authored (about 0.25 s) | none | `Hit` event | Dead |
| `HitHeavy` | Big flinch | Action3 | no | as authored (about 0.5 s) | none | `Hit` event | Dead |
| `Defeat` | Defeat | Action4 | no | as authored | none | CombatState Dead | leaving Dead |

Rules (from `AnimationCues`):

- One move at a time. A new light stage, dash or cast fades the other moves.
- An Awakened fighter plays `BreakerFist`, `ReboundRush` or `HookRoar`. Until one has its own `id`, it plays
  its base move stretched to the Awakened timing. Those three are optional.
- A hit plays `HitHeavy` when it removes at least `heavyHitAmount` (10 now) health, or when its ability has
  knockback (Infernal Roar). Otherwise it plays `HitLight`. A blocked hit plays nothing. A Burning or cloud
  tick (a hit with no attacker) plays nothing.
- `Stunned` fades every move and `Block`, but not the hit reaction. `Dead` fades everything and plays
  `Defeat`.

## Wiring an uploaded animation

1. A human uploads the animation and reports its id.
2. In `src/shared/Config/Animations.luau`, set that key's `id = "rbxassetid://<number>"`.

Nothing else changes. Never put an id there that a human did not report.

## What a human must check in Studio, once an id exists

Nothing here has run in Studio. The unit tests cover only the pure cues. Once ids exist, check:

- The local player sees their own animation, and a second client sees it too, exactly once (not doubled).
- A fitted move lasts as long as the move. The strike frame lines up with the hit or the effect.
- The very first play of a fitted move can run at authored speed, because the clip length is unknown
  until the asset downloads (a known limit in the controller).
- Stage 4 plays `Light4`. Ignition Fist cuts a light recovery cleanly.
- Block holds while blocking and drops on release, on a stun and on death.
- A stun cuts a cast. An interrupted cast stops its animation.
- `HitLight` on a fighter who keeps swinging (light hits do not stun) does not look broken.
- `Defeat` on death. With `BreakJointsOnDeath` the character may ragdoll, so the animation may not show.
- A respawn starts clean. No old track keeps playing, and nothing errors in the output.
- Training dummies animate on this client.

## Locomotion and directional dashes (Phase 2.5)

Locomotion is presentation too: it reads the body's speed and state and never sets one.

- `Shared/Locomotion.luau` (pure, tested) picks the stance from speed, air, Awakened and "fought a moment ago":
  `Idle`, `CombatIdle`, `Walk`, `Run`, `Jump`, `Fall`, the Awakened forms (each falls back to its base), and the
  one-shot `Land`. Numbers: `Config/Style.luau` `locomotion`.
- `Animation/LocomotionPlayer.luau` follows the local Humanoid (Running, StateChanged, the Awakening attribute,
  two timers) and plays those cues through the AnimationController. Walk and Run play at the body's real speed.
- Roblox's own Animate script is switched off, and the tracks it started stopped, only while Idle, Walk, Run, Jump
  and Fall all have an id. Until then nothing changes.
- A dash plays `DashForward`, `DashBack`, `DashLeft` or `DashRight` by the direction the body went against the way
  it faces; each falls back to `Dash`.
- Locomotion is fully replaced only by a defeat (`Defeat` holds). Combat moves sit at higher priorities and play over
  it; a stun does not stop it.
- Only the local player's character follows its body this way (its Animator replicates to everyone); dummies stand.

Studio checks (once a set exists): no sliding or double-playing at any speed, a jump lands with `Land` after a real
fall only, the stance returns to `Idle` four seconds after the last combat event, no animation left after a
respawn, Awakened stances appear and leave with the Awakening.
