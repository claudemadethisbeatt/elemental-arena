# Combat design review: Inferno Brawler kit

Status: **Proposed.** An analyst's review written before anyone has played the game. Nothing here is a decision. Numbers are
quoted from the config files and listed in [COMBAT_BALANCE.md](COMBAT_BALANCE.md); this page only interprets them. Each section ends
with a recommendation, and each recommendation is Proposed.

## 0. Method and limits

Evidence comes from three places: the config numbers, the three Studio measurements so far (dash about 11 of 14 studs delivered,
Crimson Rush 8.7 to 9.6 of 12, Roar knockback 5.6 to 5.8 of 6), and a paper simulation. The simulation runs the repository's own
pure rules (`CombatState`, `LightCombo`, `Block`, `AbilitySweep`, `Status`) in a throwaway harness that is not committed.

What the simulation cannot do, so read every "sim" number as an estimate:

- It plays with perfect timing and aim, zero latency, on a flat open floor. It has no walls, jumping or knockback.
- Victims follow simple scripts (stand still, hold block, run and dash away). Real opponents do something else.
- Attackers are found by a beam search, a heuristic. Repeat runs differ by about 1 s, so differences under that are noise.
- It cannot tell whether combat is fun, fair or readable. It only says what is possible on paper.

Two rules were new in the sprint and are now in the config and code (both Provisional, never played): Ignition Fist may cancel
the recovery of a light attack of stage 1 to 3 that connected, once; Infernal Roar cast goes from 0.40 s to 0.25 s. They are
called "the in-flight rules" below, a name from when they were still being built.

## 1. Combat rhythm

**Approach.** Walking is 16 studs/s for both sides, so a chaser never gains by walking. Gaps close with the dash (about 11 studs
delivered, every 1.2 s), Crimson Rush (about 9 studs of lunge plus a 4-stud punch), or are covered from range by Roar (24 studs).

**Engagement.** Light attack stages 1 to 3 do not stun, so two fighters in light range trade hits and both keep swinging. The first
fighter to land a stun takes the initiative. The earliest stuns are Fist (hit 0.21 to 0.26 s after the press), Rush (0.29 s) and the
stage 4 finisher (0.96 s after the first light press). Initiative is what decides most openings in this kit.

**Pressure.** A full light string is 29 damage plus 6 from Burning and repeats every 2.2 s. Against a victim who does nothing, the
sim kills in about 4.6 s with all abilities and 6.4 s with lights only. That is the best case; the D-022 note of "roughly 10 s of
kill pressure" is a target, not a measurement.

**Defence.** Block (front 160°, damage ×0.25), dash (not invulnerable), and distance. Burning ignores block.

**Counterplay and the reaction problem.** Light hits arrive 0.10 to 0.16 s after the press and Fist after about 0.2 s. A human
reaction to a visual cue is roughly 0.2 to 0.3 s (an estimate, not measured here). So only a Roar from range can be reacted to; the other counters
are anticipation, spacing, and knowing the cooldowns (Fist 4 s, Rush 8 s, Roar 11 s). That is a legitimate design but it
means the cooldown information must be readable on the opponent. Roar at 0.25 s cast hits a close target at about 0.40 s instead of
0.55 s, so close-range Roar moves from "barely reactable" to "anticipation only". At range (16 to 24 studs) it still arrives
0.54 to 0.69 s after the press, enough to sidestep a lane of ±6 studs.

**Recovery.** After a finisher, the attacker cannot block, dash or use an ability until the swing ends, and cannot start another light for 0.4 s more.
The finisher's 0.5 s stun ends 0.34 s before the attacker is free, so a victim who is ready can Fist back (hit about 0.87 to 0.92 s
after the finisher press, attacker free at 1.0 s). This is a good, readable punish window. Abilities leave smaller windows
(Fist 0.35 s, Rush 0.47 s, Roar 0.75 s, 0.60 s with the new cast; a light attack may still start from those recoveries).

**Re-engagement.** Nothing heals. Backing off stops damage and lets cooldowns return for both sides, but it never resets the fight.

