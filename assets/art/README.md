# Slipspire generated art

These original raster assets were created with ChatGPT's built-in image-generation tool on 2026-07-13 and 2026-07-14. The selected, runtime-ready copies live in this directory so the Godot project never depends on files in the generator's external output directory.

| Asset | Runtime role | Final size |
| --- | --- | ---: |
| `home/home-atmosphere-v1.png` | Text-free atmosphere behind the live Home UI | 720 × 1280 |
| `home/home-mascot-v1.png` | Decorative Home-only mascot portrait | 512 × 512 with alpha |
| `backgrounds/gameplay-atmosphere-v1.png` | Low-contrast generated atmosphere behind gameplay and destination panels | 720 × 1280 |
| `completion/victory-mascot-v1.png` | Decorative completion-only mascot pose | 512 × 512 with alpha |
| `board/board-well-v1.png` | Recessed crystalline stage behind the live square board | 1024 × 1024 |
| `board/ice-surface-v2.png` | Seam-free board-coordinate ice material beneath live tile edges | 512 × 512 |
| `board/powder-surface-v1.png` | Matte packed-snow material for permanent stop-on-entry Powder | 512 × 512 |
| `board/wall-surface-v1.png` | Dark faceted material for walls and board voids | 512 × 512 |
| `board/blocker-stone-v1.png` | Heavy sapphire blocker-stone sprite | 512 × 512 with alpha |
| `board/player-token-v1.png` | Compact top-down player token | 512 × 512 with alpha |
| `board/goal-beacon-v1.png` | Mint top-down goal beacon | 512 × 512 with alpha |
| `courses/foundation-banner-v1.png` | Foundation campaign header illustration | 720 × 240 |
| `tutorial/tutorial-mascot-v1.png` | Directional first-course coaching pose | 512 × 512 with alpha |
| `settings/settings-mascot-v1.png` | Calm decorative Settings pose | 512 × 512 with alpha |
| `launch/launch-screen-v1.png` | Text-free portrait boot splash | 720 × 1280 |
| `icon/app-icon-v2.png` | Current opaque mascot-forward launcher master used by the root SVG | 1024 × 1024 |
| `mechanics/*.png` | Sixteen production states for every advanced board mechanic | 512 × 512 with alpha |
| `icons/*.png` | Nine production control and directional glyphs | 256 × 256 with alpha |
| `ui/menu-panel-v1.png` | Nine-slice menu, destination, tutorial, and completion panel | 512 × 512 with alpha |
| `ui/button-*-v1.png` | Nine-slice normal, hover, pressed, disabled, and focus button states | 192 × 192 with alpha |
| `ui/progress-*-v1.png` | Nine-slice campaign progress track and fill | 256 × 48 with alpha |
| `concepts/powder-chapter-key-art-v2.png` | Current-mascot Powder chapter visual-direction key art | 941 × 1672 |

`concepts/powder-chapter-key-art-v1.png`, `board/ice-surface-v1.png`, `icon/app-icon-v1.png`, `assets/icons/*.svg`, and `assets/placeholders/mechanics/*.svg` are
retired prototype sources. Runtime code does not load them. The final prompts
and state invariants for the replacement pass are recorded in
[PRODUCTION_ASSET_PROMPTS.md](PRODUCTION_ASSET_PROMPTS.md).

Gameplay semantics remain model- and code-authored. Generated textures and sprites provide the material appearance of the board, ice, walls, blockers, Powder, player, goal, ridges, currents, moving blocks, fracture states, switches, gates, runes, seals, whiteout, controls, menu panels, button states, and progress. Live code retains tile boundaries, Powder and start marks, routes, previews, stopping points, focus ownership, pulses, links, motion, locks, medals, progress values, and text.

## Production prompts

### Home atmosphere

```text
Use case: stylized-concept
Asset type: portrait mobile-game Home screen atmosphere background
Primary request: Create a new text-free polar-night background in the same original visual language as the Powder key-art reference, designed to sit behind Slipspire's live centered glass Home panel. Frame the scene with the distant sides of a towering crystalline ice spire and restrained aurora ribbons, while keeping the central vertical area calm, dark, and low-detail for readable UI.
Scene/backdrop: deep navy polar void, distant faceted ice formations near the outer edges and lower corners, sparse frost flecks, subtle vertical depth, silky teal and restrained periwinkle aurora.
Style/medium: premium stylized 2.5D mobile-game environment illustration; graphic painterly shapes; crisp large silhouettes; soft atmospheric depth.
Composition/framing: 9:16 portrait; safe for centre-crop and tall phones; central 65 percent quiet and uncluttered for live UI.
Constraints: completely original; no text, logo, watermark, mascot, goal, blockers, Powder, UI, routes, grids, arrows, numbers, buildings, or creatures.
```

