# Character lifecycle technical debt (audit findings M2 and L2)

Status: tracking document and Studio procedures, written by the development agent (Claude Code) on 2026-12-19 for
Developer 1. It changes no production code and approves no correction. **Every Studio procedure in this document is
scripted, not run, static review only**: no human has run any of it in Studio, so nothing here is a Studio result.
The code was read at commit `694b53b` of `go/selftest` (no file under `src/` differed from it at the time of
writing). Line numbers refer to that commit and shift with later edits.

Sources: findings M2 and L2 of [COMBAT_AUDIT.md](COMBAT_AUDIT.md) (a read-only audit by Codex of commit `5dabea1`,
re-read by the development agent), the code itself, and the Studio results already recorded in
[TASKS.md](TASKS.md) and [STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md). The tracker for all five audit findings is
[AUDIT_REMEDIATION.md](AUDIT_REMEDIATION.md); this document holds the detail it points to for M2 and L2.

What Developer 1 decided in chat on 2026-12-19 (recorded as RD-3, RD-5, RD-6 and RD-9 in the tracker):

- **Decided by Developer 1:** M2 is tracked as character lifecycle technical debt. A Studio reproduction and regression
  procedure is prepared before any correction is implemented.
- **Decided by Developer 1:** L2 is tracked for a later lifecycle and performance remediation pass.
- **Decided by Developer 1:** production code does not change for these findings yet.
- **Decided by Developer 1:** nothing is authorized for merge or publication yet.

Everything else below is an agent proposal or an analysis. It uses these words. **Proposed**, **Provisional** and
**Recommended** mark a suggestion by an agent that no human has accepted. **Decided** is used only for what Developer 1
stated. For evidence, **developer-reported** means a human ran something in Studio and told us (the raw Output is not
always in the repository), **static review** means read from code or a document with nothing run, and **unverified**
means an engine behaviour that nobody has measured. Every unverified assumption has an identifier (E1 to E13, section
2.4) and the Studio measurement that would settle it.

## 1. Summary

| ID | Finding | Severity (audit) | Location | Reachable today? | Impact | Status |
|---|---|---|---|---|---|---|
| M2 | `character:Destroy()` can leave a stale combat entry. An entry is removed on `CharacterRemoving`, on `PlayerRemoving` or when the next character arrives, and `Destroy()` is reported not to fire `CharacterRemoving`. | Medium | `src/server/Combat.luau`: `remove`, `adopt`, `onCharacter`, `onPlayer`. `src/server/Movement.luau`: `finish`, `stop`. | Not through normal play. Only the Studio self-test destroys a character (`SelfTest/ComboChecks.luau` line 496, `SelfTest/DashChecks.luau` line 1113), plus any script that destroys a character during a Studio test. | A fighter bound to a model that is gone stays registered. It keeps its state, timers and published attributes, takes requests as executed, and is written to on every request. It is released at the next character, or when the player leaves. The worst cases (section 2.3) are unverified. | Tracked technical debt, no correction approved |
| L2 | A dead fighter that stays registered repeats the whole of `die` (combo interrupt, movement stop, publish, timer re-arm) on every entry point. | Low | `src/server/Combat.luau`: `die`, reached through `reconcile` and `sync`. | Yes, in normal play: every death, from the death until the engine's respawn removes the entry. | Wasted work only: 4 `SetAttribute` writes in `die`, 4 more in `settle`, and one timer re-arm per dead fighter for every request. It does not accumulate, and no wrong result was found. | Tracked technical debt, no correction approved |

The two findings can combine. A dead character that is destroyed (for example by a cleanup script) leaves a dead
fighter that repeats `die`. L2 is "bounded by the respawn time" only if the engine respawns a destroyed character, and
nobody has measured that (E8). If it does not, the repetition lasts until something calls `LoadCharacter` or the player
leaves.

What this document adds, all of it Proposed and none of it run:

- **LC-M2** (section 4): a read-only state check and a reproduction script for M2, with six starting cases, an optional
  second-player dash, a leave variant and one optional real click.
- **LC-R1** (section 5): a regression script for the normal respawn paths, to run after any correction.
- **LC-L2** (section 6): a counter-based reproduction for L2. It needs a temporary scratch copy of `Combat.luau`.
- A sketch of a correction for each finding, checked against `AGENTS.md` (section 7), and acceptance criteria and the
  human decisions that remain (section 8).

These identifiers are provisional. Where the procedures live in [STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md), and under
which S-numbers, is a human decision (section 8.3).

**Do not run any of these in the Studio session of S10-8c, S10-8d or S10-8e, or while their v2 recorders run.** The
scripts destroy and respawn characters, and a recorder logs every dash of every player. Each script refuses to start
if a claim of S10-8c, S10-8d, S10-8e, LC-M2 or LC-L2 is set on `workspace`. That check looks only at the five run
claims. It does not look at the recorders' own attributes (`S10_8ServerRecorder`, and `S10_8ClientRecorder`, which is
set in a client window), and the test plan says that a recorder that has timed out leaves its attribute behind, so the
check cannot tell whether a recorder is running. Use a fresh session as section 4.0 describes.

## 2. M2: what survives a character Destroy

### 2.1 How a combat entry lives

All of this is static review of `src/server/Combat.luau`. There is one entry per player, in `entries` (line 60). It
holds the player's Fighter and light-combo memory (`slot`), the character and its Humanoid by reference, the entry's
own connections, and the current dash direction.

| Event | Handler | Effect on the entry |
|---|---|---|
| The player joins | `onPlayer` (312-333) connects `CharacterAdded` and `CharacterRemoving`; a character that already exists is adopted through `task.spawn(onCharacter, ...)` | none yet |
| A character arrives | `onCharacter` (292-310) calls `remove(player)` first ("belt and braces", line 293), then `adopt` (266-290) if the Humanoid exists, otherwise waits for it with a `ChildAdded` listener kept in `waiting` | a new entry replaces any old one, with a new Fighter (line 273) |
| The Humanoid dies | the `Humanoid.Died` connection made in `adopt` (282-287), or `reconcile` (135-139) on any entry point | the Fighter is killed; the entry stays registered |
| `CharacterRemoving` fires | the connection in `onPlayer` (324-329) calls `remove` | the entry is removed |
| The player leaves | `onPlayerRemoving` (335-344) calls `remove` | the entry is removed |
| The character is destroyed and `CharacterRemoving` does not fire (E1) | nothing | the entry stays. This is M2. |

`remove` (111-123) ends the waiting listener, deletes the entry, disconnects its connections, calls
`Movement.stop(entry.character, false)` (line 121) and re-arms the timer (line 122).

### 2.2 What survives a Destroy that fires no `CharacterRemoving`

This is what the code keeps alive, by static review. The right-hand column says what a human could see in Studio. The
engine behaviours these rows rely on are listed in section 2.4.

| # | What | Where it lives | What happens to it | What can be observed |
|---|---|---|---|---|
| 1 | The entry | `entries[player]` | Nothing on the Destroy path ends it. It ends at the next `CharacterAdded` (line 293), at `PlayerRemoving`, or at `CharacterRemoving` if that ever fires. If no replacement character ever arrives and the player stays, it does not end. | `CombatDebug damage <player> 1` returns 1 instead of 0, and the published attributes on the old model keep changing (LC-M2 probes both). |
| 2 | The Fighter's clock | `entry.slot.fighter` | `sync` and the shared timer keep advancing it: a block times out, Recovering becomes Idle. Cooldowns live only in `Fighter.cooldownEnds`, so they vanish with the Fighter at the next `adopt`. None carries into the next life. | The published state on the old model moves through states (LC-M2 `blocking` case). The `cooldown` case checks that a dash works in the new life. |
| 3 | A swing in progress | `entry.slot.combo` | The hit moment still fires `resolveHit(ghost, event)` (178-233). The only guard is `rootOf` (151-157): with no root the hit is dropped. That needs E4. | S9-4 part 5 expects the victim's health to stay 100 and is recorded as passed (harness, developer-reported, MERGE_READINESS). It does not isolate the cause, and the test plan itself says S9-4 shows only that there is no error and no hit, not that `remove` ran. LC-M2 `light` case prints the root lookup after the Destroy. |
| 4 | The shared timer | `timer` (line 66), `rearm` (82-101) | `rearm` counts the ghost's due moments. Once nothing is due for it, it adds nothing. | Nothing directly. |
| 5 | Published attributes | `publish` (68-77), called from `settle` (254-259) and from `die` | Four `SetAttribute` calls on the destroyed model at every `settle`. No client can see a model that is gone, so this is cost. If the call raised on a destroyed instance, `settle` would stop at the ghost (E5). | LC-M2 writes a sentinel into the old model and sees whether the combat code overwrites it. A raise is printed. |
| 6 | A dash | `Movement.active[character]` (Movement line 63), the run's constraint, attachment, tween and two `task.delay` timers (Movement 168-171 and 259-262) | The run ends by its own deadline. `finish` (118-149) destroys the constraint and attachment and then returns at line 133, because `run.root` is no longer in `workspace`: no overshoot check. The next `remove` also calls `Movement.stop` (Combat line 121), which ends any leftover run. Whether `ease` and `finish` raise on destroyed instances is E9. | Red text in the Server Output after the Destroy (LC-M2 `dashing` case). The S10-4 part c line "no error in Output means the cleanup ran" is misleading: by code reading, what it observes is that the dash's own exit timer did not raise, not that `remove` ran (static review, unverified). |
| 7 | Requests | `Combat.lightAttack` (395), `blockStart` (410) and the other entry points | They find `entries[player]` and run against the ghost. `Actions` counts them `Executed` (`Actions.luau` line 61). The client sends requests whether or not it has a character (`init.client.luau` 46-51). A dash is refused at `rootOf` (Combat 451-452), but `sync` and `settle` still run. | The `ActionRequest` counters, with one real click (LC-M2 step 4.5). |
| 8 | The ghost as seen by other fighters | `resolveHit` target loop (191-203); `Movement.clearDistance` (88-92) | The ghost is a target if `rootOf` still finds a root (E4). `clearDistance` adds every `player.Character` to its raycast filter, and that may still be the destroyed model (E2, E12). | LC-M2 `OTHER_DASH` option: the second player dashes while the ghost exists. |
| 9 | Not affected | `Actions.luau` 16-17 and 63-65, `RateLimiter` | The sequence gate and the rate-limiter buckets are per player and survive a respawn on purpose. The Destroy changes neither. | none needed |

