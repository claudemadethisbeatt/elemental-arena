# Phase 2.6: Inferno Brawler combat redesign (Proposed)

Status: **Proposed.** The project lead set the direction on 2026-12-20. Developer 1 built the server rules and a
stand-in look on `go/phase2-6-inferno-redesign`. Every number is provisional until a playtest. Nothing here has been
run in Studio.

The direction: design the power fantasy first, then build the mechanics around it. The Inferno Brawler is a
flame-powered martial artist. Fire makes the body hit harder and move faster. It is not a ranged caster.

## 1. What changed in the rules

| Ability | Before | Now (Proposed) |
|---|---|---|
| Ignition Fist | A wave sent 8 studs at 70 studs a second | A **Strike**: a blow with no projectile. After a 0.25 s wind-up (was 0.15), everyone within 6 studs ahead and 5 studs across is hit at once. It still cuts a connected light attack's recovery (D-022). |
| Crimson Rush | A 12-stud lunge, then a short wave | The same lunge, shoulder first. Its impact is a **Strike** where the rush stops: 4.5 studs ahead, 5 across, at once. |
| Infernal Roar | A 24-stud, 9-wide wave that pushes 6 studs | Unchanged in the rules: the mid-range space control. The torrent from the mouth, the prep and the sound are presentation (section 3). |

The new shape is in `Config/Abilities` (`shape = "Strike"`, no `speedStudsPerSecond`, no `slices`).
`Shared/Abilities.check` refuses a Strike with a speed or slices, and a Projectile or Wave without them.
`Shared/AbilitySweep.strike` gives its one check, and `Server/Elemental` resolves it in the step the cast ends.
Like a Wave, a Strike reaches everyone in it. Server authority, Energy costs, cooldowns and the remote contract are
unchanged.

## 2. Inferno Awakening: the same kit, exaggerated

The transformation keeps each move and makes it bigger. It is meant as an escalation, not only a stat increase.

| Base | Awakened | Change (Proposed) |
|---|---|---|
| Ignition Fist | Breaker Fist | A larger eruption: 7.5 studs ahead, 8 across. A longer wind-up (0.32 s). Still not stopped by a block. |
| Crimson Rush | Rebound Rush | A wider impact: 6 ahead, 7 across. |
| Infernal Roar | Hook Roar | A wider, longer torrent: 28 studs, 13 across. It still pulls (S17-7). |

**Open question for the project lead:** the brief asks for a "more overwhelming" Awakened torrent. Hook Roar's pull
(Proposed in AWAKENING_AND_INTERACTIONS 1.3, and the only pull that moved a character in Studio) is kept for now.
Switching it to a bigger push would remove `knockbackToward`, `hookStopStuds`, S17-7 and S18-5. That is a decision
for the project lead, not an agent.

The other Awakening parts of the brief (a stronger basic-attack imbuement, transformed movement and trails, a
stronger charging aura, an aggressive stance) are presentation. They already have hooks: the `Awakened` imbuement
level (Shared/Imbuement), the locomotion set and the Awakening phases (T2.3). They need Developer 2's art.

## 3. For Developer 2: choreography and presentation

The server sends the same events as before (`Cast`, `Launch`, `Hit`, `Awakening`). Only the timing changed:

| Move key (Config/Animations) | Wind-up (`fitTo = "cast"`) | What the animation must show |
|---|---|---|
| `IgnitionFist` | 0.25 s | Flames gather on the striking arm, a full-body rotation, contact at 0.25 s, then the follow-through over the 0.20 s recovery. |
| `BreakerFist` | 0.32 s | The same blow, bigger. |
| `CrimsonRush` | 0.22 s (the body moves 12 studs in it) | A low prep stance, flames behind, shoulder first, the impact at the end, a return to stance over the 0.25 s recovery. |
| `ReboundRush` | 0.22 s | The same, wider impact. |
| `InfernalRoar` | 0.25 s | The prep, then the torrent from the mouth (the `Launch` event's origin and direction, 24 studs). |
| `HookRoar` | 0.35 s | The same, 28 studs and wider. |

- A Strike's `Launch` event marks contact. The stand-in look (Feedback/FeedbackController) is a flash the width of
  the blow and a spark burst, 60% along its reach. Developer 2's eruption replaces it through the same event.
- No new controller: animation stays in Animation/AnimationController (D-024). Effects stay in
  Feedback/FeedbackController. The camera stays in Feedback/CameraFeel.
- Asset IDs enter `Config` only after a human uploads the asset and reports the ID.

## 4. Not done here

- Locomotion, stances, jumps, block animations, flame models and sounds: Developer 2 (brief, "Developer 2").
- No balance pass. The numbers above are first guesses for a playtest.
- Studio steps: STUDIO_TEST_PLAN S24.
