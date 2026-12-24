# Audio audit

Written by `lune run audio` from the source; `tests/AudioAudit.spec.luau` fails when it is out of date. Do not edit.

- **Verified**: a human reported this id for this cue, and it is well formed. Whether Roblox still serves it, only a Studio session can tell.
- **Silent Fallback**: the cue's own slot is empty; it plays a re-pitched sound reported for another cue.
- **Missing ID**: nothing is heard. **Broken Call**: code asks for a cue that does not exist. **Orphaned**: nothing plays it.

138 cues: 10 verified, 128 silent fallback, 0 missing an id, 0 broken calls, 0 orphaned.

| Cue / Pool Name | File:Line | Status | Action Needed |
|---|---|---|---|
| AmbienceCavern | client/Audio/Beds.luau:106 | Silent Fallback | borrows a reported sound; upload its own |
| AmbienceRain | client/Audio/Beds.luau:102 | Silent Fallback | borrows a reported sound; upload its own |
| AmbienceTornado | client/Audio/Beds.luau:105 | Silent Fallback | borrows a reported sound; upload its own |
| AmbienceWind | client/Audio/Beds.luau:97 | Silent Fallback | borrows a reported sound; upload its own |
| AwakeningActivate | client/Audio/AwakeningVoice.luau:92, client/Settings/SettingsPanel.luau:52, client/Vfx/VfxConfig.luau:190 +1 | Verified | none |
| AwakeningExpire | client/LocalFighter.luau:183, shared/Config/Style.luau:185 | Silent Fallback | borrows a reported sound; upload its own |
| BlockClang | client/Feedback/GuardFx.luau:229, client/Vfx/InfernoVfx.luau:535, client/Vfx/VfxConfig.luau:99 | Silent Fallback | borrows a reported sound; upload its own |
| BlockParry | client/Feedback/GuardFx.luau:231 | Verified | none |
| ChargeHum | client/Duel/EmoteActs.luau:296, shared/Config/Style.luau:187 | Silent Fallback | borrows a reported sound; upload its own |
| ClashBreak | client/Feedback/ClashFx.luau:210 | Silent Fallback | borrows a reported sound; upload its own |
| ClashLock | client/Feedback/ClashFx.luau:259 | Silent Fallback | borrows a reported sound; upload its own |
| ClashSpark | client/Feedback/ClashFx.luau:70 | Silent Fallback | borrows a reported sound; upload its own |
| CrowdCheer | client/Duel/EmoteActs.luau:135, client/Duel/EmoteActs.luau:354, client/Duel/EmoteActs.luau:355 +2 | Silent Fallback | borrows a reported sound; upload its own |
| CrowdRoar | client/Duel/DuelFx.luau:63, client/World/CrowdFx.luau:406, client/World/CrowdFx.luau:413 | Silent Fallback | borrows a reported sound; upload its own |
| DashBurst | client/Animation/AnimationConfig.luau:69, client/Settings/SettingsPanel.luau:52, client/Vfx/ClassFx.luau:668 +5 | Silent Fallback | borrows a reported sound; upload its own |
| DawnAwaken | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnCast | client/Duel/EmoteActs.luau:413, client/Duel/EmoteActs.luau:439, client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnDash | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnFinish | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnHeavy | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnHit | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnIdle | client/Duel/EmoteActs.luau:412, client/World/Arrivals.luau:93, client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnImpact | client/Vfx/UltModeFx.luau:466, client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnLand | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnRush | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnSwing | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnUlt | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DistantThunder | client/World/MicroWeather.luau:121 | Silent Fallback | borrows a reported sound; upload its own |
| DiveWind | client/Vfx/SkyDropFx.luau:282, client/Vfx/SkyDropFx.luau:329, client/Vfx/SkyDropFx.luau:410 | Verified | none |
| DuelBell | client/Hud/DuelHud.luau:606 | Silent Fallback | borrows a reported sound; upload its own |
| DuelIntro | client/Hud/DuelHud.luau:603 | Silent Fallback | borrows a reported sound; upload its own |
| EvolvedFireCast | client/Vfx/InfernoVfx.luau:972 | Silent Fallback | borrows a reported sound; upload its own |
| EvolvedFireImpact | client/Vfx/InfernoVfx.luau:974 | Silent Fallback | borrows a reported sound; upload its own |
| EvolvedRoarCast | client/Vfx/InfernoVfx.luau:1143 | Silent Fallback | borrows a reported sound; upload its own |
| EvolvedRoarImpact | client/Vfx/InfernoVfx.luau:1144 | Silent Fallback | borrows a reported sound; upload its own |
| EvolvedRushCast | client/Vfx/InfernoVfx.luau:1068 | Silent Fallback | borrows a reported sound; upload its own |
| FireBreath | client/Duel/EmoteActs.luau:274, client/Duel/EmoteActs.luau:297, shared/Config/Style.luau:171 | Verified | none |
| FireCast | client/Animation/AnimationConfig.luau:74, client/Audio/ClassVoice.luau:58, client/Duel/EmoteActs.luau:489 +6 | Silent Fallback | borrows a reported sound; upload its own |
| FireImpact | client/Vfx/VfxConfig.luau:158, client/Vfx/VfxConfig.luau:180, shared/Config/Style.luau:169 | Silent Fallback | borrows a reported sound; upload its own |
| Footstep | client/Audio/Footsteps.luau:84, client/Duel/EmoteActs.luau:159, client/Duel/EmoteActs.luau:185 +3 | Verified | none |
| GuardBreak | client/Animation/ClipFamilies.luau:308, client/Feedback/GuardFx.luau:237 | Silent Fallback | borrows a reported sound; upload its own |
| GuardRaise | client/Duel/EmoteActs.luau:134, client/Duel/EmoteActs.luau:144, client/Feedback/GuardFx.luau:209 | Silent Fallback | borrows a reported sound; upload its own |
| HaloHum | client/Duel/EmoteActs.luau:188, client/Vfx/UltModeFx.luau:55 | Verified | none |
| HitConfirm | client/Animation/AnimationConfig.luau:85, client/Animation/AnimationConfig.luau:86, client/Settings/SettingsPanel.luau:52 +5 | Silent Fallback | borrows a reported sound; upload its own |
| HitConfirmHeavy | client/Vfx/ClassFx.luau:732, client/Vfx/VfxConfig.luau:88, shared/Config/Style.luau:175 | Silent Fallback | borrows a reported sound; upload its own |
| HubBell | client/Duel/EmoteActs.luau:440, client/World/HubLife.luau:220 | Silent Fallback | borrows a reported sound; upload its own |
| HubGong | client/Duel/EmoteActs.luau:481, client/World/HubLife.luau:220 | Silent Fallback | borrows a reported sound; upload its own |
| HubSnore | client/Duel/EmoteActs.luau:233, client/World/HubLife.luau:389 | Silent Fallback | borrows a reported sound; upload its own |
| HubWings | client/Duel/EmoteActs.luau:217, client/Duel/EmoteActs.luau:513, client/World/HubLife.luau:280 | Silent Fallback | borrows a reported sound; upload its own |
| IdleVoice | client/Duel/EmoteActs.luau:155, client/Duel/EmoteActs.luau:157, client/Vfx/IdleFx.luau:237 +1 | Silent Fallback | borrows a reported sound; upload its own |
| ImpactBass | client/Feedback/ClashFx.luau:212, client/Vfx/UltModeFx.luau:400, client/Vfx/VfxConfig.luau:201 | Silent Fallback | borrows a reported sound; upload its own |
| JumpBurst | client/LocalFighter.luau:101 | Silent Fallback | borrows a reported sound; upload its own |
| KoImpact | client/Duel/EdgeFx.luau:167, client/Feedback/KoFx.luau:52 | Silent Fallback | borrows a reported sound; upload its own |
| LandingRumble | client/Duel/EmoteActs.luau:527, client/Vfx/ShockwaveFx.luau:167 | Silent Fallback | borrows a reported sound; upload its own |
| LandingRush | client/Audio/PathAudio.luau:104 | Silent Fallback | borrows a reported sound; upload its own |
| LandingStrike | client/Animation/AnimationConfig.luau:73, client/Animation/ClassClips.luau:1430, client/Animation/ClassClips.luau:1450 +9 | Silent Fallback | borrows a reported sound; upload its own |
| LanternClang | client/World/FoliageSway.luau:290 | Silent Fallback | borrows a reported sound; upload its own |
| LevelUp | client/Hud/LevelToast.luau:154, client/Vfx/LevelFx.luau:44 | Silent Fallback | borrows a reported sound; upload its own |
| LowHealthCue | client/Audio/MusicDirector.luau:58, client/Audio/MusicDirector.luau:60 | Silent Fallback | borrows a reported sound; upload its own |
| MeleeWhoosh1 | client/Animation/AnimationConfig.luau:64, client/Duel/EmoteActs.luau:141, client/Duel/EmoteActs.luau:142 +9 | Silent Fallback | borrows a reported sound; upload its own |
| MeleeWhoosh2 | client/Animation/AnimationConfig.luau:65, client/Duel/EmoteActs.luau:154, client/Duel/EmoteActs.luau:163 +2 | Silent Fallback | borrows a reported sound; upload its own |
| MeleeWhoosh3 | client/Animation/AnimationConfig.luau:66, client/Duel/EmoteActs.luau:164, client/Duel/EmoteActs.luau:218 +3 | Silent Fallback | borrows a reported sound; upload its own |
| MeleeWhoosh4 | client/Animation/AnimationConfig.luau:67, client/Vfx/VfxConfig.luau:87, shared/Config/Style.luau:161 | Silent Fallback | borrows a reported sound; upload its own |
| MusicCombat | client/Audio/Beds.luau:112 | Silent Fallback | borrows a reported sound; upload its own |
| MusicDrum | client/Audio/MusicDirector.luau:71, client/Audio/MusicModel.luau:85, client/Audio/MusicModel.luau:87 | Silent Fallback | borrows a reported sound; upload its own |
| MusicExplore | client/Audio/Beds.luau:109 | Silent Fallback | borrows a reported sound; upload its own |
| MusicSudden | client/Audio/Beds.luau:115 | Silent Fallback | borrows a reported sound; upload its own |
| MusicTick | client/Audio/MusicDirector.luau:72, client/Audio/MusicModel.luau:89 | Silent Fallback | borrows a reported sound; upload its own |
| PerfectDodge | client/Feedback/FlourishFx.luau:87 | Silent Fallback | borrows a reported sound; upload its own |
| RimeAwaken | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RimeCast | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RimeDash | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RimeFinish | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RimeHeavy | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RimeHit | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RimeIdle | client/World/Arrivals.luau:84, client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RimeImpact | client/Vfx/UltModeFx.luau:449, client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RimeLand | client/Duel/EmoteActs.luau:380, client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RimeRush | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RimeSwing | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RimeUlt | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RingOutWind | client/Duel/EdgeFx.luau:170, client/World/RingOutFx.luau:64 | Silent Fallback | borrows a reported sound; upload its own |
| RoarCast | client/Animation/AnimationConfig.luau:84, client/Audio/ClassVoice.luau:58, shared/Config/Style.luau:165 | Silent Fallback | borrows a reported sound; upload its own |
| RushCast | client/Animation/AnimationConfig.luau:82, client/Audio/ClassVoice.luau:58, client/Vfx/SwapFx.luau:325 +1 | Silent Fallback | borrows a reported sound; upload its own |
| ShockBrace | client/Animation/ClipFamilies.luau:625, client/Animation/ProceduralAnimator.luau:836, client/Animation/ProceduralAnimator.luau:860 +1 | Verified | none |
| SkyDropImpact | client/Vfx/DropBlastFx.luau:432, client/Vfx/SkyDropFx.luau:475, client/Vfx/UltModeFx.luau:399 | Verified | none |
| SlideScrape | client/Vfx/SlideFx.luau:200 | Silent Fallback | borrows a reported sound; upload its own |
| SprintStep | client/Audio/Footsteps.luau:84 | Verified | none |
| StaggerHeavy | client/Vfx/VfxConfig.luau:145 | Silent Fallback | borrows a reported sound; upload its own |
| StaggerLight | client/Vfx/VfxConfig.luau:135 | Silent Fallback | borrows a reported sound; upload its own |
| SteamHiss | client/Vfx/VfxConfig.luau:123, client/World/Affinities.luau:196 | Silent Fallback | borrows a reported sound; upload its own |
| TideChime | client/World/WayFx.luau:199 | Silent Fallback | borrows a reported sound; upload its own |
| UiClick | client/Hud/DuelHud.luau:419, client/Hud/HubHud.luau:163, client/Hud/LayoutEditor.luau:103 +18 | Silent Fallback | borrows a reported sound; upload its own |
| UiConfirm | client/Hud/DuelHud.luau:393, client/Hud/DuelHud.luau:407, client/Hud/HubHud.luau:130 +13 | Silent Fallback | borrows a reported sound; upload its own |
| UiDenied | client/CombatActions.luau:632, client/CombatActions.luau:652, client/Hud/Hud.luau:211 +8 | Silent Fallback | borrows a reported sound; upload its own |
| UiDiscover | client/Hud/HubHud.luau:260, client/Hud/Hud.luau:150, client/Hud/Hud.luau:157 +2 | Silent Fallback | borrows a reported sound; upload its own |
| UiHover | client/Menu/ClassPicker.luau:251, client/Menu/StartMenuController.luau:501, client/Menu/StartMenuController.luau:613 | Silent Fallback | borrows a reported sound; upload its own |
| UiToggle | client/Hud/Hud.luau:562, client/Hud/Panel.luau:127, client/Hud/PhotoMode.luau:232 +3 | Silent Fallback | borrows a reported sound; upload its own |
| UltBeat | client/Vfx/UltModeFx.luau:323 | Silent Fallback | borrows a reported sound; upload its own |
| UltChime | client/Duel/EmoteActs.luau:166, client/Duel/EmoteActs.luau:365, client/Duel/EmoteActs.luau:471 +1 | Silent Fallback | borrows a reported sound; upload its own |
| UltDive | client/Vfx/UltModeFx.luau:376 | Silent Fallback | borrows a reported sound; upload its own |
| UltFlight | client/Vfx/UltModeFx.luau:55 | Silent Fallback | borrows a reported sound; upload its own |
| UltRumble | client/Vfx/UltPresentation.luau:332 | Verified | none |
| UltSignal | client/Vfx/UltModeFx.luau:55 | Silent Fallback | borrows a reported sound; upload its own |
| UltSkate | client/Vfx/UltModeFx.luau:55 | Silent Fallback | borrows a reported sound; upload its own |
| VoltAwaken | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltCast | client/Duel/EmoteActs.luau:334, client/Duel/EmoteActs.luau:356, client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltDash | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltFinish | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltHeavy | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltHit | client/Vfx/UltModeFx.luau:423, client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltIdle | client/World/Affinities.luau:183, client/World/Arrivals.luau:75, client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltImpact | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltLand | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltRush | client/Vfx/UltModeFx.luau:415, client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltSwing | client/Duel/EmoteActs.luau:331, client/Duel/EmoteActs.luau:332, client/Duel/EmoteActs.luau:333 +1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltUlt | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| WayHum | client/World/WayFx.luau:99 | Silent Fallback | borrows a reported sound; upload its own |
| WorldAirJump | client/World/DoubleJumpController.luau:109 | Silent Fallback | borrows a reported sound; upload its own |
| WorldBigSplash | client/World/WaterFx.luau:57, client/World/WaterFx.luau:85 | Silent Fallback | borrows a reported sound; upload its own |
| WorldCrack | client/World/FrostPads.luau:71, client/World/InteractFx.luau:254, client/World/InteractFx.luau:268 | Silent Fallback | borrows a reported sound; upload its own |
| WorldFlare | client/Duel/EmoteActs.luau:137, client/World/InteractFx.luau:543, shared/Config/Style.luau:188 | Silent Fallback | borrows a reported sound; upload its own |
| WorldGround | client/World/ReactiveEnvironmentClient.luau:205 | Silent Fallback | borrows a reported sound; upload its own |
| WorldKnock | client/Duel/EmoteActs.luau:150, client/Duel/EmoteActs.luau:151, client/Duel/EmoteActs.luau:152 +6 | Silent Fallback | borrows a reported sound; upload its own |
| WorldLaunch | client/World/ReactiveEnvironmentClient.luau:253, client/World/RingOutFx.luau:71 | Silent Fallback | borrows a reported sound; upload its own |
| WorldReform | client/Duel/EmoteActs.luau:245, client/World/InteractFx.luau:235 | Silent Fallback | borrows a reported sound; upload its own |
| WorldSeal | client/World/InteractFx.luau:494 | Silent Fallback | borrows a reported sound; upload its own |
| WorldShatter | client/Duel/EmoteActs.luau:381, client/World/InteractFx.luau:212 | Silent Fallback | borrows a reported sound; upload its own |
| WorldShrine | client/World/Glimpses.luau:65, client/World/HubLife.luau:386, client/World/InteractFx.luau:444 +1 | Silent Fallback | borrows a reported sound; upload its own |
| WorldSplash | client/World/WaterFx.luau:72 | Silent Fallback | borrows a reported sound; upload its own |
| WorldTreasure | client/Feedback/FlourishFx.luau:73, client/World/HubLife.luau:374, client/World/TreasureFx.luau:102 | Silent Fallback | borrows a reported sound; upload its own |
| ZoneDeep | client/Audio/ZoneStinger.luau:41, client/Audio/ZoneStinger.luau:42, client/Audio/ZoneStinger.luau:43 | Silent Fallback | borrows a reported sound; upload its own |
| ZoneEmber | client/Audio/ZoneStinger.luau:38, client/Audio/ZoneStinger.luau:39 | Silent Fallback | borrows a reported sound; upload its own |
| ZoneFrost | client/Audio/ZoneStinger.luau:40 | Silent Fallback | borrows a reported sound; upload its own |
| ZoneGlass | client/Audio/ZoneStinger.luau:47 | Silent Fallback | borrows a reported sound; upload its own |
| ZoneHigh | client/Audio/ZoneStinger.luau:44, client/Audio/ZoneStinger.luau:45, client/Audio/ZoneStinger.luau:46 | Silent Fallback | borrows a reported sound; upload its own |
| ZoneWarm | client/Audio/ZoneStinger.luau:32, client/Audio/ZoneStinger.luau:33, client/Audio/ZoneStinger.luau:34 +1 | Silent Fallback | borrows a reported sound; upload its own |
| ZoneWater | client/Audio/ZoneStinger.luau:36, client/Audio/ZoneStinger.luau:37 | Silent Fallback | borrows a reported sound; upload its own |
