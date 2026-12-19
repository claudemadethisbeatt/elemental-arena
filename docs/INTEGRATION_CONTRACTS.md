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

Verification is noted per entry. "Studio S7 not run" means no human has yet confirmed the behavior in Roblox
Studio; the unit tests only cover the pure rules.

## 1. Implemented, on `main`

### Combat state names (`Shared/CombatState`)

One state per character, exactly one at a time:
`Idle`, `Attacking`, `Recovering`, `Blocking`, `Dodging`, `Dashing`, `Casting`, `Stunned`, `Dead`.
`Moving` and `Airborne` are **not** states; read them from the Humanoid. Legal transitions are in
[ARCHITECTURE.md](ARCHITECTURE.md) section 6. Verified by unit tests.

### The action request remote

`ReplicatedStorage.Remotes.ActionRequest` is a `RemoteEvent`, client to server. Payload
`{ action: string, seq: integer }`, where `action` is one of `LightAttack`, `BlockStart`, `BlockEnd`,
`Dash`, `Ability` and `seq` is an integer from 0 to 2147483647. It is rate limited to 20 per second with a
burst of 10 per player (Temporary values). On `main` the server has **no handler**: valid requests are
dropped. Presentation code must not send it. Verified: validation and rate limit by unit tests and Studio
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

### Fighter attributes (pull request #5, branch `go/combat-core`; Studio S7 not run)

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

## 3. Proposed

None of these exist. They are what presentation work will most likely need, in rough order. Ask for them
through the change request process; this list shows what Developer 1 plans to propose, not a promise.

| Proposed | Needed by | Notes |
|---|---|---|
| A character attribute for the current element | HUD, effects | Depends on Q-03 (how an element is chosen). |
| Ability slot and cooldown presentation (slot, ready-at time) | HUD | A ready-at time lets the client animate a cooldown without per-frame replication. |
| Presentation events from the server to clients (attack stage started, hit, blocked, dash started with direction, reaction happened) | effects, animation, audio, camera | One server-to-client remote with a small payload. Clients may show these; they never change an outcome. |
| Animation, sound and effect identifiers in Config | animation, audio | Only after a human uploaded the asset and reported its ID. |
| Reduced-motion setting | effects, camera | A client-side preference read by the presentation code. |

## 4. Rules for anyone integrating

- Read data; never decide an outcome. Damage, health, cooldowns and hits are decided by the server.
- Never send remotes that are not declared in `Shared/Net/Contract`.
- Never depend on a client animation finishing for a gameplay result.
- Do not invent an identifier. If an ID is not in Config, it does not exist yet.