### 2.3 What this does and does not break

By static review, and assuming the engine behaves as section 2.4 says it probably does:

- No client can use the ghost to deal damage. A hit needs a root part on the attacker, and the ghost has none (E4). A
  client cannot set damage, health or a target in any case, which `COMBAT_AUDIT.md` section 1 records.
- The ghost can be driven. A request from the player runs against a fighter with no body, and is counted as
  executed. A block can be raised, a light attack started. Nothing visible results.
- If E8 holds, a player whose character was destroyed while alive is not respawned by the engine. A feature that
  destroys characters then has to load the next one itself, and the entry is released at that moment.

The worst cases, each unverified and each the first thing LC-M2 measures:

- **E5 raises.** If `SetAttribute` on a destroyed model raised, `publish` would raise inside `settle` and abort it for
  every entry after the ghost, and skip the final `rearm`. One stale entry would then break combat for everyone, with
  red text. S9-4 part 5 and S10-4 part c are recorded as passed (harness, developer-reported), and in both the shared
  timer wakes up with the ghost registered. The comment at `SelfTest/DashChecks.luau` lines 1106-1107 says the S10-4
  log checks fail if the cleanup raises. That is indirect support only: nobody looked for this specific error, and the
  repository holds no raw Output.
- **E12 raises.** If `Player.Character` keeps pointing at the destroyed model (E2) and a destroyed instance in
  `FilterDescendantsInstances` raised, every dash by anybody would raise at `Movement.clearDistance` line 93, which is
  outside the `pcall` at lines 99-106.
- **E4 is false.** If a destroyed model still returned its root, the ghost would stay a hit source and a hit target at
  its last position. The audit's statement "hits cannot land from it (no root)" depends on E4.

The ghost also holds a character and Humanoid reference. That is not a leak in the usual sense: the entry is replaced at
the next character.

### 2.4 Engine behaviours relied on

None of these is verified by anything run for this document. "Evidence today" says what exists. "Settled by" says which
Studio measurement would settle it.

| ID | Assumption | Relied on by | Evidence today | Settled by |
|---|---|---|---|---|
| E1 | `character:Destroy()` does not fire `Player.CharacterRemoving`. | The whole of M2. | Developer-reported: the first run of the self-test (TASKS T1.11, and the S9-4 note in the test plan). The raw Output is not in the repository. | The `event:` lines of every LC-M2 run: `CharacterRemoving` is listed if it fired. |
| E2 | After the Destroy, `Player.Character` becomes nil, or it keeps pointing at the destroyed model. | `Movement.clearDistance` lines 88-92; `onCharacter` line 305. | Unverified. | LC-M2 prints `victim.Character is ...` right after the Destroy. |
| E3 | Destroy neither fires `Humanoid.Died` nor changes `Humanoid.Health`. | The reading of the ghost as an alive fighter. | Unverified. | LC-M2 prints `Humanoid.Health` after the Destroy and the published state at the probe. |
| E4 | After the Destroy, `character:FindFirstChild("HumanoidRootPart")` returns nil. | "Hits cannot land from the ghost" (audit); `rootOf` (151-157), used for attacker and target. | Indirect: S9-4 part 5 expects the victim's health 100. It does not isolate the cause. | LC-M2 prints `FindFirstChild(HumanoidRootPart)` after the Destroy. |
| E5 | `SetAttribute` and `GetAttribute` on a destroyed instance do not raise. | `publish` called from `settle`. | Indirect only: S9-4 part 5 and S10-4 part c are recorded as passed (section 2.3). | LC-M2 writes the sentinel with `pcall`, and prints any raised CombatDebug call. |
| E6 | Reading `Humanoid.Health` of a destroyed Humanoid does not raise. | `reconcile` (136) and `resolveHit` (199). | Unverified. | LC-M2 reads it right after the Destroy; a raise ends the run with `stopped early`. |
| E7 | Destroy disconnects connections made on the destroyed instances, including `humanoid.Died`. | The ghost never receives `Died` again; `reconcile` polls `Health` instead. | Unverified. No procedure here measures it, and the consequence is bounded because `reconcile` polls on every entry point. | Not planned. |
| E8 | The engine does not respawn a player whose character was destroyed while alive. Open: whether it respawns one destroyed while dead. | The comment in `SelfTest/Fixture.luau` 131-136 (a developer statement); the length of L2's repetition. | The comment, and S9-4's note that the script respawns players itself. Developer-reported, indirect: TASKS T1.11 records that in the second rerun (`a6fd4f5`) every test after S9-4 was inconclusive because settle waited for a character that S9-4 had destroyed. It covers a living character destroyed by the harness. It does not cover a dead one, and nobody has timed it. | The `engine respawned` or `did not respawn` line of LC-M2, in the `idle` case, in the `dead` case, and once with `ENGINE_WAIT = 30`. |
| E9 | Destroying the character destroys the dash constraint and attachment with it, and the later `ease` (a `TweenService` tween on the constraint), the assignment to `VectorVelocity`, and the second `Destroy()` in `finish` do not raise. | "A Destroy mid-dash cleans up through the dash's own timers." | Indirect: S10-4 part c is recorded as passed (harness, developer-reported), and the comment at `SelfTest/DashChecks.luau` 1106-1107 says its log checks fail if the cleanup raises. Not isolated. | LC-M2 `dashing` case: any red text in the Server Output after the Destroy. |
| E10 | `Player:LoadCharacter()` fires `CharacterRemoving` for the old character, and so does the engine's own respawn after a death. | The statement that normal paths release the entry. | The architecture says the entry is dropped on `CharacterRemoving`. S7 (death, respawn, leave) is recorded as developer-reported passed on `go/combat-core` at `3621461`, but it does not isolate E10: `onCharacter` removes the old entry at the next `CharacterAdded` anyway, so S7 passes either way. | The `event:` line of LC-R1, for both of its modes. |
| E11 | The respawn delay is the engine default of 5 s and this place does not change it. It is a Studio-owned setting, not in the repository. | The length of L2's repetition; the waits in the scripts. | Unverified for this place. D-019 says it stays at the Roblox default. | LC-R1 prints the time until the new character. |
| E12 | A destroyed instance in `RaycastParams.FilterDescendantsInstances` does not raise. | `Movement.clearDistance` when E2 says `Player.Character` keeps the destroyed model. | Unverified. | LC-M2 `OTHER_DASH` option. |
| E13 | (a) `Destroying` fires while the character is still parented, and `AncestryChanged` fires after it is unparented. Section 7.1 also relies on three further claims: (b) `Destroying` fires for `Destroy()` and for the destruction of an ancestor, (c) it does not fire for `Parent = nil` on a character that is kept alive, and (d) `AncestryChanged` also fires when a character is moved to storage and moved back. | The choice of signal in section 7.1. | Unverified. Claims (b) to (d) come from reading the engine documentation only. | For (a) and the `Destroy()` part of (b): the `model.Parent is ...` text of each `event:` line in LC-M2. For (c): the same `event:` lines from one run with the `character.Parent = nil` variant of section 4.3, which is a one-line change and not scripted. For (d): the same lines from one run that moves the character to storage and back, which is not scripted either. No run here covers the destruction of an ancestor. |

### 2.5 Evidence so far, and by whom

- **Developer-reported:** a character `Destroy()` does not fire `CharacterRemoving` (E1), from one self-test run
  recorded in TASKS T1.11. S7 (death, respawn, leave) passed on `go/combat-core`. The reported S9-4 and S10-4 runs
  expect no red text after a Destroy.
- **Static review (this document, the audit):** everything in sections 2.1 to 2.3, and the call paths in section 3.
- **Not verified by anyone:** E2 to E7 and E9 to E13, and every procedure in this document. E8 has the indirect
  developer report above.
- **Independent review of this document:** none yet. `AGENTS.md` asks for an independent review of any change.

## 3. L2: a dead fighter repeating `die` and `rearm`

### 3.1 The call path

All static review.

1. An entry point runs `sync`. These are `Combat.damage` (348), `stun` (361), `startAction` (378), `lightAttack` (395),
   `blockStart` (410), `blockEnd` (424) and `dash` (441), which each call `sync(now)`, then `refresh` (261-264) from the
   timer, and `adopt` (line 269). The debug commands go through the same functions.
