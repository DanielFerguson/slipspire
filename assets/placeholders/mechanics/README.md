# Retired advanced-mechanic SVG prototypes

These SVGs were the project-native prototypes used while the mechanic rules and
phone-scale silhouettes were being validated. They are retained only as design
history. Runtime code now loads the generated PNG replacements under
`assets/art/mechanics/`; no prototype in this directory ships as live art.

| Mechanic | Retired SVG states | Production replacement |
| --- | --- | --- |
| Ridges | `ridge.svg` | `assets/art/mechanics/ridge-v1.png` |
| Currents | `current.svg` | `assets/art/mechanics/current-v1.png` |
| Shifting blocks | `movable-block.svg` | `assets/art/mechanics/movable-block-v1.png` |
| Fracture | `fragile-*.svg` | `assets/art/mechanics/fragile-*-v1.png` |
| Pressure switches | `pressure-*.svg` | `assets/art/mechanics/pressure-*-v1.png` |
| Persistent switches | `toggle-*.svg` | `assets/art/mechanics/toggle-*-v1.png` |
| Gates | `gate-*.svg` | `assets/art/mechanics/gate-*-v1.png` |
| Runes | `rune*.svg` | `assets/art/mechanics/rune*-v1.png` |
| Goal seal | `goal-seal.svg` | `assets/art/mechanics/goal-seal-v1.png` |
| Whiteout | `whiteout.svg` | `assets/art/mechanics/whiteout-v1.png` |

Both generations avoid text and use shape in addition to colour. Runtime links,
direction, state animation, preview warnings, and focus remain code-authored.
