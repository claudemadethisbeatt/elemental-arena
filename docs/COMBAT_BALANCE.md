# Combat balance reference

Status: **Provisional.** A lookup page for the numbers that decide combat in the Inferno Brawler's kit. It decides
nothing, and nobody has playtested any of it. Analysis and open questions: [COMBAT_DESIGN_REVIEW.md](COMBAT_DESIGN_REVIEW.md).

**Source of truth: the config files in `src/shared/Config/`** (`Combat`, `LightCombo`, `Abilities`, `Dash`, `Block`,
`Statuses`). If this page and a file disagree, the file wins; whoever changes a number updates this page in
the same pull request. Checked against the sprint branch `go/inferno-sprint` (config as of the Fist cancel and Roar 0.25 s commits).

Three kinds of number, kept apart:

- **Configured**: quoted from the file.
- **Studio**: measured in a Studio run. "Not measured" when nobody has.
- **Sim**: estimated by the paper simulation (real pure rules, a throwaway harness, open flat floor, perfect timing, no
  latency, no knockback). An estimate, never played. Limits are in the review, section 0.

Two rules were new in the sprint and are now in the config and code (Provisional, never played). Where a number was
estimated before they existed, the Sim column says so. (1) Ignition Fist may cancel the recovery of a light attack of stage 1 to 3
that connected (applied, not blocked), once, and only slot 1; never after a miss, a block or the stage 4 finisher. (2) Infernal
Roar cast is 0.25 s (it was 0.40 s). Crimson Rush keeps recovery 0.25 s and `lungeStuds` 12.

## Baseline and light attacks

