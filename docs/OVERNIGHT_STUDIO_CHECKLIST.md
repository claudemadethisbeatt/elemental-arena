# Overnight Studio checklist (Phase 1: T1.1 to T1.5)

One ordered list of every manual Studio test for the combat features built so far, with the branch each one
needs. **S7 passed and S8 conditionally passed (developer-reported, 2026-12-19; see the verification log); S9 to S11 have not been run.** Agents cannot run Studio; a result counts only when a human
runs the test and reports it (typed, not a button), and the agent then records it in the "Studio
verification log" in [TASKS.md](TASKS.md). This file orders and summarizes; the scripts, the exact
expected output and the failure conditions are in [STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md), in the section
named for each test, **as it is on the branch you are running** (each branch's plan contains the sections
for its own task and the ones under it).

Every number the tests expect (damage, timings, distances, cooldowns) is a **Temporary agent default**
(docs/DECISIONS.md), not a design decision. Tests check that the code does what the config says, and the
"feel" notes are what the developers need to tune it.

## 0. Why the branch matters

The five tasks are stacked, each branch on the one below it:

```
main
 └─ go/combat-core        T1.1  PR #5   combat core: health, death, respawn, cleanup (merged 2026-12-19, S7 passed)
     └─ go/input-system   T1.2  PR #7   input map, ActionRequest with seq, replay gate
         └─ go/light-combo        T1.3  PR #8   four-stage light combo, server hit volumes
             └─ go/directional-dash  T1.4  #9  directional dash with wall sweep
                 └─ go/blocking          T1.5  #10  held directional block
```

A later branch contains all earlier code, but **some expectations change as features land**, so a test is only
valid on its own branch (or says it holds on later ones):

| Test | Valid on | Why it is branch-specific |
|---|---|---|
| S7-3 item 1 (S6 counters: `Invalid = 3`, `Unhandled = 2`) | `go/combat-core` and `main` only | From `go/input-system` on, `Server/Actions` registers a handler, so valid requests count as `Executed`, `Refused`, `Stale` or `NoExecutor` and never `Unhandled`. Use S8-4 there. |
| S8-1 (real click timings, 0.70 s cooldown) | `go/input-system` only | From `go/light-combo` on, a click is the combo, with different timings. |
| S8-2 to S8-4 (sequence rules, counters) | `go/input-system` and later | They use `LightAttack` and `Ability`; their numbers do not depend on combo timings. |
| S6, S8 requests named `Ability` | all branches | `Ability` is the action with no executor in Phase 1 (T1.6 gives it one), so those scripts stay valid. |
| S7-1, S7-2 (health, death, respawn, leaving) | all branches | They use only the debug commands `damage` and `act`. |
| S9 | `go/light-combo` and later | The combo and hit volumes. |
| S10 | `go/directional-dash` and later | The dash. |
| S11 | `go/blocking` only | The block. |

## 1. Before the first test (once)

1. Open the development place (the experience called `Elemental Arena (Dev)`, kept private; S0) in Studio. Keep a
   backup of the place file outside the repository, as S0 says. Never commit a place file.
2. In a terminal at the repository root, with nothing uncommitted:

   ```powershell
   git status --short
   git fetch origin
   ```

   `git status --short` must print nothing.
3. Rojo 7.7.1 and the matching Studio plugin installed (S1).

**Switching to each branch below** (do this between sessions, never while a Play session runs):

```powershell
git switch <branch>
git pull --ff-only
rojo serve --port 34880
```

Use the default port instead (`rojo serve`) only if nothing else uses 34872. In Studio, Rojo plugin >
**Connect** (enter `34880` if you used it). **Pass the connection check first:** the plugin must name project
`elemental-arena`. If it lists other files (for example `ReplicatedFirst.First`), it is connected to another
project's server: disconnect and stop. Read the change list before accepting it: it may add, change and remove
only items under `ReplicatedStorage.Shared`, `ServerScriptService.Server` and
`StarterPlayer.StarterPlayerScripts.Client`; anything in Workspace or elsewhere, stop and report. When
you switch branches, files that exist on one and not the other are added or removed there; that is expected.
Between branches: stop Play, disconnect the plugin, stop `rojo serve` (Ctrl+C), then switch.

