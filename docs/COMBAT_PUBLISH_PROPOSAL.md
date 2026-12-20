# Changed-only attribute publishing: proposal and acceptance criteria (audit finding L1)

Status: **Proposed.** A preparation document by Developer 1's agent, written on 2026-12-19 against `go/selftest`
(PR #20) at `694b53b`. It proposes how to fix finding L1 of [COMBAT_AUDIT.md](COMBAT_AUDIT.md) and how to know it is
fixed. It changes no code. Every option, estimate, recommendation and criterion below is an agent proposal, not a
human decision. The only decisions it rests on are the ones Developer 1 stated in chat on 2026-12-19:

- **Decided (Developer 1):** finding L1 is prioritized. Changed-only attribute publishing comes before any ability
  cooldown attribute is introduced. A focused implementation proposal with acceptance criteria is prepared first.
  No production code is changed for any audit finding yet.

Evidence labels. **Verified by the agent** means read in the code of this checkout, or reproduced by running
`lune run test` here (217 passed, 0 failed, at `694b53b`). **Developer-reported** means a human ran it in Studio and
reported the result. **Unverified** means it depends on Roblox engine behavior that cannot be checked outside
Studio; the Studio measurement that would settle it is named. No Studio test was run for this document, and none is
claimed. All line numbers refer to `src/server/Combat.luau` at `694b53b` unless another file is named.

## Summary

Today every operation that reaches the combat code ends by writing four attributes for every registered fighter,
whether or not anything changed. At the provisional target of 12 players that is up to 11,520 `SetAttribute` calls
per second from requests alone (an arithmetic result, not a measurement). Whether the engine fires a signal or sends
network traffic for a write that does not change a value is not known here. The proposal is to remember, per
fighter, what was last written and to write only what differs. The Recommended way is a small pure module in
`src/shared` that decides "changed or not", with the record owned by each combat entry, so that the tricky cases
(first publish, a cleared value, a non-finite number, a new life) are tested in Lune and the Roblox adapter stays thin.
The change is one pull request of roughly 50 lines of production code, based on `go/selftest`. It must land before
the first cooldown attribute, and it comes with a rule for that later work: a published value is never computed from
the clock at publish time.

## 1. Problem

### 1.1 What `settle` and `publish` do today

`publish` (lines 68 to 77) mirrors one fighter onto its character. It first clears the entry's dash direction unless
the fighter is `Dashing` (lines 70 to 72). Then it calls `SetAttribute` four times, always in this order:

| Order | Attribute | Type | Line |
|---|---|---|---|
| 1 | `CombatState` | string, one of the nine state names | 73 |
| 2 | `CombatHealth` | number | 74 |
| 3 | `CombatMaxHealth` | number | 75 |
| 4 | `CombatDashDirection` | `Vector3`, or `nil`, which removes the attribute | 76 |

`publish` compares nothing with what it wrote before. (The file's header comment, lines 5 to 6, and the mirror
sentence in [ARCHITECTURE.md](ARCHITECTURE.md) section 6 (line 194) list only the first three attributes; the code
writes four. Section 6 names `CombatDashDirection` separately, in its dash paragraph at line 292.) That a write of `nil`
removes the attribute is **unverified** (engine behavior): the harness checks that read `CombatDashDirection == nil`
(`src/server/SelfTest/DashChecks.luau` lines 338 and 507) depend on it, so a passing Studio run of those checks
would be indirect evidence for it.

`settle` (lines 254 to 259) calls `publish` for every entry in `entries` and then `rearm`. `entries` is a dictionary
keyed by `Player` (line 60), so the order between fighters is not defined today. `publish` has one more caller:
`die` (lines 125 to 131) publishes directly at line 129. `die` also runs from inside `sync`, through `reconcile`
(lines 135 to 139 and 237 to 241), for every registered fighter whose Humanoid is already at 0 health. A dead fighter
that is still registered is therefore published once more on every operation, in addition to the `settle` loop. That
repeated work is finding L2; this proposal makes those extra publishes cheap but does not remove them.

`Fighter` already guarantees that an operation which changes nothing leaves the published fields (state and health)
alone, which is what makes a snapshot comparison find nothing to write. `tests/Fighter.spec.luau` pins this: "update is idempotent" (line 132),
"a refused start does not start its cooldown" (line 321), "release ends a block at once and only a block" (line 409)
and "zero damage changes nothing" (line 581).

### 1.2 Which requests reach `settle`, and what bounds their rate

Every entry point below ends in `settle()`. Each of them returns early, without reaching `settle`, when the player
has no entry (for example lines 396 to 399 for `lightAttack`).

| Entry point | `settle` at line | Reached by |
|---|---|---|
| `refresh` (the one server timer) | 263 | `rearm` arms it for the soonest due moment (lines 97 to 100); one wake-up per due moment, not rate limited by the limiter |
| `adopt` | 289 | a character appearing (`onCharacter`, lines 292 to 310) |
| `Combat.lightAttack` | 404 | `ActionRequest` "LightAttack" (`src/server/init.server.luau` line 12); also the Studio hook |
| `Combat.dash` | 474 | `ActionRequest` "Dash" (init.server line 13); also the hook |
| `Combat.blockStart` | 418 | `ActionRequest` "BlockStart" (init.server line 14); also the hook |
| `Combat.blockEnd` | 432 | `ActionRequest` "BlockEnd" (init.server line 15); also the hook |
| `Combat.damage`, `Combat.stun`, `Combat.startAction` | 356, 373, 389 | the Studio-only `CombatDebug` hook (lines 492 to 525); no production caller exists |

Every one of the four request-driven entry points settles whether or not the request did anything. For example a
`BlockEnd` while the player is not blocking returns false from `Fighter.release` (`src/shared/Fighter.luau` lines 166
to 174), changes no state, and still runs `sync`, then `settle`, which publishes all fighters. The `Ability` action
has no executor (`src/server/Actions.luau` lines 56 to 59), so it is counted as `NoExecutor` and never reaches
`Combat`.

What bounds the rate of requests. `Network.luau` takes a token from the sender's bucket before it validates anything
(lines 78 to 82). The bucket for `ActionRequest` is 20 requests per second with a burst of 10 per player (values at
`src/shared/Net/Contract.luau` lines 67 to 73; labelled Temporary in [ARCHITECTURE.md](ARCHITECTURE.md) section 5),
one bucket for all actions together. A bucket starts full
and refills continuously (`src/shared/Net/RateLimiter.luau` lines 19 to 35), so one player can have at most 30
requests accepted in one second from a full bucket and 20 per second sustained. Requests that fail validation, or
that the sequence gate drops as stale (`Actions.luau` line 52), consume a token but never reach `Combat`. Timer
wake-ups and `adopt` are bounded by game events (a state ending, a hit moment, a character appearing), not by the
limiter.

### 1.3 The cost in numbers

These are counts of calls, worked out from the code. They are not measurements of time or traffic.

- One request at 12 registered fighters writes 12 x 4 = 48 attributes.
- 12 players each sending the sustained 20 requests per second is 240 requests per second, so 240 x 48 = 11,520
  `SetAttribute` calls per second. This is the figure in [COMBAT_AUDIT.md](COMBAT_AUDIT.md) L1. The first second from
  full buckets can reach 12 x 30 x 48 = 17,280.
- One player spamming alone at the limit causes 20 x 48 = 960 calls per second.
- Projection, not built and not decided: the documents propose further attributes (`CombatStage` in
  [COMBAT_PRESENTATION.md](COMBAT_PRESENTATION.md) section 2; `CombatElement`, a `ReadyAt` and a `Duration` per slot,
  `CombatStatus` and `CombatStatusEndsAt` in [DEV2_COMPATIBILITY.md](DEV2_COMPATIBILITY.md) section 2, item 3). With
  two slots that is 8 more, 12 per fighter. At 12 fighters and 240 requests per second that would be
  240 x 12 x 12 = 34,560 calls per second, three times today's figure.
- [COMBAT_AUDIT.md](COMBAT_AUDIT.md) estimates about 1 percent of a core for today's figure. That is an estimate,
  not a measurement, and `settle` is one of three passes over all fighters per operation (`sync`, `settle`, `rearm`;
  see R1 in [PERFORMANCE_RISKS.md](PERFORMANCE_RISKS.md)), so removing the writes does not make the operation
  independent of the number of fighters.

### 1.4 What a client can observe

- Four attributes on every character, replicated to every client: the values above. A client reads them, and can
  connect `GetAttributeChangedSignal`, on any character it can see. The server never reads these attributes back
  (verified: the only reads of `Combat*` attributes in `src` are in the Studio-only harness under `src/server/SelfTest/`).
- Developer 2's health and state HUD (PR #18, read at `c6a8517`) listens to `CombatHealth`, `CombatMaxHealth` and
  `CombatState` with `GetAttributeChangedSignal` (`src/client/Hud/HudController.luau` lines 26 and 312 to 313) and
  also reads all three once when it binds (line 324). It re-renders everything on any change, so it is correct whether
  or not it is told about repeats.
- A client cannot choose any published value. It can only ask for an action, and every accepted request makes the
  server run `settle`, at most at the rate above.
- The integration contract promises Developer 2 that the three Fighter attributes "change only when the value
  changes" (`docs/INTEGRATION_CONTRACTS.md` on `main`, section "Fighter attributes"; the file is not on this
  branch). Today that sentence is true only if the engine suppresses writes of an unchanged value, which is
  unverified. Changed-only publishing would make it true by construction on the server.
