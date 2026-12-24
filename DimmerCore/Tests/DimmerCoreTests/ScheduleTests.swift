import Foundation
import Testing
@testable import DimmerCore

@Test(arguments: [
    (4, 0, 10), (7, 0, 25), (10, 0, 40), (16, 0, 20),
    (22, 0, 0), (23, 0, 1), (0, 0, 3), (3, 30, 9),
])
func brightnessAtClockPoints(hour: Int, minute: Int, want: Int) throws {
    let schedule = Schedule(points: [.pct(10).at("04:00"), .pct(40).at("10:00"), .pct(0).at("22:00")])
    #expect(try schedule.brightnessAt(aalborg, date(2026, 3, 1, hour, minute), calendar: copenhagen) == want)
}

@Test func brightnessAtWithOnePointIsConstant() throws {
    let schedule = Schedule(points: [.pct(30).at(.solarNoon)])
    for hour in 0..<24 {
        #expect(try schedule.brightnessAt(aalborg, date(2026, 3, 1, hour), calendar: copenhagen) == 30)
    }
}

@Test func curveRunsFromMidnightToMidnight() throws {
    let schedule = Schedule(points: [.pct(10).at("04:00"), .pct(0).at("22:00"), .pct(40).at("10:00")])
    let curve = try schedule.curve(at: aalborg, on: date(2026, 3, 1), calendar: copenhagen)
    #expect(curve.map(\.at) == [0, hm(4, 0), hm(10, 0), hm(22, 0), hm(24, 0)])
    #expect(curve.map(\.pct) == [10.0 / 3, 10, 40, 0, 10.0 / 3])
}

@Test func curveWithoutPointsIsEmpty() throws {
    #expect(try Schedule(points: []).curve(at: aalborg, on: date(2026, 3, 1), calendar: copenhagen).isEmpty)
}

@Test func curveWithOnePointIsFlat() throws {
    let curve = try Schedule(points: [.pct(30).at("12:00")]).curve(at: aalborg, on: date(2026, 3, 1), calendar: copenhagen)
    #expect(curve.map(\.pct) == [30, 30, 30])
}

@Test(arguments: [
    ("clock", Anchor("07:30"), hm(7, 30)),
    ("plus", Anchor.sunrise.plus(minutes: 60), hm(6, 0)),
    ("minus", Anchor.sunset.minus(minutes: 90), hm(20, 30)),
    ("notBefore holds", Anchor.sunrise.notBefore("07:30"), hm(7, 30)),
    ("notBefore passes", Anchor.sunrise.notBefore("04:00"), hm(5, 0)),
    ("notAfter holds", Anchor.sunset.notAfter("20:30"), hm(20, 30)),
    ("notAfter passes", Anchor.sunset.notAfter("23:00"), hm(22, 0)),
    ("between holds", Anchor.sunset.between("18:00", "20:30"), hm(20, 30)),
    ("between passes", Anchor.sunrise.between("04:00", "06:00"), hm(5, 0)),
    ("offset then bounds", Anchor.sunrise.plus(minutes: 60).notBefore("07:30"), hm(7, 30)),
])
func anchors(name: String, anchor: Anchor, want: TimeInterval) throws {
    #expect(try anchor.time(in: SunTimes(sunrise: hm(5, 0), sunset: hm(22, 0))) == want, "\(name)")
}

@Test(arguments: [
    (Point.pct(20), 0.0, 20.0), (Point.pct(20), 1, 20),
    (Point.pct(25, 35), 0, 25), (Point.pct(25, 35), 0.5, 30), (Point.pct(25, 35), 1, 35),
] as [(Level, Double, Double)])
func levels(level: Level, season: Double, want: Double) {
    #expect(level.forSeason(season) == want)
}

@Test(arguments: ["7:3o", "19", "24:00", "12:60", "12:5", "", "+1:30"])
func malformedClockTimesAreRejected(hhmm: String) {
    #expect(ClockTime(hhmm) == nil)
    let json = Data(#"{"base": {"clock": "\#(hhmm)"}}"#.utf8)
    #expect(throws: DecodingError.self) { try JSONDecoder().decode(Anchor.self, from: json) }
}

@Test func clockTimesAcceptOneDigitHours() {
    #expect(ClockTime("7:30") == ClockTime(hour: 7, minute: 30))
}

@Test func resolveWrapsPointsAroundMidnight() throws {
    let schedule = Schedule(points: [.pct(5).at(Anchor("22:00").plus(minutes: 180)), .pct(5).at(Anchor("01:00").minus(minutes: 120))])
    let points = try schedule.resolve(at: aalborg, on: date(2026, 3, 1), calendar: copenhagen)
    #expect(points.map(\.at) == [hm(1, 0), hm(23, 0)], "\(formatPoints(points))")
}

@Test func defaultScheduleValidatesInEveryTimeZone() {
    for identifier in TimeZone.knownTimeZoneIdentifiers {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier)!
        let location = Location(near: calendar.timeZone)
        #expect(throws: Never.self, "\(identifier)") {
            try Settings.defaultSchedule(at: location, from: date(2026, 1, 1), calendar: calendar)
                .validate(at: location, from: date(2026, 1, 1), calendar: calendar)
        }
    }
}

