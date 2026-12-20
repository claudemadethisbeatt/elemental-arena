# HUD design detail: the Inferno Brawler mockup, element by element

**Status: Proposed** (Developer 1's agent, 2026-12-20, for Developer 2). The HUD, its look and its layout
belong to Developer 2 (TASKS "Ownership", T2.7, T2.9). This document reads the project lead's HUD mockup
(desktop 16:9, tablet 4:3, phone 19.5:9) and says, for every element, where its data comes from, what the
current code already gives, and where the mockup and the game disagree. It decides nothing and changes no
code. It complements Developer 2's own [HUD_SPEC.md](HUD_SPEC.md) (pull request #15) and layout model (pull
request #28); where they differ, Developer 2's documents win and this one should be corrected.

The mockup image is not committed (a binary; the project lead holds it). Data names below are the replicated
attributes in [DEVELOPER2_PHASE2_HANDOFF.md](DEVELOPER2_PHASE2_HANDOFF.md) section 8. Every time is server
time (`workspace:GetServerTimeNow()`); a time in the past means ready or ended.

## 1. Elements and their data

| # | Element in the mockup | Data | Already in the code | Notes |
|---|---|---|---|---|
| 1 | Style badge: flame icon, "Inferno Brawler", "Fire · Elemental" | `Config/Style` `profile.id` (`InfernoBrawler`), `profile.element` (`Fire`) | id and element only | No display name exists. Needs `displayName` in the style profile (a Config schema change, Developer 1, by pull request). "Elemental" is not a game term yet: see question Q1 |
| 2 | Health: heart, "HP", `100 / 100`, slanted red bar | `CombatHealth`, `CombatMaxHealth` | `HudModel.health`, `HudController` (bar and text) | Matches. Replaces the Roblox health bar (already hidden by `HudController`) |
| 3 | Ability list: key (1, 2, 3, G), icon, name, ring | names: `AbilitiesConfig.defs[id].displayName`; ready time: `CombatAbility<slot>ReadyAt` | names only | Ring rules in section 3. Icons do not exist (section 5) |
| 4 | Cooldown text inside the ring (`7.4s`, `3.1s`) | `ReadyAt - now` | none | One decimal under 10 s, whole seconds above. Crimson Rush (8 s) and Infernal Roar (11 s) values in the mockup are plausible |
| 5 | Awakening slot `G` with a ready ring | `CombatAwakeningMeter` = `meterMax` (100) | none | Ready means a full meter, not a cooldown. While Awakened: section 4 |
| 6 | Awakening bar, bottom centre, "Awakening 65%" | `CombatAwakeningMeter` / `AwakeningConfig.meterMax` | none | The meter is published in steps of 10 (`publicStep`) to everyone, the owner included, so 65% cannot appear today: see Q2 |
| 7 | Status chip "Burning 4.8s" with a draining bar | `CombatStatusBurningUntil` | none | Burning lasts 3 s (`Config/Statuses`), so 4.8 s cannot appear; the bar drains over 3 s. One chip per active status, newest at the bottom |
| 8 | Centre reticle | none (camera) | none | Implies an over-the-shoulder or shift-lock camera. The camera has one owner (Developer 1, `Feedback/CameraFeel`); see Q3 |
| 9 | Fire on hands and forearms | Developer 1's imbuement (`Feedback/Imbue`), not the HUD | yes (temporary particles) | Not a HUD element; the mockup matches the Phase 2.5 rest glow and Awakened look |
| 10 | Roblox buttons top left (Roblox menu, menu, chat) | Roblox CoreGui | n/a | Keep clear: lay the HUD out inside the safe area (`ScreenGui.ScreenInsets = CoreUISafeInsets`) |
| 11 | Phone: Block (shield), Dash (double chevron), Jump (arrow) buttons | `Config/Input` actions `Block`, `Dash`; Jump is Roblox's | none | Each button sends exactly one action (PHASE2_TECHNICAL_NOTES section 5). Rings on Block and Dash: `CombatBlockReadyAt`, `CombatDashReadyAt` |
| 12 | Tablet and phone: thumbstick bottom left | Roblox's touch thumbstick | n/a | Keep Roblox's; do not draw a second one |

## 2. Missing from the mockup (the game needs them)

1. **Energy bar.** Elemental Energy (D-023) is not shown on any device, and abilities cost it (Fist 15, Rush 20,
   Roar 30, of 100). Suggest a thin bar directly above the Awakening bar, with the value from
   `Energy.predict(EnergyConfig, CombatEnergy, CombatEnergyAt, CombatChargeGainAt, now)` (`src/shared/Energy.luau`),
   so it rises smoothly while charging without a message per frame. Ability rings dim when energy is below the
   ability's cost (`Config/Energy` `costs`).
2. **Charge (R).** No control on tablet or phone, no hint on desktop. Touch needs a hold button (press starts,
   release ends: the same `ChargeStart` and `ChargeEnd` the keyboard sends). The `Charging` state needs a visible
   cue (today a placeholder label in `HudModel`).
3. **Light attack on touch.** The phone and tablet show no attack button. Tap-to-attack or an attack button is
   required; `LightAttack` is the most pressed action, so it needs the biggest button by the right thumb.
4. **Ability 3 on the phone.** The phone shows slots 1, 2 and G only, and slot 1 carries Infernal Roar's icon and
   3.1 s. The phone needs 1, 2, 3 and G, each with its own icon.
5. **Tablet controls.** The tablet shows abilities only: Block, Dash, Charge, Light attack and Jump are missing.
   Use the phone's arrangement, scaled.
6. **Combat state.** Stunned, Blocking and Charging have no indicator. Today `HudController` prints the state as
   text under the health bar; a small icon chip next to the status chips is enough.
7. **Awakened state.** No mockup shows it. See section 4.
8. **Defeat.** No mockup shows it. Suggest: dim the ability list and bars while `CombatState == "Dead"`.

## 3. Ring and slot rules

| Slot state | Condition | Look (suggested) |
|---|---|---|
| Ready | `ReadyAt` absent or in the past, and energy ≥ cost | Full bright ring (the mockup's orange circle) |
| Cooling | `ReadyAt` in the future | Ring fills clockwise over the cooldown; seconds in the centre |
| Too little energy | Ready, but energy < cost | Ring dimmed, cost shown small (for example `30`) |
| Locked | `CombatState` is `Stunned`, `Dead`, `Casting` or `Charging` | Slot dimmed, no countdown change |
| Awakening `G` | meter < 100 | Ring shows the meter fraction; no seconds |
| Awakening `G` | meter = 100 | Full ring, pulsing once when it fills |

The cooldown length for the fill comes from `AbilitiesConfig.defs[id].cooldownSeconds`. `ReadyAt` is absent
before the first cast of a life: that is Ready.

## 4. While Awakened (20 s)

- `CombatAwakeningUntil` in the future means Awakened.
- The Awakening bar becomes a countdown of the remaining time (`until - now` of `durationSeconds`, 20 s).
- Ability names switch to the Awakened forms: Breaker Fist, Rebound Rush, Hook Roar
  (`AbilitiesConfig.awakened[id].displayName`). Icons switch too (section 5). Costs stay the same.
- The style badge can glow; nothing else needs to change.

## 5. Art the mockup needs (Developer 2)

| Asset | Count | Keyed by |
|---|---|---|
| Ability icons | 3 base + 3 Awakened | ability id (`IgnitionFist`, `CrimsonRush`, `InfernalRoar`) + Awakened flag |
| Awakening icon | 1 | `Awaken` |
| Status icon | 1 now (Burning) | status name |
| Style badge icon | 1 | style id |
| Heart, energy icons | 2 | — |
| Touch buttons: attack, block, dash, charge | 4 | action name |

No icon exists yet. Ids enter `Config` only after a human uploads the image and reports the id.

## 6. Layout per device (read from the mockup, as fractions of the safe area)

| Element | Desktop 16:9 | Tablet 4:3 | Phone 19.5:9 |
|---|---|---|---|
| Badge + health | top right, about 45% wide together | top right, about 40% | top right, about 40% |
| Ability list | right edge, vertical list with names, from about 20% to 55% height | right edge, vertical round buttons, no names | round buttons in a row above the right thumb |
| Awakening bar (+ energy bar) | bottom centre, about 27% wide | bottom centre, about 35% | bottom centre, about 30% |
| Status chips | bottom right | bottom right | bottom right, left of Jump |
| Block, Dash, Jump | keys, no buttons | missing (section 2.5) | right edge, stacked |
| Thumbstick | none | bottom left (Roblox) | bottom left (Roblox) |

Touch buttons at least 44 px tall at 1x. These positions are the defaults for the per-device layout profiles in
PHASE2_TECHNICAL_NOTES section 5 (Desktop, Tablet, Phone), which players may later move.

## 7. Questions for the project lead and Developer 2

- **Q1.** What does "Fire · Elemental" mean: the element and a style category (Elemental styles vs weapon
  styles)? If so, the category belongs in the style profile.
- **Q2.** The owner sees the Awakening meter only in steps of 10. Accept 10% steps, or build the owner-only exact
  meter (a Contract change, PHASE2_TECHNICAL_NOTES section 4)?
- **Q3.** The centre reticle implies an over-the-shoulder or shift-lock camera. Is that the intended camera, and
  does aiming use it (today abilities aim along the character's facing)?
- **Q4.** Burning reads 4.8 s in the mockup and lasts 3 s in the game: is the mockup illustrative, or should
  Burning last longer (a balance change, out of HUD scope)?
