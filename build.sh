#!/bin/zsh
# Builds ScrollFlip.app.
#   ./build.sh           build only
#   ./build.sh install   also copy it to /Applications (it does not open it)
#   ./build.sh release   sign with Developer ID, notarize, and write build/ScrollFlip.zip, the update feed and the Homebrew cask
set -euo pipefail
cd "${0:A:h}"

VERSION=1.0.0
BUILD=1
APP=build/ScrollFlip.app
RELEASE=0
[[ "${1:-}" == "release" ]] && RELEASE=1
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

if (( RELEASE )); then
  # Apple silicon and Intel; this needs Xcode, not only the command line tools.
  swift build -c release --arch arm64 --arch x86_64
  BINARY="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/ScrollFlip"
else
  swift build -c release
  BINARY=.build/release/ScrollFlip
fi
cp "$BINARY" "$APP/Contents/MacOS/ScrollFlip"
# SwiftPM marks the app as built with the macOS 13 SDK, and macOS then draws it with that version's look and layout
# bugs (the About text was cut off). This writes the SDK it was really built with.
xcrun vtool -set-build-version macos 13.0 "$(xcrun --sdk macosx --show-sdk-version)" -replace \
  -output "$APP/Contents/MacOS/ScrollFlip" "$APP/Contents/MacOS/ScrollFlip" 2>/dev/null

# The app icon is Support/AppIcon.icon; open it in Icon Composer to change it. Compiling it needs Xcode 26 or later.
# Assets.car has the layers for macOS 26 and flat images for older versions; AppIcon.icns is the old-style copy.
# The paths are absolute because actool's background helper can keep the folder of an earlier run.
ICON_LOG=$(xcrun actool "$PWD/Support/AppIcon.icon" --compile "$PWD/$APP/Contents/Resources" --app-icon AppIcon --platform macosx \
  --minimum-deployment-target 13.0 --output-partial-info-plist "$PWD/build/icon-info.plist" --output-format human-readable-text 2>&1) \
  && [[ -f "$APP/Contents/Resources/Assets.car" ]] \
  || { echo "$ICON_LOG" >&2; echo "The app icon did not compile. This needs Xcode 26 or later." >&2; exit 1; }
rm -f build/icon-info.plist

# Sparkle (automatic updates) travels inside the app.
mkdir -p "$APP/Contents/Frameworks"
ditto .build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework "$APP/Contents/Frameworks/Sparkle.framework"

# Only release builds look for updates: they carry the address of the feed and the key that updates are checked against.
UPDATE_KEYS=""
if (( RELEASE )); then
  UPDATE_KEYS="<key>SUFeedURL</key><string>https://github.com/arizakevin/scrollflip/releases/latest/download/appcast.xml</string>
  <key>SUPublicEDKey</key><string>Os2XfgFLhgd/UuCRWvxprsZ1OqIuX/XprCKQKj4lSa4=</string>
  <key>SUEnableAutomaticChecks</key><true/>
  <key>SUScheduledCheckInterval</key><integer>86400</integer>"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>ScrollFlip</string>
  <key>CFBundleDisplayName</key><string>ScrollFlip</string>
  <key>CFBundleIdentifier</key><string>com.chelonelabs.scrollflip</string>
  <key>CFBundleExecutable</key><string>ScrollFlip</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIconName</key><string>AppIcon</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>NSHumanReadableCopyright</key><string>Made by Kevin Ariza at Chelone Labs</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  $UPDATE_KEYS
</dict>
</plist>
PLIST

if (( RELEASE )); then
  IDENTITY=$(security find-identity -p codesigning -v | awk -F'"' '/Developer ID Application/ {print $2; exit}')
  [[ -n "$IDENTITY" ]] || { echo "No Developer ID Application certificate in the keychain." >&2; exit 1; }
  SPARKLE="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
  # Sparkle's own helpers first, then the framework, then the app around them.
  for part in "$SPARKLE"/XPCServices/*.xpc "$SPARKLE/Autoupdate" "$SPARKLE/Updater.app" "$APP/Contents/Frameworks/Sparkle.framework" "$APP"; do
    codesign --force --options runtime --timestamp --preserve-metadata=entitlements --sign "$IDENTITY" "$part"
  done
  ditto -c -k --norsrc --noextattr --keepParent "$APP" build/ScrollFlip.zip
  xcrun notarytool submit build/ScrollFlip.zip --keychain-profile chelonelabs-notary --wait
  xcrun stapler staple "$APP"
  # Zip again so the download carries the notarization ticket and opens offline.
  rm build/ScrollFlip.zip
  ditto -c -k --norsrc --noextattr --keepParent "$APP" build/ScrollFlip.zip
  # Check the zip the way people open it. With extended attributes in it, Finder leaves stray "._" files inside
  # Sparkle.framework and macOS calls the app damaged; ditto -x would hide that, so this uses unzip.
  CHECK=$(mktemp -d)
  unzip -q build/ScrollFlip.zip -d "$CHECK"
  [[ -z "$(find "$CHECK" -name '._*')" ]] || { echo "The zip contains ._ files." >&2; exit 1; }
  codesign --verify --deep --strict "$CHECK/ScrollFlip.app"
  xcrun stapler validate -q "$CHECK/ScrollFlip.app"
  spctl --assess --type execute --verbose=2 "$CHECK/ScrollFlip.app"
  rm -rf "$CHECK"
  # The update feed, signed with the Chelone Labs key in the login keychain. It goes on the GitHub release, next to the zip.
  SIGNATURE=$(.build/artifacts/sparkle/Sparkle/bin/sign_update --account chelonelabs build/ScrollFlip.zip)
  cat > build/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>ScrollFlip</title>
    <item>
      <title>ScrollFlip $VERSION</title>
      <pubDate>$(LC_ALL=en_US.UTF-8 date -u "+%a, %d %b %Y %H:%M:%S +0000")</pubDate>
      <sparkle:version>$BUILD</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>13.0</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>https://github.com/arizakevin/scrollflip/releases/tag/v$VERSION</sparkle:fullReleaseNotesLink>
      <enclosure url="https://github.com/arizakevin/scrollflip/releases/download/v$VERSION/ScrollFlip.zip" type="application/octet-stream" $SIGNATURE/>
    </item>
  </channel>
</rss>
XML
  # Homebrew cask for the shared tap, arizakevin/homebrew-tap (Casks/scrollflip.rb).
  cat > build/scrollflip.rb <<RUBY
cask "scrollflip" do
  version "$VERSION"
  sha256 "$(shasum -a 256 build/ScrollFlip.zip | cut -d' ' -f1)"

  url "https://github.com/arizakevin/scrollflip/releases/download/v#{version}/ScrollFlip.zip"
  name "ScrollFlip"
  desc "Natural scrolling for the trackpad, traditional for the mouse"
  homepage "https://www.chelonelabs.xyz/tools/scrollflip"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on macos: ">= :ventura"

  app "ScrollFlip.app"

  uninstall quit: "com.chelonelabs.scrollflip"

  zap trash: "~/Library/Preferences/com.chelonelabs.scrollflip.plist"
end
RUBY
  rm -rf "$APP"
  echo "Release $VERSION ($BUILD): build/ScrollFlip.zip, build/appcast.xml and build/scrollflip.rb"
  exit 0
fi

# A stable signing identity keeps the Accessibility grant across rebuilds;
# an ad-hoc signature would make macOS ask again after every build.
IDENTITY=$(security find-identity -p codesigning -v | awk -F'"' '/Apple Development/ {print $2; exit}')
codesign --force --deep --sign "${IDENTITY:--}" "$APP"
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
