# Roadmap

This roadmap takes Slipspire from the completed Foundation Campaign in `0.2.0-dev` to a tested mobile release candidate. Milestones are ordered so physical input evidence and player behaviour drive later content and mechanic decisions.

## Status legend

- **Complete** — implemented and covered by the milestone's current verification gate.
- **In progress** — implementation or validation has started, but the gate is not yet met.
- **Planned** — agreed next work that has not yet started.
- **Later** — intentionally outside the current MVP path.

## Product contract

Slipspire is an original portrait puzzle game in which each cardinal action slides the character across a grid until blocked, redirected, or stopped by authored terrain. The published Foundation Campaign uses walls, crystals, and board boundaries. Six opt-in developer-preview chapters now exercise Powder, one-way ridges, currents, movable blocks, fragile ice, linked mechanisms, goal seals, and post-clear Whiteout without changing Foundation's release boundary.

The current MVP should answer five questions:

1. Does sliding feel predictable and responsive on a physical phone?
2. Can a first-time player understand the rule through the opening courses without outside explanation?
3. Does the 1-to-15-move campaign provide a satisfying difficulty curve for real players, not only the solver?
4. Are the campaign map, medals, hints, and settings enough motivation and support for replay?
5. Is the core enjoyable enough to justify production art, music, and additional mechanics?

## Milestone overview

| Milestone | Outcome | Status |
| --- | --- | --- |
| M0 — Product definition | A scoped, original product with an unambiguous rules contract | Complete |
| M1 — Playable prototype | Deterministic sliding and the original three-course loop work | Complete |
| M2 — Foundation Campaign | A maintainable 12-course campaign and content pipeline are implemented | Complete |
| M3 — Progression and mobile UX foundation | Navigation, medals, onboarding, feedback, and options are implemented | Complete |
| M4 — Physical-device validation | Touch, layout, feedback, persistence, and performance are proven on hardware | Planned |
| M5 — Structured playtest and balance | The campaign and Powder prototype are tuned using observed player behaviour | In progress |
| M6 — MVP release candidate | Clean builds pass automated, manual, export, and originality gates | Planned |

M2 and M3 are complete at the implementation and headless-verification level. They do not imply that the app has been validated on physical mobile hardware. M4 remains the next release-critical milestone.

## M0 — Product definition

**Outcome:** Work can proceed without re-deciding the product on every change.

### Deliverables

- [x] Godot 4.7 project configured for the Mobile renderer and portrait orientation
- [x] Core loop and movement contract documented
- [x] MVP inclusions and explicit non-goals documented
- [x] Originality and intellectual-property boundary documented
- [x] Puzzle logic separated from scene rendering
- [x] Ordered implementation roadmap and changelog created

### Gate

- Movement, input, completion, reset, undo, and scoring rules have one written definition.
- The implementation does not require third-party or copied game assets.

## M1 — Playable prototype

**Outcome:** Three original courses can be played from launch through completion with deterministic results.

### Deliverables

- [x] Rectangular grid model with start, ice, walls, crystals, and goal cells
- [x] Cardinal slide resolution calculated before animation
- [x] Blocked moves rejected without changing the move counter
- [x] Input locked during an active slide
- [x] Touch swipes, mouse drags, arrow keys, and WASD controls
- [x] Reset and step-by-step undo with correct disabled states
- [x] Completion, replay, next-course, and final-course flows
- [x] Original three-course prototype campaign
- [x] Version 1 local unlock and best-score persistence
- [x] Focused headless movement, input, undo, persistence, and solver tests

### Gate

- Identical board state and direction always produce the same destination.
- No valid move can place the character in a solid or out-of-bounds cell.
- The three original courses are solver-verified and complete through the desktop application flow.

## M2 — Foundation Campaign

**Outcome:** A larger campaign can be authored, reordered, checked, and extended without coupling content to gameplay code or corrupting saved progress.

### Deliverables

