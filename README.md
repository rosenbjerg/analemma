# Analemma

A macOS menu bar app that dims and brightens your external monitors with the sun.

- **Follows the sun or the clock:** set brightness at dawn, sunrise, solar noon, sunset, dusk or fixed times, and Analemma moves gradually between them.
- **Adapts to the seasons:** each point can have a winter and a summer level.
- **One schedule per monitor:** drag a slider in the menu to override it for a while.
- **Changes the real backlight:** it talks to the monitor over DDC/CI instead of darkening the picture.

Requires an Apple Silicon Mac with macOS 26 or later, and a monitor with DDC/CI turned on.

## Install

With [mise](https://mise.jdx.dev):

```sh
mise bootstrap packages brew tap rosenbjerg/analemma https://github.com/rosenbjerg/analemma.git && \
mise bootstrap packages use -g brew-cask:rosenbjerg/analemma/analemma
```

To update, quit Analemma and run `mise bootstrap packages upgrade`.

With Homebrew:

```sh
brew tap rosenbjerg/analemma https://github.com/rosenbjerg/analemma.git && \
brew install --cask rosenbjerg/analemma/analemma
```

Or download the zip from the [latest release](https://github.com/rosenbjerg/analemma/releases/latest) and move `Analemma.app` to `/Applications`.

## Get started

Open **Schedules…** from the menu bar icon, set your coordinates under **Location**, and create a schedule for each monitor. Analemma leaves monitors without a schedule alone.

## Build

With Xcode installed, `./build.sh` builds the app into `dist/`. Set your own development team in the Xcode project first.

## License

[MIT](LICENSE)
