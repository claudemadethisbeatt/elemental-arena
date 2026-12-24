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
| AwakeningActivate | client/Audio/AwakeningVoice.luau:92, client/Settings/SettingsPanel.luau:49, client/Vfx/VfxConfig.luau:190 +1 | Verified | none |
| AwakeningExpire | client/LocalFighter.luau:175, shared/Config/Style.luau:185 | Silent Fallback | borrows a reported sound; upload its own |
| BlockClang | client/Feedback/GuardFx.luau:229, client/Vfx/InfernoVfx.luau:535, client/Vfx/VfxConfig.luau:99 | Silent Fallback | borrows a reported sound; upload its own |
| BlockParry | client/Feedback/GuardFx.luau:231 | Verified | none |
| ChargeHum | shared/Config/Style.luau:187 | Silent Fallback | borrows a reported sound; upload its own |
| ClashBreak | client/Feedback/ClashFx.luau:210 | Silent Fallback | borrows a reported sound; upload its own |
| ClashLock | client/Feedback/ClashFx.luau:259 | Silent Fallback | borrows a reported sound; upload its own |
| ClashSpark | client/Feedback/ClashFx.luau:70 | Silent Fallback | borrows a reported sound; upload its own |
| CrowdCheer | client/Duel/EmoteFx.luau:108, client/World/CrowdFx.luau:308 | Silent Fallback | borrows a reported sound; upload its own |
| CrowdRoar | client/Duel/DuelFx.luau:52, client/World/CrowdFx.luau:338, client/World/CrowdFx.luau:345 | Silent Fallback | borrows a reported sound; upload its own |
| DashBurst | client/Animation/AnimationConfig.luau:69, client/Settings/SettingsPanel.luau:49, client/Vfx/ClassFx.luau:667 +5 | Silent Fallback | borrows a reported sound; upload its own |
| DawnAwaken | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnCast | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnDash | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnFinish | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnHeavy | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnHit | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnIdle | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnImpact | client/Vfx/UltModeFx.luau:465, client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnLand | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnRush | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnSwing | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DawnUlt | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| DistantThunder | client/World/MicroWeather.luau:121 | Silent Fallback | borrows a reported sound; upload its own |
| DiveWind | client/Vfx/SkyDropFx.luau:282, client/Vfx/SkyDropFx.luau:329, client/Vfx/SkyDropFx.luau:410 | Verified | none |
| DuelBell | client/Hud/DuelHud.luau:582 | Silent Fallback | borrows a reported sound; upload its own |
| DuelIntro | client/Hud/DuelHud.luau:579 | Silent Fallback | borrows a reported sound; upload its own |
| EvolvedFireCast | client/Vfx/InfernoVfx.luau:972 | Silent Fallback | borrows a reported sound; upload its own |
| EvolvedFireImpact | client/Vfx/InfernoVfx.luau:974 | Silent Fallback | borrows a reported sound; upload its own |
| EvolvedRoarCast | client/Vfx/InfernoVfx.luau:1143 | Silent Fallback | borrows a reported sound; upload its own |
| EvolvedRoarImpact | client/Vfx/InfernoVfx.luau:1144 | Silent Fallback | borrows a reported sound; upload its own |
| EvolvedRushCast | client/Vfx/InfernoVfx.luau:1068 | Silent Fallback | borrows a reported sound; upload its own |
| FireBreath | shared/Config/Style.luau:171 | Verified | none |
| FireCast | client/Animation/AnimationConfig.luau:74, client/Audio/ClassVoice.luau:58, client/Vfx/VfxConfig.luau:157 +5 | Silent Fallback | borrows a reported sound; upload its own |
| FireImpact | client/Vfx/VfxConfig.luau:158, client/Vfx/VfxConfig.luau:180, shared/Config/Style.luau:169 | Silent Fallback | borrows a reported sound; upload its own |
| Footstep | client/Audio/Footsteps.luau:84 | Verified | none |
| GuardBreak | client/Animation/ClipFamilies.luau:304, client/Feedback/GuardFx.luau:237 | Silent Fallback | borrows a reported sound; upload its own |
| GuardRaise | client/Feedback/GuardFx.luau:209 | Silent Fallback | borrows a reported sound; upload its own |
| HaloHum | client/Vfx/UltModeFx.luau:54 | Verified | none |
| HitConfirm | client/Animation/AnimationConfig.luau:85, client/Animation/AnimationConfig.luau:86, client/Settings/SettingsPanel.luau:49 +5 | Silent Fallback | borrows a reported sound; upload its own |
| HitConfirmHeavy | client/Vfx/ClassFx.luau:731, client/Vfx/VfxConfig.luau:88, shared/Config/Style.luau:175 | Silent Fallback | borrows a reported sound; upload its own |
| HubBell | client/World/HubLife.luau:220 | Silent Fallback | borrows a reported sound; upload its own |
| HubGong | client/World/HubLife.luau:220 | Silent Fallback | borrows a reported sound; upload its own |
| HubSnore | client/World/HubLife.luau:389 | Silent Fallback | borrows a reported sound; upload its own |
| HubWings | client/World/HubLife.luau:280 | Silent Fallback | borrows a reported sound; upload its own |
| IdleVoice | client/Vfx/IdleFx.luau:234 | Silent Fallback | borrows a reported sound; upload its own |
| ImpactBass | client/Feedback/ClashFx.luau:212, client/Vfx/UltModeFx.luau:399, client/Vfx/VfxConfig.luau:201 | Silent Fallback | borrows a reported sound; upload its own |
| JumpBurst | client/LocalFighter.luau:100 | Silent Fallback | borrows a reported sound; upload its own |
| KoImpact | client/Duel/EdgeFx.luau:167, client/Feedback/KoFx.luau:52 | Silent Fallback | borrows a reported sound; upload its own |
| LandingRumble | client/Vfx/ShockwaveFx.luau:167 | Silent Fallback | borrows a reported sound; upload its own |
| LandingRush | client/Audio/PathAudio.luau:104 | Silent Fallback | borrows a reported sound; upload its own |
| LandingStrike | client/Animation/AnimationConfig.luau:73, client/Animation/ClassClips.luau:1268, client/Animation/ClassClips.luau:1288 +8 | Silent Fallback | borrows a reported sound; upload its own |
| LanternClang | client/World/FoliageSway.luau:290 | Silent Fallback | borrows a reported sound; upload its own |
| LevelUp | client/Hud/LevelToast.luau:88, client/Vfx/LevelFx.luau:45 | Silent Fallback | borrows a reported sound; upload its own |
| LowHealthCue | client/Audio/MusicDirector.luau:58, client/Audio/MusicDirector.luau:60 | Silent Fallback | borrows a reported sound; upload its own |
| MeleeWhoosh1 | client/Animation/AnimationConfig.luau:64, client/Vfx/VfxConfig.luau:57, shared/Config/Style.luau:158 | Silent Fallback | borrows a reported sound; upload its own |
| MeleeWhoosh2 | client/Animation/AnimationConfig.luau:65, client/Vfx/VfxConfig.luau:67, shared/Config/Style.luau:159 | Silent Fallback | borrows a reported sound; upload its own |
| MeleeWhoosh3 | client/Animation/AnimationConfig.luau:66, client/Vfx/VfxConfig.luau:77, shared/Config/Style.luau:160 | Silent Fallback | borrows a reported sound; upload its own |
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
| RimeIdle | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RimeImpact | client/Vfx/UltModeFx.luau:448, client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RimeLand | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RimeRush | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RimeSwing | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RimeUlt | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| RingOutWind | client/Duel/EdgeFx.luau:170, client/World/RingOutFx.luau:64 | Silent Fallback | borrows a reported sound; upload its own |
| RoarCast | client/Animation/AnimationConfig.luau:84, client/Audio/ClassVoice.luau:58, shared/Config/Style.luau:165 | Silent Fallback | borrows a reported sound; upload its own |
| RushCast | client/Animation/AnimationConfig.luau:82, client/Audio/ClassVoice.luau:58, client/Vfx/SwapFx.luau:324 +1 | Silent Fallback | borrows a reported sound; upload its own |
| ShockBrace | client/Animation/ClipFamilies.luau:621, client/Animation/ProceduralAnimator.luau:815, client/Animation/ProceduralAnimator.luau:834 +1 | Verified | none |
| SkyDropImpact | client/Vfx/DropBlastFx.luau:432, client/Vfx/SkyDropFx.luau:475, client/Vfx/UltModeFx.luau:398 | Verified | none |
| SlideScrape | client/Vfx/SlideFx.luau:196 | Silent Fallback | borrows a reported sound; upload its own |
| SprintStep | client/Audio/Footsteps.luau:84 | Verified | none |
| StaggerHeavy | client/Vfx/VfxConfig.luau:145 | Silent Fallback | borrows a reported sound; upload its own |
| StaggerLight | client/Vfx/VfxConfig.luau:135 | Silent Fallback | borrows a reported sound; upload its own |
| SteamHiss | client/Vfx/VfxConfig.luau:123 | Silent Fallback | borrows a reported sound; upload its own |
| TideChime | client/World/WayFx.luau:199 | Silent Fallback | borrows a reported sound; upload its own |
| UiClick | client/Hud/DuelHud.luau:406, client/Hud/HubHud.luau:137, client/Hud/LayoutEditor.luau:103 +16 | Silent Fallback | borrows a reported sound; upload its own |
| UiConfirm | client/Hud/DuelHud.luau:380, client/Hud/DuelHud.luau:394, client/Hud/HubHud.luau:104 +11 | Silent Fallback | borrows a reported sound; upload its own |
| UiDenied | client/CombatActions.luau:629, client/CombatActions.luau:649, client/Hud/Hud.luau:192 +8 | Silent Fallback | borrows a reported sound; upload its own |
| UiDiscover | client/Hud/HubHud.luau:224, client/Hud/Hud.luau:148, client/Hud/Hud.luau:175 | Silent Fallback | borrows a reported sound; upload its own |
| UiHover | client/Menu/ClassPicker.luau:251, client/Menu/StartMenuController.luau:521, client/Menu/StartMenuController.luau:633 | Silent Fallback | borrows a reported sound; upload its own |
| UiToggle | client/Hud/Hud.luau:528, client/Hud/Panel.luau:127, client/Hud/PhotoMode.luau:232 +2 | Silent Fallback | borrows a reported sound; upload its own |
| UltBeat | client/Vfx/UltModeFx.luau:322 | Silent Fallback | borrows a reported sound; upload its own |
| UltChime | client/Vfx/UltModeFx.luau:330 | Silent Fallback | borrows a reported sound; upload its own |
| UltDive | client/Vfx/UltModeFx.luau:375 | Silent Fallback | borrows a reported sound; upload its own |
| UltFlight | client/Vfx/UltModeFx.luau:54 | Silent Fallback | borrows a reported sound; upload its own |
| UltRumble | client/Vfx/UltPresentation.luau:332 | Verified | none |
| UltSignal | client/Vfx/UltModeFx.luau:54 | Silent Fallback | borrows a reported sound; upload its own |
| UltSkate | client/Vfx/UltModeFx.luau:54 | Silent Fallback | borrows a reported sound; upload its own |
| VoltAwaken | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltCast | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltDash | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltFinish | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltHeavy | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltHit | client/Vfx/UltModeFx.luau:422, client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltIdle | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltImpact | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltLand | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltRush | client/Vfx/UltModeFx.luau:414, client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltSwing | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| VoltUlt | client/Audio/ClassVoice.luau:1 | Silent Fallback | borrows a reported sound; upload its own |
| WayHum | client/World/WayFx.luau:99 | Silent Fallback | borrows a reported sound; upload its own |
| WorldAirJump | client/World/DoubleJumpController.luau:109 | Silent Fallback | borrows a reported sound; upload its own |
| WorldBigSplash | client/World/WaterFx.luau:53, client/World/WaterFx.luau:82 | Silent Fallback | borrows a reported sound; upload its own |
| WorldCrack | client/World/InteractFx.luau:241, client/World/InteractFx.luau:255 | Silent Fallback | borrows a reported sound; upload its own |
| WorldFlare | client/World/InteractFx.luau:513, shared/Config/Style.luau:188 | Silent Fallback | borrows a reported sound; upload its own |
| WorldGround | client/World/ReactiveEnvironmentClient.luau:145 | Silent Fallback | borrows a reported sound; upload its own |
| WorldKnock | client/World/InteractFx.luau:199, client/World/InteractFx.luau:241, client/World/InteractFx.luau:295 | Silent Fallback | borrows a reported sound; upload its own |
| WorldLaunch | client/World/ReactiveEnvironmentClient.luau:193, client/World/RingOutFx.luau:71 | Silent Fallback | borrows a reported sound; upload its own |
| WorldReform | client/World/InteractFx.luau:222 | Silent Fallback | borrows a reported sound; upload its own |
| WorldSeal | client/World/InteractFx.luau:464 | Silent Fallback | borrows a reported sound; upload its own |
| WorldShatter | client/World/InteractFx.luau:199 | Silent Fallback | borrows a reported sound; upload its own |
| WorldShrine | client/World/HubLife.luau:386, client/World/InteractFx.luau:414, client/World/InteractFx.luau:542 | Silent Fallback | borrows a reported sound; upload its own |
| WorldSplash | client/World/WaterFx.luau:69 | Silent Fallback | borrows a reported sound; upload its own |
| WorldTreasure | client/Feedback/FlourishFx.luau:73, client/World/HubLife.luau:374, client/World/TreasureFx.luau:102 | Silent Fallback | borrows a reported sound; upload its own |
| ZoneDeep | client/Audio/ZoneStinger.luau:41, client/Audio/ZoneStinger.luau:42, client/Audio/ZoneStinger.luau:43 | Silent Fallback | borrows a reported sound; upload its own |
| ZoneEmber | client/Audio/ZoneStinger.luau:38, client/Audio/ZoneStinger.luau:39 | Silent Fallback | borrows a reported sound; upload its own |
| ZoneFrost | client/Audio/ZoneStinger.luau:40 | Silent Fallback | borrows a reported sound; upload its own |
| ZoneGlass | client/Audio/ZoneStinger.luau:47 | Silent Fallback | borrows a reported sound; upload its own |
| ZoneHigh | client/Audio/ZoneStinger.luau:44, client/Audio/ZoneStinger.luau:45, client/Audio/ZoneStinger.luau:46 | Silent Fallback | borrows a reported sound; upload its own |
| ZoneWarm | client/Audio/ZoneStinger.luau:32, client/Audio/ZoneStinger.luau:33, client/Audio/ZoneStinger.luau:34 +1 | Silent Fallback | borrows a reported sound; upload its own |
| ZoneWater | client/Audio/ZoneStinger.luau:36, client/Audio/ZoneStinger.luau:37 | Silent Fallback | borrows a reported sound; upload its own |
