# Slipspire for iPhone

A native Swift 6 and SwiftUI game for iOS 17 and later. Drag on the ice to preview a landing and release to glide. Reach the mint beacon to win. The first course takes one move to the right.

This is a separate project from [DanielFerguson/slipspire at add35f6](https://github.com/DanielFerguson/slipspire/tree/add35f6521fe0375a6872b139f5f40aafc56e371). The twelve published Foundation boards, hints, manifest, icon and PNGs come from that project. The movement model, solver, input, interface and persistence are written in Swift. The audio cues follow the original short synthetic sweeps. The 33 experimental courses stay in the Godot project.

## Run

Open `Slipspire.xcodeproj`, select the Slipspire scheme and an iPhone, then run. Xcode manages signing for `com.danielferguson.slipspire`. There are no external runtime dependencies. The app works offline and stores its own progress and settings in app-local defaults. Progress starts fresh, with no import of Godot saves.

The checked-in Xcode project was generated with XcodeGen. To change files, build numbers or signing settings, update `project.yml` as needed and run `xcodegen generate`. The Swift package exists for fast engine testing on the Mac.

## Verify

```sh
swift test
zsh Tools/review.zsh
```

The Swift tests replay the original 12 routes, check optimal move counts, traverse every reachable position, verify all four dead ends on Switchback, and exercise swipes, medals, save recovery and malformed boards. The review script uses Xcode’s Catalyst SDK on Apple silicon to run an in-memory campaign and render portrait previews in `artifacts/Review/`. These are local SwiftUI previews, so verify gestures, sound, haptics and safe areas on a real phone as well.

## How the game works

- `Core/Course.swift` loads the ordered Foundation pack, validates boards, computes landings and finds a shortest route from the current square. Each glide costs one move. Hints, previews and play use the same transition.
- `Core/Attempt.swift` keeps undo history, scores clear, target and clean stars independently, and restores a saved attempt by replaying its moves. A previous valid save is retained.
- `App/SlipspireApp.swift` coordinates navigation, control locking, progress and feedback. Sound effects respect silent mode. VoiceOver enables direction buttons.
- `App/Board.swift` draws the perimeter walls as a frame and preserves interior walls. `App/GameView.swift` includes the board controls and results.
- `App/Home.swift`, `App/Theme.swift` and `App/Preferences.swift` hold the remaining interface. Source art and level data are bundled under `App/Artwork`, `App/Assets.xcassets` and `App/Courses`.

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
