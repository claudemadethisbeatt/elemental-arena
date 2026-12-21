# Hook Roar — Multiplayer Playtest Sheet (HR-01 to HR-08)

Status: **READY FOR JOINT DEV 1 + DEV 2 STUDIO PLAYTEST** (no movement/collision physics modified).  
All observation fields are intentionally blank until executed in a live multiplayer Studio session.

## Measurement Guide
- **Caster displacement thresholds:**
  - `0 – 0.5 studs`: Negligible
  - `0.5 – 1.0 studs`: Visual evaluation required
  - `> 1.0 studs`: Investigate root cause
  - **Clipping / tunneling**: Automatic **Defect**
- Record positions in world studs (`X, Y, Z`) from `HumanoidRootPart.Position` before and immediately after Hook Roar completes.

## Test Matrix

| ID | Scenario | Caster Start Pos | Caster End Pos | Caster Displacement (studs) | Target Displacement (studs) | Min Separation (studs) | Result | Gameplay Impact Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **HR-01** | Target ~2 studs away (close-range caster displacement) | | | | | | | |
| **HR-02** | Target ~4 studs away (normal pull behavior) | | | | | | | |
| **HR-03** | Target near max valid range (pull distance & final separation) | | | | | | | |
| **HR-04** | Caster against a wall (clipping / abnormal movement) | | | | | | | |
| **HR-05** | Target approaching caster (collision / overshooting) | | | | | | | |
| **HR-06** | Target moving sideways (pull direction consistency) | | | | | | | |
| **HR-07** | Target blocking (existing block behavior preserved) | | | | | | | |
| **HR-08** | Multiple players nearby (unintended displacement of others) | | | | | | | |

## Session Metadata
- **Date / Build SHA:** 
- **Studio / Server Mode:** 
- **Participants (Dev 1 / Dev 2 / testers):** 
- **Arena Configuration:** 
- **Follow-up Defects Logged:** 
