# Developer 2 handoff: Phase 2 runtime hooks (Provisional)

Branch `go/phase2-inferno-identity` (Developer 1, unmerged, never run in Studio). This is what the runtime now
offers your HUD, animation, VFX and sound work, and what it still needs from you. **Implemented** means code
exists and passes `lune run check`; nothing here has been seen or played in Studio. **Missing** means a
production asset that only you can make. No asset ID exists anywhere in the repository, and none may be
invented: an ID enters `src/shared/Config` only after you upload the asset and report it.

The project lead chose (2026-12-20) one integration layer owned by Developer 1, with your assets plugged into it.
Your draft PR #28 has its own unwired AnimationController, InfernoVfx and SFX modules on a much older `main`; the
plan is to port their *content* (looks, timings, sounds) into the hooks below and retire the duplicate
controllers. Nothing on your branch was changed.

## 1. Animations

Implemented: `src/client/Animation/AnimationController.luau` plays the local player's own character (so it
replicates once) and training dummies, from `src/shared/Config/Animations.luau`. Every `id` is nil; a key with no
id plays nothing. Full table (key, priority, looped, timing to fit, what interrupts it):
[ANIMATION_INTEGRATION.md](ANIMATION_INTEGRATION.md).

Missing, to make: `Light1`, `Light2`, `Light3`, `Light4` (finisher), `Dash`, `Block` (loop), `Charge` (loop,
new: holding R), `IgnitionFist`, `CrimsonRush`, `InfernalRoar`, `Awaken`, optional Awakened forms `BreakerFist`,
`ReboundRush`, `HookRoar` (they fall back to the base move), `HitLight`, `HitHeavy`, `Defeat`. To wire one: fill
its `id` in Config/Animations; nothing else changes.

## 2. Attachment points

Implemented: `src/client/Feedback/Rig.luau` makes these on demand on any R15 character (R6 fallback), placed as a
fraction of the part's size so they suit small and large avatars. Author effects to them:

| Name | Part (R15, R6 fallback) | Where |
|---|---|---|
| `EA_RightHand`, `EA_LeftHand` | RightHand / LeftHand (Right Arm / Left Arm) | palm end |
| `EA_RightForearm`, `EA_LeftForearm` | RightLowerArm / LeftLowerArm (the arm) | middle |
| `EA_Chest` | UpperTorso (Torso) | front of the chest |
| `EA_Root` | HumanoidRootPart | a little below the centre |

## 3. Presentation events (remote `CombatHappened`, `src/shared/Presentation.luau`)

Existing: `Cast{who, ability}`, `Interrupted{who, ability}`, `Swing{who, stage 1..4}`, `Dash{who, dx, dz}`,
`Launch{who, ability, x, y, z, dx, dz, range}`, `Hit{who, amount, blocked, by?, ability?}` (no `by` = a burn or
cloud tick), `Reaction`, `CloudStart/Refresh/End`, `Awakened{who}`.

New: `ChargeStart{who}` and `ChargeEnd{who, reason}` with reason `"Released"`, `"Full"` or `"Interrupted"`.

`who` is a UserId for a player and a negative number for a training dummy. Find the character with
`Feedback/Fighters.characterOf(id)` (players and dummies; dummies live under `Workspace.TrainingDummies` with a
`CombatFighterId` attribute). Every fighter character now carries `CombatFighterId`.

One event router: `Feedback/FeedbackController` checks each event once and hands it to the world feedback, the
imbuement (`Feedback/Imbue`), the animation controller and the camera. Add your VFX and sound there, as another
handler of the same event, not as a second listener on the remote.

## 4. Elemental imbuement (the Fire on the hands)

Implemented: `src/shared/Imbuement.luau` (pure, tested) decides limbs, level (Ember, Flare, Blaze) and duration per
event, from `src/shared/Config/Imbuement.luau`; `Feedback/Imbue` draws it.

| Moment | Limbs | Level, time |
|---|---|---|
| Light stages 1, 2, 3 | right hand; left hand; right hand and forearm | Flare, 0.25 to 0.3 s |
| Finisher (stage 4) | both hands and forearms | Blaze, 0.45 s |
| Ignition Fist wind-up | right hand and forearm | Blaze, the whole cast |
| Crimson Rush wind-up | both hands and the root | Flare, the whole cast |
| Infernal Roar wind-up | chest and both hands | Blaze, the whole cast |
| Ability leaves | the striking hand (Fist, Rush), the chest (Roar) | Blaze, 0.3 to 0.35 s |
| Cancelled cast | hands and chest go out, then a 0.2 s Ember | |
| Awakening activation | chest, both hands and forearms during the 0.5 s cast, then a burst | Blaze |
| Awakened, sustained | both hands lit low; every cue one level stronger | Ember, while it lasts |
| Awakening runs out | a 0.4 s Flare, then dark | |
| Defeat | everything goes dark at once | |

**TEMPORARY:** every flame is a procedural ParticleEmitter named `EA_Imbue_TEMP` (no texture, no asset). Replace
the `LOOKS` table and `emitterFor` in `Feedback/Imbue.luau` with your emitters, textures or meshes; keep the limbs
and timing in Config/Imbuement. Colours come from the element's palette, so a Water style glows blue with no code
change.

## 5. Awakening presentation

