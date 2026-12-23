# Ult presentation, classes and animation library (PROVISIONAL)

Presentation-only layer. The server stays authoritative; none of this is a confirmed design decision
(DECISIONS.md status: PROVISIONAL).

> **Consolidation note.** After the Phase 2 / PR #31 merge ([CONSOLIDATION.md](CONSOLIDATION.md)) the server
> sections below that name `UltService`, `MeleeService`, `DummyService`, `RequestUltCast`, `SpawnDummy`,
> `HitConfirm`, `ShockHit`, `RequestSkyDrop` and `DropBlast` describe the quarantined Developer 2 runtime
> (removed on 2026-12-21; the originals are in the history of `feat/hud-autostart`). The live equivalents: the Awakening is `Combat.awaken` (which publishes the
> presentation attributes through `UltBroadcast`), hits are `CombatHappened` events, the sky-drop remotes are
> `SkyDropRequest` and `DropBlastRequest`. The client presentation described here is still current.

## Server contract (what the server should publish)

Character attributes, set when an ult fires. Other clients play the presentation from them:

| Attribute | Type | Meaning |
|---|---|---|
| `UltCastSeq` | number | Incremented per cast; the change triggers the effect |
| `UltWeight` | `"Light"` / `"Heavy"` | Missing is treated as Heavy |
| `CasterLevel` | number | Missing is treated as level 1 |
| `ClassId` | string | Key of `src/shared/Config/Classes.luau`; missing is `InfernoBrawler` |

Player attributes the client reads: `PlayerLevel`, `ClassId`, `ComboStyle` (an unlocked id from
`Config/Unlocks.luau`), `UltPalette`. The local player's own cast plays immediately; the server echo within
2 s is ignored. Nothing here sends a remote or decides damage.

## Level tiers (`src/shared/UltRules.luau`)

| Caster level | Tier | Effect |
|---|---|---|
| 1-99 | Local | Aura, ground ring, light shockwave, micro-tint near the caster |
| 100-249 | Sky | The air and horizon take the class's colour. The light on the ground is not touched |
| 250+ (Heavy only) | Domain | The whole sky is the class's and its weather falls; everyone inside the radius sees it |

Light ults never open a Domain (they cap at Sky at reduced strength). Cooldown, charge, shake and radius
numbers live in `UltRules`; tests in `tests/UltRules.spec.luau` pin the behaviour.

## One ult per class (supersedes "blood-red sky" and the crimson overlay for everybody, below)

Every class has the same timing (release 3.4 s, cutscene 9 s, beam stops at 10 s) and nothing else in common:

| Class | Colours | Clip and camera | What appears | Sky (Domain) | Awakened form |
|---|---|---|---|---|---|
| Inferno Brawler | crimson, gold | the one-fist slam (unchanged) | fire column over a lava bed | ember red, embers rise | armour, scales, one wing |
| Volt Herald | cyan, violet | two jolts, both fists up, struck, hangs in the air and points one finger down | a ring of cloud, strikes walking round it | violet storm, lightning | rods and circling shards |
| Rime Warden | ice blue, indigo | bows folded, opens slowly, closes one hand, lifts the winter out of the lake; the lens is long and never shakes | crowns of ice bursting outward, a pale curtain | indigo night, slow snow | crown, plates and panes of ice |
| Dawn Templar | gold, white | a vigil on one knee, the blade raised, two horizons cut; seen from far behind, then from the front | a sun disc and pillars of light round the ring | high gold, light motes | halo and standing blades |

Tidal Vanguard has a palette, a show and a form in the same places, but it is not on the playable roster (`Config/Classes`
gives it no `order`), so nobody can pick it. Code: `Animation/ClassMoves` (clips), `Vfx/UltCameras`, `Vfx/UltShows`,
`Vfx/AwakenedForms`, `Vfx/DomainModel` (skies), `Audio/ClassVoice` (eleven cues for each of the three newer classes, all from sounds
already reported). `tests/UltShow.spec` and `tests/ClassLook.spec` hold them apart.

