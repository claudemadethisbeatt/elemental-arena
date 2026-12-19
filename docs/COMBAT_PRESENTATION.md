# Combat presentation: what the server publishes and what a client reads

**Status: design proposal, Recommended, not confirmed by the developers, and no code.** AGENTS.md forbids
code with no consumer ("no speculative code"), so the animation, camera and audio layers are specified here as
contracts and written when the first clip, camera mode or sound exists. Nothing in this file contains an asset
ID, and none may be added until a human has uploaded the asset and reported the ID (AGENTS.md "Assets").

Presentation is never authoritative. The server decides what happened (a hit, a block, a dash); a client
shows it. Nothing here may change a gameplay result, and a missing animation, sound or camera must never stop
combat from working.

## 1. What exists today (built)

Each living character carries these attributes, written only by `Server/Combat` and replicated to everyone:

| Attribute | Type | Meaning |
|---|---|---|
| `CombatState` | string | `Idle`, `Attacking`, `Recovering`, `Blocking`, `Dodging`, `Dashing`, `Casting`, `Stunned`, `Dead` |
| `CombatHealth`, `CombatMaxHealth` | number | Health in the Fighter (the stock Humanoid health bar does not follow it, D-019) |
| `CombatDashDirection` | Vector3 | The unit direction of the dash in progress; absent unless `Dashing` |

A client can build everything below from those, with `AttributeChanged` signals and no polling.

## 2. What is missing, and the smallest way to add it

| Need | Why attributes are not enough | Proposal |
|---|---|---|
| Which swing stage is playing, and when its hit lands | `CombatState` is `Attacking` for every stage; the stage is not published | A `CombatStage` number attribute (0 outside an attack), published by `Combat.publish`. The hit moment follows from the clip's own marker, not from a server time. |
| A hit landed, or was blocked | Health changes only say "less"; a blocked hit and a clean hit differ only in amount | One server-to-client remote, `CombatFeedback`, declared in `Net/Contract.luau` and created by `Server/Network`: `{ target, kind: "hit" or "blocked" or "guardBreak", position }`. Created in T1.8 or when the first hit effect exists. Rate limited by the server (it only sends on a landed hit). |
| A dash started | `Dashing` plus `CombatDashDirection` is enough | Nothing to add. |
| A block raised | `CombatState = Blocking` is enough | Nothing to add. |

Both additions change shared interfaces (`Contract.luau`), which AGENTS.md says go through a pull request both
developers can see.

## 3. Animation (design, ARCHITECTURE section 11)

One client module per character plays clips from the published state. Proposed config shape (data, in
`src/shared/Config`, added with the first real clip):

```
Animation = {
	idle = { id = <asset id from a human>, looped = true },
	dash = { id = ..., looped = false },
	light1 = { id = ..., hitMarker = "Hit" },   -- plays on CombatStage 1
	block = { id = ..., looped = true },         -- plays while CombatState is Blocking
	...
}
```

Rules: a state change starts or stops a clip within one frame of the attribute change; a clip never blocks
gameplay (the server's timings are the truth, the clip is fit to them, not the reverse); every clip is
stopped when its state ends, the character dies or is removed; R15 only (D-013).

## 4. Camera (design, ARCHITECTURE section 10)

One client camera owner. Combat modes request it by name and priority and are released when their cause ends:
`dash` (a short FOV change toward `CombatDashDirection`), `block` (no change planned), `hit` (a small shake on
a landed hit). **Reduced motion** switches shake and FOV changes off; it is a setting read by the camera
owner, not by each mode. No mode may move the camera away from the player's control for more than the duration
of its cause.

## 5. Audio (design)

A `Sound` config keyed like the animation one (cue name to asset ID from a human, volume, a cooldown against
spamming), played locally from the same signals: swing start, hit, block, dash, guard break. Sounds are
positional where they have a place. A sound cue never has a gameplay effect.

## 6. Hit and block feedback without assets

Until assets exist, feedback can be built from engine primitives (a brief part flash, a billboard, a
`Highlight` on the target) that are created and destroyed by the client, limited in number and lifetime
(ARCHITECTURE section 13), and gated by the same reduced-motion setting. These are placeholders: the final
look is Developer 2's work (see [GEMINI_HANDOFF.md](GEMINI_HANDOFF.md)).

## 7. Open decisions (for the developers)

1. Whether `CombatStage` and `CombatFeedback` are added in T1.8 (the HUD) or earlier. Recommended: with the
   first presentation consumer.
2. Whether feedback is sent to everyone or only to the two fighters involved. Recommended: everyone within a
   radius, decided when the first effect is built.
3. Whether a blocked hit and a clean hit use different camera effects. Recommended: no shake on a block.
