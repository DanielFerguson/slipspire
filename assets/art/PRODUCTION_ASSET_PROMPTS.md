# Production asset prompt set

This is the reproducible prompt set used for the 2026-07-13 through 2026-07-14 production-art
replacement pass. Every distinct asset or logical-state variant used a separate
ChatGPT built-in image-generation call. No API/CLI fallback was used.

## Shared execution contract

All board sprites and UI glyphs were requested on a perfectly flat removable
chroma background, copied into the repository, processed with the imagegen
skill's installed `remove_chroma_key.py` helper, visually inspected, and then
downscaled with alpha intact:

- mechanic sprites: 512 x 512 PNG;
- control glyphs: 256 x 256 PNG;
- default key: `#ff00ff` because cyan, mint, sapphire, and ice-white are central
  to the subjects;
- movable block key: `#00ff00` because violet is central to that subject.

Shared transparent-source suffix:

```text
Scene/backdrop: perfectly flat solid <key> chroma-key background for removal;
one uniform colour with no floor, shadow, gradient, reflection, texture, or
lighting variation. Keep the subject fully separated with crisp opaque edges
and generous padding. Do not use <key> in the subject. No cast shadow, contact
shadow, external glow, text, logo, or watermark.
```

Post-processing:

```sh
python3 /Users/danielferguson/.codex/skills/.system/imagegen/scripts/remove_chroma_key.py \
  --input <chroma-source.png> \
  --out <runtime.png> \
  --auto-key border \
  --soft-matte \
  --transparent-threshold 12 \
  --opaque-threshold 220 \
  --despill
```

## Mechanic family

Common base:

```text
Use case: stylized-concept
Asset type: transparent top-down mobile puzzle mechanic sprite or terrain-state
overlay
Input images: the selected Slipspire board materials, blocker stone, player,
goal, and the preceding state in a family are authoritative references for
faceted 2.5D rendering, scale, palette, edge treatment, and phone readability.
Style/medium: premium original stylized 2.5D game sprite; straight or near
top-down; broad faceted geometry; crisp silhouette; controlled highlights.
Composition/framing: square; exactly one centred subject; fully visible;
generous padding; readable at approximately 36-42 pixels.
Constraints: communicate direction and state through silhouette and geometry,
not colour alone; no board grid, route, player, goal, unrelated objects, text,
logo, or watermark; no thin lines or tiny detail.
```

The following primary requests and invariants were combined with that base and
the shared chroma suffix:

### Directional and moving objects

- `ridge-v1.png`: one wedge-shaped packed-snow bank authored pointing upward;
  steep dark-cyan reinforced high face at the upper edge, low white Powder lip
  at the lower edge, no standalone arrow glyph; clean when rotated to four
  edges.
- `current-v1.png`: one upward current; a compact sapphire vent feeding a bold
  tapered cyan airflow ribbon with one broad chevron tip; rotationally clean and
  clearly wind rather than a navigation button.
- `movable-block-v1.png`: one squat hexagonal periwinkle-violet glacial crate;
  three beveled faces, pale crystal inset, broad recessed side grips; visually
  distinct from fixed sapphire blockers and walls.

### Fragile ice

- `fragile-fresh-v1.png`: intact rounded-square thin frost membrane with a pale
  bevel and broad four-point stress bloom; absolutely no cracks or holes.
- `fragile-cracked-v1.png`: edit the fresh source only; preserve silhouette,
  framing, palette, material, and key background; add one bold asymmetric
  central crack, four short branches, darker stressed centre, and one restrained
  warm-gold warning glint; no missing pieces.
- `fragile-breaking-v1.png`: edit the cracked source only; preserve outer tile;
  widen the fracture into a dark sapphire central hole, separate the pane into
  six large shards kept inside the boundary, and add two restrained coral-red
  inner warning rims.

### Switches

- `pressure-off-v1.png`: momentary switch with a low sapphire base and visibly
  raised pale-cyan centre disc, four dark compression gaps, and a small gold
  centre detail; the height must read as not pressed.
- `pressure-on-v1.png`: edit the off source only; lower the disc flush into the
  base, close the four gaps, replace the raised centre with a shallow white
  dimple, and illuminate one broad mint ring.