2. `sync` (237-251) loops over every entry and calls `reconcile(entry)` (line 241).
3. `reconcile` (135-139) calls `die(entry)` when `entry.humanoid.Health <= 0`.
4. `die` (125-131) does five things, every time. `Fighter.kill` returns false at once for a dead fighter
   (`Fighter.luau` 196-199). `LightCombo.interrupt` sets three fields (187-191). `Movement.stop` returns after one
   table lookup when there is no run (Movement 267-271). `publish` makes four `SetAttribute` calls (68-77). `rearm`
   cancels the timer, loops over every entry, and creates a new `task.delay` if anything is due (82-101).
5. After `sync`, `settle` (254-259) publishes every entry again and calls `rearm` once more.

A dead fighter has no `stateEndsAt` (`Fighter.kill` clears it, `Fighter.luau` 202), and `interrupt` clears `hitAt` and
`holdUntil`, so `LightCombo.nextEventAt` (194-204) gives nothing for it. It arms no timer. **The repetition is driven by
other entry points, not by a loop of its own.**

### 3.2 How often

With D dead registered fighters among N entries, each entry point costs D times (4 `SetAttribute` calls plus one `rearm`
loop over N entries) from `die`, on top of the N times 4 writes and one loop that `settle` does for the finding L1.

Example figure, derived from the code and from the rate limit in `Contract.luau` (20 per second sustained, burst 10, per
player), **not measured**: 12 players, 3 of them dead and registered, the other 9 each sending 20 requests per second.
That is 180 entry points per second, so 540 `die` calls per second, 2,160 `SetAttribute` calls and 540 `rearm` loops of
12 entries. The dead players' own requests add more, because the client sends without a character and the pipeline lets
them reach `sync` (`Combat.lightAttack`, `blockStart` and `blockEnd` call it as soon as the entry exists). With all 12
players sending at the limit, including the 3 dead ones, it would be 240 entry points per second, 720 `die` calls,
2,880 `SetAttribute` calls and 720 `rearm` loops, and the burst of 10 can briefly exceed even that. Real input is far
below the limit. Whether unchanged attribute values are replicated is not measured
here either (the audit says they are not; that is a measurement for L1).

### 3.3 What is observable

Nothing changes that a human can see. States and health stay the same, no error appears, and Studio's Explorer cannot
show a Lua table or a thread. The repetition can only be counted from inside `die`, which needs temporary
instrumentation in a scratch copy of the code (section 6).

### 3.4 How long it lasts

It lasts as long as the dead fighter stays registered. On the normal path that is from the death until the engine's
respawn fires `CharacterRemoving` (E10) at the respawn time (E11). Combined with M2 it lasts as long as it takes for a
replacement character to arrive (E8, section 1).

## 4. LC-M2: reproducing M2 in Studio

**Scripted, not run, static review only.** The scripts compile and lint, and they ran against a stand-in that is not the
engine (section 9). They have never run in Studio, and a Studio run can show behaviour that none of this predicted.

### 4.0 Before you start

1. **Use a fresh Studio session.** Do not use the session of S10-8c, S10-8d or S10-8e, and do not run recorders. The
   scripts destroy and respawn a character.
2. Press Test > Stop if a session is open. Rojo must be serving this checkout (its terminal shows
   `Rojo server listening`, port 34872) and the Rojo plugin must show connected in the Edit window. No code changes
   are needed for LC-M2.
3. Test > Clients and Servers. Choose **2 Players** (recommended) and **Start**. One player is enough for the core
   reproduction, but `OTHER_DASH` and `LEAVE` need two. Wait until both windows have loaded and the Server Output
   shows no red lines.
4. Run every command in the **Server window**, in its Command Bar (View > Command Bar if it is hidden). Paste one
   script at a time and press Enter. Press nothing in a client window during a run, except the one click in 4.5.
5. After the `cleaned up` line of any run, wait 10 s before the next action.
6. The victim is the **last** player in the session (Player2 with two players), and the second player is Player1. Both
   must be on open ground, with about 15 studs clear in front, for the dash cases. If a wall blocks the dash, the case
   reports that it was not set up and decides nothing.

### 4.1 Step 1: the state check

Read-only. It prints and changes nothing.

```lua
-- M2 state check (Server context). Read-only: it prints and changes nothing.
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local list = Players:GetPlayers()
print(string.format("[M2 check] players %d, CombatDebug hook %s", #list, tostring(ServerStorage:FindFirstChild("CombatDebug") ~= nil)))
for index, player in list do
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	print(string.format("[M2 check] player %d %s: character %s, health %s, combat state %s, combat health %s, root anchored %s",
		index, player.Name, tostring(character ~= nil),
		if humanoid then string.format("%.0f", humanoid.Health) else "n/a",
		tostring(if character then character:GetAttribute("CombatState") else nil),
		tostring(if character then character:GetAttribute("CombatHealth") else nil),
		tostring(if root then root.Anchored else "n/a")))
end
local function attribute(name)
	local value = workspace:GetAttribute(name)
	return if value == nil then "none" else tostring(value)
end
print(string.format("[M2 check] claims: M2Run %s, L2Run %s, S10_8cRun %s, S10_8dRun %s, S10_8eRun %s",
	attribute("M2Run"), attribute("L2Run"), attribute("S10_8cRun"), attribute("S10_8dRun"), attribute("S10_8eRun")))
```

Good state: `players 2` (or 1), `CombatDebug hook true`, every player with `character true`, health 100, `combat state
Idle`, `combat health 100` and `root anchored false`, and every claim `none`. If anything else shows, do the clean
restart (4.7) and check again.

### 4.2 Step 2: the reproduction script

Set `CASE` in the constants at the top (and `LEAVE`, `OTHER_DASH` or `ENGINE_WAIT` where 4.3 says so) before pasting.
The cases are in 4.3. Paste it in the Server window.