### Home mascot chroma source

```text
Use case: stylized-concept
Asset type: decorative mobile-game Home mascot cutout source
Primary request: Create one polished, original portrait of the referenced simple round ice-slider mascot: white circular outer body, cyan-blue face, two small dark eyes, tiny friendly mouth, and one short magenta scarf. Preserve its geometric identity in a premium graphic 2.5D illustration language.
Scene/backdrop: perfectly flat solid #00ff00 chroma-key background with no shadows, gradients, texture, reflections, floor plane, or lighting variation.
Composition/framing: square portrait; exactly one front-facing mascot; fully visible; centred; crisp silhouette; generous padding.
Constraints: no shadow, reflection, glow outside the silhouette, text, logo, watermark, limbs, hat, extra accessories, snowman features, or green in the subject.
```

The chroma source was processed with the imagegen skill's installed `remove_chroma_key.py` helper using border auto-keying, a soft matte, and despill. The runtime file has transparent corners and retains a small antialiased edge band.

### Gameplay and Courses atmosphere

```text
Use case: stylized-concept
Asset type: portrait mobile-game gameplay and campaign background
Input images: The Home atmosphere is a visual-language reference only; create a new complementary environment, not an edit or copy.
Primary request: Create a text-free dark frozen-spire atmosphere for Slipspire's gameplay and Courses screens. It should feel like the player has entered the interior of the same towering crystalline world: deep layered ice walls, faint refracted aurora light, sparse frost motes, and large restrained geometric planes.
Scene/backdrop: midnight navy polar ice interior with subtle cyan, teal, and restrained periwinkle reflections concentrated near the far outer edges.
Style/medium: premium original stylized 2.5D mobile-game environment illustration; crisp broad silhouettes, soft painterly depth, controlled material richness.
Composition/framing: 9:16 portrait; the central 82 percent must be calm, very dark, low-contrast, and free of focal objects so a large puzzle board, header, course cards, hints, and buttons remain readable. Detail may gently frame the extreme left/right edges and lower corners. Safe for center crop and tall phones.
Constraints: no text, logo, watermark, mascot, character, creature, board, grid, tiles, route, arrows, goal, crystals used as obstacles, UI, cards, buttons, numbers, medals, buildings, sharp cracks, fracture networks, or bright central focal point.
Avoid: busy detail behind the central UI; high-frequency noise; literal puzzle layouts; high-contrast lines that could resemble routes or tile boundaries.
```

The live layer uses `0.58` modulation so the generated atmosphere complements the procedural backdrop while remaining subordinate to the board and UI.

### Completion mascot chroma source

```text
Use case: stylized-concept
Asset type: decorative mobile-game completion mascot cutout source
Input images: The Home mascot is the authoritative character identity reference. Create a new celebratory pose while preserving the same design, proportions, palette, face placement, and premium graphic 2.5D rendering language.
Primary request: One joyful Slipspire ice-slider mascot in a compact victory bounce: the round white outer body is tilted slightly, the cyan-blue face has happy crescent eyes and a small open smile, and the same single magenta scarf lifts in a clean celebratory arc. Keep the silhouette simple and readable at 120 pixels.
Scene/backdrop: perfectly flat solid #00ff00 chroma-key background with no shadows, gradients, texture, reflections, floor plane, or lighting variation.
Composition/framing: square; exactly one fully visible mascot centred with generous padding; crisp opaque silhouette; no cropping; no cast shadow or contact shadow.
Constraints: preserve the round white outer body, cyan face, dark facial features, and one magenta scarf; no redesign; no limbs, hat, snowman features, extra accessories, text, logo, watermark, pedestal, reflection, particles, confetti, external glow, or green anywhere in the subject.
```

This chroma source used the same border auto-key, soft-matte, and despill workflow as the Home mascot. The runtime PNG has an alpha channel, transparent corners, and no visible green fringe.

