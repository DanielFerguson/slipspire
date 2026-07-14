# Slipspire

> Working title for an original, swipe-driven ice-sliding puzzle game built with Godot.

Choose a direction, commit to the slide, and find a route through compact frozen arenas. The character keeps moving across ice until a blocker or gripping Powder stops them, so each swipe changes the useful lines through the puzzle.

Slipspire takes inspiration from the broader ice-floor puzzle genre. Its name, characters, art, audio, writing, and level layouts are original; third-party game assets, trademarks, characters, and copied maps are outside the scope of the project.

## Project status

**Current state:** playable Foundation Campaign on the unreleased `0.2.0-dev` development line.

The game now opens on a full-screen home destination and includes a 12-course published Foundation Campaign plus six clearly labelled developer-preview chapters containing 33 advanced courses. The previews introduce Powder, one-way ridges, turning currents, movable blocks, fragile ice, pressure and persistent switches, gates, runes, goal seals, and optional post-clear Whiteout. A full-state transition model powers play, preview, undo, failure, and the breadth-first solver. The responsive aurora-and-glass interface, generated crystalline board stage and material set, original character sprites, illustrated destinations, and scalable control icons remain the production-style visual foundation; advanced mechanic states currently use explicit placeholders pending a dedicated image-generation pass.

The automated suites currently pass 553 checks across gameplay, persistence, input polish, application flow, deterministic source compilation, and procedural candidate generation. The full authoring report validates all 45 courses and recorded target solutions while preserving the 12 published + 33 preview boundary.

Physical-device touch testing, export presets, installable iOS/Android builds, and store packaging have not been completed. Safe-area and mobile input support are implemented, but still need validation on representative hardware before this can be called a mobile release candidate.

See [ROADMAP.md](ROADMAP.md) for the remaining release path and [CHANGELOG.md](CHANGELOG.md) for the development history.

## Core loop

1. Choose Foundation or an opt-in developer-preview chapter, then select an unlocked course.
2. Read the arena and choose one of four directions.
3. Swipe to send the character across the ice.
4. Use walls, crystals, and board boundaries to create useful stopping points.
5. Reach the goal, improve the move count, and attempt a clean route.
6. Continue to the newly unlocked course or replay for more medals.

## Movement contract

These rules are the source of truth for gameplay:

- Movement is grid-based and limited to up, down, left, and right.
- One valid directional action is one move, regardless of the number of tiles crossed.
- Ice does not stop the character. Walls, crystals, and board boundaries do.
- Entering permanent Powder stops the current slide on that tile; the next move leaves it normally.
- One-way ridges block only from their raised face; directional currents can bend one action through several path segments.
- A valid impact can send a movable block sliding while the player lands in its former cell.
- Fresh fragile ice cracks after it is crossed; entering it again causes a fall and attempt restart.
- Pressure and persistent switches control linked gates, while required runes must be collected before a sealed goal completes.
- Entering the goal completes the course immediately, even when more open ice lies beyond it.
- A blocked direction provides feedback but does not increase the move count.
- New movement input is ignored while a slide is being animated.
- Reset restores the course's initial position and move count.
- Undo restores the state before the most recent valid move.
- Using reset or undo makes that attempt ineligible for the clean-route medal; starting a fresh attempt restores eligibility.
- The logical destination is calculated before animation so rendering cannot change the puzzle result.

## Controls

| Action | Mobile | Desktop development controls |
| --- | --- | --- |
| Move | Swipe in a cardinal direction, or enable the direction buttons | Drag with the mouse, use the direction buttons, or press arrow/WASD keys |
| Show hint | Tap **Hint** | Click **Hint** |
| Restart course | Tap **Restart** | Click **Restart** |
| Undo move | Tap **Undo** | Click **Undo** |
| Open navigation | Tap **Menu** | Click **Menu** |
| Continue after a win | Tap **Next Course** or **Campaign Map** | Click the corresponding button |

Confident drags display the actual route and stopping point directly on the board before release. A blocked direction previews an X instead. Short gestures are ignored, while near-diagonal gestures remain uncommitted until one axis is sufficiently dominant. Swipe sensitivity can be set to high, standard, or low in Settings.

## Campaign and medals