Three phases, all from authoritative state: activation (`Cast` with ability `Awaken`, then `Awakened`), sustained
(`CombatAwakeningUntil` in the future), expiration (the attribute cleared or its time passed; a defeat ends it
silently). An interrupted activation arrives as `Interrupted{ability = "Awaken"}`. Hooks exist for: activation
burst (`onAwakened` in FeedbackController plus the Imbue burst), persistent aura (`AwakenedAura` emitter on the
root, TEMPORARY), flame-covered hands (Imbue sustained), empowered attack effects (every Imbue cue one level up),
expiration (Imbue `expired`), interrupted activation (Imbue fizzle). Missing: the final aura, activation and
expiration art, and their sounds.

## 6. Sound integration points

No sound plays yet (no uploaded assets). Attach sounds to these events and moments: `Swing` (stage 4 heavier),
`Hit` (blocked or not; heavy when `amount >= 10` or the ability knocks back), `Cast` per ability, `Launch` per
ability, `Interrupted`, `Dash`, `Reaction`/`CloudStart`, `Awakened` (activation), Awakening expiry, `ChargeStart`,
the charge's first energy (at `CombatChargeGainAt`), `ChargeEnd` per reason, defeat (`CombatState` becomes
`Dead`). Durations to fit: casts are each ability's `castSeconds` (Awakened forms have their own), the activation
cast 0.5 s, the charge startup 0.35 s, Burning 3 s (4.5 s Awakened).

## 7. VFX meshes

Generated (never imported, never viewed): `art/vfx/meshes/` flame arc, energy trail, impact ring, shockwave and
flame tongue, from `art/vfx/generate_meshes.py`. Workflow and naming: [ASSET_PIPELINE.md](ASSET_PIPELINE.md).
TASKS lists `art/` as your area: tell us if you want them moved, renamed or dropped.

## 8. HUD data interfaces

All attributes are on the fighter's character; all times are **server time**
(`workspace:GetServerTimeNow()`, the same clock on every client). A time in the past means ready or ended.

| Data | Where |
|---|---|
| Health, maximum | `CombatHealth`, `CombatMaxHealth` |
| Combat state | `CombatState` (now also `Charging`) |
| Ability cooldowns | `CombatAbility<slot>ReadyAt` (absent before the first cast in a life) |
| Dash, block cooldowns | `CombatDashReadyAt`, `CombatBlockReadyAt` |
| Burning | `CombatStatusBurningUntil` |
| Awakening meter | `CombatAwakeningMeter` (coarse, steps of 10, for everyone) |
| Awakening duration | `CombatAwakeningUntil` (present while Awakened) |
| **Energy** | `CombatEnergy` at server time `CombatEnergyAt`; show `Energy.predict(EnergyConfig, value, at, gainAt, now)` from `src/shared/Energy.luau` |
| **Charging** | `CombatState == "Charging"`; `CombatChargeGainAt` = when energy starts coming in |
| **Energy maximum, costs** | `src/shared/Config/Energy.luau`: `max`, `costs[abilityId]` (Fist 15, Rush 20, Roar 30; Awakened forms share the base id) |
| **Ability names** | `AbilitiesConfig.defs[id].displayName`; while Awakened, `AbilitiesConfig.awakened[id].displayName` (Breaker Fist, Rebound Rush, Hook Roar) |

`HudModel.luau` got one line from Developer 1: a placeholder `Charging` icon and label (so its every-state test
holds). Replace it with yours.

Open question for you: the local player sees only the coarse public meter. Section "HUD" of
[PHASE2_TECHNICAL_NOTES.md](PHASE2_TECHNICAL_NOTES.md) proposes an exact meter for its owner only; nothing was
built, because it needs a contract change you should agree to first.

## 9. Temporary assets to replace

| Temporary | File | Replace with |
|---|---|---|
| `EA_Imbue_TEMP` hand and limb flames | `src/client/Feedback/Imbue.luau` | your imbuement emitters or meshes |
| Swing streaks, sparks, wind-up, waves, hit flash, clouds, `BurnFlame`, `AwakenedAura` | `src/client/Feedback/FeedbackController.luau` | your VFX per event |
| Placeholder `Charging` label `[^] CHARGING` | `src/client/Hud/HudModel.luau` | your HUD state |
| Default R15 body of the training dummy | `src/server/TrainingDummy.luau` | fine as is (Studio only) |
| Every animation (none exists) | `src/shared/Config/Animations.luau` | uploaded animation IDs |

## 10. A practice dummy to test your animations on (Studio only)

Animations, sounds and effects play on a training dummy as they do on you: the dummy is a fighter on the server
and shows hits, reactions and the imbuement. To get one without typing a command:

1. In Studio, select `Workspace` and add a Boolean attribute `PracticeDummy`, set to true. (Team Create: the
   attribute is saved in the shared place, so set it back to false or delete it when you are done, or everyone gets
   a dummy.)
2. Play. One second after your character spawns, a dummy stands 6 studs in front of you, facing you. It never
   attacks. After a defeat it comes back in 3 seconds.

By hand instead: Command Bar (server) `game.ServerStorage.CombatDebug:Invoke("dummy", "<your name>", { distance = 6 })`;
`"dummyclear"` removes every dummy; `"dummyblock"` with `true` makes it hold a block. Details: S18 in
[STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md). Limit: the automatic dummy appears on your first life only; use the
command after that. It is on the server only in Studio, never on a live server. Not run in Studio yet.
