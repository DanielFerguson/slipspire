# Slipspire for iPhone

Native Swift 6 and SwiftUI for iPhone, iOS 17 and later. Drag over the board to see the full glide. Lift to commit or slide back to cancel. Reach the mint beacon. The first course takes one swipe to the right.

Open `Slipspire.xcodeproj`, select the Slipspire scheme and choose an iPhone. Xcode manages signing for `com.danielferguson.slipspire`. The game runs offline with no external runtime dependencies. For changes to targets, files or version numbers, update `project.yml` and regenerate with `xcodegen generate`.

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

The first 45 courses are adapted from [the original project](https://github.com/DanielFerguson/slipspire/tree/add35f6521fe0375a6872b139f5f40aafc56e371). Crystal Circuit has a second opening. Switchback, White Wind and Last Crossing have revised terrain to remove dead ends. Two Faces, Crossing Lines, First Gust, Cascade, Thin Return and Twin Seal gained new choices. All original optimal routes still work. Summit uses six new layouts selected from deterministic searches for unique shortest solutions, multiple available openings, meaningful uses of each mechanic and zero stranded states. Foundation is the original published pack. The seven subsequent chapters are labelled Preview for beta playtesting. Read the [art sources and prompts](Release/Artwork.md) and [playtest notes](Release/TestFlight.md).

## Progress and challenges

- A clear, a shortest route and a finish without Undo each award one permanent star per course. Restart begins a fresh attempt. This run and All runs are separate on the results screen.
- Clue offers a planning cue. Show move reveals the next input and costs the Solo feather for this attempt. All three stars are still available.
- Choose Whiteout directly from an eligible result or turn it on for fresh replays of the seven snowflake courses. The board fades after 1.5 seconds. Finish without Show move to earn the gold snowflake.
- `Core/Attempt.swift` persists a move sequence per course in local defaults. Undo restores a complete state snapshot. Build 3 reads the earlier iPhone save and retains its original data. Old unfinished runs have no hint history, so start fresh to earn Solo. A Switchback path blocked by the new crystal keeps its playable prefix. The app never imports Godot saves.

## Verification

```sh
swift test
python3 Tools/audit.py
zsh Tools/review.zsh
```

The Swift package checks reference routes, state transitions, minimum distances from every reachable state, malformed courses, gestures, scoring and save recovery. The standalone Python tool interprets the source files independently and reports minimum moves, ties, reachable states, traps and a witness route. The Choices column counts steps on that route where at least two distinct next states have not already been visited. This gives a second view of difficulty beyond raw length. Every successfully parsed course also passes the Swift solver at app launch. The current totals are 51 courses, 343 minimum glides, 1,021 distinct reachable states across the courses and zero traps. First Drift has two shortest paths. Every other course has one.

The review script uses Xcode’s Catalyst SDK on Apple silicon to play all courses in memory, verify input locking, complete seven Whiteout replays, and inspect SwiftUI renders for missing art. See `artifacts/Review/` for the screenshots.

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
