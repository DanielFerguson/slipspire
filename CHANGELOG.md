# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project intends to use [Semantic Versioning](https://semver.org/spec/v2.0.0.html) once versioned builds begin.

## [Unreleased]

**Current development version:** `0.2.0-dev`  
**Working title:** Slipspire

No public mobile release has been cut from this development line.

### Added

- A home screen with start/continue behaviour and campaign progress.
- A 12-course campaign map showing locked, unlocked, cleared, best-score, target, and medal states.
- Nine additional original courses, expanding the campaign from three to 12 puzzles with shortest targets from one to 15 moves.
- Typed `IceLevelData` `.tres` resources and an ordered stable-ID campaign manifest.
- Compact `.ice` course sources and `.icepack` manifests with strict, actionable parsing errors.
- A deterministic level compiler that derives target moves and recorded solutions, emits typed resources and packs, and checks missing, stale, or extra generated output.
- A seeded offline candidate factory with full-budget oversampling, solver-based hard filters, rotation/reflection deduplication, deterministic ranking, provisional `.ice` output, JSON reports, and HTML contact sheets.
- Permanent stop-on-entry Powder terrain with code-drawn visual treatment, deterministic solver behaviour, route previews, reset, and undo support.
- An explicit Powder candidate profile with tile bounds, selected-shortest-route usage filtering, mechanic-aware ranking components, report/contact-sheet metrics, and classic-seed parity coverage.
- A canonical complete-state transition model covering one-way ridges, multi-segment currents, sliding movable blocks, fragile ice, pressure and persistent switches, linked gates, runes, goal seals, failure events, full snapshot undo, and replay.
- `ice-level/2` mechanic overlays plus `ice-pack/2` published/preview status boundaries, with strict parsing and deterministic typed-resource compilation.
- Six isolated developer-preview packs containing 33 solver-verified courses: Powder (6), Ridges (5), Currents (5), Shifting Blocks (5), Fracture (5), and Mechanisms (7).
- A preview-pack compiler that preflights all packs against Foundation, enforces globally unique stable IDs and expected curriculum counts, and supports deterministic check mode.
- Advanced generator profiles for ridges, currents, blocks, fracture, pressure, toggle, seal, and combined mechanisms, including full-state solver usage filters and overlay-aware symmetry fingerprints.
- A seven-chapter browser that clearly distinguishes the published Foundation Campaign from opt-in developer previews and keeps an independent unlock chain for each pack.
- Optional post-clear Whiteout with a fair full-board reveal, nearby visibility, remembered geometry, and saved Settings control.
- Explicit, load-tested SVG placeholders for every advanced mechanic state, plus a production-generation manifest and preview curriculum report.
- Candidate-source gameplay captures for reviewing unpublished `.ice` courses without adding them to the runtime catalog.
- Original generated Home and gameplay atmospheres, Home and victory mascot poses, and low-opacity ice-surface art with project-local provenance and phone-scale readability guards.
- An opaque 1024-pixel mascot-forward application icon with documented generation prompt, launcher-mask safe area, and 32-pixel legibility validation.
- A complete generated board-art set: recessed crystalline well, seamless ice, matte Powder, dark wall material, heavy blocker stones, player token, and mint goal beacon.
- Original Foundation campaign banner, Tutorial and Settings mascot poses, and a text-free portrait launch screen configured as the Godot boot splash.
- A consistent scalable icon family for Menu, Back, Undo, Hint, Restart, and the four optional direction controls.
- Focused level-source/compiler and candidate-generator regression suites, plus a documented curation and promotion workflow.
- Three completion medals covering course clear, target moves, and a route completed without reset or undo.
- Animated swipe coaching on the opening course and additional guidance after repeated blocked attempts.
- A visible directional preview for confidently classified swipes.
- An optional on-screen four-direction control pad.
- A settings screen with sound, haptics, reduced motion, control-pad visibility, and three swipe-sensitivity choices.
- Procedurally generated slide, blocked, undo, selection, and completion sounds.
- Optional handheld vibration for blocked actions and course completion.
- Platform-reported safe-area inset handling with comfortable fallback margins.
- An original code-drawn aurora backdrop, generated Home illustration layer, translucent surface system, decorative mascot portrait, and semantic primary, secondary, accent, and ghost controls.
- A square responsive board stage, course-first gameplay header, hint status strip, and three-action control dock.
- In-board swipe previews that show the actual route, stopping point, or a blocked-direction marker before release.
- State-rich campaign cards distinguishing the current, unlocked, completed, and locked courses.
- Safe-area wrappers for swipe coaching and completion content.
- A deterministic local UI-capture utility for Home, gameplay, tutorial, courses, settings, and completion screens.
- Version 2 local progress keyed by stable course IDs, including unlocks, completions, best moves, clean routes, and settings.
- Staged save replacement, a last-known-good backup, and automatic recovery from a malformed canonical progress file.
- Automatic migration of the original three-course version 1 save format to version 2.
- A reusable breadth-first solver with shortest-route, route-count, reachable-state, branching, trap, and dead-end analysis.
- Catalog validation for duplicate IDs, metadata, board size, solvability, target moves, and recorded solutions.
- A headless campaign-authoring report for all typed level resources.
- Dedicated regression suites for version 2 progress, input polish, reduced motion, and full-scene application flow.
- The original Godot 4.7 portrait project scaffold, deterministic board model, code-drawn visual style, reset, undo, hints, completion flow, and desktop development controls.
- An original ice-crystal application icon.
- Project documentation covering gameplay, controls, scope, originality, verification, milestones, and remaining release work.

