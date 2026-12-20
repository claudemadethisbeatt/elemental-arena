# T1.0 decision sheet: Steam and the first two abilities

**Status: a recommendation for both developers, not a decision.** Nothing here confirms a design item or a
number (AGENTS.md). Prepared on 2026-12-19 by Developer 1's agent from [DEVELOPER2_REVIEWS.md](DEVELOPER2_REVIEWS.md),
Developer 2's draft (pull request #2, commit `8f3e6fe`) and Developer 2's revision 2 (`docs/STEAM_AND_ABILITIES_SPEC.md`
on `dev2/steam-design`, commit `ea2f343`, not yet on `main` and not yet re-reviewed by Developer 1). Numbers are
Temporary or Provisional. **Nothing elemental is built until both developers confirm the rows marked "needed
first" and the contract changes at the bottom** (T1.6 and T1.7 stay `todo`).

The answer to each row is "accept" or a change. If both developers accept every recommendation, T1.0 closes in
one conversation and the build can start on the same day.

## Needed first (they decide the shape of the code)

| # | Question | Recommended default | Alternative | Tradeoff |
|---|---|---|---|---|
| 1 | Which Steam for the first slice? (Q-01, review 1) | **B, Scald**: a 5 s cloud, 8 studs wide, 2 damage every 0.5 s, 20% slow, plus a cosmetic haze. | A Veil (fog that hides players), C Pressure (stacks, then knockback). | B is the cheapest and the most readable, and needs no new combat state. A is hard to read in a fight. C is the most interesting and the biggest build; a good Phase 2 candidate. |
| 2 | What triggers Steam? (review 2) | **A status only**: a Fire hit on a Soaked target, or a Water hit on a Burning one. No ground patches. | Also the overlap of an Ember Patch and a Wet Patch. | Patches add a second zone system, overlap detection and their own cleanup. Dropping them is the biggest saving in the first build. See row 9 for the one thing patches would give a 1v1. |
| 3 | Who gets which element? (Q-03, review 9) | **Both abilities on every player**: Fire on key 1, Water on key 2. | One element per player (P1 Fire, P2 Water, or chosen at spawn). | With one element each and two players, Steam can never trigger by statuses: a Fire hit needs a Soaked target and only the Water player can soak. Two players with one element each need the patch path of row 2, or a third player. Both elements per player is also the cheapest thing to build and to test alone. A lobby pick waits for Q-02. |
| 4 | The ability request (review 8) | `ActionRequest` gains `slot` (1 or 2) and the same `dx`, `dz` aim hint that `Dash` has, with the same unit-length check. Keys `One` and `Two` in `Config/Input`. | The server derives the aim from the character's facing and the request carries only `slot`. | The aim hint lets the client aim with the mouse and costs one validator; facing-only is simpler and cannot be spoofed, but feels worse. Either way the server treats the hint as a hint and recomputes everything. This is a shared-interface change (a pull request both developers see). |
| 5 | Are ability hits blockable? Does a dash dodge them? (review 6) | **Yes, blockable**: the front arc takes 25% damage and no stun or knockback, and the blocked hit **still applies its status**. Burning and Steam ticks have no direction, so block does not reduce them. A dash grants no immunity; it dodges by moving out of the hit volume. | Abilities ignore block; or a blocked hit also blocks the status. | If a blocked hit blocked the status, holding `F` would switch elements off. Reusing the block path keeps one damage rule. |
| 6 | Order of effects (review 3) | **The reaction is checked before the hit's status is applied.** On a match the opposite status is consumed and the hit's own status is not applied. | Apply the status first, then check. | Checking first stops one hit from making a chain of reactions. It is one ordering rule in a pure module with a unit test. |

## Adopt the revision 2 defaults unless someone objects

| # | Question | Recommended default | Alternative | Tradeoff |
|---|---|---|---|---|
| 7 | Ownership, kill credit, self-damage (review 4) | The attacker who triggered it owns the cloud. **Steam hurts its creator too.** No scoring exists yet, so credit costs nothing now. | The creator is immune. | Self-damage makes Steam a decision, not free damage. Immunity is easier to read for new players. Cheap to change later: one condition. |
| 8 | Limits and their order (review 5) | A second Steam within 4 studs and 1 s is ignored; within 6 studs it refreshes the first (even at the cap); at most 2 per owner (the oldest goes first); at most 8 in the server (the new one is refused). | Only the global cap of 8 and a refresh. | The long form is more rules, all data in `Config/Reactions` and all testable in Lune. The short form is enough for 2 players and may be where the first build stops. |
| 9 | Knockback (review 7) | **None in the first build**, until the dash has passed Studio S10. Revision 2 gives Tidal Pulse 10 damage and a 0.25 s stun instead; the agent suggests **damage and the Soaked status only, no stun**, to avoid a stun chain into the melee combo, and to judge it in the first playtest. | Knockback through `Server/Movement` after S10; a short stun. | A raw impulse against the bounded dash is not acceptable. The stun is the only point where this agent differs from revision 2. |
| 10 | Round end and death (Q-02, review 9) | A cloud **lasts its 5 s after its owner dies** and is removed at once when the owner leaves. Match reset clears everything once Q-02 exists. | Remove at the owner's death. | Persisting avoids clouds vanishing mid-fight. The leave rule is the cleanup the harness already tests for other states. |
| 11 | Health and melee numbers (review 10) | Keep 100 health and the 6, 6, 7, 10 combo as Temporary through the first playtest. Ember Burst 12 damage and 6 Burning, Tidal Pulse 10 (all Provisional). | Rescale after the playtest. | Numbers decided before anyone has played the slice would be guesses. One edit in `Config`. |

HUD ownership (Q-06, review 11): Developer 1 stated on 2026-12-19 that Developer 2 owns `src/client/Hud/`.
Presentation of abilities, cooldowns and Steam (element badges, cooldown, hit callouts) stays out until rows 3 and
4 are confirmed.

## What confirming them unlocks

1. **Contract pull request (shared interfaces, both developers see it):** `slot` and the aim hint on `ActionRequest`
   (`Net/Contract`), keys `One` and `Two` (`Config/Input`), the `Reactions` fields of row 8, and the ability data
   (`Config/Abilities`: cast, cooldown, range, damage, status).
2. **T1.6:** a pure status module (Burning, Soaked, slow) with injected time, one scheduler for the whole server
   (no per-status or per-cloud timers, no per-frame loop), and the two abilities as data; projectiles resolved at a
   computed time, not stepped per frame.
3. **T1.7:** the Steam zone from `ReactionRules.find`, the limits of row 8, ownership and cleanup, with Lune tests
   for the rules and the Studio self-test extended for the lifecycle (death, respawn, leaving).

## Still open after this

Q-02 (match structure) and the real element selection of Q-03 do not block the first slice: rows 3 and 10 work
without them. Projectile feel, cloud readability and slow feel are checked in the playtest, not decided here.
