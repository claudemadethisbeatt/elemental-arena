# Next plan: device-aware HUD, Developer 2 sync, reanimation, flames, combat feel, then arenas

**N3 (one HUD) is built on `dev2/world-feel-overhaul` (D-029).** The HUD modules named below were replaced there.

Status: **Proposed** (D-028). Written 2026-12-21 from Developer 1's stated direction, after #36 to #39 merged into `main`
(`4d873c0`). Nothing here is approved scope until Developer 1 or the project lead says so, task by task. Stage 4
belongs to a later roadmap phase and needs its own approval (AGENTS.md: no work from a later phase without it).

Reads with: [PHASE3_PLAN.md](PHASE3_PLAN.md) (tracks A and B, D-026 confirmed), [HUD_DESIGN_DETAIL.md](HUD_DESIGN_DETAIL.md),
[DEVELOPER2_INTEGRATION_BRIEF.md](DEVELOPER2_INTEGRATION_BRIEF.md), [ANIMATION_INTEGRATION.md](ANIMATION_INTEGRATION.md),
[ASSET_PIPELINE.md](ASSET_PIPELINE.md). It does not replace them: it orders their open work and adds what was missing.

## 1. Where the project stands (checked against `main` at `4d873c0`)

- **Combat:** two styles (Inferno Brawler, Tidal Vanguard), server authoritative, 462 unit tests, the Studio self-test
  green on the merged tree (349 checks plus the two destructive ones, S23 22 of 22).
- **Devices:** no detection and no touch input. `src/client/Input.luau` is keyboard and gamepad only (its header says a
  touch button would call the same callback). `Hud/HudLayoutModel` holds presets (Desktop, Standard, ThreeFingerClaw,
  FourFingerClaw, Tablet, LeftHanded, Minimalist) as data, but `HudLayoutController` is not started by
  `init.client.luau`; only the small `HudController` runs.
- **HUD:** two exist. Developer 1's `HudController` (health and state, CoreGui health hiding, tested) runs. Developer 2's
  full HUD (`HudLayoutController`, 3108 lines on their branch) is wired to Developer 2's own server, keeps local
  cooldowns, a local dash and its own `FireServer` calls, and reads attribute names the server never writes
  (`AwakeningMeter`, `AwakeningActive`, `AwakeningEndsAt` against `CombatAwakeningMeter`, `CombatAwakeningUntil`; it also
  uses `os.clock()` where the server publishes server time).
- **Menu:** none on `main`. Developer 2's `StartMenuController` (device picker, PLAY, camera pan) exists only on
  `dev2/combat-feel-pass` (`a864e21`), which is not in `main`.
- **Animation:** the runtime, cues and directional dashes exist and play nothing, because every id in
  `Config/Animations` is empty. Developer 2's procedural clips (`PoseBuilder`, `ClipLibrary`, `ProceduralAnimator`) are
  on their branch only (D-027, Proposed).
- **Flames:** layered particle emitters from engine sprites (`Config/ImbuementLook`), the budget enforced in code. No
  original texture or mesh has been uploaded; every asset id is empty. Blender is not installed on this machine.
- **Arena:** the Studio place is Studio-owned. Developer 2 has `arena-blockout` and `environment-assets` branches with
  documents and checklists; the map is not in the repository.

## 2. Order and why

Each stage starts when the one before it passes its gate. A task can be reordered inside its stage; stages should not
swap, because each one is the base of the next.

| Stage | Goal | Gate to leave it |
|---|---|---|
| 1 | One input path and one HUD that adapt to the device, plus a working menu | Three device emulations pass the manual checks; the self-test is unchanged |
| 2 | Developer 2's attack presentation running on Developer 1's server, piece by piece | Every transferred piece passes `ClientBoundaries`; one Studio duel looks right |
| 3 | Reanimate, then make flames and ability feel right | The lead judges the clips in Studio; mocap is requested only if they are not good enough |
| 4 | Arenas (later phase, own approval) | Approval, a map spec, and a human building in Studio |

Reason for the order: the HUD and input decide what a player can press and see, so animation and feel work done first
would be tuned against a screen that changes. The Developer 2 sync comes before reanimation because the clips live in
that work. Arena work is last because a map needs finished combat to be judged and is built in Studio, not in code.

