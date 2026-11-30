# evening-dimmer

A small macOS daemon in Go that changes the brightness of external monitors over the day, over DDC/CI. It runs on Apple Silicon Macs only.

## Layout
- `main.go`: the brightness schedules (`schedules`, display UUID → hour → percent); monitors not in the map are left alone. Also a job that runs at startup and at minute 3 of every hour; a run is skipped while the previous one is still adjusting.
- `schedule.go`: a schedule's brightness at a time of day, interpolated linearly between its points and across midnight, and the startup check that rejects an empty schedule or a point outside 0–23 h or 0–100 %.
- `brightness.go`: changes a monitor's luminance by 1 % of its DDC maximum per minute until it reaches the target, working in the monitor's raw DDC units so the steps always end. Every monitor in `schedules` adjusts in parallel, and one that cannot be reached (such as a disconnected monitor) is logged and skipped.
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

## Git
- Work and commit straight on `main`; this project uses no branches.
