# Developer 2 integration brief: the smaller HUD and animation pull request

**Status: Proposed** (Developer 1's agent, 2026-12-20, for the project lead to approve before it is sent to Developer 2).
It is written so Developer 2, or their agent, can follow it without this conversation. Nothing here changes a
Developer 2 branch, and nothing has been posted on #28 or #31. Background and the reasons for every rule:
[PHASE3_PLAN.md](PHASE3_PLAN.md) sections 2 to 6. Paste-ready start prompt: [prompts/GEMINI_START_HERE.md](prompts/GEMINI_START_HERE.md).

## 1. Goal

Land Developer 2's HUD, layout, effects-policy and animation-authoring work as **one new, small pull request on the main
that contains Phase 2 and 2.5** (after the project lead merges #29 and #30), instead of merging #28 and #31, which were
cut from a main 169 commits old and add a second runtime beside Developer 1's presentation runtime (D-024). Keep what is
good; send every gameplay decision to the server.

## 2. Start from the right base

1. Wait for the project lead to say #29 and #30 are merged (or, to work earlier, branch from `go/phase2-5-style-polish`
   read-only: do not push to it).
2. `git fetch`, then a new branch from the updated `main`: `dev2/hud-integration`. Never rebase or reuse `dev2/combat-feel-pass`
   or `feat/hud-autostart`; copy files from them.
3. One concern per commit; pull request description per AGENTS.md "Pull requests".

## 3. Files you may touch

- `src/client/Hud/**` (yours, D-024's owner table): the HUD, layout, presets, editor, serialisation, their models and specs.
- `src/client/Animation/` new files only, behind the seam of section 6. Developer 1 reviews every file there. Do not edit
  `AnimationController.luau` or `LocomotionPlayer.luau`.
- `art/**` for Studio-side scripts and sources.
- `docs/` for your own docs.
- One line in `src/client/init.client.luau` if a new module needs `start()`: Developer 1 adds it, or you propose it in the PR.
- `src/shared/Config/Style.luau` and `src/shared/Config/Animations.luau`: **ids and recipe numbers only**, and only ids a
  human has uploaded and reported. Never invent an id. Schema changes there go through a PR both developers see.

Not yours: `src/server/**`, `src/shared/Net/**` (the Contract), `src/client/Feedback/**`, `src/client/Input.luau`,
`src/client/Requests.luau`, `src/shared/Config/{Abilities,LightCombo,Energy,Awakening,...}`.

## 4. Rules, and the test that enforces them

`tests/ClientBoundaries.spec.luau` (in `lune run check`) fails a client module that does any of the following. If a rule
blocks something you need, say so in the PR; do not work around it.

| Do not | Do instead |
|---|---|
| Create a `LinearVelocity`, `BodyVelocity`, call `ApplyImpulse`, set `AssemblyLinearVelocity`, `WalkSpeed`, `JumpPower`, `JumpHeight`, `Health`, or call `Humanoid:ChangeState` | Press the dash or jump semantic action; the server moves the fighter. Roblox's own jump input stays Roblox's |
| Call `FireServer` or `InvokeServer` anywhere but `Requests.luau`; create a remote | Call the semantic action through `Input` and `Requests.send`; every remote is in `Net/Contract` and made by `Server/Network` |
| Set `CameraType`, `CameraSubject` or the camera's `CFrame` | Ask `Feedback/CameraFeel`; if it lacks the call you need, propose it |
| Write `Motor6D.Transform` or touch the `Animate` script outside `src/client/Animation/` | Section 6 |
| Require anything named `Progression` | Out of scope until the project lead approves it, and then it is server-side |

Plus, and checked by review: no cooldown, energy or Awakening arithmetic of your own (read the server's, section 5); no
second sound, effect or animation controller; no `Dev2Playtest` in the shipped client; no personal names in comments,
docs or commit messages (the repository is public: the first name that is in four of the #31 files must go).

## 5. What the HUD reads, and what it sends

Read only what the server publishes ([Presentation.luau](../src/shared/Presentation.luau); times are server time,
`Workspace:GetServerTimeNow()`):

- `CombatHealth`, `CombatMaxHealth`, `CombatState` on the character.
- Cooldowns: `CombatAbility<slot>ReadyAt` (slot 1 to 3), `CombatDashReadyAt`, `CombatBlockReadyAt`. A time in the past, or
  absent, means ready.
- Energy: `CombatEnergy` and `CombatEnergyAt`, regenerating with `Shared/Energy.predict`; the cost of an ability from
  `Shared/Energy.costOf`; `CombatChargeGainAt` while charging.
- Awakening: `CombatAwakeningMeter` (coarse steps) and `CombatAwakeningUntil`.
- Status: `CombatStatus<kind>Until`.
- Events: `CombatHappened` (Presentation.Event), through Developer 1's `FeedbackController` router, not by connecting to the
  remote yourself.

Send only semantic actions of `Shared/Config/Input` (`LightAttack`, `Dash`, `Block`, `Awaken`, `Charge`, `Ability1` to
`Ability3`) through the same callback a key press uses. A touch button is a physical input that resolves to the same
action: it changes no rule and bypasses no validator. The server refuses what the player cannot do (cooldown, energy,
stun, dead); the HUD's job is to look right while it does.

## 6. Animation seam (Proposed D-027; wait for the project lead's yes before writing it)

Developer 2's procedural animator is **kept**, with a changed role (PHASE3_PLAN section 3):

1. **One owner per character.** The new player lives in `src/client/Animation/`, takes a `Rig` from the existing runtime,
   and is attached and detached by it, so respawn, `Died` and the training dummies use the existing lifecycle. No
   module-level "the one bound character".
2. **Driven by the server, not by the button.** It plays the clip the cue names (`Shared/AnimationCues`) when a
   `CombatHappened` event or a `CombatState` change arrives, for any fighter. The press plays nothing.
3. **Fit to the server's moment.** Each strike clip declares its impact time; the player scales the clip so the impact lands
   on the server's effect time (the same idea as `fitSeconds` in `AnimationCues`). Server timings are in
   `Config/Abilities` and `Config/LightCombo`; they never change to suit a clip.
4. **Animate script:** keep one owner. Read the script's `Enabled` state through the runtime; do not capture and restore it
   yourself (the #31 animator restores the wrong value when Developer 1's locomotion has already disabled it).
5. **Gaps to author** as clips before a style can use the driver: walk and run (or hand locomotion to tracks), fall, land,
   charge, hit light and heavy, defeat, block release, the three Awakened variants, and one dash per direction.
6. **Production path:** a Studio-only script under `art/` bakes each clip to a `KeyframeSequence` on an R15 rig; a human
   publishes it from the Animation Editor and reports the id; the id goes into `Config/Animations`. Clips written with
   `Transform` are visible only on the writer's own screen, so baked tracks are what other players see.

## 7. Checklist before you mark it ready

- `lune run check` and `lune run build` pass, including `ClientBoundaries`.
- No file outside section 3's list changed (`git diff --stat origin/main...HEAD`).
- The cooldown rings, energy bar and Awakening meter show the same numbers as the Developer 1 HUD for the same fight, on
  desktop, tablet and phone emulation (screenshots in the PR).
- A refused action (cooldown, no energy, stunned) leaves the HUD honest within one frame of the server's answer.
- Respawn, reset while charging, and leaving mid-action leave no part, light or connection behind.
- Manual checks for the lead listed by [STUDIO_TEST_PLAN.md](STUDIO_TEST_PLAN.md) ids; say "not run" for anything you did not
  run in Studio.

## 8. Questions to settle with the project lead before you start

[HUD_DESIGN_DETAIL.md](HUD_DESIGN_DETAIL.md) section 7 (the HUD questions), PHASE3_PLAN section 8 items 2 and 6
(animator role, progression), and whether the start menu waits for the camera API.
