# ScrollFlip

A macOS menu bar app that switches natural scrolling with one click. It can also keep natural scrolling on the trackpad and Magic Mouse while other mice scroll the traditional way.

## Use

- **Click** the menu bar icon to turn natural scrolling on or off.
- **Right-click** (or Control/Option-click) for the menu:
  - **Natural Scrolling**: the system setting.
  - **Traditional Scrolling for Mouse Wheels**: on by default. Needs Accessibility access (System Settings → Privacy & Security → Accessibility).
  - **Launch at Login**, **Quit**.

## How it works

- The system setting is changed through `setSwipeScrollDirection` in the private `PreferencePanesSupport` framework, the same call System Settings makes, so it applies at once. The preference `com.apple.swipescrolldirection` is written too.
- macOS has a single setting for all devices. For mouse wheels, an event tap reverses scroll events that are not *continuous*. Trackpads and the Magic Mouse send continuous events; ordinary mouse wheels send stepped ones.
- Limits: mice with smooth scrolling turned on (for example Logitech mice via Logi Options+) send continuous events and are treated like a trackpad. A future macOS release could remove the private function.

## Build

```bash
./build.sh            # builds build/ScrollFlip.app
./build.sh install    # also copies it to /Applications and relaunches it
```

Needs the Xcode command line tools. The script signs with the first "Apple Development" identity in the keychain, so the Accessibility permission survives rebuilds; without one it signs ad-hoc and macOS asks again after every build.
