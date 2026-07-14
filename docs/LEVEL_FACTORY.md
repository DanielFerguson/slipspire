# Level Factory

## Purpose

The level factory is an offline authoring pipeline for producing, evaluating, and curating a larger library of Slipspire courses against the game's real runtime puzzle contract.

It has two complementary entry points:

- humans or coding agents can author concise `.ice` level files directly;
- a seeded generator can create a large, reproducible pool of candidate `.ice` files for review.

Both paths converge on the same parser, board model, solver, validator, compiler, and human promotion gate. The result that ships is still a curated set of typed Godot resources in an explicitly ordered pack.

Two rules are fundamental:

> A solver-valid level is not necessarily human-balanced, understandable, original, or fun.

> Generated candidates never auto-ship. A human must review and explicitly promote every generated course.

## Goals

- Make a board easy to read, write, diff, copy, and generate as plain text.
- Keep one authoritative authoring source for metadata, geometry, and author assertions.
- Reuse the real `IceBoardModel`, `IcePuzzleSolver`, and `IceLevelValidator` rather than duplicating gameplay rules in tooling.
- Derive targets and recorded solutions from the solver instead of transcribing them by hand.
- Make generation reproducible with a seed and an explicit option set.
- Oversample, reject, rank, and deduplicate candidates before asking a human to spend time on them.
- Support explicit mechanic profiles without changing classic seeded generation invisibly.
- Preserve stable level identity, ordered progression, and save compatibility.
- Scale beyond one flat campaign by supporting multiple explicit packs.
- Keep generated output out of a shipping pack until it passes a deliberate curation gate.

## Non-goals

- Runtime or per-playthrough procedural generation.
- Automatic publication based on a solver score.
- Treating shortest-route length or any aggregate score as a substitute for playtesting.
- Replacing the current movement, rendering, input, undo, medal, or persistence rules.
- Automatically publishing advanced mechanics or treating implementation correctness as playtest approval.
- Using a Godot `TileMap`, coordinate lists, or a binary format as the authoring source.
- Generating final names, hints, campaign order, or teaching intent without human review.

## Preserve the current runtime

`.ice` and `.icepack` are authoring formats. Gameplay does not parse them and does not generate boards.

The compiler is the boundary between authoring and runtime:

```text
content/levels/*.ice
          +
content/packs/*.icepack
          |
          v
 tools/compile_levels.gd
          |
          +--> resources/levels/*.tres
          +--> resources/packs/*.tres
                         |
                         v
        existing typed-resource runtime
                         |
                         v
 IceLevelData -> Dictionary -> IceBoardModel -> IceBoardView
```

Compiled levels retain the current `IceLevelData` fields:

- `id`
- `display_name`
- `hint`
- `par_moves`
- `solution`
- `grid`
- `ridges`, `currents`, and `blocks`
- `pressure_switches`, `toggle_switches`, and `gates`
- `runes` and `goal_requires`
- `whiteout`

`par_moves` and `solution` are supplied by the real solver during compilation. The board model continues to receive the same runtime dictionary, and the renderer continues to draw from the board model. Authoring-only data such as tags, status, and generator provenance does not need to enter gameplay resources or save data.

The generated `.tres` files are build artifacts. Do not hand-edit them; change their `.ice` source and compile again.

## Source layout

The expected layout is:

```text
content/
  levels/
    01_first_glide.ice
    02_goal_glide.ice
    powder/
    ridges/
    currents/
    shifting/
    fracture/
    mechanisms/
    ...
  packs/
    foundation.icepack
    powder.icepack
    ...
resources/
  levels/
    01_first_glide.tres
    02_goal_glide.tres
    powder/
    ...
    ...
  packs/
    foundation.tres
    powder.tres
    ...
```

The `.icepack` file, not the numeric filename prefix or directory order, is authoritative for course order. Numbered source filenames are still useful for browsing and review. Compilation preserves a level source's basename when writing its `.tres` resource.

