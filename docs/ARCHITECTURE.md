# Architecture

Status: Phase 0. What exists is marked **built**; everything else is **design** for later phases and
must not be built ahead of the roadmap. Decision IDs (D-xxx) refer to [DECISIONS.md](DECISIONS.md).

## 1. Principles

1. Server authoritative, clients send intent (D-010).
2. Pure rules in `src/shared`, thin Roblox adapters in `src/server` and `src/client` (D-011).
3. Data-driven elements and classes (D-042); one network contract (D-012).
4. One owner per concern: one combat system, one camera owner, one HUD.
5. No framework, no speculative modules (D-011).

## 2. Rojo mapping and ownership (built)

`default.project.json` maps three folders and sets a few properties of Workspace, Lighting and StarterPlayer. Every service in the tree has `$ignoreUnknownInstances`,
so Rojo never deletes what Studio added next to them.

| Roblox instance | Source | Owner | Replicates to clients |
|---|---|---|---|
| `ReplicatedStorage.Shared` | `src/shared` | **Git** | Yes (by design: shared rules, config, contract) |
| `ServerScriptService.Server` | `src/server` | **Git** | **No** (server-only code) |
| `StarterPlayer.StarterPlayerScripts.Client` | `src/client` | **Git** | Yes (client code) |
| `ReplicatedStorage.Remotes` | created at runtime by `Server/Network` | Runtime | Yes |
| `Workspace.Valley` | baked into the place by `lune run build` or `World/Bake`; built at server start only when neither was done | Generated | Yes, whole |
| `ServerStorage.ValleyLand` | the surveyed ground, packed by `lune run build`; read once at server start, then destroyed | Generated | **No** |
| `Workspace.StreamingEnabled` (off), `StarterPlayer.EnableMouseLockOption`, `Lighting`'s technology (Future: `Technology`, `LightingStyle`, `PrioritizeLightingQuality`) | `default.project.json` | **Git** | Yes |
| Other Workspace content, the rest of Lighting, StarterGui, ServerStorage, SoundService, everything else | — | **Studio** | Roblox defaults |

Rules:

- **Inside a Git-owned folder, Rojo is the truth**: anything added or edited there in Studio is
  deleted or overwritten on the next sync. Edit code only in the editor.
- **Studio-owned content is never in this repo** and never synced. Maps and art live in the
  development place file, which is backed up outside Git (STUDIO_TEST_PLAN S0).
- Before accepting a Rojo sync, read the plugin's change list. It must only touch the three Git-owned
  folders and the properties listed above. Live sync cannot write `StreamingEnabled`: turn it off once by hand (the server warns while it is on). It cannot write the lighting technology either: set it once by hand (S49).
- `lune run build` produces `build/place.rbxl`: the Git-owned code and the generated valley, nothing Studio-owned. It proves
  the project builds; it is not the development place.

## 3. Module map (built)