**Weakest transitions** (where I expect the first complaints): the end of a light string, where the attacker can neither block nor
dash; the gap after Roar knockback (about 10 studs), where the attacker's Fist (reach 8) no longer reaches but Rush (reach about 13)
still does; and the lack of any reward for stopping a fight early.

**Recommendation (Proposed):** change nothing before the first playtest. The rhythm on paper is coherent: lights open, abilities
extend, stuns hand over initiative, and the finisher is a visible commitment.

## 2. Ten connected scenarios

Sim numbers: victim health after 0.5, 1, 2, 3, 4 and 5 s, perfect attacker, victim does nothing unless stated. The Rush lunge uses
9.3 studs (the Studio measurement) instead of 12. The in-flight rules do not change the scripted numbers.

1. **Two players approach.** Closing at up to 32 studs/s combined, the first press into reach wins the
   first hit (0.10 s startup). Stages 1 to 3 do not stun, so a lights-only exchange is symmetric (sim: both at 22 health after
   5 s). The openers that break symmetry are a Fist at 8 studs (stun 0.3 s) or Rush. Dash gives no
   damage. After a Fist, two lights follow only if the attacker is already inside light reach (6.5 studs). Whoever guesses the opponent's spacing better opens.
2. **Rush opener, gap 12.5 studs.** First stun at 0.29 s. Passive victim: 86, 72, 60, 23, 4 (dead before 5 s). Against a blocker:
   96, 92, 87, 77, 70, 67. The punch is a single check about 4 studs deep and ±3.5 studs wide at 0.29 s, aimed when pressed, so a
   victim who dashes or strafes on the read avoids it, and the lunge leaves the attacker 0.25 s helpless beside them.
3. **Melee into Fist, gap 4 studs.** Abilities first: 79, 71, 59, 24, 12 (first stun 0.21 s). Lights only: 88, 71, 69, 48, 36, 22.
   Abilities save about 20 health by 4 s. Fist followed by L1 and L2 is a guaranteed link (stun 0.3 s plus the D-021 rule that lights start
   from recovery). With the in-flight cancel, Fist pressed after a connected L1 hits at about 0.46 s and leaves the string 0.4 s
   longer, 15 damage heavier. The victim is not stunned between the L1 hit (0.10 s) and the Fist (0.46 s), so a victim who is Idle and reacts
   within about 0.3 s (estimate) can have a block up; one who is in their own swing cannot. Cancels after stages 2 and 3 behave the same.
4. **Blocked sequence.** Permanent blocker, 5 s: lights only 74 left, abilities 65 to 67. Blocked damage is 25% (lights 1.5, 1.5, 1.75;
   finisher 2.5; Fist 2.25; Rush 2; Roar 3.5) plus Burning in full. A blocked full string is 7.25 + 6 = 13.25 of 35 (38%). Burning is
   45% of it. The beam search kills a permanent blocker in about 14 s (lights only: about 18 s), roughly 3 times the passive case,
   while the blocker deals nothing.
5. **Missed ability punished.** After a miss the attacker has 0.35 (Fist), 0.47 (Rush) or 0.75 s (Roar) in which they cannot block or
   dash; the cooldown does not refund. A defender at light range lands L1 0.10 s after pressing; a Fist-range defender hits at 0.21 s
   and gets stun 0.3 s plus two lights. Roar is the most punishable miss and also the longest cooldown, which is consistent.
6. **Disengage after losing initiative.** The stunned fighter is helpless for 0.3 to 0.5 s, then either blocks, dashes or fights.
   Nothing heals, so disengaging is only worth it if the other side's cooldowns or a third player matter. Blocking first is a solid
   answer to lights; it is a weaker answer to abilities (section 5).
7. **Roar ending a fight.** Roar is 14 damage plus 6 Burning (a kill at 20 health or less, at 14 or less outright), 0.5 s stun and
   about 5.7 studs of knockback if it survives and does not block. In the sim there is no guaranteed follow-up finisher after Roar
   (at 0.40 or 0.25 cast). Roar then Rush works only if the victim is within about 7.4 studs of the attacker before the knockback;
   Roar then Fist does not work. Roar is a zoning and finishing tool, not a combo starter.
