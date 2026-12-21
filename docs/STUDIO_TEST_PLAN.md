# Studio test plan

Agents cannot run Roblox Studio. Every check here is run by a human, who reports the result (pass,
fail, notes) in the task or pull request. Results of runs are kept in the "Studio verification log" in
[TASKS.md](TASKS.md). **S7 passed on 2026-12-19** (developer-reported, `go/combat-core` at `3621461`).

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
   `Accepted`, no `Throttled`.
2. Sync boundaries: after `rojo serve` connects, `ServerScriptService.Server.Combat`,
   `ReplicatedStorage.Shared.Fighter` and `ReplicatedStorage.Shared.Config.Combat` appear and nothing in
   Workspace changes. `ServerStorage.CombatDebug` exists only while a Studio test is running.
3. S4 (two players, close one) still shows no server errors.

Known: the stock Roblox health bar above a character does not follow `CombatHealth` (D-019).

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
- **P1 Aura rings:** `/lvl 250`, look at your character from every side: two slim translucent orbital rings, nothing crossing the head or torso.
- **P2 Kit:** Ignition Fist (no projectile; eruption only when it connects), Crimson Rush (shoulder rush), Infernal Roar (cone telegraph, torrent, victims brace), M4 spiral + pillar. Repeat at `/lvl 250`.
- **P3 Awakening:** press G at Lv 250 with a second player nearby: 9 s cutscene, 900-stud beam until 10 s, red sky for the full 25 s with golden lightning, Dragon Force overlay on you (and visible to the other client), camera restored afterwards. Die mid-cutscene: the camera must still come back.
- **P4 Emotes:** `/emote ignite`, `/emote roar`.
- **Changed by this work:** `ActionRequest` with action `LightAttack` or `Ability` is now handled, so S6's expected
  `Unhandled` count no longer includes it (other actions are still dropped as unhandled).

### HUD vibe pass (manual, Studio)
- Header card shows a NOVICE / SKY / DOMAIN badge that follows `/servertier`; the profile drawer shows the same badge.
- Swinging M1 lights the combo pips under the title (fades after about a second, gold on the fourth hit).
- `/ult` or G at Lv 250: both panels pulse gold, the meter title reads DRAGON FORCE, and its sliver drains over 25 s (turns crimson in the last 5 s).
- Casting an ability flashes its slot border gold for a quarter second; slot names never clip ("Inferno Awakening" fits).
- Shrink the Studio window: the profile drawer scales down and stays on screen. Respawn five times: no duplicate HUD, no console errors.
- `/lvl`, `/cd`, `/ult`, `/domain`, `/class`, `/clearance`, `/servertier`, `/emote` all still work with the HUD open.

### HUD bold pass (manual, Studio; supersedes the combo-pip and glow lines above)
- Health card: crest glows amber at Lv 1-99, blazing orange at 100-249, molten gold-and-crimson at 250 (use `/lvl`), brighter and faster-pulsing as the level rises. The HP bar is thick with a glossy stripe and diagonal hazard texture; taking a hit leaves a white-gold-crimson ghost that drains away.
- Combo shards: each M1 ignites one diamond with a pop; the fourth is larger and gold; they fade out after about a second.
- Awakening meter: fire gradient fill; the border pulses gold at 75%+ when ready; while Awakened the banner reads "AWAKENED // DRAGON FORCE" over a pulsing gold tint, flipping to flashing crimson in the last 5 s.
- Ability cards: heavy borders, askew keycaps, a full-card cooldown wipe with a big countdown, a key bounce and golden flare on cast and when the cooldown ends. "Inferno Awakening" is fully readable; no card text clips at any layout preset.
- Damage numbers: heavy dark outline, a pop on appear, gold-orange on finishers, crimson on kills.
- Check against both grass and the crimson Domain sky; edges and numbers stay readable.

### Start menu and drop-in blast (manual, Studio)
- Menu: full-screen dark edges, a pulsing crimson glow along the bottom, drifting embers and a slow gold scan line; the title lockup reads ELEMENTAL / ARENA with the INFERNO // DRAGON FORCE tag. No flat card.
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
- Lv 250 preview (Studio only): the repository now ships `StudioPreviewRules.ENABLED_BY_DEFAULT = true`, so every Studio playtest enters at Lv 250 on PLAY (Output prints `[StudioPreview] <name> enters at Lv 250 (Studio only)`). Set workspace attribute `StudioPreviewLevel` to a number 1-250 to pick another level, or to `false` to opt out for one run; set the constant to false in `src/shared/StudioPreviewRules.luau` to turn the default off. On a live server (not Studio) nothing happens whatever the attribute or the default says.

### Higher-impact slam (manual, Studio)
- Final drop: the dive holds ~80 studs/s, then in the last ~70 studs the speed cap rises to ~135 so you are dragged hard into the ground; the speed streaks get longer, thicker and faster, the drop camera pushes in and tips toward the ground. On contact a brief warm-white exposure snap (stronger with level, half as strong at Lv 250 because the boss slam already flashes the sky). It never plays while the Awakening cutscene owns the camera.
- Column: a neon shaft with a white-hot core and climbing embers rises from the landing point and collapses in under a second: ~14 studs and 0.3 s at Lv 1, ~45 studs at Lv 100, ~120 studs wide and 12 studs thick at Lv 250, plus a smaller second column with the Lv 250 aftershock. At most 3 columns exist at once and all are gone in about 1.5 s.
- Lv 250 is wider and rougher than before: bigger rings, scorch and cracks, a fourth branching crack, chunks thrown about 1.5x as far, and a heavier 3 s rolling shake.
- Landing crouch: the planted pose snaps deeper, settles, holds with one breath under the weight, and releases to guard at 1.8 s (movement is locked for the first 0.9 s).
