# Integration contracts

What the game exposes to presentation work (HUD, effects, animation, audio, camera), and what does not
exist yet. Written so you can integrate without reading the combat code. If a line here and the code
disagree, the code is right and this file has a defect: report it.

Every entry has one status:

| Status | Meaning |
|---|---|
| **Implemented, on `main`** | Merged. Safe to build against. |
| **Implemented, unmerged** | Exists on a named branch or pull request. It can still change in review, and its Studio test may not have run. Build against it with a mock. |
| **Proposed** | Does not exist. A design for discussion. Do not build against it as if it were real. |

Changing any of these goes through [TEAM_WORKFLOW.md](TEAM_WORKFLOW.md), section 5. Developer 1 owns them.

Verification is noted per entry. "Studio S10 not run" means no human has yet confirmed the behavior in Roblox
Studio; the unit tests only cover the pure rules.

## 1. Implemented, on `main`

### Combat state names (`Shared/CombatState`)

One state per character, exactly one at a time:
`Idle`, `Attacking`, `Recovering`, `Blocking`, `Dodging`, `Dashing`, `Casting`, `Stunned`, `Dead`.
`Moving` and `Airborne` are **not** states; read them from the Humanoid. Legal transitions are in
[ARCHITECTURE.md](ARCHITECTURE.md) section 6. Verified by unit tests.

### Fighter attributes (T1.1, merged in pull request #5; Studio S7 passed, developer-reported 2026-12-19)

Set by the server on the **character Model**, replicated to every client:

| Attribute | Type | Meaning |
|---|---|---|
| `CombatState` | string | One of the nine state names above |
| `CombatHealth` | number | Health of record, from 0 to `CombatMaxHealth` |
| `CombatMaxHealth` | number | Maximum health (Temporary: 100) |

They change only when the value changes. Use `GetAttributeChangedSignal`. A new life is a new character
with new attributes, so listen to `Player.CharacterAdded` and rebind. **`Humanoid.Health` is not the combat
health**: the stock Roblox health bar does not follow `CombatHealth`.

A Studio-only server helper, `ServerStorage.CombatDebug`, is for human testers. It does not exist on live
servers. Presentation code never uses it.

### The action request remote

`ReplicatedStorage.Remotes.ActionRequest` is a `RemoteEvent`, client to server. Payload
`{ action: string, seq: integer, slot?: 1-3 }`, where `action` is one of `LightAttack`, `BlockStart`, `BlockEnd`,
`Dash`, `Ability` and `seq` is an integer from 0 to 2147483647. `slot` (1 Ignition Fist, 2 Crimson Rush, 3 Infernal Roar) is allowed only with `Ability`. The one handler is `server/Actions` (see CONSOLIDATION.md): there is no second `ActionRequest` handler. It is rate limited to 20 per second with a
burst of 10 per player (Temporary values). On `main` the server has **no handler**: valid requests are
dropped (the handlers are in the pull requests listed in section 2). Presentation code must not send it. Verified: validation and rate limit by unit tests and Studio
S6.

### Element data (`Shared/Config/Elements`, `Shared/Config/Reactions`)

Element ids `Fire` and `Water`, with names, identity and palettes (all **Provisional**), and the reaction
`Steam` with `maxActive = 8` (Temporary). Read-only data, deep-frozen. Verified by unit tests.

### Boot flags

`Workspace` attribute `ServerReady` and `LocalPlayer` attribute `ClientReady`, set to `true` when each side
finished starting. For tests only. Verified: Studio S2, S3.

## 2. Implemented, unmerged

The following branches contain code that is not on `main` yet. They are not reviewed by a human and their
Studio tests have not run. This section is updated when they merge.

### Dash direction attribute (pull request #9, branch `go/directional-dash`; Studio S10 not run)

`CombatDashDirection` on the character Model: a unit `Vector3` on the ground plane while `CombatState` is
`Dashing`, otherwise absent (`nil`). Read it with `GetAttributeChangedSignal` together with `CombatState`. It
is where the server is moving the character, not where the client asked: a wall can shorten the dash, never
bend it. Dash numbers (distance, duration, recovery) are in `Shared/Config/Dash` and are Temporary.

### Light attack stages (pull request #8, branch `go/light-combo`; Studio S9 not run)

There is **no attribute for the combo stage yet**. A client sees `CombatState` change to `Attacking`
and back; the stage (1 to 4), the hit moment and a blocked hit are not replicated. They are on the proposed
list below (presentation events). Stage timings are in `Shared/Config/LightCombo` (all Temporary).

### Block (pull request #10, branch `go/blocking`; Studio S11 not run)

While a block is up, `CombatState` is `Blocking`. It ends by release, by a stun (a guard break), by death or
after the longest hold (`Shared/Config/Block`, Temporary: 5 s). A blocked hit is not announced separately
yet; clients see only the health change and, for a guard break, `Stunned`.

### Input bindings (pull request #7, branch `go/input-system`; Studio S8 not run)

