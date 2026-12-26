#!/bin/zsh
set -eu
setopt extendedglob
cd "${0:A:h:h}"
sdk=$(xcrun --sdk macosx --show-sdk-path)
out="$PWD/artifacts/Review"
mkdir -p "$out"
cp -R App/Artwork App/Courses "$out/"
# Use the actual session and SwiftUI views with an in-memory entry point.
sed '/^@main$/d' App/SlipspireApp.swift > "$out/Session.swift"
xcrun --sdk macosx swiftc -swift-version 6 -parse-as-library \
  -target arm64-apple-ios17.0-macabi -sdk "$sdk" \
  -I "$sdk/System/iOSSupport/usr/include" \
  -F "$sdk/System/iOSSupport/System/Library/Frameworks" \
  -L "$sdk/System/iOSSupport/usr/lib" \
  Core/*.swift App/*.swift~App/SlipspireApp.swift \
  "$out/Session.swift" Tools/ReviewHarness.swift Tools/MotionChecks.swift -o "$out/Run"
"$out/Run"
