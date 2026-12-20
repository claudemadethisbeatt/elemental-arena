# Audit remediation tracker (findings H1, M1, M2, L1, L2)

Status: **tracking document written by the development agent (Claude Code) on 2026-12-19, after Developer 1 reviewed
the autonomous session report (which includes the audit in [COMBAT_AUDIT.md](COMBAT_AUDIT.md)) and decided what to do
with each finding.** Section 1 records what Developer 1 decided.
Everything else in this file is **Proposed**, **Provisional** or **Recommended** by an agent and is not a human decision.
No production code, test, configuration or contract was changed for any of the five findings, and Developer 1's
instruction is that none is to be changed yet. Nothing here was run in Studio. This document does not change the
scope, the roadmap or any phase's acceptance criteria: adding the milestone of section 2 to the roadmap is a human
decision (section 2.1).

Line numbers in this file are those of commit `694b53b`. They were read in that checkout and will drift as the code
changes.

Two sibling documents, to be added in the same pull request as this one, are meant to hold the detail, which is not
repeated here:

- [COMBAT_PUBLISH_PROPOSAL.md](COMBAT_PUBLISH_PROPOSAL.md): the focused implementation proposal and acceptance
  criteria for changed-only attribute publishing (finding L1).
- [CHARACTER_LIFECYCLE_DEBT.md](CHARACTER_LIFECYCLE_DEBT.md): the character lifecycle technical debt (findings M2 and
  L2). It is also the home of the Studio reproduction and regression procedure for M2, with its own S-numbered entry
  to be added to [STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md). That procedure is not yet written.

## 1. The decisions

Source for every "Decided by Developer 1" row: Developer 1, chat, 2026-12-19. "Proposed" rows are additions by the
development agent that a human has not accepted.

| Ref | Decision or proposal | Date | Source | Status |
|---|---|---|---|---|
| RD-1 | H1 (hit geometry, facing and dash origin come from client-owned character physics): create a tracked combat security remediation milestone. It does not block the private prototype, but defensive movement validation and the combat geometry trust boundary must be addressed before public multiplayer testing. | 2026-12-19 | Developer 1, chat, 2026-12-19 | Decided by Developer 1 |
| RD-2 | M1 (the dash end check runs before the server sees the movement): keep it within the active dash investigation ([DASH_INVESTIGATION.md](DASH_INVESTIGATION.md)). Do not implement a correction until the Studio parts S10-8c, S10-8d and S10-8e provide sufficient evidence. | 2026-12-19 | Developer 1, chat, 2026-12-19 | Decided by Developer 1 |
| RD-3 | M2 (a character `Destroy()` leaves a stale combat entry): track as character lifecycle technical debt. Prepare a Studio reproduction and regression procedure before any correction is implemented. | 2026-12-19 | Developer 1, chat, 2026-12-19 | Decided by Developer 1 |
| RD-4 | L1 (`settle` republishes every fighter on every request from a registered player that reaches combat code, and on every timer wake-up and character adoption): prioritize changed-only attribute publishing before any ability cooldown attributes are introduced. Prepare a focused implementation proposal with acceptance criteria. | 2026-12-19 | Developer 1, chat, 2026-12-19 | Decided by Developer 1 |
| RD-5 | L2 (a dead fighter repeats `die` and re-arm): track for a later lifecycle and performance remediation pass. | 2026-12-19 | Developer 1, chat, 2026-12-19 | Decided by Developer 1 |
| RD-6 | Do not change production code for any of the five findings yet. | 2026-12-19 | Developer 1, chat, 2026-12-19 | Decided by Developer 1 |
| RD-7 | Dash verification runs in this order: S10-8c (temporary server-owned physics), S10-8d (first dash after a respawn), S10-8e (the original S10-1 execution path, "Part E", because the original zero-movement failure remains unexplained). The dash distance and the acceptance thresholds do not change. | 2026-12-19 | Developer 1, chat, 2026-12-19 | Decided by Developer 1 |
| RD-8 | The dual-ability development harness is approved provisionally, as a development-only testing approach, subject to the existing combat and ability contract prerequisites. The mid-air clash remains a candidate for production gameplay, not an approved mechanic. The remaining T1.0 decisions stay pending until Developer 1 and the agents review them together. | 2026-12-19 | Developer 1, chat, 2026-12-19 | Decided by Developer 1 (provisional approval for the harness only) |
| RD-9 | Nothing is authorized for merge or publication yet. | 2026-12-19 | Developer 1, chat, 2026-12-19 | Decided by Developer 1 |
| RP-1 | Name the H1 milestone "Combat security remediation", with the ID prefix `CSR` and tasks `CSR.1` to `CSR.7` (section 2.1). Whether and where it enters the roadmap is a human decision. | 2026-12-19 | Development agent | Proposed |
| RP-2 | Read "addressed", in RD-1, as: each exit criterion of section 2.7 is either met with recorded evidence, or consciously accepted by a human in a recorded decision that names the exposure left open. | 2026-12-19 | Development agent | Proposed |
| RP-3 | Define "public multiplayer testing" (section 2.6), which the repository does not define today. | 2026-12-19 | Development agent | Proposed |
| RP-4 | Build defensive movement validation in log-only ("shadow") mode first, and collect numbers before it is allowed to refuse or correct anything (section 2.5). | 2026-12-19 | Development agent | Proposed |
| RP-5 | The task rows of section 8. | 2026-12-19 | Development agent | Proposed |

