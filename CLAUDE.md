# evening-dimmer

A small macOS daemon in Go that changes the brightness of external monitors over the day, over DDC/CI. It runs on Apple Silicon Macs only.

## Layout
- `main.go`: the location the sun times are for (`homeLocation`, Aalborg) and the brightness schedules (`schedules`, display UUID → points); monitors not in the map are left alone. Also a job that runs at startup, at minute 3 of every hour and when the Mac wakes from sleep; a run is skipped while the previous one is still adjusting. Go's timers pause while the Mac sleeps, so a cron run due during sleep comes late by however long was left; a watcher that ticks every minute notices sleep by the wall clock moving more than the timers did, and starts the run after waking.
- `schedule.go`: a schedule is a list of points, each written brightness first, such as `pct(10).at(sunset.between("18:00", "20:30"))`. `pct(p)` is a fixed percent; `pct(winter, summer)` moves between the two with how high the sun gets at noon that day. A point is at an `"HH:MM"` clock time or at a sun event (`dawn`, `sunrise`, `solarNoon`, `sunset`, `dusk`), shifted with `plus`/`minus` and bounded by clock times with `notBefore`/`notAfter`/`between`. Each day the points resolve to times and the brightness is interpolated linearly between them and across midnight.
- A malformed point (a clock time not `HH:MM`, a reversed `between`, more than two percents) panics as the program starts. The startup check rejects an empty schedule, a level outside 0–100 %, and a schedule that on any day of the coming year has a sun event that does not happen (polar day or night) or points that resolve out of their listed order around the clock. Bound sun anchors with `notBefore`/`notAfter` to keep them in order all year.
- `sun.go`: dawn and dusk (civil twilight, sun at −6°), sunrise, sunset and solar noon for a lat/lon and date, from NOAA's solar calculator equations, and the season (0 at the year's lowest noon sun, 1 at its highest).
- `brightness.go`: changes a monitor's luminance by 1 % of its DDC maximum every 30 s until it reaches the target, working in the monitor's raw DDC units so the steps always end. A run at startup or after sleep sets the target at once, since the monitor is just coming on; so does a fade the Mac slept through. Every monitor in `schedules` adjusts in parallel, and one that cannot be reached (such as a disconnected monitor) is logged and skipped.
- `ddc.go`: DDC/CI Get/Set VCP packets, their checksums and reply parsing, with up to 3 attempts per read, 20 ms apart.
- `iokit.go`: cgo into IOKit. Finds the monitor's `DCPAVServiceProxy` and does I²C through Apple's private `IOAVService` functions, which a macOS update can break.

## Finding a monitor's DDC service
- The UUID is the CoreGraphics display UUID (`CGDisplayCreateUUIDFromDisplayID`), the same one BetterDisplay shows.
- Its vendor, model and serial match the `LegacyManufacturerID`, `ProductID` and `SerialNumber` in an `IOMobileFramebufferShim`'s `DisplayAttributes.ProductAttributes`.
- That framebuffer's parent is named like `dispext0@C0000000`, and the monitor's `DCPAVServiceProxy` is under an entry named `dispext0:dcpav-service-epic:0`.

## Build and run
- `go build -o go/dist/go_build_dimmer .` from the root. Build output goes to `go/dist/`, which git ignores.
- `go test ./...` runs the tests.
- The CodeAlta sandbox cannot open the DDC service, so the daemon there fails with "cannot open the display's DDC service". Check DDC behaviour by running it outside the sandbox.

