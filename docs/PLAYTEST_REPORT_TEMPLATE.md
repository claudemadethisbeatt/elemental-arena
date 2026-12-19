# Playtest Report Template (`D2-07` / `T1.10`)

> Copy this template into a dated report note or pull request comment for each human playtest session. Keep **Section A (Observed Defects)** strictly factual and reproducible, and keep **Section B (Subjective Feedback)** strictly about game feel, readability, and tuning. Never mark an unrun scenario as passed.

---

## Session Metadata

| Field | Value |
|---|---|
| **Date (YYYY-MM-DD)** | |
| **Git Branch & Commit SHA** | `branch-name` @ `commit-sha` |
| **Arena Version** | e.g., `The Confluence Blockout v1 (39 anchored parts)` or `Baseplate` |
| **Environment** | `Studio Local Server (N clients)` / `Private Dev Cloud Server` |
| **Testers & Devices** | Tester 1: (OS / GPU / Resolution / Input) <br> Tester 2: (OS / GPU / Resolution / Input) |
| **Observed Ping / FPS (Only if measured)** | Ping: `___ ms` | Client FPS / Frame time (`P1`): `___` |

---

## Scenario Execution Matrix (`docs/PLAYTEST.md`)

Mark each row **`PASS`**, **`DEFECT`** (link Defect ID below), or **`SKIPPED (Prerequisite Missing)`**.

| Scenario | Prerequisite Met? (`Yes` / `No`) | Status (`PASS` / `DEFECT` / `SKIPPED`) | Short Factual Note |
|---|---|---|---|
| `PT-01` Basic Movement | | | |
| `PT-02` Arena Navigation | | | |
| `PT-03` Spawn Fairness | | | |
| `PT-04` Light Combos | | | |
| `PT-05` Dash Interactions | | | |
| `PT-06` Blocking | | | |
| `PT-07` Death and Respawn | | | |
| `PT-08` Fire versus Water | | | |
| `PT-09` Steam Reaction | | | |
| `PT-10` Network Latency & Rate Limits | | | |
| `PT-11` HUD Readability | | | |
| `PT-12` Effect Readability | | | |

---

## Section A — Observed Defects (Objective Facts Only)

*Record broken behavior, physics snags, replication desyncs, leaked instances, or script errors here. Do not mix balance opinions into defect entries.*

### Defect `DEF-01`: `<Short factual title>`

- **Scenario ID:** `PT-__`
- **Severity:** `Blocker` / `Major` / `Minor`
- **Frequency:** `__ / __` attempts (e.g., `3 / 3` deterministic, or `1 / 6` intermittent)
- **Expected Behavior:**
- **Actual Observed Behavior:**
- **Exact Reproduction Steps:**
  1.
  2.
  3.
- **Server / Client Output Log or Counter Attributes (`Accepted` / `Throttled` / `Invalid`):**
  ```text
  (Paste exact red/yellow Output lines or attribute values here, or write "No Output errors")
  ```

*(Duplicate the `DEF-XX` block for additional defects.)*

---

## Section B — Subjective Feedback (Feel, Readability & Balance Tuning)

*Record player impressions separately per human tester so disagreements are visible rather than averaged away. Scale: `1 = Poor / Frustrating`, `3 = Acceptable Prototype`, `5 = Crisp & Satisfying` (`N/A` if prerequisite not in build).*

### 1. Structured Feel Ratings

| Dimension | Tester 1 (`1–5` or `N/A`) | Tester 2 (`1–5` or `N/A`) | Specific Notes (What felt too slow, fast, unclear, or unfair?) |
|---|---|---|---|
| **Close-range melee combo rhythm & hit weight** | | | |
| **Directional dash responsiveness & distance** | | | |
| **Defensive timing (block angle, hold, punish)** | | | |
| **Arena scale, platform ramps & sightlines** | | | |
| **Spawn spacing & opening engagement fairness** | | | |
| **Fire vs Water ability distinctness & counterplay** | | | |
| **Steam reaction strategic value & clarity** | | | |
| **HUD glanceability while moving (incl. non-color)** | | | |
| **VFX clarity (opponent silhouette never hidden)** | | | |

### 2. Qualitative Prompts

1. **Best moment in the session:** What sequence of movement, defense, or elemental interaction felt most rewarding?
2. **Biggest frustration or confusion:** Was there any moment where you could not tell why you took damage, why an action was refused, or where an attack would land?
3. **Provisional number tuning requests:** Which specific provisional numbers (cooldowns, ranges, dash speed, platform height, Steam radius/duration) should we try changing next?

---

## Phase 1 Go / No-Go Assessment (`T1.10`)

- **Core question (`docs/GAME_DESIGN.md`):** *Is the core combat enjoyable enough to justify expansion into Phase 2?*
  - **Tester 1 Vote:** `GO` / `ITERATE IN PHASE 1` / `NOT READY (Prerequisites Incomplete)`
  - **Tester 2 Vote:** `GO` / `ITERATE IN PHASE 1` / `NOT READY (Prerequisites Incomplete)`
- **Agreed Top 3 Action Items Before Next Session:**
  1.
  2.
  3.