@Test(arguments: [
    ("every event happens", aalborg, [.dawn.notBefore("06:00"), .sunrise.plus(minutes: 60).notBefore("07:30"), .solarNoon,
                                      .sunset.minus(minutes: 60).notAfter("19:00"), .sunset.between("18:00", "20:30"), "22:00"]),
    ("no dawn in summer", reykjavik, ["06:00", .sunrise.plus(minutes: 60).notBefore("07:30"), .solarNoon,
                                      .sunset.minus(minutes: 60).notAfter("19:00"), .sunset.between("18:00", "20:30"), "22:00"]),
    ("midnight sun and polar night", tromso, ["06:00", "07:30", .solarNoon, "19:00", "20:30", "22:00"]),
] as [(String, Location, [Anchor])])
func defaultScheduleReplacesOnlyTheMissingSunEvents(name: String, location: Location, want: [Anchor]) {
    let schedule = Settings.defaultSchedule(at: location, from: date(2026, 1, 1), calendar: copenhagen)
    #expect(schedule.points.map(\.at) == want, "\(name)")
}

@Test(arguments: [
    ("empty", Schedule(points: []), aalborg),
    ("negative percent", Schedule(points: [.pct(-1).at("05:00")]), aalborg),
    ("over 100 percent", Schedule(points: [.pct(20, 101).at("05:00")]), aalborg),
    ("shifted by more than a day", Schedule(points: [.pct(10).at(Anchor("12:00").plus(minutes: 1441))]), aalborg),
    ("reversed between", Schedule(points: [.pct(10).at(.sunset.between("20:30", "18:00"))]), aalborg),
    ("out of order in winter", Schedule(points: [.pct(20).at("19:00"), .pct(10).at(.sunset), .pct(3).at("23:00")]), aalborg),
    ("no sunset in summer", Schedule(points: [.pct(10).at(.sunset)]), tromso),
])
func validateRejects(name: String, schedule: Schedule, location: Location) {
    #expect(throws: ScheduleError.self, "\(name)") {
        try schedule.validate(at: location, from: date(2026, 1, 1), calendar: copenhagen)
    }
}

@Test(arguments: [Anchor("12:00"), .solarNoon])
func schedulesWithoutTheMissingSunEventsValidateInTheFarNorth(anchor: Anchor) throws {
    try Schedule(points: [.pct(30).at(anchor)]).validate(at: tromso, from: date(2026, 1, 1), calendar: copenhagen)
}

@Test func notAfterHoldsADuskAfterMidnight() throws {
    let schedule = Schedule(points: [.pct(5).at(.dusk.between("18:00", "23:00"))])
    #expect(try schedule.resolve(at: oslo, on: date(2026, 6, 21), calendar: copenhagen).map(\.at) == [hm(23, 0)])
}

@Test(arguments: [Int.max, Int.min])
func extremeValuesAreRejectedWithoutCrashing(value: Int) throws {
    let schedule = Schedule(points: [Level(winter: value, summer: ~value).at(Anchor("12:00").plus(minutes: value))])
    _ = try schedule.curve(at: aalborg, on: date(2026, 3, 1), calendar: copenhagen)
    let shifted = Schedule(points: [.pct(10).at(Anchor("12:00").plus(minutes: value))])
    #expect(throws: ScheduleError.self) { try shifted.validate(at: aalborg, from: date(2026, 1, 1), calendar: copenhagen) }
}

@Test func outOfOrderMessageNamesTheDayAndPoints() throws {
    let schedule = Schedule(points: [.pct(20).at("19:00"), .pct(10).at(.sunset), .pct(3).at("23:00")])
    let error = #expect(throws: ScheduleError.self) {
        try schedule.validate(at: aalborg, from: date(2026, 1, 1), calendar: copenhagen)
    }
    #expect(error?.description.hasPrefix("on 2026-01-01 the points are out of their listed order: 19:00 20% 15:") == true)
}

@Test func settingsRoundTripThroughJSON() throws {
    let settings = Settings(location: aalborg, displays: ["A": DisplaySettings(name: "Desk", schedule: Settings.defaultSchedule(at: aalborg, from: date(2026, 1, 1), calendar: copenhagen))])
    let data = try JSONEncoder().encode(settings)
    #expect(try JSONDecoder().decode(Settings.self, from: data) == settings)
}

@Test func settingsDecodeThePlannedFormat() throws {
    let json = Data("""
    {
      "location": { "lat": 57.05, "lon": 9.92 },
      "displays": {
        "830CE6CB-A5F4-4640-B60B-9E712AB3739F": {
          "name": "Home monitor",
          "schedule": { "points": [
            { "at": { "base": { "sun": "dawn" }, "notBefore": "06:00" }, "level": { "winter": 3, "summer": 3 } },
            { "at": { "base": { "clock": "22:00" }, "offset": -30 }, "level": { "winter": 3, "summer": 5 } }
          ] }
        }
      }
    }
    """.utf8)
    let settings = try JSONDecoder().decode(Settings.self, from: json)
    #expect(settings.displays["830CE6CB-A5F4-4640-B60B-9E712AB3739F"]?.schedule.points == [
        .pct(3).at(.dawn.notBefore("06:00")),
        .pct(3, 5).at(Anchor("22:00").minus(minutes: 30)),
    ])
}