The Foundation Campaign contains 12 original, solver-validated courses. Target routes grow from one move to 15 moves, with board sizes from 5 × 5 to 10 × 10.

| Course | Target | Teaching purpose |
| --- | ---: | --- |
| First Glide | 1 | Swipe once and learn that the goal ends a slide |
| Goal Glide | 2 | Use a wall to align with the goal |
| First Drift | 3 | Use arena edges as stopping points |
| Brake Line | 4 | Use a distant crystal to prepare an approach |
| Cold Corners | 5 | Treat crystals as useful brakes |
| Crosswind | 5 | Move away from the goal to improve alignment |
| Northbound | 6 | Construct a vertical route before descending |
| Crystal Circuit | 8 | Chain several setup moves |
| Switchback | 8 | Recognize an inviting but unhelpful route |
| Crystal Weave | 10 | Read a longer chain one landing at a time |
| Narrowing Orbit | 12 | Reorient through repeated loops |
| White Horizon | 15 | Navigate deceptive open space and false lines |

Each course awards up to three medals:

1. Clear the course.
2. Match or beat its target move count.
3. Complete an attempt without using undo or reset.

Best scores and clean-route medals are retained independently, so medals can be earned across multiple attempts.

The chapter browser also exposes 33 `status: preview` courses: Powder (6), Ridges (5), Currents (5), Shifting Blocks (5), Fracture (5), and Mechanisms (7). Every pack has an independent unlock chain; Home progress and Continue remain scoped to Foundation. See [docs/DEVELOPER_PREVIEW_CURRICULUM.md](docs/DEVELOPER_PREVIEW_CURRICULUM.md) for selected routes, candidate provenance, mechanic contracts, the production-asset gap, and human review gates.

## Current MVP scope

### Included

- Home, chapter/course browser, gameplay, completion, and settings screens
- Twelve handcrafted, original courses spanning a deliberate range of solver-measured complexity
- Compact `.ice` level sources, an explicit `.icepack` progression manifest, and deterministically generated typed resources
- An offline seeded candidate factory with classic, Powder, ridges, currents, blocks, fracture, and four mechanism profiles; full-budget oversampling; full-state solver filtering; overlay-aware symmetry deduplication; deterministic ranking; JSON reports; and HTML contact sheets
- Swipe/touch input plus mouse-drag and keyboard development controls
- An optional four-direction control pad
- In-board route, stopping-point, and blocked-direction previews plus a confidence band for diagonal gestures
- Deterministic slide-until-blocked movement with continuous distance-based animation
- Ice, walls, crystals, Powder, ridges, currents, movable blocks, fragile ice, switches, gates, runes, seals, a start position, and a goal; Foundation uses only its published base vocabulary
- Move target, reset, step-by-step undo, hints, and blocked-move feedback
- Animated first-course swipe coaching and extra help after repeated blocked attempts
- Three-medal completion tracking with replay and next-course actions
- Procedurally generated slide, collision, undo, selection, and completion sounds
- Optional sound, haptics, reduced motion, direction buttons, swipe sensitivity, and post-clear Whiteout on eligible preview exams
- Platform-safe-area-aware overlays and layout code with comfortable desktop fallback margins
- Code-drawn aurora backdrop, translucent surfaces, semantic button treatments, and a scalable nine-icon control family
- Original generated Home/gameplay atmospheres, recessed board well, ice/Powder/wall materials, blocker/player/goal sprites, destination banners and mascot poses, and a portrait launch screen with documented prompts and provenance
- An opaque mascot-forward 1024 × 1024 application icon validated at launcher-thumbnail sizes
- Responsive square gameplay stage, course-first header, status strip, and three-action dock
- State-rich chapter and course cards showing publication boundary, current, locked, target, best, and medal information
- Version 2 local progress keyed by stable course IDs
- Automatic migration of the original three-course version 1 save format
- Reusable solver, catalog validator, and headless course-complexity report
- Dependency-free headless tests for gameplay rules and application flow
- Six isolated preview compilation units with global stable-ID validation and deterministic `--check` support

### Not included

- Combat, collectible creatures, NPCs, gyms, badges, or story systems
- Copied maps, sprites, music, names, or other assets from an existing game
- User accounts, cloud saves, leaderboards, multiplayer, ads, or purchases
- A visual level editor, runtime procedural generation, or live content delivery
- Export presets, signed mobile packages, store listings, analytics, or crash reporting
- Physical-device validation or formal player usability testing