8. **Burning sustained pressure.** Burning is 2 damage/s and takes 50 s to kill from full health, so it is chip damage, not a clock.
   It matters in two places: it kills anyone at 6 health or less who cannot be reached, and it ignores block. The finisher every 2.2 s
   keeps Burning on permanently, and there is no cleanse except the Water reaction, which the Brawler kit cannot reach.
9. **Disengaging with movement.** Dash 11 studs per 1.2 s, then walking at 16 equals the chaser's speed, so the gap holds. Sim: a
   runner who dashes away is killed in about 6 to 7 s by a perfect attacker using abilities, and never with lights alone.
   Rush and Roar are what make a chase possible.
10. **Two identical Brawlers.** 600 random-greedy mirror matches: first-damage dealer wins 53% (shipped) / 56% (in-flight); first
    stunner wins 66% / 62%; median 7.3 s / 6.9 s. The standard error is about 2%, so the in-flight rules show no clear change. With scripted starts 0.10 or 0.15 s apart the mirror ends in a double KO, and the winner is not monotonic in the start offset. The first stunner wins
    clearly more often than the first damage dealer (66% against 53%), which fits the initiative model. These bots are greedy and say nothing about skill.

**Recommendation (Proposed):** no number changes from the scenarios alone. The three observations to carry into the playtest are
the 3× block survival, the exposure after a finisher, and that Rush and Roar are utility rather than damage tools (next section).

## 3. Ability differentiation

Purposes on paper:

- **Ignition Fist:** close extension. Cheapest cooldown (4 s), 15 damage if it lands, 0.3 s stun. The only ability that moves the
  kill clock in the sim: removing it costs +0.4 s against a passive target and +1.2 s against a runner.
- **Crimson Rush:** gap closer that ends in a stunning punch, 8 s. Removing it changes the sim kill time by about 0 s.
- **Infernal Roar:** range, width and knockback, 11 s. Removing it changes the sim kill time by about 0 s. Knockback is not modelled,
  and in melee it would cost the attacker some damage.

Damage per cooldown second: Fist 3.75, Rush 1.75, Roar 1.8. In the sim only Fist is a damage ability, and Rush and Roar are
travel and positioning tools. That might be exactly right, but nobody has decided it. The risk is redundancy: Rush overlaps with
Dash plus walking as a gap closer (Dash: 11 studs for 1.2 s and a 0.40 s commitment; Rush: about 9.3 studs for 8 s and 0.47 s, but it
stuns and deals 14), and a close-range Roar overlaps with Fist (slower, wider, harder-hitting, on 11 s).

Smallest fix if play shows overlap, in order of cost: change a number (Rush cooldown or stun; Roar knockback), then accept a
role (for example, balance Roar as a defensive "get off me" tool), and only then a new mechanic.

**Recommendation (Proposed):** no change yet. In the playtest record how often each ability is pressed and how often it hits. A
button that is rarely pressed is the real evidence of redundancy.

## 4. Is Crimson Rush a risk-free escape?

It lunges along the camera aim, so it can lunge away from an opponent. On paper it is not risk-free and it is a poor escape:

- It costs 8 s of cooldown and 0.47 s of commitment (0.22 cast plus 0.25 recovery, no block or dash during either).
- It moves about 9.3 studs (measured 8.7 to 9.6, planned 12). Dash moves about 11 for a 1.2 s cooldown. Dash is cheaper and further.
- An opponent can answer with a Dash of their own (about 11 studs), their own Rush (reach about 13 delivered), Roar (24 studs,
  hits 0.54 to 0.69 s after the press), or simply walk after you at equal speed.
- The cast can be cancelled by a stun, but the only stuns faster than the 0.22 s cast are Fist and Rush already in flight. In
  practice, once pressed it cannot be interrupted by a reaction, so what it buys is a head start of about 0.4 to 0.6 s, not a reset.

Used aggressively it is the stronger case: a miss leaves the attacker beside the victim with 0.25 s of helplessness, so it is a
real commitment, and it is the best opener in the kit when it hits (about 26 damage with two lights and Burning, estimate).

**Recommendation (Proposed):** keep as is. Measure in Studio (S15-3 window) how far it really goes, and watch whether testers use it
to flee. If it becomes the default escape, the fix is a cooldown change, not a mechanic.

