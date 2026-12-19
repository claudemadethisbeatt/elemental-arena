# Multiplayer Playtest Protocol (`D2-07` / `WP-D` / `T1.10`)

> **Status:** **Provisional** playtest protocol (Revision 2) awaiting review by both human developers (`docs/DECISIONS.md`).
> **Honesty & Privacy Rules (`AGENTS.md`):**
> - Agents never run Roblox Studio playtests. Every check below is executed by humans and recorded in [`PLAYTEST_REPORT_TEMPLATE.md`](PLAYTEST_REPORT_TEMPLATE.md). Never mark an unobserved check `PASS`.
> - **This repository is public:** Use anonymous tester labels (`Tester A`, `Tester B`), coarse device tiers, and sanitized error summaries. Never paste Roblox usernames, UserIds, Place/Universe IDs, local file paths, tokens, or unredacted screenshots.

---

## 1. Two Separate Playtest Paths (Do Not Mix)

| Path | When to Use | Prerequisites Required | Allowed Session Outcome |
|---|---|---|---|
| **Path A — Current-Build / Feature-Branch Smoke Playtest** | Today on `main` (`T1.1` merged, `S7` passed) or on an unmerged `go/` feature branch (`T1.2`–`T1.5`) to gather early feel notes and catch regressions. | Only the subtests whose specific prerequisite exists on the checked-out branch + Studio place. All other subtests MUST be marked **`SKIPPED (Prerequisite Missing)`**. | Produces defect logs and early feel notes only. **Formal `T1.10` verdict MUST remain `NOT READY (Prerequisites Incomplete)`.** |
| **Path B — Formal Phase 1 `T1.10` Vertical-Slice Playtest** | Only when Phase 1 is ready for its exit evaluation (`docs/GAME_DESIGN.md`: *"Is the core combat enjoyable enough to justify expansion?"*). | **All** of: `T1.0` (`Q-01`), `Q-02`, `Q-03`, and `D-018` confirmed; `T1.1`–`T1.9` merged on `main`; Studio checks `S4`, `S5`, and `S7`–`S11` passed; `Workspace.Arena` loaded. | Enables the joint human developer `T1.10` Go / Iterate decision. |

---

## 2. Studio Launch, Boot Verification & Client-Close Rule

1. **Keep experience private:** Never click *Publish to Roblox* or change privacy (`Elemental Arena (Dev)` stays private).
2. **Connect Rojo safely (`STUDIO_TEST_PLAN.md` `S1`, `S5`):**
   - Run `rojo serve --port 34880` from the repository root on the exact branch under test (`git rev-parse --short HEAD`).
   - Connect the Studio Rojo plugin on port `34880`; verify project name `elemental-arena` and confirm `Workspace` is **not** in the sync list.
3. **Launch 2-Player Local Server (`S4`):**
   - In Studio: **Test > Clients and Servers** > select **`2 Players`** > click **Start** (opens `1` Server window + `2` Client windows).
   - **Boot check (`S2`, `S3`):** Verify `[Server] ready` (`workspace:GetAttribute("ServerReady") == true`) in the Server window and `[Client] ready` (`LocalPlayer:GetAttribute("ClientReady") == true`, `Humanoid.RigType == Enum.HumanoidRigType.R15`) in both Client windows. Record which Output windows (`Server`, `Client 1`, `Client 2`, or `Not inspected`) were checked.
4. **Client-close ordering rule:** Closing a client window in Studio's local server permanently removes that player from the session. Always run **`PT-01c` (disconnect cleanup) as the final step of a session** — or click **Cleanup** in Studio's Test tab and start a fresh `2 Players` session afterward.

---

## 3. Structured Scenarios & Subtests (`2 Minutes` Per Block + `5-Minute` Free Duel)

Every subtest names its prerequisite status (**`Merged on main`**, **`Unmerged branch (Temporary numbers)`**, **`Studio-only geometry`**, or **`Conditional / Unbuilt`**) and uses **strictly observable** criteria (`Character` attributes `CombatState`, `CombatHealth`, `CombatMaxHealth`, visible position/respawn, and `ActionRequest` counter attributes).