### Changed

- Changed the working project title from Ice Gym Game to Slipspire.
- Advanced the project development version from `0.1.0-dev` to `0.2.0-dev`.
- Replaced inline level dictionaries with typed, editor-friendly resources.
- Made plain-text `.ice` files the authoritative authored level format while retaining typed `.tres` files as deterministic runtime artifacts.
- Replaced the hand-maintained runtime preload list with the generated Foundation pack without changing course IDs or order.
- Expanded the catalog and authoring report to understand seven packs while retaining Foundation as the default compatibility and Home progression scope.
- Replaced position-only solver keys with canonical complete-state keys and made won states terminal.
- Extended UI capture to select packs, render v2 source overlays, and inspect Whiteout before or after its reveal.
- Expanded progression from a direct three-course sequence to a home, campaign-map, gameplay, settings, and completion flow.
- Replaced numeric-position save identity with stable course IDs so compatible campaign insertions and reordering preserve progress.
- Changed slide presentation from per-tile easing to one continuous, distance-based linear movement.
- Added an axis-confidence band so ambiguous near-diagonal gestures are ignored instead of choosing a surprising direction.
- Made swipe distance responsive to viewport size and adjustable through saved sensitivity settings.
- Changed later-course hints to remain optional while keeping early teaching visible.
- Made reduced motion disable decorative pulsing and complete slides without tweening.
- Updated the portrait presentation around a 720 × 1280 logical viewport with a 405 × 720 desktop preview window.
- Reworked ice, walls, crystals, goal, player, movement trails, and grid highlights for stronger silhouettes and lower visual noise at phone scale.
- Replaced the remaining prototype board shapes and font-glyph controls with generated materials/sprites and project-native vector icons while retaining code-authored state, previews, and interaction effects.
- Made Home, Courses, and Settings true full-screen destinations instead of leaving dimmed gameplay chrome visible behind them.
- Replaced the global swipe arrow with a board-local route preview that does not obscure compact courses.
- Retained the prototype's existing Godot user-data directory under the new working title so installed version 1 saves remain discoverable for migration.
- Replaced the generic directional-crystal project icon with the generated Slipspire mascot composition while retaining the original SVG as a prototype reference.

### Fixed

- Prevented inserted, reordered, removed, or malformed course IDs from attaching saved results to the wrong puzzle.
- Made parseable but type-corrupt save fields and settings fall back safely instead of interrupting startup.
- Preserved the original three course identities when migrating a version 1 save into the expanded campaign.
- Unlocked the contiguous campaign prefix through the furthest migrated legacy course instead of leaving inaccessible gaps around inserted teaching courses.
- Prevented replaying an earlier course from moving the Home-screen Continue target backward.
- Kept clear, target-score, and clean-route medals independent when they are earned across different attempts.
- Made the campaign map fall back to one column when compact safe-area insets cannot fit two readable cards.
- Added predictable system Back behaviour for completion, gameplay, campaign, and settings screens.
- Prevented held, canceled, focus-interrupted, short, or ambiguous gestures from becoming unintended moves.
- Kept mouse-drag gestures available through non-interactive UI while excluding buttons and overlays.
- Kept arrow-key movement available after a UI control receives keyboard focus.
- Kept logical slide results independent from animation timing and reduced-motion presentation.
- Prevented replaying an earlier course from regressing its pack's Continue target while allowing players to move freely between preview chapters.
- Prevented preview-level status from entering a published pack and published-level status from entering a preview pack.

### Known limitations

- Physical-device touch, haptic, audio, safe-area, performance, and persistence validation remains pending.
- Android and iOS export presets, signed packages, and installed-build checks have not been completed.
- Store identity, name availability, listings, privacy materials, and submission work have not been completed.
- The two 10 × 10 capstone boards still need compact-phone readability and human playtest validation.
- All 33 advanced courses remain developer previews: they require human comprehension/balance/originality review and physical-phone play before publication.
- Advanced mechanic visuals are explicit placeholders; production image generation is still required for directional, animated, open/closed, cracked/breaking, collected, sealed, and Whiteout states.

<!--
When publishing a version:
1. Create a dated heading such as `## [0.2.0] - YYYY-MM-DD` below Unreleased.
2. Move the shipped entries into that version.
3. Keep Unreleased for changes made after the release.
4. Add comparison links at the bottom once the repository has a remote URL.
-->
