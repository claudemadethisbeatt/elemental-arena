# Asset slots

Every animation, sound and effect that waits for an uploaded asset, what plays in its place, and where its id goes.
Generated from the configs by `lune run slots`; do not edit it by hand (`tests/AssetSlots.spec` compares them).

An id is written `rbxassetid://<number>` and goes in only after a human uploaded the asset and reported its number
(AGENTS.md, Assets). `uploaded` has its own asset, `stand-in` borrows another cue's reported sound, `covered` is drawn
or heard through something else, `silent` has nothing.

## Animations

| Slot | Status | Now | Where the id goes |
|---|---|---|---|
| Awaken | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.Awaken.id` |
| AwakenedIdle | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.AwakenedIdle.id` |
| AwakenedRun | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.AwakenedRun.id` |
| AwakenedWalk | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.AwakenedWalk.id` |
| Block | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.Block.id` |
| BreakerFist | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.BreakerFist.id` |
| Charge | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.Charge.id` |
| CombatIdle | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.CombatIdle.id` |
| CrimsonRush | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.CrimsonRush.id` |
| Dash | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.Dash.id` |
| DashBack | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.DashBack.id` |
| DashForward | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.DashForward.id` |
| DashLeft | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.DashLeft.id` |
| DashRight | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.DashRight.id` |
| Defeat | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.Defeat.id` |
| Fall | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.Fall.id` |
| HitHeavy | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.HitHeavy.id` |
| HitLight | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.HitLight.id` |
| HookRoar | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.HookRoar.id` |
| Idle | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.Idle.id` |
| IgnitionFist | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.IgnitionFist.id` |
| InfernalRoar | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.InfernalRoar.id` |
| Jump | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.Jump.id` |
| Land | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.Land.id` |
| Light1 | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.Light1.id` |
| Light2 | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.Light2.id` |
| Light3 | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.Light3.id` |
| Light4 | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.Light4.id` |
| ReboundRush | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.ReboundRush.id` |
| Run | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.Run.id` |
| Walk | covered | procedural pose (Animation/ProceduralAnimator) | `src/shared/Config/Animations.luau, moves.Walk.id` |
| Block | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, ANIMATIONS.Block` |
| DirectionalDash | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, ANIMATIONS.DirectionalDash` |
| Fire1EmberBurst | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, ANIMATIONS.Fire1EmberBurst` |
| Fire2BrawlerRush | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, ANIMATIONS.Fire2BrawlerRush` |
| Fire3FlameUpper | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, ANIMATIONS.Fire3FlameUpper` |
| HitReactHeavy | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, ANIMATIONS.HitReactHeavy` |
| HitReactLight | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, ANIMATIONS.HitReactLight` |
| HitReactStun | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, ANIMATIONS.HitReactStun` |
| LandingStrike | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, ANIMATIONS.LandingStrike` |
| MeleeHit1 | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, ANIMATIONS.MeleeHit1` |
| MeleeHit2 | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, ANIMATIONS.MeleeHit2` |
| MeleeHit3 | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, ANIMATIONS.MeleeHit3` |
| MeleeHit4 | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, ANIMATIONS.MeleeHit4` |
| Slide | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, ANIMATIONS.Slide` |
| Backward | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, DASH_DIRECTIONAL.Backward` |
| Forward | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, DASH_DIRECTIONAL.Forward` |
| Left | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, DASH_DIRECTIONAL.Left` |
| Right | covered | procedural pose (Animation/ProceduralAnimator) | `src/client/Config/AssetManifest.luau, DASH_DIRECTIONAL.Right` |

## Sounds

| Slot | Status | Now | Where the id goes |
|---|---|---|---|
| AmbienceCavern | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.AmbienceCavern` |
| AmbienceRain | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.AmbienceRain` |
| AmbienceTornado | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.AmbienceTornado` |
| AmbienceWind | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.AmbienceWind` |
| AwakeningActivate | uploaded | its own reported pool | `src/client/Config/AssetManifest.luau, SOUNDS.AwakeningActivate` |
| AwakeningExpire | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.AwakeningExpire` |
| BlockClang | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.BlockClang` |
| BlockParry | uploaded | its own reported pool | `src/client/Config/AssetManifest.luau, SOUNDS.BlockParry` |
| ChargeHum | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.ChargeHum` |
| ClashBreak | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.ClashBreak` |
| ClashLock | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.ClashLock` |
| ClashSpark | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.ClashSpark` |
| CrowdCheer | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.CrowdCheer` |
| CrowdRoar | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.CrowdRoar` |
| DashBurst | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.DashBurst` |
| DawnAwaken | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.DawnAwaken` |
| DawnCast | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.DawnCast` |
| DawnDash | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.DawnDash` |
| DawnFinish | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.DawnFinish` |
| DawnHeavy | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.DawnHeavy` |
| DawnHit | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.DawnHit` |
| DawnIdle | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.DawnIdle` |
| DawnImpact | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.DawnImpact` |
| DawnLand | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.DawnLand` |
| DawnRush | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.DawnRush` |
| DawnSwing | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.DawnSwing` |
| DawnUlt | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.DawnUlt` |
| DistantThunder | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.DistantThunder` |
| DiveWind | uploaded | its own reported pool | `src/client/Config/AssetManifest.luau, SOUNDS.DiveWind` |
| DuelBell | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.DuelBell` |
| DuelIntro | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.DuelIntro` |
| EvolvedFireCast | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.EvolvedFireCast` |
| EvolvedFireImpact | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.EvolvedFireImpact` |
| EvolvedRoarCast | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.EvolvedRoarCast` |
| EvolvedRoarImpact | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.EvolvedRoarImpact` |
| EvolvedRushCast | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.EvolvedRushCast` |
| FireBreath | uploaded | its own reported pool | `src/client/Config/AssetManifest.luau, SOUNDS.FireBreath` |
| FireCast | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.FireCast` |
| FireImpact | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.FireImpact` |
| Footstep | uploaded | its own reported pool | `src/client/Config/AssetManifest.luau, SOUNDS.Footstep` |
| GuardBreak | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.GuardBreak` |
| GuardRaise | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.GuardRaise` |
| HaloHum | uploaded | its own reported pool | `src/client/Config/AssetManifest.luau, SOUNDS.HaloHum` |
| HitConfirm | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.HitConfirm` |
| HitConfirmHeavy | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.HitConfirmHeavy` |
| HubBell | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.HubBell` |
| HubGong | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.HubGong` |
| HubSnore | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.HubSnore` |
| HubWings | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.HubWings` |
| IdleVoice | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.IdleVoice` |
| ImpactBass | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.ImpactBass` |
| JumpBurst | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.JumpBurst` |
| KoImpact | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.KoImpact` |
| LandingRumble | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.LandingRumble` |
| LandingRush | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.LandingRush` |
| LandingStrike | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.LandingStrike` |
| LanternClang | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.LanternClang` |
| LevelUp | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.LevelUp` |
| LowHealthCue | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.LowHealthCue` |
| MeleeWhoosh1 | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.MeleeWhoosh1` |
| MeleeWhoosh2 | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.MeleeWhoosh2` |
| MeleeWhoosh3 | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.MeleeWhoosh3` |
| MeleeWhoosh4 | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.MeleeWhoosh4` |
| MusicCombat | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.MusicCombat` |
| MusicDrum | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.MusicDrum` |
| MusicExplore | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.MusicExplore` |
| MusicSudden | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.MusicSudden` |
| MusicTick | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.MusicTick` |
| PerfectDodge | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.PerfectDodge` |
| RimeAwaken | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.RimeAwaken` |
| RimeCast | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.RimeCast` |
| RimeDash | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.RimeDash` |
| RimeFinish | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.RimeFinish` |
| RimeHeavy | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.RimeHeavy` |
| RimeHit | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.RimeHit` |
| RimeIdle | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.RimeIdle` |
| RimeImpact | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.RimeImpact` |
| RimeLand | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.RimeLand` |
| RimeRush | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.RimeRush` |
| RimeSwing | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.RimeSwing` |
| RimeUlt | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.RimeUlt` |
| RingOutWind | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.RingOutWind` |
| RoarCast | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.RoarCast` |
| RushCast | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.RushCast` |
| ShockBrace | uploaded | its own reported pool | `src/client/Config/AssetManifest.luau, SOUNDS.ShockBrace` |
| SkyDropImpact | uploaded | its own reported pool | `src/client/Config/AssetManifest.luau, SOUNDS.SkyDropImpact` |
| SlideScrape | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.SlideScrape` |
| SprintStep | uploaded | its own reported pool | `src/client/Config/AssetManifest.luau, SOUNDS.SprintStep` |
| StaggerHeavy | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.StaggerHeavy` |
| StaggerLight | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.StaggerLight` |
| SteamHiss | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.SteamHiss` |
| TideChime | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.TideChime` |
| UiClick | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.UiClick` |
| UiConfirm | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.UiConfirm` |
| UiDenied | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.UiDenied` |
| UiDiscover | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.UiDiscover` |
| UiHover | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.UiHover` |
| UiToggle | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.UiToggle` |
| UltBeat | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.UltBeat` |
| UltChime | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.UltChime` |
| UltDive | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.UltDive` |
| UltFlight | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.UltFlight` |
| UltRumble | uploaded | its own reported pool | `src/client/Config/AssetManifest.luau, SOUNDS.UltRumble` |
| UltSignal | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.UltSignal` |
| UltSkate | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.UltSkate` |
| VoltAwaken | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.VoltAwaken` |
| VoltCast | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.VoltCast` |
| VoltDash | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.VoltDash` |
| VoltFinish | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.VoltFinish` |
| VoltHeavy | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.VoltHeavy` |
| VoltHit | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.VoltHit` |
| VoltIdle | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.VoltIdle` |
| VoltImpact | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.VoltImpact` |
| VoltLand | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.VoltLand` |
| VoltRush | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.VoltRush` |
| VoltSwing | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.VoltSwing` |
| VoltUlt | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.VoltUlt` |
| WayHum | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.WayHum` |
| WorldAirJump | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.WorldAirJump` |
| WorldBigSplash | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.WorldBigSplash` |
| WorldCrack | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.WorldCrack` |
| WorldFlare | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.WorldFlare` |
| WorldGround | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.WorldGround` |
| WorldKnock | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.WorldKnock` |
| WorldLaunch | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.WorldLaunch` |
| WorldReform | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.WorldReform` |
| WorldSeal | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.WorldSeal` |
| WorldShatter | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.WorldShatter` |
| WorldShrine | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.WorldShrine` |
| WorldSplash | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.WorldSplash` |
| WorldTreasure | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.WorldTreasure` |
| ZoneDeep | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.ZoneDeep` |
| ZoneEmber | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.ZoneEmber` |
| ZoneFrost | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.ZoneFrost` |
| ZoneGlass | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.ZoneGlass` |
| ZoneHigh | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.ZoneHigh` |
| ZoneWarm | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.ZoneWarm` |
| ZoneWater | stand-in | another cue's sound, re-pitched and shortened | `src/client/Config/AssetManifest.luau, SOUNDS.ZoneWater` |
| Style Awaken | covered | AwakeningActivate | `src/shared/Config/Style.luau, sounds.Awaken.id` |
| Style AwakenExpire | covered | cue AwakeningExpire | `src/shared/Config/Style.luau, sounds.AwakenExpire.id` |
| Style CastAwaken | covered | cue ShockBrace | `src/shared/Config/Style.luau, sounds.CastAwaken.id` |
| Style CastCrimsonRush | covered | cue RushCast | `src/shared/Config/Style.luau, sounds.CastCrimsonRush.id` |
| Style CastIgnitionFist | covered | cue FireCast | `src/shared/Config/Style.luau, sounds.CastIgnitionFist.id` |
| Style CastInfernalRoar | covered | cue RoarCast | `src/shared/Config/Style.luau, sounds.CastInfernalRoar.id` |
| Style ChargeFull | covered | cue WorldFlare | `src/shared/Config/Style.luau, sounds.ChargeFull.id` |
| Style ChargeLoop | covered | cue ChargeHum | `src/shared/Config/Style.luau, sounds.ChargeLoop.id` |
| Style ChargeStart | covered | cue FireCast | `src/shared/Config/Style.luau, sounds.ChargeStart.id` |
| Style Dash | covered | DashBurst | `src/shared/Config/Style.luau, sounds.Dash.id` |
| Style Fizzle | covered | cue UiDenied | `src/shared/Config/Style.luau, sounds.Fizzle.id` |
| Style HitBlocked | covered | BlockClang, BlockParry or GuardBreak (Feedback/GuardFx) | `src/shared/Config/Style.luau, sounds.HitBlocked.id` |
| Style HitHeavy | covered | HitConfirmHeavy | `src/shared/Config/Style.luau, sounds.HitHeavy.id` |
| Style HitLight | covered | HitConfirm | `src/shared/Config/Style.luau, sounds.HitLight.id` |
| Style LaunchCrimsonRush | covered | cue DashBurst | `src/shared/Config/Style.luau, sounds.LaunchCrimsonRush.id` |
| Style LaunchIgnitionFist | covered | cue FireImpact | `src/shared/Config/Style.luau, sounds.LaunchIgnitionFist.id` |
| Style LaunchInfernalRoar | covered | cue FireBreath | `src/shared/Config/Style.luau, sounds.LaunchInfernalRoar.id` |
| Style Swing1 | covered | MeleeWhoosh1 | `src/shared/Config/Style.luau, sounds.Swing1.id` |
| Style Swing2 | covered | MeleeWhoosh2 | `src/shared/Config/Style.luau, sounds.Swing2.id` |
| Style Swing3 | covered | MeleeWhoosh3 | `src/shared/Config/Style.luau, sounds.Swing3.id` |
| Style Swing4 | covered | MeleeWhoosh4 | `src/shared/Config/Style.luau, sounds.Swing4.id` |