- If the engine did send an update for every unchanged write, the worst case would be that each of the 11,520 writes
  per second is replicated to up to 11 other clients and the owner. Nobody expects that ([COMBAT_AUDIT.md](COMBAT_AUDIT.md)
  says unchanged values are not sent, and [PERFORMANCE_RISKS.md](PERFORMANCE_RISKS.md) R2 says "it should not, but it
  has not been measured"), and this document cannot confirm it.

### 1.5 What is unverified, the evidence so far, and the Studio measurement that settles it

**Unverified (engine behavior):** whether `SetAttribute` with a value equal to the current one (a) fires
`GetAttributeChangedSignal` on the server, (b) replicates to clients, and (c) fires the signal on a client. Also
unverified: that two distinct `Vector3` values with equal components compare equal with `==` (not needed for
correctness, see 3.2).

**Indirect, developer-reported evidence for (a) only.** The S7-1 harness check `state_timeline`
(`src/server/SelfTest/LifecycleChecks.luau` lines 92 to 117) requires exactly three firings of the server-side
`CombatState` signal (Attacking, Recovering, Idle) across a sequence in which a second, refused `act` calls
`Combat.startAction`, which ends in `settle` and so rewrites `CombatState = "Attacking"` unchanged (line 81 of the
check, Combat.luau line 389). The check existed with that exact count at `a6fd4f5`, where `Combat.luau` already had
the `settle` loop, and a developer reported S7-1 as 23 of 23 checks passed at that commit ([TASKS.md](TASKS.md), T1.11
row, developer-reported from Studio's log). If that report is right, the server-side signal did not fire for the
unchanged rewrite in that run. This says nothing about replication (b) or the client signal (c), and the per-check
list of that run is not in the repository, so the agent could not read it.

**Measurement L1-M1 (Proposed, not run): does an unchanged write fire or replicate?** No production change needed.

1. Studio, Test > Clients and Servers, 2 players, Start. Both characters are idle and stay idle.
2. In player 2's client context, run a watcher that waits for player 1's character, connects
   `GetAttributeChangedSignal` for each of the four attribute names, and counts firings per name. In the server
   context run the same watcher on the same character.
3. In the server context, call the Studio hook command `unblock` for player 1 about 10 times per second for 10
   seconds (100 calls): `game.ServerStorage.CombatDebug:Invoke("unblock", "<player 1 name>")`. That runs
   `Combat.blockEnd`, the same function the `BlockEnd` request runs, on a player who is not blocking, so it reaches
   `settle` and changes nothing.
4. Print the four counts on the client and on the server. Read them as follows. Server count 0 and client count 0:
   unchanged writes neither fire nor replicate, and the benefit of this proposal is server time and the contract
   guarantee. Server count above 0: unchanged writes fire the signal on the server, and the client count says
   whether they also reach clients. Server count 0 and client count above 0: unchanged writes replicate. Record the
   date, the device and the counts. Run it on the stack head first (the "before" numbers) and again on the pull
   request head (the "after" numbers).

**Measurement L1-M2 (Proposed, not run): server time per request that changes nothing.** In the server context, with
the same 3-player setup the self-test uses ([STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md) section SA), call the same
`unblock` command 2,000 times in a loop between two `os.clock()` readings and print the microseconds per call; repeat
five times. The cost of the `BindableFunction` call is assumed to be constant and the same before and after
(unverified, engine behavior); comparing the before and after difference, not the absolute value, is what makes that
assumption cancel. Scaling the result from 3 to 12 fighters is an extrapolation and must be
labelled as one. The existing procedures P1 to P3 (STUDIO_TEST_PLAN, "Performance procedures") remain the way to
measure a real fight with more players.

## 2. Why it comes first

The ordering is **Decided** (Developer 1, 2026-12-19). The reasons the agent can give from the documents:

1. **Cost grows with every attribute.** Section 1.3 shows the projection: each attribute added to `publish` is
   written for every fighter on every operation. Changed-only publishing makes the steady-state cost of an unchanged
   attribute close to zero, so adding attributes does not multiply the write traffic.
2. **The cooldown ready-time hazard.** Developer 2's cooldown clock proposal (`docs/HUD_SPEC.md` section 5.1 on
   `dev2/combat-hud`, PR #15, read at `9d80dac`) recommends "Option A": `Fighter` keeps `os.clock()`, and when
   `Server/Combat` publishes the cooldown attributes it writes
   `Ability1ReadyAt = workspace:GetServerTimeNow() + math.max(0, endsAt - os.clock())`.
   [DEV2_COMPATIBILITY.md](DEV2_COMPATIBILITY.md) section 3 agrees that option A needs no change to the pure
   `Fighter`, and points out the hazard in where the expression is evaluated. If it is evaluated inside the path that
   `settle` runs, each call can produce a slightly different number, so the attribute changes, and replicates, on
   every action by anyone. A change-only publisher would then see a changed value on every call and write on every
   call, so the optimization would be defeated for exactly the attributes that matter most to the HUD. The two
   clocks are different clocks (Developer 2 describes `os.clock()` as server-process seconds and `GetServerTimeNow()`
   as synchronized epoch seconds) and are read at different instants, so the sum is only exactly constant if they
   advance in perfect step; whether two successive evaluations are bit-identical is **unverified**. The Studio measurement is cheap: on the server, fix `endsAt = os.clock() + 6`, evaluate the
   expression 1,000 times over 5 seconds, and count the distinct results.
3. **The rule that follows (Proposed, for the later contract pull request).** A value published as an attribute is a
   pure function of authoritative state (fighter fields, entry fields), never of the clock at the moment of
   publishing. A ready time is computed once, when the cooldown starts, and stored on the entry. At the start the
   remaining time is the whole cooldown length, so the stored value is the server time at that moment plus
   `cooldownSeconds`; no later translation from `os.clock()` is needed. It is published as an absolute server time and
   republishing it writes the same number, which a change-only publisher skips. Developer 2's option A formula stays
   valid as a conversion; only the moment it is evaluated changes (once, at the start).
4. **Changed-only publishing does not by itself cure the hazard.** A value derived from the clock at publish time
   differs on every call and gets written on every call under every option in section 3. What changed-only
   publishing adds is a tripwire: afterwards a request that changes nothing must produce zero writes, so the L1-M1
   no-op spam test fails at once for any attribute whose value is not stable. That test becomes a standing check for
   every attribute added later.

This proposal adds no ability attribute and takes no side on the open names (`Ability<N>ReadyAt` and
`Ability<N>Duration` are Developer 2's proposal; they are decided in the contract pull request, see
[DEV2_COMPATIBILITY.md](DEV2_COMPATIBILITY.md) section 2, item 3).

## 3. Options

### 3.0 What every option must preserve

1. The four attribute names and value types, so the HUD, the self-test harness and the contract text need no change.
2. The write order within one fighter: `CombatState`, `CombatHealth`, `CombatMaxHealth`, `CombatDashDirection`. The
   order between fighters is not defined today and stays undefined.
3. The dash-direction reset (lines 70 to 72) stays in the adapter, before the comparison.
4. A new life publishes everything: a new `Entry` (created in `adopt`, lines 270 to 281) starts with nothing recorded.
5. No new remote and no change to `Contract.luau`.
6. Every record has the same owner as the thing it describes and goes away with it (AGENTS.md, Coding standards:
   cleanup).

### 3.1 Option A: a last-published cache inside the Combat adapter

- **Where.** `src/server/Combat.luau` only. A field on `Entry` (a table of the four last-written values) set in
  `adopt`, compared inline in `publish` before each `SetAttribute`. A private sentinel stands for "cleared" so that
  `nil` can be stored and distinguished from "never written".
- **Rules.** Satisfies one owner per concern (`Combat` publishes and remembers), no frameworks, no speculative code
  (no new file). Strains "pure rules, thin adapters": the comparison, the `nil` sentinel and the NaN behavior are
  logic in a module Lune cannot load, so none of it can be unit tested ([COMBAT_AUDIT.md](COMBAT_AUDIT.md) section 5
  states that `Combat` is untestable outside Studio).
- **Testability.** Studio only (L1-M1, the harness). No Lune test is possible.
- **Size (estimate).** 20 to 30 changed lines in one file, no new file, no new test file.
- **Risks.** Stale cache after respawn: none, the record lives on the `Entry` and a new character gets a new `Entry`.
  `PlayerRemoving`: `remove` drops the entry and its record together (lines 111 to 123). Something else writing the
  same attribute: nothing does today (verified: `publish` is the only writer of `Combat*` attributes in `src`, in the
  Studio harness, and on every `dev2/*` branch, checked with `git grep` on the remote branches); a future second
  writer would make the record stale. Characters replaced: covered by the new `Entry`.
- **Later ability attributes.** Each new attribute is another inline compare, copied by hand each time. Nothing
  prevents a copy that forgets the sentinel.

### 3.2 Option B: a pure helper in `src/shared` that decides "changed", with the record owned by the entry

- **Where.** A new `src/shared/Published.luau` (name Proposed) and `tests/Published.spec.luau`; `Combat.luau` keeps a
  record on each `Entry` and calls the helper in `publish`. Sketch only, not an implementation and not compilable
  Luau: the first three functions are signatures with their bodies omitted:

  ```text
  -- src/shared/Published.luau (Proposed)
  export type Record = { [string]: unknown } -- what was last written, per attribute name
  function Published.new(): Record
  -- true when `value` is not what was last recorded under `name` (nil means "cleared")
  function Published.changed(record: Record, name: string, value: unknown): boolean
  -- called after the write succeeded, so a failed write is retried on the next publish
  function Published.remember(record: Record, name: string, value: unknown)

  -- in Combat.publish, after the existing dash-direction reset, same four calls in the same order
  local function write(entry: Entry, name: string, value: any)
  	if Published.changed(entry.published, name, value) then
  		entry.character:SetAttribute(name, value)
  		Published.remember(entry.published, name, value)
  	end
  end
  ```

  The two-function form allocates nothing per call. The alternative signature, a function that returns the list of
  changed names for a whole snapshot, reads a little better but allocates two small tables per `publish`, which at
  the figures in section 1.3 is thousands of tables per second (R4 in [PERFORMANCE_RISKS.md](PERFORMANCE_RISKS.md)
  already lists table garbage as a risk).
- **Rules.** Satisfies pure rules in `src/shared` and thin adapters (the comparison and its edge cases are pure and
  tested; the adapter is a four-line loop), one owner per concern (`Combat` is still the only publisher; `Published`
  only answers a question), and the testing rule (every pure module gets a Lune spec). Strains "no speculative code" and
  "add structure only when two real uses need it" (AGENTS.md architecture rules 6 and 7): there is one caller today,
  and the second one (the ability attributes) is not built. The module is not empty or optional, it has a caller from
  the first day, but the second use is a prediction.
- **Testability.** Lune for the helper (section 5, criterion 4). The adapter wiring (four calls, in order, after the
  reset) stays Studio-verified and review-verified.
- **Size (estimate).** The module is about 30 to 40 lines with comments. `Combat.luau` changes about 12 to 18
  lines (the require, a field on `Entry`, its initializer in `adopt`, the body of `publish`, the header comment). The
  spec is about 130 to 180 lines and 11 tests.
- **Risks.**
  - Stale cache after respawn: none, a respawn is a new `Entry` with a new empty record.
  - `PlayerRemoving` and `CharacterRemoving`: the record is a field of the entry, so it goes when `remove` sets
    `entries[player] = nil` (line 117). Review item: no module-level table or closure may hold a record.
  - Same character adopted twice (`onPlayer` spawns `onCharacter` for an existing character, line 331, and
    `CharacterAdded` can fire as well): `onCharacter` calls `remove` first (line 293), then `adopt` creates a new
    entry with an empty record, so all four attributes are written again. This is the safe direction.
  - A character destroyed without `CharacterRemoving` (finding M2): the stale entry keeps its record; nothing is
    written to the dead model unless something changes, so the ghost costs no more than before.
  - Something else writing the same attribute: same as option A.
  - `Vector3` equality: `entry.dashDirection` holds one `Vector3` per dash (set at line 464) and the same object is
    passed on every publish of that dash, so the record compares equal to itself even if the engine compared vectors
    by reference. A new dash creates a new vector after the previous one was cleared. Unverified, and not needed:
    `print(Vector3.new(1, 0, 0) == Vector3.new(1, 0, 0))` in the Command Bar would show whether `==` compares by value.
  - A client that overwrites an attribute on its own copy may keep its own tampering if the server does not rewrite
    the value. The same would hold today unless the engine replicates unchanged writes. **Unverified (engine
    behavior):** whether a client-side `SetAttribute` on a server-owned attribute persists on that client and is
    overwritten only by a changed server write. Studio measurement: set the attribute from a client context, then run
    the `unblock` no-op loop from L1-M1 and read the value on that client. The server never reads these attributes, so
    the effect is limited to that client's own display.
- **Later ability attributes.** One more `write` line per attribute, with the same tests covering the mechanism. It
  works for values that come from `Fighter`, from the `Entry` (`CombatDashDirection`), from `LightCombo` (a combo
  stage) or from a future status set, because it compares at the point of publishing, not at the source.

### 3.3 Option C: dirty flags or a version counter set by `Fighter` transitions

- **Where.** `src/shared/Fighter.luau` gets a field (a boolean or a version number) that every mutating function
  sets; `Combat.publish` skips a fighter that is not dirty and clears the flag after writing.
- **Rules.** Satisfies "pure rules" in the sense that the flag is pure and testable. Strains one owner per concern:
  presentation bookkeeping (who has been published) would live inside the rules module, and the adapter must reset it.
  It also changes the `Fighter` type used by `Fighter.spec`, `LightCombo` and `Block`.
- **Testability.** Lune, in `tests/Fighter.spec.luau`, about 8 tests.
- **Size (estimate).** 15 to 25 lines in `Fighter.luau` (the published fields change in `update`, `start`, `release`,
  `stun`, `kill` and `damage`; verified by `grep`: no other file under `src` assigns them, and in `src/shared/Fighter.luau`
  they are assigned within lines 114 to 215; only `tests/Block.spec.luau` sets `health`, to build edge cases), plus about 15 in `Combat.luau`, plus tests: roughly 100 to 150 lines.
- **Risks.** A missed or future mutation site silently leaves clients stale, which is worse than extra writes and
  hard to notice. The flag covers only what `Fighter` owns: `CombatDashDirection` lives on the `Entry` (line 55) and a
  combo stage would live in `LightCombo`, so each source would need its own flag and the adapter would have to combine
  them. A version that changes on unpublished fields (`stateEndsAt`, `at`) writes more than needed but never less.
  Stale cache after respawn and `PlayerRemoving`: no separate record, so none.
- **Later ability attributes.** Each new source (status set, combo, entry fields) needs its own change tracking. A
  clock-derived `ReadyAt` would still be recomputed on every flag, so the rule in section 2 is needed anyway.

### 3.4 Option D: compare against the live attribute before writing

- **Where.** `Combat.luau` only: `if character:GetAttribute(name) ~= value then character:SetAttribute(name, value)`.
- **Rules.** Satisfies no speculative code and one owner. There is no record to keep, so there is nothing to go
  stale after a respawn, a replaced character or an outside writer: the instance is the source of truth.
- **Testability.** Studio only; Lune cannot load an `Instance`.
- **Size (estimate).** 8 to 12 changed lines.
- **Risks.** It adds four `GetAttribute` calls per publish, so the number of engine calls does not fall (it moves
  from sets to gets). If the engine already ignores an unchanged set cheaply, this saves nothing; if a get is cheaper
  than a set it saves a little. Neither is known without L1-M2. `GetAttribute` on a destroyed or replaced instance
  is not known to carry a special risk (**unverified**, engine behavior; the Studio measurement is to destroy a
  character in a scratch place and read an attribute from it), but a `Vector3` read back is a new value, so equality by value must hold (unverified, see 3.2).
- **Later ability attributes.** The cost still grows linearly with the number of attributes, which is the property
  section 2 wants to avoid. Useful as the cheapest experiment to compare with the others in L1-M2, not as the end state.

### 3.5 Option E: publish only the fighters an operation touched

- **Where.** `Combat.luau`, and an interface change in `LightCombo.advanceAll` so that it reports which fighters it
  changed.
- **Rules.** Strains correctness more than any rule: `sync` brings all fighters up to date and resolves hits between
  them (lines 237 to 251), so a request from one player can change the state or health of any other. The set of
  touched fighters is only known if every layer reports it, which is option C's problem in a different place.
- **Testability.** Partly Lune (the `LightCombo` change); the adapter in Studio.
- **Size (estimate).** 40 lines or more across two modules.
- **Risks.** A fighter whose timer ended while someone else acted is never published until its own next operation, a
  visible bug in the HUD. Not recommended; listed because it is the first idea most reviewers have.
- **Later ability attributes.** No help.

### 3.6 Comparison

| | A: adapter cache | B: pure helper plus record on the entry | C: dirty flags in `Fighter` | D: compare with live attribute | E: only touched fighters |
|---|---|---|---|---|---|
| New file | no | yes, plus a spec | no | no | no |
| Lune-testable edge cases | no | yes | partly (Fighter fields only) | no | partly |
| Covers values not owned by `Fighter` | yes | yes | no | yes | no |
| Silent staleness possible | only by an outside writer | only by an outside writer | yes, by a missed mutation site | no | yes |
| Engine calls per unchanged publish | 0 | 0 | 0 | 4 gets | 0 |
| Estimated size | 20 to 30 lines | about 50 lines plus about 150 test lines | 100 to 150 lines | 8 to 12 lines | 40+ lines |
| Strains an AGENTS rule | pure rules, thin adapters | no speculative code (one caller today) | one owner per concern | none (but may not help) | correctness |

## 4. Recommendation

**Recommended (an agent proposal, not a decision): option B**, with these specifics.

1. The record is a field of each `Entry`, created in `adopt` and dropped with the entry. No module-level state.
2. The helper has the two-function, allocation-free form of section 3.2. A cleared value is stored as a private
   sentinel, so a first publish of "absent" is still reported once (it writes `nil` to an attribute that does not exist.
   Today's code already does that for every fighter that is not dashing, line 76, so this adds no new kind of write;
   that such a write is harmless is **unverified** engine behavior).
3. Run measurements L1-M1 and L1-M2 on the stack head before writing the code. They need no code and give the "before"
   numbers that criteria 9 and 10 compare with. The decision to implement does not depend on their result: the
   structural reason (cooldown attributes, section 2) holds even if the engine already ignores unchanged writes.

Why B: it is the only option that makes the delicate cases testable (first publish, clearing, non-finite numbers, a
new life) and gives a regression test against "the optimization lost an update" (criterion 4k); it works for values
from any source; and it changes neither `Fighter`, `Contract` nor any Developer 2 file. Its weakness is that it adds a
module for one caller. If the developers judge that to be speculative structure under AGENTS.md rules 6 and 7, option A
is the fallback: the same behavior in about half the code, with every edge case verified in Studio only.

**Cost (estimate):** one pull request; about 50 lines of production code in two files (one new); about 150 lines and
11 tests; five small documentation edits; one Studio session of roughly one to one and a half hours of human time (two
harness runs of about 10 minutes each, L1-M1 and L1-M2 before and after, the HUD check) plus an independent review.

**What remains for a human to decide:**

- Whether to accept a new shared module (B) or take the smaller adapter-only change (A).
- Whether L1-M1 and L1-M2 run first, who runs them, and when.
- Whether the pull request is opened now on top of #20 or after the stack is merged (section 6).
- Whether to adopt the rule "no published value is computed from the clock at publish time" for the ability contract
  pull request, and whether Developer 2 updates option A in their HUD specification accordingly (their file; Developer
  1 does not edit it).
- Whether the result of L1-M2 is expected to meet any threshold, or only to be recorded.

## 5. Acceptance criteria

A criterion is **Lune-testable** when `lune run test` can fail on it, and **Studio-only** when only a human run in
Studio (or review of the diff against a Studio result) can. Studio results come only from a human; nothing in this
document is a Studio result.

1. **The suite still passes.** [Lune-testable] `lune run test` passes with all 217 existing tests unchanged (none
   edited, deleted, skipped or loosened) plus the new ones. The pull request states the new total.
2. **CI and build.** [Lune-testable] `lune run check` and `lune run build` pass locally, and the CI `check` job is green at
   the exact head commit of the pull request, not at an earlier commit.
3. **Purity.** [Lune-testable] `tests/SharedPurity.spec.luau` passes with the new module in `src/shared` (it loads
   without Roblox).
4. **New spec `tests/Published.spec.luau`.** [Lune-testable] Each case is its own named test:
   - a. "the first publish reports every attribute, including one that is cleared" (a fresh record reports all four,
     and a `nil` value counts).
   - b. "republishing the same values reports nothing".
   - c. "one changed value reports only that attribute" (the other three report nothing).
   - d. "several changed values are reported in the order the caller asks" (publication order within a fighter:
     `CombatState`, `CombatHealth`, `CombatMaxHealth`, `CombatDashDirection`).
   - e. "a value that changes and changes back is reported both times" (guards against comparing with the first value).
   - f. "clearing a value is reported once, and setting it again is reported".
   - g. "a fresh record reports everything again" (a fighter removed and added again).
   - h. "records of two fighters never share state".
   - i. "NaN is reported on every call and infinities compare equal to themselves" (see criterion 5).
   - j. "a change that was reported but not remembered is reported again" (a failed write is retried).
   - k. "a mirror updated only with reported changes equals the full snapshot after every step of a seeded random
     sequence of fighter operations" (the same Park-Miller pattern as "invariants hold across random sequences" in
     `tests/Fighter.spec.luau` line 653, a new `Fighter` after a death as the server does it, and the total number of
     reported changes equal to the number of real changes counted independently and below four per step).
5. **Non-finite numbers behave as today.** [Lune-testable] Today no non-finite number is ever published: `Fighter.new`
   asserts a finite maximum health of at least 1 (`src/shared/Fighter.luau` line 96), `Fighter.damage` a finite
   non-negative amount (line 210), `Fighter.stun` a finite positive duration (line 180), `Fighter.update` a finite
   time (line 112), `Dash.direction` uses the character's facing when the aim is non-finite or too short and returns
   nothing only when the facing is unusable too (`src/shared/Dash.luau` lines 43 to 49 and 134 to 142), and
   `Combat.dash` also refuses a non-finite origin or look vector (`Combat.luau` line 455), so `CombatDashDirection` is
   a finite unit vector or absent. The existing tests
   "new rejects a bad max health", "update rejects a non-finite now", "stun rejects bad durations" and "damage rejects
   bad amounts" keep passing unchanged. The helper adds no assertion and never raises; `NaN` never equals itself, so it
   is reported as changed on every call, which is what today's code does (it writes every time). That is test 4i.
6. **No new remote, no contract change, no change for Developer 2.** [Lune-testable, plus a diff check] The pull
   request's diff touches none of `src/shared/Net/Contract.luau`, `src/server/Network.luau`, `src/server/Actions.luau`
   or anything under `src/client/`, and no file on any `dev2/*` branch; `tests/Net.spec.luau` is unchanged and passes.
7. **Self-test baseline and after.** [Studio-only] A human runs `selftest` with `destructive = true` and 3 players
   ([STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md) section SA) on the stack head, and again on the pull request head, on
   the same day and device. The same test ids pass; no id becomes `FAIL` or `INCONCLUSIVE` that was not before. Failures
   that already exist (for example the S10-1 distance window, [DASH_INVESTIGATION.md](DASH_INVESTIGATION.md)) are neither
   hidden nor counted as caused by this change.
8. **Values and order on every transition.** [Studio-only] The S7-1 client watcher (STUDIO_TEST_PLAN S7-1 step 1)
   prints exactly the expected lines of the plan (`CombatHealth 70`, `CombatHealth 0`, `CombatState Dead`, then
   `Attacking`, `Recovering`, `Idle`). In addition, each of the nine states is seen published at least once, with
   the debug `act` command for `Dodging` and `Casting` (no production action reaches them yet), and
   `CombatDashDirection` is a unit vector during a dash and absent after it (the harness check `cleaned_up` in S10
   and `CombatDashDirection == nil` in `src/server/SelfTest/DashChecks.luau` lines 338 and 507 cover the clearing). By
   code review, the four writes within one fighter happen in the order of section 1.1 and after the dash-direction
   reset.
9. **Firing counts before and after.** [Studio-only] With measurement L1-M1, the "before" counts are recorded on the
   stack head whatever they are. On the pull request head, 100 no-op requests produce zero firings of each of the four
   attributes on the observing client and on the server, and a request that changes one value (for example
   `damage` of 10 through the hook) produces exactly one firing of `CombatHealth` and none of the other three.
10. **Server cost before and after.** [Studio-only] With measurement L1-M2, the microseconds per no-op request before
    and after are recorded in the pull request with the date, device and number of players. This document sets no
    pass threshold; the developers decide whether the figure is worth keeping.
11. **Developer 2's HUD still updates.** [Studio-only] In a local scratch place with PR #18's HUD wired in (a local
    merge, never pushed to a `dev2/*` branch), the health bar and the state text update correctly on damage, block,
    dash, death and respawn, as they do on the stack head. If PR #18 is not available, criterion 8's client watcher is
    the stand-in for the same signals. No Developer 2 file changes.
12. **Cleanup.** [Studio-only, plus review] (a) By review, no module-level table or closure holds a record; the record
    is a field of `Entry`, so it is removed when `remove` drops the entry on `CharacterRemoving`, on `PlayerRemoving`
    and when `onCharacter` replaces it (lines 111 to 123, 293, 335 to 344). (b) On death the dead fighter's record
    stays until the entry is removed, and the final `Dead`, `0`, `100` is published once (S7-1 `lethal_state`, in
    `LifecycleChecks.luau`). (c) On respawn the new entry's first publish writes all four attributes (S7-1
    `respawn_state`, S11-4 `new_life_idle`). (d) The leave-mid-action checks (S9-4f, S10-4e) and a repeated join, leave
    and respawn run (procedure P3) show no error and no growth of instances.
