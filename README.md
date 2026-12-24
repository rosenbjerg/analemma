# Analemma

A macOS menu bar app that changes the brightness of external monitors over the day, following the sun or the clock, over DDC/CI.

It requires macOS 26 or later on an Apple Silicon Mac, and a monitor with DDC/CI turned on.

## Install

With [mise](https://mise.jdx.dev) 2026.9.11 or later, copy the `[bootstrap.packages]` entry from the [latest release](https://github.com/rosenbjerg/analemma/releases/latest) into `~/.config/mise/config.toml`, then run:

```sh
mise bootstrap packages apply
open -a Analemma
```

To update, quit Analemma, replace the entry with the one from the new release, and run the same commands.

Without mise, download the zip from the release and move `Analemma.app` to `/Applications`.

## First launch

Analemma leaves every monitor alone until you give it a schedule. Open **Schedules…** from the menu bar icon, set your coordinates under **Location**, then create a schedule for each monitor.

## Build

`./build.sh --install` builds the app with Xcode and installs it in `/Applications`.

## License

[MIT](LICENSE)
