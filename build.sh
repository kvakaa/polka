#!/bin/zsh
# Builds Polka.app into ./build and (with --install) installs it to /Applications and launches it.
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Polka.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "→ Compiling…"
swiftc -O -parse-as-library -swift-version 5 \
  -target arm64-apple-macos14.0 \
  Sources/*.swift -o "$APP/Contents/MacOS/Polka"

echo "→ Icon…"
ICONSET=build/Polka.iconset
rm -rf "$ICONSET"; mkdir -p "$ICONSET"
swift tools/make_icon.swift build/icon_1024.png
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon_1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) build/icon_1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Polka</string>
  <key>CFBundleDisplayName</key><string>Polka</string>
  <key>CFBundleIdentifier</key><string>io.github.kvakaa.polka</string>
  <key>CFBundleExecutable</key><string>Polka</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSServices</key>
  <array>
    <dict>
      <key>NSMenuItem</key><dict><key>default</key><string>Add to Polka</string></dict>
      <key>NSMessage</key><string>addToPolka</string>
      <key>NSPortName</key><string>Polka</string>
      <key>NSRequiredContext</key><dict/>
      <key>NSSendTypes</key>
      <array>
        <string>public.file-url</string>
        <string>public.url</string>
        <string>public.utf8-plain-text</string>
        <string>public.png</string>
        <string>public.tiff</string>
      </array>
    </dict>
  </array>
  <key>CFBundleDocumentTypes</key>
  <array>
    <dict>
      <key>CFBundleTypeName</key><string>Any file</string>
      <key>CFBundleTypeRole</key><string>Viewer</string>
      <key>LSHandlerRank</key><string>Alternate</string>
      <key>LSItemContentTypes</key>
      <array><string>public.item</string><string>public.folder</string></array>
    </dict>
  </array>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# Ad-hoc signature with a fixed designated requirement, so macOS keeps granted
# permissions (Screen Recording, Files & Folders) across rebuilds.
codesign --force --deep -s - -r='designated => identifier "io.github.kvakaa.polka"' "$APP"
echo "✓ Built: $APP"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x Polka 2>/dev/null || true
  rm -rf /Applications/Polka.app
  cp -R "$APP" /Applications/
  # Keep only one copy on the Mac: drop the build copy and forget it in Launch Services,
  # so Spotlight / "Open With" / Services / login items always use /Applications/Polka.app.
  LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
  "$LSREG" -u "$APP" 2>/dev/null || true
  rm -rf "$APP"
  "$LSREG" -f /Applications/Polka.app 2>/dev/null || true
  /System/Library/CoreServices/pbs -update 2>/dev/null || true
  sleep 1
  open /Applications/Polka.app
  echo "✓ Installed to /Applications and launched"
fi