13. **Documentation in the same pull request** (AGENTS.md, Documentation). [Review-only: neither Lune nor Studio can
    fail on it, so a reviewer checks the diff.] The header comment of `Combat.luau` (lines 5 to 6: three attributes
    named, four written), [ARCHITECTURE.md](ARCHITECTURE.md) section 6 (the mirror sentence at line 194), R2 in
    [PERFORMANCE_RISKS.md](PERFORMANCE_RISKS.md), finding L1 in [COMBAT_AUDIT.md](COMBAT_AUDIT.md),
    [STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md) (L1-M1 and L1-M2 under "Performance procedures"), and
    [TASKS.md](TASKS.md) (a row for the task, with the ID Developer 1 assigns, and its status) are updated. The
    integration contract sentence "change only when the value changes" needs no edit.
14. **Independent review.** [Review-only: a process check.] An independent review (Codex, per AGENTS.md) completes
    and its findings are resolved before a human merges. "Passed" is reported only if it completed.

Criteria 13 and 14 are the two that carry neither tag: they are process checks, not engine or Lune checks, and are
listed so that the pull request description (AGENTS.md, Pull requests, item 5) can report them.

## 6. Rollout and size

**One pull request**, from a new branch `go/changed-only-publish` (Developer 1's prefix, D-016; the name and a task ID
are for Developer 1 to assign when the work is authorized). Files:

| File | Change |
|---|---|
| `src/shared/Published.luau` | new, about 30 to 40 lines |
| `src/server/Combat.luau` | about 12 to 18 lines: require, `Entry` field, initializer in `adopt`, body of `publish`, header comment |
| `tests/Published.spec.luau` | new, 11 tests, about 130 to 180 lines |
| `docs/ARCHITECTURE.md`, `PERFORMANCE_RISKS.md`, `COMBAT_AUDIT.md`, `STUDIO_TEST_PLAN.md`, `TASKS.md` | small edits, criterion 13 |

**Which pull request it must be based on.** `git diff` between the remote heads of the stack shows who changes
`src/server/Combat.luau`:

| Step | Change to `Combat.luau` | What it means for this work |
|---|---|---|
| `main` to #7 (`go/input-system`, `067108d`) | 2 lines added, 2 removed (the header comment only) | On `main` and in #7 `publish` writes three attributes and the `settle` there is per player (`settle(player, entry)`); the L1 loop does not exist yet. |
| #7 to #8 (`go/light-combo`, `d47da2c`) | 218 added, 60 removed | Introduces the global `settle()` loop that publishes every fighter (finding L1 begins here). |
| #8 to #9 (`go/directional-dash`, `00cfcd2`) | 66 added | Adds `CombatDashDirection`, the dash-direction reset and `Combat.dash`. |
| #9 to #10 (`go/blocking`, `483458f`) | 49 added, 1 removed | Adds `blockStart` and `blockEnd`, two more `settle` callers. |
| #10 to #11 (`go/overnight-docs`, `a303fd6`) | none (only tests and docs) | No effect. |
| #11 to #20 (`go/selftest`, `694b53b`) | 14 added, 8 removed, only in the Studio hook (lines 492 to 525) | Adds the harness that criteria 7 and 12 use. |