## 3. Stage 1: devices, HUD, menu

**N1. Device model (pure, Lune-tested).** A module in `src/shared` that turns facts (touch available, keyboard, mouse,
viewport size) into a device class (`Desktop`, `Tablet`, `Phone`) and a layout preset name. Rules:
a touch laptop with a keyboard is Desktop; a tablet is told apart from a phone by the shorter viewport side; the class
can be overridden by the player; it never reaches the server and never changes a combat result. Tests: every class,
rotation, a missing viewport, a device that gains a keyboard mid-session.

**N2. Touch and gamepad input.** `Input.luau` gets a touch adapter that calls the same `resolve` callback as keys, so
the server sees the same `ActionRequest` payloads (no Contract change). Buttons for Light, Block, Dash, abilities 1 to
3, Awaken and Charge come from the layout preset; a held button (Block, Charge) sends the start and the end exactly as
the key does, and releases on lost focus. Open question: gamepad is out unless the lead asks.

**N3. One HUD.** Decided by Developer 1 on 2026-12-21 (Q-N1): Developer 2's `HudLayoutController` survives, adapted,
because it is the newer and richer one. Port it as one pull request that: starts from the attributes and `CombatHappened` events the server
already publishes; deletes its local cooldowns, dash, Block, meter and sends (the server decides); fixes the three
attribute names and the clock; keeps `HudController`'s CoreGui health hiding; shows the energy bar, charge state and
ability names from the server's data; scales by the N1 device class; and removes the old controller only once the
author agrees. Done when: `ClientBoundaries` is green, nothing in the HUD writes to a Humanoid or sends a remote of its
own, and a Studio check on Desktop, Tablet and Phone emulation shows the same state as the server.

**N4. Load-in menu.** Bring Developer 2's `StartMenuController` in reduced: device choice becomes the N1 detection with a
manual override, PLAY, and the camera pan through `Feedback/CameraFeel` (one camera owner). The sky-drop intro, levels and
banners wait for a scope decision. Before any code, the lead names what is wrong with the menu today (Q-N2); I have not
seen it run.

## 4. Stage 2: synchronise with Developer 2, piece by piece

The method and the module-by-module table are in the integration audit (kept locally, not yet shared with Developer 2,
on the lead's instruction; it becomes a note on the pull request when the lead says so). The rules do not change:

- Developer 1's server, `Contract`, input path and owners stay. Developer 2's art moves over and each trigger is rewired
  to `CombatHappened` and the published attributes.
- Classes: **transfer** (pure libraries: `PoseBuilder`, `ClipLibrary`, `HudTheme`, effect builders, `SfxEngine`),
  **adapter** (`InfernoMoves`, `HitFeedback`, `AwakeningCutscene`, `CameraFx`, the animator), **duplicate** (their melee,
  abilities, ult, dummy and hit event: left on their branch), **scope** (levels, classes, server tiers, sky-drop, domains:
  not approved, never merged as a parallel stack).
- One pull request per piece, on `go/` branches. I never touch, push to, rebase or delete a `dev2/*` branch, and I post
  on their pull requests only when asked.

| ID | Piece | Depends on | Done when |
|---|---|---|---|
| N5 | Pure libraries: pose and clip data, HUD theme, sound engine and policy, VFX libraries with no triggers | N3 for the HUD theme | Lune tests; boundaries green |
| N6 | Attack presentation adapters: Inferno moves, hit feedback, the awakening cutscene, camera effects, from events | N5 | One Studio duel: every cast, hit and awakening plays once, with no second sound |
| N7 | Fixes carried from the audit that block the pieces above: afterimage token reset, stale camera subject in the cutscene, the double-cast guard | N6 | A test or a Studio check per fix |

## 5. Stage 3: animation, flames, feel

**N8. Reanimate (D-027).** `ProceduralAnimator` becomes a per-rig backend under `AnimationController` (one animation
owner, D-024): per-rig handles, every player's rig on every client, the clip fitted to the server's cast time, and the
default Animate scripts suppressed only for the local rig (this is the open issue where it disables default tracks).
Then bake the clips to `KeyframeSequence`s so other players see real tracks. A human publishes and reports each id; I do
not invent or upload any. Done when the lead has watched the whole set in Studio and either accepts it or lists what is
wrong.

**N9. Mocap fallback (only if N8 is not good enough).** The lead records the motions and sends them; I do not buy or
install a paid tool. What I need first: the recording tool and its export format (Q-N4). Candidate to check, not
verified here: Roblox Studio's own animation capture from a camera, which needs no install. The path is capture, clean
and retarget to the R15 rig, publish by a human, then the id goes into `Config/Animations`. The durations in
[ANIMATION_INTEGRATION.md](ANIMATION_INTEGRATION.md) are the target lengths, so each clip is recorded to fit its move.

**N10. Real flames.** The present flames are layered engine-sprite particles. They read as particles because the sprites
are soft blobs. Three routes, cheapest first:

1. **No upload:** more layers and better timing with the engine sprites (taller, flickering tongues, heat shimmer,
   embers, a light that breathes). Limit: still sprites.
2. **Original flipbook (recommended):** `art/vfx/` generates a flame sprite sheet with Python's standard library (Pillow is
   not installed, and the generator needs no new dependency), the emitters play it with `FlipbookLayout`, a human uploads
   it and reports the id. This is the biggest visible change for the least risk.
