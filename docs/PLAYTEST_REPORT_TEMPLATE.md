# Playtest Report Template (`D2-07` / `T1.10`)

> **Public Repository Privacy Notice (`AGENTS.md`):**
> Never include Roblox usernames, UserIds, Universe/Place IDs, file paths containing OS account names, tokens, IP addresses, or unredacted screenshots/chat logs in this report. Identify participants only as `Tester A`, `Tester B`, etc., describe hardware coarsely (`"Windows Desktop, Mid-Range GPU, 1920x1080"`), and sanitize any error summary (`<redacted>`).

---

## 1. Session Metadata

| Field | Recorded Value |
|---|---|
| **Date (`YYYY-MM-DD`)** | |
| **Playtest Path (`Path A: Smoke/Branch` or `Path B: Formal T1.10`)** | |
| **Git Branch & Short Commit SHA** | `branch-name` @ `commit-sha` |
| **Arena Configuration** | e.g., `The Confluence Rev 2 (53 anchored parts)` or `Default Baseplate` |
| **Server Mode & Player Count** | `Studio Local Server (2 players)` / `Private Dev Server (__ players, target 8–12)` |
| **Participant Hardware & Input Modes** | `Tester A`: (OS class / GPU tier / Resolution / Input mode)<br>`Tester B`: (OS class / GPU tier / Resolution / Input mode)<br>*(Add `Tester C+` rows for 8–12 player sessions)* |
| **Input Modes Untested This Session** | e.g., `Touch UNTESTED, Gamepad UNTESTED` (never leave implicit) |
| **Observed Network Ping (or Studio Replication Lag)** | `___ ms` (or `Not measured`) |
| **Output Windows Inspected** | `Server: [Yes/Not inspected]` \| `Client 1: [Yes/Not inspected]` \| `Client 2: [Yes/Not inspected]` |

---

## 2. Subtest Execution Matrix (`docs/PLAYTEST.md` §3)

Allowed statuses (every status other than `PASS` **must** state a reason in the final column; never mark an unobserved check `PASS`):
- **`PASS`** — Prerequisite present and objective criteria observed.
- **`DEFECT (DEF-XX)`** — Prerequisite present; reproducible failure logged in Section 4.
- **`PARTIAL`** — Some sub-steps passed, others blocked/untested (explain).
- **`INCONCLUSIVE`** — Frame-edge timing or conflicting observation requiring re-run (explain).
- **`SKIPPED (Prerequisite Missing)`** — Feature/branch/decision does not exist on tested build (name missing item).
- **`NOT RUN`** — Prerequisite existed, but testers did not execute this drill during the session.

| Subtest ID | Prerequisite Present on Build? (`Yes` / `No`) | Status (`PASS` / `DEFECT` / `PARTIAL` / `INCONCLUSIVE` / `SKIPPED` / `NOT RUN`) | Factual Observation or Skip/Partial Reason |
|---|---|---|---|
| `PT-01a` Movement & R15 Sync | | | |
| `PT-01b` Fighter Attributes (`T1.1`) | | | |
| `PT-01c` Mid-Session Leave *(run last)* | | | |
| `PT-02` Arena Traversal & Collision | | | |
| `PT-03` Spawn Geometry & Assignment | | | |
| `PT-04` Combo Consistency (`6,6,7,10`) | | | |
| `PT-05a` Dash Reliability (Flat/Rig) | | | |
| `PT-05b` Dash vs Arena Geometry | | | |
| `PT-06` Blocking (`80°`, `25%`, `5.0 s`) | | | |
| `PT-07a` Combat Death & Respawn | | | |
| `PT-07b` Mid-Action Death Reset | | | |
| `PT-07c` Out-of-Bounds / `KillPlane` *(Cond.)* | | | |
| `PT-08` Fire vs Water Abilities *(Cond.)* | | | |
| `PT-09` Steam Reaction & Cap `8` *(Cond.)* | | | |
| `PT-10` Multiplayer Sync & Counters | | | |
| `PT-11` HUD Clarity, Grayscale & Input *(Cond.)* | | | |
| `PT-12` VFX Readability & Motion Comfort *(Cond.)* | | | |

---

## 3. Performance Measurements (`STUDIO_TEST_PLAN.md` `P1–P3`)

Record **only measured values** (write `Not measured` for any procedure not run).

