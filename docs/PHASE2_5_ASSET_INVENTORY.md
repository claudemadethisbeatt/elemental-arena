# Phase 2.5 asset inventory (Developer 2)

**Status: Provisional** (agent proposal, 2026-12-20). Nobody has seen any of this in Studio. Everything
below is what the Inferno Brawler's presentation needs from production assets, what stands in for it
today, and where an uploaded asset's id goes. Developer 2 keeps final asset production and HUD design;
this document asks, it decides nothing.

## What plays when an id is filled

| Where the id goes | What it switches on |
|---|---|
| `src/shared/Config/Animations.luau`, `id` of a key | that animation plays (combat moves, locomotion, directional dashes) |
| `src/shared/Config/Style.luau`, `sounds.<Key>.id` | that sound plays at the fighter's limb |
| `src/shared/Config/Style.luau`, `effects.<Key>.id` | that mesh effect appears (the id is the uploaded mesh) |

An id is `"rbxassetid://<number>"`, entered only after a human uploaded the asset and reported the id.
A key with no id plays nothing (in Studio, one output line per key says so). Nothing else in the code
changes when an id arrives. Roblox's own Animate animations are replaced only when Idle, Walk, Run, Jump
and Fall all have an id: until then they keep playing, so a half-finished set never leaves a fighter
sliding.

## 1. Animations (R15, original)

Combat animations, their timings and the strike moment are the table in
[ANIMATION_INTEGRATION.md](ANIMATION_INTEGRATION.md) (Light1 to Light4, Dash, Block, Charge,
IgnitionFist, CrimsonRush, InfernalRoar, Awaken, BreakerFist, ReboundRush, HookRoar, HitLight, HitHeavy,
Defeat). New in Phase 2.5:

| Key | What it is | Priority | Loop | Plays | Falls back to |
|---|---|---|---|---|---|
| `Idle` | Standing, relaxed but ready (fists loosely raised) | Idle | yes | while still | none (required for the set) |
| `CombatIdle` | Fighting stance, weight forward, hands up. Shown for 4 s after any combat event | Idle | yes | while still, in combat | `Idle` |
| `Walk` | Slow advance, guard kept. Authored at 8 studs/s | Movement | yes | speed 0.5 to 11 | none (required) |
| `Run` | Forward lean, flame-driven stride. Authored at 16 studs/s (normal WalkSpeed) | Movement | yes | speed 11 and up | none (required) |
| `Jump` | Take-off | Movement | no | on jump | none (required) |
| `Fall` | Airborne pose | Movement | yes | while falling | none (required) |
| `Land` | Landing absorb, over any other animation | Action | no | after a fall of 0.3 s or more | nothing (plays nothing) |
| `AwakenedIdle` | Idle with the Awakening's heat: wider stance, shoulders up | Idle | yes | while Awakened and still | `Idle` |
| `AwakenedWalk` | Walk, heavier | Movement | yes | Awakened, walking | `Walk` |
| `AwakenedRun` | Run, more aggressive | Movement | yes | Awakened, running | `Run` |
| `DashForward` | Dash, body going where it faces | Action2 | no | 0.40 s (0.25 s movement + 0.15 s recovery) | `Dash` |
| `DashBack` | Dash backwards | Action2 | no | 0.40 s | `Dash` |
| `DashLeft` | Dash to the left | Action2 | no | 0.40 s | `Dash` |
| `DashRight` | Dash to the right | Action2 | no | 0.40 s | `Dash` |

- Walk and Run are re-timed to the body's real speed between 0.6x and 1.5x (Config/Style `locomotion`),
  so author them to loop cleanly at the reference speed and keep the feet planted.
- Locomotion keeps playing under combat moves, which sit at higher priorities. Author combat moves as
  full-body so they cover it, or partial and let the legs keep running.
- Priorities: Idle < Movement < Action < Action2 < Action3 (reactions) < Action4 (Defeat).
- The four directional dashes are fitted to the dash time like `Dash`; the clip ends exactly when the
  dash recovery does.
- Charging: `Charge` (existing key, looped, held for as long as R is held; its first 0.35 s is the
  startup before energy flows).
- Not needed: any animation for the Roblox default tools or emotes (the default Animate script is switched
  off once the set is whole).

## 2. Sounds

All play from a point on the fighter's body; `volume` is the Temporary starting level. Key names are the
moments of [Config/Style.luau](../src/shared/Config/Style.luau); a key with `Awakened` appended (for
example `CastIgnitionFistAwakened`) is played instead of the plain one while the fighter is Awakened, if
the profile defines it (none do yet).

