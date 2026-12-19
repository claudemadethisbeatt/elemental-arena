# Studio test plan

Agents cannot run Roblox Studio. Every check here is run by a human, who reports the result (pass,
fail, notes) in the task or pull request. Results of runs are kept in the "Studio verification log" in
[TASKS.md](TASKS.md). **S7, S8 and S9 have not been run yet.**

| Kind | Who | Examples |
|---|---|---|
| Automated | CI and `lune run check` / `lune run build` | Format, lint, types, unit tests, Rojo build |
| Agent inspection | An agent reading code and docs | Reviews, architecture checks |
| Manual Studio | A human in Studio | S0-S3 |
| Multiplayer | A human, Studio local server with 2+ clients | S4, Phase 1 tests |
| Performance | A human, MicroProfiler / Developer Console | P1-P3 (Phase 8, sooner if something feels slow) |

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
   r:FireServer({ action = "Dash", seq = 1 })          -- valid
   r:FireServer({ action = "DealDamage", seq = 2 })    -- unknown action
   r:FireServer("Dash")                               -- not a table
   r:FireServer({ action = "Dash", seq = 0 / 0 })      -- NaN
   r:FireServer(setmetatable({ action = "Dash", seq = 3 }, {}))  -- metatable is stripped in transit
   ```
3. Switch **Current: Server**. Select `ReplicatedStorage.Remotes.ActionRequest`, Properties >
   Attributes. Expected: `Invalid = 3`, `Unhandled = 2` (valid requests, but Phase 0 has no handler),
   no `Accepted`, no `Throttled`, no errors in Output.
4. Back on the client, run `for i = 1, 50 do game.ReplicatedStorage.Remotes.ActionRequest:FireServer({ action = "Dash", seq = 10 + i }) end`.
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

Branch `go/input-system` (stacked on `go/combat-core`: it needs T1.1, whose own Studio check S7 may
not have run yet; a failure here that looks like a fighter problem is an S7 question). `Server/Actions`
is the `ActionRequest` handler: sequence gate, then the `LightAttack` executor. In Studio only, it
counts outcomes as attributes on `ReplicatedStorage.Remotes.ActionRequest`: `Executed` (the action
started), `Refused` (the fighter refused it: dead, wrong state, cooldown), `Stale` (the sequence gate
dropped it), `NoExecutor` (valid, but nothing implements that action yet). `Accepted` still counts
what passed the rate limit and the payload check, before the handler. Use a fresh **Play** for S8-1, S8-2
and S8-4; S8-3 continues the session of S8-2 without restarting. Paste each script whole.

**S8-1. Real input (Play).**

1. Context **Client**. Paste and run:
   ```lua
   local player = game.Players.LocalPlayer
   local t0, lastStart
   local function watch(c)
   	c:GetAttributeChangedSignal("CombatState"):Connect(function()
   		local state = c:GetAttribute("CombatState")
   		t0 = t0 or os.clock() -- the clock starts at the first Attacking
   		local gap = ""
   		if state == "Attacking" then
   			gap = lastStart and string.format("  (%.2fs after the previous Attacking)", os.clock() - lastStart) or ""
   			lastStart = os.clock()
   		end
   		print(string.format("state %-10s at +%.2fs%s", state, os.clock() - t0, gap))
   	end)
   end
   watch(player.Character)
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
5. Failure: any red text; a click that never starts an attack; `Attacking` twice in a row; an attack
   from a click on a panel; a timing off by more than 0.3 s.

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
   r:FireServer({ action = "Dash", seq = 1001 }) -- a new number; no Dash executor until T1.4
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
3. Why: both are `Dash` requests, which have no executor until T1.4; every request is new to the
   sequence gate because the numbers rise (1, 3, 11 to 60).

**S8-5. Not observable in Studio.** Removal of the sequence state when a player leaves (code review:
`Actions.start` connects `PlayerRemoving`). A gamepad binding (no gamepad binding is shipped).

## S9. Light combo and hit volumes (T1.3)

