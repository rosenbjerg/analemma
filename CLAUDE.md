# evening-dimmer

Analemma, a macOS menu bar app that changes the brightness of external monitors over the day, over DDC/CI. It runs on Apple Silicon Macs only.

## Layout
- `DimmerCore/`: a SwiftPM package with the logic, no UI, in the targets `DimmerCore` and `DisplayIO`, plus the `dimmer-probe` tool.
- `Analemma/`: the app, built by `Analemma.xcodeproj`.

## Schedules
- `Sources/DimmerCore/Schedule.swift`: a schedule is `Codable` data, a list of points. A `Point` is a `Level` at an `Anchor`. A `Level` is a winter and a summer percent; the brightness moves between the two with how high the sun gets at noon that day, and equal percents make a fixed level.
- An `Anchor` is a base (a `ClockTime` or a `SunEvent`: `dawn`, `sunrise`, `solarNoon`, `sunset`, `dusk`), then an offset in minutes, then `notBefore`/`notAfter` clock bounds, always applied in that order. The helpers read brightness first: `.pct(10).at(.sunset.between("18:00", "20:30"))`, `.pct(20).at(.sunrise.plus(minutes: 60).notBefore("07:30"))`. A malformed `HH:MM` string literal traps; in JSON it fails to decode.
- Each day the points resolve to times, and the brightness is interpolated linearly between them and across midnight, truncated to a whole percent.
- `validate` throws a `ScheduleError` for a location off the globe, an empty schedule, a level outside 0–100 %, an offset of more than a day, a `notBefore` later than `notAfter`, and a schedule that on any day of the coming year uses a sun event that does not happen (polar day or night) or has points that resolve out of their listed order around the clock. Bound sun anchors with `notBefore`/`notAfter` to keep them in order all year.
- `Sun.swift`: dawn and dusk (civil twilight, sun at −6°), sunrise, sunset and solar noon for a lat/lon and date, from NOAA's solar calculator equations, and the season (0 at the year's lowest noon sun, 1 at its highest). Times of day are `TimeInterval` seconds since local midnight in the calendar passed in; a sun event past midnight, such as a midsummer dusk, stays above 24 h (or below 0) until the bounds are applied, and one that does not happen is `nil`.
- `DegreesFormat.swift`: the format of the latitude and longitude fields, which reads both `57.05` and `57,05` in every locale.
- `Settings.swift`: the contents of `settings.json` (location, and display UUID → name and schedule) and `Settings.initial`, what the app starts with: no schedules, and a location estimated from the time zone with the system's `zone.tab`, or on the equator for a zone that is not in it. `Settings.defaultSchedule` follows the sun; where one of its sun events does not happen on some day of the coming year, that point gets its clock bound as a fixed time instead. No personal defaults belong in the source, since releases are built from it.

## DDC
- `DDC.swift`: DDC/CI Get/Set VCP packets, their checksums and reply parsing, with a `DDCError` for every failure. `Ramp.swift`: `percentOf` and `stepToward`, which work in the monitor's raw DDC units so the steps always end.
- `Sources/DisplayIO/`: `IOAVService.swift` declares Apple's private `IOAVService` I²C functions with `@_silgen_name`, which a macOS update can break, and finds a monitor's service as described below. `DDCDisplay` is an actor on its own dispatch queue whose methods block instead of awaiting, so one monitor's I²C transactions never interleave and a cancelled task cannot shorten their delays; a read is tried up to 3 times, 20 ms apart.
- `swift run dimmer-probe` lists the online displays; `swift run dimmer-probe <uuid> [percent]` reads a monitor's luminance and optionally sets it. It tells a broken private API apart from a bug in the app.

## Finding a monitor's DDC service
- The UUID is the CoreGraphics display UUID (`CGDisplayCreateUUIDFromDisplayID`), the same one BetterDisplay shows.
- Its vendor, model and serial match the `LegacyManufacturerID`, `ProductID` and `SerialNumber` in an `IOMobileFramebufferShim`'s `DisplayAttributes.ProductAttributes`.
- That framebuffer's parent is named like `dispext0@C0000000`, and the monitor's `DCPAVServiceProxy` is under an entry named `dispext0:dcpav-service-epic:0`.

