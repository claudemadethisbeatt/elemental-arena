# Combat stack audit (T1.2 to T1.5, T1.11) and performance notes

Status: independent read-only audit by Codex of commit `5dabea1` (static reading plus the pinned Lune tests: 217
passed, 0 failed), then re-read by the development agent against the code. Nothing was run in Studio by the
reviewers. "Studio verified" below always means a result a human ran and reported. This is an audit record, not a
decision: whether any item blocks a merge is the developers' call.

Scope: the request pipeline (`Network`, `Contract`, `Check`, `RateLimiter`, `Sequence`, `Actions`), the fighter
rules (`Fighter`, `CombatState`, `LightCombo`, `Block`, `Hit`, `Dash`), the Roblox adapters (`Combat`, `Movement`)
and the client input path (`Input`, `Requests`, `init.client`). The Studio-only harness was excluded from the
production findings. Dev 2's HUD (PR #18) is reviewed in its own PR.

## 1. Result

No path was found that lets a client supply damage, health, a cooldown length, a hit target or a combat result. The
pure rules are well specified and tested. Five findings, two of them conditions for anything public:

| ID | Severity | Where | Short | Blocks a restricted internal playtest | Blocks a public or competitive release |
|---|---|---|---|---|---|
| H1 | High | `Combat.luau` geometry, `Movement.luau` end check | Hit and defence geometry come from client-owned character physics | No (documented shortcut) | Yes |
| M1 | Medium | `Movement.finish` | The dash end check runs before the server sees the movement | No | Yes, with H1 |
| M2 | Medium | `Combat.luau` lifecycle | `Destroy()` on a character leaves a stale combat entry | No (unreachable on the normal respawn path) | Before any custom character replacement |
| L1 | Low | `Combat.settle` | Every action republishes every fighter | No | No |
| L2 | Low | `Combat.die` | A dead, still-registered fighter repeats cleanup on every sync | No | No |

## 2. Findings

### H1. Combat geometry relies on client-owned character physics (High)

- Where: `src/server/Combat.luau` (attacker and target geometry, defensive facing, dash origin and facing),
  `src/server/Movement.luau` (end-of-dash correction).
- Reasoning: the server decides who is hit, but the positions and facings that enter `Hit.select` and `Block` are those
  of assemblies the owning client simulates. A modified client can place its own character where it likes, so melee
  range, facing and the dash end can be forged. The server checks that the numbers are finite and consistent; it does
  not check that the movement was possible.
- Already acknowledged: `docs/ARCHITECTURE.md` lists the dash check as "one check at the end ... the owner may still
  be simulating when the server looks; a general anti-exploit pass is later work."
- Existing coverage: `Hit.spec`, `Block.spec`, `Dash.spec` test the maths on supplied numbers. None can test
  engine-level ownership.
- Remediation (proposal, nothing built): a server-side movement plausibility check kept apart from the pure `Hit` and
  `Block` modules: the largest distance a character can cover since the last server-observed position, plus
  authorised displacement (a dash, knockback), allowing for latency and respawns. Other options (server-owned
  character physics, lag compensation by server position history) are larger and have their own costs; none is
  proposed here.
- Merge blocker: not for a restricted Phase 1 internal playtest with known people. Yes for any public release.

### M1. The dash end check can run before the server observes the movement (Medium)

- Where: `src/server/Movement.luau` (`finish`, the overshoot correction), `src/shared/Dash.luau`.
- Evidence (developer-reported Studio data, `docs/DASH_INVESTIGATION.md`): in S10-8 part A the server first saw the
  movement 0.414 to 0.932 s after it made the constraint, and at the end of the constraint (0.25 s) it had seen 0 to
  1.6 studs of 11.7 to 12.3. S10-1v: 0.5 to 1.2 studs seen at the end. So for a client-owned character in Studio the
  correction compares an early position with the allowed line.
- What this does not show: that any dash exceeded its allowed distance. The dashes were fine. It shows that the check only sees overshoot that is already visible when it
  runs; movement that arrives later escapes it.
- Existing coverage: `Dash.spec` checks `overshoot` given a finished displacement. It cannot test when the engine
  delivers it.
- Remediation (proposal): separate "the constraint ended" from "the position is reconciled": a bounded reconciliation
  window tied to that dash and that character, cancelled on respawn, death or the next authorised movement. Needs
  Studio measurements of the delay under realistic latency and S10-8c to tell whether server ownership removes it.
  This is a design change to the dash, so it is not made here.
- Merge blocker: no for an internal playtest; part of the same public-release condition as H1.

### M2. Direct character destruction can leave a stale combat entry (Medium)

- Where: `src/server/Combat.luau` (`remove`, `adopt`, `onCharacter`, `onPlayer`).
- Reasoning: an entry is removed on `CharacterRemoving`, on `PlayerRemoving` or when the next character arrives. The
  harness records (S9-4f) that `character:Destroy()` does not fire `CharacterRemoving`. After such a destroy the
  entry keeps references to a dead model and keeps its fighter and timers until the next character arrives. Hits
  cannot land from it (no root), but state, block and light-attack requests still run against the ghost and count as
  executed.
- Reachability: the normal respawn path fires the events. Nothing in the game destroys a character today except the
  harness. It becomes live the day a feature replaces or destroys characters.
- Existing coverage: S9-4f in Studio checks that a removed attacker's pending hit does not land; no automated check
  that the entry itself goes away (Lune cannot load `Combat.luau`).
- Remediation (proposal): treat `Destroying` on the character, or the character leaving the data model, as a removal
  path, identity-checked so an old character's callback cannot remove its replacement. Not changed here: it cannot be
  tested outside Studio and no current path reaches it.
- Merge blocker: no for the normal path. Fix before custom character replacement.

