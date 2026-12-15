# ScrollFlip in detail

## How it works

- The system setting is changed through `setSwipeScrollDirection` in the private `PreferencePanesSupport` framework, the same call System Settings makes, so it applies at once. The preference `com.apple.swipescrolldirection` is written too.
- macOS has a single setting for all devices. For mouse wheels, an event tap reverses scroll events that are not *continuous*. Trackpads and the Magic Mouse send continuous events; ordinary mouse wheels send stepped ones.
- Limits: mice with smooth scrolling turned on (for example Logitech mice via Logi Options+) send continuous events and are treated like a trackpad. A future macOS release could remove the private function.

## Logs

```bash
/usr/bin/log show --last 1h --predicate 'subsystem == "com.chelonelabs.scrollflip"'
```

## Building

After installing, open ScrollFlip from Finder or Spotlight, not from a terminal: an app started from a script can have its menu-bar icon blocked by Control Center.

Needs Xcode 26 or later (the app icon, `Support/AppIcon.icon`, is made with Icon Composer). The script signs with the first "Apple Development" identity in the keychain, so the Accessibility permission survives rebuilds; without one it signs ad-hoc and macOS asks again after every build.

## Updates

The downloaded app checks GitHub for a new version once a day, using [Sparkle](https://sparkle-project.org). You can turn that off in About, or check by hand from the menu. Nothing about you or your Mac is sent with the check. Copies you build yourself don't check.

## Releasing

`./build.sh release` signs with the Developer ID certificate, sends the app to Apple for notarization and writes `build/ScrollFlip.zip`, plus the update feed `build/appcast.xml` and the Homebrew cask `build/scrollflip.rb` for the `arizakevin/homebrew-tap` repository. Publish the zip and the feed as release `v` + `VERSION`; the cask downloads that exact file. It needs a `notarytool` keychain profile named `chelonelabs-notary`. Raise `VERSION` and `BUILD` at the top of the script first.