## 2. The sessions, in dependency order

If a test in a session fails, **stop, keep the Output text, and report before going on**: every later
session builds on the earlier ones, so a failure upstream makes downstream results doubtful.

| Session | Branch | PR | Tests | Players | Time |
|---|---|---|---|---|---|
| A | `go/combat-core` | #5 (merged) | S7-1, S7-2, S7-3: **done, passed 2026-12-19 (developer-reported)** | 1, then 2 | 20 min |
| B | `go/input-system` | #7 | S8-1 to S8-4 and the regressions: **done 2026-12-19, conditional pass (developer-reported)**; still open: S8-R in the plan | 1, then 2 | 10 min left |
| C | `go/light-combo` | #8 | S9-1 to S9-4 (run S9-4 last) | 2 (local server) | 15 min |
| D | `go/directional-dash` | #9 | S10-1 to S10-6 and S10-3b | 1, part of S10-4 needs 2 | 30 min |
| E | `go/blocking` | #10 | S11-1 to S11-5, then the regression list | 1; S11-2, S11-3 and S11-5 need 2 | 35 min |

### Fast path (if time is short)

Session A is done (passed 2026-12-19, developer-reported). Run everything else
on `go/blocking` only: S8-2 to S8-4, S9-1 to S9-4, S10-1 to S10-6, S10-3b and S11-1 to S11-5 are all valid there.
You lose S8-1 (it needs `go/input-system`) and the ability to tell which task a failure belongs to: a failure
on `go/blocking` is then re-run on the branch of its own section before anyone concludes where the bug is.

### Session A: `go/combat-core` (T1.1)

**Status: passed** (developer-reported 2026-12-19, `go/combat-core` at `3621461`), and PR #5 is merged. Keep this section for a rerun after any later change to T1.1.

Preconditions: sessions run in a **fresh Play** for S7-1, and a **2-player local server** (Test > Clients and
Servers: 2 Players, Start) for S7-2.

| Test | Mode and context | Expected (summary) | Failure |
|---|---|---|---|
| S7-1 one player | Play; client script, then server script (40 s) | Table in the plan: `Idle 100 100` start, damage 30 gives `70`, lethal gives `Dead 0`, a dead player takes 0, respawn is `Idle 100 100`; an action's cooldown is refused until its 6 s end and does not carry into a new life; external deaths reset. Client sees `CombatHealth 70`, `0`, `CombatState Dead`. | Any other line, red text. |
| S7-2 leaving | 2-player local server; server script; close player 2's window within 30 s | `true`, then `no such player`, and **no red text in the server Output through the 42 s mark**. | Red text; "FAILED TO RUN" means nothing was tested: repeat. |
| S7-3 unchanged items | Play; S6 steps 1 to 3 | **`Invalid = 3`, `Unhandled = 2`, no `Accepted`, no `Throttled`** (this holds only here: no handler is registered yet). Sync boundaries as S1. S4 (two players, close one): no server errors. | Any other count. |

### Session B: `go/input-system` (T1.2)

Preconditions: needs T1.1 working (S7). Fresh **Play** for S8-1, S8-2 and S8-4; S8-3 continues S8-2's session.

| Test | Mode and context | Expected (summary) | Failure |
|---|---|---|---|
| S8-1 real input | Play; client script, then **click the left mouse button in the 3D view** | `Attacking` at +0.00 s, `Recovering` about 0.30 s later, `Idle` about 0.40 s after that (0.70 s total); fast clicks never start closer than 0.65 s; clicks on the Command Bar do nothing. | Red text; a click that does nothing; `Attacking` twice in a row; timing off by more than 0.3 s. |
| S8-2 sequence rules | Play; client script (about 4 s, do not click) | `Executed=0 Refused=0 Stale=0 NoExecutor=0`, then `Executed=1 ...`, then `Executed=1 Refused=0 Stale=2 NoExecutor=1`, then `Executed=2 Refused=1 Stale=2 NoExecutor=1`. | Any other number. |
| S8-3 lock-out and recovery | continue S8-2's session | A click within 20 s of S8-2 does nothing and `Stale` is 3; after 35 s a click attacks again (`Executed` is 3). | The late click still does nothing, or the early click attacks. |
| S8-4 pipeline counters | Play, fresh; S6 steps 1 and 2, then step 4 | `Accepted = 2`, `Invalid = 3`, `NoExecutor = 2`, no `Unhandled`; then after the 50-request loop `Throttled` about 40, `Accepted` about 12. | Any `Unhandled`; red text. |