```lua
-- M2: Destroy() on a character, then what the combat code still holds (Server context).
-- Destroys the character of the LAST player in the session and respawns it. Do not run it in the session of
-- S10-8c, S10-8d or S10-8e: it destroys a character and would contaminate their recorders.
-- Procedure and how to read the result: docs/CHARACTER_LIFECYCLE_DEBT.md, section 4.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local CASE = "idle" -- idle | blocking | dashing | cooldown | dead | light
local LEAVE = false -- true: kick the victim after the Destroy instead of respawning it (destructive; needs 2 players)
local OTHER_DASH = false -- true: the second player also dashes before the Destroy (control) and while the ghost exists (needs 2 players)
local ENGINE_WAIT = 7 -- seconds to see whether the engine respawns the player by itself (its default respawn time is 5 s); use 30 for run 8 of section 4.3
local SENTINEL = "M2-sentinel"
local EXPECTED_STATE = { idle = "Idle", blocking = "Blocking", dashing = "Dashing", cooldown = "Idle", dead = "Dead", light = "Attacking" }

local run = tostring(os.clock())
local function refuse(why) print("[M2] refused: " .. why) end
local function say(text) print("[M2] " .. text) end
if not EXPECTED_STATE[CASE] then return refuse("unknown CASE " .. tostring(CASE)) end

-- Preflight. Nothing is claimed or changed until it has passed.
local hook = ServerStorage:FindFirstChild("CombatDebug")
if not hook then return refuse("ServerStorage.CombatDebug does not exist: not a Studio server, or the server did not start") end
local players = Players:GetPlayers()
local victim = players[#players]
local other = if #players >= 2 then players[1] else nil
if not victim then return refuse("no player in the session") end
if LEAVE and not other then return refuse("LEAVE needs two players: the player who is kicked must not be the only one") end
if OTHER_DASH and not other then return refuse("OTHER_DASH needs two players") end
for _, name in { "M2Run", "L2Run", "S10_8cRun", "S10_8dRun", "S10_8eRun" } do
	if workspace:GetAttribute(name) ~= nil then
		return refuse(name .. " is set: a run is going, or a dead run left its claim (clear it only if you are sure)")
	end
end
local character = victim.Character
local root = character and character:FindFirstChild("HumanoidRootPart")
local humanoid = character and character:FindFirstChildOfClass("Humanoid")
if not (character and root and humanoid) then return refuse("the victim has no complete character") end
if humanoid.Health <= 0 or character:GetAttribute("CombatHealth") == nil then
	return refuse("the victim is dead or has no published combat state")
end
if character:GetAttribute("CombatState") ~= "Idle" then
	return refuse("the victim's combat state is " .. tostring(character:GetAttribute("CombatState")) .. ", not Idle; wait and run again")
end
if (CASE == "dashing" or CASE == "cooldown") and root.Anchored then
	return refuse("the victim's root is anchored, so a dash cannot be driven")
end
if other then
	local otherCharacter = other.Character
	if not (otherCharacter and otherCharacter:GetAttribute("CombatHealth") ~= nil and otherCharacter:GetAttribute("CombatState") == "Idle") then
		return refuse("the second player has no living character with a published Idle combat state")
	end
	local otherRoot = otherCharacter:FindFirstChild("HumanoidRootPart")
	if OTHER_DASH and not (otherRoot and not otherRoot.Anchored) then
		return refuse("OTHER_DASH: the second player's root is missing or anchored, so a dash cannot be driven")
	end
end

-- Claim. There is no yield between the checks above and this line, so two pastes cannot both win.
workspace:SetAttribute("M2Run", run)
local function current() return workspace:GetAttribute("M2Run") == run end
local function pause(seconds)
	local untilTime = os.clock() + seconds
	repeat
		if not current() then error("stopped by the stop command", 0) end
		task.wait(0.1)
	until os.clock() >= untilTime
end

local connections, events = {}, {}
local t0 -- when Destroy was called
local function describe(model)
	if model == nil then return "nil" end
	return if model == character then "the old model" else "another model"
end
local function note(name)
	table.insert(events, string.format("%s at %+.2f s, victim.Character is %s, model.Parent is %s", name, if t0 then os.clock() - t0 else 0, describe(victim.Character), tostring(character.Parent)))
end
-- A CombatDebug call that raises is itself an observation: it is printed, never hidden.
local function invoke(...)
	local ok, result = pcall(hook.Invoke, hook, ...)
	if not ok then say("the CombatDebug call raised: " .. tostring(result)) end
	return ok, result
end
local function otherView()
	local c = other and other.Character
	return if c then string.format("%s/%s", tostring(c:GetAttribute("CombatState")), tostring(c:GetAttribute("CombatHealth"))) else "none"
end
-- One observation of the combat entry. Write a sentinel into the published state of the OLD character, make the combat
-- code run an entry point that changes nothing (damage 0), and see whether it published over the sentinel. Returns
-- true (still registered), false (released) or nil (could not be observed).
local function probe(label, driver)
	local wrote, writeError = pcall(function() character:SetAttribute("CombatState", SENTINEL) end)
	if not wrote then
		say(label .. ": the sentinel could not be written: " .. tostring(writeError))
		return nil
	end
	local called, poke = invoke("damage", driver.Name, 0)
	local state = character:GetAttribute("CombatState")
	if not called or type(poke) ~= "number" then
		say(string.format("%s: the poke via %s did not run (returned %s)", label, driver.Name, tostring(poke)))
		return nil
	end
	local registered = state ~= SENTINEL
	say(string.format("%s: poke via %s returned %s; published state on the old model is %s, so the entry is %s; second player %s",
		label, driver.Name, tostring(poke), tostring(state), if registered then "STILL REGISTERED" else "released", otherView()))
	return registered
end

-- The request counters the pipeline keeps in Studio: a real request from the victim's window shows up here.
local remotes = ReplicatedStorage:FindFirstChild("Remotes")
local remote = remotes and remotes:FindFirstChild("ActionRequest")
local function requestCounts()
	if not remote then return "no ActionRequest remote" end
	return string.format("Executed %d, Refused %d, Stale %d", remote:GetAttribute("Executed") or 0, remote:GetAttribute("Refused") or 0, remote:GetAttribute("Stale") or 0)
end

local verdict, why = "INCONCLUSIVE", "the script stopped before it could decide"
local ok, err = pcall(function()
	table.insert(connections, victim.CharacterRemoving:Connect(function() note("CharacterRemoving") end))
	table.insert(connections, character.Destroying:Connect(function() note("Destroying") end))
	table.insert(connections, character.AncestryChanged:Connect(function() note("AncestryChanged") end))
	say(string.format("case %s, victim %s, second player %s, LEAVE %s", CASE, victim.Name, if other then other.Name else "none", tostring(LEAVE)))

	-- The control for OTHER_DASH comes first, because it takes 1.6 s and the case must not wear off meanwhile.
	local control
	if OTHER_DASH and other then
		local _, controlled = invoke("dash", other.Name, { dx = 0, dz = -1 })
		control = controlled
		say("control: the second player's dash before the Destroy returned " .. tostring(controlled) .. " (expect true)")
		pause(1.6) -- the dash lasts 0.25 s and its cooldown is 1.2 s
	end

	-- Put the victim into the state of the case.
	local velocity, startedAt
	if CASE == "blocking" then
		invoke("block", victim.Name)
	elseif CASE == "dashing" or CASE == "cooldown" then
		invoke("dash", victim.Name, { dx = 0, dz = -1 })
		velocity = root:FindFirstChild("DashVelocity")
		pause(if CASE == "dashing" then 0.1 else 0.7)
	elseif CASE == "dead" then
		invoke("damage", victim.Name, 500)
		pause(0.2)
	elseif CASE == "light" then
		startedAt = os.clock()
		invoke("light", victim.Name)
		task.wait(0.03)
	end
	local before = character:GetAttribute("CombatState")
	say(string.format("before the Destroy: state %s (expected %s), health %s, dash constraint %s, second player %s",
		tostring(before), EXPECTED_STATE[CASE], tostring(character:GetAttribute("CombatHealth")), tostring(velocity ~= nil), otherView()))
	if before ~= EXPECTED_STATE[CASE] then
		why = "the case was not set up: the state before the Destroy was " .. tostring(before)
		return
	end
	if startedAt and os.clock() - startedAt >= 0.10 then
		why = string.format("the hit moment (+0.10 s) had passed before the Destroy (+%.2f s): run it again", os.clock() - startedAt)
		return
	end

	local countsBefore = requestCounts()
	t0 = os.clock()
	character:Destroy()
	say(string.format("right after Destroy: victim.Character is %s, model.Parent %s, FindFirstChild(HumanoidRootPart) %s, old root.Parent %s, Humanoid.Health %.0f",
		describe(victim.Character), tostring(character.Parent), tostring(character:FindFirstChild("HumanoidRootPart")), tostring(root.Parent), humanoid.Health))
	if velocity then say("the dash constraint after the Destroy: Parent " .. tostring(velocity.Parent)) end

	pause(0.5)
	local driver = other or victim
	local stale = probe("0.5 s after the Destroy", driver)
	local damaged
	if CASE ~= "dead" then
		local called, applied = invoke("damage", victim.Name, 1)
		damaged = called and type(applied) == "number" and applied > 0
		say(string.format("damage 1 on %s returned %s (1: a living entry took it; 0: no entry); health published on the old model: %s",
			victim.Name, tostring(applied), tostring(character:GetAttribute("CombatHealth"))))
	end
	if OTHER_DASH and other then
		local called, dashed = invoke("dash", other.Name, { dx = 0, dz = -1 })
		say(string.format("extra: the second player's dash while the ghost exists: call %s, returned %s (the control returned %s)", tostring(called), tostring(dashed), tostring(control)))
	end
	if stale == nil then
		why = "the entry could not be observed by the sentinel (see the lines above; an error from Combat.luau raised by a CombatDebug call would mean the entry is registered and publishing to the destroyed model fails)"
	elseif damaged ~= nil and damaged ~= stale then
		why = "the two observations disagree (sentinel: " .. tostring(stale) .. ", damage: " .. tostring(damaged) .. "); report the lines above"
	elseif stale then
		verdict, why = "BUG REPRODUCED", "the destroyed character's combat entry is still registered"
	else
		verdict, why = "BUG NOT REPRODUCED", "the entry was released after the Destroy"
	end

	if LEAVE then
		victim:Kick("M2 leave test")
		local kickedAt = os.clock()
		while victim.Parent == Players and os.clock() - kickedAt < 5 do
			pause(0.1)
		end
		if victim.Parent == Players then
			verdict, why = "INCONCLUSIVE", "the victim was not removed within 5 s of the kick"
			return
		end
		say(string.format("the victim was removed %.2f s after the kick", os.clock() - kickedAt))
		pause(0.3)
		local afterLeave = probe("after the player left", other)
		say("result detail: the entry " .. (if afterLeave == nil then "could not be observed" elseif afterLeave then "SURVIVED the player leaving" else "was released when the player left"))
		return
	end

	-- Does the engine bring the player back by itself? A bounded wait. A real request can be sent meanwhile (section 4.5).
	say(string.format("watching for the engine's respawn for %d s; optional: click once in %s's client window now", ENGINE_WAIT, victim.Name))
	local engineAt
	local limit = os.clock() + ENGINE_WAIT
	while os.clock() < limit and not engineAt do
		local c = victim.Character
		if c ~= nil and c ~= character and c.Parent ~= nil then
			engineAt = os.clock() - t0
		else
			pause(0.25)
		end
	end
	say(string.format("ActionRequest counters: before the Destroy %s; after the wait %s", countsBefore, requestCounts()))
	if engineAt then
		say(string.format("the engine respawned the player by itself %.2f s after the Destroy", engineAt))
	else
		say(string.format("the engine did not respawn the player within %d s; victim.Character is %s", ENGINE_WAIT, describe(victim.Character)))
		probe(string.format("%d s after the Destroy", ENGINE_WAIT), driver)
		say("calling victim:LoadCharacter()")
		local loaded, loadError = pcall(function() victim:LoadCharacter() end)
		if not loaded then say("LoadCharacter failed: " .. tostring(loadError)) end
	end

	-- The next life. Bounded wait for a new character whose combat state is published.
	local fresh
	limit = os.clock() + 10
	while not fresh and os.clock() < limit do
		pause(0.1)
		local c = victim.Character
		if c ~= nil and c ~= character and c:GetAttribute("CombatHealth") ~= nil then fresh = c end
	end
	if not fresh then
		say("no new character with a published combat state within 10 s")
		return
	end
	say(string.format("new life: state %s, health %s of %s", tostring(fresh:GetAttribute("CombatState")), tostring(fresh:GetAttribute("CombatHealth")), tostring(fresh:GetAttribute("CombatMaxHealth"))))
	probe("after the next character arrived", other or victim)
	local _, raised = invoke("block", victim.Name)
	local _, lowered = invoke("unblock", victim.Name)
	say(string.format("new life: block %s, unblock %s (expect true, true: the replacement entry works)", tostring(raised), tostring(lowered)))
	if CASE == "cooldown" then
		pause(1)
		local _, dashed = invoke("dash", victim.Name, { dx = 0, dz = -1 })
		say(string.format("new life: dash %s (expect true: no cooldown is carried into the new life)", tostring(dashed)))
	end
end)
if not ok then say("stopped early: " .. tostring(err)) end

for _, connection in connections do connection:Disconnect() end
for _, line in events do say("event: " .. line) end
if #events == 0 then say("event: none of CharacterRemoving, Destroying or AncestryChanged fired") end
say(string.format("RESULT: %s: %s", verdict, why))

-- Cleanup, whatever happened above: leave the victim with a living character (a kicked victim is gone).
if victim.Parent == Players then
	local c = victim.Character
	if c == nil or c.Parent == nil then
		pcall(function() victim:LoadCharacter() end)
	end
end
if current() then workspace:SetAttribute("M2Run", nil) end
say("cleaned up; wait 10 s before the next run or any other action")
```

