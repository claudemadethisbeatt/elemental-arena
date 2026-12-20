# Performance risks of the Phase 1 combat code

**Status: a risk register from reading the code, not a measurement.** No frame time, memory or bandwidth
number has been taken on any of this, and none is claimed here. Targets and procedures are in
ARCHITECTURE section 13 and STUDIO_TEST_PLAN P1 to P3 (Phase 8, sooner if something feels slow). Player
counts below use the provisional target of 12 (D-013); "n" means the number of fighters.

## How the combat code spends time

Every combat operation (a request, a damage or stun call, a timer firing) runs the same three steps in
`Server/Combat`: `sync(now)` brings every fighter up to date (a pass over all of them and
`LightCombo.advanceAll`), the operation itself, then `settle()` publishes every fighter and re-arms the one
server-wide timer. So the work per operation grows with n, and operations come from requests, which are
rate limited per player. Nothing runs per frame.

| # | Risk | Where | Why it might matter | Cheap check | If it does matter (not built) |
|---|---|---|---|---|---|
| R1 | Work per request grows with n | `Combat.sync`, `settle`, `rearm` | A request costs a pass over n fighters three times. At 12 players spamming at the rate limit (20 per second each, burst 10) that is up to 240 requests per second, each doing O(n) work. Most are refused early by the sequence gate or cooldown, but the passes run first. | P1 during a 12-player scripted flood: server script time in the MicroProfiler | Skip `sync`/`settle` for requests refused before they touch a fighter; publish only fighters that changed. |
| R2 | Attribute writes on every operation | `Combat.publish` | Four attributes per fighter are written on every `settle`. Whether `SetAttribute` with an unchanged value costs replication traffic is **not verified here**: it should not, but it has not been measured. | P2: remote events and property replication per second in a fight | Compare the new value to the last published one and write only changes. |
| R3 | Hit resolution scans every entry | `Combat.resolveHit`, `Hit.select` | Each landed hit builds a target list of all other fighters and filters it. Four stages per combo, up to n fighters hitting at once. | P1 with 12 players all comboing in a cluster | A spatial query only above a much larger n; unlikely to matter at 12. |
| R4 | Garbage from small tables | `advanceAll` (a slots table per call), `resolveHit` (target tables), closures in `request` | Allocation per operation; harmless at low rates, visible as GC pressure if R1 is real. | P3 memory graph during the same flood | Reuse tables across calls. |
| R5 | One `Blockcast` per dash | `Movement.clearDistance` | A sweep against the whole world. Bounded by the dash cooldown (1.2 s) and the rate limit, so at most about n per 1.2 s in the worst case. Cost depends on the map's geometry, which is not final. | P1 on the real arena with all players dashing | None expected; a smaller or cheaper shape. |
| R6 | Constraint replication during a dash | `Movement` (tween of `VectorVelocity`) | The server tween writes the constraint's target velocity every frame for 0.08 s per dash and replicates it. | P2 during a dash | End the ease on the owner's side by a single step instead of a tween (a design change; Studio S10 measures what the exit does). |
| R7 | Hit visualization | `HitDebug` | Draws parts only in Studio and only when `ShowHitboxes` is set; it must not exist on live servers. | Confirm it is inert when the attribute is off (code reading: it returns at once) | None. |
| R8 | Timers and listeners per player | `Combat.onCharacter` | One listener set per character, one global timer; cleanup is on removal and death (reviewed). The risk is a leak on an unusual path, not a steady cost. | P3: instance and connection counts after 20 join/leave/respawn cycles | A tracked leak would be fixed at its owner. |

## What is deliberately not a risk (by construction)

No per-frame loop, no polling of Humanoid state, one timer for the whole server, and no combat remote
carries more than a small table. Clients do no hit detection in Phase 1.

## Measure before optimizing

Run P1 to P3 once on the real arena with 8 and 12 players before changing anything on this list; each
"if it does matter" entry is a hypothesis. The first thing to look at is R1 and R2 together, because
they multiply.
