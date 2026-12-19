# Developer 2 work: contract compatibility and dependency report

Status: **review record by Developer 1's agent, read-only.** Nothing on any `dev2/` branch was changed, pushed or
deleted. Every open Developer 2 pull request (#2, #12 to #16, #18) was read at its current head with
`git show origin/<branch>:<path>` and compared with [INTEGRATION_CONTRACTS.md](INTEGRATION_CONTRACTS.md) on `main`
and with the code on the combat stack. Nothing here is a human decision. Heads re-read 2026-12-19 after Developer 2's
Block 3 report: #2 bea2337, #12 9f8e419, #13 c953a04, #14 f39190a, #15 9d80dac (was b418d4f; docs only, `HUD_SPEC.md`
sections 7.2 and 7.3), #16 56f8b9a, #18 c6a8517 (draft; was af20cb9).

## 1. Result in one table

| PR | Content | Touches `src/` | Contract check | Depends on | Verdict |
|---|---|---|---|---|---|
| #18 | Health and state HUD (`src/client/Hud/`, `HudModel` and its Lune spec) | yes, client only | reads only `CombatHealth`, `CombatMaxHealth`, `CombatState`; all on `main`; no remote, no `FireServer`, no `OnClientEvent`; rebinds on `CharacterAdded`, cleans up on `CharacterRemoving` | wiring needs #7 | Compatible. At `c6a8517` the four earlier findings are resolved; the independent re-review asks for changes (1 medium, 1 low); see 2. |
| #15 | HUD specification | no | fallbacks for every unimplemented input; proposals are marked Proposed | proposals need a contract PR | Compatible, with the cooldown-publish hazard in section 3. |
| #14 | VFX specification | no | reads `CombatDashDirection` (#9, unmerged), proposes `CombatElement`, `CombatStatus`, `CombatStatusEndsAt` | #9 merge, ability contract | Compatible if built against mocks until then. |
| #16 | Multiplayer playtest protocol | no | uses merged and unmerged names correctly labelled | the dash distance decision | One expectation needs updating, see 2. |
| #2 | Steam and ability specification, revision 2 | no | one inconsistency about `slot`, one wording point about `Combat.hurt`, see 4 | T1.0 human decisions | Compatible after the slot decision. |
| #12, #13 | Arena layout, environment kit plan | no | none | Studio place, human steps | Compatible. |

Nothing on a Developer 2 branch conflicts with the stack's code, the network contract or the architecture rules.
A dry-run merge of each Developer 2 branch with `main` is clean (GitHub reports every one `MERGEABLE`, `CLEAN`).

## 2. Items that need a decision or an update from their owner

1. **#16, PT-05a expects "about 14 studs" of dash travel.** Measured travel is 10.0 to 12.6 studs (22 client-owned
   dashes, S10-8 parts A to E, developer-reported). DC-1 ([DASH_INVESTIGATION.md](DASH_INVESTIGATION.md), section 0), agreed by both developers
   as provisional on 2026-12-19, keeps 14 as the planned distance and records about 12 as the delivered one, with an
   acceptable window of 9 to 15. Action: Developer 2 changes PT-05a to "planned 14, delivered about 12, pass 9 to 15".
   Developer 1 does not edit their file. The same
   14 appears in `ARENA_LAYOUT.md` (lines 163, 369, 381, 382, 539), `STEAM_AND_ABILITIES_SPEC.md` (209) and
   `art/concepts/steam-reaction-flow.svg` (57); all follow the decision.
2. **#18, review findings.** The four findings posted on 2026-12-19 (two medium on the stock health bar's restore, two
   low on the width scale and unused exports) are **resolved** at `c6a8517`. An independent re-review of that head
   (Codex, static, read-only) returned **changes requested**, not yet posted on the PR (it waits for Developer 1's OK):
   - Medium: if `stop()`'s first restore of the stock health bar fails and `start()` is then called with no
     `Players.LocalPlayer`, `start()` bumps the session id and returns; the pending restore thread sees a stale id and
     exits, so the stock bar stays disabled. The agent read the code and confirms the sequence. The client entry point
     always has a `LocalPlayer`, so the practical risk is small, but the fix is small too (check `LocalPlayer` before
     invalidating the session).
   - Low: the malformed-width tests all use a height of 1080, where the ordinary scale and the fallback are both 1, so
     a regression that ignores bad widths would still pass. Use 720 or 2160.
   The agent's own read (no Studio) adds two low concerns that need a Studio measurement: the width scale is exactly 0
   for a viewport of 24 px or less (a camera that reports 1 by 1 in the first frames would hide the HUD until the next
   size change), and the touch layout is chosen from the last input type at mount. Smaller notes: no Lune test covers
   `HudController`; retry loops end silently; the first relative require outside `src/shared`. In a scratch checkout of
   `c6a8517` the agent's `lune run check` and `lune run build` passed (77 tests, 0 failed). Studio regression and
   the mobile relocation are developer-reported only (section 7). Not a blocker for the combat stack; a human merges #18
   only after Developer 2 answers the re-review and the narrow-width and cold-start checks are done.
3. **#15 and #14 propose attributes and a remote that do not exist** (`CombatElement`, `Ability<N>ReadyAt`,
   `Ability<N>Duration`, `CombatStatus`, `CombatStatusEndsAt`, a server-to-client remote `CombatFeedback`). They are
   correctly labelled Proposed with fallbacks. They become real only through the contract pull request in
   [ABILITY_ARCHITECTURE.md](ABILITY_ARCHITECTURE.md), section 5. Note the name difference: the local ability contract
   suggested `CombatCooldown` attributes, Developer 2 proposes `Ability<N>ReadyAt` and `Ability<N>Duration`. Developer
   2's names are the better fit (one pair per slot). Recommended: adopt theirs, decided in the contract PR.