What the script does, in order. It checks the preflight and refuses, changing nothing, if anything is off. It sets the
claim `workspace:SetAttribute("M2Run", ...)`. It puts the victim into the state of the case, and prints the state. It
calls `character:Destroy()` on the victim's character. It prints what the engine did to `Player.Character`, to the
model and to the root. After 0.5 s it **probes** the combat entry: it writes the sentinel text `M2-sentinel` into the
old model's `CombatState` attribute, makes the combat code run an entry point that changes nothing (`damage` of amount
0, through the second player when there is one), and reads the attribute back. If the combat code publishes over the
sentinel, the entry is still registered. The poke is state-neutral: `Combat.damage` returns at once when the player
has no entry (Combat lines 349-352), and otherwise syncs, removes nothing and publishes every entry (lines 353-357).
It goes through the second player so that it still runs when the victim's entry is gone. A second, independent
observation is `damage 1` on the victim: it returns 1 if a living entry took it and 0 if there is no entry. Then it
watches for `ENGINE_WAIT` s whether the engine respawns the victim, calls `LoadCharacter` if it did not, and checks
that the new life works (`block` and `unblock` both true, and in the `cooldown` case a dash). It always runs its
cleanup: it disconnects its listeners, respawns the victim if it has no character, and clears the claim.

### 4.3 The cases

Run them in this order, one at a time, and run the state check of 4.1 before each.

| Run | Setting | What it adds | About |
|---|---|---|---|
| 1 | `CASE = "idle"` | The baseline. Measures E1 to E8 and E13. | 20 s |
| 2 | `CASE = "dashing"` | The Destroy lands 0.1 s into a dash. Watch for red text (E9). | 20 s |
| 3 | `CASE = "light"` | The Destroy lands 0.03 s into a light attack, before its hit moment (+0.10 s). The script reports `run it again` if it was late. | 20 s |
| 4 | `CASE = "blocking"` | The ghost holds a block. | 20 s |
| 5 | `CASE = "cooldown"` | The Destroy lands 0.7 s after a dash, in its cooldown (1.2 s). The new life must be able to dash. | 25 s |
| 6 | `CASE = "dead"` | The body is dead (health 0, `Dead`) when it is destroyed. Measures whether the engine respawns it (E8) and so how long L2's repetition would last. | 30 s |
| 7 | `CASE = "idle"` and `OTHER_DASH = true` | The second player dashes before the Destroy (a control) and again while the ghost exists. Needs two players. Measures E12, which matters only if E2 shows that the destroyed model is kept. | 25 s |
| 8 | `CASE = "idle"` and `ENGINE_WAIT = 30` | Gives the engine 30 s to respawn a destroyed, living character (E8). | 45 s |
| 9 | `CASE = "idle"` and `LEAVE = true` | **Last, and destructive.** Kicks the victim after the Destroy and probes again: the entry must be released when the player leaves. Needs two players. | 15 s |

Run 9 removes a client. End the session with Stop afterwards. Other variants (`character.Parent = nil`,
`character:ClearAllChildren()`, `humanoid:Destroy()`, `victim.Character = nil`, deleting the model in Explorer) are not
scripted. Each one is a one-line change to the `character:Destroy()` line of the script. Which of them reach M2 is
unverified.

### 4.4 Expected Output when the bug is present

This is what the script is built to print, for run 1 with two players. **It is a prediction, not a result.** The parts
in angle brackets depend on engine behaviour that nobody has measured.

```
[M2] case idle, victim Player2, second player Player1, LEAVE false
[M2] before the Destroy: state Idle (expected Idle), health 100, dash constraint false, second player Idle/100
[M2] right after Destroy: victim.Character is <nil | the old model>, model.Parent nil, FindFirstChild(HumanoidRootPart) <nil | Part>, old root.Parent <nil | the model>, Humanoid.Health <100 | 0>
[M2] 0.5 s after the Destroy: poke via Player1 returned 0; published state on the old model is Idle, so the entry is STILL REGISTERED; second player Idle/100
[M2] damage 1 on Player2 returned 1 (1: a living entry took it; 0: no entry); health published on the old model: 99
[M2] watching for the engine's respawn for 7 s; optional: click once in Player2's client window now
[M2] ActionRequest counters: before the Destroy Executed 0, Refused 0, Stale 0; after the wait Executed 0, Refused 0, Stale 0
[M2] <the engine did not respawn the player within 7 s; victim.Character is nil | the engine respawned the player by itself 5.xx s after the Destroy>
[M2] 7 s after the Destroy: poke via Player1 returned 0; published state on the old model is Idle, so the entry is STILL REGISTERED; second player Idle/100
[M2] calling victim:LoadCharacter()
[M2] new life: state Idle, health 100 of 100
[M2] after the next character arrived: poke via Player1 returned 0; published state on the old model is M2-sentinel, so the entry is released; second player Idle/100
[M2] new life: block true, unblock true (expect true, true: the replacement entry works)
[M2] event: <Destroying at +0.00 s, victim.Character is ..., model.Parent is <Workspace | nil>>
[M2] event: <AncestryChanged at +0.00 s, ...>
[M2] RESULT: BUG REPRODUCED: the destroyed character's combat entry is still registered
[M2] cleaned up; wait 10 s before the next run or any other action
```

Reading it:

- The `STILL REGISTERED` lines and `damage 1 ... returned 1` are the reproduction. They need no assumption about the
  engine: a sentinel that is overwritten, or a hit that is taken, can only come from a registered entry.
- The `after the next character arrived ... released` line is the healing: the old entry goes when the new character
  arrives. If it says `STILL REGISTERED`, report it.
- With no `event:` line for `CharacterRemoving`, E1 holds in this build. If one is listed, E1 does not hold here, which
  changes the finding (4.6).
- With one player the probes go through the victim itself and read the same.

### 4.5 Optional: one real request while the ghost exists

The script prints `optional: click once in Player2's client window now`. Within the 7 s that follow, click once in the
3D view of the **victim's client window**. That sends one real light-attack request, the one the audit says would be
counted as executed. Click once only. The line after the wait shows the `ActionRequest` counters before the Destroy
and after the wait (they are Studio-only attributes on `ReplicatedStorage.Remotes.ActionRequest`, and they count from
the start of the session, so compare the two printed values, not the numbers themselves).

- With the bug: `Executed` has gone up by 1. The ghost took the request.
- With the entry released (after a correction): `Refused` has gone up by 1.
- `Stale` going up, or more than one count, means extra input or a sequence problem: report it.

### 4.6 How to read the result

| Result | Meaning | What to do |
|---|---|---|
| `BUG REPRODUCED` | After the Destroy the combat entry stays registered, in this case. | Report every line, and any red text in the Server Output. Do not fix anything. |
| `BUG NOT REPRODUCED` on the unmodified code, with an `event: CharacterRemoving` line | `Destroy()` fired `CharacterRemoving` in this build, so E1 does not hold here and the entry was released normally. | Report it. M2 would then not be reachable through `Destroy()`. Whether to close it, or to re-scope it to the other ways of removing a character, is Developer 1's decision. |
| `BUG NOT REPRODUCED` on the unmodified code, with no `CharacterRemoving` event | The entry went another way. Unexpected. | Report every line. |
| `INCONCLUSIVE` | Nothing was decided. The line after it says why (the case was not set up, the hit moment had passed, the entry could not be observed, the two observations disagree, the victim was not removed after the kick). | Report the lines. Run again if it says so. |
| `stopped early: ...` | The script raised. | Report the whole text. A raise from a destroyed instance is itself an observation about E5, E6 or E9. |
| `refused: ...` | Nothing was changed. | Fix what the line says, or do the clean restart. |

### 4.7 Stop, cleanup, and clean restart

To stop a run early, in the Server window: `workspace:SetAttribute("M2Run", nil)`. The script notices within 0.1 s and
runs its cleanup. If a run died without cleaning up and every new paste is refused while no run is going, clear the
claim the same way. If a player has no character afterwards, in the Server window:

```lua
for _, player in game:GetService("Players"):GetPlayers() do
	if not player.Character then player:LoadCharacter() end
end
```

**Clean restart** (when the state check is bad, a window is gone, or after the `LEAVE` run):

1. Test > Stop, so both windows close and Studio is in Edit mode.
2. Check that Rojo is serving this checkout and the plugin shows connected.
3. Test > Clients and Servers, **2 Players**, **Start**. Wait until both windows have loaded and the Server Output has
   no red lines.
4. Run the state check of 4.1. It must show the good state before you continue.

## 5. Regression procedure after a correction

**Scripted, not run, static review only.** This procedure is for after a correction of M2 exists on a branch with its
own pull request and Developer 1 has approved it. Nothing here approves a correction.

### 5.1 Expected Output after a correction

Run LC-M2 again for each case of 4.3. Every result must be `BUG NOT REPRODUCED`, and these lines differ from 4.4:

```
[M2] 0.5 s after the Destroy: poke via Player1 returned 0; published state on the old model is M2-sentinel, so the entry is released; second player Idle/100
[M2] damage 1 on Player2 returned 0 (1: a living entry took it; 0: no entry); health published on the old model: 100
[M2] 7 s after the Destroy: poke via Player1 returned 0; published state on the old model is M2-sentinel, so the entry is released; second player Idle/100
[M2] new life: block true, unblock true (expect true, true: the replacement entry works)
[M2] RESULT: BUG NOT REPRODUCED: the entry was released after the Destroy
```

In the `cooldown` case the line `new life: dash true (expect true: no cooldown is carried into the new life)` must
appear. With the optional click of 4.5, `Refused` goes up by 1 and `Executed` does not. There must be no red text in
the Server Output at any time, in any case.

### 5.2 Extra cases

| Case | How | Expected |
|---|---|---|
| The normal respawn after a death | LC-R1, `HOW = "death"` (script below) | `NORMAL RESPAWN OK`. This is the guard against a correction that removes the replacement entry. |
| The normal respawn through `LoadCharacter` | LC-R1, `HOW = "load"` | `NORMAL RESPAWN OK`, and an `event: CharacterRemoving fired` line (E10). |
| A dash in flight when the character is destroyed | LC-M2 `dashing` | No red text. The `DashVelocity` constraint is gone. |
| A character destroyed before its Humanoid arrives | Not scripted. Proposed: only if a feature does it. | Not covered by the correction of 7.1, which connects in `adopt`. The `waiting` listener of `onCharacter` (lines 299-309) stays until the next `remove`: one connection per player, and no entry. |
| The player leaves after the Destroy | LC-M2 with `LEAVE = true` | `the entry was released when the player left`, as today. |
| A second player dashes while a ghost exists | LC-M2 `OTHER_DASH = true` | The dash returns the same value as the control. |
| The existing checks | The full self-test (SA), S7, S9-4 parts 5 and 6, S10-4 part c, and S11 | Pass as before. |

### 5.3 LC-R1: the normal respawn

Set `HOW` before pasting. Use the same fresh session and the same rules as 4.0. It kills the victim (or reloads it) and
never calls `Destroy`.

```lua
-- LC-R1: a normal respawn still gives the next life a working combat entry (Server context).
-- Replaces the LAST player's character the normal way and checks the new life. It never calls Destroy. Not for the
-- session of S10-8c, S10-8d or S10-8e.
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local HOW = "death" -- death (a lethal CombatDebug hit, then the engine's own respawn) | load (victim:LoadCharacter() on a living character)
local RESPAWN_WAIT = 12 -- seconds to wait for the new character (the engine's default respawn time is 5 s)

local run = tostring(os.clock())
local function refuse(why) print("[LC-R1] refused: " .. why) end
local function say(text) print("[LC-R1] " .. text) end
if HOW ~= "death" and HOW ~= "load" then return refuse("unknown HOW " .. tostring(HOW)) end

-- Preflight. Nothing is claimed or changed until it has passed.
local hook = ServerStorage:FindFirstChild("CombatDebug")
if not hook then return refuse("ServerStorage.CombatDebug does not exist: not a Studio server, or the server did not start") end
local players = Players:GetPlayers()
local victim = players[#players]
if not victim then return refuse("no player in the session") end
for _, name in { "M2Run", "L2Run", "S10_8cRun", "S10_8dRun", "S10_8eRun" } do
	if workspace:GetAttribute(name) ~= nil then
		return refuse(name .. " is set: a run is going, or a dead run left its claim (clear it only if you are sure)")
	end
end
local old = victim.Character
local humanoid = old and old:FindFirstChildOfClass("Humanoid")
if not (old and humanoid) or humanoid.Health <= 0 or old:GetAttribute("CombatHealth") == nil then
	return refuse("the victim has no living character with a published combat state")
end
if old:GetAttribute("CombatState") ~= "Idle" then
	return refuse("the victim's combat state is " .. tostring(old:GetAttribute("CombatState")) .. ", not Idle; wait and run again")
end

-- Claim. This script and the M2 script share the claim M2Run; the L2 script uses L2Run. Every script refuses to start if any of the five claims is set, so no two of them can run together.
workspace:SetAttribute("M2Run", run)
local function current() return workspace:GetAttribute("M2Run") == run end
local function pause(seconds)
	local untilTime = os.clock() + seconds
	repeat
		if not current() then error("stopped by the stop command", 0) end
		task.wait(0.1)
	until os.clock() >= untilTime
end
local function invoke(...)
	local ok, result = pcall(hook.Invoke, hook, ...)
	if not ok then say("the CombatDebug call raised: " .. tostring(result)) end
	return ok, result
end

local verdict, why = "INCONCLUSIVE", "the script stopped before it could decide"
local startedAt, removingAt
local removing = victim.CharacterRemoving:Connect(function()
	if startedAt then removingAt = os.clock() - startedAt end
end)
local ok, err = pcall(function()
	say(string.format("how %s, victim %s", HOW, victim.Name))
	startedAt = os.clock()
	if HOW == "death" then
		local _, dealt = invoke("damage", victim.Name, 500)
		say("lethal hit: damage returned " .. tostring(dealt) .. " (expect 100)")
	else
		local loaded, loadError = pcall(function() victim:LoadCharacter() end)
		if not loaded then
			why = "LoadCharacter failed: " .. tostring(loadError)
			return
		end
	end
	local fresh
	while not fresh and os.clock() - startedAt < RESPAWN_WAIT do
		pause(0.1)
		local c = victim.Character
		if c ~= nil and c ~= old and c.Parent ~= nil and c:GetAttribute("CombatHealth") ~= nil then fresh = c end
	end
	if not fresh then
		why = string.format("no new character with a published combat state within %d s", RESPAWN_WAIT)
		return
	end
	say(string.format("the new character has a published combat state %.2f s after the start: state %s, health %s of %s",
		os.clock() - startedAt, tostring(fresh:GetAttribute("CombatState")), tostring(fresh:GetAttribute("CombatHealth")), tostring(fresh:GetAttribute("CombatMaxHealth"))))
	pause(0.5)
	local _, raised = invoke("block", victim.Name)
	local _, lowered = invoke("unblock", victim.Name)
	local _, applied = invoke("damage", victim.Name, 1)
	say(string.format("new life: block %s, unblock %s, damage 1 returned %s (expect true, true, 1: the new entry works)",
		tostring(raised), tostring(lowered), tostring(applied)))
	if victim.Character ~= fresh then
		why = "the victim's character changed again while the new life was checked: run it again"
	elseif raised == true and lowered == true and applied == 1 then
		verdict, why = "NORMAL RESPAWN OK", "the new life is registered and answers requests"
	else
		verdict, why = "NORMAL RESPAWN BROKEN", "the new life did not answer as a registered, living fighter should"
	end
end)
if not ok then say("stopped early: " .. tostring(err)) end
removing:Disconnect()
say(if removingAt then string.format("event: CharacterRemoving fired %.2f s after the start", removingAt) else "event: CharacterRemoving did not fire")
say(string.format("RESULT: %s: %s", verdict, why))

-- Cleanup: nothing was destroyed, but leave the victim with a living character whatever happened above.
if victim.Parent == Players then
	local c = victim.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	if c == nil or c.Parent == nil or (h and h.Health <= 0) then
		pcall(function() victim:LoadCharacter() end)
	end
end
if current() then workspace:SetAttribute("M2Run", nil) end
say("cleaned up; wait 10 s before the next run or any other action")
```

Expected for `HOW = "death"`: `lethal hit: damage returned 100`, then `the new character has a published combat state`
about 5 s after the start (E11), `new life: block true, unblock true, damage 1 returned 1`, an `event:
CharacterRemoving fired` line, and `RESULT: NORMAL RESPAWN OK`. For `HOW = "load"` the same, with the new character
within a second or so. `NORMAL RESPAWN BROKEN` means the new life did not answer as a registered fighter: stop and
report it.

## 6. L2: reproduction and regression

**Scripted, not run, static review only.** L2 is tracked for a later pass (Decided by Developer 1). This procedure
exists so that the pass starts from a measurement and not from an assumption.

### 6.1 What can and cannot be observed

Nothing in the shipped code counts how often `die` runs, and a human cannot see it (section 3.3). The reproduction
therefore needs two counters in a **temporary scratch copy** of `Combat.luau`. The counters must never reach the
checkout or a commit: they exist only for the measurement.

