# Game direction

Status: **Proposed** (agent proposal for Developer 1 and Developer 2, 2026-12-19). Nothing here is a human decision, nothing
has been played in Studio, and no section authorizes work. Where it contradicts a Confirmed entry in
[DECISIONS.md](DECISIONS.md), the decision wins.

This document answers one question: what should the game become around the combat, and in what order, so that a
two-person team keeps combat quality ahead of content? It is deliberately short on numbers. Combat numbers live in
`src/shared/Config/` and are all Provisional or Temporary; they are quoted here only where an argument needs them.

**What it is based on.** The code on this branch (`src/server/Combat.luau`, `Elemental.luau`, `src/client/`,
`src/shared/Config/`), [GAME_DESIGN.md](GAME_DESIGN.md), [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md),
[DECISIONS.md](DECISIONS.md) (D-004, D-013, D-019, D-020, D-021, D-022, Q-02 to Q-04),
[TASKS.md](TASKS.md), [STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md), and Developer 2's arena specification
(`docs/ARENA_LAYOUT.md` on `dev2/arena-blockout`, PR 12) and HUD specification (`docs/HUD_SPEC.md` on
`dev2/combat-hud`), both read from their branches and not yet in this tree.

**Where the game stands.** One fighter (the Inferno Brawler, D-022), no style selection (Q-03), no match structure
(Q-02), no progression (Q-04), a HUD that shows health and combat state only, world feedback that nobody has seen, and
a whole kit whose numbers have never been played. That last fact shapes every recommendation below: the biggest risk
to quality is building more on an unplayed base.

---

## 1. Core gameplay loop

**Spawn, receive a style, engage, learn, be defeated or defeat, respawn, re-engage.**

| Step | Today | Direction (Proposed) |
|---|---|---|
| Spawn | Roblox picks a neutral spawn pad at random. The server creates a fresh fighter: full health, nothing cooling down, no status (section 10). | Keep it this simple until play shows a problem. |
| Style | Every player is an Inferno Brawler. Selection is Q-03, open. | Later: pick before or at respawn, never mid-life. One style per life keeps fights readable. |
| Engage | Approach, then trade. The Brawler's reach tops out at about 24 studs (Infernal Roar); most of its tools are under 8. | Fights should start within seconds of spawning, not after a long walk (section 9). |
| Exchange | Light combo, dash, block, three abilities. | This is the game. Everything else serves it. |
| Resolve | Health reaches zero. Health never regenerates (no regeneration code exists). | Keep no regeneration for now; revisit only if play shows damaged fighters have no useful way to disengage. |
| Learn | The HUD shows a "defeated" state and nothing more. The server already sends who hit whom and with which ability, but nothing shows it to the loser. | One line after defeat ("Defeated by X") is the cheapest teaching tool. Developer 2's HUD; no new contract needed for the melee and ability cases. Burning ticks carry no attacker today, so a Burning kill has no named killer (see below). |
| Respawn | Roblox's default respawn time; this repository never sets it. | Keep dead time short. Tune only after a playtest. |

**How it stays fun without constant rewards.** The loop's reward is the fight itself, so the fight has to deliver
three things without help from a progression system:

1. **A question the player can answer.** After each exchange the player should be able to say what happened: "I was
   in recovery", "I blocked, but I was still burning", "my Roar was on cooldown". That is what turns a loss into
   practice. It needs readable feedback and a defeat that explains itself, not rewards.
2. **A fast way back in.** The time between losing one fight and starting the next is the loop's biggest hidden cost.
   Respawn delay, walking distance from a pad to the next opponent and any lobby or round wait all add to it.
3. **Variety that comes from other players.** Each opponent's decisions change the fight. Content is not what
   makes the tenth fight different from the first.