| Module | Side | Purpose | Tested |
|---|---|---|---|
| `Shared/Config/Elements` | shared | The four elements and their colours | `Config.spec` |
| `Shared/CombatState` | shared | Action states and legal transitions | `CombatState.spec` |
| `Shared/Fighter` | shared | One fighter: health, timed states, recovery, cooldowns, stun, death | `Fighter.spec` |
| `Shared/Config/Combat` | shared | Max health (Temporary, D-019) | `Fighter.spec` |
| `Shared/Net/Contract` | shared | Every remote: direction, validator, rate limit | `Net.spec` |
| `Shared/Net/Check` | shared | Payload checks that never error | `Net.spec` |
| `Shared/Net/RateLimiter` | shared | Per-player token bucket | `Net.spec` |
| `Server/Network` | server | Creates remotes; rate limit, validate, dispatch | Studio S2, S6 |
| `Server/Combat` | server | One Fighter per living character: death, respawn, leave, replicated attributes | Studio S7 |
| `Shared/Net/Sequence` | shared | Per-player sequence gate with a bounded lockout (T1.2) | `Sequence.spec` |
| `Shared/InputMap`, `Shared/Config/Input` | shared | Physical input to semantic action to request; bindings as data (T1.2) | `InputMap.spec` |
| `Shared/Device`, `Shared/Config/Device`, `Client/DeviceClass` | shared, client | Desktop, Tablet or Phone from touch, keyboard, mouse and viewport; the HUD preset each starts with; presentation only, never sent to the server (N1) | `Device.spec`, Studio device emulator |
| `Shared/LightCombo`, `Shared/Config/LightCombo` | shared | One fighter's combo: which stage a request starts, the held request, when a hit lands; stage data (Temporary) | `LightCombo.spec` |
| `Shared/Block`, `Shared/Config/Block` | shared | Blocking: its Fighter action (held, no recovery, cooldown), which hits a block stops (an arc in front of the defender), what is left of them; numbers (Temporary) | `Block.spec`, `Fighter.spec` |
| `Shared/Dash`, `Shared/Config/Dash` | shared | The dash's rules: its Fighter action, direction, plan (distance and speed from how far the way is clear), overshoot correction; numbers (Temporary) | `Dash.spec` |
| `Server/Movement` | server | The Roblox half of the dash: the sweep for walls, one bounded `LinearVelocity`, stop on stun or death, the check at the end | Studio S10 |
| `Shared/Hit` | shared | Who a melee wedge reaches: range, angle, height, nearest first | `Hit.spec` |
| `Server/HitDebug` | server | Studio-only drawing of hit wedges; never read by combat | Studio S9 |
| `Shared/Published` | shared | Which of a fighter's replicated attributes changed since the last write, so only those are written (W0) | `Published.spec` |
| `Shared/Status`, `Shared/Config/Statuses` | shared | Timed marks on a fighter that hurt while they last (Burning, Shocked, Chilled, Dazzled): apply, refresh; data (Provisional) | `Status.spec`, `Config.spec` |
| `Shared/Abilities`, `Shared/Config/Abilities` | shared | Ability data and its check; slot to ability; the Fighter action a cast costs (Provisional, M5) | `Abilities.spec` |
| `Shared/AbilitySweep` | shared | Where an ability is and who it reaches: equal slices checked when their far end arrives; a Projectile stops at the nearest fighter, a Wave reaches each once | `AbilitySweep.spec` |
| `Shared/Presentation` | shared | What clients are told: the attribute names and server-time values for ability ready-at and status ends, and the events (`Cast`, `Launch`, `Hit`...) with their check | `Presentation.spec` |
| `Server/Elemental` | server | Per fighter: the cast, effects in flight, statuses, Burning ticks; it asks `Combat` (a `World`) for positions, walls and the damage path (W3) | `Elemental.spec`, Studio S12 |
| `Server/Actions` | server | `ActionRequest` handler: sequence gate, then the action's executor | Studio S8 |
| `Client/Input`, `Client/Requests` | client | Read devices; number and send requests; `Input.start` returns `Controls` so on-screen buttons share the one intent path | Studio S8 |
| `Shared/HeldActions` | shared | Which actions on-screen controls hold and who holds them: first press and last release send, a control that goes away lets go (N2) | `HeldActions.spec` |
| `Client/Feedback/FeedbackController`, `Client/Feedback/CameraFeel`, `Shared/FeedbackLook` | client, shared | Draw what the server publishes (CombatHappened events, Combat* attributes): wind-up, swing and dash streaks, flying wave, hit flash and sparks, shove burst, Burning flame, a small grey puff for a cancelled cast. Local parts and emitters only (no asset IDs, no sound), capped at 60, removed with the character. CameraFeel nudges only the local `Humanoid.CameraOffset` (about 0.35 studs at most, gone within 0.15 s, off when the player's `ReducedMotion` attribute is true) and never the camera's CFrame. The HUD (2D) is `Client/Hud`, Developer 2's | Studio S14, S16 |
| `Server` (init) / `Client` (init) | both | Entry points; set `ServerReady` / `ClientReady` | Studio S2-S3 |

Planned module areas, added only when a task needs them: Movement, Elements (kit runtime),
Physics, Camera, Animation, Interface.

## 4. Authority boundaries

| Server decides (authoritative) | Client may do |
|---|---|
| Health, damage, death | Collect input and send intent |
| Combat state and transitions | Predict its own animation and movement start |
| Ability availability, cooldowns, resources | Render HUD from replicated state |
| Hit detection and validation | Camera presentation |
| Knockback and dash distance limits | Cosmetic prediction, corrected by the server |
| Match outcome, rewards, progression | — |

A client prediction that the server rejects is rolled back on the client; the server never adopts a
client result.

## 5. Network contract (built: pipeline; design: combat remotes)

All remotes are declared in `src/shared/Net/Contract.luau` (the only declaration site).
`Server/Network` is the only creation site: one RemoteEvent per entry in `ReplicatedStorage.Remotes`.
Replication is not atomic, so a client can see the folder before its children; clients
`WaitForChild` each remote they use.

**Naming.** PascalCase. Client-to-server remotes are requests named `<Thing>Request`
(`ActionRequest`). Server-to-client remotes are facts named `<Thing>Changed` or `<Thing>Happened`
(`StateChanged`).

**Direction.** Client-to-server requests never get a direct reply. The server answers through state
(attributes, replicated values) or a server-to-client event. RemoteFunctions are not used: a client
can stall them, and the server must never wait on a client.

**Pipeline for every client-to-server request** (`Server/Network`):

1. Rate limit per player (token bucket, `perSecond` and `burst` from the contract). Over the limit:
   drop.
2. Validate the payload shape (`validate`): plain table, only known keys, enums, integer ranges, no
   NaN or infinity, no metatables. Invalid: drop.
3. Dispatch to the one registered handler (`Network.handle`). No handler yet: drop.
4. The handler validates against server state: alive, `CombatState.canTransition`, cooldown, range.

Dropped requests get no reply and are not logged per request (logging would be a spam vector). In
Studio only, each RemoteEvent counts outcomes in attributes `Accepted`, `Throttled`, `Invalid`,
`Unhandled` so a human can observe the pipeline (STUDIO_TEST_PLAN S6).

Validators run on the value *after* Roblox deserializes it: metatables are already stripped and
mixed or non-string table keys may already be converted. They stay defensive anyway.

**Sequence numbers (built, T1.2).** Requests carry `seq` (integer). `Shared/Net/Sequence` keeps the last
accepted `seq` per player and drops anything not greater: duplicates, replays and late requests (a reliable
`RemoteEvent` does not reorder, but the contract does not depend on that). It never locks a legitimate
player out for good: after 30 s (Temporary) without an accepted request the next one is accepted whatever
its number, and the baseline restarts from it, so a client whose counter fell behind recovers. The client's
counter starts at 1 with its script and lives as long as the player is in the server; the server's state
lives exactly as long, so a respawn resets neither. The server removes it on `PlayerRemoving`. A request
the gate accepts is not yet allowed to act: the executor still checks the fighter's state.

**Payloads.** Plain tables with string keys. Vectors are sent as Roblox `Vector3` and validated for
finite components and magnitude. Strings are enums, never free text.

**Ownership and cleanup.** Per-player network state (rate buckets, last `seq`) is removed on
`PlayerRemoving`. A player who leaves mid-action has all their effects ended by the server.

**Reliability.** Gameplay requests use reliable `RemoteEvent`. `UnreliableRemoteEvent` is reserved for
cosmetic, high-frequency server-to-client updates where a lost packet does not matter.

**Declared now:** `ActionRequest { action: LightAttack | BlockStart | BlockEnd | Dash | Ability, seq,
dx?, dz?, slot? }`, 20/s, burst 10 (Temporary values). `dx` and `dz` (each from -1 to 1, together, and only on a
`Dash` or an `Ability`) are the direction the player is moving or aiming in; the validator rejects them anywhere
else, as NaN, infinite, out of range, or alone. `slot` (an integer from 1 to `Contract.MAX_SLOT`, Provisional) is
required on an `Ability` and rejected on every other action; the slot-to-ability list is the fighter's style's `loadout` in `Config/Styles` (the Inferno Brawler's three, D-022; `MAX_SLOT` is 3). An ability with `knockbackStuds` pushes a surviving, unblocked, stunned victim through `Server/Movement` (the dash's constraint); no remote and no ownership change.
`Combat.ability` is the executor of `Ability` (registered in `src/server/init.server.luau`). Phase 1 adds server-to-client remotes when a feature that needs one
exists; the dash needs none (it publishes the character attribute `CombatDashDirection`).

## 6. Combat state (built: rules and the fighter lifecycle; design: the actions)

One state per character, held by the server (`CombatState.State`):

`Idle, Attacking, Recovering, Blocking, Dodging, Dashing, Sliding, Casting, Charging, Stunned, Dead`

**Not states:** `Moving` and `Airborne` are independent properties read from the Humanoid, so they
combine freely with any state (an airborne attack, a moving block). Aerial actions are an `Attacking`
or `Casting` state while airborne, not separate states.

Legal transitions (`CombatState.TRANSITIONS`, PROVISIONAL D-006):

| From | To |
|---|---|
| Idle | Attacking, Blocking, Dodging, Dashing, Sliding, Casting, Charging, Stunned, Dead |
| Attacking | Attacking (next combo hit), Recovering, Stunned, Dead |
| Recovering | Idle, Attacking (buffered combo), Stunned, Dead |
| Blocking | Idle, Stunned (guard break), Dead |
| Dodging | Recovering, Dead (a dodge is not stunnable) |
| Dashing | Recovering, Sliding (down out of it, with its speed), Stunned, Dead |
| Casting | Recovering, Stunned, Dead |
| Sliding | Idle (run out, or jumped out of), Attacking, Blocking, Dashing, Casting, Stunned, Dead |
| Charging | Recovering, Stunned, Dead |
| Stunned | Idle, Stunned (refresh), Dead |
| Dead | Idle (respawn only) |

Rules for the runtime (Phase 1):

- **Interruptions.** A hit that stuns moves any interruptible state to `Stunned`; it cancels the
  current action, its pending hits and its effects.
- **Recovery.** Every action except `Blocking` and `Sliding` ends in `Recovering` for a short time from config, then
  `Idle`. Releasing a block returns straight to `Idle`.
- **Input buffering.** The server accepts one buffered request in the last part of `Attacking` (built for
  light attacks in T1.3, section 6) and starts it when the swing ends if still legal. Window lengths are config.
- **Cancels.** Only the transitions in the table. A light attack may cut the recovery of a dash or an ability
  (D-021). One more, Provisional (D-022): a light attack of stage 1 to 3 that connected (damage applied, not
  blocked) opens a one-shot window for the rest of its recovery, in which Ignition Fist (`cancelsRecovery`) starts
  at once. The server alone decides it (`LightCombo.connected` and `cancelRecovery`, then
  `Fighter.startFromRecovery`); the table is unchanged. No window after a miss, a block or the final stage; a
  stun, a death, a new swing, a block, a dash or another ability close it. Nothing else cancels.
- **Death.** Any state goes to `Dead`: the server ends all owned effects, clears buffers and cooldown
  timers it no longer needs, and stops accepting requests.
- **Respawn.** A new character starts in `Idle` with fresh state; nothing from the previous life
  survives except match-level data.

**Built in T1.1 (`Shared/Fighter`, `Server/Combat`).**

- `Fighter` is a plain table: health, state, when the state ends, recovery time, cooldown end times.
  It is pure and takes `now` as an argument. Functions: `new`, `update`, `canStart`, `start`,
  `startFromRecovery` (only inside `LightCombo`'s cancel window), `release`, `stun`, `damage`, `kill`. An action is described by an `ActionSpec` (state, active time, recovery time, optional
  cooldown key and time) that later tasks build from Config; `Fighter` invents no numbers.
- Timed states: an action's active phase ends in `Recovering`, then `Idle`. A stun ends in `Idle`. All
  timers are settled lazily by `update`, which every time-taking function calls first; it is idempotent
  and `now` never runs backwards.
- Refusals are `dead`, then `state` (the transition table), then `cooldown`. A refused start begins no
  action and no cooldown; it still settles timers that already ended.
- `Server/Combat` never trusts the Fighter alone: `Humanoid.Died` can arrive after the Health write that
  caused it, so `damage` and `startAction` first treat a dead Humanoid as a dead Fighter.
- `Server/Combat` holds one `Fighter` per player with a living character, created when the character
  appears, killed on `Humanoid.Died`, dropped on `CharacterRemoving` and `PlayerRemoving` with its
  connections (the shared timer is re-armed for whoever is left). Respawn is Roblox's own; a new
  character means a new `Fighter`, and everything due before it appeared is settled first.
- Every fighter's character carries `CombatFighterId`, its slot id (the UserId), written once per life, so a
  client can find the character an event's `who` names. A **Studio training dummy** (`Server/TrainingDummy`,
  CombatDebug `dummy`, STUDIO_TEST_PLAN S18) is the same `Fighter` with no Player: its entry is keyed by its
  Model, its id is negative (from -1000001 down, clear of Studio's test-player UserIds), its body sits in
  `Workspace.TrainingDummies` with server-owned physics, it has no Awakening state and never acts, and its
  defeat runs the same `die()`; 3 s later the body is replaced by a fresh one with a fresh `Fighter`.
- **Health of record is the Fighter, not `Humanoid.Health`.** The server mirrors the Fighter to
  attributes on the character (`CombatState`, `CombatHealth`, `CombatMaxHealth`) for the HUD and for
  Studio checks. A lethal hit sets `Humanoid.Health = 0` so Roblox runs the death and respawn it
  already has. The stock health bar does not follow CombatHealth.
- One `task.delay` for the whole server, armed for the soonest moment anything is due and re-armed after
  every change (built in T1.3, section 6). No per-frame loop.
- Not built when T1.1 was written (built since: combos and one held request in T1.3, blocking in T1.5). In Studio only, `ServerStorage.CombatDebug` (a BindableFunction) lets a
  human call `damage` and `act` from the server Command Bar (STUDIO_TEST_PLAN S7). Its command `selftest`
  runs the Studio-only harness in `src/server/SelfTest/` (STUDIO_TEST_PLAN SA): `Report` (pure, tested in Lune)
  tallies passed, failed, skipped and inconclusive checks; `Fixture` gives each test an isolated, cleaned-up
  Context; the `*Checks` modules hold the checks. The harness is required only when a human invokes it.

**Built in T1.2 (`Shared/Net/Sequence`, `Shared/InputMap`, `Server/Actions`, `Client/Input`, `Client/Requests`).**

- Layers, each knowing only its neighbours: physical input (`Client/Input`, reads the devices) -> semantic
  action (`Shared/InputMap`, from `Config/Input`) -> numbered request (`Client/Requests`) -> payload checks
  and rate limit (`Server/Network`) -> sequence gate and dispatch (`Server/Actions`) -> executor ->
  `Server/Combat` and the Fighter. No other code names a key.
- `Server/Actions` is the single handler of `ActionRequest`. A combat task registers one executor per action
  with `Actions.register`; an executor takes the player, decides against the Fighter and returns whether the
  request was accepted: started, or (T1.3) held for the end of the current swing, in which case a later stun
  can still stop it from ever starting. A valid request with no executor is dropped. In Studio only, the outcomes `Executed`,
  `Refused`, `Stale`, `NoExecutor` are counted on the RemoteEvent for S8.
- Bindings are data (`Config/Input`, Provisional defaults) and `InputMap.new` rejects a configuration
  with two actions on one input, an unknown device, or a request that is not in the Contract. Keyboard,
  Mouse and Gamepad are valid devices; touch will call the semantic actions directly. A hold action reports
  a release for every press it reported.
- T1.2 registered one executor, `LightAttack`, with a Temporary single attack so the whole path could be seen
  in Studio; T1.3 replaced it with the combo.

**Built in T1.3 (`Shared/LightCombo`, `Shared/Hit`, `Server/Combat`, `Server/HitDebug`).**

- **One combo per fighter.** `LightCombo.Memory` sits beside the Fighter in `Server/Combat`'s entry, so a new
  life (a new entry) starts at stage 1 with nothing pending. All numbers are in `Config/LightCombo`
  (Temporary): per stage damage, startup, active, recovery, stun, range, wedge angle and height; and the
  continuation window, the hold buffer, the target cap and the cooldown after the final stage.
- **A stage.** `Attacking` for startup + active; the hit is evaluated **once**, at the end of startup, so one
  swing can never hit twice. Then `Recovering`. The next stage may start once the swing ends and continues
  the combo for `continueWindowSeconds` after that, cutting recovery short; later it is stage 1 again. After the
  final stage the Fighter's cooldown (key `LightCombo`) keeps a new combo from starting for its recovery plus
  `finalCooldownSeconds`.
- **Input buffering.** A request in the last `bufferSeconds` of a swing is held (one slot) and starts the
  instant the swing ends. It is checked again when it fires: a stun, death or respawn drops it, and nothing
  else queues. A request earlier than that, during the final swing, or with one already held is refused.
- **One owner of time.** Every entry point of `Server/Combat` first runs `sync`, which brings **all** fighters
  up to date together: `LightCombo.advanceAll` finds the soonest due moment across them, advances every
  fighter to it, resolves the hits that landed at that moment (all of them, in player id order: a trade is
  a trade), and repeats. A kill or stun at one moment therefore cancels what the victim had pending for later,
  and no hit lands after something that happened after it. One timer for the server wakes the next due moment
  and is re-armed after every change. A stun or death calls `LightCombo.interrupt`; `advance` also notices an
  unreported one when it next runs, even a stun that has already ended, so a pending hit or held request
  cannot outlive it. Positions are read when a hit is resolved (a frame or so after its moment).
- **Hit resolution.** At the hit moment the server takes the attacker's root position and facing and the
  other living fighters' root positions (a loop over the few registered fighters, not a world query),
  `Shared/Hit` picks the targets (not the attacker, not the dead, wedge and height tolerance, nearest first,
  capped), and each target takes the stage's damage and, for a stunning stage, a stun that also ends their own
  combo. -- shortcut: root to root ignores body size; no knockback or hit reaction yet.
- **Debug.** `HitDebug` draws the wedge in Studio only when `workspace` has the attribute `ShowHitboxes`
  set; it creates short-lived, non-colliding parts and nothing reads them.

**Built in T1.4 (`Shared/Dash`, `Shared/Config/Dash`, `Server/Movement`, `Server/Combat`).**

- **Request.** `Dash` carries the direction of the player's movement input (camera-relative, so a world
  direction) and nothing else: no distance, no time. The server normalizes it on the ground plane; with no
  aim, or one too small to point anywhere (standing still, a stick at rest), it dashes the way the character
  faces. A malformed aim (not a number, out of range, one component without the other) never gets that far:
  the contract drops the request.