The change needs the four attributes (#9), all the `settle` callers (#10) and the harness that verifies it (#20), so it
must be **based on `go/selftest` (#20)**. A pull request based on #10 would lack the harness; one based on `main` or
#7 would have no L1 to fix.

**Merge-up consequences.**

- Its hunks (the `Entry` type at lines 49 to 56, `publish` at 68 to 77, the `adopt` initializer at 270 to 281) do not
  overlap #20's hunk (lines 492 to 525), so a merge of the stack into the branch is clean today. This was reasoned from
  the diffs above and was not dry-run; nothing was written.
- It becomes the seventh link: #7, #8, #9, #10, #11, #20, then this one. It can merge only after #20. Following
  [MERGE_READINESS.md](MERGE_READINESS.md) section 3, each step is a merge commit (never squash or rebase, because later
  branches contain earlier commits), the base is retargeted with `gh pr edit <n> --base main`, and the `check` job
  runs once more. That is one more wait, and no more.
- If a lower branch of the stack changes after review (a Codex fix in #8 to #10, or the dash correction that
  [DASH_INVESTIGATION.md](DASH_INVESTIGATION.md) may lead to in M1), the change must be merged up into this branch with
  a merge commit. The likely conflict points are the `Entry` type and the `adopt` initializer, because a lifecycle fix
  for finding M2 or a dash change may add a field to `Entry` at the same lines.
- The pull request that adds the ability attributes (the contract pull request, [ABILITY_ARCHITECTURE.md](ABILITY_ARCHITECTURE.md)
  section 5) edits `publish` as well, so it should start after this one lands and use `write` for every new attribute.
- Developer 2's open pull requests do not touch `src/server/`. PR #18 adds only `src/client/Hud/` and a Lune spec
  (checked with `git diff --stat` against `main` at `c6a8517`), so there is no file to coordinate. The Lune suite on
  `main` plus #18 has its own count; "217" here is the count on this stack.

**Alternative:** wait until the stack is merged and base the pull request on `main`. That removes every merge-up cost
and delays the work until after the merge authorization; the harness and the contract pull request both need the stack
anyway, so the delay is mostly a scheduling choice for Developer 1.

## 7. Out of scope, risks, rollback and open questions

**Out of scope.**

- Any ability, status, element or cooldown attribute, and the contract pull request that introduces them.
- Finding L2 (the repeated `die`: combo interruption, movement stop, timer re-arm). Only its `publish` part gets cheaper.
- Risk R1 in [PERFORMANCE_RISKS.md](PERFORMANCE_RISKS.md): skipping `sync` and `settle` for a request refused before it
  touches a fighter, and the `rearm` pass. R1 and R2 multiply, so doing R2 alone leaves the O(n) passes.
- Findings H1, M1 and M2, and any change to `Fighter`, `LightCombo`, `Movement`, `Network`, `Actions` or `Contract`.
- A periodic "republish everything" heal for a writer that does not exist. Not proposed (no speculative code).
- Any measurement threshold, any change to the rate limiter and any change to Developer 2's files.

**Risks and how each is covered.**

| Risk | How it is covered |
|---|---|
| A change is skipped when it should be written (a stale client) | Test 4k (mirror equals snapshot after every step); criteria 7, 8 and 11 in Studio. |
| The engine suppresses unchanged writes already, so the gain is small | Measured by L1-M1 and L1-M2 before the work. The contract guarantee and the cooldown ordering stand regardless. |
| A later attribute is computed from the clock at publish time | The rule in section 2; the no-op spam test of criterion 9 becomes a standing check for every added attribute. |
| A second writer of a `Combat*` attribute appears | None exists today (`git grep` over `src`, the harness and every `dev2/*` branch). A new writer must go through `write`; review item for the contract pull request. |
| Merge conflicts at `Entry` and `adopt` | Section 6; land this first, or merge it up. |
| A harness check or the HUD relies on a repeated signal | None found: the HUD re-renders idempotently and reads on bind; the harness check `state_timeline` relies on the opposite (no extra firing). Criteria 7 and 11 would show any case. |

**Rollback.** Nothing persists: the record is memory on the entry, no data format, remote or contract changes. Revert
the merge commit with `git revert -m 1 <merge>` on a new branch through a pull request ([MERGE_READINESS.md](MERGE_READINESS.md)
section 3). Developer 2's HUD behaves the same before and after, so nothing on their side needs to move.

**Open questions for the humans.**

1. Option B (a new shared module, tested in Lune) or option A (adapter only, tested in Studio only)?
2. Run L1-M1 and L1-M2 on the stack head before the work starts? Who runs them, and with how many players (the player
   limit of the Studio local server is unverified here)?
3. Open the pull request now on top of #20, or after the stack is merged?
4. Should the pull request also add `debug.profilebegin` labels around `sync`, `settle` and `rearm` so that the
   MicroProfiler can show their share? It would be production code added for a measurement, so it is left out of this
   proposal unless a developer asks.
5. Adopt "no published value is computed from the clock at publish time" as a written rule of the ability contract pull
   request, and ask Developer 2 to update the formula placement in their cooldown clock proposal?
6. Is there a threshold in L1-M2 below which the developers would rather keep the current code and only apply the rule
   in section 2?

## 8. What was checked for this document

Verified by the agent: the code and test references above (read in this checkout), the `git diff --stat` figures between
the remote heads of the stack, the single-writer search (`grep` over `src` and `git grep` over the `dev2/*` remote
branches), the HUD references at `c6a8517` and the cooldown clock proposal at `9d80dac` (read with `git show`, no Developer 2
branch was changed), and `lune run test` (217 passed, 0 failed). Not run: `lune run check`, `lune run build` (no code
changed), and every Studio measurement and criterion marked Studio-only.