## Effects

| Slot | Status | Now | Where the id goes |
|---|---|---|---|
| Style Awaken | covered | the Awakening burst (Vfx/InfernoVfx) | `src/shared/Config/Style.luau, effects.Awaken.id` |
| Style AwakenExpire | covered | the ascension fading (Vfx/InfernoAscension) | `src/shared/Config/Style.luau, effects.AwakenExpire.id` |
| Style ChargeFull | covered | charge wisps (Vfx/InfernoVfx) | `src/shared/Config/Style.luau, effects.ChargeFull.id` |
| Style ChargeLoop | covered | charge wisps (Vfx/InfernoVfx) | `src/shared/Config/Style.luau, effects.ChargeLoop.id` |
| Style HitHeavy | covered | the impact kick (Vfx/InfernoVfx) | `src/shared/Config/Style.luau, effects.HitHeavy.id` |
| Style LaunchIgnitionFist | covered | flames round the arm and the eruption on contact (Vfx/InfernoMoves) | `src/shared/Config/Style.luau, effects.LaunchIgnitionFist.id` |
| Style LaunchInfernalRoar | covered | the flame torrent (Vfx/InfernoMoves) | `src/shared/Config/Style.luau, effects.LaunchInfernalRoar.id` |
| arcMeshId | covered | plain parts and the engine's own particle textures | `src/client/Config/AssetManifest.luau, VFX.arcMeshId` |
| flameRibbonTextureId | covered | plain parts and the engine's own particle textures | `src/client/Config/AssetManifest.luau, VFX.flameRibbonTextureId` |
| ringMeshId | covered | plain parts and the engine's own particle textures | `src/client/Config/AssetManifest.luau, VFX.ringMeshId` |
| smokeTextureId | covered | plain parts and the engine's own particle textures | `src/client/Config/AssetManifest.luau, VFX.smokeTextureId` |
| sparkTextureId | covered | plain parts and the engine's own particle textures | `src/client/Config/AssetManifest.luau, VFX.sparkTextureId` |