### Ice surface

The initial generation was rejected because its fracture network could be mistaken for future breakable ice. The selected image uses this targeted revision prompt:

```text
Use case: precise-object-edit
Asset type: seamless tileable mobile-game ground texture
Primary request: Change only the surface detail of the first ice texture. Remove every visible crack, fracture line, fissure, polygon seam, and sharp vein. Replace them with very soft broad cloudy translucency, faint rounded trapped-air bubbles, and sparse tiny diffuse ice glints.
Constraints: preserve the square top-down framing, pale cyan palette, uniform illumination, low contrast, even density, and edge-to-edge material coverage; no focal point, border, objects, text, or watermark; keep all four edges suitable for seamless tiling.
Avoid: any line or shape that could communicate breakable ice, a route, arrow, hazard, tile boundary, or gameplay state.
```

The board samples the selected v2 texture across board coordinates at `0.62` opacity. The original v1 texture remains only as the rejected prototype source so approved runtime art is never silently overwritten.

### Board well and material set

```text
Use case: game-asset
Asset type: square recessed puzzle-board well
Primary request: Create a premium dark navy crystalline square stage for Slipspire, viewed straight down, with a broad faceted outer frame, a recessed calm centre, and one restrained cyan inner rim. The centre must support a live variable-size grid without depicting one.
Composition/framing: exact square, symmetrical, edge-to-edge, deep centre with generous usable area.
Constraints: no grid, tiles, player, goal, blockers, Powder, arrows, text, logo, controls, cracks, or baked gameplay state.
```

```text
Use case: game-asset
Asset type: seamless top-down material textures
Primary request: Create complementary square materials for pale translucent ice, tactile matte packed Powder snow, and dark midnight-blue faceted wall stone. Keep illumination uniform and detail broad enough to survive phone-scale sampling.
Constraints: edge-to-edge material only; no borders, focal objects, sharp cracks, routes, arrows, symbols, text, logo, or watermark.
```

The ice, Powder, and wall textures are sampled in board coordinates so variation continues across cells rather than repeating once per tile. Procedural borders and symbols preserve the gameplay grammar above the generated material layer.

### Board blocker, player, and goal chroma sources

```text
Use case: game-asset
Asset type: top-down mobile puzzle sprites on chroma-key backgrounds
Primary request: Create three separate compact, readable Slipspire sprites in the established premium graphic 2.5D style: a heavy cluster of three sapphire-blue blocker stones; the round white-and-cyan player token with exactly one short magenta scarf; and a mint/teal concentric goal beacon with four short orientation tabs.
Composition/framing: square; exactly one centred object; fully visible; generous padding; silhouette readable at approximately 40 pixels.
Background: perfectly flat chroma key with no floor, shadow, gradient, reflection, texture, or lighting variation.
Constraints: no text, logo, watermark, board, route, arrow, extra character, or chroma colour inside the subject. The blocker must read as stone rather than a sailboat; the player must remain compact; the goal must be unmistakably top-down.
```

The blocker and player used green chroma sources; the goal used magenta so its mint palette remained intact. Each source was processed with the imagegen skill's border auto-key, soft matte, transparency thresholds, and despill helper. Runtime shadows, player bob/pulse, and goal pulse remain live code effects.

### Foundation campaign banner

```text
Use case: stylized-concept
Asset type: extra-wide mobile-game campaign banner
Primary request: Show the Slipspire mascot beginning a luminous ice route through a dark crystalline cavern toward a distant mint beacon and frozen spire. Preserve the selected mascot identity and the established navy, cyan, teal, periwinkle, and magenta palette.
Composition/framing: exact 3:1 landscape banner; mascot in the left third; route leads to the right; broad simple shapes and a quiet crop-safe perimeter.
Constraints: no text, logo, UI, grid, arrows, medals, watermark, copied map, or additional creatures.
```

### Tutorial and Settings mascot chroma sources

```text
Use case: game-asset
Asset type: decorative mascot cutout variants on flat green chroma
Primary request: Preserve the authoritative round white outer body, cyan face, two dark eyes, tiny mouth, and one magenta scarf. For Tutorial, make a compact confident pose leaning to the right with the scarf trailing left to reinforce a rightward slide. For Settings, make a calm centred pose with closed eyes, a peaceful smile, and the scarf resting close to the body.
Composition/framing: one fully visible mascot per square image; centred; generous padding; readable below 100 pixels.
Constraints: no redesign, limbs, hat, extra accessories, cast shadow, external glow, text, logo, watermark, or green in the subject.
```