## 5. Is blocking too weak or too dominant?

Both, depending on what is thrown at it. Blocking is strong against lights: 75% reduction, no stamina, no movement penalty, stuns
and Roar knockback ignored from the front, and the attacker has no penalty for hitting a block. It is weak against the abilities:
every ability carries Burning, which ignores block, so a blocked Fist is 8.25 of 15 (55%), Rush 8 of 14, finisher 8.5 of 16 and Roar 9.5 of
20 (about half). The sim's blocker lives about 3 times longer than a passive victim but still dies.

Burning bypassing block, and a blocked finisher still applying Burning, look like a deliberate balance lever: they stop a
holder from being a permanent wall, with no guard-break meter to add. I think the lever is right, because the alternative is
more state. A blocker cannot stop Burning once it is applied; it runs its 3 s whatever they do.

One concrete finding to verify in Studio: the server drops a block after 5 s even if the key is held. The sim's attacker found
that gap, and its only unblocked hits against a blocker came at the 5 s and 10 s marks. Whether a real player has a gap depends on how
long they take to press again. The config comment describes the hold limit as a safety net for a lost release, but it also works as a
timed guard break that no player knows about.

**Recommendation (Proposed):** keep block and the Burning bypass as they are for the first playtest. Add no guard break. If block
dominates, the first knob is the multiplier (0.25 toward 0.35), a data change. Verify the 5 s expiry gap and decide whether to
keep it as a known limit or to warn the player.

## 6. Counterplay checklist for future abilities

Before a new ability is added, its design note answers:

1. What beats it, and is that a reaction (a window longer than about 0.3 s) or an anticipation (position, spacing, cooldown)? Either is fine;
   say which.
2. Can dash or a sidestep avoid it? How wide is the lane, how fast, and is the aim fixed at the press?
3. What does block do to it, and how much damage and status still get through?
4. What happens on a miss: recovery, cooldown, who can punish and with what?
5. Does it chain into another stun? Check every link margin against one server frame (about 17 ms at 60 Hz); a margin under that is a coin
   flip, so either widen it to 0.1 s or remove the link.
6. What is the longest time it can keep a victim from acting, alone and chained? The current kit's longest is about 1.2 s.
7. How does it play against three attackers, against a blocker, and next to a wall?
8. Can the opponent read its cooldown from the HUD or the character?
9. Does it need a new state, or does it fit `CombatState`?
10. What would we measure in the first playtest to know if it is wrong?

**Recommendation (Proposed):** copy this list into the ability proposal template when the second fighting style is designed.

## 7. Skill floor, ceiling and diversity

- **Floor:** a player who only left-clicks lands a 4-hit string, 35 damage with Burning, and kills a passive target in 6.4 s. It is a
  usable floor.
- **Ceiling on paper:** spacing with Fist and Rush, extending a string with the cancel, tracking three cooldowns, dash economy,
  anticipating strafes, and flanking a blocker (a stun from behind breaks block).
- **Decisions:** Fist now or hold it; Rush to open or keep for a gap; Roar to finish or to separate; attack, block or dash after a stun.
- **Does one sequence dominate?** In the sim, against both passive and blocking victims, the best path is Fist, a three-light string,
  one big ability, lights. That is the best path against a target who does nothing, so it proves little. If testers all do the same
  thing against opponents who react, that is the finding.

**Recommendation (Proposed):** record a short ability-usage tally in the playtest. No diversity change until then.

## 8. Future defensive mechanics

None of these is needed until a playtest shows a problem. Each is described only so the option exists.

- **Perfect block.** Solves block being passive. Rewards timing. The tight windows (lights hit 0.10 s after a press) are below
  reaction time, so it becomes a guess, and latency of 50 to 150 ms (estimate) makes it unfair to the client. Needs the press time on the
  server. High skill expression, medium complexity. Interacts badly with Burning, which is unblockable.
- **Parry.** Solves the same problem with a stun on the attacker. Stages 1 to 3 do not stun, so there is nothing to answer except the
  finisher. Reaction-game on fast hits, same latency problem. New state, new animation. High complexity.
