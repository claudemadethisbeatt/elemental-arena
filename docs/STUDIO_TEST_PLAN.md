# Studio test plan

Agents cannot run Roblox Studio. Every check here is run by a human, who reports the result (pass,
fail, notes) in the task or pull request. Results of runs are kept in the "Studio verification log" in
[TASKS.md](TASKS.md). **S7 has not been run yet.**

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
5. Not observable yet: `Accepted` (needs a Phase 1 handler) and bucket cleanup on leave (code
   review only until Phase 1 adds per-player state that can be inspected).

## S7. Combat core: health, death, respawn, leave (T1.1)

`Server/Combat` mirrors each fighter to attributes on the character and, in Studio only, creates
`ServerStorage.CombatDebug`, which the server Command Bar can call. Use one **Play** session for A to F
and a 2-player local server for G. Switch **Current: Client / Server** on the Test tab as noted.

**A. Start state (Client).** Output has `[Server] ready`, `[Client] ready`, no red text. Run:
```lua
local c = game.Players.LocalPlayer.Character
print(c:GetAttribute("CombatState"), c:GetAttribute("CombatHealth"), c:GetAttribute("CombatMaxHealth"))
```
Expected: `Idle 100 100`.

**B. Damage and death (Server).**
```lua
local hook = game.ServerStorage.CombatDebug
local name = game.Players:GetPlayers()[1].Name
print(hook:Invoke("damage", name, 30))
```
Expected `30`; on the client, rerun A: `Idle 70 100`. Then `print(hook:Invoke("damage", name, 500))`:
expected `70` (only the remaining health), the character dies, and the client shows `Dead 0 100`
(re-read `game.Players.LocalPlayer.Character`). After Roblox respawns you (about 5 seconds) the new
character shows `Idle 100 100`.

**C. The dead take no damage (Server, after the respawn).**
```lua
print(hook:Invoke("damage", name, 500), hook:Invoke("damage", name, 10))
```
Expected `100 0`.

**D. Action timeline, recovery and cooldown.** First, on the Client:
```lua
local c = game.Players.LocalPlayer.Character
c:GetAttributeChangedSignal("CombatState"):Connect(function()
	print(string.format("%.1f", os.clock()), c:GetAttribute("CombatState"))
end)
```
Then, on the Server, within one run:
```lua
local spec = { state = "Attacking", activeSeconds = 2, recoverySeconds = 2, cooldownKey = "Test", cooldownSeconds = 6 }
print(hook:Invoke("act", name, spec), hook:Invoke("act", name, spec))
```
Expected: `true false` (the second is refused: busy). The client prints `Attacking`, then `Recovering`
about 2 seconds later, then `Idle` about 2 seconds after that. Run the first line again at once while Idle,
before 6 seconds have passed since the first `act`: `false` (cooldown). After 6 seconds: `true`.

**E. Nothing survives death (Server).**
```lua
local long = { state = "Dashing", activeSeconds = 1, recoverySeconds = 1, cooldownKey = "Long", cooldownSeconds = 60 }
print(hook:Invoke("act", name, long))
hook:Invoke("damage", name, 500)
```
Expected `true`. Wait for the respawn, then `print(hook:Invoke("act", name, long))`: expected `true`
(the 60-second cooldown did not carry over to the new life).

**F. Death from outside combat (Server).**
`game.Players:GetPlayers()[1].Character.Humanoid.Health = 0`. Expected: the client shows `Dead 0 100`,
then after the respawn `Idle 100 100`. Do it twice in a row after respawns; no errors in Output.

**G. Leaving mid-action (2-player local server, Test > Clients and Servers: 2).** On the Server:
```lua
local hook = game.ServerStorage.CombatDebug
local other = game.Players:GetPlayers()[2].Name
print(hook:Invoke("act", other, { state = "Casting", activeSeconds = 5, recoverySeconds = 1 }))
```
Expected `true`. Within 2 seconds close that client's window. Expected: no red text in the server Output,
now or 6 seconds later; `print(hook:Invoke("damage", other, 10))` prints `no such player`.

**H. The network pipeline is unchanged.** Repeat S6 steps 1 to 3. Expected `Invalid = 3`,
`Unhandled = 2`, no `Accepted`, no `Throttled`.

**I. Sync boundaries.** After `rojo serve` connects, `ServerScriptService.Server.Combat`,
`ReplicatedStorage.Shared.Fighter` and `ReplicatedStorage.Shared.Config.Combat` appear and nothing in
Workspace changes. `ServerStorage.CombatDebug` exists only while a Studio test is running.

Known: the stock Roblox health bar above a character does not follow `CombatHealth` (D-019).

## Performance procedures (P1-P3)

Record numbers only from real measurements, with the date, device and player count.

- **P1 Frame time:** Studio > View > MicroProfiler (Ctrl+F6) during a 2-player fight; note frame time
  and the heaviest labels.
- **P2 Network:** Developer Console (F9) > Network / Stats during a fight: remote events per second.
- **P3 Memory and instances:** Developer Console > Memory; Explorer instance counts for effects before
  and after 2 minutes of fighting (they must return to baseline).