**A sky never hides the fight.** `DomainModel.readable` is the last step before Lighting is written: whatever the class, the
level, the biome and the weather, colours on the ground keep their contrast and the lighting guide's bounds hold
(`tests/DomainModel.spec`). The Infernal Roar no longer washes the screen: it is a cone of ember arcs and heat shimmer.

## Code map

- `src/client/Animation/` PoseBuilder (spec to pose), ClipLibrary (base clips), ClipFamilies (50+ variants by
  health tier, style, class; shock, ult and defense clips), ProceduralAnimator (runtime).
- `src/client/Vfx/` CameraFxModel (pure) + CameraFx, DomainModel (pure) + DomainEnvironment,
  UltPresentation, InfernoVfx (`playImpactKick`).
- `src/shared/` UltRules, ShockReaction, Loadout, Config/Classes, Config/Unlocks.

## Studio checks a human must run

Hand clearance in idle, punch camera twist per arm, menu shake when another player casts, Sky and Domain
look and exact restore (also on caster death), shock reactions at low vs high level, HUD ult card cooldown.
No Roblox asset IDs were added: new sound slots `ImpactBass` and `UltRumble` are empty until uploaded.

## Level source (one rule everywhere)

`src/shared/PlayerLevel.luau`: the `PlayerLevel` attribute, then `Level`, then 1; floored and clamped to
1..250. HUD, nametags, ult presentation, `UltRules` and the debug tools all read it. Setting only `Level`
used to leave the ult at level 1 (a micro tint), which is why a test with `Level = 250` showed no red sky.

## Server publishing

`src/server/UltBroadcast.luau` `publish(player, weight?)` writes `CasterLevel`, `ClassId`, `UltWeight`, then
`UltCastSeq` on the character. The future ult runtime calls it after validating the cast. Today only the
Studio hook does: from the server Command Bar,
`game.ServerStorage.CombatDebug:Invoke("ult", "<PlayerName>", "Heavy")` and
`game.ServerStorage.CombatDebug:Invoke("level", "<PlayerName>", 250)`.

## Studio debug (client, Studio only)

`src/client/Dev/StudioDebug.luau` (parser: `StudioDebugModel.luau`). Inert when `RunService:IsStudio()` is
false. Pick a layout in the start menu first so the HUD is running.

| Command | Effect |
|---|---|
| `/lvl N`, `/level N` | PlayerLevel and Level on Player and Character (clamped 1..250), HUD card refresh |
| `/cd`, `/nocd` | Every cooldown to 0, ult charge 100% |
| `/ult` | Fire the ult now at the current level, ignoring charge and cooldown |
| `/domain` | Level 250, cooldowns reset, ult fired |
| `/class <name>` | Switch class (names or unique prefixes), stance, ability/ult names, HEAVY/LIGHT tag |
| `/clearance X` | `AnimClearance` 0..1 on the character, live |

Hotkeys: hold Right Shift and press 1 (Lv1), 2 (Lv100), 3 (Lv250), 4 (/cd), 5 (/ult), 6 (/domain).
These act on your own client only; other players see a cast only through `UltBroadcast`.

## Server-authoritative ults (UltService)

Remotes (Net/Contract.luau; a shared-interface change, so both developers should see it in the PR):

| Remote | Direction | Payload |
|---|---|---|
| `RequestUltCast` | client to server | `{ seq }` only: class, weight, level, charge and cooldown are all server data |
| `ShockHit` | server to the victim | `{ kind, seconds, vx, vy, vz }`; the client clamps the velocity again |
| `StudioDebugRequest` | client to server | Studio only; no handler is registered on live servers |

`src/server/UltService.luau`: validates (alive, not stunned, `UltState` charge >= 75 and cooldown), publishes
through `UltBroadcast`, tracks Sky/Domain casts in `DomainRegistry` (ended by timer, caster death, character
removal or leaving; `UltDomainActive` flips to false so clients drop the sky), and resolves the shockwave
with `ShockWave` + `ShockReaction`. Low levels slide (pushed, clamped to 70 studs/s horizontal and 14 up),
mid levels brace, high levels resist or walk through. The victim's client applies the push, because it owns
its character's physics. The ShockKind/ShockSeq attributes on the victim's character replicate to everyone, but
other players' rigs are not run through the procedural animator, so observers see the victim's real physical
slide and not the planted-foot pose.

