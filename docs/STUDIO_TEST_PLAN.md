# Studio test plan

Agents cannot run Roblox Studio. Every check here is run by a human, who reports the result (pass,
fail, notes) in the task or pull request. Results of runs are kept in the "Studio verification log" in
[TASKS.md](TASKS.md). **S7 passed on 2026-12-19** (developer-reported, `go/combat-core` at `3621461`). **S8 conditionally passed on 2026-12-19** (developer-reported, `go/input-system` at `c8ddbb8`; S8-R1 to R5 and S4 reported completed without Output; see the verification log). S9 to S11 and the automated self-test (SA) have run through the harness (first full run 141 passed, 7 failed, 27 inconclusive; later runs targeted, see the verification log); their manual real-input checks S10-5, S10-6 and S11-5 have not been run.

| Kind | Who | Examples |
|---|---|---|
| Automated | CI and `lune run check` / `lune run build` | Format, lint, types, unit tests, Rojo build |
| Agent inspection | An agent reading code and docs | Reviews, architecture checks |
| Manual Studio | A human in Studio | S0-S3 |
| Multiplayer | A human, Studio local server with 2+ clients | S4, Phase 1 tests |
| Performance | A human, MicroProfiler / Developer Console | P1-P3 (Phase 8, sooner if something feels slow) |

## SA. Automated self-test (Studio only, one command, about 10 minutes)

`ServerStorage.CombatDebug` (Studio only) has the command `selftest`. It runs the server-side checks of S7-1,
S9, S10, S11, S12 (casting, `src/server/SelfTest/ElementalChecks.luau`: states and cooldowns, walls, dodging, blocks, a stunned or dead caster, a death while burning) and S14 (what clients are told, `src/server/SelfTest/PresentationChecks.luau`: ability, dash and block ready-at and status times in server time, events sent; S14-2 counts the swing, interrupted and dash events, and its dash step needs open floor) and S15 (the Inferno Brawler, `src/server/SelfTest/InfernoChecks.luau`: Ignition Fist, the flame finisher, Crimson Rush's lunge, which needs 14 studs of open floor ahead of the first player) in one go, in a fixed order, and reports every check by id. It is **manual** (nothing runs it
on its own; a live server never loads it) and **Studio only** (it refuses to run anywhere else). It changes
only the characters of the players in the test server, temporary Parts in the Workspace and the hook itself;
nothing is saved, published or sent. Players a test does not use are parked far away, anchored, and put back
when it ends (except in S7-1, which measures no positions and leaves them alone). Before each test that uses players the run waits (up to 15 s) until every player in the server has a living character that stays unchanged for 0.4 s. The scripts in S7 to S11 stay valid as the fallback, and are the way to look closer at anything
the self-test reports as inconclusive. Code: `src/server/SelfTest/`. Status: written; Codex reviewed it in five rounds (static reading, it ran the unit tests only): four asked for changes (round 1: 10 high, 9 medium; round 2: 6 high, 5 medium, 2 low; round 3: 3 high, 3 medium, 1 low; round 4: 1 high, 1 medium), and round 5 approved after confirming the last two fixes (TASKS T1.11). Every finding was fixed. **Later runs** (`a6fd4f5`, `976ed48`; developer-reported): all groups passed except S10-1, reworked and waiting for a rerun; details in TASKS T1.11. **First Studio run** (at `e06b9f8`, reported by Developer 1): 141 passed, 7 failed, 0 skipped, 27 inconclusive, verdict FAIL. S9-1, S9-2, S9-3, S10-2, S10-3b, S10-4 and S11-1 to S11-4f passed. The failures and inconclusive results were harness defects (respawns, `CharacterRemoving`, kick latency), one probable dash defect (the force bound), one design question (S10-4d) and one cause not yet known (S10-1 rise, the check now records a trace); the fixes and the rerun are in TASKS T1.11. Passes of the first run are not counted for anything the fixes touched.

**Setup.** Rojo connected (S1) and a flat place with 20 studs free around the spawn (an empty baseplate is
ideal; the dash checks measure distances). Test > Clients and Servers: **4 Players**, Start. Four players
let the three destructive checks all run (a player leaving mid-swing, mid-dash, while blocking): each kicks one player, and
the one that needs two players runs first. With fewer, the last ones are
reported as skipped. Touch nothing in the client windows while it runs.

**Run** in the **Server** context (Test tab, Current: button), pasting this one line. The first run asks for
every check to be printed (`verbose`), because the numbers it measures (hit times, dash distances) are what
the Temporary values are tuned from:

```lua
game.ServerStorage.CombatDebug:Invoke("selftest", "", { destructive = true, verbose = true })
```

Options (all optional; any other key, a malformed list or a prefix that selects nothing is refused before
anything runs): `only = { "S9", "S10-1" }` runs only the tests whose id starts with one of the prefixes (an id
boundary counts: `S1` does not select `S10-1`, and `S10-4` does not select `S10-4d`); `destructive = true`
also runs the three tests that kick a player, last; `verbose = true` prints every check.

**Reading it.** Every line starts with `[selftest]`. A test line is `[ok]`, `[SKIP]`, `[INCONCLUSIVE]` or `[FAIL]`
(its worst check), followed by indented lines for each check that was not a pass (all of them with `verbose`):
its id (`S9-1.damage_sequence`) and the numbers it saw. The last line is the verdict:

| Verdict | Meaning |
|---|---|
| `PASS` | Every check ran and passed. Only this counts as a pass. |
| `FAIL` | At least one check failed (including a test that raised an error or did not finish within 150 s and was cancelled): a project defect until shown otherwise. |
| `INCOMPLETE` | Nothing failed, but some checks were skipped (too few players, destructive tests not requested) or inconclusive (a timing window was missed, the engine did not deliver an event, a player left without being asked to, an error line that names no project script). **Skipped and inconclusive checks are never passes.** Re-run just those with `only`, or use the manual script. |

Each test also records two log checks for the error lines the engine logged while it ran (and between it and
the previous test): `.log_project` fails if a line names project code (`ServerScriptService.Server`,
`ReplicatedStorage.Shared`); `.log_other` is inconclusive if a line names neither, until a human classifies it
as a project defect or a Roblox internal message and writes the classification down (TASKS, Studio
verification log). Both are always recorded, so neither hides the other, and none is silently ignored.
Warnings are not errors. The last test, `RESTORE`, respawns everybody who is left, so its log checks cover the
end of the run too.

**What to send back:** on the first run the whole `[selftest]` output; after that the last line and every
`[selftest]` line that is not `[ok]`.