`Shared/Config/Input` maps physical inputs to the semantic actions `LightAttack` (left mouse button), `Dash`
(Q, with the movement direction) and `Block` (F, held: press sends `BlockStart`, release sends `BlockEnd`).
These bindings are Provisional. Presentation and interface code reads this data (for prompts and for touch
buttons later) and never names a key. The client sends `ActionRequest` with an increasing `seq`; the
`Dash` request also carries `dx` and `dz` (each from -1 to 1, together, only on `Dash`; the server treats them
as intent and may refuse the dash).

### Presentation interface (W5, branch `go/elemental-presentation`; Studio S14 not run; Provisional)

Everything below is read-only for clients: show it, never decide with it. Times are **server time**
(`workspace:GetServerTimeNow()`, the same clock on every client), written once when a cooldown or status
starts, so no per-frame replication. A time in the past means ready or ended.

Attributes on the character Model (change only when the value changes):

| Attribute | Type | Meaning |
|---|---|---|
| `CombatAbility1ReadyAt`, `CombatAbility2ReadyAt`, `CombatAbility3ReadyAt` | number | When that slot can be cast again. Absent until the first cast of that slot in this life |
| `CombatDashReadyAt`, `CombatBlockReadyAt` | number | The same for the dash and the block. The block time is written when the block is raised, because its cooldown runs from the raise |
| `CombatStatusBurningUntil`, `CombatStatusSoakedUntil` | number | When the status ends. Absent when none or used up by a reaction; a status that just ran out keeps its (past) time until it is applied again or used up |

Events on `ReplicatedStorage.Remotes.CombatHappened` (`RemoteEvent`, server to every client; one table per
event with a `kind`; fields are flat numbers or strings; ids are `UserId`s; positions are studs):

| `kind` | Fields | When |
|---|---|---|
| `Cast` | `who`, `ability` | the caster began the cast (the cooldown has started) |
| `Launch` | `who`, `ability`, `x`, `y`, `z`, `dx`, `dz`, `range` | the ability left; `range` is already cut short by a wall; speed and width are in `Config/Abilities` |
| `Hit` | `who`, `amount`, `blocked`, optional `by`, `ability` | `who` lost `amount` health (after a block). `by` is absent for damage over time; `ability` for melee |
| `Swing` | `who`, `stage` | a light attack began; `stage` is the combo stage, 1 to 4 (animation sync). Provisional |
| `Dash` | `who`, `dx`, `dz` | a dash started; `dx`, `dz` is the unit direction on the ground plane. Provisional |
| `Interrupted` | `who`, `ability` | a cast ended before it launched (the caster was stunned or died). Provisional |
| `Reaction` | `reaction`, `who`, `by`, `x`, `y`, `z` | a hit made a reaction (`Steam`) on `who` |
| `CloudStart` | `id`, `by`, `x`, `y`, `z`, `seconds` | a Steam cloud appeared |
| `CloudRefresh` | `id`, `seconds` | the cloud lasts `seconds` more from now |
| `CloudEnd` | `id` | the cloud is gone (ended, evicted or its owner left) |
| `Awakened` | `who` | `who` became Awakened (Inferno Awakening; Provisional). The attributes `CombatAwakeningUntil` and `CombatAwakeningMeter` are on the character; the request is the `Awaken` action (no slot, no aim) |

`Shared/Presentation.check(event)` says whether a table is well formed. Clients never send on this remote.
There is no `CombatElement` attribute: the slice has no element choice yet, so there is nothing to show.

### Phase 2 additions (branch `go/phase2-inferno-identity`, unmerged; Provisional)

- Combat state `Charging` (Shared/CombatState): Idle to Charging; Charging to Recovering, Stunned or Dead.
- Actions `ChargeStart`, `ChargeEnd` (R, press and release) in Net/Contract.
- Attributes: `CombatFighterId` on every fighter character; `CombatEnergy`, `CombatEnergyAt`, `CombatChargeGainAt`.
- Events: `ChargeStart{who}`, `ChargeEnd{who, reason}`; a negative `who` is a training dummy.
- Config: `displayName` on every ability def; `Config/Energy` (max, costs), `Config/Imbuement`, `Config/Animations`.
- Everything a HUD needs, with its clock: [DEVELOPER2_PHASE2_HANDOFF.md](DEVELOPER2_PHASE2_HANDOFF.md) section 8.

## 3. Proposed

None of these exist. They are what presentation work will most likely need, in rough order. Ask for them
through the change request process; this list shows what Developer 1 plans to propose, not a promise.

| Proposed | Needed by | Notes |
|---|---|---|
| A character attribute for the current element | HUD, effects | Depends on Q-03 (how an element is chosen). |
| Animation, sound and effect identifiers in Config | animation, audio | Only after a human uploaded the asset and reported its ID. |
| Reduced-motion setting | effects, camera | A client-side preference read by the presentation code. |

## 4. Rules for anyone integrating

- Read data; never decide an outcome. Damage, health, cooldowns and hits are decided by the server.
- Never send remotes that are not declared in `Shared/Net/Contract`.
- Never depend on a client animation finishing for a gameplay result.
- Do not invent an identifier. If an ID is not in Config, it does not exist yet.
