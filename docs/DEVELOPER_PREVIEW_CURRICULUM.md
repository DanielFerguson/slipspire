# Developer-preview curriculum

Status: implemented developer preview, 2026-07-13.

The published Foundation Campaign remains unchanged at 12 courses. Six separate preview packs add 33 solver-verified courses for mechanic development and human playtesting. Preview status is a release boundary, not a quality claim: none of these courses should be promoted to `published` until it has passed touch play, comprehension, originality, balance, and phone-readability review.

## Curriculum boundary

| Pack | Status | Courses | New planning question |
| --- | --- | ---: | --- |
| Foundation Campaign | Published | 12 | Where will uninterrupted ice and fixed blockers let me stop? |
| Powder | Preview | 6 | Which gripping tiles can become deliberate interior stops? |
| Ridges | Preview | 5 | From which direction can I cross a one-way snowbank? |
| Currents | Preview | 5 | How will the wind bend the remainder of this slide? |
| Shifting Blocks | Preview | 5 | Where should a block move to reshape later lines? |
| Fracture | Preview | 5 | Which fragile tiles can the route afford to cross again? |
| Mechanisms | Preview | 7 | In what order should switches, gates, runes, and seals change state? |
| **Total** |  | **45** | **12 published + 33 preview** |

Each preview pack begins independently at course one. Completion unlocks only the next stable ID inside that pack. Home progress and Continue remain scoped to Foundation, so preview work cannot silently alter the shipping campaign.

The chapter browser labels every advanced pack `DEVELOPER PREVIEW`. Whiteout is disabled on first clear and can be enabled in Settings only as a post-clear modifier on an eligible exam course.

## Implemented rule contracts

- **Powder:** entering `P` stops the current action immediately; it is permanent terrain.
- **Ridges:** a directional edge blocks from its high face and passes from its low face.
- **Currents:** entering a current turns the remaining slide to the authored direction; the complete multi-segment path is still one move, and loops fail safely.
- **Shifting blocks:** a block with free space behind it slides to its own blocker; the player stops in the block's former cell; block and player motion are one move.
- **Fracture:** crossing fresh `F` cracks it after a successful action; entering cracked ice causes a fall and attempt restart; undo restores the exact crack set.
- **Pressure switches:** the linked gate is open while the player's last landing holds the switch.
- **Persistent switches:** crossing a toggle changes its linked gate until crossed again or reset.
- **Runes and goal seals:** every required rune must be collected before the goal completes.
- **Whiteout:** the whole board is shown for 1.5 seconds, then nearby cells remain visible, seen geometry becomes a dim memory, and distant cells are obscured. Rules and solver state do not change.

The board model owns the canonical transition for play, preview, undo, reset, failure, and solving. Solver keys include player position, block positions, cracked tiles, toggled groups, pressure groups, and collected runes. A won state is terminal, and failed fracture/current-loop transitions are never enqueued.

## Candidate provenance

The selection surface deliberately exceeds the final preview count. All runs used explicit seeds, complete search budgets, the real board model and solver, rotation/reflection-aware mechanic fingerprints, and mechanic-use filtering.

| Cohort | Raw attempts | Distinct survivors | Retained |
| --- | ---: | ---: | ---: |
| Powder curriculum cohorts | 6,720 | 424 | 96 |
| Ridges, Currents, Shifting, and Fracture broad cohorts | 16,800 | 1,402 | 96 |
| Pressure, toggle, seal, and combined mechanism cohorts | 10,200 | 2,248 | 48 |
| Seven focused teaching cohorts | 6,000 | 895 | 42 |
| **Total review surface** | **39,720** | **4,969** | **282** |

The selected 33 are machine-ranked curriculum hypotheses with authored names and hints. They are not human-curated publication decisions. Generator provenance remains in each `.ice` source.

## Selected preview courses

