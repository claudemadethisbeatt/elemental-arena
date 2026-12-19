# Developer 2 pull request reviews and the Steam design review

Reviews of Developer 2's pull requests #12 to #16 and of the Steam design in pull request #2, written on
2026-12-19 by Developer 1's agent. **These are reviews, not decisions.** Nothing here confirms a design item,
changes a number, or merges anything. Every status below is a recommendation to the two human developers.

**Method.** Each pull request was checked against the repository as it is now (`main` plus that one branch,
merged locally for the review) by an independent read-only reviewer (Codex) and by Developer 1's agent, who
spot-checked the claims that mattered (arithmetic, file contents, part counts, palettes, dates). Nothing was
run in Studio. The full findings, with file and line, are in one comment on each pull request; this file keeps
the status, the blocking points and the open decisions. No Developer 2 branch was changed.

Statuses: **Approved for integration** (can be used as is by code or Studio work now), **Approved as
provisional design** (sound as a proposal, may be merged as Provisional), **Changes requested**, **Blocked by
a dependency**.

## 1. Results

| PR | Package | Status | Why | Integration depends on |
|---|---|---|---|---|
| [#12](https://github.com/claudemadethisbeatt/elemental-arena/pull/12) | D2-02 arena layout | **Changes requested** | Seven blocking points: the ramp wedge orientation is disputed and must be verified in Studio; the "unobstructed sightline" claim is false for the NW to NE and SW to SE pairs and the diagonals; the open square is smaller than advertised; spawn protection is switched off against D-019; symmetric pads do not make random neutral spawning fair; the `KillPlane` catches nobody; dash compatibility is asserted. | A human with a Studio place; D-018 confirmation; server fall handling (Developer 1) |
| [#13](https://github.com/claudemadethisbeatt/elemental-arena/pull/13) | D2-03 asset plan | **Changes requested** | Four blocking points: a 16-stud arch cannot leave a 12-stud opening between 4-stud piers; the collider count (21) disagrees with D2-02 (23); dimensions are not in one local-axis convention; unescaped `\|` breaks the Markdown tables. | PR #12 approved first |
| [#14](https://github.com/claudemadethisbeatt/elemental-arena/pull/14) | D2-04 VFX spec | **Changes requested** | Seven blocking points: the gallery builder deletes all of `Workspace.Prototypes`; the budgets are scenarios, not worst cases; cleanup is incomplete; `CombatStage` and `CombatFeedback` are invented names; several shapes cannot be one native Part; the gallery cannot do its own grayscale test; dash chevron direction. Runtime integration is **blocked by a dependency**. | T1.0, T1.6, T1.7, Q-03, Q-06 and a presentation contract from Developer 1 |
| [#15](https://github.com/claudemadethisbeatt/elemental-arena/pull/15) | D2-05 HUD spec | **Changes requested** | Six blocking points, the first stale only because pull request #5 merged after it was written: dependency statements; ability and gamepad bindings that do not exist; an inconsistent contract matrix; `READY` shown when there is no data; feedback events without a recipient; an assumed Phase 1 ability. The health and state part (`CombatState`, `CombatHealth`, `CombatMaxHealth`) is correct and buildable once Q-06 is agreed. | Q-06 for any code; T1.0, T1.6, T1.7, Q-02, Q-03 for ability and cooldown parts |
| [#16](https://github.com/claudemadethisbeatt/elemental-arena/pull/16) | D2-07 playtest protocol | **Changes requested** | Nine blocking points: a smoke test and the formal T1.10 playtest are mixed; prerequisites are incomplete; pass conditions need server internals; combat checks have no numbers; conditional proposals read as expected behavior; button mashing cannot measure rates; the P1 to P3 procedures were replaced; exact Output logs invite personal data into a public repository; the result vocabulary allows a premature GO. | T1.3 to T1.9, Q-02, Q-03 and S5 for the formal run; nothing for the current-build path |
| [#2](https://github.com/claudemadethisbeatt/elemental-arena/pull/2) | D2-01 Steam draft | **Approved as provisional design** (as a starting point, not for T1.0) | See section 3. The eight gaps from the T1.0 review notes are still open and the new questions below are added; T1.0 cannot be Confirmed yet. | Both developers' decisions (section 4) |

Common points across #12 to #16: each is a documentation or concept-art change only (no source, no build
change), each uses only the files its package allows, each SVG parses with no script, external reference or
embedded binary, nobody claims a Studio result that was not run, and no Roblox ID was invented. The usual
problem is the same everywhere: a number or a guarantee stated more firmly than the evidence allows.

## 2. What Developer 2 does next

See [DEVELOPER2_TASKS.md](DEVELOPER2_TASKS.md), "Next assignments". In short: fix each pull request on its own
branch with new commits after `git merge origin/main` (no rebase, no force-push), retarget pull request #2 to
`main`, and write the Steam specification revision. Nothing is merged until both developers agree.

## 3. Steam design (pull request #2)

### 3.1 Bringing it up to date without losing the contribution

- The pull request's base is `go/phase-0-foundation`, which is merged (pull request #1) and only still exists
  as a branch. The pull request's content is one commit, `8f3e6fe`, that adds 96 lines to
  `docs/GAME_DESIGN.md` and nothing else.
- `docs/GAME_DESIGN.md` has not changed on `main` since the branch point (`0dd1d03`), and a trial merge of
  `main` into the branch is clean (no conflicts).
- Needed: change the pull request's base to `main` (GitHub: Edit, base branch). The diff stays the same 96
  lines. Optionally `git merge origin/main` on `dev2/steam-design` (a merge, not a rebase, so `8f3e6fe` is kept
  as it is). Update the description's section 8 (it says the pull request depends on pull request #1, which is
  merged) and section 4 (CI is no longer pending). The work package D2-01 already asks for this and asks that
  the new work be added below the draft as "WP-B revision 2", not over it.
- The retarget is a change to Developer 2's pull request, so it is left to Developer 2, or to Developer 1 with
  Developer 2's agreement. Nothing in the branch needs to change for it.

### 3.2 The draft against the combat systems that now exist

The eight gaps already recorded in [TASKS.md](TASKS.md), "T1.0 review notes", still stand (order of effects,
the `ActionRequest` contract, Steam ownership, check order at limits, patches, scope, numbers, dependencies).
The draft has not changed since they were written. Reading it against the systems built since then (T1.1 on
`main`; T1.2 to T1.5 on unmerged branches, Temporary numbers) adds these points. None of them is a ruling.

1. **What `ReactionRules` really does.** The draft says "the reaction itself is already server-side
   (`ReactionRules`)". That module only answers which reaction two elements make (`find`). Trigger checks,
   the cap, refresh, per-player limits, ownership, ticking and cleanup do not exist; they are T1.7. The only
   data field today is `maxActive = 8` in `Config/Reactions`. Per-player limits, a merge radius and a dedupe
   window would be new fields in a shared config schema (a change both developers see).
2. **Block.** Block (T1.5) mitigates a direct hit from the front arc (Temporary: 80 degrees half angle, 25%
   damage taken) and a stun breaks it. Ember Burst and Tidal Pulse are directional hits, so they could go
   through the same path; Burning and the Steam cloud have no direction and cannot. The draft says "block does
   not help" only for Scald. Undecided: are ability hits blockable, does a blocked hit still apply its status,
   does block stop knockback.
3. **Dash.** The dash (T1.4) is movement with no hit immunity. The draft assumes a player can dash out of a
   cloud (a 14 stud dash does clear an 8 stud radius). Undecided: does a dash dodge a projectile.
4. **Movement ownership.** A 20% slow and a 6 stud knockback both change the same character that the dash moves
   with a bounded server constraint (`Server/Movement`). The dash's own engine behavior (exit momentum, a
   client-owned character) is not Studio-verified (S10). Knockback should go through the same bounded path or
   wait for S10; a raw impulse is not acceptable.
5. **Status model.** The fighter has timed states (stun, cast, block) but no status effects. Burning, Soaked
   and the slow need a small pure module with injected time, driven by the existing single scheduler, not one
   timer per status and not a per-frame loop. The Steam tick (every 0.5 s) likewise needs one scheduler for all
   clouds, not one per cloud.
6. **Contract.** `ActionRequest` carries `{ action, seq }`, plus `dx` and `dz` only on `Dash`. An ability
   needs a slot and an aim. The shape (reusing the `dx`, `dz` pattern with a unit length check, or the server
   deriving aim from the character's facing) is a shared interface change for both developers. The key binding
   for ability 1 is also not in `Config/Input` yet.
7. **Casting.** `Casting` is a timed state, and the cooldown counts from the action's start, so a 0.25 s and a
   0.35 s cast fit. Undecided: does a stun during the cast cancel the projectile, and does starting an ability
   interrupt a combo (every non-combo action does today).
8. **Hit resolution.** A 40 stud projectile at about 80 studs/s takes about 0.5 s. The consistent choice with
   the rest of the server is to resolve it at a computed time with one scheduled event, not a per-frame
   simulation; the wave is a swept box. Not built; a performance risk if done per frame.
9. **Scale, as arithmetic and not as balance.** At 100 health and the Temporary combo (6, 6, 7, 10 over about
   2.75 s with recoveries), a full combo is 29 damage. Ember Burst is 12 plus 6 Burning (18 per 6 s), Tidal
   Pulse 8 (per 7 s), and standing in Steam for its whole 5 s is 20. The draft leaves health undefined; the
   repository has 100 as a Temporary value (D-019).
10. **Cleanup rules need a round concept.** "Removed at round end" and "on death of the owner" depend on Q-02
    (match structure), which is undecided.
11. **Scope.** The draft needs statuses, patches, a server-ticked zone, projectile and wave hit detection and
    knockback: five new systems. The T1.0 notes already suggest dropping the patch overlap path and keeping
    the status path plus the Steam zone for the first slice.

## 4. Decisions that need both developers

Listed, not decided. Each needs a recommendation from Developer 2's revision 2 and a joint answer.

1. Steam mechanic for the first slice (A Veil, B Scald, C Pressure; the draft recommends B) (Q-01).
2. The reaction trigger for the first slice: statuses, patch overlap, or both (the notes recommend statuses
   only).
3. Order of effects: is the reaction checked before statuses are applied, and does the triggering hit still
   apply its own status.
4. Ownership of a reaction-made Steam, kill credit, and whether Steam hurts its creator.
5. Check order at the limits (dedupe, refresh, per-player, global) and what a refresh does at the global cap.
6. Whether ability hits are blockable, whether a dash dodges them, and whether block stops knockback.
7. Whether knockback is in the first slice or waits for S10.
8. The ability request shape (slot, aim source) and its key binding.
9. Cleanup at death and at round end (Q-02) and who gets which element (Q-03).
10. Max health and base melee damage the numbers are scaled to (Temporary today: 100 and 6, 6, 7, 10).
11. Q-06: who owns client HUD code, which blocks any HUD or presentation code in `src/client/`.

No ability design or balance value was finalized in this review.
