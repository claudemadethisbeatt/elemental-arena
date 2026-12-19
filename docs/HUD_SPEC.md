# Combat HUD Specification (`D2-05` / `WP-C` / `T1.8`)

> **Status:** **Provisional** design and data-binding specification awaiting review by both human developers (`docs/DECISIONS.md`).
> **Package state:** **READY** (layout, non-color accessibility design, contract audit, and Studio `StarterGui` mock-up instructions complete); Luau client code wiring under `src/client/` is **BLOCKED** until:
> 1. Pull request #5 (`go/combat-core`, `T1.1`) merges to `main` and passes Studio test `S7`.
> 2. Both human developers confirm `Q-06` (`src/client/Hud/` ownership).
> 3. Developer 1 reviews the proposed presentation contracts in Section 5 (`CombatElement`, ability cooldown `readyAt`, and `CombatFeedback`).

Annotated HUD wireframe, non-color accessibility matrix, and mobile touch inset:
[`../art/concepts/combat-hud-wireframe.svg`](../art/concepts/combat-hud-wireframe.svg)

---

## 1. Authority & Scope Rules (`docs/ARCHITECTURE.md` §4, §12 & `D-004`)

1. **Read-only presentation:** The HUD displays server-published state only. It never computes damage, never tracks authoritative health or cooldown timers independently of server timestamps, and never fires gameplay remotes (`ActionRequest` belongs exclusively to the input layer).
2. **One HUD owner:** A single `ScreenGui` (`CombatHud`, `ResetOnSpawn = false`, `IgnoreGuiInset = false`, `ZIndexBehavior = Enum.ZIndexBehavior.Sibling`) owns all combat interface elements. Once wired to `CombatHealth`, the client disables Roblox's stock top-right `Humanoid` health bar (`StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)`) because `Humanoid.Health` is not the combat health of record (`docs/INTEGRATION_CONTRACTS.md` §2).
3. **Phase 1 exclusions (`D-004`):** No XP bar, level badge, currency counter, shop, inventory, match scoreboard, or settings modal.
4. **Readable without color alone (`docs/ART_DIRECTION.md`):** Every component pairs color with **text, numeric readouts, geometric shapes, divider ticks, and border styles** so a player viewing the screen in pure grayscale reads `100%` of the information accurately.

---

## 2. Component Specifications (Provisional)

### 2.1 Health Bar

- **Visual elements:**
  - Exact numeric readout top-right of the bar (`"84 / 100"`, `RobotoMono` / bold monospace so digits never jitter horizontally during rapid hits).
  - Primary fill bar (`#10B981` emerald above `25%`, `#D7263D` crimson at or below `25%`) + `0.35 s` trailing damage ghost bar (`#FBBF24` amber) showing recent health lost on a combo or ability hit.
  - Three fixed vertical notch dividers at **`25%`, `50%`, and `75%`**.
- **Non-color low-health cue (`≤ 25%` of `CombatMaxHealth`):**
  - Adds a diagonal stripe hatch overlay inside the fill, prefixes the label with **`[!] LOW HP`**, and switches the bar frame to a double high-contrast `#F8FAFC` border.
- **Respawn lifecycle:** Rebinds cleanly on `LocalPlayer.CharacterAdded` via `character:GetAttributeChangedSignal("CombatHealth")` and `character:GetAttributeChangedSignal("CombatMaxHealth")`, disconnecting previous character connections on `CharacterRemoving`.

### 2.2 Current Element Identification Badge

- **Visual elements:** `68 × 72 px` left-anchored emblem displaying:
  1. **Distinct geometric silhouette icon:**
     - **Fire:** Sharp 3-point jagged upward flame polygon.
     - **Water:** Smooth circular crest enclosing a curved wave arc.
  2. **Explicit uppercase text label:** `FIRE` or `WATER` (`Elements[id].displayName` from `Shared/Config/Elements`).
  3. **Palette accent border:** `Elements[id].palette[1]` (`#FF6A1A` for Fire, `#1E6FD9` for Water).
- **Fallback before `Q-03` / `CombatElement` exists:** Renders a neutral slate `[?] ELEMENT` placeholder badge without inventing an element assignment.

### 2.3 Four Ability Slots & Cooldown Indicators

