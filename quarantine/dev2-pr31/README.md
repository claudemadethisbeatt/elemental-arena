# Quarantine: Developer 2's pull request #31 runtime (not built, not tested)

These files came from `feat/hud-autostart` (PR #31). They are a second combat runtime that Phase 2 (#37/#38)
already provides, so they are parked here instead of wired in. Rojo, StyLua, Selene, luau-lsp and the Lune
tests never read this folder (the `.txt` suffix is deliberate). The full originals stay in the history of
`feat/hud-autostart`.

| File | Replaced by |
|---|---|
| `server/MeleeService` (second `ActionRequest` handler, crashed server start) | `Combat.lightAttack` / `Combat.ability` through `Actions` |
| `server/UltService` (`RequestUltCast`, ult state, domain tracking, shock push) | `Combat.awaken`; the Awakening presentation attributes come from `UltBroadcast` |
| `server/DummyService` (`SpawnDummy`, own dummy Fighter) | `TrainingDummy` + the dummies inside `Combat` |
| `shared/MeleeRules` (cone picker) | `Shared/Hit`, `Shared/AbilitySweep` |
| `tests/Melee.spec`, `tests/AbilityRules.cones.spec` | their subjects are quarantined |

To bring anything back, port it onto `Combat` (never a second `Network.handle("ActionRequest")`) and review it with both developers.
