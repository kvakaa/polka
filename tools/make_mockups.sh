#!/bin/zsh
# Renders README images into docs/ from the real UI code (doesn't touch your saved shelves).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p docs build
swift tools/make_icon.swift build/icon_1024.png
swiftc -O -parse-as-library -swift-version 5 -target arm64-apple-macos14.0 -D MOCKUPS \
  Sources/*.swift -o build/polka-mockups
build/polka-mockups "$PWD/docs"
sips -z 256 256 build/icon_1024.png --out docs/icon.png >/dev/null
rm -f build/polka-mockups
# README-friendly sizes
for f in hero glass settings; do
  sips -s format jpeg -s formatOptions 88 "docs/$f.png" --out "docs/$f.jpg" >/dev/null && rm "docs/$f.png"
done
echo "✓ docs/ updated"