## 3. Hazard in the cooldown clock proposal (#15, section 5)

Developer 2 compares `os.clock()` and `workspace:GetServerTimeNow()` and recommends option A: the server translates
a cooldown end to server time when it publishes the attribute. That is right, and it needs no change to the pure
`Fighter`. The code today uses `os.clock()` for every state (`Combat.luau`).

The hazard is how it is published. `Combat.settle` rewrites every fighter's attributes on every request that
reaches the combat code ([COMBAT_AUDIT.md](COMBAT_AUDIT.md), L1). If `Ability1ReadyAt` is computed as `GetServerTimeNow() + remaining` inside
that path, each call produces a slightly different number, so the attribute changes, and replicates, on every
action by anyone. The value must be computed once, when the cooldown starts, and published once. Recommended order:
make `publish` write only changed values (the L1 remediation) before any slot attribute is added. Without that, the
cost of publishing grows with every attribute added.

## 4. Steam and abilities specification (#2) against the combat code

| Spec statement | Code or contract today | Result |
|---|---|---|
| Abilities are `Fighter` actions: `state = "Casting"`, `activeSeconds`, `recoverySeconds`, `cooldownKey = "Ability:1"`, `cooldownSeconds` | `Fighter.ActionSpec` has exactly these fields; `Combat.startAction(player, spec)` already starts one (used by the debug `act` command) | Compatible |
| Cooldown starts at action start | `Fighter` sets the end from the start time; ready exactly at the end (tested) | Compatible |
| Hit goes through `Combat.hurt` and honours block | `hurt` is a local function in `Combat.luau`, not exported; block mitigation is applied at hit resolution, in `resolveHit` | Wording only: an ability executor lives in `Server/Combat` or is handed the function. No design change. |
| `ActionRequest` gains `slot` (1 to 4), `dx`, `dz`; "Phase 1 executor accepts 1 and refuses 2 to 4" | Contract rejects any extra key today; `dx`/`dz` exist only on `Dash` | **Inconsistent with the decision sheet** (next row) |
| Fire and Water abilities are both called "slot 1" (`cooldownKey Ability:1`) | The T1.0 sheet, row 3, puts Fire on key 1 and Water on key 2 for every player (Candidate A) | **Conflict.** If both abilities share slot 1 and one cooldown key, using one locks the other. Under Candidate A the slot must be an index into the player's own ability list (1 Ember Burst, 2 Tidal Pulse), the cooldown key is per slot, and the executor accepts 1 and 2. If a single-element kit is chosen later, slot 1 is that element's first ability. Decide when the contract PR is written. |
| Reaction checked before the hit's status is applied; matched status is consumed | `ReactionRules.find(a, b)` returns the reaction for two element ids, order-free | Compatible: the caller passes the ability's element and the victim's status element |
| Steam limits (dedupe, refresh, per-owner, global 8) | `Reactions.Steam.maxActive = 8`; the rest is not in `Config` | Compatible; the extra fields are a contract addition |
| 0.5 s Steam tick, status timers: "integrated into the single server event timer, no per-frame loop" | `rearm` wakes for the soonest due moment across fighters | Compatible. The timer function must learn two more kinds of due moment (status end, Steam tick). |

## 5. What this means for the order of work