- **Slot count:** 4 horizontal slots (`70 × 38 px` each, `7 px` gap) matching the 4-entry `Elements[id].kit.abilities` array (`Ember Burst`, `Flame Rush`, `Blazing Arc`, `Inferno Field` for Fire; `Tidal Pulse`, `Current Shift`, `Whirlpool`, `Rising Tide` for Water).
- **Input prompt badge:** Top-left `15 × 13 px` keycap read dynamically from the shared input configuration (`Shared/Config/Input`), never hardcoded key names in HUD code. Hidden automatically when touch controls are active.
- **Four distinct non-color slot states:**
  1. **Ready:** Solid bright `#F8FAFC` outer frame + `4 px` top accent bar + full-contrast ability glyph/title.
  2. **Casting (`CombatState == "Casting"` on active slot):** Double inner frame ring + `"CAST"` tag.
  3. **On Cooldown:** Top-to-bottom dark vertical wipe (`#070A0F` at `0.82` alpha, height proportional to remaining fraction `(readyAt - now) / duration`) + centered bold numeric timer (`"3.4s"` with 1 decimal below `10 s`; integer `"12s"` at `≥ 10 s`). Driven locally from a single server-sent `readyAt` timestamp (`workspace:GetServerTimeNow()`) so zero per-frame network packets are needed.
  4. **Unimplemented Phase 1 Slots (Slots 2–4):** Dashed `#334155` border + dimmed `"LOCKED"` label so testers immediately know Phase 1 intentionally ships Ability 1 only (`T1.6`).

### 2.4 Action & Combat Feedback Strip

- Positioned `8 px` above the HUD cluster (`Y` well below character feet at default camera pitch so it never blocks central combat sightlines):
  1. **Local State Pill (Left):** Driven by `CombatState` character attribute. Hidden during `Idle` / `Recovering` to avoid visual noise; appears with a distinct geometric icon + uppercase word during constrained states:
     - `[HEX] BLOCKING`
     - `[BOLT] STUNNED`
     - `[DIAMOND] CASTING`
     - `[CHEVRON] DASHING`
     - `[X] DEFEATED` (`Dead`)
  2. **Transient Event Callout (Right, `0.80 s` hold + fade):** Driven by the proposed server-to-client presentation event (`CombatFeedback` / reaction trigger):
     - `[STAR] HIT`
     - `[HEX] BLOCKED`
     - `[SPLIT-HEX] GUARD BREAK!`
     - `[DUAL-RING] STEAM ZONE`

### 2.5 Future Ultimate Indicator Placeholder

- `74 × 72 px` right-anchored module mirroring the Element Badge for visual balance.
- Displays a dashed `#475569` diamond frame, a center padlock icon, `"ULTIMATE"`, and `"PHASE 2+"` sub-label. Displays zero fake percentage or charge bar in Phase 1.

---

## 3. Desktop & Mobile Layout Rules (Provisional)

### 3.1 Desktop & Gamepad (`1920 × 1080` Reference, Scales `1280 × 720` to `2560 × 1440`)

- **Anchor & Position:** Bottom-center (`AnchorPoint = Vector2.new(0.5, 1)`, `Position = UDim2.new(0.5, 0, 1, -24)`), base size `480 × 88 px` (+ `28 px` feedback strip directly above = `116 px` total height).
- **Scaling:** `UIScale` clamped cleanly (`Scale = math.clamp(viewportSize.Y / 1080, 0.78, 1.25)`) so text never shrinks below `10 px` on `720p` laptops or balloons over the arena on `1440p`/`4K` monitors.
- **Gamepad note:** Replaces keyboard keycaps (`1`, `F`, `Q`) with semantic controller button glyphs (`ButtonX`, `ButtonR1`, etc.) mapped from `Shared/Config/Input` whenever `UserInputService:GetLastInputType()` is a `Gamepad`.

### 3.2 Mobile / Touch Layout Adaptation Note

When `UserInputService.TouchEnabled` is true and no keyboard is active:
1. **Clear Roblox `TouchGui` zones:** Bottom-left quadrant (`220 × 220 px`) is reserved strictly for the virtual movement thumbstick; bottom-right corner is reserved for the jump button and thumb-arc combat buttons (`LightAttack`, `Block`, `Dash`, `Ability 1`).
2. **Relocate status cluster:** The **Element Badge + Health Bar** moves to **top-left** (`AnchorPoint = (0, 0)`, offset below `GuiService:GetGuiInset()` + `12 px` margin) so thumbs never cover health during combat.
3. **Touch target sizing:** Active action/ability buttons around the bottom-right thumb arc use circular/rounded targets **`≥ 52 × 52 dp` (`56 px` recommended)** with `≥ 10 px` separation; locked Phase 1 slots (2–4) collapse into small non-interactive indicator dots so they do not crowd the thumb arc.

---

## 4. Exact Data-Source Contract Matrix (`docs/INTEGRATION_CONTRACTS.md`)

Every HUD datum maps to an explicit entry in `docs/INTEGRATION_CONTRACTS.md`. **No undeclared data source is assumed to exist.**