| Self-test id | Replaces (still valid as the manual fallback) |
|---|---|
| `S7-1` | S7-1 step 2 (server lines: damage, death, respawn, an action's states and cooldown, no cooldown across lives, external deaths) |
| `S9-1`, `S9-2`, `S9-3`, `S9-4` | S9-1 to S9-4 parts 1 to 5 |
| `S9-4f` (destructive) | S9-4 part 6: the attacker leaves around the hit moment (the swing is timed by the measured kick latency; `leaves_before_hit` counts only if the removal came first, `hit_follows_removal_order` holds either way) |
| `S10-1`, `S10-2`, `S10-3`, `S10-3b`, `S10-4`, `S10-4d` | S10-1 to S10-4 |
| `S10-4w` | S10-4 part d with a wall 10 studs ahead, behind B: a dash shortened by the wall still stops at B and does not push it (new; the force bound differs from the dash's own speed only when a wall shortens it) |
| `S10-4e` (destructive) | a player leaves in the middle of a dash (new) |
| `S11-1`, `S11-2`, `S11-3`, `S11-4` | S11-1 to S11-4 |
| `S11-4f` (destructive) | S11-4's second part: a player leaves while holding a block |

**Not covered, still manual** (they need a real client or a person): S7-1 step 1 (what a client sees
replicated), S7-2 (passed on `go/combat-core`; `S11-4f` covers leaving during the new block timer), S8-2 to S8-4
and S8-R (the request pipeline needs client requests), S4 step 3 (movement replication), S10-5, S10-6 and
S11-5 (real keys, a real dash in the air, a real `F` hold with two clients), and everything about how the game
feels. The `S9-5`, `S10-7` and `S11-6` items remain code review.

**Limits.** Studio timers are frame-sized, so a check that sits 0.05 to 0.2 s from a timing edge can flip;
re-run it with `only` before judging it, and report both runs. A test that needs an interruption inside a
short window (a stun, a death, a removal during the 0.10 s before a hit or the 0.25 s of a dash) first checks
that the window was still open and says inconclusive, with the time it measured, if it was not. Studio removes a kicked player about a second after the kick (first run: +1.03 s, twice), so `S9-4f` and `S10-4e` start their swing and dash a little before that after the kick (the latency measured in the run, 1.03 s by default, minus 0.03 s for the swing and minus 0.125 s for the dash) and then compare the real removal time with the hit moment and the dash; if the order still comes out wrong they say inconclusive and carry the measured time, and the manual script is the fallback. `S11-4f` checks the block was up before the kick. A player who leaves
without the test asking for it makes every check of that test inconclusive, and so does a player who is not
part of the test respawning or joining while it runs (`.isolation`; they are parked at once, but their first
moments were at the spawn). A setup step that failed does the same (`.setup`). If a respawn call has not returned (the final respawns took over 10 s, or a test was cancelled in the middle of one), the remaining tests of that run are reported as skipped and the next run is refused: restart the test server. The self-test respawns players
with `Player:LoadCharacterAsync`. Its pure part (`Report`) is covered by Lune tests; the Studio part is
checked by running it.

## S0. Create the development experience (once, T0.3)

Do not reuse any Project Convergence experience, universe or place.

1. In Roblox Studio: **File > New > Baseplate**.
2. **File > Publish to Roblox As...** > *Create new experience*. Name: `Elemental Arena (Dev)`. Owner:
   the account or group both developers agree on. Keep it **private**.
3. **Game Settings > Avatar**: Avatar type **R15**.
4. **Game Settings > Places > (place) > Configure Place**: Max players **12** (provisional target).
5. **Game Settings > Security**: leave *Allow HTTP Requests* off and *Enable Studio Access to API
   Services* off (nothing needs them yet).
6. Save a local backup outside the repository (for example `Downloads/Elemental-Arena-places/dev.rbxl`).
   Never commit place files.
7. Record the experience and place IDs for the developers privately. They are not secret, but they
   are not needed in the repo until code uses them.

A production experience is created later (before Phase 10), never by an agent.

## S1. Connect Rojo

1. Install the Rojo plugin in Studio matching Rojo 7.7.1 (Plugins > Manage, or `rojo plugin install`).
2. In the repo root: `rojo serve`.
3. In Studio: Rojo plugin > **Connect**. The default port is 34872. If another project's
   `rojo serve` already uses it, start this one with `rojo serve --port 34880` and enter `34880` in the
   plugin. Pass only if the plugin names project `elemental-arena`; if it lists other files
   (for example `ReplicatedFirst.First`), you are connected to another project: disconnect, do not accept.
4. **Read the change list before accepting.** It must touch only `ReplicatedStorage.Shared`,
   `ServerScriptService.Server` and `StarterPlayer.StarterPlayerScripts.Client`. If it lists anything
   in Workspace or elsewhere, stop and report.
5. Pass: the three folders exist with the files from `src/`.

## S2. Server boots

1. Press **Play** (or Run).
2. Output shows `[Server] ready` with no errors.
3. Explorer: `ReplicatedStorage.Remotes` exists and contains `ActionRequest` (RemoteEvent).
4. `workspace` has attribute `ServerReady = true`.

## S3. Client boots

1. During Play, Output shows `[Client] ready` with no warnings from `[Client]`.
2. `Players.<you>` has attribute `ClientReady = true`.

## S4. Two-player local server

1. **Test > Clients and Servers**: 2 players, **Start**.
2. Server window: one `[Server] ready`. Each client window: `[Client] ready`.
3. Both characters are R15 (`Humanoid.RigType == R15`), can see each other move, jump and walk.
4. Close one client: no errors in the server Output.
5. Stop the test: the Studio-owned map is unchanged after a Rojo sync and stop.

## S5. Ownership safety (after the arena blockout exists)

1. With the map in Workspace, run `rojo serve` and connect.
2. Confirm the change list does not include Workspace.
3. Make a trivial edit in `src/` (a comment), save, and confirm only that script updates.
4. The map is intact.

## S6. Network pipeline (rate limit, validation, dispatch)

`Server/Network` counts outcomes as attributes on each RemoteEvent, in Studio only.

1. Press **Play**. On the Test tab, switch **Current: Client**.
2. Paste into the Command Bar and run:
   ```lua
   local r = game.ReplicatedStorage.Remotes.ActionRequest
   r:FireServer({ action = "Ability", seq = 1 })          -- valid
   r:FireServer({ action = "DealDamage", seq = 2 })    -- unknown action
   r:FireServer("Ability")                               -- not a table
   r:FireServer({ action = "Ability", seq = 0 / 0 })      -- NaN
   r:FireServer(setmetatable({ action = "Ability", seq = 3 }, {}))  -- metatable is stripped in transit
   ```
3. Switch **Current: Server**. Select `ReplicatedStorage.Remotes.ActionRequest`, Properties >
   Attributes. Expected: `Invalid = 3`, `Unhandled = 2` (valid requests, but Phase 0 has no handler),
   no `Accepted`, no `Throttled`, no errors in Output.
4. Back on the client, run `for i = 1, 50 do game.ReplicatedStorage.Remotes.ActionRequest:FireServer({ action = "Ability", seq = 10 + i }) end`.
   Expected on the server: `Throttled` rises by roughly 40 (the burst is 10) and `Unhandled` by
   roughly 10.
5. Not observable yet: bucket cleanup on leave (code review only).
6. Branch dependence. The numbers in step 3 and 4 are those of `main` and `go/combat-core`, where no
   handler exists. From `go/input-system` on, a valid request reaches the `ActionRequest` handler
   (T1.2), so `Unhandled` stays 0 and `Accepted` counts the valid ones. See S8-4 for those numbers.

## S7. Combat core: health, death, respawn, leave (T1.1)

`Server/Combat` mirrors each fighter to attributes on the character (`CombatState`, `CombatHealth`,
`CombatMaxHealth`) and, in Studio only, creates `ServerStorage.CombatDebug`, a BindableFunction the
server Command Bar can call. Each script below is self-contained: paste it whole into one Command Bar
run. Use a fresh **Play** session for S7-1, and a 2-player local server for S7-2. The Command Bar context
(Client or Server) is the **Current:** button on the Test tab. Output shows both sides; filter it if needed.

**S7-1. One player (Play).**

1. Context **Client**. Paste and run. It prints what the client sees as the server changes things:
   ```lua
   local player = game.Players.LocalPlayer
   local function watch(c)
   	for _, n in { "CombatState", "CombatHealth" } do
   		c:GetAttributeChangedSignal(n):Connect(function()
   			print("client sees", n, c:GetAttribute(n))
   		end)
   	end
   end
   local c = player.Character
   print("client start", c:GetAttribute("CombatState"), c:GetAttribute("CombatHealth"), c:GetAttribute("CombatMaxHealth"))
   watch(c)
   player.CharacterAdded:Connect(watch)
   ```
   Expected: `client start Idle 100 100`.
2. Context **Server**. Paste and run; it takes about 40 seconds and prints one line per check:
   ```lua
   local hook = game.ServerStorage.CombatDebug
   local player = game.Players:GetPlayers()[1]
   local name = player.Name
   local function snap()
   	local c = player.Character
   	return string.format("%s %s %s", tostring(c:GetAttribute("CombatState")), tostring(c:GetAttribute("CombatHealth")), tostring(c:GetAttribute("CombatMaxHealth")))
   end
   local function newLife(old)
   	local deadline = os.clock() + 20
   	repeat task.wait(0.25) until (player.Character ~= old and player.Character and player.Character:GetAttribute("CombatState") == "Idle") or os.clock() > deadline
   end

   print("A start        ", snap())
   print("B damage 30    ", hook:Invoke("damage", name, 30), snap())
   task.wait(0.5) -- let the client receive 70 before the lethal hit
   local old = player.Character
   print("B lethal       ", hook:Invoke("damage", name, 500), snap())
   print("C dead takes 0 ", hook:Invoke("damage", name, 10))
   newLife(old)
   print("B respawned    ", snap())

   local spec = { state = "Attacking", activeSeconds = 2, recoverySeconds = 2, cooldownKey = "Test", cooldownSeconds = 6 }
   local t0 = os.clock()
   print("D act, act     ", hook:Invoke("act", name, spec), hook:Invoke("act", name, spec))
   local last
   while os.clock() - t0 < 4.6 do
   	local state = player.Character:GetAttribute("CombatState")
   	if state ~= last then
   		last = state
   		print(string.format("D state         %s at +%.1fs", state, os.clock() - t0))
   	end
   	task.wait(0.05)
   end
   print("D cooldown     ", hook:Invoke("act", name, spec))
   task.wait(1.8)
   print("D after 6s     ", hook:Invoke("act", name, spec))
   task.wait(4.6)

   local long = { state = "Dashing", activeSeconds = 1, recoverySeconds = 1, cooldownKey = "Long", cooldownSeconds = 60 }
   print("E act          ", hook:Invoke("act", name, long))
   local old2 = player.Character
   hook:Invoke("damage", name, 500)
   newLife(old2)
   print("E new life act ", hook:Invoke("act", name, long))
   task.wait(2.2)

   for i = 1, 2 do
   	local before = player.Character
   	before.Humanoid.Health = 0
   	task.wait(0.2)
   	print("F external death", snap())
   	newLife(before)
   	print("F respawned    ", snap())
   end
   print("S7-1 finished; check Output for red text")
   ```
3. Expected server lines:

   | Line | Expected |
   |---|---|
   | A | `Idle 100 100` |
   | B damage 30 | `30 Idle 70 100` |
   | B lethal | `70 Dead 0 100` |
   | C | `0` |
   | B respawned | `Idle 100 100` |
   | D act, act | `true false` (the second is refused: the `Test` cooldown, which starts with the action) |
   | D state | `Attacking at +0.0s`, `Recovering at +2.0s`, `Idle at +4.0s` (each within about 0.2 s) |
   | D cooldown | `false` (Idle, but the 6 s cooldown, counted from the start, is not over) |
   | D after 6s | `true` |
   | E act, E new life act | `true`, `true` (the 60 s cooldown did not carry into the new life) |
   | F, twice | `Dead 0 100`, then `Idle 100 100` |

   Expected client lines: `client sees CombatHealth 70`, `CombatHealth 0` and `CombatState Dead`
   after the lethal hit, then `CombatState` `Attacking`, `Recovering`, `Idle` during D. No red text anywhere.

**S7-2. Leaving mid-action (2-player local server: Test > Clients and Servers: 2, Start).**

1. Context **Server**. Paste and run:
   ```lua
   local hook = game.ServerStorage.CombatDebug
   local other = game.Players:GetPlayers()[2].Name
   local t0 = os.clock()
   print("G starting a 40 s action for", other, hook:Invoke("act", other, { state = "Casting", activeSeconds = 40, recoverySeconds = 1 }))
   print("G close the window of", other, "now (within 30 seconds)")
   local deadline = t0 + 30
   repeat task.wait(0.25) until not game.Players:FindFirstChild(other) or os.clock() > deadline
   if game.Players:FindFirstChild(other) then
   	print("G FAILED TO RUN: the player was still connected after 30 s, so nothing was tested")
   	return
   end
   print("G after leave  ", hook:Invoke("damage", other, 10))
   task.wait(math.max(0, 42 - (os.clock() - t0))) -- until after the original 40 s timer would have fired
   print("G finished; check Output for red text")
   ```
2. Expected: `true` for the action, then after the window closes `no such player`, and no red text in the
   server Output through the 42 s mark, when the action's original timer would have fired. A leaked
   timer is silent by design (it checks that its life is still current), so this proves only that
   leaving mid-action raises no error; the timer's cancellation itself is checked by code review.

**S7-3. Unchanged by T1.1.**

1. The network pipeline: repeat S6 steps 1 to 3. Expected `Invalid = 3`, `Unhandled = 2`, no
   `Accepted`, no `Throttled`. **This is the expectation on `go/combat-core` and `main`, where no
   handler is registered. On `go/input-system` and later, use S8-4 instead.**
2. Sync boundaries: after `rojo serve` connects, `ServerScriptService.Server.Combat`,
   `ReplicatedStorage.Shared.Fighter` and `ReplicatedStorage.Shared.Config.Combat` appear and nothing in
   Workspace changes. `ServerStorage.CombatDebug` exists only while a Studio test is running.
3. S4 (two players, close one) still shows no server errors.

Known: the stock Roblox health bar above a character does not follow `CombatHealth` (D-019).

## S8. Input and request sequencing (T1.2)

**Valid on branch `go/input-system` only.** From `go/light-combo` on, `LightAttack` is the combo and its
timings differ; use S9 there (the sequence checks S8-2 to S8-4 still hold, since their numbers do not
depend on attack timing, but S8-1 and the 0.70 s cooldown do not).

Branch `go/input-system` (based on `main`, which has T1.1: its Studio check S7 passed on 2026-12-19,
developer-reported; a failure here that looks like a fighter problem is worth re-checking with S7-1 on
this branch). `Server/Actions`
is the `ActionRequest` handler: sequence gate, then the `LightAttack` executor. In Studio only, it
counts outcomes as attributes on `ReplicatedStorage.Remotes.ActionRequest`: `Executed` (the action
started), `Refused` (the fighter refused it: dead, wrong state, cooldown), `Stale` (the sequence gate
dropped it), `NoExecutor` (valid, but nothing implements that action yet). `Accepted` still counts
what passed the rate limit and the payload check, before the handler. Use a fresh **Play** for S8-1, S8-2
and S8-4; S8-3 continues the session of S8-2 without restarting. Paste each script whole.

Revision note: the procedure was first issued for `c8ddbb8`. After that commit only documentation changed
(source identical): S8-1 now waits for the character, starts its clock at the first `Attacking`, and has
a focus-loss step 5; its failure criterion counts only eligible clicks. The changed S8-1 script has been
compile-checked only. Record the commit and the script revision a result was produced with.

Result (developer-reported 2026-12-19, `c8ddbb8`, original S8-1 script): **conditional pass**. S8-1 timings,
S8-1b respawn, S8-2, S8-3, S8-4, S8-M and the S7-1 and S7-2 regressions matched; the exact click count,
Command Bar and panel input, unbound keys, focus loss, clicks while dead, clicks after the S8-3 recovery and
multiplayer movement replication were not confirmed.
The evidence and the deviations are in the "Studio verification log" in [TASKS.md](TASKS.md). The
client-side checks are scripted in S8-R after S8-5. The revised S8-1 script has not been run in Studio.

**S8-1. Real input (Play).**

1. Context **Client**. Paste and run:
   ```lua
   local player = game.Players.LocalPlayer
   local t0, lastStart
   local function watch(c)
   	c:GetAttributeChangedSignal("CombatState"):Connect(function()
   		local state = c:GetAttribute("CombatState")
   		if state == "Attacking" then
   			t0 = t0 or os.clock() -- the clock starts at the first Attacking
   		end
   		local at = if t0 then string.format("+%.2fs", os.clock() - t0) else "before the first Attacking"
   		local gap = ""
   		if state == "Attacking" then
   			gap = lastStart and string.format("  (%.2fs after the previous Attacking)", os.clock() - lastStart) or ""
   			lastStart = os.clock()
   		end
   		print(string.format("state %-10s at %s%s", state, at, gap))
   	end)
   end
   watch(player.Character or player.CharacterAdded:Wait())
   player.CharacterAdded:Connect(watch)
   print("watching; click the left mouse button in the 3D view once, then stop touching it")
   ```
2. Click the left mouse button once in the 3D view (not on the Command Bar or any panel), whenever you
   like. Expected: `Attacking` at +0.00 s (the clock starts at the first one), `Recovering` about 0.30 s
   later, `Idle` about 0.40 s after that, so 0.70 s in all (each within about 0.2 s).
3. Click as fast as you can for three seconds. Expected: each `Attacking` line says it came at least
   0.65 s after the previous one (the cooldown is 0.70 s), and the state never goes `Attacking` twice in a
   row without `Recovering` between. `Idle` may be skipped in this output: a click that lands right at the
   end of the cooldown starts the next attack before `Idle` is published.
4. Click on the Command Bar and press keys there. Expected: no `Attacking`.
5. Focus loss. Hold the left mouse button down in the 3D view (one attack cycle starts), switch to
   another window with Alt+Tab while still holding, and release the button there. Return to Studio, wait
   2 s, and click once in the 3D view. Expected: one cycle for the held press, no `Attacking` line from
   the window switch or the release, and the click after returning starts a normal cycle (`Attacking`,
   `Recovering` about 0.30 s later, `Idle` about 0.40 s after that). `LightAttack` sends only on press, so
   this shows no repeated attacks and that later presses still work; it does not show a release being
   delivered or a stale entry being cleared. The release flush in
   `Client/Input` exists for hold actions (T1.5) and has no automated test (it needs
   `UserInputService`), so it is covered by code review and, here, only as far as press-only input
   allows.
6. Failure: any red text; an eligible click (the fighter is `Idle` and the 0.70 s cooldown is over) that
   never starts an attack (clicks during recovery or cooldown are meant to be ignored); `Attacking` twice
   in a row; an attack from a click on a panel, the window switch or the release in step 5; a timing off
   by more than 0.3 s.

**S8-1b. Death and respawn (supplemental, first run 2026-12-19; continue the S8-1 session).** Keep the S8-1
watcher running. Context **Server**, paste and run (standalone: do not paste it together with the client
watcher, which fails in Server context because `LocalPlayer` is nil there):
```lua
local player = game.Players:GetPlayers()[1]
local before = player.Character
print("killing", player.Name)
before.Humanoid.Health = 0
task.wait(0.3)
print("server sees", before:GetAttribute("CombatState"), before:GetAttribute("CombatHealth"))
repeat task.wait(0.25) until player.Character ~= before and player.Character and player.Character:GetAttribute("CombatState") == "Idle"
print("respawned", player.Character:GetAttribute("CombatState"), player.Character:GetAttribute("CombatHealth"))
```
Expected: `server sees Dead 0`, a client `state Dead` line, `respawned Idle 100`, no `Attacking` while dead, and,
after switching back to Client and clicking once, one normal cycle on the new character. Clicks while dead
are checked precisely in S8-R3.

**S8-2. Sequence rules (Play, fresh).**

1. Context **Client**. Paste and run. Do not click in the 3D view while it runs (about 4 s):
   ```lua
   local r = game.ReplicatedStorage.Remotes.ActionRequest
   local function counts()
   	return string.format("Executed=%d Refused=%d Stale=%d NoExecutor=%d", r:GetAttribute("Executed") or 0, r:GetAttribute("Refused") or 0, r:GetAttribute("Stale") or 0, r:GetAttribute("NoExecutor") or 0)
   end
   print("start       ", counts())
   r:FireServer({ action = "LightAttack", seq = 1000 })
   task.wait(1)
   print("1 first     ", counts())
   r:FireServer({ action = "LightAttack", seq = 1000 }) -- duplicate
   r:FireServer({ action = "LightAttack", seq = 999 }) -- stale
   r:FireServer({ action = "Ability", seq = 1001 }) -- a new number; no Ability executor in Phase 1
   task.wait(1)
   print("2 dup+stale ", counts())
   r:FireServer({ action = "LightAttack", seq = 1002 }) -- starts
   r:FireServer({ action = "LightAttack", seq = 1003 }) -- fighter is still attacking: refused
   task.wait(1)
   print("3 refused   ", counts())
   ```
2. Expected, in order:

   | Line | Output |
   |---|---|
   | start | `Executed=0 Refused=0 Stale=0 NoExecutor=0` |
   | 1 first | `Executed=1 Refused=0 Stale=0 NoExecutor=0` |
   | 2 dup+stale | `Executed=1 Refused=0 Stale=2 NoExecutor=1` |
   | 3 refused | `Executed=2 Refused=1 Stale=2 NoExecutor=1` |

   If a value is missing on the client, read the attributes on the server instead (Test tab, Current:
   Server, Explorer, `ReplicatedStorage.Remotes.ActionRequest`, Properties, Attributes).
3. Failure: any other number, any red text.

**S8-3. A counter far ahead only locks a player out for 30 s (continue in the session of S8-2).**

The server now remembers 1003. Your real client counter is still at 1, as if the client had fallen behind.

1. Click the left mouse button once in the 3D view. Expected: nothing happens, and `Stale` is now 3.
   Check with the `counts()` script above (paste it again with only `print("after click", counts())`).
2. Wait 35 seconds counting from the last line of S8-2, without clicking.
3. Click once. Expected: an attack starts (`Executed` is 3), because 30 s passed without an accepted
   request and the baseline restarted from your counter. Clicks keep working afterwards.
   If step 1 is done more than 30 s after S8-2 ended, it executes and the test is moot: do step 1 within
   20 s of the last S8-2 line, or start S8-2 again.
4. Failure: the click at step 3 still does nothing; the click at step 1 starts an attack (the gate
   is not working).

**S8-4. Request pipeline counters on this branch (Play, fresh; replaces S6 steps 3 and 4 here).**

1. Repeat S6 steps 1 and 2 (the five requests); then wait 1 s so the rate-limit bucket refills (the five
   requests all consume tokens, valid or not). Expected on the server: `Accepted = 2`,
   `Invalid = 3`, `NoExecutor = 2`, no `Unhandled`, no `Throttled`, no `Stale`.
2. Repeat S6 step 4 (the 50-request loop) once. Expected: `Throttled` about 40, `Accepted` about 12,
   `NoExecutor` about 12. No red text.
3. Why: both are `Ability` requests, which have no executor in Phase 1; every request is new to the
   sequence gate because the numbers rise (1, 3, 11 to 60).

**S8-M. Two players (supplemental, first run 2026-12-19; not the plan's S8-5).** Test > Clients and Servers:
2 players, Start. Context **Server** (the server window), paste and run:
```lua
local t0
local function watch(p)
	local function hook(c)
		c:GetAttributeChangedSignal("CombatState"):Connect(function()
			t0 = t0 or os.clock()
			print(string.format("%-8s %-10s +%.2fs", p.Name, tostring(c:GetAttribute("CombatState")), os.clock() - t0))
		end)
	end
	if p.Character then
		hook(p.Character)
	end
	p.CharacterAdded:Connect(hook)
end
for _, p in game.Players:GetPlayers() do
	watch(p)
end
game.Players.PlayerAdded:Connect(watch)
print("watching all players; click once in one client window, wait 2 s, then once in the other")
```
Click once in one client window's 3D view (if nothing prints, the first click only focused the window), wait
2 s, then once in the other; then click in both within about 0.3 s of each other. Expected: only the clicking
player's name prints `Attacking`, `Recovering` (about 0.30 s later) and `Idle` (about 0.40 s after that);
overlapping clicks give two independent cycles; the S8-R reader (Server context) shows `Executed` equal to the
attacks seen, `Stale 0`. Then run S7-2 in the same session. A refused extra click raises `Refused` only.

**S8-5. Not observable in Studio.** Removal of the sequence state when a player leaves (code review:
`Actions.start` connects `PlayerRemoving`). A gamepad binding (no gamepad binding is shipped).

**S8-R. Remaining checks after the first S8 run (about 10 minutes).** They cover what the first run did
not confirm: exact click counts, panel and key input, clicks while dead, focus loss and clicks after the
lockout. R5 repeats the first part of S8-2 only to reach a known baseline. The developer reported on
2026-12-19 that R1 to R5 were completed, without supplying Output: nothing from them is recorded as observed.

Use one fresh **Play** for R1 to R4. Paste each script whole, and do not retype them.

1. Context **Client**: paste and run the S8-1 watcher script (the current revision above).
2. Context **Client**: paste and run the click counter. It prints every left click that reaches the game,
   including clicks the game's own UI already used (`gameProcessed=true`); clicks on Studio's own panels
   never reach the game, which is expected:
   ```lua
   local UserInputService = game:GetService("UserInputService")
   local clicks = 0
   UserInputService.InputBegan:Connect(function(input, gameProcessed)
   	if input.UserInputType == Enum.UserInputType.MouseButton1 then
   		clicks += 1
   		print(string.format("click %d gameProcessed=%s", clicks, tostring(gameProcessed)))
   	end
   end)
   print("counting left clicks in the game view")
   ```
3. Context **Server**: this reader prints the counters. Run it whenever a step says "reader", about 2 s after
   the last click so the requests have arrived:
   ```lua
   local r = game.ReplicatedStorage.Remotes.ActionRequest
   for _, k in { "Accepted", "Invalid", "Throttled", "Unhandled", "Executed", "Refused", "Stale", "NoExecutor" } do
   	print(k, r:GetAttribute(k) or 0)
   end
   ```

Only a `click` line with `gameProcessed=false` sends a request. Use the number of such lines, not the number
of clicks you meant to make, and write down the reader's values after each step; every "higher" below is
relative to the previous reader.

**R1. Panels and keys.** Click the Command Bar, the Explorer and Properties panels, and type in the Command
Bar. In the 3D view press Q, E, F, 1, 2, 3, 4 and Shift, and right-click and middle-click (do not left-click
in the 3D view). Run the reader. Expected: no `state` line; no `click` line with `gameProcessed=false`; every
counter 0 (nothing was sent).

**R2. Exact click count.** Click the left mouse button 8 times in the 3D view as fast as you can (about 3 s).
Wait 2 s and run the reader. Expected: 8 `click` lines with `gameProcessed=false` (if there are not 8, use the
number you got); fewer `Attacking` lines than clicks, at least 0.65 s apart; `Executed` equals the number of
`Attacking` lines; `Executed + Refused` equals the number of `click` lines; `Accepted` equals that number;
`Stale` 0. (Each such click sends one request, and 8 is inside the rate limit's burst of 10.)

**R3. Clicks while dead.** Context **Server**:
```lua
local player = game.Players:GetPlayers()[1]
player.Character.Humanoid.Health = 0
print("killed", player.Name)
```
Immediately click 3 times in the 3D view (the respawn takes a few seconds). If an attack starts, the
character had already respawned: take a fresh reader value and repeat R3. After the respawn, run the
reader. Expected: 3 more `click` lines with `gameProcessed=false`, no `Attacking` line between `Dead` and the
respawn, `Executed` unchanged from R2, and `Refused` and `Accepted` each 3 higher than after R2 (the client
sends every unprocessed press, and the server's fighter refuses it while dead).

**R4. Focus loss.** Do step 5 of S8-1 (hold the button, Alt+Tab away, release, return, wait 2 s, click once).
Run the reader. Expected: a `click` line for the held press and one for the click after returning, none
from the window switch or the release; `Executed` and `Accepted` each 2 higher than after R3; `Refused`
unchanged; every other counter unchanged.

**R5. Clicks after the lockout (fresh Play).** Context **Client**: paste and run the S8-2 script and do not
click. Wait 35 s after its last line. Then click once, wait 1 s, click again, wait 1 s, click a third time,
and wait 2 s. Switch to Context **Server** and run the reader. Expected: `Executed 5`, `Refused 1`, `Stale 2`,
`NoExecutor 1` (the S8-2 end state `2/1/2/1` plus three executed clicks).

Report each step's printed lines, the number of clicks you made, and any red text. Pass criteria are the
"Expected" lines; a number that differs is a failure to be reported, not rounded.

## S9. Light combo and hit volumes (T1.3)

> The numbers below are for the blows alone. The finisher also sets Burning (D-022): 1 damage every half second for 3 s, 6 in
> all. Take it off when you read the health after a fourth strike.

Branch `go/light-combo` (stacked on `go/input-system`, which is stacked on `go/combat-core`: a failure that
looks like a fighter or request problem is an S7 or S8 question). A **2-player local server** (Test >
Clients and Servers: 2 Players, Start); touch nothing in either client window. Every script runs in the
**Server** context (the Test tab's Current: button) and is self-contained: paste it whole. Player 1 attacks,
player 2 is the target. `ServerStorage.CombatDebug` (Studio only) has the commands `light` (a LightAttack
request for a player: the same code path as a client's request after the sequence gate), `stun` and `damage`.

Each script begins by respawning both players (`LoadCharacter`) and anchoring their roots, so it starts
from 100 health, no combo and no stun whatever ran before, and nothing drifts under it. Every script
unanchors them at the end. Scripts can run in any order, except that **S9-4 ends by kicking player 1**
(run it last). Wait for a script's "finished" line before pasting the next.

The numbers are the Temporary values in `Config/LightCombo`: stages 1 to 3 hit 0.10, 0.10 and 0.12 s
after they start, for 6, 6 and 7 damage; stage 4 hits 0.16 s after it starts, for 10 damage and a 0.5 s
stun. A stage's swing lasts 0.25, 0.25, 0.30 and 0.40 s; a request in the last 0.2 s of a swing is held.
Times are seconds after the first click; accept 0.15 s of difference (Studio timers are frame-sized).

Optional, before any of them: `workspace:SetAttribute("ShowHitboxes", true)`. Red lines then show the
hit wedge for 0.3 s at every hit moment. They draw only; the results do not depend on them. Set it back
to `false` afterwards.

**S9-1. A full combo.**

Run (takes about 8 s):

```lua
local hook = game.ServerStorage.CombatDebug
local a, b = game.Players:GetPlayers()[1], game.Players:GetPlayers()[2]
local function fresh(player)
	local old = player.Character
	player:LoadCharacter()
	repeat
		task.wait()
	until player.Character
		and player.Character ~= old
		and player.Character:GetAttribute("CombatHealth")
	player.Character.HumanoidRootPart.Anchored = true
	return player.Character
end
local ca, cb = fresh(a), fresh(b)
cb:PivotTo(ca:GetPivot() * CFrame.new(0, 0, -4)) -- 4 studs in front of player 1
task.wait(0.5)
local t0 = os.clock()
local function log(what)
	print(string.format("%-34s +%.2fs", what, os.clock() - t0))
end
local connections = {
	cb:GetAttributeChangedSignal("CombatHealth"):Connect(function()
		log("B health " .. cb:GetAttribute("CombatHealth"))
	end),
	cb:GetAttributeChangedSignal("CombatState"):Connect(function()
		log("B state " .. cb:GetAttribute("CombatState"))
	end),
	ca:GetAttributeChangedSignal("CombatState"):Connect(function()
		log("A state " .. ca:GetAttribute("CombatState"))
	end),
}
print("B starts at", cb:GetAttribute("CombatHealth"))
t0 = os.clock()
for i, gap in { 0, 0.32, 0.32, 0.32 } do
	task.wait(gap)
	log("click " .. i .. " -> " .. tostring(hook:Invoke("light", a.Name)))
end
task.wait(2.5)
print("B ends at", cb:GetAttribute("CombatHealth"), cb:GetAttribute("CombatState"))
for _, connection in connections do
	connection:Disconnect()
end
ca.HumanoidRootPart.Anchored = false
cb.HumanoidRootPart.Anchored = false
print("S9-1 finished; check Output for red text")
```

Expected: `B starts at 100`; all four clicks print `true`; B's health lines are `94`, `88`, `81` and `71`,
at about +0.10, +0.42, +0.76 and +1.12 s, once each; `B state Stunned` appears with the last one and
`B state Idle` about 0.5 s later; A's state alternates `Attacking` and `Recovering`, ending `Recovering`
then `Idle`; last lines `B ends at 71 Idle` and the finished line. The damage sequence 6, 6, 7, 10 is
the proof that each click started the next stage.

Failure: any red text; a `false` click; health steps other than 6, 6, 7, 10 in that order; two health
lines for one click; B not stunned after the fourth hit; a hit more than 0.3 s from its time.

**S9-2. Held and refused requests.**

Run (takes about 7 s; the header is the same as S9-1):

```lua
local hook = game.ServerStorage.CombatDebug
local a, b = game.Players:GetPlayers()[1], game.Players:GetPlayers()[2]
local function fresh(player)
	local old = player.Character
	player:LoadCharacter()
	repeat
		task.wait()
	until player.Character
		and player.Character ~= old
		and player.Character:GetAttribute("CombatHealth")
	player.Character.HumanoidRootPart.Anchored = true
	return player.Character
end
local ca, cb = fresh(a), fresh(b)
cb:PivotTo(ca:GetPivot() * CFrame.new(0, 0, -4))
task.wait(0.5)
local t0 = os.clock()
local function log(what)
	print(string.format("%-34s +%.2fs", what, os.clock() - t0))
end
local connection = cb:GetAttributeChangedSignal("CombatHealth"):Connect(function()
	log("B health " .. cb:GetAttribute("CombatHealth"))
end)
log("click 1 " .. tostring(hook:Invoke("light", a.Name)))
task.wait(0.10)
log("click 2 (held) " .. tostring(hook:Invoke("light", a.Name)))
task.wait(0.05)
log("click 3 (second hold) " .. tostring(hook:Invoke("light", a.Name)))
task.wait(2)
print("--- a new combo: a request too early to hold")
t0 = os.clock()
log("click 4 " .. tostring(hook:Invoke("light", a.Name)))
task.wait(0.02)
local sinceClick4 = os.clock() - t0
log("click 5 (too early) " .. tostring(hook:Invoke("light", a.Name)))
if sinceClick4 >= 0.05 then
	print("INCONCLUSIVE: click 5 came " .. sinceClick4 .. " s after click 4, inside the 0.05 s window; run again")
end
task.wait(2)
connection:Disconnect()
ca.HumanoidRootPart.Anchored = false
cb.HumanoidRootPart.Anchored = false
print("S9-2 finished; check Output for red text")
```

Expected: click 1 `true`; click 2 `true` (held: it starts nothing yet); click 3 `false` (one slot only).
B's health `94` at about +0.10 s (stage 1) and `88` at about +0.35 s (the held request started stage 2 when
the swing ended at 0.25 s, and its hit landed 0.10 s later): exactly two hits. After the pause: click 4
`true`, click 5 `false` (0.23 s before the swing ends is earlier than the 0.20 s buffer), and one more
hit, `82` at about +0.10 s.

Failure: a third hit in the first group; click 3 `true`; click 5 `true`; a health step other than 6; red
text. An INCONCLUSIVE line is not a failure: run the script again.

**S9-3. The hit volume.**

Run (takes about 12 s). Each case puts player 2 at a place relative to player 1 and sends one attack
(stage 1, 6 damage), 1.2 s apart; both stay anchored, so a target above the attacker does not fall:

```lua
local hook = game.ServerStorage.CombatDebug
local a, b = game.Players:GetPlayers()[1], game.Players:GetPlayers()[2]
local function fresh(player)
	local old = player.Character
	player:LoadCharacter()
	repeat
		task.wait()
	until player.Character
		and player.Character ~= old
		and player.Character:GetAttribute("CombatHealth")
	player.Character.HumanoidRootPart.Anchored = true
	return player.Character
end
local ca, cb = fresh(a), fresh(b)
local cases = {
	{ "4 studs in front", CFrame.new(0, 0, -4), true },
	{ "4 studs behind", CFrame.new(0, 0, 4), false },
	{ "4 studs to the side", CFrame.new(4, 0, 0), false },
	{ "6 studs in front (range 6.5)", CFrame.new(0, 0, -6), true },
	{ "7 studs in front", CFrame.new(0, 0, -7), false },
	{ "3 right, 4 ahead (37 degrees)", CFrame.new(3, 0, -4), true },
	{ "5 right, 3 ahead (59 degrees)", CFrame.new(5, 0, -3), false },
	{ "4 in front, 8 above (height 5)", CFrame.new(0, 8, -4), false },
}
local failures = 0
for _, case in cases do
	cb:PivotTo(ca:GetPivot() * case[2])
	task.wait(0.2)
	local before = cb:GetAttribute("CombatHealth")
	local taken = hook:Invoke("light", a.Name)
	task.wait(0.5)
	local lost = before - cb:GetAttribute("CombatHealth")
	local ok = taken == true and lost == (case[3] and 6 or 0)
	if not ok then
		failures += 1
	end
	print(string.format("%-32s expected %-4s taken %-5s lost %d  %s", case[1], case[3] and "hit" or "miss", tostring(taken), lost, ok and "ok" or "FAIL"))
	task.wait(0.5)
end
ca.HumanoidRootPart.Anchored = false
cb.HumanoidRootPart.Anchored = false
print("S9-3 finished with " .. failures .. " failures; check Output for red text")
```

Expected: eight `ok` lines (hit, miss, miss, hit, miss, hit, miss, miss), every one with `taken true`, and
`0 failures`.

Failure: any `FAIL`; red text. A `taken false` means the attack was refused, which makes a "miss"
meaningless: report it, do not count the line. A case that fails by a stud or so is a real finding: report the
line.

**S9-4. Interruptions and leaving.**

Run last (takes about 25 s). Each part respawns both players, then A is stunned, killed or removed around
its swing. Studio timers are frame-sized, so every part times itself and prints `INCONCLUSIVE` when a
step came too late to test what the part is for; an inconclusive part is not a failure, run the script
again. The final part kicks player 1:

```lua
local hook = game.ServerStorage.CombatDebug
local a, b = game.Players:GetPlayers()[1], game.Players:GetPlayers()[2]
local function fresh(player)
	local old = player.Character
	player:LoadCharacter()
	repeat
		task.wait()
	until player.Character
		and player.Character ~= old
		and player.Character:GetAttribute("CombatHealth")
	player.Character.HumanoidRootPart.Anchored = true
	return player.Character
end
local ca, cb
local function setup()
	ca, cb = fresh(a), fresh(b)
	cb:PivotTo(ca:GetPivot() * CFrame.new(0, 0, -4))
	task.wait(0.4)
end
local t0
local function elapsed()
	return os.clock() - t0
end
local function inconclusive(why)
	print("INCONCLUSIVE: " .. why .. "; run the script again")
end

print("-- 1. A is stunned before the hit moment (+0.10 s)")
setup()
t0 = os.clock()
print("light", hook:Invoke("light", a.Name))
task.wait(0.05)
print("stun", hook:Invoke("stun", a.Name, 1))
if elapsed() >= 0.10 then
	inconclusive(string.format("the stun came at +%.2f s", elapsed()))
end
task.wait(1.5)
print("B health", cb:GetAttribute("CombatHealth"), "(expect 100)")

print("-- 2. A is stunned after stage 1 landed (+0.10 s), with a request held, before the swing ends (+0.25 s)")
setup()
t0 = os.clock()
print("light", hook:Invoke("light", a.Name))
task.wait(0.15)
local heldAt = elapsed()
print("held", hook:Invoke("light", a.Name), "(expect true)")
task.wait(0.03)
print("stun", hook:Invoke("stun", a.Name, 1))
local stunAt = elapsed()
if heldAt < 0.10 or stunAt >= 0.25 then
	inconclusive(string.format("held at +%.2f s, stunned at +%.2f s", heldAt, stunAt))
end
task.wait(2)
print("B health", cb:GetAttribute("CombatHealth"), "(expect 94: stage 1 landed, the held request never started)")
print("A state", ca:GetAttribute("CombatState"), "(expect Idle)")

print("-- 3. the target is already dead")
setup()
print("damage", hook:Invoke("damage", b.Name, 500), "(expect 100)")
print("light", hook:Invoke("light", a.Name))
task.wait(1)
print("B health", cb:GetAttribute("CombatHealth"), "(expect 0)")

print("-- 4. A dies before the hit moment (+0.10 s)")
setup()
t0 = os.clock()
print("light", hook:Invoke("light", a.Name))
task.wait(0.05)
print("damage", hook:Invoke("damage", a.Name, 500), "(expect 100)")
if elapsed() >= 0.10 then
	inconclusive(string.format("A died at +%.2f s", elapsed()))
end
task.wait(1)
print("B health", cb:GetAttribute("CombatHealth"), "(expect 100)")

print("-- 5. A's character is removed before the hit moment (+0.10 s)")
setup()
local removedAt
local removing = a.CharacterRemoving:Connect(function()
	removedAt = elapsed()
end)
t0 = os.clock()
print("light", hook:Invoke("light", a.Name))
task.wait(0.03)
ca:Destroy()
task.wait(1)
removing:Disconnect()
print(removedAt and string.format("CharacterRemoving fired at +%.2f s", removedAt) or "CharacterRemoving did NOT fire (report this)")
if removedAt and removedAt >= 0.10 then
	inconclusive("the character was removed after the hit moment")
end
print("B health", cb:GetAttribute("CombatHealth"), "(expect 100)")

print("-- 6. A leaves the game before the hit moment (+0.10 s); player 1's window closes")
setup()
local leftAt
local leaving = game.Players.PlayerRemoving:Connect(function(player)
	if player == a then
		leftAt = elapsed()
	end
end)
t0 = os.clock()
print("light", hook:Invoke("light", a.Name))
task.wait(0.03)
a:Kick("S9-4 leave test")
local waited = os.clock()
while not leftAt and os.clock() - waited < 3 do
	task.wait()
end
task.wait(1)
leaving:Disconnect()
print(leftAt and string.format("PlayerRemoving fired at +%.2f s", leftAt) or "PlayerRemoving did NOT fire in 3 s (report this)")
if leftAt and leftAt >= 0.10 then
	inconclusive("the player left after the hit moment, so the hit rightly landed (B 94)")
end
print("B health", cb:GetAttribute("CombatHealth"), "(expect 100 if A left before +0.10 s)")
print("S9-4 finished; check Output for red text")
```

Expected: every line matches its "expect" note; `stun true` twice; `light true` in every part; no red text
through the end; no `INCONCLUSIVE` (if there is one, that part says nothing: run the script again). In
parts 5 and 6 the event lines show what the engine reported. `Destroy()` does not fire `CharacterRemoving` (first run), so part 5's line may read `did NOT fire` without being a failure there: what the test checks is that the server's cleanup then ran without an error and without a hit. Respawn after part 5 is not tested: the
script respawns both players itself. After the kick, player 1's window shows a disconnect message: that is
the test.

Failure: any "expect" mismatch in a part that was not inconclusive; any red text; an event line saying `did NOT fire`.

**S9-5. Not observable in Studio.** That a timer is gone when a player leaves mid-swing (code review of
`remove` in `Server/Combat`; S9-4 only shows there is no error and no hit). Client prediction and
animation: none exist yet.

## S10. Directional dash (T1.4)

Branch `go/directional-dash` (stacked on `go/light-combo`, `go/input-system`, `go/combat-core`: a failure that
looks like a request, fighter or combo problem is an S7, S8 or S9 question). This is the first test that
depends on the engine's physics, so read the whole section before starting. S6 and S8 use `Ability` for their
"valid but nothing implements it" requests on this branch, because `Dash` now has an executor (they move
to a different action when T1.6 gives `Ability` one).

The numbers are the Temporary values in `Config/Dash`: 14 studs (the planned distance; about 12 are delivered, see
DC-1 in `DASH_INVESTIGATION.md`) in 0.25 s (the last 0.08 s easing to a
stop), 0.15 s recovery, 1.2 s cooldown from the start, at least 1.5 studs of room, stops 0.5 stud short of a
wall. Distances below are the character's root position; allow 3 studs either way for engine and
replication, and report the numbers you see rather than only pass or fail: they decide the tuning.
Open, flat ground with 20 studs free on every side (an empty baseplate place is ideal). One player is enough
except S10-4 part d. Scripts run in the **Server** context and are self-contained; each respawns player 1 first.
`ServerStorage.CombatDebug` has the new command `dash` (argument: nil, or `{ dx = number, dz = number }`).
The dash needs the character **unanchored**: do not touch it while a script runs.

**S10-1. Directions and the dash itself.**

Run (about 12 s):

```lua
local hook = game.ServerStorage.CombatDebug
local a = game.Players:GetPlayers()[1]
local function fresh(player)
	local old = player.Character
	player:LoadCharacter()
	repeat
		task.wait()
	until player.Character
		and player.Character ~= old
		and player.Character:GetAttribute("CombatHealth")
	return player.Character
end
local ca = fresh(a)
task.wait(2)
local root = ca.HumanoidRootPart
local home = ca:GetPivot()
local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end
local cases = {
	{ "aim -Z", { dx = 0, dz = -1 }, Vector3.new(0, 0, -1) },
	{ "aim +X", { dx = 1, dz = 0 }, Vector3.new(1, 0, 0) },
	{ "aim diagonal (0.6, 0.8), not unit", { dx = 0.3, dz = 0.4 }, Vector3.new(0.6, 0, 0.8) },
	{ "aim too small: faces instead", { dx = 0.03, dz = 0.02 }, nil },
	{ "no aim: faces", nil, nil },
}
for _, case in cases do
	ca:PivotTo(home)
	task.wait(0.6)
	local start = root.Position
	local expected = case[3] or flat(root.CFrame.LookVector).Unit
	local started = hook:Invoke("dash", a.Name, case[2])
	local t0 = os.clock()
	local dashingFor, peak, published, rise = 0, 0, nil, 0
	local last = t0
	while os.clock() - t0 < 0.8 do
		task.wait()
		local now = os.clock()
		if ca:GetAttribute("CombatState") == "Dashing" then
			dashingFor += now - last
			published = ca:GetAttribute("CombatDashDirection") or published
		end
		last = now
		peak = math.max(peak, flat(root.AssemblyLinearVelocity).Magnitude)
		rise = math.max(rise, math.abs(root.Position.Y - start.Y))
	end
	local moved = flat(root.Position - start)
	local along = moved:Dot(expected)
	local sideways = (moved - expected * along).Magnitude
	local ok = started == true and along > 11 and along < 17 and sideways < 2
		and dashingFor > 0.15 and dashingFor < 0.4 and flat(root.AssemblyLinearVelocity).Magnitude < 5
		and peak < 100 and rise < 1
		and root:FindFirstChild("DashVelocity") == nil
		and ca:GetAttribute("CombatDashDirection") == nil
		and published ~= nil and (flat(published) - expected).Magnitude < 0.05
	print(string.format("%-34s started=%s along=%.1f sideways=%.1f dashing=%.2fs peak=%.0f rise=%.2f residual=%.1f %s", case[1], tostring(started), along, sideways, dashingFor, peak, rise, flat(root.AssemblyLinearVelocity).Magnitude, ok and "ok" or "FAIL"))
	task.wait(0.5)
end
print("S10-1 finished; check Output for red text")
```

Expected: five `ok` lines. `along` about 12 (planned 14; the window is 9 to 15 since DC-1, which records what the game delivers and is not proof the dash reaches 14), `sideways` under 2, `dashing` about 0.25 s, `peak`
about 67 (14 studs over 0.21 s) and under 100, `rise` under 1 stud (nothing lifts the character), `residual`
near 0: nothing is left of the dash. The attribute `CombatDashDirection` is the unit direction while dashing and absent after.

Failure: any `FAIL`; red text; a dash that goes 25 studs or more; a character that keeps sliding after the
dash; a character that visibly rises or tilts. A `along` far below 11 means the Humanoid's own movement is
fighting the bounded force: report the number (the force ramp in `Config/Dash` is the tuning for it).

**S10-2. What refuses a dash.**

Run (about 12 s):

```lua
local hook = game.ServerStorage.CombatDebug
local a = game.Players:GetPlayers()[1]
local function fresh(player)
	local old = player.Character
	player:LoadCharacter()
	repeat
		task.wait()
	until player.Character
		and player.Character ~= old
		and player.Character:GetAttribute("CombatHealth")
	return player.Character
end
local ca = fresh(a)
task.wait(2)
local home = ca:GetPivot()
local function try(label, expected)
	local got = hook:Invoke("dash", a.Name, { dx = 0, dz = -1 })
	print(string.format("%-46s expected %-5s got %-5s %s", label, tostring(expected), tostring(got), got == expected and "ok" or "FAIL"))
	ca:PivotTo(home)
end
local function light(label, expected)
	local got = hook:Invoke("light", a.Name)
	print(string.format("%-46s expected %-5s got %-5s %s", label, tostring(expected), tostring(got), got == expected and "ok" or "FAIL"))
end
try("first dash", true)
task.wait(0.1)
try("while dashing (+0.1 s)", false)
light("light attack while dashing (+0.1 s)", false)
task.wait(0.2)
light("light attack as the dash recovers (+0.3 s)", true)
task.wait(0.7)
try("Idle again but cooling down (+1.0 s)", false)
task.wait(0.4)
try("after the cooldown (+1.4 s)", true)
task.wait(1.5)
light("light attack (starts)", true)
try("while attacking", false)
task.wait(0.3)
try("while recovering from the attack", false)
task.wait(1)
hook:Invoke("stun", a.Name, 1)
try("while stunned", false)
task.wait(1.3)
try("after the stun", true)
task.wait(1.5)
print("damage", hook:Invoke("damage", a.Name, 500))
try("dead", false)
print("S10-2 finished; check Output for red text")
```

Expected: every line `ok`: `true` for the first dash, the light attack as the dash recovers, the dash after the
cooldown, the lone light attack, and the dash after the stun; `false` for all others. No red text. (The `+` times
are the script's pace and its margins are 0.05 to 0.2 s: Studio timers are frame-sized, so if only a line
that sits on such a margin is wrong, run the script again and report both runs.)

Failure: any `FAIL`; red text. Specifically report a dash that starts while attacking or recovering from an
attack (the transition table forbids it) and a second dash before 1.2 s.

**S10-3. Walls.**

Run (about 20 s). Each case puts a wall (an anchored 14 by 12 by 1 part) a given distance in front of the
character (a negative distance puts it behind), dashes forward, and measures how far the character went:

```lua
local hook = game.ServerStorage.CombatDebug
local a = game.Players:GetPlayers()[1]
local function fresh(player)
	local old = player.Character
	player:LoadCharacter()
	repeat
		task.wait()
	until player.Character
		and player.Character ~= old
		and player.Character:GetAttribute("CombatHealth")
	return player.Character
end
local ca = fresh(a)
task.wait(2)
local root = ca.HumanoidRootPart
local home = ca:GetPivot()
local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end
local cases = {
	{ "no wall in reach", 30, true, 9, 15 },
	{ "wall 10 studs away", 10, true, 5, 9.5 },
	{ "wall 5 studs away", 5, true, 1.2, 4.5 },
	{ "wall 1.8 studs away (too close)", 1.8, false, 0, 0.5 },
	{ "wall 1.1 studs away (touching the box)", 1.1, false, 0, 0.5 },
	{ "wall 1.1 studs behind (dashing away)", -1.1, true, 9, 15 },
}
for _, case in cases do
	ca:PivotTo(home)
	task.wait(0.6)
	local start = root.Position
	local forward = flat(root.CFrame.LookVector).Unit
	local wall = Instance.new("Part")
	wall.Anchored = true
	wall.Size = Vector3.new(14, 12, 1)
	local centre = case[2] + (if case[2] < 0 then -0.5 else 0.5) -- the wall's near face is case[2] away
	wall.CFrame = CFrame.lookAt(start + forward * centre, start + forward * (centre + 1))
	wall.Parent = workspace
	local started = hook:Invoke("dash", a.Name)
	task.wait(0.8)
	local moved = flat(root.Position - start):Dot(forward)
	local ok = started == case[3] and moved >= case[4] and moved <= case[5]
	print(string.format("%-34s started=%s moved=%.1f (want %.1f to %.1f) %s", case[1], tostring(started), moved, case[4], case[5], ok and "ok" or "FAIL"))
	if not case[3] then
		-- A refused dash spends nothing: the other way is open and the cooldown never started.
		local again = hook:Invoke("dash", a.Name, { dx = -forward.X, dz = -forward.Z })
		print("  a dash the other way right after:", again, again and "ok" or "FAIL")
		task.wait(0.8)
	end
	wall:Destroy()
	task.wait(0.6)
end
print("S10-3 finished; check Output for red text")
```

Expected: six `ok` lines and `ok` for each dash the other way (after the two refused ones). The character ends
**in front of** each wall, never in or through it; the dash toward a close wall is shorter, not faster in the
same time; a wall that already touches the front of the sweep box (1.1 studs) refuses the dash, and a wall
behind does not.

Failure: any `FAIL`; the character inside or past a wall; a dash toward the 1.8 or 1.1 stud wall that moves
anything; the follow-up dash refused; the dash away from the wall behind refused. If `moved` is a stud or two outside its window on the short cases, report the
number: the sweep box and the skin are Temporary.

**S10-3b. Walls at a shallow angle (an observation, about 15 s).**

The sweep is a box cast from 2.4 studs behind the character (the "pull-back"). The engine's `Blockcast` ignores a
part that its box already overlaps at the start, so a wall that touches the pulled-back box (not the character)
does not shorten the dash in advance. What must still hold is that the character **never gets to or through
the wall**. The script builds a long wall beside the character, whose face is `c` studs from the character's
centre line at the start, leaning into the dash line by `lean` degrees as it goes forward. It prints whether
the pulled-back box overlaps the wall (the case this test is about), dashes forward, and records the
smallest distance from the character's centre to the wall's face during and after the dash (an ordinary
collision keeps it near 1; a value below 0.4 means the character got into the wall):

```lua
local hook = game.ServerStorage.CombatDebug
local RunService = game:GetService("RunService")
local a = game.Players:GetPlayers()[1]
local function fresh(player)
	local old = player.Character
	player:LoadCharacter()
	repeat
		task.wait()
	until player.Character
		and player.Character ~= old
		and player.Character:GetAttribute("CombatHealth")
	return player.Character
end
local ca = fresh(a)
task.wait(2)
local root = ca.HumanoidRootPart
local home = ca:GetPivot()
local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end
-- { lean in degrees, c: the face's perpendicular distance from the character's centre line at the start }.
-- A character is about 1 stud from its centre line to its side, so c below 1.0 is not possible. The first two
-- have a box that overlaps the wall (the point of the test); the third is an ordinary wall the sweep sees.
local cases = { { 0, 1.1 }, { 5, 1.05 }, { 10, 1.1 } }
for _, case in cases do
	local lean, c = case[1], case[2]
	ca:PivotTo(home)
	task.wait(0.6)
	local start = root.Position
	local fwd = flat(root.CFrame.LookVector).Unit
	local right = fwd:Cross(Vector3.yAxis)
	local t = math.rad(lean)
	local along = fwd * math.cos(t) - right * math.sin(t) -- along the face, toward the dash line as it goes forward
	local out = -right * math.cos(t) - fwd * math.sin(t) -- out of the face, toward the character
	local level = start + right * (c / math.cos(t)) -- the point of the face level with the start
	local wall = Instance.new("Part")
	wall.Anchored = true
	wall.Size = Vector3.new(1, 12, 40)
	wall.CFrame = CFrame.lookAt(level + along * 10 - out * 0.5, level + along * 11 - out * 0.5)
	wall.Parent = workspace
	local function clearance(point)
		return out:Dot(point - level)
	end
	-- Config/Dash (Temporary): the box is 2.4 wide and is cast from 2.4 behind the character, along its facing.
	local function overlapsNow()
		local position = root.Position
		local facing = flat(root.CFrame.LookVector).Unit
		local sideways = facing:Cross(Vector3.yAxis)
		local halfWidth = 1.2 * (math.abs(out:Dot(sideways)) + math.abs(out:Dot(facing)))
		return clearance(position - facing * 2.4) < halfWidth, facing
	end
	local expected = overlapsNow()
	task.wait(0.4)
	local settled = clearance(root.Position)
	local overlaps, facingNow = overlapsNow()
	if settled < 0.9 or overlaps ~= expected or facingNow:Dot(fwd) < 0.999 then
		print(string.format("lean %2d, c %.2f: INCONCLUSIVE, the wall moved the character or turned it (clearance %.2f, overlap %s, was %s): run again", lean, c, settled, tostring(overlaps), tostring(expected)))
	else
		local lowest, along_ = math.huge, 0
		local from = root.Position -- where the dash really starts, after the character has settled
		local connection = RunService.Heartbeat:Connect(function()
			lowest = math.min(lowest, clearance(root.Position))
			along_ = math.max(along_, flat(root.Position - from):Dot(fwd))
		end)
		local started = hook:Invoke("dash", a.Name)
		task.wait(1)
		connection:Disconnect()
		local verdict
		if lowest <= 0.4 then
			verdict = "FAIL: the character got into the wall"
		elseif overlaps and started ~= true then
			verdict = "INCONCLUSIVE: the dash was refused although the box overlaps the wall, so nothing was exercised: report it"
		elseif overlaps and along_ < 0.3 then
			verdict = "ok: the dash ran and the wall stopped it within 0.3 studs (report the number)"
		elseif not overlaps then
			verdict = "ok, an ordinary wall (refused or shortened by the sweep, never through it)"
		else
			verdict = "ok"
		end
		print(string.format("lean %2d, c %.2f: box overlaps the wall %s, started=%s, moved %.1f forward, closest to the face %.2f %s", lean, c, tostring(overlaps), tostring(started), along_, lowest, verdict))
	end
	wall:Destroy()
	task.wait(1.5)
end
print("S10-3b finished; check Output for red text")
```

Expected: `box overlaps the wall true` for the first two cases and `false` for the third (the script
recomputes this from where the character really stands and faces just before the dash, and says
`INCONCLUSIVE` if that differs from the plan: run again). For the first two, `started=true` (the sweep does not
see the wall) and `closest to the face` stays well above 0.4 (an ordinary collision stops the character
near 1.0). The parallel wall (0 degrees) allows the planned 14 studs (about 12 are delivered); at 5 degrees the wall closes on the
character after about half a stud or less (the character's body is a rectangle, so it can be as little as
0.1), so a very short move is expected there and is not a failure: report the number. The third case
is refused or shortened. This test cannot make a leaning wall overlap more: the character itself is about 1 stud wide on each
side, which is why only these cases exist.

Failure: `FAIL: the character got into the wall`; red text; a character left inside a wall.

**S10-4. Interruptions, and other players.**

Run (about 20 s). Part d needs two players (Test > Clients and Servers: 2 Players); with one, parts a to c run
and part d prints `skipped`:

```lua
local hook = game.ServerStorage.CombatDebug
local players = game.Players:GetPlayers()
local a, b = players[1], players[2]
local function fresh(player)
	local old = player.Character
	player:LoadCharacter()
	repeat
		task.wait()
	until player.Character
		and player.Character ~= old
		and player.Character:GetAttribute("CombatHealth")
	return player.Character
end
local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end
local function setup()
	local c = fresh(a)
	task.wait(2)
	return c, c.HumanoidRootPart
end

print("-- a. stunned in the middle of the dash")
local ca, root = setup()
local start = root.Position
print("dash", hook:Invoke("dash", a.Name, { dx = 0, dz = -1 }))
task.wait(0.1)
print("stun", hook:Invoke("stun", a.Name, 0.5))
task.wait(0.8)
local moved = flat(root.Position - start).Magnitude
print(string.format("moved %.1f (expect between 4 and 12: it stopped early, easing out)", moved))
print("residual speed", string.format("%.1f", flat(root.AssemblyLinearVelocity).Magnitude), "(expect under 5)")
print("constraint gone", root:FindFirstChild("DashVelocity") == nil, "(expect true)")

print("-- b. killed in the middle of the dash")
ca, root = setup()
print("dash", hook:Invoke("dash", a.Name, { dx = 0, dz = -1 }))
task.wait(0.1)
print("damage", hook:Invoke("damage", a.Name, 500))
task.wait(0.6)
print("constraint gone", root:FindFirstChild("DashVelocity") == nil, "(expect true)")

print("-- c. the character is removed in the middle of the dash")
ca, root = setup()
print("dash", hook:Invoke("dash", a.Name, { dx = 0, dz = -1 }))
task.wait(0.1)
ca:Destroy()
task.wait(1)
print("no error in Output means the cleanup ran")

print("-- d. another player stands in the way")
if b then
	local cb
	ca, root = setup()
	cb = fresh(b)
	task.wait(1)
	local forward = flat(root.CFrame.LookVector).Unit
	cb:PivotTo(CFrame.new(root.Position + forward * 6))
	task.wait(0.5)
	local rb = cb.HumanoidRootPart
	local startA, startB = root.Position, rb.Position
	local peakB, peakUp, peakSpin, rose = 0, 0, 0, 0
	local closest, farthestB = math.huge, 0
	local watch = game:GetService("RunService").Heartbeat:Connect(function()
		closest = math.min(closest, (rb.Position - root.Position):Dot(forward))
		farthestB = math.max(farthestB, flat(rb.Position - startB).Magnitude)
		peakB = math.max(peakB, flat(rb.AssemblyLinearVelocity).Magnitude)
		peakUp = math.max(peakUp, math.abs(rb.AssemblyLinearVelocity.Y))
		peakSpin = math.max(peakSpin, rb.AssemblyAngularVelocity.Magnitude)
		rose = math.max(rose, rb.Position.Y - startB.Y)
	end)
	print("dash", hook:Invoke("dash", a.Name))
	task.wait(1.5)
	watch:Disconnect()
	print(string.format("A moved %.1f, B moved %.1f", flat(root.Position - startA).Magnitude, flat(rb.Position - startB).Magnitude))
	print(string.format("B throughout: peak horizontal %.0f, peak vertical %.0f, peak spin %.1f, rose %.1f", peakB, peakUp, peakSpin, rose))
	print(string.format("B speed afterwards %.1f (expect under 5)", flat(rb.AssemblyLinearVelocity).Magnitude))
	print(string.format("A ended %.2f studs behind B (expect 0.5 or more), closest on the way %.2f (expect above 0), B farthest from its place %.1f (expect under 3)", (rb.Position - root.Position):Dot(forward), closest, farthestB))
	print("A constraint gone", root:FindFirstChild("DashVelocity") == nil, "A speed afterwards", string.format("%.1f", flat(root.AssemblyLinearVelocity).Magnitude), "state", ca:GetAttribute("CombatState"), "dash direction", ca:GetAttribute("CombatDashDirection"))
else
	print("skipped: needs two players")
end
print("S10-4 finished; check Output for red text")
```

Expected: a, `dash true`, `stun true`, `moved` between 4 and 12, residual speed under 5, `constraint gone true`;
b, `constraint gone true`; c, no red text; d, the dash is not refused and it stops at B (DECISIONS D-020: a standard dash stops at fighters as at walls), A moved 2 studs or
more, never reaches B on the way (closest above 0) and ends at least 0.5 studs behind B; B is not launched, dragged or displaced (ends under 3 studs from
where it stood, peak horizontal under about 80, peak vertical under 25, peak spin under 20, `rose` under 3
studs, speed afterwards under 5); A's constraint is gone and its speed afterwards under 5. The 2-stud limit
is Provisional. Until 2026-12-20 the self-test applied the 0.5-stud limit to the closest instant instead of the
end; four Studio runs with no dash change measured that instant at 0.4, 0.6, 0.6 and just under 0.5 (0.8 to 0.9
behind a wall), so it failed two runs of four. The limit now sits where this text always put it (Provisional,
agent change, reported to Developer 1). The half-stud overlap at the moment of contact is real and still printed.

*History.* The criterion before D-020 said the dash is "not refused and not shortened by the other player"
(A moves 9 to 15 since DC-1; it was 11 to 17 then). The first Studio run (`e06b9f8`) failed it (A moved 4.9 with B 6.0 studs ahead, B did not
move or launch); the design was then decided as above and the criterion changed, not the code. Developer 1's
original report is kept in TASKS T1.11.

Failure: red text; a constraint left behind (`false`); the character still sliding after a stun; A passing B;
B flying or displaced (any of the limits above exceeded: report the numbers).

**S10-5. Real input (Play, one player, a client window).**

Wait 2 s between steps so the 1.2 s cooldown is always over, and read the counters (Server context,
`ReplicatedStorage.Remotes.ActionRequest` > Attributes: `Executed`, `Refused`, `Throttled`) before and after
each step: only their **changes** matter, because the focus click and any attack count too. A counter exists only
after its first increment (`Network.count` creates it): a missing one is **0**, and an empty attribute list means no
request has reached the server yet. The Command Bar reader (Server context) prints every counter with `or 0`:
`local r = game.ReplicatedStorage.Remotes.ActionRequest; print("Executed", r:GetAttribute("Executed") or 0, "Refused", r:GetAttribute("Refused") or 0, "Throttled", r:GetAttribute("Throttled") or 0, "Accepted", r:GetAttribute("Accepted") or 0)`.
Click once in the game view and wait 2 s before the first read, so the baseline is not empty.

1. Press **Play**, click once in the game window to focus it (that click is an attack), then wait 2 s.
2. Stand still and press **Q** once. Expected: a quick burst of about 12 studs (the planned 14, see DC-1) the way the character faces; it
   stops cleanly; you can walk right after. `Executed` +1.
3. Hold **W**, look to one side with the camera, press **Q**. Expected: the dash goes the way the character is
   moving (camera-relative), not necessarily forward.
4. Hold **D** and **W** together and press **Q**: a diagonal dash.
5. Press **Q** three times within a second. Expected: the first dashes, the other two do nothing. `Executed` +1,
   `Refused` +2.
6. Walk up to a wall (touching it) and press **Q** toward it: nothing happens, `Refused` +1. Walk back 6 studs
   and press **Q** toward it: a shorter dash that stops before the wall.
7. Click to attack and press **Q** within 0.2 s: the dash is refused (`Refused` +1) and is **not** queued: no
   dash happens when the attack ends. Wait 2 s and press **Q**: it dashes.
8. Report how it feels: too far, too short, too fast, any snap or rubber-banding at the end (the server may be
   pulling you back if the check at the end fired: report that exactly), and any difference between a run in
   Studio's local server and one with 2 players.

Failure: a dash that goes much farther than the planned 22 studs (`Config/Dash`), flings the character, lifts it or leaves it moving after
the end; a dash through a wall; a queued dash after an attack; rubber-banding at every dash.

**S10-6. A dash in the air (a recorder, then real keys in one client window, about 3 min).**

A character is simulated by its own client, so a jump started from the server is unreliable. This script
only **records**; you do the jumping and dashing with the keyboard. Run it in the Server context in Play, click
into the game window, and follow the steps. It prints one line when a jump lands and one line per dash, 1.5 s
after the dash ended. Stop Play to end it.

```lua
local RunService = game:GetService("RunService")
local player = game.Players:GetPlayers()[1]
local character = player.Character
local root, humanoid = character.HumanoidRootPart, character.Humanoid
local ground = root.Position.Y
local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end
local function report(d, note)
	local problems = {}
	if not d.moved or d.moved < 9 or d.moved > 15 then
		table.insert(problems, "moved outside 9 to 15")
	end
	if not d.exitSpeed or d.exitSpeed >= 5 then
		table.insert(problems, "speed 0.1 s after the end is 5 or more")
	end
	local settled = flat(root.AssemblyLinearVelocity).Magnitude
	if settled >= 5 then
		table.insert(problems, "still moving at 5 or more")
	end
	local verdict = if note ~= "" then "INCONCLUSIVE: the next dash began before this one had settled for 1.5 s; wait for each dash line before pressing Q again" elseif #problems == 0 then "ok" else "FAIL: " .. table.concat(problems, "; ")
	print(string.format("dash [%s] begun at %.1f up, vertical speed %.0f: moved %.1f by its end, speed 0.1 s after %.1f (in the air then: %s), speed 1.5 s after %.1f%s -> %s", d.kind, d.onsetRise, d.vy, d.moved or -1, d.exitSpeed or -1, tostring(d.airAtExit), settled, note, verdict))
	if d.kind == "rising" then
		print("   " .. (if d.airAtExit then "the exit was observed in the air, as this case needs" else "INCONCLUSIVE for the air: it had landed before the exit sample, press Q earlier in the jump"))
	end
end
local peak, jumpDashes = 0, 0
local dash, last = nil, "Idle"
local connection
connection = RunService.Heartbeat:Connect(function()
	if not character.Parent then
		connection:Disconnect()
		return
	end
	local now = os.clock()
	local rise = root.Position.Y - ground
	local state = character:GetAttribute("CombatState")
	if rise > 0.3 then
		peak = math.max(peak, rise)
	elseif peak > 1 then
		print(string.format("landed: this jump rose %.1f studs (%d dash(es) during it)", peak, jumpDashes))
		peak, jumpDashes = 0, 0
	end
	if state == "Dashing" and last ~= "Dashing" then
		if dash then
			report(dash, " (cut short by the next dash)")
		end
		local airborne = humanoid.FloorMaterial == Enum.Material.Air
		local vy = root.AssemblyLinearVelocity.Y
		dash = { start = root.Position, onsetRise = rise, vy = vy, kind = if not airborne then "grounded" elseif vy > 5 then "rising" else "apex or falling" }
		if airborne then
			jumpDashes += 1
		end
	elseif dash and not dash.endedAt and state ~= "Dashing" then
		dash.endedAt = now
		dash.moved = flat(root.Position - dash.start).Magnitude
	end
	if dash and dash.endedAt then
		local t = now - dash.endedAt
		if t >= 0.1 and not dash.exitSpeed then
			dash.exitSpeed = flat(root.AssemblyLinearVelocity).Magnitude
			dash.airAtExit = humanoid.FloorMaterial == Enum.Material.Air
		end
		if t >= 1.5 then
			report(dash, "")
			dash = nil
		end
	end
	last = state
end)
print("recording; do the steps, then stop Play")
```

Wait for each dash's line to print (about 2 s after it) before pressing Q again: if a dash begins sooner, the
previous one is reported as `INCONCLUSIVE` and the new one is recorded as usual.

1. Press **Space** once and wait to land. Note the printed rise (the plain jump).
2. Wait 2 s. Press **Space**, then **Q** at once while still rising (the dash while rising). Wait to land.
3. Wait 2 s. Press **Space**, then **Q** at the top of the jump (the dash at the apex). Wait to land.
4. Wait 2 s. Press **Q** on the ground (the plain dash). Wait for its dash line.
5. Repeat steps 2 and 3 once each while holding **A** or **D** only until you press Q; after Q, let go of **every**
   key and do not touch the keyboard until the dash line is printed.

Expected: every dash line ends `ok`, the `moved` value is 9 to 15, and the speeds are under 5. The
`[rising]` dashes also print that the exit was observed in the air; if one says `INCONCLUSIVE for the air`,
press Q earlier and repeat it. An `[apex or falling]` dash may well land before its exit sample: for it the
check is `moved`, no residual speed and no sliding after landing. The jumps with a dash rise within 1.5 studs
of the plain jump. Count the dash lines: a Q the server refused prints nothing, so missing lines mean missing
trials (report them): you should see a `[grounded]` one, at least two `[rising]` and two `[apex or falling]`
lines. Do not count a trial that printed a dash of the wrong kind.

Failure: the dash flattens or cancels the jump (a much lower rise); the character keeps sliding in the air
or after landing (a speed of 5 or more); a dash far past 17 studs; red text. If no `landed:` line prints for a
jump (no rise above 1), the jump did not happen: report it and repeat.

**S10-8. Dash: what the client and the server each see (diagnostic, real keys, about 12 min).**

Why: in the self-test some accepted dashes moved the character not at all (the first one or two after the
character was moved 2000 studs onto a new floor), and dashes that do move go about 11.4 studs, not 14. The
character is simulated by its own client, so the server only sees its movement when the client reports it.
This compares the two sides on one shared clock (`workspace:GetServerTimeNow()`), with dashes from the real
**Q** key. It judges nothing: it prints numbers, one line per dash on each side. It changes nothing in the
game except in part C (physics ownership, restored in the same part) and the temporary floor of part B.

Setup: Test > Clients and Servers: **1 Player**, Start. Two windows: the server and the client. Keep the
window you are typing in focused; Studio slows down unfocused windows.

1. In the **server** window's Command Bar (Server context), paste and run the server recorder. It records 300 s.

```lua
-- S10-8 server recorder: one line per dash, times on the shared server clock.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local function now() return workspace:GetServerTimeNow() end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local connections = {}
local function watchCharacter(player, character)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root then return end
	table.insert(connections, root.ChildAdded:Connect(function(child)
		if child.Name ~= "DashVelocity" then return end
		local born, start = now(), root.Position
		local owner = root:GetNetworkOwner()
		local seenAt, peak = nil, 0
		local beat = RunService.Heartbeat:Connect(function()
			local speed = flat(root.AssemblyLinearVelocity).Magnitude
			peak = math.max(peak, speed)
			if seenAt == nil and speed > 5 then seenAt = now() end
		end)
		while child.Parent ~= nil do child.AncestryChanged:Wait() end
		local gone = now()
		local atEnd = flat(root.Position - start).Magnitude
		task.wait(1)
		beat:Disconnect()
		print(string.format(
			"[S10-8 server] %s: constraint %.3f to %.3f (%.3f s), owner %s, movement seen %s, peak %.0f, moved %.1f by its end, %.1f 1 s later",
			player.Name, born, gone, gone - born, if owner then owner.Name else "server",
			if seenAt then string.format("%+.3f s", seenAt - born) else "never", peak, atEnd,
			flat(root.Position - start).Magnitude))
	end))
end
for _, player in Players:GetPlayers() do
	if player.Character then task.spawn(watchCharacter, player, player.Character) end
	table.insert(connections, player.CharacterAdded:Connect(function(c) watchCharacter(player, c) end))
end
print("[S10-8 server] streaming", workspace.StreamingEnabled, tostring(workspace.StreamingIntegrityMode), "recording 300 s")
task.delay(300, function()
	for _, c in connections do c:Disconnect() end
	print("[S10-8 server] stopped")
end)
```

2. In the **client** window's Command Bar (it runs in the Client context there), paste and run the client
   recorder. It records 300 s.

```lua
-- S10-8 client recorder: what this client sees of its own character's dashes.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local player = Players.LocalPlayer
local function now() return workspace:GetServerTimeNow() end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local connections = {}
local function watchCharacter(character)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not root or not humanoid then return end
	table.insert(connections, root.ChildAdded:Connect(function(child)
		if child.Name ~= "DashVelocity" then return end
		local arrived, start = now(), root.Position
		local state, age, anchored = humanoid:GetState().Name, root.ReceiveAge, root.Anchored
		local enabledAt = if child.Enabled then arrived else nil
		local target, peak, movedAt = child.VectorVelocity.Magnitude, 0, nil
		local enabledWatch = child:GetPropertyChangedSignal("Enabled"):Connect(function()
			if enabledAt == nil and child.Enabled then enabledAt = now() end
		end)
		local beat = RunService.Heartbeat:Connect(function()
			if child.Parent ~= nil then
				target = math.max(target, child.VectorVelocity.Magnitude)
			end
			local speed = flat(root.AssemblyLinearVelocity).Magnitude
			peak = math.max(peak, speed)
			if movedAt == nil and speed > 5 then movedAt = now() end
		end)
		while child.Parent ~= nil do child.AncestryChanged:Wait() end
		local gone = now()
		enabledWatch:Disconnect()
		local atEnd = flat(root.Position - start).Magnitude
		task.wait(1)
		beat:Disconnect()
		print(string.format(
			"[S10-8 client] constraint here %.3f to %.3f (%.3f s), enabled %s, target peak %.0f, humanoid %s, ReceiveAge %.2f, anchored at arrival %s, movement %s, peak %.0f, moved %.1f by its end, %.1f 1 s later",
			arrived, gone, gone - arrived,
			if enabledAt then string.format("%+.3f s", enabledAt - arrived) else "never seen enabled", target, state, age,
			tostring(anchored), if movedAt then string.format("%+.3f s", movedAt - arrived) else "never",
			peak, atEnd, flat(root.Position - start).Magnitude))
	end))
end
if player.Character then task.spawn(watchCharacter, player.Character) end
table.insert(connections, player.CharacterAdded:Connect(watchCharacter))
print("[S10-8 client] streaming", workspace.StreamingEnabled, "recording 300 s")
task.delay(300, function()
	for _, c in connections do c:Disconnect() end
	print("[S10-8 client] stopped")
end)
```

`ReceiveAge` is 0 when this client simulates the character itself.

3. **Part A, ordinary ground.** Click into the client window's 3D view once (that click is an attack), wait
   2 s, then press **Q** five times, 2 s apart, standing still, with the camera untouched.
4. **Part B, the first dashes after a long move.** In the server window run:

```lua
local p = game.Players:GetPlayers()[1]
local floor = Instance.new("Part")
floor.Name, floor.Anchored, floor.Size = "S10-8 floor", true, Vector3.new(320, 4, 320)
floor.CFrame = CFrame.new(2000, 300, 2000)
floor.Parent = workspace
p.Character:PivotTo(CFrame.new(2000, 305.2, 2000))
print("[S10-8] moved at", workspace:GetServerTimeNow())
```

   Then at once click the client window's 3D view (that click is an attack), wait 1 s and press **Q**, then
   again every 2 s, five dashes in all. Note what you see in the client window:
   does the character move on the first dashes, does the ground appear late, does it fall.
5. **Part C, server-owned physics (diagnostic only; the scripted version is S10-8c, use that one).** Still on the floor, in the server window run
   `game.Players:GetPlayers()[1].Character.HumanoidRootPart:SetNetworkOwner(nil)`, then press **Q** three
   times, 2 s apart, in the client window. Then restore, in the server window:
   `game.Players:GetPlayers()[1].Character.HumanoidRootPart:SetNetworkOwnershipAuto()`. Walking may feel
   sluggish while the server owns the character; that is expected and ends with the restore.
6. **Part D, the first dash after a respawn.** In the server window run
   `game.Players:GetPlayers()[1]:LoadCharacter()`; as soon as the new character stands, press **Q**, then again
   2 s later. Then clean up in the server window: `workspace["S10-8 floor"]:Destroy()`.
7. Copy the Output of **both** windows (or tell me the run's time: the agent can read Studio's own logs).

Expected: nothing is judged here. What the lines answer: whether the client got the constraint and enabled it
(and how late), whether the client moved during the constraint's life, whether the first dashes after the
long move or a respawn are the ones that fail, whether server-owned physics behaves differently, and how far
each side says the character went.

**S10-8b. Dash right after a long move: scheduled retry of S10-8 part B (about 6 min).**

History: the first attempt at part B was done by hand. The teleport script ran twice (two overlapping floors),
two copies of each recorder were running, and the first dash came 19.298 s after the last teleport, so the
character had long settled. Its six dashes are valid settled-ground observations (mean 11.18 studs) and say
nothing about dashes right after a move. This retry removes those problems: the scripts below replace
each other (a newer copy stops an older copy of the same recorder), there is exactly one floor, the teleport
is scheduled with a countdown shown on the Client window's screen, and every line says how long after the
teleport it happened, on the shared server clock. The client recorder also logs each real **Q** key press (a
passive listener: it does not touch the game's own input), so a press that makes no dash is visible.

Setup: the same session as S10-8 (Test > Clients and Servers: **1 Player**). Wait until the earlier
recorders (the ones without "v2" in their first Output line) have printed `stopped`.

1. **Server window**, Command Bar (Server context): paste and run the server recorder v2.

```lua
-- S10-8 server recorder v2: one line per dash. A newer copy of this script replaces an older one.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local token = tostring(os.clock())
workspace:SetAttribute("S10_8ServerRecorder", token)
local function live() return workspace:GetAttribute("S10_8ServerRecorder") == token end
local function now() return workspace:GetServerTimeNow() end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local function sinceTeleport(t, at)
	return if type(at) == "number" then string.format("%+.3f s", t - at) else "no teleport yet"
end
local connections = {}
local function stop(why)
	for _, c in connections do c:Disconnect() end
	table.clear(connections)
	print("[S10-8 server] recorder stopped:", why)
end
table.insert(connections, workspace:GetAttributeChangedSignal("S10_8ServerRecorder"):Connect(function()
	if not live() then stop("replaced or cleared") end
end))
local function watchCharacter(player, character)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root or not live() then return end
	table.insert(connections, root.ChildAdded:Connect(function(child)
		if child.Name ~= "DashVelocity" or not live() then return end
		local born, start = now(), root.Position
		local teleportMark = workspace:GetAttribute("S10_8TeleportAt")
		local owner = root:GetNetworkOwner()
		local seenAt, peak = nil, 0
		local beat = RunService.Heartbeat:Connect(function()
			local speed = flat(root.AssemblyLinearVelocity).Magnitude
			peak = math.max(peak, speed)
			if seenAt == nil and speed > 5 then seenAt = now() end
		end)
		table.insert(connections, beat)
		while child.Parent ~= nil do child.AncestryChanged:Wait() end
		local gone = now()
		local atEnd = flat(root.Position - start).Magnitude
		task.wait(1)
		beat:Disconnect()
		if not live() then return end
		print(string.format(
			"[S10-8 server] %s: constraint made %s after the teleport, lived %.3f s, owner %s, movement seen %s, peak %.0f, moved %.1f by its end, %.1f 1 s later",
			player.Name, sinceTeleport(born, teleportMark), gone - born, if owner then owner.Name else "server",
			if seenAt then string.format("%+.3f s", seenAt - born) else "never", peak, atEnd,
			flat(root.Position - start).Magnitude))
	end))
end
for _, player in Players:GetPlayers() do
	if player.Character then task.spawn(watchCharacter, player, player.Character) end
	table.insert(connections, player.CharacterAdded:Connect(function(c) watchCharacter(player, c) end))
end
print("[S10-8 server] recorder v2 running for 900 s")
task.delay(900, function()
	if live() then stop("900 s are up") end
end)
```

   Expected: `[S10-8 server] recorder v2 running for 900 s`.

2. **Client window**, Command Bar (Client context): paste and run the client recorder v2.

```lua
-- S10-8 client recorder v2: dashes and real Q presses. A newer copy of this script replaces an older one.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local player = Players.LocalPlayer
local token = tostring(os.clock())
workspace:SetAttribute("S10_8ClientRecorder", token)
local function live() return workspace:GetAttribute("S10_8ClientRecorder") == token end
local function now() return workspace:GetServerTimeNow() end
local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local function sinceTeleport(t, at)
	return if type(at) == "number" then string.format("%+.3f s", t - at) else "no teleport yet"
end
local connections = {}
local function stop(why)
	for _, c in connections do c:Disconnect() end
	table.clear(connections)
	print("[S10-8 client] recorder stopped:", why)
end
table.insert(connections, workspace:GetAttributeChangedSignal("S10_8ClientRecorder"):Connect(function()
	if not live() then stop("replaced or cleared") end
end))
table.insert(connections, UserInputService.InputBegan:Connect(function(input, processed)
	if input.KeyCode ~= Enum.KeyCode.Q or not live() then return end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	print(string.format(
		"[S10-8 client] Q pressed %s after the teleport, game-processed %s, combat state %s, humanoid %s",
		sinceTeleport(now(), workspace:GetAttribute("S10_8TeleportAt")), tostring(processed), tostring(character and character:GetAttribute("CombatState")),
		if humanoid then humanoid:GetState().Name else "none"))
end))
local function watchCharacter(character)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not root or not humanoid or not live() then return end
	table.insert(connections, root.ChildAdded:Connect(function(child)
		if child.Name ~= "DashVelocity" or not live() then return end
		local arrived, start = now(), root.Position
		local teleportMark = workspace:GetAttribute("S10_8TeleportAt")
		local state, age, anchored = humanoid:GetState().Name, root.ReceiveAge, root.Anchored
		local material = humanoid.FloorMaterial.Name
		local floorHere = workspace:FindFirstChild("S10-8 floor") ~= nil
		local enabledAt = if child.Enabled then arrived else nil
		local target, peak, movedAt = child.VectorVelocity.Magnitude, 0, nil
		local enabledWatch = child:GetPropertyChangedSignal("Enabled"):Connect(function()
			if enabledAt == nil and child.Enabled then enabledAt = now() end
		end)
		local beat = RunService.Heartbeat:Connect(function()
			if child.Parent ~= nil then
				target = math.max(target, child.VectorVelocity.Magnitude)
			end
			local speed = flat(root.AssemblyLinearVelocity).Magnitude
			peak = math.max(peak, speed)
			if movedAt == nil and speed > 5 then movedAt = now() end
		end)
		table.insert(connections, beat)
		while child.Parent ~= nil do child.AncestryChanged:Wait() end
		local gone = now()
		enabledWatch:Disconnect()
		local atEnd = flat(root.Position - start).Magnitude
		task.wait(1)
		beat:Disconnect()
		if not live() then return end
		print(string.format(
			"[S10-8 client] constraint arrived %s after the teleport, lived %.3f s, enabled %s, target peak %.0f, humanoid %s on %s, floor present here %s, ReceiveAge %.2f, anchored %s, movement %s, peak %.0f, moved %.1f by its end, %.1f 1 s later",
			sinceTeleport(arrived, teleportMark), gone - arrived,
			if enabledAt then string.format("%+.3f s", enabledAt - arrived) else "never seen enabled",
			target, state, material, tostring(floorHere), age, tostring(anchored),
			if movedAt then string.format("%+.3f s", movedAt - arrived) else "never",
			peak, atEnd, flat(root.Position - start).Magnitude))
	end))
end
if player.Character then task.spawn(watchCharacter, player.Character) end
table.insert(connections, player.CharacterAdded:Connect(watchCharacter))
print("[S10-8 client] recorder v2 running for 900 s")
task.delay(900, function()
	if live() then stop("900 s are up") end
end)
```

   Expected: `[S10-8 client] recorder v2 running for 900 s`.

3. **Server window**: paste and run the scheduled teleport. It removes only parts named `S10-8 floor`, respawns
   the character at the normal spawn, waits until it stands, counts down 20 s on the Client window's screen,
   then creates exactly one floor and teleports the character onto it. Running it again replaces a run that
   is still counting.

```lua
-- S10-8b scheduled teleport (Server context).
local Players = game:GetService("Players")
local COUNTDOWN = 20 -- seconds from "standing" to the teleport
local player = Players:GetPlayers()[1]
assert(player, "no player in the session")
local run = tostring(os.clock())
workspace:SetAttribute("S10_8Run", run)
local function current() return workspace:GetAttribute("S10_8Run") == run end

-- 1. Remove only the S10-8 floors and an old countdown label.
for _, child in workspace:GetChildren() do
	if child.Name == "S10-8 floor" then child:Destroy() end
end
workspace:SetAttribute("S10_8TeleportAt", nil)
local playerGui = player:WaitForChild("PlayerGui")
local oldGui = playerGui:FindFirstChild("S10-8 countdown")
if oldGui then oldGui:Destroy() end

-- 2. A countdown label on the player's screen (the Client window).
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset = "S10-8 countdown", false, true
local label = Instance.new("TextLabel")
label.Size, label.Position = UDim2.fromScale(0.8, 0.1), UDim2.fromScale(0.1, 0.3)
label.BackgroundColor3, label.BackgroundTransparency = Color3.new(0, 0, 0), 0.3
label.TextColor3, label.TextScaled, label.Font = Color3.new(1, 1, 1), true, Enum.Font.GothamBold
label.Text = "S10-8: respawning..."
label.Parent = gui
gui.Parent = playerGui

-- 3. A fresh character at the normal spawn, standing still.
local old = player.Character
player:LoadCharacter()
local character, root, humanoid
local deadline = os.clock() + 10
repeat
	task.wait(0.1)
	character = player.Character
	root = character and character:FindFirstChild("HumanoidRootPart")
	humanoid = character and character:FindFirstChildOfClass("Humanoid")
until (character ~= old and root and humanoid and humanoid.FloorMaterial ~= Enum.Material.Air
	and root.AssemblyLinearVelocity.Magnitude < 1) or os.clock() > deadline
if not current() then return end
if not (character ~= old and root and humanoid and humanoid.FloorMaterial ~= Enum.Material.Air) then
	label.Text = "S10-8: the character is not standing. Run the script again."
	return
end

-- 4. Count down to the teleport.
local teleportAt = os.clock() + COUNTDOWN
repeat
	local left = teleportAt - os.clock()
	label.Text = if left > 6
		then string.format("S10-8: click the 3D view ONCE now, then hands off. Teleport in %d", math.ceil(left))
		else string.format("S10-8: do not click. Teleport in %d. Press Q at GO", math.max(math.ceil(left), 1))
	task.wait(0.1)
	if not current() then return end
until os.clock() >= teleportAt

-- 5. Exactly one floor, the clock mark, the teleport.
local floor = Instance.new("Part")
floor.Name, floor.Anchored, floor.Size = "S10-8 floor", true, Vector3.new(320, 4, 320)
floor.CFrame = CFrame.new(2000, 300, 2000)
floor.Parent = workspace
local floors = 0
for _, child in workspace:GetChildren() do
	if child.Name == "S10-8 floor" then floors += 1 end
end
local at = workspace:GetServerTimeNow()
workspace:SetAttribute("S10_8TeleportAt", at)
character:PivotTo(CFrame.new(2000, 305.2, 2000))
label.Text = "GO: press Q now, then about every 2 s. Five dashes."
print(string.format("[S10-8] teleported at %.3f, floors named S10-8 floor: %d", at, floors))
task.delay(20, function()
	gui:Destroy()
end)
```

   Expected on the Server Output: `[S10-8] teleported at 17977xxxxx.xxx, floors named S10-8 floor: 1`.

4. **Client window**, straight after pasting step 3: the label shows on the screen. While it says "click the 3D
   view ONCE" (the first 14 s), click once in the 3D view (that click is a light attack) and then take your
   hand off the mouse; keep one finger on **Q**. Do not press W, A, S or D.
   When the label says **GO** press **Q**, then press **Q** about every 2 s until you have pressed it five times.
   Wait 3 s after the last one.

5. Copy both Outputs, or say "done" and the agent reads Studio's logs.

What each line answers: `Q pressed ... after the teleport` is the teleport-to-press interval, and
`game-processed false` means no on-screen control consumed the key (it does not prove that a request was sent).
`constraint arrived ... after the teleport` is the teleport-to-dash interval as the client saw it. A Q line
with no dash line after it is a dash that did not start (refused by the server or never sent); the combat state
in the Q line is context, not proof of the reason. In the dash lines, `movement never` or a client `moved` near
0.0, a Humanoid state other than `Running`, `Air` as the floor material, or `floor present here false` are
evidence that the character or its ground was not ready on the client, not proof of cause. Intervals use the
synchronized server clock, which a client estimates to within tens of milliseconds. Nothing here is judged;
the agent reads the lines.

When finished, in the Server window (this also stops the server recorder and respawns the character):

```lua
for _, child in workspace:GetChildren() do
	if child.Name == "S10-8 floor" then child:Destroy() end
end
workspace:SetAttribute("S10_8Run", nil)
workspace:SetAttribute("S10_8TeleportAt", nil)
workspace:SetAttribute("S10_8ServerRecorder", nil)
local player = game:GetService("Players"):GetPlayers()[1]
local gui = player and player:FindFirstChild("PlayerGui") and player.PlayerGui:FindFirstChild("S10-8 countdown")
if gui then gui:Destroy() end
if player then player:LoadCharacter() end
print("[S10-8] cleaned up")
```

and in the Client window: `workspace:SetAttribute("S10_8ClientRecorder", nil)`.

**S10-8c. Dash with temporary server-owned physics (S10-8 part C, scripted, about 3 min).**

Diagnostic only: for about 25 s the server simulates the character instead of its client, to see whether the
dash distance and the late server view depend on the client owning the character. Nothing in the game's own
code changes. The script switches ownership with `SetNetworkOwner(nil)`, checks that the owner really is the
server, shows a cue for each Q press (four cues, 4 s apart, so no observation window overlaps the next), then
restores `SetNetworkOwnershipAuto()` and checks that Player1 owns the character again, also if it stops early.

Setup: the session of S10-8b with its floor and the v2 recorders still running (they run 900 s; if they have
printed `stopped`, paste them again from S10-8b steps 1 and 2). Run the script once: a second paste while one is
still going is refused with a `refused:` line in the Output, and a refused run changes nothing. In this part the recorders' "after the
teleport" means after the ownership switch: the script sets that mark to the switch time (and clears it at its end, only if it is still its own). The server
recorder prints `owner server` at each constraint's creation when the switch worked; on the client,
`ReceiveAge` is above 0 while the server owns the character.

0. **Preparation, before the script (about 2 min).** In the **Server window** run the read-only state check below. It prints five `[S10-8c check]` lines (three if there is no character) and changes nothing.

```lua
-- S10-8c state check (Server context). Read-only: it prints and changes nothing.
local Players = game:GetService("Players")
local player = Players:GetPlayers()[1]
local character = player and player.Character
local root = character and character:FindFirstChild("HumanoidRootPart")
local humanoid = character and character:FindFirstChildOfClass("Humanoid")
local floors = 0
for _, child in workspace:GetChildren() do
	if child.Name == "S10-8 floor" then floors += 1 end
end
local function attribute(name)
	local value = workspace:GetAttribute(name)
	return if value == nil then "none" else tostring(value)
end
print(string.format("[S10-8c check] players %d, first player %s, character %s, health %s",
	#Players:GetPlayers(), if player then player.Name else "none", tostring(character ~= nil),
	if humanoid then string.format("%.0f", humanoid.Health) else "n/a"))
print(string.format("[S10-8c check] parts named S10-8 floor: %d", floors))
if root and humanoid then
	local flat = Vector3.new(root.Position.X - 2000, 0, root.Position.Z - 2000).Magnitude
	local owner = root:GetNetworkOwner()
	local ok, automatic = pcall(function() return root:GetNetworkOwnershipAuto() end)
	print(string.format("[S10-8c check] position (%.1f, %.1f, %.1f), %.1f studs from the floor centre, floor material %s, speed %.1f",
		root.Position.X, root.Position.Y, root.Position.Z, flat, humanoid.FloorMaterial.Name, root.AssemblyLinearVelocity.Magnitude))
	print(string.format("[S10-8c check] network owner %s, ownership automatic %s, combat state %s",
		if owner then owner.Name else "server", tostring(ok and automatic), tostring(character:GetAttribute("CombatState"))))
end
print(string.format("[S10-8c check] claims: S10_8cRun %s, S10_8dRun %s, S10_8eRun %s | marks: S10_8Run %s, S10_8TeleportAt %s",
	attribute("S10_8cRun"), attribute("S10_8dRun"), attribute("S10_8eRun"), attribute("S10_8Run"), attribute("S10_8TeleportAt")))
```

   Good state: `players 1`, `character true` with health above 0; `parts named S10-8 floor: 1`; a position within about 80 studs of the floor centre (the S10-8c script moves the character back to the middle itself) with a floor material other than `Air` and speed below 1; `network owner Player1, ownership automatic true`; and `S10_8cRun none, S10_8dRun none, S10_8eRun none`. The marks `S10_8Run` and `S10_8TeleportAt` may still hold values from S10-8b: that is fine, S10-8c replaces `S10_8TeleportAt` at the owner switch. The check cannot tell whether a recorder is running (a recorder that timed out leaves its attribute behind): only a recorder's own `running for 900 s` line shows that it started.
   Then paste the **server recorder v2** (S10-8b step 1) in the Server window and the **client recorder v2** (S10-8b step 2) in the Client window, and wait for both `recorder v2 running for 900 s` lines. Press nothing and click nothing until the script of step 1 below is pasted (a Q press now would be logged against S10-8b's old teleport mark).
   If the check shows no player, no character, no floor or more than one, an owner other than Player1, or a claim that is not `none`, do not continue: do the clean restart described after the run.

1. **Server window**, Command Bar: paste and run.

```lua
-- S10-8c: temporary server-owned physics (Server context). Restores automatic ownership at the end.
local Players = game:GetService("Players")
local CUES, CUE_GAP, FIRST_CUE = 4, 4, 8 -- cues, seconds between cues, seconds to the first cue
local player = Players:GetPlayers()[1]
assert(player, "no player in the session")
local run = tostring(os.clock())
local function current() return workspace:GetAttribute("S10_8cRun") == run end
local function superseded()
	local value = workspace:GetAttribute("S10_8cRun")
	return value ~= nil and value ~= run
end
-- A refused paste only prints: it must not touch the cue label or any state of a run that is going.
local function refuse(why) print("[S10-8c] refused: " .. why) end

-- Preflight. Nothing is claimed or changed until it has passed.
local playerGui = player:WaitForChild("PlayerGui") -- waited for here: no yield is allowed after the claim
local character = player.Character
local root = character and character:FindFirstChild("HumanoidRootPart")
local humanoid = character and character:FindFirstChildOfClass("Humanoid")
if not (root and humanoid and workspace:FindFirstChild("S10-8 floor")) then
	return refuse("no character or no S10-8 floor; run the S10-8b teleport first")
end
local function ownerName()
	local owner = root:GetNetworkOwner()
	return if owner then owner.Name else "server"
end
local function automatic()
	local ok, value = pcall(function() return root:GetNetworkOwnershipAuto() end)
	return ok and value
end
local function report(tag)
	print(string.format("[S10-8c] %s: owner %s, ownership automatic %s", tag, ownerName(), tostring(automatic())))
end
if workspace:GetAttribute("S10_8cRun") ~= nil or workspace:GetAttribute("S10_8dRun") ~= nil or workspace:GetAttribute("S10_8eRun") ~= nil or root:GetNetworkOwner() ~= player then
	report("refused")
	return refuse("a run is going, or Player1 does not own the character; wait for 'finished' or stop it")
end
local function standing()
	return humanoid.FloorMaterial ~= Enum.Material.Air and root.AssemblyLinearVelocity.Magnitude < 1
end
local function onFloor()
	local flat = Vector3.new(root.Position.X - 2000, 0, root.Position.Z - 2000).Magnitude
	return flat <= 80 and root.Position.Y >= 301 and root.Position.Y <= 310
end
-- Four dashes of about 11 studs must fit on the floor, and the character must be settled on it.
if not onFloor() then
	character:PivotTo(CFrame.new(2000, 305.2, 2000))
	print("[S10-8c] the character was put back at the middle of the floor")
	task.wait(1)
end
local deadline = os.clock() + 10
while not (standing() and onFloor()) and os.clock() < deadline do task.wait(0.1) end
if not (standing() and onFloor()) or player.Character ~= character then
	return refuse("the character is not standing on the floor; run the script again")
end

local label
local function say(text)
	if label then label.Text = text end
end
local mark -- this run's timestamp in S10_8TeleportAt; only this run clears it, and only while it is still there
local function clearMark()
	if mark and workspace:GetAttribute("S10_8TeleportAt") == mark then
		workspace:SetAttribute("S10_8TeleportAt", nil)
	end
end
local claimed = false -- only a run that holds the claim may restore ownership
local function check()
	if not current() then error("stopped by a newer run or by the stop command", 0) end
	if player.Character ~= character or root.Parent == nil or humanoid.Health <= 0 then
		error("the character is gone or dead", 0)
	end
end
local function pause(seconds)
	local untilTime = os.clock() + seconds
	repeat
		check()
		task.wait(0.1)
	until os.clock() >= untilTime
	check()
end

local ok, err = pcall(function()
	-- Claim. No yield between the last checks and the claim, so two overlapping pastes cannot both win.
	local can, why = root:CanSetNetworkOwnership()
	if not can then error("ownership cannot be set: " .. tostring(why), 0) end
	if workspace:GetAttribute("S10_8cRun") ~= nil or workspace:GetAttribute("S10_8dRun") ~= nil or workspace:GetAttribute("S10_8eRun") ~= nil or root:GetNetworkOwner() ~= player then
		error("another run claimed it first", 0)
	end
	workspace:SetAttribute("S10_8cRun", run)
	claimed = true
	local oldGui = playerGui:FindFirstChild("S10-8c cue")
	if oldGui then oldGui:Destroy() end
	local gui = Instance.new("ScreenGui")
	gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset = "S10-8c cue", false, true
	label = Instance.new("TextLabel")
	label.Size, label.Position = UDim2.fromScale(0.8, 0.1), UDim2.fromScale(0.1, 0.3)
	label.BackgroundColor3, label.BackgroundTransparency = Color3.new(0, 0, 0), 0.3
	label.TextColor3, label.TextScaled, label.Font = Color3.new(1, 1, 1), true, Enum.Font.GothamBold
	label.Parent = gui
	gui.Parent = playerGui
	task.delay(90, function()
		gui:Destroy()
	end)
	check()
	report("before")
	root:SetNetworkOwner(nil)
	local until1 = os.clock() + 3
	while root:GetNetworkOwner() ~= nil and os.clock() < until1 do
		task.wait(0.05)
	end
	check()
	report("after SetNetworkOwner(nil)")
	if root:GetNetworkOwner() ~= nil then error("the server did not take ownership", 0) end
	mark = workspace:GetServerTimeNow()
	workspace:SetAttribute("S10_8TeleportAt", mark)
	say("S10-8c: the server owns the character. Click the 3D view ONCE now, then hands off.")
	local start = os.clock()
	for i = 1, CUES do
		pause(start + FIRST_CUE + (i - 1) * CUE_GAP - os.clock())
		say(string.format("PRESS Q ONCE NOW (%d of %d)", i, CUES))
		print(string.format("[S10-8c] cue %d of %d at +%.3f s after the owner switch, owner %s", i, CUES, workspace:GetServerTimeNow() - mark, ownerName()))
		pause(1.5)
		say(if i < CUES then "wait for the next cue; do not press Q" else "wait: the last dash is settling; do not press Q")
	end
	pause(CUE_GAP)
end)
if not ok then
	print("[S10-8c] stopped early:", err)
	say("S10-8c stopped: do not press Q. Restoring ownership...")
end

-- Restore, whatever happened above, unless another run holds the claim (it restores at its own end).
-- This wait is bounded and deliberately not cancelled by the stop command: restoring must finish.
if not claimed then
	print("[S10-8c] nothing was changed: this run never held the claim")
elseif superseded() then
	clearMark()
	print("[S10-8c] another run holds the claim; it restores ownership at its own end")
else
	local back = false
	if root.Parent == nil then
		print("[S10-8c] the character is gone; its ownership went with it")
		say("S10-8c stopped: the character is gone.")
	else
		local until2 = os.clock() + 5
		repeat
			local restored, restoreError = pcall(function() root:SetNetworkOwnershipAuto() end)
			if not restored then print("[S10-8c] SetNetworkOwnershipAuto failed:", restoreError) end
			task.wait(0.5)
			back = root.Parent ~= nil and root:GetNetworkOwner() == player and automatic()
		until back or root.Parent == nil or superseded() or os.clock() >= until2
		if root.Parent ~= nil then report("after SetNetworkOwnershipAuto") end
		say(if back
			then "S10-8c finished: Player1 owns the character again."
			else "S10-8c finished, but ownership is NOT back with Player1: tell the agent.")
	end
	clearMark()
	if current() then workspace:SetAttribute("S10_8cRun", nil) end
end
```

   Expected on the Server Output: `[S10-8c] before: owner Player1, ownership automatic true`, then
   `after SetNetworkOwner(nil): owner server, ownership automatic false`, then four `cue n of 4` lines, then
   `after SetNetworkOwnershipAuto: owner Player1, ownership automatic true`.

2. **Client window**, straight after pasting: the label appears. Within the first 6 s click the 3D view
   **once** (a light attack), then hands off the mouse and **stay in the Client window**; do not press W, A, S or
   D. Read these steps before pasting, not after. Leaving the window and coming back needs another click, and a
   click on the 3D view is a second light attack: in the 2026-12-19 run it landed 0.36 s before cue 1, so the
   first press found the fighter Attacking. If you did leave, re-focus by clicking the window's title bar, not the
   3D view (untested: if no `Q pressed` line appears for a cue, the window did not have keyboard focus). A Q whose
   client line shows a combat state other than `Idle` is not a valid sample.
3. Press **Q once** at each of the four cues ("PRESS Q ONCE NOW"), not at any other time. The first cue comes
   8 s after the switch, then every 4 s. After the label says "finished" you are done.

To stop early, in the Server window: `workspace:SetAttribute("S10_8cRun", nil)`. The script notices within a
tenth of a second and restores ownership the same way. If a run died without finishing and every new paste is refused
while Player1 does own the character, clear the claim: `workspace:SetAttribute("S10_8cRun", nil)`. If ownership is ever stuck, in the Server window:
`game.Players:GetPlayers()[1].Character.HumanoidRootPart:SetNetworkOwnershipAuto()`; respawning the character
(the S10-8b cleanup script) also resets it.

**Clean restart (when the state check is bad, a window is gone, or the session is more than about an hour old).**

1. Press Stop (Test > Stop) so both windows close and Studio is back in Edit mode.
2. Rojo must be serving this checkout (its terminal shows `Rojo server listening`, port 34872) and the Rojo plugin must show connected in the Edit window; reconnect it there if not.
3. Test > Clients and Servers: **1 Player**, **Start**. Wait until both windows have loaded and the Server Output shows no red lines.
4. Server window: S10-8b step 1 (server recorder v2). Client window: S10-8b step 2 (client recorder v2). Wait for both `running for 900 s` lines.
5. Server window: S10-8b step 3 (scheduled teleport). Do not click and do not press Q. Wait for `[S10-8] teleported at ... floors named S10-8 floor: 1` (about 25 s), then 5 s more. Ignore the "GO" label: it belongs to S10-8b.
6. Run the state check again; it must show the good state. Then continue with step 1 of the run.

What to read: the server lines should say `owner server` for each dash made while the server owned the
character; the client lines should show `ReceiveAge` above 0.00 (expected, but not proof of ownership: the server recorder's `owner` at each constraint's creation is the record); compare `moved ... by its end` and `1 s later`
on both sides with the client-owned runs (about 11 studs, server movement seen 0.3 to 0.4 s late). Nothing is
judged here.

**S10-8c result (run 2026-12-19; developer-reported and cross-read against Studio's own Output log of both windows; the agent ran nothing in Studio).**

Ownership: before, `owner Player1, ownership automatic true`; after `SetNetworkOwner(nil)`, `owner server,
ownership automatic false`; about 26 s later, after `SetNetworkOwnershipAuto()`, `owner Player1, ownership
automatic true`. Restoration: pass. Four Q presses; three made a dash and one did not (cue 1, below).

| Cue | Q, s after the owner switch | Constraint made, s | Life, s | Server saw movement after the constraint, s | Server moved: end / 1 s later | Client constraint arrived, s | Client ReceiveAge | Client saw movement after arrival, s | Client moved: end / 1 s later |
|---|---|---|---|---|---|---|---|---|---|
| 1 | 9.220 (client CombatState Attacking) | none | | | | | | | |
| 2 | 12.705 | 12.767 | 0.223 | 0.048 | 12.9 / 12.9 | 12.896 | 0.14 | 0.378 | 0.2 / 12.9 |
| 3 | 16.768 | 16.809 | 0.257 | 0.003 | 13.0 / 13.0 | 16.842 | 0.12 | 0.376 | 0.1 / 13.0 |
| 4 | 20.752 | 20.794 | 0.241 | 0.001 | 12.6 / 12.6 | 20.829 | 0.11 | 0.321 | 0.3 / 12.6 |

- All three dashes: owner `server` at creation; client constraint enabled at arrival (+0.000 s); target and client
  peak 67; humanoid Running on Plastic; floor present on the client; root unanchored; client and server final
  distances equal. Zero-movement failures: 0. Distances 12.6 to 13.0 (mean 12.83), inside the Temporary 11 to 17
  window; nothing is judged against a threshold here.
- The late view reversed: the server saw the movement 0.001 to 0.048 s after the constraint (client-owned runs:
  0.13 to 0.93 s), and the client saw it 0.32 to 0.38 s after arrival, with ReceiveAge 0.11 to 0.14 and 0.1 to 0.3
  studs moved by the constraint's end. Three samples support the replication-delay explanation; they do not prove it.
- The distances are above the client-owned fixture-floor runs and above the 12.3 figure of the single-axis model
  (DASH_INVESTIGATION.md, section 2.3). The aim was not recorded in this run. The calibration is unchanged.
- Not established: the cause of the S10-1 zero-movement failure (undetermined), behavior at real latency, behavior
  with a second player.

Cue 1: the client recorder logged combat state `Attacking` at the press and the server made no constraint. The
request log was not running in this run, so the server's decision on that press was not recorded. Studio's client
log shows the Client window became active at 21:32:08.58 (log clock, UTC), 0.36 s before that Q, after an earlier
activation at 21:32:02.64 and a deactivation at 21:32:03.83. The first light-attack stage is Attacking for 0.25 s
(0.10 startup plus 0.15 active, `LightCombo`), so the likely cause is the click that re-focused the window just
before the cue: it was a light attack. This is inferred from window-activation times; clicks are not logged. The
press is excluded from every physics figure above, and nothing else about combat gating is concluded from it. The
focus instructions in step 2 above were changed for this; the S10-8c script is unchanged.

**S10-8d. First dash after a respawn (S10-8 part D, scripted, about 3 min).**

Question: does the first real **Q** after a fresh character appears work, and if it does not, is it a refused
request or an accepted dash that does not move? Observation only: nothing in the game changes. Run it on the
spawn (no teleport, no floor), so it also gives a spawn-ground distance for comparison with part A (11.7 to
12.3 studs).

Setup: the same session (Test > Clients and Servers: **1 Player**). To avoid old characters and old recorders
contaminating the run, paste the three scripts below **fresh, in this order**: each replaces an older copy of
itself, so no cleanup of the earlier parts is needed. S10-8c must have printed `finished` (ownership back with
Player1) first. The S10-8c, S10-8d and S10-8e scripts refuse to start while any one of the three is running.

1. **Server window**: the server recorder v2 (S10-8b, step 1).
2. **Client window**: the client recorder v2 (S10-8b, step 2). It logs each Q press with the combat state and the
   humanoid state at that moment.
3. **Server window**: the request log. One line per request the server decided on (Studio only). This is the
   server's own evidence for a press that made no dash.

```lua
-- S10-8 request log (Server context): one line per ActionRequest the server decided on, with the fighter's
-- combat state now. Studio only (the outcome counters exist only there). A newer paste replaces an older one.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local event = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ActionRequest")
local token = tostring(os.clock())
workspace:SetAttribute("S10_8RequestLog", token)
local function live() return workspace:GetAttribute("S10_8RequestLog") == token end
local OUTCOMES = { "Throttled", "Invalid", "Unhandled", "Stale", "NoExecutor", "Refused", "Executed" }
local seen, connections = {}, {}
local function stop(why)
	for _, connection in connections do connection:Disconnect() end
	table.clear(connections)
	print("[S10-8 request] log stopped:", why)
end
table.insert(connections, workspace:GetAttributeChangedSignal("S10_8RequestLog"):Connect(function()
	if not live() then
		stop(if workspace:GetAttribute("S10_8RequestLog") == nil then "expired or cleared" else "replaced")
	end
end))
for _, name in OUTCOMES do
	seen[name] = event:GetAttribute(name) or 0
	table.insert(connections, event:GetAttributeChangedSignal(name):Connect(function()
		local total = event:GetAttribute(name) or 0
		local count = total - seen[name]
		seen[name] = total
		if count <= 0 or not live() then return end
		local player = Players:GetPlayers()[1]
		local character = player and player.Character
		local mark = workspace:GetAttribute("S10_8TeleportAt")
		print(string.format(
			"[S10-8 request] %s%s %s, CombatState now %s",
			name,
			if count > 1 then string.format(" x%d", count) else "",
			if type(mark) == "number"
				then string.format("%+.3f s after the mark", workspace:GetServerTimeNow() - mark)
				else "(no mark)",
			tostring(character and character:GetAttribute("CombatState"))
		))
	end))
end
task.delay(900, function()
	if live() then workspace:SetAttribute("S10_8RequestLog", nil) end
end)
print("[S10-8 request] log started (900 s)")
```

   Reading it: `Executed` = accepted and started (a dash makes a constraint); `Refused` = the combat code said no
   (state, cooldown, or no room: when CombatState is still `Idle` the line cannot say which of cooldown or no
   room); `Stale` = the sequence gate dropped it; `Throttled` = rate limit; `Invalid` = payload check;
   `Unhandled` and `NoExecutor` = a valid request nothing handled (not expected for Q). A press that appears on the
   client recorder but on none of these lines never reached the server. It sees only real requests: a dash started
   by `CombatDebug` (S10-8e) does not go through it.

4. **Server window**: the Part D script.

```lua
-- S10-8d: the first dash after a respawn (Server context). Observation only.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local player = Players:GetPlayers()[1]
assert(player, "no player in the session")
local playerGui = player:WaitForChild("PlayerGui")
local event = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ActionRequest")
local character0 = player.Character
local root0 = character0 and character0:FindFirstChild("HumanoidRootPart")
local function busy()
	return workspace:GetAttribute("S10_8cRun") ~= nil or workspace:GetAttribute("S10_8dRun") ~= nil or workspace:GetAttribute("S10_8eRun") ~= nil
end
-- No yield from this check to the claim below, so two pastes cannot both win.
if busy() or (root0 and root0:GetNetworkOwner() ~= player) then
	print("[S10-8d] refused: S10-8c, S10-8d or S10-8e is running, or Player1 does not own the character (S10-8c not finished). A dead claim: workspace:SetAttribute(\"S10_8dRun\", nil)")
	return
end
local RUN_ATTRIBUTE = "S10_8dRun"
local run = tostring(os.clock())
workspace:SetAttribute(RUN_ATTRIBUTE, run)

local character, root, humanoid
local function check()
	if workspace:GetAttribute("S10_8dRun") ~= run then error("stopped by the stop command", 0) end
	if character and (player.Character ~= character or not character:IsDescendantOf(workspace) or root.Parent ~= character) then
		error("inconclusive: the character was replaced or removed during the run", 0)
	end
end

local oldGui = playerGui:FindFirstChild("S10-8d cue")
if oldGui then oldGui:Destroy() end
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset = "S10-8d cue", false, true
local label = Instance.new("TextLabel")
label.Size, label.Position = UDim2.fromScale(0.8, 0.1), UDim2.fromScale(0.1, 0.3)
label.BackgroundColor3, label.BackgroundTransparency = Color3.new(0, 0, 0), 0.3
label.TextColor3, label.TextScaled, label.Font = Color3.new(1, 1, 1), true, Enum.Font.GothamBold
label.Parent = gui
gui.Parent = playerGui

local OUTCOMES = { "Throttled", "Invalid", "Unhandled", "Stale", "NoExecutor", "Refused", "Executed" }
local connections = {}
local mark
-- Set once the respawn call has returned: the claim is kept until then (it would replace the character under the next run).
local respawnStarted, respawnDone, gaveUp = false, false, false
local function flat(v) return Vector3.new(v.X, 0, v.Z) end
local standingStates = {
	[Enum.HumanoidStateType.Running] = true,
	[Enum.HumanoidStateType.RunningNoPhysics] = true,
	[Enum.HumanoidStateType.Landed] = true,
}

local ok, err = pcall(function()
	-- 1. Focus countdown: the click that gives the Client window focus is a light attack, so it happens
	-- before the new character exists and before anything is counted.
	local startsAt = os.clock() + 8
	repeat
		check()
		label.Text = string.format("S10-8d: click the 3D view ONCE now, then hands off. Respawn in %d", math.ceil(startsAt - os.clock()))
		task.wait(0.1)
	until os.clock() >= startsAt
	check()

	-- 2. Count the request outcomes from here on. One that arrives before the cue is kept apart: it is not
	-- the measured press, and it makes the run inconclusive.
	local counts = {}
	for _, name in OUTCOMES do counts[name] = event:GetAttribute(name) or 0 end
	local cueAt: number? = nil
	local early, measured = {}, {}
	local measuredTotal = 0
	local function stateText()
		return string.format("CombatState %s, humanoid %s", tostring(character and character:GetAttribute("CombatState")), if humanoid then humanoid:GetState().Name else "none")
	end
	for _, name in OUTCOMES do
		table.insert(connections, event:GetAttributeChangedSignal(name):Connect(function()
			local total = event:GetAttribute(name) or 0
			local count = total - counts[name]
			counts[name] = total
			if count <= 0 then return end
			local line = string.format("%s%s %s (%s)", name, if count > 1 then string.format(" x%d", count) else "",
				if cueAt then string.format("%+.3f s after the cue", os.clock() - cueAt) else "BEFORE the cue", stateText())
			if cueAt then measuredTotal += count table.insert(measured, { name = name, line = line }) else table.insert(early, line) end
			print("[S10-8d] request outcome:", line)
		end))
	end

	-- 3. Respawn (the engine's asynchronous call, in its own thread, as the harness does: a cancelled yielding call
	-- never returns) and record readiness. The 15 s bound covers everything from here, and a stop is noticed.
	label.Text = "S10-8d: respawning..."
	local old = player.Character
	mark = workspace:GetServerTimeNow()
	workspace:SetAttribute("S10_8TeleportAt", mark)
	local loadAt = os.clock()
	local deadline = loadAt + 15
	respawnStarted = true
	task.spawn(function()
		pcall(player.LoadCharacterAsync, player)
		respawnDone = true
		-- If cleanup gave up waiting, nobody else is left to release the claim.
		if gaveUp then
			local claim = workspace:GetAttribute(RUN_ATTRIBUTE)
			if claim == run or claim == "stop" then workspace:SetAttribute(RUN_ATTRIBUTE, nil) end
		end
	end)
	local seenAt, publishedAt, standingAt
	local madeAt, startPos, firstMoveAt, peak = nil, nil, nil, 0
	repeat
		check()
		task.wait()
		local candidate = player.Character
		if candidate and candidate ~= old then
			local r = candidate:FindFirstChild("HumanoidRootPart")
			local h = candidate:FindFirstChildOfClass("Humanoid")
			if r and h then
				if not character then
					character, root, humanoid = candidate, r, h
					seenAt = os.clock()
					table.insert(connections, root.ChildAdded:Connect(function(child)
						if child.Name ~= "DashVelocity" or madeAt or not cueAt then return end
						madeAt, startPos = os.clock(), root.Position
						table.insert(connections, RunService.Heartbeat:Connect(function()
							local speed = flat(root.AssemblyLinearVelocity).Magnitude
							peak = math.max(peak, speed)
							if not firstMoveAt and speed > 5 then firstMoveAt = os.clock() end
						end))
					end))
				end
				if not publishedAt and character:GetAttribute("CombatState") == "Idle" then publishedAt = os.clock() end
				if publishedAt and not standingAt and humanoid.FloorMaterial ~= Enum.Material.Air and standingStates[humanoid:GetState()] then
					standingAt = os.clock()
				end
			end
		end
	until standingAt or os.clock() > deadline
	if not standingAt then
		error(string.format("inconclusive: the new character was not ready in 15 s (character seen %s, CombatState Idle published %s)", tostring(seenAt ~= nil), tostring(publishedAt ~= nil)), 0)
	end
	print(string.format("[S10-8d] new character: seen +%.3f s, CombatState Idle published +%.3f s, standing (server view) +%.3f s after the respawn call; %s; health %s", seenAt - loadAt, publishedAt - loadAt, standingAt - loadAt, stateText(), tostring(character:GetAttribute("CombatHealth"))))

	-- 4. The cue. The first request after this is the measured press.
	cueAt = os.clock()
	label.Text = "PRESS Q ONCE NOW. Nothing else."
	local waitUntil = os.clock() + 20
	while #measured == 0 and os.clock() < waitUntil do
		check()
		task.wait(0.05)
	end
	local first = measured[1]
	if first and first.name == "Executed" then
		local until2 = os.clock() + 1
		while not madeAt and os.clock() < until2 do check() task.wait(0.05) end
		label.Text = "wait: the dash is being observed; do not press anything"
		-- Long enough for the dash (0.25 s) plus the late server view of client-owned physics (0.13 to 0.93 s).
		local observeUntil = os.clock() + 3
		while os.clock() < observeUntil do check() task.wait(0.05) end
	else
		local settleUntil = os.clock() + 1
		while os.clock() < settleUntil do check() task.wait(0.05) end
	end

	-- 5. What was seen, as an observation and not a verdict.
	local constraintGone = root:FindFirstChild("DashVelocity") == nil and root:FindFirstChild("DashAttachment") == nil
	local cleaned = constraintGone and character:GetAttribute("CombatDashDirection") == nil
		and character:GetAttribute("CombatState") == "Idle" and flat(root.AssemblyLinearVelocity).Magnitude < 5
	local summary
	if not first then
		summary = "NO REQUEST reached the server within 20 s of the cue (no press, or it never arrived: compare with the client recorder's Q line)"
	elseif first.name == "Refused" then
		summary = "the first request after the cue was REFUSED by the combat code: " .. first.line
	elseif first.name ~= "Executed" then
		summary = "the first request after the cue was DROPPED by the request pipeline before the combat code (" .. first.name .. "): " .. first.line
	elseif not madeAt then
		summary = "ACCEPTED (Executed) but NO dash constraint was seen: either the request was not a dash (the client recorder's line says which key it was) or it is unexpected; report it. " .. first.line
	else
		local moved = flat(root.Position - startPos).Magnitude
		summary = string.format("ACCEPTED, constraint made +%.3f s after the cue, server saw movement %s, peak %.0f, moved %.1f studs by the end (the Temporary window is 11 to 17), cleaned up: %s (constraint gone %s)",
			madeAt - cueAt, if firstMoveAt then string.format("+%.3f s after the constraint", firstMoveAt - madeAt) else "NEVER", peak, moved, tostring(cleaned), tostring(constraintGone))
	end
	if #early > 0 then
		print(string.format("[S10-8d] INCONCLUSIVE: %d request(s) arrived before the cue (%s). The line below is information only.", #early, table.concat(early, "; ")))
	end
	if measuredTotal > 1 then
		local lines = {}
		for _, item in measured do table.insert(lines, item.line) end
		print(string.format("[S10-8d] INCONCLUSIVE: %d requests arrived after the cue, so the line below cannot say which one made the dash constraint (%s). The line below is information only.", measuredTotal, table.concat(lines, "; ")))
	end
	print("[S10-8d] RESULT (an observation, not a verdict): " .. summary)
	print(string.format("[S10-8d] requests after the first: %d more. The client recorder shows where the character moved on the client.", math.max(measuredTotal - 1, 0)))
end)
if not ok then print("[S10-8d] stopped:", err) end

for _, connection in connections do connection:Disconnect() end
if mark and workspace:GetAttribute("S10_8TeleportAt") == mark then workspace:SetAttribute("S10_8TeleportAt", nil) end
label.Text = if ok then "S10-8d finished. Read the Output of both windows." else "S10-8d stopped. See the Server Output."
task.delay(20, function()
	gui:Destroy()
end)
-- The claim stays until an outstanding respawn has returned (30 s at most).
local respawnWait = os.clock() + 30
while respawnStarted and not respawnDone and os.clock() < respawnWait do task.wait(0.1) end
if respawnStarted and not respawnDone then
	gaveUp = true -- the respawn thread releases the claim itself when it returns
	print("[S10-8d] the respawn call has not returned after 30 s: the claim is kept and is released when it returns")
else
	local claim = workspace:GetAttribute("S10_8dRun")
	if claim == run or claim == "stop" then workspace:SetAttribute("S10_8dRun", nil) end
end
```

5. **Client window**: after pasting, click the 3D view **once** during the 8 s countdown, then hands off and stay in the Client window (a second click on the 3D view is a second light attack). When the label
   says **PRESS Q ONCE NOW**, press **Q once** and nothing else (no W, A, S, D, no click). If it makes no dash, do
   not press again: the second press would hide the first one's result. A key or click before the cue makes the run
   inconclusive (it is printed that way), not wrong: run it again.
6. Read the Server Output (`[S10-8d] ...`, `[S10-8 request] ...`, `[S10-8 server] ...`) and the Client Output
   (`[S10-8 client] ...` with the Q line and the constraint-arrival line). Send all of it.

Reading it, without a single pass or fail for "reliability":

| What the lines show | It means |
|---|---|
| `INCONCLUSIVE: ... request(s) arrived before the cue` | The fixture was disturbed (an early key or click, which also leaves the fighter busy). Not a result about the dash. Run again. |
| `NO REQUEST reached the server`, client Q line present | The press did not become a request the server counted; look at the client recorder (game-processed flag, humanoid state). |
| `REFUSED by the combat code` with CombatState Idle | The combat code said no on an idle fighter: cooldown, or no room, or an unusable character. Report the humanoid state. |
| `DROPPED by the request pipeline` (Throttled, Invalid, Unhandled, Stale, NoExecutor) | The request never reached the combat code. Which stage is in the name; a `Stale` after a respawn would be new and worth reporting. |
| `INCONCLUSIVE: N requests arrived after the cue` | More than the one press was counted (a click, a second key): the constraint cannot be tied to the first request. Run again. |
| `ACCEPTED`, constraint, client line says it moved, server saw movement late | The usual case (delayed server observation of client-owned physics). Compare the distance with part A. |
| `ACCEPTED`, constraint, client line says it did **not** move | An accepted dash that makes no movement: the defect S10-1 showed. The client line (constraint arrival, humanoid state, floor, anchored) is the evidence. |
| `inconclusive: the new character was not ready` or `... replaced or removed` | The fixture, not the dash. Run again. |

Cleanup: none (no floor, no ownership change). The cue label removes itself after 20 s. To stop early, in the Server
window (only while it runs; the guard stops it leaving a claim behind after it finished):
`if workspace:GetAttribute("S10_8dRun") ~= nil then workspace:SetAttribute("S10_8dRun", "stop") end`. The script
notices at once, but keeps the claim (new runs are refused) until an outstanding respawn call has returned, a few
seconds, and then clears it itself. A claim left by a script that died: `workspace:SetAttribute("S10_8dRun", nil)`.

**S10-8d result (run 2026-12-19; developer-reported and cross-read against Studio's own Output log of both windows; the agent ran nothing in Studio).**

Recorders and request log pasted fresh; one run, no repeat needed. The click during the countdown printed
`[S10-8 request] Executed (no mark), CombatState now Attacking` before the counting began (expected, harmless).

| Side | What was seen |
|---|---|
| Server, new character | seen +1.254 s, CombatState `Idle` published +1.254 s, standing (server view) +2.104 s after the respawn call; health 100 |
| Server, the press | request `Executed` 1.063 s after the cue (CombatState `Dashing`, humanoid Running); constraint made +3.167 s after the respawn call, lived 0.251 s, owner `Player1`, movement seen 0.334 s after the constraint, peak 67; 0.5 studs moved when the constraint ended, 11.4 studs 1 s later; cleaned up: true; 0 further requests |
| Client | Q at +3.137 s, game-processed false, combat state `Idle`, humanoid Running; constraint arrived +3.200 s, lived 0.251 s, enabled +0.000 s, target and peak 67, Running on Plastic, ReceiveAge 0.00, unanchored; movement 0.002 s after arrival; 11.4 studs at the end and 1 s later |

The first real Q on a fresh character was accepted and moved the character 11.4 studs; client and server agree on the
distance. The server saw the movement late (0.334 s, and 0.5 studs when the constraint ended), as with every
client-owned run. 11.4 is at the lower end of the Temporary 11 to 17 window; nothing is judged against it here. One
dash: this says nothing about the long-move path (S10-8e).

**S10-8e (run 2026-12-19; result below). S10-1's own sequence under the recorders (S10-8 part E, scripted, about 2 min, no key presses).**

Why: the one run that made a dash that did not move was S10-1, which starts every dash from the server with
`CombatDebug` right after a long move, not from a real **Q** press. S10-8b made the same long move and pressed **Q**
and every dash moved. Part E repeats S10-1's sequence (respawn, a 120 stud floor 2000 studs away, `PivotTo`, wait for
the standing gate, `CombatDebug dash` with the same five aims) with the v2 recorders running, so a dash that does not
move is seen from the client: whether the constraint arrived, in which humanoid state, and whether the floor was there.
It changes no game code. If all five dashes move, the zero-movement failure is not reproduced by this path either, and
the cause is still unexplained: it stays an open, unreproduced observation.

Setup: a **fresh Play session**, because only a new one loads the S10-1 failure labels of commit `b9d7220`.
Stop (Test > Stop), check that Rojo is serving this checkout and the plugin is connected, then Test > Clients and
Servers: **1 Player**, Start. Then the server recorder v2 and the client recorder v2 (S10-8d steps 1 and 2), pasted
fresh; the S10-8b teleport is not needed, the script makes its own floor. The request log is
not needed: `CombatDebug` calls the dash directly and does not go through the request pipeline. Then in the
**Server window**:

```lua
-- S10-8e: S10-1's dash sequence replayed under the recorders (Server context). No key presses.
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local player = Players:GetPlayers()[1]
assert(player, "no player in the session")
local hook = ServerStorage:FindFirstChild("CombatDebug")
assert(hook and hook:IsA("BindableFunction"), "no ServerStorage.CombatDebug: Studio only, with the game's server running")
local character0 = player.Character
local root0 = character0 and character0:FindFirstChild("HumanoidRootPart")
local function busy()
	return workspace:GetAttribute("S10_8cRun") ~= nil or workspace:GetAttribute("S10_8dRun") ~= nil or workspace:GetAttribute("S10_8eRun") ~= nil
end
-- No yield from this check to the claim below, so two pastes cannot both win.
if busy() or (root0 and root0:GetNetworkOwner() ~= player) then
	print("[S10-8e] refused: S10-8c, S10-8d or S10-8e is running, or Player1 does not own the character. A dead claim: workspace:SetAttribute(\"S10_8eRun\", nil)")
	return
end
local RUN_ATTRIBUTE = "S10_8eRun"
local run = tostring(os.clock())
workspace:SetAttribute(RUN_ATTRIBUTE, run)

local character, root, humanoid
local function check()
	if workspace:GetAttribute("S10_8eRun") ~= run then error("stopped by the stop command", 0) end
	if character and (player.Character ~= character or not character:IsDescendantOf(workspace) or root.Parent ~= character) then
		error("inconclusive: the character was replaced or removed during the run", 0)
	end
end
local standingStates = {
	[Enum.HumanoidStateType.Running] = true,
	[Enum.HumanoidStateType.RunningNoPhysics] = true,
	[Enum.HumanoidStateType.Landed] = true,
}
local CASES = {
	{ label = "aim -Z", aim = { dx = 0, dz = -1 } },
	{ label = "aim +X", aim = { dx = 1, dz = 0 } },
	{ label = "aim (0.3, 0.4)", aim = { dx = 0.3, dz = 0.4 } },
	{ label = "aim too small", aim = { dx = 0.03, dz = 0.02 } },
	{ label = "no aim", aim = nil },
}
local mark
local respawnStarted, respawnDone, gaveUp = false, false, false
local ok, err = pcall(function()
	for _, child in workspace:GetChildren() do
		if child.Name == "S10-8 floor" then child:Destroy() end
	end
	-- As the harness's fresh(): respawn (asynchronous call in its own thread, as Fixture.respawn does), wait for the
	-- combat state, then its 2 s settle. The 15 s bound covers the whole respawn and a stop is noticed.
	local old = player.Character
	local deadline = os.clock() + 15
	respawnStarted = true
	task.spawn(function()
		pcall(player.LoadCharacterAsync, player)
		respawnDone = true
		-- If cleanup gave up waiting, nobody else is left to release the claim.
		if gaveUp then
			local claim = workspace:GetAttribute(RUN_ATTRIBUTE)
			if claim == run or claim == "stop" then workspace:SetAttribute(RUN_ATTRIBUTE, nil) end
		end
	end)
	local fresh
	repeat
		check()
		task.wait(0.05)
		local candidate = player.Character
		if candidate and candidate ~= old and candidate:GetAttribute("CombatHealth") ~= nil then fresh = candidate end
	until fresh or os.clock() > deadline
	if not fresh then error("inconclusive: no new character in 15 s", 0) end
	local freshRoot = fresh:FindFirstChild("HumanoidRootPart")
	local freshHumanoid = fresh:FindFirstChildOfClass("Humanoid")
	if not (freshRoot and freshHumanoid) then error("inconclusive: no root or humanoid", 0) end
	character, root, humanoid = fresh, freshRoot, freshHumanoid
	local settleUntil = os.clock() + 2
	while os.clock() < settleUntil do check() task.wait(0.05) end
	-- The harness's floor and home (S10-1): 120 x 4 x 120 at (2000, 300, 2000), rotation as at the spawn.
	local floor = Instance.new("Part")
	floor.Name, floor.Anchored, floor.Size = "S10-8 floor", true, Vector3.new(120, 4, 120)
	floor.CFrame = CFrame.new(2000, 300, 2000)
	floor.Parent = workspace
	local spawnHome = character:GetPivot()
	local home = CFrame.new(2000, 300 + 2 + 3.2, 2000) * (spawnHome - spawnHome.Position)
	for index, case in CASES do
		check()
		character:PivotTo(home)
		local pivotAt = os.clock()
		mark = workspace:GetServerTimeNow()
		workspace:SetAttribute("S10_8TeleportAt", mark)
		-- The harness's gate: on the ground, in a ground state, not moving, for 0.4 s in a row (8 s at most).
		local since, ready = nil, false
		while os.clock() - pivotAt < 8 do
			check()
			local good = humanoid.FloorMaterial ~= Enum.Material.Air and root.AssemblyLinearVelocity.Magnitude < 1 and standingStates[humanoid:GetState()]
			if good then
				since = since or os.clock()
				if os.clock() - since >= 0.4 then ready = true break end
			else
				since = nil
			end
			task.wait()
		end
		if not ready then
			-- The harness reports this as inconclusive: nothing is said about the dash, and none is made.
			print(string.format("[S10-8e] case %d (%s): INCONCLUSIVE (fixture): the standing gate did not pass in 8 s (humanoid %s, floor %s, speed %.1f); no dash made", index, case.label, humanoid:GetState().Name, humanoid.FloorMaterial.Name, root.AssemblyLinearVelocity.Magnitude))
		else
			local gateAt = os.clock()
			local start = root.Position
			local result = hook:Invoke("dash", player.Name, case.aim)
			print(string.format("[S10-8e] case %d (%s): gate passed after %.3f s (humanoid %s), the dash call returned %s after %.3f s%s", index, case.label, gateAt - pivotAt, humanoid:GetState().Name, tostring(result), os.clock() - gateAt, if result == true then "" elseif result == "no such player" then " (FIXTURE FAILURE: the player was not found; says nothing about the dash)" else " (not true: refused by the combat code)"))
			-- 3 s: the dash (0.25 s) plus the late server view of client-owned physics (0.13 to 0.93 s), and the 1.2 s cooldown.
			local until3 = os.clock() + 3
			while os.clock() < until3 do check() task.wait(0.05) end
			print(string.format("[S10-8e] case %d: the server saw the character move %.1f studs in the 3 s after the call", index, (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(start.X, 0, start.Z)).Magnitude))
		end
	end
end)
if not ok then print("[S10-8e] stopped:", err) end
if mark and workspace:GetAttribute("S10_8TeleportAt") == mark then workspace:SetAttribute("S10_8TeleportAt", nil) end
-- The claim stays until an outstanding respawn has returned (30 s at most).
local respawnWait = os.clock() + 30
while respawnStarted and not respawnDone and os.clock() < respawnWait do task.wait(0.1) end
if respawnStarted and not respawnDone then
	gaveUp = true -- the respawn thread releases the claim itself when it returns
	print("[S10-8e] the respawn call has not returned after 30 s: the claim is kept and is released when it returns")
else
	local claim = workspace:GetAttribute("S10_8eRun")
	if claim == run or claim == "stop" then workspace:SetAttribute("S10_8eRun", nil) end
end
print("[S10-8e] finished")
```

Output to send: the `[S10-8e]` lines and the recorders' lines from both windows. Reading it, in this order: (1) a case
marked `INCONCLUSIVE (fixture)` says nothing about the dash; (2) `returned false` is a refusal by the combat code
(this path has no request-log line, so the return value is the evidence), and `returned "no such player"` is a fixture
failure that says nothing about the dash; (3) `returned true`
with the client recorder showing no movement is the defect to chase: the recorder's constraint-arrival line,
humanoid state, floor and anchored flag at that moment are the evidence; (4) `returned true` and the client recorder
shows movement is a dash that worked, whatever the server's late view says. Nothing is judged here.

Cleanup: in the Server window, the S10-8b cleanup script removes the floor and respawns the character. To stop early:
`if workspace:GetAttribute("S10_8eRun") ~= nil then workspace:SetAttribute("S10_8eRun", "stop") end` (it notices at
once, keeps the claim until an outstanding respawn call has returned, then clears it; the guard stops a late stop
leaving a claim behind). A claim left by a script that died: `workspace:SetAttribute("S10_8eRun", nil)`.

**E2. The real harness S10-1 under the same recorders (the original execution path).** The script above copies the
harness's sequence; this runs the harness's own code. After `[S10-8e] finished`, first remove E1's floor in the Server
window (the harness builds its own floor in the same place, and in the 2026-12-19 run E1's was still there). Do not use
the S10-8b cleanup script for this: it also stops the server recorder and respawns the character.

```lua
for _, child in workspace:GetChildren() do
	if child.Name == "S10-8 floor" then child:Destroy() end
end
```

Then, with both recorders still running (they last 900 s), in the Server window:

```lua
print(game.ServerStorage.CombatDebug:Invoke("selftest", "", { only = { "S10-1" }, verbose = true }))
```

The id prefix `S10-1` selects S10-1 only (five dashes, about 20 s) and then the RESTORE test: prefixes match at an id
boundary (`Report.matches`), so S10-1v (twelve dashes) needs `only = { "S10-1v" }`. The harness
prints its own labelled line per case (`OK`, `REFUSED`, `ACCEPTED, NO CONSTRAINT SEEN`, `CONSTRAINT, NO MOVEMENT SEEN BY
THE SERVER`, `TOO SHORT`, ...) and the recorders print one line per dash on each side. The harness's floor is an
unnamed part, so the client recorder's `floor present here` reads `false` in E2: ignore that flag; humanoid state,
`ReceiveAge`, anchored and the movement figures stay valid. Send the `[selftest]` lines and the recorder lines of both
windows. Do not press anything while it runs.

**S10-8e result (run 2026-12-19; developer-reported and cross-read against the Output in Studio's own log; the agent ran nothing in Studio).**

Run mode: the output is in the log of Studio's main window (a `PlayClient` and a `PlayServer` data model in that one
process), not in the two-window Clients and Servers pair of S10-8b to S10-8d. **Neither recorder was pasted, so Part E
has no client-side measurement: every figure below is the server's view.**

| Part | What was run | Result |
|---|---|---|
| E1 | the replay script, five aims through `CombatDebug` | every call returned `true` within 0.001 s; the standing gate passed 0.72 to 0.82 s after each `PivotTo`; the server saw the character move **11.4, 12.5, 12.4, 11.4, 11.4 studs** (mean 11.8) in the 3 s after each call; no case inconclusive |
| E2 | the harness's own S10-1 (`only = { "S10-1" }`, the `b9d7220` failure labels present) | 6 of 7 checks passed. Aim -Z **`TOO SHORT`**, 10.0 studs (window 11 to 17; sideways 0.0, Dashing 0.26 s, peak 67); aim +X 11.1, non-unit aim 12.6, small aim 11.3, no aim 11.6, all `OK`; no project or other error line; RESTORE 3 of 3. Summary: `SELFTEST FAIL: 9 passed, 1 failed, 0 skipped, 0 inconclusive (10 checks in 2 tests) [only: S10-1]` |

Limits of Part E, recorded with the result:
1. No recorder ran, so nothing says what the client saw (constraint arrival, humanoid state, floor, anchored); H1.2 and H1.6 stay untested.
2. S10-1v did not run: the handover said the prefix would select it, which was wrong (the rule is in `Report.matches`).
3. E1's floor was still in place during E2 (same place and size as the harness's own), so E2 was not a clean fixture; no effect was seen and none can be excluded.
4. This is not a clean self-test: the verdict is `FAIL`. The one failure is a distance below the Temporary window, not a movement failure.
5. Ten of ten dashes moved, but the original zero-movement failure is neither reproduced nor explained, and nothing here
   says it is fixed (DASH_INVESTIGATION.md, section 0).

**S10-7. Not observable in Studio.** That a dash cannot be used to leave the map or cross a wall by an
exploiting client (the sweep and the end check are server-side; a general anti-exploit review is later work),
and the dash under real network latency (a Studio local server has none: test it from a published place with
a second device before calling the feel final). Animation, camera and sound: none exist yet.

## S11. Blocking (T1.5)

> The numbers below are for the blows alone. The finisher also sets Burning (D-022): 1 damage every half second for 3 s, 6 in
> all. Take it off when you read the health after a fourth strike.

Branch `go/blocking` (stacked on `go/directional-dash`, `go/light-combo`, `go/input-system`, `go/combat-core`:
a failure that looks like a request, fighter, combo or dash problem is an S7 to S10 question). The block is a
held guard: `F` raises it and letting go lowers it, for at most 5 s, with a 0.6 s cooldown counted from the
press. A hit from inside the front 160 degrees (80 either side of the way the defender faces) does a quarter of
its damage and none of its stun; a hit from outside does full damage and stun, and a stun breaks the guard.
The numbers are the Temporary values in `Config/Block`.
`ServerStorage.CombatDebug` has two new commands: `block` (raise) and `unblock` (lower), each returning whether
it did anything. S11-1 and S11-4 need one player; S11-2, S11-3 and S11-5 need two (Test > Clients and Servers: 2 Players).
All scripts run in the **Server** context and respawn the players they use. Do not touch a character while a
script runs.

**S11-1. The block's own rules (one player, about 22 s).**

```lua
local hook = game.ServerStorage.CombatDebug
local a = game.Players:GetPlayers()[1]
local function fresh(player)
	local old = player.Character
	player:LoadCharacter()
	repeat
		task.wait()
	until player.Character
		and player.Character ~= old
		and player.Character:GetAttribute("CombatHealth")
	return player.Character
end
local ca = fresh(a)
task.wait(2)
local failures = 0
local function check(label, got, expected)
	local ok = got == expected
	if not ok then
		failures += 1
	end
	print(string.format("%-50s expected %-9s got %-9s %s", label, tostring(expected), tostring(got), ok and "ok" or "FAIL"))
end
local function state()
	return ca:GetAttribute("CombatState")
end

check("block from Idle", hook:Invoke("block", a.Name), true)
task.wait(0.1)
check("state while held", state(), "Blocking")
check("a second block while held", hook:Invoke("block", a.Name), false)
check("light attack while blocking", hook:Invoke("light", a.Name), false)
check("dash while blocking", hook:Invoke("dash", a.Name), false)
check("release", hook:Invoke("unblock", a.Name), true)
check("state after release", state(), "Idle")
check("a second release", hook:Invoke("unblock", a.Name), false)
task.wait(0.3)
check("block again 0.4 s after the first press (cooldown)", hook:Invoke("block", a.Name), false)
task.wait(0.5)
check("block again 0.9 s after the first press", hook:Invoke("block", a.Name), true)
hook:Invoke("unblock", a.Name)

task.wait(0.7)
print("-- the longest hold (5 s)")
check("raise", hook:Invoke("block", a.Name), true)
task.wait(4.5)
check("still held at 4.5 s", state(), "Blocking")
task.wait(1)
check("ended by itself at 5.5 s", state(), "Idle")
check("a release that arrives afterwards", hook:Invoke("unblock", a.Name), false)

print("-- what refuses a block")
task.wait(0.7)
check("light attack (starts)", hook:Invoke("light", a.Name), true)
task.wait(0.1)
check("block while attacking", hook:Invoke("block", a.Name), false)
task.wait(0.3)
check("state is the attack's recovery", state(), "Recovering")
check("block while recovering", hook:Invoke("block", a.Name), false)
task.wait(0.5)
check("block when Idle again", hook:Invoke("block", a.Name), true)
print("stun", hook:Invoke("stun", a.Name, 0.5))
task.wait(0.05)
check("a stun breaks the guard", state(), "Stunned")
check("a release after a guard break", hook:Invoke("unblock", a.Name), false)
check("block while stunned", hook:Invoke("block", a.Name), false)
task.wait(0.7)
check("block after the stun", hook:Invoke("block", a.Name), true)
print("damage", hook:Invoke("damage", a.Name, 500))
task.wait(0.2)
check("state after death", state(), "Dead")
check("a release when dead", hook:Invoke("unblock", a.Name), false)
check("block when dead", hook:Invoke("block", a.Name), false)
print("S11-1 finished with " .. failures .. " failures; check Output for red text")
```

Expected: every line `ok` and `0 failures`. (The two lines on the first press's cooldown sit 0.2 s from the
0.6 s edge; if only one of them fails, run the script again and report both runs.)

Failure: any `FAIL`; red text; a block that stays up past 5 s; any action starting while the block is held.

**S11-2. Which hits it stops (two players, about 16 s).**

Both characters are anchored: player 2 stands 4 studs in front of player 1 and is turned by the given number
of degrees away from facing player 1. Player 2 raises a block, player 1 sends one attack (stage 1, 6
damage).

```lua
local hook = game.ServerStorage.CombatDebug
local a, b = game.Players:GetPlayers()[1], game.Players:GetPlayers()[2]
local function fresh(player)
	local old = player.Character
	player:LoadCharacter()
	repeat
		task.wait()
	until player.Character
		and player.Character ~= old
		and player.Character:GetAttribute("CombatHealth")
	player.Character.HumanoidRootPart.Anchored = true
	return player.Character
end
local ca, cb = fresh(a), fresh(b)
task.wait(1)
local cases = {
	{ "facing the attacker", 0, true, 1.5 },
	{ "turned 70 degrees", 70, true, 1.5 },
	{ "turned 79 degrees", 79, true, 1.5 },
	{ "turned 85 degrees", 85, true, 6 },
	{ "turned 90 degrees (the side)", 90, true, 6 },
	{ "turned 180 degrees (the back)", 180, true, 6 },
	{ "facing the attacker, not blocking", 0, false, 6 },
}
local failures = 0
for _, case in cases do
	cb:PivotTo(ca:GetPivot() * CFrame.new(0, 0, -4) * CFrame.Angles(0, math.pi + math.rad(case[2]), 0))
	task.wait(0.3)
	local raised = if case[3] then hook:Invoke("block", b.Name) else true
	local before = cb:GetAttribute("CombatHealth")
	local taken = hook:Invoke("light", a.Name)
	task.wait(0.6)
	local lost = before - cb:GetAttribute("CombatHealth")
	local ok = raised == true and taken == true and lost == case[4]
	if not ok then
		failures += 1
	end
	print(string.format("%-36s raised %-5s taken %-5s lost %-4s expected %-4s %s", case[1], tostring(raised), tostring(taken), tostring(lost), tostring(case[4]), ok and "ok" or "FAIL"))
	hook:Invoke("unblock", b.Name)
	task.wait(0.9)
end
ca.HumanoidRootPart.Anchored = false
cb.HumanoidRootPart.Anchored = false
print("S11-2 finished with " .. failures .. " failures; check Output for red text")
```

Expected: seven `ok` lines: lost 1.5, 1.5, 1.5, 6, 6, 6, 6, with `raised true` and `taken true` on every one.
The edge itself (80 degrees) is not tried: it is a floating-point boundary, tested in Lune.

Failure: any `FAIL`; red text. A `raised false` or `taken false` makes that line meaningless (report it). A
turn of 79 degrees that takes full damage, or 85 that is blocked, is a real finding: report the line.

**S11-3. A full combo against a block, a guard break, and a block between swings (two players, about 40 s).**

Part 1 and 2: player 1 lands the whole four-hit combo on player 2, first while player 2 blocks facing player 1,
then while player 2 blocks with their back turned. The script sends each request as soon as the server will
take it, and refuses to count a part whose block was not up. Part 3: the combo is forgotten when a block is
raised between two swings.

```lua
local hook = game.ServerStorage.CombatDebug
local a, b = game.Players:GetPlayers()[1], game.Players:GetPlayers()[2]
local function fresh(player)
	local old = player.Character
	player:LoadCharacter()
	repeat
		task.wait()
	until player.Character
		and player.Character ~= old
		and player.Character:GetAttribute("CombatHealth")
	player.Character.HumanoidRootPart.Anchored = true
	return player.Character
end
local function setup(turn)
	local ca, cb = fresh(a), fresh(b)
	task.wait(1)
	cb:PivotTo(ca:GetPivot() * CFrame.new(0, 0, -4) * CFrame.Angles(0, math.pi + math.rad(turn), 0))
	task.wait(0.3)
	return ca, cb
end
local function run(label, turn)
	local ca, cb = setup(turn)
	local raised = hook:Invoke("block", b.Name)
	task.wait(0.1)
	if raised ~= true or cb:GetAttribute("CombatState") ~= "Blocking" then
		print(label .. ": INCONCLUSIVE, the block was not up (raised " .. tostring(raised) .. ", state " .. tostring(cb:GetAttribute("CombatState")) .. "): run again")
		return
	end
	local accepted, start = 0, os.clock()
	while accepted < 4 and os.clock() - start < 4 do
		if hook:Invoke("light", a.Name) == true then
			accepted += 1
		end
		task.wait(0.03)
	end
	local sawStunned = false
	local pollStart = os.clock()
	while os.clock() - pollStart < 2 do
		if cb:GetAttribute("CombatState") == "Stunned" then
			sawStunned = true
		end
		task.wait(0.05)
	end
	print(string.format("%s: %d requests accepted, B health %s, B state %s, B was stunned: %s", label, accepted, tostring(cb:GetAttribute("CombatHealth")), tostring(cb:GetAttribute("CombatState")), tostring(sawStunned)))
	ca.HumanoidRootPart.Anchored = false
	cb.HumanoidRootPart.Anchored = false
end
run("blocked, facing the attacker", 0)
run("not blocked, back turned", 180)

-- Part 3: a block raised and lowered between two swings ends the combo. Two attacks land (6 + 6), A goes
-- Idle, then (with the block, or without it as the control) attacks again inside the combo's continue
-- window (0.5 s after the swing ended). Without a block that is stage 3 (7 damage); after a block it must
-- be stage 1 (6). The control must give 7, or the pacing did not reach the window and the test is void.
local function third(withBlock)
	local ca, cb = setup(0)
	local accepted, t0, firstSent = 0, os.clock(), nil
	while accepted < 2 and os.clock() - t0 < 4 do
		local sent = os.clock() -- before the request, so a slow reply cannot make the swing look later than it was
		if hook:Invoke("light", a.Name) == true then
			accepted += 1
			firstSent = firstSent or sent
		end
		task.wait(0.03)
	end
	local sawSecondHit = false
	repeat
		task.wait(0.02)
		sawSecondHit = cb:GetAttribute("CombatHealth") == 88
	until sawSecondHit or os.clock() - t0 > 6
	local sawIdle = false
	repeat
		task.wait(0.02)
		sawIdle = ca:GetAttribute("CombatState") == "Idle"
	until sawIdle or os.clock() - t0 > 6
	local idleAt = os.clock()
	local raised, lowered = true, true
	if withBlock then
		raised = hook:Invoke("block", a.Name)
		lowered = hook:Invoke("unblock", a.Name)
	end
	local before = cb:GetAttribute("CombatHealth")
	local thirdSent = os.clock()
	local started = hook:Invoke("light", a.Name)
	local late = os.clock() - idleAt
	-- The combo's window closes 1.0 s after the first attack at the earliest (stage 2 ends at 0.5 s, then 0.5 s
	-- of window), however late this script observed the Idle: a request past 0.95 s proves nothing. The time
	-- is taken after the reply, so a slow reply can only make this stricter, never let a late request pass.
	local sinceFirst = os.clock() - (firstSent or t0)
	task.wait(0.6)
	local lost = before - cb:GetAttribute("CombatHealth")
	-- After a block the third attack is stage 1 and the next must be stage 2 (6 damage again). A reset that
	-- only went back one stage would give 6 now and 7 here, so the blocked trial swings once more, inside
	-- the window that follows the third attack (it ends 0.55 s after it started, plus 0.5 s of window).
	local lost4, valid4 = nil, true
	if withBlock then
		local before4 = cb:GetAttribute("CombatHealth")
		local started4 = hook:Invoke("light", a.Name)
		valid4 = started == true and started4 == true and os.clock() - thirdSent < 0.95
		task.wait(0.6)
		lost4 = before4 - cb:GetAttribute("CombatHealth")
	end
	ca.HumanoidRootPart.Anchored = false
	cb.HumanoidRootPart.Anchored = false
	local valid = accepted == 2 and sawSecondHit and sawIdle and raised == true and lowered == true and started == true and late < 0.15 and sinceFirst < 0.95
	return lost, valid, late, lost4, valid4
end
local control, controlValid, controlLate = third(false)
print(string.format("control, no block: the third attack did %s damage (late %.2f s) %s", tostring(control), controlLate, controlValid and (control == 7 and "ok (stage 3)" or "FAIL: expected 7") or "INCONCLUSIVE: run again"))
local blocked, blockedValid, blockedLate, fourth, fourthValid = third(true)
print(string.format("block between swings: the third attack did %s damage (late %.2f s) %s", tostring(blocked), blockedLate, blockedValid and (blocked == 6 and "ok (stage 1)" or "FAIL: 7 would mean the combo continued") or "INCONCLUSIVE: run again"))
print(string.format("block between swings: the next attack did %s damage %s", tostring(fourth), (blockedValid and fourthValid) and (fourth == 6 and "ok (stage 2)" or "FAIL: 7 would mean the combo restarted at stage 2, not stage 1") or "INCONCLUSIVE: run again"))
print("S11-3 finished; check Output for red text")
```

Expected: the first line `4 requests accepted, B health 92.75, B state Blocking, B was stunned: false` (1.5, 1.5,
1.75 and 2.5 damage, and the finisher's 0.5 s stun ignored). The second `4 requests accepted, B health 71,
B state Idle, B was stunned: true` (6, 6, 7 and 10 damage; the finisher stuns, which breaks the guard). The
last three lines `control, no block: the third attack did 7 damage ... ok (stage 3)`,
`block between swings: the third attack did 6 damage ... ok (stage 1)` and
`block between swings: the next attack did 6 damage ... ok (stage 2)`.

Failure: red text; fewer than 4 requests accepted (report it: the combo timing is S9's); health values that
differ; a blocked finisher that stuns; an unblocked one that does not; a control that does not give 7, or a
block line that gives 7 (the third attack) or 7 (the next one). `INCONCLUSIVE` is not a failure (a request came late, a block was not raised, or the
control missed the combo's window): run the script again. A block line only counts when the control before
it was `ok`.

**S11-4. Lifecycle (one player, about 15 s).**

```lua
local hook = game.ServerStorage.CombatDebug
local a = game.Players:GetPlayers()[1]
local function fresh(player)
	local old = player.Character
	player:LoadCharacter()
	repeat
		task.wait()
	until player.Character
		and player.Character ~= old
		and player.Character:GetAttribute("CombatHealth")
	return player.Character
end
local ca = fresh(a)
task.wait(2)
print("block", hook:Invoke("block", a.Name))
task.wait(0.2)
print("state", ca:GetAttribute("CombatState"), "(expect Blocking)")
local cb = fresh(a)
task.wait(0.2)
print("new life, state", cb:GetAttribute("CombatState"), "(expect Idle)")

print("-- a block cooldown does not survive a life")
-- A debug block action with a long cooldown on the same key the real block uses ("Block").
local long = { state = "Blocking", activeSeconds = 1, recoverySeconds = 0, cooldownKey = "Block", cooldownSeconds = 60 }
print("act with a 60 s Block cooldown", hook:Invoke("act", a.Name, long), "(expect true)")
print("unblock", hook:Invoke("unblock", a.Name), "(expect true: back to Idle at once)")
print("state", cb:GetAttribute("CombatState"), "(expect Idle)")
print("a real block now", hook:Invoke("block", a.Name), "(expect false: the fighter is Idle, so only the cooldown can refuse it)")
hook:Invoke("damage", a.Name, 500)
local cc = fresh(a)
print("new life, state", cc:GetAttribute("CombatState"), "(expect Idle)")
print("block at once on the new life", hook:Invoke("block", a.Name), "(expect true: nothing survives a respawn)")
task.wait(0.2)
print("state", cc:GetAttribute("CombatState"), "(expect Blocking)")
print("damage", hook:Invoke("damage", a.Name, 500))
task.wait(0.3)
print("state when dead", cc:GetAttribute("CombatState"), "(expect Dead)")
print("S11-4 finished; check Output for red text")
```

Expected: the values in each line's parentheses, no red text. Note that the block of the first life was never
released: the point is that the next life starts `Idle`. Then press Stop and run again with a second
player who leaves (Test > Clients and Servers, close the second window) while holding a block (use `block` on
that player first): no red text in the server Output.

**S11-5. Real input (Play, 2 players: two client windows, one script).**

Switching between client windows (or to the Studio window) takes focus away from a window, and the client
then releases everything held, including the block: so **a held F cannot be tested while you also click
in another window**. The attacker here is therefore driven by the server script, and you only touch the defender's window (the script prints which player that is).

1. Start a 2-player local server (Test > Clients and Servers: 2 Players, Start). Never touch the attacker's window
   (the other one).
2. In the **Server** context, paste and run:

```lua
local hook = game.ServerStorage.CombatDebug
local a, b = game.Players:GetPlayers()[1], game.Players:GetPlayers()[2]
local function fresh(player)
	local old = player.Character
	player:LoadCharacter()
	repeat
		task.wait()
	until player.Character
		and player.Character ~= old
		and player.Character:GetAttribute("CombatHealth")
	return player.Character
end
local ca, cb = fresh(a), fresh(b)
task.wait(1)
cb.HumanoidRootPart.Anchored = true
local here = ca.HumanoidRootPart.Position
cb:PivotTo(CFrame.lookAt(here + Vector3.new(0, 0, -4), here)) -- player 2, 4 studs north of player 1, facing them
ca:PivotTo(CFrame.lookAt(here, here + Vector3.new(0, 0, -4))) -- and player 1 facing player 2
print("READY: the defender is " .. a.Name .. ": click into that player's client window now (the other window is the attacker, do not touch it). Do not move the character. Press and hold F for about 4 seconds, then let go.")
local function attack(label)
	local accepted, start = 0, os.clock()
	while accepted < 3 and os.clock() - start < 3 do
		if hook:Invoke("light", b.Name) == true then
			accepted += 1
		end
		task.wait(0.03)
	end
	task.wait(1.2)
	print(label, "accepted", accepted, "player 1 health", ca:GetAttribute("CombatHealth"))
end
local function waitFor(state, seconds)
	local limit = os.clock() + seconds
	repeat
		task.wait(0.05)
	until ca:GetAttribute("CombatState") == state or os.clock() > limit
	return ca:GetAttribute("CombatState") == state
end
-- Wait for the block to be up. Returns the last moment it was seen NOT up: the block was raised after
-- that, so a time measured from it can only be too long, never too short, and a block that expired by
-- itself (5 s) cannot look shorter than it was.
local function waitForBlock(seconds)
	local limit = os.clock() + seconds
	local lastDown = os.clock()
	repeat
		task.wait(0.05)
		if ca:GetAttribute("CombatState") ~= "Blocking" then
			lastDown = os.clock()
		end
	until ca:GetAttribute("CombatState") == "Blocking" or os.clock() > limit
	if ca:GetAttribute("CombatState") == "Blocking" then
		return lastDown
	end
	return nil
end
-- 1. While you hold F facing the attacker: three blocked hits, and the hold must end by your release.
local raisedAfter = waitForBlock(60)
if raisedAfter then
	task.wait(0.3)
	local before = ca:GetAttribute("CombatHealth")
	attack("1 holding F, facing the attacker")
	print("   lost", before - ca:GetAttribute("CombatHealth"), "(expect 4.75: 1.5, 1.5 and 1.75)")
	if waitFor("Idle", 10) then
		local held = os.clock() - raisedAfter
		print(string.format("   you held F for at most %.1f s %s", held, held < 4.9 and "ok (released by hand)" or "INCONCLUSIVE: 4.9 s or more cannot tell the 5 s limit (your release was not seen) from a slow reading of the state; repeat and let go after about 2 s. A second result like this one at a 2 s hold is a FAIL"))
	else
		print("   FAIL: the block was still up 10 s after the attack: your release was not seen")
	end
else
	print("1 you did not press F within 60 s: nothing tested")
	return
end
-- 2. Three clean hits with no block up.
print("2 keep still and do not press F. The attack follows in 4 s.")
task.wait(4)
local before = ca:GetAttribute("CombatHealth")
attack("2 not blocking")
print("   lost", before - ca:GetAttribute("CombatHealth"), "(expect 19: 6, 6 and 7)")
-- 3. Focus loss: hold F, then alt-tab to Studio while holding it.
print("3 press and hold F, then alt-tab to the Studio window while still holding it")
local raisedAfterFocus = waitForBlock(60)
if raisedAfterFocus then
	local lowered = waitFor("Idle", 10)
	local lasted = os.clock() - raisedAfterFocus
	print(string.format("3 the block lasted %.1f s %s", lasted, (lowered and lasted < 3) and "ok (the client released it when the window lost focus)" or ((not lowered or lasted >= 4.9) and "FAIL: 5 s means the focus loss did not release it" or "INCONCLUSIVE: between 3 and 4.9 s may be a slow reading; repeat with a faster alt-tab")))
else
	print("3 you did not press F within 60 s: not tested")
end
cb.HumanoidRootPart.Anchored = false
print("S11-5 finished; check Output for red text")
```

3. Click the defender's window (the script prints its player's name) and, without moving the character, press and
   hold **F** for about 4 s, then let go (step 1 runs by itself once the script sees the block up; it reports how
   long you held it, and a hold of 4.9 s or more is INCONCLUSIVE: repeat it with a hold of about 2 s, and a second such result is a FAIL). Keep still and do not press F
   until the script prints step 3's instruction (about 8 s later). Then press and hold **F** and, while still
   holding it, alt-tab to Studio. The Output is not visible while the game window has focus, so read the printed
   results afterwards.
4. Then, in the defender's window, **mash F** (about 8 presses a second for 3 s) and read the server Output and the
   `ReplicatedStorage.Remotes.ActionRequest` attributes (a counter that never fired is absent: read it as 0, as in S10-5). Expected: the block raises at most once per 0.6 s and
   never gets stuck up, `Throttled` stays 0 or small, no red text.
5. Report how it feels: the arc too wide or narrow (report what blocks and what does not), a release that lags,
   any block that stays up.

Expected: the `lost` values in the parentheses, a hold under 4.9 s that ended by your release, and a step 3 time
under 3 s.

Failure: a block that stays up past 5 s or after letting go; damage that does not match; red text.

**S11-6. Not observable in Studio.** Animation, sound and hit feedback (none exist yet); behavior under real
network latency (a local server has none, so the effect of a press that reaches the server late is only
reasoned about: it blocks from the moment the server accepts it); a client that spoofs its facing (its
orientation is its own to control; limiting turn rate is later work).

## S16. Combat feedback in the world (Provisional, manual)

Needs Studio with 2 players (Test tab, Clients and Servers, 2 players). The effects are local to each client and
never seen by the server, so the self-test cannot check them. Report what looks wrong; none of this has been seen.

| Step | Expect |
|---|---|
| Player 1 presses 1 (Ignition Fist) at player 2 | A short orange glow at player 1 while casting, a flash and sparks appear in front of player 1 as the cast ends (no wave), player 2 flashes and throws sparks, then burns (a flame on them for about 3 s). Both clients see it. |
| Player 2 holds F (block) facing player 1, player 1 presses 1 | Pale blue flash and fewer sparks on player 2. |
| Player 1 presses 3 (Infernal Roar) at an unblocking player 2 | A heavier burst on player 2 as they are pushed. |
| Spam abilities for 20 s, then stand still for 5 s | No error in Output; Workspace.CombatFeedback empties back to nothing (P3). |
| Player 2 resets mid-burn | The flame is gone with the old character; the new one is not burning. |
| Player 1 left-clicks four times in a row at player 2 | Each swing leaves a short, thin streak in front of player 1: plain gold for hits 1 to 3, a little longer each time. The 4th is clearly longer and wider, orange, with a burst of sparks at its end. Player 2 stays easy to see through all of them. Both clients see it. |
| Player 1 presses Q while moving, then once while standing still | A small pale burst and a thin streak behind player 1, opposite the way the dash goes. |
| Cancel a cast: in the server Command Bar run `local hook = game.ServerStorage.CombatDebug; hook:Invoke("ability", "<player 1 name>", { slot = 3 }); hook:Invoke("stun", "<player 1 name>", 0.5)` | The orange wind-up glow on player 1 stops at once, a small grey puff appears, and no wave leaves. |
| Camera feel: player 2 hits player 1 with a light attack, then with Ignition Fist, then again with player 1 holding F | Player 1's camera jolts a little, for under 0.2 s: more for the Fist than for a light attack, much less when blocked. It always returns to normal; it never stays off-centre. Landing your own light attack gives a barely noticeable bump. A burn tick or a steam tick does not move the camera. Judge whether it helps or annoys, and tell us. |
| Reduced motion: in the client Command Bar (Test tab, Clients and Servers, switch the Command Bar to player 1's client) run `game.Players.LocalPlayer:SetAttribute("ReducedMotion", true)`, then get hit | The camera does not move at all. Turn it off again with `game.Players.LocalPlayer:SetAttribute("ReducedMotion", nil)`. |
| Player 1 resets right after being hit | No lasting camera offset on the new character, and no error in Output. |
| Start a 2-player test, press PLAY and look at each client's screen | Health is at the bottom left and the stock Roblox health bar is hidden. Taking a hit lowers the bar. After a respawn the bar is full again with no Output warning. The full HUD check is S30. |

## S15. Inferno Brawler (D-022)

Run by the automated self-test (SA): `CombatDebug:Invoke("selftest", "", { verbose = true })`, or one test: `CombatDebug:Invoke("selftest", "", { only = { "S15-3" }, verbose = true })`. Player 1 needs 14 studs of open floor ahead of them for S15-3. Everything in S15 is Provisional; a failure may mean a number moved.

| Test | Expect |
|---|---|
| S15-1 Ignition Fist | A target in front takes 9, then 6 from Burning: health 85 after 4 s. |
| S15-2 Flame finisher | Four light attacks, each 0.4 s after the last: 29 damage, then 6 from Burning: health 65. |
| S15-3 Crimson Rush | The caster moves 8 to 11 studs along their starting facing during the cast. **Planned 12; delivered 9.1, 9.6 and 8.7 in three runs.** The window is a Provisional prototype calibration (Developer 1, 2026-12-19) and does not show the 12 studs are reached; force ramp-up and friction are a suspected, unconfirmed cause. If the lunge feels too short in play, raise `lungeStuds` to about 15 and re-measure. |
| S15-4 Infernal Roar knockback | The target ends 4 to 7.5 studs farther from the caster (6 planned). Physics measure, not a guarantee. |
| S15-5 Blocked knockback | A target that blocks takes the cut hit and moves under 1.5 studs. |
| S15-6 Ignition Fist cancel | Control first: a light attack that misses (target 12 studs behind), then the Fist asked 0.4 s later is refused. Then a light attack that hits (target 4 studs ahead) and the Fist asked 0.4 s later is accepted, and the target ends at 79 health (6 light, 9 fist, 6 burn). The window is the light attack's recovery, 0.25 to 0.55 s after it; a request outside it is reported inconclusive, not failed. |

## S17. Inferno Awakening (Provisional, built 2026-12-20, never run in Studio)

Automatic: `ServerStorage.CombatDebug:Invoke("selftest", "", { only = { "S17" }, verbose = true })` (two players; S17-8 needs one).
The debug command `"awakening"` reads a player's `{ meter, active }`, or with a number starts their state afresh with
that meter; `"awaken"` is the G request.

| Check | What it expects |
|---|---|
| S17-1 meter gain | An Ignition Fist that lands (9 health) gives attacker and victim 4.5 meter each; Burning's ticks afterwards add nothing. |
| S17-2 activation | A meter of 99 refuses G. A meter of 100 accepts it: during the 0.5 s cast nothing has started and the meter is still 100; after it the player is Awakened, the meter is 0, `CombatAwakeningUntil` is about 20 s ahead. |
| S17-3 stun cancels | A stun 0.2 s into the cast: no Awakening, meter still 100. |
| S17-4 bonuses | Awakened, a Fist does 9.9 and Burning lasts 4.5 s (9 ticks): target health 81.1 (within 0.6). |
| S17-5 no free cast | A Fist cast, then Awakening, then the Awakened Fist at once: refused (the 4 s cooldown is shared). |
| S17-6 Breaker Fist | An ordinary Fist into a block does not stun the target; an Awakened one does. |
| S17-7 Hook Roar | A target 4 studs ahead ends closer to the caster by over 0.5 stud, and still over 0.5 stud away (the caster's body stops it). Physics measure, not a guarantee. |
| S17-8 defeat | Defeat ends Awakening, and a meter of 80 becomes 50. |

By hand (a human, not run): fill the meter by fighting (a duel takes minutes), press G and watch the cast, the ring, the
rising-ember aura and its end after 20 s (a different shape from Burning's flame); try the three variants; check that
a meter of 100 against a player you cannot reach is not wasted by dying (50 stays); check on a 4 to 8 player server
that the aura reads at a distance. Whether 20 s, +10% and +50% are fun or too strong is exactly what this is for.

By hand: press 1, 2 and 3 on a dummy and judge timing, lunge distance and feel, including the Fist pressed right after a light attack that hits (it should come out at once) and after one that misses (it should not). Report what feels wrong; nothing here has been played.

Still open for the next gameplay session (consolidated, not run one by one):

- The three destructive checks (S9-4f, S11-4f, S10-4e, in the order they run) need `destructive = true` and a **4-player** local server: each kicks one player. First 4-player run (2026-12-20, head 43d6bb6): S13-3, S10-4e and S11-4f passed; S9-4f failed `hit_follows_removal_order` (Studio removed the player 0.067 s after the hit moment, 1.17 s after the kick against 1.03 s measured before) and was inconclusive on `leaves_before_hit`. Fixed as a Provisional test change: removal up to 0.10 s after the hit moment now counts as too close to call, the swing aims 0.05 s before the expected removal, and S13-3 runs first to measure the latency. Not re-run in Studio.
- Crimson Rush feel and reach (delivers 8 to 11 of 12 planned), the 0.25 s recovery, and the Roar knockback on a client-owned character.
- Stale punch origin from replicated position lag (about 4 studs at 100 ms) and AutoRotate against the lunge direction: both suspected, not proven.

## S18. Training dummy (Studio only, built 2026-12-20, never run in Studio)

A practice target for one human: a default R15 body with no Player that the real combat rules treat as a fighter
(same hits, block, stun, knockback, Burning, defeat, and the attacker's meter gain). It never attacks, dashes or
gains meter. Commands, from the Command Bar of a running test (`local d = game.ServerStorage.CombatDebug`):

- `d:Invoke("dummy", "<YourName>", { distance = 6 })`: a new dummy that many studs (2 to 50, default 6) in front of you, facing you. Returns its id (negative).
- `d:Invoke("dummyreset", "")`: every dummy back to its spot at full health. Returns how many.
- `d:Invoke("dummyblock", "", true)` / `false`: every dummy holds its block up (raised again after its 5 s limit and after a stun) or lowers it.
- `d:Invoke("dummyclear", "")`: removes every dummy and the `Workspace.TrainingDummies` folder. Returns how many. The self-test runs this first.

A defeated dummy is replaced at its spot after 3 s.

Automatic: `ServerStorage.CombatDebug:Invoke("selftest", "", { only = { "S18" }, verbose = true })` (one player).

| Check | What it expects |
|---|---|
| S18-1 spawned | The dummy is in `TrainingDummies`, its id is negative, health 100, state Idle, meter 0, and its root is server-owned. The player's own character has `CombatFighterId` = their UserId. |
| S18-2 fist | Ignition Fist: dummy at 85 after the burn; the attacker's meter gains 4.5, as against a player (S17-1). |
| S18-3 combo | Four light attacks: dummy at 65 (29 combo, 6 burn), as S15-2. |
| S18-4 knockback | Infernal Roar moves the dummy 4 to 7.5 studs away, as S15-4. |
| S18-5 pull | Awakened Hook Roar brings it closer by over 0.5 stud, as S17-7. |
| S18-6 block | A held block cuts a stage 1 hit to 1.5 (98.5 left), is still up 5 s later, and `false` lowers it. |
| S18-7 respawn | Health 0 makes it Dead; after 3 s a new body is at its spot (within 1 stud) at 100, Idle; `dummyclear` leaves no folder. |

By hand (a human, not run): spawn one, fight it with every move, watch the hit feedback on it (it needs the client's
`CombatFighterId` lookup), defeat it and see it come back; leave the server with a dummy up and check nothing errors.

## S19. Elemental Energy (Provisional, built 2026-12-20, never run in Studio)

Energy (Shared/Energy, Config/Energy): max 100, a new life starts full, passive 2/s, R held charges 15/s after a
0.35 s startup (no passive meanwhile), letting go recovers 0.2 s. Ignition Fist costs 15, Crimson Rush 20,
Infernal Roar 30 (Awakened forms the same); melee, dash, block and G are free. A light hit that lands and is not
blocked earns 2, 2, 2, 4 by stage. A damaging hit (not Burning or Steam ticks), a stun or a defeat ends a charge;
a full bar ends it by itself. Debug: `d:Invoke("energy", name)` reads `{ value, charging }`, `d:Invoke("energy",
name, 30)` sets it; `"charge"` and `"uncharge"` press and release R for a player.

Automatic: `ServerStorage.CombatDebug:Invoke("selftest", "", { only = { "S19" }, verbose = true })` (two players;
S19-1, -2, -3 and -7 need one).

| Check | What it expects |
|---|---|
| S19-1 costs | A new life has 100. The Roar with 10 is refused and 10 is still there; with exactly 30 it is accepted and leaves about 0. |
| S19-2 charge | From 40: charging accepted, a second press refused, state Charging, `CombatChargeGainAt` published; still about 40 inside the startup; then 15 per second; letting go gives Recovering, then Idle. |
| S19-3 full | A full bar refuses R. From 95, a charge stops by itself at 100. |
| S19-4 hit | A light hit on a charging player ends the charge; afterwards it gains about 2 a second, not 15. |
| S19-5 rewards | A full four-hit combo that lands earns 10 on top of passive. |
| S19-6 Awakened | Charging while Awakened is allowed; `CombatAwakeningUntil` and the meter do not change. |
| S19-7 defeat | Defeated while charging: Dead, then the next life has 100, is Idle and can walk. |

Each value is judged within 1.5 energy of what the elapsed time predicts.

## S20. Phase 2 presentation and practice (by hand, Provisional, never run)

One consolidated session for the project lead, about 15 minutes, with one player and a training dummy. Nothing
here is automatic: report what you see. All the effects are TEMPORARY procedural looks
([DEVELOPER2_PHASE2_HANDOFF.md](DEVELOPER2_PHASE2_HANDOFF.md) section 9).

1. Rojo Disconnect then Connect. Play (one player). Command Bar (server): `local d = game.ServerStorage.CombatDebug;
   local yourName = game.Players:GetPlayers()[1].Name; d:Invoke("dummy", yourName, { distance = 4 })`.
2. **Imbuement:** four light attacks on the dummy. Each strike lights a hand briefly; the fourth lights both hands
   and forearms, brighter and longer. Ignition Fist glows on the right arm through its wind-up and flares as it
   leaves. Crimson Rush glows on both fists and low on the body. Infernal Roar gathers in the chest.
   The flame is layered (Provisional, never seen: a small white-hot core, a body of flame that rises, a few embers,
   and a soft light on the hands and chest). Look at it up close (first person), at about 30 studs, and on a phone:
   does a hand read as a flame or as smoke or glitter? The numbers are one table, `Config/ImbuementLook`; write
   what you see (too dim, too big, too smoky, too many embers) so it can be tuned in one edit. Explorer: a
   character holds at most 18 `EA_Imbue_TEMP_*` emitters and 3 lights, and none after a respawn; at rest the hands
   have no light; a defeated fighter's hands go fully dark.
3. **Cancelled cast:** the dummy never attacks, so run `d:Invoke("stun", yourName, 0.5)` right after pressing 3:
   the glow goes out and a puff shows.
4. **Awakening:** `d:Invoke("awakening", yourName, 100)`, press G. During the 0.5 s cast the chest, hands and
   forearms glow; then the ring; the hands stay lit low for 20 s and every glow is brighter; when it runs out the
   hands flare once and go dark. Defeat while Awakened (`d:Invoke("damage", yourName, 1000)`): everything dark at
   once, nothing left on the next life.
5. **Energy** (no bar on the HUD yet, Developer 2's; read it with `print(d:Invoke("energy", yourName).value)`):
   cast 1, 2, 3 in a row (65 spent), then try 3 again before you have 30: refused. Hold R: you stand still,
   nothing comes in for a moment, then it fills fast; let go and you can act after a short pause. In a 2-player
   server, have the other player hit you while charging: the charge stops.
6. **Feel notes for the project lead:** does Hook Roar's pull feel right or does it shove you; does energy run out
   too fast; is charging too strong a habit.
7. Leave with a dummy up: no red text in the output.

Report: what looked wrong, what felt wrong, any error line.

## S21. Phase 2.5 one-session playtest (by hand, Provisional, never run)
One session, about 10 minutes, one player and a dummy, to see the Inferno Brawler recognizable before any
ability is used. Every animation, sound and mesh id is still empty, so this checks the temporary visuals and the
safety of the new code, not the final look. Report what you see.
1. Rojo Disconnect then Connect, Play. Spawn the dummy as in S20 step 1.
2. **Rest:** stand still: both hands smoulder faintly (small, low). Walk, run, jump: nothing about movement
   changes (no animations yet, Roblox's own keep playing; the Output may show one line saying custom locomotion is
   off). Speed and jump feel exactly as before.
3. **Strikes and step-down:** four light attacks: each strike brightens a hand, then steps down to the rest glow
   with no sudden pop. Ignition Fist, Crimson Rush, Infernal Roar as in S20, one at a time.
4. **Dash trails:** dash forward, backward, left and right (hold a movement key while dashing): a flame ribbon trails behind the body each
   time, opposite to where it went. Crimson Rush leaves one too. It disappears about half a second later.
5. **Charging:** hold R: chest and hands gather and brighten while held; let go: they gutter out to the rest glow.
   Hold until full: both hands and forearms burst once. Hit yourself out of a charge (`d:Invoke("stun", yourName,
   0.5)`): it gutters out.
6. **Awakening:** `d:Invoke("awakening", yourName, 100)`, G: hands and forearms burn for 20 s (brighter than the
   rest glow, more limbs); expiry: one last flare, then back to the rest glow, not dark. Defeat: all dark; the next
   life has the rest glow again.
7. **Lifecycle:** die and respawn three times, reset the character once while charging: no ribbon, glow or
   `EA_` part is left on the dead body, no red text. `print(#workspace:GetDescendants())` before and after a
   minute of fighting should not grow.
8. Optional, when a human has uploaded an animation or sound: fill its id in `Config/Animations.luau` or
   `Config/Style.luau` and repeat only the relevant step. Locomotion takes over from Roblox's only when Idle, Walk,
   Run, Jump and Fall all have an id.
Report: anything that looked wrong, anything that felt different about movement (it should not), any error line.
## S22. Phase 2 and 2.5 consolidated session (Provisional, about 30 minutes)

**Results.** Part A, at `9ab91ab`, 4 players, developer-reported 2026-12-20: **SELFTEST PASS, 338 passed, 0 failed,
0 skipped, 0 inconclusive (338 checks in 61 tests)**, including S18-1 to S18-7, S19-1 to S19-7 and the new S19-2
"planted" (jump 7.2/50.0 before, 0.0/0.0 while charging, 7.2/50.0 after). The only non-selftest Output error was a
Studio line (`ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type`, source
Studio, no project script). Part B: not run yet.
**Part A re-run on the style data layer** (`go/phase3-style-data`, PR #34, A1; the self-test now calls the `style`
command), developer-reported 2026-12-20: **SELFTEST PASS, 338 passed, 0 failed, 0 skipped, 0 inconclusive (338 checks
in 61 tests)**, the same count as at `9ab91ab`; the Studio `ContentId` line above was the only non-selftest line. The
pasted log does not show the commit or the player count; both are taken from the developer's statement that it was run
on PR #34. Part B on A1: not run (nothing in Part B changed).

One session that replaces running S18, S19, S20 and S21 separately. Build from `go/phase2-5-style-polish` (it holds
all of Phase 2, the consolidation fixes and Phase 2.5). Report each part's result; a part not run is "not run",
never "pass".

**Part A, automatic (4 players, about 12 minutes).** Test > Clients and Servers, 4 Players, Start. In the Server
context:

```lua
game.ServerStorage.CombatDebug:Invoke("selftest", "", { destructive = true, verbose = true })
```

Expect every group to pass, including S18 (dummy) and S19 (energy; S19-2 now also checks "planted": jump height
and power are 0 while charging and come back after). Paste the summary line and every `[FAIL]` and
`[INCONCLUSIVE]` line.

**Part B, by hand (1 player, about 15 minutes).** Play. In the Server context, define the two names the steps use and spawn a dummy:
`local d = game.ServerStorage.CombatDebug; local name = game.Players:GetPlayers()[1].Name; d:Invoke("dummy", name, { distance = 4 })`.

1. Rest: hands smoulder; walking, running and jumping feel exactly as before (no animation ids yet).
2. Light combo and the three abilities on the dummy: hit feedback shows on the dummy, the imbuement brightens and
   steps down, Ignition Fist and Infernal Roar show their mesh effect stand-ins, Crimson Rush leaves a trail.
3. Dash in four directions: a trail behind each time.
4. Charge: hold R. You cannot walk **or jump** (new). Release: you can move again after a short pause. Hold to full:
   the burst, and the charge ends by itself. Spam keys while releasing R a few times: the charge must never stay on
   after R is up for more than about a second (the release is now resent).
5. Block: hold F, spam light attacks, release F: the block drops within about a second.
6. Awakening (`d:Invoke("awakening", name, 100)`, G): sustained flames 20 s, expiry flare then rest glow; defeat
   while Awakened: dark, next life has the rest glow.
7. Dummy: defeat it, it returns in 3 s. Then delete it by hand in the Explorer: it must **not** come back, and
   `d:Invoke("dummyclear", "")` returns 0.
8. Respawn three times, reset while charging once: you can walk and jump on the next life, no `EA_` parts left on
   old bodies, no red Output lines.

Report: Part A summary and failures; for Part B, each step "as described", "different (what)" or "not run".

## S24. Phase 2.6 Inferno redesign (by hand, Provisional, never run)

Design: [PHASE2_6_INFERNO_REDESIGN.md](PHASE2_6_INFERNO_REDESIGN.md). Two players, or one and a training dummy. Run
the automatic self-test first: S15, S17 and S18 must still pass with the new shapes.

1. **Fist, no projectile.** Press 1 with the target 4 studs ahead. Nothing flies. A flash and sparks appear in front
   of you about 0.25 s after the press, and the target takes 9 and burns. At 8 studs ahead, the Fist misses.
2. **Fist in a combo.** Land a light attack, then press 1 in its recovery. The Fist comes out (D-022).
3. **Rush impact.** Press 2 with the target about 13 studs ahead. You travel, and the hit lands as you arrive, not
   after a gap. Report whether it reads as a shoulder impact or as a punch.
4. **Roar.** Press 3 at 10 studs: the target is pushed back about 6 studs, as before.
5. **Awakened.** In the Command Bar's **Server** context, fill the meter (`game.ServerStorage.CombatDebug:Invoke("awakening", "<name>", 100)`), then press G. The Fist's flash is
   bigger and reaches 7.5 studs; it still hits through a block. The Rush impact is wider. Hook Roar reaches 28 studs
   and still pulls.
6. **Feel notes for the project lead:** is the 0.25 s wind-up readable or slow; does the Fist feel like a blow now;
   does the wider Hook Roar's pull feel right (kept by the project lead's decision, 2026-12-20).

## Performance procedures (P1-P3)

Record numbers only from real measurements, with the date, device and player count.

- **P1 Frame time:** Studio > View > MicroProfiler (Ctrl+F6) during a 2-player fight; note frame time
  and the heaviest labels.
- **P2 Network:** Developer Console (F9) > Network / Stats during a fight: remote events per second.
- **P3 Memory and instances:** Developer Console > Memory; Explorer instance counts for effects before
  and after 2 minutes of fighting (they must return to baseline).

## Melee, shockwave and sky-drop (needs a human in Studio)

Not verified by automated tests: replication, physics, animation and VFX.

- **M1 Melee hits:** Play Solo, press PLAY, wait for the landing, press DUMMY, stand 4-6 studs from the dummy
  and click four times. Expected: damage numbers 5, 6, 8, 14; the dummy flashes and slides on the finisher;
  hit-stop on your swing; `Player.MeleeLastResult` says `hit stage N`; the dummy's `CombatHealth` drops; it
  resets ~2 s after death. Swinging at nothing: `MeleeLastResult` says `miss: ...` with the distance.
- **M2 After debug commands:** `/class`, `/lvl 250`, `/cd`, `/domain`, then swing again: still hits, never
  stuck in Stunned or Dead.
- **M3 Two players (Local Server, 2 players):** hit the other player: their health drops, they flinch and are
  pushed, both screens show the number and impact. Hits while they are in the sky-drop do nothing.
- **M4 Shock bracing:** `/lvl 250`, cast Awakening next to a second player at Lv 1. Expected: both see the
  victim planted low with crossed forearms, heel dust and sparks, slid back at Lv 1; the caster braces too
  and a Lv 250 observer walks through with the aura. The victim's walk speed is back to normal afterwards.
- **M5 Sky-drop:** PLAY: you appear ~160 studs up, dive with ribbons, speed lines and wider FOV, land in the
  three-point pose for ~0.8 s, then guard. Die and respawn: it repeats. Under a roof the drop is skipped
  or shortened. Watch from a second client: the other player's dive and landing pose are visible.
- **M6 Tiers:** `/lvl 50`, `/lvl 150`, `/lvl 250` and respawn: burst, ember vortex ring, boss pillar + sky-flash +
  fissure. Idle aura changes with the level. Effects disappear within ~5 s; Explorer shows no leftovers
  (`ElementalGroundFx`, `ElementalAfterimages`).
- **P1 Aura rings:** gone since Wave 3E. The crest that took their place is tried in S54.
- **P2 Kit:** Ignition Fist (no projectile; eruption only when it connects), Crimson Rush (shoulder rush), Infernal Roar (cone telegraph, torrent, victims brace), M4 spiral + pillar. Repeat at `/lvl 250`.
- **P3 Awakening:** press G at Lv 250 with a second player nearby: 9 s cutscene, 900-stud beam until 10 s, red sky for the full 25 s with golden lightning, Inferno Ascension overlay on you (and visible to the other client), camera restored afterwards. Die mid-cutscene: the camera must still come back.
- **Changed by this work:** `ActionRequest` with action `LightAttack` or `Ability` is now handled, so S6's expected
  `Unhandled` count no longer includes it (other actions are still dropped as unhandled).

### HUD vibe pass (manual, Studio)
- Header card shows a NOVICE / SKY / DOMAIN badge that follows `/servertier`; the profile drawer shows the same badge.
- Swinging M1 lights the combo pips under the title (fades after about a second, gold on the fourth hit).
- `/ult` or G at Lv 250: both panels pulse gold, the meter title reads INFERNO ASCENSION, and its sliver drains over 25 s (turns crimson in the last 5 s).
- Casting an ability flashes its slot border gold for a quarter second; slot names never clip ("Inferno Awakening" fits).
- Shrink the Studio window: the profile drawer scales down and stays on screen. Respawn five times: no duplicate HUD, no console errors.
- `/lvl`, `/cd`, `/ult`, `/domain`, `/class`, `/servertier` all still work with the HUD open.

### HUD bold pass (manual, Studio; supersedes the combo-pip and glow lines above)
- Health card: crest glows amber at Lv 1-99, blazing orange at 100-249, molten gold-and-crimson at 250 (use `/lvl`), brighter and faster-pulsing as the level rises. The HP bar is thick with a glossy stripe and diagonal hazard texture; taking a hit leaves a white-gold-crimson ghost that drains away.
- Combo shards: each M1 ignites one diamond with a pop; the fourth is larger and gold; they fade out after about a second.
- Awakening meter: fire gradient fill; the border pulses gold at 75%+ when ready; while Awakened the banner reads "AWAKENED // INFERNO ASCENSION" over a pulsing gold tint, flipping to flashing crimson in the last 5 s.
- Ability cards: heavy borders, askew keycaps, a full-card cooldown wipe with a big countdown, a key bounce and golden flare on cast and when the cooldown ends. "Inferno Awakening" is fully readable; no card text clips at any layout preset.
- Damage numbers: heavy dark outline, a pop on appear, gold-orange on finishers, crimson on kills.
- Check against both grass and the crimson Domain sky; edges and numbers stay readable.

### Start menu and drop-in blast (manual, Studio)
- Menu: full-screen dark edges, a pulsing crimson glow along the bottom, drifting embers and a slow gold scan line; the title lockup reads ELEMENTAL / ARENA with the INFERNO // INFERNO ASCENSION tag. No flat card.
- DESKTOP and MOBILE plates: the picked one glows gold and says SELECTED, both grow on hover and squash on press; on a touch-only device (emulate a phone) Desktop shows NO KEYBOARD and cannot be picked. `LocalPlayer:GetAttribute("InputMode")` follows the pick.
- PLAY: squashes on press, double-clicking it launches once. After it the menu, its tweens and its glow are gone, the camera is the normal gameplay camera and the HUD and sky-drop begin. No stuck FOV or camera.
- Drop-in blast: during the dive or within about two seconds of landing, click (desktop) or tap (mobile): one shockwave ring pair, ground crack, ember burst and a camera kick, once per drop. Clicking again is ignored. Clicking a HUD button does not blast. With a dummy or second player within ~16 studs of the landing: they take damage and get the Brace/Slide foot-plant. Click outside the window: nothing. Respawn: a new drop allows a new blast.
- The Awakening cutscene still restores camera, FOV and walk speed; a blast during it shows FX but does not touch the camera.

### Real dive + environmental blast (manual, Studio)
- PLAY must start a real dive: the character is lifted ~160 studs, `SpawnDropState` reads `Diving`, then `Landed`. If it lands flat, open Output: `[SpawnDrop] no dive for <name>: only N studs of sky ... blocked by <part>` names what is overhead (the character attribute `SpawnDropSkipReason` repeats it). Cloud layers or weather volumes that are non-collidable or about invisible (Transparency 0.9+) are ignored; a real roof is not.
- During the dive and about 2 s after landing, a left click or tap fires the blast and does NOT throw an M1 punch (server logs "the click belongs to the drop-in blast" in the melee debug notes). Before PLAY's drop and after the window, M1 punches normally again.
- Blast on the ground: three rings, radial sparks with a light flash, a scorch disc that glows then fades over ~8 s, two cracks, floor-coloured chunks flying outward. Spam-click ten blasts across drops: at most 8 scorch discs and 36 chunks exist, and everything is gone within ~10 s. A blast mid-dive shows rings and sparks around you only.
- Dummy or player within ~16 studs: damage, shove, Brace/Slide. Camera kicks unless the camera is scripted (Awakening cutscene).

### One-foot-down dive and level-scaled earthquake (manual, Studio)
- Dive pose: right leg straight down with the toes pointed, left knee folded high across the torso, torso leaning back a little, head looking down at the landing, right arm trailing back, left arm out and forward. On touchdown it snaps into a deep one-foot-planted crouch (right foot out front, left knee down behind), then releases to guard after about 1.5 s. Watch your own dive and another player's dive (RemotePoser).
- Impact by level (`/lvl 1`, `/lvl 100`, `/lvl 250`, then drop and click during the window): Lv 1 one ring, a small scorch, 3 chips, a short gentle shake only within about 25 studs. Lv 100 two rings, a glowing crack plus one branch, 8 chunks, a stronger FOV kick and a rumble felt within about 60 studs. Lv 250 three rings, a crater-size scorch, three branching cracks, 14 chunks, a bright flash, a heavy FOV snap, a second rolling pulse about 0.35 s later and a sustained shake felt within about 125 studs.
- Run next to an Awakening cutscene or stand far away: no camera movement from a scripted camera, and no shake beyond each level's radius.

### Drop-in camera, instant ground break and Lv 250 preview (manual, Studio)
- Drop camera: after PLAY the dive is filmed from a low angle that swings around you over about 2 s, embers streaming past, with the FOV pulling wider as you speed up. At touchdown it blends back into the normal gameplay camera in about 0.4 s. Check: die or reset mid-dive (camera returns to you, FOV back to normal), trigger the Awakening cutscene mid-dive (the drop camera lets go, the cutscene owns the camera and restores it as before).
- Ground break: the rings, scorch, cracks, chunks and first rumble start at the moment your feet touch, not after a visible pause. At Lv 250 the second rolling pulse lands about 0.16 s after the first. Clicking or tapping in the window blasts at the click (no round-trip wait); a second click in the same drop does nothing.
- Level preview (Studio only): off since D-043. Set the attribute `StudioPreviewLevel` of Workspace to `true` or a number before PLAY to enter at the cap or at
  that level with the class being played, or use `/lvl` at any time. No live server ever does this.

### Consolidation polish: sound, remote presentation, HUD card (manual, Studio, never run)
- Sound cut-outs: with a reported id bound, trigger the Awakening roar, then spam light attacks and abilities for 10 s. The roar plays to its end and stays at its own volume once the impact's duck (about a quarter second) is over. In Output there is no `[SfxController] ... did not load` for any of the 12 reported pools; if one appears, that id is private, moderated or not audio.
- Sky-drop: the wind (`DiveWind`) starts with the dive and fades out when you land, or die, or reset mid-dive; the landing plays `SkyDropImpact` (a different one of the reported sounds on some drops) once at the touchdown, and the fight around it only dips for a quarter second.
- Two players: you see the other player's ability wind-ups, swing fists (while Awakened), dash trail, Awakening burst and charge wisp, and hear their ability wind-up (once, not twice). Their Awakening puts the Inferno Ascension on them (wing, scarf, eyes) for the whole Awakening, and it ends with it.
- One press, one request: with the start menu's HUD up, press M1, Q, 1, 2, 3 and G once each. Add a temporary `print` in the `ActionRequest` handler of `src/server/Actions.luau` (and remove it): it shows one request per press, not two. F (block) and R (charge) still work.
- Status pill (bottom right) shows `BURNING 3.2s` while burned and `SOAKED` while soaked, and hides when neither is on. The Awakening bar and card show the Awakening time left (server time).
- Ability card, G slot (Inferno Awakening, HEAVY ULT, the ring on the right): desktop and a phone-sized window. The title sits clear of the gold crown bar and its three diamonds; the title, the HEAVY ULT tag and the status pill do not overlap; `LOCKED`, `READY`, `ACTIVE` and a countdown (`1:25`, `12.3s`) stay inside the pill whatever the HUD scale, edit mode included. The three ability cards above it are unchanged.

### Higher-impact slam (manual, Studio)
- Final drop: the dive holds ~80 studs/s, then in the last ~70 studs the speed cap rises to ~135 so you are dragged hard into the ground; the speed streaks get longer, thicker and faster, the drop camera pushes in and tips toward the ground. On contact a brief warm-white exposure snap (stronger with level, half as strong at Lv 250 because the boss slam already flashes the sky). It never plays while the Awakening cutscene owns the camera.
- Column: a neon shaft with a white-hot core and climbing embers rises from the landing point and collapses in under a second: ~14 studs and 0.3 s at Lv 1, ~45 studs at Lv 100, ~120 studs wide and 12 studs thick at Lv 250, plus a smaller second column with the Lv 250 aftershock. At most 3 columns exist at once and all are gone in about 1.5 s.
- Lv 250 is wider and rougher than before: bigger rings, scorch and cracks, a fourth branching crack, chunks thrown about 1.5x as far, and a heavier 3 s rolling shake.
- Landing crouch: the planted pose snaps deeper, settles, holds with one breath under the weight, and releases to guard at 1.8 s (movement is locked for the first 0.9 s).

## Awakening and first drop protection (needs a human in Studio, never run)

Two players.

1. Press G with a full meter. After the 0.5 s cast the cutscene runs for 9 s: you cannot move, jump, attack,
   block, dash or cast, and you take no damage. Afterwards walking and jumping are back to normal.
2. Stun the caster during the 0.5 s cast. No cutscene plays, the meter stays full and G works again.
3. Cast Awakening inside a Steam cloud, and separately let a Steam cloud form over a fighter during the
   cutscene. In both cases walk speed and jump are normal after leaving the cloud.
4. While one player is still in the start menu, the other player's attacks and abilities pass through
   them with no damage, stun, element status or hit number. Walk (WASD) behind the menu or shove them, wait
   a minute, then press PLAY: the sky-drop starts over their spawn point.
5. After a sky-drop landing, walking works before attacking: attacks, casts and G are refused until the
   protection ends (about 2 s after touchdown), and no HUD cooldown starts for a refused press.
## S25. Device class (N1, Provisional, never run in Studio)

What this checks: the client names its device class and prints one line at start, `[device] <class> (touch .., keyboard ..,
mouse .., viewport WxH)`. Nothing else changes yet (the HUD and touch input come in N2 and N3), so this is only the
detection. The pure rules are covered by `tests/Device.spec.luau`; this checks that the engine's facts feed them correctly.

In Studio, Test tab, Device emulator. For each device below, start Play (a client) and read the Output line:

| Emulator device | Expected class |
|---|---|
| A phone (for example iPhone, landscape) | `Phone` |
| A tablet (for example iPad, landscape) | `Tablet` |
| Computer (no emulation) | `Desktop` |

Also rotate the emulated phone and restart Play: still `Phone`. Report the whole line for each, not only the class.

Risk to look at: Studio on a PC may keep `mouse true` (or `keyboard true`) while emulating a touch device, which the rule
reads as Desktop. If a phone or tablet emulation prints `Desktop`, the printed facts say why and the rule needs to change
(for example, trust the emulator's touch flag over a mouse); it is not a failure of the pure code.

## S26. Pace, stamina, parry and guard break (D-029, never run in Studio)

By script: run the self-test (section SA says how) and read S26-1, S26-2 and S26-3. By hand, with a second player or a dummy:

| Do | Expect |
|---|---|
| Walk, hold Left Shift, let go | The pace rises and falls smoothly, with no snap. The stamina line drains slowly while sprinting. |
| Press Q five times quickly from full stamina | Four dashes. The fifth is refused and the stamina line shows it. |
| Hold F while the other player strikes from the front | Reduced damage, a guard spark, stamina falls per blow. You keep walking slowly. |
| Press F just before the blow lands | A parry: no damage, and the attacker is stunned for a moment. |
| Keep holding F under repeated blows | The guard breaks and you are stunned for about a second. |
| Play for five minutes with 100 ms of simulated latency | Your character is never pulled back while walking, dashing, being knocked or leaping. |

## S27. World and walk-in arena (D-029, never run in Studio)

Turn `Workspace.StreamingEnabled` off by hand first: live sync cannot (the server warns while it is on).

| Do | Expect |
|---|---|
| Press Play and read the server Output | No red line from `Server` or `Client`. `Workspace.WorldReady` becomes true. Note how long it took. |
| Look in `ServerStorage.ReplacedByValley` during Play | Anything of yours that stood where the valley goes. It is back in place after Stop. |
| Walk south from the shrine to the Ashen Colosseum | You walk in with no loading screen or teleport. The light changes slowly with the biome. |
| Strike crates, pillars and other cover | Cracks first, then they break into pieces, and grow back later. |
| Jump, then press Space again in the air | One leap per landing. |
| Step on a wind pad; fall into the void | You are thrown along an arc; you are brought back to a shrine. |
| Reset the character twenty times | No growing count of sounds, effects or GUI objects. |

## S28. Progression, treasures and saves (D-029, never run in Studio)

Saving in Studio needs *Enable Studio Access to API Services* (Experience Settings, Security).

| Do | Expect |
|---|---|
| Right Shift + 1, strike a dummy; Right Shift + 4, strike it again | Level 1 and Level 500 deal the same damage with the same cooldowns. Only looks differ. |
| Open a chest | XP rises once, with one banner. The same chest gives nothing again. `/reclaim` resets it. |
| `/xp 5000` | The bar on the level's white sheet moves, and the sheet says what was earned. `/lvl` is only a preview and is not saved. |
| Collect a chest, Stop, Play again | Level, XP, found shrines and settings are still there. |
| Play with API access off | One warning that nothing is saved, and the game plays on. |

## S29. Graphics presets (D-029, never run in Studio)

Press O, Graphics. Switch Low, Medium, High and Ultra (100% computer is S49) in the same spot: shadows, haze, small trim and particles change at
once. Turn on *FPS and ping* and note both numbers for each preset. With *Auto-FPS guard* on, the preset shown in the
corner drops while the frame rate is low and recovers afterwards.

## S30. HUD, menus and touch (D-029, never run in Studio)

| Do | Expect |
|---|---|
| Look at the HUD at 1280x720 and 1920x1080 | Health bottom left, ability plates bottom right, compass on top, nothing overlaps or is cut. |
| Use an ability | Its plate shows the seconds left and flashes when ready. A refused press starts no cooldown. |
| O, Controls: bind Dash to another key | The new key dashes, the old one does not, and the plate shows the new key. |
| M, with shrines found (`/discover`) | Travel works out of combat and is refused for about six seconds after a blow. |
| P | Photo mode hides the HUD, no key fights, and it closes when you are hit. |
| Settings, Layout: move a widget, save, respawn | It stays where you put it. |
| Device emulator, a phone: start Play, choose touch | Every ability, dash, guard and Awaken can be tapped. No key labels show. |
| Tap any menu button quickly many times | One action per press. |

## S31. Sound (D-029, never run in Studio)

Walk on stone, wood, grass, sand, snow, metal, mud and shallow water: each sounds different, and a sprint is heavier.
Trade several blows: ambience and music sink and come back. One blow alone does not do this. Move each volume slider to
0. Then read the client Output: one single line about waiting asset slots, not one per slot.



## S32. Knockouts, falls and coming back (D-030, never run in Studio)

| Do, with two players | Expect |
|---|---|
| Knock the other out with a light combo, an ability, and Burning | The body falls the moment the blow lands, on both screens. One card each, same numbers. |
| Watch the fallen player | They stay down until the wait ends or RESPAWN is pressed, then dive in. Never two bodies, never none. |
| Jump off the edge of the world | Wind, a wipe, then a shrine. No death, no lost XP. |
| Reset from the Roblox menu, and leave while down | Nothing errors on the server. |

## S33. Classes, saves and looks (D-030, never run in Studio)

| Do | Expect |
|---|---|
| Join with a new profile | The class picker opens once, before the first dive. |
| Play each class for a minute | Its own stance, run, strikes, guard, sounds, landing and Awakening. No joint bends the wrong way. |
| Look at another player doing the same | Their body moves too, not only their effects. |
| J: switch class out of combat, then in combat | It switches and shows that class's level; in combat it is refused. |
| B and N: wear armour, an aura and a title, leave, come back | They are still worn, per class. Damage numbers are the same with and without. |
| V: first person, then back | No head or torso in view, the reticle shows, the zoom comes back as it was. |

## S34. Duels, clashes and the shrine (D-030, never run in Studio)

| Do | Expect |
|---|---|
| Two players stand on a pad | Intro shot, count, best of three, a pose for the winner, the offer to go again. |
| Both press the rush (2) toward each other at once | A lock, a prompt; the one who strikes on time pushes the other back. No damage. |
| Let a round run past a minute | The border closes, the drum quickens. Leaving the ring loses the round. |
| Leave the game in the middle of a duel | The other wins and goes home. |
| K, or WATCH on the board, as a third player | A view of the ring that ends with the duel. |
| Chalk ring, training floor, gong, bell, H for gestures | Each answers. People nearby react to a gesture. |
| Settings, Reduced motion on, and repeat | No zoom, slow motion, impact frames or sign. Everything still readable. |

## S35. Weather and the tornado (D-030, never run in Studio)

Needs a real UserId in `Server/AdminConfig`. In a published test place, `/tornado` typed by anybody else does nothing.
As an operator: `/tornado` pulls and throws, thrown players come back from outside the world, a duel is not touched;
`/tornado stop` ends it and the sky returns; `/tornado duels` reaches a duel. Without one, wait for each weather (or set the
Workspace attribute `Weather` on the server to `Ember`, `Drizzle`, `Fog`, `Squall`): fighters stay readable in all of them.

## S36. Sound and long sessions (D-030, never run in Studio)

Turn Studio's own sound on. Go through [AUDIO_AUDIT.md](AUDIO_AUDIT.md): a stand-in that sounds wrong is a line to fill. The
music must rise in a fight and fall after it. Play 20 minutes with several people and watch Instances and memory in the
Developer Console: both must level off. On a weak device, turn on the frame-rate guard and see that crowds and prints
thin first.

## S37. Two players hurt each other in the open world (D-031, never run in Studio)

Test, *Clients and Servers*, 2 players. No duel in any row but the last.

| Do | Expect |
|---|---|
| Client 1 presses PLAY and lands. Client 2 stays behind the menu | Client 1's blows do nothing to client 2. |
| Client 2 presses PLAY and lands; wait two seconds; client 1 strikes, then client 2 strikes | Both lose health, on both screens: light combo, abilities 1 to 3, the Awakening's shockwave. |
| Client 1 knocks client 2 out; client 2 comes back and lands; both strike again | Damage both ways again. **This is the row that used to fail.** |
| Client 2 knocks client 1 out and it goes round the other way | The same. |
| Switch client 2's class out of combat, then strike it | Damage. |
| Fight a duel to the end, go home, strike each other outside | Damage both ways. |
| On the server, select each character after it lands | `SpawnDropState` is `Landed` (never still `Diving`) and `Invulnerable` is off within two seconds. |

## S38. The four Awakenings and the light (D-031, never run in Studio)

| Do | Expect |
|---|---|
| Awaken as each class at levels 1, 100, 250 and 500, by day in the shrine, the Frostveil and the cavern | Its own nine-second scene, colours, sky and form. Both fighters stay easy to see all the way through. |
| Watch another player do it | Their body plays the scene, their sky opens for you when near, and your camera is left alone. |
| Infernal Roar, held at a wall and at a fighter in front of you | Fire goes forward from the mouth. The screen does not turn red. |
| Close your eyes while each class attacks | You can tell the classes apart. |
| Settings, Reduced motion | No flashes from the sky. |

## S39. White sheets (D-031, never run in Studio)

Win a duel, lose one, be knocked out, open the Profile (desktop, tablet and phone in the device emulator): white panels, dark
words, nothing cut off, the rematch buttons can be pressed.

## S40. The larger valley, stored in the place (D-031, never run in Studio)

| Do | Expect |
|---|---|
| Open `build/place.rbxl` in Studio, before Play | The valley's stonework stands in Workspace. (Its ground is written when a server starts.) |
| Play it | Output: `[World] baked world adopted, ground laid in ... s`. Note the time. The loading screen goes only when everything is there. |
| In the development place: Edit mode, run `World/Bake`, save, Play | No `[World] built in` line, and no wait. |
| Run the ring road all the way round, once | Moor, Mere, Vale and Flats; no gate, wall or tree blocks the road; nothing pops into being ahead of you. |
| Take each wind pad and updraft in the outlands | You land where the chevrons point. Two more pads take you back up. |
| Find the eight new shrines (two on each outland, one of each pair hidden) and twelve new chests | Each opens once. Four chests lie behind the corner biomes, where no road goes. |
| Walk into the mountains all the way round | You are stopped before the slopes; you never see the edge of the land. |
| Settings, *FPS and ping*, on Low and High, from the shrine and from the top of Galewatch Tor | Note the numbers and the client's memory. |

## S41. Charge, dash and sound (D-032, never run in Studio)

| Do | Expect |
|---|---|
| Hold R with a full energy bar, as each class | The class's own stance, power drawn in from the ground, a hum that climbs, the Awakening percentage rising. Letting go, Q, a strike, F or a blow ends it at once. |
| Hold R until the meter is full, then press it again | It lets go by itself; then "Fully charged". |
| Q on the flat, up a slope, off the top of one, toward a ledge, at a wall | About 22 studs; no lift-off at the top; it stops on a ledge it would only just pass; it stops at the wall. Note the distance travelled. |
| Walk, sprint, stop, turn on the spot, jump, on stone, grass, wood, in the mere and on the Glass Flats | One quiet step at a time, on the foot that lands, different on each ground; none in the air or standing. A long fall lands heavier. |
| Have a second player run round you with headphones on | Their steps and blows come from where their feet and hands are. |
| Awaken, or drop under 30 health | The wind and the distant fight draw back; they return slowly. |

## S42. Who they are, and how they move awakened (D-032, never run in Studio)

| Do | Expect |
|---|---|
| Stand still for three seconds out of combat as each class | Four different people. Any key takes them out of it at once. |
| Awaken as the Inferno Brawler; WASD, jump, Left Ctrl, Q, G | Flight, up, down, boost, and a dive on the ring you marked. No jitter. Note the delay you feel when you turn. |
| Volt Herald, G at a fighter and at a lantern | He is there. Lanterns fail on his beat, on every screen at the same time. |
| Rime Warden, skate in circles round somebody, then G | They are slowed on the ice and hurt when it breaks. |
| Dawn Templar, stand before a Tidal Lance or an Infernal Roar | On a chime it goes back the way it came. |
| Let each run out in the air, on the ground, in a duel and at the edge of a ring | Everything is given back: pace, height, jump. |

## S43. Changing class, clashing, dodging (D-032, never run in Studio)

| Do | Expect |
|---|---|
| Change class in the open, watched by a second player, in every combination | An exit and an entrance on both screens; the body is hidden between them and comes back whole, hats and all. |
| Try it within six seconds of a blow | "Not now", and the seconds left. |
| Two players loose their third abilities at each other at once | About three seconds of pushing; the loser is hurt and thrown. Tap, then try holding. |
| The same, and one of them leaves or resets | The other is free at once. |
| Dash through a blow as it lands | A short hold, dark edges, a pale copy left behind, one clear ring. |

## S44. The valley (D-032, never run in Studio)

| Do | Expect |
|---|---|
| In the development place: run `World/Bake` again and save (`WorldConfig.VERSION` is 5) | No `[World] built in` line on Play. |
| Walk every paved place: shrine, courts, bridges, gate feet, the outlands | No grass through stone, no shimmering floors, nothing floating. |
| Ult and slam in the Vale, on the Flats, by the mere and on the Moor, as each class | Four answers; four kinds of scar, gone in fifteen seconds; a little weather that lifts after you. |
| Dash through crates, cairns and small lanterns | They break, and are back after a minute. |
| Follow a chime tower and the stones in the ring road | You reach a shrine without opening a menu. |
| While two others duel, press K; then H and *Cheer* or *Flare*; then K | A gallery over the ring, small plates over both fighters, no way down into it, and home again. |
| Stand in the far shallows of Mirrormere | Something is there. |
| *FPS and ping* on Low and High, in the Vale and during two ults at once | Note the numbers. |

## S45. What the first playtest found (D-033, not yet run)

| Do | Expect |
|---|---|
| In the development place: run `World/Bake` again and save (`WorldConfig.VERSION` is 5). Walk the shrine, the Colosseum, the bridges and a few ruins; look along walls and up under roofs, near and from across the valley | No flicker anywhere. Note the place and the two parts if there is some. |
| N. Rest the pointer on looks, owned and locked; press one; drag the figure; *Reset spin* | The figure wears it, stays with the pressed one, turns by hand and by itself, is lit from your side. The small drawing shows what changes. |
| Wear a look; then reset the character; then change class twice | It is on you at once, and after each new body, complete. |
| The same at Level 500 (Studio's preview), for a class you do not play | Every look is open; *WORN* appears only on what you wear. |
| N on the phone emulator, upright and on its side: hold a finger on a row, tap, scroll | A preview for as long as you hold; a tap keeps it; nothing is cut off or too small to hit. |
| Awaken each class, with your eyes closed | You can tell the four apart. The sound begins with the key. |
| Settings, Audio, right after joining: *Hit*, *Dash*, *Ult* | "Audio ready" within some seconds of joining; each class answers in its own voice. |
| Walk, sprint, stop, jump, slide, on stone, wood, grass and in water | See S48: every other foot since D-034. |
| Awaken each class on stairs, on a bridge, beside a wall, in a corner and under the cavern's roof | The camera stays at eye height or above, never in a wall, and moves without jumping. |

## S46. Comfort on the interface (D-033, not yet run)

| Do | Expect |
|---|---|
| Switch on *Input buffer indicator*; press Q just before a stun ends | The plate blinks and the dash goes out as you are free. |
| Switch on *Auto-hide HUD in peace*; stand and walk for a while; then sprint, strike, press R, be hit | The plates fade; each of those brings them back at once, and no press is late. |
| Rail, *Return to hub*: in peace, within six seconds of a blow, twice in a row | You are taken there; else you read why not and for how long. |
| Look at the *Fighters* button after a blow | A line runs round it and the seconds count down. |
| **Two clients:** strike each other from every side; block some; turn while the arc is up | The arc points at the other fighter and follows the camera; gold for a blocked blow; gone in under a second. |
| **Two clients,** with 150 ms of simulated latency: a swing that lands, one that just misses | A faint tick at once, a full one with the hit. Note how often the faint one is wrong. |
| **Two clients:** finish a duel, a rematch, and one that somebody leaves | Three entries in both profiles, each from its own side. They are there again after rejoining. |

## S47. The valley answers (D-033, not yet run)

| Do | Expect |
|---|---|
| Walk from land to land; then up and down one border | Two quiet seconds of its own for each land, once. |
| Stand still by a lantern and by the moat, as each class | Something small answers, and stops with your first step. |
| Dash, sprint and strike past hanging lanterns | They swing, clink once and come to rest. |
| Sprint and dash on stone and grass as each class | A faint trace that is gone in about a second. |
| **Two clients,** far apart: one Awakens | The other sees a column over the hills and a ring from its foot; nothing about their own screen's light changes. Gone when it ends or the player leaves. |
| Strike a straw figure and the dummy of the training floor: once, three times, a whole combo, while Awakened; then wait | Calm, cross, dizzy with stars; calm again within about six seconds. Everybody nearby sees the same face. |
| *FPS and ping* on Low and High with all of this going on | Note the numbers. |

## S48. Sounds that end (D-034, not yet run)

| Do | Expect |
|---|---|
| Walk, sprint, start and stop quickly, jump and land, on stone, wood, grass, metal and through shallow water | A step at every other foot, always the same one; never two in a row, never two at once; a landing counts as a step |
| Awaken each class and listen to the whole of it, with music off and on | Full, not hollow or ringing, no echo of itself; four different ones. The onset is gone when the release comes. Note the class and the second if one is still thin |
| Awaken, and be knocked out during it; Awaken, and reset the character | It fades at once; nothing of it is left where you stood |
| Be struck out of an ability's wind-up, and out of a charge | The breath and the hum stop with it |
| Strike the dummy as fast as you can; press one ability again and again at Level 500 | Each blow is clear; nothing builds up into a roar |
| Walk into a land and out again within a second; walk into one and strike something | The greeting fades as you leave, and as the fight begins |
| Awaken as the Templar and wait until it ends | One steady hum with the hover, none after it |
| **Two clients:** both walk side by side, both Awaken together, one leaves in the middle of it | Each has their own steps and their own Awakening; the one who left is silent at once |
| Fight for ten minutes, then stand still in peace; look at the number of sounds playing in the Developer Console | It goes back to the wind and the music |

## S49. "100% computer", trees and layered effects (D-035, not yet run)

Before the first look in a development place: `Lighting` > `Technology` = Future (in newer Studio versions `LightingStyle` = Realistic and
`PrioritizeLightingQuality` on). Live sync cannot write them; a place from `lune run build` has them. Bake the valley again (version 6).
Use a desktop with a dedicated graphics card and Roblox's own quality slider at its highest.

| Do | Expect |
|---|---|
| O, Graphics: press the arrows of *Quality* all the way round | Low, Medium, High, Ultra and Low again. Never the showcase. |
| *Switch to 100%*, then *Cancel* on the first sheet; again to the second; again to the third | *Confirmation* / *YES*, *Confirmation* / *ACCEPT*, *Final Warning* / *I AM SURE*. Each time the preset is what it was. |
| Go through all three | It switches at the last press. A strip asks *Keep "100% computer"?* and goes after 15 seconds; the choice stays. Rejoin: still on. |
| *FPS and ping* on; note the number on every preset in the same spot. Limit the frame rate to under 24 for ten seconds | The preset does not change by itself. The strip offers *BACK TO* the one before. |
| A phone or tablet (or the device emulator) with the same account | No button, a polite line, and the picture of High. |
| **Look:** the shrine, then across the valley, from a height | Long soft shadows, golden haze far away, everything within a fight's reach sharp. Clouds move and now and then dim the sun. |
| Walk from the valley to Mirrormere, to Galewatch Moor, to the Caldera, to Hollowroot | Gold; slate and turquoise; clear and windy; dark with embers; deep shade with shafts of light and spores. No step at a border. |
| Run in a straight line through the woods, then stop and turn round | Ground cover and leaves come in ahead of you without a visible edge near by; nothing floats, stands on paving or sticks out of a slope. |
| Look up into a maple, a ginkgo, a blossom tree and an elder; look at their shadows | Several tones in each crown, gaps, forked branches; a broken shadow; roots that go into the ground. |
| Stand at the mere, the moat and under a fall | Foam comes in to the shore, glints further out, spray at the foot. The bed is hardly seen where it is deep. |
| Look at the horizon, then dash, strike, and Awaken | The far blur is gone at once and comes back slowly in peace. |
| **Each class:** three abilities, a fourth strike and an Awakening, by a wall, under a tree, over water, in shade | A ring draws in, motes gather, a burst with light on the stone, a body of several bands, rings and splinters, then smoke (Inferno), static (Volt), mist on the ground (Rime) or gold dust (Dawn). The opponent stays readable all the time. |
| **Two clients,** *Enemy effect opacity* at 20 % | The other's layers and lights are as faint as the rest of their effects. |
| Ten minutes of fighting on it, then back to High; watch the instance count and memory | Both settle while fighting, and fall after the switch. |
| The same walk and fight on Low and Medium | As light and as fast as before; no cover or leaves on Low. |

## S50. A stable base (D-036, not yet run)

The valley itself has not changed: a place baked as version 6 need not be baked again. `Lighting` > `Technology` = Future stays a setting made
by hand. Alone unless a row says otherwise.

| Do | Expect |
|---|---|
| **Each class,** on level ground, hands off the movement keys: one strike, all four, a dash, each ability, a guard, a charge, an Awakening; wait after each | Back into the class's own stance by itself, softly, within a moment. No pose stays, nothing snaps, no T-pose. |
| Hold a charge and press *G* with the meter full; hold the guard and let go in the moment one is struck | The gathering pose ends with the key press; the guard comes down. |
| Be stunned, be knocked out, respawn; finish a duel, won and lost; a gesture; leave the menu | The stance again each time. |
| Training floor: strike the dummy, make it guard (`dummyblock`) for a while, then not | It gives way, guards for as long as it is told to, and stands as before afterwards. |
| Join and open the class choice as early as you can; five times | Four whole figures, breathing, each in its own stance. Never an empty or half card. |
| *N*, and run the pointer up and down the list quickly; change class and shelf quickly; *Fall* shelf | The figure ends in the last look, never in two at once; falls are seen falling; armour stays on the limbs. |
| Hold the guard for five seconds and turn; each class | The shield stands before the chest the whole time and turns along; you can see a blow through it. It goes when you let go. |
| Hold the guard in first person (*V*) | The shield is there, very faint. |
| **Two clients:** one guards for five seconds, is struck, has the guard broken, is knocked out while guarding, leaves while guarding | The other sees the shield all along, and nothing of it after. Also with *Enemy effect opacity* at 0 %, and on Low. |
| Travel to every shrine you have, most of all Ashen Arena, Amber Oasis, Sanctuary, Inner Vault and Mirror Isle | On your feet on the floor, in nothing, looking into the open. |
| **Two clients** travel to the same shrine one after the other | Side by side. |
| Join, drop in, start a duel, fall out of the world | Feet on the floor each time; no drop, no sinking. |
| Follow a stroller at the shrine to the end of the walk | Feet on the ground, through no post and over no water; slows, looks about, turns round, goes on. |
| Look at the bottom left on a bright field, in the Caldera and in Hollowroot; `/xp 500`; on a phone (emulator) upright and on its side | A white sheet with the level, a bar and a share. "+500", the bar fills smoothly; a level gained is a white sheet at the right edge. Nothing is cut off or covered. |
| Sweep the pointer over a menu; travel out of a land while it greets; go on to the next round of a duel right after an Awakening | A few clicks and silence; the greeting ends; nothing of the Awakening goes on. |
| *FPS and ping* on, "100% computer" on: alt-tab away for two minutes and come back; once more within 15 s of switching it on | It is still on and no strip was shown. The same on High with *Auto-FPS guard* on: still High. |
| Beside a second window, watch the game without its focus | Grass, water and crowns move a little coarser; a fight on the screen goes on as ever. |
| Run through the woods on each preset, then stand still; turn round quickly | Grass, flowers and leaves come in softly and thin out toward the edge; no line on the ground, no piece that appears at a stroke. |
| "100% computer", then High, then Low; watch the instance count | It falls each time, to where it was. |

## S51. The slide, the landing strike, the guard and the duel (D-037, not yet run)

The valley has not changed: no new bake. `Lighting` > `Technology` = Future stays a setting made by hand. Alone unless a row says otherwise.

| Do | Expect |
|---|---|
| Run and press *C*, on the flat, up and down a slope, over a crest, against a wall | Down low at once, a burst, then slower and slower; about 22 studs; out into the run without a stop or a jerk. No flying off a crest, no sticking to the wall. |
| Slide and hold left or right; let go of the keys; hold on to a target (*T*) and slide sideways | It bends gently toward what you hold, and goes straight on with nothing held. |
| Out of a slide: jump, strike, guard, dash, an ability, *R* | Each at once, except *R*, which begins when the slide is over. A jump and a strike carry some of the speed. Never a slide's pose afterwards. |
| *C* again and again; with little stamina; in the air; while stunned, and in its last moment | Once a second or so; nothing without stamina; pressed just before landing or at the end of a stun it goes out then. |
| **Each class** slides, on High and on Low | Embers and the orange trail; short sparks to both sides; a strip of ice; two bands of light. All of it low and behind. |
| The Brawler dashes past the camera, on Low, High and "100% computer" | One orange ribbon that darkens to its end, a few thin streaks, a few sparks, strokes where the foot pushed off. No white flash, and never over the opponent. |
| **Two clients, one with 150 ms of simulated lag:** slide, both ways | The other sees one smooth glide. Note whether the lagging one is ever pulled back: it should not be. |
| Jump and click as you land; jump twice, the second near the top, and click as you land; click half a second late | A swing; the ground strike; a swing. A small ring at your feet says when it is open. |
| **Two clients:** strike the ground beside the other: standing, guarding, parrying, jumping, 15 studs away | Hit and pushed; most of it stopped; you are stunned; nothing; nothing. The wide ring ends where the reach does. |
| The same with 150 ms of simulated lag, ten times | It counts nearly every time you see the ring at your feet. Note how often it did not. |
| **Each class** strikes the ground; watch the camera near a wall and under a roof | Its own pose and mark on the ground. A short dip, never into the floor, a wall or the sky. |
| Guard and be struck, lightly and hard; go on until it breaks; each class, both clients | The shield is driven back and lit, the arms with it. From half the stamina it drifts apart, trembles and changes colour, then breaks. |
| Start a duel on each of the four rings; walk along the edge | A thin line of light where the floor ends, at the gaps too, and none across the floor. It goes when the duel does. |
| **Two clients:** go over the edge, by a run, a slide and a push; click on the way down and at the bottom | A flailing fall, a column of light where it began, *RING OUT*, the round is the other's. No strike, no damage, nothing left in the next round. |
| Lose the last round over the edge; *B*, recent duels; rejoin and look again | "Ring out", the opponent's name, both times. |
| At the end of a duel: both *REMATCH*; one *REMATCH* and the other *RETURN TO HUB*; nobody; one leaves the server | At once and clean; *NO REMATCH*; the same when the bar has run out; the same. |
| One presses *NEXT OPPONENT*, wanders off, and somebody steps on a pad; again, and press *STOP WAITING* | They meet; the line and the button go. |
| Five rematches in a row; watch the instance count and listen | Both the same after the fifth as after the second. |
| *FPS and ping* on: a duel, and the moment it ends | No worse than in the valley; what is far below comes back over a second or two, not at a stroke. |
| The ability bar, at 1280x720, on a wide screen and on a phone (emulator) | *Dash* and *Slide* side by side, nothing cut off or covered. |

## S52. Persons, marks on the ground and the valley (D-038, not yet run)

The baked valley has not changed: no new bake. `Lighting` > `Technology` = Future stays a setting made by hand, and the light rows below mean
nothing without it. Alone unless a row says otherwise.

| Do | Expect |
|---|---|
| **Each class**, in the wardrobe and in the valley, from the front, the side and close up | Its own hair, eyes, brows and clothes. The eyes sit on the face, not in it or before it, and blink now and then. No second face or hair of Roblox's own. |
| The same with three avatars that differ: a classic head, a modern one, one with a large hat | The same person each time. Note every head on which the eyes or the hair sit wrong. |
| Put on each look of the wardrobe, for each class | The armour lies over the clothes; nothing flickers or pokes through. |
| Stand, walk, run, stop, jump; watch hair, scarf, coat and cape | They hang, trail behind and settle. None goes through the back or stands off the body. |
| Take a light blow, a heavy one, a guarded one; be stunned for its whole length; Awaken; lose a duel | The body answers, each class in its own way. The face is hurt in a stun and a defeat, fierce in an attack and while Awakened (it has none for a victory). The reeling lasts as long as the stun and no longer. |
| First person, all the way in | No hair, lashes or brows before the camera. |
| Walk slowly, then run, **each class** | Two movements, and no jerk or sliding feet between them. |
| **Each class**, every ability, on High and on Low, on grass, on stone, on a slope | Flames that curl outward; lightning that forks; a broken star of ice; a drawn figure of light. No plain opening disc. It ends where the reach does. |
| Look at the ground after each | Charred, uneven patches; frost that melts from its edge; a fork that is gone in about three seconds; a sun. None is round (but for the sun), none floats or flickers. All gone after a while. |
| **Two clients or more:** abilities without a pause for a minute, on Low and on High | Never a carpet of marks. Watch the instance count: it stops rising. |
| Walk off the paths through each land on High and "100% computer" | Flowers in patches, ferns and mushrooms in the shade, now and then something somebody left. No grid, nothing in the air, in water or on a path. |
| Look for the scenes: benches, standing stones, lanterns, blades, a boat, bones | Each stands level on open ground, in nobody's way. It fades in and out softly. |
| Look up into the trees on High and "100% computer"; change the preset under them | Uneven crowns with sprigs, warm above and cool below. Never a bare tree after the change. |
| Look at the horizon from the shrine, the cliffs and the moor, then from another land | Ranges behind each other, paler with distance, in the colour of the air. No gap below them, no edge of the world, no wall. Note if the haze hides them all. |
| **Two clients:** one Awakens far away | The beam still stands out before the mountains. |
| Cross from land to land with Future on | The light changes softly. Shade has colour and is never black; nothing is washed out. |
| Stand at Mirrormere for a minute | Foam at the shore, long low crests going with the wind, a few glints. No line of them moves in step, none over dry land. |
| *FPS and ping* on, each preset, at the shrine and in Hollowroot, before and after this change | Note both numbers. *Low* should not have changed much. |

## S53. Introductions, the ice, and what answers (D-039, not yet run)

The baked valley has not changed: no new bake. `Lighting` > `Technology` = Future stays a setting made by hand. Alone unless a row says otherwise.

| Do | Expect |
|---|---|
| Walk into the Caldera, the moor and Mirrormere and stop | After about a second the camera comes round to your face, the fighter does something of their own, and you have the camera back within some three seconds. |
| Run through a land without stopping; stop in the next | Nothing while you run. Then once, and never again there with that class. |
| During one: press *W*, strike, jump, open the wardrobe | It ends at once and what you pressed happens. The camera eases back and is never stuck. |
| Stop beside a wall, under a roof, in the cavern, on a cliff's edge, on a steep slope | The camera goes through nothing, is never near the ground and never jumps. In a tight place it stays yours. |
| In first person; with reduced motion on | Only the gesture. |
| **Two clients:** stop in a new land with the other near; have the other hit you during one | None while they are near. The blow ends it at once. |
| As the Rime Warden walk from the shore onto Mirrormere, run, jump, jump twice, slide, stand | You stay on top, at the usual speed. Plates of ice under each step that crackle and melt; no splash and no wading sound. No step or jerk at the shore. |
| The same as any other class; as the Rime Warden from under water | You wade. Nobody is thrown up through the surface. |
| **Two clients, one with 150 ms of simulated lag:** the Rime Warden walks on the lake, the other watches, then hits them | The other sees them on the ice, with the plates. With the blow both see them drop into the water, and they fight there. |
| On the ice: be knocked out; change class; Awaken | The body sinks; you drop; you drop. Nothing is left on the lake. |
| **Each class** stands for half a minute in a land that suits it and in one that does not | The signs and the gesture of each, small and now and then. Volt: a spark to the nearest lantern, which flares. Dawn: a soft light in the dark. |
| Any of that in a fight | None of it. |
| Hit a straw dummy lightly, with a dash, with a landing from high up, Awakened | Four faces, and it is thrown further each time. |
| Hit a dummy of the training floor the same ways, and with the landing strike | The same faces. |
| Bow to a straw dummy, facing it | It bows back, and a title is announced, once. |
| Stand still in the middle of the standing stones on the moor for five seconds | Lights gather, a figure opens on the ground, *Stone Listener* is announced. It is in the wardrobe, and still there after rejoining. |
| Do the same with a second class; find four with one class | Each class finds its own. After the fourth the colour *Wanderlight* is announced and can be worn. |
| Look at the people at the shrine from near, walking and standing | Four kinds of people with legs that walk and faces. They look about and do small things. |
| Cast beside them; cast at their feet; **two clients:** one Awakens far away | They turn to see; they shy; they point at the light over the hills. |
| *FPS and ping* on, at the shrine with eight players or test clients | No worse than before. |

## S54. A thousand levels, gestures, rank and the wardrobe (D-040, not yet run)

The baked valley has not changed: no new bake. `Lighting` > `Technology` = Future stays a setting made by hand. `/lvl 1000` (Right Shift + 0),
`/lvl 100` and so on show the class being played at that level; the other classes keep theirs (D-043). Nothing previewed is saved. A previewed level stays
where it is whatever is earned: do the first three rows before using `/lvl`.

| Do | Expect |
|---|---|
| **With a save from before** (API access on): join | The same level on every class, the same looks, titles, shrines and treasures. `/xp 5000` twice and rejoin: it is kept. |
| A new class: `/xp 90` a few times | The bar fills smoothly to its end and begins again. The notice at the right names what opened and what comes next, and is readable over a bright field. |
| A new class: `/xp 57000`, then `/xp 500` (level 100). On from there `/xp 205000`, `/xp 500` (250); `/xp 401500`, `/xp 500` (500) | A larger notice with the new insignia, a line of gold running across it once. Nothing in the middle of the screen. |
| Press the gesture key and use each of the six; put others in from the wardrobe and use every emote once | Each reads as what it is called, stands on the ground and comes in and out softly. Sounds are quiet and on the beat. |
| During *Two-Step*, *Sit Down*, *Nap* and *Take a Seat*: walk, jump, strike, guard, dash, be hit | It ends in that moment and what you did happens. No sound comes after. Nobody ever slides about sitting. |
| **Two clients, one with 150 ms of simulated lag:** the same, watched | The other sees each gesture and sees it end when the body moves. |
| Look at yourself and at others at peace, from every side, at levels 1, 100, 250, 500, 750 and 1,000 | A small crest to the right of the shoulder, never over the body and never cut off. No rings, no outline. It is sharp near by and at 50 studs. |
| Hit somebody; begin a duel; Awaken; go into first person; turn *Name tags* off | The crest is gone within a quarter of a second, and comes back in peace. |
| A duel with an entrance and a victory chosen on both sides | Both enter in their own way before the bell, in the shot. The winner stands as chosen, even with a movement key held. The ribbon has their card, insignia and rank. |
| Choose each trail; slide and dash | It stays behind and below the body and never hides a fighter. *Medium* and *Low*: still fine, or not there. |
| Every hairstyle and accessory with a plain look, one with horns, one with a crown, one with a cloak | Nothing over the eyes and nothing cut through badly. Long hair swings. An accessory takes the place of what it would have cut. |
| Each idle; stand still for a few seconds, then move | It settles softly and is gone at the first step. *Weightless* floats a little above the ground. |
| Open the wardrobe on a desk, on a tablet and on a phone held both ways | Four categories and their shelves. The figure goes from pose to pose without a jump and stands on a disc of light. Dragging turns it, RESET SPIN brings it back. |
| Put something on | WORN, a sound, a turn on the heel and a flash of light. With reduced motion: no turn. |
| In *Emotes* choose the second place, put a gesture there that is already in the first | The two change places, in the wardrobe and in the row. |
| Practise at the training floor until each thing on the list is done; rejoin; change class | *Learned +150 XP* once each. Still ticked after rejoining, and not for another class. |
| Another player joins and respawns several times | Their name is over their head every time. |
| *FPS and ping* on, at the shrine with eight players or test clients at level 1,000 | No worse than before; better near them, without the rings. |


## S55. Lessons, Awakenings and the last sweep (D-041, not yet run)

The baked valley has not changed: no new bake. `Lighting` > `Technology` = Future stays a setting made by hand.

| Do | Expect |
|---|---|
| Join with a save that has never chosen a class; choose one; land | *NEW HERE?* once, after the landing. NOT NOW sends it away for good. Somebody with a save is not asked. |
| *PLAY WITH LESSONS* in the start menu; do all ten | Each drill is ticked when it is really done, never before. The tag leads to the training floor. The keys named are your own. |
| Lesson 5 and 6: record strikes on the dummy, then guard, parry and strike at the end of the stun | It can be done by somebody new within a few tries. If not, say which drill and why. |
| Pass one over; end them; settings > *Learn* > PRACTISE one, then START | Gone at once each time, and there again. A single lesson ends with itself. |
| Begin a duel in the middle of a lesson; fall off the edge | The sheet is away for the duel and the fall, and back afterwards where it was. |
| The same on a phone held both ways and on a tablet | The sheet covers no button and no fighter. It names the buttons on the screen. |
| Awaken as each class at level 1 and 1,000, in the open, on the stairs, against a wall and under a roof | Four different entrances. The body and an opponent 16 studs in front can always be seen. No sheet of light, no fog in front, the camera never in the ground. |
| Dawn Templar: look back at the sun. Volt Herald: look up | A drawn sun with sky between its lines; a bank of cloud, not balls. |
| **Two clients:** one Awakens, the other watches from 20, 150 and 400 studs | Seen where it happens, for all four classes, and its beam from far off. The watcher keeps their camera and their controls. The music is clean from beginning to end. |
| **Two clients:** a duel ended by a throw out of the ring; rejoin; then ten rematches quickly | The defeat is in *Recent duels* of both and still there after rejoining. No rematch hangs. |
| Enter a new land, find a shrine | The announcement is a small white sheet as wide as its words, readable over snow and in a cave, and below the lessons where both want the place. |
| Each preset: *Low*, *Medium*, *High*, *Ultra*, *100% computer* | Fights stay readable on every one. *100% computer* asks its questions first. |
| Click into another window for a minute, then back | About 25 frames a second meanwhile. The preset is not lowered for it. |
| Ten minutes of play with the Developer Console open (Memory) | *Instances* and *LuaHeap* level off after the first minutes. Scars, frost and marks on the ground are gone when you come back. |


## S56. After the purge (overhaul wave 1, D-042, not yet run)

Nothing should look, sound or play differently: this is a check that nothing living was cut. No new bake is needed. `Lighting` > `Technology` =
Future stays a setting made by hand.

| Do | Expect |
|---|---|
| Play; open the picker; play each of the four classes for a minute: four strikes, three abilities, slide, dash, guard, landing strike | As before. No red line in the Output of server or client. |
| Hit a dummy with each class's fourth strike and wait | It burns, twitches, freezes or is dazzled for 2 to 3 seconds and loses 3 to 6 health, then no more. |
| Awaken with each class at level 1 and 1,000 (`/lvl 1`, `/lvl 1000`, or Right Shift + 1 and + 0) | The whole show, for all four, and the way of moving that belongs to it. |
| As a Rime Warden, Awakened, cross in front of somebody | They are slowed for a while, then walk at their own pace again. |
| Parry a blow; let a guard break; be stunned | The attacker slides back low and staggers; the guard breaks with its sound; the stun sways. |
| Fight at full, half and nearly no health | The strikes grow heavier and more ragged. |
| Use *Ignite*, *Roar*, *Cheer* and *Flare* from the gesture row as an Inferno Brawler and as another class | They play, with their fire or their strokes. |
| `/class volt`, `/class rime`, `/class dawn`, `/class inferno`; `/class tidal` | The first four change the class. The last says it does not know that class. |
| Run the self-test: `CombatDebug:Invoke("selftest", "", { verbose = true })`, two players | Its expected numbers were changed by hand for the Brawler's kit: S9-1 (65 at the end), S11-3 (86.75 and 65), S12, S14-1. Report every line that is not a pass. |


## S57. Every class its own level (overhaul wave 2, D-043, not yet run)

No new bake is needed. `Lighting` > `Technology` = Future stays a setting made by hand. **PLAY in Studio no longer enters at level 1,000.** Use `/lvl 1000`
(Right Shift + 0) for that; it holds for the class being played and for no other.

| Do | Expect |
|---|---|
| New save, choose a class, PLAY | Level 1, 0%, the first rank of that class. |
| `/xp 60000`; change class; look at the sheet by the bars, the crest, the name over the head (second client) and the picker | The new class stands at level 1, 0% and its own first rank at once. The picker says *LV 1* on every class never played, and the old class's level on its card. |
| Change back | The first class is exactly where it was. |
| Watch both changes from a second client | No ring of light and no sound of a level gained when somebody only changes class. |
| Beat somebody, or `/xp 500`, as the new class | Only that class's bar moves. When it reaches a new level the ring is there. |
| **API access on:** give all four classes different XP, leave, rejoin, go through the four | Each has its own level again, and you come back as the class you left as. |
| **With a save from before classes** (one level): join, then try each class | The Inferno Brawler has the level. The other three are at 1. |
| `/lvl 1000` as one class, then change class; open the wardrobe for both | Everything is open for the first. The second is at its real level, and what the first may wear is locked for it. |


## S58. The shrine on its hill, and a larger valley (overhaul wave 3, D-044, not yet run)

**The valley must be baked again (version 7):** open a place made by `lune run build`, or in the development place run `World/Bake` in Edit mode and save. An
older bake is not used: the server builds the world anew and says so in the Output. `Lighting` > `Technology` = Future stays a setting made by hand.

| Do | Expect |
|---|---|
| Press PLAY; drop in; turn once round on the floor | One lands on a hilltop. Mountains and realms are to be seen on every side, over kerbs and past posts. No wall rises round the floor. |
| Walk to the outer kerb and look down | Three grassy benches with worn rock between them, and the valley floor far below. No terrain through the paving, no gap under a terrace, no water out of the moat. |
| Run down each of the four roads and back up, also with a slide and a dash | Stone stairs, two landings to a road, no snag on a step and no jump needed. The camera does not jerk from step to step. |
| Leap off the hill beside a road, from the top | One lands on a bench or slides to it; no place holds one fast. |
| Follow the trail round the foot of the hill; then a side road to each corner; then the ring road | Ground meets every road. No tree, lantern, wall or gate hangs in the air or stands in the way. The land between the realms is open, with low terraced hills. |
| Go into each of the twelve realms | Each is the place it was: doors open, stairs meet floors, water lies in its bed, wind pads throw to where they did. |
| Travel to the High Confluence and to Moonwatch Terrace | One stands on the outer terrace and looks out over the valley. |
| Compass, shrine list, chests, quiet places, *Skybreak Climb*, *Run to the Source* | All lead to where the thing is. |
| Be thrown over the edge of the world | Wind in the fall only below the ground, then the wipe, then the nearest shrine. No wind when one merely leaps off the hill. |
| Queue for a duel; ring the gong; watch the shrine's walkers and the birds | Pads, board, gong and walkers stand on the low terrace. Birds sit on two gates and on the pavilions. |
| Time from joining to PLAY, and frames a second at the kerb on *Medium* and *High*, against the version before | The land to write is an eighth larger: report both numbers. |


## S59. Landmarks up close (overhaul wave 4, D-045, not yet run)

**Bake the valley again (version 8).** `Lighting` > `Technology` = Future stays a setting made by hand. Best on *Ultra*, then the first rows once on *Low*.

| Do | Expect |
|---|---|
| Walk round the shrine's terraces | Walls with a foot, piers and framed fields. Nothing flickers where stones meet, near or from across the floor. |
| Stand before a watcher, then behind it, morning and evening light | A robed figure in a wide hat with both hands on a sword. No gap at shoulders, sash or hat. |
| Look at a pavilion from below and from the gable | Rafters under the eaves, posts that carry the roof, a boarded gable. No daylight between post and roof. |
| Visit a shrine not found yet | Three bronze arms round a dull crystal. It wakes and lights the arms. |
| The Forge Sanctum, the Forgotten Vault, the pagoda of Mirrormere, the Buried Court, the entrance of the colosseum | A foot, a cornice, and no blank wall as wide as the building. The seals still open, and doors are clear. |
| A duel over the caldera | The floor of fire is dark rock with glowing cracks, and does not wash out the picture. The other fighter is easy to see against it. |
| Look at pillars, floor and gates of the shrine | No mark looks like a cross. |
| Waterfalls | The white water looks like foam, not like plastic. |
| Frames a second in the middle of the shrine, against version 7 | No worse. |


## S60. Clothes that fit (overhaul wave 5, D-046, not yet run)

The valley has not changed since version 8: no new bake. `Lighting` > `Technology` = Future stays a setting made by hand. *High* or *Ultra*, two clients.

| Do | Expect |
|---|---|
| Open the picker and look at the four classes turning | Four outlines one can tell apart in black. Vest, jacket, robe, harness. |
| Play each class; turn the camera slowly round, close, standing still | No flicker on any edge. No cloth through cloth. The gap between arm and chest is there. |
| Run, sprint, slide, dash, double jump, strike all four, block, take a blow | Nothing trembles, lags behind its limb or stays in the air. Cloth trails behind a runner and falls again; each hem stays on its cloth. |
| The same, watching the other client | The same. |
| `/lvl 1000`; wear *Heart of the Volcano*, *The Last Thunder*, *Midwinter Sovereign* and *The Unsetting Sun*, each with three hairstyles and with fan, banners, wings and satchel | Armour lies over the clothes. No two surfaces fight. |
| Get knocked out, come back; change class; leave a duel | Dressed at once, limbs as slim as before, nothing left lying. |
| First person (V) | One's own sleeves, wrists and hands are in the right place. |
| Look down at the waist from the front | Plain cloth: nothing stands there yet. |
| Twelve fighters in one place, if there are enough people | Report frames a second against the version before. |


## S61. The rank round the waist (overhaul wave 6, D-047, not yet run)

No new bake. `Lighting` > `Technology` = Future stays a setting made by hand. Two clients for the third row.

| Do | Expect |
|---|---|
| A class at level 1, seen from the front | A plain band of raw linen with one knot over the left hip and two short ends. Nothing floats beside the shoulder. |
| `/lvl 15`, `/lvl 35`, `/lvl 50`, `/lvl 100`, `/lvl 250`, `/lvl 500`, `/lvl 750`, `/lvl 1000` | One bar more each time; then colour; a cord; seams; a clasp; one fine lit thread. The new sash is there at once, without a flicker of the old. |
| Watch both from the other client; change class there and back | Everybody wears the sash of the class they play, never the last one's. |
| The class picker | Each figure in the sash of its own level. |
| Run, stop, slide, dash, strike, fall, with level 1,000 | The ends swing with the body, stay before the skirts and never pass through them for longer than a moment. Bars and tassels stay on their ends. |
| Every set of armour of one class at level 1,000 | One thing round the waist. No flicker. |
| Win a duel | The pose and the shot of the victor as before; nothing pops up beside them. |


## S62. The walk (overhaul wave 7, D-048, not yet run)

No new bake. Watch from the side and from behind; a second client for the last rows.

| Do | Expect |
|---|---|
| Walk (W) and look at one foot | It lands on the heel, stays on its spot while the body goes over it, and leaves from the toes. |
| Each class: walk, then sprint | Four ways of going, as before, each with weight. The hips sink over the foot that carries. |
| Press and let go of W quickly, many times; run and turn at once | No joint snaps. The body comes to a stop from its last step. |
| With the view locked (or while blocking): backwards, left, right, on the diagonals | The feet go the way the body goes. Nobody walks backwards on a forward run. |
| Run in a circle | It leans into the turn; sash and coat swing out. |
| Run, then let go | The ends of the sash swing on and come to rest. |
| Double jump and land while running; then land standing | Running: the knees give and the legs go on. Standing: a short squat. |
| Strike, dash, slide, block and Awaken out of a run and back into it | Each takes over and gives back without a jump. |
| The same, watched from the other client, near and 100 studs away | The same. |
| Listen while walking and sprinting | Steps are heard when a foot comes down. |


## S63. The slide's momentum (overhaul wave 8, D-049, not yet run)

No new bake. Once alone, then once with a simulated delay of 100 ms or more (Studio > Network).

| Do | Expect |
|---|---|
| Slide from a stand, a walk and a sprint | Each a little farther than the last. Out of a sprint nothing brakes at the start. |
| *Q*, then *C* at once; and *C* in the last moment of the dash | It goes down into the slide at the dash's speed and wears off smoothly, about 30 studs. |
| Jump at a sprint and press *C* as the feet come down | It goes on at the sprint's speed. |
| Slide down the shrine's hill, then up it | Down: fast, and still fast at the foot. Up: short and slow. Neither ends early, also over the top. |
| Slide up a hill and jump | The jump is a jump. |
| Strike, guard, jump and dash out of a fast slide | At once, as before. |
| All of it with the delay | Nobody is pulled back. |
| Slide at a wall and off an edge | The wall stops it; off the edge the body falls, and nothing pushes it on after the slide. |


## S64. Home ground (overhaul wave 9, D-050, not yet run)

No new bake. Spend energy first, so that there is something to fill.

| Do | Expect |
|---|---|
| Hold *R* as the Brawler at the shrine, then in the Caldera | In the Caldera the bar fills half as fast again, HOME GROUND stands under it, pulses come quicker and the hum climbs sooner. |
| Each class in one of its homes, and in a land of nobody's | The same; elsewhere nothing is said. |
| Hold *R* on a border and let another player knock or throw you over it | The charge ends with a blow. Carried by a wind it goes on at the new pace; the bar does not jump. |
| Change class at home and charge again | The new class's pace, at once. |
| Hold and let go again and again, with a simulated delay of 100 ms | No bar jumps back. |
| Watch the Awakening bar while charging | It fills all the way along. |
| Charge in a duel | The same pace for both. |
| From a second client | The same pulses and the same hum. |


## S65. The first step into a land (overhaul wave 10, D-051, not yet run)

No new bake. A new session for each round: every land is shown once.

| Do | Expect |
|---|---|
| Press PLAY and let the first landing pass | The camera rises, goes out over the edge of the hill, shows the shrine from outside with the valley round it, and comes back behind you. |
| Run into the Caldera without letting go of *W* | The tour begins at once, without a jolt. The body runs out within half a second. *W*, still held, does not end it. |
| Each of the twelve lands, by its road and across country; and the cavern | The camera shows the land's sight, goes through nothing and never jumps. Light and music stay those of the land you are in. |
| Let a tour run out while holding *W* | The camera is back behind you and you run on. |
| End one early, in the middle and late: a key, the mouse, jump, a strike, a menu, the photo key; a stick and a finger on a phone | It eases back within a second, and you can act from the first frame. |
| Be hit during one | You have your camera back at once. |
| Leave and come back; die and come back | It does not come again. |
| Reduced motion; first person | The camera stays yours. |
| Two players together | Both see their own; neither keeps the other from it. |


## S66. Everybody at once (overhaul wave 11, D-052, not yet run)

With headphones, and the mixer window open. Several clients or dummies.

| Do | Expect |
|---|---|
| Strike, dash and slide as fast as you can | Each blow is heard; one hands over to the next without a click. No rattle. |
| Four fighters of four classes Awaken together | Yours is clear. One other at most beside it. |
| Six fighters hold *R* | Three hums at most, yours among them. It climbs with the charge and is gone at once when you let go, are hit or fall. |
| A fight far off while you strike | Your blows are never cut off by it. |
| Walk into a land | Wind and music step back for its greeting and come up again. |
| Let a tour run, and end one early | The class's voice comes with the face; ended early, it goes too. |
| Change class in the middle of a sound; die; go into the next round of a duel | Nothing of before is heard. |
| Run the pointer over a menu, press everything | One click at a time. |
| Stand still for a minute | Wind and music, and now and then the fighter. |
