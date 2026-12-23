# Combat HUD Specification (`D2-05` / `WP-C` / `T1.8`)

> **History.** The HUD that exists is described in [ARCHITECTURE.md](ARCHITECTURE.md) section 12 (D-029). The modules named below were replaced.

> **Status:** **Provisional** design, accessibility, and contract specification (Revision 2) awaiting review by both human developers (`docs/DECISIONS.md`).
> **Two-Stage Readiness Split (`docs/INTEGRATION_CONTRACTS.md` §1 vs §3):**
> - **Stage 1A — Health & 9-State HUD (`READY` for code once `Q-06` is confirmed):** `CombatState`, `CombatHealth`, and `CombatMaxHealth` are **`Implemented, on main`** (`PR #5` merged as `e8a8b59`; Studio `S7` passed 2026-12-19) and depend on **nothing unmerged** other than `Q-06` confirming Developer 2's ownership of `src/client/Hud/`.
> - **Stage 1B — Element, Ability Cooldowns & Combat Feedback (`BLOCKED` on upstream dependencies):** Depends on `T1.0` (which Phase 1 ability is chosen is still open in `docs/GAME_DESIGN.md`; `"Slot 1 / Ember Burst / Tidal Pulse"` below is a provisional example), `T1.6`, `T1.7`, `Q-02`, `Q-03`, and Developer 1's review of the proposed contracts in Section 5.

Synchronized HUD wireframe and accessibility callouts:
[`../art/concepts/combat-hud-wireframe.svg`](../art/concepts/combat-hud-wireframe.svg)

---

## 1. Authority, Lifecycle & Accessibility Rules (`docs/ARCHITECTURE.md` §4, §12)

1. **Read-only presentation:** The HUD never computes damage, never invents authoritative health or cooldown state, and never sends `ActionRequest`.
2. **Immediate initialization & leak-free teardown:**
   - On startup, bind `LocalPlayer.CharacterAdded` **and** immediately inspect `LocalPlayer.Character` if already spawned, reading `character:GetAttribute(...)` synchronously before attaching `GetAttributeChangedSignal` listeners.
   - Store all character connections, active `Tween`s, and the conditional cooldown `RunService.Heartbeat` connection in one per-character scope that disconnects and cancels everything on `LocalPlayer.CharacterRemoving` and `character.AncestryChanged`.
   - Hide Roblox's stock `CoreGuiType.Health` (`StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)`) once `HudController` ships, because `Humanoid.Health` does not follow `CombatHealth` (`D-019`).
3. **Typography, contrast & grayscale test objective:**
   - **Minimum rendered font size `>= 11 px`:** Base text sizes are `>= 13 px` (`14–15 px` primary counters), paired with `UIScale` clamped to **`[0.85, 1.25]`** (`13 × 0.85 = 11.05 px` at `720p`).
   - **WCAG AA contrast (`>= 4.5:1`):** Primary text `#F8FAFC` (`15.8:1`), secondary `#CBD5E1` (`11.2:1`), and muted/locked labels `#94A3B8` (`6.4:1` against `#0F141D` / `#141821`). Text `UIStroke`s always set `ApplyStrokeMode = Enum.ApplyStrokeMode.Border`.
   - **Test objective (not an unverified guarantee):** Every HUD state must be verified in Studio at `1920×1080` and `1366×768` using a `0%`-saturation grayscale screenshot check.

---

## 2. Canonical Reference Dimensions & Component Rules (Provisional)

- **Bottom-center desktop footprint (`1920 × 1080` reference (`1.0` `UIScale`)):**
  - `HudCluster`: **`500 × 92 px`** (`AnchorPoint = (0.5, 1.0)`, `Position = UDim2.new(0.5, 0, 1, -24)`).
  - `FeedbackStrip`: **`28 px`** tall, **`8 px`** gap above `HudCluster` -> **`128 px` total bottom height**, leaving `> 75%` of the central combat viewport completely clear.

### 2.1 Health Bar (`Implemented, on main` — `CombatHealth`, `CombatMaxHealth`)