**Two loop problems visible in the code, not in play.** First, no kill credit exists: `die()` in
`Combat.luau` records no attacker, and Burning damage is published with no `by`. Any scoreboard, recap or mode that
counts defeats needs this first, and it ties to the repeated-`die()` debt in
[AUDIT_REMEDIATION.md](AUDIT_REMEDIATION.md) section 6. Second, blocking a hit that does not kill still lets its
status through (the status step in `Elemental.landed` runs whenever the victim survives), so by the code a blocked
flame finisher still leaves Burning. That may be exactly right, but a player will read it as "block didn't work"
unless the game shows why. Not observed in play.

---

## 2. Game mode direction

All entries are Proposed. Q-02 (match structure) is still open and this section does not close it.

| Mode | Gameplay value | Population it needs | Balance implications | Technical complexity (this code) | Fit for two people |
|---|---|---|---|---|---|
| **Private practice** | Learn the kit, measure ranges, let developers judge feel with a fixed target | 1 | None; it is where numbers get examined | Low as a Studio-only setup, medium to high as a production feature (section 8) | Excellent |
| **Free-for-all battlegrounds** | The game's reference shape. Exercises 2 to 12 players, readability and re-engagement | Works at 2 (it is a duel with respawns), shines around 6 to 12 (D-013) | Third parties punish the winner (no regeneration); wide waves hit everyone in them; Steam cap of 8 matters; kill credit and spawn fairness matter | Lowest of any mode. Spawn, death and respawn already work. Needs kill credit before any scoring | Good |
| **1v1 duels** | The purest read of combat quality and balance. No third parties | Exactly 2 per match | Exposes opening advantage and ability matchups cleanly | Medium: a round controller, a reset between rounds (a new life is a new character, and the custom respawn flow is undecided in D-019), win attribution, a way to find an opponent | Good, after free-for-all |
| **2v2** | Team play, ally interactions | 4 minimum | Needs friendly-fire rules for waves, Steam clouds and knockback; two attackers can chain stuns (a stun can refresh); roles not yet defined | High: teams touch Hit, Block, Steam, spawns and the HUD | Poor for now |
| **Casual matchmaking** | Low-friction entry | A pool large enough to pair people quickly | Little | High if built (queues, teleports). Roblox's public server list already is the casual path | Do not build |
| **Competitive matchmaking** | Skill-banded play | Hundreds of concurrent players for healthy queues, plus a rating store | Needs mature balance and anti-cheat confidence | Very high, and needs persistence, which is explicitly not being built | No |
| **Limited-time modes** | Novelty | Any | Each variant multiplies what must be tested; time limits add pressure to play, not enjoyment | Cheap only if a mode is a data preset over existing rules; otherwise a treadmill | Not now |

**Recommended order (Proposed).**

1. **Practice**, as a Studio-only setup first (section 8). It costs almost nothing and makes every later playtest more
   informative.
2. **Free-for-all as the single mode** of the next milestone. A server where everyone fights and respawns is what the
   code already does. Add only what play proves necessary: kill credit, a defeat line, possibly a spawn selector.
3. **1v1 duels** among friends, once kill credit and a round reset exist. Its main use is judging balance and feel in
   isolation. Developer 2's compact arena (Config B) fits here, not in free-for-all.
4. **2v2** only after a second style exists and 1v1 is stable.
5. **Matchmaking, competitive play and limited-time modes** are not planned. Revisit only with a population that needs
   them and an explicit decision on persistence from the project lead.

---

## 3. Progression philosophy

**Persistence and monetization are explicitly not being built.** D-004 excludes progression, ranked play and
monetization from the early phases, Q-04 is open, and the roadmap places cosmetics and fair progression in Phase 9. This
section records principles so that a later decision has constraints to work within. It builds nothing.

**Principles (Proposed).**

- **No combat power is ever for sale, and none is earned.** A new player and a veteran use the same numbers. Mastery
  changes what a player knows and looks like, never how hard they hit.
- **No manipulative engagement.** No daily streaks, login rewards, random loot, expiring offers, fear-of-missing-out
  timers, or penalties for leaving a match.
- **Respect players' time.** A player should reach a fight within seconds, and nothing should require grinding to
  reach the game's best content.