- **Evasive recovery** (dash or block out of a light's recovery). Solves the attacker's helplessness at the end of a string and makes
  punishing the attacker harder. Cheap: a state-machine rule plus tests. But it makes strings escapable and the cancel already
  uses that slot, so I would build it last.
- **Guard break.** Solves permanent blocking. Needs a meter or a rule on the finisher stun and a HUD element. It would replace the
  Burning bypass as the answer to blocking, so we should not have both.
- **Defensive counter** (block, then a punish). Rewards blocking and makes the attacker's string a gamble. No blockstun exists, so it needs a
  new hit, a new animation and a new reaction window. Medium to high complexity.
- **Directional escape** (a backstep or sidestep with i-frames). Solves lane abilities. The sim's runner is already killed only
  through Rush and Roar, so more escape would make chasing hopeless. Not recommended.

**Recommendation (Proposed):** build none of them before the first playtest. If testers report that blocking is a wall, try the
multiplier first, then guard break. If they report being helpless at string ends, try evasive recovery.

## 9. Input buffering

Lights already hold one press during the last 0.2 s of a swing. Abilities, dash and block are refused when not legal and are not
queued. There is no evidence that this hurts: nobody has played and the Studio counters only aggregate refusals, not the reason.
The likely place is an ability or dash pressed 50 to 100 ms before a recovery ends.

If a playtest shows it, the smallest safe design is: one queued request slot for the last ~0.1 s of Recovering or Attacking; the same
legality check when it fires; the newest request replaces the older; it is cleared on stun, death and respawn; the window is Config data.
Do not buffer through cooldowns.

**Recommendation (Proposed):** build nothing. Add a per-reason refusal counter to the Studio checks if the first playtest is
described as "unresponsive", because that is what the evidence would be.

## 10. What to watch in the first playtest

Each item has one number to write down.

1. **Fight length.** Median length of 1v1 fights. The sim's best case against a passive victim is about 4.6 s and D-022 hopes for
   around 10 s of kill pressure; this is the first real number.
2. **Close-range Roar.** Hit rate of Roar inside 8 studs versus outside, and whether the target says it could be reacted to.
3. **Crimson Rush.** Delivered distance (S15-3) and how often it is used with no hit within 0.5 s (escape use).
4. **Block.** Time a tester holds block, damage taken per second while holding, and any hits at the 5 s expiry.
5. **Burning.** Number of kills where the last damage was Burning, and whether it feels unavoidable.
6. **Stun chains.** Any stun longer than 1.2 s in a row.
7. **Finisher exposure.** How often a finisher is answered within 0.34 s.
8. **Fist cancel.** Share of cancels that connect versus are blocked.
9. **Ability use.** Presses per ability per fight.
10. **Responsiveness.** Presses refused for state reasons per minute (needs the per-reason counter).
11. **Three-way fights.** Time to die when two players attack one.

**Recommendation (Proposed):** use this list as the playtest note-taking sheet. Do not require more manual checks than this.

## 11. Remaining uncertainties

- **Everything here is paper.** The sim's best case is optimal play against a stationary target. Human fights will be slower.
- **Studio gaps.** Dash delivers about 11 of 14 and Rush 8.7 to 9.6 of 12. The cause is not confirmed, so these may change when it
  is found, and every reach figure depends on them.
- **Frame margins.** The Roar, Rush, Fist link has margins of 8 to 10 ms; the sim has no latency, so I would treat it as not
  reliable and unproven in real play.
- **Reaction time and latency** are estimates (0.2 to 0.3 s, 50 to 150 ms). The readability of lights and Fist depends on them.
- **Multiplayer.** Three attackers kill a passive victim in 1.0 to 2.0 s (estimate), against 4.6 s for one. Whether that is a
  problem depends on arena size and player count, and the kit has few tools against being focused except dash and a 160° block.
- **No regeneration.** I recommend keeping it for the first playtest, but it removes any reason to disengage and it changes the
  meaning of every defensive tool. Decide it after seeing fight length.
- **Roar knockback** is not modelled in the sim, so every number involving Roar in melee is an overstatement.
- **Block expiry gap** at 5 s: found by the sim, not yet seen in play.
