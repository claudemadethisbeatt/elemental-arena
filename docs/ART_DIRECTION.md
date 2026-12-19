# Art direction

Status: **Provisional** proposal for the human developers to adjust.

## Overall feel

Vibrant, stylized, cinematic, energetic, clean, coherent. **Readability beats spectacle**: a player
must always be able to tell who is attacking, with what, and where it will land.

- Stylized shapes and saturated accents on a calmer, lower-saturation environment.
- Effects are short and purposeful. Avoid excessive bloom, camera shake, particle counts and clutter.
- Every element is recognizable by **shape, motion, sound and timing**, not color alone, so it reads
  for colorblind players and on small screens.

## Elements

| | Fire | Water |
|---|---|---|
| Palette | Orange `#FF6A1A`, red `#D7263D`, amber `#FFB627` | Blue `#1E6FD9`, cyan `#22D3EE`, turquoise `#2EC4B6` |
| Shapes | Sharp, flickering, upward tongues; jagged silhouettes | Rounded, ribbon-like arcs; smooth spirals |
| Motion | Fast attack, quick decay, crackle | Smooth acceleration, follow-through, ebb and flow |
| Sound | Roar, crackle, burst | Rush, splash, low swell |
| Lingering effect | Embers, scorch decals | Puddles, mist, ripples |

Steam (Fire + Water): white-grey billowing volume with warm and cool edges, so both sources stay
readable. It must not hide players completely unless that is its chosen gameplay effect (Q-01).

Future elements need their own shape language before any work starts.

## Environment: The Confluence

- Neutral stone and worn metal; water channels as the main accent.
- Fire and Water monuments as landmarks that mirror the two palettes.
- Clear floor contrast so ability telegraphs (circles, lines) read from the default camera.
- Lighting: soft daylight, mild atmosphere, no heavy fog or bloom in Phase 1.

## Animation and effects standards

- Original R15 animations only. Anticipation, contact and recovery must be readable at game speed.
- Every hit has a clear contact frame; telegraphs precede damage.
- Effect lifetime is short by default; persistent effects have a visible end.
- Respect the reduced-motion setting (no shake, no FOV punch when on).
- No asset or animation ID is used until a human uploaded it and it was checked in Studio.