- **Access to styles is not a progression gate.** With few styles this is easy: all available from the start, all
  balanced against each other. Unlocking styles would make the first hours about unlocks instead of fights.
- **Cosmetics never reduce readability.** A cosmetic may change colour, shape and trail, but not the size, duration,
  clarity or position of any telegraph, hit cue or status cue. Opponents must read every fighter the same way.

| Mechanism | Verdict | Notes |
|---|---|---|
| Style mastery (per-style challenges such as "land a four-hit combo", "block an Infernal Roar") | Best long-term objective, later | Rewards learning the style. Rewards are cosmetic or a title only. Needs persistence, so nothing now. A session summary (kills, defeats, abilities landed, damage blocked) is the persistence-free version and doubles as playtest evidence. |
| Cosmetics (flame colours, auras, trails, emotes) | Phase 9, cosmetic only | Subject to the readability rule above. Never sold as an advantage. |
| Achievements | Only for skill and exploration | "Block an Infernal Roar" yes; "defeat 1000 players" no. |
| Titles | Cheap social flair, later | Earned by mastery challenges, not by time spent. |
| Long-term objectives | Style mastery only | No dailies, weeklies or seasons. |
| Competitive ranks and ratings | Not planned | Needs population, persistence and trusted anti-cheat. Private duels among friends give the competitive feel with no rating. |

---

## 4. What makes players return because they enjoy it

In order of importance:

1. **The combat itself.** A player returns because they believe the next fight will go better if they play better, and
   because the fight feels good while it happens: input answered at once, hits that read, a combo that flows.
2. **Losses that feel fair and teach something.** "That was my mistake" brings people back; "that was cheap" does not.
   This is why spawn fairness, stun chains and kill feedback matter more to retention than any reward.
3. **Quick re-entry.** "One more fight" only works if the next fight is a few seconds away.
4. **Moments.** A Crimson Rush that closes a gap, an Infernal Roar that separates a fighter from a combo, a block that
   turns a fight: these only become stories if the effects and timing are readable.
5. **Playing with friends.** Small groups, a quick rematch after a duel, and private test servers. This costs almost
   nothing in code and is the most likely source of early retention.
6. **Discovering interactions.** The signature mechanic (D-003) cannot contribute yet. Only Steam exists, it needs a
   Water ability, and the only playable fighter is Fire. Until a second attribute is playable, this pillar is
   promised and not delivered (risk 2 in section 6).

What is deliberately absent: reward timers, streaks, chests, season passes, and anything built to bring a player back
because they feel they must.

**How to tell, with no analytics service.** In each playtest, note whether testers keep going after the planned
stopping point, ask for a rematch, quit right after a defeat, or stop fighting and stand around. Ask each tester one
question: "What did you want to try next?" Recurring answers about the existing style mean refine it. Recurring
answers about new content mean the style may be ready to be built on.

---

## 5. Content expansion strategy for two people

The value ranking below is relative to the current state. "Cost" is cost for two people, including the test, review and
document load this project already carries.

| Option | Value now | Cost and risk | When |
|---|---|---|---|
| Refine the Inferno Brawler (numbers, feel, readability, animation and audio when assets exist) | Highest | Low cost; the risk is never finishing because there is always something to polish | Now, until the refine rule below is satisfied |
| Practice setup and the first real playtest | Very high, since it turns guesses into evidence | Very low as Studio-only | Next |
| Presentation (HUD cooldown slots and status chips, sound, animation) | High. Readability is part of combat | Needs Developer 2's HUD and human-uploaded assets (no IDs are invented) | In step with playtests |
| Arena improvements | Medium | Low; reversible Config A or B | After measuring (section 9) |
| New abilities for the existing style | Low until a gap is shown | Each slot is a new button, new Config, new VFX, new tests | Only to fill a gap play exposed. Rising Ember stays a possible fourth |
| Inferno Awakening (G, empowered state; built 2026-12-20, Provisional) | Medium to high | A meter, a state, three variants, HUD and effects; a power-creep risk | After the standard kit passes the bar below (D-022 already says so) |
| Second style (Tidal Vanguard) | High for identity | Three abilities, animation, VFX, a matchup to balance, and per-player loadouts (each fighter has a style since PHASE3_PLAN A1, and `Combat.useStyle` is a Studio command until selection exists), so style selection needs a real change in `Combat` | After the bar below. It also tests whether "data over code" holds |
| Attribute interactions (first: Steam between Fire and Water) | High, because this is the identity | Needs two playable attributes, so it travels with the second style | With or just after the second style |
| New modes | See section 2 | See section 2 | Per section 2 |

