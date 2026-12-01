public struct DisplaySettings: Codable, Equatable, Sendable {
    public var name: String
    public var schedule: Schedule

    public init(name: String, schedule: Schedule) {
        self.name = name
        self.schedule = schedule
    }
}

public struct Settings: Codable, Equatable, Sendable {
    public var location: Location
    public var displays: [String: DisplaySettings]

    public init(location: Location, displays: [String: DisplaySettings]) {
        self.location = location
        self.displays = displays
    }

    public static let homeMonitorUUID = "830CE6CB-A5F4-4640-B60B-9E712AB3739F"

    public static let seed = Settings(
        location: Location(lat: 57.05, lon: 9.92),
        displays: [
            homeMonitorUUID: DisplaySettings(name: "Home monitor", schedule: Schedule(points: [
                .pct(3).at(.dawn.notBefore("06:00")),
                .pct(20).at(.sunrise.plus(minutes: 60).notBefore("07:30")),
                .pct(25, 35).at(.solarNoon),
                .pct(25).at(.sunset.minus(minutes: 60).notAfter("19:00")),
                .pct(10).at(.sunset.between("18:00", "20:30")),
                .pct(3).at("22:00"),
            ])),
        ])
}
