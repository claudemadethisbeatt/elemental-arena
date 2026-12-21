# Inferno Brawler: animation and visual brief for Developer 2

Status: **Proposed**, written by Developer 1's agent for Developer 2 to review. Nothing here is a confirmed
decision. Timings below are copied from the config files, which stay the source of truth
([Abilities](../src/shared/Config/Abilities.luau), [LightCombo](../src/shared/Config/LightCombo.luau),
[Dash](../src/shared/Config/Dash.luau), [Block](../src/shared/Config/Block.luau)). If a number here and the
config disagree, the config wins and this file is stale.

No animation, sound or effect asset exists yet, and no asset ID is in the repository. An ID enters `Config`
only after a human uploads the asset and reports the ID.

## What the animator needs to know

- The server decides everything. An animation is a picture of a decision that already happened; it never
  gates damage, movement or cooldowns. If the animation is longer than the action, the action still ends on
  time, so **author every clip to fit inside the action's total time** (startup plus active plus recovery).
- The client learns about actions from the `CombatHappened` events and the character attributes listed in
  [INFERNO_BRAWLER_HANDOFF.md](INFERNO_BRAWLER_HANDOFF.md). That file lists which signals exist today and
  which are still missing. Where a signal is missing, the animation can be started from the nearest
  signal that exists (for example the `Cast` event) and tuned by eye.
- Animations are authored as Roblox `Animation` assets with a named keyframe at the moment of impact
  (`Hit`) and, for attacks, at the end of the active phase (`End`). Keyframe names let the client line up the
  spark and flash with the pose without guessing times. This is a convention proposal, not an existing system.

## Clips needed (all Provisional)

All times are seconds from the config at the time of writing. "Fit" is the total the clip must stay inside.

| Clip | Moment of impact | Fit | Notes |
|---|---|---|---|
| Idle, walk, run, jump, fall | none | loop | Combat stance: weight forward, lead hand low, rear hand guarding. Must read clearly from behind and above. |
| Light 1 | 0.10 | 0.10 + 0.15 + 0.30 | Fast straight strike, right hand. |
| Light 2 | 0.10 | 0.10 + 0.15 + 0.30 | Mirror of Light 1, left hand, so the chain reads as a rhythm. |
| Light 3 | 0.12 | 0.12 + 0.18 + 0.35 | Slightly wider, committed. Shoulder drives. |
| Light 4 (finisher) | 0.16 | 0.16 + 0.24 + 0.60 | Clear wind-up, heavy follow-through, long visible recovery. The finisher sets Burning, so the fist ends in a flare. |
| Dash | n/a | 0.25 + 0.15 | One clip per direction (forward, back, left, right) or one clip rotated by the model. The server publishes the direction. |
| Block raise, hold, lower | n/a | hold up to 5 | Guard in front of the face. A hit while blocking needs a short recoil on top of the hold. |
| Ignition Fist | 0.25 | 0.25 + 0.20 | Full-body flame blow that lands at the cast end as an instant Strike (no projectile; reach 6 studs). Reads as a short, snappy punch. |
| Crimson Rush | 0.22 | 0.22 + 0.25 | A forward body lunge of about 12 studs (about 9 delivered in Studio so far). The clip should lean the whole body and finish with a hit pose. Crimson is darker and heavier than orange. |
| Infernal Roar | 0.25 (proposed, was 0.40) | 0.25 + 0.35 | Plant feet, chest out, a shout that sends a wide wave of fire (24 studs). Needs the most visible wind-up of the three so an opponent can read it. |
| Hit reaction (light) | at damage | 0.2 to 0.3 | Short flinch; must not look like a stun or lock the character visually. |
| Stun | at stun start | stun seconds | Held pose for the stun duration (0.3 to 0.5 s). Loopable end so it can be cut early. |
| Knockback | at knockback start | 0.3 | Pushed backward on the feet, not a ragdoll. |
| Death | at death | about 2 | Falls, does not need to be recoverable. |
| Respawn / spawn-in | at spawn | about 0.5 | Optional. |

## Readability rules for the clips

1. The wind-up is the warning. Every ability that can hit an opponent needs a pose in its startup that is
   different from every other action's startup, from the front and from the side.
2. The three abilities must be readable at 30 studs: Fist is a small arm motion, Rush is a whole-body lean
   with a trail, Roar is a stop-and-shout with a large flame arc.
3. Light attacks must be distinguishable from ability casts. Keep light arcs short and low-flame; keep the
   abilities for large silhouettes and color.
4. Recovery is visible. Do not return to a neutral pose quickly after a heavy action; the opponent's
   counter-play window is the recovery.
5. Do not hide the opponent. Effects are translucent, avoid filling the screen center.

## Visual direction (Proposed)

- Palette (from [Elements](../src/shared/Config/Elements.luau)): orange `#FF6A1A`, crimson `#D7263D`, gold
  `#FFB627`. Orange is the base flame, crimson marks power (Rush, finisher), gold marks the moment of impact.
- Shape language: forward-leaning, angular, driving. Flames stream backward from fists and feet; they do not
  float upward like a candle.
- Style identity beyond color: the Inferno Brawler fights in a low, forward stance with fists, so even
  with color removed the silhouette (hunched, leading shoulder) reads as the Brawler. Color is never the only
  signal.
- Burning on a target: a flame on the body for as long as the status runs (the client already draws one).
- Blocked hits: a cooler, pale flash, so a blocked hit never looks like a successful one (the client
  already does this).

## Hooks the client can use now (verify in INFERNO_BRAWLER_HANDOFF)

Existing: `Cast`, `Launch`, `Hit`, `Reaction`, `CloudStart`, `CloudRefresh`, `CloudEnd` events; attributes
`CombatState`, `CombatHealth`, `CombatMaxHealth`, `CombatAbility<slot>ReadyAt`, `CombatStatus<Kind>Until`,
`CombatDashDirection`. Presentation-side additions (swing start with combo stage, dash event, interrupted
cast, dash and block ready times) are listed in the handoff as they land; none changes combat rules.

## Production order, if useful

1. Light 1 to 4, dash, block (the moment-to-moment loop).
2. Hit reaction, stun, knockback, death.
3. Ignition Fist, Crimson Rush, Infernal Roar.
4. Polish: foot sounds, impact sounds, camera.

Sound is not designed here. When the first sounds are uploaded, the reported IDs go into a config file that
the client reads; the combat code never depends on them.

## Open items for Developer 2

- Confirm the keyframe naming convention (`Hit`, `End`) or propose another.
- Confirm whether dash uses four directional clips or one clip.
- Tell Developer 1 which of the signals above are enough and which are missing, so the missing ones can be
  added in small, additive pull requests.
