# Team Create integration: preparation (no integration performed)

Status: **Recommended / Provisional.** Preparation for the shared-place session between the two developers. The
procedure itself is [PLAYTEST_AND_INTEGRATION.md](PLAYTEST_AND_INTEGRATION.md) section 3 and is not repeated here.
This file adds what has to be true first, what can go wrong, how to undo it, and who does what. No agent opened,
changed, invited anyone to, or published any Roblox place or experience, and none will (AGENTS.md). Every step in
Roblox is a human action. No experience, universe or place ID is written in the repository.

## 1. Preconditions (all must hold before the first Team Create step)

| # | Condition | How to check | Who |
|---|---|---|---|
| 1 | The code to be tested is on `main`, or on one named branch both developers agreed on | `git log -1` on the branch; the combat stack merge is authorized and done, or the developers choose a branch for the session on purpose | Developer 1 |
| 2 | `lune run check` and `lune run build` pass on that commit | run both | Developer 1 |
| 3 | A backup copy of the development place exists outside the repository | a `.rbxl` file in a private folder, never committed (the ignore rule covers it) | Developer 1 |
| 4 | Developer 2's art and arena work is in a state they want shared | Developer 2 says so; their PRs #2 and #12 to #16 are documents and art only, and #18 adds client HUD code and a test (checked at their heads: #15 `9d80dac`, #18 `c6a8517`) | Developer 2 |
| 5 | The place is private to the two developers | Studio's Team Create permission panel | Developer 1 |
| 6 | Both have `rokit install` done on the same pinned versions | `rojo --version` equal on both | both |
| 7 | One person is named as the only one who runs Rojo for the session | agree out loud | both |

## 2. Risks and mitigations

| Risk | Why it exists | Mitigation |
|---|---|---|
| Two Rojo servers writing the same script folders into the shared place | Team Create replicates edits from both | Only one developer runs `rojo serve`, only for the code under test; the other works in Studio-owned content only (PLAYTEST_AND_INTEGRATION, section 3). Confirm in the first 10 minutes (its step 6). |
| A divergent branch synced into the shared place | the two checkouts are on different commits | Never sync a branch the other developer has not agreed on. If in doubt, sync nothing and use a private copy. |
| Studio-owned content overwritten by a sync | Rojo only owns the three script folders; everything else is Studio's | The project file maps only those folders. Check after the first connect that the Workspace edit made by the other developer is still there. |
| Edits to Rojo-managed scripts made inside Studio | Team Create allows it | Rule: nobody edits them in Studio; the next sync would overwrite them. |
| A published experience changed by mistake | Team Create sits beside the live experience settings | Nothing here publishes. Experience settings, privacy and publishing stay with the developers. |
| The harness run in the shared place changes the world | the Studio self-test builds floors and respawns characters | Run the harness in a private copy, not in the shared place, until its cleanup is checked there. The harness builds only parts it names and removes them. |

## 3. What an agent can prepare, and what it cannot

| Agent (done or doable now) | Human only |
|---|---|
| This preparation, the procedure, the checks below | opening Studio, turning Team Create on, inviting, accepting an invitation |
| Making sure `lune run build` produces a clean place file | opening or saving the shared place, any publishing |
| A list of expected scripts and where they land | placing and tuning the arena, checking traversal and the camera |
| Reading logs a human sends | physical playtest, two-player tests, mobile notch padding |

Deferred by agreement, listed so they are not forgotten: physical traversal and camera checks (joint playtest),
two-player testing (the Team Create session), mobile notch padding, the arena export after Block 3 and its physical
verification.

## 4. Checks for the first joint session (after procedure step 6)

1. Script folders appear **once**: `ReplicatedStorage.Shared`, `ServerScriptService.Server`,
   `StarterPlayer.StarterPlayerScripts.Client`. Two copies mean two Rojo servers; stop.
2. A Part moved by Developer 2 in Workspace is still where they put it after Developer 1 connects and disconnects.
3. `Workspace` attribute `ServerReady` and the player's `ClientReady` become `true` on Play (boot flags).
4. `ServerStorage.CombatDebug` exists in Studio only (it must not exist on a live server).
5. The Studio self-test (`CombatDebug:Invoke("selftest", ...)`) is **not** run here until a human decides it is safe in the
   shared place.

## 5. Rollback

1. Developer 1 stops `rojo serve`.
2. If a script folder is wrong: The place's version history in Studio may restore it to a time before the sync (a
   human action; availability is not verified here). The backup from precondition 3 is the second line.