RD-7 answers question 2 of [DASH_INVESTIGATION.md](DASH_INVESTIGATION.md) section 6 ("whether S10-8e is worth
running"). That document has not been edited to say so.

## 2. H1: milestone "Combat security remediation" (Proposed)

### 2.1 Proposed ID and placement

The existing scheme in [TASKS.md](TASKS.md) is `T<phase>.<number>` (`T0.1` to `T0.9` for Phase 0, `T1.0` to `T1.11` for
Phase 1), and [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md) says that phases run in order and that a human signs
each one off, and AGENTS.md requires human approval to change the roadmap or a phase's acceptance criteria. The audit finding IDs (`H1`, `M1`, `M2`, `L1`, `L2`) are a separate list and
must not be reused. No milestone IDs exist yet.

| Option | Placement | For | Against |
|---|---|---|---|
| A (Proposed, recommended) | A cross-phase milestone with its own prefix: `CSR` ("Combat security remediation"), tasks `CSR.1` to `CSR.7` | It leaves Phase 1's acceptance criteria and exit untouched, which matches "does not block the private prototype". The gate is a release condition, not a phase, and the phase scheme has no slot for one. | A second ID style that a human has to accept. |
| B | Phase 1 tasks `T1.15` onward | Same table as the other combat tasks. | It reads as a Phase 1 exit condition and changes Phase 1 scope, which contradicts RD-1 and needs a human decision. |
| C | Phase 8 ("Multiplayer validation") tasks `T8.1` onward | Phase 8 is where the roadmap puts testing at 8 to 12 players, which is likely the first test with people the developers do not personally know. | The gate may be needed before Phase 8 if a public test is planned earlier. TASKS has no Phase 8 table. The work is cheapest while the combat code is young and before aimed abilities (T1.6) enlarge the boundary. |

Adding a milestone to the roadmap, choosing among these options and approving the task rows are human decisions. This
document only proposes them.

### 2.2 Purpose

Make the server's combat outcomes (who is hit, who blocks, where a dash starts and ends) depend on movement the server
has reason to believe was possible, not only on numbers that are finite and consistent. The audit found no path that
lets a client supply damage, health, a cooldown length, a hit target or a combat result
([COMBAT_AUDIT.md](COMBAT_AUDIT.md) section 1). H1 is the remaining gap: the server decides who is hit, but from
positions and facings that the owning client simulates.

### 2.3 What it does not block

It does not block the private prototype, the current Studio verification (S10-8c, S10-8d, S10-8e and the rest of the
checklists in [RETURN_CHECKLIST.md](RETURN_CHECKLIST.md)), the two-player playtest, or the merge preparation. It is a
condition for public multiplayer testing only (RD-1, section 2.6).

### 2.4 The trust boundary today

What the server takes from a client's character. These are values read from instances that the owning client simulates;
none arrives through a remote. The request itself carries only an action name, a sequence number and, for a dash, an aim
(`src/shared/Net/Contract.luau:36`, validated at lines 58 and 59 to lie in -1 to 1). That the owning client simulates the
character, and that a modified client can therefore write these values, is the audit's reasoning, not something
exercised here: it is **unverified** in Studio, and S10-7 in [STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md) states that an
exploiting client cannot be observed there.

| Value | Where the server reads it | What is checked | What is not checked |
|---|---|---|---|
| Attacker position (hit origin) | `src/server/Combat.luau:184` (`root.Position`, in `resolveHit`), read when the hit is resolved, not at its moment (header comment, lines 27 and 28) | Finite (`isFiniteVector`, lines 146 to 149 and 185) | That the character could have got there. |
| Attacker facing | `src/server/Combat.luau:184` (`root.CFrame.LookVector`) | Finite; `Hit.select` ignores a facing with no horizontal part (`src/shared/Hit.luau:49` to 52) | How fast the facing may change; that it matches any input. |
| Every target's position | `src/server/Combat.luau:195` to 198 (`otherRoot.Position`) | Finite (`Hit.luau:60`) | Plausibility, as above. |
| Range, angle and height of a hit | `src/shared/Hit.luau:66`, `70`, `73` | Pure rules, tested in `Hit.spec` | Whether the inputs are truthful. |
| Defender position and facing for a block | `src/server/Combat.luau:220` to 228 (`victimRoot.Position`, `victimRoot.CFrame.LookVector`) and `src/shared/Block.luau:92` to 116 | Finite (`Block.luau:101`) | Whether the defender really faced that way. |
| Dash origin and default direction | `src/server/Combat.luau:453` and `454` (`root.Position`, `root.CFrame.LookVector`); sweep origin `src/server/Movement.luau:98`; start of the check line `Movement.luau:230` (`start = root.Position`) | The aim is normalised, and replaced by the character's facing when it is shorter than 0.1 (`src/shared/Dash.luau:134` to 142); the planned distance comes from the server's sweep and configuration, never from the client | That the start position is where the server last saw the character. |
| Dash end position | `src/server/Movement.luau:136` to 143 (`run.root.Position`), correction by `PivotTo` at line 145 | One check at the end: along the line no more than the plan plus 4 studs, no more than 4 studs behind the start or to the side (`src/shared/Dash.luau:184` to 204; `overshootToleranceStuds = 4` at `src/shared/Config/Dash.luau:48`) | Anything that arrives after the check (finding M1), and any movement before the end. |
| Vertical velocity kept after a correction | `src/server/Movement.luau:147` | None | Read from a client-simulated assembly. |
| Humanoid health as a death signal | `src/server/Combat.luau:136` and `199` | Only ever makes a fighter dead, never alive: nothing in the file revives a fighter, and a new character gets a new `Fighter` (line 273) | Which Humanoid properties a client can change and have replicated is **unverified** here. |

What is sound, for contrast: damage, health, combat state, cooldowns, which action runs, dash direction as a hint, and
the planned dash distance are all server-owned (COMBAT_AUDIT section 4). The repository states the principle at
`docs/ARCHITECTURE.md` section 4 ("the server never adopts a client result") and in AGENTS.md rule 1 ("Never trust a
client-reported hit, damage, position claim or cooldown"). Both hold at the request layer. They do not describe the physics layer, where the
server does read the client-simulated position: the gap between those statements and the code is H1, and
ARCHITECTURE section 4 should say so once the milestone is approved (exit criterion EC-11).

The repository holds no maximum character speed: a search of `src/` for walk speed finds nothing. A plausibility rule
therefore needs a movement budget as data, which does not exist yet.

Evidence from Studio that bears on the boundary, all developer-reported and recorded in
[DASH_INVESTIGATION.md](DASH_INVESTIGATION.md): in S10-8b the server reported the player as the network owner of the
character in every dash, and in S10-8 part A the server first saw client-owned movement 0.414 to 0.932 s after it made
the constraint. A check that compares positions has to tolerate that lateness, and the lateness was measured on a local
Studio server with no network latency.

### 2.5 Work streams and candidate work items (all Proposed)

Costs are relative estimates by the development agent (small, medium, large), not measurements. "Lune" means the
item's rules can be tested outside Studio as a pure module in `src/shared` (AGENTS.md rule 3); "Studio only" means that
only a human running Studio can test it. No code is proposed here.

**Stream A: defensive movement validation.** The server learns what movement was possible and stops accepting
combat inputs that depend on movement that was not.

| Item | What it would be | Alternatives | Cost | Test |
|---|---|---|---|---|
| A1 | A movement budget as data in `Config`: highest ground speed, vertical allowance, and a latency allowance, with the numbers set from measurement. | Read the Humanoid's speed properties at run time: rejected as a first choice because a client influences its own character's properties (which replicate is unverified). | Small | Lune (`check` on the config, as `Dash.check`) |
| A2 | A server record of the last position the server saw for each character and when, reset on respawn and removal, owned and cleaned up like every per-player entry. | Update only at combat entry points (nearly free, but blind between them, which is exactly where a teleport happens); a low-rate sampler on the one existing timer or on a heartbeat (catches more, adds a loop, and AGENTS.md prefers events); a sample at each hit moment only. | Small to medium | Lune for the pure record, Studio only for the wiring |
| A3 | A pure plausibility rule: given the last seen position, the time elapsed, the current position and the displacement a server action has authorised, say whether the movement was possible. Kept apart from `Hit` and `Block`, as the audit proposes. | Fold the check into `Hit.select` (rejected: mixes two rules and makes the hit tests depend on history). | Small | Lune |
| A4 | An authorised-displacement ledger: a dash's planned distance plus its tolerance during its window, and any displacement the server itself causes (the `PivotTo` correction at `Movement.luau:145`, harness teleports, respawn, and knockback once it exists). Without it the rule flags the server's own moves. | Disable the rule while any server-driven movement is active (simpler, but a hole of up to a dash's length of time). | Medium | Lune for the ledger, Studio only for coverage of every server-made move |
| A5 | A consequence policy. Options: log only; put the character back (the server already does this once at the end of a dash); refuse the action; remove the player from the server. | The first is the safest and is the Proposed start (RP-4). The last is a product and fairness decision for humans. Correcting positions can rubber-band honest players on a bad connection. | Small each | Studio only for feel |
| A6 | A dash start check against the last seen position (around `Combat.luau:453`), and, for the end, the bounded reconciliation window that COMBAT_AUDIT proposes under M1. The end part belongs to the dash investigation (section 3) and is not decided here. | Start the dash from the server's last seen position instead of the live one (changes what the dash feels like); leave the start unchecked and rely on A3 at the next hit. | Medium | Lune for the rule, Studio only for the timing |
| A7 | World bounds: reject a position outside the arena or below its kill plane. | Rely on the engine's kill plane alone. The bounds come from the arena, which Developer 2 owns; no number is proposed. | Small | Lune |

**Stream B: the combat geometry trust boundary.** What goes into `Hit.select` and `Block.blocks` comes from the server's
own record, not from the live client-simulated instance.

| Item | What it would be | Alternatives | Cost | Test |
|---|---|---|---|---|
| B1 | Derive hit origins and target positions from the plausibility-accepted position (A2 and A3) at lines 184, 197 and 222 to 224 of `Combat.luau`, instead of the live `root.Position`. | Keep the live position and rely on A3 to flag the hit afterwards (weaker: the hit has already landed). | Medium | Lune for the rule, Studio only for the adapter |
| B2 | Facing. (i) Keep the character's look vector and bound how fast it may turn; (ii) take an aim direction with the attack request and validate it as the dash aim is validated (a contract change, through a pull request both developers see, as for the ability slot in [ABILITY_ARCHITECTURE.md](ABILITY_ARCHITECTURE.md) section 5); (iii) derive facing from the server's own record of movement and aim. | (i) is cheapest and leaves facing client-driven; (ii) adds a field every attack must send and is the only one that makes facing intent the server owns; (iii) is the most work and the most invasive. The same choice applies to the block arc. | Medium to large | Lune for the validator, Studio only for feel |
| B3 | A bounded, timestamped position history per fighter, so a hit is evaluated at the server's record of the hit moment instead of "a frame or so after" it (the shortcut stated at `Combat.luau:27` and 28). | Evaluate at resolution time and accept the offset (today). | Medium (memory bounded per fighter, cleanup on removal) | Lune for the buffer |
| B4 | Rewind to the attacker's perceived time (lag compensation). | Not built, and no latency problem has been measured (D-010 in [DECISIONS.md](DECISIONS.md) sets the same bar for client-side hit detection: revisit only with measured latency problems). It favours the attacker and needs a bound on how far back it may go. | Large | Studio only, at real latency |
| B5 | Aimed abilities derive their origin from the server's own character from the start (the T1.0 review note 2 in [TASKS.md](TASKS.md) says so). Projectiles and zones, when built, are server-owned objects. | Letting the client send an origin: rejected by the same note and by the architecture. | Built into T1.6 | Lune for the validator |

**Ownership options** (they cut across both streams). Whether the server should own a character's physics for some or all
of the time is the largest design choice in H1. The dash investigation records that ownership changes on a player's
character are the most fragile area on Roblox and that a flip can show as a hitch for the player; that is an assessment in
that document, not a measurement. S10-8c is the first measurement of what the server sees when it owns the character, and
it is temporary and scripted.

| Option | What it is | Cost | Effect on feel | Evidence it needs |
|---|---|---|---|---|
| O1 | Keep client ownership; add stream A and B1 on top. | Medium | None | Shadow-mode data (RP-4), real-latency data |
| O2 | O1, plus server ownership of the character only during a dash. | Large | A possible hitch on each ownership flip (unmeasured) | S10-8c, a repeat of the dash tests, two-player and latency tests |
| O3 | Server ownership of the fighters during a match. | Very large | Input latency on all movement (unmeasured), a different game feel | A prototype and a playtest; nothing supports this yet |
| O4 | A server-authoritative character controller with client prediction and reconciliation. | Very large | Depends on the implementation | Out of scope for the Phase 1 slice |

The Proposed order (RP-4): A1 to A5 in log-only mode, then B1 and B2, then decide on B3, B4 and the ownership options from
the data. Nothing in O2 to O4 should be started before S10-8c to S10-8e are reported and the dash decision is made.

### 2.6 Entry gate: what "before public multiplayer testing" means in this repository

Developer 1's decision uses the words "public multiplayer testing". The repository does not define them. The nearest
existing language, quoted from the files named:

- [COMBAT_AUDIT.md](COMBAT_AUDIT.md) section 1, table columns "Blocks a restricted internal playtest" and "Blocks a
  public or competitive release": H1 is "No (documented shortcut)" for the first and "Yes" for the second.
- COMBAT_AUDIT section 2, H1: "Merge blocker: not for a restricted Phase 1 internal playtest with known people. Yes for
  any public release."
- [MERGE_READINESS.md](MERGE_READINESS.md) section 4: H1 and M1 are "design work, only for a public or competitive
  release", cleared "before such a release, not before an internal playtest". Section 5: "Ready for a public release:
  no (H1, M1)."
- [RETURN_CHECKLIST.md](RETURN_CHECKLIST.md) Part 3, row 5: "H1 and M1 only matter for a public release", needed
  "before any public release".
- [DASH_INVESTIGATION.md](DASH_INVESTIGATION.md) section 6, item 3: the evidence does not require the zero-movement
  question for "a restricted internal playtest"; COMBAT_AUDIT "lists the security conditions for anything public".
- The code carries the same deferral: `src/server/Movement.luau:28` to 30 ("Revisit with anti-exploit work (a later
  phase)") and `docs/ARCHITECTURE.md` section 6 ("a general anti-exploit pass is later work").
- [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md) names "Phase 8: Multiplayer validation" (network and performance
  testing at 8 to 12 players) and "Phase 10: Private beta". Neither defines who may take part.

So the repository separates a "restricted internal playtest with known people" from "any public release" and says nothing
about the cases between them: friends of friends, a link shared in a group, a published place that is not listed, a
"private beta". **Proposed definition (RP-3), for Developer 1 to accept or change:** public multiplayer testing is any
session in which a participant is neither one of the two developers nor a person they personally know and trust, or in
which the place can be reached by anyone who was not individually invited. Under this definition a published experience,
however it is named, counts as public the day a stranger can join.

**Proposed gate (RP-2).** Before the first such session, every exit criterion of section 2.7 is either met, with
evidence recorded in this file's status table, or consciously accepted: Developer 1 records, in [DECISIONS.md](DECISIONS.md),
which exposure stays open, why, and for how long. An acceptance that is not recorded does not count, so a lapse cannot be
silent.

### 2.7 Exit criteria (Proposed)

Each criterion is measurable and tagged. "Lune" can be checked by `lune run check` and `lune run test`. "Studio only"
needs a human to run it and report the result: until then it is not verified. Thresholds marked "to be set" depend on
data that does not exist yet and are not invented here. Sample sizes marked "Proposed" are the agent's, not derived.

| Criterion | What must be true | How it is measured | Tag |
|---|---|---|---|
| EC-1 | A pure plausibility rule exists. Its spec covers: a displacement exactly at the limit passes and just over it fails; a dash's authorised allowance applies only inside its window and the base limit returns when it ends; a respawn or a declared server teleport resets the reference; a first observation is accepted; NaN, infinite and negative-time inputs fail closed. | New spec under `tests/`; each assertion must be able to fail (AGENTS.md, Testing). | Lune |
| EC-2 | The new modules in `src/shared` do not touch `game`, `workspace` or `Instance`. | `tests/SharedPurity.spec.luau` passes. | Lune |
| EC-3 | If a position history is built (B3): the size is bounded, the oldest sample is evicted first, and a lookup works between samples, before the oldest and after the newest. | New spec. | Lune |
| EC-4 | The rules that feed on the positions are not weakened: `Hit.spec`, `Block.spec` and `Dash.spec` still pass with no assertion removed or loosened. | `lune run check` and a diff review of `tests/`. | Lune |
| EC-5 | Forged position before an attack. A test client, run by a human on the project's own application, moves its own character to just inside a target's range right before a `LightAttack`, from beyond the range plus the allowance. In N of N attempts the target takes no damage (N Proposed: 20). In log-only mode, each attempt appears in the log instead. | Report by a human, from Studio's Output. | Studio only |
| EC-6 | Forged dash start. A test client moves its character far from where the server last saw it and presses the dash key. The dash is refused or is measured from the server's record, and the character does not end beyond the allowed line plus tolerance. | Report by a human. | Studio only |
| EC-7 | No false positives. In a session of at least 10 minutes (Proposed) with real input (walking, running, jumping, falling, dashing, blocking, respawning, server-made teleports) no legitimate action is refused or corrected, at real latency on a published place with a second device. | Report by a human, with the measured round trip. The local Studio server has no latency (S10-7). Publishing is a human action (AGENTS.md). | Studio only |
| EC-8 | Cost. With 8 to 12 simulated players the new code does not exceed a budget the developers set (to be set; nothing is measured today). | Developer Console script CPU and the MicroProfiler server frame ([STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md), Performance procedures P1-P3; COMBAT_AUDIT section 6 lists what to measure). | Studio only |
| EC-9 | Cleanup. After 20 join, leave and respawn cycles (Proposed by the development agent; COMBAT_AUDIT section 6 asks for a repeated-respawn test without a number) the instance counts, connection counts and history sizes return to their starting values. | Report by a human. | Studio only |
| EC-10 | An independent review of the finished boundary, using the table in COMBAT_AUDIT section 4 as its checklist, leaves no High finding open, and the rows marked "Limited by H1" are updated or consciously accepted. | Codex review, rounds and dispositions recorded. | Review |
| EC-11 | The statements that describe the old behaviour are updated to match what is built: `docs/ARCHITECTURE.md` section 4 and the dash check paragraph, and the `-- shortcut` comments at `Movement.luau:28` to 36 and `Combat.luau:27` and 28. | Review of the pull request. | Review |
| EC-12 | Developer 1 records "complete" or "consciously accepted" for each stream (A and B) in `DECISIONS.md` before the first public multiplayer test. | The entry exists. | Human decision |

### 2.8 Dependencies

- **S10-8c, S10-8d and S10-8e (RD-7).** S10-8c is the only evidence about whether the server's view of movement, and the
  late observation, depends on who owns the character (it informs A2's latency allowance and the ownership options).
  S10-8d and S10-8e bear on whether a dash started from a fresh or a server-driven state moves at all, which the dash start
  check (A6) must not misread. None of them can show that a modified client is stopped (section 3).
- **The dash decision.** Keeping 14 studs and calibrating, accepting about 12, or changing the movement implementation
  ([DASH_INVESTIGATION.md](DASH_INVESTIGATION.md) section 4): the planned distance sets the dash allowance (A4), and option C
  overlaps the ownership options. RD-7 says the distance and thresholds do not change in the current verification.
- **The contract pull request** (ability slot, aim pair; [ABILITY_ARCHITECTURE.md](ABILITY_ARCHITECTURE.md) section 5), if
  facing becomes an aim intent (B2 option ii) or abilities send an origin hint. `Net/Contract.luau` is a shared interface
  that both developers must see in a pull request ([TASKS.md](TASKS.md), Ownership).
- **T1.0 and T1.6.** Aimed abilities and projectiles add geometry that enters the boundary. RD-8 leaves T1.0 decisions
  pending, so the milestone should not wait for them, but B5 applies the day an ability is built.
- **Developer 2's arena data** (bounds for A7, floor materials for the dash allowance). Developer 2's branches are read
  only, never changed, by this work.
- **A real-latency test environment** for EC-7. That means a published or otherwise reachable place and a second device,
  which is external-resource work that needs a human (AGENTS.md, "Human approval required before").

### 2.9 Risks

- **False positives hurt honest players.** Latency spikes, rubber-banding, falls and server-made moves can all look like
  teleports. The allowance has been sized on a local server with no latency, and the server's view of client movement was
  measured to lag by 0.03 to 0.93 s. Mitigation: log-only first (RP-4), numbers before enforcement, and the ledger in A4.
- **A second movement system.** A plausibility rule that knows too much about dashes, knockback and abilities becomes a
  parallel model of the game's movement. Keep it generic (a budget plus declared displacement).
- **Scope creep into lag compensation or server-owned movement.** B4 and O3 and O4 are large and unmotivated by any
  measurement. Do not start them without data.
- **The check inherits M1's lateness.** A check that reads a lagging position can pass movement it should not (section 3).
- **Aimed abilities enlarge the boundary before the milestone is built.** B5 is the cheap mitigation: derive origins on
  the server from the first ability.
- **Silent acceptance.** An exposure accepted without a recorded decision is forgotten. EC-12 and the gate wording exist
  for this.
- **The gate is undefined.** Until Developer 1 accepts a definition (RP-3), "before public multiplayer testing" depends on
  who reads it.
- **Studio cannot show an exploit by itself.** EC-5 and EC-6 simulate a forged client with the project's own test client;
  that proves the check fires, not that no other path exists.

### 2.10 Human decisions needed before work starts

1. Whether the milestone enters the roadmap, and under which placement and ID (section 2.1). This changes the roadmap.
2. The definition of "public multiplayer testing" (section 2.6).
3. The consequence policy for an implausible movement: log only, correct, refuse, or remove the player (A5).
4. Which parts of stream B belong in the gate and which are consciously accepted for now (B3 and B4 in particular).
5. The latency the game must tolerate, which sets the allowance (nothing decided; nothing measured).
6. Who runs and approves the published, real-latency test session (EC-7).
7. When Developer 1 authorizes work on any of this: RD-6 says none yet.

## 3. M1: the dash end check (stays inside the dash investigation)

Status: **Inconclusive.** The evidence is in [DASH_INVESTIGATION.md](DASH_INVESTIGATION.md) and is developer-reported
Studio data. Developer 1 decided (RD-2) that M1 stays inside that investigation and that no correction is implemented
until S10-8c, S10-8d and S10-8e provide sufficient evidence. **Nothing is implemented before they report, and no result of
S10-8c, S10-8d or S10-8e has been reported as of this document.** The dash distance and the acceptance thresholds are
unchanged (RD-7).

**What the evidence says today.** In S10-8 part A the server first saw client-owned movement 0.414 to 0.932 s after it made
the constraint and had seen 0 to 1.6 studs of 11.7 to 12.3 when the constraint ended; in S10-1v it had seen 0.5 to 1.2
studs. So the end check at `Movement.luau:136` compares an early position with the allowed line. That is a statement
about timing. It is not evidence that any dash exceeded its allowance: the recorded dashes were within it
(COMBAT_AUDIT, M1, "What this does not show"). The end check also allows a free 14 stud dash to finish up to 18 studs along
its line (14 plus the 4 stud tolerance) before it corrects anything.

**What evidence would justify a correction (Proposed criteria, for Developer 1 to accept or change once results exist).**

1. A dash whose final position, read by the v2 recorders, lies beyond the planned distance plus the tolerance, or off the
   line by more than the tolerance, while the position the server saw when its check ran was inside. That is movement
   that escaped the check by arriving late, shown on an honest client.
2. An S10-8c result that settles H2.4 ("the lateness disappears under server-owned physics") in one direction, with
   enough dashes to read: the candidate corrections (the audit's bounded reconciliation window, or server ownership during
   the dash, which is option C of [DASH_INVESTIGATION.md](DASH_INVESTIGATION.md) section 4) differ in cost, and which one
   is justified depends on the answer.
3. A reproduced zero-movement dash (S10-8e or S10-8d) for which the client recorder shows that the character moved and the
   server did not see it, which is the M1 mechanism at its extreme.

**What would not justify a correction by itself:** the distance shortfall (about 11 to 12 studs against 14), which is a
calibration question with its own options (DASH_INVESTIGATION section 4); a single unexplained zero-movement observation;
or a clean run, which proves nothing about a modified client.

**What the three remaining experiments can and cannot establish** (DASH_INVESTIGATION section 3, restated for M1):

| Experiment | Can establish | Cannot establish |
|---|---|---|
| S10-8c, temporary server-owned physics, scripted | Whether the late server view and the distance depend on client ownership; whether the dash works at all with the server as owner. | The cause of the S10-1 zero movement; anything about client streaming; real latency. A distance difference is information, not a recommendation. Whether a modified client is stopped. |
| S10-8d, first dash after a respawn | Whether the first dash on a fresh character is accepted, refused (and at which pipeline stage) or accepted without movement. | A rate: it is one dash per run. Anything about M1's timing. |
| S10-8e, S10-1's sequence under the client recorder | Whether the server-invoked path reproduces the zero movement, and if it does, what the client saw (constraint arrival, humanoid state, floor presence, anchored). | Anything about the real input path (that is S10-8b and S10-8d). Two clean replays would not disprove the original failure. |

**How the results would be read for M1 (Proposed reading, to be agreed with Developer 1 when results exist):**

| Result | Reading |
|---|---|
| S10-8c: with the server owning the character, the server sees the movement by the end of the constraint, and the dashes are within tolerance | H2.4 gains support (one run, one machine). The late view is then an effect of client ownership, and the reconciliation window and ownership during the dash become comparable corrections. No choice is made here. |
| S10-8c: the server still sees the movement late | H2.4 is contradicted. This would be unexpected when the server simulates the character, so check the recorders and the fixture first. The reconciliation window remains the audit's only proposal. |
| S10-8c: inconclusive (a gate failed, ownership not restored, another run holds the claim) | No reading. Rerun after cleanup. |
| S10-8d: refused, or accepted without movement | A reliability finding (hypotheses H1.7 and H4.3 in the investigation), not M1, unless the client moved and the server did not see it. |
| S10-8e reproduces the zero movement and the client recorder shows the character moved | The M1 mechanism at its extreme, for client-owned characters: strengthens M1. |
| S10-8e reproduces it and the client shows no constraint arrival, a non-ground state or a missing floor | A fixture or timing problem of the server-invoked path, not M1. |
| S10-8e does not reproduce it | The original failure stays an unexplained single observation. |

Security aspect: that the end check can be evaded by a modified client is part of H1 (section 2.4) and cannot be observed
in Studio at all (STUDIO_TEST_PLAN S10-7). The Studio parts above measure honest-client timing only.

## 4. M2: direct character destruction leaves a stale combat entry

Status: **technical debt**, tracked (RD-3). The detail is meant for [CHARACTER_LIFECYCLE_DEBT.md](CHARACTER_LIFECYCLE_DEBT.md),
a sibling document to be added in the same pull request as this one, and this section does not repeat it. The Studio
reproduction and regression procedure that RD-3 requires is not yet written: its home is that document, with its own
S-numbered entry to be added to [STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md). Where it sits in the code
(read at `694b53b`): the entry is removed by `remove` (`src/server/Combat.luau:111` to 123), called from the
`CharacterRemoving` connection (lines 324 to 329), from `onPlayerRemoving` (335 to 344) and at the start of `onCharacter`
(293). No code in the file listens for the character being destroyed or leaving the data model (a search for `Destroying`
and `AncestryChanged` finds nothing). Studio S9-4f covers a removed attacker's pending hit and does not show that the entry
goes away. Per RD-3, a Studio reproduction and regression procedure is prepared before any correction is implemented, and no
correction is implemented now. Reachability, per the audit: nothing in the game destroys a character today except the
harness; it becomes live with the first feature that replaces or destroys characters.

## 5. L1: every action republishes every fighter

Status: **priority set by Developer 1 (RD-4).** The focused implementation proposal and its acceptance criteria are in
[COMBAT_PUBLISH_PROPOSAL.md](COMBAT_PUBLISH_PROPOSAL.md). The priority is that changed-only attribute publishing comes
before any ability cooldown attribute is introduced: [ABILITY_ARCHITECTURE.md](ABILITY_ARCHITECTURE.md) section 5, item 5,
already recommends the same order, and the local function `settle` (`src/server/Combat.luau:254` to 259) calls the local function `publish` (lines 68
to 77, four `SetAttribute` calls) for every entry on every request from a registered player that reaches combat code (and
on every timer wake-up and character adoption). The audit's figure of about
11,520 calls a second at 12 players is a count of calls, not of replication, and the one percent of a core is an estimate
that was not measured. Nothing is implemented.

## 6. L2: a dead fighter repeats cleanup

Status: **tracked for a later lifecycle and performance remediation pass (RD-5).** Detail in
[CHARACTER_LIFECYCLE_DEBT.md](CHARACTER_LIFECYCLE_DEBT.md). The behaviour, read in the code: `sync` calls `reconcile` for
every entry (`src/server/Combat.luau:240` to 241), and `reconcile` calls `die` whenever the Humanoid's health is zero or below (lines
135 to 139), so a dead fighter that is still registered repeats the combo interruption, the movement stop, the publish and
the re-arm (lines 125 to 131) on every sync until the respawn. It is bounded by the number of players and the respawn time
and accumulates nothing.

Conditions that would pull it forward (Proposed):

- **Anything that attaches a side effect to `die`.** Kill credit, a death event, a reward, a reaction cleanup (T1.7) or an
  ability's pending effects. The repetition would then repeat the effect, which is a correctness problem and not a cost.
  This is the strongest trigger.
- **A longer dead period.** D-019 leaves the respawn time and any custom respawn flow undecided, and Q-02 (match structure)
  could keep fighters dead until a round ends. The repeated work is bounded by the dead time, so a longer one raises it.
- **Measured cost.** The profiling of STUDIO_TEST_PLAN P1 to P3 (COMBAT_AUDIT section 6 lists what is still to be measured) showing the repeated `die` among the costs at 8 to 12
  players with several fighters dead.
- **L1 landing.** Changed-only publishing makes the repeated publish cheap but leaves the repeated movement stop,
  interruption and re-arm, so the remaining cost is worth re-measuring then.

## 7. Status of each finding's remediation

Status words as in [MERGE_READINESS.md](MERGE_READINESS.md): **Implemented**, **Automated tests passed**, **Independently
reviewed**, **Studio verified** (a human ran it and reported it), **Human playtested**, **Approved for integration** (a
developer said so in chat), **Blocked**, **Inconclusive**. Today none of the five remediations is implemented, so no
level above "Implemented" can have been reached.

| Finding | Remediation (all Proposed) | Implemented | Automated tests passed | Independently reviewed | Studio verified | Human playtested | Approved for integration | Blocked or Inconclusive |
|---|---|---|---|---|---|---|---|---|
| H1 | Milestone CSR: streams A and B (section 2) | no | no | no | no | no | no | Not started by instruction (RD-6); the milestone is not yet accepted into the roadmap, and several items wait on S10-8c to S10-8e and the dash decision |
| M1 | A correction of the dash end check, decided only after the dash investigation | no | no | no | no | no | no | **Inconclusive**: S10-8c, S10-8d and S10-8e have not been run, so there is nothing to decide on |
| M2 | A removal path for a destroyed character, after a reproduction and regression procedure exists | no | no | no | no | no | no | Not started by instruction (RD-6); the procedure comes first (RD-3) |
| L1 | Changed-only attribute publishing | no | no | no | no | no | no | Not started by instruction (RD-6); the proposal is [COMBAT_PUBLISH_PROPOSAL.md](COMBAT_PUBLISH_PROPOSAL.md) |
| L2 | An early return in `die` for an already dead fighter | no | no | no | no | no | no | Deferred to a later pass (RD-5) |

"Automated tests passed" is "no" because no remediation code exists to test. The existing tests (`Hit.spec`, `Block.spec`,
`Dash.spec` and the rest) pass or fail independently of this table and say nothing about these findings: they test the pure
rules on supplied numbers, and the audit records that none can test engine-level ownership, `Combat.luau` or `Movement.luau`.

## 8. Proposed rows for `docs/TASKS.md`

Proposed only: this file does not edit TASKS.md. The format is that of the Phase 1 table (ID, Task, Owner, Depends on,
Acceptance, Status). `T1.12` to `T1.14` and `CSR.1` to `CSR.7` clash with no ID on `main` or on any branch checked
(`git grep` over `docs/TASKS.md` on every remote branch, and over the working tree, found no `T1.12` to `T1.19`, no
`T2.` to `T9.` and no `CSR`). Another document written in parallel may claim the same numbers, so reconcile before adding. If Developer 1
prefers option B or C of section 2.1, renumber the `CSR` rows accordingly.

Add under Phase 1 (these are maintenance of code that exists on the stack):

| ID | Task | Owner | Depends on | Acceptance (summary) | Status |
|---|---|---|---|---|---|
| T1.12 | Changed-only attribute publishing in `publish` and `settle` of `Combat.luau` (audit finding L1), before any ability cooldown attribute is added | D1 | T1.5 | The criteria in `docs/COMBAT_PUBLISH_PROPOSAL.md`; a Studio count of `SetAttribute` writes before and after, reported by a human | todo: proposal only, no code; priority decided by Developer 1 on 2026-12-19; implementation not yet authorized (RD-6); must come before the cooldown attributes of T1.6 |
| T1.13 | Studio reproduction and regression procedure for a destroyed character (audit finding M2), then the correction | D1 | T1.11 | The procedure in `docs/CHARACTER_LIFECYCLE_DEBT.md`, with its S-numbered entry added to `docs/STUDIO_TEST_PLAN.md`, reproduced by a human; the correction only after that and after Developer 1 authorizes it | todo: tracked as technical debt in `docs/CHARACTER_LIFECYCLE_DEBT.md`; no code changed |
| T1.14 | Lifecycle and performance remediation pass (audit finding L2, and whatever the P1 to P3 profiling adds) | D1 | T1.13, Studio profiling P1 to P3 | A decision on the pass after the conditions in `docs/AUDIT_REMEDIATION.md` section 6 | todo: deferred by Developer 1's decision of 2026-12-19; outside the Phase 1 exit |

Add as a new section "Combat security remediation (milestone CSR, Proposed)" only after a human accepts section 2.1:

| ID | Task | Owner | Depends on | Acceptance (summary) | Status |
|---|---|---|---|---|---|
| CSR.1 | Accept the milestone, its placement and ID, and the definition of "public multiplayer testing" | H (Developer 1 decides) | none | A recorded decision in `DECISIONS.md`; the roadmap updated by a human | todo: Developer 1 decided on 2026-12-19 to create a tracked milestone; placement, ID and gate definition are Proposed in `docs/AUDIT_REMEDIATION.md` section 2 |
| CSR.2 | Movement budget as data, the pure plausibility rule and a log-only adapter (stream A, items A1 to A5 in log-only mode) | D1 | CSR.1, S10-8c to S10-8e results, the dash decision | EC-1, EC-2, EC-4 pass in Lune; shadow-mode log reported by a human from a session | todo: not started; no production code change is authorized yet |
| CSR.3 | Dash start check against the server's last seen position, and the end-of-dash reconciliation shared with M1 (A6) | D1 | CSR.2, the M1 evidence | EC-6 reported by a human; no regression of S10-1 to S10-6 | todo: not started |
| CSR.4 | Server-derived hit origin, target positions and facing (B1, B2, B5), with a contract proposal if facing becomes an aim intent | D1 | CSR.2, the contract pull request (`docs/ABILITY_ARCHITECTURE.md` section 5) | EC-4 and EC-5; the contract change seen by both developers | todo: not started |
| CSR.5 | Decide on position history, rewind and the ownership options (B3, B4, O2 to O4); build only what the decision names | H and D1 | CSR.2 data, the S10-8c result | A recorded decision; EC-3 if a history is built | todo: not started |
| CSR.6 | Forged-client Studio procedures and a real-latency session on a published or reachable place | H runs, D1 writes the procedure | CSR.2; human approval for anything published | EC-5 to EC-9 reported by a human | todo: not started |
| CSR.7 | Independent review and the gate record: "complete" or "consciously accepted" for each stream | D1 and Codex | CSR.2 to CSR.6 | EC-10 to EC-12 | todo: not started |

M1 gets no new row (RD-2): it stays inside T1.4 and T1.11 and the dash investigation. When S10-8c, S10-8d and S10-8e are run
by a human, their results are recorded in the T1.11 row and in the Studio verification log, as the earlier S10 results were.

## 9. What is verified, and what is not

- **Read by the development agent in this session, at commit `694b53b`:** `src/server/Combat.luau`,
  `src/server/Movement.luau`, `src/server/Actions.luau`, `src/shared/Hit.luau`, `src/shared/Block.luau`,
  `src/shared/Dash.luau`, `src/shared/Config/Dash.luau`, the contract's request validation, and the documents linked
  above, except the two sibling documents named at the top, which this file does not claim to have read. Every file and
  line reference to code in this file was read there.
- **Not run:** no Studio test, no `lune run check` and no `lune run build` was run for this document. No Studio result is
  claimed here. The Studio figures quoted (the server's late view of client-owned movement, the dash distances) are
  developer-reported data copied from [DASH_INVESTIGATION.md](DASH_INVESTIGATION.md), not re-measured.
- **Unverified engine behaviour,** with the measurement that would settle each:
  - That a modified client can write its own character's position and facing and have the server read them. Settled only
    by a forged-client test (EC-5, EC-6), and it is the audit's reasoning today.
  - Which Humanoid properties a client can change and have replicate. A forged-client test and a read of the server's view.
  - Whether server ownership removes the late server view and what it does to the dash distance. S10-8c.
  - How much a network ownership flip costs in feel. S10-8c repeated with a human playing, then a playtest.
  - The server's lateness at real latency. A published place with a second device and the v2 recorders (EC-7).
  - The CPU cost of any of the candidate items. The Developer Console and the MicroProfiler at 8 to 12 players (EC-8).
- **Estimates, not measurements:** every cost label in section 2.5, the L1 figures quoted from the audit, and all proposed
  sample sizes and durations.