| Pack | Course | Target | Recorded optimal route |
| --- | --- | ---: | --- |
| Powder | Soft Landing | 2 | `DR` |
| Powder | Twin Footprints | 3 | `ULL` |
| Powder | Brake or Drift | 4 | `URRD` |
| Powder | Return Track | 5 | `DLDRR` |
| Powder | Snowfield | 6 | `RRDDLL` |
| Powder | Deep Powder | 8 | `RDDLUULD` |
| Ridges | Low Side | 4 | `DLDR` |
| Ridges | Two Faces | 5 | `DURDL` |
| Ridges | Crossing Lines | 6 | `RUDLRU` |
| Ridges | Switchback Slope | 7 | `ULURDLU` |
| Ridges | High Pass | 8 | `RULULDUR` |
| Currents | First Gust | 5 | `DRUUL` |
| Currents | Bent Line | 4 | `UURL` |
| Currents | Crossdraft | 5 | `DLULU` |
| Currents | Cascade | 6 | `URULLL` |
| Currents | White Wind | 7 | `RULUURD` |
| Shifting Blocks | First Push | 5 | `DLUUR` |
| Shifting Blocks | Make Space | 5 | `DLULU` |
| Shifting Blocks | Twin Shift | 5 | `DLDRU` |
| Shifting Blocks | Moving Lines | 7 | `LDLUULU` |
| Shifting Blocks | Blockade | 8 | `DRDRDRUL` |
| Fracture | First Crack | 3 | `URD` |
| Fracture | Thin Return | 4 | `RDLU` |
| Fracture | Fault Line | 5 | `RULDR` |
| Fracture | Shatter Path | 6 | `DLDRUL` |
| Fracture | Last Crossing | 7 | `RULULUR` |
| Mechanisms | Weight of Snow | 4 | `RDLU` |
| Mechanisms | Keep It Open | 5 | `LDLUR` |
| Mechanisms | Latching Light | 5 | `LURUL` |
| Mechanisms | Toggle Route | 7 | `LURDRUL` |
| Mechanisms | First Rune | 5 | `DRULR` |
| Mechanisms | Twin Seal | 9 | `RDULDLDUR` |
| Mechanisms | Clockwork Vault | 11 | `LURLDURDLUL` |

## Asset status

The generated board well, ice, Powder, wall material, blocker stones, player token, goal beacon, app icon, launch art, destination illustrations, atmosphere, control icons, and all advanced-mechanic sprites are integrated.

Every authored mechanic state now uses a production raster asset under `assets/art/mechanics/`. The final family was reviewed in the real renderer at 720 × 1280; direction and logical state remain readable from silhouette and geometry rather than colour alone.

| Mechanic | Integrated generated states | Code-authored feedback |
| --- | --- |
| Ridges | one high-face/low-lip bank, rotated to each edge | blocked preview and bump |
| Currents | one upward vent, rotated to four directions | multi-segment route, turn, and loop failure |
| Shifting blocks | one movable periwinkle ice crate | destination preview, simultaneous motion, and impact |
| Fracture | fresh, cracked, and breaking | fall failure and reset |
| Pressure switches | raised/off and compressed/on | linked-group lines and gate recomputation |
| Persistent switches | down-left/off and up-right/on | linked-group lines and state persistence |
| Gates | closed and fully retracted/open | collision and state transition timing |
| Runes | available and empty-socket/collected | linked identity and collection event |
| Goal seal | clamped and barred overlay | activation once requirements are complete |
| Whiteout | opaque wind-veiled cell | reveal timer, remembered geometry, and visible radius |

The retired SVG prototype mapping remains in [assets/placeholders/mechanics/README.md](../assets/placeholders/mechanics/README.md). The production prompt set is [assets/art/PRODUCTION_ASSET_PROMPTS.md](../assets/art/PRODUCTION_ASSET_PROMPTS.md).

## Commands

Compile and check the shipping campaign independently:

```sh
godot --headless --path . --script res://tools/compile_levels.gd
godot --headless --path . --script res://tools/compile_levels.gd -- --check
```

Compile and check all preview packs, including global-ID and requested-count validation:

```sh
godot --headless --path . --script res://tools/compile_preview_packs.gd
godot --headless --path . --script res://tools/compile_preview_packs.gd -- --check
```

Report every pack through the full-state solver:

```sh
godot --headless --path . --script res://tools/report_levels.gd -- --all
```

Capture a preview course or its post-clear Whiteout state:

```sh
godot --path . --script res://tools/capture_ui.gd -- \
  --screen=gameplay --pack=mechanisms --level=7 \
  --output=/tmp/slipspire-mechanisms.png

godot --path . --script res://tools/capture_ui.gd -- \
  --screen=gameplay --pack=mechanisms --level=7 \
  --whiteout=true --settle-ms=1800 \
  --output=/tmp/slipspire-whiteout.png
```

## Required human gates

- Play every course on desktop and a physical phone without consulting the recorded solution.
- Check whether each first course teaches its rule from the board and motion, not only from the hint.
- Record blocked attempts, resets, undos, hint use, completion time, and player explanations.
- Review the non-monotonic target sequences where teaching simplicity was preferred over route length.
- Check `Twin Shift` in particular: its 105 reachable full states are much larger than neighbouring previews.
- Check the two-trap Current and Fracture exams for fairness.
- Check whether Clockwork Vault's combined pressure, toggle, rune, and seal language is readable on a small board.
- Run originality and near-duplicate review against Foundation and retained candidate cohorts; only exact within-run rotation/reflection deduplication exists today.
- Generate and integrate the production mechanic state family before release-facing promotion.
- Promote by an explicit source/pack decision; never change preview status automatically because tests pass.