## Swift app
The Go daemon is being ported to a Swift menu bar app in `app/`; the Go code stays until the app replaces it.
- `app/DimmerCore/`: a SwiftPM package with the logic, no UI. `Sources/DimmerCore/Sun.swift` ports `sun.go`; times of day are `TimeInterval` seconds since local midnight in the calendar passed in.
- `Schedule.swift` ports `schedule.go` as `Codable` data: a `Point` is a `Level` (winter/summer percent) at an `Anchor`, which is a base (a `ClockTime` or a `SunEvent`), then an offset in minutes, then `notBefore`/`notAfter` bounds, always applied in that order. The helpers read like the Go: `.pct(10).at(.sunset.between("18:00", "20:30"))`, `.pct(20).at(.sunrise.plus(minutes: 60).notBefore("07:30"))`. A malformed `HH:MM` string literal traps; in JSON it fails to decode. `validate` throws a `ScheduleError` with the Go checks, plus a `notBefore` later than `notAfter`.
- `DDC.swift` ports the packets, checksums and reply parsing of `ddc.go`, with a `DDCError` for every failure; `Ramp.swift` ports `percentOf` and `stepToward`.
- `Sources/DisplayIO/` ports `iokit.go` and the I/O half of `ddc.go`: `IOAVService.swift` declares the private functions with `@_silgen_name` and does the lookup described above; `DDCDisplay` is an actor, so one monitor's I²C transactions never interleave.
- `swift run dimmer-probe` lists the online displays; `swift run dimmer-probe <uuid> [percent]` reads a monitor's luminance and optionally sets it. It tells a broken private API apart from a bug in the app.
- `DisplayController.swift` replaces the cron job and the sleep watcher: one actor per scheduled monitor, behind a `BrightnessDevice` protocol and an injected clock so its rules are tested with a fake monitor. Every 30 s it reads the monitor and steps 1 % of its DDC maximum toward the schedule. `jump()` (wake) and `reconnect()` (display reconfigured) set the target in one write. `setManual(_:)` writes a level and holds it until the schedule's target crosses it or the next point passes, whichever is first; `resume()` hands back at once. A monitor that fails is shown as unavailable and reopened after 5 minutes, or at once on `jump()`/`reconnect()`. It logs with `os.Logger`, subsystem `dk.evening-dimmer`.
- `Settings.swift`: the contents of `settings.json` (location, and display UUID → name and schedule) and `Settings.seed`, the location and home schedule of `main.go` the app starts with.
- `app/EveningDimmer.xcodeproj` builds the menu bar app from `app/EveningDimmer/`, a synchronized folder, so a new file there needs no project edit. It depends on the local package for `DimmerCore` and `DisplayIO`, and is signed with Apple Development (team `WFV2YU28PC`), hardened runtime on, App Sandbox off for the IOKit access. Info.plist is generated; `LSUIElement` keeps it out of the Dock.
- `AppModel` loads `~/Library/Application Support/EveningDimmer/settings.json` through `SettingsStore` (seeding it on first launch; a file that cannot be read is moved to `settings.invalid.json`), starts a `DisplayController` for each scheduled monitor whose schedule validates, and reconnects every controller 3 s after the Mac or its screens wake or the screen parameters change. `MenuView` is the `MenuBarExtra` window: a row per external or scheduled monitor with its slider and state, or "Add schedule", which gives it a copy of `Settings.defaultSchedule`; plus "Launch at login" through `SMAppService` and Quit.
- `SettingsView` is the `Settings` scene ("Schedules…" in the menu): it edits a draft of the location and of each monitor's name and points, shows today's resolved points and the first `validate` failure, and saves only a draft that validates. `AppModel.save` restarts the controllers whose schedule changed, or all of them when the location did.
- `swift test` in `app/DimmerCore` runs its tests. In the CodeAlta sandbox, run `swift test --disable-sandbox --build-system native`: SwiftPM cannot start its own sandbox there, and the default build system cannot link.
- `xcodebuild -project app/EveningDimmer.xcodeproj -scheme EveningDimmer build` builds the app; it cannot resolve the local package in the CodeAlta sandbox. There, check that the app compiles with `swiftc -typecheck -swift-version 6 -parse-as-library -target arm64-apple-macos26.0 -disable-sandbox -I app/DimmerCore/.build/debug/Modules app/EveningDimmer/*.swift` after a package build.

## Git
- Work and commit straight on `main`; this project uses no branches.