## Settings and accessibility

The settings screen currently provides:

- Sound on/off
- Haptics on/off
- Reduced motion, which removes decorative pulsing, makes swipe coaching static, and snaps slides to their result
- Optional on-screen direction buttons
- Optional Whiteout on already-cleared eligible preview exams; the full board is revealed before visibility closes in
- High, standard, or low swipe sensitivity

Settings are stored in the same versioned local progress file. Haptics and safe-area behaviour depend on platform support and remain part of the physical-device validation milestone.

## Technical direction

- **Engine:** Godot 4.7
- **Working version:** `0.2.0-dev`
- **Renderer:** Mobile
- **Orientation:** Portrait-first, using a 720 × 1280 logical viewport and a 405 × 720 desktop preview window
- **Gameplay model:** Deterministic complete puzzle state—player, blocks, fractures, switches, gates, and runes—separated from presentation and tweening
- **Level content:** Plain-text `ice-level/1` and `/2` sources compiled into typed `IceLevelData` resources loaded through generated published or preview packs
- **Content validation:** Strict source/pack status boundaries, deterministic per-pack and cross-pack checks, full-state breadth-first solving, metadata, solution, target, size, and global-ID validation, plus mechanic-use filtering and overlay-aware rotation/reflection deduplication
- **Visuals:** Original generated environments, board materials, and sprites layered beneath code-authored gameplay state, previews, focus, and motion effects
- **Audio:** Small procedural feedback sounds generated at runtime
- **Persistence:** Local-only version 2 progress keyed by stable course IDs, staged replacement writes, and last-known-good backup recovery; gameplay remains available if saving fails

The working-title change deliberately retains the prototype's existing Godot user-data directory, so an installed update can still discover and migrate a version 1 `Ice Gym Game` save. Changing that compatibility path requires a separate migration plan.

The project is intentionally small and readable. Puzzle state, content, input interpretation, animation, feedback, UI, and persistence have separate responsibilities so rules can be exercised without rendering the full application.

## Getting started

