# Developer 2 work: contract compatibility and dependency report

Status: **review record by Developer 1's agent, read-only.** Nothing on any `dev2/` branch was changed, pushed or
deleted. Every open Developer 2 pull request (#2, #12 to #16, #18) was read at its current head with
`git show origin/<branch>:<path>` and compared with [INTEGRATION_CONTRACTS.md](INTEGRATION_CONTRACTS.md) on `main`
and with the code on the combat stack. Nothing here is a human decision. Heads at the time: #2 bea2337, #12 9f8e419,
#13 c953a04, #14 f39190a, #15 b418d4f, #16 56f8b9a, #18 af20cb9.

## 1. Result in one table

| PR | Content | Touches `src/` | Contract check | Depends on | Verdict |
|---|---|---|---|---|---|
| #18 | Health and state HUD (`src/client/Hud/`, `HudModel` and its Lune spec) | yes, client only | reads only `CombatHealth`, `CombatMaxHealth`, `CombatState`; all on `main`; no remote, no `FireServer`, no `OnClientEvent`; rebinds on `CharacterAdded`, cleans up on `CharacterRemoving` | wiring needs #7 | Compatible. Its own findings (below) are theirs to fix. |
| #15 | HUD specification | no | fallbacks for every unimplemented input; proposals are marked Proposed | proposals need a contract PR | Compatible, with the cooldown-publish hazard in section 3. |
| #14 | VFX specification | no | reads `CombatDashDirection` (#9, unmerged), proposes `CombatElement`, `CombatStatus`, `CombatStatusEndsAt` | #9 merge, ability contract | Compatible if built against mocks until then. |
| #16 | Multiplayer playtest protocol | no | uses merged and unmerged names correctly labelled | the dash distance decision | One expectation needs updating, see 2. |
| #2 | Steam and ability specification, revision 2 | no | one inconsistency about `slot`, one wording point about `Combat.hurt`, see 4 | T1.0 human decisions | Compatible after the slot decision. |
| #12, #13 | Arena layout, environment kit plan | no | none | Studio place, human steps | Compatible. |

Nothing on a Developer 2 branch conflicts with the stack's code, the network contract or the architecture rules.
A dry-run merge of each Developer 2 branch with `main` is clean (GitHub reports every one `MERGEABLE`, `CLEAN`).

## 2. Items that need a decision or an update from their owner

1. **#16, PT-05a expects "about 14 studs" of dash travel.** Measured travel is 10.4 to 12.3 studs (S10-8 parts A and
   B, developer-reported). Whether 14 stays the target or about 11.5 becomes the accepted figure is the open dash
   decision ([DASH_INVESTIGATION.md](DASH_INVESTIGATION.md)). Until it is decided the pass criterion in PT-05a is
   ambiguous. Action: Developer 2 changes the criterion after the decision. Developer 1 does not edit their file.
2. **#18, review findings (posted on the PR on 2026-12-19):** two medium findings (the stock health bar's setting is
   read and restored through failure paths that can leave it hidden or restore a wrong value) and two low ones (the
   width scale). Developer 2's Studio checks passed; mobile layout is not verified. Not a blocker for the combat
   stack.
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
   baseline) is the approved arena baseline; Config B (duel) stays optional. Mobile notch padding stays deferred.
4. Functional HUD defects (PR #18's findings) still need remediation by their owner before that PR is merged.

## 6. Not done

No Developer 2 branch, document or Studio place was touched. No contract change was made. No physical or
multiplayer check was performed on Developer 2's art and arena.