| Procedure | Player Count | Fight Duration | Source Tool | Baseline (Before Fight) | Peak / During Fight | Post-Fight (`After 2 min` Ceasefire) | Notes / Heaviest Labels |
|---|---|---|---|---|---|---|---|
| **`P1` Frame Time (`ms`)** | | `2 min` (or `10 min` @ 8–12p) | Studio MicroProfiler (`Ctrl+F6`) | `___ ms` (`Not measured`) | `___ ms` (`Not measured`) | `___ ms` (`Not measured`) | Heaviest labels: `___` *(Exploratory ref: `<= 16.6 ms`)* |
| **`P2` Network Rate (`events/s`)** | | `2 min` | Dev Console (`F9`) > Network | `___ /s` | `___ /s` (`___ KB/s`) | `___ /s` | |
| **`P3` Memory (`MB`) & Effect Instances** | | `2 min` | Dev Console Memory + Explorer count | `___ MB` / `___ inst` | `___ MB` / `___ inst` | `___ MB` / `___ inst` *(Must equal baseline)* | Settle time: `___ s` |

---

## 4. Section A — Measurable & Reproducible Defects (Objective Facts Only)

*Log broken mechanics, health/state mismatches against `Config`, collision snags, leftover instances, or sanitized script errors here. Do not put balance preferences in Section A.*

### Defect `DEF-01`: `<Short factual summary>`

- **Subtest ID:** `PT-__`
- **Severity:** `Blocker` / `Major` / `Minor`
- **Reproduction Rate:** `__ / __` attempts
- **Expected Observable State:**
- **Actual Observable State:**
- **Deterministic Reproduction Steps:**
  1.
  2.
  3.
- **Sanitized Error / Counter Excerpt (`No usernames, IDs, or local paths`):**
  ```text
  (e.g., "ActionRequest Attributes: Invalid=0 Throttled=0; no red Output errors" or sanitized 1-line error)
  ```

---

## 5. Section B — Subjective Gameplay & Accessibility Feedback

*Record per-tester perceptions separately (`1 = Frustrating / Unclear`, `3 = Playable Prototype`, `5 = Crisp & Responsive`, `N/A = Not in Build / Untested`). Add columns `Tester C+` for 8–12 player sessions.*

| Dimension | `Tester A` (`1–5` / `N/A`) | `Tester B` (`1–5` / `N/A`) | Specific Notes (Timing, Clarity, Discomfort, Kiting) |
|---|---|---|---|
| **Input & action onset responsiveness** | | | |
| **4-hit light combo rhythm & finisher stun feel** | | | |
| **Dash speed, distance & post-dash control** | | | |
| **Block angle fairness & 5 s hold pacing** | | | |
| **Arena scale, ramp traversal & escape routes** | | | |
| **Spawn spacing & random-pad fairness** | | | |
| **Fire vs Water ability distinctness & counterplay** | | | |
| **Steam hazard tactical value & readability** | | | |
| **HUD glanceability (small screen & grayscale)** | | | |
| **VFX clarity, flash comfort & motion comfort** | | | |

### Qualitative Prompts

1. **Most rewarding combat interaction observed:**
2. **Most confusing moment (unclear hit, refusal, camera angle, or hazard border):**
3. **Specific `Temporary` / `Provisional` numbers proposed for tuning:**

---

## 6. Formal `T1.10` Readiness & Joint Human Developer Decision

> **Mandatory Gate Rule:** If **any** formal `Path B` prerequisite (`T1.0`, `Q-02`, `Q-03`, `D-018`, `T1.1`–`T1.9`, `S4`, `S5`, `S7`–`S11`) is unconfirmed or unmerged on the tested build, the Formal `T1.10` Status below **must** be marked **`NOT READY (Prerequisites Incomplete)`**.

- **Individual Tester Impressions (Advisory Only):**
  - `Tester A`: `NOT READY (Prerequisites Incomplete)` / `ITERATE IN PHASE 1` / `RECOMMEND PHASE 2`
  - `Tester B`: `NOT READY (Prerequisites Incomplete)` / `ITERATE IN PHASE 1` / `RECOMMEND PHASE 2`
- **Formal `T1.10` Status & Joint Decision (Developer 1 + Developer 2 Only):**
  - **Joint Disposition:** `NOT READY (Prerequisites Incomplete)` / `ITERATE IN PHASE 1` / `CONFIRMED GO TO PHASE 2`
  - **Agreed Next Actions:**
    1.
    2.
    3.
