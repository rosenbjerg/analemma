# evening-dimmer

A small macOS daemon in Go that changes the brightness of an external monitor over the day, through the HTTP API of BetterDisplay.

## Layout
- `main.go`: the brightness schedule (`timeData`, hour → percent), linear interpolation between its points across midnight, and a job that runs at startup and at minute 3 of every hour; a run is skipped while the previous one is still adjusting.
- `brightness.go`: talks to BetterDisplay at `http://localhost:55777` (`/get`, `/set`) for the monitor in `homeMonitorUuid`. Changes the brightness by 1 % per minute until it reaches the target.

## Build and run
- `go build -o go/dist/go_build_dimmer .` from the root. Build output goes to `go/dist/`, which git ignores.
- `go test ./...` runs the tests.
- At run time, BetterDisplay must be running with its HTTP integration on port 55777.

## Git
- Work and commit straight on `main`; this project uses no branches.
