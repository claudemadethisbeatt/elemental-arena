# Phase 2 technical notes (Developer 1, 2026-12-20, all Provisional)

Agent analysis and proposals for the Phase 2 sprint on `go/phase2-inferno-identity`. Nothing here was played or
run in Studio; "verified" below means read in the code and covered by `lune run check`, not seen in a game.
Proposals are **Proposed** until the project lead or Developer 2 decides them.

## 1. Baseline (main at `ccedcee`, PR 27 merged)

Read in the code and present: the four-stage light combo (Shared/LightCombo), the directional dash
(Shared/Dash, Server/Movement), blocking (Shared/Block), Ignition Fist with its recovery cancel, Crimson Rush's
lunge, Infernal Roar's push, Burning, Inferno Awakening with Breaker Fist, Rebound Rush and Hook Roar, the
presentation events and attributes (Shared/Presentation), the camera nudge (Feedback/CameraFeel), Developer 2's
HUD (src/client/Hud), and the per-life lifecycle (Server/Combat). The last 4-player self-test on `c39d71d`
passed 291 of 291 (developer-reported); the project lead reported the abilities, blocking and the G activation
working by hand. That is not exhaustive: the Awakening by-hand list and feel are still unplayed.

Overlap found: Developer 2's draft PR #28 (`dev2/combat-feel-pass`) already has unwired animation, VFX, SFX and
HUD-layout modules on a much older `main`. The project lead chose one runtime layer owned by Developer 1, with
Developer 2's content plugged in (handoff: [DEVELOPER2_PHASE2_HANDOFF.md](DEVELOPER2_PHASE2_HANDOFF.md)).

## 2. Presentation coordination (item 7)

One router: FeedbackController checks every `CombatHappened` event once and hands it, in order, to the world
feedback, Imbue, AnimationController and CameraFeel. Each reacts to a different aspect, so a cast's wind-up is one
emitter on the root (world), one glow on the limbs (Imbue) and one animation (local character only): nothing is
drawn twice for one event. Coverage:

| Moment | Source | Handled by |
|---|---|---|
| Wind-up | `Cast` | world wind-up, Imbue charge, animation |
| Swing | `Swing` | streak and sparks, Imbue strike, animation |
| Launch, travel | `Launch` (the client tweens over range / speed) | wave, Imbue release |
| Hit, block | `Hit` (`blocked`) | flash and sparks, camera, hit reaction animation |
| Miss | no event: a swing or wave that reaches nobody just ends | nothing (a whiff sound would need a `Miss` event: not added) |
| Knockback | `Hit` of an ability with `knockbackStuds` | heavier burst; the push itself is server physics |
| Interrupted | `Interrupted` | wind-up stops, smoke, Imbue fizzle, animation fades |
| Burning | `CombatStatusBurningUntil` | `BurnFlame` emitter |
| Awakening | `Cast Awaken`, `Awakened`, `CombatAwakeningUntil` | ring, aura, Imbue phases, animation |
| Defeat | `CombatState` `Dead` | Imbue dark, Defeat animation |
| Charging | `ChargeStart`, `ChargeEnd`, `CombatChargeGainAt` | Charge animation; no VFX yet (Developer 2) |

ReducedMotion still only affects the camera nudge (unchanged). No client decides anything.

## 3. Combat feel review (item 11): no balance value was changed

From the self-test numbers and the project lead's reports: light hits land within 0.05 s of plan; the dash
delivers about 11 of 14 studs (DC-1 window); Crimson Rush 8.7 to 9.6 of 12; the Roar push 5.6 of 6; Hook Roar
now pulls with the Roar's full push (4.0 to 1.1 studs) and may shove a close caster. Weak spots worth a play
session, not a code change yet: Hook Roar's shove on a close target; the Fist cancel's 0.25 to 0.55 s window
(only measured by the self-test); Awakening's activation reads only through the TEMPORARY ring and aura. The one
change this sprint makes to feel is the presentation layer itself (imbuement, animation hooks).

## 4. HUD interfaces (item 12)

Attributes and their clock: see the handoff, section 8. Every timestamp is server time
(`workspace:GetServerTimeNow()`), written once when a cooldown or status starts.

**Proposed: an exact Awakening meter for its owner.** Today everyone sees `CombatAwakeningMeter` in steps of 10.
The owner would benefit from the exact value. Attributes on the character replicate to every client, so the
exact value needs either a second, owner-only channel (a server-to-client remote `AwakeningMeter` sent only to
that player: a Contract change) or accepting that everyone sees the exact value (the coarse steps were a design
choice to hide precise reads from opponents). Recommendation: the owner-only remote, sent when the exact meter
changes by 1 or more. Not built: it changes the shared Contract and needs Developer 2's agreement.

Normal and Awakened names: `displayName` on every ability def (added this sprint); the HUD shows
`AbilitiesConfig.awakened[id].displayName` while `CombatAwakeningUntil` is in the future. Icons: none exist; key
them by the same id plus an Awakened flag.

## 5. Customisable HUD and controls (item 13): technical design, not built

Developer 2's PR #28 already has a HUD layout model and editor; this design is for them to accept, adapt or
replace, and it decides only the boundaries.