Both selected files use the same border auto-key, soft-matte, and despill workflow as the other alpha assets. Their screen placement is decorative and ignores pointer input.

### Launch screen

```text
Use case: stylized-concept
Asset type: text-free portrait mobile-game launch screen
Primary request: Create an immediate Slipspire identity moment: the established mascot floats in the centre of a large luminous crystalline ice ring inside a deep polar spire, framed by broad sapphire facets and restrained cyan, teal, and periwinkle aurora. Match the app icon and runtime world without duplicating either composition.
Composition/framing: exact 9:16 portrait; mascot and ring inside the central safe area; strong thumbnail silhouette; painted edge-to-edge.
Constraints: no text, wordmark, logo, progress bar, loading indicator, UI, grid, route, arrows, medals, watermark, extra creatures, transparent areas, or baked rounded corners.
```

Godot displays this opaque 720 × 1280 asset full-size as the boot splash against a matching midnight-navy background. Live branding and progress remain outside the raster.

### Powder chapter concept

```text
Use case: stylized-concept
Asset type: portrait mobile-game chapter splash and visual-direction key art
Primary request: Translate Slipspire's compact ice puzzle into a towering frozen spire. One tiny round ice-slider glides along stepped geometric ice terraces toward a luminous mint beacon, with sapphire crystals and two matte Powder patches beneath restrained teal and periwinkle aurora.
Composition/framing: 9:16 portrait; strong vertical ascent; elevated three-quarter view; calm top quarter for a future live logo; key silhouettes readable at phone-thumbnail size.
Constraints: completely original; no baked-in text, logo, watermark, UI, numbers, medals, extra creatures, or copied puzzle layout.
```

### Application icon

```text
Use case: logo-brand
Asset type: production square mobile-game application icon
Input images: The v1 generated icon is the authoritative mascot identity and visual-language reference. Preserve the same round white faceted outer body, cyan-blue face, two small dark eyes, friendly pink mouth, and exactly one short magenta scarf.
Primary request: Create a refined successor rather than a copy. Show the mascot gliding upward through the heart of a frozen spire, with one bold sweeping cyan-to-teal ice arc behind it suggesting motion and ascent. Simplify the environment into a few large sapphire crystalline planes so the mascot reads instantly at 32 pixels.
Scene/backdrop: full-bleed opaque midnight-navy frozen-spire interior with restrained cyan and teal light; keep all corners dark and fully painted.
Style/medium: premium original stylized 2.5D mobile-game icon; crisp graphic silhouette, broad shapes, controlled highlights, polished but not photorealistic.
Composition/framing: exact square app-icon composition; mascot centred and slightly tilted upward; face, white ring, and entire scarf inside the central 72 percent safe area; balanced for launcher masks and tiny thumbnails.
Color palette: deep navy, cyan, icy white, teal, and one vivid magenta scarf accent.
Constraints: opaque edge-to-edge artwork; no transparency; no text, letters, wordmark, watermark, arrows, compass marks, directional controls, snowflake, grid, board, goal, medals, UI, multiple characters, border, frame, badge outline, or baked rounded corners. Keep all four corners fully painted because the operating system supplies its own icon mask.
Avoid: busy shards crossing the mascot, tiny decorative detail, realistic fur, soft fuzzy silhouette, pale low-contrast subject, cropped scarf, duplicated facial features, or generic crystal-gem logo.
```

The selected v2 candidate is opaque, keeps the mascot and scarf inside the launcher-mask safe area, and remains recognisable in explicit 64- and 32-pixel reductions. The root `icon.svg` is now a standards-compliant SVG image wrapper around this generated master, and Godot's project icon points to that SVG. Godot was used to reimport and render the wrapper at 1024 × 1024.

## Reuse rules

- Keep live text and progress outside raster assets.
- Generate related assets from the selected concept or mascot as explicit visual references.
- Save final project-bound files here before referencing them from Godot.
- Use versioned filenames; never silently overwrite an approved asset.
- Validate contrast, cropping, alpha edges, board semantics, and physical-phone performance before release.