`shortcut`: no server event grants ult charge yet, so each life starts at `UltState.STARTING_METER = 100` and the
cooldown is the live limiter. Call `UltService.grantCharge` from combat and set that constant to 0 later.
The HUD ult cooldown ignores CDR so the HUD and the server agree.

## Level-gated servers

`Config/ServerTiers.luau` brackets: Novice 1-99, Sky 100-249, Domain 250+. `ServerGate` (pure) decides;
`ServerGateService` enforces. Plug the published Roblox PlaceIds into `placeId` in that config (all 0 now).

| Situation | Behaviour |
|---|---|
| Live, tier known (PlaceId matches), player outside the bracket | `TeleportAsync` to the right tier's place; `Kick(reason)` if that tier has no placeId or the teleport fails |
| Live, PlaceId matches no tier (all placeIds 0) | Gate OFF, one `[ServerGate]` line, nobody touched |
| Studio | Never kicks or teleports. Default tier Novice; the `ServerTier` workspace attribute or `/servertier` changes it. One `[ServerGate] Studio: would move ...` line per change of verdict |

The tier is published as workspace attributes `ServerTier` and `ServerTierName` and shown on the profile card.

## Melee pipeline (server-authoritative; PROVISIONAL numbers)

Root cause of "attacks don't hit": the HUD swing was purely cosmetic. It sent nothing, the server had no
`ActionRequest` handler (requests were validated, then dropped as `Unhandled`), no hit test, no damage and
no training dummies (the DUMMY button fired a `SpawnDummy` remote that was never declared).

Now:

| Step | Where |
|---|---|
| Swing: HUD plays the clip at once and sends `ActionRequest { action = "LightAttack", seq }` | `HudLayoutController` |
| Combo stage from the SERVER clock (`MeleeRules.nextStage`), `Attacking` state via `Combat.startAction` | `server/MeleeService` |
| At the stage's impact delay (0.13-0.2 s) the hit test runs from the attacker's current server position and look: reach + 1.8 stud slack, 80 degree half-cone, 6 stud height, nearest 1 target (stage 4: up to 3) | `shared/MeleeRules.pickTargets` |
| Damage: players via `Combat.damage` + `Combat.stun` flinch; dummies via `DummyService` (own `Fighter`, resets 2.2 s after death); attacker earns ult charge | `MeleeService`, `DummyService` |
| `HitConfirm` to every client: impact VFX, flash, damage number, ground crack on finisher/kill; attacker gets hit-stop + camera (finisher: FOV pinch + roll + afterimage trail); victim flinches and applies the clamped push | `client/Vfx/HitFeedback` |

Stage damage 5 / 6 / 8 / 14, reach 5.5 / 5.8 / 6.2 / 7. Spawn-drop and landing invulnerability
(`Combat.setInvulnerable`, attribute `Invulnerable`) block damage and stun.

