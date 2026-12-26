# Slipspire for iPhone

Slipspire is a sliding puzzle game with 51 courses across eight chapters. Swipe to glide across the ice. You can’t steer until you stop, so the crystal blocking your path might be exactly what you need to reach the beacon.

<p>
  <img src="Release/Screenshots/1206x2622/01-Deep-Powder.png" width="24%" alt="Deep Powder, where snowflakes stop the skater">
  <img src="Release/Screenshots/1206x2622/02-Cascade.png" width="24%" alt="Cascade, where wind bends a glide around crystals">
  <img src="Release/Screenshots/1206x2622/05-Last-Crossing.png" width="24%" alt="Last Crossing, with cracked ice below the skater">
  <img src="Release/Screenshots/1206x2622/06-Twin-Seal.png" width="24%" alt="Twin Seal, with two runes guarding the beacon">
</p>

[Project](https://danferg.com/projects/slipspire) · [Support](https://danferg.com/slipspire/support) · [Privacy](https://danferg.com/slipspire/privacy) · [App Store listing and screenshots](Release/AppStore.md)

## Run the game

The game uses Swift 6 and SwiftUI and runs on iPhones with iOS 17 or later. The tag `ios-1.0-build-6` identifies the source submitted to Apple for version 1.0.

Open `Slipspire.xcodeproj`, select the Slipspire scheme and choose an iPhone. Xcode manages signing for `com.danielferguson.slipspire`. The game runs offline with no external runtime dependencies. For changes to targets, files or version numbers, update `project.yml` and regenerate with `xcodegen generate`.

The first course takes one swipe to the right. Drag to aim and watch the skater’s eyes. Lift to commit or slide back to cancel. Swipe again during a glide to turn as soon as the skater stops.

## Campaign

| Chapter | Courses | Minimum moves by course | What changes |
|---|---:|---|---|
| Foundation | 12 | 1, 2, 3, 4, 5, 5, 6, 8, 8, 10, 12, 15 | Walls and crystal stops |
| Powder | 6 | 2, 3, 4, 5, 6, 8 | Stop on a snowflake |
| Ridges | 5 | 4, 5, 6, 7, 8 | Cross from one side |
| Currents | 5 | 5, 4, 5, 6, 7 | Turn during a glide |
| Shifting Blocks | 5 | 5, 5, 5, 7, 8 | Push to reshape a line |
| Fracture | 5 | 3, 4, 5, 6, 7 | Fresh ice can be crossed once |
| Mechanisms | 7 | 4, 5, 5, 7, 5, 9, 11 | Plates, levers, gates, runes and seals |
| Summit | 6 | 8, 10, 12, 14, 16, 18 | Combined rules, ending at First Light |

Each clear opens the next course. Longer chapters deliberately return to smaller problems when a new rule arrives. Only Summit increases its minimum by exactly two every time. Optimal length measures how many moves a solution needs. Comprehension, challenge and fun still need player observation.

The first 45 courses are adapted from [the original project](https://github.com/DanielFerguson/slipspire/tree/add35f6521fe0375a6872b139f5f40aafc56e371). Crystal Circuit has a second opening. Switchback, White Wind and Last Crossing have revised terrain to remove dead ends. Two Faces, Crossing Lines, First Gust, Cascade, Thin Return and Twin Seal gained new choices. All original optimal routes still work. Summit uses six new layouts selected from deterministic searches for unique shortest solutions, multiple available openings, meaningful uses of each mechanic and zero stranded states. All eight chapters are included in the campaign. Course files and second-generation packs must be marked published. Read the [art sources and prompts](Release/Artwork.md) and [playtest notes](Release/TestFlight.md).

## Progress and challenges

- A clear, a shortest route and a finish without Undo each award one permanent star per course. Restart begins a fresh attempt. This run and All runs are separate on the results screen.
- Clue offers a planning cue. Show move reveals the next input and costs the Solo feather for this attempt. All three stars are still available.
- Choose Whiteout directly from an eligible result or turn it on for fresh replays of the seven snowflake courses. The board fades after 1.5 seconds. Finish without Show move to earn the gold snowflake.
- `Core/Attempt.swift` persists a move sequence per course in local defaults. Undo restores a complete state snapshot. The game reads the earlier iPhone save and retains its original data. Old unfinished runs have no hint history, so start fresh to earn Solo. A Switchback path blocked by the new crystal keeps its playable prefix. The app never imports Godot saves.

## Developer playtesting

In a Debug build, open **Settings → Playtest** from Home or the board. Each visit starts with a copy of your current options and an empty set of scores. It has no save store. **Done** on the menu or **Exit** on the board discards the visit and takes you back to Settings. Close Settings to resume the campaign in place. Release and TestFlight builds omit these tools.

- **Levels** finds all 51 courses by number, name or chapter. Select any course, including locked ones. Use the snowflake to start Whiteout immediately on an eligible course. The arrows above the board jump to the adjacent courses.
- **Scenes** sets up 17 real course positions, including wind turns, block pushes, ice breaks, gates, runes, Whiteout, Undo and the summit finale. Follow the tip to try the action manually, or tap the play icon next to the scene name to repeat it from the same position. On results, that icon repeats the finish while Replay starts the entire level.
- **Feedback** plays all 16 game cues. Switch sound and haptics independently to compare them. Glide and Wind have sound only. The waveform button on the board opens the same controls without leaving the attempt. Use the gear inside Playtest to try Reduce Motion, direction buttons and swipe sensitivity.

## Motion and feedback

`Core/GlideTiming.swift` samples a continuous route in tile units. Forward motion begins immediately. A swipe made in flight waits for the impact cue and skips the remaining 140 ms of settling. Only one swipe can wait. Undo, wins and falls reject new swipes. Undo traverses the route in reverse. A crate has a separate stopping time. `App/Flight.swift` schedules contacts and sounds from the same monotonic clock as the sprites. `App/Board.swift` keeps the ice surface separate from its moving foreground and pauses the display timeline while the board rests.

Earned stars are visible in the base results view. The animation adds a pulse to each award, so skipping the animation or interrupting it preserves the score. Next and Replay wait for an opaque landscape before replacing the completed attempt. The in-game and system Reduce Motion settings skip travel, pulses and animated navigation. Sound and haptics have separate switches.

## Verification

```sh
swift test
python3 Tools/audit.py
zsh Tools/review.zsh
```

The Swift package checks reference routes, state transitions, minimum distances from every reachable state, malformed courses, gestures, scoring and save recovery. The standalone Python tool interprets the source files independently and reports minimum moves, ties, reachable states, traps and a witness route. The Choices column counts steps on that route where at least two distinct next states have not already been visited. This gives a second view of difficulty beyond raw length. Every successfully parsed course also passes the Swift solver at app launch. The current totals are 51 courses, 343 minimum glides, 1,021 distinct reachable states across the courses and zero traps. First Drift has two shortest paths. Every other course has one.

The review script uses Xcode’s Catalyst SDK on Apple silicon to play all courses in memory, verify quick swipes and input locking, complete seven Whiteout replays, and inspect SwiftUI renders for missing art. See `artifacts/Review/` for the screenshots. `Tools/MotionChecks.swift` also renders timed flight frames and checks the skater’s position, crystal and crate impacts, sinking through thin ice and Whiteout coverage. It decodes all 16 sound effects and reports median and 95th percentile rendering times over 120 offscreen frames. Compare these timings on the same Mac. Measure real display performance on the phone separately. The UI suite inspects the actual pixels of each result star, plays through Next and Replay, and exercises chapter swiping and selection.

The review script also runs `Tools/PlaytestChecks.swift` in disposable defaults. It clears every course in reverse order, repeats every scene twice and compares both campaign save generations byte for byte. The UI tests check that a practice win leaves the next campaign course locked after a relaunch and that a mid-course visit preserves Undo.

Run the UI suite with the Slipspire scheme and an installed iPhone simulator. Its debug launch arguments select isolated defaults for test runs. Replace the simulator name in this example if needed.

```sh
xcrun simctl list devices available
xcodebuild test -project Slipspire.xcodeproj -scheme Slipspire \
  -destination 'platform=iOS Simulator,name=iPhone 11' -parallel-testing-enabled NO
```

For hardware QA check one-handed swipes, VoiceOver focus, silent mode, haptics, backgrounding, interrupted glides and thermal performance on a real phone.

## Content checks

`App/Courses/` contains ordered manifests and .ice files. Keep IDs stable. Update the appropriate pack count in `Core/Campaign.swift` when adding a course. Check the new shortest route and tie count independently, add a reference route under Tests, and review any change in previously reachable positions. Mutable state includes blocks, cracks, toggled gates, pressure and collected runes. A bent or pushing slide counts as one action. A break resets the attempt and cannot shorten a valid solution.

## TestFlight

The local export settings in `Release/ExportOptions.plist` use App Store Connect distribution and write an IPA to disk. To create a fresh archive in an unused directory, run the following from the project root after incrementing the build number.

```sh
set -e
mkdir -p artifacts
out="$(mktemp -d "$PWD/artifacts/release.XXXXXXXX")"
xcodebuild -project Slipspire.xcodeproj -scheme Slipspire -configuration Release \
  -destination 'generic/platform=iOS' -allowProvisioningUpdates \
  -archivePath "$out/Slipspire.xcarchive" archive
xcodebuild -exportArchive -archivePath "$out/Slipspire.xcarchive" \
  -exportPath "$out/TestFlight" -allowProvisioningUpdates \
  -exportOptionsPlist Release/ExportOptions.plist
```

Keep the matching archive for crash symbols. The exported IPA is for App Store Connect. Use the development build for direct device installs. [Apple’s TestFlight guide](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/) covers processing and tester access. [Beta notes](Release/TestFlight.md) are included for the first round.

## Automatic release backups

Archive with the shared Slipspire scheme. Its archive post-action saves the project source locally, keyed to the signed executable. With the [backup worker](Tools/Backup/README.md) installed on the release Mac, a successful App Store Connect upload in Xcode Organizer triggers a private iCloud Drive backup. This includes TestFlight uploads. Keep the archive until the worker reports verification.

```sh
/usr/bin/python3 -EsB Tools/Backup/backup.py status
```

The worker checks at login and every ten minutes while logged in. It restores the ZIP locally, checks the signature, dSYM and Git history, and verifies a fresh download from iCloud. See the [setup and recovery instructions](Tools/Backup/README.md) for command-line uploads, troubleshooting and moving to another Mac.