Branch `go/light-combo` (stacked on `go/input-system`, which is stacked on `go/combat-core`: a failure that
looks like a fighter or request problem is an S7 or S8 question). A **2-player local server** (Test >
Clients and Servers: 2 Players, Start); touch nothing in either client window. Every script is for the
**Server** context (the Test tab's Current: button) and is self-contained: paste it whole. Player 1 attacks,
player 2 is the target. `ServerStorage.CombatDebug` (Studio only) has the commands `light` (a LightAttack
request for a player, the same code path as a client's request after the sequence gate) and `stun`.
The numbers are the Temporary values in `Config/LightCombo`: stage 1 to 3 hit at 0.10, 0.10, 0.12 s after
their start for 6, 6, 7 damage; stage 4 hits at 0.16 s for 10 damage and stuns for 0.5 s. Times in the
tables are seconds after the first click; accept up to 0.15 s of difference. Run S9-1, S9-2, S9-3 and S9-4
in this order in one session (player 2 loses 65 health over the first three, so it does not die).

Optional, before any of them: `workspace:SetAttribute("ShowHitboxes", true)`. Red lines then show the
hit wedge for 0.3 s at every hit moment. They draw only; the results do not depend on them. Set it back
to `false` afterwards.

**S9-1. A full combo.**

1. Paste and run (about 6 s):
   ```lua
   local hook = game.ServerStorage.CombatDebug
   local a, b = game.Players:GetPlayers()[1], game.Players:GetPlayers()[2]
   local t0 = os.clock()
   local function log(what)
   	print(string.format("%-30s +%.2fs", what, os.clock() - t0))
   end
   local function watch(who, label)
   	who.Character:GetAttributeChangedSignal("CombatHealth"):Connect(function()
   		log(label .. " health " .. who.Character:GetAttribute("CombatHealth"))
   	end)
   	who.Character:GetAttributeChangedSignal("CombatState"):Connect(function()
   		log(label .. " state " .. who.Character:GetAttribute("CombatState"))
   	end)
   end
   watch(a, "A")
   watch(b, "B")
   b.Character:PivotTo(a.Character:GetPivot() * CFrame.new(0, 0, -4)) -- 4 studs in front of A
   task.wait(1)
   print("B starts at", b.Character:GetAttribute("CombatHealth"))
   t0 = os.clock()
   for i, gap in { 0, 0.32, 0.32, 0.32 } do
   	task.wait(gap)
   	log("click " .. i .. " -> " .. tostring(hook:Invoke("light", a.Name)))
   end
   task.wait(2.5)
   print("B ends at", b.Character:GetAttribute("CombatHealth"), b.Character:GetAttribute("CombatState"))
   print("S9-1 finished; check Output for red text")
   ```
2. Expected: first the line `B starts at 100`; all four clicks print `true`; B's
   health lines `94`, `88`, `81`, `71` at about +0.10, +0.43, +0.78 and +1.15 s, one per stage and never
   twice; `B state Stunned` together with the last one and `B state Idle` about 0.5 s later; A's state
   goes `Attacking` (+0.00), `Recovering`, `Attacking` and so on, ending `Recovering` then `Idle`; the
   last lines `B ends at 71 Idle` and the finished line. The stage of each hit follows the click, so the
   damage sequence 6, 6, 7, 10 is the proof.
3. Failure: any red text; a `false` click; a health step that is not 6, 6, 7, 10 in that order; two health
   lines for one click; B not stunned after the fourth; a hit more than 0.3 s from its time.

**S9-2. Held and refused requests.**

1. Wait 3 s after S9-1, then paste and run (about 6 s). The header is the same as in S9-1:
   ```lua
   local hook = game.ServerStorage.CombatDebug
   local a, b = game.Players:GetPlayers()[1], game.Players:GetPlayers()[2]
   local t0 = os.clock()
   local function log(what)
   	print(string.format("%-30s +%.2fs", what, os.clock() - t0))
   end
   b.Character:GetAttributeChangedSignal("CombatHealth"):Connect(function()
   	log("B health " .. b.Character:GetAttribute("CombatHealth"))
   end)
   b.Character:PivotTo(a.Character:GetPivot() * CFrame.new(0, 0, -4))
   task.wait(1)
   t0 = os.clock()
   log("click 1 " .. tostring(hook:Invoke("light", a.Name)))
   task.wait(0.10)
   log("click 2 (held) " .. tostring(hook:Invoke("light", a.Name)))
   task.wait(0.05)
   log("click 3 (second hold) " .. tostring(hook:Invoke("light", a.Name)))
   task.wait(2)
   print("--- too early to hold")
   t0 = os.clock()
   log("click 4 " .. tostring(hook:Invoke("light", a.Name)))
   task.wait(0.02)
   log("click 5 (too early) " .. tostring(hook:Invoke("light", a.Name)))
   task.wait(2)
   print("S9-2 finished; check Output for red text")
   ```
2. Expected: click 1 `true`, click 2 `true` (held: it started nothing yet), click 3 `false` (one slot
   only). B's health `94` at about +0.10 s (stage 1) and `88` at about +0.35 s (the held request started
   at the end of the swing, 0.25 s, and its hit landed 0.10 s later): exactly two hits. After the pause: click
   4 `true`, click 5 `false` (0.23 s before the swing ends is earlier than the 0.20 s buffer), and one more
   hit of 6, `82`.
3. Failure: a third hit in the first group; click 3 `true`; click 5 `true`; a health step other than 6;
   red text.

**S9-3. The hit volume.**

1. Wait 3 s after S9-2, then paste and run (about 20 s). Each case puts player 2 in a place relative to
   player 1 and sends one attack; each is stage 1 (6 damage), 1.2 s apart:
   ```lua
   local hook = game.ServerStorage.CombatDebug
   local a, b = game.Players:GetPlayers()[1], game.Players:GetPlayers()[2]
   local cases = {
   	{ "4 studs in front", CFrame.new(0, 0, -4), true },
   	{ "4 studs behind", CFrame.new(0, 0, 4), false },
   	{ "4 studs to the side", CFrame.new(4, 0, 0), false },
   	{ "6 studs in front (range 6.5)", CFrame.new(0, 0, -6), true },
   	{ "7 studs in front", CFrame.new(0, 0, -7), false },
   	{ "3 right, 4 ahead (37 degrees)", CFrame.new(3, 0, -4), true },
   	{ "5 right, 3 ahead (59 degrees)", CFrame.new(5, 0, -3), false },
   	{ "4 in front, 8 above", CFrame.new(0, 8, -4), false },
   }
   local failures = 0
   for _, case in cases do
   	b.Character:PivotTo(a.Character:GetPivot() * case[2])
   	local before = b.Character:GetAttribute("CombatHealth")
   	hook:Invoke("light", a.Name)
   	task.wait(0.5)
   	local lost = before - b.Character:GetAttribute("CombatHealth")
   	local ok = (lost == 6) == case[3] and (lost == 0 or lost == 6)
   	if not ok then
   		failures += 1
   	end
   	print(string.format("%-32s expected %-4s lost %d  %s", case[1], case[3] and "hit" or "miss", lost, ok and "ok" or "FAIL"))
   	task.wait(0.7)
   end
   print("S9-3 finished with " .. failures .. " failures; check Output for red text")
   ```
2. Expected: eight `ok` lines (hit, miss, miss, hit, miss, hit, miss, miss) and `0 failures`.
3. Failure: any `FAIL`; red text. A case that fails by a stud or so is a real finding: report the line.
   (Player 2's body can drift a little between the placement and the hit; if the 6 studs case alone
   fails, repeat it once before reporting.)

**S9-4. Interruptions and leaving.**

1. Wait 3 s after S9-3, then paste and run (about 20 s). A is stunned or killed, or leaves, around its swing:
   ```lua
   local hook = game.ServerStorage.CombatDebug
   local a, b = game.Players:GetPlayers()[1], game.Players:GetPlayers()[2]
   local function place()
   	b.Character:PivotTo(a.Character:GetPivot() * CFrame.new(0, 0, -4))
   	task.wait(0.5)
   end
   local function health()
   	return b.Character:GetAttribute("CombatHealth")
   end
   print("-- stunned before the hit moment")
   place()
   local before = health()
   hook:Invoke("light", a.Name)
   task.wait(0.05)
   print("stun", hook:Invoke("stun", a.Name, 1))
   task.wait(1.5)
   print("B lost", before - health(), "(expect 0)")
   print("-- stunned after stage 1's hit, with a request held")
   place()
   before = health()
   hook:Invoke("light", a.Name)
   task.wait(0.10)
   print("held", hook:Invoke("light", a.Name))
   task.wait(0.05)
   print("stun", hook:Invoke("stun", a.Name, 1))
   task.wait(2)
   print("B lost", before - health(), "(expect 6: stage 1 landed, the held request never started)")
   print("A state", a.Character:GetAttribute("CombatState"), "(expect Idle)")
   print("-- the target is dead")
   hook:Invoke("damage", b.Name, 500)
   hook:Invoke("light", a.Name)
   task.wait(1)
   print("B health", b.Character:GetAttribute("CombatHealth"), "(expect 0)")
   task.wait(7)
   print("-- the attacker dies before the hit moment")
   place()
   before = health()
   hook:Invoke("light", a.Name)
   task.wait(0.05)
   hook:Invoke("damage", a.Name, 500)
   task.wait(1)
   print("B lost", before - health(), "(expect 0)")
   task.wait(7)
   print("-- the attacker leaves before the hit moment")
   place()
   before = health()
   hook:Invoke("light", a.Name)
   task.wait(0.03)
   a:Kick("S9-4 leave test")
   task.wait(1.5)
   print("B lost", before - health(), "(expect 0)")
   print("S9-4 finished; check Output for red text")
   ```
2. Expected: the lines marked "expect" match; `stun true` twice; `held true`; no red text through the end.
   After the kick, player 1's window shows a disconnect message: that is the test.
   The "target is dead" part gives `damage` of 500 and then a quiet attack on a dead character:
   nothing to report but `B health 0` and no red text. Player 2 respawns by itself, which is why the script
   waits 7 s twice. If the placements after a respawn are off, the `B lost` line can read 0 for the wrong
   reason: repeat the script with a fresh server.
3. Failure: any `expect` mismatch, any red text.

**S9-5. Not observable in Studio.** That a timer is cancelled when a player leaves mid-swing (code
review of `remove` in `Server/Combat`; S9-4 only shows no error). Client prediction and animation: none
exist yet.

## Performance procedures (P1-P3)

Record numbers only from real measurements, with the date, device and player count.

- **P1 Frame time:** Studio > View > MicroProfiler (Ctrl+F6) during a 2-player fight; note frame time
  and the heaviest labels.
- **P2 Network:** Developer Console (F9) > Network / Stats during a fight: remote events per second.
- **P3 Memory and instances:** Developer Console > Memory; Explorer instance counts for effects before
  and after 2 minutes of fighting (they must return to baseline).
