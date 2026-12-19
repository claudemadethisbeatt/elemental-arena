# Steam Reaction and Phase 1 Ability Specification — WP-B Revision 2 (`D2-01` / `T1.0`)

> **Authority & Status Notice (`AGENTS.md`, `docs/DECISIONS.md`):**
> - **Confirmed human decisions** cited below (`D-002`, `D-003`, `D-004`, `D-007`, `D-010`) are already established in `docs/DECISIONS.md`.
> - **Temporary agent implementation defaults** (`D-009` `maxActive = 8`, `D-019` `maxHealth = 100`, and unmerged `T1.2`–`T1.5` combat numbers) are referenced for exact arithmetic compatibility and may change.
> - **Every new gameplay rule, trigger order, interaction, and balance value in this document is PROVISIONAL.** Nothing here confirms `T1.0` or `Q-01` until both human developers review and approve it. No file in `src/` is modified by this package.
> - Developer 2's original WP-B proposal remains preserved verbatim in [`GAME_DESIGN.md`](GAME_DESIGN.md) (`commit 8f3e6fe`).

Visual pipeline diagram:
[`../art/concepts/steam-reaction-flow.svg`](../art/concepts/steam-reaction-flow.svg)

---

## 1. Confirmed Requirements vs Temporary Baselines vs Provisional Proposals