| | Configured | Studio | Sim |
|---|---|---|---|
| Health (`Combat`) | 100 each life. Nothing heals: health only falls until the next life. | not measured | |
| Pace (`Movement`) | walk 20, sprint 29, guard 9 studs/s; 180 ms from walk to sprint (Roblox's default walk is 16) | not measured | the simulation below still assumes 16 |

Light attacks (`LightCombo`), one swing per stage. Hit moment = startup. Active is the rest of the swing.

| Stage | Damage | Startup / active / recovery (s) | Stun | Reach (studs) / half-angle | Status |
|---|---|---|---|---|---|
| 1 | 6 | 0.10 / 0.15 / 0.30 | none | 6.5 / 55° | |
| 2 | 6 | 0.10 / 0.15 / 0.30 | none | 6.5 / 55° | |
| 3 | 7 | 0.12 / 0.18 / 0.35 | none | 7 / 60° | |
| 4 | 10 | 0.16 / 0.24 / 0.60 | 0.5 s | 7.5 / 65° | Burning |

Also configured: next stage continues if pressed within 0.5 s of a swing's end; a press in the last 0.2 s of a swing is held
and starts when it ends; 0.4 s cooldown after the stage 4 recovery; up to 3 targets, nearest first; height tolerance 5 studs.

- **Studio:** light hit times within 0.05 s of plan. Four lights 0.4 s apart plus Burning left 65 of 100 health (S15-2: 29 + 6).
- **Sim:** pressed without gaps, hits land 0.10, 0.35, 0.62 and 0.96 s after the first press. A string repeats every 2.2 s
  (29 damage, up to 6 more from Burning), about 13 damage/s from lights plus 2/s Burning.

## Abilities (`Abilities`; loadout order = slots 1, 2, 3)

| | Ignition Fist (1) | Crimson Rush (2) | Infernal Roar (3) |
|---|---|---|---|
| Damage | 9 | 8 | 14 |
| Cast / recovery | 0.25 / 0.20 s (Phase 2.6; was 0.15) | 0.22 / 0.25 s | 0.25 / 0.35 s |
| Cooldown (runs from cast start) | 4 s | 8 s | 11 s |
| Reach / lane width | 6 / 5 studs, a Strike (Phase 2.6; was an 8-stud wave) | 4.5 after a 12-stud lunge / 5, a Strike | 24 / 9 studs |
| Wave speed, checks | none: lands at once | none: lands at once | 55/s, 3 checks |
| Stun | 0.3 s | 0.4 s | 0.5 s |
| Status | Burning | Burning | Burning |
| Other | cancels a connected light's recovery, once (Provisional) | lunges along the camera aim during the cast | knockback 6 studs over 0.3 s (none if blocked or killed) |
| Total if it lands (with 6 Burning) | 15 | 14 | 20 |
| Press to hit, by arithmetic | 0.25 s anywhere in reach | 0.22 s | 0.40 / 0.54 / 0.69 s at 0 to 8, 8 to 16 and 16 to 24 studs (0.55 / 0.69 / 0.84 s at the old 0.40 s cast) |
| **Studio** | Fist plus Burning left 85 of 100 (S15-1) | lunge delivered 9.1, 9.6, 8.7 of 12 (S15-3); cause unconfirmed; the 8 to 11 test window is a calibration | knockback delivered 5.6 to 5.8 of 6 (S15-4) |

Also configured: a lane hits fighters within width/2 + 1.5 studs (body radius) of its line and within 5 studs in height; each
check reads positions when its far end arrives; a stun cancels a cast and refunds no cooldown. Abilities start only from Idle
(`CombatState`); a light attack may start from Recovering after an ability or a dash (D-021).

## Movement and defence

| | Configured | Studio | Sim |
|---|---|---|---|
| Dash (`Dash`) | 22 studs in 320 ms (the last 70 ms stopping), then 120 ms recovery; cooldown 550 ms from start; from Idle or out of a charge; stops at fighters and walls, and on an edge it would pass by at most 7 studs; held to the slope it runs along; not invulnerable | not measured since it grew | |
| Slide (`Slide`) | in 720 ms, on level ground: 20 studs from a stand, 22 from a walk, 23 from a sprint, 30 to 32 out of a dash. It goes on at the speed brought in (24 studs a second at least), is pushed to 42 plus 0.28 of that within 80 ms (50 for a sprinter; a dash keeps its 76), then worn down to 18; downhill it gains up to 45 studs a second for each stud of fall per stud, uphill it loses as much, always between 8 and 76; bends up to 75° a second toward the direction held; cooldown 1150 ms from start; 12 stamina; from Idle on the ground, out of a dash, or out of a charge; left at any moment by a strike, guard, dash, ability or jump; not invulnerable. Slide after slide is no faster than sprinting (30 studs a second against 29) | not measured | not simulated |
| Landing strike (`Landing`) | a light attack within 280 ms of a hard landing (66 studs a second and 10.5 studs of fall: two jumps, not one): 10 damage and a 450 ms stun within 12 studs, 4.5 up or down, at most 6 fighters, 5 studs of push; a guard stops it, a parry turns it; 140 ms, then 360 ms recovery; cooldown 5 s; the same for every class and level | not measured | not simulated |
| Stamina (`Stamina`) | max 100; +30/s, starting 600 ms after the last use (1100 ms after running out); sprint 7/s; dash 14, and 7 more for each dash within 1300 ms of the last, so four in a row from full; a raised guard 3/s, a blocked blow 6 + 1.5 per point of damage | not measured | not simulated |
| Parry and guard break (`Block`) | a guard raised at most 180 ms before the blow takes nothing, refunds 18 stamina and stuns a melee attacker for 750 ms; a guard out of stamina breaks for 1100 ms | not measured | not simulated |
| Block (`Block`) | front arc ±80° (160°); damage ×0.25; stun and knockback ignored; Idle only; cooldown 0.6 s from press; the server drops it after 5 s even if the key is held | not measured | a permanent blocker lives about 3× longer (review, scenario 4) |
| Burning (`Statuses`) | 1 damage per 0.5 s for 3 s (6); a new hit refreshes it, never stacks; ignores block; a blocked hit that does not kill still applies it | S15-1: 6 observed | about 2 damage/s whatever the number of sources |

## Estimated by simulation (Sim; ±1 s, the search is a heuristic)

| Question | Before the two new rules | With the two new rules |
|---|---|---|
| Fastest kill of a passive victim | 4.5 to 4.6 s (lights only: 6.4 s) | about 4.0 s |
| Same, first 3 seconds, most damage | 70 | 76 |
| Fastest kill of a victim who blocks all the time | about 14 s (lights only: 17.7 s) | 11 to 14 s |
| Fastest kill of a runner who dashes away | about 6 to 7 s (lights only: never) | about 6 to 7.5 s |
| Longest stun chain (Roar, Rush, Fist) | 3 stuns, 1.18 s, 43 damage inside it, margins 8 to 10 ms | the same 3 stuns, 1.18 s, 49 damage |
| Three attackers on a passive victim | 1.1 to 2.0 s | 1.0 to 1.8 s |

The old design target of "roughly 10 s of kill pressure" ([DECISIONS.md](DECISIONS.md) D-022) is a target, not a criterion.
Against a passive victim the paper kit is faster than that; a victim who fights back or blocks is slower.



## The other three classes (`Config/ClassKits`, D-030, Provisional, never played)

Configured only: no Studio or Sim numbers exist. `tests/ClassBalance.spec` holds damage over time, burst and guard damage of
each class near the Inferno Brawler's; whether it feels even is for people to say. A quick class hits for less, a slow
one for more. Nothing here depends on a level.

| Light combo | Damage, 1 to 4 | Startup, s | Reach, studs |
|---|---|---|---|
| Inferno Brawler | 6 / 6 / 7 / 10 | 0.10 / 0.10 / 0.12 / 0.16 | 6.5 / 6.5 / 7 / 7.5 |
| Volt Herald | 5 / 5 / 5 / 9 | 0.08 / 0.08 / 0.09 / 0.14 | 6.2 / 6.2 / 6.6 / 7 |
| Rime Warden | 6 / 6 / 8 / 11 | 0.12 / 0.12 / 0.14 / 0.18 | 7.4 / 7.4 / 7.8 / 8.4 |
| Dawn Templar | 8 / 8 / 9 / 12 | 0.15 / 0.15 / 0.17 / 0.22 | 7.4 / 7.4 / 7.8 / 8.2 |

| Ability | Damage | Cast / recovery, s | Cooldown, s | Stun, s | Status |
|---|---|---|---|---|---|
| Volt 1 Arc Lash | 8 | 0.20 / 0.20 | 4 | 0.2 | Shocked |
| Volt 2 Skybolt Step | 7 | 0.20 / 0.28 | 7 | 0.3 | Shocked |
| Volt 3 Thunder Bell | 14 | 0.35 / 0.35 | 11 | 0.5 | Shocked |
| Rime 1 Frost Fang | 10 | 0.26 / 0.22 | 4.5 | 0.35 | Chilled |
| Rime 2 Glacial Lance | 13 | 0.30 / 0.30 | 7.5 | 0.25 | Chilled |
| Rime 3 Shatter Nova | 15 | 0.40 / 0.40 | 11.5 | 0.65 | Chilled |
| Dawn 1 Dawn Cleave | 11 | 0.30 / 0.25 | 5 | 0.3 | Dazzled |
| Dawn 2 Sun Charge | 10 | 0.26 / 0.30 | 8.5 | 0.45 | Dazzled |
| Dawn 3 Daybreak Pillar | 18 | 0.45 / 0.40 | 12 | 0.55 | Dazzled |

What Awakening makes of them. Damage, stun, cooldown and status stay those of the table above; each class makes its trades in
different slots, and none in the Brawler's:

| Awakened form | Reach x width, studs | Cast, s | What is new |
|---|---|---|---|
| Volt 1 Storm Lash | 22 x 4.5 | 0.20 | the longest whip |
| Volt 2 Thunderbolt Step | 5 x 6, after an 18-stud lunge | 0.24 | stuns through a guard |
| Volt 3 Cloudsplitter | 11 x 18 | 0.42 | throws 7.5 studs away |
| Rime 1 Winter's Jaw | 11 x 7 | 0.33 | reaches |
| Rime 2 Glacier Spear | 38 x 3.5 | 0.30 | pulls 6 studs in |
| Rime 3 Long Winter | 10 x 20 | 0.50 | stuns through a guard |
| Dawn 1 Horizon Cleave | 18 x 15 | 0.42 | stuns through a guard |
| Dawn 2 Noon Charge | 7 x 9 | 0.30 | pushes 8 studs |
| Dawn 3 First Light | 18 x 12 | 0.55 | pushes 6 studs |

## Charging, clashes and the awakened ways of moving (D-032, Provisional, never played)

| | Configured |
|---|---|
| Charge (`Energy`) | hold R: nothing for 350 ms, then 15 energy and 4 Awakening meter a second, 1.5 times that on home ground (`Homelands`, never in a duel); an empty meter takes 25 s, 17 s at home; ends by itself when both are full or after 30 s; a dash, strike, guard or cast leaves it at once; letting go, or a blow, costs 200 ms of recovery |
| Clash (`ClashRules`) | two dashes within 240 ms: 1.5 s, no damage, the loser thrown 9 studs. Two third abilities, Awakenings or awakened specials within 420 ms: up to 3 s, the loser takes 14 and is thrown 18 studs. At most 12 answers a second count; 14 ahead decides it, not before 1.2 s |
| Class change | out of combat for 6 s, not within 3 s of the last; 1.6 s held and untouchable, unable to act |

| Way of moving (`UltModes`), for the 11 s after the cutscene | Moves at | Special (the Awakening key) |
|---|---|---|
| Inferno, Thermal Flight | 46 studs/s in the air, 92 for 450 ms on a boost every 1.4 s, at most 34 studs up | Meteor Dive: 380 ms of warning, then 22 at the middle and 11 at the rim of 15 studs, 0.6 s stun, throws 15; every 5 s |
| Volt, Signal Takeover | 34 on foot | Tether: up to 48 studs to a fighter or a lantern; 7 to at most three within 13 studs; every 1.1 s |
| Rime, Black Ice | 44 on foot; the trail lasts 4 s and slows by 38 % | Shatter: 9 to whoever stands within 5 studs of the trail, 0.35 s stun; every 3.5 s |
| Dawn, Vanguard Aura | 28, 2.2 studs off the ground; every 2.4 s pushes 8 studs within 13 and turns shots back | Vesper: 10 within 19 studs, throws 14; every 4 s |

All four specials can be blocked. A stun ends a dive or a tether and drops a flier.

## Presses that wait (D-033, Provisional)

A dash, a strike, an ability or an Awakening pressed up to 140 ms before the fighter is free is kept on the client and sent in
the first frame it can be done. That held for cooldowns; it now holds for the end of a stun as well. The server still decides,
and nothing about the stun's length, the cooldown or the cost has changed.