- `toggle-off-v1.png`: persistent dark sapphire dial with a thick notched rim;
  broad icy lever latched down-left and a clearly empty upper-right channel;
  must not resemble the pressure plate.
- `toggle-on-v1.png`: edit the off source only; move the lever into the
  upper-right channel, leave the lower-left channel empty, and illuminate one
  restrained mint inner ring.

### Gates, runes, and seal

- `gate-closed-v1.png`: heavy sapphire frame, two pillars, three broad pale bars
  fully obstructing the centre, one horizontal brace, and a small gold diamond
  latch.
- `gate-open-v1.png`: edit the closed source only; retract all bars and split
  brace fully into the side pillars, dim the latch, leave a broad empty central
  passage, and add one mint activation edge to each pillar.
- `rune-v1.png`: available collectible; thick sapphire hexagonal medallion,
  raised warm-gold centre crystal, and four broad engraved icy rays; no
  alphabetic rune or check mark.
- `rune-collected-v1.png`: edit the available source only; remove the gold
  crystal, leave a clearly empty recessed dark hexagonal socket, dim the rays,
  and fill one small mint notch at the top of the inner rim.
- `goal-seal-v1.png`: separate overlay rather than a replacement goal; thick
  dark circular restraint ring, four broad inward icy clamps, and one sapphire
  bar across the otherwise open centre with a small gold socket; allow the goal
  beneath to remain partly visible.

### Whiteout

- `whiteout-v1.png`: an opaque rounded-square milky pale-blue frost panel with
  three broad overlapping horizontal wind bands, one deeper memory-shadow band
  near the lower edge, and sparse large snow flecks; all softness remains inside
  a crisp removable outer silhouette; must not resemble Powder or fragile ice.

## Control icon family

Common base:

```text
Use case: stylized-concept
Asset type: transparent mobile-game UI control glyph
Input images: the selected menu glyph or related generated glyph is the
authoritative family reference for material, thickness, bevel, and simplicity.
Primary request: create one glyph only, with a bold silhouette readable at
24 pixels.
Style/medium: premium original stylized 2.5D UI glyph; icy cyan-white front face,
sapphire lower bevel, minimal broad faceting.
Composition/framing: square; one centred glyph occupying approximately 50-62
percent of the canvas; generous padding; no enclosing circle, square, badge, or
button plate.
Constraints: no text, letters, numbers, mascot, board, cast shadow, external
glow, watermark, or tiny detail.
```

Per-icon request:

- `menu-v1.png`: exactly three broad horizontal crystalline slats with rounded
  beveled ends; top and bottom equal length, middle slightly shorter.
- `undo-v1.png`: one broad counter-clockwise ribbon through roughly three
  quarters of a circle, ending in one large left-pointing arrowhead; retain a
  deliberate open gap.
- `restart-v1.png`: one more complete symmetric clockwise circular ribbon and
  one large arrowhead at the upper-right; remain distinct from Undo.
- `hint-v1.png`: one faceted ice lightbulb/lantern, short sapphire two-step base,
  and exactly three stout warm-gold idea rays.
- `back-v1.png`: one bold left-pointing chevron with two connected arms and no
  shaft; inner angle remains broad.
- `arrow-up-v1.png`: one symmetric connected arrow with short broad stem and a
  generous triangular upward head.
- `arrow-down-v1.png`: edit the Up source; rotate only the full glyph exactly
  180 degrees and preserve all dimensions, padding, faceting, and bevels.
- `arrow-left-v1.png`: edit the Up source; rotate only the full glyph exactly 90
  degrees counter-clockwise and preserve the connected stem.
- `arrow-right-v1.png`: edit the Up source; rotate only the full glyph exactly
  90 degrees clockwise and preserve the connected stem.

## Powder chapter key art revision

