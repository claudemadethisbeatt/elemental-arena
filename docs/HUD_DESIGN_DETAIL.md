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

## 2. Missing from the mockup: proposed fills

Each fill below is a **Proposed** default for Developer 2 to accept, change or replace. Sizes are at 1x on a
1080p-tall reference (the HUD's existing `UIScale` handles other sizes).

### 2.1 Energy bar (all devices)

Elemental Energy (D-023) is not shown, and abilities cost it (Fist 15, Rush 20, Roar 30, of 100).

- **Where:** directly above the Awakening bar, same width, half its height (about 8 px). Shares the Awakening
  bar's slanted frame so the two read as one block: Energy on top, Awakening under it.
- **Value:** `Energy.predict(EnergyConfig, CombatEnergy, CombatEnergyAt, CombatChargeGainAt, now)` each frame
  (`src/shared/Energy.luau`). The server writes only on spends, rewards and charge start or end; the prediction
  covers passive regeneration (2 per second) and charging (15 per second after 0.35 s), so no message per frame.
- **Look:** a bright amber fill, distinct from the Awakening bar's orange-to-yellow gradient. Tick marks at 15,
  20 and 30 so a player sees "enough for Roar" without reading numbers. Text `Energy 47` at the left end, whole
  numbers.
- **Spend feedback:** when the value drops by a spend, the lost part flashes white and shrinks over 0.25 s.
- **Not enough:** when an ability is pressed without enough energy the server refuses it; flash the bar red once
  (0.2 s). Today the client gets no refusal message, so this needs either a client-side check before sending
  (the predicted value against `Energy.costOf(EnergyConfig, abilityId)` from `src/shared/Energy.luau`) or
  nothing; recommended: the client-side check, which is presentation only (the server still decides).

### 2.2 Charge (R)

- **Desktop:** no button. A small `R` key hint at the left end of the Energy bar, shown only while energy is below
  `max`.
- **Touch:** a hold button, 64 px, left of the ability cluster (phone) or under the ability column (tablet), icon
  a rising flame. Press sends `Charge` press, release sends `Charge` release: the same phases the keyboard sends
  through `InputMap`, so nothing new on the server.
- **While `CombatState == "Charging"`:** the Charge button (or the `R` hint) glows; the Energy bar's fill
  brightens and gets a moving shimmer once energy starts coming in (`CombatChargeGainAt` in the past). The first
  0.35 s shows the glow without the shimmer, which matches the startup when nothing is gained.
- **Full:** at 100 the shimmer stops and the bar pulses once. The server ends the charge itself (`ChargeEnd`
  reason `Full`); the button's glow follows `CombatState`, not the finger.

### 2.3 Light attack on touch

- A 96 px round button by the right thumb (bottom right, left of Jump on the phone; same place on the tablet),
  icon a fist. Each press sends one `LightAttack`; holding does not repeat (no auto-attack, so the server's
  buffer and rate limit stay the only gate).
- Tap-anywhere-to-attack is not recommended: it conflicts with Roblox's drag-to-turn camera on touch.
- A small combo pip row (4 dots) above the button, lit as each stage lands, is optional; the data would need the
  combo stage, which is not published today.

### 2.4 Phone cluster (19.5:9)

Right thumb arc, bottom right, from the edge inwards:

| Control | Size | Position |
|---|---|---|
| Jump (Roblox's) | Roblox default | bottom right corner |
| Light attack | 96 px | left of Jump |
| Ability 1, 2, 3 | 56 px each | an arc above Light attack, left to right |
| Awakening G | 64 px | top of the arc, right end |
| Dash | 56 px | right edge, above Jump |
| Block | 56 px | right edge, above Dash (hold: press starts, release ends) |
| Charge | 64 px | left end of the arc |

Abilities 1, 2 and 3 each keep their own icon and cooldown (the mockup's phone shows Roar's icon on slot 1). Names
are hidden on touch; the key label (1, 2, 3, G) stays in the corner of each button.

### 2.5 Tablet cluster (4:3)

Same controls and order as the phone, 1.15x larger, with the ability column kept on the right edge as in the
mockup (1, 2, 3, G stacked) and Light attack, Dash, Block, Charge and Jump added below and left of it.

### 2.6 Combat state chip

- **Where:** in the bottom-right chip stack, above the status chips.
- **Shown only for** `Stunned`, `Blocking`, `Charging` and `Casting`; hidden in every other state (Idle,
  Attacking, Recovering, Dodging and Dashing are visible from the character's own motion).
- **Content:** the state's icon and label from `HudModel.state` (Developer 2 replaces the ASCII placeholders).
  `Stunned` is the only one with a colour of alarm (red outline); the others use the panel colour.

### 2.7 Awakened state

See section 4. In short: the Awakening bar turns into a 20 s countdown, ability names and icons switch to the
Awakened forms, the `G` button shows the remaining time.

### 2.8 Defeat and respawn

- While `CombatState == "Dead"`: the ability list, Energy and Awakening bars dim to 40%; health shows `0 / 100`;
  a centred `Defeated` label (no timer: respawn time is Roblox's, not published).
- On the next character the HUD rebinds (already how `HudController` works) and everything returns to full
  opacity. Energy and cooldowns start fresh with the new life (server rules).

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
  styles)? If so, the category belongs in the style profile. *Recommended until answered:* show
  `Fire` only, with the style's display name above it.
- **Q2.** The owner sees the Awakening meter only in steps of 10. Accept 10% steps, or build the owner-only exact
  meter (a Contract change, PHASE2_TECHNICAL_NOTES section 4)? *Recommended until answered:* show the 10% steps
  (`Awakening 60%`); the bar fills in visible steps, which also reads as "charging up".
- **Q3.** The centre reticle implies an over-the-shoulder or shift-lock camera. Is that the intended camera, and
  does aiming use it (today abilities aim along the character's facing)? *Recommended until answered:* leave the
  reticle out; Roblox's own shift-lock cursor appears when a player turns shift lock on.
- **Q4.** Burning reads 4.8 s in the mockup and lasts 3 s in the game: is the mockup illustrative, or should
  Burning last longer (a balance change, out of HUD scope)? *Recommended until answered:* treat it as
  illustrative; the chip shows whatever time remains.