3. The repository is not touched by any of this. Code is never fixed in Studio; fix it in git and sync again.

## 6. Joint playtest plan (2026-12-19, Proposed)

**Code under test.** After the batch merge, `main`. Until then `go/selftest` (it holds every combat commit), and only if
both developers name that branch in precondition 1. The harness is not run in the shared place (section 2).

**What Developer 2 reports** (developer-reported, through chat; not verified in Studio by an agent; the line-by-line check
against the repository is [DEV2_COMPATIBILITY.md](DEV2_COMPATIBILITY.md) section 7, and the Block 3 arena, kit and VFX work
is not in a pushed branch): arena Config A (160 by 160 baseline, 24 colliders; Developer 2's export check reports 54 parts,
explained as the layout's 53 plus an `Origin` part, while the repository's layout still says 53; Config B reversible; the
export `Confluence_Arena_v1.rbxm` exists outside Git, developer-reported), the modular kit passing 10 of 10 prefab audits, eight VFX gallery cells, the HUD
(PR #18, draft at `c6a8517`; 77 of 77 Lune tests, confirmed by the agent) passing their Studio regression, a mobile
relocation check, a VFX stress peak of about 67 to 68 ms and no leaked parts or emitters. Pending on their side: physical
traversal, camera and multiplayer. Blocked: animations and the arena export. So the first session has no animations, and
the arena enters the shared place only by a human with the export procedure.

**Before the session:** DC-1 agreed by Developer 2 and its threshold change in the head, the final combat regression
([PLAYTEST_AND_INTEGRATION.md](PLAYTEST_AND_INTEGRATION.md) section 1) reported, the merge authorization (or the branch
agreement), and sections 1 and 4 above.

| Minutes | What |
|---|---|
| 0 to 10 | Preconditions (section 1) and the first-session checks (section 4). |
| 10 to 40 | A real duel on two machines (one keyboard cannot duel itself, [PLAYTEST_AND_INTEGRATION.md](PLAYTEST_AND_INTEGRATION.md) section 1): light combo, dash, block, hit registration, the HUD if it is wired. Notes go to T1.10. |
| 40 to 50 | What only two people can judge: how the dash distance feels (DC-1), the input delay on the real connection (derived at about one round trip, never measured), the arena floors. **Watch for the one unexplained failure:** an accepted dash that does not move the character. Write down the time, the floor, whether the other player saw it move, and the Output lines of both windows. |
| 50 to 60 | Findings and decisions in T1.10 notes. No script is edited in Studio. |

## 7. Arena and HUD integration order (Proposed)

1. The combat code first (precondition 1); nothing of Developer 2's art or HUD is needed to test combat.
2. Arena import, a human action by Developer 2 in the session. Developer 2 reports an export, `Confluence_Arena_v1.rbxm`
   (outside Git, never committed), with the export check's line `[B5-EXPORT-READY] PrototypesRemoved=true
   GrayscaleRemoved=true Parts=54 (exp 54) Colliders=24 (exp 24) ForbiddenScripts=0` (developer-reported; the agent ran no
   Studio and has not opened the file). 54 is the layout's 53 plus an `Origin` part ([DEV2_COMPATIBILITY.md](DEV2_COMPATIBILITY.md)
   section 5, item 3, and section 7). After the import, record the same line again, so the session has its own evidence.
   `ARENA_LAYOUT.md` section 7 still applies if the builder is used instead (it aborts on a `Baseplate` or a stray
   `SpawnLocation`). Physical traversal, the camera and multiplayer are not covered by that line and stay pending.
3. Developer 2's arena checks A1 to A9 (`ARENA_LAYOUT.md` 9.3). For the dash (A7) the expectation is the planned 14 and
   the observed about 12 (DC-1). Record the distance per floor (flat, ramp, step, water edge). A distance outside 9 to
   15 on the arena is a playtest finding to write down; it does not by itself reopen the dash investigation.
4. HUD: PR #18 is merged by a human only after Developer 2 answers its re-review. Then Developer 1 adds the one-line
   wiring PR (`HudController.start()` from `src/client/init.client.luau`), which also needs #7 in `main`. Checks, by
   humans: the HUD shows `CombatHealth`, `CombatMaxHealth` and `CombatState` for the local player; the stock health bar is
   hidden and comes back when the HUD stops; the Device Emulator at 300 and 320 px portrait (the open concern in the review).
5. Results go to `docs/TASKS.md` T1.9 and T1.10 notes.

## 8. Not done

No Roblox action of any kind was taken by an agent. This file records a plan only.