- **Sanitization & clamping:** Ignore `nil`, non-numbers, `NaN` (`v ~= v`), `±math.huge`, or `maxHealth <= 0` (render `"HP  -- / --"` with `0` fill if invalid). Otherwise compute `clampedHealth = math.clamp(health, 0, maxHealth)` and `fillFraction = math.clamp(clampedHealth / maxHealth, 0, 1)`.
- **Non-color cues:** Monospace readout (`"84 / 100"`), `0.35 s` trailing damage delta bar (`#FBBF24`), fixed `25%`, `50%`, and `75%` tick dividers, and at **`<= 25%` HP**: diagonal stripe hatch overlay + **`[!] LOW HP`** text prefix + double `#F8FAFC` border.

### 2.2 Complete Nine-State `CombatState` Mapping (`Implemented, on main`)

Every one of the nine `Shared/CombatState` values has an explicit icon + uppercase text mapping (never color alone):

| `CombatState` | Icon Prefix + Label | Border / Accent | Display Policy |
|---|---|---|---|
| `Idle` | `[•] IDLE` | `#475569` | Quiet baseline pill (or dimmed neutral badge; invalid/unknown string renders `[?] --`) |
| `Attacking` | `[/] ATTACKING` | `#F8FAFC` | Active during melee swing |
| `Recovering` | `[~] RECOVERING` | `#94A3B8` | Post-action recovery window |
| `Blocking` | `[HEX] BLOCKING` | `#38BDF8` | Held directional guard active |
| `Dodging` | `[<>] DODGING` | `#22D3EE` | Unstunnable evade window (future verb) |
| `Dashing` | `[>>] DASHING` | `#CBD5E1` | Bounded directional dash active |
| `Casting` | `[*] CASTING` | `#FFB627` | Elemental ability wind-up active |
| `Stunned` | `[!] STUNNED` | `#F43F5E` | Action-locked hitstun / guard break |
| `Dead` | `[X] DEFEATED` | `#D7263D` | Awaiting respawn |

### 2.3 Element Badge (`Static Data on main`; Active Selection `Proposed`)

- `72 × 76 px` badge showing a distinct geometric silhouette (**Fire:** sharp 3-point flame polygon; **Water:** smooth circle + inner wave curve), uppercase `FIRE` / `WATER` text, and `Elements[id].palette[1]` border (`#FF6A1A` or `#1E6FD9`).
- **Missing-data live fallback:** Displays **`[?] NO ELEMENT`** in neutral `#94A3B8` slate until `CombatElement` exists.

### 2.4 Four Ability Slots (`72 × 40 px` Each, `8 px` Gap) & Safe Fallbacks

- *(Note: Which ability per element ships in Phase 1 is undecided until `T1.0` is confirmed; Slot 1 is used below only as a provisional example.)*
- **Input prompt badge:** Reads bindings from `Shared/Config/Input` (`PR #7` `go/input-system` currently binds **only** `LightAttack`, `Dash`, and `Block`; ability keys `1–4` and gamepad mappings do **not** exist yet and are `Proposed`). **Rule:** If an action has no binding for the active input mode, **hide the keycap badge completely** rather than displaying a guessed key.
- **Live slot states (never default to `READY` without valid server data!):**
  1. **`UNAVAILABLE` (`"N/A  --"`, dashed `#64748B` border):** Mandatory live fallback whenever `CombatElement` or the slot's cooldown attributes (`Ability<N>ReadyAt`, `Ability<N>Duration`) are `nil` / unimplemented, and for unbuilt Phase 1 slots (`LOCKED`). **Never show `READY` when data is absent** (`READY` appears in static mock-ups only when demonstrating the ready visual).
  2. **`READY`:** Shown **only** when valid server slot attributes exist (`duration > 0`, finite `readyAt`) and `readyAt <= workspace:GetServerTimeNow()`. Solid `#F8FAFC` border + `4 px` top bar.
  3. **`CASTING`:** Double inner border + `"CAST"` while `CombatState == "Casting"` on the active slot.
  4. **`ON COOLDOWN`:** Dark vertical wipe (`#070A0F` at **`0.80` opacity** / `BackgroundTransparency = 0.20`) with height `fraction = math.clamp((readyAt - nowServer) / duration, 0, 1)` + bold decimal countdown (`"3.4s"` below `10 s`, `"12s"` at `>= 10 s`). `Heartbeat` disconnects automatically the instant all slots reach `0`.

