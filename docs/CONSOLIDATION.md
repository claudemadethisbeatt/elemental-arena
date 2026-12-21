# Consolidation: Phase 2 (#37/#38) plus Developer 2's PR #31 and the sky-drop work, on `main`

**Status: done locally, not pushed** (a human reviews, commits the merge and pushes). It is the merge of
`feat/skydrop-and-cutscene-blast` (which contains `feat/hud-autostart` = PR #31) into `main` after `main` was
fast-forwarded to `go/phase2-6-inferno-redesign` (PR #38, which contains #37). Phase 2 wins every conflict.

## One owner per concern

| Concern | Owner now | Gone or quarantined (`quarantine/dev2-pr31/`) |
|---|---|---|
| `ActionRequest` handler | `server/Actions` (one `Network.handle`) | `MeleeService` (a second handler: it crashed server start) |
| Light attack, abilities, dash, block, charge | `Combat.*` | `MeleeService`, shared `MeleeRules` |
| Awakening | `Combat.awaken` (publishes the cutscene attributes through `UltBroadcast`, holds the caster still and untouchable for the cutscene) | `UltService`, its `RequestUltCast` remote |
| Training dummies | `TrainingDummy` and the dummies inside `Combat` | `DummyService`, the `SpawnDummy` remote and the HUD DUMMY button |
| Hit feedback | `CombatHappened` events through `Feedback/FeedbackController` (`Vfx/HitFeedback` is an added layer fed from it) | the `HitConfirm` and `ShockHit` remotes |
| Camera | `Feedback/CameraFeel` (`hold`, and `play` for the menu pan, the drop-in dive and the Awakening cutscene) | direct `CameraType` writes |
| Client to server | `Requests` (`send` for `ActionRequest`, `fire` for the other declared requests) | raw `FireServer` |
| Motion, WalkSpeed, jump | the server (`Movement`, `SpawnDropService` dive constraint, `Invulnerable.holdStill`) | client velocity and WalkSpeed writes |

`Combat` gained four small, documented entry points for the sky-drop and Awakening, and nothing else:
`getState`, `fightersExcept`, `areaHit` (one unblockable blow through `strike`), and a refusal in `hurt`, `stun`
and `chargeStart` while the character's `Invulnerable` attribute is on (`server/Invulnerable`, the one writer).

## Remotes (`Net/Contract`)

Kept from Phase 2: `ActionRequest` (strict keys, `slot` required on `Ability`), `CombatHappened`.
Added, client to server, each with a validator and a rate limit: `StudioDebugRequest` (Studio only: the server
registers no handler on a live server), `SkyDropRequest`, `DropBlastRequest` (both empty payloads; the server reads
the drop itself). Removed: `RequestUltCast`, `SpawnDummy`, `HitConfirm`, `ShockHit`, and the old names
`RequestSkyDrop` and `DropBlast`.

## Feature switches (`Shared/Config/Features`)

`startMenu`, `skyDrop`, `levels` are on; `serverGate` is off (it kicks players on a live place). With a switch
off the server registers no handler and the client builds nothing. `StudioPreviewRules` (Studio only) still
decides whether a Studio playtest enters at Lv 250. With `startMenu` on, PLAY builds Developer 2's
`HudLayoutController`; with it off the base `HudController` runs (one HUD at a time).

## Progression

`ClientBoundaries` forbids a client `Progression` module. `ProgressionModel` (XP, cooldown reduction, banners,
skill variants) is quarantined. The HUD and the nametag show only the level the server publishes
(`Shared/PlayerLevel`) and the rank it earns (`Shared/Config/Ranks`, display only). Progression returns only as a
server feature, after the project lead approves it.

## Sound

`Audio/SfxConfig.POOLS` binds the human-reported sound ids, grouped as reported, to cues whose own `SoundId`
stays `""` (so `Dev2Feel.spec` still guards against invented ids). A cue's own id or a `TEMP_OVERRIDES` entry
wins; the primary plays most of the time. No music slot. `SfxConfig.PARRY_MEME_ENABLED` is the off switch for the
optional meme clang.

How a play works (`Audio/SfxEngine`, `Audio/SfxController`): the engine picks the pool's sound for that one play and
hands it back; nothing is stored, and every play is its own `Sound`, so playing a cue again never touches one that
is still sounding. Why sounds used to cut out: (1) at the 16-voice cap a new, quieter cue still evicted a louder
one, now it is the quieter cue that is skipped (`voice_cap`); (2) nothing lifted a duck when its time ran out, so a
long roar kept the impact's lowered volume, now the controller steps the clock when each duck ends; (3) a `Sound` that
never loads (a private, moderated or non-audio id) never ends and held its voice slot for good, now it is dropped
after `LOAD_TIMEOUT_SECONDS`. `SkyDropImpact` ducks everything below it to 70% for 0.25 s (was 50% for 0.35 s).
`SfxController.stopCue` fades a cue out (the dive's wind ends with the dive).

The style profile's sounds (`Config/Style`, played by `Feedback/Sounds`) name the Audio cue that is their sound while
the style has no id of its own, so there is one sound owner. Three do: the three ability wind-ups (`FireCast`, heard
only from other fighters; the local HUD plays its own the moment the key is pressed), `HitBlocked` (`BlockClang`) and
`AwakenExpire` (`AwakeningExpire`). The swing, dash and Awakening are heard through the effects `Vfx/MoveFeedback`
draws for other fighters. The hit sounds are heard through `Vfx/HitFeedback`. The rest (`Launch*`, `Fizzle`,
`Charge*`, `CastAwaken`) have no cue and no id: they print one Studio line each, which is a to-do, not a fault.

### Cues that still need a reported Roblox id (nothing here is guessed)

The reported pools cover `SkyDropImpact`, `AwakeningActivate`, `UltRumble`, `FireBreath`, `DiveWind`, `BlockParry`,
`ShockBrace`, `SprintStep`, `HaloHum`, `UiClick`, `UiToggle` and `UiHover`. These 22 cues have no reported id, so they are
silent (and are played by the code named): `MeleeWhoosh1-4` (light combo, `AnimationConfig`, `VfxConfig`),
`HitConfirm`, `HitConfirmHeavy`, `StaggerLight`, `StaggerHeavy` (a landed hit), `BlockClang` (a block, a blocked hit),
`DashBurst` (dash), `JumpBurst` (jump), `FireCast`, `FireImpact` (abilities), `EvolvedFireCast`, `EvolvedFireImpact`,
`EvolvedRushCast`, `EvolvedRoarCast`, `EvolvedRoarImpact` (abilities while Awakened), `SteamHiss` (steam),
`AwakeningExpire` (the Awakening ends), `ImpactBass` (the Awakening impact) and `LowHealthCue` (low health).
The Fire Breath and Dive Wind ids were reported as one group of four: the first two are `FireBreath` and the last two
`DiveWind`. That split is a guess to confirm; `FireBreath` has no caller yet either way.

## Presentation wiring that the merge had cut (restored)

The quarantined server runtime published attributes that client presentation still listened for. They were dead
until each was moved to what `Combat` publishes:

| Listener | Was waiting for | Now |
|---|---|---|
| `Vfx/InfernoAscension` (wing, scarf, eyes, aura on every Awakened fighter) | `AwakenedUntil` | `CombatAwakeningUntil` (`Presentation.awakeningUntilAttribute`) |
| `Vfx/InfernoMoves` (other fighters' ability wind-ups) | `AbilitySeq`, `AbilitySlot` | `CombatHappened` `Cast` through `Vfx/MoveFeedback` (new) |
| other fighters' swing, dash, Awakening burst, charge wisp | the same attributes | `CombatHappened` through `Vfx/MoveFeedback` |
| `Hud/HudLayoutController` Awakening state and status pill | `AwakeningActive`, `AwakeningEndsAt`, `BurningRemaining`, `StatusEffect` | `CombatAwakeningUntil` and `CombatStatus<kind>Until` (server time) |
| `Vfx/ShockFx` | `ShockKind`, `ShockSeq` | still nothing publishes them: idle until the shockwave-brace feature |
| `Vfx/UltPresentation` early end of a domain | `UltDomainActive` | still nothing publishes it |

`init.client` no longer sends `LightAttack`, `Dash`, `Ability` and `Awaken` itself while the start menu's HUD is on: the
HUD sends them on the same keys, so one press was two requests.

## Not built here (needs its own design and tests, not a merge)

Perfect-timing parry, stamina and sprint, the shockwave brace window, range-based damage falloff, and the fifth
(mouth-fire breath) attack. Their sound pools exist (`ShockBrace`, `SprintStep`, `FireBreath`, `BlockParry`) with no
caller yet.

## Manual Studio checks

See STUDIO_TEST_PLAN.md: the start menu, the sky-drop dive and landing blast, the Awakening cutscene (camera
hands back, the caster stands still and cannot be hurt for its length), and `[StudioPreview]` at Lv 250. None of
these has been run in Studio.