1. Install [Godot 4.7](https://godotengine.org/download/). The project is pinned to the 4.7 feature set.
2. Import `project.godot` from this directory into the Godot Project Manager.
3. Open the project and press **F6** or **F5** to run it.

If the `godot` executable is available on `PATH`, launch from the repository root with:

```sh
godot --path .
```

On macOS, if Godot is installed in Applications but is not on `PATH`, replace `godot` in the commands below with `/Applications/Godot.app/Contents/MacOS/Godot`.

## Level factory

Published courses live in `content/levels/*.ice`; `content/packs/foundation.icepack` owns their shipping order. Preview sources live in mechanic-specific subdirectories with `ice-pack/2` manifests. `par_moves` and `solution` are solver-derived from complete puzzle state during compilation rather than copied by hand.

Compile source changes and then verify that generated resources are current:

```sh
godot --headless --path . --script res://tools/compile_levels.gd
godot --headless --path . --script res://tools/compile_levels.gd -- --check
godot --headless --path . --script res://tools/compile_preview_packs.gd -- --check
godot --headless --path . --script res://tools/compile_preview_packs.gd
godot --headless --path . --script res://tools/compile_preview_packs.gd -- --check
```

Generate an isolated, reproducible review batch without changing the campaign:

```sh
godot --headless --path . --script res://tools/generate_levels.gd -- \
  --seed=20260713 --count=24 --attempts-multiplier=20 \
  --min-width=7 --max-width=9 --min-height=7 --max-height=9 \
  --min-moves=6 --max-moves=10 --min-crystals=4 --max-crystals=12 \
  --unique-optimal=true --max-traps=2 --batch-id=mid_campaign
```

The generator evaluates the complete search budget, retains only the highest-ranked distinct survivors, and writes candidate `.ice` files, `report.json`, and `contact-sheet.html` beneath the ignored `content/candidates/` staging tree. Candidates and developer previews remain non-published until a human plays, documents, and explicitly promotes them. See [docs/LEVEL_FACTORY.md](docs/LEVEL_FACTORY.md) for the schemas, curation checklist, stable-ID rules, and full workflow. The staged mechanic ladder is recorded in [docs/MECHANIC_PROGRESSION.md](docs/MECHANIC_PROGRESSION.md), and the implemented preview curriculum is recorded in [docs/DEVELOPER_PREVIEW_CURRICULUM.md](docs/DEVELOPER_PREVIEW_CURRICULUM.md).

Generate Powder candidates only when the mechanic profile is explicit:

```sh
godot --headless --path . --script res://tools/generate_levels.gd -- \
  --seed=20260713 --mechanic=powder --count=24 --attempts-multiplier=40 \
  --min-width=6 --max-width=8 --min-height=6 --max-height=8 \
  --min-moves=3 --max-moves=7 --min-crystals=2 --max-crystals=8 \
  --min-powder-tiles=1 --max-powder-tiles=3 \
  --min-solution-powder-stops=1 --unique-optimal=true --max-traps=2 \
  --batch-id=powder_review
```

The selected shortest route must meet the requested Powder-stop count; randomly placed decorative Powder is not enough to survive the filter.

## Verification

Run the focused headless suites from the repository root:

```sh
godot --headless --path . --script res://tools/compile_levels.gd -- --check
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/progress_store_v2_tests.gd
godot --headless --path . --script res://tests/run_input_polish_tests.gd
godot --headless --path . --script res://tests/main_flow_tests.gd
godot --headless --path . --script res://tests/level_source_tests.gd
godot --headless --path . --script res://tests/level_candidate_generator_tests.gd
```

Current check counts:

| Suite | Checks |
| --- | ---: |
| Gameplay, complete-state mechanics, generated packs, catalog, solver, input, undo, and persistence | 192 |
| Progress v2, independent pack boundaries, migration, recovery, and saved settings | 47 |
| Input polish, generated base-art contracts, mechanic placeholder states, block preview/animation, Whiteout reveal, and reduced motion | 20 |
| Home, chapter/course browser, preview boundary, application flow, medals, settings, Whiteout gating, and Back flow | 65 |
| Level v1/v2 parsing, published/preview compilation, drift checks, pack counts, and global IDs | 70 |
| Seeded classic and advanced generation, full-state filters, ranking, overlay deduplication, and serialization | 159 |
| **Total** | **553** |

Generate the content-authoring report with:

```sh
godot --headless --path . --script res://tools/report_levels.gd
godot --headless --path . --script res://tools/report_levels.gd -- --all
```

The default report validates Foundation. `--all` validates all seven packs, prints each board's size, target, reachable full states, branching, optimal routes, traps, and one shortest route, and ends with `PASS: 45 courses across 7 pack(s) are valid.`

Render a deterministic design-review image without touching player progress:

```sh
godot --path . --script res://tools/capture_ui.gd -- --screen=gameplay --level=12 --output=/tmp/slipspire-gameplay.png
```

The capture tool supports `home`, `gameplay`, `tutorial`, `courses`, `settings`, and `completion`, plus optional `--pack`, `--level`, `--whiteout=true`, `--settle-ms`, `--width`, `--height`, `--dpad=true`, and `--preview=left|right|up|down` arguments. `--source=content/candidates/<batch>/<candidate>.ice` renders all v2 overlays from an unpublished source without adding it to the catalog. It requires a rendering display and closes automatically.

Run a short application startup smoke check with:

```sh
godot --headless --path . --quit-after 5
```

The smoke check proves that the project parses and starts headlessly. It does not replace an exported-build or physical-device test.

## Project structure

| Path | Responsibility |
| --- | --- |
| `scenes/main.tscn` | Home, chapter/course browser, gameplay HUD, settings, onboarding, controls, and completion UI |
| `scripts/main.gd` | Pack-aware navigation, course flow, medals, Whiteout gating, settings, reset, undo, and completion |
| `scripts/board_model.gd` | Canonical complete-state validation and transition model for every mechanic, failure, undo, and win state |
| `scripts/board_view.gd` | Generated board-material and sprite composition plus code-authored state and motion effects |
| `scripts/swipe_input.gd` | Touch, mouse, keyboard, direction preview, and ambiguous-drag handling |
| `scripts/game_feedback.gd` | Procedural audio and optional handheld vibration |
| `scripts/ui_backdrop.gd` | Code-drawn aurora, frost-grid, glow, and ambient background treatment |
| `scripts/safe_area_container.gd` | Platform-reported safe-area inset handling |
| `scripts/level_data.gd` | Typed Godot resource schema for a course |
| `scripts/level_pack_data.gd` | Typed ordered pack schema |
| `scripts/ice_level_source.gd` | Strict `.ice` and `.icepack` parser |
| `scripts/mechanic_codec.gd` | Canonical position, direction, group, and overlay record codec |
| `content/levels/` | Authoritative plain-text course sources |
| `content/packs/` | Explicit published and developer-preview progression manifests |
| `resources/levels/` | Deterministically compiled `.tres` course resources |
| `resources/packs/` | Deterministically compiled typed packs |
| `scripts/level_catalog.gd` | Pack-aware stable-ID lookup with Foundation compatibility defaults |
| `scripts/puzzle_solver.gd` | Complete-state breadth-first solver, replay, and complexity analysis |
| `scripts/level_candidate_generator.gd` | Seeded classic and advanced generation, mechanic-use filtering, transparent ranking, and overlay-aware symmetry deduplication |
| `scripts/level_validator.gd` | Catalog, metadata, target, solution, and mobile-size validation |
| `scripts/progress_store.gd` | Version 2 ID-based progress, staged save replacement, backup recovery, settings, and version 1 migration |
| `tools/compile_levels.gd` | Deterministic source compiler and drift checker |
| `tools/compile_preview_packs.gd` | Six-pack preview compiler, count contract, and global stable-ID preflight |
| `tools/generate_levels.gd` | Offline candidate-batch generator and review-artifact writer |
| `tools/report_levels.gd` | Headless content-validation and complexity report |
| `tools/capture_ui.gd` | Isolated deterministic PNG captures for interface review |
| `assets/art/` | Project-bound generated runtime art, visual concepts, prompts, and provenance |
| `assets/placeholders/mechanics/` | Explicit temporary state family for advanced mechanics and Whiteout |
| `docs/LEVEL_FACTORY.md` | Authoring schemas, generation, curation, promotion, and verification guide |
| `docs/MECHANIC_PROGRESSION.md` | Staged mechanic rules, architecture gates, and Powder curation cohorts |
| `docs/DEVELOPER_PREVIEW_CURRICULUM.md` | Preview course provenance, routes, asset gaps, commands, and human gates |
| `tests/run_tests.gd` | Main dependency-free gameplay test runner |
| `tests/progress_store_v2_tests.gd` | Save migration and stable-ID regression tests |
| `tests/run_input_polish_tests.gd` | Swipe-confidence and reduced-motion tests |
| `tests/main_flow_tests.gd` | Full-scene navigation and progression checks |
| `tests/level_source_tests.gd` | Parser, compiler, deterministic-output, and typed-pack tests |
| `tests/level_candidate_generator_tests.gd` | Candidate generation, filtering, ranking, deduplication, and serialization tests |

## Definition of done for a course

A course is ready when:

- it has a unique, stable lowercase ID and complete metadata;
- it contains exactly one valid start and goal;
- every wall, crystal, Powder tile, goal, and boundary produces the expected result;
- the solver proves it is completable and its target is the actual shortest route;
- its recorded solution replays successfully in exactly the target move count;
- its `.ice` assertions match current solver output and it has `status: published`;
- its permanent ID appears in the intended `.icepack` position;
- it fits the configured 3 × 3 to 10 × 10 mobile-readability boundary;
- reset and undo always return to valid states;
- its intended route has been checked through the application controls; and
- its layout, wording, and solution are original.

Before release, every course must additionally be checked on representative physical phones.

## Contributing

Keep changes focused, update [CHANGELOG.md](CHANGELOG.md) for player-visible behaviour, and add or update rule tests whenever movement, scoring, persistence, or input semantics change. Add or edit courses through their `.ice` sources, keep stable IDs unchanged after shipping, compile and check generated resources, and run the campaign report before considering content complete. Generated candidates are review material, not campaign content; follow [docs/LEVEL_FACTORY.md](docs/LEVEL_FACTORY.md) when promoting one.