### 2.5 Transient Combat Feedback Callout & Ultimate Placeholder

- **Recipient & priority rules for transient callouts (`0.80 s` single bounded pill, zero queue):**
  - `hit`, `blocked`, and `guardBreak` display **only** when the local player is the `attackerUserId` or `targetUserId` (ignoring unrelated fights across a 12-player arena).
  - `steam` displays **`STEAM NEAR`** only when the local player's character is inside (or within `12` studs of) an active/newly created Steam zone.
  - Overlapping events replace the active callout only if `newPriority >= currentPriority`: `guardBreak (4) > steam (3) > blocked (2) > hit (1)`.
- **Future Ultimate Placeholder (`80 × 76 px`):** Dashed `#64748B` frame with high-contrast `#CBD5E1` `"ULTIMATE"` and `#94A3B8` `"LOCKED"` labels (`0` fake meter math).

---

## 3. Unified UI Coordinate System, Touch & Hybrid Devices

- **Single coordinate system:** All sizes and margins are expressed in **Roblox UI offset pixels scaled by `UIScale` (`[0.85, 1.25]`)** inside a `ScreenGui` with **`IgnoreGuiInset = false`** (Roblox automatically offsets below the topbar, so `GuiService:GetGuiInset()` is **never** added a second time).
- **Dynamic input-mode switching (hybrid touch laptops supported):** Layout mode switches on `UserInputService:GetLastInputType()` / `LastInputTypeChanged` (or `PreferredInput`), **not** `TouchEnabled` alone, so a touchscreen Windows laptop played with keyboard + mouse keeps the bottom-center desktop HUD.
- **Compact landscape touch mode (when last input is `Touch`):**
  - Anchors `ElementBadge + HealthBar` at top-left (`Position = UDim2.fromOffset(12, 12)` inside the already-inset `ScreenGui`).
  - Anchors active touch action buttons (`>= 56 × 56 px` after `UIScale`, `>= 10 px` spacing) relative to bottom-right (`AnchorPoint = (1, 1)`), calibrated against live `PlayerGui.TouchGui` jump/thumbstick positions in Studio Device Emulator. Unimplemented slots remain hidden or collapsed on small screens.

---

## 4. Consistent Data-Source Contract Matrix (`docs/INTEGRATION_CONTRACTS.md`)

Every source uses **Character Model attributes** (or `ReplicatedStorage` modules/remotes) and matches Section 5 word-for-word:

| HUD Datum | Exact Source | Status (`INTEGRATION_CONTRACTS.md`) | Live Fallback When `nil` / Unmerged |
|---|---|---|---|
| **Combat state names (`isState`)** | `ReplicatedStorage.Shared.CombatState` | **Implemented, on `main` (§1)** | Ready now |
| **Element names, kit names, palettes** | `ReplicatedStorage.Shared.Config.Elements` | **Implemented, on `main` (§1)** | Ready now |
| **Health (`CombatHealth`, `CombatMaxHealth`)** | **Character Model** attributes (`T1.1` PR #5 merged; Studio `S7` passed) | **Implemented, on `main` (§1)** | `"HP  -- / --"` if `nil`/non-finite |
| **Action state (`CombatState`)** | **Character Model** attribute (`T1.1` PR #5 merged; Studio `S7` passed) | **Implemented, on `main` (§1)** | `"[?] --"` if `nil`/unknown |
| **`LightAttack`, `Dash`, `Block` bindings** | `ReplicatedStorage.Shared.Config.Input` (`PR #7` `go/input-system`; `S8` not run) | **Implemented, unmerged (§2)** | Hide prompt badge until PR #7 merges |
| **Ability slot keys (`1–4`) & Gamepad bindings** | Proposed extension to `Shared/Config/Input` | **Proposed (awaiting Developer 1)** | Hide slot keycap badge |
| **Active character element** | **Character Model** attribute `CombatElement: "Fire" \| "Water"` | **Proposed (awaiting Developer 1, `Q-03`)** | `"[?] NO ELEMENT"` badge |
| **Slot `<N>` cooldown timestamp & duration** | **Character Model** attributes `Ability1ReadyAt: number`, `Ability1Duration: number` | **Proposed (awaiting Developer 1, `T1.6`)** | **`"N/A  --"` (`UNAVAILABLE`, never `READY`)** |
| **Targeted hit / block / break / Steam feedback** | Server-to-client `RemoteEvent` `CombatFeedback` in `Shared/Net/Contract` | **Proposed (awaiting Developer 1)** | Omit transient callout (state pill still works) |

---

## 5. Cooldown Clock Evaluation & Interface Change Proposal (`docs/TEAM_WORKFLOW.md` §5)

### 5.1 Cooldown Time Reference Audit (`os.clock()` vs `workspace:GetServerTimeNow()`)

In `src/server/Combat.luau` (`line 206` on `main`), `Fighter.start(entry.fighter, spec, os.clock())` stores `fighter.cooldownEnds[key]` in **server `os.clock()` monotonic seconds** (process uptime). A client's `os.clock()` has a completely different machine-boot origin, and `workspace:GetServerTimeNow()` uses synchronized Unix epoch seconds. Publishing raw `fighter.cooldownEnds[key]` to clients would therefore produce **incompatible timestamps**.

| Clock Strategy | How It Works | Pros & Cons | Verdict |
|---|---|---|---|
| **Option A — Server translates `os.clock()` delta to `GetServerTimeNow()` at publish time** | `Fighter` keeps pure `os.clock()` (`0` edits to `Shared/Fighter`!). When `Server/Combat` publishes cooldown attributes, it writes `Ability1ReadyAt = workspace:GetServerTimeNow() + math.max(0, endsAt - os.clock())` and `Ability1Duration = cooldownSeconds`. Client computes `rem = math.max(0, readyAt - workspace:GetServerTimeNow())`. | Drift-free across devices, survives mid-cooldown replication, `0` per-frame packets, keeps `Shared/Fighter` pure. | **Recommended** |
| **Option B — Relative `remainingSeconds` event** | Server sends `{ remaining = 6.0, duration = 6.0 }` once; client adds to client `os.clock()`. | One-way network latency shifts expiry later by `~40–100 ms`; attributes cannot sit statically on the character without staleness. | Backup only |

### 5.2 Formal Interface Change Request (Awaiting Developer 1 — Zero `src/` Edits Here)

1. **Package & need:** `D2-05` Stage 1B (`T1.8` full HUD, after `Q-06` and `T1.0` are decided) needs active element identity, clock-compatible slot cooldowns, ability key prompts, and targeted hit/block/guard-break/Steam notifications.
2. **Proposed additions (all awaiting Developer 1):**
   - **Character Model attributes** published by `Server/Combat`:
     - `CombatElement: "Fire" | "Water"` (`nil` when unassigned).
     - `Ability1ReadyAt: number` (translated via `workspace:GetServerTimeNow() + remaining`) and `Ability1Duration: number` (`> 0`, seconds).
   - **`Shared/Config/Input` additions (after PR #7 merges):** Semantic `Ability1` (`Enum.KeyCode.One`) and optional Gamepad button mappings.
   - **Server-to-client `RemoteEvent` `CombatFeedback`**, declared solely in `src/shared/Net/Contract.luau` and created solely by `src/server/Network.luau`:
     - Payload `{ kind: "hit" | "blocked" | "guardBreak" | "steam", attackerUserId: number, targetUserId: number, position: Vector3 }` (delivered via `FireClient` to involved attacker/defender, or filtered client-side by `attackerUserId` / `targetUserId` and `<= 12` stud proximity for `steam`).
3. **Expected compatibility:** Additive character attributes and a new server-to-client `Contract` entry are expected to preserve existing `ActionRequest` and `Fighter` behavior pending `lune run check` and Studio verification.
4. **Meanwhile:** Stage 1A (`CombatHealth`, `CombatMaxHealth`, `CombatState`) requires **zero** interface changes and can be built as soon as `Q-06` is confirmed.

---

## 6. Standalone Studio `StarterGui` Prototype Builder (Human Verification Required)

Paste into Studio **View > Command Bar** (Edit mode, in your local `Option A` place outside Git). Includes `UIScale`, `FeedbackStrip` (`28 px` + `8 px` gap + `92 px` cluster = `128 px`), `25% / 50% / 75%` health notches, `Border` stroke mode on text, high-contrast `#CBD5E1`/`#94A3B8` labels, and explicit `N/A --` vs mock-up `3.4s` slot visuals. *(No Studio screenshot is claimed yet.)*

```lua
local StarterGui = game:GetService("StarterGui")
local old = StarterGui:FindFirstChild("CombatHudMockup")
if old then
	old:Destroy()
end

local gui = Instance.new("ScreenGui")
gui.Name = "CombatHudMockup"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = StarterGui

local uiScale = Instance.new("UIScale")
uiScale.Scale = 1.0
uiScale.Parent = gui

local function addStroke(parent, hex, thickness, isText)
	local s = Instance.new("UIStroke")
	s.Color = Color3.fromHex(hex)
	s.Thickness = thickness
	if isText then
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end
	s.Parent = parent
	return s
end

-- Peripheral Feedback Strip (28px tall, 8px above 92px cluster => -24 - 92 - 8 = -124 bottom offset)
local strip = Instance.new("Frame")
strip.Name = "FeedbackStrip"
strip.AnchorPoint = Vector2.new(0.5, 1)
strip.Position = UDim2.new(0.5, 0, 1, -124)
strip.Size = UDim2.fromOffset(284, 28)
strip.BackgroundTransparency = 1
strip.Parent = gui

local statePill = Instance.new("TextLabel")
statePill.Name = "StatePill"
statePill.Size = UDim2.fromOffset(136, 28)
statePill.BackgroundColor3 = Color3.fromHex("#1E293B")
statePill.TextColor3 = Color3.fromHex("#F8FAFC")
statePill.Font = Enum.Font.RobotoMono
statePill.TextSize = 13
statePill.Text = "[HEX] BLOCKING"
statePill.Parent = strip
Instance.new("UICorner", statePill).CornerRadius = UDim.new(0, 14)
addStroke(statePill, "#38BDF8", 1.5, true)

local eventPill = Instance.new("TextLabel")
eventPill.Name = "EventCallout"
eventPill.Position = UDim2.fromOffset(144, 0)
eventPill.Size = UDim2.fromOffset(140, 28)
eventPill.BackgroundColor3 = Color3.fromHex("#26202A")
eventPill.TextColor3 = Color3.fromHex("#F8FAFC")
eventPill.Font = Enum.Font.RobotoMono
eventPill.TextSize = 13
eventPill.Text = "[O] STEAM NEAR"
eventPill.Parent = strip
Instance.new("UICorner", eventPill).CornerRadius = UDim.new(0, 14)
addStroke(eventPill, "#FF6A1A", 1.5, true)

-- Main Cluster (500 x 92 px)
local cluster = Instance.new("Frame")
cluster.Name = "HudCluster"
cluster.AnchorPoint = Vector2.new(0.5, 1)
cluster.Position = UDim2.new(0.5, 0, 1, -24)
cluster.Size = UDim2.fromOffset(500, 92)
cluster.BackgroundColor3 = Color3.fromHex("#0F141D")
cluster.BackgroundTransparency = 0.08
cluster.Parent = gui
Instance.new("UICorner", cluster).CornerRadius = UDim.new(0, 8)
addStroke(cluster, "#475569", 1.5, false)

local badge = Instance.new("TextLabel")
badge.Name = "ElementBadge"
badge.Position = UDim2.fromOffset(8, 8)
badge.Size = UDim2.fromOffset(72, 76)
badge.BackgroundColor3 = Color3.fromHex("#241615")
badge.TextColor3 = Color3.fromHex("#F8FAFC")
badge.Font = Enum.Font.RobotoMono
badge.TextSize = 14
badge.Text = "/|\\\nFIRE"
badge.Parent = cluster
Instance.new("UICorner", badge).CornerRadius = UDim.new(0, 6)
addStroke(badge, "#FF6A1A", 2, true)

local hpLabel = Instance.new("TextLabel")
hpLabel.Name = "HealthLabel"
hpLabel.Position = UDim2.fromOffset(90, 6)
hpLabel.Size = UDim2.fromOffset(120, 16)
hpLabel.BackgroundTransparency = 1
hpLabel.TextColor3 = Color3.fromHex("#E2E8F0")
hpLabel.Font = Enum.Font.RobotoMono
hpLabel.TextSize = 13
hpLabel.TextXAlignment = Enum.TextXAlignment.Left
hpLabel.Text = "HP"
hpLabel.Parent = cluster

local hpText = Instance.new("TextLabel")
hpText.Name = "HealthReadout"
hpText.Position = UDim2.fromOffset(210, 6)
hpText.Size = UDim2.fromOffset(192, 16)
hpText.BackgroundTransparency = 1
hpText.TextColor3 = Color3.fromHex("#F8FAFC")
hpText.Font = Enum.Font.RobotoMono
hpText.TextSize = 14
hpText.TextXAlignment = Enum.TextXAlignment.Right
hpText.Text = "84 / 100"
hpText.Parent = cluster

local hpBg = Instance.new("Frame")
hpBg.Name = "HealthBarBg"
hpBg.Position = UDim2.fromOffset(90, 24)
hpBg.Size = UDim2.fromOffset(312, 14)
hpBg.BackgroundColor3 = Color3.fromHex("#1E293B")
hpBg.Parent = cluster
Instance.new("UICorner", hpBg).CornerRadius = UDim.new(0, 3)
addStroke(hpBg, "#94A3B8", 1.2, false)

local hpFill = Instance.new("Frame")
hpFill.Name = "HealthFill"
hpFill.Size = UDim2.new(0.84, 0, 1, 0)
hpFill.BackgroundColor3 = Color3.fromHex("#10B981")
hpFill.BorderSizePixel = 0
hpFill.Parent = hpBg
Instance.new("UICorner", hpFill).CornerRadius = UDim.new(0, 3)

for _, pct in { 0.25, 0.50, 0.75 } do
	local tick = Instance.new("Frame")
	tick.Name = "Tick_" .. tostring(pct * 100)
	tick.Position = UDim2.new(pct, -1, 0, 0)
	tick.Size = UDim2.new(0, 2, 1, 0)
	tick.BackgroundColor3 = Color3.fromHex("#0F141D")
	tick.BorderSizePixel = 0
	tick.Parent = hpBg
end

for i = 1, 4 do
	local slot = Instance.new("Frame")
	slot.Name = "AbilitySlot" .. i
	slot.Position = UDim2.fromOffset(90 + (i - 1) * 80, 44)
	slot.Size = UDim2.fromOffset(72, 40)
	slot.BackgroundColor3 = if i == 1 then Color3.fromHex("#1E2430") else Color3.fromHex("#141821")
	slot.Parent = cluster
	Instance.new("UICorner", slot).CornerRadius = UDim.new(0, 5)
	addStroke(slot, if i == 1 then "#CBD5E1" else "#64748B", 1.4, false)

	if i == 1 then
		local wipe = Instance.new("Frame")
		wipe.Name = "CooldownWipe"
		wipe.Position = UDim2.new(0, 0, 0.4, 0)
		wipe.Size = UDim2.new(1, 0, 0.6, 0)
		wipe.BackgroundColor3 = Color3.fromHex("#070A0F")
		wipe.BackgroundTransparency = 0.20 -- exact 0.80 opacity
		wipe.BorderSizePixel = 0
		wipe.Parent = slot
	end

	local txt = Instance.new("TextLabel")
	txt.Size = UDim2.fromScale(1, 1)
	txt.BackgroundTransparency = 1
	txt.TextColor3 = if i == 1 then Color3.fromHex("#F8FAFC") else Color3.fromHex("#CBD5E1")
	txt.Font = Enum.Font.RobotoMono
	txt.TextSize = 13
	txt.Text = if i == 1 then "3.4s" else "N/A --"
	txt.Parent = slot
end

local ult = Instance.new("TextLabel")
ult.Name = "UltimatePlaceholder"
ult.Position = UDim2.fromOffset(412, 8)
ult.Size = UDim2.fromOffset(80, 76)
ult.BackgroundColor3 = Color3.fromHex("#141821")
ult.TextColor3 = Color3.fromHex("#CBD5E1")
ult.Font = Enum.Font.RobotoMono
ult.TextSize = 13
ult.Text = "ULT\nLOCKED"
ult.Parent = cluster
Instance.new("UICorner", ult).CornerRadius = UDim.new(0, 6)
addStroke(ult, "#64748B", 1.5, true)

print("[D2-05 HUD Mockup Rev 2] Created StarterGui.CombatHudMockup (500x92 + 28px strip = 128px).")
```

---

## 7. Client Presentation Ownership Split (`src/client/Hud/` vs `src/client/Feedback/`) & Stage 1A Integration Contract

> **Status: Provisional / Coordinated Interface Proposal (Aligned with PR #18 Review)**

To honor `AGENTS.md` Rule 5 (*"One owner per concern"*) and keep 2D HUD overlays isolated from 3D world-space combat feedback, Developer 1 (Claude Code) and Developer 2 agree to the following directory and responsibility boundary:

### 7.1 Ownership Split

| Directory / File | Owner | Scope & Permitted Responsibilities | Explicit Non-Responsibilities |
| :--- | :--- | :--- | :--- |
| `src/client/Hud/` (`HudModel.luau`, `HudController.luau`, future Stage 1B slots) | **Developer 2** | All 2D `PlayerGui` / `ScreenGui` HUD presentation (`CombatHud`): Stage 1A health bar, numeric HP readout, 9-state pill, low-HP shape/prefix cues, viewport `UIScale`, touch vs desktop placement, stock `CoreGuiType.Health` suppression/restoration; future Stage 1B element badge, cooldown slots, target/HUD numbers once contracts land on `main`. | No 3D world-space parts/highlights on rigs, no remotes/network calls, no combat state mutations, no edits to `src/client/init.client.luau` while PR #7 is open. |
| `src/client/Feedback/` | **Developer 1 (Claude Code)** | 3D character/world hit-feedback presentation (e.g., brief character hit-flash / highlight driven by observed `CombatHealth` drops on characters in `Workspace`), bounded in duration and instance count, cleaned up on character removal. | No `ScreenGui` / 2D HUD elements inside `PlayerGui`, no modifications to `StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, ...)`, no new remotes or unapproved shared contracts. |
| `src/client/init.client.luau` | **Developer 1 (Claude Code)** | Single client bootstrap entry point; wires `InputController` (PR #7), `Feedback`, and `HudController.start()` once PR #7 and PR #18 merge. | Must not duplicate character attribute listeners already encapsulated inside `HudController`. |

### 7.2 Stage 1A `HudController` Integration Contract (Implemented in PR #18)

1. **Startup Call (`HudController.start(): ()`):**
   - Takes **zero arguments** and returns nothing.
   - Safe to call **once** at client startup in `src/client/init.client.luau` after PR #7 (`go/input-system`) merges:
     ```luau
     local HudController = require(script.Hud.HudController)
     HudController.start()
     ```
   - **Non-blocking startup:** If `LocalPlayer:FindFirstChildOfClass("PlayerGui")` is already present, `CombatHud` mounts synchronously; if `PlayerGui` is delayed, `HudController` waits asynchronously (up to `15 s`) in a tracked startup thread cancelled on `stop()` without blocking `init.client.luau`.
2. **Stock Roblox Health Bar Lifecycle (`Enum.CoreGuiType.Health`, PR #18 @ `c6a8517`):**
   - **Read-before-disable rule:** `suppressCoreHealth` requires `pcall(StarterGui.GetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Health)` to succeed and return a `boolean` **before** calling `SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)`. It never guesses or defaults `savedCoreHealth` to `true`.
   - **Bounded startup retry:** If CoreScripts have not registered `CoreGuiType.Health` yet at startup, a session-guarded thread (`coreGuiThread`) retries the full read-and-disable step up to `20` times every `0.25 s` (`5.0 s` bound) and exits immediately once registered or if `stop()` runs.
   - **Retry-capable restoration:** On `HudController.stop()` (or if `mountHud` throws), `restoreCoreHealth` cancels `coreGuiThread` and keeps `savedCoreHealth` intact until `pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Health, prior)` succeeds, retrying up to `20 × 0.25 s` in `restoreThread` (automatically cancelled if a new `start()` begins).
3. **Replicated Data Read (Read-Only, `main` T1.1 Contract):**
   - Reads only `CombatHealth` (`number`), `CombatMaxHealth` (`number`), and `CombatState` (`string`) on `LocalPlayer.Character` via immediate `GetAttribute` on character bind plus `GetAttributeChangedSignal` for each attribute.
   - Missing, `nil`, `NaN`, infinite, or non-positive `CombatMaxHealth` renders `"HP  -- / --"` (`0` fill width, `low = false`). Missing or unrecognized `CombatState` renders `"[?] --"`.
4. **Teardown & Respawn Lifecycle (`HudController.stop(): ()`):**
   - Per-character connections (`characterScope`) disconnect automatically on `Player.CharacterRemoving`, when a new `CharacterAdded` fires, or when `character.AncestryChanged` leaves `game`, resetting the view to unavailable (`"-- / --"`, `"[?] --"`) until the new character's attributes replicate.
   - `Players.PlayerRemoving` automatically calls `HudController.stop()` when `LocalPlayer` leaves.
   - `HudController.stop()` is **idempotent**: it cancels any pending `PlayerGui` or `CoreGui` retry threads, restores `Enum.CoreGuiType.Health`, disconnects `characterScope`, `permanentScope`, and `cameraConnection`, and destroys `CombatHud`. Normal gameplay in `init.client.luau` does **not** need to call `stop()`, though test harnesses can `start()` -> `stop()` -> `start()` cleanly.

### 7.3 Step-by-Step HUD Initialization & Rollback Procedure (Doc Only — Do Not Edit `src/client/init.client.luau` Prematurely)

1. **Prerequisites Before Wiring:**
   - PR #7 (`go/input-system`) is merged to `main` (so `src/client/init.client.luau` has settled).
   - PR #18 (`dev2/hud-health-state` @ `c6a8517`) receives final independent Codex/Claude sign-off and Developer 1's merge authorization.
2. **Exact 1-Line Bootstrap Wiring (Executed by Developer 1 in a Small Integration PR):**
   - In `src/client/init.client.luau`, add:
     ```luau
     local HudController = require(script.Hud.HudController)
     HudController.start()
     ```
   - Verify `lune run check` (`77+` unit tests) and `lune run build` succeed before syncing into Studio.
3. **Post-Wiring Verification Gate (Pending Joint Integration Session):**
   - Confirm `PlayerGui.CombatHud` mounts on both clients in a 2-player local server, `Enum.CoreGuiType.Health` is suppressed (`false`), all state transitions (`Idle`, `Attacking`, `Blocking`, `Dashing`, `Recovering`, `Dead`) update live, and respawning rebinds without duplicate listeners or Output warnings.
4. **Immediate Rollback Procedure (If Any Defect Appears in Joint Playtest):**
   - **Live Studio runtime rollback (no restart required):** Run `require(game.Players.LocalPlayer.PlayerScripts.Client.Hud.HudController).stop()` in the Client Command Bar — destroys `CombatHud`, disconnects all scopes, and restores `Enum.CoreGuiType.Health` to its remembered pre-start boolean.
   - **Branch / Git rollback:** Remove or revert the single `HudController.start()` commit in `src/client/init.client.luau` (leaving `src/client/Hud/` inert and uninvoked, or reverting the PR #18 merge commit cleanly since no server/shared/network file depends on `src/client/Hud/`).
   - **Studio-owned cleanup:** Ensure any temporary `StarterGui.CombatHudMockup` from earlier design mock-ups is deleted so no static mock-up frame shadows or lingers after rollback.