```text
Use case: precise-object-edit
Asset type: portrait mobile-game chapter key art
Input images: Image 1 is powder-chapter-key-art-v1.png, the edit target. Image 2
is player-token-v1.png, the authoritative current mascot. Image 3 is
goal-beacon-v1.png. Image 4 is blocker-stone-v1.png.
Primary request: replace only the outdated gameplay objects. Replace the tiny
old flat mascot near the lower route with exactly one mascot matching Image 2,
in the same position and scale. Replace the old summit target with the mint
faceted concentric beacon from Image 3, adapted to the terrace perspective.
Refine the dark crystal clusters so their material and broad silhouettes match
Image 4 while preserving their locations and approximate sizes.
Constraints: preserve the frozen spire, stepped route, two Powder patches,
aurora, camera angle, vertical ascent, lighting, palette, negative space, crop,
and all other composition; exactly one mascot and one goal; no text, logo, UI,
numbers, medals, extra creatures, watermark, or copied puzzle grid.
```

The selected result is `concepts/powder-chapter-key-art-v2.png`; v1 remains only
as the non-runtime edit source.

## Menu and control skin family

All UI chrome was generated separately from the existing portrait atmosphere,
so the page background remains unchanged. The selected assets are used as
`StyleBoxTexture` nine-slices; live labels, icons, progress values, layout,
focus ownership, and input behaviour remain code-authored.

### Menu panel

```text
Use case: game-asset
Asset type: square nine-slice mobile-game menu panel
Primary request: one premium dark midnight-navy and sapphire crystalline panel
with a calm low-detail centre, broad faceted blue-ice outer frame, one restrained
cyan inner rim, symmetric rounded corners, and uniform straight edge runs that
can be stretched without exposing seams.
Composition/framing: straight-on orthographic square; exactly one centred panel;
generous safe padding; no perspective.
Constraints: no text, logo, icon, mascot, button, progress, grid, route, object,
watermark, cast shadow, or baked screen background. Flat removable chroma outside
the panel and no chroma colour inside it.
```

### Button state family

Common contract:

```text
Use case: game-asset
Asset type: square nine-slice mobile-game button plate
Input images: the selected normal state is authoritative for every later state's
geometry, frame thickness, corner radius, padding, and faceted ice material.
Composition/framing: straight-on orthographic square; exactly one centred empty
button plate; symmetric; broad uniform middle and edge runs for nine-slice use.
Constraints: no text, letters, numbers, icon, mascot, progress, watermark, cast
shadow, external scene, or baked background. Flat #ff00ff removable chroma outside.
```

Per-state request:

- `button-normal-v1.png`: dark navy centre, bright sapphire faceted frame, and
  one clear cyan inner rim.
- `button-hover-v1.png`: preserve the normal geometry; brighten the centre,
  cyan rim, and restrained mint corner glints without changing silhouette.
- `button-pressed-v1.png`: preserve geometry; deepen and inset the centre,
  reduce the highlight, and darken the lower bevel so the control reads pressed.
- `button-disabled-v1.png`: preserve geometry; desaturate to blue-grey, reduce
  contrast and highlights, and retain enough edge definition for accessibility.
- `button-focus-v1.png`: preserve only the rounded geometry as a standalone
  icy-white/cyan focus ring; both the exterior and centre hole use flat chroma,
  with no button plate or fill.

The focus source used a hard alpha key to keep its centre completely empty; a
small deterministic RGB despill correction converted remaining chroma fringe to
cyan while preserving the generated ring and alpha silhouette.

### Campaign progress

```text
Use case: game-asset
Asset type: horizontal nine-slice progress-bar track or fill
Primary request: one long rounded capsule with broad uniform middle and small
crystalline facets only near the ends. Track: recessed midnight-sapphire channel,
layered blue-ice rim, restrained cyan edge. Fill: raised frozen-mint and luminous
teal centre, white top glint, restrained sapphire underside, matching proportions.
Composition/framing: straight-on orthographic; centred; symmetric; approximately
5:1 before nine-slice stretching.
Constraints: no text, numbers, icon, percentage, watermark, cast shadow, or baked
progress amount. Flat #ff00ff removable chroma outside the capsule.
```

Selected runtime outputs:

- `ui/menu-panel-v1.png` at 512 x 512;
- `ui/button-normal-v1.png`, `button-hover-v1.png`,
  `button-pressed-v1.png`, `button-disabled-v1.png`, and
  `button-focus-v1.png` at 192 x 192;
- `ui/progress-track-v1.png` and `progress-fill-v1.png` at 256 x 48.