| Key | Moment | From | Volume | Length / loop |
|---|---|---|---|---|
| `Swing1`..`Swing4` | Light attack swing 1 to 4 (4 is the finisher, heavier) | hand | 0.5 to 0.7 | short, one-shot |
| `CastIgnitionFist` | Wind-up of Ignition Fist | right hand | 0.6 | about 0.15 s |
| `CastCrimsonRush` | Wind-up of Crimson Rush | root | 0.6 | about 0.22 s |
| `CastInfernalRoar` | Wind-up of Infernal Roar (gathering) | chest | 0.7 | about 0.25 s |
| `CastAwaken` | Awakening activation wind-up | chest | 0.8 | about 0.5 s |
| `LaunchIgnitionFist` | The fist leaves | right hand | 0.8 | one-shot |
| `LaunchCrimsonRush` | The rush leaves | root | 0.8 | one-shot |
| `LaunchInfernalRoar` | The roar wave leaves | chest | 0.9 | one-shot |
| `Dash` | Dash starts | root | 0.5 | about 0.25 s |
| `HitLight`, `HitHeavy`, `HitBlocked` | The fighter is hit (heavy: 10 or more damage, or knockback), or blocks | chest | 0.5 to 0.7 | one-shot |
| `Fizzle` | A cast is cancelled | chest | 0.4 | about 0.2 s |
| `Awaken` | The Awakening state begins | chest | 0.9 | one-shot |
| `AwakenExpire` | The Awakening ends by time | chest | 0.6 | about 0.4 s |
| `ChargeStart` | R pressed, charging begins | chest | 0.5 | one-shot |
| `ChargeLoop` | While charging | chest | 0.5 | loop, stopped at the end of the charge |
| `ChargeFull` | The energy bar fills | chest | 0.7 | one-shot |

Not covered yet, to decide with Developer 2: footsteps, an Awakened ambient loop, a block-raise sound.

## 3. Meshes and effects

Generated prototypes from `art/vfx/generate_meshes.py` (see [ASSET_PIPELINE.md](ASSET_PIPELINE.md); none
has been viewed in Blender or Studio, none is imported, none has an id). `scale` is the mesh as authored
= 1.

| Effect key | When | Mesh (prototype) | Placement | Seconds | Scale |
|---|---|---|---|---|---|
| `LaunchIgnitionFist` | The fist leaves | `flame_arc` | in front | 0.3 | 0.6 to 1.2 |
| `LaunchInfernalRoar` | The roar leaves | `shockwave` | in front | 0.45 | 0.25 to 1.3 |
| `HitHeavy` | A heavy hit lands | `impact_ring` | chest | 0.3 | 0.25 to 0.8 |
| `Awaken` | The Awakening begins | `impact_ring` | feet | 0.6 | 0.3 to 2.3 |
| `AwakenExpire` | The Awakening ends | `impact_ring` | feet | 0.4 | 1 to 0.3 |
| `ChargeLoop` | While charging | `charge_aura` | feet, welded to the root | held | 1 |
| `ChargeFull` | The energy bar fills | `impact_ring` | feet | 0.4 | 0.3 to 1.5 |

Mesh requirements: R15 scale (a fighter is about 5 studs tall), a few hundred triangles, no collisions,
no textures needed (neon material, colored in code from the Fire palette). The unused prototypes
`energy_trail` and `flame_tongue` are available for the trail ribbon and a hand flame.

## 4. Temporary stand-ins to replace

| Name in the world | What it is | Where | Replace with |
|---|---|---|---|
| `EA_Imbue_TEMP_*` | Procedural flame particles (core, body, embers) and a light on the hands, forearms, chest | `src/shared/Config/ImbuementLook.luau` (numbers, textures), `src/client/Feedback/Imbue.luau` (`flameFor`) | textured emitters or the `flame_tongue` mesh; timing and limbs stay in `Config/Imbuement.luau` |
| `EA_Trail_TEMP` | Ribbon of flame behind a dash and a Crimson Rush | `src/client/Feedback/Effects.luau` (trail), `Config/Style.luau` `trails` | a textured trail or the `energy_trail` / `flame_trail` mesh |
| Hands at rest (Smolder) | The faint glow always on the hands | `Config/Imbuement.luau` `resting` | final look of the hands |

Limb attachments used (made by `Feedback/Rig.luau` on R15, with an R6 fallback): `EA_RightHand`,
`EA_LeftHand`, `EA_RightForearm`, `EA_LeftForearm`, `EA_Chest`, `EA_Root`. Positions are Temporary; tell
me where the hands' flame should sit and they move in one table.

## 5. Ownership and coordination

- This document and the files above are Developer 1's presentation runtime (D-024). No Developer 2 file
  was changed for Phase 2.5. The HUD (`src/client/Hud/`) is untouched.
- Developer 2 pull request #28 still overlaps the animation and effects layer; per D-024 its content is
  ported into this one runtime layer, nothing is posted there.
- Questions for Developer 2: the sound list above (extra moments?), the idle and combat-idle poses,
  whether the Awakened locomotion should be one stance or three, and whether the dash clips should be
  authored as one body per direction or a shared pose with lean.