### 6.2 The scratch copy and the counters

1. Make a throwaway copy of the repository at the commit under test (a second clone or a detached worktree outside this
   checkout). Never edit the checkout for this.
2. In the copy only, add the following to `src/server/Combat.luau`: the `count` function just above `die`, and the two
   calls at the start of `die`. The type and the `die` stub in the snippet exist only so that it compiles on its own:
   in the copy use the file's own `Entry` type and its own `die`.

```lua
--!strict
type Entry = { character: Model }

-- L2 counters (scratch copy only, never committed). Placed above `die`.
local function count(entry: Entry, name: string)
	local character = entry.character
	character:SetAttribute(name, ((character:GetAttribute(name) :: any) or 0) + 1)
end

local function die(entry: Entry)
	count(entry, "L2DieEntered") -- every call
	count(entry, "L2DieWork") -- the first line that does the cleanup; after a correction, just below its early return
	-- Fighter.kill(entry.slot.fighter) ... the existing body continues here
end

return die
```

3. Stop the checkout's `rojo serve`, run `rojo serve` from the scratch copy, and connect the plugin. Check that the
   terminal shows `Rojo server listening` and the project is the copy.
4. Start a fresh session as 4.0 describes. The checks of 4.1 apply.
5. When finished: Stop, stop the copy's `rojo serve`, delete the copy, and serve the checkout again. Never commit the
   counters.

`L2DieEntered` counts every call of `die`. `L2DieWork` counts the calls that do the cleanup. Today they are equal.
After a correction that adds an early return, `L2DieWork` goes just **below** the early return, so that it counts only
the calls that get past it.

### 6.3 The reproduction script

Set `CAUSE` before pasting: `"hit"` kills with a lethal CombatDebug hit, `"external"` sets the Humanoid's health to 0
from the server (as a kill brick or a fall would). The default is 20 pokes of `damage 0`, 0.05 s apart.

```lua
-- L2: how often a dead, still-registered fighter repeats die() (Server context).
-- NEEDS the two counters of docs/CHARACTER_LIFECYCLE_DEBT.md section 6.2 in a scratch copy of Combat.luau. Without
-- them it still kills the LAST player in the session once, respawns it, and reports INCONCLUSIVE. Not for the
-- session of S10-8c, S10-8d or S10-8e.
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local CAUSE = "hit" -- hit (a lethal CombatDebug damage) | external (Humanoid.Health = 0 from the server)
local POKES, POKE_GAP = 20, 0.05 -- entry points that change nothing (damage 0), and the gap between them

local run = tostring(os.clock())
local function refuse(why) print("[L2] refused: " .. why) end
local function say(text) print("[L2] " .. text) end
if CAUSE ~= "hit" and CAUSE ~= "external" then return refuse("unknown CAUSE " .. tostring(CAUSE)) end

-- Preflight. Nothing is claimed or changed until it has passed.
local hook = ServerStorage:FindFirstChild("CombatDebug")
if not hook then return refuse("ServerStorage.CombatDebug does not exist: not a Studio server, or the server did not start") end
local players = Players:GetPlayers()
local victim = players[#players]
local other = if #players >= 2 then players[1] else nil
if not victim then return refuse("no player in the session") end
for _, name in { "M2Run", "L2Run", "S10_8cRun", "S10_8dRun", "S10_8eRun" } do
	if workspace:GetAttribute(name) ~= nil then
		return refuse(name .. " is set: a run is going, or a dead run left its claim (clear it only if you are sure)")
	end
end
local character = victim.Character
local humanoid = character and character:FindFirstChildOfClass("Humanoid")
if not (character and humanoid) then return refuse("the victim has no complete character") end
if humanoid.Health <= 0 or character:GetAttribute("CombatHealth") == nil then
	return refuse("the victim is dead or has no published combat state")
end
if character:GetAttribute("CombatState") ~= "Idle" then
	return refuse("the victim's combat state is " .. tostring(character:GetAttribute("CombatState")) .. ", not Idle; wait and run again")
end
if other then
	local otherCharacter = other.Character
	if not (otherCharacter and otherCharacter:GetAttribute("CombatHealth") ~= nil and otherCharacter:GetAttribute("CombatState") == "Idle") then
		return refuse("the second player has no living character with a published Idle combat state")
	end
end

-- Claim. There is no yield between the checks above and this line, so two pastes cannot both win.
workspace:SetAttribute("L2Run", run)
local function current() return workspace:GetAttribute("L2Run") == run end
local function pause(seconds)
	local untilTime = os.clock() + seconds
	repeat
		if not current() then error("stopped by the stop command", 0) end
		task.wait(0.05)
	until os.clock() >= untilTime
end
local function invoke(...)
	local ok, result = pcall(hook.Invoke, hook, ...)
	if not ok then say("the CombatDebug call raised: " .. tostring(result)) end
	return ok, result
end
local function counters()
	return (character:GetAttribute("L2DieEntered") or 0), (character:GetAttribute("L2DieWork") or 0)
end

local verdict, why = "INCONCLUSIVE", "the script stopped before it could decide"
local ok, err = pcall(function()
	say(string.format("cause %s, victim %s, second player %s, %d pokes %.2f s apart", CAUSE, victim.Name, if other then other.Name else "none", POKES, POKE_GAP))
	local startedAt = os.clock()
	if CAUSE == "hit" then
		local _, dealt = invoke("damage", victim.Name, 500)
		say("lethal hit: damage returned " .. tostring(dealt) .. " (expect 100)")
	else
		humanoid.Health = 0
	end
	-- Wait (bounded) for the death to be published and for the counters to exist.
	while os.clock() - startedAt < 2 and not (character:GetAttribute("CombatState") == "Dead" and character:GetAttribute("L2DieEntered") ~= nil) do
		pause(0.05)
	end
	if character:GetAttribute("L2DieEntered") == nil then
		why = "no L2DieEntered attribute: the counters of CHARACTER_LIFECYCLE_DEBT.md section 6.2 are not in the running Combat.luau (or die() never ran)"
		return
	end
	pause(0.3)
	local entered0, work0 = counters()
	say(string.format("after the death: state %s, health %s, L2DieEntered %d, L2DieWork %d",
		tostring(character:GetAttribute("CombatState")), tostring(character:GetAttribute("CombatHealth")), entered0, work0))

	local driver = other or victim
	local from = os.clock()
	for _ = 1, POKES do
		local called = invoke("damage", driver.Name, 0)
		if not called then
			why = "a poke raised: see the line above"
			return
		end
		pause(POKE_GAP)
	end
	local entered1, work1 = counters()
	say(string.format("after %d pokes via %s in %.2f s: state %s, health %s, L2DieEntered %d (+%d), L2DieWork %d (+%d)",
		POKES, driver.Name, os.clock() - from, tostring(character:GetAttribute("CombatState")), tostring(character:GetAttribute("CombatHealth")),
		entered1, entered1 - entered0, work1, work1 - work0))

	if victim.Character ~= character then
		why = "the victim's character changed during the pokes (an early respawn): run it again"
	elseif character:GetAttribute("CombatState") ~= "Dead" or character:GetAttribute("CombatHealth") ~= 0 then
		why = "the dead fighter did not stay published as Dead with health 0: that is a different problem, report the lines above"
	elseif work1 - work0 >= POKES then
		verdict, why = "BUG REPRODUCED", string.format("die() did its cleanup %d times for %d pokes", work1 - work0, POKES)
	elseif work1 == work0 then
		verdict, why = "BUG NOT REPRODUCED", "die() did no further cleanup for a fighter that was already dead"
	else
		why = string.format("L2DieWork grew by %d for %d pokes, which fits neither outcome", work1 - work0, POKES)
	end
end)
if not ok then say("stopped early: " .. tostring(err)) end
say(string.format("RESULT: %s: %s", verdict, why))

-- Cleanup, whatever happened above: leave the victim with a living character.
if victim.Parent == Players then
	local c = victim.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	if c == nil or c.Parent == nil or (h and h.Health <= 0) then
		pcall(function() victim:LoadCharacter() end)
	end
end
if current() then workspace:SetAttribute("L2Run", nil) end
say("cleaned up; wait 10 s before the next run or any other action")
```

If `Players.RespawnTime` in this place is below about 4 s, the run reports that the character changed: lower `POKES`.

### 6.4 Expected Output

When the bug is present (a prediction, not a result):

```
[L2] cause hit, victim Player2, second player Player1, 20 pokes 0.05 s apart
[L2] lethal hit: damage returned 100 (expect 100)
[L2] after the death: state Dead, health 0, L2DieEntered 1, L2DieWork 1
[L2] after 20 pokes via Player1 in 1.xx s: state Dead, health 0, L2DieEntered 21 (+20), L2DieWork 21 (+20)
[L2] RESULT: BUG REPRODUCED: die() did its cleanup 20 times for 20 pokes
[L2] cleaned up; wait 10 s before the next run or any other action
```

After a correction with the early return (the counter of 6.2 placed below it), the run must show `L2DieWork` unchanged
and:

```
[L2] after the death: state Dead, health 0, L2DieEntered 1, L2DieWork 1
[L2] after 20 pokes via Player1 in 1.xx s: state Dead, health 0, L2DieEntered 21 (+20), L2DieWork 1 (+0)
[L2] RESULT: BUG NOT REPRODUCED: die() did no further cleanup for a fighter that was already dead
```