- [x] Replace inline course dictionaries with typed `IceLevelData` resources
- [x] Add a stable-ID, ordered campaign manifest
- [x] Expand the campaign from three to 12 original courses
- [x] Build a difficulty curve from one-move instruction to a 15-move capstone
- [x] Keep authored boards within the configured 3 × 3 to 10 × 10 readability boundary
- [x] Extract a reusable breadth-first puzzle solver
- [x] Report shortest route, optimal-route count, reachable states, branching, traps, and dead ends
- [x] Validate unique IDs, metadata, board shape, solvability, target moves, and recorded solutions
- [x] Add a headless authoring report for the complete campaign
- [x] Add compact `.ice` course sources and a strict parser for AI- and human-friendly ASCII authoring
- [x] Derive targets and recorded solutions through a deterministic compiler instead of hand-copying them
- [x] Move shipping order into an explicit `.icepack` manifest compiled to a typed pack resource
- [x] Load the Foundation Campaign through the generated pack while preserving its stable IDs and order
- [x] Add a seeded offline candidate factory with a complete 20× search budget, solver filters, symmetry deduplication, deterministic ranking, JSON reports, and HTML contact sheets
- [x] Add an opt-in Powder profile with explicit tile bounds, selected-route mechanic-use filtering, transparent ranking components, and classic-seed parity protection
- [x] Keep candidate batches outside the runtime catalog and require explicit human curation and promotion
- [x] Document source schemas, generation, curation, promotion, pack, save-compatibility, and verification rules
- [x] Introduce version 2 progress keyed by stable course IDs
- [x] Migrate the original three-course version 1 save format without changing course identity
- [x] Ignore removed or malformed saved IDs and settings safely
- [x] Stage save replacements and recover malformed canonical progress from a last-known-good backup
- [x] Add `ice-level/2` overlays and `ice-pack/2` preview status without changing Foundation's byte-stable resources
- [x] Build a complete-state transition boundary shared by play, preview, undo, replay, solver, compiler, and generator
- [x] Compile six isolated preview packs with global stable-ID and requested-course-count validation

### Gate

- The validator accepts all 12 typed course resources.
- Every recorded solution reaches its goal in the declared shortest move count.
- Inserting or reordering resources preserves compatible current-course, unlock, completion, best-score, clean-route, and settings data by ID.
- A clean compiler check proves that published `.ice` sources, typed resources, and the Foundation pack are synchronized.
- Source/compiler and candidate-generator regression suites pass independently of gameplay rendering.
- The default report validates Foundation, and the full report ends with `PASS: 45 courses across 7 pack(s) are valid.`

## M3 — Progression and mobile UX foundation

**Outcome:** The implementation contains a coherent campaign shell and practical control options before device testing begins.

### Deliverables

- [x] Home screen with start/continue progress summary
- [x] Campaign map with locked, unlocked, cleared, best, target, and medal states
- [x] Completion flow with replay, next-course, and campaign-map actions
- [x] Three medal conditions: clear, target score, and clean route
- [x] Track clean routes separately from move count and retain earned medals
- [x] Animated first-course swipe coaching
- [x] Progressive hint presentation and extra guidance after repeated blocked attempts
- [x] Continuous, distance-based slide animation rather than per-cell easing
- [x] Visible direction preview for confidently classified drags
- [x] Axis-confidence band that ignores ambiguous near-diagonal releases
- [x] Settings for sound, haptics, reduced motion, direction buttons, and swipe sensitivity
- [x] Procedural slide, blocked, undo, selection, and completion feedback sounds
- [x] Optional handheld vibration for blocked and completion feedback
- [x] Platform-safe-area-aware container with desktop fallback padding
- [x] Responsive one- or two-column campaign layout for compact safe-area widths
- [x] Android/system Back navigation across completion, gameplay, campaign, and settings screens
- [x] Original aurora-and-glass visual system shared by gameplay and destination screens
- [x] Original generated board well, tile materials, blocker/player/goal sprites, destination illustrations, app icon, and launch screen
- [x] Scalable icon family for navigation, actions, and optional direction controls
- [x] Course-first gameplay header, square board stage, status strip, and three-action dock
- [x] In-board route, stopping-point, and blocked-direction swipe previews
- [x] State-rich course cards plus labelled completion medals and a clear forward action
- [x] Safe-area wrappers for onboarding and completion overlays
- [x] Full-scene checks for home, campaign map, onboarding, medals, unlocking, and settings
- [x] Add a chapter browser that separates published Foundation from six developer-preview packs
- [x] Keep per-pack unlock chains independent while retaining Foundation-only Home progress and Continue
- [x] Add saved, post-clear-only Whiteout eligibility and first-clear protection

