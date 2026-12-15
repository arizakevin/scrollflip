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

## Logs

```bash
/usr/bin/log show --last 1h --predicate 'subsystem == "dev.local.ScrollFlip"'
```

## Scope

ScrollFlip is one switch, so it deliberately skips most of the shared [App patterns](../README.md#app-patterns): no setup window, no Settings window and no global shortcut. The right-click menu holds every option. It does follow the rest: one running copy, Accessibility asked for once (on first launch or when the mouse-wheel option is turned on), `.notice` logging, and the install script.

## Build

```bash
./build.sh            # builds build/ScrollFlip.app
./build.sh install    # also replaces the copy in /Applications (quits the running one)
```

After installing, open ScrollFlip from Finder or Spotlight, not from a terminal: an app started from a script can have its menu-bar icon blocked by Control Center.

Needs the Xcode command line tools. The script signs with the first "Apple Development" identity in the keychain, so the Accessibility permission survives rebuilds; without one it signs ad-hoc and macOS asks again after every build.

## Support

ScrollFlip is free. If you like it, you can star this repository, [sponsor me on GitHub](https://github.com/sponsors/arizakevin) or
[support my work on Ko-fi](https://ko-fi.com/kevinariza).