| HUD Component / Field | Exact Source | Contract Status (`INTEGRATION_CONTRACTS.md`) | Signal / Update Mechanism | Phase 1 Mock / Fallback Until Merged |
|---|---|---|---|---|
| **Element names, kit slot names, palettes** | `ReplicatedStorage.Shared.Config.Elements` | **Implemented, on `main`** | Static frozen table (`require` once at startup) | Ready today |
| **Combat state enum validation** | `ReplicatedStorage.Shared.CombatState` | **Implemented, on `main`** | Static frozen table (`CombatState.isState`) | Ready today |
| **Current & max health (`HP`)** | Character attributes `CombatHealth` (`number`), `CombatMaxHealth` (`number`) | **Implemented, unmerged** (`PR #5`, `go/combat-core`; Studio `S7` not run) | `CharacterAdded` + `GetAttributeChangedSignal` ( zero per-frame polling ) | Show `"-- / --"` neutral bar if attribute is `nil` |
| **Action state pill (`BLOCKING`, `STUNNED`, etc.)** | Character attribute `CombatState` (`string`) | **Implemented, unmerged** (`PR #5`, `go/combat-core`; Studio `S7` not run) | `GetAttributeChangedSignal("CombatState")` | Hide state pill if attribute is `nil` |
| **Slot / action input prompt labels** | `ReplicatedStorage.Shared.Config.Input` | **Implemented, unmerged** (`PR #7`, `go/input-system`; Studio `S8` not run) | Static frozen table + `UserInputService.LastInputTypeChanged` | Blank keycap badge until `PR #7` merges |
| **Active player element (`Fire` \| `Water`)** | Character (or `Player`) attribute `CombatElement` (`"Fire" \| "Water"`) | **Proposed** (depends on `Q-03` element selection) | `GetAttributeChangedSignal("CombatElement")` | Render neutral `[?] ELEMENT` badge |
| **Ability slot cooldown (`readyAt`, `duration`)** | Character attribute `Ability1ReadyAt` (`number` server time) or `AbilityCooldownChanged` remote | **Proposed** (needed for `T1.6` & `T1.8`) | Attribute signal + client `RunService.Heartbeat` **only while a cooldown is actively counting down** (`ARCHITECTURE.md` §13) | Render Slot 1 in neutral `READY` preview state |
| **Hit / Block / Guard Break / Steam callout** | Server-to-client `CombatFeedback` / `ReactionHappened` `RemoteEvent` in `Net/Contract` | **Proposed** (`INTEGRATION_CONTRACTS.md` §3) | `OnClientEvent` listener | State pill still shows `BLOCKING`/`STUNNED`; transient hit callout omitted until remote exists |

---

## 5. Formal Interface Change Request Proposal (`docs/TEAM_WORKFLOW.md` §5)

For Developer 1's review prior to `T1.6` / `T1.8` runtime wiring (no shared files modified on this branch):

1. **What is needed & which package needs it:** `D2-05` (`T1.8` Combat HUD, and shared by `D2-04` VFX) needs server-published active element identity, ability cooldown timestamps, and hit/block/reaction feedback.
2. **Exact proposed names and types:**
   - Character attribute `CombatElement: "Fire" | "Water"` (set by `Server/Combat` when a fighter spawns once `Q-03` is decided).
   - Character attributes `Ability1ReadyAt: number` and `Ability1Cooldown: number` using `workspace:GetServerTimeNow()` epoch seconds (avoids creating a dedicated cooldown remote for a single Phase 1 ability while preventing per-frame network traffic).
   - Server-to-client `RemoteEvent` `CombatFeedback` in `src/shared/Net/Contract.luau`: payload `{ kind: "hit" | "blocked" | "guardBreak" | "steam", targetUserId: number?, position: Vector3 }`.
3. **Why existing interfaces do not cover it:** `CombatHealth` decreases on both a clean hit and a chip-damage block, so health deltas alone cannot distinguish `HIT` from `BLOCKED`, and neither `CombatElement` nor ability cooldown state exists on `go/combat-core` yet.
4. **Compatibility impact:** Purely additive attributes and a new server-to-client remote; breaks zero existing unit tests or `ActionRequest` validators.
5. **Interim fallback:** `D2-05` stays as this specification plus an isolated Studio `StarterGui` mock-up (Section 6) with graceful `nil`-attribute fallbacks.

---

## 6. Isolated Studio `StarterGui` Mock-Up Instructions (For Human Testing)

`StarterGui` is Studio-owned (`default.project.json` never touches it). To inspect the desktop HUD layout at `1920 × 1080` and `1280 × 720` in your local Studio place (`Option A`, outside Git) without adding any script to `src/`:

1. Open your local Studio place (`dev2-confluence.rbxl`) in **Edit** mode.
2. Paste and run the snippet below in **View > Command Bar** to generate a static, script-free visual `StarterGui.CombatHudMockup` preview:

