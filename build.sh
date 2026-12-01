#!/bin/zsh
# Builds ScrollFlip.app. Pass "install" to copy it to /Applications (it does not open it).
set -euo pipefail
cd "${0:A:h}"

APP=build/ScrollFlip.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O -swift-version 5 -target arm64-apple-macos13.0 \
  Sources/main.swift -o "$APP/Contents/MacOS/ScrollFlip.arm64"
swiftc -O -swift-version 5 -target x86_64-apple-macos13.0 \
  Sources/main.swift -o "$APP/Contents/MacOS/ScrollFlip.x86_64"
lipo -create "$APP/Contents/MacOS/ScrollFlip."{arm64,x86_64} -output "$APP/Contents/MacOS/ScrollFlip"
rm "$APP/Contents/MacOS/ScrollFlip."{arm64,x86_64}

swift tools/make_icon.swift build/AppIcon.iconset >/dev/null
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf build/AppIcon.iconset

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>ScrollFlip</string>
  <key>CFBundleDisplayName</key><string>ScrollFlip</string>
  <key>CFBundleIdentifier</key><string>dev.local.ScrollFlip</string>
  <key>CFBundleExecutable</key><string>ScrollFlip</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

# A stable signing identity keeps the Accessibility grant across rebuilds;
# an ad-hoc signature would make macOS ask again after every build.
IDENTITY=$(security find-identity -p codesigning -v | awk -F'"' '/Apple Development/ {print $2; exit}')
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Built $APP (signed with ${IDENTITY:-ad-hoc})"

if [[ "${1:-}" == "install" ]]; then
  pkill -x ScrollFlip 2>/dev/null || true
  rm -rf /Applications/ScrollFlip.app
  cp -R "$APP" /Applications/
  touch /Applications/ScrollFlip.app   # makes Finder and System Settings pick up the new icon
  # Drop the build copy so Spotlight, Launch Services and Login Items only see the installed one.
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$APP" >/dev/null 2>&1 || true
  rm -rf build
  # Not opened here: an app started from a script or agent shell can get its menu-bar icon
  # blocked by Control Center. Open it from Finder or Spotlight.
  echo "Installed /Applications/ScrollFlip.app. Open it from Finder or Spotlight."
fi