| Tier | Items | Source & Status |
|---|---|---|
| **Confirmed Requirements** | Hybrid responsive combat (`D-002`); elemental reactions as central game rules (`D-003`); Phase 1 scope discipline (`D-004`); **Fire + Water = Steam** is the sole Phase 1 reaction (`D-007`); server-authoritative gameplay & intent-only client remotes (`D-010`). | `docs/DECISIONS.md` (**Confirmed**) |
| **Temporary Implementation Baselines** | `CombatConfig.maxHealth = 100` (`D-019`, on `main`); `Reactions.Steam.maxActive = 8` (`D-009`, on `main`); unmerged light combo `6 + 6 + 7 + 10 = 29` dmg with `0.5 s` finisher stun (`T1.3` PR #8); unmerged dash `14` studs in `0.25 s` on `1.2 s` CD (`T1.4` PR #9); unmerged block `80°` half-angle, `25%` chip damage, `5.0 s` max hold (`T1.5` PR #10). | `src/shared/` & open `go/` PRs (**Temporary**) |
| **Provisional Design Proposals (This Spec)** | Steam **Scald** mechanic (`B`), status-only Phase 1 reaction trigger, trigger ordering, ownership, 4-step limit checks, `Ember Burst` & `Tidal Pulse` numbers, block/dash/death interactions, and `ActionRequest` ability contract proposal. | `D2-01` Revision 2 (**Provisional** — awaiting D1 + D2 sign-off) |

---

## 2. Evaluation: Status-Triggered Steam vs Overlapping Ground Patches

Original WP-B proposed two trigger paths: hitting an afflicted fighter (`Burning` / `Soaked`) **and** overlapping two lingering ground zones (`Ember Patch` + `Wet Patch`). Both `TASKS.md` (T1.0 Note 5) and `DEVELOPER2_REVIEWS.md` (§3.2 #11) recommended evaluating a status-only trigger for Phase 1.

| Criterion | Status-Triggered Only (`Burning` / `Soaked` on Fighters) | Ground Patches + Statuses (`Ember Patch` + `Wet Patch` + `Steam`) |
|---|---|---|
| **Runtime scope (`T1.6` / `T1.7`)** | **1 zone type** (`Steam`) + 2 simple timed statuses on `Fighter`/combat state | **3 concurrent zone types** + continuous circle-circle overlap checks |
| **Strategic counterplay** | High: requires landing a priming hit on an opponent (or teammate/third party) and following up within `3–4 s` | Lower: misses on empty floor still create zones and accidental reactions |
| **Visual clutter (8–12 players)** | Clean: only active `Steam` hazards (`<= 8`) occupy arena floor space | Cluttered: up to `24+` overlapping Fire, Water, and Steam floor circles |
| **Network & VFX budget** | Minimal replication (status attribute/cue on character + Steam start/end) | Doubles zone replication and emitter count |

**Revision 2 Recommendation (Provisional):** **Adopt Status-Triggered Steam ONLY for Phase 1** and defer `Ember Patch` and `Wet Patch` ground zones to Phase 2+. An ability that misses a fighter hits the environment cleanly and expires without leaving a floor patch.

---

## 3. Point-by-Point Resolution of All Eight `T1.0` Review Notes (`docs/TASKS.md`)

1. **Note 1 — Order of effects (`Soaked` vs `Burning` vs `Steam`):**
   - **Rule:** When an elemental ability hit lands on a living fighter, the server snapshots the victim's active elemental status **before** modifying statuses:
     1. Apply direct hit damage via `Combat.hurt` (respecting frontal `Blocking` mitigation if blockable; see Section 6.1).
     2. Run `ReactionRules.find(abilityElement, snapshottedVictimElementStatus)`.
     3. **If `Steam` matches:** Consume (clear) the victim's opposite elemental status, invoke the Steam limit pipeline at the victim's ground-projected `(X, Y, Z)` position, and **do NOT apply the triggering hit's own elemental status**. *(Rationale: prevents alternating Fire/Water hits from triggering Steam on every single hit without re-priming.)*
     4. **If no reaction matches (and the victim survived the direct hit):** Apply or refresh the ability's own status (`Burning` for Fire; `Soaked` for Water). Because `Fire + Water` always branches into step 3, `Soaked` never silently deletes `Burning` before Steam can fire.
2. **Note 2 — `ActionRequest` network contract gap:**
   - `src/shared/Net/Contract.luau` currently validates `{ action, seq }` on `main` (and `dx, dz` on `Dash` in PR #9).
   - **Proposed shared interface change (for Developer 1 to implement in a PR reviewed by both developers, never edited uncoordinated here):** When `action == "Ability"`, accept `slot: integer` (`1..4`; Phase 1 executor accepts `1` and refuses `2..4`) and horizontal unit aim intent `dx: number, dz: number` (`[-1, 1]`, finite, normalized server-side; if `dx² + dz² < 1e-4`, fall back to server character horizontal `LookVector`; reject `slot`/`dx`/`dz` on actions that do not use them). Origin is always derived from the authoritative server character root. Add `Ability1` (`Enum.KeyCode.One`) to `Shared/Config/Input` once PR #7 merges.
3. **Note 3 — Steam ownership & kill credit:**
   - **Owner:** The **triggering attacker** whose hit completed the `Fire + Water` pair (not the primer, and not the victim).
   - **Consequences:** Counts toward that attacker's `maxPerOwner = 2` limit, cleans up immediately if that attacker disconnects (`PlayerRemoving`), and awards kill credit to that attacker if a `0.5 s` Steam tick reduces an opponent's `CombatHealth` to `0` (self-kills award no credit).
4. **Note 4 — Deterministic check order at limits:**
   - Evaluated in exact 4-step order (Section 4.2 & diagram Panel B): **Step 1 Dedupe (`1.0 s`, `<= 4.0` st) -> Step 2 Spatial Refresh (`<= 6.0` st, allowed even when `activeCount == 8`!) -> Step 3 Per-Owner Cap (`2`, evicts owner's oldest cloud) -> Step 4 Global Hard Cap (`maxActive = 8`, refuses new cloud)**. Because Step 2 precedes Step 4, refreshing an existing cloud at the global limit of `8` always succeeds.
5. **Note 5 — Patches (`Ember Patch` & `Wet Patch`):**
   - **Dropped for Phase 1** (Section 2). Only `Burning` and `Soaked` character statuses can prime `Steam` in Phase 1.
6. **Note 6 — Scope & required runtime systems:**
   - Clarifies that `Shared/ReactionRules` only maps `(ElementId, ElementId) -> Reaction?`. With ground patches dropped and knockback deferred pending Studio `S10` (see §4 below), `T1.6` + `T1.7` require only three thin additions integrated into Developer 1's single server event timer (`rearm`, zero per-frame loops): (1) pure status timers (`Burning`, `Soaked`), (2) scheduled projectile/swept-box hit resolution calling `Combat.hurt`, and (3) a single `0.5 s` server scheduler ticking all active Steam zones.
7. **Note 7 — Health baseline & relative numbers:**
   - Anchored explicitly to `CombatConfig.maxHealth = 100` (`D-019`, Temporary, now merged on `main`) and compared directly against the Temporary `29`-damage 4-hit light combo (`T1.3`); see Section 5.3. All numbers remain **Provisional** pending Studio feel tests.
8. **Note 8 — Dependencies (`Q-02`, `Q-03`, `WP-A`):**
   - Works in continuous free-play respawn without needing round structure (`Q-02`). Until `Q-03` (element selection UI) is built, `T1.6` testing can assign alternating elements or a debug/spawn toggle. Ranges (`40` and `30` studs) are calibrated to the `120 × 120` central combat floor (`1/3` and `1/4` of arena width).

---

## 4. Responses to `docs/DEVELOPER2_REVIEWS.md` (§3.2 Systems Audit & §4 Joint Decisions)

Every system point (`§3.2 #1–#11`) and every joint decision (`§4 #1–#11`) has an explicit Provisional recommendation below:

| Review Ref | Topic | Revision 2 Specification / Provisional Recommendation |
|---|---|---|
| **§3.2 #1 / §4 #5** | `Config/Reactions` schema vs runtime | Keep `Reactions.luau` pure data. When Developer 1 builds `T1.7`, extend `Reaction` schema (via shared PR) with `radiusStuds = 8`, `durationSeconds = 5.0`, `tickSeconds = 0.5`, `tickDamage = 2`, `slowFraction = 0.20`, `refreshRadiusStuds = 6.0`, `dedupeWindowSeconds = 1.0`, `dedupeRadiusStuds = 4.0`, `maxPerOwner = 2` (all **Provisional** alongside `maxActive = 8` **Temporary**). |
| **§3.2 #2 / §4 #6** | Blocking vs abilities, statuses & Steam | **Direct hits (`Ember Burst`, `Tidal Pulse`) are blockable** within the defender's front arc (`80°` half-angle Temporary, taking `25%` chip damage: `3.0` for Fire, `2.5` for Water, and `0` hitstun/knockback). **Recommendation:** A blocked elemental ability hit **still primes/triggers status (`Burning` / `Soaked` / `Steam`)** so defenders cannot hold `F` forever to negate elemental play, while **omnidirectional `Burning` ticks and `Steam` cloud ticks are NOT mitigated by directional `Blocking`**. |
| **§3.2 #3 / §4 #6** | Dash vs projectiles & Steam | Dash (`T1.4`) grants **no hit immunity (`Dodging` is separate from `Dashing` in `CombatState`)**: dashing out of an aimed line avoids the hit spatially, while dashing through the hit volume at arrival time takes the hit. Dash speed/distance (`14` studs) ignores `WalkSpeed` slow, cleanly escaping an `8`-stud Steam zone. |
| **§3.2 #4 / §4 #7** | Movement ownership & Tidal Pulse knockback | **Defer `Tidal Pulse` 6-stud knockback until after `T1.4` passes Studio `S10`**. For the first `T1.6` build, give `Tidal Pulse` `10` direct damage (up from `8`) and a brief `0.25 s` interrupt stun (or `0` displacement) rather than risking raw impulses against `Server/Movement`. If knockback is added after `S10`, route it exclusively through `Server/Movement` bounded constraints. |
| **§3.2 #5** | Status & Steam timer architecture | **One pure data/rule module with injected `now`**, driven by one shared server wakeup scheduler (`0.5 s` cadence when ≥ 1 status or Steam cloud is active; sleeps completely when 0 are active). Zero `RunService.Heartbeat` per-cloud loops. |
| **§3.2 #6 / §4 #8** | Ability request & keybind | `ActionRequest` `{ action = "Ability", slot = 1, dx, dz, seq }` + `Input` binding `KeyCode.One` (shared PR by Developer 1). |
| **§3.2 #7** | Casting interruptions & combo interaction | Ability uses `Fighter.start` (`Idle -> Casting` only in Phase 1; cannot cancel `Attacking` or `Recovering`, and ends any prior combo window). Cooldown begins at `Fighter.start`. **If stunned or killed before `activeSeconds` (`0.25 s` / `0.35 s`) finishes, the pending projectile/wave is cancelled** while the cooldown stays spent. |
| **§3.2 #8** | Projectile & wave hit resolution | No per-frame projectile stepping: resolve `Ember Burst` (`40` st @ `80` st/s) via static environment raycast at launch to clamp wall-stop distance `d`, then schedule 1 hit check (or 2 midpoint/endpoint segment checks at `0.25 s` and `0.50 s`) along the segment; resolve `Tidal Pulse` (`30` st @ `60` st/s, `6` st wide) via 2 scheduled swept-box slices (`0–15` st at `0.25 s`, `15–30` st at `0.50 s`). |
| **§3.2 #9 / §4 #10** | Damage arithmetic vs `100` HP & `29` combo | Full arithmetic justification in Section 5.3 below. |
| **§3.2 #10 / §4 #9** | Cleanup on owner death & round end | **Changed from Rev 1 ambiguity:** Active Steam clouds **persist for their remaining `5.0 s` timer when their owner dies** (preventing confusing mid-fight disappearances in 8–12 player FFA), **destroy immediately on `PlayerRemoving`**, and clear on match reset once `Q-02` exists. |
| **§4 #1, #2, #3, #4, #11** | Remaining joint human decisions | Summarized in Section 8 decision checklist (`Q-01` Mechanic B Scald; status-only trigger; reaction-before-status order; attacker ownership + friendly/self-damage ON; `Q-06` HUD ownership). |

---

## 5. Provisional Phase 1 Specifications

### 5.1 Steam Reaction (`Fire + Water = Steam` — Mechanic B: Scald, Provisional)

| Property | Provisional Value | Notes & Rationale |
|---|---|---|
| **Trigger** | `Fire` ability hit on `Soaked` fighter, or `Water` ability hit on `Burning` fighter | Checked **before** status application; consumes opposite status; does not apply new status |
| **Origin & Shape** | Cylinder centered at victim's ground-projected `(X, Y_floor, Z)`: **Radius `8.0` studs (`XZ`)**, height band **`[-2.0, +6.0]` studs** | Cylindrical height check prevents a ground-floor (`Y = 0`) Steam cloud from hitting fighters on `+8.0` stud platforms (`D2-02`) |
| **Duration** | **`5.0` seconds** | `10` server ticks at `0.5 s` interval |
| **Tick Effect (`0.5 s` cadence)** | **`2` damage per `0.5 s` (`4` HP/s)** + **`20%` `WalkSpeed` slow (`16.0 -> 12.8` studs/s)** while inside | Max `20` damage over full `5.0 s` (less than one `29`-dmg melee combo; punishes staying inside without one-shotting). WalkSpeed restores immediately on first tick outside, cloud expiry, or death |
| **Targets Affected** | **Every living fighter inside, including the owner** | Preserves tactical positioning cost so melee brawlers cannot drop Steam on themselves for free one-sided DPS |
| **Non-Stacking Guarantee** | **Max `1` Steam damage tick (`2` HP) and `1` `20%` slow per fighter per `0.5 s` tick**, even if two clouds (`> 6` st apart, `< 16` st apart) partially overlap | Eliminates multi-cloud burst exploits in 8–12 player matches |
| **Limits & Order** | 1. **Dedupe:** `1.0 s` within `4.0` studs (same owner)<br>2. **Refresh:** `<= 6.0` studs `XZ` (`abs(dY) <= 6` st) resets timer to `5.0 s` (keeps cloud radius `8.0` st; **allowed at global cap `8`**)<br>3. **Per-owner cap:** `2` clouds (evicts owner's oldest cloud)<br>4. **Global hard cap:** `8` (`D-009` Temporary; refuses creation if 8 other clouds exist) | Deterministic, bounded `O(8)` check on server |
| **Visual Readability (`D2-04`)** | Dual warm/cool (`#FF6A1A` / `#22D3EE`) `8.0`-stud floor ring + waist-high billowing cloud (`alpha <= 0.45`, height `<= 4.2` st) | Fighter R15 upper torso, head, and block/attack animations MUST remain clearly readable inside and across the cloud |

### 5.2 Initial Abilities (`T1.6` Candidates — Provisional)

Both fit `Fighter.ActionSpec` (`state = "Casting"`, `activeSeconds`, `recoverySeconds`, `cooldownKey = "Ability:1"`, `cooldownSeconds`).

| Parameter | Fire Slot 1: **Ember Burst** (Provisional) | Water Slot 1: **Tidal Pulse** (Provisional) |
|---|---|---|
| **Role** | Fast single-target ranged pressure & `Burning` primer | Mid-range wide lane control & `Soaked` primer |
| **Allowed Start State** | `Idle -> Casting` only (Phase 1 `CombatState` table) | `Idle -> Casting` only (Phase 1 `CombatState` table) |
| **Cast Time (`activeSeconds`)** | **`0.25 s`** (cancelled if stunned/killed during cast) | **`0.35 s`** (cancelled if stunned/killed during cast) |
| **Post-Cast `recoverySeconds`** | **`0.20 s`** (`Casting -> Recovering -> Idle`) | **`0.25 s`** (`Casting -> Recovering -> Idle`) |
| **Cooldown (`cooldownSeconds`)** | **`6.0 s`** (starts at `Fighter.start`) | **`7.0 s`** (starts at `Fighter.start`) |
| **Geometry & Range** | Narrow bolt (`1.5` st radius), **`40` studs** range @ `80` studs/s (`0.50 s` max travel; stops at first wall or first living fighter hit) | Wide ground wave (`6.0` st width, `5.0` st height), **`30` studs** range @ `60` studs/s (`0.50 s` travel; stops at walls, **pierces fighters** along its lane) |
| **Direct Hit Damage** | **`12` HP** (`3.0` HP if frontally blocked at `25%`) | **`10` HP** (`2.5` HP if frontally blocked at `25%`) *(reverts to `8` HP if `6`-stud bounded knockback is enabled post-`S10`)* |
| **Hitstun / Displacement** | `0 s` stun on Ember Burst (ranged poke does not true-combo into full melee at range) | `0 s` displacement prior to `S10` verification; optional `6`-stud bounded push via `Server/Movement` post-`S10` |
| **Priming Status (if non-reactive)** | **`Burning`:** `2` HP/s (`1` HP per `0.5 s` tick) for **`3.0 s`** (`6` total DoT; refreshes, never stacks; unmitigated by `Blocking`) | **`Soaked`:** `0` damage marker for **`4.0 s`** (refreshes, never stacks) |

### 5.3 Arithmetic & Counterplay Justification (`maxHealth = 100` Baseline)

- **Melee stays primary (`D-002`):** A full 4-stage light combo deals **`29` damage** (`~2.75 s` cycle).
  - `Ember Burst` deals `12` direct + `6` Burning = **`18` total damage** every `6.0 s` (`3.0` DPS ceiling if every shot lands). It stops on the first fighter hit and has a narrow `1.5`-stud radius, so lateral movement or a `14`-stud dash (`T1.4`) easily evades it at `25–40` studs, and frontal `Blocking` (`T1.5`) cuts direct damage to `3`.
  - `Tidal Pulse` deals **`10` direct damage** every `7.0 s` (`1.43` DPS ceiling) with a slightly slower `0.35 s` telegraph, compensated by a `6.0`-stud width that can prime multiple fighters in 8–12 player skirmishes.
  - Triggering **Steam** adds `4` HP/s area denial (`2` HP per `0.5 s`). A fighter who walks out immediately (`~4–8` studs at `12.8` studs/s slowed speed = `0.31–0.63 s`) takes only **`2` to `4` bonus Steam damage**; a fighter who dashes out (`14` studs in `0.25 s`) takes **`0` to `2` damage**; only a fighter trapped or choosing to brawl inside for all `5.0 s` takes the full **`20` damage**.

---

## 6. System Interactions & Multiplayer Edge Cases (2–12 Players)

1. **Simultaneous Fire & Water cross-hit (same server scheduler wakeup):**
   - Resolved deterministically in ascending target/event order (matching `Shared/Hit` ID ordering). Fighter A (`Burning`) hit by B's Water spawns Steam at A; Fighter B (`Soaked`) hit by A's Fire spawns Steam at B (if `> 6` studs apart, two clouds exist; if `<= 6` studs apart in melee range, the second refreshes the first).
2. **Piercing `Tidal Pulse` hits multiple `Burning` fighters in one wave:**
   - All hit targets have `Burning` consumed. Target 1 spawns Steam at `P1`. Any second `Burning` target within `<= 4.0` studs of `P1` hits **Step 1 (Dedupe)**; within `4.0–6.0` studs hits **Step 2 (Refresh)**; beyond `6.0` studs spawns the attacker's second cloud (`maxPerOwner = 2`).
3. **Lethal direct hit on an already primed fighter:**
   - Because status is snapshotted **before** `Combat.hurt` transitions a `0`-HP victim to `Dead`, a lethal Fire hit on a `Soaked` fighter **still spawns Steam at that fighter's death position** (valuable area denial in 8–12 player fights), while the `Dead` fighter takes zero subsequent ticks.
4. **Attacker disconnects (`PlayerRemoving`) while projectile is in flight or Steam is active:**
   - All pending scheduled projectile/wave callbacks and all active Steam clouds owned by that `Player` are cancelled and removed immediately on `PlayerRemoving`.
5. **Respawn & new character (`D-019`):**
   - Every new character starts with a fresh `Fighter` (`Idle`, full `CombatMaxHealth`, empty `cooldownEnds`, zero `Burning`/`Soaked`/slow statuses). Walking into an already-active Steam cloud after respawning applies ticks normally once any future spawn protection expires.

---

## 7. Proposed Playtest Verification Scenarios (Feeds `D2-07` / `T1.10`)

Once `T1.0` is confirmed and `T1.6` + `T1.7` are implemented, verify in a 2-player (and 4+ player) Studio session:
1. **Reaction ordering drill:** Prime Player B with `Ember Burst` (`Burning` visible), hit Player B with `Tidal Pulse` within `3.0 s`, and confirm Steam spawns, `Burning` clears, and `Soaked` is **not** left on Player B.
2. **Cap & refresh drill:** Trigger Steam twice at the same spot `2.0 s` apart (confirm duration resets to `5.0 s` without doubling tick damage); trigger 3 distant clouds by one player (confirm cloud #1 despawns when cloud #3 spawns); confirm refresh still works when `8` server clouds are active.
3. **Escape & elevation drill:** Stand inside Steam and dash (`Q`) outward (confirm clean escape with `<= 2` Steam damage); stand on the `+8.0` stud North Platform directly above a ground-floor Steam cloud (confirm `0` damage and `0` slow on the platform).

---

## 8. Joint Human Decision Checklist (Required to Close `T1.0` / `Q-01`)

Both human developers must confirm or adjust these 11 items (`docs/DEVELOPER2_REVIEWS.md` §4):

1. **Steam mechanic (`Q-01`):** Confirm **Mechanic B (Scald: `4` HP/s + `20%` slow, `8` st radius, `5` s)**? *(Recommended: Yes)*
2. **Phase 1 trigger:** Confirm **status-triggered only** (`Burning`/`Soaked` on fighters, dropping ground patches in Phase 1)? *(Recommended: Yes)*
3. **Effect ordering:** Confirm **check reaction first -> consume opposite status -> skip applying new status on reactive hit**? *(Recommended: Yes)*
4. **Ownership & friendly fire:** Confirm **triggering attacker owns Steam** and **Steam affects all fighters inside including owner**? *(Recommended: Yes)*
5. **Limit order:** Confirm **Dedupe (`1 s`, `4` st) -> Refresh (`6` st, allowed at global cap `8`) -> Per-owner (`2`, evict oldest) -> Global (`8`, refuse)**? *(Recommended: Yes)*
6. **Block & dash rules:** Confirm **direct hits are frontally blockable (`25%` dmg) while still applying/triggering statuses**, and **Steam/Burning DoT bypasses directional block**? *(Recommended: Yes)*
7. **Knockback deferral:** Confirm **deferring `Tidal Pulse` knockback until after `T1.4` passes Studio `S10`** (`10` dmg, `0` knockback initially)? *(Recommended: Yes)*
8. **Ability contract & keybind:** Confirm **`ActionRequest` `{ action = "Ability", slot = 1, dx, dz, seq }`** and **`KeyCode.One`**? *(Recommended: Yes)*
9. **Cleanup & match hooks:** Confirm **Steam persists through owner death (`5 s`), destroys on `PlayerRemoving`**, pending `Q-02`/`Q-03`? *(Recommended: Yes)*
10. **Scale baseline:** Confirm scaling against **`maxHealth = 100`** (`D-019`) and **`29` full light combo**? *(Recommended: Yes)*
11. **Client HUD ownership (`Q-06`):** Confirm Developer 2 leads `src/client/Hud/`? *(Recommended: Yes)*


---

## 9. Deep-Dive Investigation of Open Joint-Review Trade-Offs

This section records the detailed trade-off analysis for the seven design and contract questions under joint review by Developer 1 and Developer 2. **No reaction runtime code is implemented and no balance value is finalized.**

### 9.1 Blocking Versus Elemental Status Application & Reaction Triggering

When a defender holds frontal `Blocking` (`T1.5` Temporary: `80°` half-angle, `25%` chip damage, `5.0 s` maximum hold) against `Ember Burst` or `Tidal Pulse`:

| Candidate Rule | Direct Damage | Priming Status (`Burning` / `Soaked`) | Steam Trigger (if Defender Already Primed) | Tactical Consequence |
|---|---|---|---|---|
| **Option A — Block Stops Both Status & Trigger** | `25%` chip (`3.0` / `2.5` HP) | Blocked (`0` status) | Blocked (`0` Steam) | Holding `F` completely shuts down ranged elemental reactions for `5.0 s`; passive turtling dominates neutral. |
| **Option B — Block Stops New Priming, Allows Trigger** | `25%` chip | Blocked (`0` new status) | **Triggers Steam** (if already primed before blocking) | Rewards reactive blocking against the *first* hit while punishing blocking *after* being primed. Adds one extra branch in hit resolution. |
| **Option C — Block Mitigates Direct Damage Only; Status & Steam Still Apply (Recommended)** | `25%` chip (`3.0` / `2.5` HP) | **Applies** (`Burning` `6` HP / `3 s`, or `Soaked` `4 s`) | **Triggers Steam** (`4` HP/s zone at feet) | Holding `F` still cuts direct burst by `75%` (`Ember Burst` total drops from `18` to `9` HP), **and** forces movement when Steam erupts rather than stationary 5-second blocking. Omnidirectional `Burning` and `Steam` ticks always bypass directional `Blocking`. |

- **Architectural decision:** Two pure booleans in ability/reaction rules (`blockPreventsStatusPriming: boolean`, `blockPreventsReactionTrigger: boolean`).
- **Provisional balance parameters:** Block chip multiplier (`0.25` Temporary), `Burning` tick damage (`2` HP/s).

### 9.2 Steam Self-Damage (Creator / Owner Harm)

| Candidate Rule | Close-Range Melee Brawler Dynamic | Area-Denial Clarity | Abuse Risk |
|---|---|---|---|
| **Symmetric Hazard (`affectsOwner = true`, Recommended)** | Both fighters inside take `2` HP / `0.5 s` and `20%` slow; the owner must step to the `8.0`-stud rim or herd the opponent back in. | **High:** Every Steam ring on the floor obeys one universal rule (*"steam scalds everyone inside"*). | **Low.** No free personal sanctuary. |
| **Owner Immunity (`affectsOwner = false`)** | Owner stands inside their own `16`-stud diameter cloud swinging `29`-damage melee combos while the opponent takes `+20` Steam damage + `20%` slow. | **Low in 8–12p FFA:** Third-party players cannot tell which of two brawlers inside a cloud is immune. | **High:** Turns a ranged reaction into a mandatory melee-trade buff (`49` effective swing value). |

- **Architectural decision:** `affectsOwner: boolean` (recommended `true`).
- **Provisional balance parameter:** If playtesting shows close-range triggers feel over-punishing to the initiator, an `ownerDamageScale` tunable (`1.0` default, adjustable to `0.5`) can tune magnitude without granting full slow/damage immunity.

### 9.3 Overlapping Cloud Damage & Attribution

Because Step 2 refreshes clouds within `<= 6.0` studs center-to-center, two distinct `8.0`-stud clouds placed **`6.1` to `15.9` studs apart** overlap in a lens up to `9.9` studs wide (and `3–4` clouds can intersect near `(0, 0)` in a 12-player brawl).

- **Unmerged-stacking hazard (rejected):** Three intersecting clouds without tick deduplication would deal `3 × 4 = 12` HP/s (`60` HP over `5 s`) and compound `WalkSpeed` to `16 × 0.8³ = 8.19` studs/s (`48.8%` slow).
- **Architectural rule (per-fighter visited guard per `0.5 s` scheduler wakeup):**
  1. The single server Steam scheduler iterates each living fighter **once per `0.5 s` tick**.
  2. It checks whether the fighter's position lies inside **at least one** active Steam cylinder (`XZ <= 8.0` st and `dY in [-2.0, +6.0]` st).
  3. If inside `>= 1` cloud, the fighter takes **exactly one `tickDamage` (`2` HP)** and **one `slowFraction` (`20%`, `WalkSpeed = 12.8`)** — never summed or multiplied across clouds.
  4. **Deterministic credit rule when overlapping clouds kill:** Attribute lethal tick credit to the overlapping cloud whose center is **nearest in `XZ`** to the victim (ties broken by **lowest monotonic `zoneId`**).

### 9.4 Movement Reduction (`20%` Slow) & Escape Opportunities

Assuming `16.0` studs/s base walk speed, `20%` slow (`12.8` studs/s inside Steam), `8.0`-stud radius, `0.5 s` tick cadence, and `T1.4`'s Temporary `14.0`-stud / `0.25 s` dash (`1.20 s` cooldown):

| Starting Position & State | Escape Action | Time Inside Cloud | Expected Steam Ticks Taken | Damage Taken (`2` HP/tick) |
|---|---|---|---|---|
| **Mid-ring (`r = 4.0` st), `Idle`** | Walk straight out (`12.8` st/s) | `4.0 / 12.8 = 0.31 s` | `0–1` ticks | **`0–2` HP** |
| **Dead-center (`r = 0.0` st), `Idle`** | Walk straight out (`12.8` st/s) | `8.0 / 12.8 = 0.63 s` | `1–2` ticks | **`2–4` HP** |
| **Dead-center (`r = 0.0` st), `Idle`** | **Dash (`Q`, `14` st in `0.25 s`)** | `~0.14 s` to cross `8.0` st | `0–1` ticks | **`0–2` HP** |
| **Dead-center, hit by `T1.3` finisher (`0.50 s` `Stunned`)** | Wait `0.50 s` stun + walk out (`0.63 s`) | `1.13 s` total | `2–3` ticks | **`4–6` HP** (on top of `29` combo = `33–35` HP) |
| **Pinned in corner / choosing to brawl full duration** | Stay inside | `5.00 s` | `10` ticks | **`20` HP** |

- **Architectural requirement on `Server/Movement`:** Steam's `slowFraction` scales **`Humanoid.WalkSpeed` only** and must **never** scale `T1.4`'s bounded `LinearVelocity` dash speed, preserving `Dash` as a reliable 1-button escape from any non-stunned position inside an `8.0`-stud cloud.

### 9.5 Cloud Persistence After Owner Death vs `PlayerRemoving`

| Event | Recommended Rule | Rationale |
|---|---|---|
| **Owner `Character` dies (`Fighter.state -> "Dead"`)** | **Cloud persists** for its remaining `<= 5.0 s` lifetime | In 8–12 player fights, vanishing hazards when an across-map owner dies feels buggy to third parties battling around the ring; in 1v1 duels, persistence rewards a low-HP fighter who successfully sets up a mutual-trade Steam zone before dying. Server stores `ownerUserId: number` on the zone record rather than holding a strong reference to the dead `Character` or retired `Fighter`. |
| **Owner disconnects (`Players.PlayerRemoving`)** | **Cloud destroys immediately** | Matches `AGENTS.md` cleanup law ("every instance, thread and table entry tied to a player has an owner that removes it on `PlayerRemoving`") and prevents orphan kill credit to a departed player. |

### 9.6 Two-Player (`1v1`) Versus Twelve-Player (`12p`) Balance — Including the `1v1` Priming Paradox

Comparing `2` players against `12` players exposes **one critical architectural constraint** that both developers must resolve before `T1.6` / `T1.7` are coded:

1. **The `1v1` Single-Element Priming Paradox (Critical Architectural Finding):**
   - Suppose each player wields **one fixed element** (`Player A = Fire` only, `Player B = Water` only) and Steam triggers **only** when hitting a fighter carrying the opposite status:
     - Player A (`Fire`) hits Player B -> **Player B** gains `Burning` (`Fire`).
     - Player B (`Water`) hits Player A -> **Player A** gains `Soaked` (`Water`).
     - Player A can only ever hit Player B with `Fire` (`Fire` on `Burning` = **no reaction**), and Player B can only ever hit Player A with `Water` (`Water` on `Soaked` = **no reaction**)!
     - **Result:** In a strict `1v1` (`1 Fire` vs `1 Water`) with victim-only status priming, **Steam can NEVER trigger without a 3rd target (`Player C`)**! (And in a `Fire vs Fire` mirror match, Steam also never triggers.)
   - **Three clean solutions for `T1.0` / Phase 1 (pick one before `T1.6`/`T1.7`):**
     - **Solution 1 (Self-Status Cross-Trigger on Hit — Simplest Pure Status Rule):** Check `ReactionRules.find` against `(abilityElement, victimStatus)` **OR** `(attackerStatus, victimStatus_after_or_ability)` — specifically: if **an attacker who is currently `Soaked` lands a `Fire` ability on a target** (or better: if **a `Water` hit lands on a target, OR two opposite-element projectiles/waves clash, OR `ReactiveProp` pillars hold `Burning`/`Soaked`**)! Wait — compare the cleanest options directly:
       - **1A — Projectile / Wave Clash + Victim Status:** When `Ember Burst` (`Fire` bolt) and `Tidal Pulse` (`Water` wave) intersect in mid-arena (`<= 4.5` st overlap), **Steam erupts at the collision point**! Works naturally in `1v1` `Fire vs Water` AND creates thrilling mid-arena ability clashes!
       - **1B — `ReactiveProp` Pillars Hold Priming Status (`Burning` / `Soaked` for `4.0 s`):** Hitting any of the 3 `ReactiveProp` pillars in **The Confluence** (`(-28,0)`, `(0,0)`, `(+28,0)`) primes that pillar; when the opponent's opposite-element ability hits or grazes that pillar, **Steam erupts around the pillar**! Works in `1v1` and immediately validates `ReactiveProp` tags without moving parts!
       - **1C — Keep 1 Lightweight Lingering Patch Per Player (`max 1` `4`-stud `Ember`/`Wet` marker per player):** Restores `1v1` reactions anywhere on open floor (B's `Tidal Pulse` wave sweeps over A's `Ember` spot -> Steam!), at the cost of 1 extra ground-marker check.
       - **1D — Phase 1 Prototype Dual-Test Harness (`Q-03`):** During 2-player `T1.10` testing, bind `Key 1 = Ember Burst` and `Key 2 = Tidal Pulse` (or allow quick element swap) so one or two testers can prime and detonate Steam directly on any target.
2. **12-Player Density Scaling (`2p` vs `12p`):**
   - At **12 players** (`6 Fire + 6 Water`), third-party cross-priming happens constantly: `maxPerOwner = 2` (`12 × 2 = 24` potential) is clamped cleanly by the **`maxActive = 8` global safety cap (`D-009`)**, keeping floor coverage at `<= 11.2%` of the `120 × 120` core (`1,608 / 14,400` sq st) and `0.5 s` tick evaluations at `O(12 × 8) = 96` distance checks every `0.5 s` (negligible server CPU).

### 9.7 Cooldown Timestamp Semantics & Preventing `Ability1Duration` Double-Counting

Inspecting `src/shared/Fighter.luau` (`lines 135–145`) and `src/server/Combat.luau` (`lines 42–46, 200–210`) on `main` reveals two exact double-counting hazards to avoid when wiring `T1.6` and `T1.8`:

1. **Server Cast Time vs Cooldown Start (`Fighter.start`):**
   - `Fighter.start` sets `fighter.stateEndsAt = fighter.at + spec.activeSeconds` (`0.25 s` cast) **and simultaneously** sets `fighter.cooldownEnds[key] = fighter.at + spec.cooldownSeconds` (`6.00 s`) at **`t = t_cast_start`**.
   - Therefore `cooldownSeconds = 6.0` is the **total start-to-start cadence** (`0.25 s` `Casting` + `0.20 s` `Recovering` + `5.55 s` `Idle` cooldown = `6.00 s`).
   - **Rule:** Never add `activeSeconds + recoverySeconds` on top of `cooldownSeconds`, and never start `cooldownSeconds` at cast end — doing so would double-count the `0.45 s` cast+recovery window (`6.45 s`).
2. **Client HUD `Ability1ReadyAt` vs `Ability1Duration` Double-Counting Hazard (`D2-05`):**
   - `Server/Combat` runs `Fighter` on monotonic **`os.clock()`**, whereas clients must read synchronized **`workspace:GetServerTimeNow()`**.
   - **How double-counting happens if mis-implemented:**
     - *Mistake 1 (Client adds `Ability1Duration` to `Ability1ReadyAt`):* Because `Ability1ReadyAt = nowServer + cooldownSeconds` **already incorporates** the full duration, computing `readyAt + Ability1Duration` on the client would double-count the cooldown (`12.0 s` instead of `6.0 s`)! `Ability1Duration` is strictly the **static denominator** for the progress bar (`wipeFraction = math.clamp((Ability1ReadyAt - workspace:GetServerTimeNow()) / Ability1Duration, 0, 1)`).
     - *Mistake 2 (Re-translating `Ability1ReadyAt` inside `Combat.publish` on unrelated hits):* `Combat.publish(entry)` runs on every damage tick and state change. Recomputing `workspace:GetServerTimeNow() + (endsAt - os.clock())` on every hit introduces network-clock jitter, and setting `Ability1Duration = remaining` would make `remaining / Ability1Duration == 1.0` forever (`100%` wipe stuck until `0`)!
   - **Recommended Contract Rule (Eliminates `Ability1Duration` Attribute Entirely):**
     - Publish **only `Ability1ReadyAt: number`** on the Character Model **once** when `Fighter.start` succeeds (and clear it to `nil` on `die()`).
     - Have the client HUD read the static denominator `cooldownSeconds` directly from **`ReplicatedStorage.Shared.Config.Abilities`** (data-driven config on both sides!). With no separate `Ability1Duration` attribute on the wire, `Ability1Duration` can **never** drift or be double-counted.

---

## 10. Summary Split: Architectural Decisions vs Provisional Balance Parameters

| Category | Items (Require Code / Contract Shape Agreement) | Items (Pure `Config` Numbers — Tunable Anytime Without Rewriting Code) |
|---|---|---|
| **Reactions & Steam** | Mechanic B (`Scald` zone) vs A/C (`Q-01`); `1v1` reaction enabler (status-only + `1A` clash / `1B` `ReactiveProp` / `1C` 1-patch / `1D` dual-slot); reaction check **before** status apply; skip new status on reactive hit; triggering-attacker ownership; 4-step limit order (`dedupe -> refresh -> per-owner -> global`); per-fighter 1-tick/wakeup overlap guard; persist on owner death + destroy on `PlayerRemoving`; `WalkSpeed`-only slow (never slows `Dash`). | `radiusStuds = 8.0`, `heightBand = [-2.0, +6.0]`, `durationSeconds = 5.0`, `tickSeconds = 0.5`, `tickDamage = 2`, `slowFraction = 0.20`, `dedupeWindow = 1.0 s`, `dedupeRadius = 4.0`, `refreshRadius = 6.0`, `maxPerOwner = 2`, `maxActive = 8` (`Temporary`), `ownerDamageScale = 1.0`. |
| **Abilities & Cooldowns** | `ActionRequest` `{ action = "Ability", slot, dx, dz, seq }`; `Fighter.start` cast-start cooldown anchor; `blockPreventsStatusPriming` / `blockPreventsReactionTrigger` booleans; knockback deferred pending `S10`; publish `Ability1ReadyAt` once at cast start (reading denominator from shared `Config`). | `Ember Burst`: `0.25 s` cast, `0.20 s` rec, `6.0 s` CD, `40` st @ `80` st/s, `12` dmg, `Burning` `2`/s × `3.0 s`.<br>`Tidal Pulse`: `0.35 s` cast, `0.25 s` rec, `7.0 s` CD, `30` st @ `60` st/s (`6` st wide), `10` dmg, `Soaked` `4.0 s`. |

---

## 11. Comparative Design Analysis: Resolving the Single-Element Steam Priming Paradox (Provisional — All Candidates Unapproved)

> **Status: Strictly Provisional Comparative Analysis for Joint Review (`T1.0` / `Q-03`).** None of the four candidates below — including **Candidate D (Ground Elemental Markers)** — is an approved mechanic, and **none** has been implemented in `src/`. Both developers must confirm the Phase 1 direction before any reaction or marker code is written.

### 11.1 Statement of the Paradox

In a **two-player (`1v1`) match** where each player holds **a single element** (`Player A = Fire`, `Player B = Water`) and Steam triggers strictly when an incoming elemental hit meets the opposite elemental status on a target (`Fire` hit on `Soaked`, or `Water` hit on `Burning`), **neither player can ever trigger Steam**:
- `Player A` (`Fire`) can only apply `Burning` to `Player B` (`Water`).
- `Player B` (`Water`) can only apply `Soaked` to `Player A` (`Fire`).
- `Player A` never has a `Water` attack to detonate `Player B` (`Water` cannot prime themselves with `Soaked`), and `Player B` never has a `Fire` attack to detonate `Player A`. Without a fourth interaction vector or a dual-element loadout, `1v1` opposite-element duels produce **zero** Steam reactions, defeating the core Phase 1 prototype loop (*"Fire + Water = Steam"*).

### 11.2 Definition of the Four Proposed Candidate Solutions

1. **Candidate A — Dual-Ability Development-Testing Harness *(Proposed Development-Testing Mechanism ONLY — NOT a Permanent Gameplay Mechanic)*:**
   - **Scope warning:** Strictly a temporary development/vertical-slice testing harness (`Key 1 = Ember Burst [Fire]`, `Key 2 = Tidal Pulse [Water]` on every fighter while `Q-03` element selection is open, cf. `T1_0_DECISION_SHEET.md` Row 3) — **never** a permanent gameplay rule (`GAME_DESIGN.md` commits to single-element kits). Either tester can prime with `Key 1` (`Burning`) and detonate with `Key 2` (`Water` hit) to validate the status-reaction pipeline in solo/`2p` Studio runs, while **Candidates B, C, and D remain retained for joint evaluation** as the true single-element gameplay solution.
2. **Candidate B — Opposite-Element Mid-Air Ability Clash (Projectile-vs-Wave Volume Intersection):**
   - Players stay single-element (`Fire` vs `Water`). Keep status-only character priming (`Burning` / `Soaked` for `3+` player cross-focus), and add **one** server-side swept-volume intersection check between active opposite-element ability movers: when `Ember Burst` intersects `Tidal Pulse` in flight, both movers are consumed and `Steam` spawns at the collision midpoint (owned by the later-cast mover, subject to the exact §3 4-step limit pipeline).
3. **Candidate C — `ReactiveProp` Environmental Conduit Priming (Tagged Arena Props Hold `Burning` / `Soaked`):**
   - Players stay single-element. The 3 server-registered `ReactiveProp` anchors in The Confluence (`ReactiveAltar_Center` at `(0, 0)` and the two `(±28, 0)` braziers/basins, already placed in `D2-02` with zero scripts) accept the exact same `Burning` (`3.0 s`) and `Soaked` (`4.0 s`) status record as a `Fighter`. If `Fire` primes a prop with `Burning` and `Water` hits that prop (or vice versa), the prop consumes the status and spawns `Steam` around itself.
4. **Candidate D — Ground Elemental Markers *(Strictly a Candidate — NOT an Approved Mechanic, NOT Implemented)*:**
   - Players stay single-element. An ability impact or terminal wave point drops at most **`1` lightweight server-tracked ground marker per player** (`Ember Marker` or `Wet Marker`, radius `4.0` st, duration `3.0–4.0 s`, oldest replaced on recast). When an opposite-element ability hits within `4.0` st of an active marker (or creates an overlapping opposite marker), the marker is consumed and replaced by `Steam`.

### 11.3 Six-Axis Comparative Evaluation Matrix

| Evaluation Axis | **Candidate A: Dual-Ability Harness (`Key 1` Fire + `Key 2` Water)** | **Candidate B: Mid-Air Ability Clash (Mover-vs-Mover)** | **Candidate C: `ReactiveProp` Conduit Priming** | **Candidate D: Ground Elemental Markers *(Unapproved Candidate)*** |
| :--- | :--- | :--- | :--- | :--- |
| **1. Implementation Complexity** | **Lowest.** Zero new spatial entities or collision queries; binds two keys (`1` and `2`) to the same server ability runner and uses pure character-status `ReactionRules.find`. Defers element-picker UI (`Q-03`). | **Low–Medium.** Reuses existing server projectile/wave step loop; adds one pairwise segment/sphere check across active movers (`<= 12` in flight) and despawns both movers on clash. | **Low–Medium.** Reuses character status + reaction table on `CollectionService:GetTagged("ReactiveProp")` (`3` static spheres/AABBs); requires arena `ReactiveProp` tags present in Studio. | **Medium–High.** Reintroduces a second spatial zone lifecycle alongside `Steam` (marker creation, per-owner replacement, expiry cleanup, overlap queries, and distinct floor visuals). |
| **2. Tactical Depth** | **Medium (Combo-centric, low asymmetry).** Rewards self-setup (`1 -> 2`) and cooldown management, and even enables solo `1p` testing, but erases matchup asymmetry in Phase 1 because every fighter has identical tools. | **High (Active neutral & counterplay).** Preserves pure single-element identity; creates deliberate projectile-intercept mindgames (intercepting `Ember Burst` with `Tidal Pulse` turns defense into an `8`-st `Steam` zone at mid-range). | **Medium–High (Positional objective control).** Anchors `1v1` reactions around contestable arena landmarks (`(0,0)` altar, `(±28,0)` pillars), rewarding spacing and baiting near props, though Steam cannot spawn in open floor away from props in `1v1`. | **High (Freeform spatial zoning).** Lets players seed reaction traps anywhere on the open floor and forces opponents to watch footing, at the cost of higher visual/cognitive load (`3` ground ring types). |
| **3. Multiplayer Scalability (`2p` vs `8–12p`)** | **`2p`: Excellent** (reliable reactions + solo `1p` self-test).<br>**`8–12p`: High Steam frequency** — because every player carries both elements, every player can self-trigger `Steam`, pushing the `maxActive = 8` global cap rapidly unless per-owner cap (`2`) and dedupe (`1.0 s`) throttle it. | **`2p`: Good** (skill-shot clash in `1v1`).<br>**`8–12p`: Cleanest natural scaling** — in `8–12p` team/FFA fights, character status cross-priming (`Fire` ally + `Water` ally on a target) becomes the primary trigger while mid-air clashes act as occasional dynamic set-pieces. | **`2p`: Good around center/pillars** (`3` props inside core).<br>**`8–12p`: Bounded & readable** — fixed `3` prop locations prevent floor spam while character status cross-priming handles mobile `8–12p` fights anywhere on the deck. | **`2p`: Good** (`max 2` markers on floor).<br>**`8–12p`: Highest clutter risk** — `12` players × `1` marker = up to `12` floor markers *plus* up to `8` `Steam` zones (`20` concurrent ground circles on a `120×120` core). |
| **4. Server Authority** | **100% deterministic server state.** Pure `Fighter` cooldowns + server hit detection + server `Fighter` status table; zero client authority or extra world geometry assumptions. | **100% deterministic server simulation.** Both movers already step on the server (`os.clock()` `Heartbeat`); pairwise segment/sphere check is fully authoritative with zero client trust. | **100% server-authoritative, map-coupled.** Server validates hits against tagged anchored `Workspace` parts (`ReactiveProp`); requires server map validation fallback if a test place omits props. | **100% server-authoritative, highest state surface.** Server owns marker table `(ownerId, element, pos, expiresAt)` and runs spatial distance checks on every ability step/impact. |
| **5. Performance** | **Best (`O(1)` status lookup).** Zero extra `BasePart`s, zero extra `ParticleEmitter`s, and zero extra spatial queries beyond `Steam` itself (`<= 44/60` emitters, `<= 72/100` parts preserved untouched). | **Near-zero overhead.** With `6–7 s` cooldowns across `12` players, typically `0–4` movers are airborne simultaneously (`<= 6` math distance checks per `Heartbeat`); `0` resting floor parts/emitters. | **Very low overhead.** `3` static `ReactiveProp` parts already exist in the `53`-part arena budget; adding a primordial status indicator (`<= 3` simple highlights/emitters) adds negligible cost. | **Highest presentation & budget pressure.** Up to `12` concurrent markers in `12p` consumes `12–24` cosmetic parts and `0–12` emitters from the `72`-part / `44`-emitter `D2-04` reserve, tightening mobile fill-rate headroom. |
| **6. Implications for Future Elements (6-Element Roster, 15 Pairs)** | **Temporary harness only.** Cannot be the permanent Phase 2+ design (`GAME_DESIGN.md` specifies single-element kits with 4 abilities + 1 ultimate per element), though dual-element modes could return later as a dedicated lab/practice toggle. | **Generalizes cleanly to all 15 reaction pairs.** A single data-driven mover-intersection hook (`ReactionRules.find(moverA.element, moverB.element)`) automatically enables mid-air reactions for Lightning, Earth, Wind, and Ice projectiles/waves. | **Generalizes cleanly to arena interactive design.** Tagged `ReactiveProp` conduits naturally support future reactions (e.g., `Water + Lightning` electrified conduit, `Fire + Wind` updraft brazier) without changing core `Fighter` rules. | **Scales poorly across 6 elements.** Six distinct elemental ground-marker types + 15 reaction zones (`21` ground ring visual vocabularies) creates severe floor readability and colorblind-shape differentiation debt (`ART_DIRECTION.md`). |

### 11.4 Staged Architectural Assessment (For Human Decision — Not Pre-Approved)

- **Why Candidate D (Ground Elemental Markers) should remain unapproved for Phase 1:** While markers solve `1v1` priming on open ground, they reintroduce the exact multi-zone floor clutter (`12` markers + `8` Steam clouds = `20` rings) and `6`-element readability debt that `T1.0` Review Note 4 flagged when retiring `Ember Patch` / `Wet Patch`. Keep Candidate D strictly on the shelf as an unapproved fallback unless playtesting proves status + clash/conduits insufficient.
- **Shortest-path staged pairing for human consideration (`T1.0` / `T1_0_DECISION_SHEET.md` Row 3):**
  1. **Proposed Phase 1 Development-Testing Mechanism (`2p` + solo self-test):** **Candidate A** is proposed **strictly as a temporary development-testing harness** (not a permanent gameplay mechanic) so both developers can verify the server `ReactionRules` + `Steam` lifecycle in `1p`/`2p` Studio sessions without writing throwaway spatial-marker code while `Q-03` element selection is deferred.
  2. **Retained Single-Element Gameplay Candidates for Joint Evaluation (`1v1` & Phase 2+ Roster):** **Candidates B (Mid-Air Ability Clash)**, **C (`ReactiveProp` Conduits)**, and **D (Candidate Ground Markers — unapproved)** are all retained in §11.2–§11.3 for joint human evaluation once `Q-03` single-element loadouts enter playtesting, with **B** (optionally paired with **C** in Phase 3/5) recommended as the cleanest zero-clutter single-element gameplay path.