### Gate

- The six focused headless suites pass their current 553 checks across complete-state gameplay, application flow, persistence, source compilation, and candidate generation.
- The application starts headlessly without parse, scene-loading, or runtime script errors.
- A fresh save starts on Home with only course one unlocked.
- Completing course one awards the expected medals and unlocks course two by stable ID.
- Settings apply immediately and persist through the version 2 save.

## M4 — Physical-device validation

**Outcome:** The same exported build remains readable, responsive, and recoverable across realistic phone conditions.

### Deliverables

- [ ] Add Android and iOS export presets suitable for development installs
- [ ] Export, install, and launch on at least one representative Android or iOS phone
- [ ] Confirm portrait orientation and platform-reported safe areas around notches and home indicators
- [ ] Test common narrow, tall, and compact phone aspect ratios, including the 10 × 10 courses
- [ ] Confirm interactive controls have practical touch-target sizes and do not overlap the board
- [ ] Tune high, standard, and low swipe thresholds using real touch input
- [ ] Verify near-diagonal ambiguity and preview behaviour with thumbs, not only mouse drags
- [ ] Verify optional direction buttons remain comfortable and reachable
- [ ] Confirm audio routing, mute, reduced-motion, and haptic behaviour on supported hardware
- [ ] Pause safely when the app loses focus and resume without emitting an accidental gesture
- [ ] Check frame pacing, temperature, and battery behaviour during repeated long slides
- [ ] Close and reopen the app to verify progress; then verify version 1-to-2 migration through an installed update
- [ ] Evaluate Mobile renderer coverage and test Compatibility rendering if broader Android support is required

### Gate

- A first-time player can complete the opening course on a physical phone without verbal instruction.
- No core action requires a keyboard, mouse, hover state, or precise tap.
- Board, controls, coaching, overlays, and settings fit without clipping on supported target sizes.
- Progress and settings survive close/reopen and a development update.
- There are no known device-specific crashes or progression blockers.

## M5 — Structured playtest and balance

**Outcome:** Course ordering, targets, hints, and replay incentives reflect observed human difficulty.

### Deliverables

- [ ] Recruit a small group of players unfamiliar with the project
- [ ] Test onboarding without explaining the movement rule beforehand
- [ ] Record completion time, valid moves, blocked attempts, resets, undos, and hint use by course
- [ ] Ask players to explain why the character stopped and what they plan to try next
- [ ] Review the difficulty steps around courses 5, 8, 10, and 12
- [ ] Confirm the 10 × 10 boards remain readable and mentally tractable on compact phones
- [ ] Reorder, simplify, replace, or retarget courses where player evidence disagrees with solver metrics
- [ ] Rewrite hints that reveal too much or fail to unblock players
- [ ] Check whether clear, target, and clean-route medals are understood without explanation
- [ ] Decide whether the static sliding rules provide enough variety for the first release
- [x] Implement one state-free mechanic prototype: permanent stop-on-entry Powder across movement, rendering, preview, undo, solver, compiler, and candidate generation
- [x] Implement the complete mechanic ladder and six explicit developer-preview packs without changing Foundation publication status
- [x] Generate 282 retained review candidates from 39,720 raw attempts and select a 33-course curriculum hypothesis
- [x] Add visible placeholders and a complete state manifest for every advanced mechanic pending production generation
- [ ] Human-play and revise all 33 preview courses before any publication decision
- [ ] Replace advanced mechanic placeholders with generated production states after rule/readability validation

