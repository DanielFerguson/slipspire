# Slipspire mechanic progression

Status: product and technical direction, 2026-07-13.

The 12-course Foundation Campaign remains the published baseline. The full mechanic ladder is now implemented as 33 courses across six explicitly labelled developer-preview packs. These previews are playable and solver-verified, but they remain unpublished review material until human playtesting and production art are complete. This document defines how new mechanics should be introduced without turning a readable route-planning game into trial and error.

## Design principle

Slipspire's core rhythm is **read, predict, commit**:

1. Read the board and identify possible stopping points.
2. Predict the complete result of one directional action.
3. Commit to the slide and update the plan from the new state.

New mechanics should create a different planning question while preserving that rhythm. A mechanic is ready for campaign use only when:

- its rule is visible from shape as well as colour;
- the same state and action always produce the same result;
- the route preview tells the truth about the complete action;
- reset and undo restore every affected piece of puzzle state;
- the solver uses the same transition code as play;
- a small course can teach it without requiring a written explanation; and
- it remains readable on a physical phone.

There should be no runtime randomness, invisible collision changes, or first-use combinations. Each mechanic gets a short learning arc: **demonstrate, require, contrast, combine, examine**.

## Recommended progression

| Chapter | New planning question | State model | Status |
| --- | --- | --- | --- |
| Foundation | Where will uninterrupted ice and fixed blockers let me stop? | Player position | Published, 12 courses |
| Powder | Which interior gripping tiles can become deliberate stopping points? | Player position | Preview, 6 courses |
| Ridges | Which directions can cross a one-way snow ridge? | Player position | Preview, 5 courses |
| Currents | How will a wind tile bend this slide before it ends? | Player position, multi-segment transition | Preview, 5 courses |
| Shifting | Where must I move a sliding block to alter later lines? | Player plus block positions | Preview, 5 courses |
| Fracture | Which fragile tiles can I afford to cross again? | Player plus cracked-tile set | Preview, 5 courses |
| Mechanisms | In which order should switches and gates change the board? | Complete mechanism state | Preview, 7 courses |
| Whiteout | Can I execute a learned board with limited visibility? | Presentation modifier | Implemented post-clear option |

This order is deliberate. Powder changes where a move ends but remains position-only. Ridges and currents add directional reasoning without persistent mutation. Sliding blocks are the first mechanic that changes board geometry. Fragile ice then builds on the same snapshot, undo, and solver infrastructure. Whiteout remains last and post-clear-only because hiding information can undermine the game's central pleasure of planning a complete route.

## 1. Powder: implemented prototype

`P` is permanent, traversable terrain:

- A slide enters the first Powder tile and stops on it.
- The tile is included in the movement path.
- The next move leaves it normally.
- Landing is one ordinary valid move.
- Powder never changes, so player position is still the complete puzzle state.
- Entering the goal still completes immediately.

The first Powder sequence should use six courses:

1. One unavoidable Powder landing.
2. Two Powder stops in a short chain.
3. A choice between a crystal brake and a Powder brake.
4. A route that leaves and later reuses the Powder line.
5. A larger board with several meaningful Powder stops.
6. A compact exam that combines Powder with established Foundation reasoning.

The runtime, source compiler, solver, route preview, undo, renderer, candidate generator, reports, and tests support this contract. The Foundation sources and pack contain no `P` tiles.

## 2. One-way snow ridges

A ridge is a directional edge between two cells. It blocks crossing from its high side and permits crossing from its low side. It never redirects the player and never changes state.

Ridges are a strong next prototype because they add directional asymmetry without expanding undo or solver state. They should be represented as edges, not overloaded cell characters, and rendered as a clearly sloped snowbank. The preview must stop at a ridge when approached from the blocked side.

The first ridge courses should not contain Powder. After the player has learned both mechanics independently, one contrast course may combine them.

## 3. Wind currents

A current turns the travelling player to its arrow direction when entered. The original swipe still counts as one move, even if the resulting path has several straight segments.

The prototype needs explicit safeguards:

- render a directional arrow that remains legible at the smallest board size;
- preview every segment of the resulting path;
- detect loops within a single action;
- complete immediately if any segment enters the goal; and
- define collision and Powder precedence before combining the mechanics.

Currents remain static, but they require a richer transition result than today's single straight path. They should therefore follow ridges and precede mutable board mechanics.

## 4. Sliding blocks

The working prototype rule is:

- A movable block behaves like a fixed blocker when the cell behind it is unavailable.
- If the cell behind it is open, impact sends the block sliding in the same direction until its own blocker.
- The player stops in the block's former cell.
- The push and both animations are one move.
- The goal blocks movable blocks; a block can never cover it.

The first block chapter should contain no Powder, currents, fragile ice, or multiple simultaneous pushes. Start with one block and add a second only after the single-block rule is effortless to read.

This mechanic changes future movement lines, so solver keys and undo records must include the sorted block positions. A position-only BFS would be incorrect.

## 5. Fragile ice

`F` is a proposed fragile tile with two attempt-local states: fresh and cracked.

- Entering a fresh fragile tile, whether crossing or landing, cracks it after the move.
- Entering an already cracked tile breaks it and triggers an immediate fall.
- A fall restarts the course from its fresh state.
- Reset clears every crack.
- Undo restores the exact crack set from before the previous valid move.
- The preview marks a path that would break a tile; it must not imply a safe landing.

All fresh fragile cells crossed during a successful slide become cracked. If a slide reaches an already cracked cell, movement ends at the break event. The solver state must include a canonical cracked-tile bitset.

Fragile ice should initially appear on small boards with short routes. It should not be introduced under fog or alongside movable blocks: both combinations multiply the amount of hidden future state a player must track.

## 6. Switches, gates, and goal seals