```lua
local StarterGui = game:GetService("StarterGui")
local old = StarterGui:FindFirstChild("CombatHudMockup")
if old then
	old:Destroy()
end

local gui = Instance.new("ScreenGui")
gui.Name = "CombatHudMockup"
gui.ResetOnSpawn = false
gui.Parent = StarterGui

local cluster = Instance.new("Frame")
cluster.Name = "HudCluster"
cluster.AnchorPoint = Vector2.new(0.5, 1)
cluster.Position = UDim2.new(0.5, 0, 1, -24)
cluster.Size = UDim2.fromOffset(480, 88)
cluster.BackgroundColor3 = Color3.fromHex("#0F141D")
cluster.BackgroundTransparency = 0.12
cluster.Parent = gui
Instance.new("UICorner", cluster).CornerRadius = UDim.new(0, 8)
local stroke = Instance.new("UIStroke", cluster)
stroke.Color = Color3.fromHex("#334155")
stroke.Thickness = 1.5

local badge = Instance.new("TextLabel")
badge.Name = "ElementBadge"
badge.Position = UDim2.fromOffset(8, 8)
badge.Size = UDim2.fromOffset(68, 72)
badge.BackgroundColor3 = Color3.fromHex("#241615")
badge.TextColor3 = Color3.fromHex("#F8FAFC")
badge.Font = Enum.Font.RobotoMono
badge.TextSize = 14
badge.Text = "▲\nFIRE"
badge.Parent = cluster
Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 6)
local bStroke = Instance.new("UIStroke", badge)
bStroke.Color = Color3.fromHex("#FF6A1A")
bStroke.Thickness = 2

local hpText = Instance.new("TextLabel")
hpText.Name = "HealthReadout"
hpText.Position = UDim2.fromOffset(86, 6)
hpText.Size = UDim2.fromOffset(302, 16)
hpText.BackgroundTransparency = 1
hpText.TextColor3 = Color3.fromHex("#F8FAFC")
hpText.Font = Enum.Font.RobotoMono
hpText.TextSize = 13
hpText.TextXAlignment = Enum.TextXAlignment.Right
hpText.Text = "HP  84 / 100"
hpText.Parent = cluster

local hpBg = Instance.new("Frame")
hpBg.Name = "HealthBarBg"
hpBg.Position = UDim2.fromOffset(86, 24)
hpBg.Size = UDim2.fromOffset(302, 14)
hpBg.BackgroundColor3 = Color3.fromHex("#1E293B")
hpBg.Parent = cluster
Instance.new("UICorner", hpBg).CornerRadius = UDim.new(0, 3)

local hpFill = Instance.new("Frame")
hpFill.Name = "HealthFill"
hpFill.Size = UDim2.new(0.84, 0, 1, 0)
hpFill.BackgroundColor3 = Color3.fromHex("#10B981")
hpFill.BorderSizePixel = 0
hpFill.Parent = hpBg
Instance.new("UICorner", hpFill).CornerRadius = UDim.new(0, 3)

for i = 1, 4 do
	local slot = Instance.new("TextLabel")
	slot.Name = "AbilitySlot" .. i
	slot.Position = UDim2.fromOffset(86 + (i - 1) * 77, 44)
	slot.Size = UDim2.fromOffset(70, 36)
	slot.BackgroundColor3 = if i == 1 then Color3.fromHex("#1E2430") else Color3.fromHex("#151922")
	slot.TextColor3 = if i == 1 then Color3.fromHex("#F8FAFC") else Color3.fromHex("#64748B")
	slot.Font = Enum.Font.RobotoMono
	slot.TextSize = 12
	slot.Text = if i == 1 then "[1] 3.4s" else "[" .. i .. "] LOCK"
	slot.Parent = cluster
	Instance.new("UICorner", slot).CornerRadius = UDim.new(0, 5)
	local sStroke = Instance.new("UIStroke", slot)
	sStroke.Color = if i == 1 then Color3.fromHex("#94A3B8") else Color3.fromHex("#334155")
end

local ult = Instance.new("TextLabel")
ult.Name = "UltimatePlaceholder"
ult.Position = UDim2.fromOffset(398, 8)
ult.Size = UDim2.fromOffset(74, 72)
ult.BackgroundColor3 = Color3.fromHex("#141821")
ult.TextColor3 = Color3.fromHex("#64748B")
ult.Font = Enum.Font.RobotoMono
ult.TextSize = 10
ult.Text = "ULTIMATE\nLOCKED\n(P2+)"
ult.Parent = cluster
Instance.new("UICorner", ult).CornerRadius = UDim.new(0, 6)
Instance.new("UIStroke", ult).Color = Color3.fromHex("#475569")

print("[HUD Mockup] Created StarterGui.CombatHudMockup (static visual layout only).")
```

3. Use Studio's **Test > Device Emulator** (`HD 1080` `1920×1080` and `Laptop` `1366×768`) to verify legibility and central combat sightline clearance, capture a screenshot for the PR, and remove `StarterGui.CombatHudMockup` when finished.