**Why quality first is also a cost rule.** Every added style multiplies matchups: two styles give one pairing, three
give three, five give ten. A second style is a real balance cost for a two-person team; a third is a larger one.

**Rule: refine instead of adding.** Refine the existing style first if any of these holds:

- A new tester, given no coaching, cannot use every verb of the style within five minutes (section 7).
- An ability is ignored by every tester, or used the same way every time, or one opening wins every exchange.
- A "that felt unfair" note recurs and has no fix.
- The style's numbers are still Provisional with no playtest behind them.
- Defeat is not explainable, or a respawn can be unfair (section 10).

**Add a style only when all of these hold**, judged by the two developers and not by a checklist: a playtest has
happened on the current numbers; the Inferno Brawler's open "feels wrong" items are fixed or consciously accepted;
testers say the Brawler is worth playing for its own sake; and adding the new style does not require a risky rewrite of
`Combat`. No release dates are set by this document. Readiness is judged by the bar, not the calendar.

---

## 6. Biggest risks to the creative identity

1. **Becoming a generic battlegrounds template with different particles.** If a style differs only by effects, the
   identity is gone. A style should be describable as a different way of deciding what to do (the Brawler commits and
   pressures; a water style might control space and tempo). Test every proposed style with one sentence about what
   it lets a player do that no other style does.
2. **The signature mechanic not yet visible.** D-003 says elemental interaction is central, but the only playable
   fighter has no Water, so no player can see a reaction. D-022 also moved the project toward styles by attribute. Keep
   the two ideas linked: a style is how powers are used; interactions are how styles meet.
3. **Roster pressure.** The D-022 taxonomy lists five categories and many attributes. It is a naming guide, not a plan.
   One excellent style is worth more than several mediocre ones.
4. **Reference gravity.** Staying close to Strongest Battlegrounds, Elemental Battlegrounds or Jump Force in move
   names, silhouettes, animation or effects would erode both originality and identity. Run an originality check before
   any public name, animation or effect goes in.
5. **Spectacle outrunning readability.** Cinematic effects that hide state in a 12-player crowd would defeat the
   responsiveness pillar. Effects need a budget (instance caps already exist in the feedback code) and every telegraph
   must be readable at a glance and in grayscale.
6. **Cooldown spam replacing depth.** D-022 already warns that light attacks must stay useful. With cooldowns of
   4, 8 and 11 seconds and a four-hit combo, watch whether play collapses into "press whatever is ready".
7. **Responsiveness limited by the network model.** Characters are client-owned and the server validates. Dashes seen so far travel
   about 11 to 12 studs against 14 planned, Crimson Rush delivered 8.7 to 9.6 of 12, and the server sees movement late
   ([DASH_INVESTIGATION.md](DASH_INVESTIGATION.md), S15-3). A punch origin that lags the visible fighter (suspected,
   about 4 studs at 100 ms) would feel like unfair hits. This is the first pillar's biggest technical threat and
   needs playtesting with real latency, not another document.
8. **Process outrunning the game.** The repository carries heavy review and test documentation (a single task row in
   TASKS.md runs to thousands of words) while the kit has never been played. Playing the game is the highest-value
   action available and should come before further process.

---

## 7. First-time player experience

**Principle.** A new player should learn by fighting, with a small, permanent, non-blocking reminder of the controls and
nothing that interrupts a fight. **Explicitly not proposed:** a modal tutorial, a forced walkthrough, an NPC guide, a
quest line, or any tutorial system. Hints live on Developer 2's HUD and read bindings from
`src/shared/Config/Input.luau`, so a rebinding changes the text (never name a key in HUD code).