| ID | Area & Subtest | Exact Prerequisite & Status | 2-Minute Drill Procedure | Observable Pass / Defect Criteria (Measurable) |
|---|---|---|---|---|
| **PT-01a** | **Movement & R15 Sync** | `Phase 0` (**Merged on `main`**, `S4`) | Walk, jump, and strafe across `6–40` st in both Client windows. | Both rigs are `R15`; movement and jumping replicate smoothly in both windows; `0` red errors in inspected Output windows. |
| **PT-01b** | **Fighter Lifecycle Attributes** | `T1.1` `go/combat-core` (**Merged on `main`**, `S7`) | Inspect `Workspace.<Character>` Attributes on Server and both Clients at spawn. | `CombatState == "Idle"`, `CombatHealth == 100`, `CombatMaxHealth == 100` (`D-019` Temporary). |
| **PT-01c** | **Mid-Session Leave Cleanup** *(Run last)* | `Phase 0` + `T1.1` (**Merged on `main`**) | Close `Client 2` window while `Client 1` watches Server Output. | `Client 2` character despawns cleanly with `0` server script errors. *(Internal table cleanup is unit-tested; mark `Unverified in UI` unless instrumented.)* |
| **PT-02** | **Arena Traversal & Collision** | `D2-02` / `T1.9` `Workspace.Arena` (**Studio-only geometry**, `D-018`) | Walk/jump all `4` `26.6°` ramps, both `+4.0` st center step alcoves, all `4` shallow water channels (`+0.08` st), `3` `ReactiveProp` boxes, monument faces, and `±80` perimeter curbs/walls. | Ramp toes meet `Y = 0` (`abs(X) = 40`) and crests meet `Y = +8` (`abs(X) = 24`); `0` snagging corners; `0` swimming physics on water; `0` floor Z-fighting flicker; camera zooms cleanly against `±80` walls. |
| **PT-03** | **Spawn Geometry & Stock Assignment** | `D2-02` / `T1.9` `Workspace.Arena.Spawns` (**Studio-only geometry**) | Stand on all `4` `(±48, ±48)` pads to check all `6` sightlines; trigger `8` respawns (`ServerStorage.CombatDebug` on `main`) and count shared-pad spawns. | All `6` pairwise eye-level (`Y = 4.75`) sightlines are unobstructed; record observed stock random neutral pad-sharing count (`N/8`) and stock `ForceField` behavior (`D-019`). |
| **PT-04** | **Combat Responsiveness & Combo Consistency** | `T1.2` + `T1.3` (`PR #8` `go/light-combo` — **Unmerged, Temporary numbers**) | Tester A lands `4` consecutive `LightAttack` swings on stationary facing Tester B, then tests max-range whiffing and simultaneous swing trades. | Observable `CombatHealth` on B drops by **`6, 6, 7, 10` (`100 -> 94 -> 88 -> 81 -> 71`, `29` total)**; swings `1–3` leave B out of `Stunned`; swing `4` sets B `CombatState == "Stunned"` for **`~0.50 s`** before returning to `Idle`. *(Combo stage index itself is unpublished.)* |
| **PT-05a** | **Dash Reliability (Flat Ground & Rig Contact)** | `T1.2` + `T1.4` (`PR #9` `go/directional-dash` — **Unmerged, Temporary numbers**) | Dash (`Q`) forward, back, left, right on flat floor, during `1.20 s` cooldown, and straight into Tester B's rig. | `CombatState` enters `"Dashing"` (`~0.25 s`, `~14` st travel) with `CombatDashDirection` present only while `Dashing`; re-pressing within `1.20 s` is refused; hitting Tester B never flings either rig; exit speed settles smoothly without snapback. |
| **PT-05b** | **Dash vs Arena Geometry** | `T1.4` (**Unmerged**) **AND** `D2-02` `Workspace.Arena` (**Studio-only**) | Dash uphill/downhill/diagonally at ramp toes, into `+1.2` st center altar, `+4.0` st step, `(±28,0)` pillars, and `±80` walls. | Dash shortens cleanly at collidable obstacles without clipping through `±80` walls or launching airborne; decorative `CanQuery = false` inlays never shorten a flat dash. |
| **PT-06** | **Blocking Behavior & Angle Boundary** | `T1.5` (`PR #10` `go/blocking` — **Unmerged, Temporary numbers**) | Tester B holds Block (`F`) while Tester A lands a 4-hit combo from dead-ahead (`0°`), inside front arc (`~70°`), behind flank (`>= 90°` / `180°`), and while B holds `F` past `5.0 s`. | Front hits (`<= 80°` half-angle) deal **`25%` chip (`1.5, 1.5, 1.75, 2.5` = `7.25` total, `100 -> 92.75`)** and **do not** stun B on hit 4; rear hits (`>= 90°`) deal full **`29` damage** and stun B; holding `F` past **`5.0 s`** exits `"Blocking"` automatically. |
| **PT-07a** | **Combat Death & Respawn Reset** | `T1.1` (**Merged on `main`**, `S7`) | Reduce B's `CombatHealth` to `0` (via `ServerStorage.CombatDebug` on `main`, or melee on `T1.3+`). | `CombatHealth == 0`, `CombatState == "Dead"`, character dies and respawns as a fresh character with `CombatState == "Idle"` and `CombatHealth == 100`. |
| **PT-07b** | **Mid-Action Death & Cooldown Reset** | `T1.1` (**Merged**) + `T1.4`/`T1.5` (**Unmerged**) | Kill B while `Dashing` or `Blocking` (and while Dash cooldown is active). | Active velocity/block ends immediately on `Dead`; respawned character can Dash/Block immediately with `0` carried-over cooldown or velocity. |
| **PT-07c** | **Out-of-Bounds / `KillPlane` Recovery** | **CONDITIONAL / UNBUILT** (`D2-02` `KillPlane` marker + future server fall code) | *Skip until Developer 1 adds server fall detection.* Once built, drop a test rig below `Y = -38`. | *Conditional:* Server transitions fallen fighter to `Dead` and respawns cleanly. |
| **PT-08** | **Fire vs Water Abilities** | **CONDITIONAL / UNBUILT** (`T1.0` Confirmed + `T1.6` + `D2-02` + `T1.4` + `Q-03`) | *Skip until `T1.0` is confirmed and `T1.6` is built.* Duel across `20–45` st using Fire and Water abilities, dashes, blocks, and platform cover. | *Conditional:* Cast `CombatState == "Casting"`, stun interruption, server range/cooldown enforcement, and approved `T1.0` damage/status values match `Config`. |
| **PT-09** | **Steam Reaction & Global Cap** | **CONDITIONAL / UNBUILT** (`T1.0` Confirmed + `T1.7`; only `maxActive = 8` `D-009` exists today) | *Skip until `T1.7` is built.* Trigger `Fire + Water` repeatedly in place, across up to `8+` zones, on `+8` st platforms, and on owner disconnect. | *Conditional:* Never exceeds `Reactions.Steam.maxActive = 8` active zones; obeys confirmed `T1.0` trigger/refresh/ownership/cleanup rules with `0` chain reactions. |
| **PT-10** | **Multiplayer Sync & Pipeline Counters** | `Phase 0` `S6` (**Merged**) + `T1.2` (`PR #7` **Unmerged**) + active combat (`T1.3+` for duel feel) | 1. Run deterministic Command Bar burst from `STUDIO_TEST_PLAN.md` `S6` (or `S8-4` on `T1.2+`) to verify `10`-burst / `20/s` rate-limiter counters.<br>2. Duel for **`2 minutes`** (note Studio Replication Lag setting or Cloud ping) and observe movement/hit sync. | 1. Counter attributes account for every scripted request with `0` Output errors.<br>2. Record observed position snaps, hit-timing delay, and untuned feel notes (do not assume input buffering exists unless testing a branch that documents it). |
| **PT-11** | **HUD Clarity & Accessibility** | **CONDITIONAL / UNBUILT** (`T1.8` / `D2-05` wired after `Q-06`; or isolated `StarterGui` mock-up) | Fight for `2 minutes` at `1920×1080` and `1366×768` (plus touch/gamepad if available; mark untested input modes **`UNTESTED`**); inspect one desaturated **`0%` grayscale** screenshot. | Health numbers, `<= 25%` low-HP pattern, all 9 `CombatState` labels, element shape+text, and `N/A --` vs cooldown timers remain legible without color and never obscure central combat. |
| **PT-12** | **VFX Readability & Photosensitivity** | **CONDITIONAL / UNBUILT** (`D2-04` runtime VFX wired; or isolated `D2_04_VFXGallery` for static check) | Trigger overlapping attacks, blocks, casts, and adjacent Steam zones on dark/light floor stone; repeat on `Phone` emulator and with `ReducedMotion` (when built). | Opponent R15 upper-torso silhouettes and states stay readable across overlapping effects; Fire (jagged) vs Water (curved) vs Block (hex) read in grayscale; `0` rapid strobing/blinking discomfort. |