Candidate runs use a separate staging area and are not placed in a published pack. See [Candidate staging](#candidate-staging).

## `.ice` level format

An `.ice` file contains a metadata header, a line containing exactly `---`, and literal grid rows.

```text
schema: ice-level/1
id: crystal_weave
name: Crystal Weave
hint: Read the crystal chain one landing at a time.
tags: crystal_brake, long_chain, reorientation
expect_moves: 10
expect_optimal_routes: 1
expect_max_traps: 0
status: published
generator_seed: 2026071301
---
#########
#O......#
#.SO....#
#......O#
#.O..O..#
#OO.O...#
#.G.O...#
#...O...#
#########
```

Header lines split on the first colon, so a value such as a hint may contain additional colons. Keys and values are trimmed. Grid rows after `---` are literal: do not indent, quote, comma-separate, or trim them. Spaces are valid void tiles and therefore significant.

### Fields

| Field | Required | Meaning |
| --- | --- | --- |
| `schema` | Yes | `ice-level/1` for the classic/Powder grid contract or `ice-level/2` when advanced overlays or Whiteout are present. |
| `id` | Yes | Stable lowercase snake-case identity used by progression and saves after publication. |
| `name` | Yes | Player-facing course name. |
| `hint` | Yes | Player-facing hint. Candidate placeholders must be replaced during curation. |
| `tags` | No | Comma-separated authoring and curriculum labels. They are source-only. |
| `expect_moves` | No | Assertion that the solver's shortest route has exactly this many moves. |
| `expect_optimal_routes` | No | Assertion that the solver finds exactly this many shortest routes. |
| `expect_max_traps` | No | Assertion that reachable trap states do not exceed this number. |
| `status` | No | `draft`, `candidate`, `preview`, or `published`; omitted status normalizes to `draft`. Pack members must match their pack's explicit status. |
| `generator_seed` | No | Integer provenance for a generated layout. It is source-only and does not make the level published. |

`id`, `name`, `hint`, tags, assertions, status, provenance, and the grid are authored source. Solver metrics are derived facts.

### Tile legend

| Tile | Meaning | Traversable | Stops a slide |
| --- | --- | ---: | ---: |
| `#` | Wall | No | Yes |
| `.` | Open ice | Yes | No |
| `O` | Crystal obstacle | No | Yes |
| `P` | Powder snow | Yes | Yes, immediately upon entry |
| `F` | Fresh fragile ice | Yes | No; crossing cracks it after the move |
| `S` | Start on ice | Yes | No |
| `G` | Goal on ice | Yes | Completes the course immediately |
| space | Void or cut-out | No | Yes |

The board boundary also stops a slide. Each grid must be rectangular, contain exactly one `S` and one `G`, use only the tile alphabet above, and remain within the board-size limits enforced by `IceLevelValidator`.

### `ice-level/2` mechanic overlays

Advanced mechanics use metadata overlays so the base ASCII grid remains readable and cells can retain their ordinary ice meaning. Records are semicolon-separated and coordinates use zero-based `x,y` positions.

| Field | Record form | Meaning |
| --- | --- | --- |
| `ridges` | `x,y,D` | Directional edge on an ice cell; `D` is `U`, `R`, `D`, or `L`. |
| `currents` | `x,y,D` | Turn the current action to `D` when entered. |
| `blocks` | `x,y` | Initial position of a movable sliding block. |
| `pressure_switches` | `group@x,y` | Landing holds the linked gate group open. |
| `toggle_switches` | `group@x,y` | Crossing toggles the linked gate group. |
| `gates` | `group@x,y` | Traversable only while its group is open. |
| `runes` | `rune_id@x,y` | Collectible seal requirement. |
| `goal_requires` | `rune_id, ...` | Rune identities required before the goal completes. |
| `whiteout` | `true` or `false` | Marks a course as eligible for the post-clear visibility challenge. |

Overlay coordinates must target ordinary `.` ice, may not overlap, and must form valid linked groups. Direction and group identifiers are canonicalized by `IceMechanicCodec`. `ice-level/1` rejects these fields rather than silently changing its semantics.

### Powder movement contract

Powder is permanent, state-free terrain. A slide enters the first `P`, includes that cell in its path, and stops there. The next move leaves the Powder tile normally. Landing on Powder counts as one ordinary valid move, and undo restores the previous position exactly as it does for an ice-to-ice slide.

Entering `G` still completes immediately. The one-character grid intentionally cannot combine Powder with `S` or `G`. Because Powder never changes, player position remains the complete solver and undo state; breakable floor and movable blocks do not share that property.

The published Foundation sources contain no Powder. Adding `P` to the format and runtime therefore leaves all 12 Foundation resources, routes, and saves unchanged while candidate courses are evaluated separately.

### Derived facts and author assertions

The compiler runs `IcePuzzleSolver.analyze()` against the complete parsed level and derives:

- whether the board is solvable;
- shortest move count;
- one replayable shortest solution;
- number of shortest solutions;
- reachable stopping states;
- legal transition count and average branching;
- trap states and terminal dead ends;
- maximum state distance.

The BFS key serializes the full canonical state: player position, sorted movable-block positions, cracked fragile cells, toggled and pressure-held gate groups, and collected runes. Play, preview, replay, undo, and solving all call the same board transition. Multi-segment currents and failure events therefore cannot drift between runtime and authoring tools.

The compiled runtime fields map as follows:

| Runtime field | Source |
| --- | --- |
| `id` | `.ice` `id` |
| `display_name` | `.ice` `name` |
| `hint` | `.ice` `hint` |
| `grid` | Literal `.ice` grid |
| mechanic overlays and `whiteout` | `.ice` v2 metadata |
| `par_moves` | Derived shortest move count |
| `solution` | Derived shortest solution |

An `expect_*` field never overrides a derived value. It is an assertion that causes compilation to fail when the solver result disagrees. This distinction prevents stale, hand-copied targets from silently becoming runtime truth.

Published levels should normally pin all three assertions. Candidates may initially omit them because their metrics are still being explored. Promotion records the accepted facts so later movement-rule or layout changes produce an obvious failure.

## `.icepack` pack format

An `.icepack` is a small ordered manifest. Its header is followed by `---` and one level ID per nonblank line.

```text
schema: ice-pack/1
id: foundation
name: Foundation Campaign
---
first_glide
goal_glide
first_drift
brake_line
cold_corners
```

A developer-preview pack uses an explicit status boundary:

```text
schema: ice-pack/2
id: ridges
name: Ridges
status: preview
---
ridge_low_side
ridge_two_faces
```

### Pack fields

| Field | Required | Meaning |
| --- | --- | --- |
| `schema` | Yes | `ice-pack/1` for the published compatibility contract or `ice-pack/2` for an explicit `preview`/`published` status. |
| `id` | Yes | Stable pack identity. |
| `name` | Yes | Player-facing or author-facing pack name. |
| `status` | v2 | `preview` or `published`; v2 defaults to `preview`. |

The body is the exact progression order. Every listed ID must resolve to exactly one `.ice` source, IDs may not repeat, and every member's level status must match the pack status. A directory scan must never decide shipping order.

## Compile and check

The expected compiler tool is `tools/compile_levels.gd`. It handles both compilation and drift checking; there is no separate check implementation.

Compile the default source directory and Foundation pack:

```sh
godot --headless --path . --script res://tools/compile_levels.gd
```

The defaults are:

- source directory: `res://content/levels`
- pack source: `res://content/packs/foundation.icepack`
- level output directory: `res://resources/levels`
- pack output: `res://resources/packs/foundation.tres`

Check that committed outputs are exactly what a clean deterministic compile would produce, without writing:

```sh
godot --headless --path . --script res://tools/compile_levels.gd -- --check
```

The supported path overrides are:

```sh
--source-dir=<path>
--pack=<path>
--level-output-dir=<path>
--pack-output=<path>
```

For example, an isolated fixture check can use:

```sh
godot --headless --path . --script res://tools/compile_levels.gd -- \
  --check \
  --source-dir=res://tests/fixtures/level_factory/levels \
  --pack=res://tests/fixtures/level_factory/test.icepack \
  --level-output-dir=res://tests/fixtures/level_factory/expected_levels \
  --pack-output=res://tests/fixtures/level_factory/expected_pack.tres
```

Unknown flags must fail rather than being silently ignored. Compilation must also fail on malformed schemas, invalid grids, duplicate IDs, unresolved pack members, pack/level status mismatches, unsolvable boards, or failed `expect_*` assertions.

Foundation stays an independent shipping compilation unit. Compile or check all six developer-preview units with global-ID and requested-course-count validation:

```sh
godot --headless --path . --script res://tools/compile_preview_packs.gd
godot --headless --path . --script res://tools/compile_preview_packs.gd -- --check
```

## Seeded candidate generation

The expected generator command is `tools/generate_levels.gd`, backed by the reusable `scripts/level_candidate_generator.gd`. It is an offline authoring tool, not a runtime dependency.

A representative classic command is:

```sh
godot --headless --path . --script res://tools/generate_levels.gd -- \
  --seed=20260713 \
  --count=24 \
  --attempts-multiplier=20 \
  --min-width=7 \
  --max-width=9 \
  --min-height=7 \
  --max-height=9 \
  --min-moves=6 \
  --max-moves=10 \
  --min-crystals=4 \
  --max-crystals=12 \
  --unique-optimal=true \
  --max-traps=2 \
  --batch-id=20260713_mid_campaign
```

Powder generation is an explicit profile. It places `P` tiles and can reject candidates whose selected shortest route does not actually stop on enough of them:

```sh
godot --headless --path . --script res://tools/generate_levels.gd -- \
  --seed=20260713 \
  --mechanic=powder \
  --count=24 \
  --attempts-multiplier=40 \
  --min-width=6 \
  --max-width=8 \
  --min-height=6 \
  --max-height=8 \
  --min-moves=3 \
  --max-moves=7 \
  --min-crystals=2 \
  --max-crystals=8 \
  --min-powder-tiles=1 \
  --max-powder-tiles=3 \
  --min-solution-powder-stops=1 \
  --unique-optimal=true \
  --max-traps=2 \
  --batch-id=20260713_powder_review
```

The public options are:

- required deterministic seed;
- desired retained candidate count;
- attempts multiplier, defaulting to `20`;
- minimum and maximum width and height;
- minimum and maximum crystal counts;
- minimum and maximum shortest-route length;
- optional unique-optimal-route requirement;
- maximum trap count;
- mechanic profile: `classic`, `powder`, `ridges`, `currents`, `blocks`, `fracture`, or `mechanisms`;
- Powder-only minimum and maximum `P` tile counts;
- Powder-only minimum stops made by the solver's selected shortest route;
- advanced-profile minimum and maximum mechanic feature counts;
- advanced-profile minimum selected-route mechanic events;
- `pressure`, `toggle`, `seal`, or `combined` mechanism mode;
- optional Whiteout eligibility on retained sources;
- optional batch ID, which determines the staging directory name.

Powder bounds are rejected unless `--mechanic=powder` is present. Advanced feature/event bounds require an advanced profile, and mechanism mode requires `--mechanic=mechanisms`. Invalid profiles, negative bounds, inverted ranges, and impossible usage requirements fail rather than being silently normalized. The classic path consumes the same seeded random values it did before mechanic profiles existed.

Unknown flags must fail. The generator may gain new hard constraints over time, but additions must remain explicit in the command and recorded report rather than changing a run invisibly.

The same generator version, seed, option set, and solver rules must produce the same ordered output. Candidate ordering uses deterministic tie-breakers rather than dictionary iteration or filesystem order.

### Twenty-times oversampling

The generator does not stop as soon as it has created the requested number of syntactically valid boards. For a requested retained count of `N`, the default multiplier evaluates:

```text
raw candidate budget = N * 20
```

For example, `--count=24 --attempts-multiplier=20` evaluates at least 480 raw layouts and stages at most the best 24 distinct survivors. If hard filters leave too few survivors, the run reports the shortfall; it must not relax constraints silently.

Twenty times is the default baseline, not a quality guarantee. The CLI allows an explicit lower value for fast experiments, while sparse constraint bands or mechanic-usage requirements may need a higher multiplier.

This search budget is separate from the human curation ratio. If a pack needs 10 publishable courses, request roughly 100–200 retained candidates across appropriately constrained runs, then curate those down to 10. The factory cannot know the eventual publish count on its own.

### Tasking Codex with a batch

State the number of retained review candidates, mechanic profile, difficulty bands, board sizes, route bounds, crystal and Powder bounds, required Powder stops, uniqueness rule, trap tolerance, and whether promotion is allowed. A useful classic request is:

> Generate 120 staged candidates in three reproducible batches: 40 targets at 4–6 moves, 40 at 7–9, and 40 at 10–12. Use 7×7–10×10 boards, one optimal route, no more than two traps, and the default 20× search budget. Run the generator and tests, then give me the report and contact-sheet paths. Do not promote anything into the campaign.

That produces review material, not 120 promised publishable courses. After human review, a separate request can name and promote selected candidates into a chosen pack while preserving stable IDs and rerunning all gates.

For a Powder batch, narrow route bands are preferable because the current ranking still values longer routes within the requested range. Requiring one optimal route makes `selected_solution_powder_stops` unambiguous; with multiple optimal routes, the metric describes the recorded route rather than proving that every optimal route uses Powder.

## Candidate pipeline

Every raw layout follows this pipeline:

### 1. Generate

Use the seeded random stream and declared geometry/obstacle bounds to create a rectangular ASCII grid with one start and one goal. The selected profile then places Powder, directional overlays, block positions, fragile terrain, or linked mechanisms in a fixed allocation order. Every result still passes through the same downstream checks.

### 2. Parse and structurally validate

Reject malformed shapes, illegal tiles, duplicate or missing start/goal tiles, and out-of-range board sizes before solver work.

### 3. Solve

Run the real `IcePuzzleSolver` through the real board model. Record the full analysis and replay the selected shortest solution. Never use an approximate movement implementation in the generator.

### 4. Hard-filter

The generator rejects invalid or unsolvable boards, shortest routes outside the requested move band, unwanted multiple optimal routes, and boards above the trap limit. Powder runs enforce selected-route Powder stops. Advanced runs enforce feature capacity and selected-solution mechanic events. Hard filters are pass/fail and appear in the run report.

### 5. Score

Score survivors for review priority rather than publication. Keep `rank_components` visible instead of exposing only one opaque number. Classic candidates use solver-complexity signals with penalties for traps, terminal dead ends, and multiple optimal routes. Powder candidates additionally reward distinct Powder tiles used by the selected route and penalize unused Powder, so decorative mechanic density does not outrank meaningful use. Useful future components include:

- distance from the centre of the requested move band;
- preferred optimal-route count;
- useful reachable-state count;
- branching-band fit;
- trap and terminal-dead-end penalties;
- blocker economy and unused-space penalties;
- visual legibility and asymmetry preferences;
- novelty against already published and same-run boards;
- diversity relative to candidates already retained for the run.

The score is a triage aid. It is not a human difficulty rating.

### 6. Deduplicate

Canonicalize each grid across rotations and reflections, including transformed start/goal positions and every overlay coordinate and direction. The generator compares fingerprints against earlier survivors in the same run. A future corpus-aware extension should also compare against previously staged candidates and every published level.

Exact symmetry duplicates are removed. The initial generator does not detect near-duplicates such as the same stopping-state graph with cosmetic blocker changes; a later novelty pass should remove or heavily down-rank them. After score and shortest-move comparisons, deterministic fingerprint order provides the final tie-break.

### 7. Stage

Write only the highest-ranked distinct survivors, their metrics, and the complete run provenance. Do not modify a published `.icepack`, compiled resources, the runtime catalog, or player saves.

## Candidate staging

Each generation run gets an isolated directory, for example:

```text
content/candidates/20260713_mid_campaign/
  20260713_mid_campaign_001.ice
  20260713_mid_campaign_002.ice
  report.json
  contact-sheet.html
```

`report.json` should record:

- generator and schema versions;
- seed and complete normalized option set;
- raw attempt budget, survivor, retained, shortfall, and per-reason rejection counts;
- warnings when the requested retained count is not met;
- each retained candidate's rank, score and components, symmetry fingerprint, source path, board, solver metrics, and mechanic features.

The initial generator deduplicates only within its current run, so it does not claim a published-corpus fingerprint. Corpus-aware novelty checks are a future extension and must become explicit report fields when implemented.

The deterministic `contact-sheet.html` provides a compact visual review surface for the staged boards and their principal metrics. Powder sheets also show tile count, selected-route stops, and distinct Powder tiles used. It is an authoring artifact and must not imply approval.

Each generated `.ice` must use `status: candidate`, include its `generator_seed`, and use a clearly provisional ID, name, and hint. Powder candidates include the `powder` tag. A candidate directory is a review queue, not a content pack.

The staging tree is ignored by version control. Candidate artifacts may be retained for a local review session or copied deliberately into a separate review artifact, but only promoted sources belong in a published pack. Deleting a staging run must have no effect on compiled gameplay content.

## Human curation checklist

A human reviewer must play every candidate being considered for promotion. At minimum, check:

- The level communicates a readable set of stopping points at phone scale.
- The route is understandable after discovery, not merely solver-reachable.
- The intended insight differs meaningfully from nearby courses in the pack.
- The opening options are not dominated by one obvious move unless this is intentional teaching.
- The route does not rely on visually ambiguous voids, cramped blockers, or accidental misreads.
- Traps and false routes feel deliberate rather than arbitrary punishment.
- The shortest solution is satisfying, and a non-optimal first clear remains plausible.
- The board is not a rotation, reflection, light reskin, or recognizable copy of existing content.
- The level's difficulty fits its intended neighbours when played without seeing the solution.
- Its final name and hint are concise, original, and useful without giving away the route.
- Tags describe the actual teaching purpose or route pattern.
- Every Powder tile is visually legible, and unused Powder is intentional rather than decorative noise.
- The route depends on understandable Powder landings rather than a solver-only accident.
- The grid has been tried through the application's supported controls, including reset and undo.
- Large boards remain legible on a representative compact phone before release.

Solver metrics can establish correctness and help compare candidates. They cannot establish onboarding quality, perceived difficulty, fairness, originality, or fun.

## Promote a candidate into a pack

Promotion is a deliberate source change:

1. Select one staged candidate after hands-on review.
2. Copy it into the source directory owned by the intended pack, with a useful source filename.
3. Assign its permanent globally unique lowercase snake-case `id`.
4. Rename the source so its basename ends in that permanent ID, for example `13_aurora_bend.ice` for `aurora_bend`.
5. Replace the provisional name and hint.
6. Review tags and retain `generator_seed` when provenance is useful.
7. Set `expect_moves`, `expect_optimal_routes`, and `expect_max_traps` to the accepted solver results.
8. Change `status` from `candidate` to `published`.
9. Add its ID at the intended position in exactly one `.icepack`.
10. Compile, run check mode, run the campaign report and automated suites, and play the compiled level in the application.
11. Review save and progression effects before merging or releasing it.

No generator command may perform steps 3 through 9 automatically. In particular, generation must never append IDs to a published `.icepack` or set `status: published`.

## Stable IDs and save compatibility

The level ID is the persistence contract once a level ships.

- Candidate IDs are provisional because candidates cannot appear in saves.
- Assign the final ID during promotion and never rename it after release.
- IDs must be globally unique across all published packs, not merely unique inside one pack.
- Never reuse a removed level's ID for a different board.
- Reordering or inserting published levels is compatible with the current ID-based progress model, subject to intended unlock behaviour.
- Changing only a typo in a name or hint can retain the ID.
- A material grid, rule, or target change can make existing best scores and medals misleading. Prefer a new ID, or design and test an explicit migration.
- Removing a level must not cause its saved identity to attach to another level.
- Pack IDs should also remain stable once pack-aware progress or navigation ships.

Generated seeds are provenance, not identity. Regenerating seed `42` with a different generator version or option set does not prove that the result is the same level.

## Scaling with packs

A plethora of levels should not become one enormous flat campaign.

Use `.icepack` manifests for bounded, curated sequences such as a foundation course, an advanced course, or a mechanic-specific collection. Packs provide:

- explicit order and teaching progression;
- a practical review and release unit;
- smaller selection surfaces;
- room for different difficulty bands and curation rules;
- deterministic compilation without relying on filenames.

The base compiler treats one source directory and one selected `.icepack` as a closed compilation unit: every source matching that pack's status in the directory must appear in the pack. `tools/compile_preview_packs.gd` preflights Foundation plus all six preview units before writing, validates IDs globally, enforces the requested 33-course curriculum, and then compiles each unit independently.

Preview compilation units use isolated paths:

```text
content/levels/powder/*.ice
content/packs/powder.icepack
resources/levels/powder/*.tres
resources/packs/powder.tres
```

It can be compiled independently with:

```sh
godot --headless --path . --script res://tools/compile_levels.gd -- \
  --source-dir=res://content/levels/powder \
  --pack=res://content/packs/powder.icepack \
  --level-output-dir=res://resources/levels/powder \
  --pack-output=res://resources/packs/powder.tres
```

These paths contain `status: preview` material and do not become published merely because they compile. The chapter browser visibly distinguishes Foundation from preview work. Progress remains keyed by globally unique level IDs, while explicit pack boundaries make each chapter an independent unlock chain. Home progress and Continue remain Foundation-only. Migration and full-scene tests cover this separation.

A published level should ordinarily belong to one progression pack. If reuse is later required, define its unlock and medal semantics explicitly rather than duplicating the source or ID.

## Verification

For an authoring-only change, the minimum automated gate is:

```sh
godot --headless --path . --script res://tools/compile_levels.gd
godot --headless --path . --script res://tools/compile_levels.gd -- --check
godot --headless --path . --script res://tools/compile_preview_packs.gd
godot --headless --path . --script res://tools/compile_preview_packs.gd -- --check
godot --headless --path . --script res://tools/report_levels.gd
godot --headless --path . --script res://tools/report_levels.gd -- --all
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/progress_store_v2_tests.gd
godot --headless --path . --script res://tests/run_input_polish_tests.gd
godot --headless --path . --script res://tests/main_flow_tests.gd
godot --headless --path . --script res://tests/level_source_tests.gd
godot --headless --path . --script res://tests/level_candidate_generator_tests.gd
godot --headless --path . --quit-after 5
```

Check mode is suitable for CI: it performs no writes, fails when expected level or selected-pack outputs are missing or stale, and rejects extra `.tres` files in the configured level-output directory. It does not reject other pack files beside the selected pack because those may belong to separate explicit compilation units.

Render an unpublished candidate in the real gameplay board without adding it to the catalog:

```sh
godot --path . --script res://tools/capture_ui.gd -- \
  --screen=gameplay \
  --source=content/candidates/<batch>/<candidate>.ice \
  --preview=right \
  --output=/tmp/slipspire-candidate.png
```

This is a visual review aid, not promotion. It requires a rendering display and does not modify player progress.

Render an integrated preview pack or post-clear Whiteout state:

```sh
godot --path . --script res://tools/capture_ui.gd -- \
  --screen=gameplay --pack=fracture --level=4 \
  --output=/tmp/slipspire-fracture.png

godot --path . --script res://tools/capture_ui.gd -- \
  --screen=gameplay --pack=mechanisms --level=7 \
  --whiteout=true --settle-ms=1800 \
  --output=/tmp/slipspire-whiteout.png
```

Before release, also:

- inspect the source and compiled diff;
- confirm the pack's explicit order;
- play every newly promoted level through the real application flow;
- verify expected unlocking, best score, medals, replay, and next-course behaviour;
- exercise representative physical phones, especially for 9×9 and 10×10 boards;
- run a structured playtest against neighbouring courses in the pack.

Passing this verification proves that content is structurally valid, solver-consistent, compiled deterministically, and integrated correctly. It still does not prove that the content is human-balanced; that conclusion requires observed play.