- **What is stored:** one `LayoutProfile` table per device class (`Desktop`, `Tablet`, `Phone`, later named
  profiles): HUD scale (0.75 to 1.5), opacity (0.3 to 1), and per control: anchor point, offset (as a fraction of
  the safe area, so it survives resolution changes), size (0.6 to 1.6 of default), visible. Presets are frozen
  profiles in data: `Default`, `Claw` (abilities near the right thumb's upper arc), `LeftHanded` (mirrored on X).
  Reset copies a preset.
- **Custom action buttons** map to exactly one existing semantic action from `Config/Input` (`LightAttack`,
  `Dash`, `Block`, `Charge`, `Awaken`, `Ability1..3`), and send the same press and release the keyboard does
  (Shared/InputMap). A button can never send a sequence, a timed repeat or a different action: that is what keeps
  macros and combos out, and the server's rate limits and cooldowns stay the only gate.
- **Pure model:** a shared, Lune-tested `LayoutModel` validates a profile (ranges, known actions, no overlap
  beyond a tolerance, at least one of each required control on touch devices) and clamps bad values. The client
  only renders it.
- **Saving later:** a profile serialises to a small table; saving is a server DataStore write behind one remote
  with a size limit, rate limited, validated with the same model. Not in this sprint.
- **Ownership:** Developer 2 owns the HUD, the editor and the presets' look; Developer 1 owns the model's
  validation rules, the action mapping and any remote.

## 6. Fighting-style expansion readiness (item 14)

What already follows the style instead of assuming Fire: ability colours and imbuement colours come from each
ability's `element`; the light combo's element comes from its finisher's status (Shared/Styles.meleeElement, for the fighter's own style);
statuses, reactions and elements are data.

What still assumes one style (smallest changes when a second style is built, not before):

1. ~~One loadout and one light combo for every player~~ (done in PHASE3_PLAN A1: `Entry.style`, `Config/Styles`). Still open: the style is the same for every new fighter until it can be chosen (Q-03, A6).
2. Awakening is the Inferno one (Config/Awakening, `AbilitiesConfig.awakened`). Needed: the awakened forms and the
   activation cast keyed by style.
3. Imbuement cues (Config/Imbuement) and animations (Config/Animations) are keyed by Inferno ability ids. Needed:
   one table per style, chosen by the same style id. The runtime code does not change.
4. `FeedbackController`'s Burning flame uses Ignition Fist's colour (Burning is Fire, so it is right today).
5. Energy costs are by ability id, so a new style lists its own; nothing assumes Fire.

## 7. Elemental Energy: balance evaluation (theoretical, never played)

Numbers: max 100, spawn 100, passive 2/s, charging 15/s after 0.35 s, rewards 2/2/2/4 per landed stage (10 per
full combo), costs Fist 15, Rush 20, Roar 30; cooldowns 4, 8 and 11 s.

- **Meaningful choice:** using every ability on cooldown costs about 3.75 + 2.5 + 2.7 = 9 energy a second;
  passive gives 2. Without hitting or charging a fighter casts a little over a fifth of what cooldowns allow, so
  energy, not cooldowns, becomes the main limit after the opening 100. That makes the choice real, and it is a big
  change from today's play.
- **Defensive recovery:** blocking, dashing and melee stay free, so a fighter at 0 energy can still defend and
  fight. Charging is the comeback tool, but any damaging hit ends it, so it only works out of reach.
- **Aggression advantage:** a fighter landing a full combo about every 2 s earns about 5 a second on top of
  passive, so a winning player sustains roughly 75 % of cooldown use and a losing one about 20 %. That snowball is
  the biggest risk; watch it in play before any change (options: a lower stage-4 reward, or rewards that ignore
  blocked chip damage, which they already do).
- **Downtime:** after an opening burst (65 for all three), the Roar comes back from passive alone in 15 s.
- **Repetitive charging:** charging is 7.5 times passive. Whenever there is distance, holding R is the right
  move, which can turn fights into charge-and-wait loops, especially against ranged pressure that is rare in this
  kit. Watch for it; a lower rate or a longer startup is the lever.
- **Awakening:** charging never touches the meter or the duration, so charging while Awakened spends Awakened
  time; energy caps how many empowered abilities 20 s of Awakening allows (100 stored plus about 40 passive), so
  Awakening is now worth less than before Energy. Intended or not is the project lead's call.

## 8. Performance and lifecycle (item 15)

- Imbue: at most six emitters per character, made once per life and reused, short lifetimes; worst case about
  20 live particles per emitter. Twelve fighters is roughly 1,500 particles at peak. Untested on phones; the
  `shortcut:` in Feedback/Imbue says what to do if it strains them.
- Every new connection has an owner: Fighters per player (dropped on leave, which also fixes the old
  FeedbackController bookkeeping finding), Imbue per character (dropped on `Destroying`), AnimationController
  per character, all on `stop()`. Rig attachments live with their parts.
- Server: energy is per life (a new life is a new Entry), charging gives back the WalkSpeed when it ends, and
  Steam's slow while charging applies to the speed given back. A charge spam cannot speed up regeneration: it
  depends only on time.

## 9. Recommended next milestone

A focused play session with the training dummy: the S19 energy checks and the S20 by-hand list in
[STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md), then the first real assets from Developer 2 (one animation and the
imbuement look) wired through these hooks, to prove the pipeline end to end before more content.