Debugging without spam: in Studio each player gets a `MeleeLastResult` attribute ("hit stage 2: TrainingDummy
-6", "miss: nearest target 12.4 studs, reach 8.5, facing matters", "dropped: cannot attack right now
(Stunned)"). One `[Melee] first swing registered` line prints per player. Unit tests: `tests/Melee.spec.luau`.

New remotes (Contract change, needs both developers' eyes): `SpawnDummy` (C to S, empty payload),
`RequestSkyDrop` (C to S, empty payload), `DropBlast` (C to S, empty payload; the server reads the drop itself), `HitConfirm` (S to C, broadcast).

## Shockwave timing and foot-plant (Level 250 Inferno Awakening)

- The server no longer fires `ShockHit` at cast time. Each victim reacts at `UltRules.shockDelay(weight,
  distance)` = beam release (0.7 s Heavy / 0.25 s Light, the same `chargeSeconds` the client charge stage
  uses) + distance / 140 studs/s, so the brace lands with the visible detonation.
- The caster gets a reaction too, from `ShockReaction.choose(level, level, weight)` with no push.
- Per-victim attributes replicate to everyone: `ShockKind`, `ShockSeq`, `ShockSeconds`, `ShockDirX/Z`.
  `ShockFx` (all clients) poses OTHER players' rigs with the matching clip through `RemotePoser` (the local
  animator only drives your own character) and sprays heel dust, sparks and, for WalkThrough, a billowing
  aura dragged back by the wind. Your own pose comes from `ShockHit` -> `ProceduralAnimator.playShock`.
- Kinds: Slide (low levels: pushed 10-36 studs, leaning into the wave), Brace (planted wide, forearms
  crossed over the face), Resist (distinct clip: one fist guarding, chest set into the wind), WalkThrough
  (Lv250+ strides through). While Slide/Brace/Resist run, the local WalkSpeed is cut to 3 / 4 / 7 (11 for
  WalkThrough) and restored afterwards, so inertia cannot carry the feet out of the pose.

## Sky-drop spawn (PROVISIONAL)

Server: `SpawnDropService`. The first drop starts when the menu's PLAY sends `RequestSkyDrop`; every
respawn drops by itself (kill switch: `workspace` attribute `SkyDropEnabled = false`).

- Height: 160 studs (max 180) above the spawn point; an upward raycast finds ceilings: the drop is shortened
  to clearance - 8, and skipped under 30 studs (indoor spawns just play the landing flourish).
- Dive: attributes `SpawnDropState = "Diving"`, `SpawnDropSeq`, `SpawnDropHeight` replicate to all. The
  local client caps the fall at 80 studs/s (~2 s dive), pulls the FOV back up to +14 degrees with speed, shows
  speed lines, plays `SkyDive`; everyone sees aura ribbons on hands and feet, wind streaks, afterimages.
- Landing: the server raycasts down every 0.05 s; root <= 4.4 studs above ground flips the state to
  `"Landed"`. Safety: after 9 s the character is snapped to the ground (or back to spawn if none) and lands
  anyway. Invulnerable for the whole dive (10 s) and 1.8 s after landing. There is no fall damage.
- Landing: `SuperheroLanding` clip (one knee, fist planted), WalkSpeed 0 for 0.8 s then CombatIdle. Ring,
  debris (max 10 chunks, 2.2 s), sparks, scorch + cracks, camera thump.
- Aura by level: Lv1-99 sleek burst; Lv100-249 + second ring and an ember vortex; Lv250+ + light pillar,
  sky-flash (ColorCorrection, only if the camera is within 260 studs) and a wide ground fissure.

## Extra flair

- `IdleAura`: passive aura by level (wisps / rising embers / embers + two spinning rings + pressure shimmer).
- `Afterimage`: ghost trails on dashes, the connecting MeleeHit4 and the sky dive (budget 80 live parts).
- `GroundFx`: scorch + glowing cracks on MeleeHit4, kills, the Awakening detonation and every slam (max 8
  sets, each fades and is destroyed).

## Phase 2.6 showcase: Inferno Brawler (Developer 1's names and slots, PROVISIONAL presentation)

Names and the 4-slot layout are unchanged: Ignition Fist, Crimson Rush, Infernal Roar, Inferno Awakening.
"Showcase" mode = Lv 250+ or awakened (`AbilityRules.isShowcase`). All presentation is in
`client/Vfx/InfernoMoves`, `InfernoAscension`, `AwakeningCutscene`, `LightningFx`; the rules are in
`shared/AbilityRules`, resolved by `server/MeleeService` (same pipeline as the M1-M4 combo).

| Move | Presentation | Server |
|---|---|---|
| Ignition Fist | NO projectile. Flames gather tightly round the whole attacking arm, hips drive the punch, the radial eruption (flat flame ring + ember sphere + flash) plays ONLY on `HitConfirm` contact. Showcase: ember arcs off both arms and shoulders, gold-rimmed eruption with golden bolts | cone 6.5 studs / 60 deg, 16 dmg, knockback |
| Crimson Rush | low prep, flames build BEHIND, a clamped forward push (88 studs/s for 0.3 s), a directional ribbon trail + afterimages, shoulder-first end pose with a concentrated burst. Showcase: jagged golden lightning through the trail and burst | cone 7 / 55 deg at the end of the lunge, 14 dmg |
| Infernal Roar | cheek and mouth embers, the camera creeps in (-8 FOV), a telegraphed cone, then a 0.75 s layered torrent (white-hot core, orange body, crimson/smoke sheath) from the mouth, camera snap-back. Showcase: wider, faster, golden sparks and bolts | cone 24 studs / 32 deg, 9 dmg; victims are put into Brace or Slide by THEIR level (ShockReaction, light force) |
| MeleeHit4 | on confirmed contact: spiral of embers winding up and a short spark pillar (Crimson Lotus homage), wing flare; showcase: bigger, plus a scorch | unchanged |

Server cooldown floors (live servers only, below the HUD's cooldowns): 2.4 / 2.9 / 3.8 s. Studio skips them so `/cd`
testing is never refused. `AbilitySlot`/`AbilitySeq` on the caster's character let every client play the same
wind-up.

### Inferno Awakening
- **Cutscene** (`AwakeningCutscene`, local player, 2.0 s): 0-0.7 s low swoop round the crouched one-fist
  ground slam (`AwakeningSlam` clip, head down); at 0.7 s the beam releases (UltPresentation), Inferno Ascension
  lights, the head snaps up; 0.7-1.5 s the camera drops back and rises with a FOV spike and shake; 1.5-2.0 s
  it blends into the normal camera. One cleanup restores camera type, subject, FOV and walk speed on death,
  character loss, any error, or after a hard 2.6 s limit.
- **Beam:** 900 studs at Lv 250+ (Domain tier), with golden-yellow lightning columns crackling up it for as
  long as it burns; ground fissure at the release; the crimson Domain sky is the existing DomainEnvironment.
- **Inferno Ascension overlay** (`InfernoAscension`, every client, `UltRules.AWAKENED_SECONDS` = 15): half-scaled
  crimson left arm and leg (armour sleeve, layered scale plates with glowing edges, claws), left-cheek scale
  mark, glowing crimson eyes with sparks, one tattered wing (three struts, three ragged membranes, flames at
  the tips) that breathes and flares on dash / jump / MeleeHit4, and a scarf ember trail while sprinting or
  dashing. Observers see it through the `AwakenedUntil` attribute (server clock). Ends on timer, death,
  character removal or `clearAll`.
- **"Eat the fire":** blocking a hit while awakened plays an inward gold/crimson flame-absorb pulse (guarded
  hits also barely push and do not flinch). Presentation only; no gameplay effect yet.
- **Heavier imbuement while awakened:** burning fists on swings, flame ribbons on dashes, a flame ring on
  jumps.

### Emotes (Studio)
`/emote ignite` (or Right Shift + 7): arms wide, fists smacked together, spiralling fire and golden sparks,
a subtle camera nod. `/emote roar` (Right Shift + 8): chest-out flex with the wing, aura and lightning flaring.

### Level 250 idle aura rings
The two flat cylinder discs are gone. Each ring is now an outline: a hidden anchor welded to the root with 18
attachments and 18 slim translucent Beams (0.07 studs, 62% transparent) forming a polygon of radius 3.3 (shoulders,
tilted 13 deg) and 3.8 (feet, tilted -9 deg), wider than the body, drifting and bobbing gently, with rising
ember wisps. The pressure shimmer is outline-only (no fill, 85-94% transparent). The head, face and outfit are
never covered.

### Awakening timeline (supersedes the 2 s cutscene and 15 s numbers above)
Seconds from the cast (`UltRules`): charge/release 3.4 (`chargeSeconds("Heavy")`), cutscene 9.0
(`CUTSCENE_SECONDS`), beam stops 10.0 (`BEAM_STOP_SECONDS`, fade 0.5 s), Awakening and Domain sky 20
(`AWAKENED_SECONDS`) plus the sky's 5 s dissolve. The awakened form ignites at 3.4, on every screen, and ends at 20. The server's shockwave
is delayed by the same 3.4 s, so victims brace when the beam releases.