`L2DieEntered` may still grow, because the call itself still happens. The verdict looks only at `L2DieWork`. Without the
counters the script kills the victim once, respawns it, and reports `INCONCLUSIVE: no L2DieEntered attribute`.

### 6.5 Regression after an L2 correction

Run the script above for both `CAUSE` values. Also check that:

- `after the death: state Dead, health 0` appears, so the first publish of a lethal hit was kept (the script also
  reports if the dead fighter does not stay published as `Dead` with health 0);
- a second kill of a respawned fighter works (run the script twice, with the 10 s wait between);
- LC-R1, the full self-test (SA), S7 and S11 pass as before.

If the correction is done together with L1 (changed-only publishing), the L1 acceptance criteria apply as well
([COMBAT_PUBLISH_PROPOSAL.md](COMBAT_PUBLISH_PROPOSAL.md)).

### 6.6 Stop and cleanup

To stop a run: `workspace:SetAttribute("L2Run", nil)`. The script runs its cleanup, which respawns the victim if it is
dead. Remove the scratch copy as 6.2 step 5 says.

## 7. What a correction might look like (Proposed, minimal)

None of this is implemented, approved, or run. Developer 1 decided that production code does not change for these
findings yet. The snippets are illustrations of the smallest change, syntax-checked only.

### 7.1 M2

Release the entry when the character is destroyed, from the same function that owns the entry. In `adopt`, next to the
`Died` connection:

```lua
-- In adopt, next to the Died connection (Proposed, not applied).
table.insert(
	entry.connections,
	character.Destroying:Connect(function()
		-- The identity check keeps an old character's late callback from removing its replacement.
		if entries[player] == entry then
			remove(player)
		end
	end)
)
```

Points to settle, all of them human or Studio decisions:

- **Which signal.** Unverified, by reading the engine documentation only: `Destroying` on the character covers
  `Destroy()` and the destruction of an ancestor. Unverified, by the same reading: it does not cover `Parent = nil` on a
  character that is kept alive, and `AncestryChanged` to outside the data model covers both, but it also fires when a
  character is moved to storage and moved back, which would drop the entry of a character that still exists. Polling in
  `sync` would need no engine event, but it adds work to every entry point, and `AGENTS.md` prefers events. **Recommended:** `Destroying`, unless the E13 measurement shows a problem.
- **E13 and `Movement.finish`.** If `Destroying` fires while the character is still parented, `remove` calls
  `Movement.stop`, and `finish` passes its `IsDescendantOf(workspace)` check (line 133) and runs the overshoot check
  on a character that is about to vanish. That is wasteful and probably harmless, but unverified. `AncestryChanged`
  avoids it.
- **Identity.** The check `entries[player] == entry` is what keeps a late callback of an old character from removing the
  replacement. LC-R1 is the regression for it.
- **The waiting phase.** A character destroyed before its Humanoid arrives is not covered, and would leave one
  connection per player until the next character (section 5.2). Not proposed, to keep the change minimal.

### 7.2 L2

Return early from `die` when the fighter is already dead:

```lua
local function die(entry: Entry)
	if entry.slot.fighter.state == "Dead" then
		return -- already dead: the first death did the cleanup and the publish
	end
	Fighter.kill(entry.slot.fighter)
	LightCombo.interrupt(entry.slot.combo)
	Movement.stop(entry.character, false)
	publish(entry)
	rearm()
end
```

This keeps the first publish of a lethal hit. A lethal hit through `hurt` (161-173) kills the Fighter, interrupts the
combo and stops the dash itself, and every entry point ends in `settle` (publish and `rearm`), so a later
`Humanoid.Died` finds nothing left to do. A kill from outside the combat code (a kill brick) arrives with a Fighter
that is not dead yet, so the first `die` does everything, as today. A character that is already dead when it is
adopted gets a new Fighter that is not dead, so `die` runs once. This is a reading of the code, and it can only be
checked in Studio, because `Combat.luau` cannot load in Lune ([COMBAT_AUDIT.md](COMBAT_AUDIT.md), finding M2,
existing coverage).

### 7.3 Checked against AGENTS.md

| Rule | M2 correction | L2 correction |
|---|---|---|
| 1 Server authoritative | No client input is involved. | The same. |
| 2 Remotes in `Contract`, created in `Network` | No remote changes. | The same. |
| 3 Pure rules, thin adapters | The change is in the adapter `Combat.luau`. Nothing pure changes, so there is no Lune test to write: the verification is Studio-only, which is why this document exists. | The same. The predicate already exists as `Fighter.state`. |
| 4 Data over code | Not involved. | Not involved. |
| 5 One owner per concern | `Combat.remove` stays the single owner of an entry's end. The handler calls it and does not repeat its body. `Movement` stays the owner of dashes, and `remove` already stops them. | `die` stays the owner of a death. |
| 6 No frameworks | Yes. | Yes. |
| 7 No speculative code | **Open.** Today only the Studio harness reaches M2, and the audit says to fix it before any custom character replacement. Whether to do it before a feature needs it is a human decision (8.3). | Justified only if LC-L2 shows measurable waste, and less so after L1 makes the writes cheap. |
| Cleanup rule | M2 is itself a gap in it: a table entry tied to a character has no owner on the destroy path. The new connection is stored in `entry.connections`, so `remove` disconnects it. | Not involved. |

### 7.4 Order relative to L1

L1 (changed-only publishing) is prioritized by Developer 1, and both findings touch `die`, `publish` and `settle`.
After L1 the repeated writes in `die` are cheap, and what is left of L2 is the timer re-arm. **Recommended:** do L2
after L1, as a one-line change in the lifecycle pass, so the two do not conflict in `die`. The per-entry snapshot that
L1 proposes goes with the entry when `remove` deletes it, which the M2 correction would also trigger.

### 7.5 Not proposed

Polling for a missing character, changing `onCharacter`, listening to `Player.Character` changes, moving any cleanup
into `Movement`, and a retry or respawn feature. None is needed for what the evidence shows.

## 8. Acceptance criteria and human decisions

### 8.1 Closing M2

M2 is closed when all of these are true. This list is Proposed.

1. A human ran LC-M2 in Studio on the unmodified code, for runs 1 to 6 at least, and reported the lines. E1 to E13 are
   each marked as measured or not.
2. Developer 1 recorded a decision: implement the correction now, implement it when a feature needs it (the audit's
   trigger), or close the finding as not reproduced or accepted.
3. If implemented: a pull request for it alone, `lune run check` and `lune run build` pass, LC-M2 gives `BUG NOT
   REPRODUCED` in every case, LC-R1 gives `NORMAL RESPAWN OK` in both modes, the full self-test (SA) passes, there is
   no red text, and an independent review has passed.
4. `ARCHITECTURE.md` (the `Server/Combat` lifecycle paragraph), the S9-4 note, and the S10-4 part c line are updated to
   say what the code now does.

### 8.2 Closing L2

1. A human ran LC-L2 once on the unmodified code with the counters, and the numbers are recorded.
2. The pass is scheduled, or L2 is closed as not worth fixing once L1 has made the writes cheap. That is Developer 1's
   decision.
3. If implemented: LC-L2 gives `BUG NOT REPRODUCED` for both `CAUSE` values, and the checks of 6.5 pass.

### 8.3 What stays a human decision

- Whether to fix M2 now, or when a feature replaces characters (AGENTS.md rule 7).
- Which signal to use (section 7.1).
- Whether to add a Studio-only command to `CombatDebug` that reports the number of registered entries, so LC-M2 and
  LC-L2 need no scratch copy. Not proposed here.
- Whether M2 and L2 are fixed in one pull request, or together with L1.
- Whether the procedures are merged into `STUDIO_TEST_PLAN.md`, and under which S-numbers.
- When this sits against the public-test milestone of the tracker.
- Whether a `BUG NOT REPRODUCED` result with a `CharacterRemoving` event closes M2.

### 8.4 What this document does not claim

It does not claim that any Studio procedure here passed, failed or ran. It does not claim that any engine behaviour in
section 2.4 is true. It does not claim that M2 or L2 is reachable in normal play, or that either is harmless. It
states what the code does and what would show it.

## 9. How the scripts were checked

- Every script and snippet in this document was compiled with the Luau compiler through Lune 0.11.1, the pinned version.
  A deliberately broken file failed the same check, so the check can fail.
- Selene 0.32.0 (pinned), with this repository's `selene.toml`, reports no error, no parse error, and no warning other
  than `multiple_statements` for one-line helpers such as `local function say(text) ... end`. S10-8c's script uses the
  same style. The repository's `lune run check` does not lint documents.
- Each script ran against a throwaway stand-in written for the purpose, in Lune, that imitates a player, a character
  and the CombatDebug hook, with the engine's behaviour set either as the audit expects (the entry survives) or as a
  correction would give. It confirmed that LC-M2 prints the intended verdicts in both modes, in the six starting cases
  and the `OTHER_DASH` and `LEAVE` variants, with one and with two players; that LC-L2 does so for both causes, and
  says `INCONCLUSIVE` without the counters; that LC-R1 does so in both modes; and that all three refuse on a claim.
  **It says nothing about the real engine.** Its assumptions are exactly the assumptions of section 2.4. It is not
  committed.
- Nothing was run in Studio.