1. Merging the stack (or at least #7 and #20) unblocks the HUD wiring (one line) and every presentation read of
   `CombatDashDirection`.
2. The contract PR (slot, aim, element attribute, slot cooldown attributes, feedback remote, input keys) is the
   gate for Developer 2's Stage 1B HUD and for the elemental slice. It needs both developers' approval and the T1.0
   decisions that fix the slot meaning ([ABILITY_ARCHITECTURE.md](ABILITY_ARCHITECTURE.md)).
3. Developer 2's physical arena checks (traversal, camera) and two-player tests stay deferred to the joint playtest
   and the Team Create integration ([TEAM_CREATE_PREPARATION.md](TEAM_CREATE_PREPARATION.md)). Config A (160 by 160
   baseline) is Developer 2's Provisional arena baseline (`ARENA_LAYOUT.md` says neither configuration is approved until a
   human runs the single-session A/B check and both developers record a decision; no `DECISIONS.md` entry approves one);
   Config B (duel) stays optional. Mobile notch padding stays deferred. Part count (reconciled, not a defect): the repository's 53 is
   the sum of the layout's folder counts (9+12+8+8+4+3+9, KillPlane included), equals the 53 rows of its part table, and is
   the builder's expected value (the builder counts every `BasePart` under `Arena`); the 24 colliders agree. Developer 2
   then supplied the export check's output (developer-reported, see section 7): `Parts=54 (exp 54) Colliders=24 (exp 24)`,
   explained as the 53 layout parts plus an `Origin` part. That reconciles the two figures: the 54 includes one part the
   layout's table does not list. What is still open is documentary: the repository's `ARENA_LAYOUT.md` and the builder's
   expected value still say 53, and the `Origin` part is in neither; Developer 2 updates their files (Developer 1 does not edit
   them).
4. PR #18: earlier findings resolved at `c6a8517`; the re-review's medium and low findings (section 2) go to Developer 2 first.
5. `TASKS.md` ownership lists `src/` as Developer 1's and has no row for `src/client/Hud/` (Developer 2) or
   `src/client/Feedback/` (Developer 1); both were agreed in PR #18's comments and are recorded only in
   [PLAYTEST_AND_INTEGRATION.md](PLAYTEST_AND_INTEGRATION.md), section 4. A human adds the rows.

## 6. Not done

No Developer 2 branch, document or Studio place was touched. No contract change was made. No physical or
multiplayer check was performed on Developer 2's art and arena.

## 7. Developer 2's Block 3 report against the repository (read 2026-12-19, all branches read-only)

The report reached Developer 1 through chat. "Block 3" is defined in no Developer 2 branch; its only trace in the
repository is one PR #18 comment (20:58 UTC) saying the Studio regression check on `c6a8517` would run "alongside Block 3".
Developer 2's latest commit (docs only) is later than that comment.

| Reported | What the repository holds | Label |
|---|---|---|
| Config A: 160 by 160 baseline, 54 parts, 24 colliders | design and offline audit of 24 colliders recorded; the count there is 53 parts | design recorded; 53 in the repository, 54 in the export check: reconciled as 53 plus an `Origin` part (developer-reported, section 7), not a defect; the layout document still says 53 |
| Config B stays reversible | toggle design and scripts recorded; every Observed cell blank | design recorded; Studio cycle developer-reported |
| Modular kit 10 of 10 prefab audits | an offline Lune static check (10 definitions, 33 parts) is recorded and labelled not Studio; the Studio audit's Observed cell is blank | static result recorded; Studio result developer-reported |
| Eight VFX gallery cells built | builder script recorded as Command Bar text; Observed blank | developer-reported |
| Grayscale check still unobserved | recorded as Unmeasured | consistent |
| #18 at `c6a8517`: Studio regression passed, 77 of 77 Lune tests | the code and tests are in the branch; the agent's scratch run confirms 77 passed; the PR comment says the Studio check would still run | tests verified by the agent; Studio regression developer-reported through chat; independent re-review: changes requested (section 2) |
| Mobile portrait and landscape relocation passed | PR comment only (391 by 758 and 733 by 391, attributed to Block 2); the review had asked for 300 and 320 px | developer-reported; the narrow cases are not covered |
| VFX stress peak 67 to 68 ms (p95, worst), no leaked parts or emitters | targets only (P3: zero leaks); no measured value; the checklist defines median and worst of three frames, not p95; no pass threshold | developer-reported |
| Physical traversal, camera, multiplayer pending | recorded as blank Observed cells | consistent: still pending, and not covered by the export check below |
| Export check (Script 5A, supplied 2026-12-19): `[B5-EXPORT-READY] PrototypesRemoved=true GrayscaleRemoved=true Parts=54 (exp 54) Colliders=24 (exp 24) ForbiddenScripts=0`; `Confluence_Arena_v1.rbxm` exported outside Git | the script and the `.rbxm` are in no branch (a binary export stays outside Git by AGENTS.md); `ARENA_LAYOUT.md` records 53 parts and 24 colliders | **developer-reported**; the agent ran no Studio and has not opened the export. 54 = 53 plus `Origin`, as reported. It shows the export's counts and that no prototypes, grayscale or scripts remain; it shows nothing about traversal, camera or multiplayer |
| Animations blocked; arena export blocked | the animation block is in `DEVELOPER2_TASKS.md` on `main`; the arena-export gate is in no Developer 2 branch, only in Developer 1's Team Create document | animations recorded; export gate is Developer 1's rule |

Developer 1 provisionally approved, in chat, the dual-ability harness (both abilities on every player) as a
development-only test approach (Provisional, not recorded as Decided; [ABILITY_ARCHITECTURE.md](ABILITY_ARCHITECTURE.md),
candidate A). A mid-air clash is a candidate, not approved. The remaining T1.0 rows are still open.