### L1. Every processed action republishes every fighter (Low)

`settle()` writes four attributes for every registered fighter on every request that reaches the combat code for a
registered player, even one the combat code refuses (requests the pipeline drops earlier, and requests from a player
without an entry, do not get that far). Sustained-rate figure at 12 players, 20 requests per second each (the burst of
10 can briefly exceed it), 12 entries, 4 attributes: 11,520 `SetAttribute` calls per second, plus a few for timer
wake-ups and deaths. That counts calls, not replication: unchanged values are not sent. Estimated cost (an estimate, not measured) is
about 1 percent of a core. Remediation: write only changed attributes (a per-entry snapshot) and keep the global,
chronological `sync`. Measure first (section 5).

### L2. Dead fighters repeat cleanup (Low)

While a dead humanoid stays registered (until respawn), every `sync` calls `reconcile`, which calls `die` again:
combo interruption, movement stop, publish, timer re-arm. `Fighter.kill` is already idempotent. Bounded by the number
of players and the respawn time; unnecessary work, no accumulation. Remediation: make `die` return early when the
fighter is already dead, keeping the first publish of a lethal hit.

## 3. Further observations by the development agent (not defects)

- A throw inside `refresh` (the timer callback) skips `settle`, so the timer is not re-armed until the next entry
  point. Only reachable by an unexpected error; the next request restores it. Handlers are not wrapped in `pcall`: an
  error ends that event's thread only.
- `Ability` has no executor: it is counted as `NoExecutor` and dropped. By design until the first ability (T1.6; T1.0 is its specification).
- NPC models are not excluded from the dash sweep (deliberate: dummies stop dashes like fighters, D-020).
- The sequence gate accepts an old number after 30 s without an accepted request (documented resync). State
  validation and the rate limiter still apply.
- The Studio debug hook `ServerStorage.CombatDebug` and the request counters exist only when `RunService:IsStudio()`
  is true; `ServerStorage` is not replicated to clients.

## 4. Security boundary

| Decision | Authority | Assessment |
|---|---|---|
| Damage amount, health | Server configuration and `Fighter` | Sound |
| Combat state, combo stage, cooldowns | Server `Fighter`, `LightCombo`, server clock | Sound |
| Which action runs | `ActionRequest` intent: allow-listed names only | Sound |
| Hit target selection | Server `Hit.select` on replicated positions | Limited by H1 |
| Defensive facing | Replicated character orientation | Limited by H1 |
| Dash direction | Client intent, validated and normalised on the server | Sound |
| Dash planned distance | Server sweep and configuration | Sound as a plan |
| Actual dash displacement | Owner-simulated physics, one end check | H1 and M1 |
| Reaction outcomes, rewards, progression | Not built | Cannot be verified yet |

## 5. Pipeline validation

| Layer | Rejects | Tests |
|---|---|---|
| Rate limit (20/s, burst 10, per `Player`) | bursts, spam; buckets forgotten on `PlayerRemoving` | `Net.spec` (limiter) |
| Payload check (`Contract`, `Check`) | non-table, metatable, unknown or extra keys, array part, unknown or wrongly cased action, `seq` negative, fractional, NaN, infinite, 2^53, string, over 2^31-1; aim without a Dash, only one of the pair, outside -1 to 1, NaN, infinite, wrong type | `Net.spec` |
| Sequence gate | duplicate, stale, reordered; resync after 30 s idle; per player | `Sequence.spec` |
| Fighter rules | wrong state, cooldown (inclusive end), dead, stunned; stun never shortens; a dodge cannot be stunned | `Fighter.spec` (41), `Dash.spec`, `Block.spec`, `LightCombo.spec` |
| Geometry | range, angle, height, nearest first, cap, duplicates | `Hit.spec` |

Untested because it cannot run outside Roblox: `Network`, `Actions`, `Combat`, `Movement` (covered by the Studio
harness S7 to S11, human-run). Coverage gaps found in the pure code: none that justify a new test now. The edge
cases the brief lists (cooldown end, repeated start and stop, interruption, cross-player isolation, numeric edges)
already have tests. The real gap is the adapter layer, which only Studio can exercise.

## 6. Performance and maintainability checklist

Established by reading the code:

| Concern | Finding |
|---|---|
| Unbounded tables | None: combat entries and per-character dash state are removed on character removal and `PlayerRemoving` (except M2's ghost, bounded to one per player); rate-limiter buckets and sequence state are per player and forgotten on `PlayerRemoving`. |
| Connections | Entry, waiting-listener and per-player connections are disconnected in `remove` and `onPlayerRemoving`. |
| Delayed tasks outliving a character | One shared timer, cancelled and re-armed; the dash exit timer and tween are cancelled by `Movement.stop`. |
| Per-frame work | None in production code; the harness loops run only in Studio on request. |
| Instance creation | Per dash: one constraint and one attachment, both destroyed on every exit path. Per hit: none. |
| Spatial queries | One blockcast per dash attempt (an attempt refused for lack of room does not start the cooldown, so the request rate limit of 20 per second is the bound there); `Hit.select` over the fighter list per light-attack hit moment. |
| Network | Inbound: at most 20 requests per second per player. Outbound: attribute changes only plus the constraint's replicated properties during a dash. |
| Redundant writes | L1. |
| Logging | Studio-only counters; the production path logs nothing per request. |

Studio-only measurements still needed (Provisional expectations, none measured): with 8 to 12 simulated players
fighting, the Developer Console server panels for script CPU and network send/receive, the MicroProfiler server
frame with `Combat.settle` and `Hit.select` labelled, memory over a 10 minute match with repeated respawns (entries
and connections must not grow), and a repeated-respawn test that watches the counts of `DashVelocity` and
`DashAttachment` instances in the character.