Once full-state transitions exist, three useful extensions become much cheaper:

- **Pressure switches:** landing on a switch opens or closes a visibly linked gate.
- **Persistent switches:** crossing a switch changes a gate until reset.
- **Goal seals:** collect a small set of visible runes before the goal becomes active.

These create order-of-operations puzzles, but they should remain later mechanics. Each adds state and risks making the board look busy. Links between switches and gates must be readable without relying only on colour.

## 7. Whiteout and fog of war

Fog is an optional challenge modifier for an already-cleared eligible exam, not the way a new mechanic is taught and not a gate on campaign progress.

The implemented version shows the complete board for 1.5 seconds, then obscures distant cells while keeping previously seen geometry as a dim memory. Visibility changes presentation only; collision and solver rules remain identical. It is disabled on first clear and enabled globally only through Settings.

Do not combine Whiteout with a newly introduced mechanic, timed input, random hazards, or leaderboard-critical scoring. Those combinations turn thoughtful prediction into memorisation pressure.

## Architecture gate for mutable mechanics: complete

Powder was the last mechanic that could safely ride on a position-only shortcut. Sliding Blocks, Fragile Ice, switches, runes, and seals now use a complete puzzle-state transition boundary:

```text
GameState
  player_position
  block_positions
  cracked_tiles
  mechanism_states

MoveResult
  state_before
  state_after
  path_segments
  events
  completed
  failed
```

The same pure transition function should power play, preview, solver search, hints, and tests. Solver keys must serialize the complete state canonically. Undo should store full snapshots, and animations should consume the returned paths and events without deciding gameplay outcomes.

The developer-preview content layer now provides:

- global stable-ID validation across every pack;
- pack-aware catalog lookup and navigation;
- explicit chapter unlock rules;
- progress and migration tests across pack reorderings; and
- a campaign-map treatment that teaches each new tile before mixing it with earlier mechanics.

## Powder review factory run

Five narrow, deterministic cohorts were generated on 2026-07-13. They are ignored authoring artifacts and do not alter the campaign.

| Cohort | Seed | Target moves | Raw attempts | Distinct survivors | Retained |
| --- | ---: | ---: | ---: | ---: | ---: |
| [Tutorial](../content/candidates/powder_tutorial_20260713/report.json) | 2026071300 | 2 | 960 | 79 | 12 |
| [Intro](../content/candidates/powder_intro_20260713/report.json) | 2026071301 | 2–3 | 1,440 | 191 | 24 |
| [Bridge](../content/candidates/powder_bridge_20260713/report.json) | 2026071304 | 4 | 960 | 41 | 12 |
| [Practice](../content/candidates/powder_practice_20260713/report.json) | 2026071302 | 4–5 | 1,440 | 74 | 24 |
| [Capstone](../content/candidates/powder_capstone_20260713/report.json) | 2026071303 | 6–8 | 1,920 | 39 | 24 |
| **Total** |  |  | **6,720** | **424** | **96** |

A separate broad validation run retained 24 candidates from 137 distinct survivors across 960 attempts. It proved the general Powder profile, but its ranking concentrated the retained set near the upper end of the requested move range; the narrow cohorts above are the better curation surface.

### Implemented six-course preview selection

These candidates now underpin the named Powder developer-preview pack. This is still a machine-ranked selection, not a human-approved publication decision. Every course still needs touch play, comprehension testing, originality review, and phone-readability validation.

| Review slot | Candidate | Optimal route | Powder use | Review intent |
| --- | --- | ---: | ---: | --- |
| 1 | [Tutorial 001](../content/candidates/powder_tutorial_20260713/powder_tutorial_20260713_001.ice) | 2, `DR` | 1 of 1 | Isolate the first Powder stop |
| 2 | [Intro 001](../content/candidates/powder_intro_20260713/powder_intro_20260713_001.ice) | 3, `ULL` | 2 of 2 | Check whether chained Powder reads naturally |
| 3 | [Bridge 001](../content/candidates/powder_bridge_20260713/powder_bridge_20260713_001.ice) | 4, `URRD` | 2 of 2 | Introduce denser crystal/Powder lines |
| 4 | [Practice 001](../content/candidates/powder_practice_20260713/powder_practice_20260713_001.ice) | 5, `DLDRR` | 2 of 2 | Test a longer setup sequence |
| 5 | [Capstone 018](../content/candidates/powder_capstone_20260713/powder_capstone_20260713_018.ice) | 6, `RRDDLL` | 4 of 4 | Bridge into the larger final board |
| 6 | [Capstone 001](../content/candidates/powder_capstone_20260713/powder_capstone_20260713_001.ice) | 8, `RDDLUULD` | 4 of 4 | Candidate exam with repeated Powder use |

The routes are solver facts, not evidence that the layouts are understandable or fun. The complete six-pack/33-course implementation and asset gap are recorded in [DEVELOPER_PREVIEW_CURRICULUM.md](DEVELOPER_PREVIEW_CURRICULUM.md). Publication remains a separate explicit decision after human curation.

## Combination budget

Use at most one unfamiliar mechanic in a teaching course and at most two established mechanics in a normal course. Three-mechanic combinations should be rare capstones with small boards.

Prefer:

- Powder plus fixed crystals;
- ridges plus Foundation geometry;
- one movable block plus simple walls; and
- fragile ice plus a short, fully visible route.

Avoid initially:

- movable blocks plus fragile ice;
- currents plus movable blocks;
- fog plus any unfamiliar or mutable mechanic;
- timers, random hazards, or hidden traps; and
- large Sokoban-like block counts that displace Slipspire's sliding identity.

The goal is not to maximize the number of rules on a board. It is to keep creating fresh, legible decisions from a very small set of rules.