---

## 4. Performance Procedures (`P1–P3`) & 8–12 Player Stress Pass (`docs/STUDIO_TEST_PLAN.md`)

Restore and follow the canonical `STUDIO_TEST_PLAN.md` `P1–P3` procedures verbatim during a **2-player** fight and, when group testers are available, an **8–12 player** fight (`10-minute` session). Record **only real measurements** with date, coarse device tier, and player count (`Not measured` when skipped):

1. **`P1` Frame Time (Canonical):** **Studio > View > MicroProfiler (`Ctrl+F6`)** during an active fight; record typical frame time (`ms`) and the heaviest MicroProfiler labels. *(Exploratory reference target — not a confirmed gate: keeping frame time `<= 16.6 ms` / `60 FPS`.)*
2. **`P2` Network Rate (Canonical):** **Developer Console (`F9`) > Network / Stats** during an active fight; record remote events per second (and KB/s if shown).
3. **`P3` Memory & Instance Return-to-Baseline (Canonical):** **Developer Console (`F9`) > Memory** plus **Explorer instance counts** for effect/reaction folders **before** fighting and **after `2 minutes` of fighting** — effect instance counts **must return to baseline** once actions finish. *(Exploratory observation: note how many seconds post-ceasefire it takes to return to baseline, e.g., within `<= 10 s`.)*
