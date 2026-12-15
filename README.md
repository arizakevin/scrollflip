<img src="docs/icon.png" width="96" alt="ScrollFlip icon">

# ScrollFlip

Natural scrolling for the trackpad, traditional for the mouse. One click in the menu bar switches it.

Free and open source, for macOS 13 or later. No accounts and no analytics. [See it in action](https://www.chelonelabs.xyz/tools/scrollflip).

## Install

1. Download [ScrollFlip.zip](https://github.com/arizakevin/scrollflip/releases/latest/download/ScrollFlip.zip) and unzip it.
2. Move ScrollFlip to your Applications folder and open it.

Or with [Homebrew](https://brew.sh):

```bash
brew install --cask arizakevin/tap/scrollflip
```

## Use

- **Click** the icon to turn natural scrolling on or off.
- **Right-click** it for the options: traditional scrolling for mouse wheels, launch at login, quit.

Scrolling the mouse wheel separately needs Accessibility access. ScrollFlip asks for it the first time. The one-click switch works without it.

## Build it yourself

You need the Xcode command line tools.

```bash
./build.sh install
```

This replaces the copy in Applications. Then open ScrollFlip from Finder.

[How it works, limits and logs](docs/DETAILS.md)

## Support

If ScrollFlip helps you, star this repository, [sponsor me on GitHub](https://github.com/sponsors/arizakevin) or [support my work on Ko-fi](https://ko-fi.com/kevinariza). Found a problem? [Open an issue](https://github.com/arizakevin/scrollflip/issues).

## License

The code is under the [MIT License](LICENSE). The ScrollFlip name and icon are not included in it.

Made by [Kevin Ariza](https://www.kevinariza.info) at [Chelone Labs](https://www.chelonelabs.xyz).