- **Rules.** A dash is a Fighter action: `Dashing` for `durationSeconds`, then `Recovering`, on its own cooldown
  that runs from the start. It starts only from `Idle`: not while attacking, recovering from an attack,
  stunned, dead or already dashing (the transition table is unchanged: dash-cancels stay a Phase 2 decision).
  A light attack may follow a dash as it recovers (the table lets `Recovering` go to `Attacking`) and is
  stage 1: starting a dash ends the combo. Death, stun and a character leaving stop the movement.
- **Distance.** Before it starts, the server sweeps a body-sized box ahead (other characters never shorten the
  planned distance: the dash stops at a fighter by the engine's collision, DECISIONS D-020, not by the sweep). The sweep starts one body width behind the character, because `Blockcast` ignores what its box
  already overlaps at the start, which would let a dash begin against a wall that only touches the front of
  the box. A wall shortens the dash to stop `wallSkinStuds` short, at the same duration and so a lower speed;
  a wall that leaves less than `minDistanceStuds` refuses the dash with no state change and no cooldown.
  -- shortcut: a wall at a shallow angle that only grazes the start box is still ignored, because the pull-back
  moves the box only a little away from it; the engine's collisions stop the character at it and the end check
  bounds where it can finish. Studio S10-3 observes this; a directional overlap check is a later refinement.
- **Movement.** One `LinearVelocity` on the root, created by the server and simulated by the character's
  owner (the engine's own collisions still apply). Force is bounded to `mass * maxSpeed / forceRampSeconds`
  (`maxSpeed` is the free dash's speed, for every dash: a dash that stops short of a wall has a lower target,
  and a force bounded by that would lose to the Humanoid's ground friction), horizontal only, so the
  character's real speed lags the target by up to that ramp. The target is constant,
  then eases linearly to zero over `exitSeconds`, aimed at the Fighter's own deadline (an absolute time, so
  the schedule cannot drift; the character's real speed still follows the target within the force bound, so a
  late scheduler or a resisting wall can delay the actual stop), and the constraint is destroyed. No impulse.
  If a stun interrupts, the same ease-out runs from where it is, never past that deadline. A character that cannot be driven (its assembly is anchored, which
  would make the force limit unbounded, or its mass is not a usable number) is refused. The constraint is
  built switched off before the Fighter commits and enabled after, so a failure while building it leaves no
  state, cooldown or combo changed. -- shortcut: that nothing is left moving after the exit, in particular
  after an airborne dash or an interruption, is measured in Studio (S10), not guaranteed by the code.
- **Check.** At the end the server compares the character's position with the line the dash was sent
  along. Ending beyond the planned distance, behind the start or off the line by more than
  `overshootToleranceStuds` puts it back on that line (never along the displacement, which could point into
  a wall), keeping its vertical velocity. -- shortcut: one check at the end, not along the way, and the owner
  may still be simulating when the server looks; a general anti-exploit pass is later work.
- **Presentation.** Nothing in the authoritative dash depends on it. While `Dashing`, the character attribute
  `CombatDashDirection` (a unit Vector3) and the replicated `CombatState` tell a client what to show.
  -- shortcut: no animation, camera or sound yet; those read these attributes when they exist.

**Built in T1.5 (`Shared/Block`, `Shared/Config/Block`, `Fighter.release`, `Server/Combat`).**

- **Request.** `BlockStart` raises the block and `BlockEnd` lowers it; neither carries a payload (the
  validator rejects `dx` and `dz` on them). The client sends `BlockStart` on press and `BlockEnd` on release,
  and releases everything held when the window loses focus (`Client/Input`). Both go through the same
  sequence gate as every action. If the network delivers a release (sequence 12) before its press (11), the
  gate accepts the release, the executor finds nothing to lower and counts it `Refused`, and the press then
  arrives as `Stale` and is dropped: the block is never raised (`Block.spec` has a test for exactly this). A
  release that is lost or throttled leaves the guard up until `maxHoldSeconds`.
- **Rules.** Blocking is a Fighter action with no recovery, started from `Idle` only and on its own cooldown
  from the press (a tap cannot be repeated at once). It ends by release (`Fighter.release`, which does
  nothing in any other state), by a stun (a guard break: the table's `Blocking` to `Stunned`), by death, or
  at `maxHoldSeconds`, so a release that never arrives (a lost packet, a crashed client) cannot hold a guard up
  forever. Raising a block ends the combo, like a dash. No attack, dash or ability starts while it is held.
- **Mitigation.** When a hit lands (`Server/Combat.resolveHit`), `Shared/Block.blocks` asks whether the victim
  is `Blocking` and the attacker is within `halfAngleDegrees` of the way the victim faces, on the ground plane
  (height is not part of the arc; whether the hit reaches the victim at all, height included, is `Shared/Hit`).
  If so the hit does `damageMultiplier` of its damage and, with
  `blocksStun`, none of its stun. A hit from outside the arc does full damage and its full stun, so a stunning
  blow from behind breaks the guard. An attacker at the defender's own ground position counts as in front;
  anything not finite is never blocked. The state read is the victim's at the hit's own instant (the global
  stepping of section 6), so a block that ended or was broken at that moment does not block it. Two hits at
  the same instant resolve in attacker-id order, so a stunning blow from behind breaks the guard for the hits
  resolved after it and not for those before it; that order is deterministic but arbitrary. A press counts from
  when the server accepts it: one that reaches the server after a hit's moment does not block that hit, and
  network latency is not compensated.
- **Not built:** guard meter, parry, perfect block, movement penalty while blocking, blocking projectiles or
  areas. None is specified yet; each would need its own design before it is added to `Config/Block`,
  `Shared/Block` and the hook in `resolveHit`.
- **Spec check.** `Fighter` refuses a `Blocking` spec with a recovery when an action starts (the table sends
  `Blocking` to `Idle`, never to `Recovering`), so a hand-built spec like that is a programmer error at its
  first use rather than an illegal transition. `Block.spec` always has no recovery, and `Block.check` validates
  the configuration at startup.
- **Where the rules run.** `Combat.blockStart` calls `Block.raise` (start the Fighter action, then end the combo)
  and `resolveHit` calls `Block.resolve` (whether the block stops this hit and what is left of it), so
  `tests/Block.spec` exercises the same code that the server runs. What remains in `Server/Combat` is the
  Roblox part: reading positions, writing `Humanoid.Health`, stopping the dash movement. Two hits at one
  instant resolve through that adapter, which the tests mirror but cannot run; Studio S11-3 covers a stunning
  blow from behind, not two attackers landing together.
- **Presentation.** The replicated `CombatState` attribute (`Blocking`) is all a client needs.
  -- shortcut: no animation, sound or hit feedback yet.
- -- shortcut: the defender's facing is its character's orientation, which its owner turns like any other
  turn; a limit on turn rate is later work. The attacker's position is read when the hit lands, not at
  the swing's start.

## 7. Elements and kits (built: data; design: runtime)

An element is data (`Config/Elements`): id, display name, identity, palette, kit (passive, 4 abilities,
ultimate). Later fields, added when they have real content: ability definitions (cost, cooldown,
cast time, hit shape), animation, VFX and audio references.

One combat system runs every kit. An ability definition will name shared building blocks (projectile,
area, dash-strike, self-buff) with parameters; an element adds behavior only through its definitions
and, if truly unique, one small module of its own. Adding an element must not change the combat core.

The elements are Fire, Lightning, Ice and Light, one to a class (D-042).

## 8. Reactions (retired)

There are none: Steam and the Water kit were removed (D-042). The number stays, so that later sections keep theirs.

## 9. Controlled physics (design)

Lessons from the previous project, recorded so they are not repeated (its code is not reused): a dash
driven by an unbounded force launched players across the map when it hit rigs or props, and kept
momentum after an airborne hit.

- **Dash (built in T1.4, section 6):** bounded force (scaled by character mass), sweep ahead with a
  body-sized shape so walls stop it short, other fighters stop the dash by collision, not by the sweep (D-020), an eased exit, and the
  server caps distance and duration.
- **Knockback:** server applied, bounded speed and duration, never stacks beyond a cap.
- **Props:** only designated props are physical. Decorative parts are anchored.
- **Debris and cosmetic physics:** client-only, never affect gameplay, own collision group, lifetime
  and count limits.
- **Cleanup:** every force, constraint and temporary part has an owner that removes it on end, death
  or leave.

## 10. Camera (design)

One client `CameraController` owns `workspace.CurrentCamera`. Other systems request modes (standard,
combat framing, lock-on, dash, ability, ultimate) with a priority; the controller blends and always
restores the previous mode when a request ends, the character dies or respawns, or a request owner
is destroyed. Shake and FOV punches go through it and respect a **reduced motion** setting (when on:
no shake, no FOV punch). Works with mouse, touch and gamepad. No cinematic cameras before Phase 6.

## 11. Animation (design)

R15 only (PROVISIONAL D-013). An `Animation` config maps clip keys (idle, walk, run, dash, combo hits,
block, dodge, abilities, aerial, ultimate) to uploaded asset IDs and timing markers. Clips are
original. Editable sources live in `art/animations/`; a scripted Blender pipeline (Python, run with
`blender --background`) is the target so routine exports need no manual Blender work. No ID enters
config until a human uploaded the clip and it was verified in Studio.

### 11a. Presentation runtime (built on `go/phase2-inferno-identity`, never run in Studio; D-024)

One event router: `Feedback/FeedbackController` checks each `CombatHappened` event once and hands it to the world
feedback, `Feedback/Imbue` (Fire on the limbs, cues from pure `Shared/Imbuement` and `Config/Imbuement`),
`Animation/AnimationController` (cues from pure `Shared/AnimationCues` and `Config/Animations`, local character
and training dummies only, every id nil) and `Feedback/CameraFeel`. `Feedback/Rig` makes the `EA_*` attachment
points; `Feedback/Fighters` finds a character by fighter id (players first, then `Workspace.TrainingDummies` by
`CombatFighterId`) and owns the per-player connections. Details: [ANIMATION_INTEGRATION.md](ANIMATION_INTEGRATION.md),
[DEVELOPER2_PHASE2_HANDOFF.md](DEVELOPER2_PHASE2_HANDOFF.md).

### 11b. Elemental Energy (built on the same branch, never run in Studio; D-023)

Pure `Shared/Energy` (value, charging, regeneration by time only, spend all or nothing, rewards, `fullAt`,
`predict`) and `Config/Energy`; one Energy per life in `Server/Combat`'s Entry. Abilities check and pay at the
instant the cast starts; `ChargeStart`/`ChargeEnd` (R) drive the `Charging` combat state; `settleCharge` ends a
charge the Fighter left or that is full, gives the WalkSpeed back and emits `ChargeEnd`. Published only on
non-regeneration changes (`CombatEnergy`, `CombatEnergyAt`, `CombatChargeGainAt`); clients predict the rest.
shortcut: `ChargeEnd`, like `BlockEnd`, shares the action rate limit, so a release thrown away by a player's own
request flood leaves the charge running until full or 10 s.

### 11c. Fighting-style presentation profile (Phase 2.5, Provisional; D-025)

`Config/Style` is the one place a style says how it sounds, moves and shows beyond its abilities: locomotion
thresholds, sound slots, mesh effects, trails. The single event router (`Feedback/FeedbackController`) hands each
event to Imbue, Sounds, Effects and the AnimationController; `Shared/StyleCues` and `Shared/Locomotion` are the pure
rules, tested in Lune. Presentation only, client side, no new remote. Asset inventory:
[PHASE2_5_ASSET_INVENTORY.md](PHASE2_5_ASSET_INVENTORY.md).

## 12. Interface (design)

Built, never run in Studio (D-029). `Hud/Hud` builds one screen per session and steps small widgets
(`Hud/Widgets`: vitals bottom left, ability plates bottom right, Awakening line, compass, banner, telemetry). A
widget reads the current character each frame, so a respawn has nothing to rebind. What a widget shows is worked out
in pure modules (`SlotModel`, `CompassModel`, `Spring`, `HudLayoutModel`) and tested in Lune.

- **One input path.** `Client/Input` and the touch controls end in `Client/CombatActions`, the only client module that
  turns an action into a request. On touch the ability plates are the buttons.
- **Menus** (`Settings/SettingsPanel`, `Hud/TravelPanel`, `Hud/LayoutEditor`, `Hud/PhotoMode`) share `Hud/Panel`:
  one open at a time, debounced. Travel and photo mode close when combat starts (`Shared/CombatLock`).
- **Settings** are data in `Config/Settings`; the panel is drawn from it, `SettingsRules` cleans them on both sides,
  and `ProfileService` saves them. No setting changes a combat result.

### 12a. World (built, never run in Studio; D-029)

The valley is static. `World/Builder/Zones` make it once, and the result is stored in the place, so a server adopts it:

| The place was made by | A server start then |
|---|---|
| `lune run build` | uses the parts as they are and writes the ground from `ServerStorage.ValleyLand` (`Builder/LandCode`) |
| `World/Bake`, run once in Studio's Edit mode | uses parts and ground as they are |
| neither, or an older `WorldConfig.VERSION` | builds everything, which takes several times as long; the Output says so |

Terrain's own saved form is private to Roblox, so the build does not write it: a wrong byte would make a place Studio cannot
open. Raise `WorldConfig.VERSION` whenever a builder's output changes. Objects that stand in the way of a world built at start
are moved to `ServerStorage.ReplacedByValley` for that session, never deleted.

Streaming is off: clients download the whole valley behind the loading screen (`Menu/LoadingScreen` and `Client/World` wait for
`game:IsLoaded()`), and after that nothing pops in and nobody falls through ground that has not arrived. What keeps it cheap:
every part is anchored; none fires touch events; scenery is invisible to rays; nothing under 2.65 studs casts a shadow; small
trim is sorted into 96-stud cells that `World/AmbientCulling` takes out of the client's world far away, two a frame at most.
`tests/WorldBuild.spec` holds all of it, the part budget, and that every road can be walked.

The land (`Shared/World/WorldShape`): the shrine on its hill in the middle, a realm on each road (Caldera, Cascades, Skybreak, Colosseum), a
biome in each corner (Frost, Fen, Dunes, Hollow), and behind the four realms the outlands (Moor north, Mere east, Vale south,
Flats west), joined to the corners by a ring road. The containment ring stands 672 studs out along a road, about 940 in a corner. How the realms are set into it: 12q. Prop damage, seals,
wind, shrines, treasures and travel are server services; the client draws them from attributes on tagged instances.
Client budgets (scars, debris, lights, emitters, small trim) come from `World/QualityPresets` through `World/Quality`.

### 12b. Audio (built, never run in Studio)

`Audio/Mixer` owns the sound groups and the ducking; `Audio/Footsteps` picks a voice from the ground's material;
`Audio/Beds` plays the loops. `Audio/MusicDirector` moves the music's layers and its drum with the fight (`MusicModel`), and
`Audio/PathAudio` looks 150 to 400 ms ahead of the local fighter, so a footfall, a landing and a blow are heard on time. A
slot without an uploaded id borrows a reported sound: [ASSET_SLOTS.md](ASSET_SLOTS.md) (`lune run slots`). Every cue, where it
is played and what it still needs: [AUDIO_AUDIT.md](AUDIO_AUDIT.md) (`lune run audio`).

### 12d. Classes, knockouts, duels and the shrine (built, never run in Studio; D-030)

- **Classes.** `Config/Classes` lists the four; `Config/ClassKits` holds the three new kits in the same schema as the
  Inferno Brawler's. `Server/ClassService` switches one (never in a fight), `ProfileService` keeps a save for each. Poses come
  from `Animation/ClassClips` (`<Class>.<Clip>` through `ClipFamilies`), sounds from `Audio/ClassVoice`.
- **Other players' bodies.** Joints do not replicate, so `Animation/RemoteAnimator` poses them on each client from the
  events and attributes everybody gets, less often far away.
- **Knockouts.** `Combat` says who fell and to what; `Server/KoService` sends one message (`KoHappened`) with the fall and
  the card; `Server/Ragdoll` drops the body and `Server/Respawn` is the only thing that brings anybody back.
- **Duels.** `Shared/DuelRules` is the whole duel as pure steps, `Server/DuelService` moves bodies and pays,
  `DuelChanged` tells everybody. `Server/ClashService` and `Shared/ClashRules` hold a clash; combat is asked to `shove`, never
  written to. `Server/HubService` has the chalk rings, the training floor, the gong and gestures.
- **Observers.** Services that only listen use `Combat.observe`; they cannot change an outcome.

### 12e. Weather and the tornado (built, never run in Studio; D-030)

`Server/World/WeatherService` picks the weather and publishes the Workspace attribute `Weather`.
`Shared/World/WeatherCycle.apply` bends a biome's mood with it, inside `Biomes.LIMITS`. A tornado is a seed, a place and a
start time: `Shared/World/TornadoRules` gives its position to the server, which pulls (`TornadoService`), and to clients,
which draw. `AdminRequest` carries the command; `Server/AdminService` decides by the sender's UserId (`Server/AdminConfig`).

### 12f. Pools, the guard and what ends together (built, never run in Studio)

| Ring or pool | Most | Owner |
|---|---|---|
| Moving effect parts, ghosts too | 77, 132, 220, 260, 560 by preset | `Vfx/FxParts` |
| Ribbons; lights thrown by effects | 0 to 90; 0 to 14, by preset | `Vfx/BeamFx`; `Vfx/FxLights` |
| Marks that still smoke | 0, 0, 0, 6, 16 by preset | `Vfx/Layers` |
| Ground cover; single leaves; lines on water | 0 to 6500; 0 to 4800; 0 to 46, by preset | `World/GroundCover`; `World/LeafDressing`; `World/WaterLife` |
| Damage numbers | 24 | `Vfx/DamageNumbers` |
| Crack sets | 8 (10 on Ultra, 20 on 100% computer), of up to 14 cracks | `Vfx/GroundFx` |
| Ground marks and footprints | 64 | `World/Synergy` |
| Scars; debris | 6 to 90; 12 to 200, by preset | `World/GroundScars`; `World/DebrisPool` |
| Bursts; rings | 4 emitters a kind; 10 | `World/FxPool` |
| Voices | 24 | `Audio/SfxEngine` |
| Spectators; walkers | 10 to 54; 2 to 8, by preset | `World/CrowdFx` |

The frame-rate guard first thins decoration (`Quality.relief`, after two and four slow seconds) and lowers the preset only
after six. Code that draws decoration multiplies by `Quality.extra()`; nothing a fighter must read may ask it.
`Shared/Cleanup` is the one way to end several things together, and `tests/Leaks.spec` plays an evening and fails on
anything left over.

### 12g. Identity, awakened movement and the answering world (built, never run in Studio; D-032)

- **Awakened movement.** `Config/UltModes` is the data, `Shared/UltModeRules` the pure rules, `Server/UltModes` the bodies. It
  steers a flying body with one bounded LinearVelocity and tells `MotionGuard`; on foot a mode is `Combat.setPace` and a hip
  height. Beats are reckoned from `UltModeAt` and the server's clock, so no message carries them; the specials are `UltMove`
  events. `Vfx/UltModeFx` draws, `Animation/UltStances` poses.
- **Standing still.** `Animation/ClassIdle` (pure) is how a class stands, in a fight and in peace; `Animation/Secondary` (pure)
  is the body's own weight over any pose. Both animators use both. `Vfx/IdleFx` adds the small signs.
- **Charging.** `Server/Combat` counts it and `Shared/Energy` says what it has given; `CombatActions` shows it from the press;
  `Vfx/ChargeFx` draws every class's.
- **Changing class.** `Server/ClassService` holds the fighter for the scene and publishes `SwapPhase`; `Vfx/SwapFx` plays it.
- **Sound from bodies.** `SfxController.at` hangs a sound on a point of the body (`Feedback/Rig`), `channel` lets one replace the
  last, `loop` keeps one. `SfxConfig.groupOf` sends each to `CharacterLocal`, `CharacterRemote`, `CharacterDistant`,
  `CombatImpacts`, `Footsteps`, `World`, `WorldAmbient`, `UI` or `Music`; `Mixer` draws the world back while its fighter is
  awakened or badly hurt.
- **The valley.** `Builder/Carve` cuts the survey under every slab before the ground is written; `Zones/Dressing` is built last
  and asks what is free. `World/ZoneReactions`, `World/MicroWeather` and `World/WayFx` are the clients' share, on the shared rings
  of parts (`Vfx/FxParts`, `World/GroundScars`), each with a cap.
- **Spectators.** `Server/RimService` and the galleries of `Zones/Arenas`; `Duel/RimFx` shows the plates.
- **The picture.** Only the scene's own light grades it. `Vfx/Cinema` works at the edges.

### 12h. After the first playtest (built, not yet run in Studio again; D-033)

- **Shimmer.** `Builder/Planes` finds every pair of visible faces that look the same way from planes closer than a given
  distance: block sides, wedges, cylinder ends and rounds. `Builder/Separate` runs it once everything stands and the ground is
  cut, and moves the lesser face of each pair by steps of 0.055 studs until none is left. Same order, no chance: same bake.
  `tests/WorldBuild.spec` runs the finder over the whole valley at 0.05 studs and expects nothing.
- **Dressing a body.** `Cosmetics/Dressing` acts at once on the `Look` attribute and on a new body, waits until every limb the
  look hangs on has arrived (`Dresser.ready`), and dresses again when a limb was replaced (`whole`) or recoloured (`tint`).
  `Shared/Cosmetics.changes` says limb by limb what another look would change.
- **Sound that is there in time.** `Audio/VoicePool` loads every recording at the start (`SfxConfig.recordings`, the Awakenings'
  first) and lends out Sounds that have theirs. A cue may be a *score* (`SfxConfig.SCORES`): several fixed takes on one bus with
  its own tone and room, counted as one voice (`AwakeningScore`, `ZoneScore`). `Audio/AwakeningVoice` plays the onset on the key
  press, and takes it back if the server has not confirmed within 1.5 s.
- **Sound that ends (D-034).** Every voice of a fighter holds a slot of that fighter's in `Audio/SfxController`: the `channel`
  the play names, or its cue. The next one takes the slot over. A voice id is used once, so it is the slot's generation, and
  anything put off for later asks whether its voice is still `current`. `Audio/SfxEngine` caps voices by cue, by category and in
  all, and ends the oldest, least important one. When a body leaves the game, `stopBody` ends what it hung, owned or held.
  `AwakeningVoice` also ends with a broken cast, a fall or the Awakening; `ZoneStinger` with its land, a blow or a duel;
  `Feedback/Sounds` ends the charge's hum and the breath of an interrupted cast. `VoicePool.lent()` is 0 when all is quiet.
- **Steps.** `Audio/Footsteps` counts a body's footfalls for as long as it lasts and sounds every other one
  (`FootstepModel.heard`), in the one slot `steps`.
- **Awakening cameras.** `Vfx/UltCameras` keeps every shot at or above `LEAST` and never aims it upward. `UltCameras.guard`,
  given a function that says how far the view is free, lifts a shot over what is in the way or draws it in.
- **Comfort.** `Hud/PeaceModel` (quiet HUD), `Hud/HitTick`, `Hud/Widgets/DamageArc`, the wait ring in `Hud/Rail`, and
  `CombatActions.onQueued / onSwing / activity`, which only report. Aim marks live in their own screen, `ElementalAim`, centred
  on the view and not under the top bar.
- **Duel history.** `ProfileSchema.duels` cleans, orders and caps it; `DuelService.record` writes one entry per duel to both.
- **Life.** `Audio/ZoneStinger`, `Vfx/IdleProps`, `FoliageSway.boop`, `Synergy.trail`, `World/HorizonFx`, and
  `World/DummyFaces` on the rules of `World/MoodModel`. All draw from the shared pools.

### 12i. The showcase preset and what it draws (built, never run in Studio; D-035)

- **The preset.** `QualityPresets.SHOWCASE` ("100% computer") stands after Ultra in `ORDER`. `Config/Settings` marks it `gated`:
  the arrows pass over it, `SettingsStore.set` refuses it, and only `SettingsStore.pass` with a `Shared/QualityGate` that was
  answered three times chooses it. `Settings/GateSheet` draws the gate, `Settings/ShowcaseStrip` the way back.
- **The guard** returns it unchanged. `World/Graphics` watches instead: `stallStep` (six seconds under 24 fps) offers the way
  back, and `frozen` (under 6 fps over the first 15 s, window in front) is the one case in which it goes back by itself. A device that is
  not a desktop draws a saved choice of it as High.
- **Light.** Every biome has a `rich` mood beside its own (`World/Biomes`); `BiomeController` blends the two by the preset's
  `cinema`, each under the weather. `LightingRig.focus` clears the horizon's blur in 0.2 s whenever `CombatLock` gives a reason or the
  camera is scripted; `LightingRig.pass` lets clouds dim the sun. Technology is the place's, one for every preset.
- **Trees.** `Builder/Flora` makes crowns of masses and fans in four tones on a forked frame. What decides where things stand is drawn from
  the common stream as often as before (`Kit.aside`), so nothing else in the valley moved.
- **Round the camera.** `World/GroundCover` lays cells of clover, ferns, moss, flowers, fallen leaves, twigs and pebbles where a
  ray meets bare Terrain; `World/LeafDressing` hangs single leaves on the nearest crowns, which `FoliageSway.hang` moves with
  them; `World/WaterLife` draws foam, low swells and glints. All client-only, all seeded by place, all in the pools of 12f.
- **Effects.** `Vfx/Layers` lays the seven beats of an effect round what a class draws already: `cast` (1 to 5), `hit` (6, 7),
  `residue` over a fresh scar, `gather` and `release` for an Awakening. It reads times and reach from the ability's config and decides
  nothing.

### 12j. The stable base (built, never run in Studio; D-036)

- **Poses that end.** `Animation/ProceduralAnimator` remembers a clip by the name it was asked for, so `stopClip` ends it whatever that name
  means by then. A clip that loops needs a reason: `LocalFighter` hands on the server's CombatState (`setCombatState`), and one that has had
  none for 0.6 s blends into the stance by itself. `Animation/RemotePoser` keeps what lies under a pose and gives it back.
- **Previews.** `Cosmetics/Mannequin.build` always gives a figure. What the window asks for is one wish with a number; once a frame the figure
  is brought to the newest. The body is asked for again until it is whole (`Shared/RigRules`), and a look that fails gives way to the plain one.
- **The shield.** `Feedback/GuardShield` draws it on every body whose CombatState is "Blocking" and nothing else keeps or ends it.
  `Feedback/GuardFx` goes on drawing what happens to a guard.
- **Footing.** `Shared/World/Footing` says, pure, where a body may arrive and which parts of a round can be walked. It asks a probe: rays in
  `Server/Teleport.arrive` and client `World/CrowdFx`, the built valley in `tests/support/BuiltWorld`.
- **In the background.** `World/Graphics` writes `Quality.away`; a loop of something that is only to be looked at is connected through
  `Quality.paced`. Loops that fight, move a fighter, hear a key or talk to the server are not.
- **Coming and going.** `World/Fading` lets a small part grow in and out and says how solid the edge of a preset's reach is (`band`);
  `GroundCover` and `LeafDressing` use it.

### 12k. The slide, the landing strike and the end of a duel (built, never run in Studio; D-037)

- **Slide.** `Shared/SlideRules` (numbers: `Config/Slide`) says how fast it is at each moment and how it bends; `Server/Combat.slide` decides
  whether one starts; `Server/Movement` drives the body with one bounded constraint whose speed and heading the server sets at every step.
  Leaving the state is what ends the drive (`settleSlide`): a strike, a guard or a jump keeps some of the speed for a moment, the rest none.
  On the client `CombatActions` shows the pose ahead of the server for 0.4 s at most, and `Vfx/SlideFx` lasts as long as the state does.
- **The orange trail.** `Vfx/EmberTrail` draws the Brawler's dash and slide from pooled parts and beams along the way the body really went.
- **Landing strike.** `Shared/LandingRules` watches a fall and says whether it was hard. The server watches every body itself
  (`Server/LandingStrikeService`), so the request carries nothing; `LandingWatch` runs the same rules on the player's own body to know what a
  press will be asked for as. `Combat.landingStrike` picks whom it reaches and strikes through the one hit path. A press that is no landing's
  is the light attack it would have been.
- **Over the edge.** `DuelRules.isOffFloor` is the one answer to "has this fighter left the ring", asked by the server and the client. While it is
  yes, no fall counts. When `DuelService` counts the ring-out it writes `RingOut` on the body and shelters it until the next round.
- **After a duel.** `DuelRequest` takes `Rematch`, `Leave`, `Requeue` (only from the offer) and `Unqueue`. A player in the quick queue waits
  wherever they are; the queue pairs the first two who are free. A recorded duel says whether it was decided over the edge (`ring`), which an older
  save reads as false.
- **While a duel lasts** `World/Graphics` raises `Quality.duel`, and what only dresses the valley is asked how far it reaches with
  `Quality.reach`. `Duel/EdgeFx` finds the edge of the floor from the arena's own parts; nothing of it is baked.

### 12l. Persons, marks and the wider valley (built, never run in Studio; D-038)

- **Persons.** `Config/Personas` is data: per class a palette, a face, hair and clothes in the block notation of the looks. `Cosmetics/Dresser`
  puts them on under whatever look is worn; a piece that armour covers is left out (`under`). `Dressing` tells it the mood (from the combat
  state) and the speed, and drops what is only seen from near (`fine`) with distance and preset. The server knows none of it.
- **Movement.** `ClassClips.WALKS` stands beside `GAITS`; `ClipFamilies.haste(speed)` says how much of a run it is. Only `Animation/` writes
  joints, as before. `Stagger` is held by the state *Stunned*, on the player's own body and on everybody else's.
- **On the floor.** `Vfx/FloorFx` has one figure per class, all with the same call, so an effect asks for `FloorFx.of(class)`. A figure ends where
  the reach does. What stays behind is `World/GroundScars`' (slots, fixed cap, oldest gives way); `ReactiveEnvironmentClient.sweep` marks the
  ground under an ability, at most once in 0.35 s for a fighter and 12 marks a second for all.
- **What grows.** `GroundCover` sows from a slow noise (`clump`): flowers together, ferns and mushrooms in hollows. Every piece is measured
  against `WorldShape.height` before it is laid, so none hangs over a terrace's edge. `World/Nooks` finds a place for each scene from the land
  itself, off every path, and makes its parts only near the camera.
- **What is far.** `World/Ridges` stands outside the valley's rim, takes its colour from `BiomeController`'s air and is no part of the bake.

### 12m. A valley that knows who is in it (built, never run in Studio; D-039)

- **Arrivals.** `World/Arrivals` shows a land with the first step into it, once per session (12w).
  It gives `CameraFeel.play` the frames and never touches the camera itself: the way is worked out and tried (`path`, `fits`) before the
  camera is asked for. A press of any key (`init.client` calls `skip`), a step, a blow or a duel ends it. The gestures are
  `Animation/PlaceClips`: `Arrive`, `AtHome` and `AtOdds` for each class.
- **Affinities.** `World/Affinities` holds what a land is to a class and shows it on every fighter near the camera who is left in peace. Client only.
- **Frost-Step.** `Shared/World/FrostRules` says whom Mirrormere holds. `Server/World/FrostStepService` lays one unseen part over the lake at
  start (it is not in the bake) in a collision group that meets nobody but bodies in the group *FrostWalker*, and moves a body in and out of that
  group. The attribute `FrostStep` tells clients, whose `World/FrostPads` draws the ice. A ray cast for a body must ask in that body's
  collision group, as `FighterSensor` and `Audio/Footsteps` do; anything else sees water.
- **Quiet places.** `Config/Discoveries` and `Shared/DiscoveryRules`; `Server/World/DiscoveryService` watches and gives a title through
  `ProfileService.grantTitle`, and `grantAura` for a drop colour with level 0. Both are kept in the slot's `titles`, so the save is unchanged.
  `World/Glimpses` runs the same rules on the client only to show that something is happening.
- **Straw figures** carry `HitKind` (an `ImpactRules` kind) beside `HitSeq`, and `BowSeq`. `MoodModel.react` lays a face for a moment over the mood.
- **People.** `Figures.take(true)` is one of the shrine's own, with legs and a trade; `take()` is a face in the crowd, as before.

### 12n. A thousand levels, gestures and rank (built, never run in Studio; D-040)

- **The curve.** `Shared/LevelCurve` ends at level 1,000 (`PlayerLevel.MAX`). Its first hundred steps are the old ones; after that they grow
  evenly. Saves of version 3 and older hold XP of the first curve: `ProfileSchema.migrate` brings every class's XP over with
  `LevelCurve.fromFirst`, level for level. **Version 4** marks a save counted on today's curve. A server that only knows version 3 reads it but
  never writes it, which keeps it from cutting off what is past its own cap.
- **What can be worn.** `Shared/Cosmetics.KINDS` lists every place; a slot's `worn` is keyed by them, and a kind a server does not know is kept.
  Looks and extras are in `Config/Cosmetics`; hair, emotes, idles, victories, entrances, trails and cards in `Config/Expression`; the pieces of
  hair in `Config/Hairs`. The six places of the gesture row are the kinds `emote1` to `emote6`. A new thing is a row of data, plus a
  clip, a drawing or pieces by its id; `tests/Expression.spec` says which one is missing.
- **On the body.** The server publishes each choice as an attribute of the Player (`ProfileService.WORN_ATTRIBUTES`); the clients draw it.
  The gesture row itself is told to its owner only.
- **Gestures.** `Duel/EmoteFx.perform` plays any of them on any fighter: clip (`Animation/ExpressionClips`), then sounds and drawings on
  their beats (`Duel/EmoteActs`). It looks every frame whether the fighter has begun to do something else and lets go of the body at once.
  No clip loops, so none can be left on. The server only checks that a gesture is owned and that its fighter is out of a fight.
- **Rank.** `Config/Ranks` has one ladder with names for each class; `Hud/RankMark` draws the insignia on sheets. On the body it is worn: 12s.
  `Vfx/IdleAura` has no rings and no outline any more.
- **XP.** Duels and knockouts as before (`Shared/XpRules`); shrines and treasures as before; and new, each once to each class: the practice
  list of the training floor, judged by `Server/StatsService`, and the quiet places (`Config/Discoveries.XP`).
- **The figure** in the wardrobe (`Cosmetics/Mannequin`) blends from pose to pose, plays a gesture through and takes hair and an extra.

### 12o. Lessons (built, never run in Studio; D-041)

- **Data and rules.** `Config/Lessons` has the ten, each made of drills: a signal, a count and a text with `{Action}` where the player's own
  key goes. `Shared/LessonRules` counts them, pure. Only what the lesson at hand asks for counts.
- **The sheet.** `client/Tutorial/Tutorial` shows them and listens: to the server's combat events, so that what is ticked really happened; to
  `CombatActions.onQueued` for a press kept through a stun; and to the body, the menus and the training floor. It sends nothing to the
  server and takes no input. `Tutorial/Marker` points to the training floor. `Hud.teach` starts or offers it, `Hud` owns it.
- **What an Awakening may not do** is held by `tests/UltShow.spec`: nothing that glows, and no ball, is more than 16 studs across in two directions
  unless it is mostly clear, and nothing solid stands between the ordinary camera and the opponent for more than a moment.
- **Nothing grows.** `tests/Soak.spec` plays twenty rounds of everything twice over and compares what stands and what listens
  (`tests/support/Census`).

### 12p. Whose level it is (built, never run in Studio; D-043)

- XP lives in one place, `ClassSlot.xp` in the slot of its class. A level is never stored: `Server/ProfileService` works it out for a class (`levelOf`), and
  everything that shows or asks for a level goes through that. `gain` is the only way XP grows, and only in the slot being played.
- Before the save is read nobody knows the class: `addXp` keeps the amount (`owed`) and pays it afterwards.
- `publish` writes `ClassId`, then `PlayerLevel`. The owner's own screen uses neither but the profile message, which has class, level and XP together.
- `previewLevel` (Studio) is kept by class and never saved.

### 12q. The hill, and the plan of the realms (built, never run in Studio; D-044)

- **y = 0 is still the shrine's combat floor.** The shrine did not move; the valley went down. Its floor lies about 50 studs below, so everything that
  knows the hub (spawn, drop-in, dojo, pads) kept its numbers.
- **`Shared/World/Realms` is the plan.** Each realm is drawn once, in the coordinates it always had: its ground, water, extent and materials. A zone
  builder writes in the same drawing. `Realms.PLACE` and `Realms.DROP` say where the drawing is set down: whole terrain cells, so a
  realm is the same realm wherever it stands. To move one, change its `PLACE`, and with it its entries in `Config/Shrines`, `Treasures`, `Discoveries`
  and `Courses`, which are in world coordinates (the tests say which are wrong).
- **`Shared/World/WorldShape` is the land as it stands**, and what all other code asks. It lays the valley, then every realm's ground in its own frame
  (each fades out at its own edge, so there is no seam to join), the hill (`HILL`), the roads, and last what is cut: water and the arena's ramp.
- **`Builder/Kit.within(realm, work)`** builds in a realm's frame: `Kit.ground`, `stand`, `open`, `inside` and `realm` answer for the place where it will
  stand. The hub, the roads' dressing and the wild are built in world coordinates.
- `Shared/World/LandMath` holds the curves and noises both use.
- The four roads down the hill are `WorldShape.PATHS[1..4]`; their second to seventh points are the head and the foot of each flight, and `Zones/Hub` lays
  the stone steps from those same points.

### 12r. Clothes on a body (built, never run in Studio; D-046)

- **`Config/Clothing` is the only place that knows how wide a limb is under cloth.** A row of `Config/Personas` or `Config/Cosmetics` that goes round a limb is a
  *Shell*: a layer (1 to 5) and a height. `Clothing.shell` gives its size. Layers lie 0.05 apart outward and closer together on the
  side toward the body, where the chest or the other leg is.
- **Arms and legs are drawn slimmer** by `Cosmetics/Dresser` (`Clothing.SLIM`), on this screen only. Their density is raised by as much, so the body weighs what it
  did; joints, height and everything the server knows are untouched; `clear` puts them back. A figure in a window is slimmed the same way.
- **One joint to a piece** (`Animation/WornJoints`, which has them as `Animation/` has all joints). Still pieces hang on a `Weld` that is written once; pieces
  that move (face, cloth, halos) on a `Motor6D`, and only its `Transform` is written. Never write `C0` in a loop: the physics rebuilds the body each time.
- A `hem` in a row is sewn to the tail of the row before it: it takes that tail's motion and disappears with it under the same armour.
- `-forearm`, `-shin`, `-chest` and so on name a place of the body; `PLACES` in `Config/Personas` lists the armour that goes there.
- `Clothing.WAIST` is kept free in front for the sign of rank.
- `tests/Personas.spec` puts on every set with every hairstyle and extra that could meet it and fails on two faces nearer than 0.0075 studs.

### 12s. The worn rank (built, never run in Studio; D-047)

- `Config/RankSash.of(classId, level)` gives the blocks and the colours of a sash, one make for each of the fourteen ranks. Its form follows the rank's `order`, the bars on
  the long end its `step`. The blocks are rows of `Config/Personas`, so the dresser needs to know nothing new about them.
- `Cosmetics/Dresser` puts it on where an `Outfit` has a `level`; the `belt` and `sash` pieces of armour give way to it. `Cosmetics/Dressing` takes the level from
  the Player's `PlayerLevel`, which the server publishes for the class being played, and dresses anew only when the *rank* is another.
- It lies on layers 2 to 5 of the waist (`Clothing.WAIST`). `tests/Personas.spec` and `tests/RankSash.spec` hold every rank with every set of armour to the
  rule that no two faces share a plane.

### 12t. The legs (built, never run in Studio; D-048)

- `Animation/Stride` is the whole gait, pure: `State`, `step` (what the body really does: its velocity in its own space and how fast it turns), `over` (the stride
  laid over a standing pose). `ProceduralAnimator` and `RemoteAnimator` both use it and nothing else, so a fighter goes alike on every screen.
- It begins at the feet. A planted foot goes back at the ground's pace; how long it is down follows from the pace and from how far the class steps (`ClassClips.GAITS`,
  `WALKS`). Thigh, knee and splay are solved from the hip as it really stands, with the true lengths of a square R15 leg (0.822 and 0.926 studs).
- Order of precedence, unchanged: stand, stride, fall, Awakened stance, then a clip over all of it with its own blend, then `Secondary`.
- A landing on the run is taken by `Stride.land` and does not stop the legs; the `Land` clip is for who stands.
- `FootstepModel.turning` is the cadence for the legs and for the sound of steps.
- Cloth and sash (`Dresser.live`) follow the pace and the turn a moment late: two numbers, no physics.

### 12u. What a slide keeps (built, never run in Studio; D-049)

- `SlideRules.Motion` is a slide under way: the speed it was entered at, the peak its push makes of that, how far along it is, and what the slope has added.
  `advance` takes it on by any length of time and `speed` reads it. `Server/Movement` drives the body with exactly this, and `isOver` measures the body against the sum
  of what it was driven at, so what the server orders and what it allows cannot differ.
- What is brought in: out of a dash, what the server drives it at; else the body's own velocity along the slide, but no more than `MotionGuard.fastest` (its
  pace with the usual tolerance, or what a push of the server's may have left it with). A client's claim beyond that is worth nothing.
- `Dashing -> Sliding` is a transition of `CombatState`. The client lets the key through on the same word of the server's.
- The ground is read two studs before and behind. A jump is a rise faster than the ground's own (`hasJumped`); going over a crest, gravity takes the rise away again.
- The body is still moved by the server's constraint alone: the client shows the pose and the trail ahead of it, never a movement of its own.

### 12v. Home ground (built, never run in Studio; D-050)

- `Config/Homelands` says what the lands are to each class; `Client/World/Affinities` shows it, and `Server/HomeGround.factor` makes it count: the class played now, the
  land under the feet now (`WorldShape.biome`, the one map for light, music and this), 1 in a duel.
- `Shared/Energy` counts a charge in seconds at the plain rate, each stretch at its own pace (`setFactor`, `marks`). Energy and Awakening meter both follow from that number,
  also for a blow that is looked at late.
- `Combat.settleGround` looks at the ground with every settling and every `Timings.homeLookMs` while somebody charges. A change is published: the energy at that moment, the pace
  from there on (`CombatChargeFactor`) and what the charge had given (`CombatChargeGathered`).
- `Client/Gathering` is the one reader of all this: the bars, the prices, the pulses (`ChargeFx`) and the hum (`Sounds`) go by it. `HudPolishModel.settle` keeps a bar from
  jumping back by what it ran on while the server's last word was on its way.

### 12w. The first step into a land (built, never run in Studio; D-051)

- `Client/World/Arrivals` decides when: the moment a body on its feet is in a land it has not seen this session, running or not, unless there is a fight, a duel, an Awakening or an open
  menu; then as soon as that is over. `Client/World/Tours` (pure) is the way of the camera: a cubic through a crane, three places round the land's sight (`SIGHTS`), the
  face and the player's own camera, begun at the speed of the run. `Tours.find` tries eight ways and takes the first on which nothing stands; without any there is the
  short greeting of before.
- While the camera is away the body is brought to rest by `Player:Move` in the shot's own frames, after the player's controls. Nothing of theirs is switched off, so nothing can stay off.
- Any key, button, finger or a stick pushed anew ends it. `CameraFeel.play` returns a `Release`: with seconds it eases the camera back from that very frame, without it ends at once.
  A camera that is only easing back no longer refuses the next shot.
- `BiomeController.follow` keeps light, weather and music with the body until the camera is home.

### 12x. How much may sound at once (built, never run in Studio; D-052)

- **One owner.** `SfxController` makes every sound but the beds (`Beds`, one Sound each for good). `Feedback/Sounds` no longer makes its own: a style's moment is a cue, a recording of its
  own takes the cue's place (`Shape.id`), and the hum of a charge is a held loop that is `tune`d.
- **Limits** (`SfxConfig`, applied by `SfxEngine`), in this order: a body's last sound of the same family, the cue, the family, the category, the house (24). A family is one kind of sound
  from any class (`ClassVoice.partOf`): 4 swings, 3 casts, 2 Awakenings. Who has to go is the lowest `rank`: the cue's priority and whose it is (`NEARNESS`).
- The same cue of the same body does not start over within `RETRIGGER_MS`; what sounds goes on.
- Held loops: 3 of a cue, 10 in all. What is fading is limited as well: 6 voices, 3 loops.
- **Room for what matters.** A land's greeting makes wind and music step back for its length (`Mixer.brace`); the class's voice in a tour comes with the face and ends with the scene. A body
  that changes class is silenced first (`stopBody`), as one that leaves is.

### 12c. Movement checks and stamina (built, never run in Studio; D-029)

The server alone writes WalkSpeed (`Shared/Stride`). `Shared/Stamina` is one per life in `Server/Combat`.
`Server/MotionGuard` compares how far a body moved with the pace it was given (`Shared/MotionRules`) and puts it back
after several checks over budget. Knocks, dives, travel and leaps are granted by the server first.

## 13. Performance (design targets, not measurements)

Target 8-12 players (PROVISIONAL). Budgets below are starting limits, to be measured in Phase 8 with
the Studio MicroProfiler and Developer Console (STUDIO_TEST_PLAN P1-P3):

| Item | Starting limit |
|---|---|
| Active ability effects per player | 4 |
| Particle emitters alive per client | 60 |
| Cosmetic debris parts per client | 100, 5 s lifetime |
| Unanchored gameplay physics parts | 20 |
| Client-to-server requests | per contract (ActionRequest 20/s) |

No per-frame loop runs unless something is active; prefer events and timers.

## 14. Input and accessibility (design)

Keyboard and mouse first; controller and touch must remain possible (no input bound only to a mouse
button without an alternative). All actions go through one input map (built in T1.2, section 6). Required later: reduced camera
motion, scalable readable text, ability indicators with shape and icon (not color only), colorblind-safe
element cues.

## 15. Toolchain reproducibility (built)

Tools are pinned in `rokit.toml` (Rojo 7.7.1, Lune 0.11.1, StyLua 2.6.0, Selene 0.32.0, luau-lsp 1.70.1).
`lune run check` downloads Roblox type definitions for the pinned luau-lsp version into `.cache/`.
Selene's `roblox` standard library is generated from Roblox's live API dump and cached per user, so
lint results can change when Roblox adds APIs; CI regenerates it every run. **Known limit:** a local
cache can differ from CI's. If local lint and CI disagree, delete the cache
(`%LOCALAPPDATA%\selene\roblox.yml` on Windows, `~/.cache/selene/roblox.yml` on Linux) and rerun
`lune run check`; CI is the reference. Pinning a generated snapshot in the repo is possible later if
this causes real trouble. CI pins actions by commit SHA.