**What exists today.** The HUD shows a health bar and a state label. There are no control prompts, no ability slots or
cooldown display, no Burning indicator on the HUD (only a flame on the character, drawn by
`src/client/Feedback/`), and no enemy health. The data for most of the missing pieces is already published as attributes
(`CombatAbility1ReadyAt` to `3`, `CombatStatusBurningUntil`); the dash and block have no ready time yet
([INFERNO_BRAWLER_HANDOFF.md](INFERNO_BRAWLER_HANDOFF.md)).

| Time | What the player should understand | Small idea (Proposed) |
|---|---|---|
| **0 to 10 s** | I control this character. Move, and left mouse hits. | One line of control text at the screen edge: attack, dash, block, abilities. No popup, no pause. It fades once the player has attacked, or after about 15 seconds, and can be brought back. |
| **10 to 30 s** | Repeated clicks make a four-hit combo. The last hit stuns and sets the target on fire. Q moves me. | No new text. The world feedback already shows the hit and the flame. A small combo indicator (hit 1 to 4) on the HUD is a candidate if testers miss the finisher. |
| **30 to 60 s** | F blocks while held. 1, 2 and 3 are different abilities, each with a cooldown. | Ability slots with a keycap, a name and a cooldown wipe. This is the most valuable HUD addition for teaching, and Developer 2's HUD specification already proposes it (its attribute names are older than the ones now on this branch; use those in the handoff). Hide a keycap rather than guess a key. |
| **60 s to 5 min** | Burning keeps hurting after the fight moves on, and block cuts a hit's damage but not the burn. Roar pushes; Crimson Rush closes distance. The dash stops at fighters and walls. Defeat has a cause. | A Burning chip with a flame glyph and seconds remaining (never colour alone). A one-line defeat note naming the attacker and ability. A practice area (section 8) for trying each ability with no one punishing mistakes. |