### Session C: `go/light-combo` (T1.3)

Preconditions: **2-player local server** (Test > Clients and Servers: 2 Players, Start); touch nothing in either
window; every script runs in the **Server** context and respawns both players itself. Optional, before any of
them: `workspace:SetAttribute("ShowHitboxes", true)` draws the hit wedge in red for 0.3 s (set it back to `false`
afterwards); it changes no result.

| Test | Expected (summary) | Failure |
|---|---|---|
| S9-1 a full combo (8 s) | Four clicks `true`; B's health `94`, `88`, `81`, `71` at about +0.10, +0.42, +0.76, +1.12 s; B stunned after the fourth hit and Idle about 0.5 s later. | Red text; health steps other than 6, 6, 7, 10; two health lines for one click; a hit more than 0.3 s from its time. |
| S9-2 held and refused (7 s) | Clicks `true`, `true` (held), `false`; health `94` then `88` (exactly two hits); then `true`, `false`, and `82`. | A third hit; click 3 `true`; click 5 `true`. `INCONCLUSIVE` is not a failure: run again. |
| S9-3 hit volume (12 s) | Eight `ok` lines: hit, miss, miss, hit, miss, hit, miss, miss; `0 failures`. | Any `FAIL`; a refused attack makes that line meaningless (report it). |
| S9-4 interruptions and leaving (25 s, **run last**) | Every part matches its "expect" note; no `INCONCLUSIVE`; the last part kicks player 1 and the disconnect message is the test. | Any mismatch in a conclusive part; an event line saying `did NOT fire`; red text. |

Not observable in Studio (S9-5): that a timer is gone when a player leaves mid-swing (code review only).

### Session D: `go/directional-dash` (T1.4)

This is the first test that depends on the engine's physics. **Read S10's introduction in the plan first**: the
character must be unanchored and untouched while a script runs, the ground must be open and flat with 20
studs free on every side (an empty baseplate place is ideal), and distances can differ by 3 studs from the
nominal ones through the engine, so the scripts print the numbers: report them, not only pass or fail.
Run in the **Server** context unless noted. One player unless noted.

