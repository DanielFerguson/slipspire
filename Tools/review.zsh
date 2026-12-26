#!/bin/zsh
set -eu
setopt extendedglob
cd "${0:A:h:h}"
sdk=$(xcrun --sdk macosx --show-sdk-path)
out="$PWD/artifacts/Review"
mkdir -p "$out"
cp -R App/Artwork App/Courses "$out/"
# Include the debug playtest entry points. The persistence checks use a
# disposable UserDefaults suite and never load the player's defaults.
sed '/^@main$/d' App/SlipspireApp.swift > "$out/Session.swift"
xcrun --sdk macosx swiftc -D DEBUG -swift-version 6 -parse-as-library \
  -target arm64-apple-ios17.0-macabi -sdk "$sdk" \
  -I "$sdk/System/iOSSupport/usr/include" \
  -F "$sdk/System/iOSSupport/System/Library/Frameworks" \
  -L "$sdk/System/iOSSupport/usr/lib" \
  Core/*.swift App/*.swift~App/SlipspireApp.swift \
  "$out/Session.swift" Tools/ReviewHarness.swift Tools/MotionChecks.swift Tools/PlaytestChecks.swift Tools/SwipeChecks.swift -o "$out/Run"
"$out/Run"