## Following the schedule
- `DisplayController.swift`: one actor per scheduled monitor, behind a `BrightnessDevice` protocol and an injected clock so its rules are tested with a fake monitor. Every 30 s it reads the monitor and steps 1 % of its DDC maximum toward the schedule. `jump()` (wake) and `reconnect()` (display reconfigured) set the target in one write, since the monitor is just coming on. Its calendar is `.autoupdatingCurrent`, so clock times follow the Mac's time zone. These calls run one at a time, each finished with the monitor before the next starts. `stop()` returns when the monitor is free and turns later calls into no-ops; `AppModel` has a replacement controller wait for it before opening the monitor.
- `setManual(_:)` writes a level and holds it until the schedule's target crosses it or the next point passes, whichever is first; `resume()` hands back at once.
- A monitor that fails, such as a disconnected one, is shown as unavailable and reopened after 5 minutes, or at once on `jump()`/`reconnect()`. It logs with `os.Logger`, subsystem `dk.analemma`.

## The app
- `Analemma.xcodeproj` builds Analemma from `Analemma/`, a synchronized folder, so a new file there needs no project edit. Its bundle identifier is `dk.analemma`. It depends on the local package for `DimmerCore` and `DisplayIO`, and is signed with Apple Development (team `WFV2YU28PC`), hardened runtime on, App Sandbox off for the IOKit access. Info.plist is generated; `LSUIElement` keeps it out of the Dock. The icon is `Analemma/AppIcon.icon`, an Icon Composer document whose layers are hand-written SVGs on a gradient fill; `actool` cannot export it in the CodeAlta sandbox.
- `AppModel` loads `~/Library/Application Support/Analemma/settings.json` through `SettingsStore` (writing `Settings.initial` on first launch; a file that cannot be read is moved to `settings.invalid.json`), starts a `DisplayController` for each scheduled monitor whose schedule validates, and reconnects every controller 3 s after the Mac or its screens wake or the screen parameters change. `MenuView` is the `MenuBarExtra` window: a row per external or scheduled monitor with its slider, state and a button that opens its schedule in Settings ("Set up schedule…" for a monitor without one); plus "Launch at login" through `SMAppService` and Quit. `AppModel.settingsPage` is the page Settings shows, so the menu can open it at a monitor.
- `SettingsView` is the `Settings` scene ("Schedules…" in the menu): a sidebar lists Location and every connected or scheduled monitor of the draft, and "Create schedule" gives a monitor without one `Settings.defaultSchedule`, a fixed 30 % or a copy of another monitor's schedule. It edits a draft of the location and of each monitor's name and points, shows a `ScheduleChart` of the brightness over today, 21 June and 21 December (from `Schedule.curve`, which adds the interpolated midnight level at both ends), today's resolved points and the first `validate` failure, and saves only a draft that validates. `AppModel.save` restarts the controllers whose schedule changed, or all of them when the location did.

## Build and run
- `swift test` in `DimmerCore` runs the tests. In the CodeAlta sandbox, run `swift test --disable-sandbox --build-system native`: SwiftPM cannot start its own sandbox there, and the default build system cannot link.
- `build.sh` builds the Release app into `dist/Analemma.app`, which git ignores, with Xcode's intermediate files in `.build/xcode`; `--install` then quits the running app, replaces `/Applications/Analemma.app`, copies `settings.local.json` (git-ignored, the developer's own location and schedules) into place if the app has no settings yet, and starts it. It runs `xcodebuild`, which cannot resolve the local package in the CodeAlta sandbox. There, check that the app compiles with `swiftc -typecheck -swift-version 6 -parse-as-library -target arm64-apple-macos26.0 -disable-sandbox -I DimmerCore/.build/debug/Modules Analemma/*.swift` after a package build.
- The CodeAlta sandbox cannot open the DDC service, so `dimmer-probe` and the app fail there to reach a monitor. Check DDC behaviour by running them outside the sandbox.

## Release
- `release.sh` tests, builds for arm64, signs with Developer ID, notarizes, staples and zips the app into `dist/release`, then, after a confirmation, pushes `main` and creates the GitHub release `v<MARKETING_VERSION>`, and last commits and pushes the new version and SHA-256 in the cask; `--no-publish` stops after the zip. Bump `MARKETING_VERSION` first: it refuses a version already tagged. `NOTARY_KEY_ID`, `NOTARY_ISSUER_ID` and `NOTARY_KEY_PATH`, from the environment or the git-ignored `.env`, are the App Store Connect API key it notarizes with. It cannot run in the CodeAlta sandbox.
- `Casks/analemma.rb` makes this repository its own Homebrew tap, which mise's `brew-cask` and Homebrew both install from. Since the repository is not named `homebrew-…`, users give its URL when they add the tap. The cask is updated only after the release exists, so it never points to a missing download.

## Git
- Work and commit straight on `main`; this project uses no branches.