| Test | Expected (summary) | Failure |
|---|---|---|
| S10-1 directions (12 s) | Five `ok` lines: moved about 12 (planned 14; the window is 9 to 15, DC-1) along the asked direction, sideways under 2, `Dashing` about 0.25 s, `peak` under 100 (about 67), `rise` under 1, `residual` near 0, constraint gone, `CombatDashDirection` correct and gone afterwards. | Any `FAIL`; a dash of 25 studs or more; sliding afterwards; rising or tilting. |
| S10-2 refusals (12 s) | Every line `ok`: true only for the first dash, the light attack as the dash recovers, the dash after the cooldown, a lone light attack, and the dash after a stun. | Any `FAIL`; a dash starting while attacking or recovering; a second dash before 1.2 s. |
| S10-3 walls (20 s) | Six `ok` lines (no wall 9 to 15; wall at 10 studs 5 to 9.5; at 5 studs 1.2 to 4.5; refused at 1.8 and at 1.1; a wall 1.1 behind does not stop the dash), `ok` for the follow-up dash after each refusal. | A character in or through a wall; a refused dash that moves anything or spends the cooldown. |
| S10-4 interruptions (20 s) | a stun in the middle: moved 4 to 12, residual under 5, constraint gone; b death: constraint gone; c removal: no red text; d (**needs 2 players**): the dash stops at the other player (D-020) and that player is not launched, dragged or displaced (under 2 studs; peak horizontal under about 80, vertical under 25, spin under 20, rose under 3). | Red text; a constraint left behind; the other player flying. |
| S10-5 real input (Play, **one client window, real keys**) | Q dashes about 12 studs (planned 14, DC-1) the way the character faces, or moves; diagonal with D+W; three quick presses give one dash (`Executed` +1, `Refused` +2); a wall touching you refuses, 6 studs back gives a shorter dash; Q right after a click is refused and **not queued**. | A dash far past 14 studs; lifting, spinning, flinging; a dash through a wall; a queued dash; rubber-banding on every dash. |
| S10-3b shallow-angle walls (10 s) | `started=true` at 0, 5 and 10 degrees and `after` above 0.2 (never on the far side of the wall's face); report `moved` for 5 and 10 degrees. | `FAIL: crossed the wall`; red text; a character left inside a wall. |
| S10-6 a dash in the air (recorder plus real keys: Space, Q; about 2 min) | Each dash line shows moved 9 to 15, speed 0.1 s after the end under 5 (still airborne true for the dashes started in the air), speed afterwards under 5; the jumps with a dash rise within 1.5 studs of the plain jump. | The dash flattens or cancels the jump; the character keeps sliding. |

Report **how it feels** (too far, too short, snap or rubber-band at the end). These are the numbers the next
playtest tunes. S10-7 lists what Studio cannot show (an exploiting client, real latency).

### Session E: `go/blocking` (T1.5)

Run in the **Server** context. `ServerStorage.CombatDebug` has the commands `block` and `unblock`. S11-1 and S11-4
need one player; S11-2, S11-3 and S11-5 need two (S11-5: two client windows, the attacker driven by the script). The scripts
respawn the players they use.

| Test | Expected (summary) | Failure |
|---|---|---|
| S11-1 the block's own rules (22 s) | Every line `ok`, `0 failures`: raise from Idle; held state `Blocking`; second block, light attack and dash refused while held; release; cooldown 0.6 s from the press; ends by itself after 5 s; refused while attacking, recovering, stunned or dead; a stun breaks the guard. | Any `FAIL`; a block past 5 s; an action starting during a block. |
| S11-2 which hits it stops (2 players, 16 s) | Seven `ok` lines: loses 1.5 when facing the attacker, turned 70 and 79 degrees; loses 6 when turned 85, 90 or 180 degrees and when not blocking. | A 79 degree turn that takes full damage, or an 85 degree turn that is blocked. |
| S11-3 a combo against a block (2 players, 40 s) | Blocked: `4 requests accepted, B health 92.75, B state Blocking, B was stunned: false`. Back turned: `health 71, B state Idle, B was stunned: true`. Then a control (`third attack did 7 damage ... ok (stage 3)`) and a block between swings (`did 6 damage ... ok (stage 1)`, then `the next attack did 6 damage ... ok (stage 2)`). `INCONCLUSIVE` means run again; the block line counts only after an `ok` control. | Different health; a blocked finisher that stuns; an unblocked one that does not; a control that is not 7; a block line that is 7. |
| S11-4 lifecycle (15 s) | `Blocking`; new life `Idle`; with a 60 s `Block` cooldown running a real block is refused, and on the next life a block at once is `true`; dead state `Dead`. Then repeat with a second player who leaves while blocking: no red text. | Red text; a block or a block cooldown that survives a respawn. |
| S11-5 real input (Play, two client windows; the **attacker is driven by the script**, you touch only the defender's window, whose player the script names) | Holding F for about 4 s facing the attacker: lost 4.75 (1.5, 1.5, 1.75) and a hold under 4.9 s that ended by your release (4.9 s or more is INCONCLUSIVE: repeat with a 2 s hold); then lost 19 (6, 6, 7) with no block; F held then alt-tab: the block lasted under 3 s; then mashing F raises at most once per 0.6 s and never gets stuck. | A block that stays up past 5 s or after letting go; damage that does not match. |

**Regression on this branch** (the code under the block changed in T1.5, so re-run these on `go/blocking` once
S11 passes): S7-1 and S7-2 (health, death, respawn, leaving), S9-1 and S9-3 (the combo and hit volumes still
work), S10-1 and S10-2 (the dash still works), S8-4. Skip S7-3 item 1 and S8-1 (they are not valid here).
Not observable in Studio (S11-6): animation and sound (none exist yet), real latency, a client that spoofs its
facing.

## 3. What to send back

For each test, one line typed in chat: the id, the branch, **pass or fail**, and anything you saw that the
script did not say (a lag, a flicker, a number off by more than the plan allows). For a failure, paste the
Output text that is red and the printed lines around it. Nothing is recorded as passed without it. Template:

| Test | Branch | Result (you fill in) | Notes |
|---|---|---|---|
| S7-1 | `go/combat-core` | Passed (reported 2026-12-19, `3621461`) | Recorded in the Studio verification log in `docs/TASKS.md` |
| S7-2 | `go/combat-core` | Passed (reported 2026-12-19, `3621461`) | Player 2 closed about 6 s in; no server errors through 42 s |
| S7-3 | `go/combat-core` | Passed (reported 2026-12-19, `3621461`) | Counters `Invalid=3 Unhandled=2`, then `Throttled=40 Unhandled=12` |
| S8-1 | `go/input-system` | Conditional pass (reported 2026-12-19, `c8ddbb8`) | 7 cycles, shortest gap 0.77 s; click count, panel and key input, focus loss not confirmed (S8-R) |
| S8-2 | `go/input-system` | Passed (reported 2026-12-19, `c8ddbb8`) | Two runs, counters exactly `0/0/0/0`, `1/0/0/0`, `1/0/2/1`, `2/1/2/1` |
| S8-3 | `go/input-system` | Passed (reported 2026-12-19, `c8ddbb8`) | First attempt missed the window (inconclusive); repeat: `Stale 3`, then `Executed 3` after 35 s |
| S8-4 | `go/input-system` | Passed (reported 2026-12-19, `c8ddbb8`) | `Accepted 2 Invalid 3 NoExecutor 2`, then `Accepted 12 Throttled 40 NoExecutor 12` |
| S9-1 | `go/light-combo` | | |
| S9-2 | `go/light-combo` | | |
| S9-3 | `go/light-combo` | | |
| S9-4 | `go/light-combo` | | |
| S10-1 | `go/directional-dash` | | |
| S10-2 | `go/directional-dash` | | |
| S10-3 | `go/directional-dash` | | |
| S10-3b | `go/directional-dash` | | |
| S10-4 | `go/directional-dash` | | |
| S10-5 | `go/directional-dash` | | |
| S10-6 | `go/directional-dash` | | |
| S11-1 | `go/blocking` | | |
| S11-2 | `go/blocking` | | |
| S11-3 | `go/blocking` | | |
| S11-4 | `go/blocking` | | |
| S11-5 | `go/blocking` | | |
| Regression list | `go/blocking` | | |

## 4. What Studio might show that the code reviews could not

These are the places where an engine behavior the agent could not run decides the result. Each is a reason a
test above can fail while the code is "right on paper", and each names the knob to turn.

- **The dash may fall short or overshoot (T1.4).** It depends on whether the owner's physics lets a bounded
  `LinearVelocity` overcome the Humanoid's ground controller (`forceRampSeconds` in `Config/Dash`), and on
  whether `Blockcast` reports distance the way the code assumes. The scripts print the distances.
- **Momentum after the exit (T1.4).** Nothing in code guarantees zero speed after the constraint is destroyed,
  in the air or after an interruption; S10-1, S10-4 and S10-6 measure it.
- **A server correction on a client-owned character (T1.4).** If the end-of-dash check fires on a clean dash,
  the character snaps back; S10-5 asks you to report any snap.
- **Humanoid death events (T1.1).** `Humanoid.Died` can arrive after the health write that caused it; the code
  reconciles on every operation, and S7-1 F (external deaths) is the test.
- **Frame-sized timers (T1.3 to T1.5).** Studio timers are frame-sized, so a result that sits within 0.1 to
  0.2 s of an edge may flip between runs: run it again and report both.

## 5. Out of scope tonight

No merges, no publishing, no change to repository or Roblox settings. The place file is never committed. The
tests do not cover animation, camera, audio, UI, abilities, reactions or a match flow: none exist yet.