### Gate

- Most first-time players complete the tutorial without intervention.
- No single difficulty spike causes repeated abandonment without a deliberate capstone role.
- Targets feel aspirational but understandable after a successful clear.
- Any new mechanic has evidence that it improves the campaign and does not compromise undo or solver correctness.

## M6 — MVP release candidate

**Outcome:** A clean checkout produces an installable, demonstrable build with explicit limitations and original presentation.

### Deliverables

- [ ] Finalize or replace the working title Slipspire after name and store-availability checks
- [ ] Complete a final originality review of names, layouts, visuals, writing, sound, and marketing materials
- [ ] Replace or deliberately approve all prototype-grade art and procedural audio
- [ ] Run all tests, the campaign report, and the startup smoke check from a clean checkout
- [ ] Complete a manual regression pass for all 12 courses and every control mode
- [ ] Export, sign, install, and smoke-test the chosen mobile package or packages
- [x] Add production app icon and text-free portrait launch artwork
- [ ] Add privacy, support, and store-listing materials
- [ ] Decide whether analytics or crash reporting are necessary and document any data collection
- [ ] Document supported devices, known limitations, and save compatibility
- [ ] Move the shipped changelog entries into a dated release section

### Release gate

- Automated, campaign-validation, desktop-manual, exported-build, and physical-device checks pass.
- Every course is completable through each supported control method.
- Home, campaign map, settings, reset, undo, hints, medals, replay, next-course, final-course, and persistence flows have been exercised.
- There are no known crashes, progression blockers, save corruptions, or input-driven state errors.
- The release identity and assets are original and cleared for use.

## Risks to manage

| Risk | Why it matters | Mitigation |
| --- | --- | --- |
| Device-only swipe behaviour | Mouse and synthetic events do not reproduce thumb movement | Complete M4 before tuning is considered finished |
| Safe-area variation | Display cutouts and home indicators vary by platform | Use reported insets and validate exported builds on real screens |
| Large-board readability | The 10 × 10 capstones may become too small on compact phones | Include compact-device and playtest gates; reduce layouts if necessary |
| Solver difficulty mismatch | Route length and branching do not measure human insight | Use solver metrics for safety, then rebalance with observed player behaviour |
| Generated-content sameness | Randomly valid boards can be repetitive, opaque, or tedious | Oversample, remove symmetric duplicates, rank transparently, and require human play and promotion |
| Save compatibility | Campaign insertion or removal can attach results to the wrong content | Treat stable IDs as permanent and keep migration/reordering regressions covered |
| Haptic and audio variation | Platform support and user expectations differ | Keep both optional and verify graceful behaviour when unsupported |
| Mechanic-driven state growth | Blocks, fractures, switches, gates, and runes multiply reachable state | Keep one canonical transition, full snapshot undo, state-key tests, safety caps, and small teaching boards |
| Working-title conflict | A provisional name may be unavailable or too close to another product | Perform name and store checks before release branding |
| Accidental imitation | Familiar assets or layouts weaken the game's independent identity | Keep all content original and perform a final originality review |

## Later candidates

These are intentionally outside the current release path:

- Additional themed course packs
- Publication of any preview pack before human playtest and production-art gates pass
- Combinations across mechanic chapters beyond small, explicitly reviewed capstones
- Adaptive route hints based on the current stopping position
- A visual editor backed by the existing validator and solver
- Cloud saves, leaderboards, daily courses, achievements, and social sharing
- Monetization, advertisements, purchases, or live content delivery

New scope should enter an MVP milestone only when physical validation or playtest evidence shows it is needed.