3. **Original meshes:** flame tongues built in Studio or Blender (neither is set up here), uploaded by a human. Best
   silhouette, most manual work.

Every route stays inside the existing particle ceiling in `ImbuementLook` and scales down on Phone (N1).

**N11. Combat feel, every ability.** Per ability, the list is: anticipation (the cast shows before it lands), a hit stop
scaled to the damage, one camera response through `CameraFeel` (FOV punch, small shake, never a second camera writer),
a sound at the hit and a different one at the block, a visible commitment in movement (the dash and lunge carry weight),
and input buffering that forgives a press made slightly early. All numbers are data in `Config`; none changes damage or
timing on the server. The lead plays each ability and reports; I change one thing at a time. Done when each ability has
a written feel checklist the lead has run.

**N12. Performance on Phone.** Particle and light budgets per device class, measured with the assets in (B9 in
PHASE3_PLAN). Numbers recorded.

## 6. Stage 4: arenas (not started; needs approval)

Not a Phase 3 item. It matches roadmap Phase 5, with Phase 4's designated-prop reactions. Proposed shape when approved:

- A short map spec first: a handful of distinct arenas (theme, size for 8 to 12 players, sightlines, hazards, spawn
  rules), each with an environmental effect tied to the element reactions (a water channel that Soaks, a brazier that
  ignites, props with an owner and a cleanup rule, per the Phase 4 text).
- Maps are Studio-owned: Rojo never touches Workspace, so the maps are built in Studio by a human (Developer 2's
  `arena-blockout` and `environment-assets` work is the starting point), with screenshots and a checklist in the
  repository. I can write the prop rules, the reaction data, the spawn and hazard code and the tests; I cannot build
  geometry.
- Maps "in the style of" a grounded melee-arena game, and classic Roblox maps, mean **original builds inspired by them**.
  Copying a map, model or asset from another game is not allowed (AGENTS.md, Assets).

## 7. What needs a human

- **Decisions (Proposed until answered):** Q-N1 which HUD survives (**answered 2026-12-21 by Developer 1: Developer 2's,
  adapted**); Q-N2 what is wrong with the menu; Q-N3 whether the
  Developer 2 sync note may be sent (held since 2026-12-20); Q-N4 the mocap tool; Q-N5 gamepad in or out; Q-N6 which
  arenas, in what style, and when Stage 4 may start.
- **Studio runs only a human can do:** the three device emulations, the duel check for N6, the clip review for N8, each
  feel checklist for N11, the Phone performance numbers. New manual steps go into
  [STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md); I never record one as passed until it is reported.
- **Uploads:** every texture, mesh, animation and sound. A human uploads and reports the id; nothing else enters
  `Config`. No paid resource is used.

## 8. Risks

- Porting the 3108-line HUD controller is the largest single change here. It is split by concern (render, layout, wiring)
  inside N3, with the boundary test as the guard.
- Developer 2's branch keeps moving. Each piece starts by diffing the files it touches against their branch tip.
- A feel pass is subjective. The checklist is the guard against endless tuning; the lead decides when an ability is done.
- Mocap and flame art can stall on uploads. Stages 1 and 2 do not depend on any asset, so they can proceed meanwhile.