**Rules for any hint.** One at a time. Shown at most once per session, kept in client memory only (nothing persisted).
Dismissed by playing. Never shown mid-fight on top of the action area. Everything stays off the central combat view
(Developer 2's layout keeps the middle of the screen clear).

**How to check it.** Give three people who have not seen the controls a build and no coaching. Note the time to first
attack, first dash, first block, first ability, and ask them what Burning is. If most of them cannot do those within
five minutes, refine before adding anything (section 5).

---

## 8. Training area

**Value.** A practice target lets a player try each ability at their own pace, and lets the developers judge feel and
measure ranges against a target that does not fight back. It is also the cheapest way to see numbers the self-test
cannot judge (see the manual line under S15 in [STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md), which says "press 1, 2 and 3
on a dummy"; no dummy exists in the repository today).

**Capabilities, in priority order.**

| Need | Why | First version (Studio-only) |
|---|---|---|
| A target the real combat rules apply to (damage, stun, knockback, Burning) | A target that only plays effects would teach and measure the wrong thing | A second player in a two-player test server. The Studio-only `CombatDebug` hook already has `block`, `unblock`, `light`, `ability`, `dash`, `damage` and `stun` commands, so that player can hold a guard or be hit on command |
| Fast reset | Waiting five seconds for a respawn kills the practice rhythm | Accept the respawn for the first version |
| Visible distances | The ranges are the point (dash, Crimson Rush, Roar) | A strip of floor markers every 5 studs out to 30 in the development place (Workspace, Developer 2's Studio-owned area; plain anchored parts, no scripts) |
| See the hit volumes | Judge the combo's reach | Already exists: set the Workspace attribute `ShowHitboxes` to true in Studio (`HitDebug`) |
| Damage numbers and a running total | Compare combos and cooldown cycles | A Command Bar snippet on the client that prints the `Hit` events from `CombatHappened`, following the recorder pattern in the test plan. No repository code |
| A target that blocks, then one that attacks | Practice the other half of every exchange | `CombatDebug` `block` first; an attacking target is later |
| Cooldown override | Practice combos back to back | Later and Studio-only, if wanted |

**Why the production version is a feature, not a task.** The server keeps fighters in a table keyed by `Player` and uses
`UserId` as the fighter id (`Combat.luau`, `adopt`). Presentation events carry that id and the client finds the fighter
with `Players:GetPlayerByUserId` (`FeedbackController`). A non-player dummy therefore touches the server's combat core,
the event contract and the client feedback. That belongs after the next playtest shows whether practice is the
bottleneck, and it needs Developer 1's design and a contract pull request Developer 2 sees.

**Development-only instrumentation, and how it stays out of production.** The project already has two patterns:
`ServerStorage.CombatDebug` exists only when `RunService:IsStudio()`, and `HitDebug` draws nothing unless a Studio-set
attribute is on and nothing in combat reads it. Follow them: any instrumentation is Studio-gated, reads existing
attributes and events only, adds no remote and no `Contract` entry, lives with the self-test code (loaded only on a
human's explicit call), and is first written as pasteable Command Bar snippets in the test plan, not repository
code. A production server must not require it.

---

## 9. Arena implications for combat

All arithmetic below comes from Developer 2's coordinates and the current Config; nothing was observed. "Delivered" values
are what Studio runs reported for the standard dash and Crimson Rush ([DASH_INVESTIGATION.md](DASH_INVESTIGATION.md),
S15-3), which the Config comments mark as unexplained shortfalls. Config A is the full 160 by 160 deck with a 120 by 120
core. Config B is the reversible 108 by 108 duel collar with spawn pads moved inward. B has no elevation.

| Measure | A (160 deck, 120 core) | B (108 collar) |
|---|---|---|
| One dash as a share of core width (14 planned / about 11.5 delivered) | 11.7% / 9.6% | 13.0% / 10.6% |
| Spawn-pad distance, adjacent / diagonal | 96 / 136 studs | 76 / 107 studs |
| Time to meet if both walk, adjacent / diagonal (Developer 2) | 3.0 s / 4.2 s | 2.4 s / 3.4 s |
| Pad edge to nearest wall | 26 studs | about 10 studs, less than a planned dash |
| Elevation | Two decks at +8 studs, steps, ramps | None |

**Reading it against the Brawler's reach.** Melee reaches about 7 studs, Ignition Fist 8, Crimson Rush about 13 delivered (16
if the full lunge and punch land), Infernal Roar 24. Neither arena has spawns within any of these, so in both the first
seconds of every life are approach, not combat. For a close-range style that is dead time. A is long enough that the
approach could dominate a two-player test; B halves the problem but trades away every second place to fight. Which
matters is something only a playtest answers.

**Effects that follow from the numbers.**

- **Roar knockback and walls.** The push is 6 studs and stops at walls. In B a pad edge is about 10 studs from a wall, so
  a fighter spawning there is easy to pin, and a Roar next to a wall turns separation into a pin. A has room.
- **High ground is out of reach.** Melee and ability hits require the target within 5 studs vertically
  (`heightStuds` in `Config/LightCombo.luau` and `Config/Abilities.luau`). A fighter on a +8 deck stands roughly 8 studs
  above one on the floor, so floor-level Brawler attacks cannot reach them, and the dash and Crimson Rush are
  horizontal and stop at walls (Developer 2 expects the dash to stop short at a ramp). If both fighters are Brawlers,
  the platform becomes a safe spot rather than a place to fight. This might be good play or camping.
- **Roar can be sidestepped at range.** The wave is 9 wide and travels 24 studs at 55 studs per second after a 0.4 s
  cast, so the far end arrives about 0.84 s after the press. A target moving at walking speed can leave the lane by
  then. In the close range it still lands. This is arithmetic, not observed.
- **Sightlines.** A 96-stud clear line matters to ranged styles (Ember Burst 40, Tidal Pulse 30, both test data) far
  more than to the Brawler. Another style may argue for more cover, or for platforms being fighting spaces.

**What to measure in the first playtests.**

1. Seconds from spawn to the first hit, in two-player tests on A and on B.
2. Dash and Crimson Rush distance on the arena floor (an earlier run saw a mean of 11.0 studs on one surface and 12.1 on another, TASKS T1.11).
3. How often a fight reaches 30 seconds without damage (kiting).
4. Fights that end at a wall, and the knockback actually delivered near a wall.
5. Whether anyone camps a deck or a monument and how that feels.
6. The camera against a wall near a spawn (B, per Developer 2's own warning).
7. Readability of effects with 8 to 12 players overlapping.

**For Developer 2 to consider (no redesign requested).**

- Keep A as the baseline and B as a toggle for duels, as Developer 2 already proposes. The extra reason is B's pads
  sitting inside one dash of a wall, which interacts with knockback.
- Decide whether the +8 decks are fighting spaces or landmarks, since the close-range kit cannot touch them from below.
- Consider whether the open core needs a few low obstacles for approaches, but only after measuring whether the approach
  is the problem.
- The kill plane at -40 is an inert marker; falling out of the arena is not handled by combat code (their open item U-4).

---

## 10. Spawn and re-engagement review

Read from `src/server/Combat.luau`, `Elemental.luau` and `src/shared/Fighter.luau` on this branch.

**What a respawn does.** On `CharacterAdded` the old entry is removed (its connections disconnected, its movement
stopped), then a new entry is created with a new `Fighter` (full health, state Idle), a new combo memory, a new
`Elemental` state (no cast, no effects, no statuses, no Burning timer) and an empty published-status cache. So cooldowns
(dash, block and abilities), statuses and combo progress do not carry over, and attributes such as
`CombatAbility<N>ReadyAt` are absent until the first cast of the new life. On death the fighter is killed, its combo
interrupted, its cast and Burning ticks stopped and its movement stopped. This matches the roadmap criterion that nothing
from the previous life survives. A Steam cloud outlives its owner's death (it goes when the owner leaves), and an ability
already in flight keeps going, which D-022 lists as a known minor defect.

**What the spawn does not do.** Position and timing are Roblox defaults. There is no spawn selection, no
`Player.RespawnLocation` logic, no respawn time set (nothing in `src/` mentions it) and no protection. The code says so
itself: "shortcut: no spawn protection yet". A new fighter can be hit and can act as soon as its entry exists.

**Risks, ranked.**

1. **A protection cue that protects nothing.** Roblox spawn pads, by default, give a newly spawned character a visible
   force field for a short time, and Developer 2 deliberately kept the stock setting (D-019 says respawn and protection
   stay Roblox defaults). The server's health is the `Fighter`, not `Humanoid.Health`, and no code removes or honors a
   force field, so it very likely shields no one, while looking like it does. This is inferred from code and the
   engine's defaults; **verify in Studio**. The cheapest fix is one property on the pads (Developer 2's Studio-owned
   area): set the pads' `Duration` to 0.
2. **Random pad choice.** With four neutral pads, two simultaneous respawns can share a pad, and Developer 2 computes sharing
   is guaranteed from five players up. Nothing prefers a pad away from enemies, so a spawn can land beside a fight or
   a waiting attacker. The risk grows with player count and is not measured.
3. **Dead time versus fight pace.** The default respawn delay is a large share of an engagement cycle if a fight is meant
   to resolve in about 10 seconds of kill pressure (D-022). Judge in play.
4. **Spawn pinning in Config B.** Pads about 10 studs from a wall, plus stuns that can refresh (`Stunned` to `Stunned` is
   legal) and a knockback that stops at walls, make a pinned spawn possible. A is much safer.
5. **No killer on record.** Covered in section 1: a defeat by Burning names no attacker today.

**Is spawn protection justified? Not yet, and not a complex system.** The order of response if play shows a problem:

1. Remove the false cue (the `Duration` change above), so players are not misled.
2. Record, in Studio sessions, every defeat within about three seconds of spawning and how close the attacker was to the
   pad. A handful of such cases in an eight-player test is evidence; one anecdote is not.
3. If it shows up, first try spawn selection: choose the pad farthest from living fighters, set through
   `Player.RespawnLocation`. The scoring can be a small pure function with a Lune test.
4. Only if that is not enough, add a short, server-side grace after spawning (a couple of seconds, ended early by the
   fighter's first action, with a clear non-colour cue). That is a field on `Fighter` and a presentation event, a
   shared-interface change Developer 2 sees in a pull request.

No spawn-protection system, invulnerability state or custom respawn flow is proposed now.

---

## 11. Accessibility

- **Reduced motion.** The `ReducedMotion` attribute on `LocalPlayer` is being added for camera feedback and is not in
  the tree read for this document. Proposed: one flag that every presentation system honors, covering camera shake and
  field-of-view punch (when they exist), full-screen flashes, large particle bursts and flame flicker. When it is on, game
  information must still arrive (the hit still reads, with less movement). A settings control is Phase 7; until then it
  is set by hand, since no engine signal is assumed.
- **Flashing.** Brawler combo hits land at roughly 0.25 to 0.4 s intervals, near the common guideline of no more than
  three flashes a second. Keep hit flashes small and local, and soften repeated flashes on the same target.
- **Colour-independent cues.** Keep every state and status readable with colour removed, as Developer 2's HUD
  specification already requires (icon plus text for each combat state, hatching at low health, a grayscale check at two
  resolutions). Extend that to the world: a blocked hit is distinguished today by being smaller with fewer sparks, which
  helps, but a distinct shape (a guard ring) would not depend on pale blue versus orange. Burning needs a glyph and
  seconds on the HUD, not only a flame. The Fire and Water palette (orange and blue) is safe for common colour-vision
  differences; any future pair and any team colours need a shape or pattern as well.
- **Readable HUD.** The reference text is 13 pixels, scaled between 0.85 and 1.25. Verify at 1366 by 768 and on a phone
  emulator, and consider a text-size setting in Phase 7.
- **Input.** Bindings are data in `Config/Input.luau` with a list per action, so rebinding is a data change and no
  code names a key. There is no remapping interface. Only keyboard and mouse bindings exist; gamepad is a valid device
  but has no bindings, and touch buttons do not exist, so any statement about readiness should say "keyboard and
  mouse". Block is a held key; a toggle option could be done on the client alone (send start, then end on the next
  press), since the server already caps a hold. Q, F, 1, 2 and 3 are all within reach of one hand beside the mouse.
- **Aiming.** Abilities follow the camera direction, and their waves are wide (5 to 9 studs), which is forgiving. A
  lock-on is a separate design decision, not a default.
- **Audio.** No sound exists. When it is added, pair each important sound with a visual cue and each visual cue with a
  sound, so nothing is conveyed by one sense alone.

---

## Decisions for the project lead

Only the items that need a human answer. Everything else above is a proposal that can be taken or ignored.

1. **First mode.** Confirm free-for-all as the single mode for the next milestone, with 1v1 duels later (closes part of
   Q-02). Recommended: yes, and no matchmaking.
2. **The spawn force field.** Set the arena's spawn pads to no stock force field (a one-property, reversible change by
   Developer 2), amending the "stay Roblox defaults" line of D-019. Recommended: yes, after one Studio look, with no
   spawn-protection system until play shows a need.
3. **Kill credit.** Authorize a small, shared-interface-visible change so a defeat names its attacker (including
   Burning). It unblocks the defeat line, any scoring and any duel mode. Recommended: yes, before any mode work.
4. **Practice.** Approve the Studio-only practice setup now (no production code), and defer a production practice dummy
   until the next playtest shows it is needed.
5. **Progression stance.** Confirm "no combat power for sale or earned; all styles available; no manipulative
   engagement" as a standing design constraint, so Q-04 is answered inside those limits later. Persistence and monetization
   stay unbuilt either way.
